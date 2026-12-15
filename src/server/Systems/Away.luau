--!strict
-- "While you were away" (EXH-01-AC3). When a player loads after at least 10 min away and their
-- base collector still holds Coins, the server publishes the amount and the cap as player
-- attributes (AwayStored, AwayCap, AwaySeconds, AwayAt); the client shows one card with a button
-- that walks the character to the collector. No purchase prompt; nothing is paid here (the
-- collector pays on touch as always, R8).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Exhibit = require(script.Parent.Exhibit)

local Away = {}
Away.MIN_SECONDS = 600

-- lastSeen is the previous session's end (PlayerData writes it on release).
function Away.evaluate(player: Player, lastSeen: number, now: number?)
	local profile = PlayerData.get(player)
	if not profile then
		return false
	end
	local t = now or os.time()
	local away = if lastSeen > 0 then t - lastSeen else 0
	local stored = math.floor(profile.collector.stored)
	if away < Away.MIN_SECONDS or stored < 1 then
		return false
	end
	local cap = math.floor(ExhibitLogic.cap(Exhibit.incomePerSecond(player), Exhibit.capSeconds(player)))
	player:SetAttribute("AwaySeconds", away)
	player:SetAttribute("AwayStored", stored)
	player:SetAttribute("AwayCap", math.max(cap, stored))
	player:SetAttribute("AwayAt", t) -- changes every time, so the client sees a repeat
	return true
end

function Away.start()
	PlayerData.onLoaded(function(player: Player, profile: any)
		local lastSeen = profile.lastSeen
		-- after Exhibit has filled the slots (its own onLoaded runs first), so the cap is current
		task.defer(function()
			Away.evaluate(player, if type(lastSeen) == "number" then lastSeen else 0)
		end)
	end)
end

return Away
