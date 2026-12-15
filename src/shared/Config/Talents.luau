--!strict
-- Talents (GAME_SPEC R36, §3 Talents; spec rev 55, TAL-01). Every Epic-or-rarer species without a
-- follower skill (Config/Abilities pet entries, R38) has exactly one talent kind; it works only while a
-- pet of that species stands on an active exhibit slot (Logic/BonusLogic, Systems/Bonuses).
--
-- This file is the species -> kind map only. Steps per unit, rarity units, the star step and the caps
-- live in EconomyData.json `talents` (provisional until ECO-03; tools/sim reads this file with a regex,
-- so keep one `species = "kind",` entry per line inside BY_SPECIES).
--
-- Rev 106 (R44, OVH-03): six tool kinds act on the overheat meter, the corridor and Overdrive (fixed at
-- each attempt's start, Logic/OverheatLogic): cooling (Cooling), capacity (Overheat Limit), emergency (Emergency Cooling) and mastery (Overdrive
-- Mastery). Eleven species moved to them; Walrus Pup and Beluga became Frost aura followers
-- (Config/Abilities) and have no talent.

export type Kind =
	"income"
	| "thaw"
	| "catch"
	| "coins"
	| "collector"
	| "heat"
	| "cooling"
	| "capacity"
	| "emergency"
	| "mastery"

local Talents = {}

-- Display order of the kinds (Pets detail, Bestiary, Huddles tab).
Talents.KINDS = {
	"income",
	"thaw",
	"catch",
	"coins",
	"collector",
	"heat",
	"cooling",
	"capacity",
	"emergency",
	"mastery",
} :: { Kind }

-- The tool kinds (rev 106, R44): no Config/Modifiers entry; Systems/Bonuses hands their totals to
-- Systems/Overheat (Logic/ToolStatsLogic.fromSources), read at each attempt's start.
Talents.TOOL = {
	cooling = true,
	capacity = true,
	emergency = true,
	mastery = true,
} :: { [string]: boolean }

Talents.BY_SPECIES = {
	-- Guardians (rev 211). Existing steps, rarity weights and caps.
	caldera_titan = "capacity",
	ember_cerberus = "heat",
	abyss_lantern = "catch",
	thorn_regent = "capacity",
	moonveil_ray = "cooling",
	pale_crown_wyrm = "emergency",
	aurora_jelly = "cooling",
	thunder_ibex = "heat",
	sundial_mantis = "mastery",
	auric_scarab = "collector",
	chime_hare = "catch",
	astrolabe_crane = "thaw",
	veiled_eye = "mastery",
	-- Income (9; rev 148: Crowned Slime)
	amberheart_wyrm = "income",
	antler_moose = "income",
	spore_dragon = "income",
	grotto_hydra = "income",
	aurora_leviathan = "income",
	guardian_lion_pup = "income",
	star_koi_dragon = "income",
	lanternwhale = "income",
	crowned_slime = "income",
	-- Thaw speed (6; rev 106: Drillhorn Rhino, Tusk Narwhal and Obsidian Drake moved to tool kinds;
	-- rev 148: Lumenbark Bear)
	elderbark_bear = "thaw",
	polar_cub = "thaw",
	ice_wyvern = "thaw",
	eclipse_owlbear = "thaw",
	dawnmane_qilin = "thaw",
	lumenbark_bear = "thaw",
	-- Catch speed (7; rev 106: Midnight Puma, Hypno Chameleon and Comet Seal moved; rev 148: Snapbloom)
	sunpatch_lynx = "catch",
	hammerhead_pup = "catch",
	highfin_orca = "catch",
	myco_basilisk = "catch",
	aurora_reindeer = "catch",
	seraph_owl = "catch",
	snapbloom = "catch",
	-- Catch Coins (6; rev 106: Gilled Hellbender moved, Beluga became a Frost aura follower; rev 148:
	-- Mimic Crate; spec rev 159: the Mimic Crate is shelved, Config/Pets.SHELVED, so 5 in play)
	pearl_leviathan = "coins",
	axolotl_king = "coins",
	starlight_moth = "coins",
	moon_rabbit = "coins",
	sphinx_cat = "coins",
	mimic_crate = "coins",
	-- Collector (5; rev 106: Mosscoat Badger, Porcupine Grump and Musk Ox moved, Walrus Pup became a
	-- Frost aura follower; rev 148: Honey Queen)
	olm_drifter = "collector",
	fungus_tortoise = "collector",
	dream_tapir = "collector",
	templeback = "collector",
	honey_queen = "collector",
	-- Heat (7; spec rev 90, R18: Heat = heater heat x (1 + bonus); rev 106: Halo Unicorn moved; rev 148:
	-- Wandering Bellshrine)
	starback_boar = "heat",
	anvil_bull = "heat",
	ember_ram = "heat",
	cinder_griffin = "heat",
	lantern_salamander = "heat",
	star_mammoth = "heat",
	wandering_bellshrine = "heat",
	-- Tool kinds (16; rev 106, R44; rev 145: Glimmeye; rev 148: Gildhorn Stag, Ironclad Golem,
	-- Shieldhorn, Clockwork Centipede)
	mosscoat_badger = "cooling",
	gildhorn_stag = "cooling",
	tusk_narwhal = "capacity",
	musk_ox = "capacity",
	ironclad_golem = "capacity",
	drillhorn = "cooling",
	hypno_chameleon = "cooling",
	glimmeye = "cooling",
	porcupine_grump = "capacity",
	gilled_hellbender = "capacity",
	comet_seal = "emergency",
	halo_unicorn = "emergency",
	shieldhorn = "emergency",
	midnight_puma = "mastery",
	obsidian_drake = "mastery",
	clockwork_centipede = "mastery",
	kilncoil = "capacity",
} :: { [string]: Kind }

function Talents.kindOf(speciesId: string): Kind?
	return Talents.BY_SPECIES[speciesId]
end

return Talents
