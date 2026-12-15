--!strict
-- Pet behaviour archetypes (GAME_SPEC R19, R27, §4 Extension seams, ARC-01): how a released pet
-- behaves in the Catch chase. Every species resolves to one: its own override in BY_SPECIES, else the
-- default for its body plan. `tuning` holds the chase numbers Logic/CatchLogic reads (CAT-01, rev 21):
--   speed     top speed in zone 1, studs/s (x CatchLogic.zoneSpeed; players walk 16 + 1/Speed level, rev 100)
--   resist    the catch ring fills resist times slower
--   turn      degrees per second it can turn
--   flee, open, room, keep, wander   optional score weights (CatchLogic.WEIGHTS)
--   burstOver, burstFor, burstEvery, burstNear, burstRest, burstRestFor   sprinter (rev 167 also the
--       Heavy's charge): a dash burstOver studs/s over the zone's walk for burstFor s when the owner is
--       within burstNear studs, every burstEvery s at most, then (optional) burstRestFor s at burstRest x
--       its speed to catch its breath (rev 167; was burst = x1.35 of its own speed, held at the walk)
--   hopEvery, hopHeight, bound               bounding gait: one hop per hopEvery s, speed 1 -/+ bound
--   lift, bob, bobEvery                      drawn this many studs above its ground, plus a bob
--                                            of up to `bob` studs every `bobEvery` s (rev 27:
--                                            a low flutter; runners stand on walkable ground
--                                            only and are drawn at most CatchLogic.DRAWN_MAX up)
-- Escape styles (spec rev 73, owner 2026-12-04: "some wild pets should vault over objects, some make
-- sharp zigzags, someone teleports"); every `...Every` is divided by the zone's trick rate (R27):
--   vaultEvery, vaultNear, vaultSpan, vaultTop, vaultOver   vaulter: when its flee line is blocked within
--       vaultNear studs by something at most vaultTop high that ends within vaultSpan, it jumps over
--       it on an arc and lands on clear walkable floor beyond (CatchLogic.VAULT_*); rev 167: it leaps as
--       a dash, vaultOver studs/s over the zone's walk
--   zigEvery, zigNear, zigCuts, zigAngle, zigTell, zigFor, zigOver   zigzagger (rev 167 also the Flyer's
--       single swoop): when the owner is within zigNear, zigCuts sharp cuts zigAngle degrees off its flee
--       line, alternating sides; before each cut it plants for zigTell s (slower, leaning towards the cut:
--       the tell), then runs the cut for zigFor s as a dash zigOver studs/s over the zone's walk (rev 167;
--       was zigBoost = x1.25 of its own speed, held at the walk)
--   blinkEvery, blinkNear, blink, blinkTell, blinkHide   blinker: when the owner is within
--       blinkNear it shimmers for blinkTell s while the spot it will reappear on is marked (`blink`
--       studs on, at least CatchLogic.BLINK_MIN, along a clear line), then jumps to the mark and waits
--       there blinkHide s, drawn faint and out of sight (ring and re-freeze clocks paused), and runs on
-- Spec rev 167 (owner 2026-12-10: the dodges and teleports were "not even felt in the chase"): every trick
-- is tuned to open a median gap of at least 5 studs on an owner chasing it at the zone's walk
-- (tests/EscapeFelt.spec; tools/sim/catch_sim.luau --felt), and a dash may run up to CatchLogic.TRICK_OVER
-- over the walk. "Over the zone's walk" below means over CatchLogic.walkOf: the zone's walk for an owner
-- geared for the zone, down towards the pet's top speed for one behind on Speed (DASH_BEHIND).
--
-- Archetype ids are stable (saved nowhere, but replicated and used by tests): rev 73 folds the old
-- Jumper into the Vaulter (it keeps its bounding gait), the Trickster's single juke into the
-- Zigzagger and the Phantom's vanish-and-glide into the Blinker; Runner, Heavy and Flyer are kept.
--
-- Twists (R27, rev 39) ride on top of the archetype, per species (TWIST_BY_SPECIES): Dig (Amber
-- burrowers), Slide (Polar belly sliders), rev 148, Mimic (the Forge's Mimic Crate; spec rev 159
-- shelved the species, Config/Pets.SHELVED, and BST-07 is blocked: the numbers stay for its return) and,
-- rev 173, Flight (six Flyers); their numbers are in TWISTS.
--
-- Adding an archetype: add an entry here (its tricks come from the keys above), map body plans or
-- single species to it below.

export type Archetype = {
	id: string,
	name: string,
	style: string, -- escape style the client draws: "run", "vault", "heavy", "zigzag", "flutter", "blink"
	summary: string,
	tuning: { [string]: number }, -- CAT-01
}

local Archetypes = {}

Archetypes.list = {
	{
		id = "runner",
		name = "Runner",
		style = "run",
		summary = "Runs fast, curves round obstacles and sprints when you get close.",
		tuning = {
			speed = 15,
			resist = 1.0,
			turn = 280,
			burstOver = 6.5, -- longer stride, same catch-up window over the whole cycle
			burstFor = 0.95,
			stunBurstOver = 8,
			stunBurstFor = 0.8,
			burstEvery = 3.5,
			burstNear = 11,
			burstRest = 0.6, -- rev 167: then it catches its breath (x0.6 for 1 s)
			burstRestFor = 1.0,
		},
	},
	{
		id = "jumper",
		name = "Vaulter",
		style = "vault",
		summary = "Bounds along and jumps clean over fences, rocks and blocks in its way.",
		tuning = {
			speed = 14.5,
			resist = 1.0,
			turn = 260,
			hopEvery = 0.55,
			hopHeight = 1.6,
			bound = 0.3,
			vaultEvery = 1.6,
			vaultNear = 10,
			vaultSpan = 16,
			vaultTop = 6,
			vaultOver = 8,
		},
	},
	{
		id = "heavy",
		name = "Heavy",
		style = "heavy",
		summary = "Slower, steady and hard to hold in the ring; charges off when you get close.",
		tuning = {
			speed = 10.5,
			resist = 1.6,
			turn = 160,
			keep = 1.3,
			burstOver = 6, -- spread the charge over 1.5 s without raising average gain
			burstFor = 1.5,
			stunBurstOver = 8,
			stunBurstFor = 1.2,
			burstEvery = 5,
			burstNear = 8,
		},
	},
	{
		id = "trickster",
		name = "Zigzagger",
		style = "zigzag",
		summary = "Plants a foot, then cuts sharply left and right when you close in.",
		tuning = {
			speed = 14,
			resist = 1.1,
			turn = 340,
			keep = 0.6,
			zigEvery = 3.6,
			zigNear = 8,
			zigCuts = 3,
			zigAngle = 60,
			zigTell = 0.25,
			zigFor = 0.6,
			zigOver = 8,
		},
	},
	{
		id = "flyer",
		name = "Flyer",
		style = "flutter",
		summary = "Flutters low over the ground in wide arcs and swoops aside when you close in.",
		tuning = {
			speed = 14,
			resist = 1.15,
			turn = 200,
			wander = 0.7,
			lift = 1.1,
			bob = 0.4,
			bobEvery = 0.9,
			-- rev 167: its swoop, one cut aside
			zigEvery = 4,
			zigNear = 6,
			zigCuts = 1,
			zigAngle = 50,
			zigTell = 0.25,
			zigFor = 0.8,
			zigOver = 8,
		},
	},
	{
		id = "phantom",
		name = "Blinker",
		style = "blink",
		summary = "Shimmers, then blinks to a marked spot far ahead.",
		tuning = {
			speed = 13,
			resist = 1.2,
			turn = 300,
			blinkEvery = 5, -- rev 167: was 4; a 24-stud blink every 4 s ran a slow owner's Blinker round its block (CAT-03-AC9)
			blinkNear = 14,
			blink = 24, -- rev 167 (owner decision 2026-12-10: far, 18-24 studs, and marked in advance)
			blinkTell = 0.5,
			blinkHide = 0.3,
		},
	},
} :: { Archetype }

Archetypes.byId = {} :: { [string]: Archetype }
for _, a in Archetypes.list do
	Archetypes.byId[a.id] = a
end

-- Default archetype per body plan (Config/Pets `plan`).
Archetypes.BY_PLAN = {
	quad = "runner",
	lizard = "runner",
	crab = "runner",
	penguin = "runner",
	sitter = "jumper", -- hoppers: rabbits, hares, meerkats, gophers, mice vault
	frog = "jumper",
	blob = "jumper",
	star = "jumper",
	turtle = "heavy",
	whale = "heavy",
	seal = "heavy",
	snail = "heavy",
	hydra = "heavy",
	serpent = "trickster", -- darting bodies zigzag
	insect = "trickster",
	fish = "trickster",
	octopus = "trickster",
	seahorse = "trickster",
	bird = "flyer",
	owl = "flyer",
	bat = "flyer",
	crane = "flyer",
	wyvern = "flyer",
	ray = "flyer",
	jelly = "phantom", -- ghostly drifters blink
	-- spec rev 148 (docs/notes/BESTIARY-148.md §3, §5.3): the four new plans
	object = "jumper", -- living objects hop
	golem = "heavy",
	plant = "runner",
	spirit = "phantom",
	heroine = "flyer",
} :: { [string]: string }

-- Per-species overrides (species id -> archetype id). Rev 27 (owner): only pets that really fly
-- use the Flyer; the bird plan also draws a duckling and a chick, which run and hop.
-- Rev 73 (owner: "some vault, some zigzag, some teleport"): foxes and small fast mammals zigzag;
-- mystic, spirit and dream species blink.
Archetypes.BY_SPECIES = {
	reedling = "runner", -- a duckling: waddles off fast
	cinder_chick = "jumper", -- a chick: "hops on warm ledges"; vaults
	-- spec rev 84 (pet likeness): these stand on four paws now (body plan quad, was sitter); the
	-- chase keeps the sitter plan's vault so the gameplay does not change with the model
	dambuilder = "jumper",
	cheeky_gopher = "jumper",
	forge_golem_pup = "jumper",
	polar_cub = "jumper",
	eclipse_owlbear = "jumper",
	-- zigzaggers (rev 73): foxes and quick little mammals
	fernfox = "trickster",
	quarry_shrew = "trickster",
	minecart_rat = "trickster",
	pine_marten = "trickster",
	flare_fennec = "trickster",
	arctic_kit = "trickster",
	-- blinkers (rev 73): mystic, spirit and dream species
	hypno_chameleon = "phantom",
	nightveil_kitsune = "phantom",
	dream_tapir = "phantom",
	aurora_reindeer = "phantom",
	starlight_moth = "phantom",
	halo_unicorn = "phantom",
	sphinx_cat = "phantom",
	dawnmane_qilin = "phantom",
	-- spec rev 148 (docs/notes/BESTIARY-148.md §2 "Chase"): every new species is listed, also where
	-- its target plan's default agrees, so its chase stays the same while it stands on a placeholder
	-- plan (BST-00) and after its art batch moves it to the target plan
	sproutling = "runner",
	honey_queen = "flyer",
	jarling = "jumper",
	glowball_scarab = "heavy",
	tidepool_slime = "jumper",
	glowlure_angler = "trickster",
	sap_slime = "jumper",
	will_o_wisp = "phantom",
	cobble_golem = "heavy",
	mimic_crate = "runner", -- shelved (rev 159)
	ironclad_golem = "heavy",
	clockwork_centipede = "trickster",
	caldera_titan = "heavy",
	ember_cerberus = "heavy",
	abyss_lantern = "trickster",
	thorn_regent = "heavy",
	moonveil_ray = "flyer",
	pale_crown_wyrm = "trickster",
	aurora_jelly = "phantom",
	thunder_ibex = "heavy",
	sundial_mantis = "flyer",
	auric_scarab = "flyer",
	chime_hare = "jumper",
	astrolabe_crane = "flyer",
	veiled_eye = "flyer",
	kilncoil = "flyer",
	glowcap_slime = "jumper",
	capling = "runner",
	snapbloom = "heavy",
	crowned_slime = "jumper",
	frost_slime = "jumper",
	drift_pika = "trickster",
	orrery_beetle = "trickster",
	mist_steed = "runner",
	gilded_slime = "jumper",
	giltbun = "jumper",
	shardling = "trickster",
	glintfox = "trickster",
	lantern_watchcat = "jumper",
	prismquill = "runner",
	radiant_sentinel = "heavy",
	gildhorn_stag = "runner",
	shieldhorn = "runner",
	lumenbark_bear = "jumper",
	wandering_bellshrine = "phantom",
} :: { [string]: string }

-- Twists (R27): Dig in Amber, Slide in Polar (GAME_SPEC R27, R32; ZON-02, ZON-08).
--   every   s between twists at most (divided by the zone's trick rate)
--   near    the owner within this many studs starts one
--   dig:    hide s underground (hidden, ring paused, a mound drawn above it), dist studs in two equal
--           legs: its best open line, then turned turnMin-turnMax degrees to a random side, up behind an
--           obstacle from the owner where it can (rev 167)
--   slide:  for s on its belly at x mult (slick s on a slick sheet), turning at turn x its rate,
--           then rise s at x riseMult to stand up
--   mimic (spec rev 148 R27, the Mimic Crate; the act is BST-07's): `decoys` decoy crates spreadMin
--           to spreadMax studs from the pet; it stops and shuts its lid for `pose` s, the crates swap
--           in `swaps` pairs (swapFor s a slide), it hides at most `hide` s; every tellEvery s its lid
--           lifts for tellFor s; the owner within `find` studs (flat) of a crate for findFor s picks
--           it; a found mimic pops out dazed for `daze` s at x dazeMult speed
--   flight (spec rev 173 R27, CAT-05): over a span a player cannot cross, to walkable floor beyond it
--           (the geometry is CatchLogic.FLY_*): the owner within their net radius + `near` studs presses
--           it; at most one flight every `every` s, `cap` a chase, none once it tires; a decision that
--           finds no landing looks again `retry` s later; a tell of `tell` s at x tellMult speed, then the
--           air (CatchLogic.flyAir), then landFor s at x landMult as it folds its wings
Archetypes.TWISTS = {
	-- rev 167 (owner decision 2026-12-10: short but unpredictable): 12 studs in two legs with a turn (was a
	-- straight 6, then 22)
	dig = { every = 5, near = 10, hide = 0.8, dist = 12, turnMin = 50, turnMax = 100 },
	slide = { every = 4, near = 12, mult = 1.3, slideFor = 1, slick = 2, turn = 1 / 3, rise = 0.4, riseMult = 0.6 },
	mimic = {
		every = 7,
		near = 10,
		decoys = 2,
		spreadMin = 3.5,
		spreadMax = 6,
		pose = 0.35,
		swaps = 2,
		swapFor = 0.45,
		hide = 4,
		tellEvery = 1.0,
		tellFor = 0.2,
		find = 3,
		findFor = 0.25,
		daze = 1.2,
		dazeMult = 0.5,
	},
	stun = { every = 8, near = 1, tell = 0.7, tellMult = 0.3 },
	flight = { every = 7, near = 3, cap = 3, retry = 0.5, tell = 0.4, tellMult = 0.3, landFor = 0.4, landMult = 0.5 },
} :: { [string]: { [string]: number } }

-- Species with a twist (rev 73: the twist lives here with the other chase tuning, not in Config/Pets).
Archetypes.TWIST_BY_SPECIES = {
	dusty_mole = "dig",
	cheeky_gopher = "dig",
	tunnel_ferret = "dig",
	drillhorn = "dig",
	snow_penguin = "slide",
	walrus_pup = "slide",
	comet_seal = "slide",
	frost_slime = "slide", -- rev 148
	-- rev 148 (R27 Mimic; until BST-07 builds the act it runs as a plain Runner). Spec rev 159: the species
	-- is shelved (Config/Pets.SHELVED), so nothing spawns it; kept for its return
	mimic_crate = "mimic",
	-- spec rev 173 (R27 Flight, CAT-05): Rare-and-up Flyers from Coral on; Systems/Catch keeps them plain
	-- Flyers outside zones 3-8 and the Heartwood and for profiles under CatchLogic.FLY_CATCHES catches
	manta_glider = "flight",
	moon_owl = "flight",
	solar_phoenix = "flight",
	ice_wyvern = "flight",
	cloud_crane = "flight",
	seraph_owl = "flight",
	moon_maid = "flight",
	cloud_courier = "flight",
	aurora_princess = "flight",
	sir_briar = "flight",
	moonveil_ray = "flight",
	sundial_mantis = "flight",
	auric_scarab = "flight",
	astrolabe_crane = "flight",
	veiled_eye = "flight",
	kilncoil = "flight",
	inky_octopus = "stun",
	howl_wolf = "stun",
	bellows_beetle = "stun",
	kiln_tortoise = "stun",
	fungus_tortoise = "stun",
	glimmeye = "stun",
	beluga = "stun",
	radiant_sentinel = "stun",
} :: { [string]: string }

-- The archetype id of a species, or nil when neither an override nor its plan maps to one.
function Archetypes.forSpecies(sp: { id: string, plan: string }): string?
	local id = Archetypes.BY_SPECIES[sp.id] or Archetypes.BY_PLAN[sp.plan]
	if id and Archetypes.byId[id] then
		return id
	end
	return nil
end

-- The twist of a species ("dig" | "slide" | "mimic" | "flight"), or nil.
function Archetypes.twistOf(speciesId: string): string?
	local twist = Archetypes.TWIST_BY_SPECIES[speciesId]
	return if twist and Archetypes.TWISTS[twist] then twist else nil
end

return Archetypes
