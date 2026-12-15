--!strict
-- The catalogue: 156 species (17/17/17/17/20/21/20/27 by zone in chain order).
-- Spec rev 159 shelved the Mimic Crate
-- (Pets.SHELVED below): its recipe stays here, but it is not in the catalogue.
-- Ids are stable forever (saved in profiles and trades); never rename or reuse one. Every species is one canonical recipe that
-- PetBuilder turns into the model used in ice, cards, exhibit, follower and trade previews.
--
-- Recipe fields: plan = body plan (PetBuilder.PLANS); c = { body, secondary, accent } hex colours;
-- p = proportions and parts (s scale, bl/bh/bw body, hs head, ll legs, ears, tail, snout); fx =
-- extra parts; feature = the one-line unique trait shown in the album (Bestiary research level 1);
-- dex = the short Bestiary entry about how the animal lives, shown as soon as it is found (DEX below).
--
-- Bestiary (ALB-01, GAME_SPEC §4): `number` is the fixed Bestiary number 1-156 (set from
-- Pets.NUMBERED below; 0 for a shelved species); `conditions` are the optional R25 spawn conditions
-- (time of day, weather ids, rev 148: the area), shown at research level 3.
--
-- Size (spec rev 38, GAME_SPEC §7 Size classes): `sizeClass` is the animal's base size, set from
-- SIZED below; a pet's world size is its class target times its rolled size (PetLogic.worldScale),
-- and its block is at least the class's `minBlock` (IceLogic.holds).
-- Spec rev 84 (pet likeness) keeps the one measure, the larger of the longest horizontal side and the
-- height of the whole default-pose model: an animal whose stance made that measure wrong stands as
-- it really does (an upright beaver now walks on four paws) or moves class (see SIZED).

export type Conditions = {
	time: string?, -- "day" | "night"
	weather: { string }?, -- weather ids (Config/WeatherData)
	-- spec rev 148 (R25): the part of the zone the species spawns in; the only value is "inner", the
	-- Radiant Scar's inner part (the Heartwood, rev 147 R46).
	area: string?,
}

export type Species = {
	id: string,
	name: string,
	biome: string,
	rarity: string,
	plan: string,
	c: { string },
	p: { [string]: any },
	fx: { string },
	feature: string,
	hint: string,
	lore: string?, -- optional second paragraph for discovered Scar species (rev 171)
	dex: string, -- the Bestiary entry shown once found (spec rev 42; set from DEX below)
	number: number,
	conditions: Conditions?,
	sizeClass: string, -- Pets.SIZE_CLASSES id
	twist: string?, -- ZON-02/ZON-08 chase twist ("dig", "slide"; rev 173 "flight"), set from Config/Archetypes
	-- TWIST_BY_SPECIES (rev 73) at the end of this file. Field Notes read it (ZON-03)
}

-- Base size of an animal (spec rev 38; owner 2026-12-04: "give each species a base size class
-- according to what animal it is, and normalise every pet to it"). `target`: studs of a size-1 pet's
-- larger dimension (longest horizontal side or height). `minBlock`: the smallest ice block class that
-- may hold it (owner 2026-12-04: "the minimum block size must match the animal's size; a small block
-- can't hold a huge pet"); bigger blocks may hold any smaller animal (owner: "Так", a tiny animal
-- may come in a Titan or Core block).
export type SizeClass = {
	id: string,
	order: number, -- 1 = smallest
	target: number,
	minBlock: string, -- Config/IceClasses id
}

local Archetypes = require(script.Parent.Archetypes)

local Pets = {}

Pets.SIZE_CLASSES = {
	{ id = "tiny", order = 1, target = 1.6, minBlock = "small" },
	{ id = "small", order = 2, target = 2.4, minBlock = "small" },
	{ id = "medium", order = 3, target = 3.4, minBlock = "medium" },
	{ id = "large", order = 4, target = 4.6, minBlock = "large" },
	{ id = "huge", order = 5, target = 6.0, minBlock = "titan" },
} :: { SizeClass }
Pets.sizeClassById = {} :: { [string]: SizeClass }
for i, c in Pets.SIZE_CLASSES do
	assert(c.order == i, `size class {c.id}: order must be {i}`)
	Pets.sizeClassById[c.id] = c
end
-- Spec rev 65 (owner: "Shrink while following") and rev 67 (owner: "a huge pet should shrink only
-- while moving"): a following pet is drawn at most at this class's size (PetLogic.followScale) while
-- its owner moves; standing, in ice, as a runner, on the base and in menus it keeps its own.
Pets.FOLLOW_CLASS = "large"
assert(Pets.sizeClassById[Pets.FOLLOW_CLASS], "Pets.FOLLOW_CLASS must be a size class")

-- Shelved species (spec rev 159, owner 2026-12-09: "Shelve it. We'll do without the mimic for now; no
-- such thing at release" and "Don't add the mimic as a pet to the game at all for now"). A shelved
-- species keeps its recipe, model, text, size class, talent and twist in the repo, but it is not in the
-- catalogue: `Pets.list`, `byBiome`, `byBiomeRarity`, `NUMBERED` and `byNumber` leave it out, so no roll
-- path (blocks, comets, Core Ice, the Great Ice, QA rerolls) draws it and no count, gate, milestone,
-- achievement or Bestiary page holds it. `byId` keeps it only so a pet or Bestiary entry stored before rev
-- 159 (development data) still resolves; `Pets.isShelved` refuses it wherever an id comes from outside
-- the lists (Systems/Pets.grant, the QA species commands, TradeLogic.offerBlock, Config/Achievements).
-- Restore one by deleting its line here: it then takes the next Bestiary number (see NUMBERED).
Pets.SHELVED = {
	mimic_crate = true, -- rev 159 (Forge Epic, rev 148 #131; BST-07 blocked)
} :: { [string]: boolean }

Pets.list = {} :: { Species } -- the catalogue (shelved species left out)
Pets.byId = {} :: { [string]: Species } -- every recipe, shelved ones too (see SHELVED)
Pets.shelved = {} :: { Species } -- the shelved recipes in catalogue order (their model tests read it)

-- Whether `id` names a shelved species (rev 159). Ids from outside the catalogue's lists go through this
-- (or `Pets.listed`) before anything is granted, traded or counted.
function Pets.isShelved(id: any): boolean
	return type(id) == "string" and Pets.SHELVED[id] == true
end

-- The catalogue species with this id; nil for an unknown or a shelved id (rev 159).
function Pets.listed(id: any): Species?
	if type(id) ~= "string" or Pets.SHELVED[id] then
		return nil
	end
	return Pets.byId[id]
end

local currentBiome = ""
local function biome(id: string)
	currentBiome = id
end

local function S(
	id: string,
	name: string,
	rarity: string,
	plan: string,
	c: { string },
	p: { [string]: any },
	fx: { string },
	feature: string,
	hint: string
)
	assert(Pets.byId[id] == nil, `duplicate species {id}`)
	local sp: Species = {
		id = id,
		name = name,
		biome = currentBiome,
		rarity = rarity,
		plan = plan,
		c = c,
		p = p,
		fx = fx,
		feature = feature,
		hint = hint,
		dex = "", -- DEX
		number = 0, -- Pets.NUMBERED
		sizeClass = "", -- SIZED
	}
	table.insert(if Pets.SHELVED[id] then Pets.shelved else Pets.list, sp)
	Pets.byId[id] = sp
end

-- 1. Birch Backwater: forest babies --------------------------------------------------------------
biome("birch")
S("birch_fawn", "Birchling Fawn", "common", "quad", { "#C98B57", "#F4E6CC", "#3B2A1E" }, {
	ll = 1.62,
	bl = 0.91,
	bw = 0.8,
	hs = 1.05,
	ears = "deer",
	tail = "stub",
	snout = "long",
	neck = 0.62,
	spot = "s",
	legD = 0.34,
	hw = 0.92,
}, { "spots" }, "White birch-bark spots along its back", "Wobbles between the birch fences")
S(
	"moss_bun",
	"Mossbun",
	"common",
	"sitter",
	{ "#9FBF7A", "#E9F2D8", "#5E7A3E" },
	{ hs = 1.15, bw = 1.46, bh = 0.67, ears = "long", tail = "fluffy", snout = "short", feet = 1.48, earFan = 31 },
	{ "moss_tuft" },
	"A moss tuft sprouts between its tall ears",
	"Common on the green banks"
)
S(
	"reedling",
	"Reedling",
	"common",
	"bird",
	{ "#F2D35B", "#FFF0B0", "#F28C28" },
	{ hs = 1.2, snout = "duckbill", tail = "stub", ll = 0.5 },
	{ "reed_crest" },
	"A duckling with one reed feather on its head",
	"Floats near the reeds"
)
S(
	"puddlehop",
	"Puddlehop",
	"common",
	"frog",
	{ "#5DB548", "#C6E98A", "#2F5E28" },
	{ hs = 1.12, bw = 1.52, bh = 0.86 },
	{ "wide_mouth" },
	"Its mouth stretches across the whole face",
	"Loves shallow puddles"
)
S(
	"acorn_squeak",
	"Acorn Squeak",
	"common",
	"sitter",
	{ "#B8642E", "#F0D2AE", "#5A3416" },
	{ hs = 1, ears = "tuft", tail = "curl", snout = "short", arms = true, bw = 0.84, bh = 1.18 },
	{ "held_acorn" },
	"Holds an acorn and a huge curled tail",
	"Hides near birch trunks"
)
S(
	"barkquill",
	"Barkquill",
	"uncommon",
	"quad",
	{ "#7A5A3E", "#E2C9A6", "#2B1D12" },
	{ ll = 0.5, bl = 1.01, bh = 1.06, ears = "tiny", tail = "none", snout = "long", bw = 1.15, hs = 0.82, hd = 0.61 },
	{ "quills" },
	"A low hedgehog with bark-brown quills",
	"Rolls under fallen logs"
)
S(
	"lilynewt",
	"Lilynewt",
	"uncommon",
	"lizard",
	{ "#E07A3F", "#FFD2A8", "#2F2F2F" },
	{ bl = 1.1, tail = "long", wideHead = true, toes = true },
	{ "lily_hat" },
	"Wears a lily pad like a hat",
	"Sits on lily pads"
)
S("fernfox", "Fernfox", "uncommon", "quad", { "#E07B39", "#FFF1E0", "#2D2D2D" }, {
	ll = 1.0,
	ears = "pointy",
	tail = "fluffy",
	snout = "long",
	bl = 1.16,
	bh = 0.78,
	bw = 0.87,
	hw = 1.1,
	hh = 0.85,
	legD = 0.41,
}, { "leaf_tail" }, "Its fluffy tail ends in a fern leaf", "Sneaks through ferns")
S(
	"pebbleback",
	"Pebbleback",
	"uncommon",
	"turtle",
	{ "#8BA66B", "#C9C2B0", "#6E6A5E" },
	{ hs = 0.9 },
	{ "pebble_shell" },
	"Its shell is a dome of river pebbles",
	"Basks on flat stones"
)
S("ripple_otter", "Ripple Otter", "rare", "quad", { "#6B4A35", "#D9B795", "#2A1C14" }, {
	ll = 0.46,
	bl = 1.45,
	bh = 0.73,
	ears = "tiny",
	tail = "long",
	snout = "muzzle",
	bw = 0.88,
	hw = 1.19,
	hh = 0.82,
	paws = 1.22,
}, { "held_shell", "whiskers" }, "Long low otter clutching a river shell", "Swims along the green water")
S(
	"hootlet",
	"Hootlet",
	"rare",
	"owl",
	{ "#9C7B5B", "#E8D8C0", "#F2B33D" },
	{ hs = 1.39, bw = 1.36, ears = "feather" },
	{ "face_disc" },
	"Owlet with ear tufts and a heart-shaped face disc",
	"Perches high on birches"
)
S("dambuilder", "Dambuilder Beaver", "rare", "quad", { "#8A5A33", "#C9A27A", "#F2F2E8" }, {
	ll = 0.59,
	bl = 1.17,
	bw = 1.2,
	bh = 1.2,
	hs = 0.95,
	hd = 0.2,
	ears = "nub",
	tail = "paddle",
	snout = "muzzle",
	paws = 1.2,
}, { "buck_teeth" }, "Paddle tail and two big front teeth", "Builds near the dam")
S(
	"silverbirch_stag",
	"Silverbirch Stag",
	"epic",
	"quad",
	{ "#D9D2C5", "#F5F1E8", "#2B2B2B" },
	{ ll = 1.55, bl = 1.1, bw = 0.88, neck = 0.8, ears = "pointy", tail = "stub", snout = "long" },
	{ "antlers_big", "bark_stripes" },
	"Birch-white coat and branching antlers",
	"Rarely seen at dawn"
)
S("mosscoat_badger", "Mosscoat Badger", "epic", "quad", { "#4F4F4F", "#F2F2F2", "#7FA65A" }, {
	ll = 0.5,
	bl = 1.39,
	bw = 1.29,
	ears = "tiny",
	tail = "stub",
	snout = "long",
	bh = 0.84,
	hd = 0.55,
	hw = 0.93,
	hl = 1.21,
	legD = 0.7,
}, { "face_stripe", "moss_back" }, "Striped face and a mossy coat on its back", "Digs under old roots")
S("elderbark_bear", "Elderbark Bear", "legendary", "sitter", { "#6E4B32", "#B98C64", "#5FA04E" }, {
	hs = 1.11,
	ears = "round",
	tail = "stub",
	snout = "muzzle",
	darkNose = true,
	s = 1.25,
	arms = true,
	bw = 1.5,
	bh = 0.95,
	feet = 1.35,
}, { "back_tree" }, "A little birch tree grows on its back", "Sleeps in the deepest grove")

-- 2. Amber Quarry: burrowers ---------------------------------------------------------------------
biome("amber")
S(
	"dusty_mole",
	"Dusty Mole",
	"common",
	"quad",
	{ "#5A4A44", "#8C7A70", "#F29BB0" },
	{ ll = 0.3, bl = 1.15, bh = 0.95, hs = 0.85, hd = 0.45, ears = "none", tail = "stub", snout = "short", star = true },
	{ "big_claws", "pink_nose" },
	"Shovel claws and a pink star nose",
	"Pops out of fresh dirt"
)
S(
	"wiggle_grub",
	"Wiggle Grub",
	"common",
	"serpent",
	{ "#E8C77A", "#F6E2A8", "#8A6A2E" },
	{ segs = 8, hs = 1.15, curl = true },
	{ "ring_bands" },
	"A plump grub with amber rings",
	"Wiggles in soft sand"
)
S(
	"lookout_meerkat",
	"Lookout Meerkat",
	"common",
	"sitter",
	{ "#D8B27A", "#F2DDB8", "#3A2C22" },
	{ hs = 0.85, bh = 1.67, ears = "tiny", tail = "long", snout = "short", bw = 0.8, arms = "front" },
	{ "eye_patches" },
	"Stands tall with dark eye patches",
	"Keeps watch on the terraces"
)
S("cheeky_gopher", "Cheeky Gopher", "common", "quad", { "#9C6B3E", "#E3C49E", "#F5F5EE" }, {
	ll = 0.4,
	bl = 1.15,
	bw = 1.05,
	bh = 0.95,
	hs = 1.05,
	hd = 0.2,
	legF = 0.42,
	ears = "none",
	tail = "stub",
	snout = "short",
	darkNose = true,
	claws = 0.8,
	pawTurn = 0,
}, { "cheek_pouches", "buck_teeth", "big_claws" }, "Stuffed cheek pouches", "Hoards seeds by the rails")
S("rollshell", "Rollshell Armadillo", "uncommon", "quad", { "#C9AE8E", "#EADCC6", "#9C7F60" }, {
	ll = 0.61,
	bl = 1.22,
	bh = 0.99,
	hs = 0.88,
	hw = 0.78,
	hh = 0.85,
	hd = 0.68,
	ears = "nub",
	tail = "taper",
	snout = "taper",
	darkNose = true,
}, { "banded_shell" }, "Banded armour from neck to tail", "Curls up when startled")
S("quarry_shrew", "Quarry Shrew", "uncommon", "quad", { "#7C6A5C", "#C2B2A2", "#E58AA0" }, {
	s = 0.8,
	ll = 0.3,
	bl = 0.9,
	bh = 0.73,
	hs = 0.93,
	ears = "nub",
	tail = "long",
	snout = "taper",
	bw = 0.82,
	hw = 0.88,
	hd = 0.38,
}, {}, "Tiny shrew with a twitching long nose", "Darts between pebbles")
S(
	"amber_beetle",
	"Amber Beetle",
	"uncommon",
	"insect",
	{ "#E3A12F", "#FFD36B", "#3A2A12" },
	{ hs = 0.9 },
	{ "shell_split", "antennae" },
	"Glossy amber wing cases",
	"Shines on the yellow veins"
)
S(
	"tunnel_ferret",
	"Tunnel Ferret",
	"uncommon",
	"quad",
	{ "#E8DCC8", "#FFFFFF", "#6B4E3A" },
	{ ll = 0.37, bl = 1.8, bh = 0.67, ears = "round", tail = "long", snout = "short", bw = 0.8, hs = 0.86, hd = 0.15 },
	{ "mask_band" },
	"The longest body in the quarry",
	"Zips through rail tunnels"
)
S("scaleroll", "Scaleroll Pangolin", "rare", "quad", { "#A0764E", "#E0C3A0", "#5E4128" }, {
	ll = 0.49,
	bl = 1.23,
	bh = 0.91,
	hs = 0.9,
	hw = 0.85,
	hh = 0.8,
	hl = 1.2,
	hd = 0.62,
	ears = "none",
	tail = "thick",
	snout = "long",
	darkNose = true,
	belly = "under",
}, { "scales" }, "Low back of overlapping scales and a thick tail", "Rolls along the lowest terrace")
S(
	"minecart_rat",
	"Minecart Rat",
	"rare",
	"quad",
	{ "#8A8A92", "#D8D8DE", "#F2C14E" },
	{ ll = 0.4, ears = "round_big", tail = "whip", snout = "short", bl = 1.15, bh = 0.83, hd = 0.19 },
	{ "helmet_lamp" },
	"Wears a miner's helmet with a lamp",
	"Rides the old minecarts"
)
S(
	"geode_tortoise",
	"Geode Tortoise",
	"rare",
	"turtle",
	{ "#7A6A58", "#A88BD8", "#D9C7FF" },
	{ hs = 0.85, bh = 1.35, bw = 0.95 },
	{ "crystal_shell" },
	"Purple crystals crack through its shell",
	"Rests beside amber geodes"
)
S("longsnout", "Longsnout Aardvark", "epic", "quad", { "#C9A585", "#E8D2BA", "#8A6A52" }, {
	ll = 0.9,
	bl = 1.32,
	bh = 1.0,
	ears = "long",
	tail = "long",
	snout = "tube",
	hd = 0.52,
	hw = 0.88,
	hh = 0.88,
	earFan = 18,
	earSweep = 35,
}, {}, "Tube snout and rabbit-long ears", "Sniffs out ant hills")
S(
	"sunpatch_lynx",
	"Sunpatch Lynx",
	"epic",
	"quad",
	{ "#E9B86A", "#FFF0D2", "#3A2A1E" },
	{ ll = 1.24, ears = "tuft", tail = "stub", snout = "muzzle", bl = 0.95, bw = 0.95, hs = 1.07, paws = 1.29 },
	{ "spots", "cheek_ruff" },
	"Golden lynx with tufted ears and a cheek ruff",
	"Naps on warm amber"
)
S("drillhorn", "Drillhorn Rhino", "legendary", "quad", { "#8D8F98", "#C3C5CC", "#F2B33D" }, {
	ll = 0.75,
	bl = 1.25,
	bw = 1.3,
	bh = 1.15,
	ears = "nub",
	tail = "stub",
	snout = "flat",
	s = 1.2,
	hs = 1.14,
	hd = 0.32,
	legD = 0.79,
	shoulder = 0.28,
}, { "drill_horn" }, "A spiral drill for a horn", "Tunnels through solid rock")
S(
	"amberheart_wyrm",
	"Amberheart Wyrm",
	"mythic",
	"serpent",
	{ "#C2621E", "#F2A33D", "#FFE08A" },
	{ segs = 8, hs = 1.3, s = 1.3 },
	{ "amber_crystals", "horns_straight" },
	"A wyrm with glowing amber crystals down its spine",
	"Sleeps inside the quarry heart"
)

-- 3. Coral Tide: sea life -------------------------------------------------------------------------
biome("coral")
S(
	"stripefin",
	"Stripefin",
	"common",
	"fish",
	{ "#FF8A2A", "#FFFFFF", "#2A2A2A" },
	{ bl = 0.9, bh = 1.0 },
	{ "white_bands" },
	"Orange fish with three white bands",
	"Hides in the anemones"
)
S(
	"pinch_crab",
	"Pinch Crab",
	"common",
	"crab",
	{ "#E8503A", "#FFB09E", "#2A2A2A" },
	{ claw = 1.35 },
	{ "eye_stalks" },
	"Two big claws and eyes on stalks",
	"Scuttles across the sand"
)
S(
	"tidestar",
	"Tidestar",
	"common",
	"star",
	{ "#FF9AA8", "#FFE0E6", "#C2506A" },
	{},
	{ "dots" },
	"A five-armed star with bumpy dots",
	"Sticks to the tide pools"
)
S(
	"puff_blowfish",
	"Puff Blowfish",
	"common",
	"blob",
	{ "#F2D06B", "#FFF2C2", "#7A6A3A" },
	{ bw = 1.0 },
	{ "puff_spikes", "small_fins" },
	"Round as a ball with soft spikes",
	"Puffs up when surprised"
)
S(
	"shell_hermit",
	"Shell Hermit",
	"uncommon",
	"crab",
	{ "#D9673A", "#F2C9A8", "#B8A0D0" },
	{ s = 0.9 },
	{ "spiral_house" },
	"Carries a spiral shell house",
	"Moves house every tide"
)
S(
	"tide_seal",
	"Tide Seal",
	"uncommon",
	"seal",
	{ "#9AA6B2", "#DDE3EA", "#2A2A2A" },
	{ bw = 0.88, hs = 0.93, flipperSpan = 1.62, tailUp = true },
	{ "whiskers" },
	"Round seal pup with long whiskers",
	"Naps on the reef line"
)
S(
	"bubble_jelly",
	"Bubble Jelly",
	"uncommon",
	"jelly",
	{ "#B98CF0", "#E8D8FF", "#FF8AD0" },
	{},
	{},
	"A bell with six wavy tentacles",
	"Drifts in the basins"
)
S(
	"coral_seahorse",
	"Coral Seahorse",
	"rare",
	"seahorse",
	{ "#FF6F7D", "#FFC2C8", "#FFD36B" },
	{},
	{ "crown_fins" },
	"Curled tail and a coral crown",
	"Clings to coral branches"
)
S(
	"reef_turtle",
	"Reef Turtle",
	"rare",
	"turtle",
	{ "#3FAE8A", "#A8DCC8", "#2F6E5A" },
	{ flippers = true, bh = 0.7 },
	{ "hex_shell" },
	"Flat sea turtle with hexagon shell plates",
	"Glides between reef steps"
)
S(
	"inky_octopus",
	"Inky Octopus",
	"rare",
	"octopus",
	{ "#9A5AE0", "#D8B8FF", "#F2F2F2" },
	{},
	{ "suckers" },
	"Eight curling arms with pale suckers",
	"Squeezes into tide pools"
)
S(
	"hammerhead_pup",
	"Hammerhead Pup",
	"epic",
	"fish",
	{ "#7C8E9E", "#DCE4EA", "#2A2A2A" },
	{ bl = 1.4, bh = 0.8 },
	{ "hammer_head", "dorsal_fin" },
	"A head shaped like a hammer",
	"Patrols the outer reef"
)
S(
	"manta_glider",
	"Manta Glider",
	"epic",
	"ray",
	{ "#2F3E5A", "#E8EEF5", "#5ED9CF" },
	{},
	{ "head_fins" },
	"Wide wings and curled head fins",
	"Glides over the sand flats"
)
S(
	"tusk_narwhal",
	"Tusk Narwhal",
	"legendary",
	"whale",
	{ "#8FA3B8", "#D6E0EA", "#F5EEDC" },
	{ s = 1.2 },
	{ "front_tusk", "speckles" },
	"A spiral tusk longer than its body",
	"Surfaces where the reef ends"
)
S(
	"highfin_orca",
	"Highfin Orca",
	"legendary",
	"whale",
	{ "#1E1E24", "#F5F5F5", "#1E1E24" },
	{ s = 1.25 },
	{ "tall_fin", "eye_patch_white" },
	"A dorsal fin taller than a door",
	"Hunts beyond the reef line"
)
S(
	"pearl_leviathan",
	"Pearl Leviathan",
	"mythic",
	"serpent",
	{ "#2FB8B0", "#B8F2EC", "#F5F0FF" },
	{ segs = 9, hs = 1.25, s = 1.35, belly = "none", headPitch = 0, headCap = true },
	{ "cheek_fans", "back_fins" },
	"A sea serpent guarding a giant pearl",
	"Coils in the deepest basin"
)

-- 4. Pine Gorge: night animals --------------------------------------------------------------------
biome("pine")
S(
	"pine_bat",
	"Pine Bat",
	"common",
	"bat",
	{ "#4A3A5A", "#8A7AA0", "#F2D06B" },
	{},
	{ "fangs" },
	"Leathery wings and two tiny fangs",
	"Hangs from the timber gate"
)
-- (Studio QA 2026-12-09: beige on the cream exhibit pad and the snow, it was hard to spot) dusky
-- violet: a deep violet abdomen and hindwings and dusky violet forewings, which stand out on cream and
-- snow, with light lilac markings: a fluffy lilac head, thorax, legs and antennae, and eye spots that are
-- lilac rings round violet centres (Fx eye_spots); the lilac (not paler) stands out on the cream pad too
S(
	"night_moth",
	"Night Moth",
	"common",
	"insect",
	{ "#4A3F7A", "#6C5AAE", "#B8A8E6" },
	{ wings = "moth" },
	{ "feather_antennae", "eye_spots" },
	"Wide moth wings with eye spots",
	"Circles the lanterns"
)
S(
	"striped_skunk",
	"Striped Skunk",
	"common",
	"quad",
	{ "#24242A", "#F5F5F5", "#F29BB0" },
	{ ll = 0.6, ears = "round", tail = "fluffy", snout = "short", bl = 1.18, bh = 0.8, hs = 0.93, hd = 0.29 },
	{ "back_stripe" },
	"A white stripe from nose to tail tip",
	"Strolls the gorge floor"
)
S("masked_raccoon", "Masked Raccoon", "uncommon", "sitter", { "#8A8A90", "#DADADF", "#2A2A2E" }, {
	hs = 1.05,
	ears = "pointy",
	tail = "ringed",
	snout = "short",
	arms = "front",
	mask = "face",
	seat = true,
	bw = 1.25,
	bh = 0.84,
	feet = 1.27,
}, { "mask_band" }, "Bandit mask and a ringed tail", "Raids picnic crates at night")
S("sugar_glider", "Sugar Glider", "uncommon", "quad", { "#9AA0AA", "#F2F2F5", "#3A3A42" }, {
	s = 0.85,
	bh = 0.8,
	glide = true,
	hs = 1.12,
	hd = 0.4,
	ears = "round_big",
	tail = "glider",
	snout = "short",
	belly = "none",
}, { "glide_membrane" }, "Skin flaps between its paws for gliding", "Glides between the pines")
S(
	"firefly_beetle",
	"Firefly Beetle",
	"uncommon",
	"insect",
	{ "#3A3A2A", "#E8D86B", "#F2FF8A" },
	{ bw = 0.72, hs = 0.82 },
	{ "glow_tail", "antennae" },
	"A lantern-bright tail",
	"Blinks in the dark gorge"
)
S(
	"moon_owl",
	"Moon Owl",
	"rare",
	"owl",
	{ "#5A6478", "#C8D2E2", "#F2D06B" },
	{ hs = 1.01, ears = "none", bw = 1.31, talons = true },
	{ "face_disc", "moon_mark" },
	"Grey owl with a crescent on its chest",
	"Watches from the cliff walls"
)
S("gorge_possum", "Gorge Possum", "rare", "quad", { "#A39DA6", "#F7F3F5", "#E890A8" }, {
	ll = 0.55,
	bl = 1.15,
	bh = 0.95,
	hs = 0.85,
	hw = 0.85,
	hd = 0.35,
	paleHead = true,
	ears = "nub",
	tail = "prehensile",
	snout = "taper",
}, { "pink_nose" }, "A curled tail it hangs from upside down", "Hangs from the gate beams")
S(
	"pine_marten",
	"Pine Marten",
	"rare",
	"quad",
	{ "#6A3F24", "#F2C46B", "#2A1A10" },
	{ ll = 0.6, bl = 1.5, bh = 0.8, hs = 0.9, hd = 0.35, ears = "nub", tail = "brush", snout = "short" },
	{ "bib" },
	"Slim body with a golden bib",
	"Climbs the tallest pines"
)
S("howl_wolf", "Howl Wolf", "epic", "quad", { "#6E7684", "#D8DDE5", "#2A2E36" }, {
	ll = 1.25,
	bl = 1.1,
	ears = "pointy",
	tail = "fluffy",
	snout = "long",
	headUp = true,
	bh = 1.06,
	neck = 0.33,
	hl = 1.12,
}, { "cheek_ruff" }, "Long muzzle and thick cheek ruff", "Calls from the gorge rim")
S(
	"porcupine_grump",
	"Porcupine Grump",
	"epic",
	"quad",
	{ "#5A4A3E", "#E8DCC8", "#2A2420" },
	{ ll = 0.5, bl = 1.27, bw = 1.28, ears = "tiny", tail = "stub", snout = "short", hs = 0.91, hd = 0.37 },
	{ "big_quills", "grumpy_brow" },
	"Huge quills and a permanent frown",
	"Grumbles behind logs"
)
S("midnight_puma", "Midnight Puma", "epic", "quad", { "#2E2A36", "#5A5466", "#8AE0FF" }, {
	ll = 1.05,
	bl = 1.4,
	bw = 1.1,
	bh = 1.05,
	hs = 0.95,
	hd = 0.3,
	hump = 0.3,
	ears = "nub",
	tail = "cat",
	snout = "muzzle",
	paws = 1.25,
}, { "glow_eyes" }, "Sleek black cat with glowing eyes", "Prowls when the lamps are out")
S(
	"antler_moose",
	"Antler Moose",
	"legendary",
	"quad",
	{ "#5A3E2A", "#8A6A4E", "#D8C8A8" },
	{ ll = 1.5, bl = 1.2, bh = 1.1, ears = "floppy", tail = "stub", snout = "muzzle", darkNose = true, s = 1.3 },
	{ "palm_antlers", "dewlap" },
	"Wide palm antlers and a dangling dewlap",
	"Wades the gorge stream"
)
S("starback_boar", "Starback Boar", "legendary", "quad", { "#4A3A32", "#7A6A5E", "#F2E8C8" }, {
	ll = 0.75,
	bl = 1.32,
	bw = 1.2,
	ears = "pointy",
	tail = "whip",
	snout = "flat",
	s = 1.2,
	hd = 0.49,
	legD = 0.65,
	hh = 0.86,
}, { "tusks", "star_ridge" }, "Bristly ridge sparkling with stars", "Roots under starlight")
S(
	"nightveil_kitsune",
	"Nightveil Kitsune",
	"mythic",
	"quad",
	{ "#2E2A4E", "#E8E2FF", "#B89CFF" },
	{ ll = 1.05, ears = "pointy", tail = "none", snout = "long", s = 1.25 },
	{ "multi_tails", "forehead_mark" },
	"A night fox with five glowing tails",
	"Appears when the gorge is silent"
)

-- 5. Obsidian Forge: fire pets --------------------------------------------------------------------
biome("forge")
S(
	"ember_salamander",
	"Ember Salamander",
	"common",
	"lizard",
	{ "#E0582A", "#FFB06B", "#2A1A14" },
	{ bl = 1.1, tail = "long" },
	{ "ember_spots" },
	"Black spots that glow like coals",
	"Warms itself on the arches"
)
S(
	"cinder_chick",
	"Cinder Chick",
	"common",
	"bird",
	{ "#F2A23D", "#FFE0A0", "#E0402A" },
	{ hs = 1.15, snout = "beak", tail = "stub", ll = 0.6 },
	{ "flame_crest" },
	"A chick with a little flame crest",
	"Hops on warm ledges"
)
S(
	"magma_slime",
	"Magma Slime",
	"uncommon",
	"blob",
	{ "#E0402A", "#FF9A3D", "#2A1A14" },
	{ dome = true },
	{ "crust_cap" },
	"A wobbly blob under a cooling crust",
	"Bubbles in the lava cracks"
)
S("coal_piglet", "Coal Piglet", "uncommon", "quad", { "#3A3A40", "#6A6A72", "#FF7A3D" }, {
	ll = 0.54,
	bw = 1.15,
	ears = "floppy",
	tail = "curl",
	snout = "flat",
	bl = 1.01,
	bh = 1.07,
	hw = 1.13,
	hh = 0.95,
	hd = 0.44,
}, { "ember_spots" }, "A sooty piglet with glowing spots", "Snoozes near the furnaces")
S(
	"spark_gecko",
	"Spark Gecko",
	"uncommon",
	"lizard",
	{ "#F2D03D", "#FFF2A0", "#E0582A" },
	{ bl = 0.95, tail = "curl" },
	{ "sticky_toes" },
	"Round sticky toes and a curled tail",
	"Climbs the copper arches"
)
S(
	"lava_crab",
	"Lava Crab",
	"rare",
	"crab",
	{ "#2A2A30", "#FF6A2A", "#FFB06B" },
	{ s = 1.05, claw = 0.7, bh = 1.5, bw = 0.85 },
	{ "glow_joints", "eye_stalks" },
	"Obsidian armour with glowing joints",
	"Pinches at falling sparks"
)
S(
	"bellows_beetle",
	"Bellows Beetle",
	"rare",
	"insect",
	{ "#5A2A1E", "#C2622E", "#F2A23D" },
	{ hs = 1.1 },
	{ "rhino_horn", "shell_split" },
	"A rhino-horn beetle that puffs smoke",
	"Pumps air into the forge"
)
S("forge_golem_pup", "Forge Golem Pup", "rare", "quad", { "#4A4A52", "#7A7A84", "#FF8A3C" }, {
	ll = 0.71,
	bl = 1.1,
	bw = 1.32,
	bh = 1.2,
	legD = 0.63,
	neck = 0.26,
	hh = 0.91,
	hw = 1.07,
	hl = 0.82,
	hs = 1.05,
	ears = "floppy",
	tail = "stub",
	snout = "muzzle",
	paws = 1.38,
	darkNose = true,
}, { "chest_core", "rock_lumps" }, "A stone pup with a glowing chest core", "Guards the anvils")
S("flare_fennec", "Flare Fennec", "epic", "quad", { "#F2C08A", "#FFF2E0", "#FF6A2A" }, {
	s = 0.95,
	ll = 0.9,
	ears = "huge",
	tail = "fluffy",
	snout = "short",
	bl = 0.89,
	bw = 0.85,
	bh = 0.76,
	hh = 0.9,
	hw = 1.08,
	legD = 0.42,
}, { "flame_tips" }, "Giant ears tipped with flame", "Listens for cracking ice")
S(
	"kiln_tortoise",
	"Kiln Tortoise",
	"epic",
	"turtle",
	{ "#8A5A3A", "#C2723A", "#3A3A40" },
	{ hs = 0.9 },
	{ "chimney_shell" },
	"A brick kiln with a chimney on its shell",
	"Bakes slowly on the black ledges"
)
S(
	"ember_ram",
	"Ember Ram",
	"legendary",
	"quad",
	{ "#F2E2C8", "#FFF5E8", "#E0582A" },
	{ ll = 0.95, bw = 1.25, ears = "floppy", tail = "stub", snout = "short", s = 1.2 },
	{ "horns_curl", "wool_puff" },
	"Fluffy wool and glowing curled horns",
	"Butts the copper gongs"
)
S(
	"cinder_griffin",
	"Cinder Griffin",
	"legendary",
	"quad",
	{ "#C2622E", "#F2C08A", "#3A2A20" },
	{ ll = 1.0, ears = "tuft", tail = "long", snout = "beak", s = 1.25 },
	{ "wings_feather" },
	"Lion body, hawk head and ember wings",
	"Nests on the highest arch"
)
S(
	"obsidian_drake",
	"Obsidian Drake",
	"mythic",
	"quad",
	{ "#24222A", "#4A4652", "#FF7A2E" },
	{ ll = 0.95, bl = 1.3, ears = "none", tail = "long", snout = "long", s = 1.35 },
	{ "wings_bat", "horns_straight", "back_plates" },
	"A black drake with molten cracks",
	"Circles the forge at dusk"
)
S(
	"anvil_bull",
	"Anvil Bull",
	"mythic",
	"quad",
	{ "#5A4E4A", "#8A7E78", "#F2A23D" },
	{ ll = 0.85, bl = 1.15, bw = 1.4, bh = 1.25, ears = "pointy", tail = "whip", snout = "flat", s = 1.35 },
	{ "horns_wide", "nose_ring" },
	"Built like an anvil, horns wide as a gate",
	"Stamps sparks from the floor"
)
S(
	"solar_phoenix",
	"Solar Phoenix",
	"celestial",
	"bird",
	{ "#FF6A2A", "#FFD36B", "#FFF2C2" },
	{ hs = 1.0, snout = "beak", tail = "flame", ll = 0.8, s = 1.45, big = true },
	{ "wings_feather", "flame_crest" },
	"Wings of fire and a trailing flame tail",
	"Reborn when the forge is coldest"
)

-- 6. Mushroom Grotto: cave amphibians -------------------------------------------------------------
biome("grotto")
S(
	"spore_snail",
	"Spore Snail",
	"common",
	"snail",
	{ "#B8A8D8", "#E8E0F5", "#7A5AB8" },
	{},
	{ "spore_dots" },
	"A spiral shell dusted with spores",
	"Slides up the mushroom columns"
)
S(
	"cap_toad",
	"Cap Toad",
	"common",
	"frog",
	{ "#8A7A5A", "#C8B88A", "#E0402A" },
	{ hs = 1.0, bw = 1.19, bh = 1.04 },
	{ "mushroom_cap" },
	"A toad wearing a red mushroom cap",
	"Sits under the domed vault"
)
S(
	"glow_newt",
	"Glow Newt",
	"uncommon",
	"lizard",
	{ "#3A4A6A", "#6A8AB8", "#8AF2E0" },
	{ bl = 0.9, bh = 1.0, ll = 0.7, hd = 0.12, toes = true, tail = "blade" },
	{ "glow_dots", "newt_crest" },
	"Dark newt with glowing teal dots",
	"Lights the cave puddles"
)
S(
	"pale_cavefish",
	"Pale Cavefish",
	"uncommon",
	"fish",
	{ "#F2D8E0", "#FFF2F5", "#E8A0B8" },
	{ bl = 1.1 },
	{ "no_eyes", "long_fins" },
	"Eyeless pink fish with trailing fins",
	"Swims in the still pools"
)
S(
	"frillgill_axolotl",
	"Frillgill Axolotl",
	"rare",
	"lizard",
	{ "#F5B8D0", "#FFE0EC", "#E0408A" },
	{ bl = 1.0, hs = 1.45, tail = "fin", wideHead = true },
	{ "gills" },
	"Wide head with three paired frilly gills",
	"Smiles from the grotto pools"
)
S(
	"puffcap_frog",
	"Puffcap Frog",
	"rare",
	"frog",
	{ "#6AB88A", "#C8F2D8", "#F2E06B" },
	{ hs = 1.15, bw = 0.85, bh = 1.45 },
	{ "puff_throat", "toe_pads" },
	"A throat that puffs into a glowing bubble",
	"Sings in the echo chamber"
)
S(
	"olm_drifter",
	"Olm Drifter",
	"epic",
	"serpent",
	{ "#F2E0D2", "#FFF5EE", "#F2A0A8" },
	{ segs = 7, hs = 1.15, legs = true, olm = true, gillScale = 0.55, snout = "long" },
	{ "gills" },
	"A long pale olm with tiny legs",
	"Drifts in underground streams"
)
S(
	"lantern_salamander",
	"Lantern Salamander",
	"epic",
	"lizard",
	{ "#2A3A4A", "#4A6A7A", "#F2E06B" },
	{ bl = 1.2, tail = "long" },
	{ "tail_lantern" },
	"Carries a glowing lantern on its tail",
	"Lights the way through the vault"
)
S(
	"fungus_tortoise",
	"Fungus Tortoise",
	"epic",
	"turtle",
	{ "#6A5A4A", "#8A7A6A", "#E86FB3" },
	{ hs = 0.9, bh = 0.72, bw = 1.15 },
	{ "mushroom_shell" },
	"A forest of pink mushrooms on its shell",
	"Has not moved in a hundred years"
)
-- spec rev 145 (owner 2026-12-08: an Epic eye pet that spawns at night in the Grotto): an original
-- flying eye (PetParts/Plans flyingEye), night only (CONDITIONS), Bestiary number 121
S(
	"glimmeye",
	"Glimmeye",
	"epic",
	"bat",
	{ "#7B62C9", "#C9B8F5", "#56E8D0" },
	{ eye = true },
	{},
	"One big glowing eye on little moth wings",
	"Peeks out of the grotto after dark"
)
S(
	"hypno_chameleon",
	"Hypno Chameleon",
	"legendary",
	"lizard",
	{ "#6AD08A", "#F2E06B", "#B86AF0" },
	{ bl = 1.1, ll = 1.2, tail = "spiral", s = 1.2 },
	{ "cone_eyes", "head_casque" },
	"Spiral tail and turret eyes",
	"Changes colour when watched"
)
S(
	"gilled_hellbender",
	"Gilled Hellbender",
	"legendary",
	"lizard",
	{ "#5A4A3A", "#8A7A62", "#E0A060" },
	{ bl = 1.2, bh = 0.6, bw = 1.4, hs = 1.2, tail = "fin", s = 1.25, wideHead = true },
	{ "skin_folds" },
	"Flat as a doormat with wrinkly skin folds",
	"Lurks under the flattest stones"
)
S(
	"myco_basilisk",
	"Myco Basilisk",
	"mythic",
	"lizard",
	{ "#4A3A6A", "#8A6AB8", "#F2E06B" },
	{ bl = 1.3, ll = 1.1, hind = 1.5, hd = -0.45, tail = "long", s = 1.35 },
	{ "crown_crest", "back_sail" },
	"A crowned lizard with a mushroom sail",
	"Rules the grotto throne"
)
S(
	"spore_dragon",
	"Spore Dragon",
	"mythic",
	"quad",
	{ "#7A5AB8", "#B89CF0", "#F28AC8" },
	{ ll = 0.95, bl = 1.25, ears = "none", tail = "long", snout = "long", s = 1.35 },
	{ "wings_cap" },
	"Wings made of mushroom caps",
	"Sneezes clouds of glowing spores"
)
S(
	"axolotl_king",
	"Starlight Axolotl King",
	"celestial",
	"lizard",
	{ "#C8B8FF", "#F2ECFF", "#8AE0FF" },
	{ bl = 1.1, hs = 1.5, tail = "fin", s = 1.45, wideHead = true },
	{ "gills_crown", "star_spots" },
	"A crown of starry gills",
	"Glows in the deepest pool"
)
S(
	"grotto_hydra",
	"Grotto Hydra",
	"transcendent",
	"hydra",
	{ "#3A6A5A", "#6AB89A", "#F2E06B" },
	{ s = 1.5 },
	{ "multi_heads" },
	"Three heads on one coiled body",
	"Guards the grotto's oldest pool"
)

-- 7. Polar Observatory: polar species -------------------------------------------------------------
biome("polar")
S(
	"snow_penguin",
	"Snow Penguin",
	"common",
	"penguin",
	{ "#24283A", "#F5F7FA", "#F2A23D" },
	{},
	{},
	"A waddling penguin with orange feet",
	"Slides between the pillars"
)
S(
	"arctic_kit",
	"Arctic Fox Kit",
	"uncommon",
	"quad",
	{ "#E8EEF5", "#FFFFFF", "#2A2E3A" },
	{ s = 0.9, ll = 0.75, ears = "round", tail = "fluffy", snout = "short" },
	{ "fluff_collar" },
	"A snowball of fluff with a sweeping white tail",
	"Curls up in snowdrifts"
)
S(
	"puffin_scout",
	"Puffin Scout",
	"rare",
	"penguin",
	{ "#24242A", "#F5F5F5", "#F2622E" },
	{ s = 0.9, bw = 1.2, bh = 0.8, hs = 1.1, hd = 0.12, tucked = true },
	{ "striped_beak" },
	"A big striped beak",
	"Scouts the observatory roof"
)
S(
	"walrus_pup",
	"Walrus Pup",
	"epic",
	"seal",
	{ "#B07A5A", "#D8A888", "#F5EEDC" },
	{ s = 1.1, bw = 1.46, lounging = true },
	{ "tusks", "whiskers" },
	"Two ivory tusks and a bristly moustache",
	"Flops on the cobalt slabs"
)
S("snow_hare", "Snow Hare", "epic", "sitter", { "#F2F5FA", "#FFFFFF", "#2A2E3A" }, {
	hs = 0.95,
	ears = "long",
	tail = "fluffy",
	snout = "short",
	feet = 1.6,
	bw = 0.86,
	bh = 1.14,
	earSweep = 40,
	earFan = 8,
}, { "ear_tips" }, "Huge snowshoe feet and black ear tips", "Bounds across the ring")
S("polar_cub", "Polar Bear Cub", "legendary", "quad", { "#F2F2EC", "#FFFFFF", "#2A2A2E" }, {
	ll = 0.7,
	bl = 1.0,
	bw = 1.15,
	bh = 1.05,
	hs = 1.15,
	ears = "tiny",
	tail = "stub",
	snout = "muzzle",
	paws = 1.2,
	s = 1.2,
}, { "scarf" }, "A bear cub in a red knitted scarf", "Tumbles near the telescope")
S(
	"beluga",
	"Beluga",
	"legendary",
	"whale",
	{ "#EEF2F8", "#FFFFFF", "#C8D2E2" },
	{ s = 1.2, round = true, bw = 0.8, bl = 1.1, taper = true },
	{ "melon_head" },
	"A bulging melon forehead",
	"Sings under the ice rings"
)
S("musk_ox", "Musk Ox", "legendary", "quad", { "#4A3A2E", "#7A6A5A", "#E8DCC8" }, {
	ll = 0.7,
	bl = 1.15,
	bw = 1.3,
	bh = 1.15,
	hd = 0.74,
	hump = 0.84,
	ears = "none",
	tail = "stub",
	snout = "flat",
	s = 1.25,
}, { "shaggy_skirt", "horns_helmet" }, "A shaggy skirt and helmet horns", "Braves the coldest wind")
S(
	"aurora_reindeer",
	"Aurora Reindeer",
	"mythic",
	"quad",
	{ "#A88A6A", "#F2E8D8", "#8AF2C8" },
	{ ll = 1.05, bl = 1.2, bw = 1.25, neck = 0.45, ears = "pointy", tail = "stub", snout = "long", s = 1.3 },
	{ "aurora_antlers" },
	"Antlers that glow like the aurora",
	"Grazes under the northern lights"
)
S(
	"ice_wyvern",
	"Ice Wyvern",
	"mythic",
	"wyvern",
	{ "#8AB8F2", "#E0F0FF", "#3A5AA8" },
	{ s = 1.35 },
	{ "wings_bat", "horns_straight" },
	"Two legs, frost wings and a crystal tail",
	"Perches on the dome"
)
S(
	"comet_seal",
	"Comet Seal",
	"celestial",
	"seal",
	{ "#3A4A8A", "#8AA0E0", "#FFF2A0" },
	{ s = 1.3 },
	{ "star_tail", "star_spots" },
	"A seal with a comet trail for a tail",
	"Slides across the night sky mirror"
)
S(
	"star_mammoth",
	"Star Mammoth",
	"celestial",
	"quad",
	{ "#5A4A6A", "#8A7AA0", "#F5EEDC" },
	{ ll = 1.4, bl = 1.25, bw = 1.4, bh = 1.35, hump = 0.25, ears = "wide", tail = "stub", snout = "trunk", s = 1.45 },
	{ "tusks_curved", "shaggy_skirt", "star_spots" },
	"Curved tusks and a coat full of stars",
	"Walks the observatory ring once a night"
)
S(
	"starlight_moth",
	"Starlight Moth",
	"celestial",
	"insect",
	{ "#2A2E5A", "#5A6AB8", "#FFF2A0" },
	{ wings = "luna", tails = true, plumes = true, fluff = true, hs = 0.95, s = 1.4 },
	{ "constellation_wings", "feather_antennae" },
	"Constellations drawn on its wings",
	"Follows the telescope's beam"
)
S(
	"aurora_leviathan",
	"Aurora Leviathan",
	"transcendent",
	"serpent",
	{ "#2A3A6A", "#5ADAC8", "#B89CFF" },
	{ segs = 10, hs = 1.35, s = 1.5, finned = true },
	{ "aurora_fins", "horns_straight" },
	"A sky serpent with ribbon fins of light",
	"Swims through the aurora"
)
S("eclipse_owlbear", "Eclipse Owlbear", "transcendent", "quad", { "#3A3442", "#6A6278", "#F2C14E" }, {
	ll = 0.71,
	legD = 0.85,
	bl = 1.28,
	bw = 1.6,
	bh = 1.35,
	hs = 1.25,
	hd = 0.21,
	shoulder = 0.28,
	ears = "nub",
	tail = "none",
	snout = "hook",
	paws = 1.4,
	s = 1.5,
}, { "face_disc", "eclipse_ring" }, "Half bear, half owl, with eclipse-ringed eyes", "Wakes only during an eclipse")

-- 8. Sanctuary of the First Thaw: mythic and divine beings ----------------------------------------
biome("sanctum")
S(
	"shrine_sparrow",
	"Shrine Sparrow",
	"common",
	"bird",
	{ "#A8805A", "#F2E2C8", "#E0A93A" },
	{ hs = 1.0, snout = "beak", tail = "fan", ll = 0.6, s = 0.85 },
	{ "gold_band" },
	"A sparrow with a gold neck band",
	"Hops along the white terraces"
)
S(
	"temple_mouse",
	"Temple Mouse",
	"uncommon",
	"sitter",
	{ "#D8CEC2", "#F5F0EA", "#E0A93A" },
	{ s = 0.8, hs = 1.15, ears = "round_big", tail = "whip", snout = "short" },
	{ "bell_collar" },
	"Big round ears and a golden bell",
	"Rings the shrine bells"
)
S(
	"jade_carp",
	"Jade Carp",
	"rare",
	"fish",
	{ "#3FAE7A", "#B8F2D0", "#E0A93A" },
	{ bl = 1.25 },
	{ "barbels", "scales_gold" },
	"Jade scales and long whisker barbels",
	"Circles the Scar's pond"
)
S(
	"guardian_lion_pup",
	"Guardian Lion Pup",
	"epic",
	"quad",
	{ "#E0B070", "#F5E2B8", "#3AA07A" },
	{ ll = 0.85, hs = 1.25, ears = "round", tail = "fluffy", snout = "flat" },
	{ "curl_mane" },
	"A curly stone-lion mane",
	"Sits by the golden frame"
)
S(
	"cloud_crane",
	"Cloud Crane",
	"legendary",
	"crane",
	{ "#F5F7FA", "#2A2A2E", "#E0402A" },
	{ s = 1.3 },
	{ "red_crown" },
	"Stilt legs, long neck and a red crown",
	"Dances on the highest terrace"
)
S(
	"dream_tapir",
	"Dream Tapir",
	"mythic",
	"quad",
	{ "#2A2A36", "#F2F2F5", "#B89CFF" },
	{ ll = 0.85, bl = 1.2, bh = 1.1, ears = "round", tail = "stub", snout = "trunk", s = 1.3 },
	{ "saddle_white", "dream_bubbles" },
	"Black and white, blowing dream bubbles",
	"Eats bad dreams at the shrine"
)
S(
	"golden_monkey",
	"Golden Monkey",
	"mythic",
	"sitter",
	{ "#E8A83A", "#F5D8A0", "#5ABCE0" },
	{ hs = 1.05, ears = "side", tail = "curl_long", snout = "none", arms = "long", seat = true, s = 1.3 },
	{ "blue_face" },
	"Golden fur, blue face and a curling tail",
	"Swings from the golden frame"
)
S(
	"halo_unicorn",
	"Halo Unicorn",
	"celestial",
	"quad",
	{ "#F5F2FA", "#FFFFFF", "#E0A93A" },
	{ ll = 1.4, bl = 1.1, neck = 0.8, ears = "pointy", tail = "fluffy", snout = "long", s = 1.4 },
	{ "horn_single", "halo", "mane" },
	"A spiral horn and a floating halo",
	"Grazes where light touches the terraces"
)
S(
	"moon_rabbit",
	"Moon Rabbit",
	"celestial",
	"sitter",
	{ "#E8ECF8", "#FFFFFF", "#F2D06B" },
	{ hs = 1.1, bw = 0.85, bh = 1.25, ears = "long", tail = "fluffy", snout = "short", arms = true, s = 1.35 },
	{ "crescent_back", "mortar" },
	"Holds a mortar, a crescent moon behind it",
	"Pounds moon-cakes at midnight"
)
S(
	"star_koi_dragon",
	"Star Koi Dragon",
	"celestial",
	"serpent",
	{ "#F25A3A", "#FFFFFF", "#E0A93A" },
	{ segs = 9, hs = 1.25, s = 1.45, finned = true, fishTail = true },
	{ "barbels", "horns_straight" },
	"A koi becoming a dragon",
	"Leaps the Scar's waterfall"
)
S("sphinx_cat", "Sphinx Cat", "transcendent", "quad", { "#D8B07A", "#F2DCB0", "#2A5ABC" }, {
	ll = 0.3,
	bl = 1.2,
	bw = 1.05,
	bh = 0.95,
	hs = 1.0,
	neck = 0.45,
	lie = true,
	ears = "tiny",
	tail = "cat",
	snout = "short",
	wingPose = "sphinx",
	s = 1.55,
}, { "headdress", "wings_feather" }, "A striped headdress and folded wings", "Asks riddles at the gate")
S(
	"seraph_owl",
	"Seraph Owl",
	"transcendent",
	"owl",
	{ "#FFF5E0", "#FFFFFF", "#E0A93A" },
	{ hs = 1.1, ears = "none", talons = true, bill = "seated", s = 1.55 },
	{ "heart_face", "six_wings" },
	"An owl with six golden wings",
	"Watches over the first thaw"
)
S(
	"templeback",
	"Templeback Tortoise",
	"divine",
	"turtle",
	{ "#7A8A6A", "#E8E2D2", "#E0A93A" },
	{ hs = 0.9, s = 1.8, bh = 1.25, bw = 1.25 },
	{ "temple_shell" },
	"A stepped temple stands on its shell",
	"Carried the first shrine on its back"
)
S(
	"dawnmane_qilin",
	"Dawnmane Qilin",
	"divine",
	"quad",
	{ "#F2C14E", "#FFF2D2", "#E0402A" },
	{
		ll = 1.14,
		bl = 1.28,
		neck = 0.59,
		ears = "pointy",
		tail = "fluffy",
		snout = "long",
		s = 1.75,
		bw = 1.1,
		bh = 1.13,
	},
	{ "sun_crown", "scales_gold", "horns_straight" },
	"A crown of sun spikes and golden scales",
	"Walks out of the sunrise"
)
S(
	"lanternwhale",
	"Lanternwhale",
	"divine",
	"whale",
	{ "#3A4A8A", "#C8D8FF", "#F2D06B" },
	{ s = 1.9, bl = 1.25, sky = true },
	{ "lantern_fin" },
	"A sky whale with a lantern on its fin",
	"Lights the Scar's sky once a season"
)

-- Spec rev 148 (docs/notes/BESTIARY-148.md): 31 species, Bestiary #122-#152, in one block per art
-- batch (§8). Batch 0 (BST-00) owns the id, name, rarity, zone, text, size class, number, conditions,
-- talents and skills; an art batch edits only its own block's recipe fields (plan, c, p, fx). Until
-- then each species stands on an existing plan and existing fx (its target plan is in the JSON).

-- rev 148 batch A: slimes (BST-01) ------------------------------------------------------------
-- BST-01 recipes (batch A owns plan, c, p and fx here): the jelly slime body (Plans.blob `slime`: c is
-- the glass shell, the heart and the topper's accent; bw widens it, bh makes it taller) and one zone
-- topper each from PetParts/FxSlime.
biome("coral")
S(
	"tidepool_slime",
	"Tidepool Slime",
	"common",
	"blob",
	{ "#4FD1C5", "#2E9C8F", "#F49AB0" },
	{ slime = true, bw = 1.02, bh = 0.87, bl = 0.98, domeW = 0.64, eyesApart = 0.49 },
	{ "slime_tide_shell" },
	"A little seashell sticks to its head",
	"Wobbles from puddle to puddle"
)
biome("pine")
S(
	"sap_slime",
	"Sap Slime",
	"common",
	"blob",
	{ "#E0A040", "#8A5A1E", "#3E6B3A" },
	{ slime = true, bw = 0.78, bh = 1.29, bl = 0.9, domeW = 0.57, pool = 1.22, eyesUp = 0.07 },
	{ "slime_sap_sprig" },
	"A pine cone is stuck in its sticky top",
	"Sticks to anything it bumps"
)
biome("grotto")
S(
	"glowcap_slime",
	"Glowcap Slime",
	"common",
	"blob",
	{ "#9A6BD8", "#4A2A78", "#6FF0C8" },
	{ slime = true, bw = 0.75, bh = 0.89, bl = 0.85, domeW = 0.92, pool = 0.88, eyesApart = 0.46 },
	{ "slime_glowcap" },
	"A tiny glowing mushroom grows on top",
	"Glows brighter when it hops"
)
biome("grotto")
S(
	"crowned_slime",
	"Crowned Slime",
	"mythic",
	"blob",
	{ "#6A7BE8", "#2E2A78", "#F2C440" },
	{ slime = true, bw = 1.09, bh = 1.13, domeW = 0.86, pool = 0.94, eyesApart = 0.36 },
	{ "slime_crown" },
	"A gold crown sits on its wobbly head",
	"Every slime bows to it"
)
biome("polar")
S(
	"frost_slime",
	"Frost Slime",
	"common",
	"blob",
	{ "#A8DDF5", "#3A6AB0", "#F2F7FF" },
	{ slime = true, bw = 1.37, bh = 0.82, bl = 0.95, domeW = 0.58, pool = 0.88, eyesApart = 0.48 },
	{ "slime_snow_cap" },
	"Wears a little cap of fresh snow",
	"Slides on its belly down every slope"
)
biome("sanctum")
S(
	"gilded_slime",
	"Gilded Slime",
	"common",
	"blob",
	{ "#EFCB5A", "#FFAE2A", "#FFF1C8" },
	{ slime = true, bw = 0.91, bh = 1.12, bl = 0.91, domeW = 0.78, pool = 0.78, core = "glow", eyesApart = 0.44 },
	{ "slime_gilded" },
	"Gold flecks shimmer inside it",
	"Shinier every day"
)

-- rev 148 batch B1: living objects and the centipede (BST-02) ---------------------------------
-- BST-02 recipes (batch B1 owns plan, c, p and fx here; docs/notes/BESTIARY-148-B1.md): the three
-- living objects on PetParts/PlansObject (`form` jar, crate, shrine; c is the object's main colour,
-- its trim and its accent) with one extra each from PetParts/FxConstruct; the centipede on
-- Plans.serpent `centipede` (c brass, copper, dark legs) with its key, gear plates and antennae.
biome("amber")
S(
	"jarling",
	"Jarling",
	"rare",
	"object",
	{ "#C8754A", "#F1DDB5", "#6B3B22" },
	{ form = "jar" },
	{ "jar_beads" },
	"A clay jar that walks on two stubby feet",
	"Rattles when it hops"
)
-- shelved by spec rev 159 (Pets.SHELVED): the recipe and its model stay, the catalogue leaves it out
biome("forge")
S(
	"mimic_crate",
	"Mimic Crate",
	"epic",
	"object",
	{ "#A0703C", "#5A3A1E", "#6B6B70" },
	{ form = "crate" },
	{ "mimic_tongue" },
	"A supply crate with eyes and a happy lid",
	"Hides among crates"
)
biome("forge")
S(
	"clockwork_centipede",
	"Clockwork Centipede",
	"mythic",
	"serpent",
	{ "#C9A04A", "#B5653A", "#4A3A2A" },
	{ centipede = true, segs = 5, hs = 1.0 },
	{ "antennae", "wind_key", "gear_plates" },
	"A wind-up key turns on its back",
	"Ticks as it scurries"
)
biome("sanctum")
S(
	"wandering_bellshrine",
	"Wandering Bellshrine",
	"divine",
	"object",
	{ "#E6E1D3", "#E8B33A", "#C99A3A" },
	{ form = "shrine" },
	{ "shrine_bell" },
	"A bell rings under its little roof",
	"Rings before it vanishes"
)

-- rev 148 batch B2: golems and the armoured Scar beasts (BST-04) ------------------------------
-- The grown golems stand upright on the `golem` plan (PetParts/PlansGolem): a stepped torso, a small
-- head, shoulder blocks, arms ending in big square fists near the ground, stumpy legs; the Forge Golem
-- Pup (quad) is the young one. The Scar's three carry the Hallow crystal (PetParts/Hallow). Identity
-- pieces in PetParts/FxGolem (docs/notes/BESTIARY-148-B2.md).
biome("forge")
S("cobble_golem", "Cobble Golem", "common", "golem", { "#8A8580", "#5C5752", "#FF8A3A" }, {
	bh = 0.55,
	bw = 1.25,
	es = 1.2,
	fist = 1.2,
	hh = 1.43194, -- taller face replaces the same height of torso to keep the ice fit
	hs = 0.9,
	hw = 1.42,
	ll = 0.6,
	sh = 0.95,
	shH = 1.3,
	shStep = 0.2,
	tb = 0.2 * 0.82 / 0.55, -- preserve the old step depth and clearance from the face
	waist = 0.57,
}, { "cobble_seams" }, "A pebble golem with warm glowing seams", "Stomps along the slag heaps")
biome("forge")
S(
	"ironclad_golem",
	"Ironclad Golem",
	"legendary",
	"golem",
	{ "#4A4E57", "#8C929C", "#FF7A2E" },
	{
		aw = 1.1,
		bd = 0.95,
		bh = 1.15,
		bw = 1.05,
		es = 1.05,
		fist = 1.28,
		fistLift = 0.55,
		fistPaint = "s",
		hs = 1.05,
		hw = 1.15,
		ll = 1.6,
		lw = 1.15,
		tb = 0.06,
	},
	{ "ironclad_face", "ironclad_furnace", "ironclad_rivets", "ironclad_chimneys", "ironclad_backplate" },
	"A little furnace glows in its belly",
	"Its belly glows when it is happy"
)
biome("sanctum")
S(
	"shardling",
	"Shardling",
	"uncommon",
	"quad",
	{ "#F4F0FF", "#FFD86A", "#FFF1C8" },
	{ belly = "none", bh = 0.82, bl = 1.08, ears = "none", hs = 0.84, ll = 0.45, snout = "none", tail = "none" },
	{ "shardling_core", "shardling_crystals", "shardling_ears" },
	"Living crystal with a warm core",
	"Chimes when it skitters"
)
biome("sanctum")
S(
	"radiant_sentinel",
	"Radiant Sentinel",
	"epic",
	"golem",
	{ "#E6E1D3", "#BFB59A", "#E8B33A" },
	{
		aw = 1.05,
		bd = 0.95,
		bh = 1.25,
		bw = 1.12,
		es = 1.3,
		fist = 1.2,
		fistLift = 0.8,
		hand = "open",
		hh = 1.15,
		hs = 1.1,
		ll = 1.7,
		lw = 1.1,
		sh = 1.3,
		waist = 0.3,
		ws = 0,
	},
	{ "sentinel_helm", "sentinel_core", "sentinel_crystals" },
	"A stone guardian with a glowing heart",
	"Stands guard by the great tree"
)
biome("sanctum")
S(
	"shieldhorn",
	"Shieldhorn",
	"legendary",
	"quad",
	{ "#A0825C", "#D9D2BF", "#E8B33A" },
	{
		belly = "none",
		bh = 0.9,
		bl = 1.25,
		bw = 1.55,
		ears = "none",
		hs = 1.2,
		legD = 0.8,
		ll = 0.42,
		snout = "none",
		tail = "none",
	},
	{ "shieldhorn_beak", "shieldhorn_frill", "shieldhorn_horns", "shieldhorn_plates" },
	"A shield-like frill with a glowing gem",
	"Charges, then stops to sniff flowers"
)

-- rev 148 batch C: the turned woodland (BST-03) -----------------------------------------------
-- Five Birch originals turned by the Radiant Scar's light (docs/notes/BESTIARY-148.md §3, the Hallow
-- look): a cream and gold coat and Hallow crystals that change the silhouette (PetParts/Hallow,
-- PetParts/FxHallow). Giltbun - Mossbun, Glintfox - Fernfox, Prismquill - Barkquill, Gildhorn Stag -
-- Silverbirch Stag, Lumenbark Bear - Elderbark Bear.
biome("sanctum")
S(
	"giltbun",
	"Giltbun",
	"common",
	"sitter",
	{ "#EDE3CF", "#FFF8EA", "#D9A441" },
	{ hs = 1.12, bw = 1.2, bh = 0.8, ears = "long", tail = "fluffy", snout = "short", feet = 1.2 },
	{ "crystal_ear_tips", "gold_veins_ears", "crystal_tail_tip" },
	"Crystal tips grow on its ears",
	"Its ears chime when it hops"
)
biome("sanctum")
S(
	"glintfox",
	"Glintfox",
	"uncommon",
	"quad",
	{ "#C8693A", "#F4E6CC", "#3A2A20" },
	{ ears = "huge", ll = 0.95, snout = "long", tail = "none", s = 1.0 },
	{ "crystal_tail", "crystal_ruff", "gold_veins_legs" },
	"Its tail is half crystal",
	"Leaves a glint where it turns"
)
biome("sanctum")
S("prismquill", "Prismquill", "rare", "quad", { "#6E4C30", "#F6E9D0", "#3A2A1C" }, {
	bh = 0.85,
	bl = 0.95,
	hs = 0.92,
	hd = 0.22,
	hw = 0.91,
	ears = "tiny",
	ll = 0.42,
	snout = "long",
	tail = "none",
	paleHead = true,
}, { "crystal_quills" }, "Every quill is a little crystal", "Curls into a glittering ball")
biome("sanctum")
S(
	"gildhorn_stag",
	"Gildhorn Stag",
	"epic",
	"quad",
	{ "#EDE6D8", "#FFF8EC", "#B8862E" },
	{
		bl = 1.1,
		bw = 0.9,
		ears = "deer",
		legD = 0.56,
		legF = 0.38,
		ll = 1.5,
		neck = 0.75,
		snout = "long",
		tail = "stub",
	},
	{ "crystal_antlers", "crystal_pendant", "gold_leaf_spots" },
	"Its antlers have turned to crystal",
	"Its antlers glow at dusk"
)
biome("sanctum")
S(
	"lumenbark_bear",
	"Lumenbark Bear",
	"mythic",
	"sitter",
	{ "#DDB57A", "#FFF1D6", "#4A3222" },
	{ arms = true, bw = 1.8, bh = 0.88, feet = 1.7, ears = "nub", hs = 1.0, snout = "muzzle", tail = "stub", s = 1.2 },
	{ "lumen_sapling" },
	"A crystal sapling grows on its back",
	"Naps in the great tree's light"
)

-- rev 148 batch D: plants, the wisp and the mist steed (BST-05) -------------------------------
-- BST-05 recipes (batch D owns plan, c, p and fx here; docs/notes/BESTIARY-148-D.md): the plant plan
-- (PetParts/PlansPlant, `form` seed / mushroom / bloom), the spirit plan (PetParts/PlansSpirit, `form`
-- wisp; c: the pale flame, the deeper edge, the glow) and the Mist Steed, a quad foal (short body, long
-- legs, a big long head; c: coat, belly, hooves) with the mist fx of
-- PetParts/FxSpirit.
biome("birch")
S(
	"sproutling",
	"Sproutling",
	"common",
	"plant",
	{ "#C9A26B", "#F2E3C4", "#7CC15A" },
	{ form = "seed" },
	{ "soft_blush" },
	"Two fresh leaves sprout from its head",
	"Pops up where the ice melts"
)
biome("pine")
S(
	"will_o_wisp",
	"Will-o'-Wisp",
	"rare",
	"spirit",
	{ "#9FF5E6", "#4FC7C0", "#2FE0CC" },
	{ form = "wisp" },
	{ "soft_blush" },
	"A floating teal flame with a sleepy face",
	"Glimmers just out of reach"
)
biome("grotto")
S(
	"capling",
	"Capling",
	"uncommon",
	"plant",
	{ "#EDE1C8", "#C04A6A", "#F4E8D0" },
	{ form = "mushroom" },
	{ "soft_blush" },
	"A little mushroom that walks on its roots",
	"Tips its cap to say hello"
)
biome("grotto")
S(
	"snapbloom",
	"Snapbloom",
	"epic",
	"plant",
	{ "#E0508A", "#4FAA5A", "#FFB3C8" },
	{ form = "bloom" },
	{},
	"Its bud snaps shut like a little mouth",
	"Snaps at fireflies, never at you"
)
biome("polar")
S(
	"mist_steed",
	"Mist Steed",
	"legendary",
	"quad",
	{ "#A9BCD6", "#E6EEF6", "#5E6F86" },
	{
		bl = 0.82,
		bh = 0.95,
		bw = 0.88,
		ll = 1.95,
		hs = 1.25,
		hw = 0.76,
		hl = 1.18,
		neck = 1.15,
		ears = "none",
		snout = "none",
		tail = "none",
	},
	{ "mist_foal_head", "mist_mane", "mist_tail", "mist_hooves" },
	"Its mane and tail are drifting mist",
	"Gallops off into the fog"
)

-- rev 148 batch E: critters (BST-06) ----------------------------------------------------------
-- Recipes of batch E (plan, c, p, fx; docs/notes/BESTIARY-148-E.md). The identity pieces are fx in
-- PetParts/FxCritter; the bee body and the scarab's pushed block are options of Plans.insect.
biome("birch")
-- a plush gold bee with two dark stripes, a cream ruff, clear cream wings and a tiny crown
S(
	"honey_queen",
	"Honey Queen",
	"epic",
	"insect",
	{ "#F2B630", "#FFF6E0", "#4A3420" },
	{ bee = true },
	{ "queen_crown" },
	"A tiny crown sits between its antennae",
	"Hums a tune the whole hive knows"
)
biome("amber")
-- a bronze beetle with a green shell and a gold horn, pushing a glowing amber block as tall as it
S(
	"glowball_scarab",
	"Glowball Scarab",
	"rare",
	"insect",
	{ "#7FA04A", "#E0B43C", "#5A3E1E" },
	{ hs = 1, headLift = 0.58, ball = 1.0 },
	{ "scarab_glowball", "scarab_horn" },
	"Pushes a glowing ball of amber",
	"Never lets go of its ball"
)
biome("coral")
-- a round deep-blue fish with big eyes and a glowing lure on a bent stalk
S(
	"glowlure_angler",
	"Glowlure Angler",
	"uncommon",
	"fish",
	{ "#2E4C8C", "#BFD6F2", "#5A7FC8" },
	{ bw = 1.3, bh = 1.05, bl = 0.8 },
	{ "angler_lure" },
	"A little lantern dangles over its nose",
	"Follows its own light"
)
biome("polar")
-- a round white pika with small grey-blue ears, a pink nose and a tuft of dry grass in its mouth
S(
	"drift_pika",
	"Drift Pika",
	"uncommon",
	"sitter",
	{ "#F2F5FA", "#E3E9F1", "#F2A0B4" },
	{ hs = 1.18, bw = 1.2, bh = 0.62, feet = 0.8, ears = "none", tail = "none", snout = "short" },
	{ "pika_ears", "pika_grass" },
	"Carries a tuft of dry grass everywhere",
	"Squeaks and darts between drifts"
)
biome("polar")
-- a navy beetle with star specks and brass rings carrying a sun and two planets over its shell
S(
	"orrery_beetle",
	"Orrery Beetle",
	"rare",
	"insect",
	{ "#2A3A6E", "#FFF1B8", "#22305A" },
	{ hs = 0.95 },
	{ "orrery_rings" },
	"Tiny planets circle over its shell",
	"Hums when the stars come out"
)
biome("sanctum")
-- a pale stone guardian cat sitting upright, gold ear tips, a stone lantern on its back
S(
	"lantern_watchcat",
	"Lantern Watchcat",
	"rare",
	"sitter",
	{ "#D8D2C2", "#EEE9DE", "#E8B33A" },
	{ hs = 0.92, bw = 0.95, bh = 1.0, ears = "pointy", tail = "long", snout = "none", arms = "long" },
	{ "watchcat_face", "watchcat_lantern" },
	"A stone cat with a lantern on its back",
	"Keeps watch over the path"
)

-- Fairy companions share an upright body plan and have their own outfits and wings.
biome("grotto")
S(
	"moon_maid",
	"Moon Maid",
	"celestial",
	"heroine",
	{ "#1C1D25", "#FFFDF5", "#C8E7F6" },
	{},
	{},
	"A white apron over a black dress and a calm gaze",
	"Keeps the paths beneath the mushrooms tidy"
)
biome("polar")
S(
	"cloud_courier",
	"Cloud Courier",
	"celestial",
	"heroine",
	{ "#71BDE8", "#F7E8FD", "#FFD788" },
	{},
	{},
	"Carries a little star satchel",
	"Delivers letters across the snow"
)
biome("sanctum")
S(
	"aurora_princess",
	"Aurora Princess",
	"celestial",
	"heroine",
	{ "#45BFB2", "#E5FFF5", "#FFD6F1" },
	{},
	{},
	"Wears a tiny tiara over a rose braid",
	"Drifts along the Scar's golden paths"
)

biome("forge")
S(
	"sir_briar",
	"Princess Boris",
	"legendary",
	"heroine",
	{ "#F75C9A", "#FFD1E7", "#FFBD55" },
	{},
	{},
	"A full beard, a rose bow and a pair of frost-tipped wings",
	"Guards the last rose in the Forge"
)

biome("forge")
S(
	"kilncoil",
	"Kilncoil",
	"epic",
	"serpent",
	{ "#2565B3", "#41D9C5", "#FF932E" },
	{ kilncoil = true },
	{},
	"A chain of blue ceramic rings around a glowing furnace",
	"Glides over the cooling channels of the Forge"
)

-- Giant guardians. Their saved Bestiary numbers follow Kilncoil.
biome("forge")
S(
	"caldera_titan",
	"Caldera Titan",
	"celestial",
	"quad",
	{ "#A85427", "#F6BB54", "#FF641D" },
	{},
	{},
	"Twin brass chimneys over a volcanic shell",
	"Watch for two columns of smoke"
)
S(
	"ember_cerberus",
	"Ember Cerberus",
	"celestial",
	"hydra",
	{ "#341C34", "#D95132", "#FFB634" },
	{ s = 1.6 },
	{},
	"Three watchful heads and a tongue of flame for a tail",
	"Listen for three barks at the furnace"
)
biome("grotto")
S(
	"abyss_lantern",
	"Abyss Lantern",
	"celestial",
	"fish",
	{ "#192643", "#347B9B", "#69FFEA" },
	{},
	{},
	"A pair of lures above an armored jaw",
	"Follow the two lights in the dark"
)
S(
	"thorn_regent",
	"Thorn Regent",
	"transcendent",
	"quad",
	{ "#283D38", "#8DA749", "#FFBF54" },
	{},
	{},
	"An ape with thorny fists and a living crown",
	"Look for crushed stone under the roots"
)
S(
	"moonveil_ray",
	"Moonveil Ray",
	"transcendent",
	"ray",
	{ "#343068", "#9B8AFF", "#A5FFF7" },
	{ s = 1.6 },
	{},
	"Crescent wings trailing a long violet veil",
	"Watch the ceiling above the pools"
)
biome("polar")
S(
	"pale_crown_wyrm",
	"Pale Crown Wyrm",
	"transcendent",
	"serpent",
	{ "#4978B6", "#E7F8FF", "#68E6FD" },
	{},
	{},
	"A curling ice dragon crowned with icicles",
	"Look for spirals in the snow"
)
S(
	"aurora_jelly",
	"Aurora Jelly",
	"transcendent",
	"jelly",
	{ "#6151C9", "#82F6E0", "#FFA3DB" },
	{},
	{},
	"A floating bell with curtains of polar light",
	"Trace the ribbons above the snow"
)
S(
	"thunder_ibex",
	"Thunder Ibex",
	"transcendent",
	"quad",
	{ "#434F70", "#CDF2FF", "#52EFFF" },
	{ s = 1.6 },
	{},
	"Sweeping storm horns tipped with lightning",
	"Listen for thunder on the ridge"
)
biome("sanctum")
S(
	"sundial_mantis",
	"Sundial Mantis",
	"divine",
	"insect",
	{ "#274856", "#FFA0BE", "#FFDD59" },
	{ s = 1.6, wings = "moth" },
	{},
	"A great orchid with folded sickle arms",
	"Find the flower that faces the sun"
)
S(
	"auric_scarab",
	"Auric Scarab",
	"divine",
	"insect",
	{ "#114368", "#55E6CF", "#F4B538" },
	{ wings = "moth" },
	{ "wings_feather" },
	"A gold and opal shell opening like a sunrise",
	"Watch the gold beneath the canopy"
)
S(
	"chime_hare",
	"Chime Hare",
	"divine",
	"sitter",
	{ "#EBE2FF", "#AE88EC", "#FFC959" },
	{},
	{},
	"Long lavender ears adorned with golden chimes",
	"Listen for a chime among the roots"
)
S(
	"astrolabe_crane",
	"Astrolabe Crane",
	"divine",
	"bird",
	{ "#F3F1DC", "#34478B", "#FFC745" },
	{ wings = "feather" },
	{},
	"Ivory wings framing a golden star arc",
	"Follow the moving arc of gold"
)

biome("grotto")
S(
	"veiled_eye",
	"Eye of NØ//13",
	"transcendent",
	"bat",
	{ "#100C19", "#392338", "#FF274F" },
	{ eye = true },
	{},
	"A single garnet iris surrounded by black wings",
	"Watch for a red glint deep in the caves"
)

-- Size class of every species (spec rev 38; the full table with reasons is in design/DECISIONS.md).
-- Animals go by what they are; fantasy species by silhouette and lore. Each id is listed once.
-- Spec rev 84 (pet likeness) moved nine: the beaver and the golem pup to small (on four paws), the
-- bellows beetle to tiny, the three tortoises and the crouched sphinx cat to medium (a tortoise is
-- sized by its shell), the drillhorn and the manta (by its disc span) to huge.
-- Moth polish (2026-12-09, Studio QA: the Night Moth was under a stud on its pad): the night moth to
-- small. A class sets a pet's larger dimension, and the moth's is its flat wingspan (5.4 studs at
-- scale 1, the body 1.1 wide), so as tiny its world scale (PetLogic.worldScale) was 0.30 where the
-- other 43 tiny pets' are 0.23-0.65 (median 0.44); as small it is 0.45, its body as big as theirs and
-- its wings past it (the honey queen and the glimmeye are sized by their wings too). The Starlight
-- Moth stays tiny.
local SIZED: { [string]: { string } } = {
	-- mice, shrews, moles, frogs, newts, snails, beetles, moths, grubs, small fish, chicks, owlets
	tiny = {
		"reedling", -- birch
		"puddlehop", -- birch
		"acorn_squeak", -- birch
		"lilynewt", -- birch
		"hootlet", -- birch
		"dusty_mole", -- amber
		"wiggle_grub", -- amber
		"quarry_shrew", -- amber
		"amber_beetle", -- amber
		"minecart_rat", -- amber
		"stripefin", -- coral
		"pinch_crab", -- coral
		"tidestar", -- coral
		"puff_blowfish", -- coral
		"shell_hermit", -- coral
		"bubble_jelly", -- coral
		"coral_seahorse", -- coral
		"pine_bat", -- pine
		"sugar_glider", -- pine
		"firefly_beetle", -- pine
		"ember_salamander", -- forge
		"cinder_chick", -- forge
		"spark_gecko", -- forge
		"bellows_beetle", -- forge
		"spore_snail", -- grotto
		"cap_toad", -- grotto
		"glow_newt", -- grotto
		"pale_cavefish", -- grotto
		"frillgill_axolotl", -- grotto
		"puffcap_frog", -- grotto
		"puffin_scout", -- polar
		"starlight_moth", -- polar
		"shrine_sparrow", -- sanctum
		"temple_mouse", -- sanctum
		"sproutling", -- birch (rev 148)
		"glowball_scarab", -- amber (rev 148)
		"glowlure_angler", -- coral (rev 148)
		"will_o_wisp", -- pine (rev 148)
		"capling", -- grotto (rev 148)
		"drift_pika", -- polar (rev 148)
		"orrery_beetle", -- polar (rev 148)
		"shardling", -- sanctum (rev 148)
		"prismquill", -- sanctum (rev 148)
	},
	-- rabbits, fox kits, otter pups, beavers, penguins, owls, raccoons, monkeys, pups
	small = {
		"moss_bun", -- birch
		"barkquill", -- birch
		"pebbleback", -- birch
		"ripple_otter", -- birch
		"lookout_meerkat", -- amber
		"cheeky_gopher", -- amber
		"tunnel_ferret", -- amber
		"night_moth", -- pine (moth polish 2026-12-09: was tiny, sized by its wingspan)
		"striped_skunk", -- pine
		"masked_raccoon", -- pine
		"moon_owl", -- pine
		"gorge_possum", -- pine
		"pine_marten", -- pine
		"magma_slime", -- forge
		"coal_piglet", -- forge
		"lava_crab", -- forge
		"flare_fennec", -- forge
		"forge_golem_pup", -- forge
		"olm_drifter", -- grotto
		"lantern_salamander", -- grotto
		"hypno_chameleon", -- grotto
		"snow_penguin", -- polar
		"arctic_kit", -- polar
		"snow_hare", -- polar
		"jade_carp", -- sanctum
		"golden_monkey", -- sanctum
		"moon_rabbit", -- sanctum
		"jarling", -- amber (rev 148)
		"tidepool_slime", -- coral (rev 148)
		"sap_slime", -- pine (rev 148)
		"cobble_golem", -- forge (rev 148)
		"mimic_crate", -- forge (rev 148; shelved rev 159)
		"glowcap_slime", -- grotto (rev 148)
		"frost_slime", -- polar (rev 148)
		"gilded_slime", -- sanctum (rev 148)
		"giltbun", -- sanctum (rev 148)
		"glintfox", -- sanctum (rev 148)
		"lantern_watchcat", -- sanctum (rev 148)
	},
	-- fawns, wolves, lynxes, cubs, rams, seal and walrus pups, tortoises, a crouched sphinx cat
	medium = {
		"birch_fawn", -- birch
		"mosscoat_badger", -- birch
		"longsnout", -- amber
		"sunpatch_lynx", -- amber
		"geode_tortoise", -- amber
		"hammerhead_pup", -- coral
		"howl_wolf", -- pine
		"porcupine_grump", -- pine
		"starback_boar", -- pine
		"nightveil_kitsune", -- pine
		"ember_ram", -- forge
		"kiln_tortoise", -- forge
		"gilled_hellbender", -- grotto
		"axolotl_king", -- grotto
		"fungus_tortoise", -- grotto
		"glimmeye", -- grotto (rev 145: by its wing span, as a bat is)
		"walrus_pup", -- polar
		"polar_cub", -- polar
		"comet_seal", -- polar
		"guardian_lion_pup", -- sanctum
		"seraph_owl", -- sanctum
		"sphinx_cat", -- sanctum
		"honey_queen", -- birch (rev 148)
		"ironclad_golem", -- forge (rev 148)
		"snapbloom", -- grotto (rev 148)
		"crowned_slime", -- grotto (rev 148)
		"wandering_bellshrine", -- sanctum (rev 148)
		"moon_maid", -- grotto
		"cloud_courier", -- polar
		"aurora_princess", -- sanctum
		"sir_briar", -- forge
	},
	-- stags, bears, reindeer, big cats, horses, griffins, cranes
	large = {
		-- One Uncommon and one Rare per starting zone, sized for Large ice and wild encounters.
		"fernfox", -- birch
		"dambuilder", -- birch
		"rollshell", -- amber
		"scaleroll", -- amber
		"tide_seal", -- coral
		"inky_octopus", -- coral
		"silverbirch_stag", -- birch
		"elderbark_bear", -- birch
		"reef_turtle", -- coral
		"midnight_puma", -- pine
		"cinder_griffin", -- forge
		"anvil_bull", -- forge
		"solar_phoenix", -- forge
		"myco_basilisk", -- grotto
		"musk_ox", -- polar
		"aurora_reindeer", -- polar
		"ice_wyvern", -- polar
		"eclipse_owlbear", -- polar
		"cloud_crane", -- sanctum
		"dream_tapir", -- sanctum
		"halo_unicorn", -- sanctum
		"dawnmane_qilin", -- sanctum
		"clockwork_centipede", -- forge (rev 148)
		"mist_steed", -- polar (rev 148)
		"radiant_sentinel", -- sanctum (rev 148)
		"gildhorn_stag", -- sanctum (rev 148)
		"shieldhorn", -- sanctum (rev 148)
		"lumenbark_bear", -- sanctum (rev 148)
	},
	-- whales, sea serpents, dragons, the hydra, mammoths, moose, the temple tortoise, the drillhorn,
	-- the manta
	huge = {
		"amberheart_wyrm", -- amber
		"drillhorn", -- amber
		"tusk_narwhal", -- coral
		"highfin_orca", -- coral
		"manta_glider", -- coral
		"pearl_leviathan", -- coral
		"antler_moose", -- pine
		"obsidian_drake", -- forge
		"kilncoil", -- forge
		"spore_dragon", -- grotto
		"grotto_hydra", -- grotto
		"beluga", -- polar
		"star_mammoth", -- polar
		"aurora_leviathan", -- polar
		"star_koi_dragon", -- sanctum
		"templeback", -- sanctum
		"caldera_titan",
		"ember_cerberus",
		"abyss_lantern",
		"thorn_regent",
		"moonveil_ray",
		"pale_crown_wyrm",
		"aurora_jelly",
		"thunder_ibex",
		"sundial_mantis",
		"auric_scarab",
		"chime_hare",
		"astrolabe_crane",
		"veiled_eye",
		"lanternwhale", -- sanctum
	},
}
for classId, ids in SIZED do
	assert(Pets.sizeClassById[classId], `SIZED: unknown size class {classId}`)
	for _, id in ids do
		local sp = Pets.byId[id]
		assert(sp, `SIZED: unknown species {id}`)
		assert(sp.sizeClass == "", `SIZED: {id} listed twice`)
		sp.sizeClass = classId
	end
end
for _, list in { Pets.list, Pets.shelved } do
	for _, sp in list do
		assert(Pets.sizeClassById[sp.sizeClass], `species {sp.id} has no size class (add it to SIZED)`)
	end
end

-- Lookups -----------------------------------------------------------------------------------------

Pets.byBiome = {} :: { [string]: { Species } }
Pets.byBiomeRarity = {} :: { [string]: { [string]: { Species } } }
for _, sp in Pets.list do
	local list = Pets.byBiome[sp.biome]
	if not list then
		list = {}
		Pets.byBiome[sp.biome] = list
	end
	table.insert(list, sp)
	local byR = Pets.byBiomeRarity[sp.biome]
	if not byR then
		byR = {}
		Pets.byBiomeRarity[sp.biome] = byR
	end
	local rl = byR[sp.rarity]
	if not rl then
		rl = {}
		byR[sp.rarity] = rl
	end
	table.insert(rl, sp)
end

function Pets.get(id: string): Species?
	return Pets.byId[id]
end

-- Bestiary numbers (GAME_SPEC §4 Bestiary, ALB-01): index = number, 1-120 in zone order, then
-- rarity, then catalogue order. Never renumbered once released: a new species takes the next number
-- at the end of this list (rev 145: Glimmeye is 121; rev 148: #122-#152 appended in the same zone,
-- rarity, catalogue order). tests/Album.spec.luau pins every id's number.
-- Spec rev 159 (before release, so no player's numbers move): the shelved Mimic Crate (#131 under rev
-- 148) left the numbering, so rev 148's #132-#152 are #131-#151 and the list has no gap. A shelved id
-- sits in the tail below, after every numbered species, and gets no number (0); a new species goes
-- above the tail. Restoring a shelved species (Pets.SHELVED) gives it the next free number and moves no
-- other. Saves hold species ids, never numbers.
Pets.NUMBERED = {
	"birch_fawn",
	"moss_bun",
	"reedling",
	"puddlehop",
	"acorn_squeak",
	"barkquill",
	"lilynewt",
	"fernfox",
	"pebbleback",
	"ripple_otter",
	"hootlet",
	"dambuilder",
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
	"amberheart_wyrm",
	"stripefin",
	"pinch_crab",
	"tidestar",
	"puff_blowfish",
	"shell_hermit",
	"tide_seal",
	"bubble_jelly",
	"coral_seahorse",
	"reef_turtle",
	"inky_octopus",
	"hammerhead_pup",
	"manta_glider",
	"tusk_narwhal",
	"highfin_orca",
	"pearl_leviathan",
	"pine_bat",
	"night_moth",
	"striped_skunk",
	"masked_raccoon",
	"sugar_glider",
	"firefly_beetle",
	"moon_owl",
	"gorge_possum",
	"pine_marten",
	"howl_wolf",
	"porcupine_grump",
	"midnight_puma",
	"antler_moose",
	"starback_boar",
	"nightveil_kitsune",
	"ember_salamander",
	"cinder_chick",
	"magma_slime",
	"coal_piglet",
	"spark_gecko",
	"lava_crab",
	"bellows_beetle",
	"forge_golem_pup",
	"flare_fennec",
	"kiln_tortoise",
	"ember_ram",
	"cinder_griffin",
	"obsidian_drake",
	"anvil_bull",
	"solar_phoenix",
	"spore_snail",
	"cap_toad",
	"glow_newt",
	"pale_cavefish",
	"frillgill_axolotl",
	"puffcap_frog",
	"olm_drifter",
	"lantern_salamander",
	"fungus_tortoise",
	"hypno_chameleon",
	"gilled_hellbender",
	"myco_basilisk",
	"spore_dragon",
	"axolotl_king",
	"grotto_hydra",
	"snow_penguin",
	"arctic_kit",
	"puffin_scout",
	"walrus_pup",
	"snow_hare",
	"polar_cub",
	"beluga",
	"musk_ox",
	"aurora_reindeer",
	"ice_wyvern",
	"comet_seal",
	"star_mammoth",
	"starlight_moth",
	"aurora_leviathan",
	"eclipse_owlbear",
	"shrine_sparrow",
	"temple_mouse",
	"jade_carp",
	"guardian_lion_pup",
	"cloud_crane",
	"dream_tapir",
	"golden_monkey",
	"halo_unicorn",
	"moon_rabbit",
	"star_koi_dragon",
	"sphinx_cat",
	"seraph_owl",
	"templeback",
	"dawnmane_qilin",
	"lanternwhale",
	"glimmeye", -- rev 145
	"sproutling", -- rev 148: #122-#152 (docs/notes/BESTIARY-148.md)
	"honey_queen",
	"jarling",
	"glowball_scarab",
	"tidepool_slime",
	"glowlure_angler",
	"sap_slime",
	"will_o_wisp",
	"cobble_golem",
	"ironclad_golem",
	"clockwork_centipede",
	"glowcap_slime",
	"capling",
	"snapbloom",
	"crowned_slime",
	"frost_slime",
	"drift_pika",
	"orrery_beetle",
	"mist_steed",
	"gilded_slime",
	"giltbun",
	"shardling",
	"glintfox",
	"lantern_watchcat",
	"prismquill",
	"radiant_sentinel",
	"gildhorn_stag",
	"shieldhorn",
	"lumenbark_bear",
	"wandering_bellshrine",
	"moon_maid",
	"cloud_courier",
	"aurora_princess",
	"sir_briar",
	"kilncoil",
	"caldera_titan",
	"ember_cerberus",
	"abyss_lantern",
	"thorn_regent",
	"moonveil_ray",
	"pale_crown_wyrm",
	"aurora_jelly",
	"thunder_ibex",
	"sundial_mantis",
	"auric_scarab",
	"chime_hare",
	"astrolabe_crane",
	"veiled_eye",
	-- shelved (rev 159; Pets.SHELVED): no number while shelved, the next free one when restored
	"mimic_crate",
} :: { string }

Pets.byNumber = {} :: { [number]: Species }
do
	-- the numbered order without the shelved ids (dense: index = number)
	local numbered: { string } = {}
	local seen: { [string]: boolean } = {}
	local tail = false
	for _, id in Pets.NUMBERED do
		local sp = Pets.byId[id]
		assert(sp, `Pets.NUMBERED: unknown species {id}`)
		assert(not seen[id], `Pets.NUMBERED: {id} listed twice`)
		seen[id] = true
		if Pets.SHELVED[id] then
			tail = true
		else
			assert(not tail, `Pets.NUMBERED: {id} is below a shelved species (shelved ids stay at the end)`)
			table.insert(numbered, id)
			sp.number = #numbered
			Pets.byNumber[sp.number] = sp
		end
	end
	Pets.NUMBERED = numbered
	for _, sp in Pets.shelved do
		assert(seen[sp.id], `shelved species {sp.id}: keep it in the NUMBERED tail (its number when restored)`)
	end
end
for _, sp in Pets.list do
	assert(sp.number > 0, `species {sp.id} has no Bestiary number (append it to Pets.NUMBERED)`)
end

-- Bestiary dex entries (spec rev 42, owner 2026-12-04): one or two short sentences, at most 120
-- characters, plain ASCII, about how the animal lives and moves in its zone (archetype, habits, now
-- and then the ice and the thaw). Shown in the entry as soon as the species is found, with no
-- research. Never the `feature` line, never another species' name; every entry unique
-- (tests/Album.spec.luau). The full list for review: docs/notes/BESTIARY-DEX.md.

local DEX: { [string]: string } = {
	veiled_eye = "Every time a scholar writes the name of its owner, the letters rearrange themselves on the page.",
	caldera_titan = "Sneezes in pairs. The first puff clears its chimneys and the second rains warm soot on its friends.",
	ember_cerberus = "Two heads keep watch while the third naps. They have yet to agree on whose turn it is.",
	abyss_lantern = "Guides lost swimmers out of the caves. Few are brave enough to swim between those teeth.",
	thorn_regent = "Can split a boulder with one hand, yet never crushes a berry while feeding the cave birds.",
	moonveil_ray = "Skims the ceiling so quietly that only its reflection gives it away.",
	pale_crown_wyrm = "The oldest icicle in its crown still holds a bubble of air from the first winter.",
	aurora_jelly = "Drifts through the northern lights collecting loose ribbons of color to mend the sky.",
	thunder_ibex = "Catches thunder between its horns. A quiet bleat can start an avalanche.",
	sundial_mantis = "Holds perfectly still at noon. Smaller pets set their clocks by its shadow.",
	auric_scarab = "Carries a little daylight under its shell and releases it when the last leaf falls.",
	chime_hare = "Can hear a seed crack deep underground. Its ears ring once for every new sprout.",
	astrolabe_crane = "Lifts one wing to measure the stars, then guides the last flock home through the dark.",
	-- 1. Birch Backwater
	birch_fawn = "Practises its first big runs along the riverbank, then flops in the clover to rest its knobbly knees.",
	moss_bun = "Hops in neat little circles to flatten a bed of moss, then naps there until the dew wakes it up.",
	reedling = "Waddles off in a hurry whenever it is spotted, quacking orders at nobody in particular.",
	puddlehop = "Never walks if it can hop. It tests every puddle with one big splash before it moves in.",
	acorn_squeak = "Buries acorns all over the backwater and forgets most of them, so little birches sprout wherever it goes.",
	barkquill = "Snuffles for beetles under the leaves at dusk and trots off grumbling if anyone interrupts supper.",
	lilynewt = "Zips through the shallows in quick wiggles and naps wherever the water is warmest.",
	fernfox = "Pounces on dragonflies, misses, and pretends it meant to. Very fast once it decides to leave.",
	pebbleback = "Slow, stubborn and happy. It takes a whole afternoon to cross the stream and enjoys every step.",
	ripple_otter = "Slides down muddy banks on its belly, again and again, squeaking louder every time.",
	hootlet = "Practises flying in short, wobbly loops and lands a little crooked, then hoots as if it was perfect.",
	dambuilder = "Patches the dam every morning, even where nothing leaks, and slaps its tail to call the others to work.",
	silverbirch_stag = "Clears the birch fences in one bound and stops to listen at every snapping twig before it runs on.",
	mosscoat_badger = "Digs cosy burrows under the bank and rearranges its bed of leaves at least ten times a day.",
	elderbark_bear = "Slept through a hundred winters in the ice. Now it hums while it wanders the grove, happy to be warm.",
	-- 2. Amber Quarry
	dusty_mole = "Tunnels so fast the ground ripples behind it, then surfaces blinking, a little surprised by daylight.",
	wiggle_grub = "Wriggles left, wriggles right and somehow ends up behind you. Nobody knows how it does that.",
	lookout_meerkat = "Takes turns on guard duty with its friends and gives a sharp chirp whenever a heat beam glows nearby.",
	cheeky_gopher = "Keeps a secret pantry under every terrace and hops between them all day, checking that nothing is missing.",
	rollshell = "Trundles along the quarry rails like a tiny train and gives a little huff at every corner.",
	quarry_shrew = "Always busy, always hungry. Its tiny feet patter so fast it sounds like rain on the stones.",
	amber_beetle = "Zigzags across the warm rock and hides in cracks that glow the same colour as its back.",
	tunnel_ferret = "Dives into one tunnel and shoots out of another, then bounces about in delight at your puzzled face.",
	scaleroll = "Walks on its back legs with its tail for balance and sniffs out ant trails along the terraces.",
	minecart_rat = "Knows every track in the quarry by heart and races the old carts down the steepest slope just for fun.",
	geode_tortoise = "Hums deep notes that make the crystals ring. It has been crossing the same terrace since last spring.",
	longsnout = "Sleeps all day in a cool burrow and slurps up ants at night with one long, sticky tongue.",
	sunpatch_lynx = "Follows the sunlight around the quarry from rock to rock and pounces on its own shadow.",
	drillhorn = "Charges in straight lines and turns only when it must. Its footsteps shake pebbles off the cliffs.",
	amberheart_wyrm = "Coils and uncoils through the deepest tunnels. Old miners said its warmth kept the ice away.",
	-- 3. Coral Tide
	stripefin = "Darts in and out of the anemones so quickly that it seems to be in two places at once.",
	pinch_crab = "Scuttles sideways at full speed and waves both claws to look much bigger than it really is.",
	tidestar = "Cartwheels across the wet sand when the tide goes out and sticks to the first cool rock it finds.",
	puff_blowfish = "Bounces along the shore in springy hops and blows bubbles at anything it finds interesting.",
	shell_hermit = "Tries on every empty shell it meets and admires itself in the tide pools before choosing one.",
	tide_seal = "Flops along the reef with happy barks and claps its flippers whenever a wave splashes its face.",
	bubble_jelly = "Turns see-through and drifts out of sight, then reappears a little further off as if nothing happened.",
	coral_seahorse = "Bobs upright through the water and turns its head both ways before every careful little dash.",
	reef_turtle = "Paddles the same slow loop around the reef each day and greets every fish it passes.",
	inky_octopus = "Changes colour to match the rocks and slips away through gaps no wider than a coin.",
	hammerhead_pup = "Swims in wide sweeps, swinging its head from side to side to check every corner of the reef.",
	manta_glider = "Flaps slow and wide like a kite in the breeze and does a lazy belly flip at the end of every loop.",
	tusk_narwhal = "Breaks thin ice with a gentle tap of its tusk and sings to the reef in long, low whistles.",
	highfin_orca = "Leads a whole family pod and plays tag with the biggest waves, leaping clear of the water to win.",
	pearl_leviathan = "Shifts its huge coils sideways in a blink and polishes its pearl every night with soft sea foam.",
	-- 4. Pine Gorge
	pine_bat = "Flutters out at sunset in low, looping circles and squeaks to find its way between the pine trunks.",
	night_moth = "Flits toward any warm glow, then dodges away at the last moment as if it changed its mind.",
	striped_skunk = "Polite and very tidy. It stamps its front feet as a warning, but would much rather just trot away.",
	masked_raccoon = "Washes every snack in the stream before eating it, even the ones that were already clean.",
	sugar_glider = "Scampers up a trunk, leaps into the dark and lands on the next tree with a tiny pleased chirp.",
	firefly_beetle = "Flashes secret signals to its friends and zips sideways whenever someone tries to read them.",
	moon_owl = "Glides silently on wide wings and turns its head almost all the way round to keep an eye on you.",
	gorge_possum = "Plays dead when it is startled, peeks to see if you left, then scurries off as fast as it can.",
	pine_marten = "Races up and down the pines like a squirrel in a hurry and never seems to get tired.",
	howl_wolf = "Sings to the moon every night from the same rock and runs the gorge trails with long, easy strides.",
	porcupine_grump = "Huffs and puffs at everything, but secretly loves a good scratch behind the ears.",
	midnight_puma = "Moves without a sound across the cliff ledges and curls up in a sunny spot to sleep all day.",
	antler_moose = "Munches water plants in the cold stream and shakes off icy drips like a giant wet dog.",
	starback_boar = "Snuffles for truffles under the pines and squeals with joy whenever it finds one.",
	nightveil_kitsune = "Plays hide and seek with travellers in the dark and leaves glowing pawprints for them to follow.",
	-- 5. Obsidian Forge
	ember_salamander = "Scurries along the hot pipes and naps curled around the warmest rivet it can find.",
	cinder_chick = "Follows anyone with a heat beam, peeping happily, sure they must be family.",
	magma_slime = "Bounces in gloopy hops and leaves warm footprints that cool into shiny black pebbles.",
	coal_piglet = "Rolls in warm ash for fun and trots after the forge carts, oinking for treats.",
	spark_gecko = "Runs straight up the walls and across the ceiling, chasing sparks as they float up from the anvils.",
	lava_crab = "Scuttles sideways over the glowing cracks and clicks its claws like tiny hammers keeping time.",
	bellows_beetle = "Hides behind its own little clouds, dodges out the other side, then peeks back to see if you noticed.",
	forge_golem_pup = "Clanks around in happy hops, fetches dropped tools for the smiths and wags its stone tail with care.",
	flare_fennec = "Dashes across the hot floor in zigzags so its paws never touch the same tile twice.",
	kiln_tortoise = "Plods through the forge one slow step at a time, and anything left on its shell comes out baked.",
	ember_ram = "Clatters up the steepest ledges on sure little hooves and loves to show off how high it can climb.",
	cinder_griffin = "Prefers running to flying and races the forge carts on its lion legs, wings tucked in tight.",
	obsidian_drake = "Hoards shiny bolts and nuts instead of gold and counts them every evening before it goes to sleep.",
	anvil_bull = "Stomps in rhythm with the smiths' hammers and snorts little smoke rings when it is pleased.",
	solar_phoenix = "Circles low over the furnaces, and wherever its warm shadow passes, the frost melts into puddles.",
	-- 6. Mushroom Grotto
	spore_snail = "Leaves a faint glowing trail, so you can always see where it has been, if not where it went.",
	cap_toad = "Sits perfectly still until you look away, then hops off and hides among real mushrooms.",
	glow_newt = "Scurries through the dark tunnels and lights up brighter whenever it feels brave.",
	pale_cavefish = "Senses the smallest ripple in its pool and slips sideways out of reach before your shadow arrives.",
	frillgill_axolotl = "Waddles off on stubby legs at surprising speed and wiggles its frills when it is happy.",
	puffcap_frog = "Leaps from one mushroom cap to the next and uses the springy ones as trampolines.",
	olm_drifter = "Can wait a very long time without moving, then twists away with one quick flick of its body.",
	lantern_salamander = "Leads lost explorers back to the exit, then scampers off before anyone can say thank you.",
	fungus_tortoise = "So slow that mushrooms sprout on it while it walks. Snails often ride along for the view.",
	hypno_chameleon = "Rolls one eye forward and one eye back, so it always knows exactly where you are.",
	gilled_hellbender = "Wriggles along the bottom of cold streams and breathes through its wrinkly skin.",
	myco_basilisk = "Struts around like a tiny king and sprints across the water on its back legs when it hurries.",
	spore_dragon = "Gardens the grotto in its own way: every mushroom it naps beside grows twice as tall by morning.",
	axolotl_king = "Holds court in the deepest pool and wiggles its royal frills to welcome every newly thawed visitor.",
	grotto_hydra = "Its three heads never agree on which way to go, so it walks slowly and argues the whole time.",
	glimmeye = "Naps all day wrapped in its wings, then flutters out at dusk and blinks at anything that glows.",
	-- 7. Polar Observatory
	snow_penguin = "Belly-slides down every icy slope it finds and waddles straight back up to do it again.",
	arctic_kit = "Pounces nose-first into the snow after sounds it hears below and comes up with a snowy face.",
	puffin_scout = "Marches up and down the roof as if it is in charge and reports every new block with a proud squawk.",
	walrus_pup = "Hauls itself along the slabs and snores so loudly that frost falls off the railings.",
	snow_hare = "Bounds across fresh snow in long zigzag leaps, and its white winter coat hides it perfectly.",
	polar_cub = "Rolls down snowbanks on purpose, then bounces back to the top for another go, giggling all the way.",
	beluga = "Chats in clicks and whistles all day long and swims up close to anyone who will listen.",
	musk_ox = "Huddles with its herd when the wind blows hard, then trots off again, steady and sure.",
	aurora_reindeer = "Trots across the snow on wide hooves that never slip, leaving prints that shimmer for a moment.",
	ice_wyvern = "Sweeps low over the snow in wide circles, and each beat of its wings sprinkles fresh frost.",
	comet_seal = "Scoots along the ice on its belly and makes a wish on every shooting star it sees.",
	star_mammoth = "Remembers the long winter before the first thaw and rumbles old songs to the younger pets at night.",
	starlight_moth = "Zigzags through the cold night air and darts aside whenever anyone tries to cup it in their hands.",
	aurora_leviathan = "Ripples through the night sky in long, lazy waves and slips sideways the moment a heat beam finds it.",
	eclipse_owlbear = "Sleeps for ages, then wakes with a hungry hoot and bounces around looking for honey and berries.",
	-- 8. Sanctuary of the First Thaw
	shrine_sparrow = "Flutters from lantern to lantern each morning and chirps until every bell in the shrine is awake.",
	temple_mouse = "Sweeps the shrine steps with its tail every morning and leaves one crumb out as a thank-you.",
	jade_carp = "Swims calm circles until something startles it, then flicks sideways in a flash of green.",
	guardian_lion_pup = "Practises its fiercest roar in front of the pond, but it always comes out as a squeak.",
	cloud_crane = "Bows to its reflection in the pond and flutters off in low, graceful arcs when anyone gets close.",
	dream_tapir = "Plods along half asleep and hums lullabies through its stubby trunk until everyone nearby yawns.",
	golden_monkey = "Bounces between the roof beams, borrows hats for fun and always gives them back with a bow.",
	halo_unicorn = "Gallops so lightly over the white stones that it leaves no hoofprints, only a little warm glow.",
	moon_rabbit = "Hops up the terrace steps by moonlight and leaves a tiny gift on the top step for whoever comes next.",
	star_koi_dragon = "Twists sideways through the spray of the falls and dives so smoothly it barely makes a ripple.",
	sphinx_cat = "Naps in the warmest sunbeam with one eye open and hops down only for someone with a good story.",
	seraph_owl = "Glides in slow, low circles over the Scar and coos softly to any pet that feels lost.",
	templeback = "Walks so gently that not one bell on its back ever rings. Little pets love to nap in its shade.",
	dawnmane_qilin = "Steps so lightly it crosses frozen ponds without a crack, and flowers open wherever it stops.",
	lanternwhale = "Drifts through the sky as slowly as a cloud, and every pet below stops to watch its light pass by.",
	-- rev 148: the 31 new species (#122-#152, docs/notes/BESTIARY-148.md)
	sproutling = "Plants itself in warm puddles at night and wakes up a little taller every morning.",
	honey_queen = "Visits every flower in the backwater before noon and leaves a drop of honey in each frozen one.",
	jarling = "Keeps shiny pebbles under its lid and hops away rattling whenever someone tries to peek inside.",
	glowball_scarab = "Rolls the same glowing ball up and down the quarry all day and naps curled around it at night.",
	tidepool_slime = "Soaks up the tide every morning and squeezes out a little rain whenever it gets too full.",
	glowlure_angler = "Swims with its lantern held high at dusk so lost little fish can find their way home.",
	sap_slime = "Drips down the pine trunks in the afternoon sun and picks up a new needle every time it bounces.",
	will_o_wisp = "Bobs between the pines after dark and blinks away whenever someone tries to follow it home.",
	cobble_golem = "Stacks warm stones into tiny towers by the smelter, then knocks them over and starts again.",
	mimic_crate = "Sits very still among the smithy's supply crates and giggles with its lid when someone walks past.",
	ironclad_golem = "Guards the smithy yard all night and warms its furnace belly on the coals before dawn.",
	clockwork_centipede = "Winds itself up at the smithy every morning and clicks off down the rails until its key stops turning.",
	glowcap_slime = "Grows a new mushroom every time it naps in the damp and shares the old one with the cave toads.",
	capling = "Waddles from puddle to puddle and lifts its cap to drink the drips from the grotto ceiling.",
	snapbloom = "Opens its petals wide to catch glowing spores, then snaps shut and hums while it chews.",
	crowned_slime = "Holds court in the deepest pool of the grotto and wobbles proudly whenever another slime hops by.",
	frost_slime = "Glides across the slick ice on its belly and wobbles back up the slope to do it all again.",
	drift_pika = "Stores dry grass under the observatory steps and squeaks at anyone who walks too close to its pile.",
	orrery_beetle = "Lives in the observatory's old brass instruments and sets its planets turning whenever the sky is clear.",
	mist_steed = "Gallops across the snowfield on foggy nights and leaves hoofprints that fade before morning.",
	gilded_slime = "Soaked up the golden light near the crater and now leaves a faint shining trail wherever it hops.",
	giltbun = "Was a plain woodland bunny until the light reached its burrow, and now its ears ring like tiny bells.",
	shardling = "Skitters around the crater rim, chiming whenever it bumps into a stone, then sits very still to listen.",
	glintfox = "Darts through the turning woods, and the crystal half of its tail flashes every time it changes course.",
	lantern_watchcat = "Sits perfectly still by the old paths all day, then lights its lantern and patrols the woods at dusk.",
	prismquill = "Hid in a crystal patch through the whole spread and came out wearing a coat of shining quills.",
	radiant_sentinel = "Stood by the old path for a thousand years and woke up the day the light reached its heart.",
	gildhorn_stag = "Walks under the great tree and rings its crystal antlers to call the other turned creatures home.",
	shieldhorn = "Grazes along the crater rim and lowers its great frill like a shield whenever something startles it.",
	lumenbark_bear = "Sleeps between the roots of the great tree, and the little sapling on its back grows a new leaf each year.",
	wandering_bellshrine = "Walks the roots of the great tree ringing its bell, and every creature nearby stops to listen.",
	moon_maid = "This fairy sweeps the grotto paths at dusk. She leaves little piles of glowing spores to light the steps.",
	cloud_courier = "She delivers letters by wing, following the observatory lights when the snow covers her route.",
	aurora_princess = "She hangs ribbons from the Scar's branches and twirls in the gold light until her braid comes loose.",
	kilncoil = "When the kilns go dark, it carries a single live coal from furnace to furnace. Its rings whistle as it banks.",
	sir_briar = "He guards the last rose in the Forge. Each dawn he knots a fresh ribbon and cools the petals with his wings.",
}
local LORE: { [string]: string } = {

	giltbun = "Was an ordinary Birch Backwater bunny until the Scar's light turned it. Its ear tips grew bright as little gems.",
	glintfox = "Was an ordinary Birch Backwater fox until the Scar's light turned it. Half its tail grew into one long gem.",
	prismquill = "Was an ordinary Birch Backwater quill-back until the Scar's light turned it. Each quill grew like a gem.",
	gildhorn_stag = "Was an ordinary Birch Backwater stag until the Scar's light turned it. Its antlers grew into gems, tine by tine.",
	lumenbark_bear = "Was an ordinary Birch Backwater bear until the Scar's light turned it. A gem seed on its back grew a sapling.",
	gilded_slime = "Was an ordinary Birch Backwater slime until the Scar's light turned it. Gold flecks grew inside it like gems.",
	shardling = "Was an ordinary Birch Backwater critter until the Scar's light turned it. Gems grew until it sparkled all over.",
	shieldhorn = "Was an ordinary Birch Backwater grazer until the Scar's light turned it. A gem grew right in its frill.",
}
for id, text in LORE do
	local sp = Pets.byId[id]
	assert(sp, `LORE: unknown species {id}`)
	sp.lore = text
end

for id, text in DEX do
	local sp = Pets.byId[id]
	assert(sp, `DEX: unknown species {id}`)
	sp.dex = text
end
for _, list in { Pets.list, Pets.shelved } do
	for _, sp in list do
		assert(sp.dex ~= "", `species {sp.id} has no dex entry (add it to DEX)`)
	end
end

-- Spawn conditions (GAME_SPEC R25, R33, spec rev 39; ZON-04): the launch list. Pine Gorge's night
-- animals spawn only at night; two Polar species only during Aurora Night (weather id "aurora");
-- rev 145: the Grotto's Glimmeye only at night; rev 148: Pine's Will-o'-Wisp only at night, and four
-- Radiant Scar species only in its inner part (area "inner", the Heartwood: R25, rev 147 R46). Until
-- BST-08 wires the part into the roll every roll path passes area "", so those four do not spawn yet.
-- Every tier of a zone keeps a species without conditions and Nightveil Kitsune has none
-- (tests/Catalog.spec, ZON-04-AC1). The server's prize roll picks only species whose conditions hold
-- at that moment (Logic/SpeciesConditions); a block keeps its prize afterwards (R2, R20). Shown in
-- the Bestiary at research level 3.
Pets.CONDITIONS = {
	pine_bat = { time = "night" },
	night_moth = { time = "night" },
	moon_owl = { time = "night" },
	midnight_puma = { time = "night" },
	glimmeye = { time = "night" },
	will_o_wisp = { time = "night" },
	aurora_reindeer = { weather = { "aurora" } },
	starlight_moth = { weather = { "aurora" } },
	-- rev 148: the inner part only (R25 area)
	radiant_sentinel = { area = "inner" },
	gildhorn_stag = { area = "inner" },
	lumenbark_bear = { area = "inner" },
	wandering_bellshrine = { area = "inner" },
} :: { [string]: Conditions }
-- The areas a condition may name and the zone each belongs to (rev 148): "inner" is the Radiant Scar's
-- inner part (rev 147), so its species live in `sanctum`.
Pets.AREAS = { inner = "sanctum" } :: { [string]: string }
for id, cond in Pets.CONDITIONS do
	local sp = Pets.byId[id]
	assert(sp, `CONDITIONS: unknown species {id}`)
	assert(cond.time == nil or cond.time == "day" or cond.time == "night", `CONDITIONS: {id} time`)
	assert(cond.area == nil or Pets.AREAS[cond.area] == sp.biome, `CONDITIONS: {id} area {cond.area} not in its zone`)
	sp.conditions = cond
end

-- Chase twists (R27, ZON-02 Dig, ZON-08 Slide; rev 73): the list lives with the other chase tuning
-- in Config/Archetypes; species carry it here for readers of the catalogue (Field Notes).
for id, twist in Archetypes.TWIST_BY_SPECIES do
	local sp = Pets.byId[id]
	assert(sp, `TWIST_BY_SPECIES: unknown species {id}`)
	assert(Archetypes.TWISTS[twist], `TWIST_BY_SPECIES: {id} has unknown twist {twist}`)
	sp.twist = twist
end

return Pets
