--!strict
-- Title catalogue (GAME_SPEC R23, §4 Titles; TTL-01, spec rev 46; rev 111: 50). Titles earned only by
-- server-checked rules (Logic/TitleLogic) over profile counters that never go down, so release,
-- trade and data repairs never take one away (the owned set in `profile.titles` is permanent too).
-- No title is sold or granted by a purchase: nothing in the purchase path writes `titles`.
-- Names and how-to lines are UI strings: UiText.titleName / UiText.titleHow, keyed by id.
--
-- Rule kinds (`rule.count` is the threshold; the quantity must reach it):
-- * fairyCatches: successful fairy chases only (no shared ice rewards or trades);
-- * freed: catches (`stats.freed`);
-- * rarity: catches at rarity tier `from` or rarer (`stats.byRarity`, keys rarity ids);
-- * variant: catches of variant `key` (`stats.byVariant`);
-- * zones: zones unlocked (`zones`);
-- * species: species discovered (`album[sp].d`);
-- * biomes: zones whose species are all discovered (15 a zone, 16 in the Grotto since spec rev 145;
--   the Sun Gate rays of R34);
-- * evolutions: evolutions done (`stats.fused`);
-- * star5: evolutions whose result has 5 stars (`stats.star5`, rev 46);
-- * heater: heater tier owned (`heater`; tiers are never lost);
-- * trades / cores / comets / helped: `stats.trades`, `stats.coresJoined`, `stats.comets`,
--   `stats.helped` (written by TRD-01, COR-01, SOC-02 and ZON-07 when they are built);
-- * weather: catches during weather `key` (`stats.weatherFreed`);
-- * gradeCatches: catches at Spark grade `from` or better (`stats.byGrade`, QLT-02);
-- * speciesBest: species whose best grade caught is `from` or better (`album[sp].b`, QLT-02);
-- * secrets: secrets found (`achievements.done` ids of the server's secret catalogue, "sec." ids;
--   rev 111, R28);
-- * secret: the secret `key` found (`achievements.done[key]`; rev 111: the two chain secrets).
--
-- Rev 111 (R23, R28): every title is the reward of one achievement tier (Config/Achievements, the
-- server's secret catalogue); the tier is done exactly when the title is owned. 50 titles.
--
-- `needs`: the system whose counter the title reads; while that system is not live (LIVE) an
-- unearned title of it stays out of Collection -> Titles, so the tab never asks for something the
-- game does not have yet. Secret titles are absent from the tab until earned.

local SecretLogic = require(script.Parent.Parent.Logic.SecretLogic)
local UiText = require(script.Parent.UiText)

export type Rule = { kind: string, from: number?, key: string?, count: number }

export type Title = {
	id: string, -- at most 40 characters (TitleEquip)
	name: string, -- UiText.titleName[id]
	color: Color3?,
	rarity: string, -- common .. legendary (Config/Rarities ids)
	kind: string, -- the group in the catalogue (one of the rule kinds' families)
	rule: Rule,
	how: string, -- UiText.titleHow[id]: how to earn it, also shown once earned
	secret: boolean, -- hidden until earned
	needs: string?, -- a LIVE key
}

local Titles = {}

Titles.MAX_ID = 40

-- Systems that are built (TTL-01: weather is; TRD-01: trades are; COR-01 Core Ice and ZON-07 co-thaw are;
-- comets are not yet).
-- The feature that builds a system sets its key to true.
Titles.LIVE = {
	trade = true, -- TRD-01 (face-to-face trades built)
	core = true, -- COR-01 (Core Ice built: Systems/CoreIce counts stats.coresJoined)
	comet = true, -- SOC-02 (comet blocks built, Spawns agent 2026-12-05)
	cothaw = true, -- ZON-07 (co-thaw built: Systems/CoThaw counts stats.helped)
	secrets = SecretLogic.ENABLED,
} :: { [string]: boolean }

-- Title rarities, lowest first (§4 Titles: Common..Legendary).
Titles.RARITIES = { "common", "uncommon", "rare", "epic", "legendary" }

type Entry = { color: Color3?, id: string, rarity: string, kind: string, rule: Rule, secret: boolean?, needs: string? }

local function r(kind: string, count: number, from: number?, key: string?): Rule
	return { kind = kind, count = count, from = from, key = key }
end

local ENTRIES: { Entry } = {
	-- pets freed
	{ id = "firstThaw", rarity = "common", kind = "freed", rule = r("freed", 1) },
	{ id = "thawApprentice", rarity = "common", kind = "freed", rule = r("freed", 25) },
	{ id = "iceBreaker", rarity = "uncommon", kind = "freed", rule = r("freed", 100) },
	{ id = "frostMelter", rarity = "rare", kind = "freed", rule = r("freed", 500) },
	{ id = "glacierMover", rarity = "epic", kind = "freed", rule = r("freed", 2500) },
	{ id = "endlessSpring", rarity = "legendary", kind = "freed", rule = r("freed", 10000) },
	-- rarities caught (tier `from` or rarer)
	{ id = "luckyFind", rarity = "uncommon", kind = "rarity", rule = r("rarity", 1, 3) },
	-- B68 D10 (the phone audit: "Epic Eye" was Rare's blue beside the Epic pet's purple): a title that
	-- names a pet rarity wears that rarity's colour (Titles.spec)
	{ id = "epicEye", rarity = "epic", kind = "rarity", rule = r("rarity", 1, 4) },
	{ id = "legendSeeker", rarity = "epic", kind = "rarity", rule = r("rarity", 1, 5) },
	{ id = "mythHunter", rarity = "epic", kind = "rarity", rule = r("rarity", 1, 6) },
	{ id = "starCatcher", rarity = "legendary", kind = "rarity", rule = r("rarity", 1, 7) },
	{ id = "beyondTheIce", rarity = "legendary", kind = "rarity", rule = r("rarity", 1, 9), secret = true },
	-- variants caught
	{ id = "frostbitten", rarity = "uncommon", kind = "variant", rule = r("variant", 1, nil, "frost") },
	{ id = "goldenTouch", rarity = "rare", kind = "variant", rule = r("variant", 1, nil, "golden") },
	{ id = "crystalClear", rarity = "epic", kind = "variant", rule = r("variant", 1, nil, "crystal") },
	{ id = "prismKeeper", rarity = "legendary", kind = "variant", rule = r("variant", 10, nil, "crystal") },
	-- zones unlocked (the starter zone counts)
	{ id = "explorer", rarity = "common", kind = "zones", rule = r("zones", 2) },
	{ id = "trailblazer", rarity = "rare", kind = "zones", rule = r("zones", 5) },
	{ id = "worldThawer", rarity = "epic", kind = "zones", rule = r("zones", 8) },
	-- species discovered
	{ id = "naturalist", rarity = "common", kind = "species", rule = r("species", 10) },
	{ id = "fieldScholar", rarity = "rare", kind = "species", rule = r("species", 40) },
	{ id = "livingAtlas", rarity = "epic", kind = "species", rule = r("species", 80) },
	-- zone albums complete (Sunkeeper: all 8, R34)
	{ id = "albumKeeper", rarity = "rare", kind = "biomes", rule = r("biomes", 1) },
	{ id = "grandCurator", rarity = "epic", kind = "biomes", rule = r("biomes", 4) },
	{ id = "sunkeeper", rarity = "legendary", kind = "biomes", rule = r("biomes", 8) },
	-- evolution
	{ id = "evolver", rarity = "uncommon", kind = "evolution", rule = r("evolutions", 1) },
	{ id = "fiveStar", rarity = "epic", kind = "evolution", rule = r("star5", 1) },
	-- heater tier
	{ id = "warmedUp", rarity = "common", kind = "heater", rule = r("heater", 3) },
	{ id = "heatSeeker", rarity = "uncommon", kind = "heater", rule = r("heater", 6) },
	{ id = "furnaceHeart", rarity = "rare", kind = "heater", rule = r("heater", 9) },
	{ id = "livingSun", rarity = "legendary", kind = "heater", rule = r("heater", 12) },
	-- trades, Core Ice, comets (schema counters; their systems come later)
	{ id = "fairTrader", rarity = "uncommon", kind = "trade", rule = r("trades", 1), needs = "trade" },
	{ id = "marketRegular", rarity = "rare", kind = "trade", rule = r("trades", 25), needs = "trade" },
	{ id = "coreBreaker", rarity = "uncommon", kind = "core", rule = r("cores", 1), needs = "core" },
	{ id = "coreCrew", rarity = "epic", kind = "core", rule = r("cores", 25), needs = "core" },
	-- COR-02 (spec rev 147; owner 2026-12-08: Core Ice's reason to join is "both" Core Warmth and a
	-- cosmetic counter toward a title): the third Core Ice tier, the counter's long goal
	{ id = "coreWarden", rarity = "legendary", kind = "core", rule = r("cores", 100), needs = "core" },
	{ id = "stargazer", rarity = "uncommon", kind = "comet", rule = r("comets", 1), needs = "comet" },
	{ id = "cometChaser", rarity = "epic", kind = "comet", rule = r("comets", 25), needs = "comet" },
	-- weather feats (catches during a weather)
	{ id = "snowAngel", rarity = "uncommon", kind = "weather", rule = r("weather", 25, nil, "snowfall") },
	{ id = "meltwater", rarity = "uncommon", kind = "weather", rule = r("weather", 25, nil, "warmFront") },
	{ id = "blizzardWalker", rarity = "rare", kind = "weather", rule = r("weather", 25, nil, "blizzard") },
	{ id = "nightLight", rarity = "rare", kind = "weather", rule = r("weather", 10, nil, "aurora"), secret = true },
	-- co-thaw help (R31: "Warm Hands" at 25)
	{ id = "helpingHand", rarity = "common", kind = "helped", rule = r("helped", 1), needs = "cothaw" },
	{ id = "warmHands", rarity = "rare", kind = "helped", rule = r("helped", 25), needs = "cothaw" },
	-- Spark (QLT-02, spec rev 39)
	{ id = "brightEye", rarity = "epic", kind = "spark", rule = r("gradeCatches", 10, 8) },
	{ id = "sparkScholar", rarity = "legendary", kind = "spark", rule = r("speciesBest", 30, 7) },
	{ id = "pristineFinder", rarity = "legendary", kind = "spark", rule = r("gradeCatches", 1, 9), secret = true },
	-- secrets (ACH-01, rev 111, R28): Wanderer and Secret Keeper are the general row gen.secrets; Lantern
	-- Keeper and Star Reader reward the two chain secrets (server catalogue)
	{ id = "wanderer", rarity = "rare", kind = "secrets", rule = r("secrets", 5), needs = "secrets" },
	-- (owner 2026-12-09: 12, every built secret; the Forge's lava fall and the Birch hollow log were removed
	-- with their secrets)
	{ id = "secretKeeper", rarity = "legendary", kind = "secrets", rule = r("secrets", 12), needs = "secrets" },
	{
		id = "lanternKeeper",
		rarity = "epic",
		kind = "secrets",
		rule = r("secret", 1, nil, "sec.lanternPath"),
		secret = true,
		needs = "secrets",
	},
	{
		id = "starReader",
		rarity = "epic",
		kind = "secrets",
		rule = r("secret", 1, nil, "sec.starStones"),
		secret = true,
		needs = "secrets",
	},
	-- Comets (spec rev 110): the comet-only Starfall variant, counted in stats.byVariant like the others
	{ id = "starstruck", rarity = "epic", kind = "variant", rule = r("variant", 1, nil, "starfall"), needs = "comet" },
	{
		id = "sheWasAFairy",
		rarity = "epic",
		kind = "species",
		rule = r("fairyCatches", 1),
		secret = true,
		color = Color3.fromRGB(255, 147, 204),
	},
}

Titles.list = {} :: { Title }
Titles.byId = {} :: { [string]: Title }

local RARITY_OK: { [string]: boolean } = {}
for _, id in Titles.RARITIES do
	RARITY_OK[id] = true
end

for _, e in ENTRIES do
	assert(Titles.byId[e.id] == nil, `duplicate title {e.id}`)
	assert(#e.id <= Titles.MAX_ID, `title id {e.id} is longer than {Titles.MAX_ID}`)
	assert(RARITY_OK[e.rarity], `title {e.id}: rarity {e.rarity}`)
	assert(e.needs == nil or Titles.LIVE[e.needs] ~= nil, `title {e.id}: unknown system {tostring(e.needs)}`)
	local name, how = UiText.titleName[e.id], UiText.titleHow[e.id]
	assert(type(name) == "string" and type(how) == "string", `title {e.id} needs UiText.titleName and titleHow`)
	local t: Title = {
		id = e.id,
		name = name,
		color = e.color,
		rarity = e.rarity,
		kind = e.kind,
		rule = e.rule,
		how = how,
		secret = e.secret == true,
		needs = e.needs,
	}
	table.insert(Titles.list, t)
	Titles.byId[t.id] = t
end

-- A title shows in Collection -> Titles while unearned only when its system is live.
function Titles.isLive(t: Title): boolean
	return t.needs == nil or Titles.LIVE[t.needs] == true
end

return Titles
