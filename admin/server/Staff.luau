--!strict
-- Membership is channel-specific. A prod-only member can enter the empty
-- dev lobby and type LIVE, but cannot read or mutate dev data there.
local Data = game:GetService("ServerScriptService").GameData
local RunService = game:GetService("RunService")
local AdminGate = require(Data.AdminGate)
local Rbac = require(Data.Rbac)
local StaffKind = require(script.Parent.StaffKind)
local Channels = require(script.Parent.Channels)
local Writer = require(script.Parent.Writer)
local Staff = {}
local caches: { [string]: any } = {}
local function cache(channel: string): any
	if not caches[channel] then
		caches[channel] = Rbac.cache(Channels.get(channel).staff, os.time)
	end
	return caches[channel]
end

local function tester(uid: number): boolean
	return RunService:IsStudio() and Channels.MOCK and uid < 0
end

function Staff.roleOf(player: Player, channel: string): AdminGate.Role?
	local id = player.UserId
	if tester(id) then
		return { name = "Admin", write = true, live = false }
	end
	local name = cache(channel).role(id)
	if name then
		return { name = name, write = true, live = true }
	end
	for _, other in caches do
		if other.role(id) then
			return { name = "Lobby", write = false, live = true }
		end
	end
	return nil
end

function Staff.initialize()
	for channel in AdminGate.CHANNELS do
		local current = cache(channel)
		task.spawn(function()
			while true do
				task.wait(65)
				current.refresh()
			end
		end)
	end
end

function Staff.join(player: Player, channel: string): boolean
	if not tester(player.UserId) and not Rbac.role(nil, player.UserId) then
		for _, current in caches do
			current.refresh()
		end
	end
	return Staff.roleOf(player, channel) ~= nil
end

function Staff.authorize(
	player: Player,
	channel: string,
	name: string,
	kind: string?,
	payload: any,
	token: string?
): (boolean, string?)
	local uid = player.UserId
	local current = cache(channel)
	if tester(uid) and channel ~= "dev" then
		return false, "dev only"
	end
	if name == "commit" and not current.refresh() then
		return false, "roster unavailable"
	end
	local role = if tester(uid) then "Admin" else current.role(uid)
	if not role and (name == "hello" or name == "setChannel") and Staff.roleOf(player, channel) then
		return true, nil
	end
	return StaffKind.authorize(
		current.snapshot(),
		Channels.get(channel).staff,
		uid,
		role,
		name,
		kind,
		payload,
		token,
		os.time()
	)
end

function Staff.audit(
	admin: Writer.Admin,
	id: string,
	kind: string,
	payload: any,
	phase: string,
	detail: string?,
	reason: string?
): boolean
	if kind == "staff" and phase == "applied" then
		cache(admin.channel).refresh()
	end
	return Writer.audit(Channels.get(admin.channel), admin, {
		id = id,
		phase = phase,
		target = payload.target,
		act = { k = kind, role = payload.role, caseId = payload.caseId, confirm = payload.confirm },
		note = detail,
		reason = reason,
	})
end
return Staff
