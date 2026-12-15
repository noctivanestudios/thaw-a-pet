--!strict
-- Two Luau trees, only deep-copy memory ports. The spec fixture supplies
-- synthetic staff, targets, lease clock and a recording-only ban function.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local env = require("../../../tools/sim/lune_env")
local sss = env.game:GetService("ServerScriptService")
local Admin = env.require(sss.GameData.WaveQueue)
local Worker = env.require(sss.Server.Data.WaveQueue)
local B = env.require(sss.Server.Data.BanLogic)
local key = Admin.KEY
assert(Admin ~= Worker and key == Worker.KEY)
local source = fs.readFile("tests/SanctionWave.spec.luau")
local stop = assert(source:find("return function(t: any)", 1, true))
local fixture = luau.load(source:sub(1, stop - 1) .. "return fixture", {
	debugName = "memory fixture only",
	environment = { require = env.require, game = env.game },
})()
local DAY = 86400
local failures = {}
local function check(name, passed, ...)
	print(if passed then "PASS" else "OPEN", name, ...)
	if not passed then
		table.insert(failures, name)
	end
end
local function setup()
	local w = fixture(1)
	local seq = 0
	w.guid = function()
		seq += 1
		return "worker_" .. seq
	end
	w.pings = 0
	w.publish = function(m)
		w.pings += 1
		w.message = m
		error("no delivery")
	end
	w.schedule = function()
		return Admin.schedule(w, "qa", 301, 120, "verified report", nil, w.entries)
	end
	return w
end
do
	local w = setup()
	assert(w.schedule())
	assert(w.pings == 1 and w.message.t == "wave")
	for field in w.message do
		assert(field == "t")
	end
	local v = w.store.dump()
	assert(v[key].qa == 120 and v.wave_qa.entries[1].u == 1)
	assert(Worker.poll(w) == 0)
	w.t = 120
	local send = w.send
	local race
	w.send = function(cfg)
		local n, pending = Worker.poll(w)
		race = n == 0 and pending == 1
		return send(cfg)
	end
	assert(Worker.poll(w) == 1 and race and w.sent[1] == 1 and w.audits["wave_qa/1"] == "banned")
	w.t += 30 * DAY - 1
	assert(Worker.poll(w) == 0 and w.store.dump().wave_qa.entries)
	w.t += 1
	assert(Worker.poll(w) == 1 and w.sent[1] == 1)
	local row = w.store.dump().wave_qa
	assert(row.counts.banned == 1 and not row.by and not row.results and not row.entries)
	assert(not w.store.dump()[key].qa)
	print("PASS admin-to-game, hint loss, lease race in dispatch, exact retention, no duplicate send")
end
for _, mode in { "retry_body", "retry_index", "index_down", "index_unknown", "full" } do
	local w = setup()
	local update = w.store.update
	if mode == "full" then
		assert(update(key, function()
			local rows = {}
			for i = 1, Admin.MAX do
				rows["retained" .. i] = w.t + 40 * DAY
			end
			return rows
		end))
	end
	local fired = false
	w.store.update = function(k, f, uid)
		if not fired and ((k == "wave_qa" and mode == "retry_body") or (k == key and mode ~= "retry_body")) then
			fired = true
			if mode == "index_down" then
				return false
			elseif mode ~= "full" then
				assert(update(k, f, uid))
				if mode == "index_unknown" then
					return false
				end
			end
		end
		return update(k, f, uid)
	end
	local accepted, why = w.schedule()
	w.store.update = update
	w.t = 120
	Worker.poll(w)
	local sent = w.sent[1] or 0
	w.t += 31 * DAY
	Worker.poll(w)
	local row = w.store.dump().wave_qa
	local private = row and row.entries ~= nil
	print("DIAG", mode, "accepted/reason/pings/sends/private after 31d", accepted, why, w.pings, sent, private)
	if mode == "index_unknown" then
		check("uncertain publication reconciled before returning success or refusal", accepted == (sent == 1))
	elseif mode == "retry_index" or mode == "retry_body" then
		check(mode .. " recognizes an identical committed transform", accepted and sent == 1 and not private)
	else
		check(mode .. " no dispatch and no abandoned private row", not accepted and sent == 0 and not private)
	end
end
do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	assert(Worker.poll(w) == 1)
	w.t += 30 * DAY
	local update = w.store.update
	w.store.update = function(k, f)
		if k == "wave_qa" then
			return false
		end
		return update(k, f)
	end
	local count, pending = Worker.poll(w)
	assert(w.store.dump().wave_qa.entries ~= nil and w.store.dump()[key].qa == w.t)
	check("failed prune is pending", count == 0 and pending == 1, count, pending)
	w.store.update = update
	assert(Worker.poll(w) == 1 and w.store.dump().wave_qa.counts.banned == 1 and w.sent[1] == 1)
	print("PASS prune recovery on next healthy poll")
end
do
	local w = setup()
	assert(w.schedule())
	local update = w.store.update
	w.t = 120
	w.store.update = function(k, f)
		if k == key then
			return false
		end
		return update(k, f)
	end
	local count, pending = Worker.poll(w)
	assert(count == 0 and pending == 1 and w.sent[1] == 1 and w.store.dump().wave_qa.state == "done")
	w.store.update = update
	assert(Worker.poll(w) == 1 and w.store.dump()[key].qa == w.t + 30 * DAY and w.sent[1] == 1)
	print("PASS completed wave survives index outage without repeated dispatch")
end
do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	local update = w.store.update
	local send = w.send
	w.send = function(cfg)
		local result = send(cfg)
		w.store.update = function()
			return false
		end
		return result
	end
	local n, pending = Worker.poll(w)
	assert(n == 0 and pending == 1 and w.sent[1] == 1)
	w.store.update = update
	w.t += 121
	assert(Worker.poll(w) == 1 and w.sent[1] == 1 and w.audits["wave_qa/1"] == "uncertain")
	assert(B.banned(w.bans.dump()[B.key(1)], w.t))
	print("PASS crash after fake send retains approved fallback, uncertain audit and no resend")
end
do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	local update = w.store.update
	local cut = false
	w.store.update = function(k, f)
		local ok = update(k, f)
		local result = w.store.dump().wave_qa.results["1"]
		if not cut and result and result.status == "sending" then
			cut = true
			return false
		end
		return ok
	end
	local n, pending = Worker.poll(w)
	assert(cut and n == 0 and pending == 1 and not w.sent[1])
	w.store.update = update
	w.cases[1].overturned = true
	w.t += 121
	assert(Worker.poll(w) == 1 and not w.sent[1])
	local active = B.banned(w.bans.dump()[B.key(1)], w.t)
	check("overturned case before restart releases local fallback", not active, w.audits["wave_qa/1"], active)
end
-- Exhaust the body update's retry budget with a known write, no write or
-- an unreachable read-back. This models the StorePort boundary, not its timers.
for _, mode in { "before", "discard", "committed", "unknown_committed", "unknown_discard" } do
	local w = setup()
	local update = w.store.update
	local bodyCalls = 0
	local durable = mode == "committed" or mode == "unknown_committed"
	local unknown = mode == "unknown_committed" or mode == "unknown_discard"
	w.store.update = function(k, f)
		if k == "wave_qa" then
			bodyCalls += 1
			if bodyCalls == 1 then
				if durable then
					assert(update(k, f))
				elseif mode ~= "before" then
					assert(f(nil).entries[1].u == 1)
				end
				return false
			elseif unknown then
				return false
			end
		end
		return update(k, f)
	end
	local ok, why = w.schedule()
	w.store.update = update
	if unknown then
		assert(ok == nil and why:find("do not repeat", 1, true) and why:find("qa", 1, true))
	else
		assert(ok == durable)
	end
	assert(w.pings == (if ok then 1 else 0))
	w.t = 120
	local count, pending = Worker.poll(w)
	if durable then
		assert(count == 1 and pending == 0 and w.sent[1] == 1)
	else
		assert(count == 0 and pending == 1)
		w.t = 420
		assert(Worker.poll(w) == 1 and not w.sent[1])
		assert(w.store.dump().wave_qa.state == "retired" and not w.store.dump()[key].qa)
	end
	print("PASS exhausted body", mode, ok, why, w.sent[1] or 0)
end
for _, writerWins in { false, true } do
	local w = setup()
	local update = w.store.update
	local paused = false
	w.store.update = function(k, f)
		if k == "wave_qa" and not paused then
			paused = true
			coroutine.yield("before body")
		end
		return update(k, f)
	end
	local writer = coroutine.create(w.schedule)
	local stepped, where = coroutine.resume(writer)
	assert(stepped and where == "before body" and w.store.dump()[key].qa == 120)
	w.t = 419
	local n, pending = Worker.poll(w)
	assert(n == 0 and pending == 1 and not w.store.dump().wave_qa)
	w.t = 420
	local get = w.store.get
	local resumed, published
	if writerWins then
		w.store.get = function(k)
			local ok, body = get(k)
			if k == "wave_qa" and not body then
				-- A stale miss cannot justify overwriting a committed wave.
				resumed, published = coroutine.resume(writer)
			end
			return ok, body
		end
	end
	n, pending = Worker.poll(w)
	w.store.get = get
	if writerWins then
		assert(resumed and published and n == 0 and pending == 1)
		assert(Worker.poll(w) == 1 and w.sent[1] == 1)
	else
		assert(n == 1 and pending == 0)
		resumed, published = coroutine.resume(writer)
		assert(resumed and published == false and w.pings == 0 and w.sent[1] == nil)
		local rows = w.store.dump()
		assert(rows.wave_qa.state == "retired" and not rows.wave_qa.entries and not rows[key].qa)
	end
	print("PASS seal race at due +300, writer won", writerWins)
end
for _, field in { "role", "case", "appeal" } do
	local w = setup()
	local good = w[field]
	local function fail()
		error("offline " .. field .. " failed")
	end
	w[field] = if field == "appeal" then nil else fail
	local returned, accepted = pcall(w.schedule)
	assert((not returned or accepted == false) and next(w.store.dump()) == nil)
	w[field] = good
	assert(w.schedule())
	w.t = 120
	w[field] = if field == "appeal" then "" else fail
	local count, pending = Worker.poll(w)
	assert(count == 0 and pending == 1 and not w.sent[1] and next(w.bans.dump()) == nil)
	w[field] = good
	w.t += 119
	count, pending = Worker.poll(w)
	assert(count == 0 and pending == 1)
	w.t += 1
	assert(Worker.poll(w) == 1 and w.sent[1] == 1)
	print("PASS unavailable during prepare and at first execution, takeover exactly +120", field)
end
for _, field in { "role", "case" } do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	local good, update = w[field], w.store.update
	local cut = false
	w.store.update = function(k, f)
		local ok = update(k, f)
		local result = w.store.dump().wave_qa.results["1"]
		if not cut and result and result.status == "sending" then
			cut = true
			w[field] = function()
				error("offline " .. field .. " failed")
			end
		end
		return ok
	end
	local count, pending = Worker.poll(w)
	assert(cut and count == 0 and pending == 1 and not w.sent[1])
	w.t += 121
	count, pending = Worker.poll(w)
	assert(count == 0 and pending == 1 and not w.sent[1] and B.banned(w.bans.dump()[B.key(1)], w.t))
	w[field], w.store.update = good, update
	w.cases[1].overturned = true
	w.t += 121
	assert(Worker.poll(w) == 1 and not w.sent[1] and w.audits["wave_qa/1"] == "uncertain")
	assert(not B.banned(w.bans.dump()[B.key(1)], w.t))
	print("PASS interrupted final scan, unavailable on takeover, subsequent withdrawal", field)
end
do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	local good = w.case
	local waitOnce = true
	w.case = function(...)
		if waitOnce then
			waitOnce = false
			coroutine.yield("lookup held")
		end
		return good(...)
	end
	local stale = coroutine.create(function()
		return Worker.poll(w)
	end)
	local started, where = coroutine.resume(stale)
	assert(started and where == "lookup held")
	w.t += 121
	assert(Worker.poll(w) == 1 and w.sent[1] == 1)
	local resumed, n, pending = coroutine.resume(stale)
	assert(resumed and n == 0 and pending == 1 and w.sent[1] == 1)
	assert(w.store.dump()[key].qa == w.t + 30 * DAY)
	assert(#w.bans.dump()[B.key(1)].history == 1)
	print("PASS old poll suspended in case lookup cannot overwrite new owner or resend")
end
do
	local w = setup()
	assert(w.schedule())
	w.t = 120
	local update = w.store.update
	w.store.update = function(k, f)
		local ok = update(k, f)
		local result = w.store.dump().wave_qa.results["1"]
		if result and result.status == "sending" then
			return false
		end
		return ok
	end
	local count, pending = Worker.poll(w)
	assert(count == 0 and pending == 1 and not w.sent[1])
	w.store.update = update
	w.cases[1].overturned = true
	w.t += 121
	assert(w.bans.update(B.key(1), function(old)
		return assert(B.ban(old, 1, 400, "later decision", 0, w.t))
	end, 1))
	assert(Worker.poll(w) == 1 and not w.sent[1])
	local record = w.bans.dump()[B.key(1)]
	assert(B.banned(record, w.t) and record.by == 400 and #record.history == 2)
	print("PASS interrupted wave withdrawal preserves later independent staff decision")
end
print("open observations", #failures)
if table.find(require("@lune/process").args, "--strict") then
	assert(#failures == 0, table.concat(failures, " / "))
end
