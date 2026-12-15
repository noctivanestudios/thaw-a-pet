--!strict
-- The console can request a confirmed case, never a list of corrections.
-- Locks and final saves use the same ProfileStore boundary as Locked.
local Data = game:GetService("ServerScriptService").GameData
local Stores = require(Data.Stores)
local Gate = require(Data.AdminGate)
local Recovery = require(Data.Recovery)
local Inbox = require(Data.RecoveryInbox)
local Trade = require(Data.TradeJournal)
local Audit = require(Data.AdminAudit)
local Index = require(Data.JournalStore)
local Journal = require(Data.JournalLogic)
local Days = require(Data.EconomyDays)
local Items = require(Data.AdminItems)
local ItemCases = require(Data.ItemCases)
local DebitProof = require(Data.DebitProof)
local Registry = require(Data.PetReg)
local Origin = require(Data.PetProvenance)
local Shared = game:GetService("ReplicatedStorage").Shared
local Pets = require(Shared.Config.Pets)
local Economy = require(Shared.Logic.EconomyLogic)
local Kind = {}

-- A live server aggregates its own debit. An offline debit instead saves its
-- timestamp with the profile receipt, so a later retry can finish both ledgers
-- even if the owner has joined or left in the meantime.
local function postDebit(ch: any, step: any, view: any, at: number): boolean
	local uid = step.primary
	local owner = tostring(uid)
	local balance = view.after[owner].coins
	local amount = view.before[owner].coins - balance
	if amount == 0 then
		return true
	end
	local batch = "claw-" .. step.receiptId
	local w, _, big = Journal.addCoins(nil, at, "sink", amount, "Admin", "recovery", balance, step.receiptId)
	local closed = Journal.closeCoins(w)
	local events = { closed }
	if big then
		table.insert(events, big)
	end
	local pn = Index.readPn(ch.journal, uid)
	if not pn then
		return false
	end
	-- Batch IDs expire sooner than the events. Look for this receipt
	-- across retained pages after a retry, including after a rollover.
	local linked = false
	for n = pn, math.max(1, pn - Journal.SLOTS + 1), -1 do
		local ok, page = Index.readPage(ch.journal, uid, n)
		if not ok then
			return false
		end
		if page then
			for _, event in page.e do
				if event.k == "coins" and event.d and event.d.recovery == step.receiptId then
					local t0 = page.e[1].t
					if
						not ch.journal.update(Journal.headKey(uid), function(old: any)
							return Journal.headAfter(old, uid, n, t0)
						end, uid)
					then
						return false
					end
					linked = true
					break
				end
			end
		end
		if linked then
			break
		end
	end
	local detail = assert(closed.d, "missing debit details")
	detail.recovery = step.receiptId
	if not linked and not Index.append(ch.journal, uid, pn, events, batch) then
		return false
	end
	local rows = {}
	Days.add(rows, closed)
	return ch.security.update(Days.key(uid), function(old: any)
		return Days.encode(Days.merge(Days.decode(old), uid, batch, rows))
	end, uid)
end

local function valueAtReturn(rec: any): (number?, string?)
	local sp = Pets.byId[rec.sp]
	if not sp then
		return nil, nil
	end
	return Economy.petIncome(rec, sp :: any), (sp :: any).rarity
end

-- Full records in the sealed plan protect the stale-preview comparison.
-- Only the public, immutable transfer record reaches the trades store.
local function returnLedger(l: any, ch: any, admin: any, reason: string): any
	local out = table.clone(l)
	for _, key in { "a", "b" } do
		local side = l[key]
		local give = {}
		for _, held in side.give do
			table.insert(give, Trade.auditCard(held, valueAtReturn))
		end
		out[key] = {
			u = side.u,
			n = Trade.bytePrefix(side.n or "", 32),
			un = if side.un then Trade.bytePrefix(side.un, 32) else nil,
			give = give,
		}
	end
	out.m = {
		job = Trade.bytePrefix(game.JobId or "", 40),
		place = game.PlaceId or 0,
		ch = ch.id,
		admin = admin.userId,
		adminName = admin.name,
		reason = Trade.bytePrefix(reason, 200),
		revert = l.revert,
	}
	assert(Trade.isLedger(out), "invalid return ledger")
	return out
end

local function read(port: any, key: string): any
	local ok, value = port.get(key)
	assert(ok, "store unavailable")
	return value
end
-- A successful settlement may outlive its audit write. Prove the exact
-- sequence of committed owners outside UpdateAsync before repairing that
-- audit. A sibling fork, missing ledger or excessive depth stays pending.
local function settledAncestor(job: Registry.Job, latest: any, ledger: (string) -> any): boolean
	if not latest or latest.st ~= "trade" or type(latest.h) ~= "number" or type(latest.tr) ~= "string" then
		return false
	end
	local depth = latest.h - job.row.h + 1
	if depth < 2 or depth > 16 or depth % 1 ~= 0 then
		return false
	end
	local hops = Registry.chain(job.uid, latest.tr, ledger, depth).hops
	if #hops ~= depth or hops[depth].id ~= job.row.tr then
		return false
	end
	for i = 2, depth do
		if hops[i].to ~= hops[i - 1].from then
			return false
		end
	end
	return true
end
local function evidence(ch: any, uid: number, id: string): any
	local rec = read(ch.security, "S_" .. uid)
	if not rec then
		return nil
	end
	local found: any = nil
	for _, row in ItemCases.rows(rec, id) do
		if row.id == id then
			if found or row.confirmed ~= true or row.overturned or not Gate.userId(row.confirmedBy) then
				return nil
			end
			found = table.clone(row)
		end
	end
	return found
end

-- A receipt already saved with the mutation can still repair its audit after
-- the original debit ages out. New grants require the original evidence.
local function verifyDebit(ch: any, step: any, c: any, actor: number)
	assert(c and c.confirmedBy == step.reviewer and Recovery.sameEvidence(c.ops, { step.op }), "approval changed")
	assert(DebitProof.matches(ch.admin, ch.id, step.primary, c), "item evidence unavailable or changed")
	assert(Inbox.stillApproved(ch.security, step.primary, c), "approval changed")
	assert(Inbox.authorized(ch.staff, actor, step.reviewer, step.primary, step.users[1]), "approval changed")
end

local function legacyRestore(step: any): boolean
	return step.op.k == "itemRestore" and step.caseId:sub(1, 1) ~= "i"
end

-- The ledger is the commit receipt for a transfer. Both pending markers
-- must already be durable. A later join also settles this standard journal.
local function decide(ch: any, l: any): any
	local decision = nil
	local ok = ch.trades.update(Trade.key(l.id), function(old: any): any
		decision = old or l
		if old == nil then
			return l
		end
		return nil
	end)
	assert(ok and decision, "ledger outcome unknown")
	return decision
end
local function checkTransfer(l: any, stored: any)
	assert(
		Trade.isLedger(stored)
			and stored.state == "committed"
			and stored.id == l.id
			and stored.revert == l.revert
			and stored.a.u == l.a.u
			and stored.b.u == l.b.u,
		"transfer conflict"
	)
	for _, side in { "a", "b" } do
		assert(#stored[side].give == #l[side].give, "transfer count")
		for i, r in l[side].give do
			assert(stored[side].give[i].id == r.id, "transfer identity")
		end
	end
end
local function receipt(d: any, step: any): boolean
	local seen = d.sec and d.sec.recoveries
	return seen and seen[step.receiptId] == true or false
end

local function locked(deps: any, ch: any, step: any, body: any): any
	local sessions: any = {}
	local order = table.clone(step.users)
	table.sort(order)
	local ok, value = pcall(function()
		for _, uid in order do
			local s, err = deps.lock(ch, uid)
			assert(s, err or "session busy")
			sessions[uid] = s
			local issue = deps.prepare(s)
			assert(not issue, issue)
		end
		return body(sessions)
	end)
	local released = true
	for _, s in sessions do
		local closed, saved = pcall(deps.finish, s)
		if not closed or not saved then
			released = false
		end
	end
	assert(ok, value)
	assert(released, "final save unconfirmed")
	return value
end

local function ports(deps: any, ch: any, admin: any, reason: string): any
	local p: any = { plans = ch.security, newId = deps.newId, now = deps.now }
	p.case = function(u: number, id: string)
		local c = evidence(ch, u, id)
		if c then
			c.primary = u
		end
		return c
	end
	p.ledger = function(id: string)
		return read(ch.trades, Trade.key(id))
	end
	p.registry = function(uid: string)
		return read(ch.petReg, "R_" .. uid)
	end
	p.profile = function(uid: number)
		local profile, err = deps.view(ch, uid)
		assert(profile and profile.Data, err or "missing profile")
		return profile.Data
	end
	p.receipt = function(step: any)
		if step.transfer then
			local l = p.ledger(step.transfer.id)
			if not l then
				return nil
			end
			if l.state == "aborted" and l.id == step.transfer.id then
				return nil, "aborted"
			end
			checkTransfer(step.transfer, l)
			return step.view
		end
		return if receipt(p.profile(step.users[1]), step) then step.view else nil
	end
	p.transact = function(step: any, apply: any, revision: number, ops: any)
		if not step.transfer then
			local uid = step.users[1]
			local current, err = deps.view(ch, uid)
			assert(current and current.Data, err or "profile unavailable")
			if receipt(current.Data, step) then
				return step.view
			end
			assert(not legacyRestore(step), "item evidence unavailable or changed")
			if current.Session then
				if step.caseId:sub(1, 1) == "i" then
					verifyDebit(ch, step, evidence(ch, step.primary, step.caseId), admin.userId)
				end
				local msg = {
					kind = "recovery",
					ch = ch.id,
					primary = step.primary,
					caseId = step.caseId,
					id = step.receiptId,
					key = step.key,
					rev = revision,
					by = admin.userId,
					reason = reason,
				}
				assert(ch.profiles:MessageAsync(Stores.profileKey(uid), msg), "delivery failed")
				error("queued for the active server, check the receipt before continuing")
			end
		end
		return locked(deps, ch, step, function(sessions: any)
			local function active()
				for _, s in sessions do
					assert(s:IsActive(), "session lost")
				end
			end
			active()
			local l = step.transfer
			local existing = if l then p.ledger(l.id) else nil
			if existing then
				checkTransfer(l, existing)
				for uid, s in sessions do
					if s.Data.pendingTrade == l.id then
						assert(
							Trade.apply(s.Data, existing, uid, function()
								return false
							end),
							"settlement refused"
						)
					end
				end
				return step.view
			end
			local live: any = {}
			for uid, s in sessions do
				if not l and receipt(s.Data, step) then
					return step.view
				end
				live[uid] = s.Data
				if l and (s.Data.pendingTrade == l.id or (step.aborted and s.Data.pendingTrade == step.aborted)) then
					if step.aborted and s.Data.pendingTrade == step.aborted then
						local prior = p.ledger(step.aborted)
						assert(
							prior and prior.state == "aborted" and prior.id == step.aborted,
							"aborted transfer changed"
						)
					end
					live[uid] = table.clone(s.Data)
					live[uid].pendingTrade = ""
				end
			end
			local work, result = apply(live)
			if l then
				for i, uid in step.users do
					local other = step.users[3 - i]
					assert(
						Index.indexTrade(ch.journal, uid, { id = l.id, at = l.at, w = other, s = "open" }),
						"trade index unavailable"
					)
				end
				for _, s in sessions do
					active()
					s.Data.pendingTrade = l.id
					assert(
						deps.saveWait(s, function(saved: any)
							return saved.pendingTrade == l.id
						end),
						"pending save unconfirmed"
					)
				end
			end
			local c = evidence(ch, step.primary, step.caseId)
			assert(c and c.confirmedBy == step.reviewer and Recovery.sameEvidence(c.ops, ops), "approval changed")
			if step.caseId:sub(1, 1) == "i" then
				verifyDebit(ch, step, c, admin.userId)
			else
				assert(Inbox.stillApproved(ch.security, step.primary, c), "approval changed")
				for _, target in step.users do
					assert(
						Inbox.authorized(ch.staff, admin.userId, step.reviewer, step.primary, target),
						"approval changed"
					)
				end
			end
			active()
			if l then
				checkTransfer(l, decide(ch, returnLedger(l, ch, admin, reason)))
			else
				local sec = work[step.users[1]].sec
				sec.recoveries = sec.recoveries or {}
				sec.recoveries[step.receiptId] = true
				if step.op.k == "coinsClaw" then
					sec.offlineClaws = sec.offlineClaws or {}
					sec.offlineClaws[step.receiptId] = deps.now()
				end
			end
			active()
			for uid, s in sessions do
				s.Data = work[uid]
			end
			return result
		end)
	end
	p.audit = function(key: string, op: any, result: any, step: any)
		local claw = op.k == "coinsClaw"
		if claw or Items.isCase(op) then
			-- The same durable receipt drives offline and active-session replay.
			local prior, log = Audit.read(ch.admin, step.primary)
			if not prior then
				return false
			end
			for _, row in log do
				if
					row.id == key
					and row.phase == "applied"
					and row.target == step.primary
					and row.act.caseId == step.caseId
				then
					return Audit.append(ch.admin, row)
				end
			end
			if claw then
				local d = p.profile(step.primary)
				assert(receipt(d, step), "unconfirmed debit")
				local at = d.sec.offlineClaws and d.sec.offlineClaws[step.receiptId]
				if at and not postDebit(ch, step, result, at) then
					return false
				end
			elseif not Items.journalCase(ch.journal, step, deps.now()) then
				return false
			end
		end
		if step.transfer then
			-- A decided transfer can outlive either index write. Recover both
			-- summaries even when the audit itself has already been appended.
			local transfer = step.transfer
			for i, uid in step.users do
				if
					not Index.indexTrade(ch.journal, uid, {
						id = transfer.id,
						at = transfer.at,
						w = step.users[3 - i],
						s = "committed",
					})
				then
					return false
				end
			end
			local auditOk, log = Audit.read(ch.admin, step.primary)
			if not auditOk then
				return false
			end
			for _, row in log do
				if
					row.id == key
					and row.phase == "applied"
					and row.target == step.primary
					and row.act.caseId == step.caseId
				then
					-- Reconcile a possibly interrupted feed append. Do not rewind the
					-- registry if the returned pet has already changed hands again.
					return Audit.append(ch.admin, row)
				end
			end
			local l = step.transfer
			for _, side in { l.a, l.b } do
				for _, card in side.give do
					local moved = table.clone(card)
					moved.pv = Origin.hop(card, l.id)
					local job = Registry.job(moved, l.id, l.at, "trade", side.u)
					if job then
						local status = nil
						local conflicting: any = nil
						local ok = ch.petReg.update(job.key, function(old: any): any
							if old and old.tr ~= job.previous and old.tr ~= l.id then
								conflicting = old
								status = "conflict"
								return nil
							end
							local row, why = Registry.transform(old, job.row)
							status = why
							return row
						end)
						if ok and status == "conflict" and settledAncestor(job, conflicting, p.ledger) then
							continue
						end
						if not ok or (status ~= "first" and status ~= "next" and status ~= "repeat") then
							return false
						end
					end
				end
			end
		end
		return Audit.append(ch.admin, {
			id = key,
			phase = "applied",
			at = deps.now(),
			by = admin.userId,
			byName = admin.name,
			target = step.primary,
			act = {
				k = op.k,
				caseId = step.caseId,
				uid = op.uid,
				trade = op.trade,
				sku = op.sku,
				amount = op.amount or op.n,
				origin = op.origin,
			},
			reason = reason,
			ch = ch.id,
			via = "place",
			before = result.before,
			after = result.after,
			note = "Outstanding " .. result.outstanding,
		})
	end
	return p
end
function Kind.new(deps: any)
	return {
		preview = function(admin: any, ch: any, args: any): (any?, any?, string?)
			local u = Gate.userId(args.target)
			if not u then
				return nil, nil, "target"
			end
			local p = ports(deps, ch, admin, "")
			local plan, why = Recovery.preview(p, u, args.caseId)
			if not plan then
				return nil, nil, why
			end
			local parties = {}
			for id in plan.profiles do
				table.insert(parties, tonumber(id))
			end
			local steps = {}
			local profiles = {}
			for uid, summary in plan.profiles do
				profiles[uid] = {
					before = Audit.balances({ summary.before })[1],
					after = Audit.balances({ summary.after })[1],
				}
			end
			for _, step in plan.steps do
				if legacyRestore(step) then
					local ok, saved = pcall(p.receipt, step)
					if not ok or not saved then
						return nil, nil, "item evidence unavailable or changed"
					end
				end
				local changes = table.clone(step.view)
				changes.before = Audit.balances(step.view.before)
				changes.after = Audit.balances(step.view.after)
				table.insert(steps, { op = step.op, users = step.users, changes = changes })
			end
			return { target = u, caseId = args.caseId, parties = parties, plan = plan },
				{ target = u, caseId = args.caseId, profiles = profiles, steps = steps, skipped = plan.skipped },
				nil
		end,
		commit = function(admin: any, ch: any, payload: any, reason: string): (any?, string?)
			local result = Recovery.commit(ports(deps, ch, admin, reason), payload.plan)
			if #result.failed > 0 then
				for _, failure in result.failed do
					local why = tostring(failure.why)
					failure.why = "Step not confirmed. Review again."
					for _, label in
						{
							"queued for the active server",
							"session busy",
							"is in use",
							"profile unavailable or settling",
							"case changed",
							"stale preview",
							"ledger outcome unknown",
							"audit pending",
							"final save unconfirmed",
							"approval changed",
							"item evidence unavailable or changed",
						}
					do
						if string.find(why, label, 1, true) then
							failure.why = label
							break
						end
					end
				end
				return result, "Review the pending recovery steps"
			end
			return result, nil
		end,
	}
end
return Kind
