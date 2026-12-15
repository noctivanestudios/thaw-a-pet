--!strict
local Data = game:GetService("ServerScriptService").Server.Data
local C = require(Data.AdminCommands) :: any
local G = require(Data.AdminGate) :: any
local R = require(Data.Rbac) :: any

-- Load the console's actual Writer and Locked.register, and start the game's
-- LiveOps and Bans consumers against the same memory ports. Logical waits
-- yield back to the test, including both production polling loops.
local function console(t: any): any
	local ok, fs = pcall(function()
		return (require :: any)("@lune/fs")
	end)
	if not ok then
		t.skip("console and game ports run together only offline")
	end
	local luau = (require :: any)("@lune/luau")
	local sss: any = game:GetService("ServerScriptService")
	local rs: any = game:GetService("ReplicatedStorage")
	local admin, sys = sss.Admin, sss.Server.Systems
	local store = (require :: any)(sss.GameData.StorePort)
	local function noop() end
	local w: any = { now = os.time(), serial = 0, delivered = true, kicks = 0, delays = {}, warnings = {} }
	local jobs: { any } = {}
	local function resume(co: thread, ...: any)
		local success, seconds = coroutine.resume(co, ...)
		assert(success, tostring(seconds))
		if coroutine.status(co) ~= "dead" then
			assert(type(seconds) == "number" and seconds > 0, "unexpected yield")
			table.insert(jobs, { co = co, at = w.now + seconds })
		end
	end
	w.advance = function(seconds: number)
		for _ = 1, seconds do
			w.now += 1
			for i = #jobs, 1, -1 do
				if jobs[i].at <= w.now then
					local job: any = table.remove(jobs, i)
					resume(job.co)
				end
			end
		end
	end
	local function now()
		return w.now
	end
	local players: any = { PlayerAdded = { Connect = noop } }
	local subject: any = {
		UserId = 42,
		Parent = players,
		Kick = function()
			w.kicks += 1
		end,
	}
	players.GetPlayers = function()
		return { subject }
	end
	players.GetPlayerByUserId = function(_: any, id: number)
		return if id == 42 then subject else nil
	end
	local services: any = {
		Players = players,
		ReplicatedStorage = rs,
		ServerScriptService = sss,
		HttpService = {
			GenerateGUID = function()
				w.serial += 1
				return "offline-" .. w.serial
			end,
		},
		ConfigService = {
			GetConfigAsync = function()
				return {
					GetValue = function()
						return false
					end,
					UpdateAvailable = { Connect = noop },
				}
			end,
		},
		MessagingService = {
			SubscribeAsync = function(_: any, topic: string, callback: any)
				assert(topic == "offline", "wrong channel")
				w.receive = callback
			end,
		},
	}
	local deps: { [any]: any } = {
		[admin.Channels] = { MOCK = true },
		[admin.Config] = { LOCK_WAIT = 1 },
		[admin.Reader] = { view = noop, sessionOf = noop },
		[sss.Server.Data.PlayerData] = { USE_MOCK = true, NAMES = { topic = "offline" } },
		[sys.Perks] = { setLiveProvider = noop, liveChanged = noop },
		[sys.Sync] = { addProvider = noop, markAllDirty = noop },
		[sys.Journal] = { log = noop },
		[sys.QA] = { register = noop },
		[sys.EconomyGuard] = {},
		[sys.KillSwitch] = {},
		[rs.Shared.Net] = {
			event = function()
				return { FireAllClients = noop }
			end,
		},
	}
	local function load(node: any): any
		local m = luau.load(fs.readFile(node._file), {
			debugName = node._file,
			environment = {
				script = node,
				Enum = Enum,
				os = { time = now, clock = now },
				warn = function(reason: string)
					table.insert(w.warnings, reason)
				end,
				Random = {
					new = function()
						return {
							NextNumber = function(_: any, _: number, hi: number)
								return hi
							end,
						}
					end,
				},
				game = {
					JobId = "offline-admin",
					PlaceVersion = 47,
					GetService = function(_: any, key: string)
						return services[key] or {}
					end,
				},
				task = {
					spawn = function(fn: any, ...: any)
						resume(coroutine.create(fn), ...)
					end,
					wait = coroutine.yield,
					delay = function(seconds: number, fn: any)
						table.insert(w.delays, seconds)
						table.insert(jobs, { co = coroutine.create(fn), at = w.now + seconds })
					end,
				},
				require = function(dep: any)
					return deps[dep] or (require :: any)(dep)
				end,
			},
		})()
		deps[node] = m
		return m
	end
	load(sss.GameData.AdminAudit)
	w.writer = load(admin.Writer)
	local ch: any =
		{ id = "dev", admin = store.memory("audit"), bans = store.memory("bans"), liveOps = store.memory("ops") }
	w.ch = ch
	deps[admin.Channels].get = function(id: string)
		assert(id == ch.id, "unexpected channel")
		return ch
	end
	w.staff = load(admin.Staff)
	w.actor = { userId = 5, name = "Fixture", channel = "dev" }
	w.names = {}
	for name in string.gmatch(fs.readFile(admin.Writer._file), "kinds%.(%w+)%s*=") do
		assert(not w.names[name], "duplicate Writer kind " .. name)
		w.names[name] = true
	end
	local register = w.writer.register
	w.writer.register = function(name: string, kind: any)
		assert(not w.names[name] and not w.writer.kind(name), "duplicate registration " .. name)
		w.names[name] = true
		register(name, kind)
	end
	load(admin.Locked).register()
	w.ops = load(sys.LiveOps)
	w.ops.setPort(ch.liveOps)
	w.ops.start()
	local bans = load(sys.Bans)
	bans.setPort(ch.bans)
	bans.start()
	ch.publish = function(m: any)
		local port = if m.t == "ban" then ch.bans else ch.liveOps
		assert(next(port.dump()) ~= nil, "empty durable record at ping")
		if w.delivered then
			w.receive({ Data = m })
		end
		return w.delivered
	end
	w.write = function(name: string, args: any)
		local kind = w.writer.kind(name)
		local payload, _, why = kind.preview(w.actor, ch, args)
		assert(payload, tostring(why))
		return kind.commit(w.actor, ch, payload, "filtered reason")
	end
	return w
end

return function(t: any)
	t.test("RBAC-02 the actual Writer and Locked registrations agree with the console gate", function()
		local w = console(t)
		for name in w.names do
			assert(G.WRITES[name], "ungated write " .. name)
		end
		for name in G.WRITES do
			local kind = w.writer.kind(name)
			assert(w.names[name] and kind, "unregistered write " .. name)
			t.expect(type(kind.preview)).toBe("function")
			t.expect(type(kind.commit)).toBe("function")
		end
		for name in G.READS do
			if name ~= "commit" and name ~= "preview" then
				assert(C.id(name, nil, {}), "missing read permission " .. name)
			end
		end
	end)
	t.test("RBAC-02 the console audit adapter reports both partial and feed-only queue failures", function()
		local w = console(t)
		local payloads: { any } = { { target = 42 }, {} }
		for index, args in payloads do
			local kind = if index == 1 then "ban" else "opAdd"
			w.ch.admin.failNext(1)
			local id = "operation-" .. index
			t.expect(w.staff.audit(w.actor, id, kind, args, "queued", nil, "filtered reason")).toBe(false)
			t.expect(#w.warnings).toBe(index)
			t.expect(w.staff.audit(w.actor, id, kind, args, "queued", nil, "filtered reason")).toBe(true)
		end
		local stored = w.ch.admin.dump()
		t.expect(#stored.A_42.e).toBe(1)
		t.expect(#stored.feed.e).toBe(2)
		t.expect(stored.A_42.e[1].id).toBe(stored.feed.e[1].id)
	end)
	t.test("RBAC-02 immediate minimum boost starts at confirmation and survives a lost ping", function()
		for _, delivered in { true, false } do
			local w = console(t)
			w.delivered = delivered
			local kind = w.writer.kind("opAdd")
			local args = { kind = "boost", boost = "coins", mult = 1.5, seconds = 60 }
			local p = assert(kind.preview(w.actor, w.ch, args))
			w.advance(90)
			local result, why = kind.commit(w.actor, w.ch, p, "filtered reason")
			assert(result, tostring(why))
			w.advance(if delivered then 3 else 45)
			local boost = assert(w.ops.active().coins, "minimum boost expired before delivery")
			t.expect(boost.endsAt).toBe(w.now + (if delivered then 57 else 15))
			w.advance(boost.endsAt - w.now)
			t.expect(w.ops.active().coins).toBe(nil)
		end
	end)
	t.test("RBAC-02 an explicit expired schedule is refused and never moved to now", function()
		local w = console(t)
		local kind = w.writer.kind("opAdd")
		local args = { kind = "boost", boost = "coins", mult = 1.5, seconds = 60, start = w.now + 1 }
		local p = assert(kind.preview(w.actor, w.ch, args))
		w.advance(61)
		local result = kind.commit(w.actor, w.ch, p, "filtered reason")
		t.expect(result).toBe(nil)
		t.expect(next(w.ch.liveOps.dump())).toBe(nil)
	end)
	t.test("RBAC-02 console ban and boost reach game listeners with and without delivery", function()
		for _, delivered in { true, false } do
			local w = console(t)
			w.delivered = delivered
			t.expect(w.write("ban", { target = 42, seconds = 3600 }).pinged).toBe(delivered)
			t.expect(w.kicks).toBe(if delivered then 1 else 0)
			local result = w.write("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = 180 })
			t.expect(result.pinged).toBe(delivered)
			t.expect(w.ops.active().coins).toBe(nil)
			if delivered then
				t.expect(w.delays[1]).toBe(3)
				w.advance(3)
			else
				w.advance(19)
				t.expect(w.kicks).toBe(0)
				w.advance(1)
				t.expect(w.kicks).toBe(1)
				w.advance(24)
				t.expect(w.ops.active().coins).toBe(nil)
				w.advance(1)
			end
			t.expect(w.ops.active().coins.mult).toBe(1.5)
			t.expect(#w.warnings).toBe(0)
			local log = w.ch.admin.dump().feed.e
			t.expect(#log).toBe(2)
			for _, row in log do
				t.expect(row.via).toBe("place")
				t.expect(row.job).toBe("offline-admin")
				t.expect(row.placeVersion).toBe(47)
				t.expect(row.reason).toBe("filtered reason")
			end
		end
	end)
	t.test("RBAC-03 a local switch cannot undo a global or other server pause", function()
		local kill = require(game:GetService("ReplicatedStorage").Shared.Logic.KillLogic) :: any
		for _, scope in { "all", "another-job" } do
			local record =
				kill.apply(nil, { id = "trade", on = true, scope = scope, reason = "initial pause", by = 3 }, 1)
			for _, on in { true, false } do
				local changed, why = kill.apply(
					record,
					{ id = "trade", on = on, scope = "current-job", by = 3, reason = "local update" },
					2
				)
				t.expect(changed == nil and why == "active switch has a different scope").toBe(true)
				t.expect(kill.effective(record, {}, 2, "another-job").trade).toBe(true)
			end
		end
	end)
	t.test("RBAC-02 all console writers resolve and staff lists contain distinct allowed names", function()
		local registered = {}
		for kind in G.WRITES do
			local cmd = C.id("preview", kind, { seconds = 60 })
			t.expect(cmd ~= nil).toBe(true)
			t.expect(C.id("commit", kind, { seconds = 60 })).toBe(cmd)
			registered[cmd] = true
		end
		t.expect(registered.rollback and registered.staff and registered.kill).toBe(true)
		for i, role in { "Helper", "Moderator", "Admin", "Owner" } do
			local seen = {}
			for _, row in C.list(role, 1) do
				t.expect(not seen[row.id] and R.can(role, "game", row.id, 1, 2, nil)).toBe(true)
				seen[row.id] = true
			end
			t.expect(seen.kick == true).toBe(i >= 2)
			t.expect(seen.kill == true).toBe(i >= 3)
			t.expect(seen.permanent == nil and seen.unban == nil and seen.act == nil).toBe(true)
		end
	end)
	t.test("RBAC-02 duration boundaries, local scope and normalized targets", function()
		local function cmd(kind: string, x: string): any
			return C.parse(kind, 123, { value = x }, "visible reason", 2, "instance-123", 100)
		end
		t.expect(cmd("shortBan", "1440").seconds).toBe(86400)
		t.expect(cmd("longBan", "43200").seconds).toBe(30 * 86400)
		for _, x in { "0", "-1", "0.5", "1e2", "1441", "nan", "" } do
			t.expect(cmd("shortBan", x) == nil).toBe(true)
		end
		t.expect(cmd("longBan", "43201") == nil).toBe(true)
		t.expect(cmd("freeze", "-account").act.on).toBe(false)
		t.expect(cmd("freeze", "+pet1").act.uid).toBe("pet1")
		t.expect(cmd("killLocal", "+trade").change.scope).toBe("instance-123")
		t.expect(cmd("kill", "-trade").change.scope).toBe("all")
		t.expect(cmd("kill", "-bogus") == nil).toBe(true)
		t.expect(C.id("commit", "ban", { seconds = 0 })).toBe("permanent")
		t.expect(C.id("commit", "act", { act = { k = "freeze" } })).toBe("freeze")
		t.expect(C.id("commit", "staff", { role = "Admin" })).toBe("grantAdmin")
		local rec = R.empty()
		rec.members["3"] = { r = "Admin" }
		t.expect((C.check(rec, 2, "Admin", "revert", { parties = { 123, 3 } }))).toBe(false)
		t.expect((C.check(rec, 2, "Owner", "revert", { parties = { 2, 3 } }))).toBe(false)
	end)
end
