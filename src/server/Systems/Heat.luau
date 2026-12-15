--!strict
-- The player's Heat on the server (GAME_SPEC R18 and §3 Heat, spec rev 90; Logic/HeatLogic).
--
--   Heat = floor(heater heat x (1 + bonus)), bonus = min(cap, pets + research)
--
-- * pets: the capped Heat total of the player's bonus state (Systems/Bonuses calls `setPets` after every
--   recompute: Heat talents of pets on show, Heat huddles while their members follow; pets offered in a
--   trade count for nothing), so it is at most one Bonuses pass old (1 s).
-- * research and the heater are read live from the profile (`bestiaryLevel`, `heater`), so a purchase
--   counts at once.
-- * Paid boosts and Thaw Speed never count as Heat (R14).
--
-- Readers: Systems/Ice (the R18 gate in TraceBegin, Ice.thawFor, a Core Ice block's need), Systems/Bonuses
-- (Keen nose marks only blocks the player can thaw). The state snapshot carries `heat` and `heatBonus`
-- (the client's badges, the beam's pre-check, the Upgrades heater card); no remote takes Heat from a
-- client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeatLogic = require(ReplicatedStorage.Shared.Logic.HeatLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Sync = require(script.Parent.Sync)

local Heat = {}

local pets: { [Player]: number } = {}

-- The bonus (fraction, 0..HeatLogic.CAP) of `player` now.
function Heat.bonus(player: Player): number
	local profile = PlayerData.get(player)
	return HeatLogic.bonus(pets[player], if profile then profile.bestiaryLevel else 0)
end

-- The Heat of `player` now (0 without a loaded profile: nothing is thawable).
function Heat.of(player: Player): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	return HeatLogic.effective(profile.heater, Heat.bonus(player))
end

-- Systems/Bonuses: the pets' capped Heat total after a recompute. A change resyncs the snapshot.
function Heat.setPets(player: Player, value: number)
	local v = if value == value and value > 0 and value < math.huge then value else 0
	if pets[player] == v then
		return
	end
	pets[player] = v
	Sync.markDirty(player)
end

function Heat.start()
	Sync.addProvider(function(player: Player, state: { [string]: any })
		state.heat = Heat.of(player)
		state.heatBonus = Heat.bonus(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pets[player] = nil
	end)
end

return Heat
