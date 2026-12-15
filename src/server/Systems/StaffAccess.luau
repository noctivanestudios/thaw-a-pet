--!strict
-- No roster values, owner ids or capabilities are replicated by the game.
local Data = script.Parent.Parent.Data
local PlayerData = require(Data.PlayerData)
local Rbac = require(Data.Rbac)
local StorePort = require(Data.StorePort)
local LiveOps = require(script.Parent.LiveOps)
local StaffAccess = {}
local cache: any = nil
local staffPort: StorePort.Port? = nil
function StaffAccess.charge(uid: number, role: string, cmd: string, id: string): (boolean, string?)
	if not staffPort then
		return false, "starting"
	end
	return Rbac.charge(staffPort, uid, role, cmd, os.time(), id)
end

function StaffAccess.role(userId: number): string?
	if not cache then
		return Rbac.role(nil, userId)
	end
	return cache.role(userId)
end

function StaffAccess.start()
	local name = PlayerData.NAMES.staff
	local port = if PlayerData.USE_MOCK then StorePort.memory(name) else StorePort.dataStore(name)
	staffPort = port
	cache = Rbac.cache(port, os.time)
	local refresh = Rbac.bindRefresh(cache, function(onPing: () -> ())
		LiveOps.onMessage("staff", function()
			task.spawn(onPing)
		end)
	end, function()
		warn("[StaffAccess] staff read unavailable")
	end)
	task.spawn(function()
		local random = Random.new()
		while true do
			refresh()
			task.wait(random:NextNumber(60, 80))
		end
	end)
end
return StaffAccess
