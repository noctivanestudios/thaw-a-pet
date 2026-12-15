--!strict
-- The console and the offline handler fixture share authorization and the same revision-bound write.
local Data = game:GetService("ServerScriptService").GameData
local AdminGate = require(Data.AdminGate)
local Rbac = require(Data.Rbac)
local Commands = require(Data.AdminCommands)
local StaffKind = {}
function StaffKind.authorize(
	roster: any,
	port: any,
	uid: number,
	role: string?,
	name: string,
	kind: string?,
	payload: any,
	token: string?,
	now: number
): (boolean, string?)
	local cmd = Commands.id(name, kind, payload)
	local allowed, why = Commands.check(roster, uid, role, cmd, payload)
	if not allowed or not role or not cmd then
		return false, why
	end
	if name == "commit" then
		if not token then
			return false, "token"
		end
		return Rbac.charge(port, uid, role, cmd, now, token)
	end
	return true, nil
end

function StaffKind.new(newId: () -> string, clock: () -> number)
	return {
		preview = function(admin: any, ch: any, args: any): (any?, any?, string?)
			local target = AdminGate.userId(args.target)
			if not target or type(args.role) ~= "string" then
				return nil, nil, "target and role"
			end
			local ok, rec = ch.staff.get(Rbac.KEY)
			if not ok then
				return nil, nil, "roster unavailable"
			end
			if rec == nil then
				rec = Rbac.empty()
			end
			if not Rbac.valid(rec) then
				return nil, nil, "invalid roster"
			end
			local trial, why = Rbac.change(rec, admin.userId, target, args.role, clock(), "preview", rec.rev)
			if not trial then
				return nil, nil, why
			end
			return { target = target, role = args.role, revision = rec.rev },
				{ target = target, from = Rbac.role(rec, target), to = args.role },
				nil
		end,
		commit = function(admin: any, ch: any, payload: any, reason: string): (any?, string?)
			local issue: string? = nil
			local now = clock()
			local request = newId()
			local ok = ch.staff.update(Rbac.KEY, function(old: any): any
				local value, why =
					Rbac.change(old, admin.userId, payload.target, payload.role, now, reason, payload.revision, request)
				issue = why
				return value
			end)
			if not ok or (issue and issue ~= "recorded") then
				return nil, issue or "staff write failed"
			end
			local rev = payload.revision + 1
			local pinged = ch.publish({ t = "staff", rev = rev })
			return { rev = rev, pinged = pinged }, nil
		end,
	}
end
return StaffKind
