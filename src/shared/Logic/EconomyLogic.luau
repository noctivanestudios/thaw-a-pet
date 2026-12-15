--!strict
-- Pure economy rules (GAME_SPEC §4 Upgrades, §6, R7, R8, R14). No Instances, no services: the
-- server and the client call the same functions, the tests call them with plain tables.
-- Since ARC-01 the stat functions (thaw speed, tolerance, coin multiplier, slots, walk speed) are thin
-- wrappers: the base comes from gear levels here, every pass/boost/event factor is a Config/Modifiers
-- entry applied by Logic/StatLogic. The numbers did not change.

local Economy = require(script.Parent.Parent.Config.Economy)
local PetTypes = require(script.Parent.Parent.Config.PetTypes)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local StatLogic = require(script.Parent.StatLogic)
local SparkLogic = require(script.Parent.SparkLogic)
local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any

local EconomyLogic = {}

export type Perks = {
	wideBeam: boolean?,
	doubleCoins: boolean?,
	exhibitPlus: boolean?,
	doubleHeat: boolean?,
	twinBeam: boolean?,
	vip: boolean?,
	heatRush: boolean?, -- timed product active
	incomeRush: boolean?,
	festival: boolean?, -- server-wide
	bonus: { any }?, -- rev 55 pet bonuses: Modifier entries from Systems/Bonuses (Logic/StatLogic applies them)
	coreWarmth: boolean?, -- COR-02 (R12 rev 147): Core Warmth runs (session only, Systems/Perks)
	live: { any }?, -- spec rev 164 (OPS-02): server-wide live-ops boosts (Logic/LiveOpsLogic.modifiers)
}

function EconomyLogic.heatSpeed(level: number): number
	return 1 + Economy.HEAT_STEP * (level - 1)
end

-- Heater tiers 1..12 (GAME_SPEC §3 Heaters, EconomyData.json `heaters`; UPG-01).
export type Heater = { id: string, name: string, heat: number, price: number }

EconomyLogic.HEATER_MAX = (#EconomyData.heaters) :: number

-- The heater of a tier (clamped to 1..12).
function EconomyLogic.heater(tier: number): Heater
	local list = EconomyData.heaters
	local i = math.clamp(math.floor(if tier == tier then tier else 1), 1, #list)
	return list[i] :: Heater
end

-- Coins to buy the tier after `tier`, or nil at the last tier.
function EconomyLogic.nextHeaterCost(tier: number): number?
	if tier >= EconomyLogic.HEATER_MAX then
		return nil
	end
	return EconomyLogic.heater(tier + 1).price
end

-- Price of gear level `level` -> `level + 1` (GAME_SPEC §3: base x growth^level, whole Coins), or
-- nil at the track's max level. Tracks: EconomyData.json `beam`, `boots`, `net`.
function EconomyLogic.gearCost(track: "beam" | "boots" | "net", level: number): number?
	local t = EconomyData[track]
	if level >= t.maxLevel then
		return nil
	end
	return math.floor(t.base * t.growth ^ math.max(level, 0))
end

-- The R14 speed factor (rev 69): passes, boosts and events (Config/Modifiers `thawSpeed`), capped at
-- 40. Beam Width no longer counts here: it narrows the lines (`lineWidth`), the same x(1 + 0.04 x level)
-- on the time. Server (Systems/Ice.speedFor) and client (state snapshot `speed`, Systems/Sync) read
-- this number.
function EconomyLogic.speedFactor(perks: Perks?): number
	return StatLogic.compute("thawSpeed", 1, perks :: any)
end

-- The line width multiplier (rev 69, owner: "the width shrinks with upgrades, synergies and pet
-- abilities"): Beam Width 1 / (1 + timeCut x level), then Wide Beam and pet entries (Config/Modifiers
-- `lineWidth`, `extra` for pet bonuses), never under Config/Trace WIDTH_FLOOR. A line half as wide needs
-- half the time on each spot.
function EconomyLogic.lineWidth(beam: number, perks: Perks?, extra: { any }?): number
	return StatLogic.compute("lineWidth", 1 / EconomyLogic.beamSpeed(beam), perks :: any, extra)
end

-- The rarity's thaw time factor (R14 rev 69, EconomyData `thaw.rarity`; 1 for an unknown rarity).
function EconomyLogic.rarityTime(rarity: string?): number
	local r = if rarity then Rarities.byId[rarity] else nil
	local list = EconomyData.thaw.rarity
	return if r and list and list[r.tier] then list[r.tier] else 1
end

local function classOf(classId: string): any
	for _, c in EconomyData.classes do
		if c.id == classId then
			return c
		end
	end
	error(`unknown ice class {classId}`)
end

local function classSeconds(classId: string): number
	return classOf(classId).seconds
end

-- The full-speed heat of a block whose needed heat is `need` (spec rev 90, R14/R18): the Heat at which it
-- thaws in its class seconds, need x the class's heat / need factors (EconomyData classes: Medium needs
-- zone heat x 1.5 and thaws at full speed at zone heat x 3). Derived from the block's own need, so a
-- Core Ice block's lowered need (Systems/Ice) lowers it the same way.
function EconomyLogic.fullHeat(classId: string, need: number): number
	local c = classOf(classId)
	return need * c.heat / (c.need or c.heat)
end

-- A block's base thaw seconds (R14 rev 69): class seconds x the rarity factor, at exactly the needed
-- heat, speed 1 and full line width.
function EconomyLogic.baseSeconds(classId: string, rarity: string?): number
	return classSeconds(classId) * EconomyLogic.rarityTime(rarity)
end

-- The Heat part of the melt speed (R14 rev 124, owner 2026-12-06: "Heat only decides which blocks are
-- open"): (Heat / full-speed heat)^0.6 below the full-speed heat (a class the Heat bonus opened one heater
-- early melts slower than its class time), 1 from it up: Heat above it no longer melts faster (speed
-- comes from Thaw Speed and the boosts). `full`: the block's full-speed heat (nil: the needed heat).
function EconomyLogic.heatFactor(heat: number, full: number?): number
	if not (heat > 0) then
		return 0
	end
	return math.min(1, heat / math.max(full or 0, 1e-9)) ^ EconomyData.thaw.exponent
end

-- Melt speed (R14 rev 69, rev 90, rev 124): the Heat part (`heatFactor`: below the full-speed heat only)
-- x the speed factor x `factor` (a re-frozen block: 2, R19). `full` is the block's full-speed heat
-- (EconomyLogic.fullHeat; the needed heat when nil). 0 when the Heat is below the needed heat (R18) or
-- the speed is not positive.
function EconomyLogic.meltSpeed(neededHeat: number, heat: number, speed: number, factor: number?, full: number?): number
	if heat <= 0 or heat < neededHeat or not (speed > 0) then
		return 0
	end
	local f = if factor and factor > 0 then factor else 1
	return EconomyLogic.heatFactor(heat, full or neededHeat) * speed * f
end

-- Thaw seconds of a block (GAME_SPEC R14): base seconds (class x rarity) / the Heat part (`heatFactor`:
-- (full-speed heat / Heat)^0.6 below the full-speed heat, 1 from it up; rev 124) x line width / speed, at
-- least EconomyData `thaw.minSeconds` (rev 90: the full-speed heat is EconomyLogic.fullHeat of the needed
-- heat). The dwell part of the time:
-- the hand's moves between lines come on top (tools/sim/trace_sim.luau measures them). math.huge when
-- the heater is too weak (R18) or the speed is not positive.
function EconomyLogic.thawTimeAt(
	classId: string,
	neededHeat: number,
	heat: number,
	speed: number,
	width: number?,
	rarity: string?
): number
	if heat <= 0 or heat < neededHeat or not (speed > 0) then
		return math.huge
	end
	local base = EconomyLogic.baseSeconds(classId, rarity)
		/ EconomyLogic.heatFactor(heat, EconomyLogic.fullHeat(classId, neededHeat))
		* (width or 1)
	return math.max(EconomyData.thaw.minSeconds, base / speed)
end

-- R19 / R20 (review 2026-12-08 medium 2, spec rev 139): the re-frozen thaw factor (R19: twice as fast).
EconomyLogic.REFREEZE_FACTOR = EconomyData.refreeze.thawFactor :: number

-- The expected no-kit thaw seconds of a re-frozen block of class `classId` and `rarity` (R14 at the
-- block's full-speed Heat, speed 1 and full line width, x the thaw factor `factor`; default the
-- re-frozen one). The dwell part only: the hand's moves come on top (trace_sim --only refreeze).
function EconomyLogic.refreezeExpected(classId: string, rarity: string?, factor: number?): number
	local f = if type(factor) == "number" and factor > 0 then factor else EconomyLogic.REFREEZE_FACTOR
	-- the melt speed is heat part x speed x factor (meltSpeed), so the factor acts as speed here
	return EconomyLogic.thawTimeAt(classId, 1, EconomyLogic.fullHeat(classId, 1), f, 1, rarity)
end

-- Seconds a re-frozen block of class `classId` and `rarity` lasts before its prize is discarded (R20):
-- max(windowMin, windowFactor x refreezeExpected), whole seconds up. Before rev 139 a literal 90 s.
function EconomyLogic.refreezeSeconds(classId: string, rarity: string?, factor: number?): number
	local r = EconomyData.refreeze
	return math.ceil(math.max(r.windowMin, r.windowFactor * EconomyLogic.refreezeExpected(classId, rarity, factor)))
end

-- Thaw seconds of a block (GAME_SPEC R14) for a Beam level and perks. Same formula as
-- tools/sim/economy_model.mjs; weather (R22) joins as a thawSpeed modifier later (WTH-02).
function EconomyLogic.thawTime(
	classId: string,
	neededHeat: number,
	heat: number,
	beam: number,
	perks: Perks?,
	rarity: string?
): number
	return EconomyLogic.thawTimeAt(
		classId,
		neededHeat,
		heat,
		EconomyLogic.speedFactor(perks),
		EconomyLogic.lineWidth(beam, perks),
		rarity
	)
end

-- Legacy (rev 1) heat level price; rev 3 heater prices: EconomyLogic.nextHeaterCost.
function EconomyLogic.heatCost(level: number): number?
	if level >= Economy.HEAT_MAX then
		return nil
	end
	return math.floor(Economy.HEAT_BASE * Economy.HEAT_GROWTH ^ (level - 1))
end

function EconomyLogic.beamSpeed(level: number): number
	return 1 + Economy.BEAM_SPEED_STEP * level
end

function EconomyLogic.beamCost(level: number): number?
	if level >= Economy.BEAM_MAX then
		return nil
	end
	return math.floor(Economy.BEAM_BASE * Economy.BEAM_GROWTH ^ level)
end

-- Legacy (rev 1) thaw speed: 1 + 0.18 x (heat level - 1), x Beam, x boosts, capped. The game melts
-- at EconomyLogic.meltSpeed since rev 69; kept for the ARC-01 fixture tests only.
function EconomyLogic.thawSpeed(heat: number, beam: number, perks: Perks?): number
	local base = Economy.BASE_SPEED * EconomyLogic.heatSpeed(heat) * EconomyLogic.beamSpeed(beam)
	return StatLogic.compute("thawSpeed", base, perks :: any)
end

-- Coin multiplier for thaw rewards and income (R14), capped. albumBonus is a fraction (0.1 = +10 %).
function EconomyLogic.coinMult(perks: Perks?, albumBonus: number?): number
	return StatLogic.compute("coinMult", 1 + (albumBonus or 0), perks :: any)
end

-- Rush, live Income and pet income stack until the combined G4 ceiling.
function EconomyLogic.incomeMult(perks: Perks?, albumBonus: number?): number
	local mult = EconomyLogic.coinMult(perks, albumBonus) * StatLogic.compute("incomeBoost", 1, perks :: any)
	return math.min(mult, Economy.INCOME_MULT_CAP)
end

function EconomyLogic.slotCount(slotsBought: number, perks: Perks?): number
	local base = Economy.BASE_SLOTS + math.clamp(slotsBought, 0, #Economy.SLOT_COSTS)
	return StatLogic.compute("slots", base, perks :: any)
end

-- Walk speed from the Speed (Boots) level (GAME_SPEC §3 rev 12, rev 100: 16 + 1 x level, 64 at 48).
function EconomyLogic.walkSpeed(boots: number, perks: Perks?): number
	local level = math.clamp(boots, 0, Economy.BOOTS_MAX)
	return StatLogic.compute("walkSpeed", Economy.WALK_BASE + Economy.WALK_STEP * level, perks :: any)
end

function EconomyLogic.nextSlotCost(slotsBought: number): number?
	return Economy.SLOT_COSTS[slotsBought + 1]
end

-- Follow slots (GAME_SPEC §3 Follow slots, rev 60; FOL-02): `EconomyData.follow` is read on every call
-- (never copied), so a retune by ECO-03 is data only. Slot 1 is free; slot n (2..max) costs the
-- (n - free)th entry of `prices` and opens when the (n - free)th zone of `zones` is unlocked.
function EconomyLogic.followFree(): number
	return EconomyData.follow.free
end

function EconomyLogic.followMax(): number
	return EconomyData.follow.max
end

-- Coins for follow slot `n`: 0 for the free slots, nil beyond the max or for a non-whole n.
function EconomyLogic.followSlotCost(n: number): number?
	local f = EconomyData.follow
	if type(n) ~= "number" or n ~= math.floor(n) or n < 1 or n > f.max then
		return nil
	end
	if n <= f.free then
		return 0
	end
	return f.prices[n - f.free]
end

-- The zone id whose unlock opens follow slot `n` (nil for the free slots or beyond the max).
function EconomyLogic.followSlotZone(n: number): string?
	local f = EconomyData.follow
	if type(n) ~= "number" or n ~= math.floor(n) or n <= f.free or n > f.max then
		return nil
	end
	return f.zones[n - f.free]
end

export type PetLike = { sp: string, sz: number, va: string, stars: number?, sk: number? }
export type SpeciesLike = { rarity: string, biome: string }

function EconomyLogic.earnsPetIncome(speciesId: string): boolean
	return not PetTypes.has(speciesId, "Fairy")
end

-- Income per second of one pet on an exhibit slot, before the coin multiplier (§3): zone base x
-- rarity x STAR_INCOME^(stars - 1) x the Spark factor of its grade (rev 39, R26; x1 without a grade).
-- Rev 51 (owner): the rolled size `sz` is visual only (model scale) and the season stamp is gone, so
-- neither changes income; a saved record that still carries `st` earns the same. Rev 122 (owner):
-- the variant `va` is visual only too: a Golden pet earns what a Normal one of the same species,
-- stars and grade earns. Fairy companions have zero base income and catch reward.
function EconomyLogic.petIncome(pet: PetLike, species: SpeciesLike): number
	if not EconomyLogic.earnsPetIncome(pet.sp) then
		return 0
	end
	local r = Rarities.get(species.rarity)
	local b = Biomes.get(species.biome)
	local v = r.income * b.rules.income
	v *= Economy.STAR_INCOME ^ ((pet.stars or 1) - 1)
	v *= SparkLogic.factor(pet.sk)
	return v
end

-- Coins for catching a pet, before the coin multiplier (R6, rev 3): 15 s of its income.
function EconomyLogic.thawCoins(pet: PetLike, species: SpeciesLike): number
	return EconomyData.thawRewardSeconds * EconomyLogic.petIncome(pet, species)
end

-- Legacy (rev 1) active thaw time: seam length x the biome's thickness / speed. The game uses the R14
-- time (EconomyLogic.thawTime / traceRate) since HTR-01; kept for the ARC-01 fixture tests only.
function EconomyLogic.thawSeconds(rarity: string, biomeId: string, speed: number): number
	return Rarities.get(rarity).seam * Biomes.get(biomeId).rules.thickness / math.max(speed, 0.01)
end

function EconomyLogic.addCoins(balance: number, amount: number): number
	if amount ~= amount or amount == math.huge then
		return balance
	end
	return math.clamp(balance + amount, 0, Economy.MAX_COINS)
end

-- Album income bonus (fraction) from discovered counts per biome.
function EconomyLogic.albumBonus(discoveredByBiome: { [string]: number }): number
	local bonus = 0
	for _, count in discoveredByBiome do
		for threshold, value in Economy.ALBUM_BIOME_BONUS do
			if count >= threshold then
				bonus += value
			end
		end
	end
	return bonus
end

return EconomyLogic
