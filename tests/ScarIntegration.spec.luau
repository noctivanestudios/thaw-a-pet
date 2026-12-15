--!strict
-- SCAR-02/05/07 and ZON-09. Offline only. Load tracked modules in isolated
-- environments with simulated service boundaries. Run with Lune run_specs.
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = game:GetService("ServerScriptService").Server
local Systems = Server.Systems
local HL = require(Shared.HeartwoodLayout)
local IceLogic = require(Shared.Logic.IceLogic) :: any
local Spawns = require(Shared.Logic.IceSpawnLogic) :: any
local Rare = require(Shared.Logic.RareLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local Trace = require(Shared.Config.Trace)
local Hand = require(script.Parent.TraceHand) :: any
local Focus = require(Shared.Logic.FocusFrame)
local Pets = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes)
local Rays = require(Shared.Logic.SunGateLogic)
local Titles = require(Shared.Config.Titles) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local function noop() end
local function signal()
	local s: any = {}
	function s:Connect(fn: any)
		self.fire = fn
	end
	s.Once = s.Connect
	return s
end

local function sandbox(t: any): any
	if type(script) ~= "table" then
		t.skip("requires offline Lune module loader")
	end
	local luau = (require :: any)("@lune/luau")
	local fs = (require :: any)("@lune/fs")
	local f: any = {
		clock = 0,
		players = {},
		tags = {},
		added = {},
		removed = {},
		ports = {},
		events = {},
		studio = false,
		attrs = {},
		threads = {},
		delayed = {},
	}
	local function now(): number
		return f.clock
	end
	local function getSignal(map: any, k: string)
		if not map[k] then
			map[k] = signal()
		end
		return map[k]
	end
	local services: any = {
		ReplicatedStorage = game:GetService("ReplicatedStorage"),
		Players = {
			GetPlayers = function()
				return f.players
			end,
			PlayerRemoving = signal(),
			PlayerAdded = signal(),
			GetPlayerByUserId = function(_: any, id: number)
				return f.players[id]
			end,
		},
		Workspace = {
			GetServerTimeNow = now,
			GetAttribute = function(_: any, key: string)
				return f.attrs[key]
			end,
			SetAttribute = function(_: any, key: string, value: any)
				f.attrs[key] = value
			end,
		},
		RunService = {
			Heartbeat = signal(),
			IsStudio = function()
				return f.studio
			end,
		},
		CollectionService = {
			GetTagged = function(_: any, k: string)
				return f.tags[k] or {}
			end,
			GetInstanceAddedSignal = function(_: any, k: string)
				return getSignal(f.added, k)
			end,
			GetInstanceRemovedSignal = function(_: any, k: string)
				return getSignal(f.removed, k)
			end,
		},
	}
	f.services = services
	local function resume(thread: thread, ...: any)
		local ok, v = coroutine.resume(thread, ...)
		assert(ok, tostring(v))
		return v
	end
	f.resume = resume
	local env: any = {
		game = {
			GetService = function(_: any, k: string)
				return assert(services[k], k)
			end,
		},
		os = { clock = now, time = now },
		task = {
			wait = coroutine.yield,
			spawn = function(fn: any, ...: any)
				local thread = coroutine.create(fn)
				table.insert(f.threads, thread)
				resume(thread, ...)
			end,
			delay = function(_: number, fn: any)
				table.insert(f.delayed, fn)
			end,
		},
		CFrame = CFrame,
		Color3 = Color3,
		Vector3 = Vector3,
		Random = Random,
		Enum = Enum,
		require = function(n: any)
			if f.ports[n] then
				return f.ports[n]
			end
			assert(n.Parent == Shared or n.Parent.Parent == Shared, n.Name)
			return (require :: any)(n)
		end,
	}
	f.env = env
	function f.load(n: any, path: string): any
		local scope = table.clone(env)
		scope.script = n
		local module = luau.load(fs.readFile(path), { debugName = path, environment = scope })()
		f.ports[n] = module
		return module
	end
	f.ports[Server.Analytics] = {
		custom = function(p: any, name: string, value: any, fields: any)
			table.insert(f.events, { p = p, name = name, value = value, fields = fields })
		end,
	}
	return f
end

local function actor(id: number): any
	local root: any = {
		Position = Vector3.new(0, 3, 0),
		Size = Vector3.new(2, 2, 1),
		AssemblyLinearVelocity = Vector3.zero,
		IsA = function(_: any, c: string)
			return c == "BasePart"
		end,
	}
	local h: any = { RigType = Enum.HumanoidRigType.R15, HipHeight = 2, Health = 100, WalkSpeed = 16, Died = signal() }
	local c: any = {
		FindFirstChild = function(_: any, k: string)
			return if k == "HumanoidRootPart" then root else nil
		end,
		FindFirstChildOfClass = function(_: any, k: string)
			return if k == "Humanoid" then h else nil
		end,
		GetAttribute = function(self: any, k: string)
			return self[k]
		end,
		SetAttribute = function(self: any, k: string, v: any)
			self[k] = v
		end,
	}
	return {
		UserId = id,
		Name = "Tester",
		DisplayName = "Tester",
		Character = c,
		CharacterRemoving = signal(),
		root = root,
		h = h,
	}
end

local function hazards(t: any): any
	local f = sandbox(t)
	local function box(x: number)
		return {
			CFrame = CFrame.new(x, 0, 0),
			Size = Vector3.new(4, 0.5, 4),
			Name = "Bank1",
			IsA = function(_: any, k: string)
				return k == "BasePart"
			end,
		}
	end
	local marker: any = box(0)
	marker.IsDescendantOf = function(_: any, root: any)
		return root == f.services.Workspace
	end
	marker.GetAttribute = function()
		return "moltenPool"
	end
	marker.FindFirstAncestorWhichIsA = function()
		return {
			GetAttribute = function()
				return "sanctum"
			end,
		}
	end
	marker.Parent = {
		Parent = {
			FindFirstChild = function()
				return {
					GetChildren = function()
						return { box(4) }
					end,
				}
			end,
		},
	}
	f.tags.HazardPool = { marker }
	f.ports[Systems.QA] = {
		register = function(_: any, _help: any, fn: any)
			f.qa = fn
		end,
		allowed = function(studio: boolean, uid: number)
			return studio and uid == 1
		end,
	}
	f.ports[Systems.Ragdoll] = {
		fall = function(_: any, _duration: any, lethal: boolean)
			if lethal then
				f.falls += 1
			end
		end,
	}
	f.falls = 0
	local hearts = f.load(Systems.Hearts, "src/server/Systems/Hearts.luau")
	local hazard = f.load(Systems.Hazards, "src/server/Systems/Hazards.luau")
	f.hearts = hearts
	f.hazard = hazard
	function f.bind(p: any)
		hearts.bind(p.Character, p.h)
	end
	function f.add(id: number)
		local p = actor(id)
		f.players[id] = p
		f.bind(p)
		return p
	end
	function f.advance(dt: number)
		f.clock += dt
		f.services.RunService.Heartbeat.fire(dt)
	end
	f.add(1)
	hazard.start()
	return f
end

-- Use Ice.start and its actual Guard callbacks. The fixture supplies empty space around
-- the field. HeartwoodWorld.spec covers the built obstructions and wall geometry.
local function fieldServer(t: any)
	local f = sandbox(t)
	local service = f.services
	local ws = service.Workspace
	local function empty()
		return {}
	end
	local serial = 0
	service.HttpService = {
		GenerateGUID = function()
			serial += 1
			return tostring(serial)
		end,
	}
	ws.WaitForChild = empty
	ws.GetPartBoundsInBox = empty
	ws.Raycast = noop
	service.CollectionService.AddTag = noop
	local function new()
		return setmetatable({
			attrs = {},
			SetAttribute = function(self: any, k: string, v: any)
				self.attrs[k] = v
			end,
			GetAttribute = function(self: any, k: string)
				return self.attrs[k]
			end,
			Destroy = noop,
		}, {
			__index = function(self: any, k: string)
				if k == "Position" then
					return self.CFrame.Position
				end
				return nil
			end,
		})
	end
	-- Only the inner field is installed. Suppress the eight expected missing-field
	-- warnings. Any other warning makes this simulation fail.
	f.env.warn = function(msg: string)
		assert(string.match(msg, "^%[Ice%] zone %w+ has no IceField %(rebuild the world%)$"), msg)
	end
	f.env.Instance = { new = new }
	f.env.OverlapParams = { new = empty }
	f.env.RaycastParams = { new = empty }
	local ports = f.ports
	ports[Shared.Net] = {
		event = function()
			return { FireClient = noop }
		end,
	}
	ports[Server.Net.Validate] = require(Server.Net.Validate)
	ports[Server.Net.Contracts] = require(Server.Net.Contracts)
	ports[Server.Net.Guard] = {
		on = function(k: string, fn: any)
			f[k] = fn
		end,
		onReject = noop,
	}
	ports[Server.Data.PlayerData] = {
		get = function()
			return f.profile
		end,
	}
	ports[Server.Analytics].funnel = noop
	ports[Systems.Perks] = {
		get = empty,
		hasAbility = function()
			return f.twin
		end,
	}
	ports[Systems.Pets] = {}
	ports[Systems.Exhibit] = {}
	ports[Systems.Rewards] = {}
	ports[Systems.Movement] = {
		onReturned = noop,
		check = function()
			return true
		end,
	}
	ports[Systems.Heat] = {
		of = function()
			return f.heat
		end,
	}
	ports[Systems.BeamRelay] = { publish = noop }
	ports[Systems.Sync] = { addProvider = noop, markAllDirty = noop }
	ports[Systems.Vents] = {
		loadVents = noop,
		placed = noop,
		flags = function(v: any)
			return v
		end,
	}
	ports[Systems.Power] = {
		allowed = function()
			return true
		end,
		beamTime = noop,
		get = function()
			return require(Shared.Logic.PowerLogic).DEFAULT
		end,
	}
	f.load(Shared.Logic.SpeciesConditions, "src/shared/Logic/SpeciesConditions.luau")
	for _, key in { "Weather", "RareRest", "Overheat", "Ice" } do
		f[key] = f.load((Systems :: any)[key], `src/server/Systems/{key}.luau`)
	end
	local attrs = Spawns.toAttributes({
		biome = HL.ZONE,
		origin = HL.CENTRE,
		halfX = HL.WIDTH / 2,
		halfZ = HL.LENGTH / 2,
		path = { HL.CENTRE + Vector3.new(0, 0, 170), HL.CENTRE - Vector3.new(0, 0, 170) },
		pathWidth = 10,
		landmark = HL.TREE,
		landmarkRadius = HL.ROOT_REACH,
	})
	f.tags[HL.FIELD_TAG] =
		{ {
			Parent = { FindFirstChild = noop },
			GetAttributes = function()
				return attrs
			end,
		} }
	-- Observe the arguments from Ice.start and its subsequent refill loop.
	-- All prize decisions still go through the production roll.
	local draw = f.RareRest.roll
	f.fieldRolls = {}
	f.RareRest.roll = function(zone: string, class: string, rng: any, first: boolean?, comet: any, area: string?)
		table.insert(f.fieldRolls, { zone = zone, area = area, first = first == true })
		return draw(zone, class, rng, first, comet, area)
	end
	f.Ice.start()
	return f
end

return function(t: any)
	t.test(
		"SCAR-07 pool and bank share exposure, death fires once per character, a respawn resets the timer",
		function()
			local f = hazards(t)
			local p = f.players[1]
			local q = f.add(2)
			f.services.Players.PlayerAdded.fire(q)
			q.h.RigType = Enum.HumanoidRigType.R6
			q.h.HipHeight = 0
			q.root.Position = Vector3.new(4, 3, 0)
			t.expect(f.qa(1, "immune")).toBe(nil)
			f.advance(8)
			t.expect(p.Character.Hearts).toBe(3)
			f.advance(0.5)
			t.expect(q.Character.Hearts).toBe(3)
			f.advance(0.25)
			t.expect(q.Character.Hearts).toBe(2)
			t.expect(p.Character.Hearts).toBe(2)
			p.root.Position = q.root.Position
			q.root.Position = Vector3.new(10, 3, 0)
			for _ = 1, 16 do
				f.advance(0.25)
			end
			t.expect(p.Character.Hearts).toBe(1)
			t.expect(#f.events).toBe(0)
			f.advance(0.25)
			t.expect(p.Character.Hearts).toBe(0)
			t.expect(p.h.Health).toBe(0)
			p.h.Died.fire()
			f.advance(0.25)
			t.expect(f.falls).toBe(1)
			t.expect(#f.events).toBe(1)
			t.expect(f.events[1].name).toBe("HazardDeath")
			t.expect(f.events[1].fields).toEqual({ "moltenPool", "sanctum" })
			t.expect(f.events[1].p).toBe(p)
			p.CharacterRemoving.fire(p.Character)
			local fresh = actor(1)
			p.Character, p.h, p.root = fresh.Character, fresh.h, fresh.root
			f.bind(p)
			f.advance(0.25)
			t.expect(f.hazard.state(p).inside).toBe(0)
			f.advance(0.5)
			t.expect(p.Character.Hearts).toBe(3)
			f.advance(0.25)
			t.expect(p.Character.Hearts).toBe(2)
			f.advance(1)
			f.advance(1)
			f.advance(0.5)
			t.expect(q.Character.Hearts).toBe(3)
			t.expect(#f.events).toBe(1)
		end
	)

	t.test(
		"SCAR-07 immunity requires both Studio and a permitted user, hops and hitches respect the burn clock",
		function()
			local f = hazards(t)
			local p = f.players[1]
			local q = f.add(2)
			f.studio = true
			t.expect(f.qa(1, "immune").immune).toBe(true)
			t.expect(f.qa(2, "immune")).toBe(nil)
			f.advance(1)
			f.advance(1)
			t.expect(p.Character.Hearts).toBe(3)
			t.expect(q.Character.Hearts).toBe(2)
			f.advance(10)
			t.expect(f.hazard.state(q).inside).toBe(2)
			q.root.Position = Vector3.new(7, 3, 0)
			f.advance(0.75)
			q.root.Position = Vector3.new(0, 3, 0)
			f.advance(0.25)
			t.expect(f.hazard.state(q).inside).toBe(2.25)
			q.root.Position = Vector3.new(7, 3, 0)
			f.advance(1)
			t.expect(f.hazard.state(q).inside).toBe(0)
			t.expect(f.qa(1, "normal").immune).toBe(false)
			f.advance(0.25)
			t.expect(p.Character.Hearts).toBe(2)
			t.expect(q.Character.Hearts).toBe(2)
		end
	)

	t.test(
		"SCAR-05 all 16 inner field slots use Scar rolls and share the comet and outer-field rare cooldown",
		function()
			local f = fieldServer(t)
			local rr = f.RareRest
			local report = rr.firstFill()
			t.expect(report.inner).toBe(nil)
			t.expect(report.sanctum.n).toBe(16)
			t.expect(report.sanctum.rare).toBe(0)
			t.expect(#f.fieldRolls).toBe(16)
			for _, draw in f.fieldRolls do
				t.expect(draw).toEqual({ zone = "sanctum", area = "inner", first = true })
			end
			local slots = {}
			for _, b in f.Ice.all() do
				t.expect(b.biome).toBe("sanctum")
				t.expect(HL.fieldSpot(b.part.Position)).toBe(true)
				slots[b.spawnKey] = b
			end
			for k = 1, 16 do
				t.expect(slots[`inner#{k}`] ~= nil).toBe(true)
			end
			local first = slots["inner#1"]
			f.Ice.remove(first)
			rr.qa("open", "sanctum")
			t.expect(rr.qa("roll", "sanctum").forced).toBe("legendary")
			f.clock = 1
			f.resume(f.threads[1])
			t.expect(#f.fieldRolls).toBe(17)
			t.expect(f.fieldRolls[17]).toEqual({ zone = "sanctum", area = "inner", first = false })
			local refilled = nil
			for _, b in f.Ice.all() do
				if b.spawnKey == "inner#1" then
					refilled = b
				end
			end
			assert(refilled, "inner#1 did not refill")
			t.expect(refilled.roll.rarity).toBe("legendary")
			t.expect(rr.isOpen("sanctum", "legendary")).toBe(false)
			local rng = Random.new(153)
			local function rested()
				for _ = 1, 100 do
					for _, r in
						{
							rr.roll("sanctum", "large", rng),
							rr.roll("sanctum", "titan", rng, nil, { starfall = true }),
							rr.roll("sanctum", "large", rng, nil, nil, "inner"),
						}
					do
						t.expect(Rare.isRare(r.rarity)).toBe(false)
					end
				end
			end
			rested()
			f.clock += Rare.SHARED[1] * 60 - 0.01
			rested()
			f.clock = 1 + Rare.SHARED[2] * 60
			t.expect(rr.isOpen("sanctum", "legendary")).toBe(true)
		end
	)

	t.test("ZON-09 the server rejects an unlit report without granting a prize and accepts a lit report", function()
		local f = fieldServer(t)
		local p = actor(1)
		local ice = f.Ice
		f.profile = { beam = 1, zones = {} }
		f.twin = false
		local roll = IceLogic.rollClass("sanctum", "large", Random.new(9205), 0)
		local b = ice.spawnBlock("sanctum", "biome", roll, CFrame.new(0, 0, -7), "sanctum#1", nil)
		f.heat = b.heat
		b.seed = 113425076
		b.layout = IceLogic.layout(roll.rarity, b.seed, b.cls, b.biome, { 3, 3 })
		local face = Focus.pickFace(b.part.CFrame, b.part.Size, p.root.Position)
		local denied, why = f.TraceBegin(p, b.id, face)
		t.expect(denied).toBe(false)
		t.expect(why).toBe("locked zone")
		f.profile.zones.sanctum = true
		t.expect((f.TraceBegin(p, b.id, face))).toBe(true)
		local m = b.melt
		t.expect(m.lit).toBe(1)
		t.expect(#m.layers[1] >= 2).toBe(true)
		local function report(k: number)
			local u, v = Hand.at(m, 1, k, m.layers[1][k].length / 2)
			local flat = { u, v, Trace.START }
			for _ = 1, 8 do
				table.insert(flat, u)
				table.insert(flat, v)
				table.insert(flat, 0.05)
			end
			f.clock += 0.6
			return f.TraceUpdate(p, b.id, b.seq + 1, 1, m.contact, flat, nil)
		end
		local ok, reason = report(2)
		t.expect(ok).toBe(false)
		t.expect(reason).toBe("rite")
		t.expect(TraceLogic.progress(m)).toBe(0)
		t.expect(b.cracked).toBe(false)
		t.expect(b.prize).toBe(nil)
		t.expect((report(1))).toBe(true)
		t.expect(TraceLogic.progress(m) > 0).toBe(true)
	end)

	t.test("SCAR-05 each Heartwood-exclusive candidate stays inside the field, even during an aurora", function()
		local f = fieldServer(t)
		local rr = f.RareRest
		local ids = { "radiant_sentinel", "gildhorn_stag", "lumenbark_bear", "wandering_bellshrine" }
		local exclusive = {}
		for _, id in ids do
			exclusive[id] = true
		end
		-- Direct the first weighted draw to the middle of the desired tier,
		-- and the first species draw to that candidate. Leave replacement rolls real.
		local function directed(cls: string, tier: string, index: number)
			local total, before = 0, 0
			local weights = IceLogic.classWeights("sanctum", cls)
			for k, w in weights do
				total += w
				if k < tier then
					before += w
				end
			end
			local first = true
			local pick = true
			local rng = Random.new(147)
			return {
				NextNumber = function(_: any, ...: number)
					if first then
						first = false
						return (before + weights[tier] / 2) / total
					end
					return rng:NextNumber(...)
				end,
				NextInteger = function(_: any, lo: number, hi: number)
					if pick then
						pick = false
						return index
					end
					return rng:NextInteger(lo, hi)
				end,
			}
		end
		for _, id in ids do
			local tier = Pets.byId[id].rarity
			local seen = false
			for _, cls in { "large", "titan", "core" } do
				if not IceLogic.classWeights("sanctum", cls)[tier] then
					continue
				end
				for index, sp in IceLogic.allowed("sanctum", tier, cls) do
					if sp.id ~= id then
						continue
					end
					seen = true
					for _, weather in { "snowfall", "aurora" } do
						t.expect((f.Weather.set(weather, 180))).toBe(true)
						rr.qa("open", "sanctum")
						local r = rr.roll("sanctum", cls, directed(cls, tier, index), false, nil, "inner")
						t.expect(r.sp).toBe(id)
						rr.qa("open", "sanctum")
						local outside = rr.roll("sanctum", cls, directed(cls, tier, index))
						t.expect(exclusive[outside.sp]).toBe(nil)
					end
				end
			end
			t.expect(seen).toBe(true)
		end
	end)

	t.test("SCAR-02 ZON-09 SCAR-07 each local album drives the shards through motion changes and stream-in", function()
		local function client()
			local f = sandbox(t)
			local profile, settings = {}, {}
			local state: any = { album = {} }
			f.state = state
			f.ports[profile] = {
				state = state,
				onChanged = function(fn: any)
					f.changed = fn
				end,
			}
			f.ports[settings] = {
				shown = function(k: string)
					assert(k == "lowFx", "unexpected setting")
					return f.low
				end,
			}
			local parent = { ProfileController = profile, SettingsController = settings }
			f.env.TweenInfo = { new = noop }
			f.services.GuiService = { ReducedMotionEnabled = false }
			f.services.TweenService = {
				Create = function(_: any, part: any, _info: any, goal: any)
					return {
						Play = function()
							part.CFrame = goal.CFrame
						end,
						Cancel = noop,
					}
				end,
			}
			local function shard(k: number): any
				return {
					SunRay = k,
					FloatAmp = 1,
					FloatPeriod = 6,
					FloatPhase = 0.2,
					CFrame = CFrame.new(k, 0, 0),
					Transparency = 0,
					IsA = function(_: any, name: string)
						return name == "BasePart"
					end,
					GetAttribute = function(self: any, key: string)
						return self[key]
					end,
				}
			end
			f.shard = shard
			f.parts = {}
			for k = 1, 8 do
				f.parts[k] = shard(k)
			end
			f.tags.SunRay = f.parts
			f.tags.HallowFloat = f.parts
			local sun = f.load({ Parent = parent }, "src/client/Controllers/SunGateController.luau")
			local floats = f.load({ Parent = parent }, "src/client/Controllers/HallowFloatController.luau")
			sun.init()
			sun.start({})
			floats.start({})
			function f.check(complete: { number }, y: number)
				local lit = sun.lit()
				for k, part in f.parts do
					local on = table.find(complete, k) ~= nil
					t.expect(lit[k]).toBe(on)
					t.expect(part.Material).toBe(if on then Enum.Material.Neon else Enum.Material.Foil)
					t.expect(part.Color).toBe(if on then Rays.LIT_COLOR else Rays.DIM_COLOR)
					t.expect(part.CFrame.Position.Y).toBe(y)
				end
				t.expect(TitleLogic.earned(state, Titles.byId.sunkeeper)).toBe(#complete == 8)
			end
			function f.complete(list: { number })
				for _, k in list do
					for _, sp in Pets.byBiome[Biomes.list[k].id] do
						state.album[sp.id] = { d = true, v = { base = true } }
					end
				end
				f.changed("state")
			end
			function f.poll()
				f.resume(f.threads[1])
				for _, callback in f.delayed do
					callback()
				end
				table.clear(f.delayed)
			end
			return f
		end
		local a, b = client(), client()
		a.check({}, 0)
		local three = { 1, 4, 7 }
		a.complete(three)
		a.low = true
		a.poll()
		a.check(three, 0)
		b.check({}, 0)
		a.low = false
		a.services.GuiService.ReducedMotionEnabled = true
		a.poll()
		a.check(three, 0)
		a.services.GuiService.ReducedMotionEnabled = false
		a.poll()
		a.check(three, 1)
		local old = a.parts[4]
		a.removed.HallowFloat.fire(old)
		local streamed = a.shard(4)
		a.parts[4] = streamed
		a.added.SunRay.fire(streamed)
		a.added.HallowFloat.fire(streamed)
		a.poll()
		a.check(three, 1)
		local all = { 1, 2, 3, 4, 5, 6, 7, 8 }
		a.complete(all)
		a.check(all, 1)
		b.check({}, 0)
		a.low = true
		a.poll()
		a.check(all, 0)
	end)

	t.test("ZON-09 Twin Beam and an eligible helper relight every server cursor on join and departure", function()
		local f = fieldServer(t)
		local p, q = actor(1), actor(2)
		f.profile = { beam = 1, zones = { sanctum = true }, settings = {} }
		f.twin = true
		local roll = IceLogic.rollClass("sanctum", "titan", Random.new(9009), 0)
		local b = f.Ice.spawnBlock("sanctum", "biome", roll, CFrame.new(0, 0, -10), "sanctum#1", nil)
		b.layout = IceLogic.layout(roll.rarity, b.seed, b.cls, b.biome, { 4, 4 })
		f.heat = b.heat
		local face = Focus.pickFace(b.part.CFrame, b.part.Size, p.root.Position)
		t.expect((f.TraceBegin(p, b.id, face))).toBe(true)
		t.expect(b.melt.lit).toBe(2)
		f.heat = 0
		local cold, why = f.TraceBegin(q, b.id, face)
		t.expect(cold).toBe(false)
		t.expect(why).toBe("heat")
		t.expect(b.melt.lit).toBe(2)
		f.heat = b.heat
		t.expect((f.TraceBegin(q, b.id, face))).toBe(true)
		t.expect(b.melt.lit).toBe(3)
		t.expect(b.helpers[q].melt.lit).toBe(3)
		f.Ice.playerLeft(q)
		t.expect(b.helpers[q]).toBe(nil)
		t.expect(b.melt.lit).toBe(2)
		t.expect(TraceLogic.progress(b.melt)).toBe(0)
	end)

	t.test("SCAR-07 a second source shares immunity with burns and danger postpones recovery", function()
		local f = hazards(t)
		local p = f.players[1]
		f.advance(0.25)
		t.expect(f.hearts.hit(p.Character)).toBe(true)
		f.advance(0.75)
		t.expect(p.Character.Hearts).toBe(2)
		t.expect(f.hearts.hit(p.Character)).toBe(false)
		p.root.Position = Vector3.new(8, 3, 0)
		f.advance(7.75)
		t.expect(p.Character.Hearts).toBe(2)
		f.hearts.danger(p.Character)
		f.advance(0.25)
		t.expect(p.Character.Hearts).toBe(2)
		f.advance(7.75)
		t.expect(p.Character.Hearts).toBe(3)
	end)
end
