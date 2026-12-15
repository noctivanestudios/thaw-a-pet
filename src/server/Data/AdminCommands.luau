--!strict
-- Resolve raw preview and normalized commit payloads through the same permission.
local Rbac = require(script.Parent.Rbac)
local AdminGate = require(script.Parent.AdminGate)
local AdminActions = require(script.Parent.AdminActions)
local KillLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.KillLogic)
local Commands = {}
local reads: { [string]: string } = {
	hello = "summary",
	findUser = "summary",
	profile = "summary",
	setChannel = "prod",
	journal = "events",
	cases = "events",
	trades = "events",
	ledger = "events",
	versions = "events",
	servers = "events",
	liveops = "events",
	kill = "events",
	audit = "events",
}
local writes: { [string]: string } = {
	act = "act",
	kick = "kick",
	unban = "unban",
	kill = "kill",
	revert = "revert",
	rollback = "rollback",
	staff = "staff",
	confirmCase = "confirmCase",
	recovery = "recovery",
	opAdd = "liveops",
	opCancel = "liveops",
}
function Commands.id(name: string, kind: string?, payload: any): string?
	if name ~= "preview" and name ~= "commit" then
		return reads[name]
	end
	if not kind or type(payload) ~= "table" then
		return nil
	end
	if kind == "act" and type(payload.act) == "table" then
		if payload.act.k == "freeze" then
			return "freeze"
		end
		if payload.act.k == "warn" then
			return "warn"
		end
	elseif kind == "staff" and payload.role == "Admin" then
		return "grantAdmin"
	elseif kind == "ban" then
		local seconds = payload.seconds
		if type(seconds) ~= "number" or seconds % 1 ~= 0 or seconds < 0 or seconds > 30 * 86400 then
			return nil
		end
		return if seconds == 0 then "permanent" elseif seconds <= 86400 then "shortBan" else "longBan"
	end
	return writes[kind]
end

function Commands.check(record: any, actor: number, role: string?, cmd: string?, payload: any): (boolean, string?)
	if not cmd then
		return false, "unknown permission"
	end
	local target = if type(payload) == "table" then payload.target else nil
	if target ~= nil and type(target) ~= "number" then
		return false, "target"
	end
	local ok, why = Rbac.can(role, "place", cmd, actor, target, if target then Rbac.role(record, target) else nil)
	if not ok then
		return false, why
	end
	if (cmd == "revert" or cmd == "recovery") and payload.parties then
		if type(payload.parties) ~= "table" or (cmd == "revert" and #payload.parties ~= 2) or #payload.parties > 64 then
			return false, "parties"
		end
		for _, id in payload.parties do
			if type(id) ~= "number" then
				return false, "target"
			end
			local allowed, issue = Rbac.can(role, "place", cmd, actor, id, Rbac.role(record, id))
			if not allowed then
				return false, issue
			end
		end
	end
	return true, nil
end
-- The panel receives only the permitted names and field hints. Validation
-- runs before preview and again against the saved intent on confirmation.
local gameCommands = {
	{ id = "summary" },
	{ id = "spectate" },
	{ id = "events" },
	{ id = "warn" },
	{ id = "kick" },
	{ id = "freeze", hint = "+petId / -account / +paid:sku:2 / -earned:sku:0" },
	{ id = "shortBan", hint = "Minutes (1-1440)" },
	{ id = "longBan", hint = "Minutes (1441-43200)" },
	{ id = "killLocal", global = true, hint = "+switch / -switch" },
	{ id = "kill", global = true, hint = "+switch / -switch" },
	{ id = "announce", global = true },
} :: { any }
function Commands.list(role: string?, actor: number): { any }
	local out = {}
	for _, spec in gameCommands do
		if Rbac.can(role, "game", spec.id, actor, nil, nil) then
			table.insert(out, spec)
		end
	end
	return out
end
function Commands.parse(
	cmd: string,
	target: number,
	args: any,
	reason: string,
	actor: number,
	job: string,
	now: number
): (any?, string?)
	-- Private cosmetic intent. Kept out of gameCommands so no staff panel,
	-- including the owner's, receives a name, hint, or capability for it.
	if cmd == "companion" then
		if
			target ~= actor
			or type(args) ~= "table"
			or type(args.value) ~= "string"
			or #args.value ~= 36
			or reason ~= ""
		then
			return nil, "command"
		end
		-- No target is dispatched. The server always resolves the actor directly.
		for key in args do
			if key ~= "value" then
				return nil, "command"
			end
		end
		return { cmd = cmd, sessionOnly = true, token = args.value }, nil
	end
	local spec: any = nil
	for _, s in gameCommands do
		if s.id == cmd then
			spec = s
			break
		end
	end
	if not spec or type(args) ~= "table" or type(reason) ~= "string" then
		return nil, "command"
	end
	local raw = args.value
	for key in args do
		if key ~= "value" then
			return nil, "arguments"
		end
	end
	if spec.hint then
		if
			type(raw) ~= "string"
			or #raw == 0
			or #raw > 64
			or not string.match(raw, if cmd == "freeze" then "^[%w%.%+_%-%:]+$" else "^[%w%.%+_%-]+$")
		then
			return nil, "argument"
		end
	elseif raw ~= nil then
		return nil, "unexpected argument"
	end
	local read = cmd == "summary" or cmd == "spectate" or cmd == "events"
	if
		not read
		and (
			not AdminGate.reasonOk(reason)
			or not utf8.len(reason)
			or #string.gsub(reason, "^%s*(.-)%s*$", "%1") < 5
			or string.find(reason, "%c")
		)
	then
		return nil, "reason"
	end
	if type(target) ~= "number" or target % 1 ~= 0 or math.abs(target) >= 2 ^ 53 or target == 0 then
		return nil, "target"
	end
	local payload: any = { cmd = cmd, target = if spec.global then nil else target, read = read, reason = reason }
	if cmd == "shortBan" or cmd == "longBan" then
		if not string.match(raw, "^%d+$") then
			return nil, "minutes"
		end
		local minutes = tonumber(raw)
		if not minutes or minutes < 1 or minutes > 43200 then
			return nil, "minutes"
		end
		payload.seconds = minutes * 60
		if Commands.id("commit", "ban", payload) ~= cmd then
			return nil, "duration"
		end
	elseif cmd == "freeze" or cmd == "kill" or cmd == "killLocal" then
		local sign, id = string.match(raw, "^([%+%-])([%w%._%-:]+)$")
		if not id then
			return nil, "use + or -"
		end
		if cmd == "freeze" then
			if string.find(id, ":", 1, true) then
				local origin, sku, n = string.match(id, "^(%a+):([%w_%-]+):(%d+)$")
				if not origin then
					return nil, "item lock"
				end
				payload.act =
					{ k = "freeze", scope = "item", origin = origin, sku = sku, n = tonumber(n), on = sign == "+" }
			else
				payload.act = {
					k = "freeze",
					scope = if id == "account" then "account" else "pet",
					uid = if id == "account" then nil else id,
					on = sign == "+",
				}
			end
			local ok, why = AdminActions.validate(payload.act)
			if not ok then
				return nil, why
			end
		else
			if cmd == "killLocal" and (job == "" or job == "all") then
				return nil, "job unavailable"
			end
			payload.change = {
				id = id,
				scope = if cmd == "killLocal" then job else "all",
				by = actor,
				on = sign == "+",
				reason = reason,
			}
			local ok, why = KillLogic.validate(payload.change, now, true)
			if not ok then
				return nil, why
			end
		end
	end
	return payload, nil
end
return Commands
