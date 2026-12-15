--!strict
-- R48, version 6. Server-side profile operations with no yields. Never use a client view as a ledger.
local Freeze = require(script.Parent.FreezeLogic)
local Economy = require(script.Parent.Parent.Config.Economy)
local Vouchers = require(script.Parent.Parent.Config.Vouchers)
local PurchaseLogic = require(script.Parent.PurchaseLogic)

local VoucherLogic = {}

type Hold = { t: string, n: number, u: number }

local function count(n: any): boolean
	return type(n) == "number" and n >= 0 and n <= 9007199254740991 and n % 1 == 0
end

local function balance(map: any, key: string): number?
	if type(map) ~= "table" then
		return nil
	end
	local n = map[key]
	return if n == nil then 0 elseif count(n) then n else nil
end

-- A grant and its lifetime counter are changed together. Receipts can exceed the prompt limit.
local function grant(profile: any, key: string, origin: string, n: number, admin: boolean): boolean
	local def = Vouchers.byKey[key]
	if not def or not count(n) or n == 0 then
		return false
	end
	local stack, stats, column
	if origin == "earned" then
		stack, stats, column = profile.earnedItems, profile.earnedStats, "got"
	elseif origin == "paid" and not def.earnedOnly then
		stack, stats, column = profile.vouchers, profile.voucherStats, "bought"
	else
		return false
	end
	local counters = if type(stats) == "table" then stats[if admin then "admin" else column] else nil
	local had, received = balance(stack, key), balance(counters, key)
	if not had or not received or not count(had + n) or not count(received + n) then
		return false
	end
	stack[key], counters[key] = had + n, received + n
	return true
end

function VoucherLogic.add(profile: any, key: string, origin: string, n: number): boolean
	return grant(profile, key, origin, n, false)
end

-- Only a server-approved recovery case may call this for paid units.
function VoucherLogic.adminGrant(profile: any, key: string, origin: string, n: number): boolean
	return grant(profile, key, origin, n, true)
end

function VoucherLogic.frozen(profile: any, key: string, origin: string): number
	local sec = profile.sec
	if sec == nil then
		return 0
	end
	if type(sec) ~= "table" or Freeze.held(profile, os.time()) then
		return math.huge
	end
	if sec.items == nil then
		return 0
	end
	if type(sec.items) ~= "table" then
		return math.huge
	end
	local row = sec.items[origin .. ":" .. key]
	if row == nil then
		return 0
	end
	return if type(row) == "table" and count(row.n) then row.n else math.huge
end

function VoucherLogic.held(profile: any, key: string, now: number): (number, number?)
	local n, earliest = 0, nil :: number?
	for _, row in profile.voucherHolds do
		if row.t == key and row.u > now then
			n += row.n
			earliest = math.min(earliest or row.u, row.u)
		end
	end
	return n, earliest
end

-- Never shorten a hold. At capacity make room for a different SKU by consolidating two
-- rows of the same type. Unknown historical types must keep their own reservations.
local function roomFor(rows: { Hold }, key: string, now: number): (boolean, number?, number?)
	if #rows < 64 then
		return true
	end
	local first: { [string]: number } = {}
	local a, b
	for i, row in rows do
		if row.t == key or row.u <= now then
			return true
		end
		local j = first[row.t]
		if j and not a and count(rows[j].n + row.n) then
			a, b = j, i
		end
		first[row.t] = i
	end
	return a ~= nil, a, b
end

local function hold(profile: any, key: string, n: number, expiry: number)
	local rows = profile.voucherHolds
	local now = os.time()
	local room, a, b = roomFor(rows, key, now)
	assert(room, "no room for voucher reservation")
	if a and b then
		local target, other = rows[a], rows[b]
		target.u = math.max(target.u, other.u)
		target.n += other.n
		table.remove(rows, b)
	end
	local merge = nil
	for i = #rows, 1, -1 do
		local row = rows[i]
		if row.u <= now then
			table.remove(rows, i)
		elseif row.t == key and (row.u == expiry or not merge) then
			merge = row
		end
	end
	if merge and (#rows >= 64 or merge.u == expiry) then
		merge.n += n
		merge.u = math.max(merge.u, expiry)
	else
		table.insert(rows, { t = key, n = n, u = expiry })
	end
end

-- Case restorations follow the same trade delay as newly granted paid units.
function VoucherLogic.holdRestored(profile: any, key: string, n: number)
	hold(profile, key, n, os.time() + Vouchers.TRADE_HOLD_SECONDS)
end

function VoucherLogic.purchase(profile: any, key: string, at: number): boolean
	if not count(at) or type(profile.voucherHolds) ~= "table" then
		return false
	end
	local now = os.time()
	local expiry = at + Vouchers.TRADE_HOLD_SECONDS
	if not count(expiry) or (expiry > now and not roomFor(profile.voucherHolds, key, now)) then
		return false
	end
	if not VoucherLogic.add(profile, key, "paid", 1) then
		return false
	end
	if expiry > now then
		hold(profile, key, 1, expiry)
	end
	return true
end

function VoucherLogic.available(profile: any, key: string, origin: string, escrow: number): number
	local def = Vouchers.byKey[key]
	if not def or not count(escrow) then
		return 0
	end
	local units
	if origin == "earned" and escrow == 0 then
		units = balance(profile.earnedItems, key)
	elseif origin == "paid" and not def.earnedOnly then
		units = balance(profile.vouchers, key)
	end
	return math.max(0, (units or 0) - VoucherLogic.frozen(profile, key, origin) - escrow)
end

function VoucherLogic.tradable(profile: any, key: string, now: number): number
	if Freeze.blocked(profile, now) then
		return 0
	end
	return math.max(0, VoucherLogic.available(profile, key, "paid", 0) - VoucherLogic.held(profile, key, now))
end

function VoucherLogic.take(profile: any, key: string, origin: string, n: number, escrow: number): (boolean, { any }?)
	if
		not count(n)
		or n == 0
		or (profile.pendingTrade ~= "" and profile.pendingTrade ~= nil)
		or VoucherLogic.available(profile, key, origin, escrow) < n
	then
		return false, nil
	end
	local stack = if origin == "earned" then profile.earnedItems else profile.vouchers
	local removed = {}
	if origin == "paid" then
		local left = n
		local rows = profile.voucherHolds
		for i = #rows, 1, -1 do
			local row = rows[i]
			if row.t == key and row.u > os.time() then
				local used = math.min(left, row.n)
				table.insert(removed, { n = used, u = row.u })
				row.n -= used
				if row.n == 0 then
					table.remove(rows, i)
				end
				left -= used
				if left == 0 then
					break
				end
			end
		end
	end
	local left = stack[key] - n
	stack[key] = if left > 0 then left else nil
	return true, removed
end

function VoucherLogic.check(profile: any, key: string, ctx: any): (string?, string?)
	local def = Vouchers.byKey[key]
	if
		not def
		or not count(ctx.now)
		or not count(ctx.now + PurchaseLogic.BOOST_MAX_SECONDS)
		or (def.kind == "coins" and not count(ctx.seen))
	then
		return nil, "args"
	end
	if profile.pendingTrade and profile.pendingTrade ~= "" then
		return nil, "in trade"
	end
	if Freeze.held(profile, ctx.now) then
		return nil, "Under review"
	end
	if def.rateBoost and ctx.restricted ~= false then
		return nil, "Not available for your account"
	end
	local origin = if VoucherLogic.available(profile, key, "earned", 0) > 0 then "earned" else "paid"
	if origin == "paid" and VoucherLogic.available(profile, key, "paid", ctx.escrow or 0) == 0 then
		if count(ctx.escrow) and ctx.escrow > 0 and VoucherLogic.available(profile, key, "paid", 0) > 0 then
			return nil, "in trade"
		end
		if VoucherLogic.frozen(profile, key, "earned") > 0 or VoucherLogic.frozen(profile, key, "paid") > 0 then
			return nil, "Under review"
		end
		return nil, "unavailable"
	end
	local stats = if origin == "paid" then profile.voucherStats else profile.earnedStats
	local used = if type(stats) == "table" then balance(stats.used, key) else nil
	if not used or not count(used + 1) then
		return nil, "invalid state"
	end
	if def.kind == "unlock" then
		if ctx.owned or profile.unlocks[key] then
			return nil, "Already yours"
		end
	elseif def.kind == "boost" then
		if def.field == "incomeUntil" and ctx.rushBlocked then
			return nil, "Income at cap"
		end
		local current = balance(profile.boosts, (assert(def.field, "missing boost field")))
		if
			not current
			or not PurchaseLogic.hasRoom(
				current,
				ctx.now,
				assert(def.minutes, "missing duration") * 60,
				PurchaseLogic.BOOST_MAX_SECONDS
			)
		then
			return nil, "Boost full (4 h max)"
		end
	elseif def.kind == "coins" then
		if not count(ctx.amount) or ctx.amount == 0 or ctx.amount < ctx.seen then
			return nil, "Amount changed"
		end
		if not count(profile.coins) or profile.coins > Economy.MAX_COINS - ctx.amount then
			return nil, "Coins full"
		end
	elseif def.kind == "festival" then
		if
			not PurchaseLogic.hasRoom(
				ctx.festivalUntil,
				ctx.now,
				assert(def.minutes, "missing duration") * 60,
				PurchaseLogic.FESTIVAL_MAX_SECONDS
			)
		then
			return nil, "Festival full"
		end
	else
		return nil, "args"
	end
	return origin, nil
end

-- credit is the server's synchronous Wallet.add adapter. No save or remote between check and debit.
function VoucherLogic.use(profile: any, key: string, ctx: any): (any?, string?)
	local origin, why = VoucherLogic.check(profile, key, ctx)
	if not origin then
		return nil, why
	end
	local def = Vouchers.byKey[key]
	local stats = if origin == "paid" then profile.voucherStats else profile.earnedStats
	local stack = if origin == "paid" then profile.vouchers else profile.earnedItems
	local units = stack[key]
	local ok, removed = VoucherLogic.take(profile, key, origin, 1, if origin == "paid" then ctx.escrow or 0 else 0)
	assert(ok, "item changed within use")
	local before = stats.used[key]
	stats.used[key] = (before or 0) + 1
	if def.kind == "coins" then
		-- Journal the credit against the actual debit. No yield between these mutations.
		local sent, credited = pcall(ctx.credit, ctx.amount, origin, stats.used[key], units)
		if not sent or not credited then
			stats.used[key] = before
			stack[key] = units
			for _, row in assert(removed, "missing debit rows") do
				hold(profile, key, row.n, row.u)
			end
			return nil, "unavailable"
		end
	elseif def.kind == "unlock" then
		profile.unlocks[key] = ctx.now
	elseif def.kind == "boost" then
		local field = assert(def.field, "missing boost field")
		profile.boosts[field] = math.max(profile.boosts[field] or 0, ctx.now)
			+ assert(def.minutes, "missing duration") * 60
	end
	return { origin = origin, key = key, removed = removed, before = before, used = stats.used[key] }, nil
end

function VoucherLogic.restoreFestival(profile: any, debit: any)
	assert(Vouchers.byKey[debit.key].kind == "festival", "festival only")
	local paid = debit.origin == "paid"
	local stack = if paid then profile.vouchers else profile.earnedItems
	local stats = if paid then profile.voucherStats else profile.earnedStats
	assert(stats.used[debit.key] == debit.used, "festival use changed during save")
	stats.used[debit.key] = debit.before
	stack[debit.key] = (stack[debit.key] or 0) + 1
	for _, row in debit.removed do
		if row.u > os.time() then
			hold(profile, debit.key, row.n, row.u)
		end
	end
end

function VoucherLogic.totalPaid(profile: any): number
	local total = 0
	for _, units in profile.vouchers do
		if count(units) then
			total += units
		end
	end
	return total
end

function VoucherLogic.useEarnedRush(profile: any, key: string, now: number): (boolean, string?)
	local def = Vouchers.byKey[key]
	if not def or not def.earnedOnly then
		return false, "args"
	end
	local debit, why = VoucherLogic.use(profile, key, { now = now })
	return debit ~= nil, why
end

-- Load repair on a disposable copy. v5 has no item ledger and must never be
-- backfilled by this function. A missing catalogue entry is not evidence of loss.
local function ensureMap(parent: any, field: string, path: string, log: { string }): any
	if type(parent[field]) ~= "table" then
		parent[field] = {}
		table.insert(log, path)
	end
	return parent[field]
end

local function whole(n: any): number
	return if type(n) == "number" and n > 0 and n < math.huge then math.floor(n) else 0
end

local function repairOrigin(profile: any, items: string, stats: string, columns: { string }, log: { string })
	local stack = ensureMap(profile, items, items, log)
	local ledger = ensureMap(profile, stats, stats, log)
	for _, field in columns do
		local path = `{stats}.{field}`
		local counters = ensureMap(ledger, field, path, log)
		for key, n in counters do
			local repaired = whole(n)
			if n ~= repaired then
				counters[key] = repaired
				table.insert(log, `{path}.{key}`)
			end
		end
	end
	for key, n in stack do
		if Vouchers.byKey[key] then
			local units = whole(n)
			if n ~= units or units == 0 then
				-- A fraction, NaN or a negative balance contains no extra whole
				-- units. Never invent a debit to make lifetime totals line up.
				stack[key] = if units > 0 then units else nil
				table.insert(log, `{items}.{key}`)
			end
		end
	end
end

-- A hold may be shared by a retired product. Keep the type until expiry.
-- Compact only when necessary and never unlock any unit early.
local function repairHolds(profile: any, now: number, log: { string })
	local holds = ensureMap(profile, "voucherHolds", "voucherHolds", log)
	local indexes: { number } = {}
	for index, row in holds do
		if
			count(index)
			and index > 0
			and type(row) == "table"
			and type(row.t) == "string"
			and row.t ~= ""
			and count(row.n)
			and row.n > 0
			and count(row.u)
			and row.u > now
		then
			table.insert(indexes, index)
		else
			table.insert(log, `voucherHolds.{index}`)
		end
	end
	table.sort(indexes)
	local kept: { Hold } = {}
	local excess = #indexes - 64
	local first: { [string]: Hold } = {}
	for _, index in indexes do
		local row: Hold = holds[index]
		local existing = first[row.t]
		if excess > 0 and existing then
			excess -= 1
			assert(count(existing.n + row.n), "item hold exceeds exact integer range")
			existing.n += row.n
			existing.u = math.max(existing.u, row.u)
			table.insert(log, `voucherHolds.{index}.merged`)
		else
			assert(#kept < 64, "too many distinct item holds to repair safely")
			local copy = { t = row.t, n = row.n, u = row.u }
			table.insert(kept, copy)
			first[row.t] = copy
			if index ~= #kept then
				table.insert(log, `voucherHolds.{index}.moved`)
			end
		end
	end
	profile.voucherHolds = kept
end

function VoucherLogic.sanitize(profile: any, now: number): { string }
	assert((profile.version == 6 or profile.version == 7) and count(now), "expected v6/v7 item profile and load time")
	local log: { string } = {}
	repairOrigin(profile, "vouchers", "voucherStats", { "bought", "used", "given", "got", "admin", "removed" }, log)
	repairOrigin(profile, "earnedItems", "earnedStats", { "got", "used", "admin", "removed" }, log)
	local unlocks = ensureMap(profile, "unlocks", "unlocks", log)
	for key, stamp in unlocks do
		if not count(stamp) then
			unlocks[key] = now
			table.insert(log, `unlocks.{key}`)
		end
	end
	repairHolds(profile, now, log)
	return log
end

return VoucherLogic
