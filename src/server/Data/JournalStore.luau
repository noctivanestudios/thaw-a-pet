--!strict
-- Journal and trade index I/O (spec rev 164, ANL-01, ANL-02) over a Data/StorePort port: appends with the
-- page roll, the head, the trade index, and the admin console's reads. Rules live in Data/JournalLogic.

local JournalLogic = require(script.Parent.JournalLogic)
local StorePort = require(script.Parent.StorePort)

local JournalStore = {}

type Event = JournalLogic.Event

-- The current page number of a user (1 when the user has no journal yet); nil when the read failed.
function JournalStore.readPn(port: StorePort.Port, userId: number): number?
	local ok, head = port.get(JournalLogic.headKey(userId))
	if not ok then
		return nil
	end
	return JournalLogic.headPn(head)
end

-- Only crash recovery needs to look behind the current page. Search the retained
-- ring once per append, newest first, including slots missing from a stale head.
-- An unavailable page means retry the flush, never assume the receipt was absent.
local function recoveryHits(port: StorePort.Port, userId: number, pn: number, events: { Event }): { [string]: boolean }?
	local hits: { [string]: boolean } = {}
	local missing = 0
	local recovering = false
	for _, ev in events do
		local ref = JournalLogic.purchaseRef(ev)
		local d = ev.d
		if ref and d then
			if hits[ref] == nil then
				hits[ref] = false
				missing += 1
			end
			if d.recovered or d.how == "migrate" then
				recovering = true
			end
		end
	end
	if not recovering then
		return hits
	end
	for offset = 0, JournalLogic.SLOTS - 1 do
		if missing == 0 then
			break
		end
		local ok, page = port.get(JournalLogic.pageKey(userId, JournalLogic.slotOf(pn - offset)))
		if not ok then
			return nil
		end
		if type(page) == "table" and type(page.e) == "table" then
			for _, ev in page.e do
				local ref = JournalLogic.purchaseRef(ev)
				if ref and hits[ref] == false then
					hits[ref] = true
					missing -= 1
				end
			end
		end
	end
	return hits
end

-- Also check the page inside UpdateAsync, in case a second flush landed after
-- the read. Keep unrelated events in this batch, even those with the same ref.
local function uniqueItems(chunk: { Event }, page: any, hits: { [string]: boolean }): { Event }
	if next(hits) == nil then
		return chunk
	end
	local seen = table.clone(hits)
	if type(page) == "table" and type(page.e) == "table" then
		for _, prior in page.e do
			local id = JournalLogic.purchaseRef(prior)
			if id then
				seen[id] = true
			end
		end
	end
	local filtered = {}
	for _, ev in chunk do
		local ref = JournalLogic.purchaseRef(ev)
		if ref then
			if seen[ref] then
				continue
			end
			seen[ref] = true
		end
		table.insert(filtered, ev)
	end
	return filtered
end

-- Appends `events` for `userId` starting at page `pn`, rolling to the next page when one is full (the new
-- page replaces the oldest of the ring). `batch` is unique per flush (retry dedupe; each chunk adds its
-- index). Returns (true, the page number now current) or (false, the page number reached) when a write
-- failed: the caller keeps the events that were not stored (`stored` says how many were).
function JournalStore.append(
	port: StorePort.Port,
	userId: number,
	pn: number,
	events: { Event },
	batch: string
): (boolean, number, number)
	local cur = math.max(1, math.floor(pn))
	local hits = recoveryHits(port, userId, cur, events)
	if not hits then
		return false, cur, 0
	end
	local stored = 0
	for i, chunk in JournalLogic.split(events) do
		local id = `{batch}.{i}`
		local done = false
		local remaining = chunk
		for _ = 1, JournalLogic.SLOTS + 2 do
			local status, ahead = "", nil :: number?
			local firstAt: number? = nil
			local pending = remaining
			local ok = port.update(JournalLogic.pageKey(userId, JournalLogic.slotOf(cur)), function(old: any): any
				-- UpdateAsync may repeat the transform after a committed write.
				firstAt = nil
				if type(old) == "table" and old.pn == cur and type(old.e) == "table" and old.e[1] then
					firstAt = old.e[1].t
				end
				pending = uniqueItems(remaining, old, hits)
				if #pending == 0 then
					status = "dup"
					return nil
				end
				local value, st, a = JournalLogic.appendTo(old, userId, cur, pending, id)
				status, ahead = st, a
				if st == "new" then
					firstAt = pending[1].t
				end
				return value
			end, userId)
			if not ok then
				return false, cur, stored
			end
			if (status == "new" or status == "dup") and firstAt ~= nil then
				-- The console can only search pages named in the head. Retain this
				-- chunk on failure and repair its pointer on an idempotent replay.
				local t0 = firstAt
				local page = cur
				local linked = port.update(JournalLogic.headKey(userId), function(old: any): any
					return JournalLogic.headAfter(old, userId, page, t0)
				end, userId)
				if not linked then
					return false, cur, stored
				end
				done = true
			elseif status == "append" or status == "dup" then
				done = true
			elseif status == "full" then
				remaining = pending
				cur += 1
			elseif status == "ahead" then
				cur = ahead or (cur + 1)
			end
			if done then
				break
			end
		end
		if not done then
			return false, cur, stored
		end
		if next(hits) then
			for _, ev in chunk do
				local ref = JournalLogic.purchaseRef(ev)
				if ref then
					hits[ref] = true
				end
			end
		end
		stored += #chunk
	end
	return true, cur, stored
end

-- Adds a trade to a user's index (idempotent by trade id).
function JournalStore.indexTrade(port: StorePort.Port, userId: number, entry: JournalLogic.IndexEntry): boolean
	return port.update(JournalLogic.indexKey(userId), function(old: any): any
		return JournalLogic.indexAdd(old, userId, entry)
	end, userId)
end

-- Admin reads ---------------------------------------------------------------------------------------------

function JournalStore.readHead(port: StorePort.Port, userId: number): (boolean, any)
	return port.get(JournalLogic.headKey(userId))
end

-- Page `pn` of a user, or nil when its slot holds another page (overwritten by the ring) or is empty.
function JournalStore.readPage(port: StorePort.Port, userId: number, pn: number): (boolean, any)
	local ok, page = port.get(JournalLogic.pageKey(userId, JournalLogic.slotOf(pn)))
	if not ok then
		return false, nil
	end
	if type(page) == "table" and page.pn == pn then
		return true, page
	end
	return true, nil
end

function JournalStore.readIndex(port: StorePort.Port, userId: number): (boolean, any)
	return port.get(JournalLogic.indexKey(userId))
end

return JournalStore
