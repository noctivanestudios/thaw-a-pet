--!strict
-- The per-player event journal and trade index (GAME_SPEC §5 Journal, spec rev 164, ANL-01, ANL-02). Pure
-- rules: event shapes, the page ring, the per-minute Coins aggregate, flush timing, the request-budget
-- reserve and the admin console's queries. Data/JournalStore does the DataStore I/O, Systems/Journal
-- buffers the game's events; the admin place reads with the same module.
--
-- Storage (one standard data store per channel, `ThawPet_<channel>_Journal_v1`; every key holds the UserId,
-- so the Creator Hub RTBF deletion templates can name each one, docs "Data store right to be forgotten"):
--   J_<userId>_h          head: the current page number and the start time of each page in the ring
--   J_<userId>_<0..7>     pages: page number pn lives in slot (pn - 1) % SLOTS; a new page replaces the
--                         oldest one, so a player keeps at most SLOTS pages (the retention cap)
--   T_<userId>            trade index: every trade id this player took part in (both sides), newest last
-- A page holds at most PAGE_EVENTS events and PAGE_BYTES of JSON (4 MB is the per-key limit; a page stays
-- under 2 % of it). Appends are conditional UpdateAsync transforms and carry a batch id, so a retried
-- append whose first try did land is not stored twice.

local HttpService = game:GetService("HttpService")

local JournalLogic = {}

JournalLogic.VERSION = 1
JournalLogic.SLOTS = 8 -- pages kept per player (ring)
JournalLogic.PAGE_BYTES = 48000 -- JSON characters per page
JournalLogic.PAGE_EVENTS = 600
JournalLogic.CHUNK_EVENTS = 150 -- events per append (a flush of a long buffer is split)
JournalLogic.CHUNK_BYTES = 16000
JournalLogic.FLUSH_EVENTS = 40 -- a buffer this long flushes at the next tick
JournalLogic.FLUSH_SECONDS = 120 -- else at most this long after the last flush (plus a per-player jitter)
JournalLogic.FLUSH_JITTER = 30
JournalLogic.BUFFER_MAX = 800 -- events held while the budget defers flushes; beyond it the oldest go
JournalLogic.COIN_WINDOW = 60 -- s per Coins aggregate
JournalLogic.RESERVE = 40 -- standard read and write requests a non-final flush leaves for gameplay saves
JournalLogic.BATCH_MEMORY = 12 -- batch ids a page remembers (retry dedupe)
JournalLogic.TRADE_INDEX_MAX = 5000 -- trade ids per player (older ones stay in the ledger)
JournalLogic.FIELDS_MAX = 24 -- entries per table in event data
JournalLogic.STRING_MAX = 120
JournalLogic.DEPTH_MAX = 3

export type Event = { t: number, k: string, d: { [string]: any }? }
export type Page = { v: number, u: number, pn: number, e: { Event }, b: { string } }
export type HeadPage = { pn: number, t0: number }
export type Head = { v: number, u: number, pn: number, pages: { [string]: HeadPage } }
export type IndexEntry = { id: string, at: number, w: number, s: string }
export type Index = { v: number, u: number, ids: { IndexEntry }, dropped: number }
-- `wh` (spec rev 166, SAFE-05): Coins a paused income source did not pay, by source type (never in `inn`).
export type Agg = {
	b0: number,
	first: number,
	last: number,
	refs: { string }?,
	counterDrop: boolean?,
	t0: number,
	inn: { [string]: number },
	out: { [string]: number },
	bal: number,
	n: number,
	wh: { [string]: number }?,
}

-- Event kinds. Later features add theirs with `register` (vouchers, rev 163).
local kinds: { [string]: boolean } = {
	coinBig = true,
	join = true, -- session start: job, place, channel, coins, pets, heater, schema version
	leave = true, -- session end: seconds, coins, pets, heater
	coins = true, -- one Coins window: inn (source -> amount), out ("sink:sku" -> amount), bal, n, wh? (withheld)
	buy = true, -- a receipt granted: r (PurchaseId), p (product key), price (Robux), ok (applied now)
	petIn = true, -- a pet joined: id, sp, va, sz, st, sk, src (how: thaw, core, comet, great, evolve, trade, admin)
	petOut = true, -- a pet left: id, sp, va, sz, st, sk, how (release, evolve, delete, trade, admin)
	zone = true, -- a zone unlocked: z
	trade = true, -- a committed trade applied to this player: id, w (partner), gave, got (uids)
	tradeTry = true, -- a trade that did not complete: id, r (reason)
	itemIn = true, -- type, origin, n, how, ref
	itemOut = true,
	itemShort = true, -- type, origin, expected, held
	admin = true, -- an admin action applied: a (action id), act, by, before, after
	gap = true, -- events dropped while the store was unavailable: n
}

function JournalLogic.known(kind: any): boolean
	return type(kind) == "string" and kinds[kind] == true
end

-- Every event kind, sorted (the admin console's filter).
function JournalLogic.kinds(): { string }
	local out = {}
	for k in kinds do
		table.insert(out, k)
	end
	table.sort(out)
	return out
end

-- Adds an event kind (a short identifier). False when the name is not one.
function JournalLogic.register(kind: string): boolean
	if type(kind) ~= "string" or #kind > 24 or not string.match(kind, "^%a[%w]*$") then
		return false
	end
	kinds[kind] = true
	return true
end

-- Keys --------------------------------------------------------------------------------------------------

function JournalLogic.headKey(userId: number): string
	return `J_{userId}_h`
end

function JournalLogic.slotOf(pn: number): number
	return (pn - 1) % JournalLogic.SLOTS
end

function JournalLogic.pageKey(userId: number, slot: number): string
	return `J_{userId}_{slot}`
end

function JournalLogic.indexKey(userId: number): string
	return `T_{userId}`
end

-- Every key a user has in the journal store (the RTBF templates, docs/notes/ADMIN-CONSOLE-164.md).
function JournalLogic.keysOf(userId: number): { string }
	local out = { JournalLogic.headKey(userId), JournalLogic.indexKey(userId) }
	for slot = 0, JournalLogic.SLOTS - 1 do
		table.insert(out, JournalLogic.pageKey(userId, slot))
	end
	return out
end

-- Events ------------------------------------------------------------------------------------------------

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function clipped(value: string): string?
	local count = utf8.len(value)
	if not count then
		return nil
	end
	if count > JournalLogic.STRING_MAX then
		local nextChar = assert(utf8.offset(value, JournalLogic.STRING_MAX + 1))
		return string.sub(value, 1, nextChar - 1)
	end
	return value
end

-- A JSON-safe copy of event data: finite numbers, booleans, strings cut to STRING_MAX, tables down to
-- DEPTH_MAX levels with at most FIELDS_MAX entries (string or whole-number keys); anything else is dropped.
function JournalLogic.sanitize(value: any, depth: number?): any
	local level = depth or 1
	local t = type(value)
	if t == "number" then
		return if finite(value) then value else nil
	elseif t == "boolean" then
		return value
	elseif t == "string" then
		return clipped(value)
	elseif t == "table" then
		if level > JournalLogic.DEPTH_MAX then
			return nil
		end
		local out: { [any]: any } = {}
		local n = 0
		local isArray = #value > 0
		if isArray then
			for i, v in ipairs(value) do
				if i > JournalLogic.FIELDS_MAX then
					break
				end
				local clean = JournalLogic.sanitize(v, level + 1)
				if clean ~= nil then
					table.insert(out, clean)
				end
			end
			return out
		end
		for k, v in value do
			if type(k) == "string" and #k <= 32 and utf8.len(k) ~= nil then
				if n >= JournalLogic.FIELDS_MAX then
					break
				end
				local clean = JournalLogic.sanitize(v, level + 1)
				if clean ~= nil then
					out[k] = clean
					n += 1
				end
			end
		end
		return out
	end
	return nil
end

-- A journal event, or nil for an unknown kind.
function JournalLogic.event(now: number, kind: string, data: { [string]: any }?): Event?
	if not JournalLogic.known(kind) or not finite(now) then
		return nil
	end
	local d = if data ~= nil then JournalLogic.sanitize(data) else nil
	return { t = math.floor(now), k = kind, d = d }
end

function JournalLogic.petOut(record: any, how: string, tradeId: string?): { [string]: any }
	return {
		id = record.id,
		sp = record.sp,
		va = record.va,
		sz = record.sz,
		st = record.stars,
		sk = record.sk,
		how = how,
		tr = tradeId,
	}
end

-- A load that settles a pending receipt is the same purchase, even if the server
-- that applied it first flushed its journal and then lost the next profile save.
-- Long purchase IDs retain their tail even if they cross a character boundary.
function JournalLogic.purchaseItem(key: string, id: string, recovered: boolean?): { [string]: any }
	local ref = clipped(id) or ""
	return {
		type = key,
		origin = "paid",
		n = 1,
		how = "buy",
		ref = ref,
		refTail = if #id > #ref then string.sub(id, #ref + 1) else nil,
		recovered = recovered,
	}
end

function JournalLogic.purchaseRef(ev: Event): string?
	if type(ev) ~= "table" then
		return nil
	end
	local d = ev.d
	if
		ev.k == "itemIn"
		and type(d) == "table"
		and d.origin == "paid"
		and (d.how == "buy" or d.how == "migrate")
		and type(d.ref) == "string"
		and d.ref ~= ""
	then
		return d.ref .. (if type(d.refTail) == "string" then d.refTail else "")
	end
	return nil
end

-- Appends `ev` to `buffer`; at BUFFER_MAX the oldest Coins window goes first, else the oldest event.
-- Returns how many events were dropped (0 or 1).
function JournalLogic.push(buffer: { Event }, ev: Event, max: number?): number
	local cap = max or JournalLogic.BUFFER_MAX
	local dropped = 0
	if #buffer >= cap then
		local at = 1
		for i, e in buffer do
			if e.k == "coins" then
				at = i
				break
			end
		end
		table.remove(buffer, at)
		dropped = 1
	end
	table.insert(buffer, ev)
	return dropped
end

-- Coins (per-minute aggregate) ---------------------------------------------------------------------------

-- Fold high-cardinality upgrade SKUs before the generic journal field cap.
local function sinks(out: { [string]: number }): { [string]: number }
	local n = 0
	for _ in out do
		n += 1
	end
	if n <= JournalLogic.FIELDS_MAX then
		return table.clone(out)
	end
	local sums: { [string]: number } = {}
	for sku, amount in out do
		local kind = string.match(sku, "^[^:]+") or sku
		sums[kind] = (sums[kind] or 0) + amount
	end
	return sums
end

-- The closed window as an event.
function JournalLogic.closeCoins(agg: Agg): Event
	return {
		t = agg.t0,
		k = "coins",
		d = {
			w = JournalLogic.COIN_WINDOW,
			b0 = agg.b0,
			first = agg.first,
			last = agg.last,
			refs = if agg.refs then table.clone(agg.refs) else nil,
			counterDrop = agg.counterDrop,
			inn = JournalLogic.sanitize(agg.inn),
			out = sinks(agg.out),
			bal = agg.bal,
			n = agg.n,
			wh = if agg.wh then JournalLogic.sanitize(agg.wh) else nil,
		},
	}
end

-- Adds one Coins change to the window of `now`. Returns the window and the previous window's event when
-- `now` falls in a new window. Sources are keyed by type, sinks by "type:sku" (the item bought). Flow "held"
-- (SAFE-05): Coins a paused source did not pay, by source type in `wh`; they move no balance and are not a
-- change (`n`).
function JournalLogic.addCoins(
	agg: Agg?,
	now: number,
	flow: string,
	amount: number,
	kind: string,
	sku: string,
	balance: number,
	ref: string?
): (Agg, Event?, Event?)
	local w = now - now % JournalLogic.COIN_WINDOW
	local closed: Event? = nil
	local cur = agg
	if cur and cur.t0 ~= w then
		closed = JournalLogic.closeCoins(cur)
		cur = nil
	end
	local before = if not finite(amount) or flow == "held"
		then balance
		elseif flow == "source" then balance - amount
		else balance + amount
	local big: Event? = nil
	local a: Agg = cur or { t0 = w, inn = {}, out = {}, bal = balance, n = 0, b0 = before, first = now, last = now }
	a.last = now
	if finite(amount) and amount > 0 and flow == "held" then
		local wh = a.wh or {}
		a.wh = wh
		wh[kind] = (wh[kind] or 0) + amount
	elseif finite(amount) and amount > 0 then
		if flow == "source" then
			a.inn[kind] = (a.inn[kind] or 0) + amount
		else
			local key = `{kind}:{string.sub(sku, 1, 24)}`
			a.out[key] = (a.out[key] or 0) + amount
		end
		if amount > before * 0.25 or amount > 1e9 then
			big = JournalLogic.event(
				now,
				"coinBig",
				{ flow = flow, kind = kind, sku = sku, amount = amount, b0 = before, bal = balance, ref = ref }
			)
		end
		if flow == "source" and kind ~= "Income" and kind ~= "Catch" then
			local refs = a.refs or {}
			local id = ref or (if kind ~= "CoinPack" then sku else "")
			if id ~= "" and #refs < 8 then
				table.insert(refs, string.sub(kind .. ":" .. id, 1, JournalLogic.STRING_MAX))
				a.refs = refs
			end
		end
		a.n += 1
	end
	if finite(balance) then
		a.bal = balance
	end
	return a, closed, big
end

-- Flush timing and budget ----------------------------------------------------------------------------------

-- Whether a buffer should flush now: FLUSH_EVENTS waiting, or anything waiting FLUSH_SECONDS + jitter.
function JournalLogic.due(count: number, lastFlush: number, now: number, jitter: number?): boolean
	if count <= 0 then
		return false
	end
	return count >= JournalLogic.FLUSH_EVENTS or now - lastFlush >= JournalLogic.FLUSH_SECONDS + (jitter or 0)
end

-- Whether the server's request budget allows a flush: a normal flush leaves RESERVE requests of both the
-- standard read and write budgets (UpdateAsync draws on both, docs "Data store error codes and limits") for
-- profile saves and trades; a final flush (leave, shutdown) needs one request.
function JournalLogic.budgetOk(read: number, write: number, final: boolean): boolean
	local need = if final then 1 else JournalLogic.RESERVE
	return finite(read) and finite(write) and math.min(read, write) >= need
end

-- Pages ---------------------------------------------------------------------------------------------------

function JournalLogic.size(value: any): number
	local ok, text = pcall(function()
		return HttpService:JSONEncode(value)
	end)
	return if ok then #text else math.huge
end

-- Splits a flush into appendable chunks (CHUNK_EVENTS and CHUNK_BYTES each).
function JournalLogic.split(events: { Event }): { { Event } }
	local chunks: { { Event } } = {}
	local cur: { Event } = {}
	local bytes = 1 -- one bracket plus a separator per entry, including the final bracket
	for _, original in events do
		local e = original
		local s = JournalLogic.size(e) + 1
		if s + 1 > JournalLogic.CHUNK_BYTES then
			-- Nested data can still exceed the entire chunk budget after the
			-- per-field limits. Count the loss without blocking subsequent rows.
			e = { t = e.t, k = "gap", d = { n = 1, reason = "oversize", kind = e.k } }
			s = JournalLogic.size(e) + 1
		end
		if #cur > 0 and (#cur >= JournalLogic.CHUNK_EVENTS or bytes + s > JournalLogic.CHUNK_BYTES) then
			table.insert(chunks, cur)
			cur = {}
			bytes = 1
		end
		table.insert(cur, e)
		bytes += s
	end
	if #cur > 0 then
		table.insert(chunks, cur)
	end
	return chunks
end

local function isPage(value: any): boolean
	return type(value) == "table" and finite(value.pn) and type(value.e) == "table"
end

-- The page transform for appending `chunk` (batch id `batch`) to page `pn`. Returns the value to store (nil:
-- store nothing) and the status: "new" (the slot was empty or held an older page of the ring, which this
-- page replaces), "append", "dup" (this batch is stored already), "full" (the caller moves to pn + 1) or
-- "ahead" (the slot holds a newer page; the third value is its number).
function JournalLogic.appendTo(
	old: any,
	userId: number,
	pn: number,
	chunk: { Event },
	batch: string
): (Page?, string, number?)
	if isPage(old) and old.pn > pn then
		return nil, "ahead", old.pn
	end
	if isPage(old) and old.pn == pn then
		local seen = if type(old.b) == "table" then old.b else {}
		if table.find(seen, batch) then
			return nil, "dup", nil
		end
		if #old.e + #chunk > JournalLogic.PAGE_EVENTS then
			return nil, "full", nil
		end
		local e = table.clone(old.e)
		for _, ev in chunk do
			table.insert(e, ev)
		end
		local b = table.clone(seen)
		table.insert(b, batch)
		while #b > JournalLogic.BATCH_MEMORY do
			table.remove(b, 1)
		end
		local page = { v = JournalLogic.VERSION, u = userId, pn = pn, e = e, b = b }
		if JournalLogic.size(page) > JournalLogic.PAGE_BYTES then
			return nil, "full", nil
		end
		return page, "append", nil
	end
	return { v = JournalLogic.VERSION, u = userId, pn = pn, e = table.clone(chunk), b = { batch } }, "new", nil
end

-- The head after page `pn` started at `t0` (the page number never goes down).
function JournalLogic.headAfter(old: any, userId: number, pn: number, t0: number): Head
	local pages: { [string]: HeadPage } = {}
	local cur = pn
	if type(old) == "table" and type(old.pages) == "table" then
		for k, v in old.pages do
			if type(k) == "string" and type(v) == "table" and finite(v.pn) and finite(v.t0) then
				pages[k] = { pn = v.pn, t0 = v.t0 }
			end
		end
		if finite(old.pn) and old.pn > cur then
			cur = old.pn
		end
	end
	local slot = tostring(JournalLogic.slotOf(pn))
	local held = pages[slot]
	if held == nil or held.pn <= pn then
		pages[slot] = { pn = pn, t0 = if held and held.pn == pn then math.min(held.t0, t0) else t0 }
	end
	return { v = JournalLogic.VERSION, u = userId, pn = cur, pages = pages }
end

-- The current page number a head names (1 for none).
function JournalLogic.headPn(head: any): number
	if type(head) == "table" and finite(head.pn) and head.pn >= 1 then
		return math.floor(head.pn)
	end
	return 1
end

-- The page numbers a head lists, oldest first (the admin console pages through them).
function JournalLogic.pagesOf(head: any): { HeadPage }
	local out: { HeadPage } = {}
	if type(head) == "table" and type(head.pages) == "table" then
		for _, v in head.pages do
			if type(v) == "table" and finite(v.pn) and finite(v.t0) then
				table.insert(out, { pn = v.pn, t0 = v.t0 })
			end
		end
	end
	table.sort(out, function(a, b)
		return a.pn < b.pn
	end)
	return out
end

-- Trade index ---------------------------------------------------------------------------------------------

-- Keep the newest decisions by trade time, including late settlements. Equal times
-- retain insertion order. An open retry cannot reverse a final decision.
function JournalLogic.indexAdd(old: any, userId: number, entry: IndexEntry): Index
	local ids: { IndexEntry } = {}
	local dropped = 0
	local found = false
	local id = string.sub(entry.id, 1, 64)
	local ordered = true
	local function insert(row: IndexEntry)
		if #ids > 0 and ids[#ids].at > row.at then
			ordered = false
		end
		table.insert(ids, row)
	end
	if type(old) == "table" and type(old.ids) == "table" then
		for _, e in old.ids do
			if type(e) == "table" and type(e.id) == "string" then
				local row = { id = e.id, at = tonumber(e.at) or 0, w = tonumber(e.w) or 0, s = tostring(e.s or "") }
				if e.id == id then
					if found then
						continue
					end
					found = true
					if row.s == "open" or entry.s ~= "open" then
						row.at, row.w, row.s = entry.at, entry.w, entry.s
					end
				end
				insert(row)
			end
		end
		dropped = tonumber(old.dropped) or 0
	end
	if not found then
		insert({ id = id, at = entry.at, w = entry.w, s = entry.s })
	end
	if not ordered then
		local sequence: { [IndexEntry]: number } = {}
		for i, row in ids do
			sequence[row] = i
		end
		table.sort(ids, function(a: IndexEntry, b: IndexEntry): boolean
			return if a.at == b.at then sequence[a] < sequence[b] else a.at < b.at
		end)
	end
	while #ids > JournalLogic.TRADE_INDEX_MAX do
		table.remove(ids, 1)
		dropped += 1
	end
	return { v = JournalLogic.VERSION, u = userId, ids = ids, dropped = dropped }
end

-- Admin queries -------------------------------------------------------------------------------------------

export type Query = {
	kinds: { [string]: boolean }?, -- nil: every kind
	from: number?, -- os.time bounds, inclusive
	to: number?,
	offset: number?, -- events skipped (after the filter, newest first)
	limit: number?,
}

-- Events of the given pages that match `q`, newest first, and how many match in all.
function JournalLogic.query(pages: { any }, q: Query): ({ Event }, number)
	local sorted = table.clone(pages)
	table.sort(sorted, function(a: any, b: any)
		return (a.pn or 0) < (b.pn or 0)
	end)
	local all: { Event } = {}
	local seq: { [Event]: number } = {}
	for _, page in sorted do
		if isPage(page) then
			for _, e in page.e do
				if type(e) == "table" and type(e.k) == "string" and finite(e.t) then
					local okKind = q.kinds == nil or q.kinds[e.k] == true
					local okFrom = q.from == nil or e.t >= q.from
					local okTo = q.to == nil or e.t <= q.to
					if okKind and okFrom and okTo then
						table.insert(all, e)
						seq[e] = #all
					end
				end
			end
		end
	end
	-- by time, then in stored order (a session that started on a stale page number appends out of order)
	table.sort(all, function(a: Event, b: Event): boolean
		if a.t ~= b.t then
			return a.t < b.t
		end
		return seq[a] < seq[b]
	end)
	local out: { Event } = {}
	local offset = math.max(0, math.floor(q.offset or 0))
	local limit = math.clamp(math.floor(q.limit or 50), 1, 200)
	local n = #all
	for i = n - offset, math.max(1, n - offset - limit + 1), -1 do
		table.insert(out, all[i])
	end
	return out, n
end

return JournalLogic
