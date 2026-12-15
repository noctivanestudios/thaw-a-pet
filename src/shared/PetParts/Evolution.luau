--!strict
-- EVO-01. The last form grows a species' own anatomy. A tuft, its inlay and its tip
-- move as a unit. A complete wing turns at the same hinge the animator uses.
-- This also works at the forty part ceiling, without emitters, lights or a second rig.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
type Change = (Ctx) -> ()

local function transform(part: BasePart, root: Vector3, rotation: CFrame, factor: number)
	local cf = part.CFrame
	part.Size *= factor
	part.CFrame = CFrame.new(root) * rotation * CFrame.new((cf.Position - root) * factor) * cf.Rotation
end

-- The first named part anchors the group. With a roll, use separate left
-- and right roots and turn both sides outwards by the same amount.
local function grow(names: string, factor: number, roll: number?): Change
	local family = {}
	local stem = string.split(names, " ")[1]
	for name in string.gmatch(names, "%S+") do
		family[name] = true
	end
	return function(ctx: Ctx)
		local roots: { [number]: Vector3 } = {}
		for _, rec in ctx.recs do
			local p = rec.part
			local kind = string.match(p.Name, "^%a+")
			if kind == stem then
				local side = if roll then math.sign(p.CFrame.X) else 0
				if not roots[side] then
					roots[side] = p.CFrame.Position
				end
			end
		end
		for _, rec in ctx.recs do
			local p = rec.part
			local kind = string.match(p.Name, "^%a+")
			if kind and family[kind] then
				local side = if roll then math.sign(p.CFrame.X) else 0
				local root = roots[side] or roots[0] or p.CFrame.Position
				transform(p, root, Kit.R(0, 0, -side * (roll or 0)), factor)
			end
		end
	end
end

-- Individual scales, spines and petals expand at their sockets.
local function flare(names: string, factor: number): Change
	local family = {}
	for name in string.gmatch(names, "%S+") do
		family[name] = true
	end
	return function(ctx: Ctx)
		for _, rec in ctx.recs do
			local p = rec.part
			local kind = string.match(p.Name, "^%a+")
			if kind and family[kind] then
				p.Size *= factor
			end
		end
	end
end

-- The hellbender's fin runs along both tail links. Expanding the root
-- into the rump pins it to the body while the tail swings underneath.
-- Keep the root seated and grow the free end by the same 20% as before.
local function growHellbenderFin(ctx: Ctx)
	for _, rec in ctx.recs do
		local fin = rec.part
		if fin.Name == "TailFin" then
			local extension = fin.Size.Y * 0.2
			fin.CFrame += fin.CFrame.UpVector * (extension / 2)
			fin.Size *= Vector3.new(1.4, 1.2, 1.4)
		end
	end
end

-- The five fox brushes lengthen away from their elbows. Expanding about the
-- centre instead brings the roots of neighbouring brushes into each other.
local function growKitsuneBrushes(ctx: Ctx)
	for _, rec in ctx.recs do
		local tip = rec.part
		if string.match(tip.Name, "^TailTip%d*$") then
			tip.CFrame += tip.CFrame.UpVector * (tip.Size.Y * 0.23)
			tip.Size *= Vector3.new(1.14, 1.46, 1.14)
		end
	end
end

local function wings(factor: number, lift: number): Change
	return function(ctx: Ctx)
		for _, rec in ctx.recs do
			local p = rec.part
			local group = p:GetAttribute(Kit.RIG)
			if group == "WingL" or group == "WingR" then
				transform(p, ctx.rigs[group], Kit.R(0, 0, if group == "WingL" then -lift else lift), factor)
			end
		end
	end
end

local forms: { [string]: { Change } } = {
	birch_fawn = { grow("Ear EarInner", 1.55, -17), grow("Tail", 1.6) },
	moss_bun = { grow("Ear EarInner", 1.29, 15), grow("Sprout", 1.65) },
	reedling = { wings(1.22, 13), grow("Reed Cattail", 1.36) },
	puddlehop = { flare("Haunch", 1.48) },
	acorn_squeak = { grow("Ear EarInner EarTuft", 1.48, 9), grow("Acorn AcornCap AcornStem", 1.22) },
	barkquill = { flare("Quill", 1.83), grow("Ear", 1.33, 10) },
	lilynewt = { grow("LilyPad LilyLobe LilyFlower LilyPetal LilyHeart", 1.47), flare("Toe", 1.2) },
	fernfox = { grow("Ear EarInner", 1.42, -10), flare("Leaf", 1.62) },
	pebbleback = { grow("Rim", 1.23) },
	ripple_otter = { flare("Whisker", 2.03), grow("Ear", 1.54, 12) },
	hootlet = { grow("Ear", 1.55, 12), wings(1.19, 8) },
	dambuilder = { grow("Tail", 1.39), grow("Ear EarInner", 1.45, 0) },
	silverbirch_stag = { grow("Antler AntlerTine", 1.36, 6) },
	mosscoat_badger = { grow("Ear", 1.92, -21), grow("Tail", 1.42) },
	elderbark_bear = { grow("Trunk Leaves LeavesCore BarkMark", 1.34), grow("Ear EarInner", 1.33, 9) },
	dusty_mole = { grow("Paw Claw", 1.49, 8), flare("NoseRay", 1.44) },
	wiggle_grub = { flare("RingBand", 1.68) },
	lookout_meerkat = { grow("Ear", 1.84, -19), grow("Tail", 1.22) },
	cheeky_gopher = { grow("Paw Claw", 1.56, -7) },
	rollshell = { grow("Ear", 1.95, 21), grow("Tail", 1.28) },
	quarry_shrew = { grow("Ear EarInner", 1.52, -15), grow("Tail", 1.18) },
	amber_beetle = { grow("Antenna AntennaTip", 1.84, -11) },
	tunnel_ferret = { grow("Ear EarInner", 1.75, 16), grow("Tail", 1.25) },
	scaleroll = { flare("Scale", 1.52) },
	minecart_rat = { grow("Ear EarInner", 1.58, 17) },
	geode_tortoise = { flare("Crystal", 1.74) },
	longsnout = { grow("Ear EarInner", 1.5, 8) },
	sunpatch_lynx = { grow("Ear EarInner EarTuft", 1.54, -12), flare("Ruff", 1.32) },
	drillhorn = { grow("Drill DrillTip", 1.37), grow("Ear EarInner", 1.53, 6) },
	amberheart_wyrm = { flare("AmberCrystal", 1.73), grow("Horn", 1.64, 18) },
	stripefin = { flare("Dorsal Fin TailFin", 1.55) },
	pinch_crab = { grow("Claw Pincer", 1.46, -18) },
	tidestar = { flare("Arm", 1.38), flare("Dot", 1.38) },
	puff_blowfish = { flare("Spike", 1.95), flare("Fin", 1.42) },
	shell_hermit = { grow("Claw Pincer", 1.4, 12), grow("ShellHouse ShellHouseCore ShellMouth", 1.17) },
	tide_seal = { grow("Flipper", 1.48, -16), flare("Whisker", 1.72) },
	-- The six chains share the rim's centre. A left/right roll can split the rear
	-- chain when its two centreline segments round to different signs of X.
	bubble_jelly = { grow("Rim Tentacle", 1.18), flare("Tentacle", 1.15) },
	coral_seahorse = { flare("Coral Dorsal", 1.72) },
	reef_turtle = { grow("Flipper", 1.52, 16), flare("Scute", 1.18) },
	inky_octopus = { flare("Arm", 1.55) },
	hammerhead_pup = { flare("DorsalFin", 1.78), flare("Fin", 1.48) },
	manta_glider = { grow("Wing", 1.25, -14) },
	tusk_narwhal = { grow("Tusk TuskTip TuskRing", 1.33), grow("Flipper", 1.45, 0) },
	highfin_orca = { grow("TallFin", 1.44), grow("Flipper", 1.5, -17) },
	pearl_leviathan = { flare("HeadFin", 1.69), flare("BackFin", 1.78) },
	pine_bat = { wings(1.25, 19), grow("Ear EarInner", 1.22, 17) },
	night_moth = { wings(1.19, 14), grow("Antenna Feather", 1.39, 16) },
	striped_skunk = { grow("Tail TailTip TailStripe", 1.3), grow("Ear EarInner", 1.37, 0) },
	masked_raccoon = { grow("Ear EarInner", 1.55, -21), grow("Tail", 1.14) },
	sugar_glider = { flare("Membrane", 1.25), grow("Ear EarInner", 1.5, 17) },
	firefly_beetle = { grow("Antenna AntennaTip", 1.64, 9) },
	moon_owl = { wings(1.27, 20), flare("TailFeathers", 1.44) },
	gorge_possum = { grow("Ear EarInner", 1.75, -23), grow("Tail", 1.24) },
	pine_marten = { grow("Ear EarInner", 1.66, -11), grow("Tail", 1.26) },
	howl_wolf = { flare("Ruff", 1.55), grow("Ear EarInner", 1.72, -22), grow("Tail TailTip", 1.2) },
	porcupine_grump = { flare("Quill", 1.84) },
	midnight_puma = { grow("Ear EarInner", 1.86, -14), grow("Tail", 1.31) },
	antler_moose = { grow("Antler AntlerPalm AntlerTine", 1.36, -16) },
	starback_boar = { grow("Ear EarInner", 1.49, 17), flare("Bristle", 1.57) },
	nightveil_kitsune = { grow("Ear EarInner", 1.58, 7), growKitsuneBrushes },
	ember_salamander = { grow("Tail", 1.32) },
	cinder_chick = { wings(1.26, 18), flare("Flame", 1.6) },
	magma_slime = { flare("Crust CrustGlow", 1.45), flare("Puddle", 1.27) },
	coal_piglet = { flare("Ember", 1.74), grow("Ear", 1.6, 14) },
	spark_gecko = { flare("ToePad", 1.58), grow("Tail", 1.23) },
	lava_crab = { grow("Claw Pincer", 1.53, -11), flare("GlowJoint", 1.25) },
	bellows_beetle = { grow("Horn", 1.32, -27), flare("Smoke", 1.48) },
	forge_golem_pup = { grow("Ear", 1.75, -17) },
	flare_fennec = { grow("Ear EarInner EarFlame", 1.37, 12) },
	kiln_tortoise = { grow("Chimney ChimneyCap Smoke", 1.58) },
	ember_ram = { grow("Horn", 1.47, -12), flare("Wool", 1.2) },
	cinder_griffin = { wings(1.27, 16), grow("Ear EarInner EarTuft", 1.29, -9) },
	obsidian_drake = { wings(1.19, 12), flare("BackPlate Horn", 1.5) },
	anvil_bull = { grow("Horn", 1.59, -13) },
	solar_phoenix = { wings(1.26, 10), flare("TailFlame Flame", 1.46) },
	spore_snail = { grow("Shell ShellCore Spiral Spore", 1.32) },
	cap_toad = { grow("MushroomCap MushroomCapCore CapSpot", 1.61), flare("Haunch", 1.28) },
	glow_newt = { grow("Tail TailTip", 1.34) },
	-- Keep the opaque tail faces proud of the flared glass fin on the centre line.
	pale_cavefish = { flare("LongFin Dorsal", 1.56), flare("TailFin", 1.38) },
	frillgill_axolotl = { flare("Gill", 1.77) },
	puffcap_frog = { grow("ThroatBubble ThroatGlow", 1.2), flare("Haunch", 1.43) },
	olm_drifter = { grow("Gill", 1.62, 13), flare("TailTip", 1.37) },
	lantern_salamander = { grow("LanternRod Lantern LanternCap", 1.4) },
	fungus_tortoise = { flare("MushroomCap", 1.65) },
	glimmeye = { wings(1.25, 16), grow("MushroomCap MushroomCapTop CapSpot", 1.23) },
	hypno_chameleon = { grow("Casque", 1.63), grow("Tail", 1.17) },
	gilled_hellbender = { flare("SkinFold", 1.56), growHellbenderFin },
	myco_basilisk = { flare("Crown", 1.7), grow("Sail SailSpot", 1.27) },
	spore_dragon = { wings(1.24, 10) },
	axolotl_king = { flare("Gill", 1.6), grow("TailFin", 1.25) },
	grotto_hydra = { flare("Tail", 1.34) },
	snow_penguin = { grow("Flipper", 1.68, -37) },
	arctic_kit = { grow("Ear EarInner", 1.44, 21), flare("Fluff", 1.33) },
	puffin_scout = { grow("Flipper", 1.57, 32) },
	walrus_pup = { flare("Tusk", 1.48), flare("Whisker", 1.72) },
	snow_hare = { grow("Ear EarInner EarTip", 1.27, 18) },
	polar_cub = { grow("Ear", 1.94, 18) },
	beluga = { grow("Flipper", 1.61, -19), flare("Fluke", 1.35) },
	musk_ox = { grow("Horn", 1.56, 18), flare("Fringe", 1.27) },
	aurora_reindeer = { grow("Antler AntlerTine", 1.42, -17) },
	ice_wyvern = { wings(1.24, 14), flare("Horn TailCrystal", 1.46) },
	comet_seal = { grow("Flipper", 1.45, 16), flare("CometStar", 1.41) },
	star_mammoth = { grow("Ear", 1.41, 13), flare("Tusk", 1.33) },
	starlight_moth = { wings(1.18, -9), grow("Antenna Feather", 1.48, 12) },
	aurora_leviathan = { flare("AuroraFin", 1.58), flare("Horn", 1.52) },
	eclipse_owlbear = { grow("Ear EarInner", 1.61, 21), flare("Shoulder", 1.23) },
	shrine_sparrow = { wings(1.31, 17), flare("TailFeather", 1.3) },
	temple_mouse = { grow("Ear EarInner", 1.46, 17), flare("Bell", 1.31) },
	jade_carp = { flare("Dorsal Fin", 1.61), flare("Barbel", 1.38) },
	guardian_lion_pup = { flare("ManeCurl", 1.27), flare("TailTip", 1.76) },
	cloud_crane = { wings(1.24, 21), flare("RedCrown", 1.5) },
	dream_tapir = { grow("Ear EarInner", 1.6, -23) },
	golden_monkey = { grow("Ear EarInner", 1.56, 14), grow("Tail", 1.14) },
	halo_unicorn = { grow("Horn HornTip", 1.39), flare("Halo", 1.37) },
	moon_rabbit = { grow("Ear EarInner", 1.34, -8), flare("Crescent", 1.36) },
	star_koi_dragon = { grow("Horn", 1.74, 11), flare("Barbel TailFin", 1.35) },
	sphinx_cat = { wings(1.25, 13), flare("Ear", 1.44) },
	seraph_owl = { wings(1.1, -7) },
	templeback = { grow("TempleStep TempleRoof TempleFinial", 1.41) },
	dawnmane_qilin = { flare("SunSpike", 1.35), flare("Horn", 1.68) },
	lanternwhale = { flare("Fin", 1.63), grow("Flipper", 1.38, 16) },
	tidepool_slime = { grow("ShellHinge ShellRib ShellBoss Starfish StarArm", 1.32), flare("Puddle", 1.27) },
	sap_slime = { grow("PineCone PineNeedle", 1.52), flare("DripDrop", 1.47) },
	glowcap_slime = { grow("MushroomStem GlowCap GlowCapMid GlowCapTop CapSpot", 1.31) },
	crowned_slime = { grow("CrownBand CrownSide CrownPoint CrownGem", 1.42) },
	frost_slime = { grow("IceShard IceShardTip IceShardSmall", 1.4, 0) },
	gilded_slime = { flare("Crystal CrystalShard CrystalChip", 1.55) },
	jarling = { grow("Lid LidKnob", 1.58) },
	veiled_eye = { wings(1.29, 12), grow("Thorn", 1.42, 9) },
	caldera_titan = { grow("Chimney Lip Flame", 1.28, 0) },
	ember_cerberus = { flare("Ear TailFlame", 1.38) },
	abyss_lantern = { grow("LureStalk LureArm Lure", 1.28, 0) },
	thorn_regent = { grow("Fist FistCore Thumb", 1.23, 0) },
	moonveil_ray = { flare("Pearl Spot", 1.6), flare("Veil", 1.16) },
	pale_crown_wyrm = { flare("Icicle", 1.28) },
	aurora_jelly = { flare("Crest", 1.34) },
	thunder_ibex = { grow("Horn HornTip", 1.28, 0) },
	sundial_mantis = { wings(1.22, 8), flare("Petal", 1.27) },
	auric_scarab = { wings(1.16, 8) },
	chime_hare = { grow("Ear EarInner Cuff", 1.12, 5) },
	astrolabe_crane = { wings(1.17, 9) },
	kilncoil = { grow("Stack Lip", 1.48, 13), flare("Pilot", 1.42) },
	clockwork_centipede = { grow("KeyShaft KeyBow", 1.51), grow("Antenna AntennaTip", 1.37, 12) },
	wandering_bellshrine = { grow("Roof RoofMid RoofTop Eave Finial FinialTip", 1.2) },
	cobble_golem = { flare("Fist", 1.36) },
	ironclad_golem = { flare("Fist", 1.24), grow("Chimney ChimneyCap Smoke", 1.55, 0) },
	shardling = { flare("EarCrystal", 1.81) },
	radiant_sentinel = { flare("Crest Crystal", 1.74) },
	shieldhorn = { flare("Horn", 1.78) },
	giltbun = { grow("Ear EarInner EarCrystal EarShard EarVein", 1.3, 14), flare("CrownCrystal", 1.37) },
	glintfox = { grow("Ear EarInner", 1.52, 13), flare("RuffShard", 1.44) },
	prismquill = { flare("QuillCrest QuillFan", 1.7) },
	gildhorn_stag = { grow("Antler AntlerTine", 1.37, 8) },
	lumenbark_bear = { grow("Trunk Branch Leaf LeafTip", 1.33) },
	sproutling = { grow("Stem Leaf LeafTip", 1.4) },
	will_o_wisp = { flare("Flame", 1.46), flare("WispTail", 1.26) },
	capling = { grow("Cap CapCore CapTop CapTopCore Gills CapSpot", 1.27) },
	snapbloom = { grow("Leaf LeafTip", 1.52, 12), flare("Sepal", 1.42) },
	mist_steed = { flare("TailPlume", 1.67), flare("Ear", 1.57) },
	honey_queen = { wings(1.29, 16), grow("CrownBand CrownCap CrownPoint CrownGem", 1.28) },
	glowball_scarab = { grow("Horn", 1.56, -12), grow("Glowball GlowballCore", 1.21) },
	glowlure_angler = { grow("LureStalk Lure LureCore", 1.46), flare("Fin", 1.5) },
	drift_pika = { grow("Ear EarInner", 1.61, 15) },
	orrery_beetle = { grow("OrreryStand Sun Planet OrreryArm", 1.38) },
	lantern_watchcat = { grow("Ear EarInner EarTip", 1.43, 19), flare("LanternFinial", 1.44) },
	moon_maid = { wings(1.39, 27), grow("Ribbon Ruffle", 1.31, 16) },
	cloud_courier = { wings(1.37, 10), flare("HairBun", 1.26) },
	aurora_princess = { wings(1.31, -11), grow("CrownBand CrownGem CrownPoint", 1.29) },
	sir_briar = { wings(1.45, 9), flare("HairQuiff", 1.26) },
	mimic_crate = { flare("CornerCap", 1.65) },
}

return function(ctx: Ctx)
	for _, change in forms[ctx.speciesId] do
		change(ctx)
	end
end
