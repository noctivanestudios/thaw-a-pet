--!strict
-- Species spawn conditions (GAME_SPEC R25, R33; ZON-04). Pure except `live`, which reads the
-- server clock and the Workspace attributes Systems/Weather publishes (`DayEpoch`, `Weather`).
--
-- * Night is the night part of the day cycle: phase >= DayNightData.DAY (clock 18:00 to 06:30), the
--   same split that decides night weather slots (DayNightLogic.slotIsNight). A missing epoch reads as
--   day (a server that has not started its clock yet).
-- * The prize roll keeps IceLogic's draw and only replaces a species whose conditions fail: by a
--   species of the same tier the block class may hold whose conditions hold (uniform, so each keeps
--   its normal share among the eligible ones), else of the nearest such tier (IceLogic.fitTier's rule,
--   on a tie the more common tier). When every condition holds (a night in Aurora Night) the roll is
--   IceLogic.rollClass's own, draw for draw (tests/Conditions.spec pins it), so nothing drifts from
--   the P0-owned roll.
-- * The roll happens once, when the block spawns; the block keeps its prize afterwards (R2, R20), so
--   dawn or a weather change never touches a standing block. QA blocks (IceLogic.fixed) never pass
--   through here. Rev 151: the Ember blocks that waived conditions are gone, so a conditioned
--   species comes only from a roll whose conditions hold (every tier keeps an unconditioned one).
-- * Rev 148 (R25 area): a species with `area` spawns only in a block whose context names that part.
--
-- Hook (Systems/Ice, P0-owned; named in docs/notes/ZON-04.md): fillBiome's `draw` wraps its roll,
--   return SpeciesConditions.apply(IceLogic.rollClass(biomeId, cls, serverRng, os.time()), biomeId, cls, serverRng, SpeciesConditions.live())

local Pets = require(script.Parent.Parent.Config.Pets)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local DayNightData = require(script.Parent.Parent.Config.DayNightData)
local DayNightLogic = require(script.Parent.DayNightLogic)
local IceLogic = require(script.Parent.IceLogic)

local SpeciesConditions = {}

export type Context = {
	night: boolean, -- the night part of the cycle
	weather: string, -- the server's weather id ("" when unknown)
	-- spec rev 148 (R25 area): the part of the zone the block stands in ("inner": the Radiant Scar's
	-- inner part, the Heartwood, rev 147). live() leaves this empty. RareRest.roll supplies
	-- the spawn slot's area before applying the conditions (SCAR-05).
	area: string?,
}

-- Runner eyes at night (R33, owner proposal: "glowing eyes at night"): the eye colour, the night
-- factor (DayNightLogic.nightFactor of the clock) from which they glow, and the small light the
-- nearest runners carry without Low effects.
SpeciesConditions.EYES = {
	color = Color3.fromHex("#D6FF6A"), -- the same green-gold as the builder's "glow" eye style
	from = 0.5, -- glow once the dusk is half dark, stop when the dawn is half light
	lights = 3, -- runners with a light (nearest first); none with Low effects
	lightRange = 6,
	lightBrightness = 1.6,
}

-- The context at server time `now` with the day cycle's start `epoch`, the weather id and (rev 148)
-- the part of the zone the block stands in (`area`, "" when none or not a string).
function SpeciesConditions.context(now: number, epoch: any, weather: any, area: any?): Context
	local night = false
	if type(epoch) == "number" and epoch == epoch and type(now) == "number" and now == now then
		night = DayNightLogic.phase(now, epoch) >= DayNightData.DAY
	end
	return {
		night = night,
		weather = if type(weather) == "string" then weather else "",
		area = if type(area) == "string" then area else "",
	}
end

-- The context now (server or client): Workspace `DayEpoch` and `Weather` (Systems/Weather); the area
-- is "" (rev 148: a block's part is chosen by its spawn path, BST-08, never read from the world here).
function SpeciesConditions.live(): Context
	local ws = game:GetService("Workspace")
	return SpeciesConditions.context(ws:GetServerTimeNow(), ws:GetAttribute("DayEpoch"), ws:GetAttribute("Weather"))
end

-- 0 by day .. 1 at night, smooth through dusk and dawn (what the sky shows), for the eye glow.
function SpeciesConditions.darkness(now: number, epoch: any): number
	if type(epoch) ~= "number" or epoch ~= epoch then
		return 0
	end
	return DayNightLogic.nightFactor(DayNightLogic.clockTime(DayNightLogic.phase(now, epoch)))
end

-- Whether runners' eyes glow at this darkness.
function SpeciesConditions.eyesGlow(darkness: number): boolean
	return darkness >= SpeciesConditions.EYES.from
end

-- Whether a model part is one of the builder's eyes (PetParts/Features.eye): PetParts/Kit names the
-- first "Eye", the next "Eye2" (and so on), so a two-eyed pet has "Eye" and "Eye2". Its rim, shine,
-- stalk, ball, patch and bump parts are not eyes.
function SpeciesConditions.isEyePart(name: string): boolean
	return string.match(name, "^Eye%d*$") ~= nil
end

-- Whether a species may spawn in this context. A species without conditions always may.
function SpeciesConditions.holds(sp: Pets.Species?, ctx: Context): boolean
	local c = if sp then sp.conditions else nil
	if not c then
		return true
	end
	if c.time == "night" and not ctx.night then
		return false
	elseif c.time == "day" and ctx.night then
		return false
	end
	local list = c.weather
	if list and #list > 0 and not table.find(list, ctx.weather) then
		return false
	end
	-- rev 148 (R25 area): only in its part of the zone; a context without one is "" (no part)
	if c.area ~= nil and c.area ~= (ctx.area or "") then
		return false
	end
	return true
end

-- True when the species spawns only under a condition (the Bestiary's "Night only" lines, notes).
function SpeciesConditions.conditioned(sp: Pets.Species?): boolean
	local c = if sp then sp.conditions else nil
	return c ~= nil and (c.time ~= nil or (c.weather ~= nil and #c.weather > 0) or c.area ~= nil)
end

-- The part of its zone a species spawns only in (rev 148, R25: "inner"), or nil.
function SpeciesConditions.areaOf(sp: Pets.Species?): string?
	local c = if sp then sp.conditions else nil
	return if c then c.area else nil
end

-- True for the night animals (time "night"): the Pine note "catch a night species".
function SpeciesConditions.nightOnly(sp: Pets.Species?): boolean
	local c = if sp then sp.conditions else nil
	return c ~= nil and c.time == "night"
end

-- The species of a zone tier a block class may hold (IceLogic.allowed) whose conditions hold.
function SpeciesConditions.allowed(biomeId: string, rarity: string, classId: string, ctx: Context): { Pets.Species }
	local out: { Pets.Species } = {}
	for _, sp in IceLogic.allowed(biomeId, rarity, classId) do
		if SpeciesConditions.holds(sp, ctx) then
			table.insert(out, sp)
		end
	end
	return out
end

-- `rarity` when it has an eligible species for the class in this context, else the nearest tier of
-- the zone (in its mix) that has one; on a tie the more common tier. nil when none (never for the
-- release catalogue: every zone keeps unconditioned tiny or small Commons; tests/Conditions.spec).
-- RAR-01 (R35): `resting` tiers (RareLogic) are never picked.
function SpeciesConditions.fitTier(
	biomeId: string,
	classId: string,
	rarity: string,
	ctx: Context,
	resting: { [string]: boolean }?
): string?
	if not (resting and resting[rarity]) and #SpeciesConditions.allowed(biomeId, rarity, classId, ctx) > 0 then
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
			and #SpeciesConditions.allowed(biomeId, r.id, classId, ctx) > 0
		then
			best, bestDist = r.id, dist
		end
	end
	return best
end

-- Applies the conditions to a fresh roll of a block class (IceLogic.rollClass), in place: a species
-- whose conditions hold stays; one that fails is replaced as the header says (one extra draw from
-- `rng`). Returns the roll. RAR-01: the replacement never takes a `resting` tier (R35).
function SpeciesConditions.apply(
	roll: IceLogic.Roll,
	biomeId: string,
	classId: string,
	rng: Random,
	ctx: Context,
	resting: { [string]: boolean }?
): IceLogic.Roll
	if SpeciesConditions.holds(Pets.byId[roll.sp], ctx) then
		return roll
	end
	local rarity = SpeciesConditions.fitTier(biomeId, classId, roll.rarity, ctx, resting)
	if not rarity then
		return roll
	end
	local list = SpeciesConditions.allowed(biomeId, rarity, classId, ctx)
	roll.sp = list[rng:NextInteger(1, #list)].id
	roll.rarity = rarity
	return roll
end

-- IceLogic.rollClass with the conditions applied (tests, tools).
function SpeciesConditions.rollClass(biomeId: string, classId: string, rng: Random, ctx: Context): IceLogic.Roll
	return SpeciesConditions.apply(IceLogic.rollClass(biomeId, classId, rng), biomeId, classId, rng, ctx)
end

return SpeciesConditions
