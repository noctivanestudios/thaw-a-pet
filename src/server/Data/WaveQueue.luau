--!strict
-- The index contains only opaque ids and times. A complete case record alone
-- is not a published job. Pings only wake readers of the durable index.
local Wave = require(script.Parent.SanctionWave)
local Queue = {}
Queue.KEY = "waveSchedule"
Queue.MAX = 512
local RETAIN = 30 * 86400

local function valid(id: any): boolean
	return type(id) == "string" and #id <= 36 and id:match("^[%w_%-]+$") ~= nil
end

local function read(value: any): any
	if value == nil then
		return {}
	end
	assert(type(value) == "table", "wave schedule unavailable")
	for id, due in value do
		assert(valid(id) and type(due) == "number" and due % 1 == 0 and due >= 0, "invalid wave schedule")
	end
	return value
end

-- The caller supplies a new server-generated id for each single-use commit.
-- A failed publication never wakes workers with a partial payload.
function Queue.schedule(
	p: any,
	id: string,
	actor: number,
	due: number,
	reason: string,
	typed: string?,
	entries: any
): (boolean?, string?)
	local row = valid(id) and Wave.prepare(p, id, actor, due, reason, typed, entries)
	if not row then
		return false, "wave refused"
	end
	-- Reserve an opaque slot first. A full or unavailable index never
	-- leaves an unreachable copy of the staff decision or its targets.
	local linked = false
	local reserved = false
	local ok = p.store.update(Queue.KEY, function(old: any)
		linked = false
		local index = read(old)
		if index[id] ~= nil then
			linked = reserved and index[id] == due
			return nil
		end
		local n = 0
		for _ in index do
			n += 1
		end
		if n >= Queue.MAX then
			return nil
		end
		reserved = true
		index[id] = due
		linked = true
		return index
	end)
	if not ok or not linked then
		return false, "unable to reserve wave"
	end
	local key = "wave_" .. id
	local attempted = false
	local accepted = false
	local function matches(old: any): boolean
		return attempted and old ~= nil and old.by == actor and old.due == due
	end
	local stored = p.store.update(key, function(old: any)
		if old ~= nil then
			accepted = matches(old)
			return nil
		end
		accepted = true
		attempted = true
		return row
	end)
	if not stored then
		if not attempted then
			return false, "wave store unavailable"
		end
		-- An exhausted retry budget is not proof that the final write failed.
		local checked = p.store.update(key, function(old: any)
			accepted = matches(old)
			return nil
		end)
		if not checked then
			return nil, "publication uncertain, do not repeat: " .. id
		end
	end
	if not accepted then
		return false, "wave not published"
	end
	pcall(p.publish, { t = "wave" })
	return true, nil
end

local function advance(p: any, id: string, due: number)
	local key = "wave_" .. id
	local ok, w = p.store.get(key)
	assert(ok, "wave lookup unavailable")
	if not w then
		assert(p.now() >= due + 300, "publication pending")
		-- Seal a stale reservation atomically. A writer resuming afterwards
		-- cannot create private data once the index entry has been removed.
		local sealed = false
		local wrote = p.store.update(key, function(old: any)
			sealed = old == nil or old.state == "retired"
			return if old == nil then { state = "retired" } else nil
		end)
		assert(wrote and sealed, "reservation changed")
		w = { state = "retired" }
	end
	if w.state ~= "done" and w.state ~= "retired" then
		assert(w.due == due, "wave due mismatch")
		local state, why = Wave.run(p, id, p.guid())
		assert(state == "done", why or "wave unavailable")
		ok, w = p.store.get(key)
		assert(ok and w and w.state == "done", "completion unavailable")
	end
	local retired = w.state == "retired"
	local pruneAt = if retired then 0 else w.ended + RETAIN
	local prune = p.now() >= pruneAt
	if prune and not retired and not w.counts and not Wave.prune(p.store, id, p.now()) then
		local checked, current = p.store.get(key)
		assert(checked and current and current.counts, "retention pending")
	end
	assert(
		p.store.update(Queue.KEY, function(old: any)
			local index = read(old)
			if index[id] ~= due then
				return nil
			end
			index[id] = if prune then nil else pruneAt
			return index
		end),
		"wave index unavailable"
	)
end

-- Independent failures leave the failed id due. Never consume a target list
-- or a lease token supplied by MessagingService.
function Queue.poll(p: any): (number, number)
	local ok, value = p.store.get(Queue.KEY)
	assert(ok, "wave schedule unavailable")
	local count, pending = 0, 0
	for id, due in read(value) do
		if due <= p.now() then
			local done = pcall(advance, p, id, due)
			if done then
				count += 1
			else
				pending += 1
			end
		end
	end
	return count, pending
end

return Queue
