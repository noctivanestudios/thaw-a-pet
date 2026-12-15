--!strict
-- SAFE-08. Fold only closed minute windows. coinBig is drill-down detail, never another movement.
local Days = {}

function Days.key(userId: number): string
	return `E_{userId}`
end

local function total(map: any): number
	local n = 0
	for _, amount in map or {} do
		n += amount
	end
	return n
end

function Days.drift(d: any): number?
	if type(d.b0) ~= "number" then
		return nil -- older pages predate reconciliation
	end
	-- Start plus all credits can exceed the exact integer range even if
	-- every wallet balance is valid. Compare signed movements instead.
	return (d.bal - d.b0) - (total(d.inn) - total(d.out))
end

local function add(dst: any, src: any)
	for key, amount in src or {} do
		local kind = string.match(key, "^[^:]+") or key
		dst[kind] = (dst[kind] or 0) + amount
	end
end

-- A partial batch and a persisted ring use the same rows. Keep first and last times
-- so an older server's delayed leave write cannot change a newer closing balance.
local function fold(rows: { any }, r: any)
	for _, row in rows do
		if row.day == r.day then
			local prepend = r.last == row.first and r.bal == row.b0 and row.bal ~= r.b0
			if r.first < row.first or prepend then
				row.first, row.b0 = r.first, r.b0
			end
			if r.last > row.last or (r.last == row.last and not prepend) then
				row.last, row.bal = r.last, r.bal
			end
			row.n += r.n
			row.drift += r.drift
			add(row.inn, r.inn)
			add(row.out, r.out)
			return
		end
	end
	local copy = table.clone(r)
	copy.inn, copy.out = {}, {}
	add(copy.inn, r.inn)
	add(copy.out, r.out)
	table.insert(rows, copy)
	table.sort(rows, function(a: any, b: any)
		return a.day > b.day
	end)
	if #rows > 35 then
		table.remove(rows)
	end
end

function Days.add(rows: { any }, event: any)
	local d = event.d
	local drift = Days.drift(d)
	fold(rows, {
		day = math.floor(event.t / 86400),
		first = d.first or event.t,
		last = d.last or event.t,
		b0 = d.b0,
		bal = d.bal,
		n = 1,
		drift = if drift and drift ~= 0 or d.counterDrop then 1 else 0,
		inn = d.inn,
		out = d.out,
	})
end

-- v2 stores field names once per ledger. Base 36 keeps all 35 days and 32 retry
-- ids below budget even with all currency types present and large whole balances.
local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
local function compact(n: number): string
	assert(n >= 0 and n < math.huge and n % 1 == 0, "invalid amount")
	local out = ""
	repeat
		local i = n % 36 + 1
		out = string.sub(digits, i, i) .. out
		n = math.floor(n / 36)
	until n == 0
	return out
end

function Days.encode(v: any): any
	local fields = {} :: { string }
	local seen = {} :: { [string]: boolean }
	for _, r in v.days do
		for _, kind in { "inn", "out" } do
			for source in r[kind] do
				local key = kind .. ":" .. source
				if not seen[key] then
					table.insert(fields, key)
					seen[key] = true
				end
			end
		end
	end
	table.sort(fields)
	local days = {} :: { string }
	for _, r in v.days do
		local values = {
			compact(r.day),
			compact(r.first),
			compact(r.last),
			compact(r.b0),
			compact(r.bal),
			compact(r.n),
			compact(r.drift),
		}
		for _, key in fields do
			table.insert(values, compact(r[string.sub(key, 1, 3)][string.sub(key, 5)] or 0))
		end
		table.insert(days, table.concat(values, "."))
	end
	return { v = 2, u = v.u, days = days, fields = fields, ids = v.ids, claws = v.claws }
end

function Days.decode(v: any): any
	if not v or v.v == 1 then
		return v
	end
	assert(v.v == 2 and type(v.fields) == "table" and type(v.days) == "table", "unexpected ledger format")
	local rows = {}
	for _, line in v.days do
		local values = string.split(line, ".")
		assert(#values == 7 + #v.fields, "invalid ledger row")
		local function num(i: number): number
			return assert(tonumber(values[i], 36), "invalid ledger number")
		end
		local row: any = {
			day = num(1),
			first = num(2),
			last = num(3),
			b0 = num(4),
			bal = num(5),
			n = num(6),
			drift = num(7),
			inn = {},
			out = {},
		}
		for i, key in v.fields do
			local amount = num(i + 7)
			if amount > 0 then
				row[string.sub(key, 1, 3)][string.sub(key, 5)] = amount
			end
		end
		table.insert(rows, row)
	end
	return { v = 1, u = v.u, days = rows, ids = v.ids, claws = v.claws }
end

function Days.merge(old: any, userId: number, id: string, batch: { any }): any
	local result: any = { v = 1, u = userId, days = {}, ids = {} }
	if old ~= nil then
		assert(
			old.v == 1 and old.u == userId and type(old.days) == "table" and type(old.ids) == "table",
			"unexpected ledger"
		)
		if table.find(old.ids, id) or (old.claws and old.claws[id]) then
			return old
		end
		result.ids = table.clone(old.ids)
		if old.claws then
			result.claws = table.clone(old.claws)
		end
		for _, r in old.days do
			fold(result.days, r)
		end
	end
	for _, r in batch do
		fold(result.days, r)
	end
	-- A case can be retried weeks after the profile save. Keep its debit
	-- identity for the lifetime of that day, independently of hourly IDs.
	if string.sub(id, 1, 5) == "claw-" then
		assert(#batch == 1, "one recovery window required")
		result.claws = result.claws or {}
		result.claws[id] = batch[1].day
	end
	table.insert(result.ids, id)
	if result.claws and #result.days == 35 then
		for key, day in result.claws do
			if day < result.days[35].day then
				result.claws[key] = nil
			end
		end
	end
	if #result.ids > 32 then
		table.remove(result.ids, 1)
	end
	return result
end

return table.freeze(Days)
