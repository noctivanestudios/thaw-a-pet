--!strict
-- Species identity, independent of movement rig, value and rarity. The first type drives grouping.
-- A second tag can match a rule, but a species contributes at most once to that rule.
local PetTypes = {}
PetTypes.list =
	table.freeze({ "Beast", "Avian", "Aquatic", "Dragon", "Elemental", "Construct", "Spirit", "Demon", "Fairy" })

local bySpecies: { [string]: { string } } = {}
local labels: { [string]: string } = {}
local function group(primary: string, secondary: string?, ids: { string })
	assert(table.find(PetTypes.list, primary), "Unknown primary pet type")
	assert(
		not secondary or (secondary ~= primary and table.find(PetTypes.list, secondary)),
		"Invalid secondary pet type"
	)
	local tags = table.freeze(if secondary then { primary, secondary } else { primary })
	local label = table.concat(tags, " + ")
	for _, id in ids do
		assert(not bySpecies[id], "Duplicate pet types for " .. id)
		bySpecies[id] = tags
		labels[id] = label
	end
end

group("Beast", nil, {
	"birch_fawn",
	"moss_bun",
	"acorn_squeak",
	"barkquill",
	"fernfox",
	"pebbleback",
	"silverbirch_stag",
	"mosscoat_badger",
	"elderbark_bear",
	"dusty_mole",
	"wiggle_grub",
	"lookout_meerkat",
	"cheeky_gopher",
	"rollshell",
	"quarry_shrew",
	"amber_beetle",
	"tunnel_ferret",
	"scaleroll",
	"minecart_rat",
	"geode_tortoise",
	"longsnout",
	"sunpatch_lynx",
	"drillhorn",
	"pine_bat",
	"night_moth",
	"striped_skunk",
	"masked_raccoon",
	"sugar_glider",
	"firefly_beetle",
	"gorge_possum",
	"pine_marten",
	"howl_wolf",
	"porcupine_grump",
	"midnight_puma",
	"antler_moose",
	"starback_boar",
	"coal_piglet",
	"bellows_beetle",
	"anvil_bull",
	"spore_snail",
	"cap_toad",
	"puffcap_frog",
	"lantern_salamander",
	"fungus_tortoise",
	"glimmeye",
	"hypno_chameleon",
	"myco_basilisk",
	"arctic_kit",
	"snow_hare",
	"polar_cub",
	"musk_ox",
	"aurora_reindeer",
	"star_mammoth",
	"starlight_moth",
	"temple_mouse",
	"guardian_lion_pup",
	"golden_monkey",
	"sphinx_cat",
	"templeback",
	"shieldhorn",
	"giltbun",
	"glintfox",
	"prismquill",
	"gildhorn_stag",
	"lumenbark_bear",
	"honey_queen",
	"glowball_scarab",
	"drift_pika",
	"lantern_watchcat",
})
group("Avian", nil, { "reedling", "hootlet", "moon_owl", "shrine_sparrow", "cloud_crane" })
group("Aquatic", nil, {
	"stripefin",
	"pinch_crab",
	"tidestar",
	"puff_blowfish",
	"shell_hermit",
	"tide_seal",
	"bubble_jelly",
	"coral_seahorse",
	"inky_octopus",
	"hammerhead_pup",
	"manta_glider",
	"tusk_narwhal",
	"highfin_orca",
	"pearl_leviathan",
	"pale_cavefish",
	"walrus_pup",
	"beluga",
	"comet_seal",
	"aurora_leviathan",
	"jade_carp",
	"lanternwhale",
	"glowlure_angler",
})
group("Dragon", nil, { "amberheart_wyrm", "spore_dragon", "grotto_hydra" })
group("Elemental", nil, {
	"magma_slime",
	"sap_slime",
	"glowcap_slime",
	"crowned_slime",
	"frost_slime",
	"gilded_slime",
	"shardling",
	"sproutling",
	"capling",
	"snapbloom",
})
group("Construct", nil, {
	"jarling",
	"mimic_crate",
	"clockwork_centipede",
	"kilncoil",
	"cobble_golem",
	"ironclad_golem",
	"radiant_sentinel",
	"orrery_beetle",
})
group("Spirit", nil, { "will_o_wisp" })
group("Fairy", nil, { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" })
group("Dragon", "Aquatic", { "star_koi_dragon" })
group("Dragon", "Elemental", { "obsidian_drake", "ice_wyvern" })
group("Beast", "Aquatic", {
	"puddlehop",
	"lilynewt",
	"ripple_otter",
	"dambuilder",
	"reef_turtle",
	"glow_newt",
	"frillgill_axolotl",
	"olm_drifter",
	"gilled_hellbender",
	"axolotl_king",
})
group("Beast", "Avian", { "cinder_griffin", "eclipse_owlbear" })
group(
	"Beast",
	"Spirit",
	{ "nightveil_kitsune", "dream_tapir", "halo_unicorn", "moon_rabbit", "dawnmane_qilin", "mist_steed" }
)
group("Beast", "Elemental", { "ember_salamander", "spark_gecko", "flare_fennec", "kiln_tortoise", "ember_ram" })
group("Construct", "Beast", { "forge_golem_pup" })
group("Aquatic", "Elemental", { "lava_crab", "tidepool_slime" })
group("Avian", "Aquatic", { "snow_penguin", "puffin_scout" })
group("Avian", "Elemental", { "cinder_chick", "solar_phoenix" })
group("Avian", "Spirit", { "seraph_owl" })
group("Spirit", "Construct", { "wandering_bellshrine" })

group("Beast", "Elemental", { "caldera_titan" })
group("Demon", "Beast", { "ember_cerberus" })
group("Aquatic", "Spirit", { "abyss_lantern" })
group("Beast", "Spirit", { "thorn_regent" })
group("Aquatic", "Spirit", { "moonveil_ray" })
group("Dragon", "Elemental", { "pale_crown_wyrm" })
group("Spirit", "Aquatic", { "aurora_jelly" })
group("Beast", "Elemental", { "thunder_ibex" })
group("Beast", "Spirit", { "sundial_mantis" })
group("Construct", "Spirit", { "auric_scarab" })
group("Beast", "Spirit", { "chime_hare" })
group("Avian", "Spirit", { "astrolabe_crane" })
group("Spirit", "Demon", { "veiled_eye" })
PetTypes.bySpecies = table.freeze(bySpecies)

function PetTypes.label(speciesId: string): string
	return labels[speciesId] or ""
end

function PetTypes.has(speciesId: string, tag: string): boolean
	local tags = bySpecies[speciesId]
	return tags ~= nil and table.find(tags, tag) ~= nil
end

return table.freeze(PetTypes)
