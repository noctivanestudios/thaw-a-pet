--!strict
-- Achievement catalogue (GAME_SPEC R28, R23, §3 Achievements, secrets and style, §4 Achievements; spec
-- rev 111; ZON-03 zone rows, ACH-01 general rows; content design/ACHIEVEMENTS.md). Replaces the rev 39
-- Field Notes: the 36 notes keep their ids, rules and Coins (`reward = COINS`).
--
-- Replicated: zone and general rows only. The secrets (14 ids, 12 built) live server-only
-- (ServerScriptService/Server/Secrets/Catalogue). Names and how-to lines are UiText.achievements;
-- a title tier's how-to is its title's (UiText.titleHow).
--
-- Model: a row has a stable id (saved; never rename or reuse one), a scope (`zone` with its zone,
-- `general`, `secret`) and 1-6 tiers done in order, each with one rule and one reward. Rules
-- (Logic/AchievementLogic):
--   event kinds (counted from server events; `n` events, default 1; `inZone`: the block or the catch
--   was in the row's zone):
--     catch        any catch
--     thaw         a caught pet's block was of one of `classes`
--     rarity       a catch of `rarity` or rarer
--     spark        a catch with Spark `grade` (1..9 = F..S+) or better
--     variant      a Frost, Golden or Crystal catch
--     nightSpecies a catch of a night species (Config/Pets conditions time "night")
--     twist        a catch of a species with Config/Pets `twist` = `value`
--     archetype    a catch of a species of catch archetype `value`
--     condSpecies  a catch of a species whose R25 conditions name `value` (a weather id or a time)
--     evolve       an evolution whose result has `stars` or more
--     night        a catch at night
--     shell, warm, rite, slick   a catch whose event carries that flag
--     mode         a catch whose crack was made in power mode `value` (R43; OVH-02 sets it)
--     calm         a catch whose attempt's peak overheat stayed under half (R42; OVH-01 sets it)
--     overdrive    an "overdrive" event (rev 106: a crack whose last layer burst in Overdrive)
--     ray          a "ray" event (a Sun Gate ray lit; Systems/Seams)
--   state kinds (a saved quantity that never goes down, checked after events and on load):
--     show         pets on show at once at least `n`
--     found        species of `zone` (default the row's) discovered at least `n`
--     foundSet     every species in `species` discovered
--     stat         `value` at least `n`: followSlots, research (Bestiary level), huddles (complete
--                  huddles). Spec rev 168: dailyClaims went with the daily reward
--   title          the tier is done exactly when the profile owns title `value`; the title's rule in
--                  Config/Titles is the rule (R23). Not saved in `achievements`.
-- Rewards: COINS (the 36 carried notes only: EconomyData notes.share of the next zone's unlock price,
-- AchievementLogic.coins), beam(id), decor(id), title(id), boost(minutes) (Income Rush,
-- boosts.incomeUntil). Rev 151 (owner: the Ember mechanic is removed): the 9 rows that gave an Ember
-- (each zone's found12 and gen.research) give Income Rush instead (FOUND_RUSH, RESEARCH_RUSH).
--
-- `needs`: a MECHANICS key. A row whose mechanic is not built is not listed and never progresses; the
-- feature that builds it flips its flag here in the same change. Title tiers follow Titles.LIVE.

local Biomes = require(script.Parent.Biomes)
local IceClasses = require(script.Parent.IceClasses)
local Pets = require(script.Parent.Pets)
local Rarities = require(script.Parent.Rarities)
local Style = require(script.Parent.Style)
local Titles = require(script.Parent.Titles)
local UiText = require(script.Parent.UiText)

export type Scope = "zone" | "general" | "secret"

export type Rule = {
	kind: string,
	n: number, -- events needed, or the threshold of a state kind (1 for a one-off goal)
	inZone: boolean,
	classes: { string }?, -- thaw: Config/IceClasses ids
	rarity: string?, -- rarity: the lowest Config/Rarities id that counts
	grade: number?, -- spark: the lowest grade that counts (6 = B, 7 = A, 8 = S)
	stars: number?, -- evolve: the result's stars at least
	value: string?, -- twist, archetype, condSpecies, mode, stat key or title id
	zone: string?, -- found: the zone whose species count (default the row's zone)
	species: { string }?, -- foundSet
}

export type RewardKind = "coins" | "beam" | "decor" | "title" | "boost"

export type Reward = {
	kind: RewardKind,
	id: string?, -- beam look, decor item or title id
	minutes: number?, -- boost: Income Rush minutes
}

export type Tier = { rule: Rule, reward: Reward }

export type Achievement = {
	id: string, -- at most 40 characters
	scope: Scope,
	zone: string?, -- zone rows: Config/Biomes id
	order: number, -- place in its list (zone: within the zone; general: within the general list)
	tiers: { Tier },
	secret: boolean, -- a general row shown as "?" until done (its titles are secret)
	needs: string?, -- a MECHANICS key
	-- zone rows: a later zone that must be unlocked first (rev 117: pine.od needs Overdrive, which opens
	-- with the Forge, rev 109); until then the row is a "??????" place in its zone and counts nothing
	after: string?,
}

local Achievements = {}

Achievements.MAX_ID = 40
Achievements.MAX_TIERS = 6

-- Mechanics rows wait for. A key is true once its feature is built (that feature flips it).
Achievements.MECHANICS = {
	dig = true, -- ZON-02 Digger runners (Config/Pets twist "dig")
	shell = true, -- ZON-05 Coral shell blocks (Systems/Seams catch flag)
	-- forge.overdrive: the "overdrive" event (rev 106: a crack whose last layer burst in Overdrive). Live
	-- since Integration 4: OVH-01 (part A) calls Systems/Power.burst from Systems/Overheat.cracked
	overdrive = true,
	warm = true, -- ZON-06 Forge warm vents (Systems/Vents catch flag)
	slide = true, -- ZON-08 Slider runners (Config/Pets twist "slide")
	slick = true, -- ZON-08 Polar slick ice (Systems/Catch catch flag)
	rite = true, -- ZON-09 rite seams (Systems/Seams catch flag)
	ray = true, -- ZON-09 Sun Gate (Systems/Seams ray event)
	overheat = false, -- OVH-01 overheat meter: the catch event's `peak` (amber.calm)
	modes = false, -- OVH-02 power modes Low / Normal / Overdrive: the catch event's `mode` (amber.low, pine.od)
	huddles = true, -- HDL-01 huddles (gen.huddle; Systems/Bonuses marks completions)
	secrets = Titles.LIVE.secrets,
} :: { [string]: boolean }

-- Rule kinds counted from server events, and the state kinds checked against the profile.
Achievements.EVENT_KINDS = {
	catch = true,
	thaw = true,
	rarity = true,
	spark = true,
	variant = true,
	nightSpecies = true,
	twist = true,
	archetype = true,
	condSpecies = true,
	evolve = true,
	night = true,
	shell = true,
	warm = true,
	rite = true,
	slick = true,
	mode = true,
	calm = true,
	overdrive = true,
	ray = true,
} :: { [string]: boolean }
Achievements.STATE_KINDS = { show = true, found = true, foundSet = true, stat = true } :: { [string]: boolean }
Achievements.STATS = { followSlots = true, research = true, huddles = true } :: { [string]: boolean }
Achievements.MODES = { low = true, normal = true, overdrive = true } :: { [string]: boolean }

-- The calm rule's limit: the attempt's peak overheat under this share of the meter (R42: under half).
Achievements.CALM_BELOW = 0.5

-- Constructors ---------------------------------------------------------------------------------------

local function R(kind: string, opts: { [string]: any }?): Rule
	local o: { [string]: any } = opts or {}
	return {
		kind = kind,
		n = o.n or 1,
		inZone = o.inZone == true,
		classes = o.classes,
		rarity = o.rarity,
		grade = o.grade,
		stars = o.stars,
		value = o.value,
		zone = o.zone,
		species = o.species,
	}
end

local COINS: Reward = { kind = "coins" }
local function beam(id: string): Reward
	return { kind = "beam", id = id }
end
local function decor(id: string): Reward
	return { kind = "decor", id = id }
end
local function boost(minutes: number): Reward
	return { kind = "boost", minutes = minutes }
end
-- Rev 151 (owner: Embers removed): the Income Rush minutes that replace the Ember of each zone's
-- found12 row and of gen.research (the three rev 111 grants give 10 and 15).
Achievements.FOUND_RUSH = 10
Achievements.RESEARCH_RUSH = 15

type ZoneEntry = { id: string, zone: string, rule: Rule, reward: Reward, needs: string?, after: string? }
type GeneralEntry = {
	id: string,
	titles: { string }?, -- title tiers, in order
	rule: Rule?, -- or one non-title tier
	reward: Reward?,
	secret: boolean?,
	needs: string?,
}

local zoneEntries: { ZoneEntry } = {}
local function Z(e: ZoneEntry)
	table.insert(zoneEntries, e)
end

-- Zone achievements (61) ------------------------------------------------------------------------------
-- In zone order; within a zone the carried Field Notes first in their old order, then the new rows.

-- 1 Birch Backwater (6)
Z({ id = "birch.catch5", zone = "birch", rule = R("catch", { n = 5, inZone = true }), reward = COINS })
Z({ id = "birch.medium", zone = "birch", rule = R("thaw", { classes = { "medium" } }), reward = COINS })
Z({ id = "birch.sparkB", zone = "birch", rule = R("spark", { grade = 6 }), reward = COINS })
Z({ id = "birch.show4", zone = "birch", rule = R("show", { n = 4 }), reward = decor("birchStump") })
Z({ id = "birch.night", zone = "birch", rule = R("night", { inZone = true }), reward = beam("birchDawn") })
Z({ id = "birch.found12", zone = "birch", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 2 Amber Quarry (7)
Z({ id = "amber.dig", zone = "amber", rule = R("twist", { value = "dig" }), reward = COINS, needs = "dig" })
Z({ id = "amber.large", zone = "amber", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({ id = "amber.star2", zone = "amber", rule = R("evolve", { stars = 2 }), reward = COINS })
Z({
	id = "amber.titan",
	zone = "amber",
	rule = R("thaw", { classes = { "titan" }, inZone = true }),
	reward = decor("amberGeode"),
})
Z({
	id = "amber.calm",
	zone = "amber",
	rule = R("calm", { n = 5, inZone = true }),
	reward = beam("honeyGlow"),
	needs = "overheat",
})
Z({ id = "amber.low", zone = "amber", rule = R("mode", { value = "low" }), reward = beam("dustDevil"), needs = "modes" })
Z({ id = "amber.found12", zone = "amber", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 3 Coral Tide (7)
Z({ id = "coral.shell", zone = "coral", rule = R("shell"), reward = COINS, needs = "shell" })
Z({ id = "coral.vanish", zone = "coral", rule = R("archetype", { value = "phantom" }), reward = COINS })
Z({ id = "coral.large", zone = "coral", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({
	id = "coral.rare3",
	zone = "coral",
	rule = R("rarity", { rarity = "rare", n = 3, inZone = true }),
	reward = COINS,
})
Z({ id = "coral.shell5", zone = "coral", rule = R("shell", { n = 5 }), reward = decor("shellPile"), needs = "shell" })
Z({
	id = "coral.titan",
	zone = "coral",
	rule = R("thaw", { classes = { "titan" }, inZone = true }),
	reward = beam("lagoon"),
})
Z({ id = "coral.found12", zone = "coral", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 4 Pine Gorge (7)
Z({ id = "pine.night", zone = "pine", rule = R("nightSpecies"), reward = COINS })
Z({ id = "pine.large", zone = "pine", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({ id = "pine.sparkA", zone = "pine", rule = R("spark", { grade = 7 }), reward = COINS })
Z({ id = "pine.catch25", zone = "pine", rule = R("catch", { n = 25, inZone = true }), reward = COINS })
Z({
	id = "pine.od",
	zone = "pine",
	rule = R("mode", { value = "overdrive", inZone = true }),
	reward = beam("moonbeam"),
	needs = "modes",
	after = "forge", -- rev 117: Overdrive opens with the Forge (rev 109), so the row does too
})
Z({
	id = "pine.nightAll",
	zone = "pine",
	-- rev 148: the Will-o'-Wisp is the fifth night species (earned rows stay earned: AchievementLogic.isDone)
	rule = R("foundSet", { species = { "pine_bat", "night_moth", "moon_owl", "midnight_puma", "will_o_wisp" } }),
	reward = decor("pineLantern"),
})
Z({ id = "pine.found12", zone = "pine", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 5 Obsidian Forge (8)
Z({ id = "forge.overdrive", zone = "forge", rule = R("overdrive"), reward = COINS, needs = "overdrive" })
Z({ id = "forge.warm", zone = "forge", rule = R("warm"), reward = COINS, needs = "warm" })
Z({ id = "forge.large", zone = "forge", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({ id = "forge.epic", zone = "forge", rule = R("rarity", { rarity = "epic", inZone = true }), reward = COINS })
Z({ id = "forge.catch40", zone = "forge", rule = R("catch", { n = 40, inZone = true }), reward = COINS })
Z({ id = "forge.warm5", zone = "forge", rule = R("warm", { n = 5 }), reward = decor("littleAnvil"), needs = "warm" })
Z({
	id = "forge.core",
	zone = "forge",
	rule = R("thaw", { classes = { "core" }, inZone = true }),
	reward = beam("moltenGold"),
})
Z({ id = "forge.found12", zone = "forge", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 6 Mushroom Grotto (8)
Z({ id = "grotto.large", zone = "grotto", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({
	id = "grotto.epic2",
	zone = "grotto",
	rule = R("rarity", { rarity = "epic", n = 2, inZone = true }),
	reward = COINS,
})
Z({ id = "grotto.variant", zone = "grotto", rule = R("variant", { inZone = true }), reward = COINS })
Z({ id = "grotto.catch50", zone = "grotto", rule = R("catch", { n = 50, inZone = true }), reward = COINS })
Z({ id = "grotto.star3", zone = "grotto", rule = R("evolve", { stars = 3 }), reward = COINS })
Z({
	id = "grotto.legend",
	zone = "grotto",
	rule = R("rarity", { rarity = "legendary", inZone = true }),
	reward = decor("mushroomTrio"),
})
Z({
	id = "grotto.core",
	zone = "grotto",
	rule = R("thaw", { classes = { "core" }, inZone = true }),
	reward = beam("sporeGlow"),
})
Z({ id = "grotto.found12", zone = "grotto", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 7 Polar Observatory (9)
Z({ id = "polar.slide", zone = "polar", rule = R("twist", { value = "slide" }), reward = COINS, needs = "slide" })
Z({ id = "polar.slick", zone = "polar", rule = R("slick"), reward = COINS, needs = "slick" })
Z({ id = "polar.large", zone = "polar", rule = R("thaw", { classes = { "large" }, inZone = true }), reward = COINS })
Z({
	id = "polar.epic3",
	zone = "polar",
	rule = R("rarity", { rarity = "epic", n = 3, inZone = true }),
	reward = COINS,
})
Z({ id = "polar.night", zone = "polar", rule = R("night", { inZone = true }), reward = COINS })
Z({ id = "polar.catch60", zone = "polar", rule = R("catch", { n = 60, inZone = true }), reward = COINS })
Z({
	id = "polar.aurora",
	zone = "polar",
	rule = R("condSpecies", { value = "aurora" }),
	reward = decor("starScope"),
})
Z({
	id = "polar.titan",
	zone = "polar",
	rule = R("thaw", { classes = { "titan" }, inZone = true }),
	reward = beam("starlight"),
})
Z({ id = "polar.found12", zone = "polar", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })
-- 8 Sanctuary of the First Thaw (9)
Z({ id = "sanctum.rite", zone = "sanctum", rule = R("rite", { inZone = true }), reward = COINS, needs = "rite" })
Z({
	id = "sanctum.legendary",
	zone = "sanctum",
	rule = R("rarity", { rarity = "legendary", inZone = true }),
	reward = COINS,
})
Z({ id = "sanctum.sparkS", zone = "sanctum", rule = R("spark", { grade = 8 }), reward = COINS })
Z({
	id = "sanctum.large5",
	zone = "sanctum",
	rule = R("thaw", { classes = { "large" }, n = 5, inZone = true }),
	reward = COINS,
})
Z({ id = "sanctum.catch80", zone = "sanctum", rule = R("catch", { n = 80, inZone = true }), reward = COINS })
Z({ id = "sanctum.ray", zone = "sanctum", rule = R("ray"), reward = COINS, needs = "ray" })
Z({
	id = "sanctum.rite5",
	zone = "sanctum",
	rule = R("rite", { n = 5, inZone = true }),
	reward = decor("sundial"),
	needs = "rite",
})
Z({
	id = "sanctum.core",
	zone = "sanctum",
	rule = R("thaw", { classes = { "core" }, inZone = true }),
	reward = beam("sunriseHalo"),
})
Z({ id = "sanctum.found12", zone = "sanctum", rule = R("found", { n = 12 }), reward = boost(Achievements.FOUND_RUSH) })

-- General achievements (25 rows, 54 tiers) -------------------------------------------------------------
-- Rows 1-20 carry the 46 rev 46 titles and rev 110's Starstruck (rule = the title's rule), 21-24 are
-- single tiers, 25 the two secret-finding titles. `secret`: the row is a "?" until done. Spec rev 168:
-- Week of Thaws (was row 21) is removed with the daily reward; it was 26 rows and 55 tiers.

local generalEntries: { GeneralEntry } = {
	{
		id = "gen.freed",
		titles = { "firstThaw", "thawApprentice", "iceBreaker", "frostMelter", "glacierMover", "endlessSpring" },
	},
	{ id = "gen.rarity", titles = { "luckyFind", "epicEye", "legendSeeker", "mythHunter", "starCatcher" } },
	{ id = "gen.divine", titles = { "beyondTheIce" }, secret = true },
	{ id = "gen.looks", titles = { "frostbitten", "goldenTouch", "crystalClear", "prismKeeper" } },
	{ id = "gen.zones", titles = { "explorer", "trailblazer", "worldThawer" } },
	{ id = "gen.species", titles = { "naturalist", "fieldScholar", "livingAtlas" } },
	{ id = "gen.albums", titles = { "albumKeeper", "grandCurator", "sunkeeper" } },
	{ id = "gen.evolve", titles = { "evolver", "fiveStar" } },
	{ id = "gen.heater", titles = { "warmedUp", "heatSeeker", "furnaceHeart", "livingSun" } },
	{ id = "gen.trades", titles = { "fairTrader", "marketRegular" } },
	-- COR-02 (spec rev 147): Core Warden (100) is the row's third tier, the Core Ice counter's long goal
	{ id = "gen.cores", titles = { "coreBreaker", "coreCrew", "coreWarden" } },
	-- rev 110 Starstruck (a Starfall pet, comets only) is the row's third tier (Integration 4;
	-- ACHIEVEMENTS.md row 12 reserved it): title tiers are done in any order, so it never waits for
	-- Comet Chaser
	{ id = "gen.comets", titles = { "stargazer", "cometChaser", "starstruck" } },
	{ id = "gen.helped", titles = { "helpingHand", "warmHands" } },
	{ id = "gen.snowfall", titles = { "snowAngel" } },
	{ id = "gen.warmFront", titles = { "meltwater" } },
	{ id = "gen.blizzard", titles = { "blizzardWalker" } },
	{ id = "gen.aurora", titles = { "nightLight" }, secret = true },
	{ id = "gen.brightEye", titles = { "brightEye" } },
	{ id = "gen.sparkScholar", titles = { "sparkScholar" } },
	{ id = "gen.pristine", titles = { "pristineFinder" }, secret = true },
	-- spec rev 168 (owner 2026-12-10: the daily reward is removed): "gen.daily" (Week of Thaws, 7 Daily
	-- claims) is gone; the id is never reused, and a saved done mark of it is dropped on load (repair)
	{ id = "gen.gallery", rule = R("show", { n = 10 }), reward = boost(10) },
	{ id = "gen.pack", rule = R("stat", { value = "followSlots", n = 5 }), reward = boost(15) },
	{ id = "gen.huddle", rule = R("stat", { value = "huddles", n = 1 }), reward = decor("petBed"), needs = "huddles" },
	{
		id = "gen.research",
		rule = R("stat", { value = "research", n = 4 }),
		reward = boost(Achievements.RESEARCH_RUSH),
	},
	{ id = "gen.secrets", titles = { "wanderer", "secretKeeper" } },
	{ id = "gen.fairy", titles = { "sheWasAFairy" }, secret = true },
}

-- Build and validate ---------------------------------------------------------------------------------

Achievements.zone = {} :: { Achievement } -- the 61 zone rows, zone order
Achievements.general = {} :: { Achievement } -- the 25 general rows (spec rev 168)
Achievements.list = {} :: { Achievement } -- zone rows, then general rows
Achievements.byId = {} :: { [string]: Achievement }
Achievements.byZone = {} :: { [string]: { Achievement } }
-- title id -> the general row and tier whose reward it is (the secret titles are in the server's
-- secret catalogue)
Achievements.byTitle = {} :: { [string]: { ach: Achievement, tier: number } }

local function check(rule: Rule, reward: Reward, where: string, scope: Scope)
	local k: string = rule.kind
	local known = Achievements.EVENT_KINDS[k] == true or Achievements.STATE_KINDS[k] == true or k == "title"
	assert(known, `Achievements: {where} unknown rule kind {k}`)
	assert(rule.n >= 1 and rule.n == math.floor(rule.n), `Achievements: {where} n`)
	if k == "thaw" then
		assert(rule.classes ~= nil and #rule.classes > 0, `Achievements: {where} classes`)
		for _, c in rule.classes :: { string } do
			assert(IceClasses.byId[c] ~= nil, `Achievements: {where} class {c}`)
		end
	elseif k == "rarity" then
		assert(rule.rarity ~= nil and Rarities.byId[rule.rarity] ~= nil, `Achievements: {where} rarity`)
	elseif k == "mode" then
		assert(rule.value ~= nil and Achievements.MODES[rule.value], `Achievements: {where} mode`)
	elseif k == "stat" then
		assert(rule.value ~= nil and Achievements.STATS[rule.value], `Achievements: {where} stat`)
	elseif k == "foundSet" then
		assert(rule.species ~= nil and #rule.species > 0, `Achievements: {where} species`)
		for _, sp in rule.species :: { string } do
			-- rev 159: a catalogue species, never a shelved one (Config/Pets.SHELVED: it could never be found)
			assert(Pets.listed(sp) ~= nil, `Achievements: {where} species {sp} (unknown or shelved)`)
		end
	elseif k == "title" then
		assert(rule.value ~= nil and Titles.byId[rule.value] ~= nil, `Achievements: {where} title`)
		assert(
			reward.kind == "title" and reward.id == rule.value,
			`Achievements: {where} a title tier rewards its title`
		)
	end
	local rk = reward.kind
	if rk == "coins" then
		-- Coins only on the carried Field Notes, which are all event rows (a load never pays Coins)
		assert(scope == "zone" and Achievements.EVENT_KINDS[k], `Achievements: {where} Coins only on zone event rows`)
	elseif rk == "beam" then
		assert(reward.id ~= nil and Style.lookById[reward.id] ~= nil, `Achievements: {where} beam look`)
	elseif rk == "decor" then
		assert(reward.id ~= nil and Style.itemById[reward.id] ~= nil, `Achievements: {where} decor item`)
	elseif rk == "title" then
		assert(k == "title", `Achievements: {where} a title is only the reward of its own tier`)
	elseif rk == "boost" then
		assert(reward.minutes ~= nil and reward.minutes > 0 and reward.minutes <= 30, `Achievements: {where} minutes`)
	else
		error(`Achievements: {where} reward kind {rk}`)
	end
end

local function add(a: Achievement)
	assert(Achievements.byId[a.id] == nil, `Achievements: duplicate id {a.id}`)
	assert(#a.id <= Achievements.MAX_ID, `Achievements: id {a.id} is longer than {Achievements.MAX_ID}`)
	assert(#a.tiers >= 1 and #a.tiers <= Achievements.MAX_TIERS, `Achievements: {a.id} tiers`)
	assert(a.needs == nil or Achievements.MECHANICS[a.needs] ~= nil, `Achievements: {a.id} unknown mechanic`)
	assert(type(UiText.achievements.names[a.id]) == "string", `Achievements: {a.id} needs UiText.achievements.names`)
	for i, tier in a.tiers do
		check(tier.rule, tier.reward, `{a.id} tier {i}`, a.scope)
		if tier.rule.kind ~= "title" then
			assert(
				type(UiText.achievements.how[a.id]) == "string",
				`Achievements: {a.id} needs UiText.achievements.how`
			)
		end
	end
	Achievements.byId[a.id] = a
	table.insert(Achievements.list, a)
end

for _, b in Biomes.list do
	Achievements.byZone[b.id] = {}
end
for _, e in zoneEntries do
	assert(Biomes.byId[e.zone] ~= nil, `Achievements: {e.id} zone {e.zone}`)
	assert(
		e.after == nil or (Biomes.byId[e.after] ~= nil and Biomes.byId[e.after].index > Biomes.byId[e.zone].index),
		`Achievements: {e.id} after {e.after} is not a later zone`
	)
	local rows = Achievements.byZone[e.zone]
	local a: Achievement = {
		id = e.id,
		scope = "zone",
		zone = e.zone,
		order = #rows + 1,
		tiers = { { rule = e.rule, reward = e.reward } },
		secret = false,
		needs = e.needs,
		after = e.after,
	}
	add(a)
	table.insert(rows, a)
	table.insert(Achievements.zone, a)
end
for i, e in generalEntries do
	local tiers: { Tier } = {}
	if e.titles then
		for _, titleId in e.titles do
			table.insert(tiers, {
				rule = R("title", { value = titleId }),
				reward = { kind = "title", id = titleId },
			})
		end
	else
		assert(e.rule ~= nil and e.reward ~= nil, `Achievements: {e.id} needs titles or a rule and a reward`)
		table.insert(tiers, { rule = e.rule :: Rule, reward = e.reward :: Reward })
	end
	local a: Achievement = {
		id = e.id,
		scope = "general",
		order = i,
		tiers = tiers,
		secret = e.secret == true,
		needs = e.needs,
	}
	add(a)
	table.insert(Achievements.general, a)
	for t, tier in tiers do
		if tier.reward.kind == "title" then
			local titleId = tier.reward.id :: string
			assert(Achievements.byTitle[titleId] == nil, `Achievements: title {titleId} rewards two tiers`)
			Achievements.byTitle[titleId] = { ach = a, tier = t }
		end
	end
end

-- The general rows' title tiers: a secret row's titles are secret, and no other row's are.
for _, a in Achievements.general do
	for _, tier in a.tiers do
		local t = if tier.rule.kind == "title" then Titles.byId[tier.rule.value :: string] else nil
		assert(t == nil or t.secret == a.secret, `Achievements: {a.id} secret flag and its titles`)
	end
end

return Achievements
