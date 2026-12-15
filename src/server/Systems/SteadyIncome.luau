--!strict
-- The player's steady income per second (GAME_SPEC §2 rev 55, §10): the HUD's IncomePerSec (active
-- exhibit slots x coin multiplier with the Bestiary bonus and Double Coins) without timed boosts (Income
-- Rush, festival), computed on the server and never taken from a client. The VIP daily reward
-- (Systems/VipDaily) and the income-based Coin Packs (Systems/Purchases) read it, so buying or waiting
-- for a boost first never makes either bigger. Spec rev 168: moved here from Systems/Daily when the
-- free daily reward was removed; the rule is unchanged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyLogic = require(ReplicatedStorage.Shared.Logic.DailyLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local AlbumLogic = require(ReplicatedStorage.Shared.Logic.AlbumLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Exhibit = require(script.Parent.Exhibit)
local Perks = require(script.Parent.Perks)

local SteadyIncome = {}

-- Price only the permanent perks, before applying any timed boosts or caps.
function SteadyIncome.get(player: Player, coinPack: boolean?): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	local perks = DailyLogic.steadyFlags(Perks.get(player) :: any) :: any
	local bonus = AlbumLogic.incomeBonus(profile.milestones)
	local cutoff = if coinPack
		then os.time() - require(ReplicatedStorage.Shared.Config.Vouchers).FRESH_TRADE_SECONDS
		else nil
	return Exhibit.baseIncome(player, perks, cutoff) * EconomyLogic.incomeMult(perks, bonus)
end

return SteadyIncome
