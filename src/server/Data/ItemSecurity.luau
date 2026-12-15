--!strict
-- R48 / INV-02. All counts are per origin. No callback or service runs during a stack mutation.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Vouchers)
local ItemSecurity = {}

local function valid(n: any): boolean
	return type(n) == "number" and n >= 0 and n <= 9007199254740991 and n % 1 == 0
end

local function units(p: any, key: string, origin: string): number?
	local def = Config.byKey[key]
	if not def then
		return nil
	end
	local stack = if origin == "earned"
		then p.earnedItems
		elseif origin == "paid" and not def.earnedOnly then p.vouchers
		else nil
	if type(stack) ~= "table" then
		return nil
	end
	local n = stack[key]
	return if n == nil then 0 elseif valid(n) then n else nil
end

function ItemSecurity.set(
	p: any,
	key: string,
	origin: string,
	n: number,
	reason: string,
	at: number,
	caseId: string
): (boolean, string?)
	local size = if type(reason) == "string" then utf8.len((string.gsub(reason, "^%s*(.-)%s*$", "%1"))) else nil
	if reason == "item.drift" or not size or size < 5 or size > 200 then
		return false, "reason (5-200 characters)"
	end
	local held = units(p, key, origin)
	if not held or not valid(n) or n > held or not valid(at) or type(caseId) ~= "string" or caseId == "" then
		return false, "invalid item freeze"
	end
	local tag = origin .. ":" .. key
	local sec = p.sec
	if type(sec) ~= "table" or (sec.items ~= nil and type(sec.items) ~= "table") then
		return false, "invalid security record"
	end
	local locks = sec.items or {}
	if n == 0 then
		if not locks[tag] then
			return false, "no review lock"
		end
		local row = locks[tag]
		if row.r == "item.drift" then
			return false, "drift requires a matching case"
		end
		if row.drift and not row.proof then
			return false, "drift review pending"
		end
		locks[tag] = row.proof
	else
		if locks[tag] then
			return false, "already under review"
		end
		locks[tag] = { n = n, r = reason, at = at, c = caseId }
	end
	sec.items = locks
	return true, nil
end

function ItemSecurity.repair(p: any, log: { string })
	local sec = p.sec
	if type(sec) ~= "table" then
		assert(sec == nil, "invalid security record")
		sec = {}
		p.sec = sec
	end
	if type(sec.items) ~= "table" then
		table.insert(log, "sec.items")
		sec.items = {}
	end
	for tag, row in sec.items do
		local origin, key = string.match(tostring(tag), "^(%a+):(%w+)$")
		local held = if origin and key then units(p, key, origin) else nil
		local n = if held
				and type(row) == "table"
				and type(row.r) == "string"
				and row.r ~= ""
				and type(row.n) == "number"
				and row.n > 0
				and row.n < math.huge
			then math.min(held, math.floor(row.n))
			else 0
		if n > 0 and row.proof and valid(row.drift) and not row.reserved then
			row.reserved = math.max(0, math.floor(row.n) - row.drift)
		end
		if n == 0 or row.n ~= n then
			table.insert(log, "sec.items." .. tostring(tag))
			if n == 0 then
				sec.items[tag] = nil
			else
				row.n = n
			end
		end
	end
end

-- The same committed trade may be seen again after a receiver disconnects. Remember
-- the last 20 trades per affected SKU, independently of later manual releases.
function ItemSecurity.anomaly(p: any, key: string, n: number, tradeId: string, now: number): (boolean, string?)
	local held = units(p, key, "paid")
	if not held or not valid(n) or n == 0 or not valid(now) or type(tradeId) ~= "string" or tradeId == "" then
		return false, "invalid anomaly"
	end
	local sec = p.sec
	if type(sec) ~= "table" or type(sec.items) ~= "table" then
		return false, "invalid security record"
	end
	local memory = if type(sec.itemTrades) == "table" then sec.itemTrades else {}
	local seen = if type(memory[key]) == "table" then memory[key] else {}
	if table.find(seen, tradeId) then
		return true, nil
	end
	if held == 0 then
		return false, "no units left"
	end
	local tag = "paid:" .. key
	local row = sec.items[tag]
	if row and row.r == "item.drift" then
		local drift = row.drift or row.n
		sec.items[tag] = {
			n = math.min(held, drift + n),
			r = "trade.anomaly",
			at = now,
			c = tradeId,
			drift = drift,
			proof = row,
			reserved = math.min(n, held - drift),
		}
	elseif row then
		if row.drift then
			row.reserved = math.min(held - row.drift, (row.reserved or row.n - row.drift) + n)
		end
		row.n = math.min(held, row.n + n)
	else
		sec.items[tag] = { n = math.min(held, n), r = "trade.anomaly", at = now, c = tradeId }
	end
	table.insert(seen, tradeId)
	while #seen > 20 do
		table.remove(seen, 1)
	end
	memory[key], sec.itemTrades = seen, memory
	return true, nil
end

function ItemSecurity.clearDrift(p: any, tag: string)
	local row = p.sec.items[tag]
	if row then
		local keep = if row.r == "item.drift" then 0 else row.reserved or (row.n - (row.drift or 0))
		if keep > 0 then
			row.n = math.min(row.n, keep)
			row.proof, row.drift, row.reserved = nil, nil, nil
		else
			p.sec.items[tag] = nil
		end
	end
	if p.sec.itemDelta then
		p.sec.itemDelta[tag] = nil
	end
end

-- Record the discrepancy, not the current balance. Legitimate grants and debits move
-- both sides equally and must not reopen a case. A balanced load clears the marker.
function ItemSecurity.check(p: any, now: number): { any }
	local sec = p.sec
	local previous = if type(sec.itemDelta) == "table" then sec.itemDelta else {}
	local deltas: { [string]: number } = {}
	local changes: { any } = {}
	for _, def in Config.list do
		local key = def.key
		for _, origin in { "earned", "paid" } do
			local held = units(p, key, origin)
			if held == nil then
				continue
			end
			local s = if origin == "earned" then p.earnedStats else p.voucherStats
			local expected = (s.got[key] or 0) + (s.admin[key] or 0) - (s.used[key] or 0) - (s.removed[key] or 0)
			if origin == "paid" then
				expected += (s.bought[key] or 0) - (s.given[key] or 0)
			end
			local tag = origin .. ":" .. key
			local row = sec.items[tag]
			expected += (sec.itemCleared and sec.itemCleared[tag]) or 0
			local delta = held - expected
			if delta <= 0 and row and (row.drift or row.r == "item.drift") then
				ItemSecurity.clearDrift(p, tag)
			end
			if delta == 0 then
				continue
			end
			deltas[tag] = delta
			local n = math.min(delta, held)
			if previous[tag] == delta then
				if n <= 0 then
					continue
				end
				-- Pre-split profiles can reuse a pure case only at its original quantity.
				if row and row.r == "item.drift" and row.n == n and not row.drift then
					row.drift = n
				end
				if
					row
					and row.drift == n
					and row.n >= n
					and (row.r == "item.drift" or (row.proof and row.proof.n == n))
				then
					continue
				end
			end
			local change: any = { type = key, origin = origin, expected = expected, held = held }
			if n > 0 then
				-- New object per signal. A late callback cannot rebind a more recent quantity.
				local proof = { n = n, drift = n, r = "item.drift", at = now }
				change.lock = proof
				if row and row.r ~= "item.drift" then
					local old = if valid(row.drift) then math.min(row.drift, row.n) else 0
					row.reserved = row.reserved or (row.n - old)
					row.n = math.min(held, row.reserved + n)
					row.drift, row.proof = n, proof
				else
					sec.items[tag] = proof
				end
			end
			table.insert(changes, change)
		end
	end
	sec.itemDelta = if next(deltas) then deltas else nil
	return changes
end

return ItemSecurity
