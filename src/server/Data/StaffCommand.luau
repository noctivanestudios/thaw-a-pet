--!strict
-- Only the server owns pending intents. No caller-supplied fields override a preview.
local Rbac = require(script.Parent.Rbac)
local Commands = require(script.Parent.AdminCommands)
local StaffCommand = {}
export type Ports = {
	role: (number) -> string?,
	now: () -> number,
	job: string,
	paused: () -> boolean,
	guid: () -> string,
	session: (number) -> any,
	reviewSnapshot: ((number, any) -> any)?,
	filter: (string, number) -> string?,
	charge: (number, string, string, string) -> (boolean, string?),
	audit: (number, string, string, any, string?) -> boolean,
	run: (number, any, string) -> (any?, string?),
}
function StaffCommand.new(p: Ports)
	local pending: { [number]: any } = {}
	local busy: { [number]: any } = {}
	local service = {}
	function service.leave(uid: number)
		pending[uid] = nil
		busy[uid] = nil
	end
	local function execute(actor: number, cmd: string, target: number, args: any, reason: string): any
		local source = p.session(actor)
		local subject = p.session(target)
		local role = p.role(actor)
		if not role then
			pending[actor] = nil
			return nil
		end
		local id = p.guid()
		local safe: any = { cmd = cmd, target = target }
		local function refuse(why: string): any
			p.audit(actor, id, "refused", safe, why)
			return { error = why }
		end
		if p.paused() then
			pending[actor] = nil
			return refuse("paused")
		end
		if cmd == "open" then
			return { commands = Commands.list(role, actor) }
		end
		local reviewSnapshot: any = nil
		local commit = cmd == "confirm"
		if commit then
			local old = pending[actor]
			if not old or type(args) ~= "table" or args.value ~= old.token then
				return refuse("token")
			end
			pending[actor] = nil
			if
				old.source ~= source
				or (old.subject and old.subject ~= subject)
				or old.expires <= p.now()
				or old.target ~= target
				or reason ~= ""
			then
				return refuse("preview expired or changed")
			end
			reviewSnapshot = old.reviewSnapshot
			cmd, args, reason = old.cmd, old.args, old.reason
			safe.cmd = cmd
		end
		local intent, issue = Commands.parse(cmd, target, args, reason, actor, p.job, p.now())
		if not intent then
			return refuse(issue or "invalid")
		end
		safe.target = intent.target
		local function check(): (boolean, string?)
			if not source or source ~= p.session(actor) or busy[actor] ~= source or p.paused() then
				return false, "unavailable"
			end
			if intent.target and (not subject or subject ~= p.session(target)) then
				return false, "player left"
			end
			return Rbac.can(
				p.role(actor),
				"game",
				cmd,
				actor,
				intent.target,
				if intent.target then p.role(target) else nil
			)
		end
		local allowed, why = check()
		if not allowed then
			return refuse(why or "permission")
		end
		if cmd == "freeze" and intent.act.scope == "item" and not intent.act.on then
			if not commit then
				local snapshot = p.reviewSnapshot
				reviewSnapshot = if snapshot then snapshot(target, intent.act) else nil
			end
			if not reviewSnapshot then
				return refuse("no review lock")
			end
			intent.act.reviewSnapshot = reviewSnapshot
		end
		-- Temporary followers have no persistent grant. They still
		-- require an audit, quota, session and role recheck before display.
		if not intent.read and not intent.sessionOnly and not commit then
			local token = p.guid()
			pending[actor] = {
				reviewSnapshot = reviewSnapshot,
				source = source,
				subject = if intent.target then subject else nil,
				cmd = cmd,
				target = target,
				args = { value = args.value },
				reason = reason,
				token = token,
				expires = p.now() + 60,
			}
			return {
				token = token,
				cmd = cmd,
				target = target,
				value = args.value,
				reason = reason,
				global = intent.target == nil,
			}
		end
		if intent.sessionOnly then
			intent.reason = "Session companion"
		elseif not intent.read then
			local filtered = p.filter(reason, actor)
			if not filtered or #filtered < 5 or #filtered > 200 then
				return refuse("text filter unavailable")
			end
			intent.reason = filtered
			if intent.change then
				intent.change.reason = filtered
			end
		else
			intent.reason = nil
		end
		safe = intent
		if not p.audit(actor, id, "queued", intent, nil) then
			return { error = "audit unavailable" }
		end
		if not intent.read then
			if p.role(actor) ~= role then
				return refuse("role changed")
			end
			local ok, err = p.charge(actor, role, cmd, id)
			if not ok then
				return refuse(err or "limit")
			end
		end
		local valid, problem = check()
		if not valid or p.role(actor) ~= role then
			return refuse(problem or "role changed")
		end
		local ran, result, err = pcall(p.run, actor, intent, id)
		if not ran then
			p.audit(actor, id, "failed", intent, "command error")
			return { error = "command failed" }
		end
		if err then
			return refuse(err)
		end
		p.audit(actor, id, "applied", intent, nil)
		return result or { text = "Applied" }
	end
	function service.handle(actor: number, cmd: string, target: number, args: any, reason: string): any
		if busy[actor] then
			return nil
		end
		local source = p.session(actor)
		if not source then
			return nil
		end
		busy[actor] = source
		local ok, res = pcall(execute, actor, cmd, target, args, reason)
		if busy[actor] ~= source then
			return nil
		end
		busy[actor] = nil
		if not ok then
			error(res)
		end
		return res
	end
	return service
end
return StaffCommand
