--!strict
-- A console decision references an existing hard-signal case. It neither
-- encodes profile operations nor applies an account restriction.
local Gate = require(game:GetService("ServerScriptService").GameData.AdminGate)
local Data = game:GetService("ServerScriptService").GameData
local Audit = require(Data.AdminAudit)
local Reg = require(Data.PetReg)
local Trade = require(Data.TradeJournal)
local Stores = require(Data.Stores)
local ItemCases = require(Data.ItemCases)
local DebitProof = require(Data.DebitProof)
local Recovery = require(Data.Recovery)
local Journal = require(Data.JournalLogic)
local Index = require(Data.JournalStore)
local Days = require(Data.EconomyDays)
local CaseKind = {}

-- EconomyGuard writes "<window start> <signed difference>". A rate warning,
-- counter drop or model cap cannot establish an amount to take from a player.
local function positiveWindow(signal: any, ref: any): (number?, number?)
	if signal ~= "econ.drift" or type(ref) ~= "string" then
		return nil, nil
	end
	local window, difference = string.match(ref, "^(%d+) (%d+)$")
	if not window or not difference then
		return nil, nil
	end
	local at, delta = tonumber(window), tonumber(difference)
	if
		not at
		or at >= 2 ^ 53
		or at % Journal.COIN_WINDOW ~= 0
		or not delta
		or delta <= 0
		or delta >= 2 ^ 53
		or `{at} {delta}` ~= ref
	then
		return nil, nil
	end
	return at, delta
end

local function validCoins(value: any): boolean
	return type(value) == "number" and value >= 0 and value < 2 ^ 53 and value % 1 == 0
end

local function validAmounts(totals: any): boolean
	if type(totals) ~= "table" then
		return false
	end
	local sum = 0
	for kind, amount in totals do
		if type(kind) ~= "string" or kind == "" or not validCoins(amount) then
			return false
		end
		sum += amount
	end
	return validCoins(sum)
end

local function driftProof(ch: any, target: number, at: number, delta: number): any
	local ok, head = Index.readHead(ch.journal, target)
	if not ok or not head or head.u ~= target then
		return nil
	end
	local proof: { pn: number, window: any }? = nil
	for _, page in Journal.pagesOf(head) do
		local success, block = Index.readPage(ch.journal, target, page.pn)
		if not success or not block or block.u ~= target then
			return nil
		end
		for _, ev in block.e do
			if ev.k == "coins" and ev.t == at and ev.d then
				local d = ev.d
				if
					type(d) ~= "table"
					or not validCoins(d.b0)
					or not validCoins(d.bal)
					or not validAmounts(d.inn)
					or not validAmounts(d.out)
				then
					return nil
				end
				if Days.drift(d) == delta then
					if proof or d.w ~= Journal.COIN_WINDOW then
						return nil
					end
					proof = { pn = page.pn, window = ev }
				end
			end
		end
	end
	return proof
end
-- Only a matching system audit and two committed ledger branches may
-- propose removal of the conflicting copy. A separate admin preview
-- still requires the holder's exact case lock. Never touch the other branch.
local function proposal(ch: any, target: number, c: any): any
	if c.ops or type(c.r) ~= "string" then
		return nil
	end
	if c.s == "item.drift" then
		local ok, op = pcall(function()
			local prof = ch.profiles:GetAsync(Stores.profileKey(target))
			return if prof and prof.Data then ItemCases.excess(prof.Data, c.r, c.id) else nil
		end)
		return if ok and op then { op } else nil
	end
	if c.s ~= "pet.dupe" or not ch.admin then
		return nil
	end
	local ok, log = Audit.read(ch.admin, target)
	if not ok then
		return nil
	end
	for _, entry in log do
		local a = entry.act
		if
			entry.by == 0
			and entry.phase == "applied"
			and entry.target == target
			and entry.ch == ch.id
			and a
			and a.k == "pet.dupe"
			and a.uid == c.r
			and a.caseId == c.id
			and type(a.first) == "string"
			and type(a.second) == "string"
			and a.first ~= a.second
		then
			local firstOK, first = ch.trades.get(Trade.key(a.first))
			local secondOK, second = ch.trades.get(Trade.key(a.second))
			if
				not firstOK
				or not secondOK
				or not Trade.isLedger(first)
				or not Trade.isLedger(second)
				or first.id ~= a.first
				or second.id ~= a.second
			then
				return nil
			end
			local r1, from1, to1 = Reg.transfer(first, c.r)
			local r2, from2, to2 = Reg.transfer(second, c.r)
			if r1 and r2 and r1.sp == r2.sp and from1 == from2 and to2 == target and to1 ~= target then
				return { { k = "petRemove", uid = c.r, trade = a.second } }
			end
		end
	end
	return nil
end
local function find(record: any, id: string): any
	if type(record) ~= "table" then
		return nil
	end
	local found = nil
	for _, row in ItemCases.rows(record, id) do
		if type(row) == "table" and row.id == id then
			if found then
				return nil
			end
			found = row
		end
	end
	return found
end
local function pendingEvidence(c: any): boolean
	return c.s == "pet.dupe" and c.confirmed == true and not c.overturned and not c.ops
end

local function summary(c: any): any
	return {
		id = c.id,
		signal = c.s,
		recheck = pendingEvidence(c),
		at = c.t,
		reference = c.r,
		recoverable = c.confirmed == true and not c.overturned and type(c.ops) == "table" and #c.ops > 0,
		state = if c.overturned then "overturned" elseif c.confirmed then "confirmed" else "open",
	}
end
function CaseKind.list(ch: any, args: any): (any?, string?)
	local target = Gate.userId(args.userId)
	if not target then
		return nil, "userId"
	end
	local ok, record = ch.security.get("S_" .. target)
	if not ok then
		return nil, "case store unavailable"
	end
	local cases = {}
	if record then
		for _, c in record.itemReviews or {} do
			table.insert(cases, summary(c))
		end
		for _, c in ItemCases.rows(record, "c") do
			table.insert(cases, summary(c))
		end
	end
	return cases, nil
end

function CaseKind.new(clock: () -> number, newId: () -> string)
	return {
		preview = function(_admin: any, ch: any, args: any): (any?, any?, string?)
			local target = Gate.userId(args.target)
			local id = args.caseId
			if
				not target
				or type(id) ~= "string"
				or #id > 12
				or not id:match("^[ci]%d+$")
				or type(args.confirm) ~= "boolean"
			then
				return nil, nil, "target, case and decision required"
			end
			local ok, record = ch.security.get("S_" .. target)
			if not ok then
				return nil, nil, "case store unavailable"
			end
			local c = find(record, id)
			if not c or c.overturned or (args.confirm and c.confirmed and not pendingEvidence(c)) then
				return nil, nil, "case unavailable or already decided"
			end
			local proof = nil
			local release = nil
			if not args.confirm and c.s == "item.drift" then
				local current = proposal(ch, target, { id = id, s = c.s, r = c.r })
				release = if current then current[1].n else nil
			end
			local ops: { any }? = nil
			local source = nil
			local window, amount = positiveWindow(c.s, c.r)
			if args.confirm then
				if window and amount then
					source = driftProof(ch, target, window, amount)
					if not source or c.ops then
						return nil, nil, "coin window unavailable or ambiguous"
					end
					ops = { { k = "coinsClaw", amount = amount } }
				elseif c.s == "item.debit" then
					proof = DebitProof.read(ch.admin, ch.id, target, c)
					ops = if proof and not c.ops then { DebitProof.operation(proof) } else nil
				else
					ops = proposal(ch, target, c)
				end
			end
			if args.confirm and pendingEvidence(c) and not ops then
				return nil, nil, "waiting for duplicate evidence"
			end
			if args.confirm and not ops and (c.s == "item.debit" or c.s == "item.drift") then
				return nil, nil, "item evidence unavailable or changed"
			end
			return {
				ops = ops,
				coinProof = source,
				debitProof = proof,
				release = release,
				target = target,
				caseId = id,
				confirm = args.confirm,
				revision = c.decisionRev or 0,
				signal = c.s,
				at = c.t,
				ref = c.r,
				request = newId(),
			},
				{
					target = target,
					before = summary(c),
					proposedRecovery = ops,
					releaseUnits = release,
					decision = if args.confirm then "Confirm evidence" else "Overturn case",
				},
				nil
		end,
		commit = function(admin: any, ch: any, p: any, _reason: string): (any?, string?)
			-- Read external evidence before UpdateAsync. The transform below then
			-- binds the exact case fields to this already server-held proposal.
			local proof = p.debitProof
			local window, amount = positiveWindow(p.signal, p.ref)
			if p.confirm and window and amount then
				if
					not p.coinProof
					or not Recovery.sameEvidence(p.coinProof, driftProof(ch, p.target, window, amount))
					or not Recovery.sameEvidence(p.ops, { { k = "coinsClaw", amount = amount } })
				then
					return nil, "coin evidence changed"
				end
			elseif p.confirm and p.signal == "pet.dupe" then
				local current = proposal(ch, p.target, { id = p.caseId, s = p.signal, r = p.ref })
				if not Recovery.sameEvidence(current, p.ops) then
					return nil, "duplicate evidence unavailable or changed"
				end
			elseif p.confirm and p.signal == "item.debit" then
				if
					not proof
					or not DebitProof.matches(ch.admin, ch.id, p.target, {
						s = p.signal,
						t = p.at,
						r = p.ref,
						sku = proof.sku,
						n = proof.n,
						debitProof = proof,
						ops = p.ops,
					})
				then
					return nil, "item evidence unavailable or changed"
				end
			elseif (p.confirm or p.release) and p.signal == "item.drift" then
				local current = proposal(ch, p.target, { id = p.caseId, s = p.signal, r = p.ref })
				if
					not current
					or (if p.confirm then not Recovery.sameEvidence(current, p.ops) else current[1].n ~= p.release)
				then
					return nil, "item evidence unavailable or changed"
				end
			end
			local at = clock()
			local accepted = false
			local ok = ch.security.update("S_" .. p.target, function(record: any): any
				accepted = false
				local c = find(record, p.caseId)
				if not c or c.s ~= p.signal or c.t ~= p.at or c.r ~= p.ref then
					return nil
				end
				if c.decisionId == p.request then
					accepted = true
					return nil
				end
				if
					(c.decisionRev or 0) ~= p.revision
					or c.overturned
					or (c.confirmed and p.confirm and not (pendingEvidence(c) and p.ops))
				then
					return nil
				end
				if p.confirm and (window or c.s == "pet.dupe") and c.ops then
					return nil
				end
				if p.confirm and window then
					for _, row in record.cases do
						if row.id ~= c.id and row.s == c.s and row.r == c.r and row.confirmed and row.ops then
							return nil
						end
					end
				end
				if p.confirm and (c.s == "item.debit" or c.s == "item.drift") then
					if c.ops or (c.s == "item.debit" and (c.sku ~= proof.sku or c.n ~= proof.n)) then
						return nil
					end
					c.debitProof = proof
				end
				c.confirmed = p.confirm
				c.overturned = not p.confirm
				if p.confirm then
					c.confirmedBy = admin.userId
					if not c.ops and p.ops then
						c.ops = p.ops
					end
				else
					c.overturnedBy = admin.userId
					c.release = p.release
				end
				c.decisionAt = at
				c.decisionRev = p.revision + 1
				c.decisionId = p.request
				record.rev = (record.rev or 0) + 1
				accepted = true
				return record
			end, p.target)
			if not ok or not accepted then
				return nil, if ok then "case changed, review again" else "case store unavailable"
			end
			return { caseId = p.caseId, confirmed = p.confirm }, nil
		end,
	}
end
return CaseKind
