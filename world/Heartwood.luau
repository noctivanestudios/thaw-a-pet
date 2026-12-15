--!strict
-- The Heartwood (GAME_SPEC §7, R46; spec rev 147, SCAR-05): the Radiant Scar's second part behind its far
-- wall, rev 148's inner area. Bounds.buildHeartwood makes the model with its invisible boundary and the
-- gate's root seal (SCAR-04); this module builds everything a player sees in it, all placed from
-- Shared/HeartwoodLayout (the only source of its coordinates):
--   * the ground (a warm bloom snow with toned patches, moss in the pockets), the walls on its three
--     closed sides (bodies, snow lips, crests, low ledges, warm icicles) and the two short stubs that
--     close the border strip out to its side walls, and the backdrop (a closed ridge straight behind the
--     far wall, so nothing reads as a way onward, and crags beyond the side walls);
--   * the gate: the passage floor, the bridge over the passage, a root arch on the Scar's face of the
--     wall with the `Sign` plaque the client writes on (Controllers/ZonesController), root buttresses on
--     the Heartwood's face, and the radiant ice in the passage (`Gate/Ice`, melted locally for an open
--     player);
--   * the winding path from the gate to the court, and the court: level, clear, a square plaza with a
--     gold inlay where the Great Ice stands (SCAR-06);
--   * exactly ONE giant tree (`GreatTree`, ModelStreamingMode Persistent): a twisting trunk of stacked
--     faceted box segments with glowing seams, ending in a leader and two limbs under a crown of uneven
--     cedar tiers of gold and pearl leaf plates with hanging crystal-leaf clusters, and its roots
--     (`GreatRoots`): buttress fins at the trunk's foot and massive roots across the field, up the walls,
--     over them and a little into the Scar (owner 2026-12-09);
--   * the tree's reaction parts for the Great Ice (tag GreatTreeGlow, attribute Stage: 1 root veins,
--     2 crown buds, 3 crown blaze; the falling petals under a stage-3 plate);
--   * two surviving pockets of old frozen woodland and a few bloom clumps near the walls (world/Hallow);
--   * the block field (`Field`, tag HeartwoodLayout.FIELD_TAG): Systems/Ice keeps FIELD_BLOCKS blocks in
--     its clearings (spawn keys inner#n), never in the court, on the roots or in the decor.
-- Owner art rules: blocky (Kit.square is on while it builds: no ball, cylinder or disc), clean joints
-- (no two flat faces in one plane, CoplanarLint), organic decor, every object grounded and recognisable,
-- texture shading only on small props (the tree, roots and court are SmoothPlastic or paving), nothing
-- that hints at a later area (no door, stair, hole or portal in the roots or the crown).
-- Deterministic: one Random stream per group, seeded from the Scar's seed.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local Scenery = require(script.Parent.Scenery)
local Secrets = require(script.Parent.Secrets) -- the Hidden Shrine's anchor (owner 2026-12-09)
local Hallow = require(script.Parent.Hallow)
local Bounds = require(script.Parent.Bounds)
local Walkways = require(script.Parent.Walkways)
local Biome = require(script.Parent.Biome)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local IceSpawnLogic = require(ReplicatedStorage.Shared.Logic.IceSpawnLogic)
local LightingData = require(ReplicatedStorage.Shared.Config.LightingData)

local Heartwood = {}

local M = Enum.Material
local hex = Color3.fromHex
local shade = Props.shade
local HL = HeartwoodLayout

-- Names the checks, the Great Ice client and the tests read
Heartwood.TREE_NAME = "GreatTree"
Heartwood.ROOTS_NAME = "GreatRoots"
Heartwood.COURT_NAME = "Court"
Heartwood.GLOW_TAG = "GreatTreeGlow" -- contract with SCAR-06 (the Great Ice's client)

-- The tree (§7; owner 2026-12-09: "this is a small tree, make it 3 times bigger"): built at the sizes
-- below (about 213 tall, crown about 172 x 144) and then scaled by TREE_SCALE about its foot, every
-- part's place and size (trunk, seams, limbs, pads, crystals, buds): about 640 tall, crown about
-- 520 x 430, the same parts. Lights and emitters keep their settings.
Heartwood.TREE_SCALE = 3
Heartwood.TREE = {
	segments = 8, -- trunk box segments up to the split
	split = 90, -- where the trunk ends in its leader and limbs (before scaling)
	base = 28, -- trunk width at the ground (before scaling)
	top = 15, -- trunk width at the split (before scaling)
	twist = { 8, 15 }, -- degrees each segment turns from the one below
	-- studs over the ground, after scaling: trunk segments starting under this collide; nothing above
	-- can be reached (a buttress's top edge, walked up from its foot, meets the trunk under 75)
	collideBelow = 60,
}
-- the crown: limbs leaving the trunk and the leader at uneven bearings (degrees from +X towards +Z, each
-- turned up to LIMB_JITTER more) and heights (y), reaching out (horizontal studs) and up, each ending
-- under a foliage pad (studs across); the lower limbs are thicker and reach farther. Pads on the leader
-- close the crown's top. The bearings are fixed so the crown keeps its spread in every build.
Heartwood.CROWN = {
	limbs = {
		{ az = 12, y = 78, reach = 56, rise = 28, w = 10.5, pad = 58 },
		{ az = 61, y = 86, reach = 50, rise = 32, w = 9.5, pad = 52 },
		{ az = 118, y = 95, reach = 54, rise = 26, w = 10, pad = 56 },
		{ az = 163, y = 104, reach = 47, rise = 31, w = 9, pad = 49 },
		{ az = 214, y = 114, reach = 44, rise = 29, w = 8.5, pad = 46 },
		{ az = 262, y = 125, reach = 40, rise = 27, w = 7.5, pad = 41 },
		{ az = 315, y = 137, reach = 36, rise = 25, w = 7, pad = 38 },
	},
	-- the crown's own tiers on the leader (a dense, layered silhouette from far away: SCAR-05 visual review)
	leaderPads = { { y = 150, size = 54 }, { y = 168, size = 45 }, { y = 185, size = 35 }, { y = 200, size = 24 } },
}
Heartwood.LIMB_JITTER = 8
-- a pad's leaf masses are this share of its size thick (owner 2026-12-09: "the foliage seems flattened";
-- were 7-9 studs before scaling, a sixth of a pad 48 across)
Heartwood.PAD_DEPTH = 0.2
-- the warm lights in the tree's shade (after scaling): this far under a pad's underside, and the trunk's
-- light this far out from the trunk's centre towards the court and this high
Heartwood.UNDER_LIGHT_DROP = 14
Heartwood.TRUNK_LIGHT = { out = 64, y = 46 }
-- the glow pool's light (Studio QA R2 P06): low on the court's side of the trunk's foot, just off its bark
-- (the base's faces stand 42 out, its corners 57), lighting the snow, the roots' feet and the bark round it
-- Studio review of build 54 (A8: the trunk's foot blown out to near-white): Brightness 3 -> 1.4, range 46 -> 40
-- Studio QA of build 60 (B1: the trunk's foot still near-white in Play): PoolLight 1.4 -> 0.9 and FootLight
-- 1.6 -> 1.1, both in a deeper amber (FOOT_GLOW), the glow cells darker (GLOW_POOL.colors)
Heartwood.POOL_LIGHT = { out = 62, y = 5, range = 40, brightness = 0.9 }
Heartwood.FOOT_LIGHT = { brightness = 1.1 }
-- the golden aura's emitters: { BaseRate, LowRate } per second (Low effects or Reduced Motion: LowRate,
-- Controllers/TreeAuraController). Studio QA R2 P06 ("sparse specks, no clear glow at the trunk foot"):
-- the glints in the crown's lower half (glintMid / glintSpan of its height), the motes in a band round the
-- trunk's foot and a glow pool's haze on its court side. Alive at once (rate x mean lifetime): glints
-- 12 x 8 = 96, motes 20 x 6.5 = 130, leaves 3 x 15.5 = 47, pool 2.5 x 6 = 15: about 290 (was about 170);
-- under Low effects 24 + 33 + 16 + 6 = about 80. The petals (2.5 x 11) and the crown's two Hallow mote
-- emitters (2 x 2 x 6.5; untagged) add about 55 either way.
Heartwood.AURA = {
	glints = { 12, 3 },
	motes = { 20, 5 },
	leaves = { 3, 1 },
	pool = { 2.5, 1 },
	glintMid = 0.3,
	glintSpan = 0.55,
}
-- Buttress roots (owner 2026-12-09, on the field roots of build 54: "the roots are cringe ... this is not
-- serious": flat plank strips with pale slabs stacked on them; like a giant rainforest tree's, a kapok's, a
-- ceiba's, a Moreton Bay fig's): BUTTRESSES tall thin fins radiating unevenly from the trunk's foot. Each is
-- tallest where it joins the trunk (`top` studs at the trunk's face, BUTTRESS_FACE from its centre) and
-- falls in one smooth concave profile, top * (share of the run left) ^ BUTTRESS_POW, to BUTTRESS_END at its
-- sheer foot `reach` studs from the trunk's centre; its blade `thick` at the trunk, thinning to 0.55 of it at
-- its foot, swollen near the trunk by the FLARE; its line curls `bend` of its run sideways (+ towards larger bearings, growing as u^1.6) with a gentle
-- S of `wave` studs. `fork`: a smaller fin leaving it at `at` of its run, turned `turn` degrees to `side`
-- (+1: towards larger bearings), `len` studs long. Bearings in degrees from the court's direction round the
-- tree; the court and the walk from the gate lie in the bay between the first two (-30 and 50).
export type ButtressFork = { at: number, side: number, turn: number, len: number }
export type ButtressSpec = {
	az: number,
	reach: number,
	top: number,
	thick: number,
	bend: number,
	wave: number,
	fork: ButtressFork?,
}
Heartwood.BUTTRESSES = {
	{ az = -30, reach = 100, top = 36, thick = 6, bend = -0.1, wave = 3 },
	{ az = 50, reach = 120, top = 50, thick = 7.5, bend = 0.12, wave = -4 },
	{
		az = 104,
		reach = 126,
		top = 64,
		thick = 8.5,
		bend = -0.08,
		wave = 5,
		fork = { at = 0.6, side = 1, turn = 40, len = 34 },
	},
	{ az = 158, reach = 106, top = 28, thick = 5, bend = 0.14, wave = -3 },
	{
		az = 206,
		reach = 132,
		top = 58,
		thick = 8,
		bend = 0.1,
		wave = 4,
		fork = { at = 0.66, side = -1, turn = 36, len = 30 },
	},
	{ az = 255, reach = 124, top = 44, thick = 6.5, bend = -0.12, wave = -4 },
	{ az = 290, reach = 92, top = 25, thick = 4.5, bend = 0.08, wave = 2.5 },
} :: { ButtressSpec }
Heartwood.BUTTRESS_IN = 26 -- a fin starts this far from the trunk's centre (inside its foot: faces 38.6+ out)
-- the trunk's face as the fins' profiles count it (its foot's faces stand 38.6-42 out, its corners 50-57);
-- buildRoots measures the real face at each fin's bearing and joins the fin there
Heartwood.BUTTRESS_FACE = 44
Heartwood.BUTTRESS_POW = 1.6
-- studs: about one segment of a fin (owner 2026-12-10, image 43: "straight segments with kinks": shorter
-- segments, so each joint turns and pitches a few degrees only; was 16)
Heartwood.BUTTRESS_SEG = 11
-- Studio QA of build 60 (A5 FAIL: a player walked up Buttress3's top edge from the snow to 58 studs with no
-- jump; the Humanoid's MaxSlopeAngle is the engine's 89 degrees, so every face that is not sheer is a
-- floor, and the zone's rule is that nothing is a ramp): a fin's top edge never comes lower than
-- BUTTRESS_END over the snow and its foot ends in a sheer face that high, and every flank under a top
-- (the fins' shoulders, the trunk's flare, the knees) rises sheer from the snow at least CLIMB.sheer
-- (Heartwood.climbCheck proves it on the built zone)
-- (12, was 10: owner 2026-12-10, image 43, the foot plunges into the snow; its flanks keep FLARE.sheer under
-- the bevels there)
Heartwood.BUTTRESS_END = 12
-- the climb check (Heartwood.climb): a CLIMB.cell grid; a standing spot needs `headroom` clear over it; a
-- walk steps up `step`; the snow is anything up to `ground`; a jump rises `jump` and carries `hop` studs (a
-- base-speed run, 16 studs a second). `keep`: what the grove keeps off the fins (Studio B66, A-1: with
-- Boots level 8, a running jump carries 13 studs, and Studio's Random put a crystal shard 12 studs from
-- Buttress4: the keep is that jump plus one, so no Random can place a stepping stone). `pop`, `popNear`
-- (Studio B69, A2, High: 8 of 63 bot running jumps at the fins' true tips of build 69 ended standing on a
-- fin, feet 10.8-12.0, peaks to 14.4 while 1-5 studs off the tip, though the model said 0: at a narrow
-- end of overlapping pieces the collision solver pops the character up past a plain jump): a jump
-- within `popNear` studs of a fin's or fork's tip (its solid end on its centre line) rises `pop` more (but
-- onto a tip's guard, TIP_GUARD, one smooth box with nothing to pop off).
Heartwood.CLIMB = {
	cell = 1,
	headroom = 4.5,
	step = 2.25,
	ground = 1.6,
	jump = Bounds.REACH_UP,
	hop = 9,
	fast = 13,
	keep = 14,
	pop = 5.5,
	popNear = 4.5,
}
-- The guard over a fin's (and a fork's) tip (Studio B69, A2): an invisible solid block `len` studs back
-- from its solid end along its last segment, 0.3 proud of its flanks and its end, from 0.5 under its top
-- up to `top` over the snow, so no pop at the tip lands on the fin (CLIMB.pop: a jump from the snow there
-- reaches 14.6, from a field root's log at 8, 21; the guard's top stands over both)
Heartwood.TIP_GUARD = { len = 6, top = 22 }
-- Owner 2026-12-10 (image 43, a fin seen from its foot: "better than before but still not organic; it
-- should be wide at the trunk but isn't"; the flare of build 63 covered only the inner half, then a blade
-- of one width: from the foot it read as a square post of one width on a plinth): the whole fin tapers,
-- `w0`-`w1` wide at the trunk (by its height, top0-top1) to the width of its emerging root, a `lin`
-- share of the taper straight along the run and the rest as (1 - u) ^ pow (swelling into the trunk), so
-- the width seen from past the foot grows all the way to the trunk. Its section is faceted all along: a
-- sheer shoulder each side, a bevel `bevel` of the width across (bevelMin-bevelMax) climbing `rise` a stud
-- to a crest; the two sides differ (`skew` of the bevel either way by fin, the left crest `drop` lower),
-- and a shoulder never stands lower than `sheer` over the snow (CLIMB: a jump from the snow falls short).
Heartwood.FLARE = {
	w0 = 20,
	w1 = 32,
	top0 = 25,
	top1 = 64,
	tip = 1.06, -- wider than the widest (+5%) first field log
	lin = 0.65,
	pow = 2.7,
	bevel = 0.22,
	bevelMin = 0.6,
	bevelMax = 5.5,
	rise = 1.3,
	sheer = 10.4,
	skew = 0.3,
	drop = { 0.12, 0.8 },
}
-- The field roots (owner 2026-12-09: roots throughout the zone, to the walls, over them and a little into the
-- Scar, with passages kept; the look of build 54 rejected): from buttress `root`'s foot (SURFACE_ROOTS) a
-- massive root winds across the field to its wall root (`to`, an index into WALL_ROOTS), `w` wide and `top`
-- above the snow where it surfaces, tapering to SURFACE_END. It starts under the snow where its fin's foot
-- dives into it (FOOT_DIVE; owner 2026-12-10, image 43: the low toe of build 63 read as a plinth; image 50:
-- the gap of snow between the fin's sheer end and the root read as a missing piece; Studio QA of build 60
-- A5: never a ramp onto the fin). It is a chain of logs, each a core block with a bevel wedge
-- on either top edge over a darker shoulder (a low ridge, half buried), rising out of the snow and diving
-- back under it: a dive's top lies DIVE_TOP under the snow, so the ground there is open (the crossings,
-- never more than three logs apart). Knuckles swell at the sharper bends, gold veins run in the bevels
-- (Great Ice stage 1). `fork`: a smaller root leaving it after point `at`, turning `turn` degrees to `side`
-- (+1: towards larger bearings) and winding `len` studs before it dives into the snow.
export type SurfaceSpec = {
	root: number,
	to: number,
	w: number,
	top: number,
	fork: { at: number, side: number, turn: number, len: number }?,
}
Heartwood.SURFACE_ROOTS = {
	{ root = 1, to = 6, w = 13, top = 6.5 },
	{ root = 2, to = 1, w = 15, top = 8 },
	{ root = 3, to = 2, w = 16, top = 9 },
	{ root = 4, to = 8, w = 11, top = 5.5 },
	{ root = 5, to = 4, w = 15, top = 8.5, fork = { at = 2, side = -1, turn = 56, len = 26 } },
	{ root = 6, to = 3, w = 14, top = 7.5, fork = { at = 1, side = -1, turn = 52, len = 28 } },
	{ root = 7, to = 7, w = 10, top = 5 },
} :: { SurfaceSpec }
-- Owner 2026-12-10 (build 69, image 50: "why does it look as if a piece of the root is missing? and it is
-- like that on all of them... it does not look as if it goes smoothly under the ground, it looks simply cut
-- off"): a fin (and a fork) no longer ends in a sheer face over the snow. Its bevels die out over its last
-- segment (a blade at the foot), and the blade runs on past the foot in `pieces` straight pieces of the
-- foot's width, `run` studs (less where a wall is near: its end keeps `wall` studs off the walls' faces, so
-- the field root has room there, but at least `minRun`), the first pitched `first` degrees down and each
-- next one steeper by the same step, down to `bury` under the snow; its gold vein runs on down its flank
-- into the snow. Its field root starts under the snow `overlap` studs before that end, so the snow between
-- the two hides no gap (image 43: no toe or plinth under the fin). The dive is not solid: a slope from the
-- snow up onto a fin is a ramp (Studio QA of build 60, A5), so the fin's solid parts still end in their
-- sheer BUTTRESS_END face at the foot, inside the dive, and the climb check (Heartwood.climb) is unchanged;
-- it stays queryable, so no field block spawns in it.
Heartwood.FOOT_DIVE = { pieces = 3, run = 18, minRun = 10.5, wall = 20, first = 16, bury = -1.2, overlap = 4.5 }
Heartwood.SURFACE_END = { w = 6, top = 3 } -- a field root's width and top where it meets its wall root
Heartwood.DIVE_TOP = -1.2 -- studs: a field root's top where it runs under the snow (a crossing)
Heartwood.SURFACE_STEP = 18 -- studs: a field root's log
Heartwood.LOG_BURY = 1.8 -- studs: a log's underside below the snow (or the wall's face) under its top's lowest end
Heartwood.SHELVES_MAX = 7 -- bracket fungus on the buttresses' flanks (at most two a fin)

-- the court plaza (inside HeartwoodLayout.COURT, facing the tree) and the path from the gate to it
Heartwood.COURT_SIZE = 54
-- the court's flagstones (buildCourt): course depths and stone lengths (studs), the gap between them, the
-- middle square left to the plaza's paving, their tones and their Random seed
Heartwood.COURT_FLAGS = {
	depth = { 4.5, 7.5 },
	length = { 4, 9.5 },
	gap = 0.35,
	clear = 12,
	lift = 0.06, -- the stones' tops at most this over the plaza's (the cracks stand on from here)
	tones = { hex("#E6D6B4"), hex("#D6C29C"), hex("#EDE0C6"), hex("#CDB68E") },
	seed = 4711,
}
-- the cracks on the court (court frame, -Z towards the tree): x0, z0, x1, z1, width, top over the plaza,
-- tone (1 hot Neon, 2 warm Neon, 3 a gold tip, not glowing). A split by the middle (the first carries
-- CourtLight), five rays of 2-3 zig-zag runs each, uneven in bearing and length (5-11 studs), narrowing
-- outwards. Pieces that meet differ in top by 0.03 or more and turn 19 degrees or more from each other.
-- (merge of builds 55 and 56: three warm runs turned gold tips to keep Neon within BUDGET.neon)
Heartwood.COURT_CRACKS = {
	{ -1.6, 0.6, 0.2, -0.2, 0.8, 0.09, 1 },
	{ 0.2, -0.2, 1.5, -1.4, 0.7, 0.06, 1 },
	{ 1.5, -1.4, 2.6, -3.8, 0.6, 0.03, 1 },
	{ 2.6, -3.8, 6.2, -4.6, 0.42, 0.06, 2 },
	{ 6.2, -4.6, 8.0, -7.8, 0.26, 0.03, 3 },
	{ -1.6, 0.6, -4.2, 2.4, 0.55, 0.03, 1 },
	{ -4.2, 2.4, -5.9, 4.9, 0.38, 0.06, 2 },
	{ -5.9, 4.9, -8.8, 6.0, 0.24, 0.03, 3 },
	{ 0.2, -0.2, -1.0, -3.6, 0.5, 0.03, 1 },
	{ -1.0, -3.6, -3.6, -5.3, 0.34, 0.06, 3 },
	{ -3.6, -5.3, -4.4, -8.9, 0.22, 0.03, 3 },
	{ 1.5, -1.4, 3.4, 1.6, 0.45, 0.09, 3 },
	{ 3.4, 1.6, 3.0, 4.9, 0.3, 0.06, 3 },
	{ -1.6, 0.6, -4.6, -0.9, 0.4, 0.06, 3 },
	{ -4.6, -0.9, -7.4, -0.4, 0.24, 0.03, 3 },
} :: { { any } }
Heartwood.COURT_TOP = Props.WALK_TOP + 2 * Props.LAYER_STEP -- above the path's end, which runs under it
-- (the court lies a little west of the gate: the path bends east, then back west under the plaza)
Heartwood.PATH = {
	Vector3.new(HL.GATE_X, 0, HL.RECT.maxZ + 1),
	Vector3.new(HL.GATE_X + 9, 0, HL.RECT.maxZ - 20),
	HL.COURT.centre + Vector3.new(4, 0, 24),
} :: { Vector3 }

-- the surviving pockets of old woodland (centre, radius) and the bloom clumps, all off the view from
-- the gate to the tree: a big pocket in the open east half, a small one in the far west corner behind the
-- tree, and clumps of uneven spacing near the walls
Heartwood.POCKETS = {
	{ c = Vector3.new(HL.CENTRE.X + 112, 0, HL.RECT.minZ + 38), r = 22 },
	{ c = Vector3.new(HL.CENTRE.X - 118, 0, HL.RECT.minZ + 27), r = 16 },
} :: { { c: Vector3, r: number } }
Heartwood.CLUMPS = {
	Vector3.new(HL.CENTRE.X - 131, 0, HL.RECT.maxZ - 66),
	Vector3.new(HL.CENTRE.X + 127, 0, HL.RECT.maxZ - 41),
	Vector3.new(HL.CENTRE.X + 136, 0, HL.CENTRE.Z - 30),
	Vector3.new(HL.CENTRE.X - 137, 0, HL.CENTRE.Z - 41),
	Vector3.new(HL.CENTRE.X + 22, 0, HL.RECT.minZ + 14),
} :: { Vector3 }
Heartwood.SIGHT_HALF = 24 -- no decor within this of the line from the gate to the trunk
Heartwood.BLOOM_REACH = 700 -- studs: the bloom's level falls slowly here (the heart of the bloom)

-- budgets (GAME_SPEC §13 rev 147; tests/HeartwoodWorld.spec checks them)
-- parts 2,600 (was 1,800; Studio QA 2026-12-09 D07/D08 FAIL, owner: "decorations around it so the zone does
-- not feel empty" and "roots throughout the whole zone, even on the walls": a grove scaled to the 640-stud
-- tree (mid-size radiant trees, crystal outcrops, thickets, boulder fields, fallen giant leaves, a finished
-- shrine, root-lifted ground), forking and arching surface roots, long roots across the field, roots over
-- the walls, root bows over the walk and the trunk's bark plates; a plain zone has about 2,400). Lights 6
-- (was 5: warm lights under the crown and on the trunk, so the gold reads in its own shade and the trunk's
-- foot glows), emitters 8 (was 6: the golden aura, owner 2026-12-09: glints round the crown, motes round
-- the trunk's foot, golden leaves falling under the crown), Neon 110 (was 60: the owner's golden veins
-- spiralling up the trunk and out along the limbs, the crown's lantern leaves, the shelf fungi's rims).
-- Studio QA R2 and the owner 2026-12-09 (rev 52): parts 2,800 (the owner's cap: "MASSIVE roots on the
-- surface", humps of three tiers with knuckles and saddles across the field, thick roots climbing the walls,
-- bracket fungus fans; GreatRoots about 290 -> 400), lights then rose from 6 to 7 (a warm pool light at the trunk's foot
-- on the court's side, R2 P06 "no obvious foot glow"; a PointLight's range is at most 60, so the foot's
-- glow needs its own), emitters 8 (the aura's fourth, the glow pool's haze, replaces nothing: the tree has
-- 4 tagged + the petals + 2 crown motes, the court 1), Neon 125 (was 110: the trunk's glow pool, about 12
-- flush cells, and the infection's seams on the walls, 12 strips; the fungus gills replace its rims).
-- Owner 2026-12-09 (build 56, the roots rebuilt: buttress fins at the trunk, field roots of bevelled logs
-- across the zone to the walls, up and over them; the roots' coverage kept, their look changed): parts 3,000
-- (was 2,800; the coordinator's cap for the round: a log is a core, two bevel wedges and a shoulder where a
-- plank was one or two parts, a fin segment a body, a slope wedge and two flared feet).
-- Build 80 raises the light cap from 7 to 9. Each of four crown openings gets a short-range, shadowless amber light
-- in place of two off-centre lights. Five existing lights serve the trunk, pool, court and gate.
Heartwood.BUDGET = { parts = 3000, tree = 450, lights = 9, emitters = 8, neon = 125, materials = 8 }
-- Reserve room for the walk's lamps, the glow pool and the remaining decor after buildGrove.
Heartwood.GROVE_RESERVE = 70

-- palette: warm gold bark with glowing seams, gold and pearl leaves, warm pearl crystal. Studio QA
-- 2026-12-09 (H02, H03): the pale grey-gold read grey in its own shade and blue in the haze; the bark and
-- leaves are now higher in value and saturation, the seams brighter.
local BARK = hex("#E6B567")
local BARK_DARK = hex("#CC9147")
local BARK_LIGHT = hex("#F2CD86")
-- owner 2026-12-10 ("bark with tonal contrast"): the darker bark plates and furrows, and the palest crests
-- (roles: BARK the body, BARK_PLATE the darker plates between, BARK_LIGHT the faces that catch the light,
-- BARK_CREST the tops, BARK_FURROW the deep furrows on the trunk, MOSS in the hollows and the shade)
local BARK_PLATE = hex("#C98C45")
local BARK_CREST = hex("#F7D99C")
local BARK_FURROW = hex("#A8733A")
local MOSS = { hex("#A3AE45"), hex("#B5B552"), hex("#8FA03F") }
local SEAM = hex("#FFC93F")
local LEAF = { hex("#FFC42E"), hex("#F7A91C"), hex("#FFD65A") }
-- the pads' undersides (warm amber, not the sky's blue) and the glowing lantern leaves hung under them
local LEAF_UNDER = { hex("#EE951E"), hex("#F4A83C") }
local LANTERN = hex("#FFD66E")
local PEARL = hex("#FFF2C8")
local CRYSTAL = { hex("#FFF3D6"), hex("#FFD36B"), hex("#FFE4A3") }
-- the roots' darker shoulders and the fins' flared feet (the crevices against the snow)
local CREVICE = hex("#B9803C")
local BUD = hex("#FFEDBE")
local COURT = hex("#EFE4CB")
-- the court's cracks: hot and warm glow (Neon) and the gold tips (Heartwood.COURT_CRACKS)
local COURT_CRACK = { hex("#FFB23A"), hex("#F7962C"), hex("#EBA945") }
-- the bloom's ground, gold (owner 2026-12-09: "everything yellow, like it's fully infected"; was the pale
-- #F9EDCF snow; bound to TP_Snow here, so world/Materials keeps it)
local GROUND = hex("#F4C766")
local RADIANT_ICE = hex("#F8E3A6")
local WALL = hex("#D2AC62") -- gold-stained stone (the infection; was #C8BB9C)
local RIDGE = hex("#C49C58")
local GLOW = hex("#FFE2A8")
local UNDER_GLOW = hex("#FFC86E") -- the warm lights in the tree's shade
local FOOT_GLOW = hex("#FFA24A") -- the lights at the trunk's foot: amber, not white over the snow
local PAVING = hex("#C99A5A") -- the walk: worn amber stone, deeper than the gold ground (was #E8D9B0)
-- the bracket fungus on the roots (the grove): cream lips over ochre caps on a darker ochre back, glowing
-- gold gills under them (Studio QA D06b: the paler caps read grey in the roots' shade; R2 D06: grey steps
-- with yellow strips, now warm ochre fans)
local FUNGUS = { hex("#F4DFA8"), hex("#DDA94E") }
local FUNGUS_DARK = hex("#C98F3A")
local GILLS = hex("#FFB52E")

type Rng = Random

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Horizontal distance from `p` to the segment a..b.
local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (ap - ab * t).Magnitude
end

-- A box whose local Y runs from `a` to `b` (w across, d deep), turned `roll` about that axis.
local function beam(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	w: number,
	d: number,
	roll: number,
	color: Color3,
	props: Kit.Props?
): Part
	local axis = b - a
	local up = axis.Unit
	local ref = if math.abs(up.Y) < 0.98 then Vector3.yAxis else Vector3.xAxis
	local right0 = ref:Cross(up).Unit
	local back0 = right0:Cross(up)
	local right = right0 * math.cos(roll) + back0 * math.sin(roll)
	return Kit.part(
		parent,
		name,
		Vector3.new(w, axis.Magnitude, d),
		CFrame.fromMatrix((a + b) / 2, right, up),
		color,
		props
	)
end

local function tag(p: Instance, stage: number)
	CollectionService:AddTag(p, Heartwood.GLOW_TAG)
	p:SetAttribute("Stage", stage)
end

-- Keep the gold visible in shadow. A single untextured segment sits directly
-- on the inlay. The buried ends already emit light. Great Ice updates the
-- part and beam together during the pulse, with no extra lights or loop.
local function rootGlow(part: BasePart)
	tag(part, 1)
	if part.Material == M.Neon then
		return
	end
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position = Vector3.new(0, part.Size.Y / 2 + 0.025, part.Size.Z / 2)
	b.Position = Vector3.new(0, a.Position.Y, -part.Size.Z / 2)
	a.Parent, b.Parent = part, part
	local line = Instance.new("Beam")
	line.Name = "Sap"
	line.Attachment0, line.Attachment1 = a, b
	line.Color = ColorSequence.new(SEAM)
	line.Transparency = NumberSequence.new(0)
	line.Width0, line.Width1 = part.Size.X, part.Size.X
	line.LightInfluence = 0
	line.Brightness = 1.65
	line.FaceCamera = true
	line.Segments = 1
	line.Parent = part
end

local function kp(t: number, v: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(t, v)
end

local function light(part: BasePart, name: string, range: number, brightness: number): PointLight
	local l = Instance.new("PointLight")
	l.Name = name
	l.Color = GLOW
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
	return l
end

-- Falling gold petals from the crown (the Great Ice's client also bursts this emitter at the crack).
local function petals(part: BasePart): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Petals"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(hex("#FFE08A"), hex("#F2B33C"))
	e.LightEmission = 0.6
	e.LightInfluence = 0.4
	e.Size = NumberSequence.new({ kp(0, 0.9), kp(0.8, 0.8), kp(1, 0) })
	e.Transparency = NumberSequence.new({ kp(0, 1), kp(0.1, 0.1), kp(0.85, 0.3), kp(1, 1) })
	e.Lifetime = NumberRange.new(9, 13)
	e.Rate = 2.5
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Acceleration = Vector3.new(0.4, -1.6, 0.2)
	e.Drag = 0.6
	e.RotSpeed = NumberRange.new(-60, 60)
	e.Rotation = NumberRange.new(0, 360)
	e.Parent = part
	return e
end

-- ---------------------------------------------------------------------------------------------------
-- Flat faces: a new upright part's top and raised underside keep clear of the tops and undersides of
-- the parts they lie over (CoplanarLint: two faces in one plane flicker). Boxes are world AABBs.

type Box = { lo: Vector3, hi: Vector3 }
local CLEAR = 0.06

local function boxOf(p: BasePart): Box
	local lo, hi = Bounds.aabb(p)
	return { lo = lo, hi = hi }
end

local function overlapsXZ(q: Box, lo: Vector3, hi: Vector3): boolean
	return q.lo.X < hi.X - 0.05 and q.hi.X > lo.X + 0.05 and q.lo.Z < hi.Z - 0.05 and q.hi.Z > lo.Z + 0.05
end

-- Whether any of the heights `ys` lies within CLEAR of a top or bottom of a box overlapping lo..hi.
local function clash(around: { Box }, lo: Vector3, hi: Vector3, ys: { number }): boolean
	for _, q in around do
		if overlapsXZ(q, lo, hi) then
			for _, y in ys do
				if math.abs(q.hi.Y - y) < CLEAR or math.abs(q.lo.Y - y) < CLEAR then
					return true
				end
			end
		end
	end
	return false
end

-- Kit.part for an upright part (turned about Y only) lifted by the smallest step that keeps its top and
-- bottom clear of `around`; its box joins `around`.
local function upright(
	around: { Box },
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	props: Kit.Props?
): Part
	local p = Kit.part(parent, name, size, cf, color, props)
	local b = boxOf(p)
	for step = 0, 20 do
		local d = step * 0.07
		if not clash(around, b.lo, b.hi, { b.hi.Y + d, b.lo.Y + d }) then
			if d > 0 then
				p.CFrame = p.CFrame + Vector3.new(0, d, 0)
				b = boxOf(p)
			end
			break
		end
	end
	table.insert(around, b)
	return p
end

-- ---------------------------------------------------------------------------------------------------
-- The tree

-- The main leaf isn't necessarily the exposed face. Find the lowest overlapping
-- pad at each candidate, favouring a broad opening clear of limbs and hanging crystals.
-- All pads are yaw-only. Slide the line sideways only as needed, keeping its bearing.
local function shaftOpening(tree: Model, start: Vector3, direction: Vector3, radius: number): Vector3
	local nearby: { BasePart } = {}
	for _, p in tree:GetChildren() do
		if p:IsA("BasePart") and p.Transparency < 1 and (p.Position - start).Magnitude < 100 + p.Size.Magnitude / 2 then
			table.insert(nearby, p)
		end
	end
	local best, score = start, -math.huge
	-- Search within one beam width of the authored line, in half-width steps.
	for _, dx in { 0, -14, 14, -28, 28 } do
		for _, dz in { 0, -14, 14, -28, 28 } do
			local xz = start + Vector3.new(dx, 0, dz)
			local underside, clearance = math.huge, 0
			for _, p in nearby do
				if not p.Name:match("^Pad%d+%u$") then
					continue
				end
				local h = p.Size / 2
				local y = p.Position.Y - h.Y
				local q = p.CFrame:PointToObjectSpace(xz)
				local edge = math.min(h.X - math.abs(q.X), h.Z - math.abs(q.Z))
				if edge >= 0 and y < underside then
					underside, clearance = y, math.min(radius, edge)
				end
			end
			if math.abs(underside - start.Y) > 70 then
				continue
			end
			local at = Vector3.new(xz.X, underside - 0.05, xz.Z)
			for _, p in nearby do
				local h = p.Size / 2
				if p.Name:match("^Pad%d+%u$") and p.Position.Y - h.Y >= underside then
					continue
				end
				-- Reserve a widening viewing cone so crystals beside the source do not mask the glow.
				for _, depth in { 0, 8, 16, 24, 32, 40 } do
					local q = p.CFrame:PointToObjectSpace(at + direction * depth)
					local gap = (q - q:Max(-h):Min(h)).Magnitude
					clearance = math.min(clearance, gap - depth * 0.5)
				end
			end
			-- Prefer clearance to small lateral shifts. The cross product measures distance to the original line.
			local value = clearance * 6 - (at - start):Cross(direction).Magnitude
			if value > score then
				best, score = at, value
			end
		end
	end
	return best
end

local function buildTree(parent: Instance, rng: Rng): Model
	local m = Kit.model(parent, Heartwood.TREE_NAME)
	m:SetAttribute("PropKind", Heartwood.TREE_NAME)
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	-- Controllers/TreeAuraController finds it by this tag for its far glow (Studio QA R2 P01)
	CollectionService:AddTag(m, HL.TREE_TAG)
	local around: { Box } = {}
	local cfg = Heartwood.TREE
	local root = HL.TREE
	local S = Heartwood.TREE_SCALE
	local function bark(y: number): Kit.Props
		local low = y * S < cfg.collideBelow -- the segment's foot once the tree is scaled
		return { material = M.SmoothPlastic, collide = low, query = low }
	end
	local still: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }

	-- trunk: stacked faceted segments (a block and a narrower one turned 45 degrees through it), each
	-- turned 8-15 degrees from the one below and drifting a little off the line, with glowing seams
	local n = cfg.segments
	local segH = (cfg.split + 0.6) / n
	local yaw = rng:NextNumber() * math.pi
	local y = -0.6
	local centre = root
	local segs: { { cf: CFrame, w: number, h: number, y0: number } } = {}
	for k = 1, n do
		local u = (k - 1) / (n - 1)
		local w = lerp(cfg.base, cfg.top, u ^ 0.85)
		yaw += math.rad(cfg.twist[1] + rng:NextNumber() * (cfg.twist[2] - cfg.twist[1]))
		if k > 1 then
			centre = root + Vector3.new(math.sin(k * 0.9) * 1.3, 0, math.cos(k * 0.7) * 1.1)
		end
		local main = upright(
			around,
			m,
			`Trunk{k}`,
			Vector3.new(w, segH, w * 0.92),
			CFrame.new(centre.X, y + segH / 2, centre.Z) * CFrame.Angles(0, yaw, 0),
			if k % 2 == 0 then BARK_LIGHT else BARK,
			bark(y)
		)
		table.insert(segs, { cf = main.CFrame, w = w, h = segH, y0 = y })
		upright(
			around,
			m,
			`Trunk{k}Facet`,
			Vector3.new(w * 0.84, segH - 0.2, w * 0.84),
			CFrame.new(centre.X, y - 0.15 + (segH - 0.2) / 2, centre.Z) * CFrame.Angles(0, yaw + math.rad(45), 0),
			BARK_FURROW,
			bark(y)
		)
		y += segH
	end
	local trunkTop = Vector3.new(centre.X, y, centre.Z)

	-- bark plates (Studio QA 2026-12-09, H03: the trunk read as grey stacked boxes with visible steps):
	-- overlapping ridges across every joint between two segments, at the main block's four corners and
	-- the facet's four (the trunk's eight edges), each of uneven height and reach into the two segments,
	-- so the joints read as bark, not as the tops of boxes
	local cornerA = math.deg(math.atan2(0.46, 0.5))
	local corners = {
		{ a = 0, r = 0.594, w = 0.17 },
		{ a = cornerA, r = 0.679, w = 0.21 },
		{ a = 90, r = 0.594, w = 0.17 },
		{ a = 180 - cornerA, r = 0.679, w = 0.21 },
		{ a = 180, r = 0.594, w = 0.17 },
		{ a = 180 + cornerA, r = 0.679, w = 0.21 },
		{ a = 270, r = 0.594, w = 0.17 },
		{ a = 360 - cornerA, r = 0.679, w = 0.21 },
	}
	local plates = 0
	for k = 1, #segs - 1 do
		local lo, hi = segs[k], segs[k + 1]
		local joint = lo.y0 + lo.h
		-- the facet is turned 45 degrees in the segment: its corners lie on the segment's own axes
		for c, cn in corners do
			plates += 1
			local a = math.rad(cn.a)
			local d = lo.cf:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
			d = Vector3.new(d.X, 0, d.Z).Unit
			local down = lo.h * (0.4 + rng:NextNumber() * 0.4)
			local up = hi.h * (0.3 + rng:NextNumber() * 0.45)
			local w = lo.w
			local at = Vector3.new(lo.cf.Position.X, joint + (up - down) / 2, lo.cf.Position.Z) + d * (cn.r - 0.05) * w
			upright(
				around,
				m,
				`Bark{plates}`,
				Vector3.new(cn.w * w * (0.85 + rng:NextNumber() * 0.3), up + down, 0.15 * w),
				CFrame.lookAt(at, at + d),
				-- (owner 2026-12-10, "bark with tonal contrast": light and dark plates in bands that spiral up
				-- the trunk, a corner on at each joint)
				({ BARK_CREST, BARK_LIGHT, BARK, BARK_PLATE })[(c + k) % 4 + 1],
				-- only plates whose top stays under the trunk's collidable height collide (once scaled)
				if (joint + up) * S < cfg.collideBelow + 6 then bark(0) else still
			)
		end
	end

	-- Unequal gaps, weight and fork heights keep the spiral from reading as four
	-- identical stripes. Each fork grows on the same face as its parent.
	local ridges = {
		{ corner = 1, weight = 0.82, forks = { [4] = -1 } },
		{ corner = 3, weight = 1.16, forks = { [2] = 1, [6] = -1 } },
		{ corner = 4, weight = 0.66, forks = { [5] = 1 } },
		{ corner = 7, weight = 1, forks = { [3] = -1, [7] = 1 } },
		-- A thinner vein climbs only the first three steps in the broad west gap.
		{ corner = 6, weight = 0.7, forks = {}, last = 3 },
	}
	local veinDir = flat(HL.COURT.centre - root).Unit
	local dense = math.atan2(veinDir.Z, veinDir.X)
	local seams = 0
	local inkDepth, inkProud = 0.06, 0.011
	for tier = 1, #segs - 1 do
		for _, ridge in ridges do
			if ridge.last and tier > ridge.last then
				continue
			end
			local index = (tier - 1) * #corners + ridge.corner
			local plate = m:FindFirstChild(`Bark{index}`) :: BasePart
			local size = plate.Size
			local width = math.min(size.X * 0.16, 0.78) * ridge.weight
			-- Aim each end halfway to the neighbouring ridge in this plate's frame.
			-- Split any vertical overlap and reserve half the ink width on all four edges.
			local halfX, halfY = (size.X - width) / 2 - 0.01, (size.Y - width) / 2 - 0.01
			local function endpoint(step: number): (number, number)
				local other = m:FindFirstChild(`Bark{index + step * #corners}`) :: BasePart?
				if not other then
					return -step * halfX * 0.6, step * halfY
				end
				local delta = plate.CFrame:PointToObjectSpace(other.Position)
				local x = math.clamp(delta.X / 2, -halfX, halfX)
				local reach = (step * delta.Y + (size.Y - other.Size.Y) / 2) / 2
				return x, step * math.clamp(reach, halfY * 0.45, halfY)
			end
			local x0, y0 = endpoint(-1)
			local x1, y1 = endpoint(1)
			if ridge.last == tier then
				x1, y1 = halfX * 0.67, halfY * 0.57
			end
			local function draw(ax: number, ay: number, bx: number, by: number, w: number, proud: number)
				local dx, dy = bx - ax, by - ay
				seams += 1
				local p = Kit.part(
					m,
					`Seam{seams}`,
					Vector3.new(w, math.sqrt(dx * dx + dy * dy), inkDepth),
					plate.CFrame
						* CFrame.new((ax + bx) / 2, (ay + by) / 2, -size.Z / 2 - proud + inkDepth / 2)
						* CFrame.Angles(0, 0, math.atan2(-dx, dy)),
					SEAM,
					{ material = M.Neon, collide = false, query = false, castShadow = false }
				)
				p:SetAttribute("LogicOk", "material: a golden vein in the giant tree's bark")
			end
			draw(x0, y0, x1, y1, width, inkProud)
			local fork = ridge.forks[tier]
			if fork then
				-- Separate the crossing faces by 0.036 studs after scaling.
				local t = if fork > 0 then 0.28 else 0.51
				draw(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, halfX * fork, y1 * 0.83, width * 0.63, inkProud + 0.012)
			end
		end
	end

	-- limbs: chains of beams; each runs a little past its elbow (and the next starts a little before it),
	-- so the bend's outer side is closed without a separate joint block
	local function limb(
		name: string,
		start: Vector3,
		dirs: { Vector3 },
		lens: { number },
		widths: { number }
	): { Vector3 }
		local pts = { start }
		local a = start
		for j, d in dirs do
			local du = d.Unit
			local b = a + du * lens[j]
			local roll = rng:NextNumber() * math.pi
			local from = if j == 1 then a else a - du * widths[j] * 0.45
			local to = if j < #dirs then b + du * widths[j] * 0.4 else b
			beam(
				m,
				`{name}{j}`,
				from,
				to,
				widths[j],
				widths[j] * 0.88,
				roll,
				if j % 2 == 0 then BARK_LIGHT else BARK,
				still
			)
			a = b
			table.insert(pts, b)
		end
		return pts
	end
	-- the leader: the trunk's line on up through the crown to the top pad
	local lean = Vector3.new((rng:NextNumber() - 0.5) * 0.12, 1, (rng:NextNumber() - 0.5) * 0.12)
	local leaderDirs: { Vector3 } = {}
	for j = 1, 7 do
		table.insert(leaderDirs, lean + Vector3.new(math.sin(j * 1.7 + yaw) * 0.06, 0, math.cos(j * 1.3 + yaw) * 0.06))
	end
	local crown = Heartwood.CROWN
	local leader = limb(
		"Leader",
		trunkTop - Vector3.new(0, 4, 0),
		leaderDirs,
		{ 18, 18, 17, 17, 16, 16, 15 },
		{ 13, 11.5, 10, 8.5, 7.2, 6, 5 }
	)
	-- the leader's centre line at height yy (the trunk's below the leader)
	local function axis(yy: number): Vector3
		if yy <= leader[1].Y then
			return Vector3.new(trunkTop.X, yy, trunkTop.Z)
		end
		for j = 1, #leader - 1 do
			local a, b = leader[j], leader[j + 1]
			if yy <= b.Y or j == #leader - 1 then
				local t = math.clamp((yy - a.Y) / math.max(b.Y - a.Y, 1e-3), 0, 1)
				local p = a:Lerp(b, t)
				return Vector3.new(p.X, yy, p.Z)
			end
		end
		return Vector3.new(leader[1].X, yy, leader[1].Z)
	end

	-- foliage pads (owner 2026-12-09 on a view from under the crown: "the foliage seems flattened"): domed
	-- clusters of overlapping blocky masses of gold leaf, not shelves: two thick crossing masses, a third
	-- and a fourth hanging lower at the outer rim and one flank (the edges droop, and from below the
	-- underside shows stacked masses), a dome on top and a pearl cap, each turned its own way; the pads'
	-- tops are the crown's blaze (Great Ice stage 3). `out`: the pad's outward direction (its limb's).
	local pads: { { base: { Part }, tops: { Part }, at: Vector3, size: number, out: Vector3 } } = {}
	local function leaf(name: string, size: Vector3, at: Vector3, turn: number, color: Color3): Part
		return upright(around, m, name, size, CFrame.new(at) * CFrame.Angles(0, turn, 0), color, still)
	end
	local function pad(at: Vector3, sz: number, out: Vector3?)
		local k = #pads + 1
		local turn = rng:NextNumber() * math.pi
		local o = out
			or (function(): Vector3
				local a = rng:NextNumber() * math.pi * 2
				return Vector3.new(math.cos(a), 0, math.sin(a))
			end)()
		local side = Vector3.new(-o.Z, 0, o.X) * (if rng:NextNumber() < 0.5 then 1 else -1)
		local t = sz * (Heartwood.PAD_DEPTH + rng:NextNumber() * 0.04)
		local base = {
			leaf(`Pad{k}A`, Vector3.new(sz, t, sz * 0.78), at + Vector3.new(0, t / 2 - 1.2, 0), turn, LEAF[1 + k % 3]),
			leaf(
				`Pad{k}B`,
				Vector3.new(sz * 0.8, t * 0.88, sz * 0.92),
				at
					+ Vector3.new(
						(rng:NextNumber() - 0.5) * sz * 0.2,
						t * 0.4 - 0.7,
						(rng:NextNumber() - 0.5) * sz * 0.2
					),
				turn + 0.45 + rng:NextNumber() * 0.4,
				LEAF[1 + (k + 1) % 3]
			),
		}
		-- the drooping masses: lower at the outer rim and on one flank
		local droop = leaf(
			`Pad{k}E`,
			Vector3.new(sz * 0.52, t * 0.78, sz * 0.44),
			at + o * sz * (0.3 + rng:NextNumber() * 0.06) + Vector3.new(0, -t * 0.3 - 1.2, 0),
			turn + 0.2 + rng:NextNumber() * 0.6,
			LEAF[1 + (k + 2) % 3]
		)
		local flank = leaf(
			`Pad{k}F`,
			Vector3.new(sz * 0.42, t * 0.64, sz * 0.36),
			at + side * sz * (0.28 + rng:NextNumber() * 0.06) - o * sz * 0.08 + Vector3.new(0, -t * 0.45 - 1.2, 0),
			turn + 0.9 + rng:NextNumber() * 0.5,
			LEAF[1 + k % 3]
		)
		table.insert(base, droop)
		table.insert(base, flank)
		-- (owner 2026-12-10: the crown denser, fewer gaps to see through) the larger pads fill out: a mass on
		-- the other flank and one in towards the trunk, both hanging a little lower
		if sz >= 26 then
			table.insert(
				base,
				leaf(
					`Pad{k}G`,
					Vector3.new(sz * 0.46, t * 0.7, sz * 0.4),
					at
						- side * sz * (0.27 + rng:NextNumber() * 0.06)
						+ o * sz * 0.05
						+ Vector3.new(0, -t * 0.38 - 1.2, 0),
					turn + 1.3 + rng:NextNumber() * 0.5,
					LEAF[1 + (k + 1) % 3]
				)
			)
			table.insert(
				base,
				leaf(
					`Pad{k}H`,
					Vector3.new(sz * 0.5, t * 0.62, sz * 0.42),
					at - o * sz * (0.3 + rng:NextNumber() * 0.06) + Vector3.new(0, -t * 0.2 - 1.2, 0),
					turn + 0.6 + rng:NextNumber() * 0.5,
					LEAF[1 + k % 3]
				)
			)
		end
		-- the dome over the crossing masses and its pearl cap
		local mt = t * (0.66 + rng:NextNumber() * 0.08)
		local midAt = at
			+ Vector3.new(
				(rng:NextNumber() - 0.5) * sz * 0.16,
				t - 1.2 + mt / 2 - 0.3,
				(rng:NextNumber() - 0.5) * sz * 0.16
			)
		local midPlate = leaf(
			`Pad{k}C`,
			Vector3.new(sz * 0.62, mt, sz * 0.54),
			midAt,
			turn + rng:NextNumber() * 0.8,
			LEAF[1 + (k + 2) % 3]
		)
		local ct = t * (0.4 + rng:NextNumber() * 0.06)
		local cap = leaf(
			`Pad{k}D`,
			Vector3.new(sz * 0.34, ct, sz * 0.3),
			midPlate.Position
				+ Vector3.new(
					(rng:NextNumber() - 0.5) * sz * 0.12,
					mt / 2 + ct / 2 - 0.3,
					(rng:NextNumber() - 0.5) * sz * 0.12
				),
			turn + rng:NextNumber() * 1.2,
			PEARL
		)
		-- the underside (Studio QA 2026-12-09, H03: the crown's underside read as a blue block mass): a
		-- warm amber mass under the crossing ones and, under the larger pads, a glowing lantern leaf
		local a = base[1]
		local aBottom = a.Position.Y - a.Size.Y / 2
		local ut = t * 0.3
		local under = leaf(
			`Pad{k}U`,
			Vector3.new(sz * 0.62, ut, sz * 0.5),
			Vector3.new(a.Position.X, aBottom + 0.3 - ut / 2, a.Position.Z)
				- o * sz * 0.08
				+ Vector3.new((rng:NextNumber() - 0.5) * sz * 0.1, 0, (rng:NextNumber() - 0.5) * sz * 0.1),
			turn + 0.25 + rng:NextNumber() * 0.3,
			LEAF_UNDER[1 + k % 2]
		)
		if sz >= 26 then
			local lt = 0.8
			local lantern = upright(
				around,
				m,
				`Pad{k}L`,
				Vector3.new(sz * 0.24, lt, sz * 0.18),
				CFrame.new(
					under.Position
						+ Vector3.new(
							(rng:NextNumber() - 0.5) * sz * 0.16,
							-ut / 2 + 0.25 - lt / 2,
							(rng:NextNumber() - 0.5) * sz * 0.16
						)
				) * CFrame.Angles(0, turn + 0.9 + rng:NextNumber() * 0.5, 0),
				LANTERN,
				{ material = M.Neon, collide = false, query = false, castShadow = false }
			)
			lantern:SetAttribute("LogicOk", "material: a glowing lantern leaf under a crown pad")
		end
		table.insert(pads, { base = base, tops = { midPlate, cap }, at = at, size = sz, out = o })
	end
	-- limbs at uneven bearings and heights, the lower ones reaching farther, bending out and up, each
	-- ending under a pad (the four lowest also carry a small pad at their elbow)
	for i, spec in crown.limbs do
		local az = math.rad(spec.az + (rng:NextNumber() - 0.5) * 2 * Heartwood.LIMB_JITTER)
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local side = Vector3.new(-out.Z, 0, out.X)
		local reach = spec.reach + (rng:NextNumber() - 0.5) * 4
		local rise = spec.rise + (rng:NextNumber() - 0.5) * 6
		local bend = (rng:NextNumber() - 0.5) * 8
		local s = axis(spec.y)
		local p1 = s + out * reach * 0.3 + Vector3.new(0, rise * 0.5, 0) + side * bend * 0.4
		local p2 = s + out * reach * 0.68 + Vector3.new(0, rise * 0.86, 0) + side * bend
		local p3 = s + out * reach + Vector3.new(0, rise, 0) + side * bend * 0.7
		local w = spec.w
		local pts = limb(`Limb{i}`, s - out * 2, { p1 - (s - out * 2), p2 - p1, p3 - p2 }, {
			(p1 - (s - out * 2)).Magnitude,
			(p2 - p1).Magnitude,
			(p3 - p2).Magnitude,
		}, { w, w * 0.8, w * 0.64 })
		pad(pts[#pts] + Vector3.new(0, 0.6, 0), spec.pad + (rng:NextNumber() - 0.5) * 4, out)
		if i <= 4 then
			pad(
				pts[3] + Vector3.new(0, w * 0.4 + 0.4, 0) + side * (if i % 2 == 0 then 1 else -1) * 2,
				spec.pad * 0.6,
				out
			)
		end
	end
	-- Players look up into the crown. Follow the lowest long face of each
	-- rolled timber, including the overlap at both ends of the elbow.
	local function veinAlong(part: BasePart, width: number)
		local best, axisV, half = -math.huge, Vector3.zero, 0
		for _, c in
			{
				{ v = Vector3.xAxis, h = part.Size.X / 2 },
				{ v = -Vector3.xAxis, h = part.Size.X / 2 },
				{ v = Vector3.zAxis, h = part.Size.Z / 2 },
				{ v = -Vector3.zAxis, h = part.Size.Z / 2 },
			}
		do
			local up = -part.CFrame:VectorToWorldSpace(c.v).Y
			if up > best then
				best, axisV, half = up, c.v, c.h
			end
		end
		local len = part.Size.Y - 0.02
		local size = if math.abs(axisV.X) > 0
			then Vector3.new(inkDepth, len, width)
			else Vector3.new(width, len, inkDepth)
		seams += 1
		local p = Kit.part(
			m,
			`Seam{seams}`,
			size,
			part.CFrame * CFrame.new(axisV * (half + inkProud - inkDepth / 2)),
			SEAM,
			{ material = M.Neon, collide = false, query = false, castShadow = false }
		)
		p:SetAttribute("LogicOk", "material: a golden vein in the giant tree's bark")
	end
	for i, spec in crown.limbs do
		local off =
			math.abs(math.deg(math.atan2(math.sin(math.rad(spec.az) - dense), math.cos(math.rad(spec.az) - dense))))
		for j = 1, 3 do
			-- Preserve the two draws formerly used by a partial upper stripe.
			-- Subsequent pads, crystals and world dressing share this stream.
			if (off < 75 or i == #crown.limbs) and (j < 3 or off < 45) then
				rng:NextNumber()
				rng:NextNumber()
			end
			veinAlong(m:FindFirstChild(`Limb{i}{j}`) :: BasePart, spec.w * (0.14 - j * 0.018))
		end
	end
	for j = 1, 3 do
		rng:NextNumber()
		rng:NextNumber()
		veinAlong(m:FindFirstChild(`Leader{j}`) :: BasePart, 1.1 - j * 0.15)
	end
	-- pads on the leader, up to the top one
	for _, lp in crown.leaderPads do
		pad(axis(lp.y), lp.size + (rng:NextNumber() - 0.5) * 3)
	end

	-- hanging crystal-leaf clusters under the outer edge of the larger pads
	local hung = 0
	for _, pd in pads do
		if pd.size >= 26 then
			local p = pd.base[1]
			local half = p.Size / 2
			local out = flat(p.Position - axis(p.Position.Y))
			if out.Magnitude < 0.5 then
				out = Vector3.xAxis
			end
			local best, bestD = p.Position, -math.huge
			for _, cx in { -1, 1 } do
				for _, cz in { -1, 1 } do
					local wc = p.CFrame:PointToWorldSpace(Vector3.new(cx * half.X * 0.7, -half.Y, cz * half.Z * 0.7))
					local dd = flat(wc - p.Position):Dot(out)
					if dd > bestD then
						best, bestD = wc, dd
					end
				end
			end
			for q = 1, rng:NextInteger(2, 4) do
				hung += 1
				local len = 7 + rng:NextNumber() * 7
				local off = Vector3.new((rng:NextNumber() - 0.5) * 5, 0, (rng:NextNumber() - 0.5) * 5)
				local wq = 1.5 + rng:NextNumber() * 0.8
				Kit.part(
					m,
					`Crystal{hung}`,
					Vector3.new(wq, len, wq),
					CFrame.new(best + off + Vector3.new(0, 0.45 - len / 2 - q * 0.013, 0))
						* CFrame.Angles(0, math.rad(45) + rng:NextNumber() * 0.4, 0),
					CRYSTAL[(hung % #CRYSTAL) + 1],
					{
						material = M.SmoothPlastic,
						transparency = 0,
						reflectance = 0.04,
						collide = false,
						query = false,
						castShadow = false,
					}
				)
			end
		end
	end

	-- crown buds (Great Ice stage 2): small pearl blocks on the pads' middle layers; the blaze (stage 3):
	-- every pad's middle layer and cap
	local buds = 0
	for _, pd in pads do
		local mid = pd.tops[1]
		for _ = 1, (if pd.size >= 26 then 2 else 1) do
			buds += 1
			local half = mid.Size / 2
			local lp =
				Vector3.new((rng:NextNumber() - 0.5) * half.X * 1.4, half.Y, (rng:NextNumber() - 0.5) * half.Z * 1.4)
			local s = 1.8 + rng:NextNumber() * 0.9
			local cf = CFrame.new(mid.CFrame:PointToWorldSpace(lp) + Vector3.new(0, s * 0.45 - 0.25, 0))
				* CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
			-- a face level with another piece's is moved off it by setting the bud deeper into its plate
			-- (raising it would lift it off the plate)
			local bud = Kit.part(m, `Bud{buds}`, Vector3.new(s, s * 0.9, s), cf, BUD, still)
			local bb = boxOf(bud)
			for step = 0, 12 do
				local d = -step * 0.07
				if not clash(around, bb.lo, bb.hi, { bb.hi.Y + d, bb.lo.Y + d }) then
					bud.CFrame = cf + Vector3.new(0, d, 0)
					break
				end
			end
			table.insert(around, boxOf(bud))
			tag(bud, 2)
		end
		for _, top in pd.tops do
			tag(top, 3)
		end
	end
	-- the petals fall from the lowest pad (a stage-3 plate; the client bursts it at the crack); two mote
	-- emitters in the upper pads
	local low = pads[1]
	for _, pd in pads do
		if pd.at.Y < low.at.Y and pd.size >= 26 then
			low = pd
		end
	end
	local lowPlate = low.base[1]
	tag(lowPlate, 3)
	petals(lowPlate)
	-- the pad that hangs nearest over the court (the court's view of the crown), for the first shaft
	-- (the farthest out along the court's bearing, less how far it lies off that line)
	local courtDir = flat(HL.COURT.centre - root).Unit
	local function overScore(at: Vector3): number
		local o = flat(at - root)
		return o:Dot(courtDir) - math.abs(o:Cross(courtDir).Y)
	end
	local overCourt = low
	for _, pd in pads do
		if pd ~= low and pd.size >= 26 and (overCourt == low or overScore(pd.at) > overScore(overCourt.at)) then
			overCourt = pd
		end
	end
	local motes = 0
	for k = #pads, 1, -1 do
		if motes < 2 and pads[k].size >= 20 then
			motes += 1
			Hallow.motes(pads[k].tops[1], 2, 0.5)
		end
	end
	-- TREE_SCALE (owner 2026-12-09): every part's place and size about the foot
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local cf = d.CFrame
			d.Size = d.Size * S
			d.CFrame = (cf - cf.Position) + (root + (cf.Position - root) * S)
		end
	end
	-- Continue the limb's line under the amber leaves, then fold it up the
	-- drooping lip. Offsets are local to each scaled leaf. The visible turns
	-- share an attachment, so a ribbon never cuts diagonally through a corner.
	local function leafLine(blade: Part, points: { Vector3 }, widths: { number })
		local previous: Attachment? = nil
		for i, point in points do
			local a = Instance.new("Attachment")
			a.Name = "VeinPoint"
			a.Position = point
			a.Parent = blade
			if previous then
				local line = Instance.new("Beam")
				line.Name = "LeafVein"
				line.Attachment0, line.Attachment1 = previous, a
				line.Color = ColorSequence.new(SEAM)
				line.Transparency = NumberSequence.new(0)
				line.Width0, line.Width1 = widths[i - 1], widths[i]
				line.LightInfluence = 0
				line.Brightness = 1.65
				line.FaceCamera = true
				line.Segments = 1
				line.Parent = blade
			end
			previous = a
		end
	end
	local function leafRun(blade: Part, out: Vector3): (Vector3, Vector3)
		local d = blade.CFrame:VectorToObjectSpace(out)
		local h = blade.Size / 2
		local v = d * math.min(h.X / math.max(math.abs(d.X), 0.001), h.Z / math.max(math.abs(d.Z), 0.001))
		-- Leave room at corners for the width of the taper.
		if math.abs(v.X) / h.X > math.abs(v.Z) / h.Z then
			return Vector3.new(v.X, 0, math.clamp(v.Z, -h.Z * 0.84, h.Z * 0.84)), Vector3.zAxis * h.Z
		end
		return Vector3.new(math.clamp(v.X, -h.X * 0.84, h.X * 0.84), 0, v.Z), Vector3.xAxis * h.X
	end
	for k, pd in pads do
		local width = pd.size * 0.065
		local inner = pd.base[6]
		if inner then
			local run = leafRun(inner, pd.out)
			local floor = -Vector3.yAxis * (inner.Size.Y / 2 + 0.045)
			leafLine(inner, { floor - run, floor + run }, { width, width * 0.9 })
		end
		-- The central underside is buried inside the limb and lantern leaf.
		-- Take a thinner offshoot across the exposed flank towards its tip.
		local flank = pd.base[4]
		local run = leafRun(flank, flat(flank.Position - pd.base[1].Position).Unit)
		local floor = -Vector3.yAxis * (flank.Size.Y / 2 + 0.045)
		leafLine(flank, { floor - run, floor + run * 0.8 }, { width * 0.68, width * 0.2 })
		local rim = pd.base[3]
		local edge, side = leafRun(rim, pd.out)
		local bottom = -Vector3.yAxis * (rim.Size.Y / 2 + 0.045)
		local bend = side * (if k % 3 == 1 then 0.29 else -0.19)
		local corner = edge + edge.Unit * 0.045
		leafLine(
			rim,
			{ bottom - edge, bottom + bend, bottom + corner, corner - bottom * 0.8 },
			{ width * 0.8, width * 0.68, width * 0.55, width * 0.18 }
		)
	end
	-- Attach lights after scaling, so the offsets are in world studs.
	local function lamp(part: BasePart, name: string, at: Vector3, range: number, brightness: number, color: Color3?)
		local a = Instance.new("Attachment")
		a.Name = `{name}At`
		a.Position = part.CFrame:PointToObjectSpace(at)
		a.Parent = part
		local l = light(part, name, range, brightness)
		l.Enabled = true
		l.Color = color or UNDER_GLOW
		l.Parent = a
	end
	local seg2 = m:FindFirstChild("Trunk2")
	if seg2 and seg2:IsA("BasePart") then
		local d = flat(HL.COURT.centre - root).Unit
		lamp(
			seg2,
			"TrunkLight",
			root + d * Heartwood.TRUNK_LIGHT.out + Vector3.new(0, Heartwood.TRUNK_LIGHT.y, 0),
			60,
			1.8
		)
	end
	-- the golden aura (owner 2026-12-09: "there must be golden effects and a golden aura around the
	-- tree", readable from the Scar's entry): a warm light at the trunk's foot on its far side (the court
	-- side has TrunkLight), golden glints drifting through the crown, motes rising round the trunk's foot,
	-- golden leaves falling from under the crown and four soft shafts of light slanting down from it. Each
	-- emitter fills an invisible box (no round parts); rates are for a phone (about 200 particles at once,
	-- about 50 under Low effects or Reduced Motion: HeartwoodLayout.AURA_TAG, Controllers/TreeAuraController).
	if seg2 and seg2:IsA("BasePart") then
		local d = flat(HL.COURT.centre - root).Unit
		lamp(
			seg2,
			"FootLight",
			root - d * Heartwood.TRUNK_LIGHT.out + Vector3.new(0, 14, 0),
			60,
			Heartwood.FOOT_LIGHT.brightness,
			FOOT_GLOW
		)
	end
	-- the glow pool at the trunk's foot (Studio QA R2 P06: "no obvious foot glow"): a warm light low on the
	-- court's side, just off the bark, over the glowing cells in the snow (buildGlowPool)
	local seg1 = m:FindFirstChild("Trunk1")
	if seg1 and seg1:IsA("BasePart") then
		local d = flat(HL.COURT.centre - root).Unit
		lamp(
			seg1,
			"PoolLight",
			root + d * Heartwood.POOL_LIGHT.out + Vector3.new(0, Heartwood.POOL_LIGHT.y, 0),
			Heartwood.POOL_LIGHT.range,
			Heartwood.POOL_LIGHT.brightness,
			FOOT_GLOW
		)
	end
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, pd in pads do
		for _, part in pd.base do
			lo, hi = lo:Min(part.Position - part.Size / 2), hi:Max(part.Position + part.Size / 2)
		end
	end
	local crownMid = (lo + hi) / 2
	local crownSize = hi - lo
	local function volume(name: string, at: Vector3, size: Vector3): Part
		return Kit.part(m, name, size, CFrame.new(at), GLOW, {
			material = M.SmoothPlastic,
			transparency = 1,
			collide = false,
			query = false,
			castShadow = false,
		})
	end
	local function aura(part: BasePart, name: string, base: number, lowRate: number): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Name = name
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Rate = base
		e:SetAttribute("BaseRate", base)
		e:SetAttribute("LowRate", lowRate)
		CollectionService:AddTag(e, HL.AURA_TAG)
		e.Parent = part
		return e
	end
	-- glints under the crown (Studio QA R2 P06: "sparse specks"): the crown's lower half, where the eye
	-- looks up into it, denser and brighter; large (seen from 700+ studs), slow
	local crownBox = volume(
		"AuraCrown",
		Vector3.new(crownMid.X, lo.Y + crownSize.Y * Heartwood.AURA.glintMid, crownMid.Z),
		Vector3.new(crownSize.X * 0.9, crownSize.Y * Heartwood.AURA.glintSpan, crownSize.Z * 0.9)
	)
	local glints = aura(crownBox, "Glints", Heartwood.AURA.glints[1], Heartwood.AURA.glints[2])
	glints.Color = ColorSequence.new(hex("#FFF1C4"), hex("#FFC63A"))
	glints.Size = NumberSequence.new({ kp(0, 0), kp(0.3, 7), kp(0.7, 5), kp(1, 0) })
	glints.Transparency = NumberSequence.new({ kp(0, 1), kp(0.2, 0), kp(0.8, 0.25), kp(1, 1) })
	glints.Lifetime = NumberRange.new(6, 10)
	glints.Speed = NumberRange.new(0.5, 1.5)
	glints.SpreadAngle = Vector2.new(180, 180)
	glints.Acceleration = Vector3.new(0, 0.3, 0)
	glints.Drag = 0.3
	-- motes rising round the trunk's foot and the roots' first reach: a band round the trunk (the base is
	-- 84 across: a smaller box spends fewer of them inside the bark)
	local footBox = volume("AuraFoot", root + Vector3.new(0, 16, 0), Vector3.new(150, 30, 150))
	local footMotes = aura(footBox, "FootMotes", Heartwood.AURA.motes[1], Heartwood.AURA.motes[2])
	footMotes.Color = ColorSequence.new(hex("#FFF4D2"), hex("#FFD06A"))
	footMotes.Size = NumberSequence.new({ kp(0, 0), kp(0.25, 2.2), kp(1, 0) })
	footMotes.Transparency = NumberSequence.new({ kp(0, 1), kp(0.2, 0), kp(0.8, 0.3), kp(1, 1) })
	footMotes.Lifetime = NumberRange.new(5, 8)
	footMotes.Speed = NumberRange.new(0.3, 0.8)
	footMotes.SpreadAngle = Vector2.new(180, 180)
	footMotes.Acceleration = Vector3.new(0, 0.6, 0)
	footMotes.Drag = 0.4
	-- the glow pool's haze: slow, soft, large warm puffs low on the court's side of the trunk's foot, over
	-- the glowing cells (a flat box just off the bark: none spawn inside it)
	local cd = flat(HL.COURT.centre - root).Unit
	local poolBox = volume("AuraPool", root + cd * 66 + Vector3.new(0, 3, 0), Vector3.new(70, 4, 16))
	poolBox.CFrame = CFrame.lookAt(poolBox.Position, poolBox.Position + cd)
	local pool = aura(poolBox, "FootGlow", Heartwood.AURA.pool[1], Heartwood.AURA.pool[2])
	-- (Studio review of build 54, A8: with the light, the additive puffs blew the trunk's foot out to
	-- near-white: smaller, fainter, a deeper amber)
	pool.Color = ColorSequence.new(hex("#F0A640"), hex("#D9862C"))
	pool.Size = NumberSequence.new({ kp(0, 4), kp(0.5, 8), kp(1, 10) })
	pool.Transparency = NumberSequence.new({ kp(0, 1), kp(0.3, 0.84), kp(0.7, 0.88), kp(1, 1) })
	pool.Lifetime = NumberRange.new(5, 7)
	pool.Speed = NumberRange.new(0.2, 0.6)
	pool.SpreadAngle = Vector2.new(60, 60)
	pool.EmissionDirection = Enum.NormalId.Top
	pool.Acceleration = Vector3.new(0, 0.4, 0)
	pool.Rotation = NumberRange.new(0, 360)
	pool.RotSpeed = NumberRange.new(-10, 10)
	-- golden leaves falling from under the crown, turning as they drift down
	local fallBox = volume(
		"AuraFall",
		Vector3.new(crownMid.X, lo.Y - 12, crownMid.Z),
		Vector3.new(crownSize.X * 0.6, 4, crownSize.Z * 0.6)
	)
	local leaves = aura(fallBox, "GoldLeaves", Heartwood.AURA.leaves[1], Heartwood.AURA.leaves[2])
	leaves.Color = ColorSequence.new(hex("#FFD65A"), hex("#F0A22A"))
	leaves.Size = NumberSequence.new({ kp(0, 2.6), kp(0.9, 2.2), kp(1, 0) })
	leaves.Squash = NumberSequence.new(0.6)
	leaves.Transparency = NumberSequence.new({ kp(0, 1), kp(0.06, 0.1), kp(0.9, 0.25), kp(1, 1) })
	leaves.Lifetime = NumberRange.new(14, 17)
	leaves.Speed = NumberRange.new(9, 12)
	leaves.EmissionDirection = Enum.NormalId.Bottom
	leaves.SpreadAngle = Vector2.new(25, 25)
	leaves.Acceleration = Vector3.new(0.6, -1, 0.3)
	leaves.Drag = 0.05
	leaves.Rotation = NumberRange.new(0, 360)
	leaves.RotSpeed = NumberRange.new(-50, 50)
	leaves.LightEmission = 0.6
	-- shafts of light slanting down from under the crown (camera-facing Beams, see-through, no texture).
	-- Keep the low openings distributed around the tree. One beam falls
	-- towards the warm pool, the rest fan away at unequal slopes and bearings.
	local shaftPads = { overCourt }
	local function sixth(pd: { at: Vector3 }): number
		local d = pd.at - root
		return math.floor(((math.atan2(d.Z, d.X) + math.pi) / (math.pi * 2)) * 6) % 6
	end
	local taken = { [sixth(overCourt)] = true }
	local lowest: { [number]: any } = {}
	for _, pd in pads do
		local p = pd.base[1]
		if pd ~= overCourt and p.Position.Y < lo.Y + crownSize.Y * 0.5 then
			local q = sixth(pd)
			if not taken[q] and (not lowest[q] or p.Position.Y < lowest[q].base[1].Position.Y) then
				lowest[q] = pd
			end
		end
	end
	-- Bound the light count even when the generator occupies more low sectors.
	-- A sparse lower tier can leave a sector empty. Fill from the next lowest limb.
	for q = 0, 5 do
		if lowest[q] and #shaftPads < 4 then
			table.insert(shaftPads, lowest[q])
			taken[q] = true
		end
	end
	while #shaftPads < 4 do
		local nextPad = nil
		for _, pd in pads do
			if not taken[sixth(pd)] and (not nextPad or pd.at.Y < nextPad.at.Y) then
				nextPad = pd
			end
		end
		if not nextPad then
			break
		end
		table.insert(shaftPads, nextPad)
		taken[sixth(nextPad)] = true
	end
	local drifts = { 0, 122, 78, -122 }
	local reaches = { 0, 86, 166, 134 }
	for k, pd in shaftPads do
		local p = pd.base[1]
		local out = flat(p.Position - root).Unit
		local side = Vector3.new(-out.Z, 0, out.X)
		local top = p.Position
			+ side * (p.Size.Z * (if k % 2 == 0 then 0.31 else -0.26))
			- Vector3.new(0, p.Size.Y / 2 + 6, 0)
		local target = if k == 1
			then root + courtDir * Heartwood.POOL_LIGHT.out
			else top + side * drifts[k] + out * reaches[k]
		local fall = flat(target - top) - Vector3.yAxis * (top.Y - 2)
		local width = 26 + (k % 2) * 8 + rng:NextNumber() * 6
		top = shaftOpening(m, top, fall.Unit, width / 2)
		-- Keep the court shaft aimed at the pool and the others at their original slopes.
		local down = if k == 1 then (Vector3.new(target.X, 2, target.Z) - top).Unit else fall.Unit
		local bottom = top + down * math.min((top.Y - 2) / -down.Y, 420)
		lamp(crownBox, `CrownLight{k}`, top + down * Heartwood.UNDER_LIGHT_DROP, 42, 2.4)
		local a0 = Instance.new("Attachment")
		a0.Name = `Shaft{k}Top`
		a0.Position = crownBox.CFrame:PointToObjectSpace(top)
		a0.Parent = crownBox
		local a1 = Instance.new("Attachment")
		a1.Name = `Shaft{k}Foot`
		a1.Position = crownBox.CFrame:PointToObjectSpace(bottom)
		a1.Parent = crownBox
		local shaft = Instance.new("Beam")
		shaft.Name = `Shaft{k}`
		shaft.Attachment0 = a0
		shaft.Attachment1 = a1
		-- (Studio QA R2 P06: brighter: 0.62 at the crown, was 0.8, and fully additive)
		shaft.Color = ColorSequence.new(hex("#FFE7A8"), hex("#FFD27A"))
		shaft.Transparency = NumberSequence.new({ kp(0, 0.62), kp(0.6, 0.8), kp(1, 1) })
		shaft.LightEmission = 1
		shaft.LightInfluence = 0
		shaft.Width0 = width
		shaft.Width1 = 48 + (k % 3) * 7 + rng:NextNumber() * 8
		shaft.FaceCamera = true
		shaft.Segments = 1
		shaft.Parent = crownBox
	end
	-- the trunk's glowing seams and the crown's lantern leaves are sized to a 640-stud tree
	m:SetAttribute(
		"LogicOk",
		"material: the giant tree's seams and lantern leaves are sized to its 640 studs (owner 2026-12-09: it must read gold through the haze)"
	)
	m.WorldPivot = CFrame.new(root)
	return m
end

-- The direction towards the sun at the zone's lighting (LightingData: ClockTime, GeographicLatitude), for
-- the moss on the roots' shaded sides. Lighting:GetSunDirection where the engine
-- has it (the lighting set to the zone's for the call, then put back); elsewhere (the offline build) the
-- sun of a day at the equinox, east +X and south -Z.
function Heartwood.sunDirection(): Vector3
	local L = LightingData.LIGHTING
	local okL, lighting = pcall(function(): Instance
		return game:GetService("Lighting")
	end)
	if okL and lighting then
		local clock, lat = (lighting :: any).ClockTime, (lighting :: any).GeographicLatitude
		local ok, dir = pcall(function(): Vector3
			(lighting :: any).ClockTime = L.ClockTime;
			(lighting :: any).GeographicLatitude = L.GeographicLatitude
			return (lighting :: any):GetSunDirection()
		end)
		pcall(function()
			(lighting :: any).ClockTime = clock;
			(lighting :: any).GeographicLatitude = lat
		end)
		if ok and typeof(dir) == "Vector3" and dir.Magnitude > 0.5 then
			return dir.Unit
		end
	end
	local h = math.rad((L.ClockTime - 12) * 15)
	local phi = math.rad(L.GeographicLatitude)
	return Vector3.new(-math.sin(h), math.cos(phi) * math.cos(h), -math.sin(phi) * math.cos(h)).Unit
end

-- ---------------------------------------------------------------------------------------------------
-- Roots

-- A WedgePart with a root's props (Kit.wedge is SmoothPlastic and collides).
local function wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	props: Kit.Props
): WedgePart
	local w = Kit.wedge(parent, name, size, cf, color)
	if props.material then
		w.Material = props.material
	end
	if props.collide ~= nil then
		w.CanCollide = props.collide
	end
	if props.query ~= nil then
		w.CanQuery = props.query
	end
	if props.castShadow ~= nil then
		w.CastShadow = props.castShadow
	end
	return w
end

-- One log of a root (owner 2026-12-09: "a core block with bevel wedges on the top edges so the profile is a
-- low ridge, not a plank"). Its top centre line runs from `a` to `b`; `upHint` points out of what it lies
-- half sunk in (the snow, a wall's face); `h`: studs from its top line down to its sunk underside; `w`
-- across. `rise` > 0, a full log: a bevel wedge `rise` deep on either top edge of the core (LOG_CORE of the
-- width) over a shoulder of the whole width in `dark` (short upright sides, then the bevels to the core's
-- narrow flat top: a half-buried log). `rise` 0, a light log: half the width in the core and the bevels the
-- whole depth (a low ridge: thin roots, the roots on the walls). The core keeps `name`. Returns it and the
-- log's frame (its origin on the top line's middle, looking from a to b, Y out of the ground).
local LOG_CORE = 0.44
local function rootLog(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	w: number,
	h: number,
	rise: number,
	upHint: Vector3,
	props: Kit.Props,
	color: Color3,
	dark: Color3
): (Part, CFrame)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local frame = CFrame.lookAt(mid, b, upHint)
	local full = rise > 0 and rise < h
	local cw = if full then w * LOG_CORE else w * 0.5
	-- (the core reaches 0.3 deeper than the shoulder: their undersides never share a plane)
	local core =
		Kit.part(parent, name, Vector3.new(cw, h + 0.3, len), frame * CFrame.new(0, -(h + 0.3) / 2, 0), color, props)
	local depth = if full then rise else h
	local bw = (w - cw) / 2 + 0.15 -- each bevel's width (0.15 of it inside the core)
	local R, U, Lk = frame.RightVector, frame.UpVector, frame.LookVector
	for _, s in { 1, -1 } do
		local at = frame * Vector3.new(s * (cw / 2 - 0.15 + bw / 2), -depth / 2, 0)
		-- (a wedge is full height at its back, +Z: the back against the core, its X along the log)
		wedge(
			parent,
			`{name}Bevel{if s > 0 then "R" else "L"}`,
			Vector3.new(len - 0.2, depth, bw),
			CFrame.fromMatrix(at, -Lk * s, U, -R * s),
			color,
			props
		)
	end
	if full then
		Kit.part(
			parent,
			`{name}Base`,
			Vector3.new(w, h - rise, len - 0.3),
			frame * CFrame.new(0, -rise - (h - rise) / 2, 0),
			dark,
			props
		)
	end
	return core, frame
end

-- One buttress as its builder and the grove see it: its centre line's points on the ground (the first
-- inside the trunk, the second at the trunk's face, the last its foot), the top edge's height over each
-- point, each point's share of the run from the face (`us`, < 0 inside), the fin's whole width at each
-- point (`widths`) and the bevel on its top edges there (`bevels`, studs across, the mean of the two
-- sides; 0 where the fin is a plain blade), each segment's widest (`thick`, what the grove and the roots
-- keep clear of), and `skew`: the right bevel is (1 + skew) of `bevels`, the left (1 - skew).
export type ButtressProfile = {
	points: { Vector3 },
	heights: { number },
	thick: { number },
	us: { number },
	widths: { number },
	bevels: { number },
	skew: number,
}

-- A fin's whole width where it leaves the trunk (FLARE: by its height there).
function Heartwood.flareWidth(spec: ButtressSpec): number
	local F = Heartwood.FLARE
	return lerp(F.w0, F.w1, math.clamp((spec.top - F.top0) / (F.top1 - F.top0), 0, 1))
end

-- The left crest's drop under the right one where the fin's top is `h` (FLARE.drop, more where it is tall).
function Heartwood.crestDrop(h: number): number
	local d = Heartwood.FLARE.drop
	return lerp(d[1], d[2], math.clamp((h - Heartwood.BUTTRESS_END) / 40, 0, 1))
end

-- Buttress `spec` along `out` (flat, unit) from the trunk's face `face` (studs from its centre; default
-- BUTTRESS_FACE). Its top edge falls from `top` at the face to BUTTRESS_END at its foot (concave, power
-- BUTTRESS_POW); inside the trunk it rises on at its slope at the face (at most 2.2). Its width (FLARE)
-- tapers the whole way from flareWidth at the face to the width of the outgoing field root at its foot. Its bevels: FLARE.bevel
-- of the width (bevelMin-bevelMax), never so deep that a shoulder under them stands lower than FLARE.sheer
-- (nor more than 0.3 of the width). The joints: about BUTTRESS_SEG apart, closer near the trunk (where the
-- top edge bends most), each joint turning and pitching a few degrees.
function Heartwood.buttressProfile(spec: ButtressSpec, out: Vector3, face: number?): ButtressProfile
	local f = face or Heartwood.BUTTRESS_FACE
	local run = spec.reach - f
	local side = Vector3.new(-out.Z, 0, out.X)
	local P = Heartwood.BUTTRESS_POW
	local E = Heartwood.BUTTRESS_END
	local F = Heartwood.FLARE
	local slope0 = math.min((spec.top - E) * P / run, 2.2)
	local W0 = Heartwood.flareWidth(spec)
	-- Keep the last solid shoulder at least as wide as the first resurfacing log.
	local tip = spec.thick
	for _, field in Heartwood.SURFACE_ROOTS do
		if Heartwood.BUTTRESSES[field.root] == spec then
			tip = field.w * F.tip
			break
		end
	end
	local function width(u: number): number
		local v = 1 - math.clamp(u, 0, 1)
		return tip + (W0 - tip) * (F.lin * v + (1 - F.lin) * v ^ F.pow)
	end
	local function height(u: number): number
		return if u >= 0 then E + (spec.top - E) * (1 - u) ^ P else spec.top - u * run * slope0
	end
	-- each fin its own lean of the section: the right bevel wider on some, the left on others
	local skew = F.skew * math.sin(spec.az * 0.137 + spec.top * 0.71)
	local function bevel(u: number): number
		local w = width(u)
		local c = math.clamp(w * F.bevel, F.bevelMin, F.bevelMax)
		-- (the deeper side's shoulder keeps FLARE.sheer under the lower crest)
		local room = (height(u) - Heartwood.crestDrop(height(u)) - F.sheer) / (F.rise * (1 + math.abs(skew)))
		c = math.min(c, room, w * 0.3)
		return if c >= 0.3 then c else 0
	end
	local us: { number } = { (Heartwood.BUTTRESS_IN - f) / run, 0 }
	local nb = math.max(3, math.round(run / Heartwood.BUTTRESS_SEG))
	for k = 1, nb do
		table.insert(us, (k / nb) ^ 1.12)
	end
	local pts: { Vector3 } = {}
	local hs: { number } = {}
	local ws: { number } = {}
	local cs: { number } = {}
	for _, u in us do
		local uu = math.max(u, 0)
		local lat = spec.bend * run * uu ^ 1.6 + spec.wave * math.sin(1.6 * math.pi * uu)
		table.insert(pts, HL.TREE + out * (f + run * u) + side * lat)
		table.insert(hs, height(u))
		table.insert(ws, width(u))
		table.insert(cs, bevel(u))
	end
	-- The dive takes its width from the last crest. Its bevels must not
	-- consume the wood that carries the field root under the snow.
	local last = #ws - 1
	cs[last] = math.min(cs[last], (ws[last] - tip) * 0.5)
	local ts: { number } = {}
	for j = 1, #us - 1 do
		table.insert(ts, math.max(ws[j], ws[j + 1]))
	end
	return { points = pts, heights = hs, thick = ts, us = us, widths = ws, bevels = cs, skew = skew }
end

-- A buttress's fork (spec.fork): it leaves the fin's centre line at `at` of its run (its first point inside
-- the fin, at 0.85 of the fin's height there), turns `turn` degrees to `side` and runs `len` studs in three
-- segments with a slight curl, its top falling to BUTTRESS_END (its foot sheer, as the fin's), 0.62 of the
-- fin's thickness there thinning to half of that.
function Heartwood.forkProfile(spec: ButtressSpec, prof: ButtressProfile): ButtressProfile?
	local fk = spec.fork
	if not fk then
		return nil
	end
	local us = prof.us
	local j = 2
	while j < #us - 1 and us[j + 1] < fk.at do
		j += 1
	end
	local t = math.clamp((fk.at - us[j]) / (us[j + 1] - us[j]), 0, 1)
	local p0 = prof.points[j]:Lerp(prof.points[j + 1], t)
	local E = Heartwood.BUTTRESS_END
	local h0 = math.max(lerp(prof.heights[j], prof.heights[j + 1], t) * 0.85, E + 2)
	local t0 = prof.thick[j] * 0.62
	local d = flat(prof.points[j + 1] - prof.points[j]).Unit
	local a = math.rad(fk.turn) * fk.side
	local dir = Vector3.new(d.X * math.cos(a) - d.Z * math.sin(a), 0, d.Z * math.cos(a) + d.X * math.sin(a))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local pts: { Vector3 } = { p0 }
	local hs: { number } = { h0 }
	local ts: { number } = {}
	local uu: { number } = { 0 }
	local ws: { number } = {}
	local cs: { number } = { 0 }
	for k = 1, 3 do
		local v = k / 3
		table.insert(pts, p0 + dir * fk.len * v + side * fk.side * fk.len * 0.08 * math.sin(math.pi * v))
		table.insert(hs, E + (h0 - E) * (1 - v) ^ 1.3)
		table.insert(ts, t0 * lerp(1, 0.5, (k - 0.5) / 3))
		table.insert(uu, v)
		table.insert(cs, 0)
	end
	for k = 1, 3 do
		table.insert(ws, ts[k])
	end
	table.insert(ws, ts[3])
	return { points = pts, heights = hs, thick = ts, us = uu, widths = ws, bevels = cs, skew = 0 }
end

-- A fin's (or fork's) profile `prof` with its dive (FOOT_DIVE) on: no bevel at its foot (its last segment
-- tapers them out), then the dive's points straight on along its last segment, each piece of the blade's
-- width at the foot (its last segment's crest between the bevels), pitched from FOOT_DIVE.first down,
-- steeper piece by piece by the step that brings it to FOOT_DIVE.bury over its run. Returns the profile and
-- the index of the foot's point (the dive's segments come after it).
function Heartwood.footDive(prof: ButtressProfile): (ButtressProfile, number)
	local D = Heartwood.FOOT_DIVE
	local pts, hs = table.clone(prof.points), table.clone(prof.heights)
	local ws, cs = table.clone(prof.widths), table.clone(prof.bevels)
	local np = #pts
	local w = ws[np - 1] - 2 * cs[np - 1]
	cs[np] = 0
	ws[np] = w
	local foot = flat(pts[np])
	local dir = flat(pts[np] - pts[np - 1]).Unit
	-- the run: to `wall` off the nearest wall face ahead
	local f = HL.FACES
	local ahead = math.huge
	if dir.X > 1e-6 then
		ahead = math.min(ahead, (f.maxX - foot.X) / dir.X)
	elseif dir.X < -1e-6 then
		ahead = math.min(ahead, (f.minX - foot.X) / dir.X)
	end
	if dir.Z > 1e-6 then
		ahead = math.min(ahead, (f.maxZ - foot.Z) / dir.Z)
	elseif dir.Z < -1e-6 then
		ahead = math.min(ahead, (f.minZ - foot.Z) / dir.Z)
	end
	local run = math.clamp(ahead - D.wall, D.minRun, D.run)
	local step = run / D.pieces
	local drop = hs[np] - D.bury
	-- the pitch step (degrees) that brings the dive down `drop` over its run
	local function fall(inc: number): number
		local t = 0
		for k = 1, D.pieces do
			t += step * math.tan(math.rad(math.min(D.first + (k - 1) * inc, 85)))
		end
		return t
	end
	local lo, hi = 0, (85 - D.first) / math.max(D.pieces - 1, 1)
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if fall(mid) < drop then
			lo = mid
		else
			hi = mid
		end
	end
	local inc = (lo + hi) / 2
	local h = hs[np]
	for k = 1, D.pieces do
		h -= step * math.tan(math.rad(math.min(D.first + (k - 1) * inc, 85)))
		table.insert(pts, pts[np] + dir * (step * k))
		table.insert(hs, if k == D.pieces then D.bury else h)
		table.insert(ws, w)
		table.insert(cs, 0)
	end
	local ts = table.clone(prof.thick)
	for _ = 1, D.pieces do
		table.insert(ts, w)
	end
	local us = table.clone(prof.us)
	for k = 1, D.pieces do
		table.insert(us, 1 + k / D.pieces * 0.01)
	end
	return {
		points = pts,
		heights = hs,
		thick = ts,
		us = us,
		widths = ws,
		bevels = cs,
		skew = prof.skew,
	},
		np
end

-- The bearing of each buttress (radians, from +X towards +Z), measured from the direction of the court.
function Heartwood.buttressBearings(): { number }
	local d = flat(HL.COURT.centre - HL.TREE).Unit
	local base = math.atan2(d.Z, d.X)
	local out: { number } = {}
	for _, spec in Heartwood.BUTTRESSES do
		table.insert(out, base + math.rad(spec.az))
	end
	return out
end

-- The buttresses as the grove, the ground and the field roots keep clear of them: each segment of their
-- centre lines on the ground from the trunk's face out (and their forks'), its half width (its widest, the
-- flare near the trunk) with two studs to spare, and the lowest a player could stand on the fin over a and b
-- (its shoulders under the bevels: the top less the left crest's drop and the deeper bevel's fall); last,
-- each one's dive from its foot into the snow (FOOT_DIVE; not solid: ha and hb out of reach). `fork`: a
-- fork's line (or its dive's).
export type RootLine = { a: Vector3, b: Vector3, half: number, root: number, ha: number, hb: number, fork: boolean }
function Heartwood.rootLines(): { RootLine }
	local out: { RootLine } = {}
	for i, az in Heartwood.buttressBearings() do
		local spec = Heartwood.BUTTRESSES[i]
		local prof = Heartwood.buttressProfile(spec, Vector3.new(math.cos(az), 0, math.sin(az)))
		local function add(p: ButtressProfile, from: number, fork: boolean)
			local function low(k: number): number
				local h = p.heights[k]
				return h - Heartwood.crestDrop(h) - Heartwood.FLARE.rise * p.bevels[k] * (1 + math.abs(p.skew))
			end
			for j = from, #p.points - 1 do
				table.insert(out, {
					a = flat(p.points[j]),
					b = flat(p.points[j + 1]),
					half = p.thick[j] / 2 + 2,
					root = i,
					ha = low(j),
					hb = low(j + 1),
					fork = fork,
				})
			end
			-- its dive (FOOT_DIVE) from the foot into the snow: kept clear as the fin is, nothing on it to
			-- stand on (not solid)
			local dive, foot = Heartwood.footDive(p)
			table.insert(out, {
				a = flat(dive.points[foot]),
				b = flat(dive.points[#dive.points]),
				half = dive.widths[foot] / 2 + 2,
				root = i,
				ha = 1e6,
				hb = 1e6,
				fork = fork,
			})
		end
		add(prof, 2, false)
		local fp = Heartwood.forkProfile(spec, prof)
		if fp then
			add(fp, 1, true)
		end
	end
	return out
end

-- The clearest point `r` studs from the trunk's centre in the bay after buttress i (between it and the next
-- round the tree): of the bearings between the two, the one farthest from every root line; and that
-- clearance (studs past the lines' half widths).
function Heartwood.bayPoint(i: number, r: number): (Vector3, number)
	local bearings = Heartwood.buttressBearings()
	local j = i % #bearings + 1
	local a0, a1 = bearings[i], bearings[j]
	if a1 < a0 then
		a1 += math.pi * 2
	end
	local lines = Heartwood.rootLines()
	local best, room = HL.TREE, -math.huge
	for k = 1, 59 do
		local a = a0 + (a1 - a0) * k / 60
		local p = HL.TREE + Vector3.new(math.cos(a), 0, math.sin(a)) * r
		local m = math.huge
		for _, l in lines do
			m = math.min(m, segDist(p, l.a, l.b) - l.half)
		end
		if m > room then
			best, room = p, m
		end
	end
	return best, room
end

-- The bay that holds the keeper's shrine (after buttress `i`), or nil.
function Heartwood.shrineBay(): number?
	local bearings = Heartwood.buttressBearings()
	local d = flat(Heartwood.shrineSpot() - HL.TREE).Unit
	local a = math.atan2(d.Z, d.X)
	for i = 1, #bearings do
		local j = i % #bearings + 1
		local a0, a1 = bearings[i], bearings[j]
		if a1 < a0 then
			a1 += math.pi * 2
		end
		local x = a
		while x < a0 do
			x += math.pi * 2
		end
		if x <= a1 then
			return i
		end
	end
	return nil
end

-- The buttresses (GreatRoots/Buttress<i>): each fin a chain of segments along its centre line from the
-- trunk's real face at its bearing out to its foot, the first reaching back into the trunk (owner
-- 2026-12-10 on build 60: "where is the thickening of the roots near the trunk?"; build 69, image 43: "it
-- should be wide at the trunk"). The fin tapers all the way from its FLARE at the trunk to its foot
-- (buttressProfile). Each segment is two halves, one each side of its centre line, each turned to follow
-- its tapering flank: a sheer shoulder (body + slope wedge) under a bevel (a wedge pitched along the top)
-- climbing to a crest (a block turned so its top lies level across the fin and falls along it); the halves
-- differ by the fin's skew (bevel widths) and the left crest sits lower (crestDrop), so the section is
-- irregular and no two faces lie in one plane. The foot is sheer, BUTTRESS_END high, and plunges into the
-- snow (Studio QA A5: no top is a ramp from the snow). Each segment's pitched pieces run on past its end
-- (but at the foot) and its upright ones reach back past its start, under the next's and inside the
-- last's. Tones in layers: the flanks BARK, the bevels BARK_LIGHT, the crest BARK_CREST. Gold veins run
-- down both shoulders, with the dive lit on each side. Great Ice stage 1 lights the rest.
-- Other details include moss low on the shaded flank, a rootlet off the foot, now and
-- then a bracket fungus on a flank over open ground.
-- Attributes per fin: Top (its height at the trunk's face), Out (studs from the face to its foot), Thick
-- (its blade at the trunk), Flare (its whole width at the trunk).
type FinSide = {
	p0: Vector3, -- the flank's foot at the segment's start (on the ground)
	p1: Vector3, -- and at its end
	e0: number, -- the flank's top over p0 (a shoulder under its bevel, or the blade's top edge)
	e1: number,
	n: Vector3, -- out of the flank (flat)
	-- The bevel's crest ends, horizontal width and actual slope vector (crest to shoulder).
	c0: Vector3?,
	c1: Vector3?,
	c: number?,
	cross: Vector3?,
}
type FinSeg = {
	kind: string, -- "even" (the flare), "taper" (its bevel narrowing), "blade"
	a: Vector3,
	b: Vector3,
	dir: Vector3,
	length: number,
	ha: number,
	hb: number,
	R: FinSide,
	L: FinSide,
	back: number, -- studs it reaches back past `a` (the first: into the trunk or its fin)
}
local function finSide(sg: FinSeg, s: number): FinSide
	return if s > 0 then sg.R else sg.L
end

-- A WedgePart whose slope face lies on `n`'s side of the plane through the right triangle corner-a-b (the
-- right angle at `corner`), `th` thick under it.
local function triWedge(
	parent: Instance,
	name: string,
	corner: Vector3,
	a: Vector3,
	b: Vector3,
	n: Vector3,
	th: number,
	color: Color3,
	props: Kit.Props
)
	local ya, zb = a - corner, b - corner
	if ya.Magnitude < 0.1 or zb.Magnitude < 0.1 then
		return
	end
	local Y = ya.Unit
	local Z = -zb.Unit
	local X = Y:Cross(Z)
	wedge(
		parent,
		name,
		Vector3.new(th, ya.Magnitude, zb.Magnitude),
		CFrame.fromMatrix((a + b) / 2 - n * (th / 2), X, Y, Z),
		color,
		props
	)
end

-- A rootlet (owner 2026-12-10, "moss and rootlets"): a thin root leaving a big one's flank at `from` along
-- `dir` (flat, unit), running down to the snow and on under it: two narrowing blocks half sunk in the snow,
-- the second turned a little, each running on past the bend into the other (not solid: no step up)
local function rootlet(
	parent: Instance,
	name: string,
	from: Vector3,
	dir: Vector3,
	w: number,
	len: number,
	rng: Rng,
	color: Color3
)
	local turn = math.rad((rng:NextNumber() - 0.5) * 50)
	local d2 =
		Vector3.new(dir.X * math.cos(turn) - dir.Z * math.sin(turn), 0, dir.X * math.sin(turn) + dir.Z * math.cos(turn))
	-- (Studio B69, A4.4: "one straight wedge like a plank leaning on the foot", its second leg under the
	-- snow) a knuckle standing over the snow, then the second leg arching down into it, both legs nearly
	-- square and rolled a little apart (bark, not a board)
	local a = from - dir * 0.6
	local b = Vector3.new(from.X, 0, from.Z) + dir * (len * 0.6) + Vector3.new(0, w * 0.75, 0)
	local c = b + d2 * (len * 0.4) + Vector3.new(0, -w * 1.4 - 0.4, 0)
	local props: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }
	local legs: { { p: Vector3, q: Vector3, w: number } } = { { p = a, q = b, w = w }, { p = b, q = c, w = w * 0.72 } }
	for k, sg in legs do
		local p, q, ww = sg.p, sg.q, sg.w
		local along = (q - p).Unit
		local p2 = if k == 2 then p - along * (w * 0.3) else p
		local q2 = if k == 1 then q + along * (ww * 0.3) else q
		local frame = CFrame.lookAt((p2 + q2) / 2, q2) * CFrame.Angles(0, 0, if k == 1 then 0.22 else -0.18)
		Kit.part(
			parent,
			`{name}{if k == 1 then "A" else "B"}`,
			Vector3.new(ww, ww * 0.85, (q2 - p2).Magnitude),
			frame * CFrame.new(0, -ww * 0.3, 0),
			if k == 1 then color else shade(color, 0.94),
			props
		)
	end
end

local function buildRoots(parent: Instance, rng: Rng): Model
	local m = Kit.model(parent, Heartwood.ROOTS_NAME)
	m:SetAttribute("PropKind", Heartwood.ROOTS_NAME)
	local solid: Kit.Props = { material = M.SmoothPlastic }
	local fleshy: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }
	local F = Heartwood.FLARE
	-- the trunk's foot (its lowest segments, scaled): the fins join its real face; a shelf keeps 2 studs off it
	local base: { BasePart } = {}
	local foot: { BasePart } = {}
	local tree = parent:FindFirstChild(Heartwood.TREE_NAME)
	for k, name in { "Trunk1", "Trunk1Facet", "Trunk2", "Trunk2Facet" } do
		local p = if tree then tree:FindFirstChild(name) else nil
		if p and p:IsA("BasePart") then
			table.insert(foot, p)
			if k <= 2 then
				table.insert(base, p)
			end
		end
	end
	-- studs from the tree's point along `dir` to where it leaves the trunk's foot
	local function faceAt(dir: Vector3): number
		local best = 0
		for _, p in base do
			local l = p.CFrame:VectorToObjectSpace(dir)
			local o = p.CFrame:PointToObjectSpace(Vector3.new(HL.TREE.X, p.Position.Y, HL.TREE.Z))
			local hx, hz = p.Size.X / 2, p.Size.Z / 2
			local rx = if math.abs(l.X) > 1e-4 then ((if l.X > 0 then hx else -hx) - o.X) / l.X else math.huge
			local rz = if math.abs(l.Z) > 1e-4 then ((if l.Z > 0 then hz else -hz) - o.Z) / l.Z else math.huge
			best = math.max(best, math.min(rx, rz))
		end
		return if best > 0 then best else Heartwood.BUTTRESS_FACE
	end
	-- the trunk's foot face along `dir` (flat, unit): the point there on the snow, the face's outward
	-- normal (flat) and the room along the face from the point to its nearer edge
	local function trunkFace(dir: Vector3): (Vector3, Vector3, number)
		local best, bestN, bestRoom = 0, dir, 0
		for _, p in base do
			local l = p.CFrame:VectorToObjectSpace(dir)
			local o = p.CFrame:PointToObjectSpace(Vector3.new(HL.TREE.X, p.Position.Y, HL.TREE.Z))
			local hx, hz = p.Size.X / 2, p.Size.Z / 2
			local rx = if math.abs(l.X) > 1e-4 then ((if l.X > 0 then hx else -hx) - o.X) / l.X else math.huge
			local rz = if math.abs(l.Z) > 1e-4 then ((if l.Z > 0 then hz else -hz) - o.Z) / l.Z else math.huge
			local r = math.min(rx, rz)
			if r > best then
				best = r
				local hit = o + l * r
				if rx < rz then
					bestN = p.CFrame:VectorToWorldSpace(Vector3.new(if l.X > 0 then 1 else -1, 0, 0))
					bestRoom = hz - math.abs(hit.Z)
				else
					bestN = p.CFrame:VectorToWorldSpace(Vector3.new(0, 0, if l.Z > 0 then 1 else -1))
					bestRoom = hx - math.abs(hit.X)
				end
			end
		end
		return flat(HL.TREE) + dir * best, flat(bestN).Unit, bestRoom
	end
	-- a moss patch on an upright face (owner 2026-12-10, "moss and rootlets"): a mat `len` across, from 0.5
	-- under the snow to `h` over it, at `at` (flat) on a face out along `n` (flat), 0.25 proud of it, with
	-- two smaller steps over it towards either end (an uneven top edge, no plank)
	-- (Studio B69, A4.4: "0.3-thick sheets ... three flat olive blocks stuck on the wall") a clump: a deep
	-- cushion on the snow line and two smaller ones stepped up and back on it, each sunk 0.2 in the bark
	local function moss(into: Instance, name: string, at: Vector3, n: Vector3, len: number, h: number)
		local c = MOSS[rng:NextInteger(1, #MOSS)]
		local h0 = h * 0.55
		local deep = math.clamp(len * 0.1, 0.7, 1.1)
		local p0 = at + n * (deep / 2 - 0.2) + Vector3.new(0, (h0 - 0.5) / 2, 0)
		local frame = CFrame.lookAt(p0, p0 + n)
		Kit.part(into, `{name}A`, Vector3.new(len, h0 + 0.5, deep), frame, c, fleshy)
		local side = if rng:NextNumber() < 0.5 then 1 else -1
		for k, step in { { 0.38 + rng:NextNumber() * 0.2, h - h0 }, { 0.2 + rng:NextNumber() * 0.12, (h - h0) * 0.5 } } do
			local l2 = len * step[1]
			local h2 = step[2] + 0.3
			local s2 = side * (if k == 1 then 1 else -1)
			local shift = s2 * ((len - l2) / 2 - rng:NextNumber() * len * 0.12)
			local d2 = deep * (if k == 1 then 0.68 else 0.45)
			-- (each sunk a little deeper than the one under it: no two backs in one plane)
			local p1 = at
				+ n * (d2 / 2 - 0.2 - 0.05 * k)
				+ frame.RightVector * shift
				+ Vector3.new(0, h0 - 0.3 + h2 / 2, 0)
			Kit.part(
				into,
				`{name}{if k == 1 then "B" else "C"}`,
				Vector3.new(l2, h2, d2),
				CFrame.lookAt(p1, p1 + n),
				shade(c, 1 + k * 0.04),
				fleshy
			)
		end
	end
	local sunFlat = flat(Heartwood.sunDirection()).Unit
	local function offTrunk(q: Vector3): boolean
		for _, p in foot do
			local o = p.CFrame:PointToObjectSpace(q)
			if
				math.abs(o.X) < p.Size.X / 2 + 2
				and math.abs(o.Z) < p.Size.Z / 2 + 2
				and math.abs(o.Y) < p.Size.Y / 2 + 2
			then
				return false
			end
		end
		return true
	end

	-- a crest block (the flare's top, one half): its top on the plane through the crest's edge a..b (3D, the
	-- fin's top there) level along `across` (flat, across the fin), `w` studs in from the edge towards
	-- -`out`, `th` deep, reaching `back` studs back past a and `fwd` on past b
	local function crest(
		bm: Model,
		name: string,
		a: Vector3,
		b: Vector3,
		across: Vector3,
		out: Vector3,
		w: number,
		th: number,
		back: number,
		fwd: number,
		color: Color3
	)
		local L = (b - a).Unit
		local N = across:Cross(L).Unit
		if N.Y < 0 then
			N = -N
		end
		local X = L:Cross(N)
		local o = if X:Dot(out) >= 0 then 1 else -1
		local e0, e1 = a - L * back, b + L * fwd
		local mid = (e0 + e1) / 2 - X * (o * w / 2) - N * (th / 2)
		Kit.part(bm, name, Vector3.new(w, th, (e1 - e0).Magnitude), CFrame.fromMatrix(mid, X, N, -L), color, solid)
	end
	-- a bevel (one half): a wedge whose slope runs from the crest's edge a..b (3D) `c` studs out (`out`,
	-- flat) and `c` * FLARE.rise down, pitched along the edge; `back` / `fwd` as crest's
	local function bevel(
		bm: Model,
		name: string,
		a: Vector3,
		b: Vector3,
		out: Vector3,
		c: number,
		back: number,
		fwd: number,
		color: Color3
	): Vector3
		local L = (b - a).Unit
		local Z = -out
		local X = L
		local Y = Z:Cross(X)
		if Y.Y < 0 then
			X = -X
			Y = -Y
		end
		local cosP = flat(L).Magnitude
		local h = F.rise * c * cosP
		local e0, e1 = a - L * back, b + L * fwd
		local mid = (e0 + e1) / 2 - Y * (h / 2) - Z * (c / 2)
		wedge(bm, name, Vector3.new((e1 - e0).Magnitude, h, c), CFrame.fromMatrix(mid, X, Y, Z), color, solid)
		return out * c - Y * h
	end
	-- a shoulder (one half): a body with a wedge on it, its outer face on the flank f0..f1 (flat), its top
	-- falling from h0 over f0 to h1 over f1, `depth` studs in towards -`out`, reaching `back` studs back
	-- (upright: its ends stand sheer, so no joint leaves a notch or a ramp at its foot)
	local function shoulder(
		bm: Model,
		name: string,
		f0: Vector3,
		f1: Vector3,
		h0: number,
		h1: number,
		out: Vector3,
		depth: number,
		back: number,
		color: Color3
	)
		local len = (f1 - f0).Magnitude
		local dir = (f1 - f0) / len
		local slope = (h0 - h1) / len
		local start = f0 - dir * back
		local hA = h0 + slope * back
		local length = len + back
		local mid = (start + f1) / 2 - out * (depth / 2)
		local frame = CFrame.lookAt(mid, mid + dir)
		Kit.part(
			bm,
			`{name}Body`,
			Vector3.new(depth, h1 + 2, length),
			frame * CFrame.new(0, (h1 - 2) / 2, 0),
			color,
			solid
		)
		if hA - h1 > 0.05 then
			wedge(
				bm,
				`{name}Slope`,
				Vector3.new(depth, hA - h1, length),
				frame * CFrame.new(0, h1 + (hA - h1) / 2, 0),
				color,
				solid
			)
		end
	end

	-- one fin's segments into `bm` (`prefix` names a fork's) from point `from` of its profile, the first
	-- reaching `back` studs back (into the trunk, or into its fin); the segments from point `dive` on are its
	-- dive into the snow (FOOT_DIVE: blades, not solid, straight on from the foot with no overlap)
	local diving: Kit.Props = { material = M.SmoothPlastic, collide = false, query = true }
	local function fin(
		bm: Model,
		prefix: string,
		prof: ButtressProfile,
		from: number,
		back: number,
		dive: number?
	): { FinSeg }
		local segs: { FinSeg } = {}
		local pts, hs, ws, cs = prof.points, prof.heights, prof.widths, prof.bevels
		local np = #pts
		-- the mitre at each point: the offset direction (the bisector of the segments' normals, flat) and its
		-- stretch, so the two segments' offset lines meet there
		local mit: { Vector3 } = {}
		local mitK: { number } = {}
		for i = from, np do
			local dIn = if i > from then flat(pts[i] - pts[i - 1]).Unit else flat(pts[i + 1] - pts[i]).Unit
			local dOut = if i < np then flat(pts[i + 1] - pts[i]).Unit else dIn
			local nIn, nOut = dIn:Cross(Vector3.yAxis), dOut:Cross(Vector3.yAxis)
			local mm = (nIn + nOut).Unit
			mit[i] = mm
			mitK[i] = 1 / math.max(mm:Dot(nOut), 0.5)
		end
		local function off(i: number, s: number, x: number): Vector3
			return flat(pts[i]) + mit[i] * (s * x * mitK[i])
		end
		local prevOut: { [number]: Vector3 } = {}
		for j = from, np - 1 do
			local a, b = flat(pts[j]), flat(pts[j + 1])
			local len = (b - a).Magnitude
			local d = (b - a) / len
			local rv = d:Cross(Vector3.yAxis)
			local ha, hb = hs[j], hs[j + 1]
			local slope = (ha - hb) / len
			-- reaching back past its start: into the trunk or its fin, else past the bend from the segment before
			local diveSeg = dive ~= nil and j >= dive
			local ext = back
			if diveSeg then
				ext = 0
			elseif j > from then
				local pd = flat(pts[j] - pts[j - 1]).Unit
				local ang = math.acos(math.clamp(pd:Dot(d), -1, 1))
				ext = ws[j] / 2 * math.tan(ang / 2) + 0.4
			end
			local kind = if cs[j] > 0.05 then (if cs[j + 1] > 0.05 then "even" else "taper") else "blade"
			local sides: { [number]: FinSide } = {}
			local T = if kind == "taper" then ws[j] - 2 * cs[j] else ws[j]
			if kind ~= "even" then
				-- the blade (in the taper the crest between the narrowing bevels)
				local start = a - d * ext
				local hA = ha + slope * ext
				local length = len + ext
				local mid = (start + b) / 2
				local frame = CFrame.lookAt(mid, mid + d)
				-- (none under the dive's buried end: its slope reaches under the snow)
				if not (diveSeg and hb <= 0) then
					Kit.part(
						bm,
						`{prefix}Body{j}`,
						Vector3.new(T, hb + 2, length),
						frame * CFrame.new(0, (hb - 2) / 2, 0),
						BARK,
						if diveSeg then diving else solid
					)
				end
				if hA - hb > 0.05 then
					wedge(
						bm,
						`{prefix}Slope{j}`,
						Vector3.new(T, hA - hb, length),
						frame * CFrame.new(0, hb + (hA - hb) / 2, 0),
						BARK,
						if diveSeg then diving else solid
					)
				end
				if kind == "blade" then
					for _, s in { 1, -1 } do
						sides[s] =
							{ p0 = a + rv * (s * T / 2), p1 = b + rv * (s * T / 2), e0 = ha, e1 = hb, n = rv * s }
					end
				end
			end
			if kind ~= "blade" then
				for _, s in { 1, -1 } do
					local drop = if s < 0 then 0.12 else 0
					local tag2 = if s > 0 then "R" else "L"
					local ca = cs[j]
					if kind == "even" then
						-- (one bevel along the segment, the shallower of its ends: no shoulder under FLARE.sheer;
						-- the sides differ by the fin's skew, the left crest lower: an irregular section)
						local c = math.min(cs[j], cs[j + 1]) * (1 + s * prof.skew)
						local d0 = if s < 0 then Heartwood.crestDrop(ha) else 0
						local d1 = if s < 0 then Heartwood.crestDrop(hb) else 0
						-- the crest's edge (mitred at both ends: it meets the next segment's there)
						local c0 = off(j, s, ws[j] / 2 - c) + Vector3.new(0, ha - d0, 0)
						local c1 = off(j + 1, s, ws[j + 1] / 2 - c) + Vector3.new(0, hb - d1, 0)
						local hd = flat(c1 - c0).Unit
						local out = hd:Cross(Vector3.yAxis) * s
						if out:Dot(rv * s) < 0 then
							out = -out
						end
						local L3 = (c1 - c0).Unit
						local sinP = -L3.Y
						-- the shoulder under the bevel
						local f0, f1 = flat(c0) + out * c, flat(c1) + out * c
						local crestA, crestB = ws[j] / 2 - c, ws[j + 1] / 2 - c
						local depth = math.min(ws[j] / 2 + 0.6, ws[j + 1] - 0.4)
						-- (the bark in layers of tone: the flanks the body's, the bevels catching the light, the
						-- crest palest; one tone along the fin, no panels)
						-- Offset one buried shoulder end so both halves have distinct end planes.
						shoulder(
							bm,
							`{prefix}Shoulder{j}{tag2}`,
							f0,
							f1,
							c0.Y - F.rise * c,
							c1.Y - F.rise * c,
							out,
							depth,
							if j == 1 and prefix == "" and s < 0 then ext + 0.12 else ext,
							BARK
						)
						-- the bevel and the crest, running on past the end over their undercut (flush at the foot)
						local last = j == np - 1
						local h = F.rise * c
						local cross = bevel(
							bm,
							`{prefix}Bevel{j}{tag2}`,
							c0,
							c1,
							out,
							c,
							ext,
							if last then 0 else h * sinP + 0.3,
							BARK_LIGHT
						)
						local th = h + 3
						local w = math.min(crestA + 0.8, 2 * crestB - 0.4)
						crest(
							bm,
							`{prefix}Crest{j}{tag2}`,
							c0,
							c1,
							rv,
							out,
							w,
							th,
							ext,
							if last then 0 else th * sinP + 0.3,
							BARK_LIGHT:Lerp(BARK_CREST, 0.32)
						)
						sides[s] = {
							p0 = f0,
							p1 = f1,
							e0 = c0.Y - F.rise * c,
							e1 = c1.Y - F.rise * c,
							n = out,
							c0 = c0,
							c1 = c1,
							c = c,
							cross = cross,
						}
						prevOut[s] = out
					else
						-- the taper: the bevel narrowing from `ca` to nothing over the shoulder, two thin wedges on
						-- the plane through the blade's edge and the last bevel's foot
						local p0 = off(j, s, T / 2) + Vector3.new(0, ha - drop, 0)
						local p1 = off(j + 1, s, T / 2) + Vector3.new(0, hb - drop, 0)
						local o0 = prevOut[s] or rv * s
						local p2 = p0 + o0 * ca - Vector3.new(0, F.rise * ca, 0)
						local nb = (p1 - p0):Cross(p2 - p0).Unit
						if nb.Y < 0 then
							nb = -nb
						end
						local u = p1 - p0
						local tri = p0 + u * math.clamp((p2 - p0):Dot(u) / u:Dot(u), 0, 1)
						triWedge(bm, `{prefix}Bevel{j}{tag2}1`, tri, p2, p1, nb, 0.4, BARK, solid)
						triWedge(bm, `{prefix}Bevel{j}{tag2}2`, tri, p2, p0, nb, 0.4, BARK, solid)
						local f0, f1 = flat(p2), flat(p1)
						local hd = (f1 - f0).Unit
						local out = hd:Cross(Vector3.yAxis) * s
						if out:Dot(rv * s) < 0 then
							out = -out
						end
						local depth = math.max(ca + 0.5, math.min(ca + 1.2, T - 0.4))
						shoulder(bm, `{prefix}Shoulder{j}{tag2}`, f0, f1, p2.Y, p1.Y - 0.15, out, depth, ext, BARK)
						sides[s] = { p0 = f0, p1 = f1, e0 = p2.Y, e1 = p1.Y - 0.15, n = out }
					end
				end
			end
			table.insert(segs, {
				kind = kind,
				a = a,
				b = b,
				dir = d,
				length = len,
				ha = ha,
				hb = hb,
				R = sides[1],
				L = sides[-1],
				back = ext,
			})
		end
		return segs
	end

	-- owner 2026-12-10 ("gold veins as solid lines along the roots"): one unbroken vein down a fin from the
	-- trunk to its foot, lying in the bevel of side `s` (the court's side: the trunk's seams are densest
	-- there), `k0`-`k1` of the bevel's width down from the crest's edge at each joint (it wanders), each
	-- piece running slightly past its joints into the next; it thins outwards. Where the bevel grows narrower
	-- than 1.1 it turns over the bevel's edge onto the flank under it (VEIN_FLANK under the flank's top) and
	-- runs on down the fin's last segments and its dive (the segments after `nFin`, one straight piece under
	-- its top) into the snow (owner 2026-12-10, image 50: the vein goes on into the ground where the field
	-- root comes up with its own). The dive uses Neon and the remaining strips use Sap.
	-- All follow Great Ice stage 1. Returns how many pieces it laid.
	local VEIN_FLANK = 0.5
	local function veinPiece(bm: Model, name: string, a: Vector3, b: Vector3, nrm: Vector3, w: number, glow: boolean)
		local along = (b - a).Unit
		local normal = (nrm - along * nrm:Dot(along)).Unit
		local mid = (a + b) / 2 - normal * 0.008
		local X = along:Cross(normal).Unit
		local p = Kit.part(
			bm,
			name,
			Vector3.new(w, 0.06, (b - a).Magnitude),
			CFrame.fromMatrix(mid, X, normal, -along),
			SEAM,
			{
				material = if glow then M.Neon else M.SmoothPlastic,
				collide = false,
				query = false,
				castShadow = false,
			}
		)
		if glow then
			p:SetAttribute("LogicOk", "material: a golden vein running from the giant tree's bark out along a buttress")
		end
		rootGlow(p)
	end
	local function crestVein(bm: Model, segs: { FinSeg }, s: number, wander: { number }, nFin: number): number
		local n = 0
		local tag2 = if s > 0 then "R" else "L"
		local onFlank = 0 -- the first segment whose vein lies on the flank
		local lastW = 0.55
		for j, sg in segs do
			if j > nFin then
				break
			end
			local sd = finSide(sg, s)
			local c, e0, e1, cross = sd.c, sd.c0, sd.c1, sd.cross
			if not (c and e0 and e1 and cross) or c < 1.1 then
				onFlank = j
				break
			end
			local k0, k1 = wander[j], wander[j + 1] or wander[j]
			local nx = segs[j + 1]
			local nsd = if nx and j < nFin then finSide(nx, s) else nil
			local w = math.clamp(c * 0.26, 0.78, 1.4)
			local overEdge = not (nsd and nsd.c and nsd.c >= 1.1)
			if overEdge then
				k1 = 1 - w / (cross.Magnitude * 2)
			end
			local axis = (e1 - e0).Unit
			local a = e0 + cross * k0
			local b = e1 + cross * k1
			local nrm = cross:Cross(axis).Unit
			if nrm.Y < 0 then
				nrm = -nrm
			end
			-- Set the seam's inner end near the crest, where the bevel meets the wood. Both
			-- ends stay on the actual bevel plane, inside its bounds.
			if j == 1 then
				a = e0 + cross * k0 - axis * (sg.back - 0.3)
			else
				a -= axis * 0.15
			end
			if not overEdge then
				b += axis * 0.15
			end
			lastW = w
			n += 1
			veinPiece(bm, `Vein{j}{tag2}`, a, b, nrm, w, false)
		end
		if onFlank == 0 then
			return n
		end
		-- on the flank: one piece a segment of the fin, then one down the whole dive
		local w = math.max(lastW * 0.9, 0.84)
		local function flankAt(sd: FinSide, t: number): Vector3
			local p = sd.p0:Lerp(sd.p1, t)
			return Vector3.new(p.X, lerp(sd.e0, sd.e1, t) - VEIN_FLANK - w / 2, p.Z)
		end
		for j = onFlank, nFin do
			local sd = finSide(segs[j], s)
			local a, b = flankAt(sd, 0), flankAt(sd, 1)
			local along = (b - a).Unit
			-- (each runs 0.3 on into the next; the first reaches up to the bevel's edge, round the corner)
			if j == onFlank then
				a += Vector3.new(0, VEIN_FLANK + w / 2 - 0.15, 0)
			else
				a -= along * 0.3
			end
			n += 1
			veinPiece(bm, `Vein{j}{tag2}`, a, b + along * 0.3, sd.n, w, false)
		end
		if #segs > nFin then
			local first, last = finSide(segs[nFin + 1], s), finSide(segs[#segs], s)
			-- (from where the fin's last piece ends: the foot's flank, a little under the dive's top there)
			local a = flankAt(first, 0)
			a = Vector3.new(a.X, math.min(a.Y, flankAt(finSide(segs[nFin], s), 1).Y), a.Z)
			local tail = last.p1
			-- (its low end under the dive's buried end: a straight line stays under the dive's top, which
			-- bows up over it)
			local b = Vector3.new(tail.X, last.e1 - VEIN_FLANK - w, tail.Z)
			n += 1
			veinPiece(bm, `Vein{nFin + 1}{tag2}`, a, b, first.n, w * 0.84, true)
		end
		return n
	end

	-- a bracket fungus on a flank, at `f` of it, its lowest fan `low` over the snow (Studio QA of build 60:
	-- "still reads as stacked trays"): two or three fans of uneven size, the largest lowest, overlapping, each
	-- dipping 13-21 degrees out from the bark, a slab with its back 0.8 in the bark and a ragged rim of cream
	-- lobes of uneven width and depth (each a little under the last: no two tops in one plane), glowing gold
	-- gills under the largest; a pad of flesh on the bark behind them. Not solid (nothing to climb on).
	local shelves = 0
	local function bracket(bm: Model, sd: FinSide, f: number, low: number, finTop: number)
		shelves += 1
		local sm = Kit.model(bm, `Shelf{shelves}`)
		local o0 = sd.n
		local alongDir = (sd.p1 - sd.p0).Unit
		local at0 = sd.p0:Lerp(sd.p1, f)
		local fans = rng:NextInteger(2, 3)
		local bigD = 4.4 + rng:NextNumber() * 1.6
		local bigA = 6.4 + rng:NextNumber() * 2
		local h = low
		local highH = low
		local turn0 = (rng:NextNumber() - 0.5) * math.rad(16)
		for q = 1, fans do
			local k = if q == 1 then 1 else (0.72 - (q - 2) * 0.16) * (0.92 + rng:NextNumber() * 0.12)
			local D, A = bigD * k, bigA * k
			if q > 1 then
				h += 1.4 + D * 0.2 + rng:NextNumber() * 0.5
			end
			if h + 1.6 > finTop - 1.2 then
				break
			end
			highH = h
			local dz = (if q % 2 == 0 then 1 else -1) * (q - 1) * (0.9 + rng:NextNumber() * 0.9)
			local yawq = turn0 + (rng:NextNumber() - 0.5) * math.rad(16)
			local cs, sn = math.cos(yawq), math.sin(yawq)
			local o = Vector3.new(o0.X * cs - o0.Z * sn, 0, o0.Z * cs + o0.X * sn).Unit
			local tilt = math.rad(13 + rng:NextNumber() * 8)
			local X = o * math.cos(tilt) - Vector3.yAxis * math.sin(tilt)
			local Y = Vector3.yAxis * math.cos(tilt) + o * math.sin(tilt)
			-- (the fan's frame: X out of the bark and down, its origin 0.8 inside the bark)
			local fan = CFrame.fromMatrix(at0 + alongDir * dz + Vector3.new(0, h, 0) - o * 0.8, X, Y)
			local body = D * 0.78 + 0.8
			Kit.part(sm, `Fan{q}`, Vector3.new(body, 0.6, A), fan * CFrame.new(body / 2, 0, 0), FUNGUS[2], fleshy)
			local nl = if q == 1 then 3 else 2
			for l = 1, nl do
				local la = A / nl * (0.78 + rng:NextNumber() * 0.3)
				local zc = ((l - 0.5) / nl - 0.5) * A + (rng:NextNumber() - 0.5) * 0.7
				zc = math.clamp(zc, -A / 2 + la / 2 - 0.3, A / 2 - la / 2 + 0.3)
				local reach = D * (0.12 + rng:NextNumber() * 0.2) + 0.6
				local ld = reach + 1.4
				local y = -0.06 - 0.045 * l
				Kit.part(
					sm,
					`Lobe{q}{l}`,
					Vector3.new(ld, 0.46, la),
					fan * CFrame.new(body + reach - ld / 2, y, zc),
					if l == 2 then FUNGUS[1] else shade(FUNGUS[1], 0.96),
					fleshy
				)
			end
			if q == 1 then
				local gills = Kit.part(
					sm,
					"Gills",
					Vector3.new(body * 0.62, 0.14, A * 0.55),
					fan * CFrame.new(0.8 + body * 0.36, -0.36, 0),
					GILLS,
					{ material = M.Neon, collide = false, query = false, castShadow = false }
				)
				gills:SetAttribute("LogicOk", "material: the glowing gold gills under a bracket fungus's cap")
			end
		end
		-- the pad of flesh on the bark behind the fans (0.3 proud of the flank)
		local padAt = at0 + Vector3.new(0, (low + highH) / 2 - 0.3, 0)
		Kit.part(
			sm,
			"Pad",
			Vector3.new(0.6, highH - low + 1.4, bigA * 0.4),
			CFrame.fromMatrix(padAt, o0, Vector3.yAxis),
			FUNGUS_DARK,
			fleshy
		)
	end

	local lines = Heartwood.rootLines()
	local dense = flat(HL.COURT.centre - HL.TREE).Unit
	for i, az in Heartwood.buttressBearings() do
		local spec = Heartwood.BUTTRESSES[i]
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local face = faceAt(out)
		local prof = Heartwood.buttressProfile(spec, out, face)
		local bm = Kit.model(m, `Buttress{i}`)
		bm:SetAttribute("Top", math.round(prof.heights[2] * 10) / 10)
		bm:SetAttribute("Out", math.round(flatDist(prof.points[#prof.points], HL.TREE) - face))
		bm:SetAttribute("Thick", math.round(spec.thick * 10) / 10)
		bm:SetAttribute("Flare", math.round(prof.widths[2] * 10) / 10)
		-- (owner 2026-12-10, image 50: the fin dives into the snow past its foot, FOOT_DIVE; `nFin` of its
		-- segments are the fin's own, the dive's follow). Build the inner radial span too so the fin
		-- and seam start inside the trunk before the outer segments bend.
		local full, footAt = Heartwood.footDive(prof)
		local segs = fin(bm, "", full, 1, 0, footAt)
		local nFin = footAt - 1
		-- (Studio B69, A2) the invisible guard over its solid tip, and the tip for the climb check
		local function tipGuard(name: string, pr: ButtressProfile, at: number)
			local G = Heartwood.TIP_GUARD
			local tip = flat(pr.points[at])
			local d = flat(pr.points[at] - pr.points[at - 1]).Unit
			local bottom = pr.heights[at] - 0.5
			local mid = tip - d * (G.len / 2 - 0.15) + Vector3.new(0, (bottom + G.top) / 2, 0)
			local guard = Kit.part(
				bm,
				name,
				Vector3.new(math.max(pr.widths[at - 1], pr.widths[at]) + 0.6, G.top - bottom, G.len + 0.3),
				CFrame.lookAt(mid, mid + d),
				BARK,
				{ transparency = 1, collide = true, query = false, touch = false, castShadow = false }
			)
			guard:SetAttribute("Architectural", "a fin tip's climb guard (Studio B69: no pop onto the fin)")
			bm:SetAttribute(if name == "TipGuard" then "Tip" else "ForkTip", tip)
			-- (for tests: the dive's buried end, owner image 50)
			local e = pr.points[#pr.points]
			bm:SetAttribute(
				if name == "TipGuard" then "DiveEnd" else "ForkDiveEnd",
				Vector3.new(e.X, pr.heights[#pr.heights], e.Z)
			)
			if name == "TipGuard" then
				bm:SetAttribute("DiveDir", flat(e - pr.points[#pr.points - 1]).Unit)
			end
		end
		tipGuard("TipGuard", full, footAt)
		local fp = Heartwood.forkProfile(spec, prof)
		if fp then
			local forkFull, forkFoot = Heartwood.footDive(fp)
			fin(bm, "Fork", forkFull, 1, fp.thick[1] * 0.5, forkFoot)
			tipGuard("ForkTipGuard", forkFull, forkFoot)
		end
		-- the vein: one unbroken line in the bevel on the court's side (the trunk's veins are densest there),
		-- on down the flank and the dive into the snow
		local towards = if segs[1].R.n:Dot(dense) >= 0 then 1 else -1
		bm:SetAttribute("VeinSide", towards)
		local wander: { number } = { 0.16 }
		for j = 2, nFin + 1 do
			local u = rng:NextNumber()
			-- The turning shoulder joins closer to the crest across its two differently pitched faces.
			wander[j] = if j == 2 then 0.24 else 0.28 + u * 0.3
		end
		crestVein(bm, segs, towards, wander, nFin)
		-- From outside the court the opposite shoulder hides the whole first seam.
		-- Vary its path without consuming any placement RNG.
		local other = table.clone(wander)
		for j = 3, #other do
			other[j] = 0.86 - wander[j]
		end
		crestVein(bm, segs, -towards, other, nFin)
		-- up to two bracket fungi a fin, on its visible segments (not its foot), over open ground
		local cands: { { j: number, s: number, f: number } } = {}
		for j = 1, nFin - 1 do
			for _, s in { 1, -1 } do
				for _, f in { 0.3, 0.55, 0.8 } do
					table.insert(cands, { j = j, s = s, f = f })
				end
			end
		end
		for k = #cands, 2, -1 do
			local r = rng:NextInteger(1, k)
			cands[k], cands[r] = cands[r], cands[k]
		end
		local used: { Vector3 } = {}
		for _, c in cands do
			if #used >= 2 or shelves >= Heartwood.SHELVES_MAX then
				break
			end
			local sd = finSide(segs[c.j], c.s)
			local finTop = lerp(sd.e0, sd.e1, c.f)
			local low = 3.2 + rng:NextNumber() * math.clamp(finTop - 14, 0, 5)
			if finTop - low < 7 then
				continue
			end
			local at = sd.p0:Lerp(sd.p1, c.f)
			local tip = at + sd.n * 8
			local open = offTrunk(at + Vector3.new(0, low, 0)) and offTrunk(tip + Vector3.new(0, low, 0))
			for _, l in lines do
				if l.root ~= i and segDist(tip, l.a, l.b) < l.half + 8 then
					open = false
				end
			end
			for _, q in used do
				if flatDist(q, at) < 10 then
					open = false
				end
			end
			if open and flatDist(tip, HL.COURT.centre) > HL.COURT.radius + 6 then
				table.insert(used, at)
				bracket(bm, sd, c.f, low, finTop)
			end
		end
		-- (owner 2026-12-10, "moss and rootlets") moss low on the flank in the shade (away from the sun), on
		-- one or two of its first segments, clear of the shelves; a rootlet off the foot on the other flank
		local shadeSide = if segs[1].R.n:Dot(sunFlat) <= 0 then 1 else -1
		local mossed = 0
		for j = 1, math.min(nFin - 1, 4) do
			local sd = finSide(segs[j], shadeSide)
			local run = flatDist(sd.p0, sd.p1)
			if mossed < 2 and run > 6 and rng:NextNumber() < 0.7 then
				local len = math.min(run * (0.4 + rng:NextNumber() * 0.3), 10)
				local edge = len / 2 / run + 0.05
				local tc = math.clamp(0.15 + rng:NextNumber() * 0.7, edge, 1 - edge)
				local at = sd.p0:Lerp(sd.p1, tc)
				local e = lerp(sd.e0, sd.e1, tc)
				-- (a low mat on the snow line, 2.5-4.5 high: taller strips read as cactus in the renders)
				local hm = math.min(2.5 + rng:NextNumber() * 2, e - 3)
				local clear = hm >= 2
				for _, q in used do
					if flatDist(q, at) < len / 2 + 6 then
						clear = false
					end
				end
				if clear then
					mossed += 1
					moss(bm, `Moss{mossed}`, at, sd.n, len, hm)
				end
			end
		end
		-- (Studio B69, A4.1: "a square-section pillar ... a long unbroken flat flank panel") upright bark
		-- ridges on each flank's two longest segments: one a segment, narrow (1.8-3.2 wide, not a board), of
		-- uneven height and depth (0.35-0.7 proud), leaning a little, in the darker and the plate bark; not
		-- solid (still a sheer flank: nothing to stand on), clear of the shelves and under the flank's vein
		for _, sSide in { 1, -1 } do
			local order: { number } = {}
			for j = 1, nFin do
				table.insert(order, j)
			end
			table.sort(order, function(x: number, y: number): boolean
				return flatDist(finSide(segs[x], sSide).p0, finSide(segs[x], sSide).p1)
					> flatDist(finSide(segs[y], sSide).p0, finSide(segs[y], sSide).p1)
			end)
			for q = 1, math.min(2, #order) do
				local j = order[q]
				local sd = finSide(segs[j], sSide)
				local run = flatDist(sd.p0, sd.p1)
				-- (its own numbers from the fin, the side and the segment: no draws from the grove's stream)
				local h = ((i * 7 + j * 13 + (sSide + 1) * 5) % 17) / 16
				local wide = 1.8 + 1.4 * ((h * 3) % 1)
				local tc = 0.3 + 0.4 * ((h * 7) % 1)
				local half = if run > 0 then wide / 2 / run else 0
				local mid = sd.p0:Lerp(sd.p1, tc)
				local e = math.min(lerp(sd.e0, sd.e1, tc - half), lerp(sd.e0, sd.e1, tc + half))
				local top = e - 1.4 - 2.2 * ((h * 5) % 1)
				local low = 0.3 + 0.8 * ((h * 11) % 1)
				local clear = run > 6 and top - low > 3
				for _, u in used do
					if flatDist(u, mid) < wide / 2 + 4 then
						clear = false
					end
				end
				if clear then
					local deep = 0.35 + 0.35 * ((h * 13) % 1)
					local along = flat(sd.p1 - sd.p0).Unit
					local c = Vector3.new(mid.X, (top + low) / 2, mid.Z) + sd.n * (deep / 2 - 0.12)
					local tilt = math.rad(-5 + 10 * ((h * 17) % 1))
					Kit.part(
						bm,
						`Bark{j}{if sSide > 0 then "R" else "L"}`,
						Vector3.new(wide, top - low, deep),
						CFrame.fromMatrix(c, along, Vector3.yAxis) * CFrame.Angles(0, 0, tilt),
						if (j + sSide) % 2 == 0 then BARK_PLATE else BARK_DARK,
						fleshy
					)
				end
			end
		end
		local fsd = finSide(segs[nFin], -shadeSide)
		local fAlong = flat(fsd.p1 - fsd.p0).Unit
		local fAt = fsd.p0:Lerp(fsd.p1, 0.35 + rng:NextNumber() * 0.3)
		local fH = math.min(lerp(fsd.e0, fsd.e1, 0.5) * 0.28, 3.2)
		rootlet(
			bm,
			"Rootlet1",
			fAt + fsd.n * 0.2 + Vector3.new(0, fH, 0),
			(fsd.n * 0.85 + fAlong * 0.45).Unit,
			1.5 + rng:NextNumber() * 0.6,
			7 + rng:NextNumber() * 3,
			rng,
			BARK_PLATE
		)
	end
	-- moss on the trunk's foot in the shade, between the fins: three or four patches of uneven size
	local trunkMoss = 0
	local mossAt: { { p: Vector3, r: number } } = {}
	local shadeAz = math.atan2(-sunFlat.Z, -sunFlat.X)
	for _ = 1, 12 do
		if trunkMoss >= 4 then
			break
		end
		local a = shadeAz + (rng:NextNumber() - 0.5) * math.rad(160)
		local at, n, room = trunkFace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local len = 8 + rng:NextNumber() * 7
		local clear = room >= len / 2 + 0.6
		for _, l in lines do
			if segDist(at, l.a, l.b) < l.half + len / 2 + 1 then
				clear = false
			end
		end
		for _, q in mossAt do
			if flatDist(q.p, at) < q.r + len / 2 + 3 then
				clear = false
			end
		end
		if clear then
			table.insert(mossAt, { p = at, r = len / 2 })
			trunkMoss += 1
			moss(m, `TrunkMoss{trunkMoss}`, at, n, len, 3 + rng:NextNumber() * 4)
		end
	end
	m:SetAttribute("Shelves", shelves)
	m.WorldPivot = CFrame.new(HL.TREE)
	return m
end

-- ---------------------------------------------------------------------------------------------------
-- Walls: one body per straight run with a snow lip, a crest of uneven blocks with snow caps, low rock
-- ledges at the inner foot and clumps of warm icicles (the Scar's wall look, world/Biome, leaner).

type WallStyle = { color: Color3, frost: Color3, ice: { color: Color3, props: Kit.Props } }
type Corner = { crest: number?, ice: number? }

local function wallRun(
	walls: Instance,
	around: { Box },
	name: string,
	from: Vector3,
	to: Vector3,
	inward: Vector3,
	h0: number,
	st: WallStyle,
	rng: Rng,
	c0: Corner,
	c1: Corner,
	dress: boolean
)
	local dir = to - from
	local len = dir.Magnitude
	local along = dir.Unit
	local yaw = math.atan2(dir.X, dir.Z)
	local mid = (from + to) / 2
	local function foot(t0: number, t1: number, halfW: number): (Vector3, Vector3)
		local a, c = from + along * t0, from + along * t1
		local across = Vector3.new(math.abs(along.Z), 0, math.abs(along.X)) * halfW
		return a:Min(c) - across, a:Max(c) + across
	end
	local h = h0
	do
		local lo, hi = foot(0, len, 9.2)
		for step = 0, 12 do
			local yy = h0 + step * 0.1
			if not clash(around, lo, hi, { yy, yy + 0.4 }) then
				h = yy
				break
			end
		end
	end
	local color = shade(st.color, 0.96 + rng:NextNumber() * 0.08)
	local mine: { Box } = {}
	table.insert(
		mine,
		boxOf(Kit.onGround(walls, name, Vector3.new(18, h, len), mid, yaw, color, { material = M.Marble }))
	)
	table.insert(
		mine,
		boxOf(
			Kit.onGround(
				walls,
				`{name}SnowLip`,
				Vector3.new(18.4, 0.4, len),
				mid + Vector3.new(0, h, 0),
				yaw,
				st.frost,
				{ material = M.Snow }
			)
		)
	)
	-- crest blocks of uneven length on the lip, alternating width, each with a snow cap; over another wall
	-- (a corner) the crest's top and cap keep clear of that wall's faces
	local cut0, cut1 = c0.crest or 0, len - (c1.crest or 0)
	local t, k, prev = cut0, 0, 0
	while cut1 - t > 2 do
		k += 1
		local l = 16 + rng:NextNumber() * 20
		if cut1 - t - l < 8 then
			l = cut1 - t
		end
		local ch = 2.5 + rng:NextNumber() * 8
		if math.abs(ch - prev) < 1.3 then
			ch += if ch < 7 then 1.6 else -1.6
		end
		local w = if k % 2 == 0 then 10.6 else 13
		local lo, hi = foot(t, t + l, w / 2 + 0.3)
		local base = h + 0.4
		for i = 0, 16 do
			local d = (if i % 2 == 1 then 1 else -1) * math.ceil(i / 2) * 0.15
			local top = base + ch + d
			if ch + d >= 1.5 and not clash(around, lo, hi, { top, top + 0.7 }) then
				ch += d
				break
			end
		end
		prev = ch
		local c = from + along * (t + l / 2) + Vector3.new(0, base, 0)
		table.insert(
			mine,
			boxOf(Kit.onGround(walls, `{name}Crest{k}`, Vector3.new(w, ch, l), c, yaw, color, { material = M.Marble }))
		)
		table.insert(
			mine,
			boxOf(
				Kit.onGround(
					walls,
					`{name}Crest{k}Snow`,
					Vector3.new(w + 0.6, 0.7, l - 0.3),
					c + Vector3.new(0, ch, 0),
					yaw,
					st.frost,
					{ material = M.Snow }
				)
			)
		)
		t += l
	end
	if dress then
		-- ledges at the inner foot, low (a jump from one never reaches a wall top)
		t = 14 + rng:NextNumber() * 20
		k = 0
		while t < len - 22 do
			if rng:NextNumber() < 0.55 then
				k += 1
				local ll = 8 + rng:NextNumber() * 10
				local lh = h * (0.18 + rng:NextNumber() * 0.22)
				local at = from + along * (t + ll / 2) + inward * 11
				Kit.onGround(
					walls,
					`{name}Ledge{k}`,
					Vector3.new(5, lh, ll),
					at,
					yaw,
					shade(st.color, 1.08),
					{ material = M.Marble }
				)
				Kit.onGround(
					walls,
					`{name}Ledge{k}Snow`,
					Vector3.new(5.3, 0.5, ll + 0.3),
					at + Vector3.new(0, lh, 0),
					yaw,
					st.frost,
					{ material = M.Snow }
				)
				t += ll + 26 + rng:NextNumber() * 34
			else
				t += 16 + rng:NextNumber() * 18
			end
		end
		-- clumps of warm icicles under the inner top edge, each top at its own height inside the lip, none
		-- where the run lies inside another wall
		local ice0, ice1 = c0.ice or 0, len - (c1.ice or 0)
		t = ice0 + 6 + rng:NextNumber() * 16
		k = 0
		while t < ice1 - 6 do
			if rng:NextNumber() < 0.5 then
				local x = t
				for _ = 1, rng:NextInteger(2, 3) do
					k += 1
					local il = 2.5 + rng:NextNumber() * 4
					local iw = 0.9 + rng:NextNumber() * 0.6
					local top = h + 0.05 + rng:NextNumber() * 0.3
					local at = from + along * x + inward * 9.4
					Kit.part(
						walls,
						`{name}Icicle{k}`,
						Vector3.new(iw, il, iw),
						CFrame.new(at + Vector3.new(0, top - il / 2, 0)) * CFrame.Angles(0, yaw, 0),
						st.ice.color,
						st.ice.props
					)
					local tip = Kit.part(
						walls,
						`{name}IcicleTip{k}`,
						Vector3.new(iw * 0.45, il * 0.6, iw * 0.45),
						CFrame.new(at + Vector3.new(0, top - il - il * 0.3, 0)) * CFrame.Angles(0, yaw, 0),
						st.ice.color,
						st.ice.props
					)
					CollectionService:AddTag(tip, Props.ICICLE_TAG)
					x += iw + 0.7 + rng:NextNumber() * 1.4
				end
				t = x + 28 + rng:NextNumber() * 40
			else
				t += 18 + rng:NextNumber() * 20
			end
		end
	end
	for _, b in mine do
		table.insert(around, b)
	end
end

-- Boxes of every part of the Scar's walls in the border strip (the stubs and the gate meet them).
local function scarWallBoxes(scar: Instance?): { Box }
	local out: { Box } = {}
	local walls = scar and scar:FindFirstChild("Walls")
	if walls then
		for _, d in walls:GetDescendants() do
			if d:IsA("BasePart") then
				local b = boxOf(d)
				if b.lo.Z < HL.PASSAGE.maxZ + 6 then
					table.insert(out, b)
				end
			end
		end
	end
	return out
end

local function buildWalls(m: Instance, around: { Box }, rng: Rng, b: Biomes.Biome)
	local walls = Kit.folder(m, "Walls")
	local st: WallStyle = { color = WALL, frost = GROUND, ice = Biome.icicleLook(b) }
	local f = HL.FACES
	local t = HL.WALL_THICK
	local gz = HL.GATE_Z
	local xW, xE = f.minX - t / 2, f.maxX + t / 2
	local zFar = f.minZ - t / 2
	-- the far wall first (its crests cover both far corners), then the sides, then the stubs in the border
	-- strip from the Scar's walls out to the side walls
	wallRun(
		walls,
		around,
		"Far",
		Vector3.new(f.minX - t + 1, 0, zFar),
		Vector3.new(f.maxX + t - 1, 0, zFar),
		Vector3.new(0, 0, 1),
		30 + rng:NextInteger(0, 3),
		st,
		rng,
		{ ice = t },
		{ ice = t },
		true
	)
	wallRun(
		walls,
		around,
		"W",
		Vector3.new(xW, 0, zFar - t / 2 + 1),
		Vector3.new(xW, 0, gz),
		Vector3.new(1, 0, 0),
		29 + rng:NextInteger(0, 3),
		st,
		rng,
		{ crest = t, ice = t + 0.6 },
		{ crest = t / 2, ice = t / 2 + 0.6 },
		true
	)
	wallRun(
		walls,
		around,
		"E",
		Vector3.new(xE, 0, gz),
		Vector3.new(xE, 0, zFar - t / 2 + 1),
		Vector3.new(-1, 0, 0),
		29 + rng:NextInteger(0, 3),
		st,
		rng,
		{ crest = t / 2, ice = t / 2 + 0.6 },
		{ crest = t, ice = t + 0.6 },
		true
	)
	local scarX = Biomes.byId[HL.ZONE].size.X / 2 + 17 -- the Scar's far wall ends here
	wallRun(
		walls,
		around,
		"StubW",
		Vector3.new(f.minX - t + 1, 0, gz),
		Vector3.new(HL.GATE_X - scarX, 0, gz),
		Vector3.new(0, 0, -1),
		28,
		st,
		rng,
		{},
		{},
		false
	)
	wallRun(
		walls,
		around,
		"StubE",
		Vector3.new(HL.GATE_X + scarX, 0, gz),
		Vector3.new(f.maxX + t - 1, 0, gz),
		Vector3.new(0, 0, -1),
		28,
		st,
		rng,
		{},
		{},
		false
	)
end

-- ---------------------------------------------------------------------------------------------------
-- The gate: the passage floor and bridge, the root arch on the Scar's face with the Sign, root buttresses
-- on the Heartwood's face and the radiant ice in the passage.

local function buildGate(gate: Model, around: { Box }, rng: Rng, wallTop: number, b: Biomes.Biome)
	local gw = HL.GATE_WIDTH / 2
	local gh = HL.GATE_HEIGHT
	local gz = HL.GATE_Z
	local scarFace = HL.PASSAGE.maxZ -- the Scar side of the passage
	local innerFace = HL.PASSAGE.minZ
	local over = wallTop + 4 - gh
	local cx = HL.GATE_X
	local still: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }
	-- the bridge over the passage, 0.3 proud of both faces (as the zones' gates), its underside 0.25 over
	-- the gate top
	Kit.part(
		gate,
		"Bridge",
		Vector3.new(HL.GATE_WIDTH + 2, over - 0.25, HL.WALL_THICK + 0.6),
		CFrame.new(cx, gh + 0.25 + (over - 0.25) / 2, gz),
		shade(WALL, 0.96),
		{ material = M.Marble }
	)
	Kit.part(
		gate,
		"BridgeSnow",
		Vector3.new(HL.GATE_WIDTH + 2.4, 0.7, HL.WALL_THICK + 1),
		CFrame.new(cx, gh + over + 0.35, gz),
		GROUND,
		{ material = M.Snow }
	)
	-- the passage floor spans the whole border; both paths end under it
	Kit.part(
		gate,
		"Floor",
		Vector3.new(HL.GATE_WIDTH, 0.3, Biomes.BORDER),
		CFrame.new(cx, Biome.GATE_FLOOR_TOP - 0.15, gz),
		shade(PAVING, 0.92),
		{ material = M.Cobblestone }
	):SetAttribute("Walkway", "gate floor")

	-- the root arch on the Scar's face: two gnarled roots rising either side of the opening (solid only
	-- low down: nothing near the wall top can be stood on), arching over it into a root lintel
	local function rootColumn(sx: number, lean: number, h1: number)
		local x0 = cx + sx * (gw + 4.2)
		local zf = scarFace + 2.2
		Kit.part(
			gate,
			`RootFoot{sx}`,
			Vector3.new(8, 2.6, 6.5),
			CFrame.new(x0 + sx * 0.6, 1.1, zf + 0.4) * CFrame.Angles(0, sx * 0.12, 0),
			BARK_DARK,
			{ material = M.SmoothPlastic }
		)
		local a = Vector3.new(x0, 1.5, zf)
		local top = Vector3.new(x0 - sx * lean, h1, zf - 0.4)
		beam(gate, `RootLow{sx}`, a, top, 5.6, 4.6, sx * 0.2, BARK, { material = M.SmoothPlastic })
		local c = Vector3.new(cx + sx * (gw - 3.5), gh + 6.5, zf - 0.8)
		beam(gate, `RootHigh{sx}`, top - Vector3.new(0, 1.6, 0), c, 4.6, 4, sx * 0.35, BARK_LIGHT, still)
		Kit.part(
			gate,
			`RootKnot{sx}`,
			Vector3.new(5.4, 5, 5),
			CFrame.lookAt(top, c) * CFrame.Angles(0, 0, 0.3),
			BARK_DARK,
			still
		)
		Kit.part(
			gate,
			`RootVein{sx}`,
			Vector3.new(0.4, h1 - 4, 0.8),
			CFrame.new((a + top) / 2 + Vector3.new(sx * -2.9, 0, 0.6)),
			SEAM,
			{ material = M.Neon, collide = false, query = false, castShadow = false }
		):SetAttribute("LogicOk", "material: a hair-thin glowing vein in the root")
	end
	rootColumn(-1, 1.4 + rng:NextNumber() * 0.8, 13.5)
	rootColumn(1, 0.8 + rng:NextNumber() * 0.8, 12)
	-- the root lintel over the opening (in front of the bridge's face), uneven at both ends
	local lintel = beam(
		gate,
		"RootLintel",
		Vector3.new(cx - gw + 1, gh + 6.2, scarFace + 1.4),
		Vector3.new(cx + gw - 1.5, gh + 7.4, scarFace + 1.4),
		4.2,
		3.6,
		0.4,
		BARK,
		still
	)
	light(lintel, "GateLight", 22, 1.1)
	Hallow.motes(lintel, 1.4, 0.4)
	-- the plaque the client writes the Heartwood's name and its species count on (its face towards +Z),
	-- on the bridge's face under the lintel
	Kit.part(
		gate,
		"Sign",
		Vector3.new(19, 4.4, 0.6),
		CFrame.new(cx, gh + 2.6, scarFace + 0.6 - 0.3 + 0.05),
		BARK_LIGHT,
		still
	)
	-- root buttresses on the Heartwood's face, either side of the passage
	for _, sx in { -1, 1 } do
		local x0 = cx + sx * (gw + 3.4 + (if sx > 0 then 0.9 else 0))
		local h = if sx > 0 then 8.5 else 10
		beam(
			gate,
			`Buttress{sx}`,
			Vector3.new(x0 + sx * 1.5, -0.5, innerFace - 6.5),
			Vector3.new(x0, h, innerFace + 0.8),
			4.8,
			4.2,
			sx * 0.25,
			BARK,
			{ material = M.SmoothPlastic }
		)
	end
	-- the radiant ice filling the passage (not solid: the seal is the barrier; the client melts it for a
	-- player whose Heartwood is open)
	local ice = Kit.folder(gate, "Ice")
	local top = gh + 0.25
	local sheetZ = HL.PASSAGE.maxZ - 5
	local sheetH = top - Biome.GATE_FLOOR_TOP - 0.15
	Kit.part(
		ice,
		"Sheet",
		Vector3.new(HL.GATE_WIDTH - 0.4, sheetH, 4),
		CFrame.new(cx, Biome.GATE_FLOOR_TOP + 0.05 + sheetH / 2, sheetZ),
		RADIANT_ICE,
		{ material = M.Ice, transparency = 0.16, collide = false, query = false, castShadow = false }
	)
	for k = 1, 5 do
		local u = (k - 0.5) / 5 + (rng:NextNumber() - 0.5) * 0.08
		local s = 2.4 + rng:NextNumber() * 1.8
		Kit.part(
			ice,
			`Crest{k}`,
			Vector3.new(s, s * (1.1 + rng:NextNumber() * 0.6), s),
			CFrame.new(
				cx - gw + 1.5 + u * (HL.GATE_WIDTH - 3),
				Biome.GATE_FLOOR_TOP + 1 + rng:NextNumber() * 1.5,
				sheetZ + 1.6
			) * CFrame.Angles(0, rng:NextNumber() * math.pi, math.rad(45)),
			if k % 2 == 0 then RADIANT_ICE else b.ice.accent:Lerp(RADIANT_ICE, 0.6),
			{ material = M.Ice, transparency = 0.1, collide = false, query = false, castShadow = false }
		)
	end
	for _, d in gate:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(around, boxOf(d))
		end
	end
end

-- ---------------------------------------------------------------------------------------------------
-- The path (mitred square straights, one top: world/Biome's square path) and the court

local function buildPath(m: Instance): { Vector3 }
	local paths = Kit.folder(m, "Path")
	local pts = Heartwood.PATH
	local w = Biome.PATH_WIDTH
	local up = Vector3.yAxis
	local trims: { number } = {}
	for i = 2, #pts - 1 do
		local d1 = (pts[i] - pts[i - 1]).Unit
		local d2 = (pts[i + 1] - pts[i]).Unit
		trims[i] = w / 2 * math.tan(math.acos(math.clamp(d1:Dot(d2), -1, 1)) / 2)
	end
	for i = 1, #pts - 1 do
		local a, c = pts[i], pts[i + 1]
		local dir = (c - a).Unit
		local a2 = a + dir * (if i > 1 then trims[i] else -1.5)
		local c2 = c - dir * (if i < #pts - 1 then trims[i + 1] else -1.5)
		Kit.part(
			paths,
			`Path{i}`,
			Vector3.new(w, 0.3, (c2 - a2).Magnitude),
			CFrame.lookAt((a2 + c2) / 2, c2) + Vector3.new(0, Biome.PATH_TOP - 0.15, 0),
			PAVING,
			{ material = M.Cobblestone }
		):SetAttribute("Walkway", "path")
	end
	for i = 2, #pts - 1 do
		local p = pts[i]
		local d1 = (p - pts[i - 1]).Unit
		local d2 = (pts[i + 1] - p).Unit
		if d1:Cross(d2).Magnitude > 1e-3 then
			local t = trims[i]
			local inSide = if d1:Cross(d2).Y > 0 then 1 else -1
			local n1 = up:Cross(d1) * inSide
			local n2 = up:Cross(d2) * inSide
			local o1 = p - d1 * t - n1 * (w / 2)
			local o2 = p + d2 * t - n2 * (w / 2)
			for k, spec in { { o = o1, y = n1, z = -d1 }, { o = o2, y = n2, z = d2 } } do
				local x = spec.y:Cross(spec.z)
				local centre = spec.o + spec.y * (w / 2) - spec.z * t
				local joint = Instance.new("WedgePart")
				joint.Name = `Joint{i}_{k}`
				joint.Anchored = true
				joint.Size = Vector3.new(0.3, w, 2 * t)
				joint.CFrame = CFrame.fromMatrix(centre + Vector3.new(0, Biome.PATH_TOP - 0.15, 0), x, spec.y, spec.z)
				joint.Color = PAVING
				joint.Material = M.Cobblestone
				joint:SetAttribute("Walkway", "path")
				joint.Parent = paths
			end
		end
	end
	return pts
end

-- The court's frame: centred on the court, its -Z axis towards the tree.
function Heartwood.courtFrame(): CFrame
	local c = HL.COURT.centre
	return CFrame.lookAt(c, Vector3.new(HL.TREE.X, 0, HL.TREE.Z))
end

local function buildCourt(m: Instance)
	local f = Kit.folder(m, Heartwood.COURT_NAME)
	f:SetAttribute("Architectural", "court")
	local cf = Heartwood.courtFrame()
	local s = Heartwood.COURT_SIZE
	local top = Heartwood.COURT_TOP
	local function paved(p: BasePart)
		p:SetAttribute("Walkway", "court")
		p:SetAttribute("Architectural", "court")
	end
	paved(
		Kit.part(
			f,
			"Plaza",
			Vector3.new(s, 0.6, s),
			cf + Vector3.new(0, top - 0.3, 0),
			COURT,
			{ material = M.Cobblestone }
		)
	)
	-- Studio QA of build 60 (B2: from above the court read as a plain dark slab): flagstones in courses of
	-- uneven depth, each course's stones of uneven length with staggered joints, in close tones of worn
	-- sandstone, the plaza's cobble showing in the gaps between; the middle (COURT_FLAGS.clear square: the
	-- Great Ice's spot, the cracks' split) stays the plaza's own paving. Each stone 0.03-0.055 proud.
	local F = Heartwood.COURT_FLAGS
	local frng = Random.new(F.seed)
	local half, gap, hc = s / 2 - F.gap, F.gap, F.clear / 2
	local flagCount = 0
	local z = -half
	while z < half - 1 do
		local depth = math.min(F.depth[1] + frng:NextNumber() * (F.depth[2] - F.depth[1]), half - z)
		if half - (z + depth) < F.depth[1] * 0.6 then
			depth = half - z
		end
		local x = -half + frng:NextNumber() * F.length[1] * 0.8 - (if flagCount % 2 == 0 then 0 else 2)
		x = math.max(x, -half)
		local runs: { { number } } = {}
		if x > -half + 1 then
			table.insert(runs, { -half, x - gap })
		end
		while x < half - 0.5 do
			local len = F.length[1] + frng:NextNumber() * (F.length[2] - F.length[1])
			local x1 = math.min(x + len, half)
			if half - x1 < F.length[1] * 0.5 then
				x1 = half
			end
			table.insert(runs, { x, x1 })
			x = x1 + gap
		end
		local z1 = z + depth
		for _, r in runs do
			-- (the middle's square cut out of any stone across it)
			local pieces = { r }
			if z < hc and z1 > -hc and r[1] < hc and r[2] > -hc then
				pieces = {}
				if -hc - gap - r[1] >= 1.2 then
					table.insert(pieces, { r[1], -hc - gap })
				end
				if r[2] - (hc + gap) >= 1.2 then
					table.insert(pieces, { hc + gap, r[2] })
				end
				-- (the parts of the course before and behind the square)
				if -hc - gap - z >= 1.2 then
					table.insert(pieces, { math.max(r[1], -hc - gap), math.min(r[2], hc + gap), z, -hc - gap })
				end
				if z1 - (hc + gap) >= 1.2 then
					table.insert(pieces, { math.max(r[1], -hc - gap), math.min(r[2], hc + gap), hc + gap, z1 })
				end
			end
			for _, pc in pieces do
				local za, zb = pc[3] or z, pc[4] or z1
				if pc[2] - pc[1] >= 1.2 and zb - za >= 1.2 then
					flagCount += 1
					local up = 0.03 + frng:NextNumber() * (F.lift - 0.035)
					paved(
						Kit.part(
							f,
							`Flag{flagCount}`,
							Vector3.new(pc[2] - pc[1], 0.3, zb - za),
							cf * CFrame.new((pc[1] + pc[2]) / 2, 0, (za + zb) / 2) + Vector3.new(0, top + up - 0.15, 0),
							F.tones[frng:NextInteger(1, #F.tones)],
							{ material = M.Sandstone }
						)
					)
				end
			end
		end
		z = z1 + gap
	end
	f:SetAttribute("Flags", flagCount)
	-- Studio review of build 54 (A8): the darker band inside the plaza's edge and its inner square (0.03-0.04
	-- steps in a near-identical tone) read as a thin seam line across the cobble, and the gold inlay square
	-- where the Great Ice stands read as a flat neon decal. The plaza is one paved part; the Great Ice's spot
	-- is marked by the star's light breaking through the paving: irregular cracks from a short split by the
	-- middle, uneven in bearing, length and width, glowing amber Neon near the middle and gold tips further
	-- out (COURT_CRACKS). Each piece stands 0.03-0.09 proud of the flagstones' highest (COURT_FLAGS.lift) at
	-- its own height (no two that meet share a top or bottom within CoplanarLint.EPS), down into the stones.
	for k, c in Heartwood.COURT_CRACKS do
		local a, b = Vector3.new(c[1], 0, c[2]), Vector3.new(c[3], 0, c[4])
		local w, up = c[5], c[6]
		local len = (b - a).Magnitude + w * 0.6
		local part = Kit.part(
			f,
			`Crack{k}`,
			Vector3.new(w, 0.14, len),
			cf * CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, top + up + Heartwood.COURT_FLAGS.lift - 0.07, 0),
			COURT_CRACK[c[7]],
			{ material = if c[7] < 3 then M.Neon else M.SmoothPlastic, castShadow = false }
		)
		paved(part)
		if k == 1 then
			light(part, "CourtLight", 26, 0.8)
		end
	end
end

-- ---------------------------------------------------------------------------------------------------
-- Ground, backdrop

local function patch(
	folder: Instance,
	name: string,
	at: Vector3,
	base: number,
	tones: { Color3 },
	seed: number,
	top: number
): number
	local rects, reach = Biome.patchCells(base, seed)
	local yaw = (seed % 997) / 997 * math.pi / 2
	local frame = CFrame.new(at.X, top - 0.1, at.Z) * CFrame.Angles(0, yaw, 0)
	for k, rc in rects do
		local p = Kit.part(
			folder,
			`{name}_{k}`,
			Vector3.new(rc.x1 - rc.x0, 0.2, rc.z1 - rc.z0),
			frame * CFrame.new((rc.x0 + rc.x1) / 2, 0, (rc.z0 + rc.z1) / 2),
			tones[math.clamp(rc.tone, 1, #tones)],
			{ material = M.Snow, castShadow = false }
		)
		p.MaterialVariant = Hallow.GROUND_VARIANT
		p:SetAttribute("Tone", rc.tone)
	end
	return reach
end

-- (Studio QA 2026-12-09 D07/D08: fourteen, not nine; owner 2026-12-09, the infection: 26, golds near the
-- tree and amber clumps farther out, so the gold ground has value)
Heartwood.BLOOM_PATCHES = 26
Heartwood.AMBER_TONES = { hex("#F3BE55"), hex("#E6A43A"), hex("#D98F2C") }
local function buildGround(m: Instance, rng: Rng, blocked: (Vector3, number) -> boolean)
	local ground = Kit.folder(m, "Ground")
	local f = HL.FACES
	local t = HL.WALL_THICK
	local x0, x1 = f.minX - t, f.maxX + t
	local z0, z1 = f.minZ - t, HL.GATE_Z
	local base = Kit.part(
		ground,
		"Base",
		Vector3.new(x1 - x0, 8, z1 - z0),
		CFrame.new((x0 + x1) / 2, -4, (z0 + z1) / 2),
		GROUND,
		{ material = M.Snow }
	)
	base.MaterialVariant = Hallow.GROUND_VARIANT
	-- the land beyond the walls (under the backdrop), below the floor
	local outer = Kit.part(
		ground,
		"Outer",
		Vector3.new(1640, 2, 520),
		CFrame.new(HL.CENTRE.X, -1.3, HL.GATE_Z - 260),
		shade(GROUND, 0.94),
		{ material = M.Snow, collide = false, query = false }
	)
	outer.MaterialVariant = Hallow.GROUND_VARIANT
	-- toned patches: moss in the pockets, gold near the tree, pearl farther out (none on the path, the
	-- court, the roots or another patch)
	local patches = Kit.folder(ground, "Patches")
	local placed: { { p: Vector3, r: number } } = {}
	local function free(p: Vector3, r: number): boolean
		for _, q in placed do
			if flatDist(p, q.p) < r + q.r + 2 then
				return false
			end
		end
		return true
	end
	for k, pk in Heartwood.POCKETS do
		local p = pk.c + Vector3.new((rng:NextNumber() - 0.5) * 8, 0, (rng:NextNumber() - 0.5) * 8)
		local r = patch(patches, `Moss{k}`, p, pk.r * 0.75, Heartwood.AMBER_TONES, 4100 + k * 17, 0.03)
		table.insert(placed, { p = p, r = r })
	end
	local gold = Hallow.GROUND_TONES.hallowed
	-- (owner 2026-12-09, the infection: no pale snow left; deep amber clumps farther out for value)
	local amber = Heartwood.AMBER_TONES
	local n = 0
	-- Studio QA 2026-12-09 (D07/D08: bare snow in the mid and far ground): fourteen, not nine
	for _ = 1, 240 do
		if n >= Heartwood.BLOOM_PATCHES then
			break
		end
		local p = Vector3.new(
			lerp(f.minX + 26, f.maxX - 26, rng:NextNumber()),
			0,
			lerp(f.minZ + 26, f.maxZ - 26, rng:NextNumber())
		)
		local size = 13 + rng:NextNumber() * 11
		local r = size * 0.75
		if free(p, r) and not blocked(p, r) then
			n += 1
			local near = flatDist(p, HL.TREE) < 120
			local reach =
				patch(patches, `Bloom{n}`, p, size, if near or n % 3 == 0 then gold else amber, 4300 + n * 31, 0.03)
			table.insert(placed, { p = p, r = reach })
		end
	end
end

local function buildBackdrop(m: Instance, rng: Rng, b: Biomes.Biome)
	local f = Kit.folder(m, "Backdrop")
	local faces = HL.FACES
	local t = HL.WALL_THICK
	local x0, x1 = faces.minX - t, faces.maxX + t
	local zFar = faces.minZ - t
	-- the ridge: overlapping stepped rock masses straight behind the far wall, closing the view
	local x = x0 - 70
	local k = 0
	local prevH = 0
	while x < x1 + 70 do
		k += 1
		local w = 62 + rng:NextNumber() * 40
		local h = 46 + rng:NextNumber() * 34
		if math.abs(h - prevH) < 6 then
			h += 8
		end
		prevH = h
		local d = 36 + rng:NextNumber() * 18
		local zc = zFar - Bounds.BACKDROP_GAP - 8 - d / 2 - rng:NextNumber() * 14
		local yaw = (rng:NextNumber() - 0.5) * 0.18
		Kit.part(
			f,
			`Ridge{k}`,
			Vector3.new(w, h, d),
			CFrame.new(x + w / 2, h / 2 - 2, zc) * CFrame.Angles(0, yaw, 0),
			shade(RIDGE, 0.94 + rng:NextNumber() * 0.1),
			{ material = M.Rock }
		)
		local sw, sd = w * (0.55 + rng:NextNumber() * 0.2), d * (0.6 + rng:NextNumber() * 0.2)
		local sh = 9 + rng:NextNumber() * 12
		local sx = x + w / 2 + (rng:NextNumber() - 0.5) * (w - sw) * 0.6
		local sz = zc - (d - sd) * 0.3
		local syaw = yaw + (rng:NextNumber() - 0.5) * 0.3
		Kit.part(
			f,
			`Ridge{k}Step`,
			Vector3.new(sw, sh, sd),
			CFrame.new(sx, h - 2 + sh / 2 - 0.5, sz) * CFrame.Angles(0, syaw, 0),
			shade(RIDGE, 1.04),
			{ material = M.Rock }
		)
		Kit.part(
			f,
			`Ridge{k}Snow`,
			Vector3.new(sw + 1.2, 1.4, sd + 1.2),
			CFrame.new(sx, h - 2 + sh - 0.5 + 0.5, sz) * CFrame.Angles(0, syaw, 0),
			GROUND,
			{ material = M.Snow }
		)
		x += w * (0.72 + rng:NextNumber() * 0.12)
	end
	-- crags along both sides (world/Scenery's backdrop pieces, pushed out of every walled footprint)
	local zTop = HL.GATE_Z
	Scenery.backdropAlong(f, "crags", b, {
		{
			from = Vector3.new(x0, 0, zTop),
			dir = Vector3.new(0, 0, -1),
			out = Vector3.new(-1, 0, 0),
			len = zTop - zFar,
		},
		{
			from = Vector3.new(x1, 0, zTop),
			dir = Vector3.new(0, 0, -1),
			out = Vector3.new(1, 0, 0),
			len = zTop - zFar,
		},
	}, rng)
end

-- ---------------------------------------------------------------------------------------------------
-- Decor: two surviving pockets of the old frozen woodland and a few bloom clumps

-- ---------------------------------------------------------------------------------------------------
-- The grove round the tree (owner 2026-12-09: "there must be some decorations around it so the zone
-- doesn't feel empty"; Studio QA 2026-12-09, D07/D08 FAIL: eight small clumps far apart beside the 640-stud
-- tree left wide bare snow). Scaled to the tree: young radiant trees 40-90 studs tall (the great tree in
-- small), big crystal outcrops, boulder fields, thickets (juniper, crystal sprouts, snowdrops, light
-- lilies), fallen giant leaves and the keeper's ruined shrine. Each clump is of uneven size, the trees in
-- pairs and singles at uneven bearings and distances, with clearings between (no ring round the trunk).
-- The tree's surface roots (buildRunners) snake through the wedges and lift the ground beside them
-- (buildMounds). Nothing stands on a root or a runner, the trunk, the court, the path, the gate or the view
-- from the gate to the trunk, and every part stays inside the field's keep-out round the tree
-- (GROVE_OUTER), so the 16 inner blocks keep every clearing they had.

-- One clump: its hero somewhere in the ring `r` (studs from the trunk's centre) between the bearings `az`
-- (degrees, measured round from the court's direction as the roots are), and its companions round it
-- ({ kind, scale } each). Hero kinds: "radiantTree" (scale = height), "outcrop" (scale = height),
-- "fallenLeaf" (scale = length), "boulders" (scale = how many), or a Scenery kind.
export type GroveClump = { az: { number }, r: { number }, hero: { any }, with: { { any } } }
Heartwood.GROVE = {
	-- the court's bay, on the court's + side: a radiant tree over a thicket, an outcrop nearer the trunk
	{
		az = { 24, 40 },
		r = { 82, 98 },
		hero = { "radiantTree", 58 },
		with = { { "crystalBloom", 2.2 }, { "crystalSprout", 2.2 }, { "snowdrop", 1.6 }, { "boulder", 2.2 } },
	},
	{ az = { 26, 40 }, r = { 64, 76 }, hero = { "outcrop", 22 }, with = { { "snowdrop", 1.7 } } },
	-- the bays between the buttresses (owner 2026-12-09: deep bays, good spots for decor), round from the
	-- court's + side
	{
		az = { 66, 90 },
		r = { 82, 96 },
		hero = { "radiantTree", 84 },
		with = { { "crystalSprout", 2 }, { "lightLily", 1.6 } },
	},
	{ az = { 70, 88 }, r = { 98, 108 }, hero = { "radiantTree", 44 }, with = { { "crystalSprout", 1.6 } } },
	{ az = { 118, 146 }, r = { 84, 96 }, hero = { "fallenLeaf", 40 }, with = { { "crystalSprout", 2 } } },
	{ az = { 120, 144 }, r = { 100, 112 }, hero = { "boulders", 4 }, with = { { "crystalSprout", 1.7 } } },
	{ az = { 122, 140 }, r = { 66, 78 }, hero = { "outcrop", 24 }, with = { { "crystalSprout", 1.7 } } },
	{
		az = { 168, 196 },
		r = { 80, 94 },
		hero = { "radiantTree", 84 },
		with = { { "boulder", 2.6 }, { "crystalSprout", 1.7 } },
	},
	{
		az = { -58, -44 },
		r = { 76, 92 },
		hero = { "radiantTree", 50 },
		with = { { "snowdrop", 1.5 }, { "crystalSprout", 1.9 } },
	},
	{ az = { 216, 244 }, r = { 96, 112 }, hero = { "boulders", 5 }, with = { { "crystalSprout", 1.8 } } },
	{
		az = { 262, 282 },
		r = { 84, 96 },
		hero = { "radiantTree", 72 },
		with = { { "crystalBloom", 2.1 }, { "boulder", 2.1 } },
	},
	{ az = { 262, 282 }, r = { 68, 78 }, hero = { "radiantTree", 40 }, with = { { "lightLily", 1.5 } } },

	{ az = { 174, 192 }, r = { 64, 78 }, hero = { "outcrop", 18 }, with = { { "crystalSprout", 1.6 } } },
	{ az = { 226, 246 }, r = { 98, 112 }, hero = { "fallenLeaf", 32 }, with = { { "snowdrop", 1.6 } } },
	-- (beside the court on its - side there is no room now: the first buttress and the shrine's bay)
	{
		az = { 164, 200 },
		r = { 98, 112 },
		hero = { "radiantTree", 62 },
		with = { { "crystalBloom", 1.9 }, { "snowdrop", 1.6 }, { "boulder", 2 } },
	},
	-- the old woodland's saplings (placed after the radiant trees, before the rest: wide bearings)
	{ az = { 60, 200 }, r = { 72, 112 }, hero = { "willow", 2 }, with = { { "snowdrop", 1.5 } } },
	{ az = { 200, 340 }, r = { 72, 112 }, hero = { "fir", 2.4 }, with = { { "boulder", 1.8 } } },
	{ az = { 60, 240 }, r = { 72, 112 }, hero = { "rowan", 2.2 }, with = { { "crystalSprout", 1.6 } } },
} :: { GroveClump }
-- no part of the grove past the field's keep-out round the tree (HeartwoodLayout.FIELD_KEEP_OUT): the
-- 16 inner blocks keep every clearing they had
Heartwood.GROVE_OUTER = HL.ROOT_REACH + 8
-- a crown CROWN_CLEAR or more studs up (over the tallest block, which stands under 20) may reach CROWN_OVER
-- past it: the field keeps its clearings under it (2026-12-09, the radiant trees found no room once the
-- long roots crossed the grove's ring)
Heartwood.CROWN_CLEAR = 24
Heartwood.CROWN_OVER = 18
Heartwood.TRUNK_KEEP = 62 -- studs from the trunk's centre that stay clear (its base's corners are 57 out)
-- the shrine's place: degrees from the court's direction (round as the buttresses count) and studs out
-- (owner 2026-12-09: in a bay between two buttresses; then, "if you make secrets, hide them properly": the
-- bay between the 5th and the 6th, tall fins on the far side of the tree from the court and the walk,
-- its mouth away from them)
Heartwood.SHRINE_AT = { az = 231, r = 76 }
Heartwood.SHRINE_TURN = 36
-- the curtain across its bay's mouth: SHRINE_CURTAIN studs in front of its spot, the way in SHRINE_WAY wide
-- beside one fin, then the pieces (their near sides `dz` past the line), packed to the other fin
Heartwood.SHRINE_CURTAIN = 17
Heartwood.SHRINE_WAY = 8
-- the root knee round the shrine (in the shrine's own studs, x to its right, z to its front; its plinth is
-- 15 by 12, its kerb and steps lead out from x -2): from the far fin's flank (searched from `from` across
-- the bay, out to `reach`), by `mid` beside the plinth and `front` before its corner and `toe` past the
-- steps, on across the bay to `wing` and down into the snow there; each block `w` wide and `top` high (the
-- last a wedge down). Studio B69 (A3): the knee dived at `toe`, so from the bay's way in along the near
-- fin a straight corridor saw the bell from 144 studs out (4.4 % of the ground round it); its wing now
-- screens that corridor. The shorter wing leaves room for the path around the widened fin.
Heartwood.SHRINE_KNEE = {
	from = { -10, -3 },
	reach = 30,
	mid = { -11, 5 },
	front = { -7.5, 10.6 },
	toe = { -4.2, 11 },
	wing = { 4.8, 19 },
	w = { 4.6, 4.2, 4, 3.8 },
	-- A running jump from the cap nearest the widened sixth fin must fall short of its lip.
	top = { 5.8, 5.3, 5.3, 5.0 },
}
Heartwood.SHRINE_PIECES = {
	{ kind = "outcrop", sc = 21, dz = 1.5 },
	{ kind = "fir", sc = 2.3, dz = 2.6 },
	{ kind = "boulder", sc = 2.6, dz = 0 },
	{ kind = "boulder", sc = 2.2, dz = 0.8 },
	{ kind = "outcrop", sc = 17, dz = 2.2 },
}
Heartwood.SHRINE_KEEP = 14 -- studs round the shrine's spot that the roots wind round (its plinth and steps)
-- studs round the shrine's spot no other grove piece's foot reaches (its plinth's corners are 9.6 out:
-- 4 clear round them; owner 2026-12-09: a radiant tree's foot clipped its plinth)
Heartwood.SHRINE_CLEAR = 13.6
-- The shrine's spot: SHRINE_AT (degrees from the court's bearing round the tree, studs from the tree).
function Heartwood.shrineSpot(): Vector3
	local courtDir = flat(HL.COURT.centre - HL.TREE).Unit
	local a = math.atan2(courtDir.Z, courtDir.X) + math.rad(Heartwood.SHRINE_AT.az)
	return HL.TREE + Vector3.new(math.cos(a), 0, math.sin(a)) * Heartwood.SHRINE_AT.r
end

-- A young radiant tree (owner 2026-12-09: mid-size trees scaled to the giant): the great tree in small.
-- A twisting trunk of three faceted segments with a glowing seam, three limbs at uneven bearings and
-- heights, a gold pad of crossing leaf plates on each limb and one on top (amber undersides on two),
-- a hanging crystal and a flared foot. `h` is its height in studs. The trunk collides, the crown does not.
local function radiantTree(parent: Instance, name: string, pos: Vector3, yaw: number, h: number, rng: Rng): Model
	local m = Kit.model(parent, name)
	local around: { Box } = {}
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local solid: Kit.Props = { material = M.SmoothPlastic }
	local still: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }
	local trunkH = 0.56 * h
	local n = 3
	local segH = (trunkH + 0.8 + (n - 1) * 0.5) / n -- each segment sinks 0.5 into the one below
	local y = -0.8
	local turn = 0
	for k = 1, n do
		local w = lerp(0.11 * h, 0.065 * h, (k - 1) / (n - 1))
		turn += math.rad(9 + rng:NextNumber() * 9)
		local drift = Vector3.new(math.sin(k * 1.3) * 0.012 * h, 0, math.cos(k * 0.8) * 0.01 * h)
		local main = upright(
			around,
			m,
			`Trunk{k}`,
			Vector3.new(w, segH, w * 0.92),
			cf * CFrame.new(drift + Vector3.new(0, y + segH / 2, 0)) * CFrame.Angles(0, turn, 0),
			if k % 2 == 0 then BARK_LIGHT else BARK,
			solid
		)
		if k < n then
			upright(
				around,
				m,
				`Trunk{k}Facet`,
				Vector3.new(w * 0.84, segH - 0.25, w * 0.84),
				main.CFrame * CFrame.new(0, -0.3, 0) * CFrame.Angles(0, math.rad(45), 0),
				BARK_DARK,
				solid
			)
		end
		if k == 2 then
			local seam = Kit.part(
				m,
				"Seam",
				Vector3.new(0.06, segH * 0.7, 0.55),
				main.CFrame
					* CFrame.new(
						w / 2 - 0.018,
						(rng:NextNumber() - 0.5) * segH * 0.2,
						(rng:NextNumber() - 0.5) * w * 0.3
					),
				SEAM,
				{ material = M.Neon, collide = false, query = false, castShadow = false }
			)
			seam:SetAttribute("LogicOk", "material: a thin glowing seam in a radiant tree's bark")
		end
		y += segH - 0.5
	end
	y += 0.5
	local top = cf * Vector3.new(0, y, 0)
	-- the flared foot: four root flares sloping down off the trunk into the snow at uneven bearings and
	-- sizes (Studio QA of build 60, B5: the square foot block under the trunk read as a crate)
	local base = rng:NextNumber() * math.pi * 2
	for k = 1, 4 do
		local az = base + (k - 1) * math.pi / 2 + math.rad(rng:NextNumber() * 24 - 12)
		local sz = 0.85 + rng:NextNumber() * 0.3
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local r0, r1 = 0.02 * h, 0.055 * h + 0.07 * h * sz
		local fh = 0.075 * h * sz
		local mid = out * ((r0 + r1) / 2) + Vector3.new(0, fh / 2 - 0.3, 0)
		Kit.wedge(
			m,
			`Flare{k}`,
			Vector3.new(0.045 * h * sz, fh, r1 - r0),
			cf * CFrame.lookAt(mid, mid + out),
			if k % 2 == 0 then BARK else BARK_DARK
		)
	end
	-- pads: two crossing plates and a smaller one on top (an amber underside on the first two)
	local padCount = 0
	local function pad(at: Vector3, sz: number, under: boolean): Part
		padCount += 1
		local k = padCount
		local t = 0.055 * h
		local pt = rng:NextNumber() * math.pi
		local a = upright(
			around,
			m,
			`Pad{k}A`,
			Vector3.new(sz, t, sz * 0.78),
			CFrame.new(at + Vector3.new(0, t / 2 - 0.3, 0)) * CFrame.Angles(0, pt, 0),
			LEAF[1 + k % 3],
			still
		)
		upright(
			around,
			m,
			`Pad{k}B`,
			Vector3.new(sz * 0.8, t * 0.82, sz * 0.94),
			CFrame.new(
				at
					+ Vector3.new(
						(rng:NextNumber() - 0.5) * sz * 0.16,
						t * 0.41 - 0.2,
						(rng:NextNumber() - 0.5) * sz * 0.16
					)
			) * CFrame.Angles(0, pt + 0.5 + rng:NextNumber() * 0.4, 0),
			LEAF[1 + (k + 1) % 3],
			still
		)
		local ct = t * 0.62
		-- (reaching `sink` down into the first plate: still on it when `upright` lifts it, up to 1.4)
		local sink = math.min(1.5, t - 0.4)
		upright(
			around,
			m,
			`Pad{k}C`,
			Vector3.new(sz * 0.52, ct + sink, sz * 0.46),
			CFrame.new(
				at
					+ Vector3.new(
						(rng:NextNumber() - 0.5) * sz * 0.12,
						t - 0.5 - sink + (ct + sink) / 2,
						(rng:NextNumber() - 0.5) * sz * 0.12
					)
			) * CFrame.Angles(0, pt + rng:NextNumber(), 0),
			if k % 2 == 0 then PEARL else LEAF[1 + (k + 2) % 3],
			still
		)
		if under then
			local ut = t * 0.4
			upright(
				around,
				m,
				`Pad{k}U`,
				Vector3.new(sz * 0.6, ut, sz * 0.48),
				CFrame.new(Vector3.new(a.Position.X, a.Position.Y - t / 2 + 0.2 - ut / 2, a.Position.Z))
					* CFrame.Angles(0, pt + 0.3, 0),
				LEAF_UNDER[1 + k % 2],
				still
			)
		end
		return a
	end
	-- three limbs at uneven bearings and heights, bending out and up, each under a pad
	local az0 = rng:NextNumber() * math.pi * 2
	local hangFrom: Part? = nil
	for i = 1, 3 do
		local az = az0 + (i - 1) * math.rad(112 + rng:NextNumber() * 26)
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local sy = trunkH * (0.78 + i * 0.07 + rng:NextNumber() * 0.05)
		local s = Vector3.new(top.X, pos.Y + sy, top.Z)
		local reach = h * (0.11 + rng:NextNumber() * 0.04)
		local e = s + out * reach + Vector3.new(0, h * (0.1 + rng:NextNumber() * 0.05), 0)
		local w = 0.04 * h
		beam(m, `Limb{i}`, s - out * w * 0.4, e, w, w * 0.88, rng:NextNumber() * math.pi, BARK, still)
		local p = pad(e + Vector3.new(0, 0.3, 0), h * (0.2 + rng:NextNumber() * 0.05), i <= 2)
		if i == 1 then
			hangFrom = p
		end
	end
	-- the leader's pad on top
	beam(
		m,
		"Leader",
		top - Vector3.new(0, 0.6, 0),
		top + Vector3.new(0, 0.28 * h, 0),
		0.055 * h,
		0.05 * h,
		0.3,
		BARK_LIGHT,
		still
	)
	pad(top + Vector3.new(0, 0.28 * h, 0), h * 0.24, false)
	-- a crystal hanging under the first limb's pad
	if hangFrom then
		local p = hangFrom :: Part
		local len = 0.12 * h
		local wq = 0.045 * h
		local corner = p.CFrame:PointToWorldSpace(Vector3.new(p.Size.X * 0.3, -p.Size.Y / 2, p.Size.Z * 0.25))
		Kit.part(
			m,
			"Crystal",
			Vector3.new(wq, len, wq),
			CFrame.new(corner + Vector3.new(0, 0.4 - len / 2, 0)) * CFrame.Angles(0, math.rad(45), 0),
			CRYSTAL[1 + rng:NextInteger(0, 2)],
			{
				material = M.SmoothPlastic,
				transparency = 0.12,
				reflectance = 0.12,
				collide = false,
				query = false,
				castShadow = false,
			}
		)
	end
	return Props.finish(m, pos, yaw, "RadiantTree")
end

-- A big crystal outcrop: broken rock blocks with tall square prisms bursting out of them at uneven
-- leans, each prism with a turned tip; the tallest in gold. `h` is the tallest prism's height.
local function crystalOutcrop(parent: Instance, name: string, pos: Vector3, yaw: number, h: number, rng: Rng): Model
	local m = Kit.model(parent, name)
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local rock: Kit.Props = { material = M.Rock }
	local glass: Kit.Props = { material = M.SmoothPlastic, transparency = 0.1, reflectance = 0.15, castShadow = false }
	local s = h / 22
	Kit.part(m, "Rock", Vector3.new(11, 3.2, 8.5) * s, cf * CFrame.new(0, 1.6 * s - 0.9, 0), Hallow.ROCK, rock)
	Kit.part(
		m,
		"Rock2",
		Vector3.new(6.5, 2.6, 5.8) * s,
		cf * CFrame.new(4.2 * s, 1.3 * s - 0.8, -2.4 * s) * CFrame.Angles(0, math.rad(31), 0),
		shade(Hallow.ROCK, 1.1),
		rock
	)
	Kit.part(
		m,
		"Rock3",
		Vector3.new(4.4, 1.8, 4) * s,
		cf * CFrame.new(-4.8 * s, 0.9 * s - 0.7, 2.6 * s) * CFrame.Angles(0, math.rad(57), 0),
		shade(Hallow.ROCK, 0.92),
		rock
	)
	local n = rng:NextInteger(5, 7)
	local a = rng:NextNumber() * math.pi * 2
	for k = 1, n do
		local tall = if k == 1 then h else h * (0.35 + rng:NextNumber() * 0.45)
		local wide = if k == 1 then 3.4 * s else (1.4 + rng:NextNumber() * 1.4) * s
		local r = if k == 1 then 0.6 * s else (1.6 + rng:NextNumber() * 2.6) * s
		a += 1 + rng:NextNumber() * 0.9
		local out = cf:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local lean = math.rad(if k == 1 then 6 else 12 + rng:NextNumber() * 14)
		local dir = (Vector3.yAxis * math.cos(lean) + out * math.sin(lean)).Unit
		-- its lowest corner 1 stud into the ground (PlacementLint allows 1.2)
		local foot = pos + out * r + Vector3.new(0, -1 + 0.71 * wide * math.sin(lean), 0)
		local c = if k == 1 then Hallow.GOLD else Hallow.CRYSTALS[1 + (k % 3)]
		local prism = beam(m, `Prism{k}`, foot, foot + dir * tall, wide, wide, a, c, glass)
		-- the tip: a shorter, narrower block turned 45 degrees through the prism's end
		Kit.part(
			m,
			`Tip{k}`,
			Vector3.new(wide * 0.62, wide * 1.3, wide * 0.62),
			prism.CFrame * CFrame.new(0, tall / 2 + wide * 0.3, 0) * CFrame.Angles(0, math.rad(45), 0),
			shade(c, 1.06),
			glass
		)
	end
	return Props.finish(m, pos, yaw, "CrystalOutcrop")
end

-- A fallen giant leaf (Studio QA 2026-12-09, D01: the fallen pads read as abstract yellow slabs; R2 D04: gold
-- planks with sticks): a thin blocky blade read as a leaf from low angles: a core plate along the midrib,
-- per side a back lobe narrowing into the stem, a wide shoulder and a fore plate converging on the pointed
-- tip, each tilted up at its outer edge (the blade cups), one rim curled up high and the other a little near
-- the tip, a raised tip plate and its point, a thin midrib in a subtle tone, the veins as flat tone bands
-- (not sticks), a stem bent up off the snow in two pieces and a little snow. One gold family, ambering
-- towards the tip. `len` is its length in studs (local -Z runs from the stem to the tip).
local function fallenLeaf(parent: Instance, name: string, pos: Vector3, yaw: number, len: number, rng: Rng): Model
	local m = Kit.model(parent, name)
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local plate: Kit.Props = { material = M.SmoothPlastic }
	local W = len * 0.46
	local t = math.max(0.4, len * 0.012)
	local gold, deep, amber = LEAF[1], LEAF[2], LEAF_UNDER[2]
	local y0 = t / 2 - 0.15 -- the core's centre (0.15 into the snow)
	-- the core along the midrib
	Kit.part(m, "Core", Vector3.new(W * 0.5, t, len * 0.86), cf * CFrame.new(0, y0, 0), gold, plate)
	-- per side: back lobe, shoulder, fore plate (z: centre along the leaf, l: length, w: width, yaw towards
	-- the leaf's line, roll: the outer edge up), a little uneven side to side
	local parts = {
		{ name = "Lobe", z = 0.31, l = 0.2, w = 0.2, yaw = -20, roll = 18, c = gold },
		{ name = "Shoulder", z = 0.04, l = 0.42, w = 0.3, yaw = 4, roll = 22, c = gold },
		{ name = "Fore", z = -0.25, l = 0.3, w = 0.21, yaw = 15, roll = 25, c = deep },
	}
	for _, sd in { 1, -1 } do
		for _, q in parts do
			local w = W * q.w * (0.94 + rng:NextNumber() * 0.12)
			local roll = math.rad(q.roll + rng:NextNumber() * 4)
			local x = sd * (W * 0.25 + w / 2 - 0.5 - math.abs(q.z) * W * 0.25)
			Kit.part(
				m,
				`{q.name}{if sd > 0 then "R" else "L"}`,
				Vector3.new(w, t, len * q.l),
				cf
					* CFrame.new(x, y0 + math.sin(roll) * w * 0.45, len * q.z)
					* CFrame.Angles(0, sd * math.rad(q.yaw), 0)
					* CFrame.Angles(0, 0, sd * roll),
				q.c,
				plate
			)
		end
	end
	-- the curled rims: high along one shoulder, low by the tip on the other side
	local curl = if rng:NextNumber() < 0.5 then 1 else -1
	local rims = {
		{ side = curl, z = 0.02, l = 0.36, ang = 56 + rng:NextNumber() * 8, out = 0.5, c = shade(gold, 0.95) },
		{ side = -curl, z = -0.22, l = 0.2, ang = 42 + rng:NextNumber() * 8, out = 0.38, c = shade(deep, 0.95) },
	}
	for k, r in rims do
		local w = W * 0.1
		local ang = math.rad(r.ang)
		Kit.part(
			m,
			`Rim{k}`,
			Vector3.new(w, t, len * r.l),
			cf
				* CFrame.new(
					r.side * W * r.out,
					y0 + math.sin(math.rad(14)) * W * 0.28 + math.sin(ang) * w * 0.5,
					len * r.z
				)
				* CFrame.Angles(0, r.side * math.rad(if k == 1 then 4 else 15), 0)
				* CFrame.Angles(0, 0, r.side * ang),
			r.c,
			plate
		)
	end
	-- the tip: a narrow plate lifted a little, then its point (a small plate turned 45 degrees)
	Kit.part(
		m,
		"Tip",
		Vector3.new(W * 0.16, t, len * 0.14),
		cf * CFrame.new(0, y0 + 0.12, -len * 0.47) * CFrame.Angles(math.rad(6), 0, 0),
		amber,
		plate
	)
	Kit.part(
		m,
		"Point",
		Vector3.new(W * 0.11, t, W * 0.11),
		cf * CFrame.new(0, y0 + 0.3, -len * 0.54) * CFrame.Angles(0, math.rad(45), 0),
		amber,
		plate
	)
	-- the midrib: a raised ridge a step darker, readable at eye level (Studio QA of build 60, B5: the leaf
	-- read as gold planks)
	Kit.part(
		m,
		"Midrib",
		Vector3.new(W * 0.07, t * 2.2, len * 0.84),
		cf * CFrame.new(0, y0 + t / 2 + t * 1.1 - 0.06, -len * 0.01),
		shade(deep, 0.92),
		plate
	)
	-- the veins: flat tone bands on the core (0.05 proud), forward and out from the midrib
	for v = 1, 6 do
		local side = if v % 2 == 0 then 1 else -1
		local z = len * (0.3 - (v - 1) * 0.11)
		local vl = W * 0.24 * (0.85 + rng:NextNumber() * 0.2)
		local ang = math.rad(40 + rng:NextNumber() * 10)
		Kit.part(
			m,
			`Vein{v}`,
			Vector3.new(W * 0.035, 0.1, vl),
			cf
				* CFrame.new(side * math.sin(ang) * vl / 2, y0 + t / 2 + 0.05 - 0.05, z - math.cos(ang) * vl / 2)
				* CFrame.Angles(0, side * -ang, 0),
			shade(gold, 0.9),
			plate
		)
	end
	-- the stem: out of the leaf's base and bent up off the snow, thinning
	local sw = W * 0.06
	local s1 = len * 0.1
	Kit.part(
		m,
		"Stem1",
		Vector3.new(sw, sw, s1),
		-- (a negative pitch lifts its far, +Z end)
		cf * CFrame.new(0, y0 + sw * 0.3, len * 0.43 + s1 / 2 - 0.4) * CFrame.Angles(-math.rad(8), 0, 0),
		BARK_DARK,
		plate
	)
	local s2 = len * 0.08
	Kit.part(
		m,
		"Stem2",
		Vector3.new(sw * 0.8, sw * 0.8, s2),
		-- (from the first piece's far end, 0.4 back into it, bent up to 26 degrees)
		cf
			* CFrame.new(
				0,
				y0 + sw * 0.3 + math.sin(math.rad(8)) * s1 / 2 + math.sin(math.rad(26)) * (s2 / 2 - 0.4),
				len * 0.43 + s1 / 2 - 0.4 + math.cos(math.rad(8)) * s1 / 2 + math.cos(math.rad(26)) * (s2 / 2 - 0.4)
			)
			* CFrame.Angles(-math.rad(26), 0, 0),
		BARK_DARK,
		plate
	)
	-- a little snow caught on the blade by the midrib (two thin uneven drifts)
	for q, sn in { { x = 0.1, z = 0.18, w = 0.1, l = 0.14 }, { x = -0.08, z = -0.06, w = 0.07, l = 0.09 } } do
		Kit.part(
			m,
			`Snow{q}`,
			Vector3.new(W * sn.w, 0.2, len * sn.l),
			cf * CFrame.new(curl * -W * sn.x, y0 + t / 2 + 0.06, len * sn.z) * CFrame.Angles(0, q * 0.12, 0),
			hex("#F7F4EC"),
			{ material = M.Snow }
		)
	end
	return Props.finish(m, pos, yaw, "FallenLeaf")
end

-- The keeper's ruined shrine by the walk (Studio QA 2026-12-09, D05: plain white blocks, unfinished): a
-- carved stone plinth of two tiers and a top slab, two standing back posts with bases and capitals
-- carrying a lintel with a gold plaque and what is left of a gabled roof (its ridge gilded, snow on it),
-- the front posts broken (one top lying on the snow, a roof piece fallen in front), moss on the plinth,
-- and on the slab the keeper's lantern, two offering dishes (a crystal, three ember fruit) and two candles.
-- Owner 2026-12-09: the Hidden Shrine's secret (sec.shrineBell, prompt "Ring") moved here from the
-- crater's rim: a squared bronze bell hangs on a rope from a wooden yoke between the back posts, over the
-- back of the slab (its centre 2.2 studs over the slab, so the spot has a floor; LogicLint "hidden"). The
-- bell takes the ProximityPrompt (one verb, no object text, 8 studs, line of sight, as world/Secrets puts
-- them); Heartwood.build writes its anchor. Returns the model and the bell.
Heartwood.SHRINE_SECRET = "sec.shrineBell"
-- the shrine is a finished ruin hosting the secret (D05), over world/Secrets' 30-part cap for a secret's own
-- prop: its bell, yoke and rope are 7 of these
Heartwood.SHRINE_PARTS = 48
local function keeperShrine(parent: Instance, name: string, pos: Vector3, yaw: number): (Model, BasePart)
	local m = Kit.model(parent, name)
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local stone: Kit.Props = { material = M.Sandstone }
	local trim: Kit.Props = { material = M.SmoothPlastic }
	local carved, worn, pale = hex("#D8C49A"), hex("#C7AF84"), hex("#E8D8B2")
	local gilt = hex("#E8B84A")
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	-- plinth: tier 1 (sunk), tier 2, the top slab, a kerb in front
	Kit.part(m, "Plinth", Vector3.new(15, 1.7, 12), at(0, 0.35, 0), worn, stone)
	Kit.part(m, "Tier", Vector3.new(11.6, 1.1, 8.8), at(0.2, 1.55, -0.4), carved, stone)
	Kit.part(m, "Slab", Vector3.new(9.6, 0.5, 6.9), at(0.2, 2.3, -0.5), pale, stone)
	Kit.part(m, "Kerb", Vector3.new(6.4, 0.7, 1.9), at(0.4, 0.1, 6.6), carved, stone)
	-- moss on the lower tier (two patches, each a little proud of the stone)
	Kit.part(m, "Moss1", Vector3.new(3.4, 0.2, 2.1), at(-5.2, 1.27, 4.3), Hallow.MOSS[1], { material = M.Grass })
	Kit.part(m, "Moss2", Vector3.new(2.2, 0.2, 1.6), at(6.1, 1.31, -4.6), Hallow.MOSS[2], { material = M.Grass })
	-- the back posts: base, shaft, capital (standing); the front posts broken
	for i, x in { -3.7, 3.9 } do
		local z = -2.8
		Kit.part(m, `Base{i}`, Vector3.new(2.5, 0.7, 2.5), at(x, 2.55, z), carved, stone)
		Kit.part(m, `Post{i}`, Vector3.new(1.7, 8.2, 1.7), at(x, 6.95, z), pale, stone)
		Kit.part(m, `Capital{i}`, Vector3.new(2.6, 0.8, 2.6), at(x, 11.2, z), carved, stone)
	end
	Kit.part(m, "Stump1", Vector3.new(1.7, 3.6, 1.7), at(-3.6, 4.15, 2.1), worn, stone)
	Kit.part(m, "Stump2", Vector3.new(1.7, 1.9, 1.7), at(3.7, 3.3, 2.0), worn, stone)
	-- a carved stone screen between the back posts, from the tier up into the lintel: the bell hangs in
	-- front of it, so the shrine shows its bell only from the front (owner 2026-12-09: "if you make
	-- secrets, hide them properly")
	Kit.part(m, "Screen", Vector3.new(9, 9.75, 0.8), at(0.1, 6.875, -3.6), carved, stone)
	-- the lintel on the capitals, its gold plaque (carved, no lettering) on the front face
	Kit.part(m, "Lintel", Vector3.new(10.4, 1.2, 1.6), at(0.1, 12.15, -2.8), carved, stone)
	Kit.part(m, "Plaque", Vector3.new(3.2, 0.7, 0.15), at(0.1, 12.12, -1.94), gilt, trim)
	-- the roof: two pitches meeting over the lintel (the front one broken short), a gilded ridge, snow
	local pitch = math.rad(24)
	Kit.part(
		m,
		"RoofBack",
		Vector3.new(11.6, 0.6, 5.2),
		at(0.1, 12.55, -4.95) * CFrame.Angles(-pitch, 0, 0),
		worn,
		stone
	)
	Kit.part(
		m,
		"RoofFront",
		Vector3.new(11.6, 0.6, 3.2),
		at(0.1, 12.95, -1.45) * CFrame.Angles(pitch, 0, 0),
		worn,
		stone
	)
	Kit.part(m, "Ridge", Vector3.new(12.2, 0.7, 0.9), at(0.1, 13.55, -2.8), gilt, trim)
	Kit.part(
		m,
		"RoofSnow",
		Vector3.new(10.4, 0.25, 3.6),
		at(0.3, 12.55 + 0.42, -5.15) * CFrame.Angles(-pitch, 0, 0),
		hex("#F6F3EC"),
		{ material = M.Snow }
	)
	-- a few worn stones set flush in the snow in front of the kerb, the way up to it (owner 2026-12-09: no
	-- stray pieces round it; the fallen roof piece and the broken post's top read as planks)
	local steps =
		{ { 0.7, 9.3, 2.7, 2.1, 0.14, 0.2 }, { -0.6, 11.9, 2.2, 1.8, 0.11, -0.25 }, { 0.9, 14.6, 2.9, 2.3, 0.17, 0.4 } }
	for k, st in steps do
		Kit.part(
			m,
			`Step{k}`,
			Vector3.new(st[3], 0.4, st[4]),
			at(st[1], st[5] - 0.2, st[2]) * CFrame.Angles(0, st[6], 0),
			if k == 2 then carved else worn,
			stone
		)
	end
	-- offerings on the slab: a dish with a crystal, a dish of ember fruit, two candles
	Kit.part(m, "Dish1", Vector3.new(2.1, 0.4, 2.1), at(-2.6, 2.73, 0.9), gilt, trim)
	Kit.part(
		m,
		"Gem",
		Vector3.new(0.8, 1.3, 0.8),
		at(-2.6, 3.43, 0.9) * CFrame.Angles(0, math.rad(45), 0),
		CRYSTAL[2],
		{ material = M.SmoothPlastic, transparency = 0.1, reflectance = 0.15 }
	)
	Kit.part(m, "Dish2", Vector3.new(2.3, 0.4, 1.9), at(2.9, 2.75, 1.1) * CFrame.Angles(0, 0.3, 0), gilt, trim)
	for f, o in { Vector3.new(-0.45, 0, -0.2), Vector3.new(0.5, 0.02, 0.1), Vector3.new(0.02, 0.55, -0.05) } do
		Kit.part(
			m,
			`Fruit{f}`,
			Vector3.new(0.75, 0.75, 0.75),
			at(2.9, 3.25, 1.1) * CFrame.Angles(0, 0.3, 0) * CFrame.new(o) * CFrame.Angles(0, f * 0.5, 0),
			Hallow.BERRY,
			trim
		)
	end
	for c, x in { -0.9, 1.1 } do
		Kit.part(m, `Candle{c}`, Vector3.new(0.45, 1 + c * 0.25, 0.45), at(x, 2.98 + c * 0.125, 2.2), pale, trim)
		local flame = Kit.part(
			m,
			`Flame{c}`,
			Vector3.new(0.28, 0.42, 0.28),
			at(x, 3.67 + c * 0.25, 2.2),
			hex("#FFD36B"),
			{ material = M.Neon, collide = false, query = false, castShadow = false }
		)
		flame:SetAttribute("LogicOk", "material: a candle flame")
	end
	-- the keeper's lantern on the slab, beside the bell
	local lx, lz = -1.4, -1.05
	Kit.part(m, "LampBase", Vector3.new(1.7, 0.4, 1.7), at(lx, 2.73, lz), BARK_DARK, trim)
	Kit.part(
		m,
		"LampCore",
		Vector3.new(1.1, 1.3, 1.1),
		at(lx, 3.55, lz),
		GLOW,
		{ material = M.Neon, castShadow = false }
	)
	Kit.part(m, "LampRoof", Vector3.new(2.1, 0.4, 2.1), at(lx, 4.38, lz), BARK_DARK, trim)
	Kit.part(
		m,
		"LampFinial",
		Vector3.new(1.2, 0.4, 1.2),
		at(lx, 4.75, lz) * CFrame.Angles(0, math.rad(45), 0),
		BARK_DARK,
		trim
	)
	-- the bell: a yoke between the back posts (0.05 into each), a rope, then crown, shoulder, waist and lip
	-- (each a little narrower than the one under it) and the clapper under the lip. It hangs free (no
	-- collision: a player on the slab is not caught on it).
	local bronze, brass = hex("#B8862E"), hex("#D9A23A")
	local hung: Kit.Props = { material = M.SmoothPlastic, reflectance = 0.18, collide = false }
	local bx, bz = 0.7, -2.6
	Kit.part(m, "Yoke", Vector3.new(6, 0.6, 0.8), at(0.1, 8.4, -2.8), BARK_DARK, trim)
	Kit.part(
		m,
		"BellRope",
		Vector3.new(0.2, 1.95, 0.2),
		at(bx, 7.18, bz),
		hex("#C9B48A"),
		{ material = M.SmoothPlastic, collide = false }
	)
	Kit.part(m, "BellCrown", Vector3.new(0.6, 0.4, 0.6), at(bx, 6.05, bz), bronze, hung)
	Kit.part(m, "BellShoulder", Vector3.new(1.15, 0.6, 1.15), at(bx, 5.6, bz), bronze, hung)
	local bell = Kit.part(m, "Bell", Vector3.new(1.6, 1.25, 1.6), at(bx, 4.7, bz), brass, hung)
	Kit.part(m, "BellLip", Vector3.new(2, 0.35, 2), at(bx, 3.95, bz), bronze, hung)
	Kit.part(m, "Clapper", Vector3.new(0.45, 0.55, 0.45), at(bx, 3.6, bz), BARK_DARK, hung)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Ring"
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Secrets.PROMPT_DISTANCE
	prompt.RequiresLineOfSight = true
	prompt.Parent = bell
	-- The widened fin is one running jump from the decorative roof. Leave the
	-- pillars, plinth and screen solid, but give the overhead trim no footholds.
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and p.Position.Y > pos.Y + 7 then
			p.CanCollide = false
		end
	end
	return Props.finish(m, pos, yaw, "KeeperShrine"), bell
end

-- Every piece of the grove keeps clear of these (studs from their centre lines, set by buildRunners).
export type KeepLine = { a: Vector3, b: Vector3, half: number, chain: number? }
export type KeepDisc = { c: Vector3, r: number }

local function buildGrove(dressing: Instance, rng: Rng, b: Biomes.Biome, runners: { KeepLine }, mounds: { KeepDisc })
	local grove = Kit.folder(dressing, "Grove")
	-- the parts budget (Heartwood.BUDGET.parts; Studio B69 batch, build 70: the grove filled 136 parts more
	-- into the room the fins' dives left, 3,072 in all): the Heartwood's parts so far, and each grove piece
	-- only while the whole stays GROVE_RESERVE under the budget (what the builders after the grove add)
	local function countParts(i: Instance): number
		local n = 0
		for _, d in i:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		return n
	end
	local hwModel = dressing.Parent :: Instance
	local partsNow = countParts(hwModel)
	grove:SetAttribute("PartsAtStart", partsNow)
	local lines: { KeepLine } = {}
	for _, l in Heartwood.rootLines() do
		table.insert(lines, { a = l.a, b = l.b, half = l.half })
	end
	for _, l in runners do
		table.insert(lines, l)
	end
	local path = Heartwood.PATH
	local gateTip = Vector3.new(HL.GATE_X, 0, HL.RECT.maxZ)
	-- r: the footprint; crown: how far a tall piece's crown reaches (its spacing to other tall pieces)
	local placed: { { p: Vector3, r: number, crown: number } } = {}
	local function free(p: Vector3, r: number, crown: number?): boolean
		if flatDist(p, HL.TREE) < Heartwood.TRUNK_KEEP + r then
			return false
		end
		-- a crown keeps off the great trunk (its base's corners are 57 out)
		if crown and flatDist(p, HL.TREE) - crown < 58 then
			return false
		end
		for _, l in lines do
			if segDist(p, l.a, l.b) < l.half + r + 2 then
				return false
			end
		end
		for _, d in mounds do
			if flatDist(p, d.c) < d.r + r + 1 then
				return false
			end
		end
		if flatDist(p, HL.COURT.centre) < HL.COURT.radius + 10 + r then
			return false
		end
		for i = 1, #path - 1 do
			if segDist(p, path[i], path[i + 1]) < Biome.PATH_WIDTH / 2 + 4 + r then
				return false
			end
		end
		if segDist(p, gateTip, HL.TREE) < Heartwood.SIGHT_HALF + r then
			return false
		end
		if not HL.inRect(HL.RECT, p.X, p.Z) or math.abs(p.X - HL.CENTRE.X) > HL.WIDTH / 2 - 16 - r then
			return false
		end
		if math.abs(p.Z - HL.CENTRE.Z) > HL.LENGTH / 2 - 16 - r then
			return false
		end
		for _, q in placed do
			local d = flatDist(p, q.p)
			if d < q.r + r + 2 then
				return false
			end
			-- two tall pieces: their crowns may meet, not merge
			if crown and q.crown > 10 and d < (q.crown + crown) * 0.8 then
				return false
			end
		end
		return true
	end
	-- every part inside the field's keep-out round the tree (a crown high over the field a little past it)
	local function inside(m: Model): boolean
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				local reach = Heartwood.GROVE_OUTER
					+ (if lo.Y >= Heartwood.CROWN_CLEAR then Heartwood.CROWN_OVER else 0)
				for _, c in { lo, hi, Vector3.new(lo.X, 0, hi.Z), Vector3.new(hi.X, 0, lo.Z) } do
					if flatDist(c, HL.TREE) > reach then
						return false
					end
				end
			end
		end
		return true
	end
	-- the horizontal reach of a model's parts from `p`
	local function reachOf(m: Model, p: Vector3): number
		local out = 0
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				for _, c in { lo, hi, Vector3.new(lo.X, 0, hi.Z), Vector3.new(hi.X, 0, lo.Z) } do
					out = math.max(out, flatDist(c, p))
				end
			end
		end
		return out
	end
	local function footOf(kind: string, sc: number): number
		if kind == "radiantTree" then
			return sc * 0.11
		elseif kind == "outcrop" then
			return sc / 22 * 6.5
		elseif kind == "fallenLeaf" then
			return sc * 0.62 -- the blade and its stem from the leaf's centre
		end
		return Scenery.radius(kind) * sc
	end
	-- a tall piece's crown (estimated before it is built: the radiant tree's limbs and pads)
	local function crownOf(kind: string, sc: number): number
		if kind == "radiantTree" then
			return sc * 0.3
		elseif kind == "outcrop" then
			return sc / 22 * 8
		elseif kind == "willow" or kind == "rowan" or kind == "fir" then
			return Scenery.radius(kind) * sc
		end
		return 0
	end
	-- No collidable decor within a jump of a fin's sloping top.
	local fins = Heartwood.rootLines()
	-- whether part `d` keeps off the fins (or does not collide, or tops out at the snow)
	local function partOffFins(d: BasePart): boolean
		local C = Heartwood.CLIMB
		if not d.CanCollide then
			return true
		end
		local lo, hi = Bounds.aabb(d)
		if hi.Y <= C.ground then
			return true
		end
		local c = Vector3.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2)
		local rad = Vector2.new(hi.X - lo.X, hi.Z - lo.Z).Magnitude / 2
		for _, l in fins do
			local ab = l.b - l.a
			local t = math.clamp((c - l.a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
			local gap = (c - (l.a + ab * t)).Magnitude - rad - (l.half - 2)
			if gap < C.keep and lerp(l.ha, l.hb, t) <= hi.Y + C.jump + 0.5 then
				return false
			end
		end
		return true
	end
	-- whether piece `m` keeps off the fins: every part of it a player could stand on does (a part topping
	-- out within two jumps of the snow, or within a jump of such a part of the piece CLIMB.fast across; a
	-- sapling's tall trunk with nothing to climb it by is no step)
	local function offFins(m: Model): boolean
		local C = Heartwood.CLIMB
		local list: { { d: BasePart, lo: Vector3, hi: Vector3 } } = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide then
				local lo, hi = Bounds.aabb(d)
				if hi.Y > C.ground then
					table.insert(list, { d = d, lo = lo, hi = hi })
				end
			end
		end
		local reach: { boolean } = {}
		for i, e in list do
			reach[i] = e.hi.Y <= C.ground + 2 * C.jump + 0.5
		end
		local grew = true
		while grew do
			grew = false
			for i, e in list do
				if not reach[i] then
					for j, f in list do
						if reach[j] and e.hi.Y <= f.hi.Y + C.jump + 0.5 then
							local dx = math.max(0, f.lo.X - e.hi.X, e.lo.X - f.hi.X)
							local dz = math.max(0, f.lo.Z - e.hi.Z, e.lo.Z - f.hi.Z)
							if dx * dx + dz * dz <= C.fast ^ 2 then
								reach[i] = true
								grew = true
								break
							end
						end
					end
				end
			end
		end
		for i, e in list do
			if reach[i] and not partOffFins(e.d) then
				return false
			end
		end
		return true
	end
	-- the shrine's curtain closes its bay from fin to fin (Studio B66, A-1: a running jump at Boots level 8
	-- from ShrineCurtain3's shard tip reached Buttress6): its parts that a jump could carry onto a fin do not
	-- collide (the piece's lower parts round them still close the way; it hides the shrine all the same)
	local function trimNearFins(m: Model)
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and not partOffFins(d) then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
	end
	-- no grove piece's foot (its parts under 4 studs up) within SHRINE_CLEAR of the shrine's spot
	local shrineSpot = Heartwood.shrineSpot()
	local function clearOfShrine(m: Model): boolean
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				if lo.Y < 4 then
					local dx = math.max(lo.X - shrineSpot.X, 0, shrineSpot.X - hi.X)
					local dz = math.max(lo.Z - shrineSpot.Z, 0, shrineSpot.Z - hi.Z)
					if dx * dx + dz * dz < Heartwood.SHRINE_CLEAR ^ 2 then
						return false
					end
				end
			end
		end
		return true
	end
	-- builds a grove piece of `kind` at `p` (unchecked)
	local function make(kind: string, name: string, p: Vector3, yaw: number, sc: number): Model
		local m = if kind == "radiantTree"
			then radiantTree(grove, name, p, yaw, sc, rng)
			elseif kind == "outcrop" then crystalOutcrop(grove, name, p, yaw, sc, rng)
			elseif kind == "fallenLeaf" then fallenLeaf(grove, name, p, yaw, sc, rng)
			else Scenery.place(kind, grove, name, p, yaw, sc, b, rng)
		-- a prop grown past its usual scale sinks deeper: at most 0.9 into the ground (PlacementLint
		-- allows 1.2)
		if kind ~= "radiantTree" and kind ~= "outcrop" and kind ~= "fallenLeaf" then
			local low = math.huge
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					local lo = Bounds.aabb(d)
					low = math.min(low, lo.Y)
				end
			end
			if low < -0.9 then
				m:PivotTo(m:GetPivot() + Vector3.new(0, -0.9 - low, 0))
			end
		end
		return m
	end
	local saplings = 0
	local function put(kind: string, name: string, p: Vector3, sc: number): (boolean, boolean?)
		local r = footOf(kind, sc)
		local crown = crownOf(kind, sc)
		local yaw = rng:NextNumber() * math.pi * 2
		-- a fallen leaf lies round the ring (its length across the bearing, give or take 23 degrees) and
		-- keeps clear as three discs along its length (its stem towards local +Z)
		local discs: { { p: Vector3, r: number } } = { { p = p, r = r } }
		if kind == "fallenLeaf" then
			local radial = flat(p - HL.TREE).Unit
			local flip = if rng:NextNumber() < 0.5 then 0 else math.pi
			yaw = math.atan2(-radial.Z, radial.X) + flip + (rng:NextNumber() - 0.5) * 0.8
			local axis = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
			r = 0.25 * sc
			discs = {
				{ p = p, r = r },
				{ p = p + axis * 0.42 * sc, r = 0.22 * sc },
				{ p = p - axis * 0.36 * sc, r = 0.22 * sc },
			}
		end
		for _, d in discs do
			if not free(d.p, d.r, if crown > 0 then crown else nil) then
				return false
			end
		end
		local m = make(kind, name, p, yaw, sc)
		-- Scenery may nudge a prop off a line of its kind: it must still stand clear; and every part
		-- stays inside the field's keep-out round the tree, so the grove never takes a block's clearing
		local at = m:GetPivot().Position
		local measured = if crown > 0 then reachOf(m, at) else 0
		if
			not inside(m)
			or not clearOfShrine(m)
			or not offFins(m)
			or (flatDist(at, p) > 0.01 and not free(at, r, if crown > 0 then crown else nil))
		then
			m:Destroy()
			return false
		end
		-- (counted afresh: the shrine, its curtain and knee are built in between)
		partsNow = countParts(hwModel)
		-- Studio build 80 left only three parts free here after the willow and both fallen leaves.
		-- Only the second sapling may use one rowan's 27 parts from the reserve. That leaves
		-- 43 for the walk lamps and glow pool (27 measured). All other props keep the full reserve.
		local sapling = kind == "willow" or kind == "rowan" or kind == "fir"
		local reserve = Heartwood.GROVE_RESERVE - (if sapling and saplings == 1 then 27 else 0)
		if partsNow > Heartwood.BUDGET.parts - reserve then
			m:Destroy()
			local over = grove:GetAttribute("OverBudget")
			grove:SetAttribute("OverBudget", (if type(over) == "number" then over else 0) + 1)
			return false, true
		end
		if sapling then
			saplings += 1
		end
		table.insert(placed, { p = at, r = r, crown = measured })
		for k = 2, #discs do
			table.insert(placed, { p = discs[k].p, r = discs[k].r, crown = 0 })
		end
		return true
	end
	-- the ring spots of bearings a0..a1 (degrees from the court's direction) and lo..hi studs out, shuffled
	local courtDir = flat(HL.COURT.centre - HL.TREE).Unit
	local base = math.atan2(courtDir.Z, courtDir.X)
	local function spots(a0: number, a1: number, lo: number, hi: number): { Vector3 }
		local list: { Vector3 } = {}
		for r = lo, hi, 3 do
			local step = math.max(1, math.deg(3 / r))
			for a = a0, a1, step do
				local w = base + math.rad(a)
				table.insert(list, HL.TREE + Vector3.new(math.cos(w), 0, math.sin(w)) * r)
			end
		end
		for i = #list, 2, -1 do
			local j = rng:NextInteger(1, i)
			list[i], list[j] = list[j], list[i]
		end
		return list
	end
	-- the keeper's shrine first (its fixed place in a bay between two buttresses)
	local sp = Heartwood.shrineSpot()
	local shrineAt: Vector3? = nil
	local shrineFace = Vector3.zAxis
	-- (deep in its bay: its plinth's corners, 9.6 out, clear of the fins' flared feet; its pivot outside
	-- TRUNK_KEEP)
	local finsClear = true
	for _, l in lines do
		if segDist(sp, l.a, l.b) < l.half + 9.8 then
			finsClear = false
		end
	end
	local shrineLook = Vector3.zAxis
	if Secrets.ENABLED and free(sp, 0) and finsClear then
		-- its back to the trunk deep in the bay (shrineFace: the bay's axis, out of its mouth), its front
		-- (local +Z) turned SHRINE_TURN degrees towards the curtain's way in, its stones leading there
		-- (owner 2026-12-09: the Hidden Shrine is "a little hidden", a quiet find, no marker; later: in a
		-- bay between two buttresses; then: "if you make secrets, hide them properly")
		local face = flat(sp - HL.TREE).Unit
		local side = Vector3.new(-face.Z, 0, face.X)
		local t = math.rad(Heartwood.SHRINE_TURN)
		shrineLook = (face * math.cos(t) - side * math.sin(t)).Unit
		keeperShrine(grove, "KeeperShrine", sp, math.atan2(shrineLook.X, shrineLook.Z))
		table.insert(placed, { p = sp, r = Heartwood.SHRINE_CLEAR, crown = 0 })
		shrineFace = face
		shrineAt = sp
	end
	-- the curtain across the bay's mouth (the secrets audit of build 54: the shrine was seen from 90 % of
	-- the walk's eyes, its thicket 3 studs high hid nothing at eye level): tall pieces packed across the
	-- bay in front of the shrine from fin to fin, staggered in depth and of uneven size (no row), 9+ studs
	-- high, but for one narrow way in (SHRINE_WAY studs) beside the fin on one side
	local curtain = 0
	if shrineAt then
		local fwd = shrineFace
		local side = Vector3.new(-fwd.Z, 0, fwd.X)
		local at0 = shrineAt + fwd * Heartwood.SHRINE_CURTAIN
		local function clearAt(p: Vector3): boolean
			for _, l in lines do
				if segDist(p, l.a, l.b) < l.half + 0.3 then
					return false
				end
			end
			return flatDist(p, HL.TREE) > 58
		end
		-- the bay's free span across there
		local lo, hi = 0, 0
		while lo > -60 and clearAt(at0 + side * (lo - 0.5)) do
			lo -= 0.5
		end
		while hi < 60 and clearAt(at0 + side * (hi + 0.5)) do
			hi += 0.5
		end
		-- each piece's extent across (s0..s1) and its nearest point (f0) from at0, over what stands at
		-- eye height
		local function extent(m: Model): (number, number, number)
			local s0, s1, f0 = math.huge, -math.huge, math.huge
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					local a, c = Bounds.aabb(d)
					if a.Y < 6 then
						for _, cx in { a.X, c.X } do
							for _, cz in { a.Z, c.Z } do
								local v = Vector3.new(cx, 0, cz) - flat(at0)
								s0, s1 = math.min(s0, v:Dot(side)), math.max(s1, v:Dot(side))
								f0 = math.min(f0, v:Dot(fwd))
							end
						end
					end
				end
			end
			return s0, s1, f0
		end
		local x = lo + Heartwood.SHRINE_WAY
		for _, c in Heartwood.SHRINE_PIECES do
			-- (closed to the far fin: what is left is narrower than an avatar)
			if x > hi - 0.5 then
				break
			end
			curtain += 1
			local name = `ShrineCurtain{curtain}`
			local m = make(c.kind, name, at0, rng:NextNumber() * math.pi * 2, c.sc)
			local s0, s1, f0 = extent(m)
			-- what is left of the span narrower than the piece: a crystal bloom sized to it instead (tall for
			-- its width: the curtain keeps its height to the fin)
			local kind, scale = c.kind, c.sc
			if x + (s1 - s0) > hi + 1 then
				m:Destroy()
				kind = "crystalBloom"
				m = make(kind, name, at0, rng:NextNumber() * math.pi * 2, 2.2)
				s0, s1, f0 = extent(m)
				scale = math.clamp(2.2 * (hi + 0.8 - x) / (s1 - s0), 1.2, 2.2)
				m:Destroy()
				m = make(kind, name, at0, rng:NextNumber() * math.pi * 2, scale)
				s0, s1, f0 = extent(m)
			end
			-- butted 0.6 into the piece before, its near side `dz` past the line
			m:PivotTo(m:GetPivot() + side * (x - 0.6 - s0) + fwd * (c.dz - f0))
			trimNearFins(m)
			x += s1 - s0 - 0.6
			table.insert(placed, { p = flat(m:GetPivot().Position), r = footOf(kind, scale), crown = 0 })
		end
		-- the way in and the floor before the shrine stay clear of the other grove pieces
		table.insert(placed, {
			p = at0 + side * (lo + Heartwood.SHRINE_WAY / 2) + fwd * 2,
			r = Heartwood.SHRINE_WAY / 2 + 1,
			crown = 0,
		})
		table.insert(
			placed,
			{ p = shrineAt + fwd * (Heartwood.SHRINE_CURTAIN - 3) + side * (lo / 2), r = 4, crown = 0 }
		)
		-- a root knee arching out of the far fin's flank across the front of the shrine and down into the snow
		-- short of the way in (the real LogicLint hidden rule of integration 10: the bay's floor saw the bell
		-- from 28 of 30 roam points; the curtain stands past the 16-stud ring): bark blocks SHRINE_KNEE.top
		-- high with a narrower cap, the last one a wedge down to the snow
		local K = Heartwood.SHRINE_KNEE
		local lookX = Vector3.new(shrineLook.Z, 0, -shrineLook.X)
		local function own(ox: number, oz: number): Vector3
			return flat(shrineAt) + lookX * ox + shrineLook * oz
		end
		local start = own(K.from[1], K.from[2])
		local flank = K.reach
		for sd = 0, K.reach, 0.5 do
			local inFin = false
			for _, l in lines do
				if segDist(start + side * sd, l.a, l.b) < l.half - 2.5 then
					inFin = true
				end
			end
			if inFin then
				flank = sd
				break
			end
		end
		local kneePts: { Vector3 } = {
			start + side * (flank + 0.5),
			own(K.mid[1], K.mid[2]),
			own(K.front[1], K.front[2]),
			own(K.toe[1], K.toe[2]),
			own(K.wing[1], K.wing[2]),
		}
		local knee = Kit.model(grove, "ShrineKnee")
		knee:SetAttribute("PropKind", "RootKnee")
		for j = 1, #kneePts - 1 do
			local a, c = kneePts[j], kneePts[j + 1]
			local dir = (c - a).Unit
			local len = (c - a).Magnitude
			local w = K.w[j]
			local h = K.top[j]
			if j < #kneePts - 1 then
				-- (each block runs half its width past both points: the bends stay closed)
				local mid = (a + c) / 2
				local cf = CFrame.lookAt(mid, mid + dir)
				Kit.part(
					knee,
					`Body{j}`,
					Vector3.new(w, h + 0.5, len + w),
					cf + Vector3.new(0, (h - 0.5) / 2, 0),
					BARK,
					{ material = M.SmoothPlastic }
				)
				Kit.part(
					knee,
					`Cap{j}`,
					Vector3.new(w - 1.6, 1.2, len + w - 1.4),
					cf + Vector3.new(0, h + 0.3, 0),
					BARK_LIGHT,
					{ material = M.SmoothPlastic }
				)
			else
				-- the last one dives: a wedge from its top at a down to the snow past c
				local back = a - dir * (w / 2)
				local e = c + dir * 1.5
				local mid = (back + e) / 2
				Kit.wedge(
					knee,
					`Dive{j}`,
					Vector3.new(w, h + 0.5, (e - back).Magnitude),
					CFrame.lookAt(mid, mid + dir) + Vector3.new(0, (h - 0.5) / 2, 0),
					BARK
				)
			end
		end
		for _, q in kneePts do
			table.insert(placed, { p = q, r = 3, crown = 0 })
		end
		grove:SetAttribute("ShrineCurtain", curtain)
	end
	-- two saplings and the fallen leaves first (the owner asked after them; build 69: past the wider fins
	-- the radiant trees' crowns left them no room), then the radiant trees (the widest crowns), then the
	-- third sapling, then the rest into what is left
	local function wanders(kind: string): boolean
		return kind == "willow" or kind == "fir" or kind == "rowan" or kind == "fallenLeaf"
	end
	local function rank(kind: string): number
		return if kind == "willow"
				or kind == "rowan"
				or kind == "fallenLeaf"
			then 1
			elseif kind == "radiantTree" then 2
			elseif wanders(kind) then 3
			else 4
	end
	local order: { number } = {}
	for ci in Heartwood.GROVE do
		table.insert(order, ci)
	end
	table.sort(order, function(x: number, y: number): boolean
		local rx, ry = rank(Heartwood.GROVE[x].hero[1] :: string), rank(Heartwood.GROVE[y].hero[1] :: string)
		return if rx ~= ry then rx < ry else x < y
	end)
	for _, ci in order do
		local clump = Heartwood.GROVE[ci]
		local heroKind, heroScale = clump.hero[1] :: string, clump.hero[2] :: number
		local hero: Vector3? = nil
		local heroR = 0
		-- its ring, then the whole width of the grove at its bearings, then 15 degrees either side (the
		-- engine's Random differs from the offline one: the clump still finds ground)
		local tries = spots(clump.az[1], clump.az[2], clump.r[1], clump.r[2])
		for _, p in spots(clump.az[1] - 15, clump.az[2] + 15, Heartwood.TRUNK_KEEP + 2, Heartwood.GROVE_OUTER - 4) do
			table.insert(tries, p)
		end
		-- and a sapling or a leaf anywhere round the ring last (they fill the gaps the radiant trees leave,
		-- wherever the long roots let them)
		if wanders(heroKind) then
			for _, p in spots(0, 359, Heartwood.TRUNK_KEEP + 2, Heartwood.GROVE_OUTER - 4) do
				table.insert(tries, p)
			end
		end
		if heroKind == "boulders" then
			-- a boulder field: `heroScale` boulders of uneven size, loosely scattered round a spot
			for _, p in tries do
				if free(p, 9) then
					hero, heroR = p, 9
					break
				end
			end
			if hero then
				local h = hero :: Vector3
				local turn = rng:NextNumber() * math.pi * 2
				local n = 0
				for k = 1, 24 do
					if n >= heroScale then
						break
					end
					turn += 1.3 + rng:NextNumber() * 1.9
					local d = if n == 0 then 0 else 3 + rng:NextNumber() * 9
					local sc = 1.5 + rng:NextNumber() * 1.9
					if put("boulder", `Grove{ci}_b{k}`, h + Vector3.new(math.cos(turn), 0, math.sin(turn)) * d, sc) then
						n += 1
					end
				end
				if n == 0 then
					hero = nil
				end
			end
		else
			for _, p in tries do
				local added, overBudget = put(heroKind, `Grove{ci}`, p, heroScale)
				if added then
					hero, heroR = p, footOf(heroKind, heroScale)
					break
				end
				-- A viable placement has reached the budget. Move on to smaller props
				-- instead of rebuilding this hero at every remaining spot on the ring.
				if overBudget then
					break
				end
			end
		end
		if not hero then
			grove:SetAttribute(`Unplaced{ci}`, heroKind)
		end
		if hero then
			local h = hero :: Vector3
			local turn = rng:NextNumber() * math.pi * 2
			for k, w in clump.with do
				local kind, sc = w[1] :: string, w[2] :: number
				for _ = 1, 18 do
					turn += 1.1 + rng:NextNumber() * 1.6
					local d = heroR + footOf(kind, sc) + 1.5 + rng:NextNumber() * 6
					if put(kind, `Grove{ci}_{k}`, h + Vector3.new(math.cos(turn), 0, math.sin(turn)) * d, sc) then
						break
					end
				end
			end
		end
	end

	-- the thicket beside the shrine inside the bay, on the side away from the way in (after the clumps: it
	-- fills what they leave)
	if shrineAt then
		local toCourt = shrineFace
		local thicket: { { kind: string, sc: number } } = {
			{ kind = "crystalBloom", sc = 2.2 },
			{ kind = "boulder", sc = 1.8 },
			{ kind = "crystalSprout", sc = 2 },
			{ kind = "snowdrop", sc = 1.4 },
		}
		for k, w in thicket do
			for _ = 1, 24 do
				local a = math.rad(62 + rng:NextNumber() * 50)
				local cs, sn = math.cos(a), math.sin(a)
				local dir = Vector3.new(toCourt.X * cs - toCourt.Z * sn, 0, toCourt.X * sn + toCourt.Z * cs)
				local p = shrineAt + dir * (Heartwood.SHRINE_CLEAR + 3 + rng:NextNumber() * 9)
				if put(w.kind, `ShrineThicket{k}`, p, w.sc) then
					break
				end
			end
		end
	end
end

-- The wall roots: where the roots surface again at the walls (side: "west" / "east" / "far" / "gate"; `at`
-- the coordinate along the wall, `len` the run along its foot). "gate" is the Scar's far wall either side of
-- the gate: those roots climb it, cross its top and come down on the Scar's side (owner 2026-12-09: "slightly
-- crossing into the 1st Sanctum zone").
-- a wall root's climb: each of its three guides' lean off the vertical (degrees, from - to; the second back)
Heartwood.CLIMB_LEAN = { { 22, 30 }, { -6, 0 }, { 18, 26 } }
Heartwood.WALL_ROOTS = {
	{ side = "west", at = HL.CENTRE.Z + 30, len = 26, drape = true },
	{ side = "west", at = HL.CENTRE.Z - 108, len = 20, drape = false },
	{ side = "east", at = HL.CENTRE.Z - 76, len = 24, drape = false },
	{ side = "far", at = HL.CENTRE.X + 40, len = 28, drape = true },
	{ side = "gate", at = HL.GATE_X - 54, len = 22, drape = true },
	{ side = "gate", at = HL.GATE_X + 66, len = 20, drape = true },
	{ side = "east", at = HL.CENTRE.Z + 52, len = 18, drape = false },
	{ side = "far", at = HL.CENTRE.X - 96, len = 16, drape = false },
}
-- Field roots end at their wall root's run.
-- a block's box reaches at most this far from FIELD_RECT's edge (its footprint and the engine query's
-- margin): the wall roots' runs stay outside it
Heartwood.FIELD_REACH = 8

-- Roots across the zone (Studio QA 2026-12-09, D07/D08: wide bare snow round the giant; owner 2026-12-09:
-- giant roots snaking across the whole zone, onto the walls and a little into the Scar, with passages; the
-- look of build 54, plank strips with pale slabs stacked on them and zig-zag plank posts on the walls,
-- rejected the same day), in GreatRoots so the field and the grove keep off them:
--   * field roots (SURFACE_ROOTS): from under a buttress's foot across the field to the walls, chains of
--     half-buried logs (rootLog) rising out of the snow and diving back under it, knuckles swelling at the
--     sharper bends, off the walk, the court, the shrine and the gate's passage, a few forking;
--   * wall roots (WALL_ROOTS): two toes buried at different slopes and a tapering, forked ridge curving up
--     the face. On the drape walls it curls over the snow cap and down the far
--     face (on the gate's wall down to the Scar's floor, where its tips dive into the snow); everything above
--     the run is not collidable (no way up the walls).
-- Returns the centre lines (KeepLine) of the field roots and the wall roots' runs for the grove, the ground
-- and the decor.
type WallSpot = { face: Vector3, inward: Vector3, along: Vector3, room: number }
local function buildRunners(roots: Instance, rng: Rng, around: { Box }, scar: Instance?): { KeepLine }
	local out: { KeepLine } = {}
	local bearings = Heartwood.buttressBearings()
	local path = Heartwood.PATH
	local gateTip = Vector3.new(HL.GATE_X, 0, HL.RECT.maxZ)
	local solid: Kit.Props = { material = M.SmoothPlastic }
	local still: Kit.Props = { material = M.SmoothPlastic, collide = false, query = false }
	local lines = Heartwood.rootLines()
	-- the bracket fungi on the buttresses (discs round them)
	local shelves: { KeepDisc } = {}
	for _, d in roots:GetDescendants() do
		if d:IsA("Model") and string.match(d.Name, "^Shelf%d+$") then
			local cf, size = (d :: Model):GetBoundingBox()
			table.insert(shelves, { c = cf.Position, r = math.max(size.X, size.Z) / 2 + 0.5 })
		end
	end
	local chains = 0
	local rootOf: { [number]: number } = {} -- each chain's buttress
	local shrineAt = Heartwood.shrineSpot()
	-- nil when the step p..q (half width `half`) is clear, else what blocks it. `parent`: the buttress it
	-- leaves (its first `leave` steps may cross that one), `inside`: it must stay in the keep-out round the
	-- tree, else it must keep off the walk, the court and the gate's passage by more (a field root)
	local function blockedBy(
		p: Vector3,
		q: Vector3,
		half: number,
		parent: number,
		j: number,
		leave: number,
		inside: boolean,
		own: number
	): string?
		for _, l in lines do
			-- (a root's first steps leave its own fin's foot; never its fork's: build 70, the fork's foot
			-- stands where a jump from the root's first log reached it, Heartwood.climb)
			if not (l.root == parent and j <= leave and not l.fork) then
				local room = l.half + half + (if l.root == parent and not l.fork then 0.5 else 1.5)
				if segDist(q, l.a, l.b) < room then
					return `buttress {l.root}`
				end
			end
		end
		for _, d in shelves do
			if segDist(d.c, p, q) < d.r + half + 0.8 then
				return "shelf"
			end
		end
		for _, o in out do
			-- (a chain leaving the same buttress may cross its first steps)
			local sibling = j <= leave and o.chain ~= nil and rootOf[o.chain :: number] == parent
			if o.chain ~= own and not sibling then
				-- (a player's way between two roots across the field: 6 studs)
				local gap = o.half + half + (if inside then 1.5 else 6)
				if segDist(q, o.a, o.b) < gap or segDist(o.b, p, q) < gap or segDist(o.a, p, q) < gap then
					return "runner"
				end
			end
		end
		local court = if inside then 8 else 14
		if flatDist(q, HL.COURT.centre) < HL.COURT.radius + court + half then
			return "court"
		end
		if segDist(shrineAt, p, q) < Heartwood.SHRINE_KEEP + half + 1.5 then
			return "shrine"
		end
		local walk = if inside then 3 else 8
		for i = 1, #path - 1 do
			if segDist(q, path[i], path[i + 1]) < Biome.PATH_WIDTH / 2 + walk + half then
				return "walk"
			end
		end
		if inside then
			if segDist(q, gateTip, HL.TREE) < Heartwood.SIGHT_HALF + half then
				return "sight"
			end
			if flatDist(q, HL.TREE) + half > Heartwood.GROVE_OUTER - 2 then
				return "edge"
			end
		else
			if math.abs(q.X - HL.GATE_X) < HL.GATE_WIDTH / 2 + 12 + half and q.Z > HL.RECT.maxZ - 30 - half then
				return "gate"
			end
		end
		return nil
	end
	-- one massive root through `pts` (on the ground) into `model`: point j surfaced when `up[j]` (else it runs
	-- under the snow there, its top DIVE_TOP: a crossing); a log (rootLog) from each point to the next, its top
	-- line from the one's top to the other's: level between two surfaced points, rising out of the snow or
	-- diving into it beside a dive. Its width tapers from w0 to w1 along its logs, its top from top0 to top1;
	-- a knuckle swells at a surfaced bend sharper than 16 degrees, a gold vein lies in a bevel of every other
	-- full log (Great Ice stage 1); `wallEnd`: its last log runs into a wall root's run; `prefix` before its
	-- parts' names (a fork's: "Fork").
	local function massive(
		model: Instance,
		prefix: string,
		pts: { Vector3 },
		up: { boolean },
		w0: number,
		w1: number,
		top0: number,
		top1: number,
		root: number,
		wallEnd: boolean,
		fixed: { [number]: number }?,
		veinAt: number?
	)
		chains += 1
		rootOf[chains] = root
		local n = #pts
		local tops: { number } = {}
		for j = 1, n do
			local u = (j - 1) / math.max(n - 1, 1)
			tops[j] = if up[j] then lerp(top0, top1, u) * (0.92 + rng:NextNumber() * 0.14) else Heartwood.DIVE_TOP
			if fixed and fixed[j] then
				tops[j] = fixed[j]
			end
		end
		local widths: { number } = {}
		for j = 1, n - 1 do
			local u = (j - 1) / math.max(n - 2, 1)
			widths[j] = lerp(w0, w1, u ^ 0.85) * (0.95 + rng:NextNumber() * 0.1)
		end
		-- the bend at point j (radians, 0 at the ends; at most 80 degrees as the logs run on past it)
		local function bend(j: number): number
			if j <= 1 or j >= n then
				return 0
			end
			local d0, d1 = flat(pts[j] - pts[j - 1]).Unit, flat(pts[j + 1] - pts[j]).Unit
			return math.min(math.acos(math.clamp(d0:Dot(d1), -1, 1)), math.rad(80))
		end
		-- (owner 2026-12-10: "gold veins as solid lines along the roots") the vein keeps to one bevel of the
		-- whole root, down every full log that shows over the snow: it dives with the root and comes up again
		-- (a field root's on its fin's side, so the fin's vein dives into the snow and comes up with it)
		local veinSide = if rng:NextNumber() < 0.5 then 1 else -1
		if veinAt then
			veinSide = veinAt
		end
		-- (owner 2026-12-10, "moss and rootlets") the full surfaced logs a rootlet may leave
		local lets: { { frame: CFrame, w: number, rise: number, len: number, j: number } } = {}
		for j = 1, n - 1 do
			local w = widths[j]
			local A = Vector3.new(pts[j].X, tops[j], pts[j].Z)
			local B = Vector3.new(pts[j + 1].X, tops[j + 1], pts[j + 1].Z)
			local along = (B - A).Unit
			-- (at a surfaced bend both logs run on past it: the bend's outer corner stays closed)
			local e0 = if up[j] and j > 1 then w / 2 * math.tan(bend(j) / 2) + 0.3 else 0
			local e1 = if j == n - 1 and wallEnd
				then 2
				elseif up[j + 1] and j + 1 < n then widths[j + 1] / 2 * math.tan(bend(j + 1) / 2) + 0.3
				else 0
			local hi = math.max(tops[j], tops[j + 1], 0)
			local full = w >= 9
			-- (a full log's bevels fall 0.66-0.72 of its height: a ridge, not a plank)
			local rise = if full then math.max(hi, 1) * (0.66 + rng:NextNumber() * 0.06) else 0
			local tone = shade(BARK, 0.95 + rng:NextNumber() * 0.08)
			local _, frame = rootLog(
				model,
				`{prefix}Log{j}`,
				A - along * e0,
				B + along * e1,
				w,
				hi + Heartwood.LOG_BURY,
				rise,
				Vector3.yAxis,
				solid,
				tone,
				CREVICE
			)
			-- the vein down this log's bevel, its whole length (a third of the way down the bevel)
			if full and (up[j] or up[j + 1]) then
				local s = veinSide
				local cw = w * LOG_CORE
				local bw = (w - cw) / 2 + 0.15
				local sd = Vector3.new(s * bw, -rise, 0).Unit
				local nrm = Vector3.new(s * rise, bw, 0).Unit
				local c = Vector3.new(s * (cw / 2 - 0.15 + bw * 0.36), -rise * 0.36, 0) + nrm * 0.12
				local len = (B + along * e1 - (A - along * e0)).Magnitude
				local v = Kit.part(
					model,
					`{prefix}Vein{j}`,
					Vector3.new(math.clamp(w * 0.07, 0.7, 1.1), 0.25, len - 0.4),
					frame * CFrame.fromMatrix(c, sd, nrm),
					SEAM,
					{ material = M.SmoothPlastic, collide = false, query = false, castShadow = false }
				)
				rootGlow(v)
			end
			if prefix == "" and full and up[j] and up[j + 1] and hi > 3 then
				table.insert(lets, { frame = frame, w = w, rise = rise, len = (B - A).Magnitude, j = j })
			end
			table.insert(out, { a = flat(pts[j]), b = flat(pts[j + 1]), half = w / 2 + 0.8, chain = chains })
		end
		-- one or two rootlets off the flanks of its surfaced logs, under the bevels
		for k = 1, math.min(#lets, if #lets >= 3 then 2 else 1) do
			local pick =
				table.remove(lets, rng:NextInteger(1, #lets)) :: { frame: CFrame, w: number, rise: number, len: number, j: number }
			local s = if rng:NextNumber() < 0.5 then 1 else -1
			local f = pick.frame
			local from = f
				* Vector3.new(s * (pick.w / 2 - 0.3), -pick.rise - 0.5, (rng:NextNumber() - 0.5) * pick.len * 0.5)
			if from.Y > 0.8 then
				local d = flat(f.RightVector * s * 0.85 + f.LookVector * (rng:NextNumber() - 0.5)).Unit
				rootlet(
					model,
					`{prefix}Rootlet{k}`,
					from,
					d,
					1.6 + rng:NextNumber() * 0.7,
					7 + rng:NextNumber() * 3,
					rng,
					shade(BARK_PLATE, 0.98)
				)
			end
		end
		-- knuckles: a swelling of the core over each surfaced bend sharper than 16 degrees
		for j = 2, n - 1 do
			if up[j] and bend(j) > math.rad(16) then
				local d0, d1 = flat(pts[j] - pts[j - 1]).Unit, flat(pts[j + 1] - pts[j]).Unit
				local bis = (d0 + d1).Unit
				local w = (widths[j - 1] + widths[j]) / 2
				local kh = tops[j] + 0.4 + Heartwood.LOG_BURY
				local p = pts[j]
				Kit.part(
					model,
					`{prefix}Knuckle{j}`,
					Vector3.new(w * LOG_CORE + 0.8, kh, w * 0.55),
					CFrame.lookAt(
						Vector3.new(p.X, tops[j] + 0.4 - kh / 2, p.Z),
						Vector3.new(p.X, tops[j] + 0.4 - kh / 2, p.Z) + bis
					),
					shade(BARK, 0.97),
					solid
				)
			end
		end
	end
	-- which of n points are surfaced: the first not when the root starts `under` its buttress, then runs of
	-- two or three surfaced points between single dives (never in the last two: the wall end); `endDive`:
	-- the last dives into the snow (a fork's tip); `firstDive`: the first dive is there (a field root's
	-- third point, two steps out of the snow: every field root has a crossing near the tree)
	local function surfaced(n: number, under: boolean, endDive: boolean, firstDive: number?): { boolean }
		local s: { boolean } = {}
		local run = 0
		for j = 1, n do
			if j == 1 and under then
				s[j] = false
				run = 0
			elseif j == n and endDive then
				s[j] = false
			else
				local dive = if firstDive and j <= firstDive
					then j == firstDive
					else j >= 3 and j <= n - 2 and run >= 2 and (run >= 3 or rng:NextNumber() < 0.45)
				s[j] = not dive
				run = if dive then 0 else run + 1
			end
		end
		return s
	end
	-- winds from `p` along `dir`: n steps of `step`, each bend leaning back towards `toward(p)` (a unit
	-- direction) and swinging by up to `swing` degrees; returns the points and what stopped it
	local function wind(
		p: Vector3,
		dir: Vector3,
		n: number,
		step: number,
		swing: number,
		toward: (Vector3) -> Vector3,
		check: (Vector3, Vector3, number) -> string?
	): ({ Vector3 }, string?)
		local pts: { Vector3 } = { p }
		local sign = if rng:NextNumber() < 0.5 then 1 else -1
		for j = 1, n do
			sign = -sign
			local want = if j == 1 then dir else (dir * 0.6 + toward(p) * 0.4).Unit
			local dev = sign * (swing * 0.35 + rng:NextNumber() * swing * 0.65)
			local stop: string? = nil
			local q: Vector3 = p
			-- the swing, then straighter, then the other way (a root finds its way round)
			for _, extra in { 0, -sign * swing * 0.8, sign * swing * 1.4, -sign * swing * 2 } do
				local a = math.rad(dev + extra)
				local cs, sn = math.cos(a), math.sin(a)
				local d = Vector3.new(want.X * cs - want.Z * sn, 0, want.X * sn + want.Z * cs)
				q = p + d * step * (0.9 + rng:NextNumber() * 0.2)
				stop = check(p, q, j)
				if not stop then
					dir = d
					break
				end
			end
			if stop then
				return pts, stop
			end
			table.insert(pts, q)
			p = q
		end
		return pts, nil
	end

	-- the walls' faces, inward directions and runs along them, for the wall roots and the field roots' ends
	local f = HL.FACES
	local rect = HL.FIELD_RECT
	local function wallSpot(spec: { side: string, at: number }): WallSpot
		if spec.side == "west" then
			return {
				face = Vector3.new(f.minX, 0, spec.at),
				inward = Vector3.xAxis,
				along = Vector3.zAxis,
				room = (rect.minX - Heartwood.FIELD_REACH) - f.minX,
			}
		elseif spec.side == "east" then
			return {
				face = Vector3.new(f.maxX, 0, spec.at),
				inward = -Vector3.xAxis,
				along = Vector3.zAxis,
				room = f.maxX - (rect.maxX + Heartwood.FIELD_REACH),
			}
		elseif spec.side == "far" then
			return {
				face = Vector3.new(spec.at, 0, f.minZ),
				inward = Vector3.zAxis,
				along = Vector3.xAxis,
				room = (rect.minZ - Heartwood.FIELD_REACH) - f.minZ,
			}
		end
		return {
			face = Vector3.new(spec.at, 0, f.maxZ),
			inward = -Vector3.zAxis,
			along = Vector3.xAxis,
			room = f.maxZ - (rect.maxZ + Heartwood.FIELD_REACH),
		}
	end

	-- within `m` of a wall's face (a root keeps off the walls but where it runs into its wall root)
	local function nearWall(q: Vector3, m: number): boolean
		return q.X < f.minX + m or q.X > f.maxX - m or q.Z < f.minZ + m or q.Z > f.maxZ - m
	end

	-- field roots: from under a buttress's foot across the field to its wall root's run
	local E = Heartwood.SURFACE_END
	for k, spec in Heartwood.SURFACE_ROOTS do
		local ws = wallSpot(Heartwood.WALL_ROOTS[spec.to])
		local goal = ws.face + ws.inward * math.min(ws.room * 0.5, 4)
		local own = chains + 1
		local function toward(p: Vector3): Vector3
			return flat(goal - p).Unit
		end
		-- (owner 2026-12-10, image 43: no toe like a plinth under the fin's foot; image 50: no gap of snow
		-- after the fin's end) the fin dives into the snow past its foot (FOOT_DIVE); the root starts under
		-- the snow FOOT_DIVE.overlap short of the dive's buried end and comes up out of it, already turning
		-- towards its wall
		local dive = Heartwood.footDive(
			Heartwood.buttressProfile(
				Heartwood.BUTTRESSES[spec.root],
				Vector3.new(math.cos(bearings[spec.root]), 0, math.sin(bearings[spec.root]))
			)
		)
		local nd = #dive.points
		local finDir = flat(dive.points[nd] - dive.points[nd - 1]).Unit
		local diveEnd = flat(dive.points[nd])
		-- (the built fin's own dive: its profile also knows the trunk's face, so its end lies a little
		-- elsewhere than this plain profile's; HeartwoodWorld.spec, image 50)
		local builtFin = roots:FindFirstChild(`Buttress{spec.root}`)
		local de = if builtFin then builtFin:GetAttribute("DiveEnd") else nil
		local dd = if builtFin then builtFin:GetAttribute("DiveDir") else nil
		if typeof(de) == "Vector3" and typeof(dd) == "Vector3" then
			diveEnd, finDir = flat(de), dd
		end
		local tip = diveEnd - finDir * Heartwood.FOOT_DIVE.overlap
		local startDir = (finDir * 0.6 + toward(tip) * 0.4).Unit
		local first: { Vector3 } = { tip }
		local from = first[#first]
		local steps = math.max(3, math.ceil(flatDist(from, goal) / Heartwood.SURFACE_STEP))
		local function half(j: number): number
			return lerp(spec.w, E.w, ((j - 1) / math.max(steps - 1, 1)) ^ 0.85) * 0.5 + 0.6
		end
		local wound, stop = wind(
			from,
			startDir,
			steps,
			flatDist(from, goal) / steps,
			22,
			toward,
			function(p: Vector3, q: Vector3, j: number): string?
				-- (the last step may reach into the wall root's run; before its last 26 studs it keeps off the
				-- walls)
				local d = flatDist(q, goal)
				if d < 6 then
					return nil
				end
				if d > 26 and nearWall(q, half(j) + 4) then
					return "wall"
				end
				return blockedBy(p, q, half(j), spec.root, j, 2, false, own)
			end
		)
		local reached = not stop
		if stop then
			roots:SetAttribute(`SurfaceStop{k}`, `{#wound - 1}: {stop}`)
		elseif flatDist(wound[#wound], goal) < Heartwood.SURFACE_STEP * 0.5 and #wound > 2 then
			-- (the last step ends short of the run: it ends there instead, no hairpin back to it)
			wound[#wound] = goal
		elseif flatDist(wound[#wound], goal) > 1 then
			-- the last step into the wall root's run
			table.insert(wound, goal)
		end
		local pts = table.clone(first)
		for j = 2, #wound do
			table.insert(pts, wound[j])
		end
		if #pts >= 3 then
			local sm = Kit.model(roots, `SurfaceRoot{k}`)
			-- (for tests: the fin it comes out of and where it starts, under the snow in the fin's dive)
			sm:SetAttribute("Fin", spec.root)
			sm:SetAttribute("Start", pts[1])
			local up = surfaced(#pts, true, not reached, if #pts >= 4 then 3 else nil)
			local finModel = roots:FindFirstChild(`Buttress{spec.root}`)
			local finVein = if finModel then finModel:GetAttribute("VeinSide") else nil
			massive(
				sm,
				"",
				pts,
				up,
				spec.w,
				E.w,
				spec.top * 0.78,
				E.top,
				spec.root,
				reached,
				nil,
				if type(finVein) == "number" then finVein else nil
			)
			-- a smaller root forking off it at a surfaced point, diving into the snow
			local fk = spec.fork
			local at = if fk then fk.at + #first else 0
			while fk and pts[at + 1] and not up[at] do
				at += 1
			end
			if fk and pts[at + 1] and up[at] then
				local bp = pts[at]
				local bd = flat(pts[at + 1] - bp).Unit
				local bs = Vector3.new(-bd.Z, 0, bd.X) * fk.side
				local bt = math.rad(fk.turn)
				local bdir = (bd * math.cos(bt) + bs * math.sin(bt)).Unit
				local u = (at - 1) / math.max(#pts - 1, 1)
				local fw = lerp(spec.w, E.w, u ^ 0.85) * 0.6
				local ftop = lerp(spec.top, E.top, u) * 0.62
				local fown = chains + 1
				local bpts = wind(bp, bdir, 3, fk.len / 3, 16, function(_p: Vector3): Vector3
					return bdir
				end, function(p: Vector3, q: Vector3, j: number): string?
					-- (its tip dives in the open, well off the walls: no closed pocket between it and its root)
					if nearWall(q, fw * 0.5 + 16) then
						return "wall"
					end
					return blockedBy(p, q, fw * 0.5 + 0.6, spec.root, j, 2, false, fown)
				end)
				if #bpts >= 3 then
					massive(
						sm,
						"Fork",
						bpts,
						surfaced(#bpts, false, true),
						fw,
						math.max(fw * 0.5, 3.4),
						ftop,
						2.2,
						spec.root,
						false
					)
				else
					roots:SetAttribute(`ForkStop{k}`, #bpts - 1)
				end
			end
		end
	end

	-- wall roots
	-- the wall's slice behind a face point (studs past the face along -inward): its depth and the lowest and
	-- highest top of the wall's parts over a strip `half` wide
	local function slice(ws: WallSpot, at: Vector3, half: number): (number, number, number)
		local depth, lo, hi = 0, math.huge, -math.huge
		local back = -ws.inward
		for _, bx in around do
			-- (the box's extent behind the face and along the wall, from its corners)
			local d0, d1, t0, t1 = math.huge, -math.huge, math.huge, -math.huge
			for _, cx in { bx.lo.X, bx.hi.X } do
				for _, cz in { bx.lo.Z, bx.hi.Z } do
					local v = Vector3.new(cx, 0, cz) - at
					local d, t = v:Dot(back), v:Dot(ws.along)
					d0, d1, t0, t1 = math.min(d0, d), math.max(d1, d), math.min(t0, t), math.max(t1, t)
				end
			end
			if d1 > 0.5 and d0 < HL.WALL_THICK and t1 > -half and t0 < half and bx.hi.Y > 6 then
				depth = math.max(depth, math.min(d1, HL.WALL_THICK + 2))
				lo, hi = math.min(lo, bx.hi.Y), math.max(hi, bx.hi.Y)
			end
		end
		return depth, lo, hi
	end
	-- the Scar's floor and its pieces (not its walls) near a point, for the roots that come down on its side
	local function scarClear(lo: Vector3, hi: Vector3): boolean
		if not scar then
			return false
		end
		for _, d in (scar :: Instance):GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				local a, b = Bounds.aabb(d)
				local walls = scar:FindFirstChild("Walls")
				local isWall = walls ~= nil and d:IsDescendantOf(walls)
				if not isWall and b.Y > 0.3 and a.X < hi.X and b.X > lo.X and a.Z < hi.Z and b.Z > lo.Z then
					return false
				end
			end
		end
		return true
	end
	for i, spec in Heartwood.WALL_ROOTS do
		local ws = wallSpot(spec)
		local depth, topLo, topHi = slice(ws, ws.face, 6)
		-- over the gate's wall the root comes down on the Scar's side: only where nothing of the Scar is
		if spec.side == "gate" then
			local outer = ws.face - ws.inward * (depth + 0.5)
			local a = outer - ws.along * 5 - ws.inward * 11
			local b = outer + ws.along * 5
			if
				depth < 4
				or not scarClear(
					Vector3.new(math.min(a.X, b.X), 0, math.min(a.Z, b.Z)),
					Vector3.new(math.max(a.X, b.X), 30, math.max(a.Z, b.Z))
				)
			then
				roots:SetAttribute(`WallRootSkip{i}`, "the Scar's side is taken")
				continue
			end
		end
		local wm = Kit.model(roots, `WallRoot{i}`)
		local tone = shade(BARK, 0.95 + rng:NextNumber() * 0.08)
		local yawJ = (rng:NextNumber() - 0.5) * math.rad(5)
		local runDir = (ws.along * math.cos(yawJ) + ws.inward * math.sin(yawJ)).Unit
		-- Flare out of the soil in two unequal, sloping toes. Both outer ends
		-- disappear under grade. There is no horizontal sill along the wall.
		local rw = 9.5 + rng:NextNumber() * 1.5
		local rt = 4.4 + rng:NextNumber()
		local mid = ws.face + ws.inward * (rw / 2 - 1.4)
		local runHalf = spec.len / 2
		local c0, c1 = mid - runDir * runHalf, mid + runDir * runHalf
		-- the climb: up the face in one smooth lean (no zig-zag), three guides define the bends
		-- and where the draped roots grip the crest.
		local drape = depth > 0 and spec.drape
		local climbTop = if drape
			then topHi - 4.7
			elseif depth > 0 then topLo - 2.5 - rng:NextNumber() * 4
			else 15 + rng:NextNumber() * 5
		local lat0 = spec.len * (0.12 + rng:NextNumber() * 0.18) * (if rng:NextNumber() < 0.5 then 1 else -1)
		local sway = if rng:NextNumber() < 0.5 then 1 else -1
		local heel = mid + runDir * (lat0 * 0.65)
		for _, side in { -1, 1 } do
			local span = runHalf - side * lat0 * 0.65
			local toe = heel + runDir * side * (span + 2) + ws.inward * (if side == sway then 1.6 else -1.2)
			rootLog(
				wm,
				if side < 0 then "Run" else "Spur",
				heel - runDir * side * 1.1 + Vector3.yAxis * (rt + side * 0.27),
				toe + Vector3.yAxis * Heartwood.DIVE_TOP,
				rw * (if side == sway then 0.78 else 0.96),
				rt + Heartwood.LOG_BURY,
				0,
				Vector3.yAxis,
				solid,
				tone,
				CREVICE
			)
		end
		-- (Studio QA of build 60, A4: the climb read as a straight beam leaning on the wall) it snakes up the
		-- face: its three guides lean CLIMB_LEAN degrees off the vertical, out, back a little, out again (turns
		-- under 40 degrees)
		local cuts = { 0, 0.34 + rng:NextNumber() * 0.06, 0.68 + rng:NextNumber() * 0.06, 1 }
		local pts: { Vector3 } = {}
		local lat = lat0
		for k = 1, 4 do
			local y = lerp(rt - 1, climbTop, cuts[k])
			if k > 1 then
				local L = Heartwood.CLIMB_LEAN[k - 1]
				local ang = math.rad(L[1] + rng:NextNumber() * (L[2] - L[1]))
				lat += sway * math.tan(ang) * (y - pts[k - 1].Y)
			end
			table.insert(pts, ws.face + runDir * lat + Vector3.new(0, y, 0))
		end
		-- Keep a crossing on one contiguous slab. The snow lip is full width,
		-- but the stone above it steps back by a different amount on each run.
		-- Measure the cap edges and both levels in the wall's own coordinates.
		local sweep = 0.94 + 0.34 * math.abs(lat0) / spec.len
		local head = ws.face + ws.along * lat
		local inner, outer, lip = 0, HL.WALL_THICK, topLo
		if drape then
			local along = ws.along * sway
			local shift, cap = 0, 0
			local target = sweep * 7.1
			for _, bx in around do
				local c = (bx.lo + bx.hi) / 2 - head
				local half = (bx.hi - bx.lo) / 2
				local span = math.abs(half:Dot(along))
				local t0, t1 = c:Dot(along) - span, c:Dot(along) + span
				local radius = math.abs(half:Dot(ws.inward))
				local d0, d1 = -c:Dot(ws.inward) - radius, -c:Dot(ws.inward) + radius
				if t0 > target or t1 < target or radius < 4 or d0 > 5 or d1 < HL.WALL_THICK - 5 then
					continue
				end
				if d0 <= 0.1 and d1 >= HL.WALL_THICK - 0.1 then
					lip = math.max(lip, bx.hi.Y)
				elseif bx.hi.Y > cap then
					inner, outer, cap = d0, d1, bx.hi.Y
					shift = math.clamp(0, t0 + 0.3, math.max(t0 + 0.3, t1 - sweep * 10.8))
				end
			end
			topHi = math.max(lip, cap)
			head += along * shift + Vector3.yAxis * topHi
			climbTop = lip - 0.65
			for k = 2, 3 do
				pts[k] = ws.face
					+ ws.along * (pts[k] - ws.face):Dot(ws.along)
					+ along * (shift * cuts[k])
					+ Vector3.yAxis * lerp(rt - 1, climbTop, cuts[k])
			end
			pts[4] = head - Vector3.yAxis * (topHi - climbTop)
		end
		-- Cut across both corners of the three guides. Keep the drape's original head
		-- and carry the lower guide down through the toes, below the snow line.
		local foot = pts[1] - (pts[2] - pts[1]) * ((pts[1].Y + 1.4) / (pts[2].Y - pts[1].Y))
		local curve = {
			foot,
			pts[1]:Lerp(pts[2], 0.62),
			pts[2]:Lerp(pts[3], 0.27),
			pts[2]:Lerp(pts[3], 0.67),
			pts[3]:Lerp(pts[4], if drape then 0.34 else 0.22),
			pts[4],
		}
		-- The two sloping cheeks meet at a narrow ridge. As it sinks towards the
		-- wall the exposed width shrinks with it, down to a point at a buried tip.
		local function cheeks(name: string, frame: CFrame, len: number, spine: number, h: number, scale: number?)
			local r, u, dir = frame.RightVector, frame.UpVector, frame.LookVector
			if spine > 0 then
				Kit.part(
					wm,
					name,
					Vector3.new(spine, h + 0.3, len),
					frame * CFrame.new(0, -(h + 0.3) / 2, 0),
					tone,
					still
				)
			end
			for _, side in { -1, 1 } do
				local wide = side == sway
				local cheek = if wide then h else h + 0.12
				local width = cheek * (if wide then 1.05 else 0.8) * (scale or 1)
				local centre = frame * Vector3.new(side * ((spine + width) / 2 - 0.07), -cheek / 2, 0)
				wedge(
					wm,
					if side < 0 and spine == 0 then name else `{name}Bevel{if side > 0 then "R" else "L"}`,
					Vector3.new(len - (if wide then 0.12 else 0.21), cheek, width),
					CFrame.fromMatrix(centre, -dir * side, u, -r * side),
					if wide then tone else BARK_PLATE,
					still
				)
			end
		end
		local function ridge(name: string, a: Vector3, b: Vector3, spine: number, lap: number)
			local frame = CFrame.lookAt((a + b) / 2, b, ws.inward)
			cheeks(name, frame, (b - a).Magnitude + 2 * lap, spine, (a - ws.face):Dot(ws.inward) + 1.25)
		end
		local heights = { 6.4, 4.75, 3.68, 2.95, if drape then 2.64 else 1.74, if drape then 2.42 else -0.8 }
		for k = 1, 5 do
			ridge(
				`Climb{k}`,
				curve[k] + ws.inward * heights[k],
				curve[k + 1] + ws.inward * heights[k + 1],
				0.9 - k * 0.13,
				heights[k] * 0.12 + 0.22
			)
		end
		-- The fork starts inside the shoulder, sweeps away from the main stem,
		-- then turns uphill and disappears into the face before the snow lip.
		local away = runDir * -sway
		local forkBase = curve[2]:Lerp(curve[3], 0.35)
		local reach = 6 + rng:NextNumber() * 3
		local rise = 7 + rng:NextNumber() * 3
		local turn = 3.2 + rng:NextNumber() * 1.6
		local tipRise = 5 + rng:NextNumber() * 2
		local height = math.min(climbTop - 1 - forkBase.Y, rise + tipRise)
		local elbow = forkBase + away * reach + Vector3.yAxis * (height * 0.51)
		local tip = forkBase + away * (reach + turn) + Vector3.yAxis * height
		ridge("Branch1", forkBase + ws.inward * 2.9, elbow + ws.inward * 1.64, 0, 0.45)
		ridge("Branch2", elbow + ws.inward * 1.64, tip - ws.inward * 0.8, 0, 0.29)
		-- the decor and the grove keep off its run
		table.insert(out, { a = c0, b = c1, half = rw / 2 + 1.6, chain = -2 })
		if drape then
			-- Follow a low S through the snow. The inner and outer shoulders turn
			-- independently, so the far end peels away from the crest gradually.
			local gate = spec.side == "gate"
			local runOut = rng:NextNumber()
			local curl = rng:NextNumber()
			local p = curve[6] + ws.inward * heights[6]
			local along = ws.along * sway * sweep
			local awayFromWall = -ws.inward
			local function point(across: number, y: number, drift: number): Vector3
				return head + awayFromWall * across + Vector3.yAxis * y + along * drift
			end
			local function strand(name: string, a: Vector3, b: Vector3, radius: number, roll: number, up: Vector3?)
				local step = b - a
				local normal = up or ws.inward * step.Y + Vector3.yAxis * step:Dot(awayFromWall)
				local frame = CFrame.lookAt((a + b) / 2, b, normal.Unit) * CFrame.Angles(0, 0, sway * math.rad(roll))
				cheeks(name, frame, step.Magnitude + radius * 0.36, 0, radius, 0.76)
			end
			local function wrap(k: number, across: number, y: number, drift: number, radius: number, roll: number)
				local q = point(across, y, drift)
				strand(`Wrap{k}`, p, q, radius, roll)
				p = q
			end
			local ledge = topHi - lip
			local bend = math.max(0, 5 - ledge) * 0.32
			local far = HL.WALL_THICK
			-- Tangent points round each exposed edge. The high line remains
			-- outside the stone and the underside of each cheek grips the snow.
			wrap(1, inner - 2.52 - bend, -2.1, 2.4, 2.83, -13)
			wrap(2, inner - 1.28, 0.93, 4.9, 2.75, 2)
			wrap(3, inner + 1.46, 2.43, 7.23, 2.67, 11)
			local crown = p
			wrap(4, (inner + outer) / 2 - 0.11, 2.22, 8.98, 2.58, -3)
			local split = crown:Lerp(p, 0.6 + runOut * 0.28) - Vector3.yAxis * 0.5
			wrap(5, outer - 1.46, 1.94, 8.18, 2.42, -11)
			local jointDrift, tipDrift = 11.4 + curl, 15.2 + runOut * 1.7
			local _, _, jointCap = slice(ws, head + along * jointDrift, 0.25)
			local _, _, tipCap = slice(ws, head + along * tipDrift, 0.25)
			local drop = if jointCap > 0 then math.min(0, jointCap - topHi) else 0
			local sink = if tipCap > 0 then math.min(drop, tipCap - topHi) else drop
			local joint = point(far * 0.58, 1.16 + drop, jointDrift)
			local endPoint = point(far * (0.61 + curl * 0.09), -0.72 + sink, tipDrift)
			strand("Tine1", split, joint, 1.89, -9, Vector3.yAxis)
			strand("Tine2", joint, endPoint, 1.32, 8, Vector3.yAxis)
			wrap(6, outer + 1.12, 1.06, 5.9, 2.34, -5)
			wrap(7, outer + 2.52 + bend, -1.65, 4.2, 2.28, 11)
			wrap(8, far + 1.98, -ledge - 1.55, 3.89, 2.21, -6)
			wrap(9, far + 1.76, -ledge - 7.4, 4.46, 2.1, -13)
			if gate then
				-- Turn back towards the toe line, clear of the Scar's low ledges.
				wrap(10, far + 1.58, 11.6 - topHi, 2.8, 1.99, 8)
				wrap(11, far + 2.12, 4.65 - topHi, 1.5, 1.91, 3)
				wrap(12, far + 5.15, 1.35 - topHi, 1.25, 1.74, 11)
				wrap(13, far + 10 + runOut, -1.3 - topHi, 0.25, 1.48, -5)
			else
				wrap(10, far - 0.67, -ledge - 13.4 - runOut, 3.65 - curl, 1.83, -10)
			end
		end
	end
	return out
end

-- Root-lifted ground (Studio QA 2026-12-09, D07/D08: flat bare snow): beside some runners, the snow heaved
-- into a low stepped mound of two tiers (0.7 and 1.4 studs, walkable), each tier a patch of square cells
-- in the bloom's tones. In Ground (the field's engine query ignores it): all inside the keep-out round the
-- tree, where no block stands. Returns the mounds as discs for the grove.
Heartwood.MOUND_TIERS = { 0.7, 1.4 }
local function buildMounds(ground: Instance, rng: Rng, runners: { KeepLine }): { KeepDisc }
	local out: { KeepDisc } = {}
	local big = Heartwood.rootLines()
	local tones = Hallow.GROUND_TONES.hallowed
	local k = 0
	for i, l in runners do
		-- every other runner's second segment, on one side
		if i % 3 == 2 then
			local dir = flat(l.b - l.a).Unit
			local side = Vector3.new(-dir.Z, 0, dir.X) * (if rng:NextNumber() < 0.5 then 1 else -1)
			local size = 13 + rng:NextNumber() * 6
			local c = (l.a + l.b) / 2 + side * (l.half + size * 0.3)
			local ok = flatDist(c, HL.TREE) + size * 0.6 < Heartwood.GROVE_OUTER - 4
				and flatDist(c, HL.TREE) - size * 0.6 > Heartwood.TRUNK_KEEP - 6
				and flatDist(c, HL.COURT.centre) > HL.COURT.radius + 10 + size * 0.6
				and flatDist(c, Heartwood.shrineSpot()) > Heartwood.SHRINE_CLEAR + 4 + size * 0.6
				and segDist(c, Vector3.new(HL.GATE_X, 0, HL.RECT.maxZ), HL.TREE) > Heartwood.SIGHT_HALF + size * 0.6
			for _, r in big do
				if segDist(c, r.a, r.b) < r.half + size * 0.6 + 1 then
					ok = false
				end
			end
			for _, d in out do
				if flatDist(c, d.c) < d.r + size * 0.6 + 3 then
					ok = false
				end
			end
			if ok then
				k += 1
				local reach = 0
				for tier, top in Heartwood.MOUND_TIERS do
					local rects, r =
						Biome.patchCells(size * (if tier == 1 then 1 else 0.55), 5200 + k * 37 + tier, nil, false)
					reach = math.max(reach, r)
					local yaw = (k * 0.7 + tier * 0.45) % (math.pi / 2)
					local frame = CFrame.new(c.X, 0, c.Z) * CFrame.Angles(0, yaw, 0)
					for q, rc in rects do
						local hgt = top + 1
						local p = Kit.part(
							ground,
							`Mound{k}_{tier}_{q}`,
							Vector3.new(rc.x1 - rc.x0, hgt, rc.z1 - rc.z0),
							frame * CFrame.new((rc.x0 + rc.x1) / 2, top - hgt / 2, (rc.z0 + rc.z1) / 2),
							tones[math.clamp(rc.tone, 1, #tones)],
							{ material = M.Snow }
						)
						p.MaterialVariant = Hallow.GROUND_VARIANT
						p:SetAttribute("Tone", rc.tone)
					end
				end
				table.insert(out, { c = c, r = reach })
			end
		end
	end
	return out
end

-- Leaf litter (Studio QA 2026-12-09, D07/D08: bare snow round the giant): patches of the bloom's gold
-- tones scattered between the roots inside the keep-out round the tree, off the court, the walk and the
-- mounds (Ground: the field's engine query ignores it).
Heartwood.LITTER = 12
local function buildLitter(ground: Instance, rng: Rng, runners: { KeepLine }, mounds: { KeepDisc })
	local patches = ground:FindFirstChild("Patches") or Kit.folder(ground, "Patches")
	local gold = Hallow.GROUND_TONES.hallowed
	local path = Heartwood.PATH
	local placed: { KeepDisc } = table.clone(mounds)
	local n = 0
	for _ = 1, 200 do
		if n >= Heartwood.LITTER then
			break
		end
		local a = rng:NextNumber() * math.pi * 2
		local p = HL.TREE + Vector3.new(math.cos(a), 0, math.sin(a)) * (64 + rng:NextNumber() * 48)
		local size = 10 + rng:NextNumber() * 12
		local reach = size * 0.75
		local ok = flatDist(p, HL.TREE) + reach <= Heartwood.GROVE_OUTER
			and flatDist(p, HL.TREE) - reach >= 50
			and flatDist(p, HL.COURT.centre) > HL.COURT.radius + 6 + reach
		for i = 1, #path - 1 do
			if segDist(p, path[i], path[i + 1]) < Biome.PATH_WIDTH / 2 + 2 + reach then
				ok = false
			end
		end
		-- not wholly under a runner
		for _, l in runners do
			if segDist(p, l.a, l.b) < l.half then
				ok = false
			end
		end
		for _, d in placed do
			if flatDist(p, d.c) < d.r + reach + 2 then
				ok = false
			end
		end
		if ok then
			n += 1
			local r = patch(patches, `Litter{n}`, p, size, gold, 4700 + n * 29, 0.03)
			table.insert(placed, { c = p, r = r })
		end
	end
end

-- The glow pool at the trunk's foot (Studio QA R2 P06: "no obvious foot glow"; owner 2026-12-09: a golden
-- aura round the tree): the star's light rising through the snow round the foot, in three clumps of uneven
-- size (GLOW_POOL.clumps cells each, at uneven bearings and distances) of square cells of glowing gold of
-- uneven size and turn: two on the court's side under PoolLight, one round the far side under FootLight.
-- Neon, flush (their tops 0.08-0.18 over the snow), not collidable; never on the trunk, a root, a runner, a
-- mound, a grove prop, the walk or the court, nor past TRUNK_KEEP (the grove's ring starts there) nor
-- overlapping another cell. In Ground/Glow (the field's engine query ignores Ground).
-- Studio review of build 54 (A8: the trunk's foot blown out to near-white): at most 10 cells, not 12, smaller
-- (1.2-3.4, were 1.6-4.6), in a warmer amber (no pale yellow-white); the roots leave room for about half
Heartwood.GLOW_POOL = {
	-- per clump: cells, bearing from the court's direction (degrees, then up to `spread` more) and distance
	-- from the trunk's centre (studs, then up to 6 more)
	-- (in the bays: the court's, either side of the walk's sight line, and the one behind the tree)
	clumps = {
		{ cells = 4, az = -14, spread = 10, r = 46 },
		{ cells = 3, az = 26, spread = 10, r = 51 },
		{ cells = 3, az = 172, spread = 16, r = 47 },
	},
	reach = 7, -- studs a clump's cells lie from its seed
	size = { 1.2, 3.4 },
	colors = { hex("#E08A2C"), hex("#EE9A38"), hex("#D27A24") },
}
local function buildGlowPool(
	ground: Instance,
	rng: Rng,
	runners: { KeepLine },
	mounds: { KeepDisc },
	tree: Instance?,
	dressing: Instance?
): number
	local folder = Kit.folder(ground, "Glow")
	folder:SetAttribute("LogicOk", "material: light rising through the snow at the giant tree's foot (its glow pool)")
	local trunk: { BasePart } = {}
	for _, name in { "Trunk1", "Trunk1Facet" } do
		local p = if tree then tree:FindFirstChild(name) else nil
		if p and p:IsA("BasePart") then
			table.insert(trunk, p)
		end
	end
	-- the grove's parts near the foot (their ground boxes)
	local props: { Box } = {}
	if dressing then
		for _, d in dressing:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				local b = boxOf(d)
				if b.lo.Y < 1 and flatDist((b.lo + b.hi) / 2, HL.TREE) < Heartwood.TRUNK_KEEP + 40 then
					table.insert(props, b)
				end
			end
		end
	end
	local lines = Heartwood.rootLines()
	local path = Heartwood.PATH
	local cd = flat(HL.COURT.centre - HL.TREE).Unit
	local base = math.atan2(cd.Z, cd.X)
	local cfg = Heartwood.GLOW_POOL
	local cells: { { c: Vector3, h: number } } = {}
	-- whether a cell at `c` (half diagonal `h`) is clear
	local function free(c: Vector3, h: number): boolean
		local d = flatDist(c, HL.TREE)
		if d + h > Heartwood.TRUNK_KEEP - 1 then
			return false
		end
		for _, p in trunk do
			local o = p.CFrame:PointToObjectSpace(Vector3.new(c.X, p.Position.Y, c.Z))
			if math.abs(o.X) < p.Size.X / 2 + h + 0.4 and math.abs(o.Z) < p.Size.Z / 2 + h + 0.4 then
				return false
			end
		end
		for _, l in lines do
			if segDist(c, l.a, l.b) < l.half + h then
				return false
			end
		end
		for _, l in runners do
			if segDist(c, l.a, l.b) < l.half + h then
				return false
			end
		end
		for _, m in mounds do
			if flatDist(c, m.c) < m.r + h then
				return false
			end
		end
		for _, b in props do
			if c.X + h > b.lo.X and c.X - h < b.hi.X and c.Z + h > b.lo.Z and c.Z - h < b.hi.Z then
				return false
			end
		end
		if flatDist(c, HL.COURT.centre) < HL.COURT.radius + 2 + h then
			return false
		end
		for i = 1, #path - 1 do
			if segDist(c, path[i], path[i + 1]) < Biome.PATH_WIDTH / 2 + 2 + h then
				return false
			end
		end
		for _, q in cells do
			if flatDist(c, q.c) < q.h + h + 0.6 then
				return false
			end
		end
		return true
	end
	local n = 0
	for k, cl in cfg.clumps do
		local a = base + math.rad(cl.az + rng:NextNumber() * cl.spread)
		local seed = HL.TREE + Vector3.new(math.cos(a), 0, math.sin(a)) * (cl.r + rng:NextNumber() * 6)
		local turn = rng:NextNumber() * math.pi / 2
		local made = 0
		for _ = 1, 60 do
			if made >= cl.cells then
				break
			end
			local s = lerp(cfg.size[1], cfg.size[2], rng:NextNumber() ^ 1.4)
			local sz = Vector3.new(s, 0.4, s * (0.75 + rng:NextNumber() * 0.4))
			local h = math.sqrt(sz.X * sz.X + sz.Z * sz.Z) / 2
			-- the first cell at the seed, the rest round it (nearer the seed more often)
			local off = if made == 0
				then Vector3.zero
				else Vector3.new(rng:NextNumber() - 0.5, 0, rng:NextNumber() - 0.5) * 2 * cfg.reach * rng:NextNumber()
			local c = seed + off
			if free(c, h) then
				made += 1
				n += 1
				local top = 0.08 + rng:NextNumber() * 0.1
				table.insert(cells, { c = c, h = h })
				Kit.part(
					folder,
					`Cell{k}_{made}`,
					sz,
					CFrame.new(c.X, top - sz.Y / 2, c.Z) * CFrame.Angles(0, turn + (rng:NextNumber() - 0.5) * 1.1, 0),
					cfg.colors[1 + (n % #cfg.colors)],
					{ material = M.Neon, collide = false, query = false, castShadow = false }
				)
			end
		end
	end
	return n
end

-- The infection (owner 2026-12-09: "the tree zone must have everything yellow, like it's fully infected
-- there"): the ground is gold (GROUND and the bloom patches), the walls, the land beyond them and the grove's
-- props are tinted towards the star's gold, pale and cold colours most (a white flower, a pearl crystal, a
-- grey stone), warm ones a little, each keeping its value (the props stay readable against the ground);
-- the court (the Great Ice's stage) and the ice blocks keep theirs. INFECT: each group's share.
Heartwood.INFECT = { gold = hex("#F2B94A"), dressing = 0.6, walls = 0.5, backdrop = 0.45, gate = 0.4 }
local function infected(c: Color3, k: number): Color3
	local _, s, v = c:ToHSV()
	local cold = c.B > c.R
	local amt = math.clamp(k * (if cold then 1 else 0.55) * (1 - s * 0.5), 0, 0.85)
	local h0, s0 = Heartwood.INFECT.gold:ToHSV()
	return c:Lerp(Color3.fromHSV(h0, s0, math.clamp(v, 0.55, 0.97)), amt)
end
local function infect(folder: Instance?, k: number)
	if not folder then
		return
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and d.Material ~= M.Neon and d.Transparency < 1 then
			d.Color = infected(d.Color, k)
		end
	end
end
-- Root bows over the walk were removed (owner 2026-12-10, image 42: "remove these two root arches").

-- Two lanterns beside the walk from the gate to the court (path furniture: Dressing.Furniture, square to
-- the walk, Walkways' clearances), one on each side. The walk is short (the court is 73 studs from the
-- gate; legs of about 23 and 32 studs), so they keep only off the gate's passage, the arrival spot and the
-- court, not the decor's wider keep-outs, and stand on different legs (Props.LAMP_SPACING 20 apart). The
-- spots in order of preference (`walk`, `t` studs along it from its centre, `side` across it); the first
-- that fits on each side is used.
Heartwood.WALK_LAMP_SPOTS = {
	-- (12 along, not 6: the root bow over the walk's middle leaned into the lantern at 6, World.spec)
	{ walk = "Path2", t = 12, side = 1 },
	{ walk = "Path2", t = 6, side = 1 },
	{ walk = "Path1", t = 4, side = -1 },
	{ walk = "Path1", t = -3, side = -1 },
	{ walk = "Path2", t = -6, side = -1 },
	{ walk = "Path2", t = 0, side = 1 },
	{ walk = "Path1", t = 4, side = 1 },
}
Heartwood.WALK_LAMPS = 2
local function buildWalkLamps(m: Instance, dressing: Instance, b: Biomes.Biome)
	local style = Scenery.STYLE[b.id]
	local function blocked(p: Vector3): boolean
		return p.Z > HL.RECT.maxZ - 6
			or flatDist(p, HL.ARRIVAL.Position) < 6
			or flatDist(p, HL.COURT.centre) < HL.COURT.radius + 2
	end
	local L = Walkways.layout(m, dressing, if style then style.props else nil, blocked)
	-- the tree's and the roots' boxes span the crown (516 across) and the root fan: the lanterns keep
	-- their touch distance from everything else (the roots end 98+ studs from the walk)
	local tree, roots = m:FindFirstChild(Heartwood.TREE_NAME), m:FindFirstChild(Heartwood.ROOTS_NAME)
	local boxes = {}
	for _, bx in L.boxes do
		if not (bx.inst and (bx.inst == tree or bx.inst == roots)) then
			table.insert(boxes, bx)
		end
	end
	L.boxes = boxes
	local used: { [number]: boolean } = {}
	for _, spec in Heartwood.WALK_LAMP_SPOTS do
		if #L.lamps < Heartwood.WALK_LAMPS and not used[spec.side] then
			local p, along = Walkways.beside(Walkways.find(L, spec.walk), spec.t, spec.side)
			if Walkways.lamp(L, p, along) then
				used[spec.side] = true
			end
		end
	end
	Walkways.clear(L)
end

local function buildDecor(
	m: Instance,
	rng: Rng,
	b: Biomes.Biome,
	blocked: (Vector3, number) -> boolean,
	runners: { KeepLine },
	mounds: { KeepDisc }
)
	local dressing = Kit.folder(m, "Dressing")
	local field = Hallow.newField(HL.TREE, b.seed + 5)
	field.reach = Heartwood.BLOOM_REACH
	field.area = { origin = HL.CENTRE, hx = HL.WIDTH / 2, hz = HL.LENGTH / 2 }
	for _, pk in Heartwood.POCKETS do
		table.insert(field.pockets, { c = pk.c, r = pk.r })
	end
	-- the tree has its own lights and motes: the decor adds none (Hallow's caps, filled far away)
	for i = 1, Hallow.MAX_MOTES do
		table.insert(field.motes, Vector3.new(0, -1000, i * 1000))
	end
	for i = 1, Hallow.MAX_LIGHTS do
		table.insert(field.lights, Vector3.new(0, -1000, i * 1000))
	end
	Scenery.setHallow(field)
	-- (and off the roots that wind across the zone: owner 2026-12-09)
	local function offRoots(p: Vector3, margin: number): boolean
		for _, l in runners do
			if segDist(p, l.a, l.b) < l.half + margin then
				return false
			end
		end
		return true
	end
	local function decorBlocked(p: Vector3): boolean
		return blocked(p, 3) or not offRoots(p, 4)
	end
	Hallow.pocketWoods(
		dressing,
		field,
		rng,
		function(kind: string, into: Instance, name: string, pos: Vector3, yaw: number, s: number): Model
			-- owner 2026-12-09: no small decor ponds outside the hub. The pocket's pond spot (its rim kept
			-- clear by Hallow) takes a mossy boulder of the woodland instead, at the same place in the order.
			if kind == "frozenPond" then
				return Scenery.place("boulder", into, "PondBoulder", pos, yaw, 1.9 + s, b, rng)
			end
			return Scenery.place(kind, into, name, pos, yaw, s, b, rng)
		end,
		decorBlocked
	)
	local clusters = Kit.folder(dressing, "Clumps")
	for i, c in Heartwood.CLUMPS do
		local p = c + Vector3.new((rng:NextNumber() - 0.5) * 10, 0, (rng:NextNumber() - 0.5) * 10)
		-- (a clump spreads its companions up to about 10 studs round its hero)
		if not decorBlocked(p) and offRoots(p, 12) then
			Scenery.cluster(clusters, `Clump{i}`, b, p, rng)
		end
	end
	buildGrove(dressing, rng, b, runners, mounds)
	Scenery.setHallow(nil)
	-- props off the walls and everything the decor keeps clear of (world/Bounds, as in the zones)
	local wallTop = Biome.wallTopMin(HL.ZONE)
	Bounds.keepDecorOff(
		dressing,
		Bounds.heartwood(),
		{ north = wallTop, south = wallTop, west = wallTop, east = wallTop },
		{
			blocked = decorBlocked,
			lintRoot = m,
			centre = HL.CENTRE,
		}
	)
	buildWalkLamps(m, dressing, b)
end

-- ---------------------------------------------------------------------------------------------------

-- The block field Systems/Ice reads (IceSpawnLogic attributes; HeartwoodLayout.fieldSpot keeps the
-- court and the roots clear).
local function buildField(m: Instance, path: { Vector3 })
	local field: IceSpawnLogic.Field = {
		biome = HL.ZONE,
		origin = HL.CENTRE,
		halfX = HL.WIDTH / 2,
		halfZ = HL.LENGTH / 2,
		path = path,
		pathWidth = Biome.PATH_WIDTH,
		landmark = HL.TREE,
		landmarkRadius = HL.ROOT_REACH,
	}
	local folder = Kit.folder(m, "Field")
	for name, value in IceSpawnLogic.toAttributes(field) do
		folder:SetAttribute(name, value)
	end
	folder:SetAttribute("Part", HL.PART)
	folder:SetAttribute("Blocks", HL.FIELD_BLOCKS)
	CollectionService:AddTag(folder, HL.FIELD_TAG)
end

-- Builds the Heartwood into `m` (Bounds.buildHeartwood's model). `scar`: the Scar's built model (its far
-- wall's parts, which the stubs and the gate meet). Returns `m`.
-- The Hidden Shrine's anchor (owner 2026-12-09: sec.shrineBell moved from the crater's rim to the keeper's
-- shrine): a Configuration in the world root's SecretAnchors folder as world/Secrets writes them (At: the
-- bell, the prompt's part; Area: the Heartwood's zone; Part: "inner"; Kind: the shrine's PropKind; Prompt), which
-- World.install moves to ServerStorage. An anchor of the same name already there (the crater's, before its
-- prop was removed) gives way to this one.
local function shrineAnchor(m: Model)
	local shrine = m:FindFirstChild("KeeperShrine", true)
	local bell = if shrine then shrine:FindFirstChild("Bell") else nil
	local root = m.Parent
	if not (shrine and bell and bell:IsA("BasePart") and root) then
		m:SetAttribute("ShrineAnchor", "missing")
		return
	end
	local folder = Secrets.anchorsOf(root)
	local old = folder:FindFirstChild(Heartwood.SHRINE_SECRET)
	if old then
		-- until the crater branch removes the crater's shrine from world/Secrets (Secrets.UNHOSTED there):
		-- its anchor goes and its prompt with it, so the secret and its one "Ring" prompt are in one place
		local at = old:GetAttribute("At")
		local biomes = root:FindFirstChild("Biomes")
		local scar = if biomes then biomes:FindFirstChild(`Biome_{HL.ZONE}`) else nil
		if typeof(at) == "Vector3" and scar then
			for _, d in scar:GetDescendants() do
				local holder = d.Parent
				if
					d:IsA("ProximityPrompt")
					and holder
					and holder:IsA("BasePart")
					and (holder.Position - at).Magnitude < 0.75
				then
					d:Destroy()
					break
				end
			end
		end
		old:Destroy()
	end
	local c = Instance.new("Configuration")
	c.Name = Heartwood.SHRINE_SECRET
	c:SetAttribute("At", bell.Position)
	c:SetAttribute("Area", HL.ZONE)
	c:SetAttribute("Part", HL.PART) -- the Heartwood (world/LogicLint checks it there)
	c:SetAttribute("Kind", shrine:GetAttribute("PropKind"))
	c:SetAttribute("Prompt", true)
	c.Parent = folder
end

function Heartwood.build(m: Model, scar: Instance?): Model
	local b = Biomes.byId[HL.ZONE]
	local seed = b.seed * 7 + 147
	local function stream(k: number): Random
		return Random.new(seed + k * 7919)
	end
	local wasSquare = Kit.square
	Kit.square = true
	Scenery.resetRegistry()
	Props.resetLamps()

	-- decor and patches stay off the gate, the path, the court, the tree and its roots and the view
	local path = Heartwood.PATH
	local gateTip = Vector3.new(HL.GATE_X, 0, HL.RECT.maxZ)
	local function blocked(p: Vector3, r: number): boolean
		if math.abs(p.X - HL.GATE_X) < HL.GATE_WIDTH / 2 + 16 + r and p.Z > HL.RECT.maxZ - 34 - r then
			return true
		end
		for i = 1, #path - 1 do
			if segDist(p, path[i], path[i + 1]) < Biome.PATH_WIDTH / 2 + 5 + r then
				return true
			end
		end
		if flatDist(p, HL.COURT.centre) < HL.COURT.radius + 10 + r then
			return true
		end
		if flatDist(p, HL.TREE) < HL.ROOT_REACH + 10 + r then
			return true
		end
		return segDist(p, gateTip, HL.TREE) < Heartwood.SIGHT_HALF + r
	end

	local around: { Box } = scarWallBoxes(scar)
	buildWalls(m, around, stream(1), b)
	local gate = m:FindFirstChild("Gate")
	if gate and gate:IsA("Model") then
		buildGate(gate, around, stream(2), Biome.wallTopMin(HL.ZONE) + 5, b)
	end
	buildBackdrop(m, stream(3), b)
	buildGround(m, stream(4), blocked)
	local pathPts = buildPath(m)
	buildCourt(m)
	buildTree(m, stream(5))
	local roots = buildRoots(m, stream(6))
	-- the grove's ground (Studio QA 2026-12-09, D07/D08): surface roots, root-lifted snow and leaf litter
	local runners = buildRunners(roots, stream(8), around, scar)
	local ground = m:FindFirstChild("Ground") :: Instance
	local mounds = buildMounds(ground, stream(9), runners)
	buildLitter(ground, stream(10), runners, mounds)
	buildDecor(m, stream(7), b, blocked, runners, mounds)
	-- the glow pool at the trunk's foot (Studio QA R2 P06), round the grove's props (its own stream: the
	-- other groups' layouts are unchanged)
	local glowCells = buildGlowPool(
		ground,
		stream(12),
		runners,
		mounds,
		m:FindFirstChild(Heartwood.TREE_NAME),
		m:FindFirstChild("Dressing")
	)
	m:SetAttribute("GlowCells", glowCells)
	-- Keep the warm tint on the wall, but reserve golden veins for living wood.
	local I = Heartwood.INFECT
	infect(m:FindFirstChild("Dressing"), I.dressing)
	infect(m:FindFirstChild("Walls"), I.walls)
	infect(m:FindFirstChild("Backdrop"), I.backdrop)
	infect(m:FindFirstChild("Gate"), I.gate)
	if Secrets.ENABLED then
		shrineAnchor(m)
	end
	-- stream(11) was the root bows' (removed 2026-12-10); kept unused so later streams keep their numbers
	buildField(m, pathPts)

	Kit.square = wasSquare
	return m
end

-- Far views (Studio QA 2026-12-09, V38 and V41) -------------------------------------------------------
-- The two far cameras see the crown over the Radiant Scar, past its star beam and the debris floating over
-- the crater. `Heartwood.viewContext` collects from a built world (World.buildDetached's root or the
-- installed Workspace.World) the crown's parts (the tree without its trunk and seams), the beam's parts
-- (the light column in slices, and every part of a `Floating` model in the Scar), the column's glow (a
-- camera-facing Beam: `farView` stands it as slices turned to face the eye, each as wide as the glow at
-- its wider end) and every other visible part of the Polar Expanse (when built), the Scar and the
-- Heartwood.
-- `Heartwood.farView` measures one camera against them by geometry alone (every part as its box; no
-- raycast and no CanQuery, so it gives the same kind of answer in Studio and offline):
--   * eyeGap: studs from the eye to the nearest visible part (V41: the old Polar camera stood in an ice
--     block in Studio's layout);
--   * hidden (of samples): crown samples (each crown part's centre) whose line from the eye meets a part
--     that is not the tree (walls, landmarks, the beam, the debris), hiddenBy names them;
--   * overlaps: beam parts whose screen outline (VIEW_W x VIEW_H, VIEW_FOV) meets a crown part's outline
--     while some of it lies nearer than that crown part: the beam or the debris crossing the crown. Every
--     part counts as its whole box, so it is stricter than tools/sim/heartwood_sight's per-pixel rays;
--     gapPx is a lower bound of the narrowest screen gap between a beam part and a crown part.
Heartwood.VIEW_W = 1280
Heartwood.VIEW_H = 720
Heartwood.VIEW_FOV = 70 -- vertical, degrees (the Roblox default)
Heartwood.EYE_CLEAR = 2 -- studs a camera's eye keeps from every visible part
Heartwood.EYE_Y = 7 -- a far camera's eye height (a standing player's view, a little high)
-- Studio QA 2026-12-09 (H06: the Polar eye 2 studs in front of a pine that filled half the frame; D06: the
-- shelf camera inside a root): a camera's frame keeps clear too. Rays on a FRAME_COLS x FRAME_ROWS grid over
-- the middle FRAME_SPAN of the frame may meet a part nearer than NEAR_CLEAR studs in at most NEAR_SHARE of
-- cases (parts whose top lies 2.5 studs or more below the eye are floor and do not count).
Heartwood.NEAR_CLEAR = 24
Heartwood.NEAR_SHARE = 0.1
-- the share of a frame the ground or root under a camera's eye may fill within NEAR_CLEAR (a camera on a
-- root: its lowest row of samples; Studio QA R2 2026-12-09, root_top showed half a frame of root)
Heartwood.GROUND_SHARE = 0.25
Heartwood.FRAME_COLS = 9
Heartwood.FRAME_ROWS = 5
Heartwood.FRAME_SPAN = 0.7
Heartwood.BEAM_SLICE = 20 -- studs: the light column is measured in slices this long

type ViewBox = {
	x: number,
	y: number,
	z: number,
	-- the box's right, up and back axes (world)
	ax: number,
	ay: number,
	az: number,
	bx: number,
	by: number,
	bz: number,
	cx: number,
	cy: number,
	cz: number,
	hx: number,
	hy: number,
	hz: number,
	rad: number,
	name: string,
}
export type Glow = { foot: Vector3, head: Vector3, w0: number, w1: number, name: string }
-- (trunk: the tree's trunk segments, solid for a camera's clearance; R2 2026-12-09, root_top)
export type ViewContext = { crown: { ViewBox }, beam: { ViewBox }, solid: { ViewBox }, trunk: { ViewBox }, glow: Glow? }
export type FarView = {
	eyeGap: number,
	samples: number,
	hidden: number,
	hiddenBy: { [string]: number },
	overlaps: number,
	gapPx: number,
	gapPair: string, -- the beam part and the crown part at gapPx ("" when none)
	nearBlocked: number, -- share of the frame's rays meeting a part within NEAR_CLEAR (not floor)
}

local function viewBox(cf: CFrame, size: Vector3, grow: number, name: string): ViewBox
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local hx, hy, hz = size.X / 2 + grow, size.Y / 2 + grow, size.Z / 2 + grow
	return {
		x = x,
		y = y,
		z = z,
		ax = r00,
		ay = r10,
		az = r20,
		bx = r01,
		by = r11,
		bz = r21,
		cx = r02,
		cy = r12,
		cz = r22,
		hx = hx,
		hy = hy,
		hz = hz,
		rad = math.sqrt(hx * hx + hy * hy + hz * hz),
		name = name,
	}
end

-- The glow ribbon in slices of at most BEAM_SLICE studs, each turned to face the eye.
local function glowSlices(g: Glow, eye: Vector3): { ViewBox }
	local along = g.head - g.foot
	local len = along.Magnitude
	local a = along.Unit
	local n = math.max(1, math.ceil(len / Heartwood.BEAM_SLICE))
	local out: { ViewBox } = {}
	for i = 1, n do
		local c = g.foot + a * ((i - 0.5) * len / n)
		local toEye = eye - c
		local facing = toEye - a * toEye:Dot(a)
		if facing.Magnitude > 1e-6 then
			local nrm = facing.Unit
			local side = a:Cross(nrm)
			-- as wide as the glow at the slice's wider end
			local w = math.max(g.w0 + (g.w1 - g.w0) * (i - 1) / n, g.w0 + (g.w1 - g.w0) * i / n)
			local cf = CFrame.fromMatrix(c, side, a, nrm)
			table.insert(out, viewBox(cf, Vector3.new(w, len / n, 0.2), 0, g.name))
		end
	end
	return out
end

-- The part in slices of at most `step` studs along its longest axis, each grown by `grow`.
local function sliced(p: BasePart, step: number, grow: number): { ViewBox }
	local s = p.Size
	local axis = if s.X >= s.Y and s.X >= s.Z then Vector3.xAxis elseif s.Y >= s.Z then Vector3.yAxis else Vector3.zAxis
	local len = s:Dot(axis)
	local n = math.max(1, math.ceil(len / step))
	local piece = s - axis * len + axis * (len / n)
	local out: { ViewBox } = {}
	for i = 1, n do
		local cf = p.CFrame * CFrame.new(axis * (-len / 2 + (i - 0.5) * len / n))
		table.insert(out, viewBox(cf, piece, grow, p:GetFullName()))
	end
	return out
end

-- One slab of the ray-box test: the ray's parameter interval inside the slab |t f - e| <= h, cut into t0..t1.
local function slab(e: number, f: number, h: number, t0: number, t1: number): (number, number)
	if math.abs(f) < 1e-9 then
		if math.abs(e) > h then
			return 1, 0
		end
		return t0, t1
	end
	local u, v = (e - h) / f, (e + h) / f
	if u > v then
		u, v = v, u
	end
	return math.max(t0, u), math.min(t1, v)
end

-- Whether the ray from (ox, oy, oz) along the unit (dx, dy, dz) meets the box within tmax.
local function rayMeets(
	b: ViewBox,
	ox: number,
	oy: number,
	oz: number,
	dx: number,
	dy: number,
	dz: number,
	tmax: number
): boolean
	local px, py, pz = b.x - ox, b.y - oy, b.z - oz
	local proj = px * dx + py * dy + pz * dz
	if proj < -b.rad or proj > tmax + b.rad or px * px + py * py + pz * pz - proj * proj > b.rad * b.rad then
		return false
	end
	local t0, t1 = 0, tmax
	t0, t1 = slab(px * b.ax + py * b.ay + pz * b.az, dx * b.ax + dy * b.ay + dz * b.az, b.hx, t0, t1)
	if t0 > t1 then
		return false
	end
	t0, t1 = slab(px * b.bx + py * b.by + pz * b.bz, dx * b.bx + dy * b.by + dz * b.bz, b.hy, t0, t1)
	if t0 > t1 then
		return false
	end
	t0, t1 = slab(px * b.cx + py * b.cy + pz * b.cz, dx * b.cx + dy * b.cy + dz * b.cz, b.hz, t0, t1)
	return t0 <= t1
end

-- Distance from (qx, qy, qz) to the box (0 inside it).
local function boxGap(b: ViewBox, qx: number, qy: number, qz: number): number
	local px, py, pz = qx - b.x, qy - b.y, qz - b.z
	local u = math.max(math.abs(px * b.ax + py * b.ay + pz * b.az) - b.hx, 0)
	local v = math.max(math.abs(px * b.bx + py * b.by + pz * b.bz) - b.hy, 0)
	local w = math.max(math.abs(px * b.cx + py * b.cy + pz * b.cz) - b.hz, 0)
	return math.sqrt(u * u + v * v + w * w)
end

-- The box's top (world Y).
local function boxTop(b: ViewBox): number
	return b.y + b.hx * math.abs(b.ay) + b.hy * math.abs(b.by) + b.hz * math.abs(b.cy)
end

-- Studs from the eye to the nearest box of `lists` (math.huge when none).
local function eyeGapOf(lists: { { ViewBox } }, eye: Vector3): number
	local gap = math.huge
	for _, list in lists do
		for _, b in list do
			local dx, dy, dz = b.x - eye.X, b.y - eye.Y, b.z - eye.Z
			if math.sqrt(dx * dx + dy * dy + dz * dz) - b.rad < gap then
				gap = math.min(gap, boxGap(b, eye.X, eye.Y, eye.Z))
			end
		end
	end
	return gap
end

-- The share of the frame's rays (Heartwood.FRAME_COLS x FRAME_ROWS over its middle FRAME_SPAN) that meet a
-- box of `lists` within `near` studs. Floor (a top 2.5 studs or more below the eye) and boxes `skip` names
-- do not count.
local function frameBlocked(
	lists: { { ViewBox } },
	cf: CFrame,
	near: number,
	skip: ((ViewBox) -> boolean)?,
	low: boolean?
): number
	local eye = cf.Position
	local ex, ey, ez = eye.X, eye.Y, eye.Z
	local close: { ViewBox } = {}
	for _, list in lists do
		for _, b in list do
			local dx, dy, dz = b.x - ex, b.y - ey, b.z - ez
			if
				math.sqrt(dx * dx + dy * dy + dz * dz) - b.rad < near
				and (low or boxTop(b) > ey - 2.5)
				and not (skip and skip(b))
			then
				table.insert(close, b)
			end
		end
	end
	if #close == 0 then
		return 0
	end
	local th = math.tan(math.rad(Heartwood.VIEW_FOV / 2))
	local tw = th * Heartwood.VIEW_W / Heartwood.VIEW_H
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local hits, n = 0, 0
	for i = 0, Heartwood.FRAME_COLS - 1 do
		for j = 0, Heartwood.FRAME_ROWS - 1 do
			local sx = (i / (Heartwood.FRAME_COLS - 1) * 2 - 1) * Heartwood.FRAME_SPAN * tw
			local sy = (j / (Heartwood.FRAME_ROWS - 1) * 2 - 1) * Heartwood.FRAME_SPAN * th
			local d = (L + R * sx + U * sy).Unit
			n += 1
			for _, b in close do
				if rayMeets(b, ex, ey, ez, d.X, d.Y, d.Z, near) then
					hits += 1
					break
				end
			end
		end
	end
	return hits / n
end

-- A box's outline on the screen: the convex hull of its eight projected corners (exact for a box), its
-- bounding rectangle and its depth range. `all`: a corner lies behind the eye, so it may cover anything.
type ScreenShape = {
	xs: { number },
	ys: { number },
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	near: number,
	far: number,
	all: boolean,
}

-- The convex hull (anticlockwise, Andrew's monotone chain) of the points.
local function hull(px: { number }, py: { number }): ({ number }, { number })
	local idx: { number } = {}
	for i = 1, #px do
		idx[i] = i
	end
	table.sort(idx, function(a: number, b: number): boolean
		return px[a] < px[b] or (px[a] == px[b] and py[a] < py[b])
	end)
	local hx: { number }, hy: { number } = {}, {}
	local function cross(ox: number, oy: number, ax: number, ay: number, bx: number, by: number): number
		return (ax - ox) * (by - oy) - (ay - oy) * (bx - ox)
	end
	local function walk(from: number, to: number, step: number, keep: number)
		for k = from, to, step do
			local i = idx[k]
			while #hx >= keep + 2 and cross(hx[#hx - 1], hy[#hy - 1], hx[#hx], hy[#hy], px[i], py[i]) <= 0 do
				table.remove(hx)
				table.remove(hy)
			end
			table.insert(hx, px[i])
			table.insert(hy, py[i])
		end
	end
	walk(1, #idx, 1, 0)
	local lower = #hx
	walk(#idx - 1, 1, -1, lower - 1)
	table.remove(hx)
	table.remove(hy)
	return hx, hy
end

-- The box's outline from the camera (eye e, right R, up U, look L, focal f, in pixels of VIEW_W x VIEW_H).
local function screenShape(b: ViewBox, e: Vector3, R: Vector3, U: Vector3, L: Vector3, f: number): ScreenShape
	local px: { number }, py: { number } = {}, {}
	local near, far = math.huge, -math.huge
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local vx = b.x + (b.ax * sx * b.hx + b.bx * sy * b.hy + b.cx * sz * b.hz) - e.X
				local vy = b.y + (b.ay * sx * b.hx + b.by * sy * b.hy + b.cy * sz * b.hz) - e.Y
				local vz = b.z + (b.az * sx * b.hx + b.bz * sy * b.hy + b.cz * sz * b.hz) - e.Z
				local depth = vx * L.X + vy * L.Y + vz * L.Z
				if depth <= 0.1 then
					local h = math.huge
					return { xs = {}, ys = {}, x0 = -h, x1 = h, y0 = -h, y1 = h, near = 0, far = h, all = true }
				end
				table.insert(px, Heartwood.VIEW_W / 2 + f * (vx * R.X + vy * R.Y + vz * R.Z) / depth)
				table.insert(py, Heartwood.VIEW_H / 2 - f * (vx * U.X + vy * U.Y + vz * U.Z) / depth)
				near, far = math.min(near, depth), math.max(far, depth)
			end
		end
	end
	local xs, ys = hull(px, py)
	local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
	for i = 1, #xs do
		x0, x1 = math.min(x0, xs[i]), math.max(x1, xs[i])
		y0, y1 = math.min(y0, ys[i]), math.max(y1, ys[i])
	end
	return { xs = xs, ys = ys, x0 = x0, x1 = x1, y0 = y0, y1 = y1, near = near, far = far, all = false }
end

-- The separation of two outlines (pixels, > 0 apart, <= 0 they meet): the widest gap along any edge
-- normal of either (the separating-axis test, exact for whether convex outlines meet; when apart, a lower
-- bound of their distance). The bounding rectangles answer first when they are apart.
local function separation(a: ScreenShape, b: ScreenShape): number
	if a.all or b.all then
		return -math.huge
	end
	local rect = math.max(a.x0 - b.x1, b.x0 - a.x1, a.y0 - b.y1, b.y0 - a.y1)
	if rect > 0 then
		return rect
	end
	local best = -math.huge
	for _, s in { a, b } do
		local n = #s.xs
		for i = 1, n do
			local j = i % n + 1
			local nx, ny = s.ys[j] - s.ys[i], s.xs[i] - s.xs[j]
			local nl = math.sqrt(nx * nx + ny * ny)
			if nl > 1e-9 then
				nx, ny = nx / nl, ny / nl
				local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
				for k = 1, #a.xs do
					local d = a.xs[k] * nx + a.ys[k] * ny
					a0, a1 = math.min(a0, d), math.max(a1, d)
				end
				for k = 1, #b.xs do
					local d = b.xs[k] * nx + b.ys[k] * ny
					b0, b1 = math.min(b0, d), math.max(b1, d)
				end
				best = math.max(best, b0 - a1, a0 - b1)
			end
		end
	end
	return best
end

-- The parts the far views are measured against, from a built world (see above). Needs the Scar and the
-- Heartwood; the Polar Expanse is used when it is there.
function Heartwood.viewContext(world: Instance): ViewContext
	local scarBiome = Biomes.byId[HL.ZONE]
	local biomes = world:FindFirstChild("Biomes")
	local scar = if biomes then biomes:FindFirstChild(`Biome_{HL.ZONE}`) else nil
	local polar = if biomes then biomes:FindFirstChild(`Biome_{Biomes.list[scarBiome.index - 1].id}`) else nil
	local hw = world:FindFirstChild("Heartwood")
	local tree = if hw then hw:FindFirstChild(Heartwood.TREE_NAME) else nil
	assert(scar and hw and tree, "Heartwood.viewContext needs the built Radiant Scar and Heartwood")
	local ctx: ViewContext = { crown = {}, beam = {}, solid = {}, trunk = {}, glow = nil }
	for _, d in tree:GetDescendants() do
		if d:IsA("BasePart") and string.match(d.Name, "^Trunk") then
			table.insert(ctx.trunk, viewBox(d.CFrame, d.Size, 0, d:GetFullName()))
		end
		if
			d:IsA("BasePart")
			and d.Transparency < 0.95
			and not string.match(d.Name, "^Trunk")
			and not string.match(d.Name, "^Seam")
		then
			table.insert(ctx.crown, viewBox(d.CFrame, d.Size, 0, d:GetFullName()))
		end
	end
	local lightColumn = scar:FindFirstChild("LightColumn", true)
	local column = if lightColumn then lightColumn:FindFirstChild("Column") else nil
	local function floating(p: Instance): boolean
		local a = p.Parent
		while a and a ~= scar do
			if a:GetAttribute("Floating") ~= nil then
				return true
			end
			a = a.Parent
		end
		return false
	end
	for _, zone in { polar, scar, hw } do
		if zone then
			for _, d in zone:GetDescendants() do
				if d:IsA("BasePart") and not d:IsDescendantOf(tree) then
					if d == column and d:IsA("BasePart") then
						for _, piece in sliced(d, Heartwood.BEAM_SLICE, 0) do
							table.insert(ctx.beam, piece)
						end
						local glow = d:FindFirstChildWhichIsA("Beam")
						local a0 = if glow then glow.Attachment0 else nil
						local a1 = if glow then glow.Attachment1 else nil
						if glow and a0 and a1 then
							ctx.glow = {
								foot = d.CFrame * a0.Position,
								head = d.CFrame * a1.Position,
								w0 = glow.Width0,
								w1 = glow.Width1,
								name = glow:GetFullName(),
							}
						end
					elseif d.Transparency < 0.95 then
						local list = if zone == scar and floating(d) then ctx.beam else ctx.solid
						table.insert(list, viewBox(d.CFrame, d.Size, 0, d:GetFullName()))
					end
				end
			end
		end
	end
	return ctx
end

-- Measures one camera (see above).
function Heartwood.farView(ctx: ViewContext, cf: CFrame): FarView
	local eye = cf.Position
	local ex, ey, ez = eye.X, eye.Y, eye.Z
	local out: FarView = {
		eyeGap = math.huge,
		samples = #ctx.crown,
		hidden = 0,
		hiddenBy = {},
		overlaps = 0,
		gapPx = math.huge,
		gapPair = "",
		nearBlocked = frameBlocked({ ctx.solid, ctx.beam, ctx.trunk }, cf, Heartwood.NEAR_CLEAR),
	}
	-- the eye's room: the nearest visible part (a box's centre distance less its radius is a lower bound)
	for _, list in { ctx.solid, ctx.beam, ctx.trunk } do
		for _, b in list do
			local dx, dy, dz = b.x - ex, b.y - ey, b.z - ez
			if math.sqrt(dx * dx + dy * dy + dz * dz) - b.rad < out.eyeGap then
				out.eyeGap = math.min(out.eyeGap, boxGap(b, ex, ey, ez))
			end
		end
	end
	if out.samples == 0 then
		return out
	end
	-- the crown's cone from the eye, then the parts inside it
	local mx, my, mz = 0, 0, 0
	for _, c in ctx.crown do
		mx, my, mz = mx + c.x, my + c.y, mz + c.z
	end
	local lx, ly, lz = mx / out.samples - ex, my / out.samples - ey, mz / out.samples - ez
	local ll = math.sqrt(lx * lx + ly * ly + lz * lz)
	lx, ly, lz = lx / ll, ly / ll, lz / ll
	local tanA, reach = 0, 0
	for _, c in ctx.crown do
		local vx, vy, vz = c.x - ex, c.y - ey, c.z - ez
		local along = vx * lx + vy * ly + vz * lz
		local perp = math.sqrt(math.max(vx * vx + vy * vy + vz * vz - along * along, 0))
		tanA = math.max(tanA, perp / math.max(along, 1))
		reach = math.max(reach, along)
	end
	-- the beam's parts and, for this eye, its glow
	local beamNow: { ViewBox } = table.clone(ctx.beam)
	if ctx.glow then
		for _, piece in glowSlices(ctx.glow, eye) do
			table.insert(beamNow, piece)
		end
	end
	local near: { ViewBox } = {}
	for _, list in { beamNow, ctx.solid } do
		for _, b in list do
			local vx, vy, vz = b.x - ex, b.y - ey, b.z - ez
			local along = vx * lx + vy * ly + vz * lz
			if along > -b.rad and along < reach + b.rad then
				local perp = math.sqrt(math.max(vx * vx + vy * vy + vz * vz - along * along, 0))
				if perp <= b.rad + math.max(along, 0) * tanA + 1 then
					table.insert(near, b)
				end
			end
		end
	end
	for _, c in ctx.crown do
		local dx, dy, dz = c.x - ex, c.y - ey, c.z - ez
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		dx, dy, dz = dx / len, dy / len, dz / len
		for _, b in near do
			if rayMeets(b, ex, ey, ez, dx, dy, dz, len) then
				out.hidden += 1
				out.hiddenBy[b.name] = (out.hiddenBy[b.name] or 0) + 1
				break
			end
		end
	end
	-- the beam and the debris against the crown on the screen
	local f = (Heartwood.VIEW_H / 2) / math.tan(math.rad(Heartwood.VIEW_FOV / 2))
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local crownShapes: { ScreenShape } = {}
	for _, c in ctx.crown do
		table.insert(crownShapes, screenShape(c, eye, R, U, L, f))
	end
	for _, b in beamNow do
		local bs = screenShape(b, eye, R, U, L, f)
		local crosses = false
		for k, cs in crownShapes do
			local gap = separation(bs, cs)
			if gap > 0 then
				if gap < out.gapPx then
					out.gapPx = gap
					out.gapPair = `{b.name} | {ctx.crown[k].name}`
				end
			elseif bs.near < cs.far then
				crosses = true
			end
		end
		if crosses then
			out.overlaps += 1
		end
	end
	if out.overlaps > 0 then
		out.gapPx = 0
	end
	return out
end

-- The far (entry) end of the zone before the Scar (the Polar Expanse), chosen from a built world: eyes
-- EYE_Y up on a 10-stud grid 8-28 studs in from Polar's entry border and 20+ studs off its side walls.
-- A camera must keep EYE_CLEAR off every visible part and its frame clear (nearBlocked at most NEAR_SHARE:
-- Studio QA H06, a pine filled half the frame); of those the one with the fewest beam parts
-- crossing the crown (farView overlaps) wins, then the fewest hidden crown samples, then the one nearest
-- the first choice (a third of the way across: on Polar's centre line its landmark hid the crown's lower
-- third in the SCAR-05 review). Without a camera that passes, the first choice comes back with its view.
function Heartwood.polarCamera(ctx: ViewContext): (CFrame, FarView)
	local scar = Biomes.byId[HL.ZONE]
	local polar = Biomes.list[scar.index - 1]
	local at = HL.TREE + Vector3.new(0, 300, 0)
	local entryZ = polar.origin.Z + polar.size.Y / 2
	local hx = polar.size.X / 2
	local first = Vector3.new(polar.origin.X - polar.size.X / 3, Heartwood.EYE_Y, entryZ - 8)
	local best = CFrame.lookAt(first, at)
	local bestView: FarView? = nil
	local bestDist = math.huge
	for row = 0, 2 do
		for k = 0, math.floor((2 * hx - 40) / 10) do
			local eye = Vector3.new(polar.origin.X - hx + 20 + k * 10, Heartwood.EYE_Y, entryZ - 8 - row * 10)
			local cf = CFrame.lookAt(eye, at)
			local v = Heartwood.farView(ctx, cf)
			if v.eyeGap >= Heartwood.EYE_CLEAR and v.nearBlocked <= Heartwood.NEAR_SHARE then
				local d = (eye - first).Magnitude
				local better = bestView == nil
					or v.overlaps < bestView.overlaps
					or (v.overlaps == bestView.overlaps and v.hidden < bestView.hidden)
					or (v.overlaps == bestView.overlaps and v.hidden == bestView.hidden and d < bestDist)
				if better then
					best, bestView, bestDist = cf, v, d
				end
			end
		end
	end
	return best, bestView or Heartwood.farView(ctx, best)
end

-- The six cameras of the visual judge (SCAR-05 AC6), as Roblox camera CFrames: the Scar's entry, the
-- crater's rim, inside the Heartwood's gate, the court, beside the tallest buttress and the far
-- (entry) end of the Polar Expanse. With a built world (World.buildDetached's root, or Workspace.World in
-- Studio) the Polar camera is chosen from its geometry (Heartwood.polarCamera); without one it is the
-- first choice, unchecked. tools/sim/heartwood_probe prints and dumps them; the Studio check frames the
-- same views (pass Workspace.World).
function Heartwood.cameras(world: Instance?): { { name: string, cframe: CFrame } }
	local scar = Biomes.byId[HL.ZONE]
	local polar = Biomes.list[scar.index - 1]
	local tree = HL.TREE
	local out: { { name: string, cframe: CFrame } } = {}
	local ctx = if world then Heartwood.viewContext(world) else nil
	-- with a built world, a camera whose eye or frame is blocked (Studio QA 2026-12-09: the layout differs
	-- per engine) steps aside, up or back until both are clear; else it stays (the check reports it)
	local STEPS = {
		Vector3.new(0, 0, 0),
		Vector3.new(4, 0, 0),
		Vector3.new(-4, 0, 0),
		Vector3.new(0, 3, 0),
		Vector3.new(0, 0, 6),
		Vector3.new(8, 0, 0),
		Vector3.new(-8, 0, 0),
		Vector3.new(4, 3, 6),
		Vector3.new(-4, 3, 6),
		Vector3.new(12, 2, 0),
		Vector3.new(-12, 2, 0),
		Vector3.new(0, 6, 12),
	}
	-- `ground`: the share of the frame what stands under the eye (the root a camera stands on) may fill
	-- within NEAR_CLEAR (Studio QA R2 2026-12-09: root_top had a root filling half its frame); returns
	-- whether a clear eye was found
	local function add(name: string, eye: Vector3, at: Vector3, ground: number?): boolean
		local cf = CFrame.lookAt(eye, at)
		local found = ctx == nil
		if ctx then
			local lists = { ctx.solid, ctx.beam, ctx.trunk }
			for _, st in STEPS do
				-- (x: to the camera's right, y: up, z: back from where it looks)
				local flatLook = flat(cf.LookVector).Unit
				local right = Vector3.new(-flatLook.Z, 0, flatLook.X)
				local e = eye + right * st.X + Vector3.yAxis * st.Y - flatLook * st.Z
				local c = CFrame.lookAt(e, at)
				if
					eyeGapOf(lists, e) >= Heartwood.EYE_CLEAR
					and frameBlocked(lists, c, Heartwood.NEAR_CLEAR) <= Heartwood.NEAR_SHARE
					and (ground == nil or frameBlocked(lists, c, Heartwood.NEAR_CLEAR, nil, true) <= ground)
				then
					cf = c
					found = true
					break
				end
			end
		end
		if found or ground == nil then
			table.insert(out, { name = name, cframe = cf })
		end
		return found
	end
	-- aimed at about half the tree's height (TREE_SCALE 3: about 640 tall)
	add(
		"scar_entry",
		Vector3.new(scar.origin.X + 6, 7, scar.origin.Z + scar.size.Y / 2 - 6),
		tree + Vector3.new(0, 300, 0)
	)
	-- on the crater's far side from the path (the crater stands on HL.CRATER_SIDE)
	add(
		"crater_rim",
		Vector3.new(scar.origin.X - HL.CRATER_SIDE * 34, 12, scar.origin.Z - 40),
		tree + Vector3.new(0, 300, 0)
	)
	add("heartwood_gate", Vector3.new(HL.GATE_X - 4, 6, HL.RECT.maxZ - 12), tree + Vector3.new(0, 170, 0))
	-- behind the court and a little to its right as seen from it (the court's frame, so either side works)
	add("court", (Heartwood.courtFrame() * CFrame.new(9, 6, 33)).Position, tree + Vector3.new(0, 150, 0))
	-- beside the tallest buttress at eye level with the trunk in the frame (owner 2026-12-09, the
	-- buttresses; replaces root_top, which stood on a climbable root): from the clear middle of a bay beside
	-- it (not the shrine's), looking across at its flank a third of the way out, 0.4 of its height there;
	-- the first eye whose frame is clear and whose ground fills at most GROUND_SHARE of it
	local bearings = Heartwood.buttressBearings()
	local n = #Heartwood.BUTTRESSES
	local best = 1
	for i, spec in Heartwood.BUTTRESSES do
		if spec.top > Heartwood.BUTTRESSES[best].top then
			best = i
		end
	end
	do
		local spec = Heartwood.BUTTRESSES[best]
		local prof = Heartwood.buttressProfile(spec, Vector3.new(math.cos(bearings[best]), 0, math.sin(bearings[best])))
		local j = math.max(2, math.floor(#prof.points / 2))
		local look = flat(prof.points[j]) + Vector3.new(0, prof.heights[j] * 0.4, 0)
		local shrineBay = Heartwood.shrineBay()
		local ok = false
		local first: Vector3? = nil
		for _, bay in { best, (best - 2) % n + 1 } do
			if bay ~= shrineBay then
				for _, r in { 104, 96, 112, 88 } do
					local p = Heartwood.bayPoint(bay, r)
					local eye = p + Vector3.new(0, Heartwood.EYE_Y, 0)
					first = first or eye
					if not ok and add("buttress_side", eye, look, Heartwood.GROUND_SHARE) then
						ok = true
					end
				end
			end
		end
		if not ok and first then
			add("buttress_side", first :: Vector3, look)
		end
	end
	-- Polar's far end (Heartwood.polarCamera). tools/sim/heartwood_sight.luau measures this view and the Scar
	-- entry against the star beam per pixel.
	if ctx then
		local cf = Heartwood.polarCamera(ctx)
		table.insert(out, { name = "polar_far_end", cframe = cf })
	else
		add(
			"polar_far_end",
			Vector3.new(polar.origin.X - polar.size.X / 3, Heartwood.EYE_Y, polar.origin.Z + polar.size.Y / 2 - 8),
			tree + Vector3.new(0, 300, 0)
		)
	end
	return out
end

-- Close-up, eye-level and elevated views of the grove (owner 2026-12-09) from the built zone: each sapling
-- and the tallest radiant tree from eye height with the trunk behind, a crystal outcrop, a fallen leaf, the
-- keeper's shrine and a shelf fungus up close, a runner and a wall root at eye height, the walk through a
-- root bow, and three high views over the grove. Studio QA 2026-12-09 (D06: the shelf camera stood inside a
-- root): every eye keeps EYE_CLEAR off every part, sees its subject (no other part on the line to it) and
-- keeps its frame clear (frameBlocked within the nearer of 0.6 of its distance and NEAR_CLEAR, the subject
-- itself excepted, at most NEAR_SHARE); a blocked eye turns round its subject until clear and is left out
-- when no turn is. The layout differs per engine, so the eyes are picked from the built world every time.
-- Empty without a built Heartwood.
function Heartwood.decorCameras(world: Instance): { { name: string, cframe: CFrame } }
	local out: { { name: string, cframe: CFrame } } = {}
	local hw = world:FindFirstChild("Heartwood")
	local grove = if hw then hw:FindFirstChild("Grove", true) else nil
	if not (hw and grove) then
		return out
	end
	local boxes: { ViewBox } = {}
	for _, d in hw:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			table.insert(boxes, viewBox(d.CFrame, d.Size, 0, d:GetFullName()))
		end
	end
	local lists = { boxes }
	local function viewOk(cf: CFrame, at: Vector3, near: number, own: (ViewBox) -> boolean): boolean
		local eye = cf.Position
		if eyeGapOf(lists, eye) < Heartwood.EYE_CLEAR then
			return false
		end
		local v = at - eye
		local len = v.Magnitude
		local dir = v / len
		for _, b in boxes do
			if not own(b) and rayMeets(b, eye.X, eye.Y, eye.Z, dir.X, dir.Y, dir.Z, len - 1) then
				return false
			end
		end
		return frameBlocked(lists, cf, near, own) <= Heartwood.NEAR_SHARE
	end
	-- `subject`: the instance framed (its parts may fill the frame); `away`: the flat direction from the
	-- subject to the eye, tried as is, then turned by 20-degree steps either way
	local ALL_TURNS = { 0, 20, -20, 40, -40, 60, -60, 80, -80, 100, -100, 130, -130, 160, -160 }
	local function add(
		name: string,
		subject: Instance,
		at: Vector3,
		away: Vector3,
		dist: number,
		eyeY: number,
		turns: { number }?
	): boolean
		local prefix = subject:GetFullName() .. "."
		local function own(b: ViewBox): boolean
			return string.sub(b.name, 1, #prefix) == prefix
		end
		local near = math.min(dist * 0.6, Heartwood.NEAR_CLEAR)
		local base = math.atan2(away.Z, away.X)
		local list: { number } = turns or ALL_TURNS
		for _, turn in list do
			local a = base + math.rad(turn)
			local eye = Vector3.new(at.X + math.cos(a) * dist, eyeY, at.Z + math.sin(a) * dist)
			local cf = CFrame.lookAt(eye, at)
			if viewOk(cf, at, near, own) then
				table.insert(out, { name = name, cframe = cf })
				return true
			end
		end
		return false
	end
	local kids = grove:GetChildren()
	table.sort(kids, function(x: Instance, y: Instance): boolean
		return x.Name < y.Name
	end)
	local tallest: Model? = nil
	local tallH = 0
	local seen: { [string]: boolean } = {}
	for _, m in kids do
		if not m:IsA("Model") then
			continue
		end
		local kind = tostring(m:GetAttribute("PropKind"))
		local pivot = m:GetPivot().Position
		local away = flat(pivot - HL.TREE).Unit
		if string.match(kind, "^Willow") or string.match(kind, "^Rowan") or string.match(kind, "^Fir") then
			-- eye level, the sapling against the trunk: from its far side, looking back towards the tree
			local _ = add(`grove_eye_{string.lower(kind)}`, m, pivot + Vector3.new(0, 12, 0), away, 46, Heartwood.EYE_Y)
		elseif kind == "KeeperShrine" then
			-- from in front (its local +Z), inside its bay's curtain where the eye is clear
			for _, dist in { 14, 12, 16, 24 } do
				if add("shrine_close", m, pivot + Vector3.new(0, 5, 0), -m:GetPivot().LookVector, dist, 7) then
					break
				end
			end
		elseif kind == "RadiantTree" then
			local _, size = m:GetBoundingBox()
			if size.Y > tallH then
				tallest, tallH = m, size.Y
			end
		elseif kind == "FallenLeaf" and not seen[kind] then
			seen[kind] = add("leaf_close", m, pivot + Vector3.new(0, 1.5, 0), away, 30, 9)
		elseif kind == "CrystalOutcrop" and not seen[kind] then
			seen[kind] = add("outcrop_close", m, pivot + Vector3.new(0, 8, 0), away, 30, 8)
		end
	end
	if tallest then
		local t = tallest :: Model
		local pivot = t:GetPivot().Position
		local _ = add(
			"radiant_tree_eye",
			t,
			pivot + Vector3.new(0, tallH * 0.45, 0),
			flat(pivot - HL.TREE).Unit,
			tallH * 0.95,
			7
		)
	end
	local roots = hw:FindFirstChild(Heartwood.ROOTS_NAME)
	if roots then
		local lines = Heartwood.rootLines()
		local shelf, runner, wallRoot = false, false, false
		local kidsR = roots:GetDescendants()
		table.sort(kidsR, function(x: Instance, y: Instance): boolean
			return x:GetFullName() < y:GetFullName()
		end)
		for _, d in kidsR do
			if not d:IsA("Model") then
				continue
			end
			local at = ((d :: Model):GetBoundingBox()).Position
			if not shelf and string.match(d.Name, "^Shelf%d+$") then
				shelf = true
				local near, best = lines[1], math.huge
				for _, l in lines do
					local dd = segDist(at, l.a, l.b)
					if dd < best then
						near, best = l, dd
					end
				end
				-- out from the root's centre line, square to it, a little above the caps
				local along = flat(near.b - near.a).Unit
				local side = flat(at - near.a)
				local outDir = (side - along * side:Dot(along)).Unit
				shelf = add("shelf_close", d, at, outDir, 13, at.Y + 2.5)
			elseif not runner and string.match(d.Name, "^SurfaceRoot%d+$") then
				local seg = d:FindFirstChild("Log3") or d:FindFirstChild("Log2")
				if seg and seg:IsA("BasePart") then
					-- square to its third log, looking at it from 26 studs
					local mid = flat(seg.Position) + Vector3.new(0, 2, 0)
					runner = add("runner_eye", d, mid, flat(seg.CFrame.RightVector).Unit, 26, Heartwood.EYE_Y)
				end
			elseif not wallRoot and string.match(d.Name, "^WallRoot%d+$") then
				-- from the field, looking at its run and the climb up the wall
				local run = d:FindFirstChild("Run")
				if run and run:IsA("BasePart") then
					local p = run.Position
					wallRoot =
						add("wallroot_eye", d, Vector3.new(p.X, 9, p.Z), flat(HL.CENTRE - p).Unit, 30, Heartwood.EYE_Y)
				end
			end
		end
	end
	-- the buttresses (owner 2026-12-09): at eye level along the tallest, from past its foot and a little to
	-- one side, looking back along its flank to where it joins the trunk; and into a bay between two of the
	-- tallest neighbours, from its mouth towards the trunk
	if roots then
		local bearings = Heartwood.buttressBearings()
		local best = 1
		for i, spec in Heartwood.BUTTRESSES do
			if spec.top > Heartwood.BUTTRESSES[best].top then
				best = i
			end
		end
		local fin = roots:FindFirstChild(`Buttress{best}`)
		if fin then
			local spec = Heartwood.BUTTRESSES[best]
			local outB = Vector3.new(math.cos(bearings[best]), 0, math.sin(bearings[best]))
			local prof = Heartwood.buttressProfile(spec, outB)
			local p2, p3 = prof.points[2], prof.points[3]
			local d = flat(p3 - p2).Unit
			local side = Vector3.new(-d.Z, 0, d.X)
			local tip = flat(prof.points[#prof.points])
			for _, s in { 1, -1 } do
				local at = flat(p2) + d * 4 + side * s * (prof.thick[2] / 2 + 2) + Vector3.new(0, spec.top * 0.45, 0)
				local away = (flat(tip - at).Unit + side * s * 0.22).Unit
				if add("buttress_eye", fin, at, away, flatDist(tip, at) + 14, 6) then
					break
				end
			end
		end
		-- into the bay between the neighbours (round the tree) with the tallest pair of fins, but the shrine's
		-- (a secret): from the clear middle of its mouth, looking deep into it
		local n = #Heartwood.BUTTRESSES
		local order: { number } = {}
		for i = 1, n do
			table.insert(order, i)
		end
		table.sort(order, function(x: number, y: number): boolean
			local nx, ny = x % n + 1, y % n + 1
			local hx = Heartwood.BUTTRESSES[x].top + Heartwood.BUTTRESSES[nx].top
			local hy = Heartwood.BUTTRESSES[y].top + Heartwood.BUTTRESSES[ny].top
			return if hx ~= hy then hx > hy else x < y
		end)
		-- (only from the bay's own mouth, never turned round onto a fin's flank)
		local shrineBay = Heartwood.shrineBay()
		local done = false
		for _, i in order do
			if i ~= shrineBay and not done then
				local deep = Heartwood.bayPoint(i, 64) + Vector3.new(0, 16, 0)
				for _, r in { 108, 100, 116, 92, 124 } do
					local mouth = Heartwood.bayPoint(i, r)
					if
						add(
							"bay_view",
							roots,
							deep,
							flat(mouth - deep).Unit,
							flatDist(mouth, deep),
							Heartwood.EYE_Y,
							{ 0 }
						)
					then
						done = true
						break
					end
				end
			end
		end
	end

	-- high views over the grove, the trunk in the middle (it is their subject)
	local tree = hw:FindFirstChild(Heartwood.TREE_NAME)
	if tree then
		local at = HL.TREE + Vector3.new(0, 30, 0)
		for _, v in
			{
				{ name = "grove_high_east", eye = Vector3.new(118, 46, 128) },
				{ name = "grove_high_west", eye = Vector3.new(-124, 40, 110) },
				{ name = "grove_high_far", eye = Vector3.new(70, 44, -150) },
			}
		do
			local e = HL.TREE + v.eye
			local _ = add(v.name, tree, at, flat(e - HL.TREE).Unit, flatDist(e, HL.TREE), e.Y)
		end
	end
	return out
end

-- Counts for the budget (GAME_SPEC §13; the spec and tools/sim/heartwood_probe): parts (the ice blocks
-- are never in the model), the tree's parts, lights, emitters, Neon parts and the distinct materials of
-- visible parts.
-- Walkability (owner 2026-12-09: roots throughout the zone "but so that there are still passages through
-- the zone"): a player-sized capsule (WALK.radius round, from WALK.step over the floor, the height a player
-- steps over, to WALK.height, an avatar's) on a WALK.cell grid over the Heartwood's floor inside its wall
-- faces. A cell is open when no collidable part of the Heartwood crosses the capsule there: a root under
-- WALK.step is a hump stepped over, a bow whose underside is over WALK.height is walked under. Flood-fills
-- from the gate; `court`: the court's centre is reached; `field*`: the open cells where the 16 inner blocks
-- can stand (HeartwoodLayout.fieldSpot) and how many are reached; `near(p, r)`: a reached cell within r.
Heartwood.WALK = { cell = 2, radius = 1.25, step = 1.0, height = 5.5 }
export type Walk = {
	open: number,
	reached: number,
	court: boolean,
	fieldOpen: number,
	fieldReached: number,
	near: (Vector3, number) -> boolean,
}
function Heartwood.walkability(hw: Instance): Walk
	local W = Heartwood.WALK
	local f = HL.FACES
	local nx = math.floor((f.maxX - f.minX) / W.cell)
	local nz = math.floor((f.maxZ - f.minZ) / W.cell)
	local function key(i: number, k: number): number
		return k * (nx + 1) + i
	end
	local function centre(i: number, k: number): Vector3
		return Vector3.new(f.minX + (i + 0.5) * W.cell, 0, f.minZ + (k + 0.5) * W.cell)
	end
	local ys = { W.step + 0.05, (W.step + W.height) / 2, W.height - 0.05 }
	local shut: { [number]: boolean } = {}
	local field = hw:FindFirstChild("Field")
	for _, d in hw:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not (field and d:IsDescendantOf(field)) then
			local lo, hi = Bounds.aabb(d)
			if hi.Y > W.step + 0.01 and lo.Y < W.height then
				local cf, half = d.CFrame, d.Size / 2
				-- the capsule's radius along each of the part's axes (its horizontal share)
				local grow = Vector3.new(
					W.radius * math.sqrt(math.max(0, 1 - cf.RightVector.Y ^ 2)),
					W.radius * math.sqrt(math.max(0, 1 - cf.UpVector.Y ^ 2)),
					W.radius * math.sqrt(math.max(0, 1 - cf.LookVector.Y ^ 2))
				)
				local ext = half + grow
				local i0 = math.max(0, math.floor((lo.X - W.radius - f.minX) / W.cell))
				local i1 = math.min(nx, math.ceil((hi.X + W.radius - f.minX) / W.cell))
				local k0 = math.max(0, math.floor((lo.Z - W.radius - f.minZ) / W.cell))
				local k1 = math.min(nz, math.ceil((hi.Z + W.radius - f.minZ) / W.cell))
				for k = k0, k1 do
					for i = i0, i1 do
						local kk = key(i, k)
						if not shut[kk] then
							local c = centre(i, k)
							for _, y in ys do
								local l = cf:PointToObjectSpace(Vector3.new(c.X, y, c.Z))
								if math.abs(l.X) <= ext.X and math.abs(l.Y) <= ext.Y and math.abs(l.Z) <= ext.Z then
									shut[kk] = true
									break
								end
							end
						end
					end
				end
			end
		end
	end
	local function cellOf(p: Vector3): (number, number)
		return math.clamp(math.floor((p.X - f.minX) / W.cell), 0, nx),
			math.clamp(math.floor((p.Z - f.minZ) / W.cell), 0, nz)
	end
	local reached: { [number]: boolean } = {}
	local queue: { number } = {}
	local si, sk = cellOf(Vector3.new(HL.GATE_X, 0, f.maxZ - 3))
	if not shut[key(si, sk)] then
		reached[key(si, sk)] = true
		table.insert(queue, key(si, sk))
	end
	local head = 1
	while head <= #queue do
		local kk = queue[head]
		head += 1
		local i, k = kk % (nx + 1), kk // (nx + 1)
		for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local i2, k2 = i + o[1], k + o[2]
			if i2 >= 0 and i2 <= nx and k2 >= 0 and k2 <= nz then
				local k3 = key(i2, k2)
				if not reached[k3] and not shut[k3] then
					reached[k3] = true
					table.insert(queue, k3)
				end
			end
		end
	end
	local out: Walk = {
		open = 0,
		reached = #queue,
		court = false,
		fieldOpen = 0,
		fieldReached = 0,
		near = function(p: Vector3, r: number): boolean
			local i0, k0 = cellOf(p - Vector3.new(r, 0, r))
			local i1, k1 = cellOf(p + Vector3.new(r, 0, r))
			for k = k0, k1 do
				for i = i0, i1 do
					if reached[key(i, k)] and flatDist(centre(i, k), p) <= r then
						return true
					end
				end
			end
			return false
		end,
	}
	for k = 0, nz do
		for i = 0, nx do
			if not shut[key(i, k)] then
				out.open += 1
				if HL.fieldSpot(centre(i, k), 0) then
					out.fieldOpen += 1
					if reached[key(i, k)] then
						out.fieldReached += 1
					end
				end
			end
		end
	end
	local ci, ck = cellOf(HL.COURT.centre)
	out.court = reached[key(ci, ck)] == true
	return out
end

-- Climbability (Studio QA of build 60, A5 FAIL: a player walked up Buttress3's top edge from the snow to
-- 58 studs with no jump; the Humanoid's MaxSlopeAngle is the engine default 89 degrees and the game never
-- sets it, so any face short of sheer is a floor). Over a CLIMB.cell grid inside the Heartwood's wall
-- faces, the vertical line through each cell's centre is cut against every collidable part (blocks and
-- wedges exactly: the box's three slabs, a wedge's slope as a fourth); the solid spans merge, and the top
-- of each span with CLIMB.headroom clear over it is a standing spot (the part whose face is that top
-- kept). From every spot on the snow (at most CLIMB.ground high) a flood walks to a neighbouring cell's
-- spot when the rise is at most CLIMB.step (a step up, or a slope of up to 66 degrees between two
-- parts) or both spots lie on one part's top (a slope of any steepness short of sheer: the 89 degrees).
-- `jumps`: then, until nothing new is reached, a spot is reached when it is at most CLIMB.jump
-- (Bounds.REACH_UP) over a reached spot within `hop` cells (a disc; a jump's full reach both up and across
-- at once: generous) and walked on.
-- Returns, per named group (a model's name under the Heartwood: Buttress<i>, the tree, the bay flare),
-- its spots and those reached, and the highest reached spots.
export type ClimbGroup = {
	spots: number,
	reached: number,
	highest: number,
	entry: string?, -- the lowest reached spot whose way in comes from outside the group
}
export type Climb = {
	groups: { [string]: ClimbGroup },
	top: { { y: number, name: string, at: Vector3 } },
	spots: number,
	reached: number,
	way: { { y: number, name: string, at: Vector3 } }, -- the way up to the highest reached spot
}
function Heartwood.climb(hw: Instance, jumps: boolean, hop: number?, groupOf: ((BasePart) -> string?)?): Climb
	local C = Heartwood.CLIMB
	local f = HL.FACES
	local cell = C.cell
	local nx = math.floor((f.maxX - f.minX) / cell)
	local nz = math.floor((f.maxZ - f.minZ) / cell)
	local field = hw:FindFirstChild("Field")
	-- every collidable part's spans, per cell: lo, hi, part index
	local parts: { BasePart } = {}
	local spans: { [number]: { number } } = {}
	for _, d in hw:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not (field and d:IsDescendantOf(field)) then
			local lo, hi = Bounds.aabb(d)
			if hi.Y > -1 then
				table.insert(parts, d)
				local pid = #parts
				local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = d.CFrame:GetComponents()
				local hx, hy, hz = d.Size.X / 2, d.Size.Y / 2, d.Size.Z / 2
				local isWedge = d:IsA("WedgePart")
				local i0 = math.max(0, math.floor((lo.X - f.minX) / cell))
				local i1 = math.min(nx, math.floor((hi.X - f.minX) / cell))
				local k0 = math.max(0, math.floor((lo.Z - f.minZ) / cell))
				local k1 = math.min(nz, math.floor((hi.Z - f.minZ) / cell))
				for k = k0, k1 do
					local dz = f.minZ + (k + 0.5) * cell - z
					for i = i0, i1 do
						local dx = f.minX + (i + 0.5) * cell - x
						-- the line in the part's space: o + t * u (t: studs over the part's centre)
						local ox, oy, oz = r00 * dx + r20 * dz, r01 * dx + r21 * dz, r02 * dx + r22 * dz
						local t0, t1 = -math.huge, math.huge
						local ok = true
						for axis = 1, 3 do
							local o = if axis == 1 then ox elseif axis == 2 then oy else oz
							local u = if axis == 1 then r10 elseif axis == 2 then r11 else r12
							local h = if axis == 1 then hx elseif axis == 2 then hy else hz
							if math.abs(u) < 1e-9 then
								if math.abs(o) > h then
									ok = false
									break
								end
							else
								local a, b = (-h - o) / u, (h - o) / u
								if a > b then
									a, b = b, a
								end
								if a > t0 then
									t0 = a
								end
								if b < t1 then
									t1 = b
								end
							end
						end
						if ok and isWedge then
							-- under the slope: y * hz - z * hy <= 0
							local g0 = oy * hz - oz * hy
							local g1 = r11 * hz - r12 * hy
							if math.abs(g1) < 1e-12 then
								ok = g0 <= 0
							elseif g1 > 0 then
								t1 = math.min(t1, -g0 / g1)
							else
								t0 = math.max(t0, -g0 / g1)
							end
						end
						if ok and t1 - t0 > 1e-3 then
							local key = k * (nx + 1) + i
							local list = spans[key]
							if not list then
								list = {}
								spans[key] = list
							end
							table.insert(list, y + t0)
							table.insert(list, y + t1)
							table.insert(list, pid)
						end
					end
				end
			end
		end
	end
	-- the standing spots: each merged span's top with headroom over it
	local spotY: { number } = {}
	local spotPart: { number } = {}
	local spotCell: { number } = {}
	local first: { [number]: number } = {}
	local count: { [number]: number } = {}
	for key, list in spans do
		local n = #list // 3
		local order = table.create(n)
		for q = 1, n do
			order[q] = q
		end
		table.sort(order, function(a: number, b: number): boolean
			return list[a * 3 - 2] < list[b * 3 - 2]
		end)
		local merged: { number } = {}
		for _, q in order do
			local lo, hi, pid = list[q * 3 - 2], list[q * 3 - 1], list[q * 3]
			local m = #merged
			if m > 0 and lo <= merged[m - 1] + 0.05 then
				if hi > merged[m - 1] then
					merged[m - 1] = hi
					merged[m] = pid
				end
			else
				table.insert(merged, lo)
				table.insert(merged, hi)
				table.insert(merged, pid)
			end
		end
		local nm = #merged // 3
		for q = 1, nm do
			local top = merged[q * 3 - 1]
			local nextLo = if q < nm then merged[q * 3 + 1] else math.huge
			if nextLo - top >= C.headroom then
				table.insert(spotY, top)
				table.insert(spotPart, merged[q * 3])
				table.insert(spotCell, key)
				if not first[key] then
					first[key] = #spotY
				end
				count[key] = (count[key] or 0) + 1
			end
		end
	end
	-- (Studio B69, A2) the cells within CLIMB.popNear of a fin's or fork's tip: its solid end on its centre
	-- line (the Buttress model's Tip and ForkTip, else its profile's last point), where a jump pops CLIMB.pop
	-- higher
	local tips: { Vector3 } = {}
	local rootsModel = hw:FindFirstChild(Heartwood.ROOTS_NAME, true)
	for i, az in Heartwood.buttressBearings() do
		local bm = if rootsModel then rootsModel:FindFirstChild(`Buttress{i}`) else nil
		local spec = Heartwood.BUTTRESSES[i]
		local prof = Heartwood.buttressProfile(spec, Vector3.new(math.cos(az), 0, math.sin(az)))
		local tip = if bm then bm:GetAttribute("Tip") else nil
		table.insert(tips, if typeof(tip) == "Vector3" then tip else flat(prof.points[#prof.points]))
		local fp = Heartwood.forkProfile(spec, prof)
		if fp then
			local ft = if bm then bm:GetAttribute("ForkTip") else nil
			table.insert(tips, if typeof(ft) == "Vector3" then ft else flat(fp.points[#fp.points]))
		end
	end
	local popCell: { [number]: boolean } = {}
	for _, tp in tips do
		local r = math.ceil(C.popNear / cell)
		local ci, ck = math.floor((tp.X - f.minX) / cell), math.floor((tp.Z - f.minZ) / cell)
		for k = math.max(0, ck - r), math.min(nz, ck + r) do
			for i = math.max(0, ci - r), math.min(nx, ci + r) do
				local q = Vector3.new(f.minX + (i + 0.5) * cell, 0, f.minZ + (k + 0.5) * cell)
				if flatDist(q, tp) <= C.popNear then
					popCell[k * (nx + 1) + i] = true
				end
			end
		end
	end
	local reached: { [number]: boolean } = {}
	local from: { [number]: number } = {}
	local queue: { number } = {}
	for s, y in spotY do
		if y <= C.ground then
			reached[s] = true
			table.insert(queue, s)
		end
	end
	local head = 1
	local function flood()
		while head <= #queue do
			local s = queue[head]
			head += 1
			local key = spotCell[s]
			local i, k = key % (nx + 1), key // (nx + 1)
			for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local i2, k2 = i + o[1], k + o[2]
				if i2 >= 0 and i2 <= nx and k2 >= 0 and k2 <= nz then
					local k3 = k2 * (nx + 1) + i2
					local s0 = first[k3]
					if s0 then
						for s2 = s0, s0 + count[k3] - 1 do
							if not reached[s2] then
								local dy = spotY[s2] - spotY[s]
								if dy <= C.step or spotPart[s2] == spotPart[s] then
									reached[s2] = true
									from[s2] = s
									table.insert(queue, s2)
								end
							end
						end
					end
				end
			end
		end
	end
	flood()
	if jumps then
		local r = hop or C.hop
		while true do
			-- the highest reached spot in each cell; each one over the snow stamps the highest a jump from it
			-- reaches on every cell within r (a disc); the snow itself reaches CLIMB.ground + jump everywhere
			local best: { [number]: number } = {}
			local bestAt: { [number]: number } = {}
			for s in reached do
				local key = spotCell[s]
				if spotY[s] > (best[key] or -math.huge) then
					best[key], bestAt[key] = spotY[s], s
				end
			end
			local reach: { [number]: number } = {}
			local reachFrom: { [number]: number } = {}
			for key, y in best do
				if y > C.ground then
					local i, k = key % (nx + 1), key // (nx + 1)
					for k2 = math.max(0, k - r), math.min(nz, k + r) do
						local dk = k2 - k
						local w = math.floor(math.sqrt(r * r - dk * dk))
						for i2 = math.max(0, i - w), math.min(nx, i + w) do
							local k3 = k2 * (nx + 1) + i2
							if y > (reach[k3] or -math.huge) then
								reach[k3], reachFrom[k3] = y, bestAt[key]
							end
						end
					end
				end
			end
			local added = 0
			for s, y in spotY do
				local key = spotCell[s]
				-- (no pop onto a tip's guard: one smooth box, no narrow pieces overlapping)
				local onGuard = string.find(parts[spotPart[s]].Name, "TipGuard$") ~= nil
				local lift = if popCell[key] and not onGuard then C.pop else 0
				if not reached[s] and y <= math.max(reach[key] or C.ground, C.ground) + C.jump + lift then
					reached[s] = true
					-- (the spot the jump is from: the way back down; none from the snow)
					if (reach[key] or C.ground) > C.ground then
						from[s] = reachFrom[key]
					end
					table.insert(queue, s)
					added += 1
				end
			end
			if added == 0 then
				break
			end
			flood()
		end
	end
	local function nameOf(p: BasePart): string
		if groupOf then
			local g = groupOf(p)
			if g then
				return g
			end
		end
		local node: Instance = p
		while node.Parent and node.Parent ~= hw do
			if string.match(node.Name, "^Buttress%d+$") and node.Parent.Name == Heartwood.ROOTS_NAME then
				return node.Name
			end
			node = node.Parent :: Instance
		end
		return node.Name
	end
	local out: Climb = { groups = {}, top = {}, spots = #spotY, reached = 0, way = {} }
	local function spotAt(s: number): Vector3
		local key = spotCell[s]
		local i, k = key % (nx + 1), key // (nx + 1)
		return Vector3.new(f.minX + (i + 0.5) * cell, spotY[s], f.minZ + (k + 0.5) * cell)
	end
	local best: { [number]: number } = {}
	for s, y in spotY do
		local p = parts[spotPart[s]]
		local g = nameOf(p)
		local grp = out.groups[g]
		if not grp then
			grp = { spots = 0, reached = 0, highest = -math.huge }
			out.groups[g] = grp
		end
		grp.spots += 1
		if reached[s] then
			grp.reached += 1
			out.reached += 1
			if y > grp.highest then
				grp.highest = y
			end
			local pre = from[s]
			if not pre or nameOf(parts[spotPart[pre]]) ~= g then
				local at = spotAt(s)
				local how = "by a jump"
				if pre then
					local pa = spotAt(pre)
					how = string.format(
						"from %s at %.1f (%.0f, %.0f)",
						parts[spotPart[pre]]:GetFullName(),
						spotY[pre],
						pa.X,
						pa.Z
					)
				elseif y > C.ground then
					-- (the highest reached spot within the hop that a jump from it reaches)
					local key = spotCell[s]
					local i, k = key % (nx + 1), key // (nx + 1)
					local r = hop or C.hop
					local src, srcY = nil, -math.huge
					for k2 = math.max(0, k - r), math.min(nz, k + r) do
						for i2 = math.max(0, i - r), math.min(nx, i + r) do
							local k3 = k2 * (nx + 1) + i2
							local s0 = first[k3]
							if s0 then
								for s2 = s0, s0 + count[k3] - 1 do
									if
										reached[s2]
										and spotY[s2] > srcY
										and spotY[s2] >= y - C.jump
										and nameOf(parts[spotPart[s2]]) ~= g
									then
										src, srcY = s2, spotY[s2]
									end
								end
							end
						end
					end
					if src then
						local sa = spotAt(src)
						how = string.format(
							"by a jump from %s at %.1f (%.0f, %.0f)",
							parts[spotPart[src]]:GetFullName(),
							srcY,
							sa.X,
							sa.Z
						)
					end
				end
				local e = string.format("%.1f on %s (%.0f, %.0f) %s", y, p.Name, at.X, at.Z, how)
				if not grp.entry or y < (grp :: any).entryY then
					grp.entry = e;
					(grp :: any).entryY = y
				end
			end
			local b = best[spotPart[s]]
			if not b or y > spotY[b] then
				best[spotPart[s]] = s
			end
		end
	end
	for pid, s in best do
		local key = spotCell[s]
		local i, k = key % (nx + 1), key // (nx + 1)
		table.insert(out.top, {
			y = spotY[s],
			name = parts[pid]:GetFullName(),
			at = Vector3.new(f.minX + (i + 0.5) * cell, spotY[s], f.minZ + (k + 0.5) * cell),
		})
	end
	table.sort(out.top, function(a, b)
		return a.y > b.y
	end)
	-- the way up to the highest: its spots back to the snow (a jump where the chain breaks)
	local hi, hiY = nil, -math.huge
	for s in reached do
		if spotY[s] > hiY then
			hi, hiY = s, spotY[s]
		end
	end
	local guard = 0
	while hi and guard < 4000 do
		guard += 1
		local last = out.way[#out.way]
		local name = parts[spotPart[hi]]:GetFullName()
		if not last or last.name ~= name or math.abs(last.y - spotY[hi]) > 2 then
			table.insert(out.way, { y = spotY[hi], name = name, at = spotAt(hi) })
		end
		hi = from[hi]
	end
	for q = #out.top, 13, -1 do
		out.top[q] = nil
	end
	return out
end

-- The share of the Heartwood's floor (HeartwoodLayout.RECT) under the crown seen from straight above (owner
-- 2026-12-09: "make the crown a bit wider, so it covers almost the whole zone"): a grid of points `step`
-- studs apart, each under the footprint of one of the pads' leaf masses (upright boxes).
function Heartwood.crownCover(tree: Instance, step: number?): number
	local s = step or 4
	local boxes: { BasePart } = {}
	for _, d in tree:GetDescendants() do
		if d:IsA("BasePart") and string.match(d.Name, "^Pad%d+[ABCEFGHU]$") then
			table.insert(boxes, d)
		end
	end
	local r = HL.RECT
	local n, hit = 0, 0
	for x = r.minX + s / 2, r.maxX, s do
		for z = r.minZ + s / 2, r.maxZ, s do
			n += 1
			for _, p in boxes do
				local o = p.CFrame:PointToObjectSpace(Vector3.new(x, p.Position.Y, z))
				if math.abs(o.X) <= p.Size.X / 2 and math.abs(o.Z) <= p.Size.Z / 2 then
					hit += 1
					break
				end
			end
		end
	end
	return hit / math.max(n, 1)
end

export type Budget = {
	parts: number,
	tree: number,
	lights: number,
	emitters: number,
	neon: number,
	materials: number,
	materialList: { string },
}
function Heartwood.budget(m: Instance): Budget
	local out: Budget = { parts = 0, tree = 0, lights = 0, emitters = 0, neon = 0, materials = 0, materialList = {} }
	local mats: { [string]: boolean } = {}
	local tree = m:FindFirstChild(Heartwood.TREE_NAME)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			out.parts += 1
			if tree and d:IsDescendantOf(tree) then
				out.tree += 1
			end
			if d.Material == M.Neon then
				out.neon += 1
			end
			if d.Transparency < 1 then
				mats[d.Material.Name] = true
			end
		elseif d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
			out.lights += 1
		elseif d:IsA("ParticleEmitter") then
			out.emitters += 1
		end
	end
	for name in mats do
		table.insert(out.materialList, name)
	end
	table.sort(out.materialList)
	out.materials = #out.materialList
	return out
end

return Heartwood
