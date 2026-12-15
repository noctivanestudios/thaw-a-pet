--!strict
-- SAFE-09. Trusted case reader supplies evidence. Console requests can select
-- a case, never an operation, holder, monetary value or replacement pet.
local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local Items = require(script.Parent.AdminItems)
local Actions = require(script.Parent.AdminActions)
local Trade = require(script.Parent.TradeJournal)
local Registry = require(script.Parent.PetReg)
local Origin = require(script.Parent.PetProvenance)
local Recovery = {}

local function copy(x: any): any
	if type(x) ~= "table" then
		return x
	end
	local c: any = {}
	for k, v in x do
		c[k] = copy(v)
	end
	return c
end
local function seal(t: any): any
	for _, v in t do
		if type(v) == "table" and not table.isfrozen(v) then
			seal(v)
		end
	end
	return table.freeze(t)
end
local function equal(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not equal(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end
local function whole(n: any): boolean
	return type(n) == "number" and n % 1 == 0 and n > 0 and n < 2 ^ 53
end
local function validId(id: any): boolean
	return type(id) == "string" and #id > 0 and #id <= 48 and string.match(id, "^[%w_%-]+$") ~= nil
end
local function count(map: any): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end
local function ledger(p: any, id: any): any
	assert(validId(id), "trade id")
	local l = p.ledger(id)
	assert(Trade.isLedger(l) and l.state == "committed" and l.id == id and l.a.u ~= l.b.u, "missing committed trade")
	return l
end
local function latest(rec: any): string?
	local pv = Origin.get(rec)
	return if pv.tr and #pv.tr > 0 then Origin.expand(pv.tr[#pv.tr]) else nil
end
local function balance(d: any): any
	return { coins = d.coins, pets = count(d.pets) }
end
-- No profile snapshot goes into the preview token. The transaction adapter
-- must run this same transform under the lock on current profiles.
local function change(step: any, profiles: any): any
	local before, after = {}, {}
	for _, u in step.users do
		local d = profiles[u]
		assert(d and (d.pendingTrade == nil or d.pendingTrade == ""), "profile unavailable or settling")
		before[tostring(u)] = balance(d)
	end
	local d = profiles[step.users[1]]
	local op = step.op
	local rest = 0
	if op.k == "coinsClaw" then
		assert(whole(op.amount) and (d.coins == 0 or whole(d.coins)), "amount")
		rest = math.max(0, op.amount - d.coins)
		d.coins = math.max(0, d.coins - op.amount)
	elseif Items.isCase(op) then
		local result = Items.recover(d, op)
		assert(result.ok, result.why)
		before[tostring(step.primary)].units = result.before.units
	elseif op.k == "petRemove" or op.k == "unfreeze" then
		local pet = d.pets[op.uid]
		local lock = if op.uid then pet and pet.fz else d.sec.tradeBlock
		assert(lock and lock.c == step.caseId, "review case changed")
		if op.uid then
			assert(pet.id == op.uid and latest(pet) == step.last, "holder changed")
			before[tostring(step.users[1])].record = copy(pet)
		end
		local result = Actions.apply(
			d,
			if op.k == "petRemove"
				then { k = "petRemove", uid = op.uid }
				else {
					k = "freeze",
					on = false,
					scope = if op.uid then "pet" else "account",
					uid = op.uid,
					caseId = step.caseId,
				},
			{
				now = step.at,
				preview = true,
				newId = function()
					error("creation denied")
				end,
			}
		)
		assert(result.ok, result.why or "refused")
		before[tostring(step.users[1])].lock = lock
	elseif op.k == "restoreGiven" or op.k == "tradeRevert" then
		local l = step.transfer
		for _, side in { l.a, l.b } do
			for _, rec in side.give do
				local held = profiles[side.u].pets[rec.id]
				local dest = if side == l.a then l.b.u else l.a.u
				assert(equal(held, rec) and not profiles[dest].pets[rec.id], "transfer changed")
				assert(not held.fz or held.fz.c == step.caseId, "foreign lock")
			end
		end
		for _, u in step.users do
			local profile = profiles[u]
			profile.pendingTrade = l.id
			local result = Trade.apply(profile, l, u, function()
				return false
			end)
			assert(
				result and #result.missing == 0 and count(profile.pets) <= Economy.COLLECTION_CAP,
				"transfer unavailable"
			)
		end
	else
		error("unknown recovery action")
	end
	for _, u in step.users do
		after[tostring(u)] = balance(profiles[u])
	end
	if Items.isCase(op) then
		after[tostring(step.primary)].units = (if op.origin == "earned" then d.earnedItems else d.vouchers)[op.sku] or 0
	end
	return { before = before, after = after, outstanding = rest }
end

local function getCase(p: any, primary: number, id: string): any
	assert(whole(primary) and validId(id) and #id <= 12 and string.match(id, "^[ci]%d+$"), "case id")
	local c = p.case(primary, id)
	assert(c and c.id == id and c.primary == primary and c.confirmed == true and not c.overturned, "case unavailable")
	assert(type(c.ops) == "table" and #c.ops > 0 and #c.ops <= 32 and count(c.ops) == #c.ops, "operations")
	return c
end
local function planKey(primary: number, id: string): string
	return `recovery_{primary}_{id}`
end
-- Once a plan is stored, its targets and transfer ids never change. A fresh
-- console preview may update the amounts for uncommitted steps only. The
-- receipt port must throw on an unavailable lookup, never guess "missing".
local function refresh(p: any, stored: any): any
	local updated = copy(stored)
	local drafts: any = {}
	local remaining = false
	local decided: any = {}
	updated.profiles = {}
	for _, step in updated.steps do
		local receipt, state = p.receipt(step)
		if receipt then
			assert(not remaining and equal(receipt, step.view), "recovery receipt conflict")
			if step.transfer then
				decided[step.transfer.id] = step.transfer
			end
		else
			remaining = true
			for _, u in step.users do
				if not drafts[u] then
					local current = assert(p.profile(u), "missing profile")
					drafts[u] = copy(current)
					local settled = decided[current.pendingTrade]
					if settled then
						local result = Trade.apply(drafts[u], settled, u, function()
							return false
						end)
						assert(result and #result.missing == 0, "committed transfer conflict")
					end
				end
			end
			if step.transfer then
				for _, u in step.users do
					local marker = drafts[u].pendingTrade
					if marker == step.transfer.id or (step.aborted and marker == step.aborted) then
						drafts[u].pendingTrade = ""
					end
				end
				if state == "aborted" then
					local replacement = p.newId()
					assert(
						validId(replacement) and #replacement == 36 and not p.ledger(replacement),
						"invalid replacement"
					)
					step.aborted = step.transfer.id
					step.transfer.id = replacement
					step.transfer.at = p.now()
				end
			end
			local view = change(step, drafts)
			for u, prev in step.view.before do
				assert(
					equal(prev.record, view.before[u].record) and equal(prev.lock, view.before[u].lock),
					"case evidence changed"
				)
			end
			step.view = view
		end
		for u, before in step.view.before do
			updated.profiles[u] = updated.profiles[u] or { before = before }
			updated.profiles[u].after = step.view.after[u]
		end
	end
	if not equal(updated.steps, stored.steps) then
		updated.revision = (stored.revision or 1) + 1
		return seal(updated)
	end
	return seal(stored)
end
local function build(p: any, primary: number, id: string): any
	local c = getCase(p, primary, id)
	local ok, old = p.plans.get(planKey(primary, id))
	assert(ok, "plan lookup unavailable")
	if old then
		assert(old.primary == primary and old.id == id and equal(old.ops, c.ops), "case changed")
		return refresh(p, old)
	end
	local plan: any =
		{ revision = 1, primary = primary, id = id, ops = copy(c.ops), steps = {}, profiles = {}, skipped = {} }
	local drafts: any = {}
	local function load(u: number): any
		assert(whole(u), "party")
		if not drafts[u] then
			local d = p.profile(u)
			assert(d and d.pets, "missing profile")
			drafts[u] = copy(d)
			plan.profiles[tostring(u)] = { before = balance(d) }
		end
		return drafts[u]
	end
	local touched: any = {}
	local function append(index: number, op: any, users: { number }, last: string?, transfer: any?)
		local key = `{primary}-{id}-{index}`
		local step: any = {
			key = key,
			receiptId = p.newId(),
			reviewer = c.confirmedBy,
			primary = primary,
			caseId = id,
			op = copy(op),
			users = users,
			last = last,
			transfer = transfer,
			at = c.t,
		}
		for _, u in users do
			load(u)
		end
		step.view = change(step, drafts)
		table.insert(plan.steps, step)
	end
	for i = 1, #c.ops do
		local op = c.ops[i]
		assert(type(op) == "table" and (op.caseId == nil or op.caseId == id), "foreign case")
		for field in op do
			assert(
				({
					k = true,
					uid = true,
					trade = true,
					amount = true,
					n = true,
					sku = true,
					origin = true,
					caseId = true,
					excess = true,
				} :: any)[field],
				"foreign field"
			)
		end
		local uid = op.uid
		if op.k == "coinsClaw" or Items.isCase(op) or (op.k == "unfreeze" and uid == nil) then
			append(i, op, { primary }, nil, nil)
		elseif op.k == "petRemove" or op.k == "unfreeze" then
			assert(validId(uid), "pet id")
			local tr = op.trade
			local holder = primary
			if not tr then
				local owned = load(primary).pets[uid]
				if owned then
					tr = latest(owned)
				else
					local row = p.registry(uid)
					assert(row and row.st == "trade", "no current holder")
					local chain = Registry.chain(uid, row.tr, p.ledger, 32)
					assert(not chain.issue and not chain.nextId, "incomplete chain")
					for _, hop in chain.hops do
						if hop.from == primary or hop.to == primary then
							tr = hop.id
							break
						end
					end
					assert(tr, "no relationship to case")
				end
			end
			if tr then
				local original = ledger(p, tr)
				local _, giver, receiver = Registry.transfer(original, uid)
				if giver ~= primary and receiver ~= primary then
					-- A duplicate may have reached a second holder from the same giver.
					local related = false
					for _, branch in c.ops do
						if branch.k == "petRemove" and branch.uid == uid and branch.trade and branch.trade ~= tr then
							local _, source, to = Registry.transfer(ledger(p, branch.trade), uid)
							if source == giver and to == primary then
								related = true
								break
							end
						end
					end
					assert(related, "unrelated holder")
				end
				assert(receiver, "pet absent from evidence")
				holder = receiver
				local row = p.registry(uid)
				if row and row.st == "trade" and row.tr ~= tr then
					local chain = Registry.chain(uid, row.tr, p.ledger, 32)
					assert(not chain.issue and not chain.nextId, "incomplete chain")
					for j, hop in chain.hops do
						if hop.id == tr then
							for k = 1, j - 1 do
								assert(chain.hops[k].from == chain.hops[k + 1].to, "broken chain")
							end
							holder = chain.hops[1].to
							tr = row.tr
							break
						end
					end
				end
			end
			append(i, op, { holder }, tr, nil)
		elseif op.k == "tradeRevert" or op.k == "restoreGiven" then
			local l = ledger(p, op.trade)
			assert(l.a.u == primary or l.b.u == primary, "unrelated trade")
			local used = touched[l.id] or {}
			assert(
				not used.all and (if op.k == "tradeRevert" then next(used) == nil else validId(uid) and not used[uid]),
				"repeated trade"
			)
			local suspect = if l.a.u == primary then l.a else l.b
			local other = if l.a.u == primary then l.b else l.a
			local limited = op.k == "restoreGiven"
			if limited then
				local _, from, to = Registry.transfer(l, uid)
				assert(from == other.u and to == primary, "not given to suspect")
				local held = load(primary).pets[uid]
				if not held or latest(held) ~= l.id then
					table.insert(plan.skipped, i)
					continue
				end
			else
				assert(not Trade.hasVouchers(l), "review voucher transfer separately")
			end
			local function side(src: any, dst: any): any
				local give = {}
				for _, card in src.give do
					if not limited or card.id == uid then
						local r = load(dst.u).pets[card.id]
						assert(r and r.sp == card.sp and latest(r) == l.id, "pet no longer held")
						table.insert(give, copy(r))
					end
				end
				return { u = dst.u, n = dst.n, un = dst.un, give = give }
			end
			-- Persist a normal compactable UUID for the actual ledger. The case
			-- and operation index identify the retry even after a server restart.
			local rid = p.newId()
			assert(validId(rid) and #rid == 36 and p.ledger(rid) == nil, "ledger id")
			local transfer = {
				v = 1,
				id = rid,
				state = "committed",
				at = p.now(),
				a = side(other, suspect),
				b = side(suspect, other),
				revert = l.id,
			}
			used[if limited then uid else "all"] = true
			touched[l.id] = used
			append(i, op, { primary, other.u }, nil, transfer)
		else
			error("unsupported action")
		end
	end
	for u, d in drafts do
		plan.profiles[tostring(u)].after = balance(d)
	end
	return seal(plan)
end
function Recovery.preview(p: any, primary: number, id: string): (any?, string?)
	local ok, value = pcall(build, p, primary, id)
	if not ok then
		return nil, tostring(value)
	end
	return value, nil
end

-- Only the server retains a plan. The receipt must be durable with its
-- mutation. Re-running an acknowledged step re-delivers its audit only.
function Recovery.commit(p: any, plan: any): any
	local report: any = { done = {}, failed = {}, pending = {} }
	local stopped = false
	for _, step in plan.steps do
		if stopped then
			table.insert(report.pending, step.key)
			continue
		end
		local ok, err = pcall(function()
			local c = getCase(p, plan.primary, plan.id)
			assert(c.confirmedBy == step.reviewer and equal(c.ops, plan.ops), "case changed")
			if step == plan.steps[1] then
				local matched = false
				local saved = p.plans.update(planKey(plan.primary, plan.id), function(old: any)
					local replacing = old ~= nil
						and (old.revision or 1) + 1 == plan.revision
						and old.primary == plan.primary
						and old.id == plan.id
						and equal(old.ops, plan.ops)
						and #old.steps == #plan.steps
					if replacing then
						for i, prior in old.steps do
							local proposed = plan.steps[i]
							local expected = prior.transfer
							if expected and proposed.aborted == expected.id and proposed.transfer then
								expected = table.clone(expected)
								expected.id = proposed.transfer.id
								expected.at = proposed.transfer.at
							end
							if
								prior.key ~= proposed.key
								or not equal(prior.users, proposed.users)
								or not equal(expected, proposed.transfer)
							then
								replacing = false
								break
							end
						end
					end
					matched = (old == nil and plan.revision == 1) or replacing or equal(old, plan)
					if matched and (not old or replacing) then
						return copy(plan)
					end
					return nil
				end)
				assert(saved and matched, "different recovery already started")
			end
			local receipt = p.transact(step, function(live: any)
				local work: any = {}
				for _, u in step.users do
					work[u] = copy(live[u])
				end
				local result = change(step, work)
				assert(equal(result, step.view), "stale preview")
				return work, result
			end, plan.revision, plan.ops)
			assert(receipt and equal(receipt, step.view), "missing receipt")
			assert(p.audit(step.key, step.op, receipt, step), "audit pending")
		end)
		if ok then
			table.insert(report.done, step.key)
		else
			stopped = true
			table.insert(report.failed, { key = step.key, why = tostring(err) })
		end
	end
	return report
end
Recovery.sameEvidence = equal
function Recovery.prepareSingle(step: any, profile: any): any
	assert(not step.transfer and #step.users == 1, "single step only")
	local work = copy(profile)
	local view = change(step, { [step.users[1]] = work })
	assert(equal(view, step.view), "stale step")
	return work
end
return Recovery
