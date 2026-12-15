--!strict
-- Bestiary rules (GAME_SPEC §4 Bestiary, R25; ALB-01). Pure: numbers, discovery and owned counts,
-- what each research level reveals, the odds, milestones and the view the server sends to
-- the client (Systems/Album). The client draws only that view, so an undiscovered species never
-- reaches it by name, model, zone or hint: its entry is `{ n = number }`, and in an odds table it is
-- folded into one "Unknown" row. Research levels are an Upgrades track since rev 35
-- (Logic/UpgradeLogic "bestiary", profile `bestiaryLevel`, prices EconomyData.bestiary.research).
--
-- Odds basis (GAME_SPEC §4 Bestiary, ALB-01-AC1): the chance that a NEW block of a zone holds a
-- species, from the spawn table itself: the per-spawn class weights of the classes the zone allows
-- (IceSpawnLogic.classCounts "fresh", i.e. a refill while no class is at its cap), times the class's
-- rarity pool restricted to the zone, species equally likely among those of a tier the class may hold
-- (IceLogic.classOdds; since rev 38 a block is never smaller than its animal's minimum class).
-- Per class tables use the class pool alone. With R25 conditions (WTH-02) a species' share applies
-- while its conditions hold. Shown values are whole hundredths of a percent that add up to exactly
-- 100.00 % (largest remainder). Since rev 35 the UI shows only each species' own chance, read from
-- the zone's full table (rev 81, `chanceTable`: every species of the zone, so a number never changes
-- with what else the player has found); the folded tables back the AC1 checks.
--
-- Rev 81 (owner: research must help find the pets the player does not have yet): a found species
-- shows every line at once; research reveals hints about an unfound one level by level (`REVEAL`,
-- `reveals`): L1 its silhouette and zone, L2 when it appears, L3 its chance per zone, L4 its
-- abilities. L4 also adds every species' variant chances (`variantsOf`; an uncaught look carries no
-- id). An unfound entry never carries its id, name, rarity, dex entry, look detail or colours: the
-- client draws the silhouette from the number (Pets.NUMBERED, replicated config).
--
-- Rev 110 (comets): a species a comet can hold also shows its comet chance (`cometChanceTable`, the
-- comet's class in its zone with the comet odds: one tier up, never below Rare; "4.21% of comets in
-- Birch Backwater"), from where its zone chance shows; at L4 that line adds the Starfall chance. The
-- comet-only Starfall look (COMET_LOOKS) has no chance in new blocks: its swatch's label is its source
-- ("Comets", `lookLabel`).
--
-- Rev 147 (SCAR-06, R47): the Great Ice-only Radiant look (GREAT_LOOKS) likewise: its swatch reads "Great
-- Ice". Every Legendary-or-rarer species of the Scar shows a second chance line, "X% of Great Ice" (its
-- chance in a Great Ice reward, `greatChanceTable`), from where its zone chance shows (found at once,
-- unfound from L3), like the comet line.

local Pets = require(script.Parent.Parent.Config.Pets)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Economy = require(script.Parent.Parent.Config.Economy)
local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local IceClasses = require(script.Parent.Parent.Config.IceClasses)
local IceLogic = require(script.Parent.IceLogic)
local IceSpawnLogic = require(script.Parent.IceSpawnLogic)
local Mastery = require(script.Parent.SpeciesMastery)
local SparkLogic = require(script.Parent.SparkLogic)
local BonusText = require(script.Parent.BonusText)
local SpeciesConditions = require(script.Parent.SpeciesConditions)
local HeatLogic = require(script.Parent.HeatLogic)
local RareLogic = require(script.Parent.RareLogic)
local CometLogic = require(script.Parent.CometLogic)
local GreatIceLogic = require(script.Parent.GreatIceLogic)
local UiText = require(script.Parent.Parent.Config.UiText)

local AlbumLogic = {}

AlbumLogic.MAX_LEVEL = 4
AlbumLogic.TOTAL = #Pets.NUMBERED
-- The looks a species can be caught in (PetBuilder.VARIANTS order), one preview swatch each. "normal"
-- is the species' own look, known once it is discovered; the others show only once caught.
AlbumLogic.LOOKS = { "normal", "frost", "golden", "crystal", "starfall", "radiant" }
-- Rev 110: the looks only comets give (Economy.COMET_VARIANTS: Starfall), with their chance per comet pet.
AlbumLogic.COMET_LOOKS = {} :: { [string]: number }
for _, v in Economy.COMET_VARIANTS do
	AlbumLogic.COMET_LOOKS[v.id] = v.chance
end
-- Rev 147 (SCAR-06): the looks only the Great Ice gives (Economy.GREAT_VARIANTS: Radiant, every reward pet).
AlbumLogic.GREAT_LOOKS = {} :: { [string]: number }
for _, v in Economy.GREAT_VARIANTS do
	AlbumLogic.GREAT_LOOKS[v.id] = v.chance
end
-- Displayed odds are whole hundredths of a percent: a table's rows add up to exactly SCALE.
AlbumLogic.SCALE = 10000
-- The zone milestone that also pays Coins (§4: "Coins at 10"; rev 151: no Ember any more).
AlbumLogic.ZONE_REWARD_AT = 10

local DATA = EconomyData.bestiary
assert(
	type(DATA) == "table" and type(DATA.research) == "table" and #DATA.research == AlbumLogic.MAX_LEVEL,
	"EconomyData.bestiary.research needs one price per research level"
)
for i, price in DATA.research do
	assert(type(price) == "number" and price > 0 and price == math.floor(price), `bestiary research price {i}`)
end
assert(type(DATA.milestoneIncomeSeconds) == "number", "EconomyData.bestiary.milestoneIncomeSeconds")
assert(type(DATA.milestoneMinBase) == "number", "EconomyData.bestiary.milestoneMinBase")

-- Discovery and ownership ------------------------------------------------------------------------------

-- Lifetime discovery (separate from ownership: trading or releasing the last one keeps it).
function AlbumLogic.isDiscovered(album: any, speciesId: string): boolean
	local entry = if type(album) == "table" then album[speciesId] else nil
	return type(entry) == "table" and entry.d == true
end

function AlbumLogic.foundCount(album: any): number
	local n = 0
	for _, id in Pets.NUMBERED do
		if AlbumLogic.isDiscovered(album, id) then
			n += 1
		end
	end
	return n
end

function AlbumLogic.foundByBiome(album: any): { [string]: number }
	local out: { [string]: number } = {}
	for _, b in Biomes.list do
		out[b.id] = 0
	end
	for _, sp in Pets.list do
		if AlbumLogic.isDiscovered(album, sp.id) then
			out[sp.biome] = (out[sp.biome] or 0) + 1
		end
	end
	return out
end

-- Pets of each species in the collection now.
function AlbumLogic.ownedCounts(pets: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(pets) == "table" then
		for _, rec in pets do
			if type(rec) == "table" and type(rec.sp) == "string" then
				out[rec.sp] = (out[rec.sp] or 0) + 1
			end
		end
	end
	return out
end

-- Looks the player has caught (LOOKS order): "normal" once discovered, a variant once caught.
function AlbumLogic.caughtLooks(album: any, speciesId: string): { string }
	if not AlbumLogic.isDiscovered(album, speciesId) then
		return {}
	end
	local v = album[speciesId].v
	local out = { "normal" }
	for i = 2, #AlbumLogic.LOOKS do
		local look = AlbumLogic.LOOKS[i]
		if type(v) == "table" and v[look] == true then
			table.insert(out, look)
		end
	end
	return out
end

-- Pet abilities of a species (rev 55): its talent kind or follower skill without a number ("On show:
-- Thaw speed", "Following: Sure-foot"; Logic/BonusText.bestiary); none for Common to Rare.
function AlbumLogic.abilities(speciesId: string): { string }
	local line = BonusText.bestiary(speciesId)
	return if line then { line } else {}
end

-- Research ---------------------------------------------------------------------------------------------

-- The saved research level, read safely (0..MAX_LEVEL).
function AlbumLogic.level(profile: any): number
	local v = if type(profile) == "table" then profile.bestiaryLevel else nil
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.clamp(math.floor(v), 0, AlbumLogic.MAX_LEVEL)
end

-- What each research level adds to an entry (rev 81, GAME_SPEC §4 Bestiary), by the view's keys:
-- `found[l]` / `unfound[l]` are the keys level l adds (levels are cumulative). A found species shows
-- every line at level 0 and its variant chances from L4; an unfound one is its number alone at L0.
--   sil = the dark silhouette (no colour, no variant); zones; cond = when it appears (R25);
--   chance = per zone; abilities; variants = each look's chance (a look id only once caught).
AlbumLogic.REVEAL = {
	found = {
		[0] = { "name", "rarity", "dex", "owned", "looks", "desc", "zones", "cond", "chance", "abilities" },
		[4] = { "variants" },
	},
	unfound = {
		[1] = { "sil", "zones" },
		[2] = { "cond" },
		[3] = { "chance" },
		[4] = { "abilities", "variants" },
	},
} :: { found: { [number]: { string } }, unfound: { [number]: { string } } }

-- The set of keys an entry shows at research `level` (0..MAX_LEVEL; out of range is clamped).
function AlbumLogic.reveals(level: number, isFound: boolean): { [string]: boolean }
	local at = if type(level) == "number" and level == level
		then math.clamp(math.floor(level), 0, AlbumLogic.MAX_LEVEL)
		else 0
	local byLevel = if isFound then AlbumLogic.REVEAL.found else AlbumLogic.REVEAL.unfound
	local out: { [string]: boolean } = {}
	for l = 0, at do
		local keys: { string }? = byLevel[l]
		if keys then
			for _, key in keys do
				out[key] = true
			end
		end
	end
	return out
end

-- Odds ---------------------------------------------------------------------------------------------------

-- Share of new blocks per class in a zone (sums to 1; classes the zone never spawns are left out).
function AlbumLogic.classShares(biomeId: string): { [string]: number }
	local counts = IceSpawnLogic.classCounts(biomeId, "fresh")
	local out: { [string]: number } = {}
	for _, c in IceClasses.list do
		local n = counts[c.id] or 0
		if n > 0 then
			out[c.id] = n / IceSpawnLogic.PER_ZONE
		end
	end
	return out
end

-- Chance of each species in a new block of one class in a zone (sums to 1): the roll's own odds.
function AlbumLogic.classOdds(biomeId: string, classId: string): { [string]: number }
	return IceLogic.classOdds(biomeId, classId)
end

-- Chance of each species in a new block of a zone, any class (sums to 1).
function AlbumLogic.zoneOdds(biomeId: string): { [string]: number }
	local out: { [string]: number } = {}
	for classId, share in AlbumLogic.classShares(biomeId) do
		for spId, p in AlbumLogic.classOdds(biomeId, classId) do
			out[spId] = (out[spId] or 0) + share * p
		end
	end
	return out
end

-- Whole hundredths of a percent for shares (any positive scale): largest remainder, so the result
-- adds up to exactly SCALE (0 for an empty or all-zero list). Ties go to the earlier value.
function AlbumLogic.hundredths(values: { number }): { number }
	local total = 0
	for _, v in values do
		total += v
	end
	local out: { number } = table.create(#values, 0)
	if not (total > 0) then
		return out
	end
	local rest: { number } = {}
	local used = 0
	for i, v in values do
		local exact = v / total * AlbumLogic.SCALE
		local whole = math.floor(exact)
		out[i] = whole
		rest[i] = exact - whole
		used += whole
	end
	local order: { number } = {}
	for i = 1, #values do
		order[i] = i
	end
	table.sort(order, function(a: number, b: number): boolean
		if rest[a] ~= rest[b] then
			return rest[a] > rest[b]
		end
		return a < b
	end)
	for k = 1, math.clamp(AlbumLogic.SCALE - used, 0, #order) do
		out[order[k]] += 1
	end
	return out
end

-- "12.34%" from hundredths; "<0.01%" for a chance above 0 that rounds to 0 (`tiny`).
function AlbumLogic.formatPct(h: number, tiny: boolean?): string
	if tiny and h <= 0 then
		return "<0.01%"
	end
	return string.format("%d.%02d%%", h // 100, h % 100)
end

export type OddsRow = {
	n: number?, -- Bestiary number (discovered rows)
	id: string?,
	name: string?,
	rarity: string?,
	unknown: boolean?, -- every undiscovered species of the table, folded
	h: number, -- hundredths of a percent
	tiny: boolean?, -- above 0 but shown as 0 (displayed "<0.01%")
}

-- Rows of one odds table as the client gets them: discovered species by number, then one "Unknown"
-- row for all undiscovered ones; hundredths add up to SCALE.
function AlbumLogic.rows(odds: { [string]: number }, album: any): { OddsRow }
	local known: { Pets.Species } = {}
	local unknown, anyUnknown = 0, false
	for spId, p in odds do
		if p > 0 then
			if AlbumLogic.isDiscovered(album, spId) then
				table.insert(known, Pets.byId[spId])
			else
				unknown += p
				anyUnknown = true
			end
		end
	end
	table.sort(known, function(a: Pets.Species, b: Pets.Species): boolean
		return a.number < b.number
	end)
	local values: { number } = {}
	for _, sp in known do
		table.insert(values, odds[sp.id])
	end
	if anyUnknown then
		table.insert(values, unknown)
	end
	local h = AlbumLogic.hundredths(values)
	local rows: { OddsRow } = {}
	for i, sp in known do
		table.insert(rows, {
			n = sp.number,
			id = sp.id,
			name = sp.name,
			rarity = sp.rarity,
			h = h[i],
			tiny = if h[i] == 0 then true else nil,
		})
	end
	if anyUnknown then
		local last = h[#values]
		table.insert(rows, { unknown = true, h = last, tiny = if last == 0 then true else nil })
	end
	return rows
end

export type OddsTable = {
	class: string, -- "all" or a block class id
	share: number, -- hundredths of the zone's new blocks that are this class (SCALE for "all")
	rows: { OddsRow },
}
export type OddsView = { zone: string, name: string, tables: { OddsTable } }

-- The Odds tab of one zone (research level 4): every new block, then one table per block class the
-- zone spawns, in class order.
function AlbumLogic.oddsView(biomeId: string, album: any): OddsView
	local tables: { OddsTable } = {
		{ class = "all", share = AlbumLogic.SCALE, rows = AlbumLogic.rows(AlbumLogic.zoneOdds(biomeId), album) },
	}
	local shares = AlbumLogic.classShares(biomeId)
	local ids: { string } = {}
	local values: { number } = {}
	for _, c in IceClasses.list do
		local s = shares[c.id]
		if s then
			table.insert(ids, c.id)
			table.insert(values, s)
		end
	end
	local sh = AlbumLogic.hundredths(values)
	for i, classId in ids do
		table.insert(
			tables,
			{ class = classId, share = sh[i], rows = AlbumLogic.rows(AlbumLogic.classOdds(biomeId, classId), album) }
		)
	end
	return { zone = biomeId, name = Biomes.get(biomeId).name, tables = tables }
end

export type Chance = { h: number, tiny: boolean? }

-- Every species' chance in a new block of a zone (rev 81): the zone's full table, all species with a
-- chance in number order, whole hundredths adding up to exactly SCALE (largest remainder). Config
-- only, so it is computed once per zone. A species the zone never rolls is absent.
local chanceTables: { [string]: { [string]: Chance } } = {}
function AlbumLogic.chanceTable(biomeId: string): { [string]: Chance }
	local cached = chanceTables[biomeId]
	if cached then
		return cached
	end
	local odds = AlbumLogic.zoneOdds(biomeId)
	local list: { Pets.Species } = {}
	for spId, p in odds do
		if p > 0 then
			table.insert(list, Pets.byId[spId])
		end
	end
	table.sort(list, function(a: Pets.Species, b: Pets.Species): boolean
		return a.number < b.number
	end)
	local values: { number } = {}
	for _, sp in list do
		table.insert(values, odds[sp.id])
	end
	local h = AlbumLogic.hundredths(values)
	local out: { [string]: Chance } = {}
	for i, sp in list do
		out[sp.id] = { h = h[i], tiny = if h[i] == 0 then true else nil }
	end
	chanceTables[biomeId] = out
	return out
end

-- The chance of each look (LOOKS order) for a pet of any species (rev 81, L4): EconomyData
-- `variants` (normal takes what the others leave), whole hundredths adding up to SCALE. The base
-- table: weather multipliers (WeatherData `variantChance`) are not folded in. A comet-only look (rev
-- 110, Starfall) is 0 here: no new block holds it.
local variantH: { number }? = nil
function AlbumLogic.variantChances(): { number }
	if variantH then
		return variantH
	end
	local byId: { [string]: number } = {}
	local rare = 0
	for _, v in Economy.VARIANTS do
		byId[v.id] = v.chance
		rare += v.chance
	end
	local values: { number } = {}
	for _, look in AlbumLogic.LOOKS do
		table.insert(values, if look == "normal" then math.max(0, 1 - rare) else byId[look] or 0)
	end
	local h = AlbumLogic.hundredths(values)
	variantH = h
	return h
end

-- The variant row of an entry at L4: one item per look in LOOKS order with its chance; `id` only for
-- a look the player has caught (an uncaught look stays a "?" with no look or name).
function AlbumLogic.variantsOf(
	album: any,
	speciesId: string
): { { id: string?, h: number, comet: boolean?, great: boolean? } }
	local caught = AlbumLogic.caughtLooks(album, speciesId)
	local h = AlbumLogic.variantChances()
	local out: { { id: string?, h: number, comet: boolean?, great: boolean? } } = {}
	for i, look in AlbumLogic.LOOKS do
		table.insert(out, {
			id = if table.find(caught, look) then look else nil,
			h = h[i],
			comet = if AlbumLogic.COMET_LOOKS[look] then true else nil,
			great = if AlbumLogic.GREAT_LOOKS[look] then true else nil, -- rev 147: Great Ice only
		})
	end
	return out
end

-- The label under a look's swatch at L4: its chance in new blocks, or for a comet-only look its source
-- (rev 110: "Comets"; its chance per comet pet is on the species' comet line).
function AlbumLogic.lookLabel(look: string, h: number): string
	if AlbumLogic.COMET_LOOKS[look] then
		return UiText.bestiary.cometSource
	end
	-- rev 147: the Great Ice-only Radiant look shows its source, "Great Ice"
	if AlbumLogic.GREAT_LOOKS[look] then
		return UiText.bestiary.greatSource
	end
	return AlbumLogic.formatPct(h)
end

-- Milestones -----------------------------------------------------------------------------------------------

export type Milestone = {
	id: string, -- key in profile.milestones
	kind: string, -- "zone" (found in one zone) | "found" (found in all)
	biome: string?,
	at: number,
	bonus: number, -- income bonus (fraction) while claimed
	rush: number, -- Income Rush minutes granted once when claimed (0: none)
	coins: boolean, -- pays Coins (AlbumLogic.milestoneCoins)
}

-- Per zone at 5 / 10 / 15 found: +1 / +2 / +7 % income (Economy.ALBUM_BIOME_BONUS, they add up), the
-- 10 also Coins. Found in all (Economy.ALBUM_GLOBAL): 140 pays an Income Rush. Rev 151 (owner: the
-- Ember mechanic is removed): no milestone gives an Ember; found 30 / 60 / 90 / 120 and freed 100 /
-- 1,000 / 10,000 paid only one and are gone (a saved claim of them is ignored, `incomeBonus`).
AlbumLogic.MILESTONES = {} :: { Milestone }
do
	local ats: { number } = {}
	for at in Economy.ALBUM_BIOME_BONUS do
		table.insert(ats, at)
	end
	table.sort(ats)
	for _, b in Biomes.list do
		for _, at in ats do
			table.insert(AlbumLogic.MILESTONES, {
				id = `zone{at}:{b.id}`,
				kind = "zone",
				biome = b.id,
				at = at,
				bonus = Economy.ALBUM_BIOME_BONUS[at],
				rush = 0,
				coins = at == AlbumLogic.ZONE_REWARD_AT,
			})
		end
	end
	local globals: { number } = {}
	for at in Economy.ALBUM_GLOBAL do
		table.insert(globals, at)
	end
	table.sort(globals)
	for _, at in globals do
		local minutes = Economy.ALBUM_GLOBAL[at]
		assert(minutes > 0 and minutes <= 30, `Economy.ALBUM_GLOBAL[{at}] Income Rush minutes`)
		table.insert(
			AlbumLogic.MILESTONES,
			{ id = `found{at}`, kind = "found", biome = nil, at = at, bonus = 0, rush = minutes, coins = false }
		)
	end
end
AlbumLogic.byMilestone = {} :: { [string]: Milestone }
for _, m in AlbumLogic.MILESTONES do
	AlbumLogic.byMilestone[m.id] = m
end

-- How far the player is towards a milestone (same unit as `at`).
function AlbumLogic.progress(m: Milestone, profile: any, byBiome: { [string]: number }?): number
	if m.kind == "zone" then
		local counts = byBiome or AlbumLogic.foundByBiome(profile.album)
		return counts[m.biome :: string] or 0
	end
	return AlbumLogic.foundCount(profile.album)
end

local function claimed(profile: any, id: string): boolean
	local map = if type(profile) == "table" then profile.milestones else nil
	return type(map) == "table" and map[id] == true
end

-- Milestones reached and not claimed yet, in list order.
function AlbumLogic.due(profile: any): { Milestone }
	local byBiome = AlbumLogic.foundByBiome(profile.album)
	local found = AlbumLogic.foundCount(profile.album)
	local out: { Milestone } = {}
	for _, m in AlbumLogic.MILESTONES do
		if not claimed(profile, m.id) then
			local have = if m.kind == "zone" then byBiome[m.biome :: string] or 0 else found
			if have >= m.at then
				table.insert(out, m)
			end
		end
	end
	return out
end

-- Income bonus (fraction, 0.05 = +5 %) of the claimed milestones (Systems/Exhibit adds it to income).
function AlbumLogic.incomeBonus(milestones: any): number
	local bonus = 0
	if type(milestones) == "table" then
		for id, on in milestones do
			local m = AlbumLogic.byMilestone[id]
			if m and on == true then
				bonus += m.bonus
			end
		end
	end
	return bonus
end

-- The header's bonus text (§4 Bestiary): the milestones' income and, rev 90, research's part of the
-- player's Heat ("+3% income | Heat +10%", rev 107: a " | " between the parts); "" when neither
-- applies. One place for research's Heat.
function AlbumLogic.headerBonus(income: number?, level: any): string
	local parts: { string } = {}
	if type(income) == "number" and income > 0 then
		table.insert(parts, string.format(UiText.bestiary.bonus, tostring(math.round(income * 100))))
	end
	local heat = HeatLogic.researchLine(level)
	if heat ~= "" then
		table.insert(parts, heat)
	end
	return table.concat(parts, " | ")
end

-- Species per zone in the catalogue (what a zone milestone can reach; foundByBiome counts the same list).
local zoneTotals: { [string]: number }? = nil
function AlbumLogic.zoneTotals(): { [string]: number }
	if zoneTotals then
		return zoneTotals
	end
	local out: { [string]: number } = {}
	for _, sp in Pets.list do
		out[sp.biome] = (out[sp.biome] or 0) + 1
	end
	zoneTotals = out
	return out
end

-- The header's next milestone (§4 Bestiary: "the bar, the bonus and the next milestone"; ALB-01-AC8; G2
-- judge 2026-12-10: no capture showed it). From the view's `milestones` (AlbumLogic.view: id, kind, biome,
-- at, have, done): the one not claimed yet, still ahead (have < at) and reachable (a zone has that many
-- species) with the fewest species to go; ties keep the list order (zone order, then 5 / 10 / 15, then the
-- found-in-all ones). nil when none is left.
function AlbumLogic.nextMilestone(milestones: any): { [string]: any }?
	if type(milestones) ~= "table" then
		return nil
	end
	local totals = AlbumLogic.zoneTotals()
	local best: { [string]: any }? = nil
	local bestLeft = math.huge
	for _, m in milestones do
		if type(m) ~= "table" or m.done == true then
			continue
		end
		local at, have = tonumber(m.at), tonumber(m.have) or 0
		if not at or have >= at then
			continue
		end
		local reach = if m.kind == "zone" then totals[m.biome] or 0 else AlbumLogic.TOTAL
		if at > reach then
			continue
		end
		local left = at - have
		if left < bestLeft then
			best, bestLeft = m, left
		end
	end
	return best
end

-- The header line for a milestone from `nextMilestone` ("" for nil): "Next: Birch Backwater 7 / 10, +3%
-- income" or "Next: 18 / 140 found, Income x2 for 15 min".
function AlbumLogic.nextLine(m: any): string
	if type(m) ~= "table" then
		return ""
	end
	local T = UiText.bestiary
	local at, have = tonumber(m.at) or 0, tonumber(m.have) or 0
	if m.kind == "zone" then
		local b = if type(m.biome) == "string" then Biomes.byId[m.biome] else nil
		local pct = tostring(math.round((tonumber(m.bonus) or 0) * 100))
		return string.format(T.nextZone, if b then b.name else "?", have, at, pct)
	end
	return string.format(T.nextFound, have, at, tonumber(m.rush) or 0)
end

-- Coins a milestone pays: milestoneIncomeSeconds of the player's exhibit income, at least
-- milestoneMinBase x its zone's base income; 0 for milestones without Coins.
function AlbumLogic.milestoneCoins(m: Milestone, incomePerSecond: number): number
	if not m.coins then
		return 0
	end
	local base = if m.biome then Biomes.get(m.biome).rules.income else 1
	local fromIncome = if incomePerSecond == incomePerSecond and incomePerSecond > 0
		then incomePerSecond * DATA.milestoneIncomeSeconds
		else 0
	return math.floor(math.min(math.max(fromIncome, DATA.milestoneMinBase * base), Economy.MAX_COINS))
end

-- The view (what the client receives) -------------------------------------------------------------------

-- The chance line of a species in its zone: its row of the zone's full table (every new block). RAR-01
-- (R35, §3 Rare rest): a Legendary-or-rarer species' line also carries its tier's rest (`rest`, "at
-- most 1 per zone every 30-60 min"); the number stays the open-window chance, so the table still sums
-- to 100.00 %.
local function chanceOf(sp: Pets.Species): { [string]: any }
	local c = AlbumLogic.chanceTable(sp.biome)[sp.id]
	return {
		zone = sp.biome,
		name = Biomes.get(sp.biome).name,
		h = if c then c.h else 0,
		tiny = if c then c.tiny else nil,
		rest = RareLogic.restText(sp.rarity),
	}
end

-- Every species' chance in a comet of a zone (rev 110): the zone's comet class (CometLogic.classFor)
-- with the comet odds (IceLogic.cometOdds, no tier resting), whole hundredths adding up to SCALE.
-- Config only, computed once per zone; a species no comet of the zone holds is absent.
local cometTables: { [string]: { [string]: Chance } } = {}
function AlbumLogic.cometChanceTable(biomeId: string): { [string]: Chance }
	local cached = cometTables[biomeId]
	if cached then
		return cached
	end
	local out: { [string]: Chance } = {}
	local cls = CometLogic.classFor(biomeId)
	if cls then
		local odds = IceLogic.cometOdds(biomeId, cls)
		local list: { Pets.Species } = {}
		for spId, p in odds do
			if p > 0 then
				table.insert(list, Pets.byId[spId])
			end
		end
		table.sort(list, function(a: Pets.Species, b: Pets.Species): boolean
			return a.number < b.number
		end)
		local values: { number } = {}
		for _, sp in list do
			table.insert(values, odds[sp.id])
		end
		local h = AlbumLogic.hundredths(values)
		for i, sp in list do
			out[sp.id] = { h = h[i], tiny = if h[i] == 0 then true else nil }
		end
	end
	cometTables[biomeId] = out
	return out
end

-- RareRest applies the comet roll without an area. Inner-only species
-- therefore cannot keep a comet slot, even when their tier is eligible.
local function cometEntry(sp: Pets.Species): Chance?
	if SpeciesConditions.areaOf(sp) then
		return nil
	end
	return AlbumLogic.cometChanceTable(sp.biome)[sp.id]
end

-- The comet chance item of a species (rev 110), nil when no comet of its zone holds it. `level`: the
-- research level (L4 adds the Starfall chance per comet pet).
local function cometChanceOf(sp: Pets.Species, level: number): { [string]: any }?
	local c = cometEntry(sp)
	if not c then
		return nil
	end
	local cometLook: number? = nil
	if level >= AlbumLogic.MAX_LEVEL then
		for _, v in Economy.COMET_VARIANTS do
			cometLook = math.round(v.chance * AlbumLogic.SCALE)
			break
		end
	end
	return {
		zone = sp.biome,
		name = Biomes.get(sp.biome).name,
		h = c.h,
		tiny = c.tiny,
		rest = RareLogic.restText(sp.rarity),
		comet = true,
		cometLook = cometLook, -- hundredths of comet pets that are Starfall (L4); never a look id
	}
end

-- Every species' chance in a Great Ice reward (rev 147, SCAR-06): GreatIceLogic.speciesOdds (the Scar's
-- Core pool from Legendary up, species equally likely within a tier, the inner-only species included),
-- whole hundredths adding up to SCALE. Config only, computed once.
local greatTable: { [string]: Chance }? = nil
function AlbumLogic.greatChanceTable(): { [string]: Chance }
	local cached = greatTable
	if cached then
		return cached
	end
	local odds = GreatIceLogic.speciesOdds()
	local list: { Pets.Species } = {}
	for spId, p in odds do
		local sp = Pets.byId[spId]
		if sp and p > 0 then
			table.insert(list, sp)
		end
	end
	table.sort(list, function(a: Pets.Species, b: Pets.Species): boolean
		return a.number < b.number
	end)
	local values: { number } = {}
	for _, sp in list do
		table.insert(values, odds[sp.id])
	end
	local h = AlbumLogic.hundredths(values)
	local out: { [string]: Chance } = {}
	for i, sp in list do
		out[sp.id] = { h = h[i], tiny = if h[i] == 0 then true else nil }
	end
	greatTable = out
	return out
end

-- The Great Ice chance item of a species (rev 147), nil when no Great Ice reward holds it (below
-- Legendary, or another zone's). No rest: the Great Ice is exempt from R35.
local function greatChanceOf(sp: Pets.Species): { [string]: any }?
	local c = AlbumLogic.greatChanceTable()[sp.id]
	if not c then
		return nil
	end
	return {
		zone = sp.biome,
		name = Biomes.get(sp.biome).name,
		h = c.h,
		tiny = c.tiny,
		great = true,
	}
end

-- The "when it appears" line of an entry's `cond` (rev 81, in the owner's words): "Any time",
-- "Night only", "Day only", "Aurora Night only" (joined with ". " if a species ever has two); rev 148
-- (R25 area): "Heartwood only" (rev 147 R46 names the Radiant Scar's inner part).
function AlbumLogic.whenText(cond: any): string
	local T = UiText.bestiary
	if type(cond) ~= "table" or (cond.time == nil and cond.weather == nil and cond.area == nil) then
		return T.anyTime
	end
	local parts: { string } = {}
	if type(cond.area) == "string" then
		table.insert(parts, T.areaOnly[cond.area] or string.format(T.weatherOnly, cond.area))
	end
	if cond.time == "day" then
		table.insert(parts, T.dayOnly)
	elseif cond.time == "night" then
		table.insert(parts, T.nightOnly)
	end
	if type(cond.weather) == "table" and #cond.weather > 0 then
		local names: { string } = {}
		for _, id in cond.weather do
			local w = UiText.weather[id]
			table.insert(names, if w then w.name else tostring(id))
		end
		table.insert(parts, string.format(T.weatherOnly, table.concat(names, ", ")))
	end
	return if #parts > 0 then table.concat(parts, ". ") else T.anyTime
end

-- When the chance of a species with conditions holds, in the fewest words (UiText.bestiary.chanceWhen:
-- "at night", "by day", "during Aurora Night"); "" for an unconditioned one. The shares of
-- `chanceTable` hold while the species' conditions hold (R25).
function AlbumLogic.chanceWhen(cond: any): string
	local W = UiText.bestiary.chanceWhen
	if type(cond) ~= "table" then
		return ""
	end
	local parts: { string } = {}
	if type(cond.area) == "string" and UiText.bestiary.chanceWhere[cond.area] then
		table.insert(parts, UiText.bestiary.chanceWhere[cond.area]) -- rev 148: "in the Heartwood"
	end
	if cond.time == "night" then
		table.insert(parts, W.night)
	elseif cond.time == "day" then
		table.insert(parts, W.day)
	end
	if type(cond.weather) == "table" and #cond.weather > 0 then
		local names: { string } = {}
		for _, id in cond.weather do
			local w = UiText.weather[id]
			table.insert(names, if w then w.name else tostring(id))
		end
		table.insert(parts, string.format(W.weather, table.concat(names, " or ")))
	end
	return table.concat(parts, " ")
end

-- An entry's chance line (rev 81): "19.35% of new blocks in Pine Woods", with its condition when the
-- species has one ("... at night"). `cond` is the entry's own `cond`, which every level reveals before
-- the chance, so the words add nothing the entry does not already show. Then the rest of a
-- Legendary-or-rarer tier after a comma (RAR-01-AC6). Rev 110: a comet item (`comet`) reads "<pct> of
-- comets in <zone>", then the condition and the rest (comets obey both), then at L4 "Starfall <pct>"
-- (`cometLook`). Integration 4: one function (the rev 110 copy without `cond` was merged into this one).
function AlbumLogic.chanceLine(c: any, cond: any?): string
	local T = UiText.bestiary
	local h = if type(c) == "table" then tonumber(c.h) or 0 else 0
	local tiny = type(c) == "table" and c.tiny == true
	local name = if type(c) == "table" then tostring(c.name) else "?"
	local comet = type(c) == "table" and c.comet == true
	-- rev 147: a Great Ice item reads "<pct> of Great Ice" (no zone: the event is the Scar's)
	if type(c) == "table" and c.great == true then
		local great = string.format(T.greatChance, AlbumLogic.formatPct(h, tiny))
		local whenGreat = AlbumLogic.chanceWhen(cond)
		return if whenGreat ~= "" then `{great} {whenGreat}` else great
	end
	local line = string.format(if comet then T.cometChance else T.chance, AlbumLogic.formatPct(h, tiny), name)
	local when = AlbumLogic.chanceWhen(cond)
	if when ~= "" then
		line = `{line} {when}`
	end
	if type(c) == "table" and type(c.rest) == "string" then
		line ..= ", " .. c.rest
	end
	if comet and type(c.cometLook) == "number" then
		line ..= ", " .. string.format(T.starfallChance, AlbumLogic.formatPct(c.cometLook))
	end
	return line
end

-- When a species appears (R25): `time`, `weather` and (rev 148) `area`, all nil (an empty table) when
-- unconditioned.
local function conditionsOf(sp: Pets.Species): { [string]: any }
	local c = sp.conditions
	if not (c and SpeciesConditions.conditioned(sp)) then
		return {}
	end
	return {
		time = c.time,
		weather = if c.weather and #c.weather > 0 then table.clone(c.weather) else nil,
		area = c.area,
	}
end

export type ViewOptions = {
	income: number?, -- the player's exhibit income per second (milestone Coins preview)
}

-- One entry of the view at `level` (rev 81, REVEAL). Found: n, id, name, rarity, dex (rev 42), owned,
-- looks (caught), best (QLT-02), desc (the look detail), zones, cond (empty table = any time), chance
-- (per zone), abilities, and from L4 variants. Unfound: `{ n = number }`, plus what the level reveals
-- (sil = true, zones, cond, chance, abilities, variants without looks).
function AlbumLogic.entry(album: any, n: number, level: number, owned: { [string]: number }?): { [string]: any }
	local id = Pets.NUMBERED[n]
	local sp = Pets.byId[id]
	local isFound = AlbumLogic.isDiscovered(album, id)
	local show = AlbumLogic.reveals(level, isFound)
	local e: { [string]: any } = { n = n }
	if isFound then
		e.id = id
		e.best = if SparkLogic.isGrade(album[id].b) then album[id].b else nil
	end
	if show.sil then
		e.sil = true
	end
	if show.name then
		e.name = sp.name
	end
	if show.rarity then
		e.rarity = sp.rarity
	end
	if show.dex then
		e.dex = sp.dex
		e.lore = sp.lore
	end
	if show.owned then
		e.owned = if owned then owned[id] or 0 else 0
	end
	if show.looks then
		e.looks = AlbumLogic.caughtLooks(album, id)
	end
	if show.desc then
		e.desc = sp.feature
	end
	if show.zones then
		e.zones = { { id = sp.biome, name = Biomes.get(sp.biome).name } }
	end
	if show.cond then
		e.cond = conditionsOf(sp)
	end
	if show.chance then
		e.chance = { chanceOf(sp) }
		local comet = cometChanceOf(sp, level)
		if comet then
			table.insert(e.chance, comet)
		end
		local great = greatChanceOf(sp)
		if great then
			table.insert(e.chance, great)
		end
	end
	if show.abilities then
		e.abilities = AlbumLogic.abilities(id)
	end
	if show.variants then
		e.variants = AlbumLogic.variantsOf(album, id)
	end
	return e
end

-- What the Bestiary shows (§4, AC4, AC5; rev 81 for what research reveals): one entry per number
-- (AlbumLogic.entry), the header counts and milestones.
function AlbumLogic.view(profile: any, options: ViewOptions?): { [string]: any }
	local album = if type(profile.album) == "table" then profile.album else {}
	local level = AlbumLogic.level(profile)
	local owned = AlbumLogic.ownedCounts(profile.pets)
	local byBiome = AlbumLogic.foundByBiome(album)
	local found = AlbumLogic.foundCount(album)
	local entries: { { [string]: any } } = table.create(AlbumLogic.TOTAL)
	for n in Pets.NUMBERED do
		local entry = AlbumLogic.entry(album, n, level, owned)
		if entry.id then
			local sp = Pets.byId[entry.id]
			entry.records =
				Mastery.view(profile, sp.id, cometEntry(sp) ~= nil, AlbumLogic.greatChanceTable()[sp.id] ~= nil)
		end
		entries[n] = entry
	end
	local income = if options and options.income then options.income else 0
	local milestones: { { [string]: any } } = {}
	for _, m in AlbumLogic.MILESTONES do
		local have = AlbumLogic.progress(m, profile, byBiome)
		table.insert(milestones, {
			id = m.id,
			kind = m.kind,
			biome = m.biome,
			at = m.at,
			have = have,
			done = claimed(profile, m.id),
			bonus = m.bonus,
			rush = m.rush,
			coins = AlbumLogic.milestoneCoins(m, income),
		})
	end
	return {
		level = level,
		maxLevel = AlbumLogic.MAX_LEVEL,
		found = found,
		total = AlbumLogic.TOTAL,
		bonus = AlbumLogic.incomeBonus(profile.milestones),
		entries = entries,
		milestones = milestones,
	}
end

return AlbumLogic
