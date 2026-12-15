--!strict
-- A paid staff debit has a separate, reversible review record. It is not
-- a violation, never changes suspicion score and cannot become a sanction.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Vouchers)
local Audit = require(script.Parent.AdminAudit)
local Security = require(script.Parent.ItemSecurity)
local Cases = {}

function Cases.rows(record: any, id: string): { any }
	if id:sub(1, 1) == "i" then
		return record.itemReviews or {}
	end
	local rows = table.clone(record.cases or {})
	for _, row in record.itemDrifts or {} do
		table.insert(rows, row)
	end
	return rows
end

function Cases.debit(port: any, target: number, entry: any, permit: any?): boolean
	local act = entry.act
	if
		entry.phase ~= "applied"
		or entry.target ~= target
		or type(entry.id) ~= "string"
		or #entry.id < 1
		or #entry.id > 48
		or type(entry.by) ~= "number"
		or entry.by <= 0
		or not act
		or act.k ~= "item"
		or act.origin ~= "paid"
		or type(act.delta) ~= "number"
		or act.delta % 1 ~= 0
		or act.delta >= 0
		or act.delta < -1000
		or not Config.byKey[act.sku]
		or Config.byKey[act.sku].earnedOnly
		or not entry.before
		or not entry.after
		or entry.before.units + act.delta ~= entry.after.units
	then
		return false
	end
	local accepted = false
	local ok = port.update("S_" .. target, function(record: any)
		accepted = false
		local data = record or {}
		local rows = data.itemReviews or {}
		for _, c in rows do
			if c.r == entry.id then
				accepted = true
				return nil
			end
		end
		local sent = if permit then permit.at else entry.at
		if (permit and permit.id ~= entry.id) or sent <= (data.itemReviewFloor or 0) then
			return nil
		end
		if #rows >= 20 then
			local slot = nil
			for i, c in rows do
				if permit and permit.retire == c.id and (c.overturned or (c.confirmed and permit.settled == c.r)) then
					slot = i
					break
				end
			end
			if not slot then
				return nil
			end
			local retired = table.remove(rows, slot)
			data.itemReviewFloor = math.max(data.itemReviewFloor or 0, retired.sent or retired.t)
		end
		data.itemReviewCount = (data.itemReviewCount or 0) + 1
		table.insert(rows, {
			id = "i" .. data.itemReviewCount,
			s = "item.debit",
			t = entry.at,
			sent = sent,
			r = entry.id,
			sku = act.sku,
			n = -act.delta,
		})
		data.itemReviews = rows
		data.rev = (data.rev or 0) + 1
		accepted = true
		return data
	end, target)
	return ok and accepted
end
-- One loaded profile owns all item changes. Before debiting anything, prove
-- there is room for the review. Retire only a dismissal or a persisted
-- restoration whose journal and applied audit are already complete.
function Cases.prepare(port: any, admin: any, target: number, message: any): any
	if
		type(message.by) ~= "number"
		or message.by <= 0
		or message.by % 1 ~= 0
		or type(message.at) ~= "number"
		or message.at % 1 ~= 0
		or message.at <= 0
		or #message.id == 0
		or #message.id > 48
	then
		return nil
	end
	local ok, record = port.get("S_" .. target)
	if not ok then
		return nil
	end
	local data = record or {}
	if message.at <= (data.itemReviewFloor or 0) then
		return nil
	end
	local rows = data.itemReviews or {}
	local permit: any = { at = message.at, id = message.id }
	for _, row in rows do
		if row.r == message.id then
			return nil
		end
	end
	if #rows < 20 then
		return permit
	end
	for _, row in rows do
		if row.overturned then
			permit.retire = row.id
			return permit
		end
	end
	local found, log = Audit.read(admin, target)
	if not found then
		return nil
	end
	for _, row in rows do
		if not row.confirmed then
			continue
		end
		for _, e in log do
			if
				e.phase == "applied"
				and e.id == `{target}-{row.id}-1`
				and e.target == target
				and e.ch == message.ch
				and e.act
				and e.act.k == "itemRestore"
				and e.act.caseId == row.id
			then
				permit.retire = row.id
				permit.settled = row.r
				return permit
			end
		end
	end
	return nil
end

-- The outbox and the deducted units must be included in the same save.
-- Only clear the pending marker after both idempotent store writes land.
function Cases.flush(sec: any, port: any, admin: any, confirm: (string) -> boolean): boolean
	local pending = sec.pendingDebit
	if not pending then
		return true
	end
	local e = pending.entry
	if not confirm(e.id) or sec.pendingDebit ~= pending then
		return false
	end
	if not Audit.append(admin, table.clone(e)) then
		return false
	end
	if not Cases.debit(port, e.target, e, pending.permit) then
		local request = table.clone(e)
		request.at = pending.permit.at
		local renewed = Cases.prepare(port, admin, e.target, request)
		if renewed then
			pending.permit = renewed
		end
		return false
	end
	if sec.pendingDebit == pending then
		sec.pendingDebit = nil
	end
	return true
end

-- Derive the amount from the saved lock and recompute it again under
-- the session lock. A staff hold or an obsolete case cannot authorize a purge.
function Cases.excess(d: any, tag: string, id: string): any
	local origin, key = string.match(tag, "^(%a+):([%w_%-]+)$")
	if not key or not Config.byKey[key] or (origin ~= "earned" and origin ~= "paid") then
		return nil
	end
	local lock = d.sec and d.sec.items and d.sec.items[tag]
	local proof = lock and (lock.proof or lock)
	if not proof or proof.r ~= "item.drift" or proof.c ~= id then
		return nil
	end
	local stats = if origin == "paid" then d.voucherStats else d.earnedStats
	local held = (if origin == "paid" then d.vouchers else d.earnedItems)[key] or 0
	local expected = (stats.got[key] or 0)
		+ (stats.admin[key] or 0)
		- (stats.used[key] or 0)
		- (stats.removed[key] or 0)
	if origin == "paid" then
		expected += (stats.bought[key] or 0) - (stats.given[key] or 0)
	end
	local n = held - expected - ((d.sec.itemCleared and d.sec.itemCleared[tag]) or 0)
	if n <= 0 or n > 1000 or n % 1 ~= 0 or n > lock.n or n ~= proof.n or n ~= lock.drift then
		return nil
	end
	return { k = "itemRemove", sku = key, origin = origin, n = n, caseId = id, excess = true }
end
-- Reconcile saved cases only after a successful security read. A staff
-- dismissal recognizes existing units and issues no new ones.
function Cases.reconcile(d: any, record: any)
	for tag, row in d.sec.items do
		local proof = row.proof or row
		if proof.r ~= "item.drift" then
			continue
		end
		local match = nil
		for _, c in Cases.rows(record, "c") do
			if c.s == "item.drift" and c.r == tag and (if proof.c then c.id == proof.c else c.t == proof.at) then
				if not match or tonumber(string.sub(c.id, 2)) > tonumber(string.sub(match.id, 2)) then
					match = c
				end
			end
		end
		if not match then
			if d.sec.itemDelta then
				d.sec.itemDelta[tag] = nil
			end
			continue
		end
		proof.c = match.id
		if not match.overturned or not match.overturnedBy or not match.decisionId then
			continue
		end
		local op = Cases.excess(d, tag, match.id)
		if op and match.release == op.n then
			local cleared = d.sec.itemCleared or {}
			cleared[tag] = (cleared[tag] or 0) + op.n
			d.sec.itemCleared = cleared
			Security.clearDrift(d, tag)
		elseif not match.release and d.sec.itemDelta then
			-- A pre-split decision contains no count. Preserve the hold for fresh review.
			d.sec.itemDelta[tag] = nil
		end
	end
end
return Cases
