--!strict
-- All item operations run on a locked server profile or a private preview copy.
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.Vouchers)
local Vouchers = require(Shared.Logic.VoucherLogic)
local Security = require(script.Parent.ItemSecurity)
local Journal = require(script.Parent.JournalLogic)
local Index = require(script.Parent.JournalStore)
local ItemCases = require(script.Parent.ItemCases)
local Items = {}

local function validStack(key: any, origin: any): boolean
	local def = if type(key) == "string" then Config.byKey[key] else nil
	return def ~= nil and (origin == "earned" or (origin == "paid" and not def.earnedOnly))
end

local function validDelta(n: any): boolean
	return type(n) == "number" and n % 1 == 0 and n ~= 0 and math.abs(n) <= 1000
end

function Items.validate(act: any): (boolean, string?)
	for field in act do
		if field ~= "k" and field ~= "sku" and field ~= "origin" and field ~= "delta" then
			return false, "unexpected argument"
		end
	end
	local origin = if act.origin == nil then "earned" else act.origin
	if not validStack(act.sku, origin) or not validDelta(act.delta) then
		return false, "invalid item"
	end
	if origin == "paid" and act.delta > 0 then
		return false, "paid grants require a recovery case"
	end
	return true, nil
end

function Items.validLock(act: any): boolean
	return validStack(act.sku, act.origin)
		and ((act.on == true and validDelta(act.n) and act.n > 0) or (act.on == false and act.n == 0))
end

local function result(ok: boolean, why: string?, before: any, after: any): any
	return { ok = ok, why = why, before = before, after = after, added = {}, removed = {} }
end

-- Only the authoritative preview supplies this snapshot. A later anomaly
-- can enlarge a reservation without replacing its original case identifier.
function Items.reviewSnapshot(d: any, act: any): any
	local items = d and d.sec and d.sec.items
	local row = items and items[act.origin .. ":" .. act.sku]
	if not row or type(row.c) ~= "string" or row.c == "" then
		return nil
	end
	local trades = if act.origin == "paid" then d.sec.itemTrades else nil
	local recent = trades and trades[act.sku]
	return {
		lastTrade = if recent then recent[#recent] else nil,
		c = row.c,
		n = row.n,
		at = row.at,
		drift = row.drift,
		reserved = row.reserved,
		proof = if row.proof then row.proof.c else nil,
	}
end

function Items.freeze(d: any, act: any, ctx: any): any
	local tag = act.origin .. ":" .. act.sku
	local locks = d.sec and d.sec.items
	local before = { stack = tag, lock = locks and locks[tag] }
	if not act.on then
		local row = before.lock
		if act.caseId and (not row or row.c ~= act.caseId) then
			return result(false, "case changed", before, nil)
		end
		local expected = act.reviewSnapshot
		if expected ~= nil then
			local current = Items.reviewSnapshot(d, act)
			if not current or type(expected) ~= "table" then
				return result(false, "review changed", before, nil)
			end
			for _, field in { "c", "at", "n", "drift", "reserved", "proof", "lastTrade" } do
				if current[field] ~= expected[field] then
					return result(false, "review changed", before, nil)
				end
			end
		end
	end
	local ok, why
	if ctx.system and act.code == "trade.anomaly" and act.origin == "paid" and act.on then
		ok, why = Security.anomaly(d, act.sku, act.n, act.caseId, ctx.now)
	else
		ok, why = Security.set(
			d,
			act.sku,
			act.origin,
			act.n,
			if ctx.preview then "preview" else ctx.reason,
			ctx.now,
			act.caseId or ctx.auditId or (if ctx.preview then "preview" else nil)
		)
	end
	return result(ok, why, before, if ok then { stack = tag, lock = d.sec.items and d.sec.items[tag] } else nil)
end

local function change(d: any, key: string, origin: string, delta: number, escrow: number): any
	if not validStack(key, origin) or not validDelta(delta) or (d.pendingTrade and d.pendingTrade ~= "") then
		return result(false, "invalid item or settling trade", nil, nil)
	end
	local stack = if origin == "paid" then d.vouchers else d.earnedItems
	local stats = if origin == "paid" then d.voucherStats else d.earnedStats
	if type(stack) ~= "table" or type(stats) ~= "table" then
		return result(false, "item data unavailable", nil, nil)
	end
	local before = { sku = key, origin = origin, units = stack[key] or 0 }
	if delta > 0 then
		if not Vouchers.adminGrant(d, key, origin, delta) then
			return result(false, "item grant refused", nil, nil)
		end
	else
		local removed = stats.removed
		local old = if type(removed) == "table" then removed[key] or 0 else nil
		if
			type(old) ~= "number"
			or old % 1 ~= 0
			or old < 0
			or old > 9007199254740991 + delta
			or not Vouchers.take(d, key, origin, -delta, escrow)
		then
			return result(false, "missing, offered or held item", nil, nil)
		end
		removed[key] = old - delta
	end
	return result(true, nil, before, { sku = key, origin = origin, units = stack[key] or 0 })
end

function Items.apply(d: any, act: any, ctx: any): any
	local ok, why = Items.validate(act)
	if not ok then
		return result(false, why, nil, nil)
	end
	if
		not ctx.preview
		and (type(ctx.reason) ~= "string" or #ctx.reason > 200 or #string.gsub(ctx.reason, "^%s*(.-)%s*$", "%1") < 5)
	then
		return result(false, "reason (5-200 characters)", nil, nil)
	end
	local origin = act.origin or "earned"
	local escrow = if origin == "paid" and ctx.offered then ctx.offered(act.sku) else 0
	return change(d, act.sku, origin, act.delta, escrow)
end

function Items.isCase(op: any): boolean
	return op.k == "voucherRemove" or op.k == "itemRemove" or op.k == "itemRestore"
end

-- Only Recovery calls this with an operation from the confirmed case.
function Items.recover(d: any, op: any): any
	local legacy = op.k == "voucherRemove"
	local n = if legacy then op.amount else op.n
	local origin = if legacy and op.origin == nil then "paid" else op.origin
	assert(
		Items.isCase(op) and validDelta(n) and n > 0 and (if legacy then op.n == nil else op.amount == nil),
		"invalid case quantity"
	)
	assert(op.k ~= "itemRestore" or origin == "paid", "invalid restore origin")
	if op.excess then
		local tag = origin .. ":" .. op.sku
		local proof = ItemCases.excess(d, tag, op.caseId)
		assert(op.k == "itemRemove" and proof and proof.n == n, "excess changed")
		-- Only the unaccounted units leave. Debiting the lifetime counter too
		-- would manufacture the same discrepancy at the next login.
		local stack = if origin == "paid" then d.vouchers else d.earnedItems
		local units = stack[op.sku]
		stack[op.sku] = if units == n then nil else units - n
		Security.clearDrift(d, tag)
		return result(true, nil, { units = units }, { units = units - n })
	end
	local r = change(d, op.sku, origin, if op.k == "itemRestore" then n else -n, 0)
	if r.ok and op.k == "itemRestore" then
		Vouchers.holdRestored(d, op.sku, n)
	end
	return r
end

function Items.event(op: any, ref: string): (string, any)
	local manual = op.k == "item"
	local credit = if manual then op.delta > 0 else op.k == "itemRestore"
	return if credit then "itemIn" else "itemOut",
		{
			type = op.sku,
			origin = op.origin or (if manual then "earned" else "paid"),
			n = if manual then math.abs(op.delta) else op.n or op.amount,
			how = if manual then "admin" else "case",
			ref = ref,
		}
end
-- Online and offline recovery must persist the same journal batch before
-- marking a case applied. A failed append is retried using the saved receipt.
function Items.journalCase(port: any, step: any, now: number): boolean
	local kind, fields = Items.event(step.op, step.caseId)
	local event = Journal.event(now, kind, fields)
	local pn = Index.readPn(port, step.primary)
	if not pn or not event then
		return false
	end
	local ok = Index.append(port, step.primary, pn, { event }, step.key)
	return ok
end

-- Player card quantities are from the last saved profile. An offer is
-- session-only, so never present a guessed zero for an active server.
function Items.card(d: any, now: number, online: boolean, beat: any, userId: number): { any }
	local offers = if online
			and type(beat) == "table"
			and type(beat.at) == "number"
			and beat.at <= now
			and now - beat.at <= 45
			and type(beat.offers) == "table"
		then beat.offers[tostring(userId)]
		else nil
	local known = not online or type(offers) == "table"
	local rows = {}
	local function units(t: any, key: string): number
		local n = type(t) == "table" and t[key]
		return if type(n) == "number" and n >= 0 and n < math.huge then math.floor(n) else 0
	end
	local function stats(t: any, key: string): any
		local out = {}
		for _, field in { "bought", "got", "given", "used", "admin", "removed" } do
			out[field] = units(if type(t) == "table" then t[field] else nil, key)
		end
		return out
	end
	for _, def in Config.list do
		local sku = def.key
		local paid, earned = units(d.vouchers, sku), units(d.earnedItems, sku)
		local locks = d.sec and d.sec.items
		local function frozen(origin: string): number
			return units(if type(locks) == "table" then locks[origin .. ":" .. sku] else nil, "n")
		end
		local held = if type(d.voucherHolds) == "table" then Vouchers.held(d, sku, now) else 0
		table.insert(rows, {
			sku = sku,
			paid = paid,
			earned = earned,
			held = held,
			free = if known then math.max(0, paid - held - frozen("paid") - units(offers, sku)) else "unknown",
			offered = if known then units(offers, sku) else "unknown",
			paidFrozen = frozen("paid"),
			earnedFrozen = frozen("earned"),
			paidStats = stats(d.voucherStats, sku),
			earnedStats = stats(d.earnedStats, sku),
		})
	end
	return rows
end
return Items
