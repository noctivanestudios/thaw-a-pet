--!strict
-- Bestiary (GAME_SPEC §4 Bestiary, R25; ALB-01, rev 35). The server side of the Bestiary: the view
-- each client draws (Logic/AlbumLogic.view: an undiscovered species is only its number) and the
-- milestones (income bonus through Systems/Exhibit, Coins, the 140-found Income Rush).
-- Spec rev 151 (owner: "Amber [Ember] is a very strange mechanic that also activates automatically ...
-- better to just remove it"): no Embers. The saved `embers` / `emberZones` counts stay in the profile,
-- read and clamped on load and otherwise ignored, so an older server reading the save still works.
--
-- Research levels are bought in Upgrades (Logic/UpgradeLogic track "bestiary", remote BuyUpgrade,
-- sink "Bestiary"). Discovery itself is Systems/Pets.discover (lifetime, separate from ownership):
-- trading away or releasing the last pet of a species keeps it discovered with an owned count of 0.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local AlbumLogic = require(ReplicatedStorage.Shared.Logic.AlbumLogic)
local AchievementConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Achievements)
local AchievementLogic = require(ReplicatedStorage.Shared.Logic.AchievementLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Sync = require(script.Parent.Sync)
local Wallet = require(script.Parent.Wallet)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local QA = require(script.Parent.QA)

local Album = {}

-- the retired Ember counts (rev 151) are clamped to this on load (about 15 could be earned in all)
Album.EMBER_MAX = 1000

-- The player's Bestiary as the client sees it (AlbumLogic.view).
function Album.view(player: Player): { [string]: any }?
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	return AlbumLogic.view(profile, { income = Exhibit.incomePerSecond(player) })
end

-- Income bonus (fraction) from the player's claimed milestones; Systems/Exhibit multiplies income.
function Album.bonus(player: Player): number
	local profile = PlayerData.get(player)
	return if profile then AlbumLogic.incomeBonus(profile.milestones) else 0
end

-- Claims every milestone the player has reached (after a discovery, a trade, a load): marks it, pays
-- its Coins (Wallet source "Milestone") and its Income Rush (rev 151: the 140-found milestone, through
-- the achievements' boost grant), refreshes the exhibit income, saves once and tells the client.
-- Returns the ids.
function Album.check(player: Player): { string }
	local profile = PlayerData.get(player)
	if not profile then
		return {}
	end
	local due = AlbumLogic.due(profile)
	if #due == 0 then
		return {}
	end
	local income = Exhibit.incomePerSecond(player)
	local ids: { string } = {}
	local items: { { [string]: any } } = {}
	for _, m in due do
		if m.rush > 0 then
			local ok = pcall(
				AchievementLogic.applyReward,
				profile,
				nil,
				{ kind = "boost", minutes = m.rush } :: AchievementConfig.Reward,
				os.time()
			)
			if not ok then
				warn(`[Album] cannot grant item for {m.id}, leaving milestone unclaimed`)
				continue
			end
		end
		profile.milestones[m.id] = true
		local coins = AlbumLogic.milestoneCoins(m, income)
		if coins > 0 then
			local _, credited = Wallet.add(player, coins, "Milestone", m.id)
			coins = credited
		end
		table.insert(ids, m.id)
		table.insert(
			items,
			{ id = m.id, kind = m.kind, biome = m.biome, at = m.at, bonus = m.bonus, coins = coins, rush = m.rush }
		)
	end
	if #ids == 0 then
		return ids
	end
	Exhibit.refresh(player) -- income/s with the new bonus
	Sync.markDirty(player)
	PlayerData.save(player)
	Net.event("Notify"):FireClient(player, "milestone", { items = items })
	return ids
end

-- Repairs the Bestiary numbers of a loaded save (whole, in range) before anything reads them. The
-- retired Ember counts (rev 151) are only clamped: nothing reads them, an older server still can.
local function sanitize(profile: any)
	local level = AlbumLogic.level(profile)
	if profile.bestiaryLevel ~= level then
		profile.bestiaryLevel = level
	end
	local embers = profile.embers
	if type(embers) ~= "number" or embers ~= embers or embers < 0 or embers ~= math.floor(embers) then
		profile.embers = if type(embers) == "number" and embers == embers then math.max(0, math.floor(embers)) else 0
	end
	profile.embers = math.min(profile.embers, Album.EMBER_MAX) -- also catches inf
	if type(profile.emberZones) ~= "table" then
		profile.emberZones = {}
	end
	for zoneId, n in profile.emberZones do
		if Biomes.byId[zoneId] == nil or type(n) ~= "number" or n ~= n or n < 1 then
			profile.emberZones[zoneId] = nil
		else
			profile.emberZones[zoneId] = math.min(math.floor(n), Album.EMBER_MAX)
		end
	end
end

local function registerQA()
	local function target(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if p and QA.allowed(true, p.UserId) then p else nil
	end
	QA.register(
		"bestiary",
		"bestiary(userId, level?) set the research level (ALB-01); returns the counts",
		function(userId, level)
			local p = target(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return nil
			end
			PlayerData.markQA(p)
			if type(level) == "number" then
				profile.bestiaryLevel = math.clamp(math.floor(level), 0, AlbumLogic.MAX_LEVEL)
			end
			Sync.markDirty(p)
			return {
				level = profile.bestiaryLevel,
				found = AlbumLogic.foundCount(profile.album),
				bonus = AlbumLogic.incomeBonus(profile.milestones),
			}
		end
	)
	QA.register(
		"discover",
		"discover(userId, zoneId, count) mark the first `count` species of a zone discovered (by number) without pets (ALB-01)",
		function(userId, zoneId, count)
			local p = target(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile or type(zoneId) ~= "string" or not PetsConfig.byBiome[zoneId] then
				return nil
			end
			PlayerData.markQA(p)
			local list = table.clone(PetsConfig.byBiome[zoneId])
			table.sort(list, function(a, b)
				return a.number < b.number
			end)
			local n = math.clamp(math.floor(tonumber(count) or 0), 0, #list)
			for i = 1, n do
				Pets.discover(profile, { sp = list[i].id, sz = 1, va = "normal" })
			end
			Sync.markDirty(p)
			return Album.check(p)
		end
	)
end

function Album.start()
	Exhibit.setAlbumBonus(Album.bonus)
	PlayerData.onLoaded(function(player: Player, profile: any)
		sanitize(profile)
		Album.check(player)
	end)
	-- after a grant settles: a discovery (a catch, a trade, any pet grant) can reach a milestone
	Pets.onGranted(function(player: Player, _record: any, _isNew: boolean)
		task.defer(Album.check, player)
	end)
	Sync.addProvider(function(player: Player, state: { [string]: any })
		local profile = PlayerData.get(player)
		state.bestiaryLevel = if profile then AlbumLogic.level(profile) else 0
		state.albumBonus = Album.bonus(player)
	end)
	-- GetBestiary(): the view, nothing else (Net/Contracts: no arguments)
	Guard.onInvoke("GetBestiary", function(player: Player): any
		return Album.view(player)
	end)
	registerQA()
end

return Album
