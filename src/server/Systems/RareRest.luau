--!strict
-- Rare rest on the server (GAME_SPEC R35, §4 Rare rest; RAR-01) and the prize roll of shared blocks.
-- Per zone: one RareLogic clock (shared + Mythic-to-Divine), created resting at server start from this
-- module's own Random stream. The clocks live only in server memory: no attribute, remote or log line
-- carries them.
--
-- The shared roll (`roll`; Systems/Ice zone refills, Systems/Comets): the class's tiers without the
-- resting ones (every rare tier on a zone's first fill), the weather's variant chance (R22, WTH-02),
-- the species conditions (R25), then a Legendary-or-rarer result starts the zone's rests at once. The
-- rest starts when the roll is made, not when the block finds its place: a roll waiting for a place
-- already holds the zone's rare window, so two waiting rolls can never both be rare (RAR-01-AC1).
-- Exempt (they never pass here): QA and re-frozen blocks.
-- Analytics: `RareSpawn` when such a block spawns (`spawned`, Systems/Ice and Comets), `RareRested`
-- per zone and tier every RareWindows.RESTED_EVERY seconds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local RareWindows = require(ReplicatedStorage.Shared.Config.RareWindows)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local RareLogic = require(ReplicatedStorage.Shared.Logic.RareLogic)
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
local Analytics = require(script.Parent.Parent.Analytics)
local Weather = require(script.Parent.Weather)

local RareRest = {}

local clocks: { [string]: RareLogic.Clock } = {}
local restRng = Random.new() -- rest lengths only (R35: the server's own stream)
local rested: { [string]: { [string]: number } } = {} -- zone -> tier -> rolls since the last flush
local forced: { [string]: string } = {} -- QA: the zone's next shared roll is a Legendary of this class
-- first-fill rolls per zone, and how many of them were Legendary or rarer (always 0; RAR-01-AC3 engine)
local firstRolls: { [string]: { n: number, rare: number } } = {}

local function clockOf(biomeId: string): RareLogic.Clock
	local c = clocks[biomeId]
	if not c then
		c = RareLogic.newClock(os.clock(), restRng)
		clocks[biomeId] = c
	end
	return c
end

-- Every tier but Legendary (QA `rare roll`: the forced roll can only land on Legendary).
local ONLY_LEGENDARY: RareLogic.Resting = {}
for _, r in Rarities.list do
	if r.id ~= "legendary" then
		ONLY_LEGENDARY[r.id] = true
	end
end

-- The prize of a new shared block of class `cls` in zone `biomeId` (R1 with R22, R25, R35). `first`:
-- the zone's first fill (no rare tier at all). `rng`: the caller's roll stream.
-- Rev 110 (SOC-02 comet prize): `comet` rolls a comet's pet (IceLogic.rollClass opts.comet: the odds
-- one tier up, never below Rare, Starfall; `comet.starfall` forces Starfall for QA). The rests hold
-- as for a refill: a resting tier is drawn again from the open comet tiers, and the species-condition
-- replacement never takes a resting tier or one below Rare.
-- SCAR-05: `area` names the part of the zone the block stands in (the Heartwood's field: "inner"), for
-- the species bound to it (SpeciesConditions, R25 area); the part shares the zone's rest clocks.
function RareRest.roll(
	biomeId: string,
	cls: string,
	rng: Random,
	first: boolean?,
	comet: { starfall: boolean? }?,
	area: string?
): IceLogic.Roll
	local now = os.clock()
	local clock = clockOf(biomeId)
	local resting = if first then RareLogic.ALL else RareLogic.resting(clock, now)
	local classId = cls
	local force = forced[biomeId]
	if force and not first and not resting.legendary then
		forced[biomeId] = nil
		classId = force
		resting = ONLY_LEGENDARY
	end
	local roll, fell = IceLogic.rollClass(biomeId, classId, rng, nil, {
		resting = resting,
		variantChance = Weather.effects().variantChance,
		comet = comet ~= nil,
		starfall = comet ~= nil and comet.starfall == true,
	})
	local skip: RareLogic.Resting = if comet then IceLogic.cometExcluded(resting) else resting
	-- SCAR-05 (R25 area): a block of a zone's part (the Heartwood's field: "inner") rolls with that part
	-- in its context, so the part's own species can spawn there; the zone's rests are shared
	local ctx = SpeciesConditions.live()
	if area then
		ctx.area = area
	end
	roll = SpeciesConditions.apply(roll, biomeId, classId, rng, ctx, skip)
	if first then
		local f = firstRolls[biomeId] or { n = 0, rare = 0 }
		firstRolls[biomeId] = f
		f.n += 1
		if RareLogic.isRare(roll.rarity) then
			f.rare += 1
		end
	end
	if fell and RareLogic.isRare(fell) then
		local byTier = rested[biomeId] or {}
		rested[biomeId] = byTier
		byTier[fell] = (byTier[fell] or 0) + 1
	end
	if RareLogic.isRare(roll.rarity) then
		RareLogic.spawned(clock, roll.rarity, now, restRng)
	end
	return roll
end

-- The first fill's rolls per zone (engine tests): { [zone] = { n, rare } } (a copy).
function RareRest.firstFill(): { [string]: { n: number, rare: number } }
	local out = {}
	for id, f in firstRolls do
		out[id] = { n = f.n, rare = f.rare }
	end
	return out
end

-- Core Ice (COR-01, R35): the lobby's clocks, the same ranges as a zone's, resting from server start.
RareRest.LOBBY = "lobby"

-- The hook CoreIce.setLobbyRest takes (wired in the server init; Ice requires this module and CoreIce
-- requires Ice, so this module never requires CoreIce): `resting()` is the set of rare tiers the lobby
-- rests now; `spawned(rarity)` starts its rests after a Legendary-or-rarer reward and logs `RareSpawn`
-- (zone `lobby`, class `core`).
function RareRest.lobbyRest(): { resting: () -> RareLogic.Resting, spawned: (rarity: string) -> () }
	return {
		resting = function(): RareLogic.Resting
			return RareLogic.resting(clockOf(RareRest.LOBBY), os.clock())
		end,
		spawned = function(rarity: string)
			if RareLogic.isRare(rarity) then
				RareLogic.spawned(clockOf(RareRest.LOBBY), rarity, os.clock(), restRng)
				RareRest.spawned(RareRest.LOBBY, rarity, "core")
			end
		end,
	}
end

-- Whether rare tier `tier` is open in the zone now (tests and QA).
function RareRest.isOpen(biomeId: string, tier: string): boolean
	return RareLogic.isOpen(clockOf(biomeId), tier, os.clock())
end

-- A shared Legendary-or-rarer block stood up (analytics `RareSpawn`, §12): zone, tier, class.
function RareRest.spawned(biomeId: string, rarity: string, cls: string)
	if not RareLogic.isRare(rarity) then
		return
	end
	local someone = Players:GetPlayers()[1]
	if someone then
		Analytics.custom(someone, "RareSpawn", Rarities.get(rarity).tier, { biomeId, rarity, cls })
	end
end

-- Logs and clears the RareRested sums (once per zone and tier with a count).
function RareRest.flush()
	local someone = Players:GetPlayers()[1]
	for biomeId, byTier in rested do
		for tier, n in byTier do
			if someone and n > 0 then
				Analytics.custom(someone, "RareRested", n, { biomeId, tier })
			end
		end
	end
	table.clear(rested)
end

-- QA (Studio and allowlist only, through Systems/Comets): "open" ends every rest of the zone now;
-- "roll" makes the zone's next shared roll a Legendary, in the zone's first class of Large, Titan and
-- Core that holds one (Coral's Legendaries need a Titan; refused while Legendary rests);
-- "state" says which tiers are open, never a clock. Returns a result table or a refusal string.
function RareRest.qa(action: any, biomeId: any): any
	-- the lobby (Core Ice clocks) takes open and state; roll finds no Large/Titan/Core table there
	if type(biomeId) ~= "string" or not (Biomes.byId[biomeId] or biomeId == RareRest.LOBBY) then
		return "zone must be a biome id or lobby"
	end
	if action == "open" then
		RareLogic.open(clockOf(biomeId), os.clock())
		return { zone = biomeId, open = true }
	elseif action == "roll" then
		local cls: string? = nil
		for _, id in { "large", "titan", "core" } do
			local ok, weights = pcall(IceLogic.classWeights, biomeId, id)
			if ok and weights.legendary and #IceLogic.allowed(biomeId, "legendary", id) > 0 then
				cls = id
				break
			end
		end
		if not cls then
			return `no block holds a Legendary in {biomeId}`
		end
		if not RareRest.isOpen(biomeId, "legendary") then
			return `legendary rests in {biomeId}; run rare open {biomeId} first`
		end
		forced[biomeId] = cls
		return { zone = biomeId, forced = "legendary", class = cls }
	elseif action == "state" then
		local open: { string } = {}
		for _, id in RareWindows.TIERS do
			if RareRest.isOpen(biomeId, id) then
				table.insert(open, id)
			end
		end
		return { zone = biomeId, open = open }
	end
	return "action must be open, roll or state"
end

function RareRest.start()
	-- R35: every zone's clocks start resting at server start (and the lobby's, for Core Ice)
	for _, b in Biomes.list do
		clockOf(b.id)
	end
	clockOf(RareRest.LOBBY)
	task.spawn(function()
		while true do
			task.wait(RareWindows.RESTED_EVERY)
			RareRest.flush()
		end
	end)
end

return RareRest
