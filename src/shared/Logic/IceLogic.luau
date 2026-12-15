--!strict
-- Pure rules for ice blocks (GAME_SPEC R1, R3, R14, §3): the spawn-time pet roll, block dimensions,
-- the seam layout (rev 69: layers of seams, drawn on the trace face the player approaches) and what a
-- thaw of a block is for a player (`thaw`). Everything is deterministic from a seed so the server and
-- every client build the same cracks without sending geometry over the network.
--
-- Face coordinates: u (right) and v (up) in "face units"; the face spans [-2, 2] on both axes,
-- whatever the block's size in studs.

local Rarities = require(script.Parent.Parent.Config.Rarities)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Pets = require(script.Parent.Parent.Config.Pets)
local Economy = require(script.Parent.Parent.Config.Economy)
local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local IceClasses = require(script.Parent.Parent.Config.IceClasses)
local Trace = require(script.Parent.Parent.Config.Trace)
local CometsConfig = require(script.Parent.Parent.Config.Comets)
local EconomyLogic = require(script.Parent.EconomyLogic)
local PetLogic = require(script.Parent.PetLogic)
local TraceLogic = require(script.Parent.TraceLogic)
local ThawAssist = require(script.Parent.ThawAssist)
local SeamGeom = require(script.Parent.SeamGeom)
local SeamLayout = require(script.Parent.SeamLayout)
local SeamShapes = require(script.Parent.SeamShapes)

local IceLogic = {}

export type Roll = {
	sp: string,
	rarity: string,
	sz: number,
	va: string,
	stars: number?,
	cls: string?, -- block class (Config/IceClasses); fixed rolls take the species' minimum class
	-- Spark grade 1..9 (R26, Logic/SparkLogic). Not drawn here: Systems/Ice rolls it once when the
	-- block spawns (every block passes Ice.spawnBlock), so every prize has one and keeps it.
	sk: number?,
	-- ZON-05 (R29): a shell block. Drawn once by Systems/Ice for a zone slot (IceLogic.rollShell) and
	-- fixed for the prize; a re-frozen block of the prize is plain.
	sh: boolean?,
}

-- One draw: Crystal, then Golden, then Frost, else Normal (chances from Economy.VARIANTS). WTH-02
-- (R22): `chanceMult` multiplies every non-Normal chance (Aurora Night x2, WeatherLogic.effects
-- `variantChance`), still one draw, so the random stream is the same in every weather.
function IceLogic.rollVariant(rng: Random, chanceMult: number?): string
	local x = rng:NextNumber()
	local m = if chanceMult and chanceMult == chanceMult and chanceMult > 0 then chanceMult else 1
	local acc = 0
	for _, v in Economy.VARIANTS do
		acc += v.chance * m
		if x < acc then
			return v.id
		end
	end
	return "normal"
end

-- Rev 110 (SOC-02 comet prize): a comet's pet variant. One draw for the comet-only variants
-- (Economy.COMET_VARIANTS: Starfall, no weather multiplier), else the usual roll (rollVariant, with
-- the weather's `chanceMult`). `force` (QA `comet <zone> starfall`) takes the first comet variant.
function IceLogic.rollCometVariant(rng: Random, chanceMult: number?, force: boolean?): string
	local x = rng:NextNumber()
	local acc = 0
	for _, v in Economy.COMET_VARIANTS do
		acc += v.chance
		if force or x < acc then
			return v.id
		end
	end
	return IceLogic.rollVariant(rng, chanceMult)
end

-- `shape` (spec rev 161, Logic/SeamShapes): a closed shape seam's spec (its points are its path in the
-- layout metric until `IceLogic.fit` draws it for a trace face); nil on a line.
export type Seam = SeamShapes.Seam

IceLogic.FACE_HALF = 2
-- tiers >= Epic spawn more often deeper in the chain: Config/Biomes `rules.tierTilt` (ARC-01)

-- Spawn weights per tier for a biome: base weights restricted to tiers that have species there.
function IceLogic.tierWeights(biomeId: string): { [string]: number }
	local biome = Biomes.get(biomeId)
	local weights: { [string]: number } = {}
	for i, r in Rarities.list do
		if (biome.mix[i] or 0) > 0 then
			local w = r.spawnWeight
			if r.tier >= 4 then
				w *= biome.rules.tierTilt
			end
			weights[r.id] = w
		end
	end
	return weights
end

-- Chance of each species in a biome (sums to 1). Used by the album odds table and the tests.
function IceLogic.speciesOdds(biomeId: string): { [string]: number }
	local weights = IceLogic.tierWeights(biomeId)
	local total = 0
	for _, w in weights do
		total += w
	end
	local odds: { [string]: number } = {}
	local byR = Pets.byBiomeRarity[biomeId]
	for rarity, w in weights do
		local list = byR[rarity]
		for _, sp in list do
			odds[sp.id] = (w / total) / #list
		end
	end
	return odds
end

local function pickWeighted(weights: { [string]: number }, rng: Random): string
	local total = 0
	local keys = {}
	for k, w in weights do
		total += w
		table.insert(keys, k)
	end
	table.sort(keys) -- deterministic order for a seeded rng
	local x = rng:NextNumber() * total
	for _, k in keys do
		x -= weights[k]
		if x <= 0 then
			return k
		end
	end
	return keys[#keys]
end

-- Rarity weights of a block class in a zone (GAME_SPEC §3 rev 3): the class weights, with every
-- tier that has no species in the zone set to 0 (left out).
function IceLogic.classWeights(biomeId: string, classId: string): { [string]: number }
	local biome = Biomes.get(biomeId)
	local cls = IceClasses.get(classId)
	local byR = Pets.byBiomeRarity[biomeId] or {}
	local weights: { [string]: number } = {}
	for i, r in Rarities.list do
		local w = cls.weights[i] or 0
		local list = byR[r.id]
		if w > 0 and (biome.mix[i] or 0) > 0 and list and #list > 0 then
			weights[r.id] = w
		end
	end
	assert(next(weights) ~= nil, `class {classId} has no tier in {biomeId}`)
	return weights
end

-- Rev 110 (SOC-02 comet prize, Config/Comets): the tiers below Comets.FLOOR (Common, Uncommon), which
-- a comet never holds. Passed to fitTier as excluded tiers, beside the resting ones.
local COMET_FLOOR = Rarities.byId[CometsConfig.FLOOR].tier
IceLogic.COMET_BELOW = {} :: { [string]: boolean }
for _, r in Rarities.list do
	if r.tier < COMET_FLOOR then
		IceLogic.COMET_BELOW[r.id] = true
	end
end

-- Rarity weights of a comet of a class in a zone (rev 110): the class weights moved Comets.SHIFT tiers
-- up (the top tier keeps its own), every tier below Comets.FLOOR adding its weight to FLOOR, then, as
-- in classWeights, only the tiers the zone has species of. Large: Uncommon 50, Rare 35, Epic 10,
-- Legendary 1, Mythic 0.2 become Rare 50, Epic 35, Legendary 10, Mythic 1, Celestial 0.2.
function IceLogic.cometWeights(biomeId: string, classId: string): { [string]: number }
	local biome = Biomes.get(biomeId)
	local cls = IceClasses.get(classId)
	local byR = Pets.byBiomeRarity[biomeId] or {}
	local n = #Rarities.list
	local moved: { number } = table.create(n, 0)
	for i = 1, n do
		local w = cls.weights[i] or 0
		if w > 0 then
			local to = math.max(math.min(i + CometsConfig.SHIFT, n), COMET_FLOOR)
			moved[to] += w
		end
	end
	local weights: { [string]: number } = {}
	for i, r in Rarities.list do
		local list = byR[r.id]
		if moved[i] > 0 and (biome.mix[i] or 0) > 0 and list and #list > 0 then
			weights[r.id] = moved[i]
		end
	end
	assert(next(weights) ~= nil, `comet class {classId} has no tier in {biomeId}`)
	return weights
end

-- Minimum block class (spec rev 38, owner 2026-12-04: "the minimum block size must match the animal's
-- size; a small block can't hold a huge pet"). A species sits in a block of its size class's
-- `minBlock` class or bigger, never smaller: tiny and small animals from Small up, medium from Medium,
-- large from Large, huge from Titan. Bigger blocks hold any smaller animal (owner, "Так": a tiny
-- animal may come in a Titan or Core block).
for _, c in Pets.SIZE_CLASSES do
	assert(IceClasses.byId[c.minBlock], `size class {c.id}: unknown minBlock {c.minBlock}`)
end

function IceLogic.minClass(speciesId: string): string
	local sp = Pets.byId[speciesId]
	local c = if sp then Pets.sizeClassById[sp.sizeClass] else nil
	return if c then c.minBlock else IceClasses.list[1].id
end

-- Whether a block of class `classId` may hold the species.
function IceLogic.holds(classId: string, speciesId: string): boolean
	return IceClasses.get(classId).order >= IceClasses.get(IceLogic.minClass(speciesId)).order
end

-- `classId` (Small when missing or unknown), raised to the species' minimum class when it is smaller.
function IceLogic.fitClass(classId: string?, speciesId: string): string
	local cls = if classId and IceClasses.byId[classId] then classId else IceClasses.list[1].id
	local need = IceLogic.minClass(speciesId)
	return if IceClasses.get(need).order > IceClasses.get(cls).order then need else cls
end

-- The species of a zone tier a block class may hold (catalogue order; empty when none).
function IceLogic.allowed(biomeId: string, rarity: string, classId: string): { Pets.Species }
	local byR = Pets.byBiomeRarity[biomeId]
	local tier: { Pets.Species } = (if byR then byR[rarity] else nil) or {}
	local out: { Pets.Species } = {}
	for _, sp in tier do
		if IceLogic.holds(classId, sp.id) then
			table.insert(out, sp)
		end
	end
	return out
end

-- The tier a block of a class gives when its rolled tier is `rarity` (rev 38 fallback): that tier when
-- it has a species the class may hold, else the nearest tier of the zone (in the zone's mix) that
-- has one; on a tie the more common tier. nil when no tier of the zone fits (never for the release
-- catalogue: every zone has tiny or small Commons; tests/Pets01.spec.luau).
-- RAR-01 (R35): `resting` tiers (RareLogic) are never picked, not even as the fallback.
function IceLogic.fitTier(biomeId: string, classId: string, rarity: string, resting: { [string]: boolean }?): string?
	if not (resting and resting[rarity]) and #IceLogic.allowed(biomeId, rarity, classId) > 0 then
		return rarity
	end
	local biome = Biomes.get(biomeId)
	local from = Rarities.byId[rarity]
	local at = if from then from.tier else 1
	local best: string?, bestDist = nil, math.huge
	for i, r in Rarities.list do
		local dist = math.abs(i - at)
		if
			dist < bestDist
			and not (resting and resting[r.id])
			and (biome.mix[i] or 0) > 0
			and #IceLogic.allowed(biomeId, r.id, classId) > 0
		then
			best, bestDist = r.id, dist
		end
	end
	return best
end

-- Chance of each species in a new block of a class in a zone (sums to 1): the class's rarity pool
-- (classWeights), each tier moved to its fitTier, species equally likely among those the class may
-- hold. The album odds (AlbumLogic) and the rarities on view (IceSpawnLogic.onView) read this; the
-- roll (rollClass) draws the same way.
function IceLogic.classOdds(biomeId: string, classId: string): { [string]: number }
	local weights = IceLogic.classWeights(biomeId, classId)
	local total = 0
	for _, w in weights do
		total += w
	end
	local out: { [string]: number } = {}
	for rarity, w in weights do
		local tier = IceLogic.fitTier(biomeId, classId, rarity)
		assert(tier, `class {classId} holds no species of {biomeId}`)
		local list = IceLogic.allowed(biomeId, tier, classId)
		for _, sp in list do
			out[sp.id] = (out[sp.id] or 0) + (w / total) / #list
		end
	end
	return out
end

-- Rev 110: the tiers a comet's tier fallback must skip: the resting ones and those below the floor
-- (a new table; RareRest passes it to the species-condition replacement too).
function IceLogic.cometExcluded(resting: { [string]: boolean }?): { [string]: boolean }
	local out = table.clone(IceLogic.COMET_BELOW)
	if resting then
		for id, on in resting do
			if on then
				out[id] = true
			end
		end
	end
	return out
end

-- The tier a comet of a class gives when its rolled tier is `rarity` (rev 110): fitTier skipping the
-- resting tiers and the tiers below Comets.FLOOR; if no such tier holds a species the class may hold
-- (never in the release catalogue, tests/Soc02.spec), the plain fitTier with the rests.
function IceLogic.cometTier(biomeId: string, classId: string, rarity: string, resting: { [string]: boolean }?): string?
	return IceLogic.fitTier(biomeId, classId, rarity, IceLogic.cometExcluded(resting))
		or IceLogic.fitTier(biomeId, classId, rarity, resting)
end

-- Chance of each species in a comet of a class in a zone (rev 110; sums to 1), with no tier resting:
-- cometWeights, each tier moved to its cometTier, species equally likely among those the class may hold.
-- The Bestiary's comet line (AlbumLogic) reads this; the comet roll (rollClass, opts.comet) draws the
-- same way.
function IceLogic.cometOdds(biomeId: string, classId: string): { [string]: number }
	local weights = IceLogic.cometWeights(biomeId, classId)
	local total = 0
	for _, w in weights do
		total += w
	end
	local out: { [string]: number } = {}
	for rarity, w in weights do
		local tier = IceLogic.cometTier(biomeId, classId, rarity)
		assert(tier, `comet class {classId} holds no species of {biomeId}`)
		local list = IceLogic.allowed(biomeId, tier, classId)
		for _, sp in list do
			out[sp.id] = (out[sp.id] or 0) + (w / total) / #list
		end
	end
	return out
end

-- Pet size of a block class: uniform in the class range, 2 decimals (R1, §3 Variants).
function IceLogic.rollSize(classId: string, rng: Random): number
	local range = IceClasses.get(classId).size
	local x = range[1] + rng:NextNumber() * (range[2] - range[1])
	return math.clamp(math.round(x * 100) / 100, range[1], range[2])
end

-- Options of a shared block's roll (Systems/Ice): the rare tiers resting in the zone (R35, RAR-01) and
-- the weather's variant chance multiplier (R22, WTH-02).
export type RollOptions = {
	resting: { [string]: boolean }?,
	variantChance: number?,
	-- rev 110 (SOC-02): a comet's roll: cometWeights, cometTier (never below Comets.FLOOR) and
	-- rollCometVariant; `starfall` (QA only) forces the comet-only variant
	comet: boolean?,
	starfall: boolean?,
}

-- The pet inside a new block of a class (R1): rarity from the class weights restricted to the zone,
-- moved to the nearest tier with a species the class may hold when it has none (fitTier, rev 38),
-- species uniform among those the class may hold, size from the class range (visual only, rev 51),
-- variant as usual. `_now` is unused since rev 51 (it only dated the removed season stamp); callers
-- still pass os.time().
-- RAR-01 (R35): `opts.resting` tiers weigh 0 and the class's other tiers keep their ratios. The tier
-- is drawn from the full weights first; only when it falls on a resting tier is it drawn again from
-- the open ones (the same odds as zeroing the resting weights, and the very same draws while nothing
-- rests). That tier is the second result, for analytics `RareRested`. WTH-02: `opts.variantChance`.
-- Rev 110: `opts.comet` rolls a comet's pet (the same draws in the same order, with the comet's
-- weights, tier fallback and variant).
function IceLogic.rollClass(
	biomeId: string,
	classId: string,
	rng: Random,
	_now: number?,
	opts: RollOptions?
): (Roll, string?)
	local resting = opts and opts.resting
	local comet = opts ~= nil and opts.comet == true
	local weights: { [string]: number } = if comet
		then IceLogic.cometWeights(biomeId, classId)
		else IceLogic.classWeights(biomeId, classId)
	local rolled = pickWeighted(weights, rng)
	local rested: string? = nil
	if resting and resting[rolled] then
		rested = rolled
		local open: { [string]: number } = {}
		for id, w in weights do
			if not resting[id] then
				open[id] = w
			end
		end
		assert(next(open) ~= nil, `class {classId} in {biomeId} has no open tier`)
		rolled = pickWeighted(open, rng)
	end
	local rarity = if comet
		then IceLogic.cometTier(biomeId, classId, rolled, resting)
		else IceLogic.fitTier(biomeId, classId, rolled, resting)
	assert(rarity, `class {classId} holds no species of {biomeId}`)
	local list = IceLogic.allowed(biomeId, rarity, classId)
	local sp = list[rng:NextInteger(1, #list)]
	local size = IceLogic.rollSize(classId, rng)
	local chanceMult = opts and opts.variantChance
	return {
		sp = sp.id,
		rarity = rarity,
		sz = size,
		va = if comet
			then IceLogic.rollCometVariant(rng, chanceMult, opts ~= nil and opts.starfall == true)
			else IceLogic.rollVariant(rng, chanceMult),
		cls = classId,
	},
		rested
end

-- Heat a block needs (R18, spec rev 90): the zone's base heat x the class's need factor (Small 1,
-- Medium 1.5, Large 5, Titan 15, Core 50). The block's `Heat` attribute and the badge's number.
function IceLogic.requiredHeat(biomeId: string, classId: string): number
	return Biomes.get(biomeId).rules.heat * IceClasses.get(classId).need
end

-- The full-speed heat of a block of class `classId` that needs `need` (R14, rev 90): it thaws in its
-- class seconds at this Heat, faster above, slower below (EconomyLogic.fullHeat).
function IceLogic.fullHeat(classId: string, need: number): number
	return EconomyLogic.fullHeat(classId, need)
end

-- A waived need (Core Ice, R12/rev 93) for a player with `heat`: never above the player's reach, and
-- low enough that its full-speed heat is at most `heat`, so the block thaws in its class time however
-- weak the player is. Rev 151: was `emberHeat` (the removed Ember blocks used it too).
function IceLogic.reachHeat(classId: string, need: number, heat: number): number
	local cls = IceClasses.get(classId)
	return math.min(need, heat * cls.need / cls.heat)
end

-- Heat of a heater tier (1..12, EconomyData `heaters`). The saved `heater` level is read as the
-- tier until UPG-01 reconciles the two (docs/ARCHITECTURE.md, limits).
function IceLogic.heaterHeat(tier: number): number
	local list = EconomyData.heaters
	return list[math.clamp(math.floor(tier), 1, #list)].heat
end

-- The first heater tier whose heat reaches `heat` (for "needs heater N"), or nil above the last.
function IceLogic.heaterFor(heat: number): number?
	for i, h in EconomyData.heaters do
		if h.heat >= heat then
			return i
		end
	end
	return nil
end

-- A fixed roll (Core Ice picks, QA blocks) with the usual variant chances off: the species'
-- minimum block class (rev 38) at size 1, or at the class's smallest size when that is above 1, so
-- the block looks its class (a huge animal comes in a Titan block of size 1.6).
function IceLogic.fixed(speciesId: string, _now: number?): Roll
	local sp = Pets.byId[speciesId]
	assert(sp, `unknown species {speciesId}`)
	local cls = IceLogic.minClass(sp.id)
	return {
		sp = sp.id,
		rarity = sp.rarity,
		sz = math.max(1, IceClasses.get(cls).size[1]),
		va = "normal",
		cls = cls,
	}
end

-- Block size in studs (X width, Y height, Z depth) by biome shape and pet size.
local SHAPES: { [string]: Vector3 } = {
	slab = Vector3.new(1.3, 0.85, 0.7),
	chunk = Vector3.new(1.05, 1.05, 0.95),
	plate = Vector3.new(1.35, 1.0, 0.5),
	boulder = Vector3.new(0.85, 1.35, 0.85),
	veined = Vector3.new(1.1, 1.0, 0.9),
	matte = Vector3.new(1.15, 1.0, 0.85),
	ringed = Vector3.new(1.25, 0.95, 0.65),
	core = Vector3.new(1.05, 1.15, 1.05),
}

-- The block grows with the pet size it holds (class ranges 0.8..2.6, §3 rev 3): a Small block is
-- about 4 studs across, a Core block about 11.
IceLogic.EDGE = 4.6

-- Thaw reach (owner 2026-12-04: "you should have to walk up to the ice block to thaw it"). Measured
-- from the block's surface (its oriented box), not its centre, so a big block is not reachable from
-- farther away. A thaw starts within REACH and keeps going within REACH_KEEP (the player may step
-- back a little); the server adds REACH_SLACK for latency (Systems/Ice).
IceLogic.REACH = 8
IceLogic.REACH_KEEP = 16
IceLogic.REACH_SLACK = 2
-- 2026-12-06 owner ("I click a block, it only lets me thaw 2 s later and the camera moves again"): the
-- server sees a walking player up to ~0.2 s behind the client, so at Speed walk 28 studs/s a click made
-- right on arrival was refused "too far" (slack 2) and focus dropped. The slack grows with the walk
-- speed: REACH_SLACK + walk speed x LAG_ALLOW, the walk speed capped at WALK_CAP.
IceLogic.LAG_ALLOW = 0.25
IceLogic.WALK_CAP = 60

-- The walk speed's part of the slack alone (spec rev 160b): how far (studs) the server may see a walking
-- character behind its client, walk speed x LAG_ALLOW (capped at WALK_CAP), without REACH_SLACK.
function IceLogic.lagFor(walkSpeed: number?): number
	local w = if type(walkSpeed) == "number" and walkSpeed == walkSpeed
		then math.clamp(walkSpeed, 0, IceLogic.WALK_CAP)
		else 0
	return w * IceLogic.LAG_ALLOW
end

function IceLogic.slackFor(walkSpeed: number?): number
	return IceLogic.REACH_SLACK + IceLogic.lagFor(walkSpeed)
end

-- Distance (studs) from `point` to the box of size `size` at `cf`; 0 inside it.
function IceLogic.surfaceDistance(cf: CFrame, size: Vector3, point: Vector3): number
	local l = cf:PointToObjectSpace(point)
	local dx = math.max(math.abs(l.X) - size.X / 2, 0)
	local dy = math.max(math.abs(l.Y) - size.Y / 2, 0)
	local dz = math.max(math.abs(l.Z) - size.Z / 2, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Whether `point` may start (`started` false) or keep (`started` true) a thaw on the block.
function IceLogic.inReach(cf: CFrame, size: Vector3, point: Vector3, started: boolean, slack: number?): boolean
	local limit = (if started then IceLogic.REACH_KEEP else IceLogic.REACH) + (slack or 0)
	return IceLogic.surfaceDistance(cf, size, point) <= limit
end

-- The block of a zone's shape for a pet size, before it grows to hold its pet (blockSize).
function IceLogic.shapeSize(biomeId: string, sz: number): Vector3
	local biome = Biomes.get(biomeId)
	return (SHAPES[biome.ice.shape] or Vector3.one) * IceLogic.EDGE * math.clamp(sz, 0.5, 3)
end

-- The frozen model (PetLogic.iceBox) faces sideways. Its length runs along X, height along Y
-- and width along Z. Its feet sit PET_LIFT of the block's height above the floor. A block holds it when the pet fills at most HOLD of each axis (centred on
-- X and Z, the same clearance above the head as under the feet on Y).
IceLogic.HOLD = Vector3.new(0.88, 0.84, 0.88)
IceLogic.PET_LIFT = 0.08

-- Kilncoil and moths freeze mid-flight (Studio QA 2026-12-09: the Night Moth lay at the floor of
-- the Pine Gorge's tall boulder block, 3.9 x 6.2 x 3.9 at size 1, with 5 studs of empty ice over it):
-- their pet hangs at the block's centre height instead of standing PET_LIFT above its floor. Drawing
-- only (the block, its size and the thaw are unchanged).
IceLogic.MIDAIR = { night_moth = true, starlight_moth = true, kilncoil = true } :: { [string]: boolean }

-- The share of a block's height (`block`: its size) under the feet of the pet `speciesId` of size `sz`
-- inside it (IceLodLogic.face's `lift`): PET_LIFT, or for a MIDAIR species the share that centres its
-- frozen box (PetLogic.iceBox) in the block's height, never under PET_LIFT.
function IceLogic.petLift(speciesId: string?, sz: any, block: Vector3): number
	if not speciesId or not IceLogic.MIDAIR[speciesId] or block.Y <= 0 then
		return IceLogic.PET_LIFT
	end
	local pet = PetLogic.iceBox(speciesId, sz)
	if not pet then
		return IceLogic.PET_LIFT
	end
	return math.max(IceLogic.PET_LIFT, (1 - pet.Y / block.Y) / 2)
end

-- Whether a block of `size` holds a pet whose frozen box is `pet` (length, height, width).
function IceLogic.fits(size: Vector3, pet: Vector3): boolean
	local eps = 1e-6
	return pet.X <= size.X * IceLogic.HOLD.X + eps
		and pet.Y <= size.Y * IceLogic.HOLD.Y + eps
		and pet.Z <= size.Z * IceLogic.HOLD.Z + eps
end

-- Block size in studs: the zone's shape at the pet size (shapeSize), and, given the pet's frozen box
-- (`pet`: length, height, width; PetLogic.iceBox), each axis grown just enough to hold it (rev 48: a
-- big animal at its world size passed its block's edge in 90 of the 120 species' home shapes; the block
-- grows instead of the pet shrinking). Without `pet` the shape size alone.
function IceLogic.blockSize(biomeId: string, sz: number, pet: Vector3?): Vector3
	local size = IceLogic.shapeSize(biomeId, sz)
	if not pet then
		return size
	end
	local h = IceLogic.HOLD
	return Vector3.new(math.max(size.X, pet.X / h.X), math.max(size.Y, pet.Y / h.Y), math.max(size.Z, pet.Z / h.Z))
end

-- The block of a roll in a zone: the zone's shape at the roll's size, grown to hold the pet at its
-- frozen size (every server path: zone slots, QA, re-frozen runners and their freeze shell).
function IceLogic.blockFor(biomeId: string, roll: { sp: string, sz: number }): Vector3
	return IceLogic.blockSize(biomeId, roll.sz, PetLogic.iceBox(roll.sp, roll.sz))
end

-- The seam layout (R3; rev 69): its count comes from the block class (§3: Small 1-2 .. Core 5-6), the
-- rarity and the zone, doubled; the total length from the rarity (§3), doubled; rare ice and long
-- layouts come in layers (Config/Trace).
IceLogic.SEAM_MARGIN = 0.3 -- seams stay this far inside the face edge (face units)
-- The shortest seam (face units, rev 69: Config/Trace MIN_SEAM; MIN_SEAM_PX or more on a phone).
IceLogic.MIN_SEAM = Trace.MIN_SEAM
IceLogic.SEAM_STYLES = { "zigzag", "arc", "jagged", "bolt", "ring" }
-- Spec rev 161: the closed shapes a layer may hold instead of lines (Logic/SeamShapes; their style is
-- their kind, `styleOf`).
IceLogic.SHAPE_KINDS = SeamShapes.KINDS
-- ZON-02 (R27): a ring is an open loop of RING_SWEEP degrees whose ends are at least RING_GAP units
-- apart; a seam too short for that, or whose loop breaks a layout rule, is drawn as an arc. A 240
-- degree loop with its ends 1.3 apart is 3.14 units long: rev 115's longer lines (up to 4.5 units) can
-- loop, rarely (docs/notes/ZON-02.md, docs/notes/OWNER-LOOK-FIXES.md).
IceLogic.RING_SWEEP = SeamLayout.RING_SWEEP
IceLogic.RING_GAP = SeamLayout.RING_GAP
IceLogic.RING_STEP = SeamLayout.RING_STEP

-- The zone's trace rules (rev 69 zone toughness); an unknown biome uses every style and no extras.
local DEFAULT_TRACE = { styles = IceLogic.SEAM_STYLES, seams = 0, bend = 1, contact = 1 }
function IceLogic.traceRules(biomeId: string?): Biomes.TraceRules
	local b = if biomeId then Biomes.byId[biomeId] else nil
	return if b then b.rules.trace else DEFAULT_TRACE
end

-- The generator works in plain numbers with + - * / and sqrt only (no trig, no engine vector maths),
-- so the server and every client build bit-identical seams from the same seed on any CPU
-- (Logic/SeamLayout).

-- The style each generated seam was drawn in (ZON-02 tests; weak keys, nothing else reads it).
local drawnStyle: { [Seam]: string } = setmetatable({}, { __mode = "k" }) :: any

-- The style seam `seam` of a layout was drawn in, or nil for a seam this module did not generate.
function IceLogic.styleOf(seam: Seam): string?
	return drawnStyle[seam]
end

-- Tests (ZON-02): the ring a seam of `length` from (x0, y0) heading (hx, hy) gets from a seeded
-- stream, as points, or nil when it is drawn as an arc instead.
function IceLogic.ring(rng: Random, x0: number, y0: number, hx: number, hy: number, length: number): { Vector2 }?
	local xs, ys = SeamLayout.ring(rng, x0, y0, hx, hy, length, IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN)
	if not xs or not ys then
		return nil
	end
	local out = table.create(#xs)
	for k = 1, #xs do
		out[k] = Vector2.new(xs[k], ys[k])
	end
	return out
end

-- The layout rules of a zone's faces (spec rev 115, Logic/SeamLayout; owner 2026-12-05: "if the crack
-- lines turn, they must never cross or run onto other lines"): seams keep Trace.SEAM_GAP from each
-- other, a seam's far parts keep it from each other (nearer parts at least SEAM_NEAR of it, full from
-- SEAM_SELF_ARC of arc between), no bend turns more than SEAM_TURN_COS allows, all SEAM_MARGIN inside
-- the face. Measured in the zone's layout metric (Trace.SEAM_METRIC: x scaled by kx, y by ky, at most
-- every trace-face scale of the zone's blocks, tests/SeamLayout.spec), so the gaps hold in
-- screen-consistent units on every face of the zone. Literal numbers, not measured from the blocks:
-- a block's size comes from its pet model's box, and the layout must be bit-identical on every machine.
local rulesCache: { [string]: SeamGeom.Rules } = {}
function IceLogic.seamRules(biomeId: string?): SeamGeom.Rules
	local key = biomeId or ""
	local hit = rulesCache[key]
	if hit then
		return hit
	end
	local k = (biomeId and Trace.SEAM_METRIC[biomeId]) or Trace.SEAM_METRIC.default
	local rules: SeamGeom.Rules = {
		kx = k[1],
		ky = k[2],
		gap = Trace.SEAM_GAP,
		selfArc = Trace.SEAM_SELF_ARC,
		nearShare = Trace.SEAM_NEAR,
		turnCos = Trace.SEAM_TURN_COS,
		shapeTurnCos = Trace.SHAPE_TURN_COS, -- spec rev 161: a star's tip
		half = IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN,
	}
	rulesCache[key] = rules
	return rules
end

local function makeSeam(points: { Vector2 }, shape: SeamShapes.Spec?): Seam
	-- lengths in plain numbers from the stored coordinates (bit-identical everywhere, see above)
	local cum = { 0 }
	local total = 0
	for i = 2, #points do
		local dx, dy = points[i].X - points[i - 1].X, points[i].Y - points[i - 1].Y
		total += math.sqrt(dx * dx + dy * dy)
		cum[i] = total
	end
	return { points = points, length = total, cum = cum, shape = shape }
end

-- Larger initial event groups can request 11 to 20 seams on one square
-- face. Free growth runs out of room. Partition the 3.4 usable units into
-- bands with a full gap between their envelopes. Two long edges can take
-- two extra cracks each. Rotate, reflect and stagger the cuts per layer.
-- Ordinary event counts keep their layout unless free growth leaves a
-- short seam. A fallback uses its own stream, preserving later layers.
local function crowdedEvent(rng: Random, lengths: { number }): { Seam }
	local out: { Seam } = {}
	local half = IceLogic.FACE_HALF - IceLogic.SEAM_MARGIN - 0.001
	local gap = Trace.SEAM_GAP + 0.002
	local rows = math.min(8, math.ceil(#lengths / 2))
	local band = (2 * half - (rows - 1) * gap) / rows
	local extras = math.max(0, #lengths - rows * 2)
	local transpose = rng:NextInteger(0, 1) == 1
	local flip = if rng:NextInteger(0, 1) == 1 then 1 else -1
	local function add(x: number, y: number, dx: number, dy: number, width: number)
		local function point(t: number, jitter: number): Vector2
			local u, v = flip * (x + t * dx + jitter * math.sign(dy)), y + t * dy + jitter * math.sign(dx)
			return if transpose then Vector2.new(v, u) else Vector2.new(u, v)
		end
		local j = rng:NextNumber(-width, width)
		local points = {
			point(0, j),
			point(rng:NextNumber(0.32, 0.64), -j),
			point(1, rng:NextNumber(-width, width)),
		}
		local seam = makeSeam(points)
		drawnStyle[seam] = "arc"
		table.insert(out, seam)
	end
	for row = 1, rows do
		local y = -half + (row - 1) * (band + gap) + band / 2
		for _, side in { -1, 1 } do
			if #out == #lengths then
				break
			end
			-- Keep the entire edge cut's envelope clear even at the bend.
			local limit = half - gap / 2 - (if extras > 0 then gap + 0.012 else 0)
			local length = math.clamp(lengths[#out + 1], Trace.MIN_SEAM + 0.001, limit)
			local start = gap / 2 + (limit - length) * rng:NextNumber()
			add(side * start, y, side * length, 0, math.min(band * 0.48, 0.072))
		end
	end
	for i = 1, extras do
		local side = if i % 2 == 0 then 1 else -1
		local up = if i > 2 then 1 else -1
		local length = lengths[#out + 1]
		local start = gap / 2 + (half - gap / 2 - length) * rng:NextNumber()
		add(side * (half - 0.006), up * start, 0, up * length, 0.006)
	end
	return out
end

-- Places one layer's seams (lengths in order) on the face with the zone's styles and bend under its
-- layout rules (Logic/SeamLayout: grown step by step, none crossing or running onto another or itself).
local function placeLayer(
	rng: Random,
	lengths: { number },
	styles: { string },
	bend: number,
	biomeId: string?
): { Seam }
	local seams: { Seam } = {}
	local placedLines = SeamLayout.place(rng, lengths, styles, bend, IceLogic.seamRules(biomeId))
	for i, placed in placedLines do
		local seam = makeSeam(placed.points)
		drawnStyle[seam] = placed.style
		seams[i] = seam
	end
	return seams
end

-- How many of `count` seams each of `layers` layers gets: layer k takes 1 + LAYER_GROWTH x (k - 1)
-- shares (owner: a new face with more lines), at least one each; the rounding remainder goes to the
-- last layers.
local function splitCounts(count: number, layers: number): { number }
	local weights, sum = {}, 0
	for k = 1, layers do
		weights[k] = 1 + Trace.LAYER_GROWTH * (k - 1)
		sum += weights[k]
	end
	local out, used = {}, 0
	for k = 1, layers do
		out[k] = math.max(1, math.floor(count * weights[k] / sum + 1e-9))
		used += out[k]
	end
	local k = layers
	while used < count do
		out[k] += 1
		used += 1
		k = if k > 1 then k - 1 else layers
	end
	return out
end

-- The seam counts per layer and every seam's length (face units) of a block (rev 69, rev 115), before
-- any geometry. The draws come first from the seed's stream, in a fixed order.
-- - Length: the rarity's seam length (§3) x LINES (rev 69, owner: "twice as many lines IN ALL CASES":
--   twice the line), split unevenly; a seam shorter than MIN_SEAM gets MIN_SEAM (the total grows).
-- - Count (rev 115, owner: "prefer longer cracks over shorter ones in greater number"): the class range
--   (rarer prizes lean to its upper end) + RARITY_SEAMS + the zone's extra seams, no longer doubled,
--   and at least the total / SEAM_MAX (so no seam is planned much longer than SEAM_MAX): the same line
--   in about half as many, twice as long seams.
-- - Layers: the rarity's (RARITY_LAYERS), more while a layer holds more than FACE_LENGTH of line or
--   FACE_SEAMS seams, at most MAX_LAYERS.
function IceLogic.shape(rng: Random, rarity: string, classId: string, biomeId: string?): ({ number }, { number })
	local r = Rarities.get(rarity)
	local cls = IceClasses.get(classId)
	local zt = IceLogic.traceRules(biomeId)
	local lo, hi = cls.seams[1], math.max(cls.seams[1], cls.seams[2])
	local count = lo
	for _ = 1, hi - lo do
		if rng:NextNumber() < 0.25 + 0.08 * (r.tier - 1) then
			count += 1
		end
	end
	count += (Trace.RARITY_SEAMS[r.tier] or 0) + zt.seams
	local total = r.seam * Trace.LINES
	count = math.max(count, math.ceil(total / Trace.SEAM_MAX - 1e-9))
	local weights, sum = {}, 0
	for i = 1, count do
		weights[i] = 0.75 + rng:NextNumber() * 0.5
		sum += weights[i]
	end
	local lengths = {}
	local all = 0
	for i = 1, count do
		lengths[i] = math.max(IceLogic.MIN_SEAM, total * weights[i] / sum)
		all += lengths[i]
	end
	local layers = math.min(count, math.max(1, Trace.RARITY_LAYERS[r.tier] or 1))
	local counts = splitCounts(count, layers)
	while layers < math.min(count, Trace.MAX_LAYERS) do
		local fits, at = true, 0
		for _, c in counts do
			local len = 0
			for i = at + 1, at + c do
				len += lengths[i]
			end
			at += c
			if c > Trace.FACE_SEAMS or len > Trace.FACE_LENGTH + 1e-9 then
				fits = false
			end
		end
		if fits then
			break
		end
		layers += 1
		counts = splitCounts(count, layers)
	end
	-- Vary the opening without adding work or exceeding a face budget. Rotate the complete
	-- last layer to the front, keeping lengths and counts paired even on narrow ice.
	if counts[1] == 1 and counts[layers] > 1 and rng:NextNumber() < 0.55 then
		local last = counts[layers]
		for j = layers, 2, -1 do
			counts[j] = counts[j - 1]
		end
		counts[1] = last
		local rotated = table.create(count)
		for j, length in lengths do
			rotated[(j - 1 + last) % count + 1] = length
		end
		lengths = rotated
	end
	return counts, lengths
end

-- COR-02 (R12 rev 147): a line count override, one count per layer (Core Ice: n + 3 lines in each of 3
-- layers, Logic/EventIceLogic). Each seam is MIN_SEAM long x 1..1 + OVERRIDE_SPREAD (one draw each from
-- the seed's stream). Square lobby faces use partitioned lanes for dense overrides and
-- as a fallback for short lines (tools/sim/core_ice_probe.luau). A count outside
-- 1..OVERRIDE_MAX, or more than MAX_LAYERS layers, is no override (IceLogic.countsFrom).
IceLogic.OVERRIDE_MAX = 20
IceLogic.OVERRIDE_SPREAD = 0.1

-- The per-layer counts of an override from a block attribute ("7,7,7", IceLogic.countsAttribute), or
-- nil when it is absent or not a valid override (the block's own counts then hold).
function IceLogic.countsFrom(v: any): { number }?
	if type(v) ~= "string" or #v == 0 or #v > 64 then
		return nil
	end
	local out: { number } = {}
	for part in string.gmatch(v, "[^,]+") do
		local n = tonumber(part)
		if not n or n ~= math.floor(n) or n < 1 or n > IceLogic.OVERRIDE_MAX then
			return nil
		end
		table.insert(out, n)
		if #out > Trace.MAX_LAYERS then
			return nil
		end
	end
	return if #out > 0 then out else nil
end

-- The block attribute of an override (`LineCounts`): the counts joined by commas.
function IceLogic.countsAttribute(counts: { number }): string
	local parts = table.create(#counts)
	for i, n in counts do
		parts[i] = tostring(math.floor(n))
	end
	return table.concat(parts, ",")
end

-- The seam lengths of an override (face units), in layer order.
local function overrideLengths(rng: Random, counts: { number }): { number }
	local lengths = {}
	for _, c in counts do
		for _ = 1, c do
			table.insert(lengths, Trace.MIN_SEAM * (1 + rng:NextNumber() * IceLogic.OVERRIDE_SPREAD))
		end
	end
	return lengths
end

-- Spec rev 161 (crack shapes): the seed of a block's shape stream (each layer's crack set and its
-- shapes), apart from the line stream (Random.new(seed)), so a block whose layers are all lines keeps
-- the layout it had before rev 161. Exact in doubles for every seed the game uses (up to 2^31).
function IceLogic.shapeSeed(seed: number): number
	return (math.floor(seed) * 31 + 161) % 2147483629
end

-- The crack set each layer of a layout was generated with ("lines", "big", "cluster"; weak keys: tests
-- and tools read it, nothing in the game does).
local layerRegime: { [{ Seam }]: string } = setmetatable({}, { __mode = "k" }) :: any
function IceLogic.regimeOf(layer: { Seam }): string
	return layerRegime[layer] or "lines"
end

-- Spec rev 161: one shape layer (Logic/SeamShapes) from the shape stream, or nil when too few shapes fit
-- (the layer is lines then). A plain layer is its shapes alone (the planned lines give way to them); a
-- count override layer (Core Ice, the Great Ice) keeps its count: the shapes take the place of that many
-- of its lines and the rest are placed around them (SeamLayout `fixed`), or nil when they do not fit.
local function shapeLayer(
	srng: Random,
	regime: string,
	lengths: { number },
	styles: { string },
	bend: number,
	biomeId: string?,
	override: boolean,
	least: number,
	forcedKind: string?
): { Seam }?
	local rules = IceLogic.seamRules(biomeId)
	local line = 0
	for _, len in lengths do
		line += len
	end
	local specs =
		SeamShapes.place(srng, regime, line, rules, if override then #lengths else nil, least, biomeId, forcedKind)
	if not specs then
		return nil
	end
	local seams: { Seam } = {}
	for _, spec in specs do
		local seam = makeSeam(SeamShapes.points(spec), spec)
		drawnStyle[seam] = spec.kind
		table.insert(seams, seam)
	end
	if override and #specs < #lengths then
		local rest = table.create(#lengths - #specs)
		for i = #specs + 1, #lengths do
			table.insert(rest, lengths[i])
		end
		local boxes = table.create(#specs)
		for i, spec in specs do
			boxes[i] = SeamShapes.box(spec)
		end
		local placed, worst = SeamLayout.place(srng, rest, styles, bend, rules, boxes)
		if worst < 1 then
			return nil -- the lines do not fit beside the shapes: the layer stays lines
		end
		for _, p in placed do
			local seam = makeSeam(p.points)
			drawnStyle[seam] = p.style
			table.insert(seams, seam)
		end
	end
	layerRegime[seams] = regime
	return seams
end

-- One independent draw per ordinary block. Nothing about the reward, participant count
-- or number of layers affects this cosmetic surprise. The client reproduces it from Seed.
IceLogic.PARASOL_ODDS = 10000
function IceLogic.parasol(seed: number): boolean
	return Random.new((math.floor(seed) * 53 + 196) % 2147483629):NextInteger(1, IceLogic.PARASOL_ODDS) == 1
end

-- The crack layout of a block (R3, rev 69, rev 115): its layers, each a list of seams on the trace
-- face, from the block's seed, rarity, class and zone, so the server and every client build the same
-- layout without sending geometry (IceLogic.shape for the counts and lengths; each layer is placed on
-- its own face with the zone's styles and bend under the zone's layout rules, `seamRules`).
-- `counts` (COR-02): a valid line count override replaces the shape's counts and lengths.
-- Spec rev 161: each layer rolls its crack set from the shape stream (`shapeSeed`, SeamShapes.regime:
-- the zone's SHAPE_MIX x the rarity's SHAPE_RARITY): lines as before, big shapes or a cluster of small
-- ones (`shapeLayer`); a shape layer that does not fit is lines.
function IceLogic.layout(
	rarity: string,
	seed: number,
	classId: string,
	biomeId: string?,
	counts: { number }?
): { { Seam } }
	local rng = Random.new(seed)
	local override = if counts then IceLogic.countsFrom(IceLogic.countsAttribute(counts)) else nil
	local perLayer: { number }, lengths: { number }
	if override then
		perLayer, lengths = override, overrideLengths(rng, override)
	else
		perLayer, lengths = IceLogic.shape(rng, rarity, classId, biomeId)
	end
	local zt = IceLogic.traceRules(biomeId)
	local srng = Random.new(IceLogic.shapeSeed(seed))
	local r = Rarities.byId[rarity]
	local tier = if r then r.tier else 1
	-- a block that may be a shell (ZON-05: its staged layout splits its seams in two) keeps two seams
	local cls = classId and IceClasses.byId[classId]
	local two = cls ~= nil and cls.order >= IceLogic.SHELL_FROM and IceLogic.hasMechanic(biomeId, "shell")
	local ordinary = not override and not SeamShapes.force.regime and not SeamShapes.force.kind
	local surprise = ordinary and IceLogic.parasol(seed)
	-- Late zones already roll clusters more often. Leave their line mix intact.
	local extraCluster = if biomeId == "birch" or biomeId == "amber" or biomeId == "coral" then 0.48 else 0.12
	local out: { { Seam } } = {}
	local at = 0
	for k, c in perLayer do
		local part = table.create(c)
		for i = 1, c do
			part[i] = lengths[at + i]
		end
		at += c
		local least = if two and #perLayer == 1 then math.min(2, c) else 1
		if override and biomeId == "lobby" and c > 10 then
			out[k] = crowdedEvent(rng, part)
			continue
		end
		local regime = SeamShapes.regime(srng, biomeId, tier)
		local rare = surprise and k == 1
		if rare then
			regime = "big"
			least = 1
		elseif ordinary and k == 1 and c == 1 and regime ~= "cluster" and srng:NextNumber() < extraCluster then
			-- A small, single-line budget can instead hold a set of compact outlines.
			regime = "cluster"
		end
		local layer = if regime ~= "lines"
			then shapeLayer(
				srng,
				regime,
				part,
				zt.styles,
				zt.bend,
				biomeId,
				override ~= nil,
				least,
				if rare then "parasol" else nil
			)
			else nil
		if not layer and regime == "cluster" then
			-- small shapes that do not fit a narrow face give way to a big one, then to lines
			layer = shapeLayer(srng, "big", part, zt.styles, zt.bend, biomeId, override ~= nil, least)
		end
		out[k] = layer or placeLayer(rng, part, zt.styles, zt.bend, biomeId)
		if not layer and override and biomeId == "lobby" then
			for i, seam in out[k] do
				if seam.length < SeamLayout.need(part[i]) then
					out[k] = crowdedEvent(Random.new(IceLogic.shapeSeed(seed) + k), part)
					break
				end
			end
		end
		if rare and layer and two and #perLayer == 1 then
			-- Keep an inner seam for Coral's shell, on its own face away from the canopy.
			out[k + 1] = placeLayer(rng, { part[c] }, zt.styles, zt.bend, biomeId)
		end
	end
	return out
end

-- Spec rev 161: a layout drawn for a trace face of scale `scale` (TraceLogic.faceScale): every closed
-- shape redrawn by SeamShapes.points (round stays round and square square on that face, as large as
-- its box allows; never smaller than in the layout metric, so every layout rule still holds). Lines are
-- the same tables; a layout without shapes is returned as it is.
function IceLogic.fit(layout: { { Seam } }, scale: Vector2): { { Seam } }
	local any = false
	for _, layer in layout do
		for _, seam in layer do
			if seam.shape then
				any = true
				break
			end
		end
	end
	if not any then
		return layout
	end
	local out: { { Seam } } = table.create(#layout)
	for k, layer in layout do
		local copy: { Seam } = table.create(#layer)
		for i, seam in layer do
			local spec = seam.shape
			if spec then
				local fitted = makeSeam(SeamShapes.points(spec, scale.X, scale.Y), spec)
				drawnStyle[fitted] = spec.kind
				copy[i] = fitted
			else
				copy[i] = seam
			end
		end
		layerRegime[copy] = layerRegime[layer]
		out[k] = copy
	end
	return out
end

-- Zone mechanics on the ice (GAME_SPEC §4 Spark and zone mechanics, Config/Biomes rules.mechanics).
function IceLogic.hasMechanic(biomeId: string?, mech: string): boolean
	local b = if biomeId then Biomes.byId[biomeId] else nil
	return b ~= nil and table.find(b.rules.mechanics, mech) ~= nil
end

-- ZON-05 (R29, rev 92): a quarter of a shell zone's (Coral) Medium-or-larger slot blocks are shell
-- blocks. One draw from `rng` when the zone and class can have one, none otherwise.
IceLogic.SHELL_CHANCE = 0.25
IceLogic.SHELL_FROM = 2 -- IceClasses order: Medium and up
function IceLogic.rollShell(biomeId: string, classId: string, rng: Random): boolean
	local cls = IceClasses.byId[classId]
	if not cls or cls.order < IceLogic.SHELL_FROM or not IceLogic.hasMechanic(biomeId, "shell") then
		return false
	end
	return rng:NextNumber() < IceLogic.SHELL_CHANCE
end

-- The layout as a shell block traces it (R29, rev 92): its lines in layout order are cut after the
-- first ceil(n/2) (n = every line of the block); the layer that holds the cut is split there, the
-- shell's part first, so the shell's lines close first and the inner lines (the next layer) are not
-- drawn until the shell bursts. Same lines, so the same work. Returns the staged layers and how many
-- of them are the shell's (0: not a shell block, the layout unchanged).
function IceLogic.stages(layout: { { Seam } }, shell: boolean?): ({ { Seam } }, number)
	if not shell then
		return layout, 0
	end
	local n = 0
	for _, layer in layout do
		n += #layer
	end
	if n < 2 then
		return layout, 0
	end
	local cut = math.ceil(n / 2)
	local out: { { Seam } } = {}
	local at, shellLayers = 0, 0
	for _, layer in layout do
		if at < cut and at + #layer > cut then
			local outer, inner = {}, {}
			for i, seam in layer do
				table.insert(if at + i <= cut then outer else inner, seam)
			end
			table.insert(out, outer)
			shellLayers = #out
			table.insert(out, inner)
		else
			table.insert(out, layer)
			if at + #layer <= cut then
				shellLayers = #out
			end
		end
		at += #layer
	end
	return out, shellLayers
end

-- ZON-09 (R34, rev 92): Sanctuary Large, Titan and Core blocks are rite blocks: their lines light in
-- layout order, one per beam working on the block (TraceLogic.setLit).
IceLogic.RITE_FROM = 3 -- IceClasses order: Large and up
function IceLogic.isRite(biomeId: string?, classId: string?): boolean
	local cls = if classId then IceClasses.byId[classId] else nil
	return cls ~= nil and cls.order >= IceLogic.RITE_FROM and IceLogic.hasMechanic(biomeId, "rite")
end

-- The lines lit on a rite block: one per working beam (each player 1, a Twin Beam owner 2, co-thaw
-- helpers 1 each), at least 1.
function IceLogic.riteLit(twin: boolean, helpers: number?): number
	return math.max(1, 1 + (if twin then 1 else 0) + math.max(0, math.floor(helpers or 0)))
end

-- Every seam of a layout, layer after layer.
function IceLogic.flat(layers: { { Seam } }): { Seam }
	local out = {}
	for _, layer in layers do
		for _, seam in layer do
			table.insert(out, seam)
		end
	end
	return out
end

-- Total seam length in face units.
function IceLogic.work(seams: { Seam }): number
	local total = 0
	for _, seam in seams do
		total += seam.length
	end
	return total
end

-- The trace face's width and height (studs) of a block of `size` (FocusFrame face k: 1 front, 2 right,
-- 3 back, 4 left; odd faces span X, even ones Z).
function IceLogic.faceSize(size: Vector3, face: number): Vector2
	return Vector2.new(if face % 2 == 1 then size.X else size.Z, size.Y)
end

-- What a thaw of one block is for one player (R3, R14 rev 69): the layout as traced (ThawAssist), the
-- face scale, the line width, its drawn thickness and the seconds of contact one spot needs.
export type ThawInput = {
	heater: number?, -- equipped tier on ordinary biome ice only
	rarity: string,
	seed: number,
	cls: string,
	biome: string?,
	need: number, -- the block's needed heat (R18)
	heat: number, -- the player's Heat (rev 90: heater heat x (1 + bonus), Logic/HeatLogic)
	speed: number, -- R14 speed factor (EconomyLogic.speedFactor: passes, boosts; never Beam)
	width: number, -- line width multiplier (EconomyLogic.lineWidth: Beam Width, Wide Beam, pets)
	factor: number?, -- thaw factor (a re-frozen block: 2, R19)
	assist: ThawAssist.Assist,
	face: Vector2, -- the trace face's width and height (studs, IceLogic.faceSize)
	layout: { { Seam } }?, -- the block's layout when the caller has it
	shell: boolean?, -- ZON-05: a shell block (block attribute Shell)
}
export type Thaw = {
	layout: { { Seam } }, -- as generated (rev 161: its closed shapes drawn for the trace face, IceLogic.fit)
	staged: { { Seam } }, -- ZON-05: the layout in its shell stages (the layout itself on a plain block)
	shell: number, -- ZON-05: how many of the staged layers are the shell's (0: not a shell block)
	rite: boolean, -- ZON-09: a rite block (its lines light in order, TraceLogic.setLit)
	layers: { { Seam } }, -- as traced (stages, then ThawAssist applied)
	initial: number, -- share of every seam melted at the start
	complexity: number, -- PathComplexity the layers were straightened with (1: as generated)
	scale: Vector2,
	base: number, -- R14 base seconds (class x rarity)
	width: number, -- seconds of contact per spot at melt speed 1, after narrowing (drawn thickness)
	thick: number, -- drawn thickness, screen-consistent units
	melt: number, -- melt speed (0: the heater is too weak)
	need: number, -- seconds of contact one spot needs (math.huge when it cannot melt)
	zone: number, -- the zone's contact factor (R27)
	instant: boolean, -- weak ice that cracks at once (Trace.WEAK_ICE mode "instant"; off)
	-- R45 (rev 106, OVH-04): the power ratio P = Heat / full-speed heat (never paid speed, weather, vents
	-- or the mode); OverheatLogic.band reads brittle and shatter from it
	ratio: number,
	rules: SeamGeom.Rules, -- rev 115: the zone's layout rules (straightening keeps them, ThawAssist)
}

function IceLogic.thaw(input: ThawInput): Thaw
	local scale = TraceLogic.faceScale(input.face.X, input.face.Y)
	-- spec rev 161: the closed shapes drawn for this face (`fit`); everything below uses that layout
	local layout =
		IceLogic.fit(input.layout or IceLogic.layout(input.rarity, input.seed, input.cls, input.biome), scale)
	local full = TraceLogic.screenLength(IceLogic.flat(layout), scale)
	local base = EconomyLogic.baseSeconds(input.cls, input.rarity)
	-- the dwell budget: the base time less the hand's moves from line to line and the first line's
	-- warm-up (Config/Trace; rev 92, ICE-07: without it a Small block ran 21 % over its 3 s)
	local moves = Trace.WARMUP + Trace.LAYER_BURST * (#layout - 1)
	for _, layer in layout do
		moves += Trace.TRANSITION * math.max(0, #layer - 1)
	end
	local dwell = math.max(base * Trace.DWELL_SHARE, base - moves)
	local w = if full > 0 then dwell * 2 * Trace.SPOT / full else 0
	local width = w * math.max(input.width, 0)
	-- rev 90: the power ratio and the melt speed compare the Heat with the full-speed heat
	local fullHeat = EconomyLogic.fullHeat(input.cls, input.need)
	local assist = ThawAssist.forBlock(input.assist, fullHeat, input.heat)
	-- ZON-05: a shell block traces its layout in stages; the width above comes from the plain layout,
	-- so a shell block needs the same contact per spot as a plain one (R29: same work and time)
	local staged, shellLayers = IceLogic.stages(layout, input.shell)
	local rules = IceLogic.seamRules(input.biome)
	local layers, initial = ThawAssist.apply(staged, assist, rules)
	local melt = EconomyLogic.meltSpeed(input.need, input.heat, input.speed, input.factor, fullHeat)
	local need = math.huge
	if melt > 0 then
		local traced = TraceLogic.screenLength(IceLogic.flat(layers), scale) * (1 - initial)
		local floor = if traced > 0 then Trace.MIN_SECONDS * 2 * Trace.SPOT / traced else 0
		-- the power-ratio ease shortens the dwell; it never removes or pre-melts a line (ThawAssist,
		-- Config/Trace EASE_DWELL and EASE_LENGTH; owner rev 69 P0)
		local e = math.clamp(assist.ease, 0, 1)
		local eased = (1 - Trace.EASE_DWELL * e) * (1 - Trace.EASE_LENGTH * e)
		-- The first upgrade shortens contact on starter ice. Later tiers do not
		-- stack this bonus, and the trace, coverage and minimum time stay intact.
		local starter = input.biome == Biomes.list[1].id and (input.cls == "small" or input.cls == "medium")
		local contact = if starter and (input.heater or 1) >= 2 then 0.85 else 1
		need = math.max(width / melt * eased * contact, floor, 1e-6)
	end
	return {
		layout = layout,
		staged = staged,
		shell = shellLayers,
		rite = IceLogic.isRite(input.biome, input.cls),
		layers = layers,
		initial = initial,
		complexity = if ThawAssist.isDefault(assist) then 1 else math.min(1, assist.complexity),
		scale = scale,
		base = base,
		width = width,
		thick = TraceLogic.thickness(width),
		melt = melt,
		need = need,
		zone = IceLogic.traceRules(input.biome).contact,
		instant = assist.instant,
		ratio = if fullHeat > 0 then input.heat / fullHeat else 0,
		rules = rules,
	}
end

-- The thaw of a block from its replicated attributes (Rarity, Seed, Class, Biome, Heat, ThawFactor, set
-- by Systems/Ice.spawnBlock), the player's Heat (rev 90: HeatLogic.fromState) and the state snapshot's `speed`, `width` and
-- `trace` (ThawAssist.fromSnapshot), on trace face `face` of a block of `size`. BeamController uses
-- this; the server's Ice.thawFor computes the same from its block record (tests/Thaw.spec checks both
-- agree). nil when an attribute is missing.
function IceLogic.thawFromAttributes(
	attrs: { [string]: any },
	heat: number,
	speed: number,
	width: number,
	assist: ThawAssist.Assist,
	size: Vector3,
	face: number,
	layout: { { Seam } }?,
	heater: number?
): Thaw?
	local rarity, seed, cls, need = attrs.Rarity, attrs.Seed, attrs.Class, attrs.Heat
	if
		type(rarity) ~= "string"
		or not Rarities.byId[rarity]
		or type(seed) ~= "number"
		or type(cls) ~= "string"
		or not IceClasses.byId[cls]
		or type(need) ~= "number"
	then
		return nil
	end
	local biome = if type(attrs.Biome) == "string" and Biomes.byId[attrs.Biome] then attrs.Biome else nil
	return IceLogic.thaw({
		heater = if attrs.Kind == "biome" then heater else nil,
		rarity = rarity,
		seed = seed,
		cls = cls,
		biome = biome,
		need = need,
		heat = heat,
		speed = speed,
		width = width,
		factor = if type(attrs.ThawFactor) == "number" then attrs.ThawFactor else 1,
		assist = assist,
		face = IceLogic.faceSize(size, face),
		layout = layout,
		shell = attrs.Shell == true,
	})
end

return IceLogic
