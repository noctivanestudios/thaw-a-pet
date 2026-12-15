--!strict
-- The Heartwood's gate rule (GAME_SPEC R46, §5; spec rev 147, SCAR-04; rev 154: 70 %, was 75 %). Pure: no
-- Instances, no services.
-- Systems/Zones opens the Heartwood with it on every new discovery and on every load, Data/Migrate
-- repairs `areas` with it, Logic/ZoneLogic asks it whether a profile may stand in the Heartwood and the
-- client draws the gate's count with it.
--
--   * The Overworld set: every species whose home zone is one of the 8 chain zones (Biomes.list), minus
--     every species whose conditions carry `area = "inner"` (rev 148's inner-only species; owner,
--     2026-12-08: "the 75 % counts every Overworld species outside the inner area"; rev 154 lowered the
--     share to 70 %) and minus any species flagged event-only (`eventOnly = true` on its catalogue entry;
--     none today).
--   * The target: ceil(PERCENT / 100 x the set's size), computed from the catalogue at the time of the
--     check, never hard-coded (84 of 120, 85 of 121, 104 of 148).
--   * Found: the Bestiary's discovered flag (`album[sp].d`, the Bestiary's own count: catches, Core Ice,
--     Great Ice and comet pets and trades; owner 2026-12-08: traded pets count). A found species
--     outside the set (inner-only, event-only) adds nothing, however it was found.
--   * Never re-locks: once the rule holds the server stamps `areas.inner = os.time()`; from then on the
--     Heartwood is open whatever the set grows to (or the share rises to). Reaching it also needs the Scar
--     (`zones.sanctum`). A lower share opens a profile that now meets it on its next discovery or load.

local Shared = script.Parent.Parent
local Biomes = require(Shared.Config.Biomes)
local PetsConfig = require(Shared.Config.Pets)
local HeartwoodLayout = require(Shared.HeartwoodLayout)

local HeartwoodLogic = {}

HeartwoodLogic.PART = HeartwoodLayout.PART
HeartwoodLogic.ZONE = HeartwoodLayout.ZONE
-- The share of the Overworld set to find, in whole percent (spec rev 154, owner 2026-12-08: "Знизити до
-- 70 %", lower it to 70 %; rev 147: 75). target() works in whole numbers: 0.7 is not exact in binary.
HeartwoodLogic.PERCENT = 70
HeartwoodLogic.SHARE = HeartwoodLogic.PERCENT / 100 -- 0.7, for readers that want a fraction; never the target
-- The area ids a profile's `areas` may hold (sanitize drops any other key).
HeartwoodLogic.AREAS = table.freeze({ [HeartwoodLayout.PART] = true }) :: { [string]: boolean }

-- A catalogue entry as the rule reads it (Config/Pets.list has these fields; fixtures in the tests).
export type Species = { id: string, biome: string, eventOnly: boolean?, conditions: any? }
-- `conditions` by species id (Config/Pets.CONDITIONS); an entry's own `conditions` is the fallback.
export type Catalogue = { list: { Species }, conditions: { [string]: any }? }
export type Progress = {
	found: number, -- species of the set the player has found
	need: number, -- the target
	size: number, -- the set's size
	open: boolean, -- `areas.inner` is stamped
	meets: boolean, -- found >= need now
}

-- The live catalogue (Config/Pets), read at the time of each check.
function HeartwoodLogic.catalogue(): Catalogue
	return { list = PetsConfig.list :: any, conditions = PetsConfig.CONDITIONS :: any }
end

-- Whether species conditions confine a species to the inner area (rev 148: `area = "inner"`; a list of
-- areas that holds "inner" counts too).
function HeartwoodLogic.innerOnly(cond: any): boolean
	if type(cond) ~= "table" then
		return false
	end
	local area = cond.area
	if area == HeartwoodLogic.PART then
		return true
	end
	return type(area) == "table" and table.find(area, HeartwoodLogic.PART) ~= nil
end

-- Whether `sp` belongs to the Overworld set.
function HeartwoodLogic.inSet(sp: any, conditions: { [string]: any }?): boolean
	if type(sp) ~= "table" or type(sp.id) ~= "string" or type(sp.biome) ~= "string" then
		return false
	end
	if Biomes.byId[sp.biome] == nil or sp.eventOnly == true then
		return false
	end
	local cond = if conditions then conditions[sp.id] else nil
	if cond == nil then
		cond = sp.conditions
	end
	return not HeartwoodLogic.innerOnly(cond)
end

-- The Overworld set (species id -> true) and its size.
function HeartwoodLogic.set(catalogue: Catalogue?): ({ [string]: boolean }, number)
	local c = catalogue or HeartwoodLogic.catalogue()
	local out: { [string]: boolean } = {}
	local n = 0
	for _, sp in c.list do
		if HeartwoodLogic.inSet(sp, c.conditions) and not out[sp.id] then
			out[sp.id] = true
			n += 1
		end
	end
	return out, n
end

-- The target for a set of `size` species: ceil(PERCENT x size / 100) (0 for an empty or broken size).
-- PERCENT x size is a whole number, so the quotient is exact or at least 1/100 from a whole number and
-- ceil never errs (a float SHARE x size could land a hair above a whole number).
function HeartwoodLogic.target(size: number): number
	if type(size) ~= "number" or not (size > 0) or size == math.huge then
		return 0
	end
	return math.ceil(HeartwoodLogic.PERCENT * math.floor(size) / 100)
end

-- Species of `set` the album marks found (`album[sp].d == true`).
function HeartwoodLogic.found(album: any, set: { [string]: boolean }): number
	if type(album) ~= "table" then
		return 0
	end
	local n = 0
	for sp in set do
		local entry = album[sp]
		if type(entry) == "table" and entry.d == true then
			n += 1
		end
	end
	return n
end

-- A saved open stamp: os.time() of the opening, a whole number >= 0.
function HeartwoodLogic.validStamp(v: any): boolean
	return type(v) == "number" and v == v and v >= 0 and v ~= math.huge and math.floor(v) == v
end

-- Whether `areas` holds the Heartwood's open stamp (it never goes once written).
function HeartwoodLogic.isOpen(areas: any): boolean
	return type(areas) == "table" and HeartwoodLogic.validStamp(areas[HeartwoodLogic.PART])
end

-- Whether a profile may stand in the Heartwood: the Scar unlocked and the Heartwood open (R46).
function HeartwoodLogic.reachable(zones: any, areas: any): boolean
	return type(zones) == "table" and zones[HeartwoodLogic.ZONE] == true and HeartwoodLogic.isOpen(areas)
end

-- Where a profile stands against the rule now (`profile`: album and areas; a client state works too).
function HeartwoodLogic.progress(profile: any, catalogue: Catalogue?): Progress
	local set, size = HeartwoodLogic.set(catalogue)
	local need = HeartwoodLogic.target(size)
	local found = HeartwoodLogic.found(if type(profile) == "table" then profile.album else nil, set)
	return {
		found = found,
		need = need,
		size = size,
		open = HeartwoodLogic.isOpen(if type(profile) == "table" then profile.areas else nil),
		meets = size > 0 and found >= need,
	}
end

-- R46: the Heartwood is open for this profile: stamped already (never re-locks), or the rule holds now.
function HeartwoodLogic.opens(profile: any, catalogue: Catalogue?): boolean
	local p = HeartwoodLogic.progress(profile, catalogue)
	return p.open or p.meets
end

-- Whether the server should stamp now: not open yet and the rule holds.
function HeartwoodLogic.shouldStamp(profile: any, catalogue: Catalogue?): boolean
	local p = HeartwoodLogic.progress(profile, catalogue)
	return not p.open and p.meets
end

-- Writes `areas.inner = now` (a whole number) unless the profile is open already. Returns true when it
-- wrote. The caller decides that the rule holds (shouldStamp) and marks the profile dirty.
function HeartwoodLogic.stamp(profile: any, now: number): boolean
	if HeartwoodLogic.isOpen(profile.areas) then
		return false
	end
	if type(profile.areas) ~= "table" then
		profile.areas = {}
	end
	local t = if type(now) == "number" and now == now and now ~= math.huge then math.max(0, math.floor(now)) else 0
	profile.areas[HeartwoodLogic.PART] = t
	return true
end

-- The load repair of `data.areas` (§5, rev 147): only known area ids whose value is a valid stamp stay;
-- anything else is dropped. A missing `areas` is left for the template fill (no repair); one that is not
-- a table becomes {}. Returns the repaired field names. Never removes a valid stamp, so a later content
-- update (a bigger set) or a locked Scar never closes the Heartwood.
function HeartwoodLogic.sanitize(data: any): { string }
	local areas = data.areas
	if areas == nil then
		return {}
	end
	if type(areas) ~= "table" then
		data.areas = {}
		return { "areas" }
	end
	local drop: { any } = {}
	for k, v in areas do
		if type(k) ~= "string" or not HeartwoodLogic.AREAS[k] or not HeartwoodLogic.validStamp(v) then
			table.insert(drop, k)
		end
	end
	local repaired: { string } = {}
	for _, k in drop do
		areas[k] = nil
		table.insert(repaired, `areas[{tostring(k)}]`)
	end
	return repaired
end

return HeartwoodLogic
