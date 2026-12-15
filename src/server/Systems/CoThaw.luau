--!strict
-- Co-thaw rewards (GAME_SPEC R31, §4 Spark and zone mechanics, §6; spec rev 93; ZON-07).
--
-- Systems/Ice keeps the reservation model: a reserved Titan or Core block in Grotto, Polar or the
-- Sanctuary (CoThawLogic.eligible) takes up to 2 helpers unless its reserver turned Settings -> Helpers
-- on my blocks off; each helper traces the reserver's face with its own cursor (its own speed), a line
-- another player advanced in the last 2 s melts nothing for it, any participant's melt keeps the
-- reservation alive, and the crack is the reserver's (the pet runs from them only). This module pays
-- the helpers when the block cracks: each helper who closed at least one full line gets the pet's catch
-- reward at their own coin multiplier and Catch Coins, once (Wallet source Catch, sku `help`), and
-- stats.helped + 1 (titles Helping Hand at 1, Warm Hands at 25). Helping needs no friend, invite or
-- purchase; a helper never takes or releases the block (rev 128: no purchase cracks a block).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local IceClasses = require(ReplicatedStorage.Shared.Config.IceClasses)
local CoThawLogic = require(ReplicatedStorage.Shared.Logic.CoThawLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Ice = require(script.Parent.Ice)
local Rewards = require(script.Parent.Rewards)
local Wallet = require(script.Parent.Wallet)
local Sync = require(script.Parent.Sync)
local Titles = require(script.Parent.Titles)

local CoThaw = {}

CoThaw.SKU = "help"
CoThaw.NOTIFY = "coThaw" -- Notify kind: { coins } to a rewarded helper (its toast)

-- Every reward paid this session (QA `coThaw` state and the engine specs): helper -> count, coins.
local paid: { [Player]: { n: number, coins: number } } = {}

local function isPlayer(who: any): boolean
	return typeof(who) == "Instance" and who:IsA("Player")
end

-- Pays the helpers of a cracked co-thaw block (R31). `holder` is the reserver (never paid as a helper).
-- Returns the helpers paid (engine specs).
function CoThaw.reward(block: Ice.Block, holder: Player?): { Player }
	local out: { Player } = {}
	local share = block.share
	if block.kind == "core" or not share or not holder then
		return out
	end
	for _, who in CoThawLogic.workers(share) do
		if not isPlayer(who) then
			continue
		end
		local helper = who :: Player
		if helper == holder or helper.Parent ~= Players or not CoThawLogic.fullLine(share, helper) then
			continue
		end
		local profile = PlayerData.get(helper)
		if not profile then
			continue
		end
		-- the pet's catch reward (15 s of its income) x the helper's coin multiplier, then Catch Coins
		local coins = Rewards.coinsForPlayer(helper, block.roll)
		if coins > 0 then
			local _, credited = Wallet.add(helper, coins, "Catch", CoThaw.SKU)
			coins = credited
		end
		profile.stats.helped += 1
		Sync.markDirty(helper)
		local cls = IceClasses.byId[block.cls]
		Analytics.custom(helper, "CoThawHelped", if cls then cls.order else 0, { block.biome, block.cls })
		Titles.check(helper, { kind = "helped" })
		if coins <= 0 then
			continue
		end
		Net.event("Notify"):FireClient(helper, CoThaw.NOTIFY, { coins = coins })
		local p = paid[helper] or { n = 0, coins = 0 }
		paid[helper] = p
		p.n += 1
		p.coins += coins
		table.insert(out, helper)
	end
	return out
end

-- Rewards paid to `player` this session (QA, engine specs).
function CoThaw.paid(player: Player): { n: number, coins: number }
	local p = paid[player]
	return if p then table.clone(p) else { n = 0, coins = 0 }
end

function CoThaw.start()
	Ice.onShareCracked(function(block: Ice.Block, holder: Player?)
		if block.kind ~= "core" then
			CoThaw.reward(block, holder)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		paid[player] = nil
	end)
end

return CoThaw
