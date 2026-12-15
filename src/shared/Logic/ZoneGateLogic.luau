--!strict
-- The zone species gate (GAME_SPEC R13 rev 150; owner 2026-12-08, design/owner-input/2026-12-08-afk-zone-unlock.md:
-- "a player can open every zone standing AFK ... the player must be pushed towards more active play", the
-- owner chose a species gate). Pure: no Instances, no services. Logic/ZoneLogic adds the condition to every
-- unlock (server and client check), ZonesController draws the barrier's count with it, Systems/Zones logs
-- ZoneGateBlocked with it, and the tests and tools/sim/economy_sim.mjs hold the counts to the no-luck-wall rule.
--
--   * Unlocking zone k + 1 needs its Coins AND `EconomyData.zoneGate.need[<zone k + 1>]` species of zone k
--     found (the zone before it in the chain). The starter zone has no gate.
--   * Found = the Bestiary's discovered flag (`album[sp].d`): a catch, a trade, an Ember, a Core Ice or comet
--     pet all count (the same source as R46). Only zone k's species count, and only those of the Overworld
--     set (Logic/HeartwoodLogic.inSet: an inner-only or event-only species never counts). A night or weather
--     species counts once found, but a count never needs one: every count is at most zone k's unconditioned
--     Common-Rare species (`plainLow`; tests/ZoneGate.spec), so no gate waits on a rare, a night or a weather.
--   * Zones already unlocked are never locked again: the gate is checked only by an unlock request.

local Shared = script.Parent.Parent
local Biomes = require(Shared.Config.Biomes)
local EconomyData = require(Shared.Config.EconomyData) :: any
local HeartwoodLogic = require(script.Parent.HeartwoodLogic)

local ZoneGateLogic = {}

-- The rarities a gate count is held under (`plainLow`): Common, Uncommon, Rare.
ZoneGateLogic.LOW = table.freeze({ common = true, uncommon = true, rare = true }) :: { [string]: boolean }

export type Progress = {
	zone: string, -- the zone whose species count (the one before the gated zone)
	found: number, -- its species the player has found
	need: number, -- the gate's count
	met: boolean, -- found >= need
}

-- The species count zone `zoneId` needs (0: no gate, e.g. the starter zone or a missing entry).
function ZoneGateLogic.need(zoneId: any): number
	local t = EconomyData.zoneGate and EconomyData.zoneGate.need
	local n = if type(t) == "table" and type(zoneId) == "string" then t[zoneId] else nil
	if type(n) ~= "number" or n ~= n or n < 1 or n == math.huge then
		return 0
	end
	return math.floor(n)
end

-- The zone whose species count for unlocking `zoneId` (the one before it in the chain), or nil.
function ZoneGateLogic.source(zoneId: any): string?
	local b = if type(zoneId) == "string" then Biomes.byId[zoneId] else nil
	local prev = if b then Biomes.list[b.index - 1] else nil
	return if prev then prev.id else nil
end

-- The species of zone `zoneId` that count (id -> true) and how many.
function ZoneGateLogic.set(zoneId: string, catalogue: HeartwoodLogic.Catalogue?): ({ [string]: boolean }, number)
	local c = catalogue or HeartwoodLogic.catalogue()
	local out: { [string]: boolean } = {}
	local n = 0
	for _, sp in c.list do
		if sp.biome == zoneId and not out[sp.id] and HeartwoodLogic.inSet(sp, c.conditions) then
			out[sp.id] = true
			n += 1
		end
	end
	return out, n
end

-- Species of zone `zoneId` the album marks found.
function ZoneGateLogic.found(album: any, zoneId: string, catalogue: HeartwoodLogic.Catalogue?): number
	local set = ZoneGateLogic.set(zoneId, catalogue)
	return HeartwoodLogic.found(album, set)
end

-- Where a profile (album; a client state works too) stands against `zoneId`'s gate, or nil when the zone
-- has none.
function ZoneGateLogic.progress(profile: any, zoneId: any, catalogue: HeartwoodLogic.Catalogue?): Progress?
	local need = ZoneGateLogic.need(zoneId)
	local src = ZoneGateLogic.source(zoneId)
	if need <= 0 or not src then
		return nil
	end
	local found = ZoneGateLogic.found(if type(profile) == "table" then profile.album else nil, src, catalogue)
	return { zone = src, found = found, need = need, met = found >= need }
end

-- The count the barrier shows: found, never above the need ("8 / 8 species" once met).
function ZoneGateLogic.shown(p: Progress): number
	return math.min(p.found, p.need)
end

-- The most a gate on the zone after `zoneId` may need: `zoneId`'s Common-Rare species with no spawn
-- condition (night, weather, area) and outside no set. Above it a gate would wait on luck.
function ZoneGateLogic.plainLow(zoneId: string, catalogue: HeartwoodLogic.Catalogue?): number
	local c = catalogue or HeartwoodLogic.catalogue()
	local n = 0
	local seen: { [string]: boolean } = {}
	for _, sp in c.list do
		local cond = if c.conditions then c.conditions[sp.id] else nil
		if cond == nil then
			cond = sp.conditions
		end
		local rarity = (sp :: any).rarity
		if
			sp.biome == zoneId
			and HeartwoodLogic.inSet(sp, c.conditions)
			and cond == nil
			and type(rarity) == "string"
			and ZoneGateLogic.LOW[rarity]
			and not seen[sp.id]
		then
			seen[sp.id] = true
			n += 1
		end
	end
	return n
end

-- The count's plate (ZON-10-AC3, "readable over the pale ice"). G2 judge 2026-12-10 (image 24): the count
-- floated in the open gateway on the invisible seal, so a plate went behind it there. B68 D6 (the phone
-- audit): the cream count read poorly on the pale ice and its plate, and the player's name tag covered it
-- (the count sat 10-12.7 studs up the 25-stud sheet, the tag at about 6.5-7.7). Now a dark plate always
-- backs it (both hosts) and the count sits higher up the sheet. Rects are fractions of the host's face.
ZoneGateLogic.COUNT_COLOR = Color3.fromHex("#FFE7A0") -- the Heartwood gate's Count colour
ZoneGateLogic.PLATE_COLOR = Color3.fromHex("#2B3A55") -- the count's stroke colour, as a plate
ZoneGateLogic.COUNT_RECT = { x = 0.07, y = 0.33, w = 0.86, h = 0.11 }
ZoneGateLogic.PLATE_RECT = { x = 0.04, y = 0.29, w = 0.92, h = 0.19 }

local function channel(c: number): number
	return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

-- WCAG 2 contrast ratio of two colours (1 to 21).
function ZoneGateLogic.contrast(a: Color3, b: Color3): number
	local function lum(c: Color3): number
		return 0.2126 * channel(c.R) + 0.7152 * channel(c.G) + 0.0722 * channel(c.B)
	end
	local la, lb = lum(a), lum(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- The count's lowest and highest points (studs above the host's base) on a host face `height` studs tall.
function ZoneGateLogic.countSpan(height: number): (number, number)
	local r = ZoneGateLogic.COUNT_RECT
	return height * (1 - r.y - r.h), height * (1 - r.y)
end

return ZoneGateLogic
