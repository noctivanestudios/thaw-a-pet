--!strict
-- Economy constants (GAME_SPEC §4 Upgrades, §6). Rev 3 numbers come from EconomyData.json (the file
-- tools/sim/economy_sim.mjs reads); change them there and re-run the sim.

local Economy = {}

Economy.MAX_COINS = 9007199254740991 -- 2^53 - 1: whole Coins stay exact only up to 2^53 (GAME_SPEC §5, rev 15)

-- Legacy (rev 1) heat curve: thaw speed 1 + HEAT_STEP * (L - 1) (EconomyLogic.thawSpeed / heatCost),
-- kept for the ARC-01 fixture tests only. Rev 3 heater tiers, heat and prices are EconomyData.json
-- `heaters` (EconomyLogic.heater / UpgradeLogic); the game thaws at the R14 time
-- (EconomyLogic.thawTime / meltSpeed; rev 69) (docs/notes/HTR-01.md).
Economy.HEAT_MAX = 40
Economy.HEAT_STEP = 0.18
Economy.HEAT_BASE = 40
Economy.HEAT_GROWTH = 1.62

-- Thaw Speed (rev 90, was Beam Width; id `beam`) 0..20 (GAME_SPEC §3; rev 69): the lines are 1 / (1 + 0.04 * level) as wide (EconomyLogic
-- lineWidth; the same x(1 + 0.04 * level) on the thaw time as the old thaw speed), price 90 x
-- 2.1^level for the next level. Source: EconomyData.json `beam` (UPG-01; `timeCut`).
-- Exhibit slots (R7, rev 3): 4 free, then EconomyData.json `slots.prices` for slots 5..10; the
-- Exhibit Pass adds 3, VIP 1, at most 14.
do
	local data = require(script.Parent.EconomyData) :: any
	Economy.BEAM_MAX = data.beam.maxLevel :: number
	Economy.BEAM_SPEED_STEP = data.beam.timeCut :: number
	Economy.BEAM_BASE = data.beam.base :: number
	Economy.BEAM_GROWTH = data.beam.growth :: number

	Economy.BASE_SLOTS = data.slots.free :: number
	Economy.SLOT_COSTS = table.clone(data.slots.prices) :: { number }
	Economy.PASS_SLOTS = data.slots.pass :: number
	Economy.VIP_SLOTS = data.slots.vip :: number
	Economy.MAX_SLOTS = data.slots.max :: number
end

Economy.COLLECTION_CAP = 500
Economy.COLLECTOR_CAP_SECONDS = 3600

-- Ice thickness per biome lives on the biome: Config/Biomes `rules.thickness` (ARC-01).
Economy.BASE_SPEED = 1.0

-- Speed (Boots) 0..48: walk speed 16 + 1 x level (GAME_SPEC §3 rev 12, rev 100; EconomyData.json `boots`)
do
	local boots = (require(script.Parent.EconomyData) :: any).boots
	Economy.WALK_BASE = boots.walkSpeed :: number
	Economy.WALK_STEP = boots.speedStep :: number
	Economy.BOOTS_MAX = boots.maxLevel :: number
end

-- Multiplier caps (GAME_SPEC R14)
Economy.SPEED_CAP = 40
Economy.COIN_MULT_CAP = 6
Economy.INCOME_MULT_CAP = 24 -- G4, including pet talents, Rush, live Income and active play

-- Variants (GAME_SPEC §3)
-- Colour variants (§3 rev 3): Frost 1/10, Golden 1/40, Crystal 1/250. Rev 122 (owner): a variant is
-- visual only, so it has no income factor (EconomyLogic.petIncome never reads `va`).
-- Source of truth: EconomyData.json `variants`; rarest first so the roll checks them in that order.
-- Rev 110: a variant with a `source` (Starfall: "comet") never comes from the ordinary roll; it is in
-- COMET_VARIANTS (Logic/IceLogic.rollCometVariant draws it before the usual roll on a comet's pet).
-- VARIANT_IDS: every variant id a saved pet may carry (Data/Migrate repairs any other to normal).
-- Rev 147 (SCAR-06, R47): source "great" (Radiant) is in GREAT_VARIANTS only: every Great Ice reward pet
-- has it (Logic/GreatIceLogic.roll), nothing else rolls it.
Economy.VARIANTS = {} :: { { id: string, chance: number } }
Economy.COMET_VARIANTS = {} :: { { id: string, chance: number } }
Economy.GREAT_VARIANTS = {} :: { { id: string, chance: number } }
Economy.VARIANT_IDS = {} :: { [string]: boolean }
do
	local data = require(script.Parent.EconomyData) :: any
	for _, v in data.variants do
		Economy.VARIANT_IDS[v.id] = true
		if v.source == "comet" then
			table.insert(Economy.COMET_VARIANTS, { id = v.id, chance = v.chance })
		elseif v.source == "great" then
			table.insert(Economy.GREAT_VARIANTS, { id = v.id, chance = v.chance })
		elseif v.source ~= nil then
			error(`variant {v.id}: unknown source {tostring(v.source)}`)
		elseif v.id ~= "normal" then
			table.insert(Economy.VARIANTS, { id = v.id, chance = v.chance })
		end
	end
	table.sort(Economy.VARIANTS, function(a, b)
		return a.chance < b.chance
	end)
	Economy.STAR_INCOME = data.evolution.incomePerStar :: number
	Economy.MAX_STAR = data.evolution.maxStar :: number
end

-- Field Notes rewards (GAME_SPEC R28, rev 44): a done note pays NOTE_SHARE x the unlock price of the
-- zone after the note's zone (the last zone: its own price x NOTE_LAST_STEP), rounded to 2 significant
-- digits. Source of truth: EconomyData.json `notes` (ECO-02, simulated by tools/sim/economy_sim.mjs).
-- The Spark table is read by Logic/SparkLogic (QLT-01); the power modes (R43) and the Forge warm vents
-- (R30) live in EconomyData `power` and `vents` (Logic/PowerLogic, Logic/VentLogic).
do
	local notes = (require(script.Parent.EconomyData) :: any).notes
	Economy.NOTE_SHARE = notes.share :: number
	Economy.NOTE_LAST_STEP = notes.lastStep :: number
	assert(
		Economy.NOTE_SHARE > 0 and Economy.NOTE_SHARE < 1 and Economy.NOTE_LAST_STEP > 0,
		"EconomyData notes rewards"
	)
end

-- Album milestones: discovered species in a biome -> income bonus (fraction)
Economy.ALBUM_BIOME_BONUS = { [5] = 0.01, [10] = 0.02, [15] = 0.07 }
-- Found in all (AlbumLogic.MILESTONES `found<at>`) -> Income Rush minutes. Rev 151 (owner: the Ember
-- mechanic is removed): 140 found (rev 148) pays an Income Rush instead of its Ember; found 30 / 60 / 90 /
-- 120 and freed 100 / 1,000 / 10,000 paid only an Ember and are gone (saved claims are ignored).
Economy.ALBUM_GLOBAL = { [140] = 15 } :: { [number]: number }

-- Not here (Codex audit B18): the timed boost cap is PurchaseLogic.BOOST_MAX_SECONDS (R14) and the
-- Core Ice timings live in Systems/Ice; the unused copies that stood here drifted from them.

return Economy
