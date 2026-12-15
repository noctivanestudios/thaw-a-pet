--!strict
-- Ban and kick enforcement on the game server (spec rev 164, ADM-05; Data/BanLogic). A joining player is
-- checked against the channel's bans store; the admin place's `ban` pings (Systems/LiveOps topic)
-- kick a player who is here (a ban is re-read from the store first: the record is the source of truth); a
-- slow sweep re-reads one present player every SWEEP s, so a lost ping still lands. A failed read lets the
-- player play (availability first) and is retried by the sweep.

local Players = game:GetService("Players")

local BanLogic = require(script.Parent.Parent.Data.BanLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local StorePort = require(script.Parent.Parent.Data.StorePort)
local LiveOps = require(script.Parent.LiveOps)
local Journal = require(script.Parent.Journal)

-- Session-only kicks arrive through the profile inbox, including on ping loss.
local Bans = {}

Bans.SWEEP = 20 -- s between two sweep reads (one player each)

local port: StorePort.Port? = nil

local function storePort(): StorePort.Port
	if not port then
		port = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.bans)
			else StorePort.dataStore(PlayerData.NAMES.bans)
	end
	return port :: StorePort.Port
end

Bans.storePort = storePort
function Bans.setPort(p: StorePort.Port?)
	port = p
end

local function kick(player: Player, why: string)
	if player.Parent ~= Players then
		return
	end
	Journal.log(player, "admin", { act = why })
	player:Kick(BanLogic.KICK_MESSAGE)
end

-- Reads the player's ban record and kicks when it holds. Returns whether the player was kicked.
function Bans.check(player: Player): boolean
	local ok, rec = storePort().get(BanLogic.key(player.UserId))
	if ok and BanLogic.banned(rec, os.time()) then
		kick(player, "banned")
		return true
	end
	return false
end

function Bans.start()
	Players.PlayerAdded:Connect(function(player: Player)
		Bans.check(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(Bans.check, player)
	end
	LiveOps.onMessage("ban", function(data: { [string]: any })
		local p = if type(data.u) == "number" then Players:GetPlayerByUserId(data.u) else nil
		if p then
			Bans.check(p)
		end
	end)
	task.spawn(function()
		local i = 0
		while true do
			task.wait(Bans.SWEEP)
			local list = Players:GetPlayers()
			if #list > 0 then
				i = i % #list + 1
				pcall(Bans.check, list[i])
			end
		end
	end)
end

return Bans
