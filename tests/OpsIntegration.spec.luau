--!strict
-- OPS-01..05. Load isolated copies of the real dispatcher, its bootstrap callbacks
-- and selected systems in Lune. No Roblox services, persisted schedules or players.
local Shared = game:GetService("ReplicatedStorage").Shared
local Shop = require(Shared.Logic.ShopLogic)
local Ops = require(Shared.Logic.LiveOpsLogic) :: any
local CometLogic = require(Shared.Logic.CometLogic)
local CometConfig = require(Shared.Config.Comets)
local GreatConfig = require(Shared.Config.GreatIce)
local Stat = require(Shared.Logic.StatLogic) :: any
local Economy = require(Shared.Logic.EconomyLogic) :: any
local START = 1800000000

local function schedule(requests: { any }): any
	local doc = Ops.empty()
	for _, request in requests do
		local op = assert(Ops.prepare(request, request.key, 41, START, function(text: string)
			return text
		end))
		doc = assert(Ops.add(doc, op, START))
	end
	return doc
end

local function server(t: any, job: string, record: any, offset: number?, paused: boolean?, heartbeat: boolean?): any
	if type(script) ~= "table" then
		t.skip("requires the offline Lune loader")
	end
	local fs = (require :: any)("@lune/fs")
	local luau = (require :: any)("@lune/luau")
	local systems = game:GetService("ServerScriptService").Server.Systems
	local s: any = {
		clock = START + (offset or 0),
		record = record,
		pause = paused or false,
		attrs = {},
		messages = {},
		notifications = {},
		blocks = {},
		dirty = 0,
		reads = 0,
		timers = {},
	}
	local function now(): number
		return s.clock
	end
	local function spawn(fn: any, ...: any)
		local ok, err = coroutine.resume(coroutine.create(fn), ...)
		assert(ok, tostring(err))
	end
	-- Poll threads stop at their first wait. Tests advance the clock and invoke
	-- the production step/reconcile functions, or drain the scheduled callbacks.
	local jobs = {
		spawn = spawn,
		defer = spawn,
		wait = coroutine.yield,
		delay = function(dt: number, fn: any, ...: any)
			local values = table.pack(...)
			table.insert(s.timers, {
				at = now() + dt,
				run = function()
					fn(table.unpack(values, 1, values.n))
				end,
			})
		end,
	}
	function s.advance(dt: number)
		s.clock += dt
		local timers = s.timers
		s.timers = {}
		for _, timer in timers do
			if timer.at <= s.clock then
				timer.run()
			else
				table.insert(s.timers, timer)
			end
		end
		s.LiveOps.step()
	end
	local players: any = {
		list = {},
		GetPlayers = function(self: any)
			return self.list
		end,
	}
	for i = 1, 3 do
		local p = {
			Parent = players,
			UserId = i,
			profile = {
				zones = { birch = true, amber = i > 1, sanctum = i > 1 },
				areas = if i == 3 then { inner = START } else {},
				boosts = { heatUntil = 0, incomeUntil = 0 },
				unlocks = {},
			},
		}
		table.insert(players.list, p)
	end
	s.players = players.list
	local config = {
		GetValue = function(_: any, key: string)
			assert(key == "liveops_paused", "wrong switch")
			return s.pause
		end,
		Refresh = function() end,
		UpdateAvailable = {
			Connect = function(_: any, cb: any)
				s.refresh = cb
			end,
		},
	}
	local services: any = {
		Workspace = {
			GetServerTimeNow = now,
			SetAttribute = function(_: any, key: string, v: any)
				s.attrs[key] = v
			end,
			GetAttribute = function(_: any, key: string)
				return s.attrs[key]
			end,
		},
		Players = players,
		ReplicatedStorage = { Shared = Shared },
		ConfigService = {
			GetConfigAsync = function()
				return config
			end,
		},
		MessagingService = {
			SubscribeAsync = function(_: any, topic: string, cb: any)
				assert(topic == "offline", "wrong topic")
				s.ping = cb
			end,
		},
		RunService = {},
		MemoryStoreService = {
			GetHashMap = function(_: any, key: string)
				assert(key == "offline-map", "wrong map")
				s.heartbeatThread = coroutine.running()
				return {
					SetAsync = function(_: any, id: string, value: any, ttl: number)
						s.sample = { key = id, data = value, ttl = ttl }
					end,
					RemoveAsync = function(_: any, id: string)
						s.removed = id
					end,
				}
			end,
		},
		MarketplaceService = {},
		PolicyService = {},
	}
	local remote: any = {}
	local function event(name: string)
		if not remote[name] then
			remote[name] = {
				FireClient = function(_: any, p: any, kind: string, payload: any)
					table.insert(s.messages, { id = p.UserId, kind = kind, payload = payload })
				end,
				FireAllClients = function(_: any, kind: string, payload: any)
					remote[name].receive(kind, payload)
				end,
				OnClientEvent = {
					Connect = function(_: any, fn: any)
						remote[name].receive = fn
					end,
				},
			}
		end
		return remote[name]
	end
	local state: any = {}
	local fakeClient: any = { Parent = { HudController = {}, ProfileController = {} } }
	local ice: any = {}
	local replacements: { [any]: any } = {
		[Shared.Net] = { event = event },
		[fakeClient.Parent.HudController] = {
			toast = function(text: string)
				table.insert(s.notifications, text)
			end,
		},
		[fakeClient.Parent.ProfileController] = { state = state },
		[systems.Parent.Data.PlayerData] = {
			get = function(p: any)
				return p.profile
			end,
			USE_MOCK = not heartbeat,
			NAMES = { topic = "offline", servers = "offline-map" },
		},
		[systems.Parent.Data.StorePort] = {},
		[systems.Parent.Analytics] = { custom = function() end },
		[systems.Ice] = ice,
		[systems.QA] = {
			register = function(cmd: string, _help: string, fn: any)
				assert(cmd == "liveops", "unexpected QA registration")
				s.query = fn
			end,
		},
		[systems.Sync] = {
			addProvider = function(fn: any)
				s.snapshot = fn
			end,
			markAllDirty = function()
				s.dirty += 1
			end,
		},
		[systems.Vouchers] = {
			offered = function(p: any, key: string)
				return if p.UserId == 1 and key == s.offer then 2 else 0
			end,
		},
		[systems.EconomyGuard] = {
			heartbeat = function()
				return {}
			end,
		},
		[systems.KillSwitch] = {
			heartbeat = function()
				return {}
			end,
		},
		[systems.Pets] = {},
		[systems.Exhibit] = {},
		[systems.Rewards] = {},
		[systems.Titles] = {},
		[systems.Wallet] = {},
	}
	local env: any = {
		game = {
			JobId = job,
			BindToClose = function(_: any, fn: any)
				s.close = fn
			end,
			GetService = function(_: any, key: string)
				return assert(services[key], key)
			end,
		},
		warn = function(msg: string)
			if msg == "[LiveOps] stale live-ops revision" then
				s.warning = msg
			else
				warn(msg)
			end
		end,
		os = { clock = now, time = now },
		task = jobs,
		CFrame = CFrame,
		Color3 = Color3,
		Vector3 = Vector3,
		Random = Random,
		Enum = Enum,
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		require = function(node: any)
			if replacements[node] then
				return replacements[node]
			end
			-- Only leaf shared modules may use the runner's module cache.
			assert(node.Parent == Shared or node.Parent.Parent == Shared, node.Name)
			return (require :: any)(node)
		end,
	}
	local function loadModule(node: any, path: string): any
		local scope = table.clone(env)
		scope.script = node
		local module = luau.load(fs.readFile(path), { debugName = path, environment = scope })()
		replacements[node] = module
		return module
	end
	loadModule(Shared.Logic.SpeciesConditions, "src/shared/Logic/SpeciesConditions.luau")
	for _, name in { "Perks", "Weather", "RareRest", "CoreIce", "GreatIce", "Comets", "LiveOps" } do
		s[name] = loadModule((systems :: any)[name], `src/server/Systems/{name}.luau`)
		env[name] = s[name]
	end
	s.controller = loadModule(fakeClient, "src/client/Controllers/FestivalController.luau")
	s.controller.init()
	function s.chips()
		s.snapshot(players.list[1], state)
		return s.controller.chips()
	end
	-- Replace world placement only. Use the actual server's comet roll and clocks.
	local rng = Random.new(407)
	ice.holdComet = function(zone: string, cls: string, options: any)
		return { cf = CFrame.new(), cls = cls, roll = s.RareRest.roll(zone, cls, rng, nil, options) }
	end
	ice.spawnComet = function(hold: any)
		hold.id = "comet"
		hold.cometLandedAt = now()
		s.blocks.comet = hold
		return hold
	end
	ice.spawnBlock = function(_: string, cls: string, roll: any)
		local b = { id = "core", seed = 12, cls = cls, roll = roll, part = { SetAttribute = function() end } }
		s.blocks.core = b
		return b
	end
	ice.openShared = function() end
	ice.setThawFactor = function() end
	ice.get = function(id: string)
		return s.blocks[id]
	end
	ice.expired = function(b: any)
		return b.id == "comet" and CometLogic.fades(b.cometLandedAt, now(), false, b.reservedBy ~= nil)
	end
	ice.remove = function(b: any)
		s.blocks[b.id] = nil
	end
	s.LiveOps.setPort({
		get = function(key: string)
			assert(key == Ops.KEY, "unexpected key")
			s.reads += 1
			return not s.outage, s.record
		end,
	})
	-- Execute the tracked registration block, so a disconnected path breaks the test.
	local init = fs.readFile("src/server/init.server.luau")
	local registrations = string.match(init, 'start%("LiveOps", function%(%)%s*(.-LiveOps%.start%(%))')
	assert(registrations, "live event registrations missing")
	luau.load(registrations, { debugName = "LiveOps registrations", environment = env })()
	return s
end

local function result(s: any, id: string): any
	for _, r in s.query("state").results do
		if r.id == id then
			return r
		end
	end
	return nil
end
return function(t: any)
	t.test("OPS-01 Starfall and ordinary comets share the slot and recheck zone gates at impact", function()
		local doc = schedule({
			{
				key = "star1",
				kind = "event",
				event = "starfall",
				args = { zone = "amber" },
				override = true,
				job = "east",
			},
			{ key = "land1", kind = "event", event = "comet", args = { zone = "birch" }, start = START + 1 },
		})
		local east = server(t, "east", doc)
		t.expect(result(east, "star1").ok).toBe(true)
		t.expect(east.Comets.current().variant).toBe("starfall")
		t.expect(east.Comets.sent()[1].sentTo).toEqual({ 2, 3 })
		local west = server(t, "west", doc)
		t.expect(west.Comets.current()).toBe(nil)
		east.advance(1)
		west.advance(1)
		t.expect(result(east, "land1").why).toBe("a comet is out")
		t.expect(result(west, "land1").ok).toBe(true)
		east.players[1].profile.zones.amber = true
		east.advance(2)
		t.expect(east.Comets.sent()[2].state).toBe("landed")
		t.expect(east.Comets.sent()[2].sentTo).toEqual({ 1, 2, 3 })
		east.blocks.comet.reservedBy = 2
		east.advance(CometConfig.FADE + 1)
		east.Comets.step(east.clock)
		t.expect(east.Comets.current().reserved).toBe(true)
		east.blocks.comet.reservedBy = nil
		east.Comets.step(east.clock)
		t.expect(east.Comets.current()).toBe(nil)
		t.expect(east.Comets.sent()[3].state).toBe("faded")
		t.expect(#east.query("state").results).toBe(2)
	end)
	t.test("OPS-04 the filtered 140-character announcement arrives intact once", function()
		local full = string.rep("❄", 139) .. "A"
		local doc = schedule({ { key = "broadcast", kind = "announce", text = full } })
		local hub = server(t, "Hub", doc)
		hub.LiveOps.step()
		hub.LiveOps.reconcile()
		t.expect(#hub.notifications).toBe(1)
		t.expect(utf8.len(hub.notifications[1])).toBe(140)
		t.expect(hub.notifications[1]).toBe(full)
	end)
	t.test(
		"OPS-04 preserve valid notices, shorten staff text at character boundaries and reject malformed input",
		function()
			for _, text in
				{
					"Привіт ❄",
					string.rep("ї", 140),
					string.rep("❄", 140),
					string.rep("aї雪❄", 35),
					string.rep("雪", 160),
				}
			do
				t.expect(Shop.liveNotice(text)).toBe(text)
			end
			local long = string.rep("❄", 159) .. "їabc"
			t.expect(Shop.liveNotice(long)).toBe(Shop.shortName(long, 160))
			t.expect(Shop.liveNotice(long)).toBe(string.rep("❄", 159) .. "ї...")
			t.expect(Shop.liveNotice(nil)).toBe(nil)
			for _, bad in { "", string.char(0xE2, 0x9D), false, 3, {} } :: { any } do
				t.expect(Shop.liveNotice(bad)).toBe(nil)
			end
		end
	)

	t.test("OPS-01 Core Ice shares no lock with Great Ice and refuses a second rise while live", function()
		local doc = schedule({
			{ key = "hub1", kind = "event", event = "coreIce", args = { lead = 2 } },
			{ key = "inner1", kind = "event", event = "greatIce", args = { lead = 30 }, start = START + 1 },
			{ key = "hub2", kind = "event", event = "coreIce", start = START + 3 },
			{ key = "inner2", kind = "event", event = "greatIce", start = START + 4 },
			{
				key = "open1",
				kind = "event",
				event = "rareOpen",
				args = { zone = "lobby" },
				override = true,
				start = START + 5,
			},
		})
		local s = server(t, "hub", doc)
		t.expect(s.attrs.CoreIceSoon).toBe(START + 2)
		t.expect(s.attrs.CoreIceLive).toBe(false)
		s.advance(2)
		s.CoreIce.step()
		t.expect(s.attrs.CoreIceLive).toBe(true)
		t.expect(s.attrs.CoreIceSoon).toBe(nil)
		t.expect(s.GreatIce.phase()).toBe("soon")
		local notice = 0
		for _, msg in s.messages do
			if msg.kind == GreatConfig.NOTIFY_SOON or msg.kind == GreatConfig.FX then
				t.expect(msg.id).toBe(3)
				if msg.kind == GreatConfig.NOTIFY_SOON then
					notice += 1
				end
			end
		end
		t.expect(notice).toBe(1)
		local block = s.CoreIce.live()
		t.expect(block.biome).toBe("lobby")
		t.expect(s.RareRest.isOpen("lobby", "legendary")).toBe(false)
		s.advance(3)
		t.expect(result(s, "hub2").why).toBe("a Core Ice is live")
		t.expect(result(s, "inner2").why).toBe("the Great Ice is soon")
		t.expect(result(s, "open1").ok).toBe(true)
		t.expect(s.CoreIce.live()).toBe(block)
		t.expect(s.RareRest.isOpen("lobby", "legendary")).toBe(true)
		t.expect(s.RareRest.isOpen("amber", "legendary")).toBe(false)
	end)

	t.test("OPS-02 Perks and synced chips agree during overlap, pauses, cancellation and expiry", function()
		local doc = schedule({
			{ key = "global", kind = "boost", boost = "coins", mult = 1.5, seconds = 180 },
			{
				key = "local",
				kind = "boost",
				boost = "coins",
				mult = 2,
				seconds = 120,
				job = "west",
				start = START + 5,
			},
			{ key = "coinshop", kind = "boost", boost = "income", mult = 2, seconds = 60, start = START + 5 },
			{ key = "melt", kind = "boost", boost = "thaw", mult = 2, seconds = 60, start = START + 5 },
			{ key = "ring", kind = "boost", boost = "catch", mult = 1.5, seconds = 60, start = START + 5 },
		})
		local s = server(t, "west", doc)
		local p = s.players[1]
		local function flags()
			return s.Perks.get(p)
		end
		t.expect(Economy.coinMult(flags())).toBe(1.5)
		t.expect(#s.chips()).toBe(1)
		s.advance(5)
		t.expect(Economy.coinMult(flags())).toBe(2)
		t.expect(Economy.incomeMult(flags())).toBe(4)
		t.expect(Stat.compute("ringRate", 1, flags())).toBe(1.5)
		t.expect(#s.chips()).toBe(4)
		for i, chip in s.chips() do
			t.expect(chip.id).toBe("live_" .. Ops.BOOST_ORDER[i])
			t.expect(type(chip.tip) == "string" and #chip.tip > 0).toBe(true)
		end
		local dirty = s.dirty
		s.LiveOps.step()
		t.expect(s.dirty).toBe(dirty)
		t.expect(#s.notifications).toBe(5)
		local east = server(t, "east", doc, 5)
		t.expect(Economy.coinMult(east.Perks.get(east.players[1]))).toBe(1.5)
		p.profile.unlocks.doubleCoins = true
		p.profile.boosts.incomeUntil = START + 300
		s.Perks.extendFestival(300, "Hub")
		s.Perks.setCoreWarmth(p, START + 300)
		t.expect(Economy.coinMult(flags())).toBe(6)
		t.expect(Economy.incomeMult(flags())).toBe(24)
		t.expect(Stat.compute("thawSpeed", 20, flags())).toBe(40)
		s.pause = true
		s.refresh()
		t.expect(#s.chips()).toBe(0)
		t.expect(Economy.coinMult(flags())).toBe(4)
		t.expect(Economy.incomeMult(flags())).toBe(8)
		t.expect(Stat.compute("thawSpeed", 20, flags())).toBe(24)
		s.record = assert(Ops.cancel(doc, "local", 41, s.clock))
		t.expect(s.LiveOps.reconcile()).toBe(true)
		s.pause = false
		s.refresh()
		t.expect(s.LiveOps.active().coins.id).toBe("global")
		s.advance(60)
		t.expect(#s.chips()).toBe(1)
		t.expect(Stat.compute("ringRate", 1, flags())).toBe(1)
		t.expect(Stat.compute("thawSpeed", 20, flags())).toBe(24)
		s.advance(115)
		t.expect(#s.chips()).toBe(0)
		t.expect(s.LiveOps.modifiers()).toBe(nil)
		t.expect(Economy.coinMult(flags())).toBe(4)
	end)

	t.test("OPS-03 a ping cancels scheduled comets and announcements before dispatch on both servers", function()
		local doc = schedule({
			{
				key = "weekend",
				kind = "boost",
				boost = "coins",
				mult = 2,
				seconds = 48 * 3600,
				rep = "weekly",
				untilAt = START + 15 * 86400,
			},
			{ key = "rock", kind = "event", event = "comet", args = { zone = "amber" }, start = START + 10 },
			{ key = "news", kind = "announce", text = "Weekend", start = START + 10 },
		})
		local a, b = server(t, "A", doc), server(t, "B", doc, 1)
		local updated = doc
		for _, id in { "weekend", "rock", "news" } do
			updated = assert(Ops.cancel(updated, id, 41, START + 2))
		end
		for _, s in { a, b } do
			t.expect(#s.chips()).toBe(1)
			s.record = updated
			for _ = 1, 3 do
				s.ping({ Data = { t = "ops" } })
			end
			s.advance(4)
			t.expect(s.reads).toBe(2)
			t.expect(#s.chips()).toBe(0)
			s.advance(10)
			t.expect(#s.notifications).toBe(1)
			t.expect(s.Comets.current()).toBe(nil)
			t.expect(#s.query("state").results).toBe(0)
			s.advance(7 * 86400)
			t.expect(#s.chips()).toBe(0)
		end
	end)

	t.test("OPS-05 a held server resumes inside the dispatch window only, and ignores later replays", function()
		local doc = schedule({
			{ key = "rain", kind = "event", event = "weather", args = { id = "snowfall", seconds = 100 } },
			{ key = "news", kind = "announce", text = "Snow" },
			{
				key = "lights",
				kind = "event",
				event = "aurora",
				args = { seconds = 180 },
				override = true,
				start = START + 5,
			},
		})
		local early = server(t, "A", doc, 0, true)
		early.advance(4)
		t.expect(#early.query("state").results).toBe(0)
		early.pause = false
		early.refresh()
		early.LiveOps.step()
		t.expect(early.Weather.current()).toBe("snowfall")
		t.expect(early.Weather.endsAt()).toBe(START + 104)
		early.advance(1)
		t.expect(early.Weather.current()).toBe("aurora")
		t.expect(early.Weather.endsAt()).toBe(START + 185)
		early.LiveOps.reconcile()
		t.expect(#early.notifications).toBe(1)
		t.expect(#early.query("state").results).toBe(3)
		local late = server(t, "B", doc, 120)
		t.expect(#late.notifications).toBe(0)
		t.expect(result(late, "rain")).toBe(nil)
		t.expect(result(late, "lights").ok).toBe(true)
		local last = server(t, "C", doc, 125)
		t.expect(#last.query("state").results).toBe(0)
	end)

	t.test("OPS-03 a missed cancellation is picked up after a store outage and an older poll cannot undo it", function()
		local day = 86400
		local doc = schedule({
			{
				key = "weekend",
				kind = "boost",
				boost = "coins",
				mult = 2,
				seconds = 2 * day,
				rep = "weekly",
				untilAt = START + 15 * day,
			},
		})
		local a = server(t, "A", doc)
		a.advance(2 * day)
		t.expect(#a.chips()).toBe(0)
		a.advance(5 * day)
		local b = server(t, "B", doc, 7 * day)
		local cancelled = assert(Ops.cancel(doc, "weekend", 41, a.clock))
		for _, s in { a, b } do
			t.expect(#s.chips()).toBe(1)
			s.outage = true
			s.record = cancelled
			t.expect(s.LiveOps.reconcile()).toBe(false)
			t.expect(#s.chips()).toBe(1)
			s.outage = false
			t.expect(s.LiveOps.reconcile()).toBe(true)
			t.expect(#s.chips()).toBe(0)
			s.record = doc
			t.expect(s.LiveOps.reconcile()).toBe(false)
			t.expect(s.warning).toBe("[LiveOps] stale live-ops revision")
			s.advance(7 * day)
			t.expect(#s.chips()).toBe(0)
		end
	end)

	t.test("OPS-05 heartbeat reports starts, refusals, pause and offer samples until shutdown", function()
		local doc = schedule({
			{ key = "land", kind = "event", event = "comet", args = { zone = "birch" } },
			{
				key = "repeat",
				kind = "event",
				event = "starfall",
				args = { zone = "amber" },
				override = true,
				start = START + 1,
			},
		})
		local s = server(t, "east", doc, 0, false, true)
		local function sample()
			local ok, delay = coroutine.resume(s.heartbeatThread)
			assert(ok, tostring(delay))
			t.expect(delay).toBe(30)
			t.expect(s.sample.key).toBe("east")
			t.expect(s.sample.ttl).toBe(90)
			return s.sample.data
		end
		s.offer = require(Shared.Config.Vouchers).list[1].key
		s.advance(1)
		local data = sample()
		t.expect(data.p).toBe(3)
		t.expect(data.held).toBe(false)
		t.expect(data.offers["1"][s.offer]).toBe(2)
		t.expect(data.offers["2"]).toEqual({})
		t.expect(data.ops[1].id).toBe("land")
		t.expect(data.ops[1].ok).toBe(true)
		t.expect(data.ops[2].id).toBe("repeat")
		t.expect(data.ops[2].why).toBe("a comet is out")
		s.pause = true
		s.refresh()
		s.offer = nil
		s.advance(30)
		local held = sample()
		t.expect(held.paused and held.held).toBe(true)
		t.expect(held.offers["1"]).toEqual({})
		s.close()
		t.expect(s.removed).toBe("east")
	end)
end
