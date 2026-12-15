--!strict
-- Lune-only. Real Writer, StaffAccess, LiveOps, EconomyGuard and Reader.
-- All service calls terminate inside this file. The mock JobIds select the heartbeat code.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local env = require("../../../tools/sim/lune_env")
local sss = env.game:GetService("ServerScriptService")
local rs = env.game:GetService("ReplicatedStorage")
local Admin, Data, Sys = sss.Admin, sss.Server.Data, sss.Server.Systems
local Store = env.require(Data.StorePort)
local Logic = env.require(rs.Shared.Logic.LiveOpsLogic)
local Rbac = env.require(sss.GameData.Rbac)
local ZERO = 1800000000
local strict = table.find(require("@lune/process").args, "--strict") ~= nil
local problems = {}
local function check(value, name)
	if value then
		print("PASS", name)
	else
		table.insert(problems, name)
		print("OPEN", name)
	end
end
local function noop() end
-- Execute the admin view's own summation. Text is captured before layout,
-- with no UI instances or callbacks. Fail loudly if the view is moved.
local function serverText(reader, ch)
	local path = "admin/client/AdminApp.client.luau"
	local source = fs.readFile(path)
	local first = assert(string.find(source, "local function servers(revision: number)", 1, true))
	local last = assert(string.find(source, 'button(r5, "Show servers"', first, true))
	local lines = {}
	local draw = luau.load(string.sub(source, first, last - 1) .. "\nreturn servers", {
		debugName = "server view in " .. path,
		environment = {
			liveTab = { list = {} },
			liveRevision = 1,
			C = { dim = true },
			clear = noop,
			itemRow = noop,
			status = error,
			when = tostring,
			sortedKeys = function(map)
				local keys = {}
				for k in map do
					table.insert(keys, k)
				end
				table.sort(keys)
				return keys
			end,
			ask = function(name)
				assert(name == "servers")
				return true, assert(reader.servers(ch))
			end,
			textBlock = function(_, line)
				table.insert(lines, line)
			end,
		},
	})()
	draw(1)
	return lines
end
local function fixture()
	local w = { now = ZERO, serial = 0, servers = {}, messages = {}, failMap = false }
	local queues = {}
	local function now()
		return w.now
	end
	local function run(co, ...)
		local ok, n = coroutine.resume(co, ...)
		assert(ok, tostring(n))
		if coroutine.status(co) ~= "dead" then
			assert(type(n) == "number" and n > 0)
			table.insert(queues, { co = co, t = w.now + n })
		end
	end
	local tasks = {
		spawn = function(f, ...)
			run(coroutine.create(f), ...)
		end,
		wait = coroutine.yield,
		delay = function(n, f)
			table.insert(queues, { co = coroutine.create(f), t = w.now + n })
		end,
	}
	function w.to(second)
		assert(second >= w.now - ZERO)
		while w.now < ZERO + second do
			w.now += 1
			for i = #queues, 1, -1 do
				if queues[i].t <= w.now then
					run(table.remove(queues, i).co)
				end
			end
		end
	end
	local admin = { userId = 5, name = "Offline", channel = "dev" }
	local ch =
		{ id = "dev", admin = Store.memory("audit"), staff = Store.memory("staff"), liveOps = Store.memory("ops") }
	local roster = Rbac.empty()
	roster.members["5"] = { r = "Admin", by = 1, at = ZERO, note = "fixture" }
	assert(Rbac.valid(roster) and ch.staff.update(Rbac.KEY, function()
		return roster
	end))
	w.ch = ch
	ch.servers = function()
		local rows = {}
		for key, entry in w.servers do
			if entry.expiry > w.now then
				table.insert(rows, { key = key, value = entry.value })
			end
		end
		return true, rows
	end
	ch.publish = function(m)
		local row = if m.t == "staff" then ch.staff.dump()[Rbac.KEY] else ch.liveOps.dump()[Logic.KEY]
		assert(row and (m.rev == nil or row.rev == m.rev), "revision missing at publish")
		if w.failPublish then
			return false
		end
		for _, server in w.messages do
			if server.receive then
				server.receive({ Data = m })
			end
		end
		return true
	end
	local function start(job, drop)
		local server = { roster = {}, written = 0, failures = {}, mapLookups = 0, events = {} }
		local function players()
			return server.roster
		end
		local services = {
			Players = { GetPlayers = players, MaxPlayers = 16 },
			ReplicatedStorage = rs,
			ServerScriptService = sss,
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
				SubscribeAsync = function(_, topic, receive)
					assert(topic == "fixture")
					if not drop then
						server.receive = receive
					end
					table.insert(w.messages, server)
				end,
			},
			MemoryStoreService = {
				GetHashMap = function(_, key)
					assert(key == "fixture-servers")
					server.mapLookups += 1
					if w.failMap then
						w.failMap = false
						error("synthetic startup failure")
					end
					return {
						SetAsync = function(_, id, v, ttl)
							assert(id == job and ttl == 90 and v.at == w.now)
							server.written += 1
							w.servers[id] = { value = v, expiry = w.now + ttl }
						end,
					}
				end,
			},
			HttpService = {
				GenerateGUID = function()
					w.serial += 1
					return "offline-" .. w.serial
				end,
			},
		}
		local deps = {
			[Admin.Channels] = { MOCK = false },
			[Admin.Config] = {},
			[Data.PlayerData] = {
				USE_MOCK = false,
				NAMES = { topic = "fixture", staff = "fixture-staff", servers = "fixture-servers" },
				get = function()
					return nil
				end,
			},
			[Data.StorePort] = {
				dataStore = function(name)
					assert(name == "fixture-staff")
					return ch.staff
				end,
			},
			[Sys.KillSwitch] = {
				heartbeat = function()
					return {}
				end,
			},
			[Sys.Suspicion] = {
				signal = function(_, kind)
					error(kind)
				end,
			},
			[Sys.Sync] = { addProvider = noop, markAllDirty = noop },
			[Sys.Perks] = { setLiveProvider = noop, liveChanged = noop },
			[Sys.QA] = { register = noop },
			[Sys.Vouchers] = {
				offered = function()
					return 0
				end,
			},
			[rs.Shared.Net] = {
				event = function()
					return { FireAllClients = noop }
				end,
			},
		}
		local function load(node)
			local result = luau.load(fs.readFile(node._file), {
				debugName = node._file,
				environment = {
					script = node,
					os = { time = now, clock = now },
					task = tasks,
					warn = function(note)
						table.insert(server.failures, note)
					end,
					Random = {
						new = function()
							return {
								NextNumber = function(_, _, high)
									return high
								end,
							}
						end,
					},
					game = {
						JobId = job,
						PlaceVersion = 42,
						PlaceId = 44,
						BindToClose = noop,
						GetService = function(_, name)
							return services[name] or {}
						end,
					},
					require = function(x)
						return deps[x] or env.require(x)
					end,
				},
			})()
			deps[node] = result
			return result
		end
		if job == "console" then
			load(sss.GameData.AdminAudit)
			w.reader = load(Admin.Reader)
			w.writer = load(Admin.Writer)
			return
		end
		server.guard = load(Sys.EconomyGuard)
		server.live = load(Sys.LiveOps)
		server.live.setPort(ch.liveOps)
		server.live.registerEvent("coreIce", function(_, op)
			assert(not server.events[op.id], "event fired twice")
			server.events[op.id] = w.now - ZERO
			return true
		end)
		server.live.start()
		server.staff = load(Sys.StaffAccess)
		server.staff.start()
		function server.join(id)
			local player = { UserId = id }
			table.insert(server.roster, player)
			server.guard.join(player, { pets = {} }, now())
			return player
		end
		function server.credit(p, key, value)
			server.guard.credit(p, now(), key, "fixture", value, nil)
		end
		return server
	end
	start("console", false)
	w.start = start
	function w.prepare(name, args)
		local k = assert(w.writer.kind(name))
		local payload, _, why = k.preview(admin, ch, args)
		if not payload then
			return nil, why
		end
		return function()
			return k.commit(admin, ch, payload, "offline reason")
		end
	end
	function w.preview(name, args)
		local commit, why = w.prepare(name, args)
		return assert(commit, tostring(why))
	end
	function w.grant(role)
		return assert(w.preview("staff", { target = 123, role = role })())
	end
	function w.boost(n)
		return w.preview("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = n })
	end
	function w.read()
		local result = assert(w.reader.servers(ch))
		local rows = {}
		for _, row in result.servers do
			rows[row.job] = row
		end
		return rows
	end
	return w
end

do
	local w = fixture()
	local push, poll = w.start("first", false), w.start("second", true)
	assert(poll.live.POLL == 35 and poll.live.POLL + poll.live.POLL_JITTER == 45)
	assert(push.staff.role(123) == nil and poll.staff.role(123) == nil)
	assert(w.grant("Moderator").rev == 1)
	assert(push.staff.role(123) == "Moderator" and poll.staff.role(123) == nil)
	assert(w.boost(180)().pinged)
	w.to(2)
	assert(not push.live.active().coins)
	w.to(3)
	assert(push.live.active().coins.mult == 1.5)
	w.to(44)
	assert(not poll.live.active().coins and poll.staff.role(123) == nil)
	w.to(45)
	assert(poll.live.active().coins.mult == 1.5)
	w.to(79)
	assert(poll.staff.role(123) == nil)
	w.to(80)
	assert(poll.live.active().coins.mult == 1.5 and poll.staff.role(123) == "Moderator")
	assert(w.grant("revoke").rev == 2)
	assert(push.staff.role(123) == nil and poll.staff.role(123) == "Moderator")
	w.to(159)
	assert(poll.staff.role(123) == "Moderator")
	w.to(160)
	assert(poll.staff.role(123) == nil and #push.failures == 0 and #poll.failures == 0)
	print("PASS staff grant/revoke push 0 poll 80, 180s boost push 3 poll 45")
end

do
	local w = fixture()
	local push, poll = w.start("first", false), w.start("second", true)
	local event = assert(w.preview("opAdd", { kind = "event", event = "coreIce" })())
	w.to(3)
	assert(push.events[event.id] == 3 and not poll.events[event.id])
	w.to(45)
	assert(poll.events[event.id] == 45)
	local boost = assert(w.boost(300)())
	w.to(90)
	assert(push.live.active().coins and poll.live.active().coins)
	local cancel = w.preview("opCancel", { id = boost.id })
	local prior = w.ch.liveOps.dump()[Logic.KEY].rev
	local publish = w.ch.publish
	w.ch.publish = function(msg)
		local record = w.ch.liveOps.dump()[Logic.KEY]
		local found = false
		for _, op in record.ops do
			if op.id == boost.id and op.cancelled then
				found = true
			end
		end
		assert(found and record.rev == prior + 1, "cancel ping before durable cancellation")
		return publish(msg)
	end
	assert(cancel())
	w.to(93)
	assert(not push.live.active().coins and poll.live.active().coins)
	w.to(134)
	assert(poll.live.active().coins)
	w.to(135)
	assert(not poll.live.active().coins and #push.failures == 0 and #poll.failures == 0)
	print("PASS Core dispatch each once and active boost cancel push 3 poll 45")
end
do
	local w = fixture()
	local poll = w.start("poll", false)
	w.failPublish = true
	assert(w.grant("Moderator").pinged == false)
	assert(w.boost(180)().pinged == false)
	w.to(44)
	assert(not poll.staff.role(123) and not poll.live.active().coins)
	w.to(45)
	assert(poll.live.active().coins.mult == 1.5)
	w.to(79)
	assert(not poll.staff.role(123))
	w.to(80)
	assert(poll.staff.role(123) == "Moderator" and poll.live.active().coins.mult == 1.5)
	print("PASS explicit publish failure reaches ops by 45s and roster by 80s")
end
do
	local w = fixture()
	local push, poll = w.start("first", false), w.start("second", true)
	w.to(22)
	local commit = w.preview("opAdd", { kind = "event", event = "coreIce" })
	w.to(81)
	local event, why = commit()
	w.to(160)
	print(
		"DIAG 59s previewed event, push/poll times, refusal",
		if event then push.events[event.id] else nil,
		if event then poll.events[event.id] else nil,
		why
	)
	local op = w.ch.liveOps.dump()[Logic.KEY].ops[1]
	check(
		event
			and push.events[event.id] == 84
			and poll.events[event.id] == 90
			and op.start == ZERO + 81
			and op.immediate == nil,
		"delayed event starts at confirmation and reaches both servers"
	)
end
do
	local w = fixture()
	local a, b = w.start("A", true), w.start("B", true)
	local p, q = a.join(11), b.join(22)
	a.credit(p, "Catch", 7)
	b.credit(q, "Catch", 5)
	b.credit(q, "Income", 30)
	w.to(10)
	local rows = w.read()
	assert(rows.A.at == ZERO + 10 and rows.A.economy.sums.Catch == 7 and rows.B.economy.sums.Catch == 5)
	assert(rows.B.economy.sums.Income == 30 and rows.A.economy.cap.Catch > 0)
	local text = serverText(w.reader, w.ch)
	local totals = text[#text]
	assert(string.find(totals, "Catch 12 / " .. tostring(2 * rows.A.economy.cap.Catch), 1, true))
	assert(string.find(totals, "Income 30 / " .. tostring(2 * rows.A.economy.cap.Income), 1, true))
	print("PASS actual console summation", totals)
	a.guard.poll(p, w.now, true)
	table.clear(a.roster)
	w.to(39)
	assert(w.read().A.at == ZERO + 10)
	w.to(40)
	rows = w.read()
	assert(rows.A.at == ZERO + 40 and rows.B.at == ZERO + 40)
	assert(rows.A.economy.sums.Catch == 7 and rows.B.economy.sums.Catch == 5)
	local after = serverText(w.reader, w.ch)
	assert(rows.A.players == 0 and rows.A.economy.population == 1)
	assert(string.find(after[3], "Catch 7 / " .. tostring(rows.A.economy.cap.Catch), 1, true))
	assert(after[#after] == totals)
	print("PASS server A after departure", after[3])
	w.to(59)
	assert(a.guard.heartbeat(w.now).sums.Catch == 7 and a.guard.heartbeat(w.now).population == 1)
	w.to(60)
	assert(a.guard.heartbeat(w.now).sums.Catch == nil and a.guard.heartbeat(w.now).population == 0)
	b.credit(q, "Catch", 9)
	w.to(70)
	rows = w.read()
	assert(rows.A.economy.sums.Catch == nil and rows.B.economy.sums.Catch == 9 and rows.B.economy.sums.Income == nil)
	assert(rows.A.economy.population == 0 and rows.B.economy.population == 1)
	local expired = serverText(w.reader, w.ch)
	assert(string.find(expired[#expired], "Catch 9 / " .. tostring(rows.B.economy.cap.Catch), 1, true))
	assert(a.written == 3 and b.written == 3)
	print("PASS two real heartbeat loops, +10/+40/+70, 90s TTL, rolling credits and Reader projections")
end

do
	local w = fixture()
	local s = w.start("rejoin", true)
	local function leave(p)
		s.guard.poll(p, w.now, true)
		table.remove(s.roster, assert(table.find(s.roster, p)))
	end
	local function sample(at, population, catch, income)
		w.to(at)
		local h = s.guard.heartbeat(w.now)
		assert(
			h.population == population and h.sums.Catch == catch and h.sums.Income == income,
			"unexpected window at " .. at
		)
		for key in h do
			assert(key == "sums" or key == "cap" or key == "population", "private accounting detail in heartbeat")
		end
	end
	local p = s.join(101)
	s.credit(p, "Catch", 7)
	s.credit(p, "Income", 5)
	sample(0, 1, 7, 5)
	w.to(9)
	s.credit(p, "Catch", 11)
	leave(p)
	sample(10, 1, 18, 5)
	local again = s.join(101)
	assert(again ~= p)
	sample(11, 1, 18, 5)
	w.to(12)
	s.credit(again, "Income", 17)
	s.credit(again, "Catch", 3)
	local other = s.join(202)
	s.credit(other, "Catch", 2)
	leave(again)
	sample(12, 2, 23, 22)
	local empty = s.join(303)
	sample(13, 3, 23, 22)
	leave(empty)
	sample(14, 2, 23, 22)
	sample(59, 2, 23, 22)
	sample(60, 2, 16, 17)
	-- Reuse the same modulo-60 slot as the first two credits.
	s.credit(other, "Catch", 9)
	sample(60, 2, 25, 17)
	sample(68, 2, 25, 17)
	sample(69, 2, 14, 17)
	sample(71, 2, 14, 17)
	sample(72, 1, 9, nil)
	leave(other)
	sample(119, 1, 9, nil)
	sample(120, 0, nil, nil)
	print("PASS repeated sources, same account rejoin, same-second accounts, empty departure and last-second expiry")
end

do
	local w = fixture()
	local current = w.start("current", true)
	local p = current.join(301)
	current.credit(p, "Catch", 5)
	current.guard.poll(p, w.now, true)
	table.clear(current.roster)
	w.to(10)
	local cap = w.read().current.economy.cap
	-- Legacy clients of the heartbeat protocol have no population. Their
	-- caps may also belong to a different revision. A missing report is excluded.
	w.servers.old = {
		value = { p = 2, economy = { sums = { Catch = 3, Income = 6 }, cap = { Catch = 40, Income = 30 } } },
		expiry = ZERO + 39,
	}
	w.servers.missing = { value = { p = 3 }, expiry = ZERO + 39 }
	local text = serverText(w.reader, w.ch)
	local total = text[#text]
	assert(string.find(text[2], "unavailable", 1, true))
	assert(string.find(text[3], "Catch 3 / 80", 1, true) and string.find(text[3], "Income 6 / 60", 1, true))
	assert(string.find(text[4], "Catch 5 / " .. tostring(cap.Catch), 1, true))
	assert(string.find(total, "Catch 8 / " .. tostring(cap.Catch + 80), 1, true))
	assert(string.find(total, "Income 6 / " .. tostring(cap.Income + 60), 1, true))
	w.to(40)
	local remaining = serverText(w.reader, w.ch)
	assert(#remaining == 3 and string.find(remaining[3], "Catch 5 / " .. tostring(cap.Catch), 1, true))
	print("PASS mixed heartbeat generations and missing samples", total)
end

do
	local w = fixture()
	local a, b = w.start("A", true), w.start("B", true)
	local p = a.join(401)
	a.credit(p, "Catch", 7)
	w.to(10)
	a.guard.poll(p, w.now, true)
	table.clear(a.roster)
	local again = b.join(401)
	b.credit(again, "Catch", 3)
	w.to(40)
	local rows = w.read()
	assert(rows.A.economy.population == 1 and rows.B.economy.population == 1)
	local text = serverText(w.reader, w.ch)
	assert(string.find(text[#text], "Catch 10 / " .. tostring(2 * rows.A.economy.cap.Catch), 1, true))
	print("DIAG one account across two reporting servers", text[#text])
	w.to(70)
	assert(w.read().A.economy.population == 0 and w.read().B.economy.population == 1)
end

do
	local w = fixture()
	local push, poll = w.start("first", false), w.start("second", true)
	local commit, why = w.prepare("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = 60 })
	local result
	if commit then
		result, why = commit()
	end
	if result then
		local early, seen = nil, nil
		for t = 1, 60 do
			w.to(t)
			if not early and push.live.active().coins then
				early = t
			end
			if not seen and poll.live.active().coins then
				seen = t
			end
		end
		check(
			early == 3 and seen == 45 and not push.live.active().coins and not poll.live.active().coins,
			"minimum boost push 3, poll 45, expires at 60"
		)
	else
		error(tostring(why))
	end
end
do
	local w = fixture()
	local server = w.start("first", false)
	local commit, why = w.prepare("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = 60 })
	w.to(60)
	local result
	if commit then
		result, why = commit()
	end
	w.to(63)
	print(
		"DIAG 60s boost confirmation at +60, accepted, active at delivery, refusal",
		result ~= nil,
		server.live.active().coins ~= nil,
		why
	)
	check(
		result and server.live.active().coins and server.live.active().coins.endsAt == ZERO + 120,
		"delayed boost has full window after confirmation"
	)
end
-- The explicit time has exactly 50 or 49 seconds left, one second apart.
-- Commit on the polling boundary so the next poll is a full 45 seconds later.
for _, left in { 50, 49 } do
	local w = fixture()
	local push, poll = w.start("schedule", false), w.start("miss", true)
	local start = ZERO + 45 + left - 60
	local commit = w.preview("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = 60, start = start })
	w.to(45)
	local result, why = commit()
	if left == 50 then
		assert(result, tostring(why))
		local row = w.ch.liveOps.dump()[Logic.KEY].ops[1]
		assert(row.start == start and row.immediate == nil)
		w.to(48)
		assert(push.live.active().coins.endsAt == ZERO + 95 and not poll.live.active().coins)
		w.to(90)
		assert(poll.live.active().coins.endsAt == ZERO + 95)
		w.to(95)
		assert(not push.live.active().coins and not poll.live.active().coins)
	else
		assert(not result and why == "not enough time left to reach every server: preview again")
		assert(next(w.ch.liveOps.dump()) == nil)
		w.to(90)
		assert(not push.live.active().coins and not poll.live.active().coins)
	end
end
print("PASS explicit late start retains reviewed time with 50s left, refuses 49s with no write")
do
	local w = fixture()
	local server = w.start("same-time", false)
	local commit = w.preview("opAdd", { kind = "boost", boost = "coins", mult = 1.5, seconds = 60, start = ZERO })
	w.to(11)
	local result, why = commit()
	assert(not result and why and next(w.ch.liveOps.dump()) == nil)
	w.to(45)
	assert(not server.live.active().coins)
	print("PASS explicit time equal to preview time is not treated as now")
end
do
	local w = fixture()
	w.failMap = true
	local server = w.start("recover", false)
	local subject = server.join(31)
	server.credit(subject, "Catch", 19)
	w.to(10)
	assert(#server.failures == 1)
	assert(string.find(server.failures[1], "synthetic startup failure", 1, true))
	local atFirstPulse = server.written
	w.to(40)
	assert(w.read().recover.at == ZERO + 40 and w.read().recover.economy.sums.Catch == 19)
	w.to(100)
	print(
		"DIAG transient startup map failure, lookups/heartbeats/warnings",
		server.mapLookups,
		server.written,
		#server.failures
	)
	check(
		server.mapLookups == 2
			and server.written == atFirstPulse + 3
			and #server.failures == 1
			and w.read().recover.at == ZERO + 100,
		"heartbeat retries and keeps the recovered map"
	)
end
-- A retried callback does not necessarily mean the first transform committed.
-- Keep admission time tied to the successful write, not the first attempt.
for _, immediate in { true, false } do
	local w = fixture()
	local commit = w.preview("opAdd", {
		kind = "boost",
		boost = "coins",
		mult = 1.5,
		seconds = 60,
		start = if immediate then nil else ZERO + 35,
	})
	w.to(45)
	local update = w.ch.liveOps.update
	w.ch.liveOps.update = function(key, fn)
		assert(fn(nil))
		w.to(46)
		return update(key, fn)
	end
	local result, why = commit()
	if immediate then
		assert(result and not why)
		assert(w.ch.liveOps.dump()[Logic.KEY].ops[1].start == ZERO + 46)
	else
		assert(not result and why and next(w.ch.liveOps.dump()) == nil)
	end
end
print("PASS abandoned transform does not advance a late schedule or predate an immediate start")
-- StorePort retries after one second if the first response is lost. A
-- previously committed op must still report its real start and identity.
for _, immediate in { true, false } do
	local w = fixture()
	local s = w.start("retry", false)
	local commit = w.preview("opAdd", {
		kind = "boost",
		boost = "coins",
		mult = 1.5,
		seconds = 60,
		start = if immediate then nil else ZERO + 35,
	})
	w.to(45)
	local update = w.ch.liveOps.update
	w.ch.liveOps.update = function(key, fn)
		assert(update(key, fn))
		w.to(46)
		return update(key, fn)
	end
	local result, why = commit()
	local row = w.ch.liveOps.dump()[Logic.KEY]
	assert(row.rev == 1 and #row.ops == 1)
	local feed = w.ch.admin.dump().feed
	local reported = if feed then feed.e[1].act.start else nil
	w.to(90)
	local active = s.live.active().coins
	assert(active and active.id == row.ops[1].id)
	print(
		"DIAG lost acknowledgement, immediate, stored start, reported start, refusal",
		immediate,
		row.ops[1].start,
		reported,
		why
	)
	check(
		result and result.id == row.ops[1].id and reported == row.ops[1].start,
		if immediate
			then "retry retains the original immediate start in audit"
			else "retry recognizes committed explicit schedule at margin"
	)
end
-- An intervening cancellation is legitimate. A different event payload
-- under the same id is not evidence that the reviewed operation committed.
for _, cancelled in { true, false } do
	local w = fixture()
	local server = w.start("interleave", false)
	local commit = w.preview("opAdd", { kind = "event", event = "coreIce", args = { lead = 2 } })
	local update = w.ch.liveOps.update
	w.ch.liveOps.update = function(key, fn)
		assert(update(key, fn))
		w.to(1)
		assert(update(key, function(old)
			if cancelled then
				return (Logic.cancel(old, old.ops[1].id, 5, w.now))
			end
			old.ops[1].args.lead = 3
			old.rev += 1
			return old
		end))
		return update(key, fn)
	end
	local result, why = commit()
	local row = w.ch.liveOps.dump()[Logic.KEY]
	assert(row.rev == 2 and #row.ops == 1)
	if cancelled then
		assert(result and result.rev == 2 and row.ops[1].cancelled)
		w.to(45)
		assert(next(server.events) == nil)
	else
		assert(not result and why == "live-ops id conflict" and row.ops[1].args.lead == 3)
	end
end
print("PASS acknowledgement retry preserves cancellation and rejects changed event arguments")
print("unresolved delivery checks", #problems)
if strict then
	assert(#problems == 0, table.concat(problems, " / "))
end
