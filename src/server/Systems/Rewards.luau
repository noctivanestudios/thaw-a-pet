--!strict
-- Prizes (GAME_SPEC R20, §4 Extension seams, ARC-01): the only path from a cracked block (or any
-- later source: Core Ice, Comets, mass thaw, automation) to a pet record and Coins.
--
-- A prize has one server id and one lifecycle: inBlock -> reserved -> running ->
-- (refrozen -> reserved -> running)* -> granted | discarded. `release` hands the prize to its
-- release mode; `instant` grants at once (today's behaviour), CAT-01 registers the Catch chase,
-- later capture phases register theirs. `grant` creates the pet and adds the Coins exactly once;
-- a second grant, or a grant after a discard, is refused.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local StatLogic = require(ReplicatedStorage.Shared.Logic.StatLogic)
local Mastery = require(ReplicatedStorage.Shared.Logic.SpeciesMastery)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local TitleLogic = require(ReplicatedStorage.Shared.Logic.TitleLogic)
local Provenance = require(script.Parent.Parent.Data.PetProvenance)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Wallet = require(script.Parent.Wallet)
local Exhibit = require(script.Parent.Exhibit)
local Analytics = require(script.Parent.Parent.Analytics)
-- Spawns agent (2026-12-05): WTH-02 catch Coins in the weather (R22), SOC-02 the economy source `Comet`
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Weather = require(script.Parent.Weather)

local Rewards = {}

export type State = "inBlock" | "reserved" | "running" | "refrozen" | "granted" | "discarded"

export type Prize = {
	id: string,
	owner: Player,
	roll: IceLogic.Roll,
	src: string, -- PetRecord.src ("thaw", "core", "comet", ...; saved pets may still carry "ember")
	state: State,
	mode: string,
	at: Vector3?, -- where it was released (the block's floor point)
	biome: string?, -- zone it was released in
	blockId: string?,
	cls: string?, -- the released block's ice class (rev 162b: how long its pet breaks out, Config/Breakout)
	-- set when granted
	record: any?,
	isNew: boolean?,
	coins: number?,
}

export type Outcome = {
	granted: boolean, -- true when this call granted the prize (instant modes)
	record: any?,
	isNew: boolean?,
	coins: number?,
	-- QLT-02 reveal card (BlockCracked's reveal table): `best` = the grade beats the player's earlier
	-- best of the species (Best yet!; a species' first pet sets its best silently, as SparkBest).
	-- Rev 45 (owner): no one-line Spark explainer on the first card.
	best: boolean?,
	personal: Mastery.Highlight?,
	mastery: Mastery.Promotion?,
	-- the catch's ordinal: the owner's `stats.freed` right after this grant (Codex audit 2026-12-04 #2:
	-- the FTUE counts a live catch by it, whichever of BlockCracked and StateSync arrives first)
	n: number?,
}

-- The reveal table BlockCracked carries as its 5th argument (Net.luau): only what the card and the
-- FTUE count need.
function Rewards.reveal(
	outcome: Outcome?,
	chased: boolean?
): {
	best: boolean?,
	n: number?,
	personal: Mastery.Highlight?,
	mastery: Mastery.Promotion?,
	chased: boolean?,
}
	return {
		chased = if chased and outcome and outcome.granted then true else nil,
		best = if outcome and outcome.best then true else nil,
		n = if outcome then outcome.n else nil,
		personal = if outcome then outcome.personal else nil,
		mastery = if outcome and outcome.granted then outcome.mastery else nil,
	}
end

-- A release mode decides what happens after the crack. It returns an Outcome: granted now, or
-- pending (the mode grants later through Rewards.grant or discards through Rewards.discard).
export type Mode = (prize: Prize) -> (boolean, string?, Outcome?)

local modes: { [string]: Mode } = {}
local live: { [string]: Prize } = {} -- non-terminal prizes by id
local grantedHooks: { (Prize) -> () } = {}
local discardedHooks: { (Prize, string) -> () } = {}

local TERMINAL = { granted = true, discarded = true }

-- Called after every grant, whatever the release mode (reveal card, crack effects of a later catch).
function Rewards.onGranted(callback: (Prize) -> ())
	table.insert(grantedHooks, callback)
end

-- Called after a prize ends without a pet (no listener since rev 151 removed the Ember's hook).
function Rewards.onDiscarded(callback: (Prize, string) -> ())
	table.insert(discardedHooks, callback)
end

function Rewards.registerMode(name: string, mode: Mode)
	modes[name] = mode
end

function Rewards.unregisterMode(name: string)
	assert(name ~= "instant", "instant is built in")
	modes[name] = nil
end

function Rewards.hasMode(name: string): boolean
	return modes[name] ~= nil
end

-- New prize for a rolled pet, reserved by its owner (the block was completed by them). Spec rev 128: no
-- prize is bought, so none is bound (the Thaw Charge path is gone).
function Rewards.create(owner: Player, roll: IceLogic.Roll, src: string): Prize
	local prize: Prize = {
		id = HttpService:GenerateGUID(false),
		owner = owner,
		roll = roll,
		src = src,
		state = "reserved",
		mode = "instant",
	}
	live[prize.id] = prize
	return prize
end

function Rewards.get(id: string): Prize?
	return live[id]
end

-- The catch reward of `roll` for `player` (R6 rev 3: 15 s of the pet's income x the player's coin
-- multiplier, then Catch Coins; the income includes the roll's Spark factor, rev 39). The owner's catch
-- (coinsFor) and a co-thaw helper's reward (R31, Systems/CoThaw: at the helper's own multipliers).
function Rewards.coinsForPlayer(player: Player, roll: IceLogic.Roll): number
	local sp = PetsConfig.byId[roll.sp]
	if not sp then
		return 0
	end
	local albumBonus = 0
	local pet = {
		sp = roll.sp,
		sz = roll.sz,
		va = roll.va,
		stars = 1,
		sk = roll.sk,
	}
	local perks = Perks.get(player)
	-- rev 55 (R36): Catch Coins talents and huddles act after the x6 coin multiplier cap
	local catchCoins = StatLogic.compute("catchCoins", 1, perks :: any)
	-- WTH-02 (R22): the weather's catch Coins factor (Blizzard x1.4) joins the coin multiplier inside the
	-- x6 cap, in the weather of the grant
	local mult =
		math.min(Economy.COIN_MULT_CAP, EconomyLogic.coinMult(perks, albumBonus) * Weather.effects().catchCoins)
	return math.floor(EconomyLogic.thawCoins(pet, sp) * mult * catchCoins)
end

-- Coins a prize pays on grant: its owner's catch reward (coinsForPlayer).
function Rewards.coinsFor(prize: Prize): number
	return Rewards.coinsForPlayer(prize.owner, prize.roll)
end

local function finish(prize: Prize, state: State, reason: string?)
	prize.state = state
	live[prize.id] = nil
	if state == "discarded" then
		for _, hook in discardedHooks do
			task.spawn(hook, prize, reason or "discarded")
		end
	end
end

-- Grants the prize once, in one step (R6): creates the pet record, adds its Coins through the
-- Wallet, counts it, logs the catch and places the pet on a free exhibit slot (a profile's first
-- caught pet follows instead, rev 63). Refused when the prize already ended or the collection is full
-- (the prize stays pending then).
function Rewards.grant(prize: Prize, chaseSeconds: number?): (boolean, string?, Outcome?)
	if TERMINAL[prize.state] then
		return false, `prize {prize.state}`, nil
	end
	if prize.owner.Parent == nil then
		finish(prize, "discarded", "owner left")
		return false, "owner left", nil
	end
	-- the species' best grade before this one (QLT-02 reveal: Best yet!)
	local before = PlayerData.get(prize.owner)
	local entry = before and before.album[prize.roll.sp]
	local bestBefore = if entry and SparkLogic.isGrade(entry.b) then entry.b else nil
	local record, isNew = Pets.grant(prize.owner, prize.roll, prize.src, prize.biome)
	if not record then
		return false, "Collection full", nil
	end
	local coins = Rewards.coinsFor(prize)
	-- SOC-02: a comet block's catch pays as the economy source `Comet` (§12), every other prize `Catch`
	local _, credited =
		Wallet.add(prize.owner, coins, if prize.src == "comet" then "Comet" else "Catch", prize.roll.rarity, prize.id)
	coins = credited
	local profile = PlayerData.get(prize.owner)
	local best = bestBefore ~= nil and SparkLogic.isGrade(record.sk) and record.sk > bestBefore
	local follows = false
	local ordinal: number? = nil
	local personal: Mastery.Highlight? = nil
	local mastery: Mastery.Promotion? = nil
	if profile then
		-- rev 63 (§9, FTU-01): the profile's first caught pet follows; the fill below skips followers,
		-- so the exhibit stays empty until the second pet
		follows = PlaceLogic.followFirstCatch(profile, record.id)
		profile.stats.freed += 1
		personal, mastery = Mastery.caught(profile, record)
		ordinal = profile.stats.freed
		SparkLogic.countCatch(profile.stats, record.sk) -- §5 stats.byGrade (rev 39)
		-- §5 title counters (R23, TTL-01): byRarity, byVariant, weatherFreed (the server's weather)
		TitleLogic.countCatch(
			profile.stats,
			prize.roll.rarity,
			record.va,
			Workspace:GetAttribute("Weather"),
			if prize.mode == "catch" then prize.roll.sp else nil
		)
		if profile.ftue.firstPetAt == 0 then
			profile.ftue.firstPetAt = os.time()
		end
	end
	-- §12. Keep rarity and grade in their original fields. Instant prizes have no
	-- chase, and the Core Ice block has a different class from its reward roll.
	local class = prize.cls or (if prize.src == "core" then "core" else prize.roll.cls or "unknown")
	Analytics.custom(prize.owner, "PetCaught", chaseSeconds or 0, {
		prize.roll.rarity,
		SparkLogic.letter(record.sk),
		`{class}|{Weather.current()}`,
	})
	prize.record, prize.isNew, prize.coins = record, isNew, coins
	finish(prize, "granted")
	-- auto-place on a free exhibit slot so the pet shows up at home right away (a follower never goes
	-- on show, R40). autoFill publishes the base only: a new follower needs the Followers attribute
	-- too (Exhibit.refresh), or no client draws it (FTU-01 engine test, Studio 2026-12-04)
	Exhibit.autoFill(prize.owner)
	if follows then
		Exhibit.refresh(prize.owner)
	end
	for _, hook in grantedHooks do
		task.spawn(hook, prize)
	end
	return true,
		nil,
		{
			granted = true,
			record = Provenance.public(record),
			isNew = isNew,
			coins = coins,
			best = best,
			n = ordinal,
			personal = personal,
			mastery = mastery,
		}
end

-- Ends a prize without a pet (expired personal block, owner left, full collection at catch time).
function Rewards.discard(prize: Prize, reason: string): boolean
	if TERMINAL[prize.state] then
		return false
	end
	finish(prize, "discarded", reason)
	print(`[rewards] prize {prize.id} discarded: {reason}`)
	return true
end

-- Moves a non-terminal prize along its lifecycle (running, refrozen, reserved) for release modes.
function Rewards.setState(prize: Prize, state: State): boolean
	if TERMINAL[prize.state] or TERMINAL[state] then
		return false
	end
	prize.state = state
	return true
end

-- Hands the prize to a release mode (default instant).
function Rewards.release(prize: Prize, modeName: string?): (boolean, string?, Outcome?)
	local name = modeName or "instant"
	local mode = modes[name]
	if not mode then
		return false, `no release mode {name}`, nil
	end
	prize.mode = name
	local ok, granted, reason, outcome = pcall(mode, prize)
	if not ok then
		warn(`[rewards] release mode {name} failed: {granted}`)
		Rewards.discard(prize, "release error")
		return false, "release error", nil
	end
	return granted, reason, outcome
end

-- R20: a prize whose owner leaves the server is discarded.
Players.PlayerRemoving:Connect(function(player: Player)
	for _, prize in live do
		if prize.owner == player then
			Rewards.discard(prize, "owner left")
		end
	end
end)

Rewards.registerMode("instant", function(prize: Prize)
	return Rewards.grant(prize)
end)

return Rewards
