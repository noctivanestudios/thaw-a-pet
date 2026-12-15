--!strict
-- Online steps use a server-only pointer. Re-read the sealed plan, fresh
-- permissions and approval. No data or requested amount from the message.
local Gate = require(script.Parent.AdminGate)
local Rbac = require(script.Parent.Rbac)
local Recovery = require(script.Parent.Recovery)
local ItemCases = require(script.Parent.ItemCases)
local DebitProof = require(script.Parent.DebitProof)
local Inbox = {}
local function read(port: any, k: string): any
	local ok, v = port.get(k)
	assert(ok, "store unavailable")
	return v
end

-- Recheck against the store after the yielding audit read. Cancel the
-- transform so a stale GetAsync snapshot can't authorize a new grant.
function Inbox.stillApproved(security: any, target: number, approved: any): boolean
	local matches = false
	local ok = security.update("S_" .. target, function(record: any): any
		matches = false
		if type(record) ~= "table" then
			return nil
		end
		for _, c in ItemCases.rows(record, approved.id) do
			if c.id == approved.id then
				if matches or not Recovery.sameEvidence(c, approved) then
					matches = false
					return nil
				end
				matches = true
			end
		end
		return nil
	end)
	return ok and matches
end

-- Check both roles after the final approval read, also without writing.
function Inbox.authorized(staff: any, actor: number, reviewer: number, primary: number, target: number): boolean
	if not staff or not Gate.userId(actor) or not Gate.userId(reviewer) then
		return false
	end
	local allowed = false
	local ok = staff.update(Rbac.KEY, function(old: any): any
		allowed = false
		local roster = if old == nil then Rbac.empty() else old
		if not Rbac.valid(roster) then
			return nil
		end
		for _, id in { target, primary } do
			if not Rbac.can(Rbac.role(roster, actor), "place", "recovery", actor, id, Rbac.role(roster, id)) then
				return nil
			end
		end
		allowed =
			Rbac.can(Rbac.role(roster, reviewer), "place", "confirmCase", reviewer, primary, Rbac.role(roster, primary))
		return nil
	end)
	return ok and allowed
end

function Inbox.receive(p: any, u: number, m: any): (string, any?)
	if
		type(m) ~= "table"
		or m.kind ~= "recovery"
		or m.ch ~= p.channel
		or not Gate.userId(m.primary)
		or not Gate.userId(m.by)
		or type(m.caseId) ~= "string"
		or #m.caseId > 12
		or not m.caseId:match("^[ci]%d+$")
	then
		return "invalid", nil
	end
	local plan = read(p.security, `recovery_{m.primary}_{m.caseId}`)
	if not plan or plan.primary ~= m.primary or plan.id ~= m.caseId or plan.revision ~= m.rev then
		return "stale", nil
	end
	local step = nil
	for _, s in plan.steps do
		if s.receiptId == m.id and s.key == m.key then
			step = s
			break
		end
	end
	if not step or step.transfer or #step.users ~= 1 or step.users[1] ~= u then
		return "invalid", nil
	end
	local record = read(p.security, "S_" .. m.primary)
	local approved: any = nil
	if not record then
		return "denied", nil
	end
	for _, c in ItemCases.rows(record, m.caseId) do
		if
			c.id == m.caseId
			and c.confirmed == true
			and not c.overturned
			and c.confirmedBy == step.reviewer
			and Recovery.sameEvidence(c.ops, plan.ops)
		then
			if approved then
				return "denied", nil
			end
			approved = c
		end
	end
	if not approved then
		return "denied", nil
	end
	if m.caseId:sub(1, 1) == "i" then
		local current = p.current()
		if current and current.sec.recoveries and current.sec.recoveries[step.receiptId] then
			return "duplicate", step
		end
		if
			not p.admin
			or u ~= m.primary
			or not Recovery.sameEvidence(step.op, approved.ops[1])
			or not DebitProof.matches(p.admin, p.channel, u, approved)
		then
			return "denied", nil
		end
	elseif step.op.k == "itemRestore" then
		return "denied", nil
	end
	if
		not Inbox.stillApproved(p.security, m.primary, approved)
		or not Inbox.authorized(p.staff, m.by, step.reviewer, m.primary, u)
	then
		return "denied", nil
	end
	-- No yielding between obtaining the current profile and recording the change.
	local profile = p.current()
	if not profile then
		return "offline", nil
	end
	if profile.sec.recoveries and profile.sec.recoveries[step.receiptId] then
		return "duplicate", step
	end
	if p.busy() then
		return "busy", nil
	end
	local verified, work = pcall(Recovery.prepareSingle, step, profile)
	if not verified or not work then
		return "stale", nil
	end
	if not p.apply(profile, step, work) then
		return "refused", nil
	end
	profile.sec.recoveries = profile.sec.recoveries or {}
	profile.sec.recoveries[step.receiptId] = true
	return "applied", step
end
return Inbox
