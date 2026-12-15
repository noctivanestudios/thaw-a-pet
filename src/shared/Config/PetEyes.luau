--!strict
-- Dark irises keep the silhouette of the original eyes. Small white catchlights
-- vary with expression. Unlisted species retain the original ink and square glint.
-- The glow, closed-eye and fairy recipes own their own faces.
export type Look = { color: Color3, glint: Vector2 }
local eyes: { [string]: Look } = {}
local soft = Vector2.new(0.33, 0.33)
local bright = Vector2.new(0.255, 0.39)
local keen = Vector2.new(0.36, 0.20)

local function group(hex: string, glint: Vector2, species: { string })
	local look = { color = Color3.fromHex(hex), glint = glint }
	for _, id in species do
		assert(eyes[id] == nil, "Duplicate iris recipe for " .. id)
		eyes[id] = look
	end
end

-- chestnut
group("#522A22", soft, {
	"birch_fawn",
	"moss_bun",
	"acorn_squeak",
	"ripple_otter",
	"elderbark_bear",
	"cheeky_gopher",
	"tide_seal",
	"coal_piglet",
	"walrus_pup",
	"temple_mouse",
	"sproutling",
	"drift_pika",
})

-- fern
group("#10463A", bright, {
	"puddlehop",
	"fernfox",
	"lilynewt",
	"silverbirch_stag",
	"reedling",
	"mosscoat_badger",
	"sugar_glider",
	"pine_marten",
	"golden_monkey",
	"jade_carp",
	"snapbloom",
})

-- honey
group("#65391A", keen, {
	"sunpatch_lynx",
	"hootlet",
	"lookout_meerkat",
	"tunnel_ferret",
	"masked_raccoon",
	"antler_moose",
	"moon_owl",
	"guardian_lion_pup",
	"lantern_watchcat",
	"eclipse_owlbear",
	"glintfox",
})

-- teal
group("#114459", bright, {
	"stripefin",
	"pinch_crab",
	"reef_turtle",
	"manta_glider",
	"tidepool_slime",
	"tusk_narwhal",
	"glowlure_angler",
	"cap_toad",
	"puffcap_frog",
	"glimmeye",
	"sphinx_cat",
})

-- sea
group("#1D3556", soft, {
	"tidestar",
	"shell_hermit",
	"puff_blowfish",
	"bubble_jelly",
	"coral_seahorse",
	"hammerhead_pup",
	"pearl_leviathan",
	"beluga",
	"snow_penguin",
	"polar_cub",
	"arctic_kit",
	"star_mammoth",
})

-- glacier
group("#254C77", keen, {
	"howl_wolf",
	"highfin_orca",
	"ice_wyvern",
	"comet_seal",
	"aurora_reindeer",
	"cloud_crane",
	"orrery_beetle",
	"mist_steed",
	"shieldhorn",
})

-- iris
group("#492C65", soft, {
	"pine_bat",
	"night_moth",
	"striped_skunk",
	"gorge_possum",
	"inky_octopus",
	"nightveil_kitsune",
	"frillgill_axolotl",
	"spore_snail",
	"glow_newt",
	"glowcap_slime",
	"myco_basilisk",
	"axolotl_king",
	"moon_rabbit",
})

-- garnet
group("#69242F", keen, {
	"ember_salamander",
	"spark_gecko",
	"ember_ram",
	"cinder_griffin",
	"obsidian_drake",
	"anvil_bull",
	"solar_phoenix",
	"forge_golem_pup",
	"lava_crab",
	"flare_fennec",
})

-- moss
group("#33451E", soft, {
	"pebbleback",
	"dambuilder",
	"dusty_mole",
	"rollshell",
	"quarry_shrew",
	"geode_tortoise",
	"longsnout",
	"scaleroll",
	"drillhorn",
	"fungus_tortoise",
	"cobble_golem",
	"kiln_tortoise",
	"musk_ox",
})

-- plum
group("#592741", bright, {
	"magma_slime",
	"cinder_chick",
	"spore_dragon",
	"grotto_hydra",
	"capling",
	"snow_hare",
	"shrine_sparrow",
	"dream_tapir",
	"honey_queen",
	"halo_unicorn",
	"giltbun",
})

-- aurora
group("#144857", keen, {
	"aurora_leviathan",
	"star_koi_dragon",
	"seraph_owl",
	"templeback",
	"dawnmane_qilin",
	"lanternwhale",
	"gildhorn_stag",
	"radiant_sentinel",
	"lumenbark_bear",
	"wandering_bellshrine",
})

group("#254C77", keen, { "caldera_titan" })
group("#522A22", keen, { "ember_cerberus" })
group("#492C65", keen, { "abyss_lantern" })
group("#254C77", keen, { "thorn_regent" })
group("#522A22", keen, { "moonveil_ray" })
group("#492C65", keen, { "pale_crown_wyrm" })
group("#254C77", keen, { "aurora_jelly" })
group("#522A22", keen, { "thunder_ibex" })
group("#492C65", keen, { "sundial_mantis" })
group("#254C77", keen, { "auric_scarab" })
group("#522A22", keen, { "chime_hare" })
group("#492C65", keen, { "astrolabe_crane" })
group("#100C19", keen, { "veiled_eye" })
return eyes
