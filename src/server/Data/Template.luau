--!strict
-- The current profile schema (GAME_SPEC §5). ProfileStore reconciles missing keys from this table,
-- so every field needs a default here. Bump Migrate.CURRENT and add a step when a field changes.

export type PetRecord = {
	id: string,
	sp: string,
	sz: number,
	va: string, -- "normal" | "frost" | "golden" | "crystal" | "starfall" (rev 110, comets only) | "radiant" (rev 147, Great Ice only)
	stars: number, -- 1..5 (evolution)
	-- Spark grade 1..9 = F, D, C-, C, C+, B, A, S, S+ (spec rev 39, R26; additive: a missing or invalid
	-- one becomes 5 = C+ on load, Logic/SparkLogic.repairProfile)
	sk: number?,
	lk: boolean,
	pv: any?,
	fz: any?,
	bd: boolean,
	src: string,
	at: number,
	zn: string?, -- biome it was caught in (2026-12-04; older records have none)
	-- nickname (spec rev 50; additive, none = the species name): the owner's own text after
	-- Logic/PetNameLogic.sanitize, at most 20 characters. Never shown as stored: the server filters it
	-- (TextService, broadcast) each session and publishes only the filtered text (Systems/PetNames).
	-- Evolution keeps the chosen pet's; a trade drops it (PetNameLogic.forTransfer).
	nk: string?,
}

export type Profile = {
	version: number,
	sec: { [string]: any },
	coins: number,
	pets: { [string]: PetRecord },
	exhibit: { [string]: string }, -- slot index (as string, JSON-safe) -> pet id
	slotsBought: number,
	followers: { string }, -- rev 60 (R40): pet ids in follow order (index 1 has followed longest), none on show
	followSlots: number, -- rev 60: follow slots owned, 1..5 (1 free; FOL-02 buys more)
	heater: number, -- tier 1..12
	beam: number,
	boots: number,
	net: number,
	-- rev 106 (R44, OVH-03): tool row levels 0..7 (Cooling, Overheat Limit); additive, Reconcile
	-- fills 0, Migrate.sanitize makes each a whole number 0..7
	cooling: number,
	capacity: number,
	zones: { [string]: boolean },
	-- b: best Spark grade of the species (rev 39; never lowered; filled from the owned pets on load)
	album: { [string]: { d: boolean, v: { [string]: boolean }, b: number? } },
	milestones: { [string]: boolean },
	embers: number, -- retired (spec rev 151: Embers removed); kept, clamped on load and ignored
	emberZones: { [string]: number }, -- retired (rev 151); kept so an older server reads the save
	-- Verified personal catches since rev 181. Never reconstructed from trades or ownership.
	speciesRecords: {
		[string]: {
			count: number,
			min: number?,
			max: number?,
			spark: number?,
			looks: { [string]: boolean },
			evolved: boolean?,
		},
	},
	bestiaryLevel: number, -- 0..4 research level (ALB-01, rev 14; additive: Reconcile fills 0)
	stats: {
		freed: number,
		fairyCatches: number,
		coresJoined: number,
		trades: number,
		coinsEarned: number,
		playSeconds: number,
		fused: number,
		byGrade: { [string]: number }, -- catches per Spark grade, keys "1".."9" (rev 39; additive)
		-- title counters (R23, §5; TTL-01: additive, Reconcile fills them, no version bump)
		comets: number,
		helped: number,
		byRarity: { [string]: number }, -- catches per rarity id
		byVariant: { [string]: number }, -- catches per variant id
		weatherFreed: { [string]: number }, -- catches per weather id
		star5: number, -- evolutions whose result has 5 stars (rev 46)
		-- Daily rewards claimed (rev 111, Week of Thaws; additive, Reconcile fills 0). Spec rev 168: the daily
		-- reward and Week of Thaws are removed; kept so older saves and servers load, never read or raised
		dailyClaims: number,
		greatIce: number, -- full Great Ice rewards ever (spec rev 147, R47; additive, Reconcile fills 0)
	},
	-- R23 (TTL-01; additive). backfilled: the one-time counter lower bounds ran (TitleLogic.repairProfile)
	titles: { owned: { [string]: boolean }, equipped: string, backfilled: boolean? },
	boosts: { heatUntil: number, incomeUntil: number },
	collector: { stored: number, lastAt: number },
	purchases: { [string]: number }, -- receipt ledger: PurchaseId -> os.time() (Logic/PurchaseLogic)
	vouchers: { [string]: number },
	earnedItems: { [string]: number },
	unlocks: { [string]: number },
	voucherStats: { [string]: { [string]: number } },
	earnedStats: { [string]: { [string]: number } },
	voucherHolds: { { t: string, n: number, u: number } },
	pendingGrants: { [string]: { k: string, at: number, n: number? } }, -- saved receipts not applied yet
	oneTime: { [string]: boolean }, -- one-time offers bought (none is sold since rev 128; old keys stay)
	vip: { lastDaily: number },
	-- Spec rev 168: the daily reward is removed; the record stays readable and ignored (never read, synced
	-- or written), so a save from before or after the removal loads on either server (no version bump)
	daily: { day: number, lastClaim: number },
	tradeHistory: { any },
	pendingTrade: string,
	settings: {
		music: number,
		sfx: number,
		ui: number,
		lowFx: boolean,
		tradeRequests: boolean,
		cameraShake: boolean,
		helpers: boolean, -- ZON-07 (R31, rev 39): Helpers on my blocks; additive, Reconcile fills true
		-- OVH-02 (R43, rev 106): the power mode "low" | "normal" | "overdrive"; additive, Reconcile fills
		-- "normal"; Migrate.sanitize loads an unknown or locked one as "normal" (Logic/PowerLogic)
		power: string,
		-- spec rev 133 (FOL-06): the Pets panel's Active on top (followers, then pets on show, first in the
		-- grid); additive, Reconcile fills true
		pinActive: boolean,
	},
	ftue: { step: number, firstPetAt: number },
	lastSeen: number,
	-- Pet meta (rev 55, R37; HDL-01; additive, Reconcile fills {}, no version bump): revealed huddle id ->
	-- s = os.time() of the reveal, f = os.time() it was complete (its card played or was backfilled)
	huddles: { [string]: { s: number, f: number? } },
	-- Achievements (R28, rev 111, version 4; replace rev 39 `notes` and rev 79 `noteCounts`):
	-- done = id -> highest tier done (never lowered), counts = events of an open event tier, steps =
	-- chain steps of an unfound chain secret, backfilled = the one-time load check ran
	-- (Logic/AchievementLogic). Title tiers are not saved here (done = title owned).
	achievements: {
		done: { [string]: number },
		counts: { [string]: number },
		steps: { [string]: number },
		backfilled: boolean?,
	},
	-- Style (rev 111): owned beam looks, the worn look ("" = the heater's own), owned decor items and
	-- slot id -> the item shown there (Logic/StyleLogic)
	style: { beams: { [string]: boolean }, beam: string, decor: { [string]: boolean }, shown: { [string]: string } },
	-- Pet builds (spec rev 133, FOL-06, additive on version 4): 3 saved Follow builds (follower uids in follow order,
	-- at most 5) and 3 Base builds (the uids on the active exhibit slots in slot order, at most 14); a pet
	-- that left the collection stays in its build and is skipped when applied (Logic/LoadoutLogic)
	loadouts: { follow: { { string } }, base: { { string } } },
	-- Spec rev 147 (R46, SCAR-04; additive on version 4, no bump): opened area id -> os.time() it opened.
	-- Only "inner" (the Heartwood) today; never removed once written (a later content update never closes
	-- it). Migrate.sanitize keeps only known ids with whole-number values (Logic/HeartwoodLogic.sanitize).
	areas: { [string]: number },
	-- Spec rev 147 (R47, SCAR-06; additive on version 4, no bump): the UTC day index (os.time() // 86400) of
	-- the last full Great Ice reward and the full rewards that day (0..2). Migrate.sanitize repairs it
	-- (Logic/GreatIceLogic.sanitize); a stale day needs no repair (the next reward resets it).
	greatIce: { day: number, n: number },
	-- Spec rev 156 (R12; version 5, Migrate step 4 -> 5): the os.time() of the rise of the last Core Ice that
	-- rewarded this account (0: never). The per-account cooldown reads it in every server (CoreIceLogic.ready);
	-- Migrate.sanitize keeps it a whole number in 0..now (CoreIceLogic.sanitize).
	coreIce: { rise: number },
}

local Biomes = require(game:GetService("ReplicatedStorage").Shared.Config.Biomes)

local Template: Profile = {
	version = 7,
	sec = { items = {} },
	coins = 0,
	pets = {},
	exhibit = {},
	slotsBought = 0,
	followers = {},
	followSlots = 1,
	heater = 1,
	beam = 0,
	boots = 0,
	net = 0,
	cooling = 0, -- OVH-03 (rev 106), additive: Reconcile fills the three tool rows for older saves
	capacity = 0,
	zones = { [Biomes.starter.id] = true }, -- the first zone of the chain is always open
	album = {},
	speciesRecords = {},
	milestones = {},
	embers = 0,
	emberZones = {}, -- retired (rev 151); Reconcile still fills it for older saves
	bestiaryLevel = 0, -- ALB-01, additive: Reconcile fills it for older saves (no version bump)
	-- byGrade (rev 39, Spark): additive, Reconcile fills {} for older saves (no version bump)
	-- TTL-01 (R23): comets, helped, byRarity, byVariant, weatherFreed (§5) and star5 (rev 46) and the
	-- titles table are additive too
	stats = {
		freed = 0,
		fairyCatches = 0,
		coresJoined = 0,
		trades = 0,
		coinsEarned = 0,
		playSeconds = 0,
		fused = 0,
		byGrade = {},
		comets = 0,
		helped = 0,
		byRarity = {},
		byVariant = {},
		weatherFreed = {},
		star5 = 0,
		dailyClaims = 0, -- spec rev 168: retired, kept for older saves
		greatIce = 0, -- spec rev 147 (R47): full Great Ice rewards, additive
	},
	titles = { owned = {}, equipped = "" },
	boosts = { heatUntil = 0, incomeUntil = 0 },
	collector = { stored = 0, lastAt = 0 },
	purchases = {},
	vouchers = {},
	earnedItems = {},
	unlocks = {},
	voucherStats = { bought = {}, used = {}, given = {}, got = {}, admin = {}, removed = {} },
	earnedStats = { got = {}, used = {}, admin = {}, removed = {} },
	voucherHolds = {},
	pendingGrants = {}, -- SHP-01, additive: Reconcile fills it for older saves (no version bump)
	oneTime = {},
	vip = { lastDaily = 0 },
	daily = { day = 0, lastClaim = 0 }, -- spec rev 168: retired, kept for older saves
	tradeHistory = {},
	pendingTrade = "",
	-- tradeRequests (rev 11): face-to-face trade requests on; Reconcile fills it in for older saves
	-- helpers (ZON-07, R31): co-thaw helpers on my blocks; on by default, Reconcile fills it for older saves
	settings = {
		music = 0.6,
		sfx = 0.8,
		ui = 0.7,
		lowFx = false,
		tradeRequests = true,
		cameraShake = true,
		helpers = true,
		power = "normal", -- OVH-02 (R43): the power mode
		pinActive = true, -- spec rev 133: the Pets panel's Active on top
	},
	ftue = { step = 0, firstPetAt = 0 },
	lastSeen = 0,
	huddles = {}, -- Pet meta (HDL-01, rev 55): additive
	-- ACH-01 (rev 111, version 4): Migrate step 3 -> 4 moves `notes` / `noteCounts` in here
	achievements = { done = {}, counts = {}, steps = {} },
	style = { beams = {}, beam = "", decor = {}, shown = {} },
	-- spec rev 133 (additive, no bump): the template fill adds them; three empty builds of each kind
	loadouts = { follow = { {}, {}, {} }, base = { {}, {}, {} } },
	-- spec rev 147 (R46, additive, no bump): the template fill adds it; Systems/Zones stamps `inner`
	areas = {},
	-- spec rev 147 (R47, additive, no bump): the template fill adds it; Systems/GreatIce counts full rewards
	greatIce = { day = 0, n = 0 },
	-- spec rev 156 (R12, version 5): the Core Ice reward cooldown's stamp (Migrate step 4 -> 5 adds it)
	coreIce = { rise = 0 },
}

return Template
