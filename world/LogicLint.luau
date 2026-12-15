--!strict
-- LogicLint: a read-only semantic check of a built world (owner 2026-12-08: "make a separate check for
-- such logical problems in the locations' decorations"). PlacementLint asks "is the layout organic";
-- this asks "does each object make sense where it is": hidden things hidden but findable, niches set
-- into a mass, rails, stairs, ladders, doors and lamps leading somewhere, sizes that fit the avatar,
-- materials that read as intended, one style per landmark, objects a player can name, and ways in kept
-- clear. Owner catches it encodes: the Forge lava nook standing as a free dark box by the rails with
-- Glacier stripes on orange, lanterns sunk into rock ledges, a flat black panel as a mine mouth, a
-- stepped pyramid beside a natural crag, rails ending under rubble, a cave blocked by buildings, a
-- doll-house cabin, a telescope platform far below the eyepiece, a rock at the foot of a stair.
--
-- It changes nothing and needs no engine: geometry comes from the parts (every shape is its box, rays
-- are its own segment tests on a spatial hash), so it runs offline under Lune (`--dom`) and in Studio.
-- Inputs it reads: the area models (Hub, Biomes/Biome_<id> with the attribute `Biome`, Heartwood),
-- `PropKind`, `Architectural`, `Walkway`, `KeepClear`, `Approach` / `ApproachFrom` (landmark), the
-- IceField's `Landmark` / `LandmarkRadius` / `Path<n>` / `PathWidth`, `Indoor`, `Elevated`, and the
-- secret anchors (`SecretAnchors`: Configurations with `At`, `Area`, `Kind`; under the world root
-- while building, in ServerStorage once installed).
--
-- Rules (ids) and severities (error = a defect the owner would catch; warn = look at it):
--   hidden    1. Secrets: every secret's spot has a floor and is reachable (a climb of JUMP-high steps
--                from the ground when it is up high), and is hidden for real (every anchor, whatever
--                its kind): the walk test (share of walk eyes within 60 that see it), the roam test
--                (share of ground samples 8-24 studs round it that see it; not for climb-gated spots)
--                and the far test (all the playable ground 24-150 studs round it; judged for FAR_GATED);
--                objects under 5 studs (shrubs) are no cover. Walk-in hideouts (WALK_IN kinds or the
--                attribute `Hidden`) also: not enclosed (an avatar-wide opening), and the hideout's
--                sides not all on show (a free box in the open).
--   orphan    2. A niche (a Back part with side walls, rock-like, avatar-sized: nook, cave, hollow) or a
--                walk-in mouth (a dark avatar-sized panel: adit, mine) is set into a larger mass on
--                its back side (cliff, wall, outcrop, building): share of points behind its back face
--                inside another massive part.
--   endpoint  3. Purpose: rail tracks end at a buffer stop or a destination, with a stud of clear
--                ground round their last studs (not into a solid, not under rubble);
--                stairs arrive on a walkable landing; ladders reach a surface and stand on one; doors
--                have a floor and sit in a wall; mouths have depth (no flat dark panel); lamps stand on
--                a surface or hang from something, not sunk into rock or walls.
--   scale     4. Plausible sizes against the R15 avatar (AVATAR tall): SCALE table per kind, doors and
--                eaves of dwellings, stair rise / run / width, a telescope's eyepiece over its platform.
--   material  5. Textured materials on colours they read badly on (Glacier stripes on orange), texture
--                shading (Decal, Texture, SurfaceAppearance, unknown MaterialVariant) on large parts
--                (owner: shading only on small decor), Neon areas too large.
--   style     6. One landmark mixing smooth concentric terraces (3+ stacked flat slabs) with a natural
--                crag (many tilted rock pieces): a warning (a prop's tiers, a blocky pine, do not count).
--   unclear   7. A model outside the decor folders (PlacementLint checks those) with no PropKind or
--                Architectural that is a near-single box (1-2 parts, or one part over 80 % of it).
--   blocked   8. Ways kept clear: the landmark's Approach corridor (decor anywhere in it, architecture
--                in its middle lane), KeepClear footprints, stair and ladder feet and top landings (an
--                avatar-wide box 1.5 treads deep), the fronts of doors, mouths and niches.
--
-- Intentional exceptions: the attribute `LogicOk = "<reason>"` on the object or an ancestor waives
-- every rule for it; `LogicOk = "orphan,blocked: <reason>"` only the listed rules. Waived findings are
-- returned separately (second value of `check`).
--
-- Run: offline `lune run tools/sim/logic_lint.luau` (builds the world, prints the findings); in Studio
-- `require(game.ServerStorage.WorldBuilders.LogicLint).check(workspace.World)`; World.logicLint(root).
-- Known limits: boxes for every shape (balls, cylinders and wedges over-occlude, so views read more
-- hidden than they are), no terrain, single-ray visibility per sample, heuristics tuned on this world.
-- Offline the decor's Random differs from Studio's, so findings about scattered decor (a drift at an
-- igloo door) can differ in Studio; landmarks, secrets and structure are the same.
-- Thresholds, tuning and the findings table: docs/notes/LOGIC-LINT.md.

local ServerStorage = game:GetService("ServerStorage")

local LogicLint = {}

-- the R15 avatar and its moves (studs)
LogicLint.AVATAR = 5.5 -- height
LogicLint.AVATAR_WIDTH = 2.5 -- shoulders with a margin
LogicLint.EYE = 5 -- eye height over the walk
LogicLint.JUMP = 7.2 -- JumpHeight (Bounds.REACH_UP keeps 7.5 with a margin)
LogicLint.REACH_ACROSS = 4 -- a gap a jump clears (Bounds.REACH_ACROSS)
LogicLint.STEP = 1.0 -- a top this close over a floor is stepped over (a kerb, a step)
LogicLint.GROUND_Y = 0

-- rule 1 (hidden)
LogicLint.VIEW_RANGE = 90 -- walk eyes farther than this from a spot do not count
LogicLint.MAX_EYES = 48 -- the nearest walk eyes used per spot
LogicLint.EYE_SPACING = 7 -- walk samples, studs apart
LogicLint.EXPOSED_WARN = 0.45 -- share of a walk-in hideout's side-face samples seen from the walks: warn
-- Every secret anchor, whatever its kind (owner 2026-12-09: "You call it a secret. It stood in literally
-- the most visible place in the zone. If you make secrets - hide them properly"), gets two sight tests:
-- the walk test: the share of walk eyes within SEEN_RANGE (flat, the nearest MAX_EYES) that see the
-- spot (+1.5 or +3.5 over its floor); error at SEEN_ERROR with SEEN_MIN_EYES eyes in range, warn at
-- SEEN_WARN with 2 seeing. The roam test: ground samples on ROAM_RINGS (ROAM_AZIMUTHS each; floor within
-- ROAM_FLOOR of the spot's, eye EYE over it, not in a solid, not within ROAM_OWN of the prop's own box)
-- that see the spot; error at ROAM_ERROR ("stands bare on open ground"), warn at ROAM_WARN; no verdict
-- under ROAM_MIN valid samples, none for a climb-gated spot (floor more than JUMP up). Cover: an object
-- whose top is less than COVER_MIN over the spot's floor (a shrub, a thicket, a kerb) hides nothing.
LogicLint.SEEN_RANGE = 60
LogicLint.SEEN_MIN_EYES = 4
LogicLint.SEEN_ERROR = 0.25
LogicLint.SEEN_WARN = 0.1
LogicLint.ROAM_RINGS = { 8, 16, 24 }
LogicLint.ROAM_AZIMUTHS = 24
LogicLint.ROAM_FLOOR = 6
LogicLint.ROAM_OWN = 2
LogicLint.ROAM_MIN = 12
LogicLint.ROAM_ERROR = 0.8
LogicLint.ROAM_WARN = 0.55
LogicLint.COVER_MIN = 5
-- the far test (Studio B69, A3: the Heartwood's shrine bell passed both tests, but from 4.4 % of the
-- playable ground round it, a corridor out to 144 studs, it was in view; the walk test samples only Walkway
-- eyes): ground samples FAR_SPACING apart over all the playable ground FAR_MIN-FAR_RANGE studs round the
-- spot (floor within ROAM_FLOOR of the spot's and not a wall's, a backdrop's or the bounds', eye EYE over
-- it, not in a solid) that see it; a finding at FAR_SHARE of FAR_MIN_SAMPLES or more ("in view across
-- the zone"), or when a sample FAR_LONG or more away sees it ("a sightline across the zone"); not for
-- climb-gated spots. An error for the secrets in FAR_GATED; the rest are measured (LogicLint.sights,
-- tools/sim/secrets_probe.luau) but not judged yet: on its first run (2026-12-10, offline) the test found 10
-- other secrets more in view than the bell (the lantern path's stones, star stones, the toad, the echo
-- cave...), each to be hidden and then gated
LogicLint.FAR_SPACING = 6
LogicLint.FAR_MIN = 24
LogicLint.FAR_RANGE = 150
LogicLint.FAR_MIN_SAMPLES = 40
LogicLint.FAR_SHARE = 0.03
LogicLint.FAR_LONG = 90
LogicLint.FAR_GATED =
	{ ["sec.shrineBell"] = "Studio B69, A3: a corridor saw it from 144 studs" } :: { [string]: string }
-- floors that are no playable ground for the far test (folders of an area)
local FAR_NOT_GROUND = { Backdrop = true, Walls = true, Bounds = true }
-- walk-in hideouts (the secret is the place inside): also not enclosed, and their sides not on show
LogicLint.WALK_IN = {
	RockHollow = true,
	CaveGrotto = true,
	Shrine = true,
} :: { [string]: boolean }
-- Secrets waived by name until their host is fixed elsewhere ("<rules>: <reason>", as LogicOk).
LogicLint.SECRET_OK = {} :: { [string]: string }

-- rule 2 (orphan)
LogicLint.BACKED_MIN = 0.4 -- share of the back face set into a mass
LogicLint.NICHE_MAX_WIDTH = 16 -- wider back walls are stalls or pens, not niches
LogicLint.NICHE_MAX_BACK = 3 -- a niche's back wall is a slab this thick at most (thicker: a rock mass)
LogicLint.MOUTH_MIN = 0.8 -- a walk-in mouth is at least this many avatars tall (a furnace door is smaller)
LogicLint.ROCKY = {
	[Enum.Material.Rock] = true,
	[Enum.Material.Basalt] = true,
	[Enum.Material.Slate] = true,
	[Enum.Material.Granite] = true,
	[Enum.Material.Sandstone] = true,
	[Enum.Material.Limestone] = true,
	[Enum.Material.Pebble] = true,
	[Enum.Material.Glacier] = true,
	[Enum.Material.Ice] = true,
	[Enum.Material.Snow] = true,
} :: { [Enum.Material]: boolean }

-- rule 4 (scale): plausible total height per kind (`match`: a Lua pattern on the PropKind, first hit
-- wins); outside [lo, hi] is a warning, outside [lo * 0.7, hi * 1.4] an error
-- `surface`: measure the top of the largest level part (a table's top, not the lamp on it)
export type ScaleRow = { match: string, lo: number, hi: number, what: string, surface: boolean? }
LogicLint.SCALE = {
	{ match = "^Armchair$", lo = 2.5, hi = 6, what = "an armchair" },
	{ match = "^Chair$", lo = 2.6, hi = 6, what = "a chair" },
	{ match = "Stool$", lo = 1.4, hi = 3.6, what = "a stool" },
	{ match = "SortingBench", lo = 2.4, hi = 5, what = "a work bench", surface = true },
	{ match = "^Bench$", lo = 1.4, hi = 4.5, what = "a bench", surface = true },
	{ match = "Table$", lo = 2.4, hi = 4.8, what = "a table", surface = true },
	{ match = "^Desk$", lo = 2.4, hi = 4.8, what = "a desk", surface = true },
	{ match = "CrateStack", lo = 2, hi = 14, what = "a crate stack" },
	{ match = "Crate$", lo = 1.2, hi = 7, what = "a crate" },
	{ match = "Barrel", lo = 1.8, hi = 6.5, what = "a barrel" },
	{ match = "FloorLamp", lo = 3.5, hi = 8, what = "a floor lamp" },
	{ match = "^Lamp$", lo = 6, hi = 18, what = "a lamp post" },
	{ match = "Fence", lo = 2, hi = 7, what = "a fence" },
	{ match = "Bookshelf", lo = 4, hi = 11, what = "a bookshelf" },
	{ match = "^Stove$", lo = 2, hi = 7, what = "a stove" },
	{ match = "WoodBox", lo = 0.8, hi = 4, what = "a wood box" },
	{ match = "Wheelbarrow", lo = 1.4, hi = 4, what = "a wheelbarrow" },
	{ match = "ToolRack", lo = 3, hi = 9, what = "a tool rack" },
} :: { ScaleRow }
-- parts left out of a prop's height: a stove's pipe to the roof, a lamp's hanging chain
LogicLint.SCALE_SKIP = { "Pipe", "Flue", "Collar", "Chimney", "Stack", "Chain" }
LogicLint.DOOR_MIN = 1.3 -- a dwelling's door is at least this many avatars tall (owner: about 8 studs)
LogicLint.DOOR_WIDTH = 3
LogicLint.EAVES_OVER_HEAD = 1 -- a dwelling's lowest roof part clears the avatar by this much
-- house-like models (name, PropKind or Architectural reason, lower case)
LogicLint.DWELLINGS = {
	"house",
	"cabin",
	"hut",
	"shed",
	"igloo",
	"cottage",
	"lodge",
	"wing",
	"kiosk",
	"shop",
	"barn",
	"home",
	"observatory",
} :: { string }
LogicLint.STAIR_RISE_MAX = 2.0 -- taller steps are rock steps (a jump route), not stairs
LogicLint.STAIR_RISE_WALK = 1.6 -- a step a character walks up
LogicLint.STAIR_RUN_MIN = 0.8
LogicLint.EYEPIECE = { lo = 3.6, hi = 6.2 } -- an eyepiece's height over the platform an observer stands on

-- rule 5 (material): materials whose texture reads only on their own hues (h, s, v in 0..1)
LogicLint.NATIVE = {
	-- the painted ice reads on whites, blues, greens and violets (every zone's ice tint); on a saturated
	-- warm colour it turns into green-brown stripes (owner 2026-12-08, the Forge's frozen lava fall)
	[Enum.Material.Glacier] = function(h: number, s: number, _v: number): boolean
		return s < 0.45 or (h >= 0.17 and h <= 0.92)
	end,
	[Enum.Material.Ice] = function(h: number, s: number, _v: number): boolean
		return s < 0.45 or (h >= 0.17 and h <= 0.92)
	end,
	[Enum.Material.Foil] = function(h: number, s: number, _v: number): boolean
		return s < 0.25 or (h >= 0.07 and h <= 0.18) -- silver or gold
	end,
	[Enum.Material.CrackedLava] = function(h: number, _s: number, v: number): boolean
		return h <= 0.12 or h >= 0.92 or v < 0.25 -- red to orange, or dark
	end,
	[Enum.Material.DiamondPlate] = function(_h: number, s: number, _v: number): boolean
		return s < 0.3
	end,
	[Enum.Material.CorrodedMetal] = function(_h: number, s: number, _v: number): boolean
		return s < 0.5
	end,
} :: { [Enum.Material]: (number, number, number) -> boolean }
LogicLint.TEXTURE_FACE = 10 -- a face this big (studs^2) on the wrong hue: error (warn from 3)
LogicLint.SHADE_FACE = 36 -- texture shading on a face this big: a large structure
LogicLint.NEON_FACE = 64 -- one opaque Neon face over this (an 8x8 glow): warn
LogicLint.NEON_TOTAL = 160 -- an object's opaque Neon over this: warn (ground and backdrop glow skipped)
-- the palette's MaterialVariants (Config/MaterialPalette); others on large parts are texture shading
LogicLint.VARIANTS = {
	[""] = true,
	TP_Snow = true,
	TP_Grass = true,
	TP_Glacier = true,
	TP_Rock = true,
	TP_Sandstone = true,
	TP_Brick = true,
	TP_Cobble = true,
	TP_Wood = true,
} :: { [string]: boolean }

-- rule 6 (style)
LogicLint.TERRACE_LEVELS = 3
LogicLint.CRAG_TILTED = 8
LogicLint.TILT_MIN = 6 -- degrees: a rock tilted this much is a natural piece

-- rule 8 (blocked)
LogicLint.APPROACH_HALF = 6 -- Biome.APPROACH_HALF
LogicLint.CLEAR_DEPTH = 2.5 -- the least depth of a clear box in front of a foot, top or door
LogicLint.RAIL_END_BACK = 3 -- rule 3: the last studs of a rail end ...
LogicLint.RAIL_END_MARGIN = 1 -- ... keep this much clear ground beside and over them
LogicLint.SMALL_BLOCKER = 1.5 -- blockers all narrower than this (a stool, a bucket) only warn
-- an open door's leaf and fittings swing against the wall beside the opening: not in the way
LogicLint.DOOR_HARDWARE = { "Leaf", "Strap", "Handle", "Hinge", "Groove", "Knob", "Latch" }

LogicLint.RULES = { "hidden", "orphan", "endpoint", "scale", "material", "style", "unclear", "blocked" }

export type Finding = {
	rule: string,
	severity: string, -- "error" | "warn"
	zone: string,
	path: string,
	position: Vector3,
	message: string,
	waived: string?, -- the LogicOk reason (waived findings only)
}

export type Options = {
	groundY: number?,
	anchors: Instance?, -- the SecretAnchors folder (default: the world root's, else ServerStorage's)
	rules: { [string]: boolean }?, -- only these rules (default all)
	zone: string?, -- the zone id when `root` is a single area
}

-- Geometry -------------------------------------------------------------------------------------------

type Rec = {
	part: BasePart,
	cf: CFrame,
	half: Vector3,
	lo: Vector3,
	hi: Vector3,
	visible: boolean, -- Transparency < 0.95
	opaque: boolean, -- Transparency < 0.5: blocks a view
	solid: boolean, -- CanCollide
	walk: boolean, -- Walkway attribute
	obj: Instance?, -- innermost Model with PropKind or Architectural
	top: Instance, -- the thing a player names: outermost model below the area (a landmark's piece)
	decor: boolean, -- under a Dressing / Clusters / Scenery / Slick folder
	structure: boolean, -- under a Ground / Walls / Path / Bounds / Boundary / Backdrop folder
	stamp: number,
}

local DECOR_FOLDERS = { Dressing = true, Clusters = true, Scenery = true, Slick = true } :: { [string]: boolean }
-- structural folders: ground, walls, paths, boundaries, backdrops (rule 7 skips them)
local STRUCTURE_FOLDERS = {
	Ground = true,
	Walls = true,
	Path = true,
	Bounds = true,
	Boundary = true,
	Backdrop = true,
	IceField = true,
} :: { [string]: boolean }

local CELL = 16

local function aabb(cf: CFrame, half: Vector3): (Vector3, Vector3)
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local e = Vector3.new(
		math.abs(R.X) * half.X + math.abs(U.X) * half.Y + math.abs(L.X) * half.Z,
		math.abs(R.Y) * half.X + math.abs(U.Y) * half.Y + math.abs(L.Y) * half.Z,
		math.abs(R.Z) * half.X + math.abs(U.Z) * half.Y + math.abs(L.Z) * half.Z
	)
	return cf.Position - e, cf.Position + e
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unitOr(v: Vector3, fallback: Vector3): Vector3
	local m = v.Magnitude
	return if m > 1e-6 then v / m else fallback
end

-- Where the segment o .. o + d enters the box `r` (fraction 0..1); nil when it misses or starts inside
-- (as Roblox rays: a part the ray starts in is not hit).
local function segEnter(r: Rec, o: Vector3, d: Vector3): number?
	local lo = r.cf:PointToObjectSpace(o)
	local ld = r.cf:VectorToObjectSpace(d)
	local h = r.half
	if math.abs(lo.X) <= h.X and math.abs(lo.Y) <= h.Y and math.abs(lo.Z) <= h.Z then
		return nil
	end
	local t0, t1 = 0, 1
	-- X
	if math.abs(ld.X) < 1e-9 then
		if math.abs(lo.X) > h.X then
			return nil
		end
	else
		local a, b = (-h.X - lo.X) / ld.X, (h.X - lo.X) / ld.X
		if a > b then
			a, b = b, a
		end
		t0, t1 = math.max(t0, a), math.min(t1, b)
		if t0 > t1 then
			return nil
		end
	end
	-- Y
	if math.abs(ld.Y) < 1e-9 then
		if math.abs(lo.Y) > h.Y then
			return nil
		end
	else
		local a, b = (-h.Y - lo.Y) / ld.Y, (h.Y - lo.Y) / ld.Y
		if a > b then
			a, b = b, a
		end
		t0, t1 = math.max(t0, a), math.min(t1, b)
		if t0 > t1 then
			return nil
		end
	end
	-- Z
	if math.abs(ld.Z) < 1e-9 then
		if math.abs(lo.Z) > h.Z then
			return nil
		end
	else
		local a, b = (-h.Z - lo.Z) / ld.Z, (h.Z - lo.Z) / ld.Z
		if a > b then
			a, b = b, a
		end
		t0, t1 = math.max(t0, a), math.min(t1, b)
		if t0 > t1 then
			return nil
		end
	end
	return t0
end

local function inside(r: Rec, p: Vector3, grow: number): boolean
	local l = r.cf:PointToObjectSpace(p)
	return math.abs(l.X) <= r.half.X + grow and math.abs(l.Y) <= r.half.Y + grow and math.abs(l.Z) <= r.half.Z + grow
end

-- Oriented boxes overlap (separating axis test; `shrink` studs off every half extent).
local function boxesOverlap(ca: CFrame, ha: Vector3, cb: CFrame, hb: Vector3, shrink: number): boolean
	local A = { ca.RightVector, ca.UpVector, ca.LookVector }
	local B = { cb.RightVector, cb.UpVector, cb.LookVector }
	local ea = { ha.X - shrink, ha.Y - shrink, ha.Z - shrink }
	local eb = { hb.X - shrink, hb.Y - shrink, hb.Z - shrink }
	if ea[1] <= 0 or ea[2] <= 0 or ea[3] <= 0 or eb[1] <= 0 or eb[2] <= 0 or eb[3] <= 0 then
		return false
	end
	local d = cb.Position - ca.Position
	local function separated(L: Vector3): boolean
		local m = L.Magnitude
		if m < 1e-6 then
			return false
		end
		L /= m
		local ra = math.abs(A[1]:Dot(L)) * ea[1] + math.abs(A[2]:Dot(L)) * ea[2] + math.abs(A[3]:Dot(L)) * ea[3]
		local rb = math.abs(B[1]:Dot(L)) * eb[1] + math.abs(B[2]:Dot(L)) * eb[2] + math.abs(B[3]:Dot(L)) * eb[3]
		return math.abs(d:Dot(L)) > ra + rb
	end
	for i = 1, 3 do
		if separated(A[i]) or separated(B[i]) then
			return false
		end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if separated(A[i]:Cross(B[j])) then
				return false
			end
		end
	end
	return true
end

-- The part's local axis that points most up (signed, so its Y > 0), its half extent, and the two
-- other axes with theirs.
local function upAxis(cf: CFrame, half: Vector3): (Vector3, number, Vector3, number, Vector3, number)
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local ar, au, al = math.abs(R.Y), math.abs(U.Y), math.abs(L.Y)
	if au >= ar and au >= al then
		return (if U.Y < 0 then -U else U), half.Y, R, half.X, L, half.Z
	elseif ar >= al then
		return (if R.Y < 0 then -R else R), half.X, U, half.Y, L, half.Z
	end
	return (if L.Y < 0 then -L else L), half.Z, R, half.X, U, half.Y
end

-- Degrees between the part's most upright axis and world up.
local function tiltOf(cf: CFrame): number
	local m = math.max(math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(cf.LookVector.Y))
	return math.deg(math.acos(math.clamp(m, -1, 1)))
end

local function luminance(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

local function largestFace(size: Vector3): number
	local a, b, c = size.X, size.Y, size.Z
	return math.max(a * b, b * c, a * c)
end

-- Scene ----------------------------------------------------------------------------------------------

type Scene = {
	zone: string,
	root: Instance,
	world: Instance,
	recs: { Rec },
	byPart: { [BasePart]: Rec },
	cells: { [number]: { Rec } },
	stamp: number,
	groundY: number,
	eyes: { Vector3 }?,
	tops: { [Instance]: number }, -- coverTop's cache: the highest top of each object
}

local function key(cx: number, cz: number): number
	return cx * 8192 + cz
end

local function identityOf(node: Instance?, stop: Instance): Instance?
	while node and node ~= stop do
		if
			node:IsA("Model") and (node:GetAttribute("PropKind") ~= nil or node:GetAttribute("Architectural") ~= nil)
		then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- the outermost model below the area (a landmark's piece, not the Landmark model), else the part
local function topOf(p: Instance, stop: Instance): Instance
	local best: Instance = p
	local below: Instance = p
	local node: Instance? = p.Parent
	while node and node ~= stop do
		if node:IsA("Model") then
			if node.Name == "Landmark" then
				best = below
			else
				best = node
			end
		end
		below = node
		node = node.Parent
	end
	return best
end

local function underFolder(p: Instance, stop: Instance, set: { [string]: boolean }): boolean
	local node: Instance? = p.Parent
	while node and node ~= stop do
		if node:IsA("Folder") and set[node.Name] then
			return true
		end
		node = node.Parent
	end
	return false
end

local function inDecor(p: Instance, stop: Instance): boolean
	return underFolder(p, stop, DECOR_FOLDERS)
end

local function newScene(zoneRoot: Instance, zone: string, world: Instance, groundY: number): Scene
	local s: Scene = {
		zone = zone,
		root = zoneRoot,
		world = world,
		recs = {},
		byPart = {},
		cells = {},
		stamp = 0,
		groundY = groundY,
		eyes = nil,
		tops = {},
	}
	for _, d in zoneRoot:GetDescendants() do
		if d:IsA("BasePart") then
			local half = d.Size / 2
			local cf = d.CFrame
			local lo, hi = aabb(cf, half)
			local r: Rec = {
				part = d,
				cf = cf,
				half = half,
				lo = lo,
				hi = hi,
				visible = d.Transparency < 0.95,
				opaque = d.Transparency < 0.5,
				solid = d.CanCollide,
				walk = d:GetAttribute("Walkway") ~= nil,
				obj = identityOf(d.Parent, zoneRoot),
				top = topOf(d, zoneRoot),
				decor = inDecor(d, zoneRoot),
				structure = underFolder(d, zoneRoot, STRUCTURE_FOLDERS),
				stamp = 0,
			}
			table.insert(s.recs, r)
			s.byPart[d] = r
			for cx = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
				for cz = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
					local k = key(cx, cz)
					local list = s.cells[k]
					if not list then
						list = {}
						s.cells[k] = list
					end
					table.insert(list, r)
				end
			end
		end
	end
	return s
end

-- Records whose world box meets [lo, hi].
local function query(s: Scene, lo: Vector3, hi: Vector3): { Rec }
	s.stamp += 1
	local stamp = s.stamp
	local out: { Rec } = {}
	for cx = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
		for cz = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
			local list = s.cells[key(cx, cz)]
			if list then
				for _, r in list do
					if r.stamp ~= stamp then
						r.stamp = stamp
						if
							r.hi.X >= lo.X
							and r.lo.X <= hi.X
							and r.hi.Y >= lo.Y
							and r.lo.Y <= hi.Y
							and r.hi.Z >= lo.Z
							and r.lo.Z <= hi.Z
						then
							table.insert(out, r)
						end
					end
				end
			end
		end
	end
	return out
end

-- Grid cells a segment crosses (2D DDA in XZ).
local function cellsAlong(a: Vector3, b: Vector3): { number }
	local x0, z0, x1, z1 = a.X / CELL, a.Z / CELL, b.X / CELL, b.Z / CELL
	local cx, cz = math.floor(x0), math.floor(z0)
	local ex, ez = math.floor(x1), math.floor(z1)
	local out = { key(cx, cz) }
	local dx, dz = x1 - x0, z1 - z0
	local sx = if dx > 0 then 1 elseif dx < 0 then -1 else 0
	local sz = if dz > 0 then 1 elseif dz < 0 then -1 else 0
	local tMaxX = if sx ~= 0 then ((if sx > 0 then cx + 1 else cx) - x0) / dx else math.huge
	local tMaxZ = if sz ~= 0 then ((if sz > 0 then cz + 1 else cz) - z0) / dz else math.huge
	local tDX = if sx ~= 0 then math.abs(1 / dx) else math.huge
	local tDZ = if sz ~= 0 then math.abs(1 / dz) else math.huge
	local guard = 0
	while (cx ~= ex or cz ~= ez) and guard < 4096 do
		if tMaxX < tMaxZ then
			cx += sx
			tMaxX += tDX
		else
			cz += sz
			tMaxZ += tDZ
		end
		table.insert(out, key(cx, cz))
		guard += 1
	end
	return out
end

-- The first record (accepted by `accept`) the segment a -> b enters, and the fraction; nil when none.
local function firstHit(s: Scene, a: Vector3, b: Vector3, accept: (Rec) -> boolean, anyHit: boolean?): (Rec?, number)
	s.stamp += 1
	local stamp = s.stamp
	local d = b - a
	local mnX, mxX = math.min(a.X, b.X), math.max(a.X, b.X)
	local mnY, mxY = math.min(a.Y, b.Y), math.max(a.Y, b.Y)
	local mnZ, mxZ = math.min(a.Z, b.Z), math.max(a.Z, b.Z)
	local best: Rec? = nil
	local bestT = math.huge
	for _, k in cellsAlong(a, b) do
		local list = s.cells[k]
		if list then
			for _, r in list do
				if r.stamp ~= stamp then
					r.stamp = stamp
					if
						r.hi.X >= mnX
						and r.lo.X <= mxX
						and r.hi.Y >= mnY
						and r.lo.Y <= mxY
						and r.hi.Z >= mnZ
						and r.lo.Z <= mxZ
						and accept(r)
					then
						local t = segEnter(r, a, d)
						if t and t < bestT then
							best, bestT = r, t
							if anyHit then
								return best, bestT
							end
						end
					end
				end
			end
		end
	end
	return best, bestT
end

local function opaqueRec(r: Rec): boolean
	return r.opaque
end

local function solidRec(r: Rec): boolean
	return r.solid
end

-- Whether nothing opaque lies between a and b.
local function clearView(s: Scene, a: Vector3, b: Vector3): boolean
	local hit = firstHit(s, a, b, opaqueRec, true)
	return hit == nil
end

-- The highest solid top under (x, z) between yFrom (down) and yTo, and its record; `skip` drops parts.
local function floorAt(
	s: Scene,
	x: number,
	z: number,
	yFrom: number,
	yTo: number,
	skip: ((Rec) -> boolean)?
): (number?, Rec?)
	local a, b = Vector3.new(x, yFrom, z), Vector3.new(x, yTo, z)
	local hit, t = firstHit(s, a, b, function(r: Rec): boolean
		return r.solid and not (skip and skip(r))
	end)
	if hit then
		return yFrom + (yTo - yFrom) * t, hit
	end
	return nil, nil
end

-- Solid records meeting the oriented box (cf, size), minus `skip`.
local function solidsIn(s: Scene, cf: CFrame, size: Vector3, skip: ((Rec) -> boolean)?): { Rec }
	local half = size / 2
	local lo, hi = aabb(cf, half)
	local out: { Rec } = {}
	for _, r in query(s, lo, hi) do
		if r.solid and not (skip and skip(r)) and boxesOverlap(cf, half, r.cf, r.half, 0.05) then
			table.insert(out, r)
		end
	end
	return out
end

local function isUnder(r: Rec, model: Instance): boolean
	return r.part:IsDescendantOf(model)
end

-- Findings ---------------------------------------------------------------------------------------------

local function pathOf(inst: Instance, world: Instance): string
	local parts = { inst.Name }
	local node = inst.Parent
	while node and node ~= world and node.Parent do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end
	return table.concat(parts, "/")
end

local KNOWN_RULES: { [string]: boolean } = {}
for _, r in LogicLint.RULES do
	KNOWN_RULES[r] = true
end

-- The reason a LogicOk value `v` gives for waiving `rule`, or nil ("<rules>: <reason>" waives only the
-- listed rules; any other text waives every rule).
local function reasonIn(v: string, rule: string): string?
	local list, reason = string.match(v, "^([%a,%s]+):%s*(.+)$")
	if not (list and reason) then
		return v
	end
	local all = true
	local hit = false
	for _, token in string.split(list, ",") do
		local t = string.gsub(token, "%s", "")
		if t ~= "" then
			if not KNOWN_RULES[t] then
				all = false
			elseif t == rule then
				hit = true
			end
		end
	end
	if not all then
		return v -- not a rule list: the whole string is the reason for every rule
	end
	return if hit then reason else nil
end

-- The LogicOk reason that waives `rule` for `inst` (on itself or an ancestor below `stop`), or nil.
function LogicLint.waiver(inst: Instance, stop: Instance?, rule: string): string?
	local node: Instance? = inst
	while node and node ~= stop do
		local v = node:GetAttribute("LogicOk")
		if type(v) == "string" and v ~= "" then
			local r = reasonIn(v, rule)
			if r then
				return r
			end
		end
		node = node.Parent
	end
	return nil
end

type Ctx = {
	s: Scene,
	rules: { [string]: boolean }?,
	out: { Finding },
	waived: { Finding },
	seen: { [string]: boolean },
}

local function wants(ctx: Ctx, rule: string): boolean
	return ctx.rules == nil or (ctx.rules :: { [string]: boolean })[rule] == true
end

-- `okAlso`: a further LogicOk value that applies (a secret's SECRET_OK entry or its anchor's LogicOk)
local function add(
	ctx: Ctx,
	rule: string,
	severity: string,
	inst: Instance,
	pos: Vector3,
	message: string,
	okAlso: string?
)
	local path = pathOf(inst, ctx.s.world)
	local id = `{rule}|{path}|{message}`
	if ctx.seen[id] then
		return
	end
	ctx.seen[id] = true
	local f: Finding = {
		rule = rule,
		severity = severity,
		zone = ctx.s.zone,
		path = path,
		position = pos,
		message = message,
	}
	local ok = LogicLint.waiver(inst, ctx.s.root.Parent, rule)
	if not ok and okAlso then
		ok = reasonIn(okAlso, rule)
	end
	if ok then
		f.waived = ok
		table.insert(ctx.waived, f)
	else
		table.insert(ctx.out, f)
	end
end

local function fmt(v: Vector3): string
	return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

-- Objects -------------------------------------------------------------------------------------------------

local function kindOf(m: Instance): string
	local k = m:GetAttribute("PropKind")
	if type(k) == "string" then
		return k
	end
	local stripped = string.gsub(m.Name, "[%d_%-]+$", "")
	return if stripped == "" then m.Name else stripped
end

local function labelOf(m: Instance): string
	local a = m:GetAttribute("Architectural")
	local k = m:GetAttribute("PropKind")
	return string.lower(
		m.Name .. " " .. (if type(k) == "string" then k else "") .. " " .. (if type(a) == "string" then a else "")
	)
end

local function partsOf(s: Scene, m: Instance): { Rec }
	local out: { Rec } = {}
	if m:IsA("BasePart") then
		local r = s.byPart[m]
		if r then
			table.insert(out, r)
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local r = s.byPart[d]
			if r then
				table.insert(out, r)
			end
		end
	end
	return out
end

local function boundsOf(list: { Rec }): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, r in list do
		lo, hi = lo:Min(r.lo), hi:Max(r.hi)
	end
	return lo, hi
end

-- Every model under the area with PropKind or Architectural (any depth).
local function objectsOf(s: Scene): { Model }
	local out: { Model } = {}
	for _, d in s.root:GetDescendants() do
		if d:IsA("Model") and (d:GetAttribute("PropKind") ~= nil or d:GetAttribute("Architectural") ~= nil) then
			table.insert(out, d)
		end
	end
	return out
end

local function anyMatch(text: string, words: { string }): boolean
	for _, w in words do
		if string.find(text, w, 1, true) then
			return true
		end
	end
	return false
end

-- The walk eyes of an area: samples over every Walkway part's top, EYE above it, outside any solid.
local function eyesOf(s: Scene): { Vector3 }
	if s.eyes then
		return s.eyes :: { Vector3 }
	end
	local out: { Vector3 } = {}
	for _, r in s.recs do
		if r.walk then
			local up, hu, a1, h1, a2, h2 = upAxis(r.cf, r.half)
			local topC = r.cf.Position + up * hu
			local n1 = math.max(1, math.floor(2 * h1 / LogicLint.EYE_SPACING + 0.5))
			local n2 = math.max(1, math.floor(2 * h2 / LogicLint.EYE_SPACING + 0.5))
			for i = 1, n1 do
				for j = 1, n2 do
					local u = -h1 + (i - 0.5) * (2 * h1 / n1)
					local v = -h2 + (j - 0.5) * (2 * h2 / n2)
					local p = topC + flat(a1) * u + flat(a2) * v
					local eye = Vector3.new(p.X, topC.Y + LogicLint.EYE, p.Z)
					local blocked = false
					for _, q in query(s, eye - Vector3.one * 0.1, eye + Vector3.one * 0.1) do
						if q.solid and q.opaque and inside(q, eye, 0) then
							blocked = true
							break
						end
					end
					if not blocked then
						table.insert(out, eye)
					end
				end
			end
		end
	end
	s.eyes = out
	return out
end

-- Walk eyes within VIEW_RANGE of `p` (flat), nearest first, at most MAX_EYES.
local function eyesNear(s: Scene, p: Vector3): { Vector3 }
	local list: { { e: Vector3, d: number } } = {}
	for _, e in eyesOf(s) do
		local d = flat(e - p).Magnitude
		if d <= LogicLint.VIEW_RANGE then
			table.insert(list, { e = e, d = d })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local out: { Vector3 } = {}
	for i = 1, math.min(#list, LogicLint.MAX_EYES) do
		table.insert(out, list[i].e)
	end
	return out
end

-- Whether a climb of JUMP-high steps (REACH_ACROSS apart) leads from the ground to a surface at height
-- `floorY` under `at`.
local function climbable(s: Scene, at: Vector3, floorY: number): boolean
	local R = 60
	local list = query(
		s,
		Vector3.new(at.X - R, s.groundY - 2, at.Z - R),
		Vector3.new(at.X + R, floorY + LogicLint.JUMP, at.Z + R)
	)
	type Node = { lo: Vector3, hi: Vector3, top: number }
	local nodes: { Node } = {}
	local goal: { [number]: boolean } = {}
	for _, r in list do
		if r.solid and r.visible then
			local up = upAxis(r.cf, r.half)
			if up.Y > 0.85 then
				local n: Node = { lo = r.lo, hi = r.hi, top = r.hi.Y }
				table.insert(nodes, n)
				if
					math.abs(n.top - floorY) <= 0.8
					and at.X >= r.lo.X - 0.5
					and at.X <= r.hi.X + 0.5
					and at.Z >= r.lo.Z - 0.5
					and at.Z <= r.hi.Z + 0.5
				then
					goal[#nodes] = true
				end
			end
		end
	end
	local function gap(a: Node, b: Node): number
		local gx = math.max(0, b.lo.X - a.hi.X, a.lo.X - b.hi.X)
		local gz = math.max(0, b.lo.Z - a.hi.Z, a.lo.Z - b.hi.Z)
		return math.sqrt(gx * gx + gz * gz)
	end
	local seen: { [number]: boolean } = {}
	local queue: { number } = {}
	for i, n in nodes do
		if n.top <= s.groundY + LogicLint.JUMP then
			seen[i] = true
			table.insert(queue, i)
		end
	end
	local head = 1
	while head <= #queue do
		local i = queue[head]
		head += 1
		if goal[i] then
			return true
		end
		local a = nodes[i]
		for j, b in nodes do
			if not seen[j] and b.top <= a.top + LogicLint.JUMP and gap(a, b) <= LogicLint.REACH_ACROSS then
				seen[j] = true
				table.insert(queue, j)
			end
		end
	end
	return false
end

-- Rule 1: hidden things are hidden but findable ----------------------------------------------------------

type Secret = {
	name: string,
	model: Model?,
	at: Vector3,
	kind: string,
	walkIn: boolean, -- a walk-in hideout (WALK_IN kind or the Hidden attribute): the secret is the place inside
	ok: string?, -- a LogicOk value for this secret (SECRET_OK by name, else the anchor's own LogicOk)
}

local function anchorsFolder(world: Instance, o: Options): Instance?
	if o.anchors then
		return o.anchors
	end
	local f = world:FindFirstChild("SecretAnchors")
	if f then
		return f
	end
	if world:IsDescendantOf(game) then
		return ServerStorage:FindFirstChild("SecretAnchors")
	end
	return nil
end

local function secretsOf(s: Scene, o: Options, objects: { Model }): { Secret }
	local out: { Secret } = {}
	local folder = anchorsFolder(s.world, o)
	if folder then
		for _, c in folder:GetChildren() do
			local at = c:GetAttribute("At")
			local area = c:GetAttribute("Area")
			local kind = c:GetAttribute("Kind")
			-- an anchor in a zone's part (its `Part`, as the Heartwood's "inner" in the sanctum zone, owner
			-- 2026-12-09: the Hidden Shrine's bell) belongs to the area root of that part
			local part = c:GetAttribute("Part")
			local mine = if part ~= nil then part == s.root:GetAttribute("Part") else area == s.zone
			if typeof(at) == "Vector3" and mine then
				local best: Model? = nil
				local bestD = 25
				for _, m in objects do
					if m:GetAttribute("PropKind") == kind then
						local lo, hi = boundsOf(partsOf(s, m))
						local q = at:Max(lo):Min(hi)
						local d = (q - at).Magnitude
						if d < bestD then
							best, bestD = m, d
						end
					end
				end
				local okAttr = c:GetAttribute("LogicOk")
				table.insert(out, {
					name = c.Name,
					model = best,
					at = at,
					kind = if type(kind) == "string" then kind else "?",
					walkIn = type(kind) == "string" and LogicLint.WALK_IN[kind] == true,
					ok = LogicLint.SECRET_OK[c.Name]
						or (if type(okAttr) == "string" and okAttr ~= "" then okAttr else nil),
				})
			end
		end
	end
	for _, m in objects do
		if m:GetAttribute("Hidden") ~= nil then
			local at = m:GetAttribute("HiddenAt")
			local lo, hi = boundsOf(partsOf(s, m))
			table.insert(out, {
				name = m.Name,
				model = m,
				at = if typeof(at) == "Vector3" then at else Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2),
				kind = kindOf(m),
				walkIn = true,
				ok = nil,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

-- The highest top of the object a record belongs to (its innermost PropKind / Architectural model; a
-- loose part is its own object): how tall a cover it makes.
local function coverTop(s: Scene, r: Rec): number
	local obj = r.obj
	if not obj then
		return r.hi.Y
	end
	local v = s.tops[obj]
	if v == nil then
		local _, hi = boundsOf(partsOf(s, obj))
		v = hi.Y
		s.tops[obj] = v
	end
	return v :: number
end

-- Whether nothing that hides lies between a and b: an opaque part whose object tops `minTop`, not in
-- `skip` (a secret object's own parts: a lantern does not hide itself).
local function coverView(s: Scene, a: Vector3, b: Vector3, minTop: number, skip: { [Rec]: boolean }): boolean
	local hit = firstHit(s, a, b, function(r: Rec): boolean
		return r.opaque and not skip[r] and coverTop(s, r) >= minTop
	end, true)
	return hit == nil
end

-- A secret's sight numbers (rule 1): the walk test and the roam test (LogicLint.SEEN_* and ROAM_*).
export type Sight = {
	name: string,
	zone: string,
	kind: string,
	at: Vector3,
	floor: number, -- the ground under the prop at the spot (its own parts left out)
	eyes: number, -- walk eyes within SEEN_RANGE (the nearest MAX_EYES)
	seen: number, -- of those, the ones that see the spot
	nearest: number, -- the nearest seeing walk eye (flat studs; math.huge when none)
	nearestEye: Vector3?, -- the nearest walk eye at any range (views and renders)
	climb: boolean, -- the floor is more than JUMP up: no roam verdict
	samples: number, -- valid roam samples
	roamSeen: number, -- of those, the ones that see the spot
	roam: number?, -- roamSeen / samples; nil without a verdict (climb-gated, or under ROAM_MIN samples)
	farSamples: number, -- valid far samples (FAR_MIN-FAR_RANGE studs round it; 0 when climb-gated)
	farSeen: number, -- of those, the ones that see the spot
	farMax: number, -- the farthest seeing far sample (flat studs; 0 when none)
	farAt: Vector3?, -- that sample's eye
	farEyes: { Vector3 }, -- every far sample's eye that sees it (probes and renders)
}

local function sightOf(s: Scene, sec: Secret, model: Model): Sight
	-- the floor a player stands on at the spot: the ground under the prop, its own parts left out (a
	-- lantern's window, a well's ice and a bell are the prompt's part, not where a player stands)
	local floorY = floorAt(s, sec.at.X, sec.at.Z, sec.at.Y + 1, sec.at.Y - 8, function(r: Rec): boolean
		return isUnder(r, model)
	end)
	if not floorY then
		floorY = math.max(s.groundY, sec.at.Y - 8)
	end
	local fy = floorY :: number
	local base = Vector3.new(sec.at.X, fy, sec.at.Z)
	local t1, t2 = base + Vector3.new(0, 1.5, 0), base + Vector3.new(0, 3.5, 0)
	local minTop = fy + LogicLint.COVER_MIN
	-- an object secret (a lantern, a well, a sled) is the thing seen: its own parts hide nothing (its cover
	-- is a model of its own, as the hideouts' crags); a walk-in hideout's walls hide the place inside
	local skip: { [Rec]: boolean } = {}
	if not sec.walkIn then
		for _, r in partsOf(s, model) do
			skip[r] = true
		end
	end
	local function sees(e: Vector3): boolean
		-- cast from the spot to the eye: a part the spot is in does not hide it
		return coverView(s, t1, e, minTop, skip) or coverView(s, t2, e, minTop, skip)
	end
	-- the walk test
	local near: { { e: Vector3, d: number } } = {}
	local nearestEye: Vector3? = nil
	local nearestD = math.huge
	for _, e in eyesOf(s) do
		local d = flat(e - base).Magnitude
		if d < nearestD then
			nearestEye, nearestD = e, d
		end
		if d <= LogicLint.SEEN_RANGE then
			table.insert(near, { e = e, d = d })
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	local eyes = math.min(#near, LogicLint.MAX_EYES)
	local seen, nearest = 0, math.huge
	for i = 1, eyes do
		if sees(near[i].e) then
			seen += 1
			nearest = math.min(nearest, near[i].d)
		end
	end
	-- the roam test
	local climb = fy > s.groundY + LogicLint.JUMP
	local samples, roamSeen = 0, 0
	if not climb then
		local lo, hi = boundsOf(partsOf(s, model))
		local g = LogicLint.ROAM_OWN
		for _, rad in LogicLint.ROAM_RINGS do
			for k = 0, LogicLint.ROAM_AZIMUTHS - 1 do
				local a = k / LogicLint.ROAM_AZIMUTHS * math.pi * 2
				local gx, gz = base.X + math.cos(a) * rad, base.Z + math.sin(a) * rad
				if gx >= lo.X - g and gx <= hi.X + g and gz >= lo.Z - g and gz <= hi.Z + g then
					continue -- at the prop itself
				end
				local gy = floorAt(s, gx, gz, fy + 12, fy - LogicLint.ROAM_FLOOR)
				if not gy or math.abs(gy - fy) > LogicLint.ROAM_FLOOR then
					continue -- another level (a ledge, a cliff top) or off the area
				end
				local eye = Vector3.new(gx, gy + LogicLint.EYE, gz)
				local blocked = false
				for _, q in query(s, eye - Vector3.one * 0.1, eye + Vector3.one * 0.1) do
					if q.solid and q.opaque and inside(q, eye, 0) then
						blocked = true
						break
					end
				end
				if not blocked then
					samples += 1
					if sees(eye) then
						roamSeen += 1
					end
				end
			end
		end
	end
	-- the far test (Studio B69, A3): all the ground round it, not only the walks
	local farSamples, farSeen, farMax, farAt = 0, 0, 0, nil :: Vector3?
	local farEyes: { Vector3 } = {}
	if not climb then
		local step = LogicLint.FAR_SPACING
		local n = math.floor(LogicLint.FAR_RANGE / step)
		for i = -n, n do
			for k = -n, n do
				local d = math.sqrt(i * i + k * k) * step
				if d <= LogicLint.FAR_MIN or d > LogicLint.FAR_RANGE then
					continue
				end
				local gx, gz = base.X + i * step, base.Z + k * step
				local gy, under = floorAt(s, gx, gz, fy + 12, fy - LogicLint.ROAM_FLOOR)
				if not gy or not under or math.abs(gy - fy) > LogicLint.ROAM_FLOOR then
					continue
				end
				local node: Instance? = (under :: Rec).part.Parent
				local playable = true
				while node and node ~= s.root do
					if FAR_NOT_GROUND[node.Name] then
						playable = false
						break
					end
					node = node.Parent
				end
				if not playable then
					continue
				end
				local eye = Vector3.new(gx, gy + LogicLint.EYE, gz)
				local blocked = false
				for _, q in query(s, eye - Vector3.one * 0.1, eye + Vector3.one * 0.1) do
					if q.solid and q.opaque and inside(q, eye, 0) then
						blocked = true
						break
					end
				end
				if not blocked then
					farSamples += 1
					if sees(eye) then
						farSeen += 1
						table.insert(farEyes, eye)
						if d > farMax then
							farMax, farAt = d, eye
						end
					end
				end
			end
		end
	end
	return {
		name = sec.name,
		zone = s.zone,
		kind = sec.kind,
		at = sec.at,
		floor = fy,
		eyes = eyes,
		seen = seen,
		nearest = nearest,
		nearestEye = nearestEye,
		climb = climb,
		samples = samples,
		roamSeen = roamSeen,
		roam = if not climb and samples >= LogicLint.ROAM_MIN then roamSeen / samples else nil,
		farSamples = farSamples,
		farSeen = farSeen,
		farMax = farMax,
		farAt = farAt,
		farEyes = farEyes,
	}
end

local function ruleHidden(ctx: Ctx, o: Options, objects: { Model })
	local s = ctx.s
	for _, sec in secretsOf(s, o, objects) do
		local inst: Instance = sec.model or s.root
		local label = `{sec.name} ({sec.kind})`
		if not sec.model then
			add(
				ctx,
				"hidden",
				"warn",
				inst,
				sec.at,
				`{label}: no prop of its kind within 25 studs of its anchor`,
				sec.ok
			)
			continue
		end
		local model = sec.model :: Model
		-- findable: a floor under the spot, reachable from the ground
		local floorY = floorAt(s, sec.at.X, sec.at.Z, sec.at.Y + 1, sec.at.Y - 3)
		if not floorY and sec.at.Y <= s.groundY + 0.6 then
			floorY = s.groundY
		end
		if not floorY then
			add(ctx, "hidden", "error", model, sec.at, `{label}: no floor under its spot`, sec.ok)
		elseif floorY > s.groundY + LogicLint.JUMP and not climbable(s, sec.at, floorY) then
			add(
				ctx,
				"hidden",
				"error",
				model,
				sec.at,
				string.format(
					"%s: spot %.1f studs up with no climb of %.1f-stud steps from the ground",
					label,
					floorY - s.groundY,
					LogicLint.JUMP
				),
				sec.ok
			)
		end
		local base = Vector3.new(sec.at.X, (floorY or sec.at.Y), sec.at.Z)
		-- a walk-in hideout is not enclosed: some direction from the spot is open at body height for an
		-- avatar's width
		if sec.walkIn then
			local open = false
			for k = 0, 31 do
				local a = k / 32 * math.pi * 2
				local dir = Vector3.new(math.cos(a), 0, math.sin(a))
				local side = Vector3.new(-dir.Z, 0, dir.X) * (LogicLint.AVATAR_WIDTH * 0.4)
				local free = true
				for _, h in { 1.5, 4.0 } do
					for _, off in { Vector3.zero, side, -side } do
						local p0 = base + Vector3.new(0, h, 0) + off
						if firstHit(s, p0, p0 + dir * 9, solidRec, true) then
							free = false
							break
						end
					end
					if not free then
						break
					end
				end
				if free then
					open = true
					break
				end
			end
			if not open then
				add(
					ctx,
					"hidden",
					"error",
					model,
					sec.at,
					`{label}: enclosed, no opening an avatar fits through`,
					sec.ok
				)
			end
		end
		-- hidden for real (every secret): out of sight of the walks, and not bare on open ground
		local sight = sightOf(s, sec, model)
		if sight.eyes > 0 then
			local share = sight.seen / sight.eyes
			local msg = string.format(
				"%s: spot seen from %d of %d walk eyes within %d studs (%.0f%%, nearest %.0f studs)",
				label,
				sight.seen,
				sight.eyes,
				LogicLint.SEEN_RANGE,
				share * 100,
				sight.nearest
			)
			if share >= LogicLint.SEEN_ERROR and sight.eyes >= LogicLint.SEEN_MIN_EYES then
				add(ctx, "hidden", "error", model, sec.at, msg .. ": in plain sight", sec.ok)
			elseif share >= LogicLint.SEEN_WARN and sight.seen >= 2 then
				add(ctx, "hidden", "warn", model, sec.at, msg, sec.ok)
			end
		end
		if sight.roam then
			local roam = sight.roam :: number
			local msg = string.format(
				"%s: spot seen from %d of %d ground samples %d-%d studs round it (%.0f%%)",
				label,
				sight.roamSeen,
				sight.samples,
				LogicLint.ROAM_RINGS[1],
				LogicLint.ROAM_RINGS[#LogicLint.ROAM_RINGS],
				roam * 100
			)
			if roam >= LogicLint.ROAM_ERROR then
				add(ctx, "hidden", "error", model, sec.at, msg .. ": bare on open ground", sec.ok)
			elseif roam >= LogicLint.ROAM_WARN then
				add(ctx, "hidden", "warn", model, sec.at, msg .. ": little cover round it", sec.ok)
			end
		end
		if LogicLint.FAR_GATED[sec.name] and sight.farSamples >= LogicLint.FAR_MIN_SAMPLES then
			local share = sight.farSeen / sight.farSamples
			local msg = string.format(
				"%s: spot seen from %d of %d ground samples %d-%d studs round it (%.1f%%, the farthest %.0f studs",
				label,
				sight.farSeen,
				sight.farSamples,
				LogicLint.FAR_MIN,
				LogicLint.FAR_RANGE,
				share * 100,
				sight.farMax
			)
			if sight.farAt then
				msg ..= ` at {fmt(sight.farAt :: Vector3)}`
			end
			if share >= LogicLint.FAR_SHARE then
				add(ctx, "hidden", "error", model, sec.at, msg .. "): in view across the zone", sec.ok)
			elseif sight.farMax >= LogicLint.FAR_LONG then
				add(ctx, "hidden", "error", model, sec.at, msg .. "): a sightline across the zone", sec.ok)
			end
		end
		-- a walk-in hideout itself is not a box on show: samples on its four sides, 0.3 out
		local eyes: { Vector3 } = if sec.walkIn then eyesNear(s, sec.at) else {}
		if #eyes > 0 then
			local pivot = model:GetPivot()
			local look = unitOr(flat(pivot.LookVector), Vector3.new(0, 0, -1))
			local right = Vector3.new(-look.Z, 0, look.X)
			local mine = partsOf(s, model)
			local loU, hiU, loV, hiV = math.huge, -math.huge, math.huge, -math.huge
			local loY, hiY = math.huge, -math.huge
			for _, r in mine do
				if r.visible then
					local c = r.cf.Position - pivot.Position
					local R, U, L = r.cf.RightVector, r.cf.UpVector, r.cf.LookVector
					local h = r.half
					local eu = math.abs(R:Dot(right)) * h.X
						+ math.abs(U:Dot(right)) * h.Y
						+ math.abs(L:Dot(right)) * h.Z
					local ev = math.abs(R:Dot(look)) * h.X + math.abs(U:Dot(look)) * h.Y + math.abs(L:Dot(look)) * h.Z
					loU, hiU = math.min(loU, c:Dot(right) - eu), math.max(hiU, c:Dot(right) + eu)
					loV, hiV = math.min(loV, c:Dot(look) - ev), math.max(hiV, c:Dot(look) + ev)
					loY, hiY = math.min(loY, r.lo.Y), math.max(hiY, r.hi.Y)
				end
			end
			local cU, cV = (loU + hiU) / 2, (loV + hiV) / 2
			local hU, hV = (hiU - loU) / 2, (hiV - loV) / 2
			local origin = Vector3.new(pivot.Position.X, 0, pivot.Position.Z) + right * cU + look * cV
			local faces = {
				{ n = right, t = look, h = hU, w = hV },
				{ n = -right, t = look, h = hU, w = hV },
				{ n = look, t = right, h = hV, w = hU },
				{ n = -look, t = right, h = hV, w = hU },
			}
			local total, shown = 0, 0
			for _, f in faces do
				for _, fu in { -0.6, 0, 0.6 } do
					for _, fy in { 0.35, 0.75 } do
						local p = origin + f.n * (f.h + 0.3) + f.t * (fu * f.w)
						p = Vector3.new(p.X, loY + (hiY - loY) * fy, p.Z)
						total += 1
						-- a side set into a mass (a crag, a wall) is not on show
						local embedded = false
						for _, q in query(s, p - Vector3.one * 0.05, p + Vector3.one * 0.05) do
							if q.opaque and not isUnder(q, model) and inside(q, p, 0) then
								embedded = true
								break
							end
						end
						if embedded then
							continue
						end
						for _, e in eyes do
							if clearView(s, p, e) then
								shown += 1
								break
							end
						end
					end
				end
			end
			local share = shown / math.max(total, 1)
			if share >= LogicLint.EXPOSED_WARN then
				add(
					ctx,
					"hidden",
					"warn",
					model,
					sec.at,
					string.format(
						"%s: %.0f%% of its sides on show from the walks (a box in the open)",
						label,
						share * 100
					),
					sec.ok
				)
			end
		end
	end
end

-- Rule 2: niches and mouths are set into a mass --------------------------------------------------------------

type Niche = {
	model: Model,
	back: Rec,
	n: Vector3, -- the back face's outward normal (away from the cavity)
	u: Vector3, -- across the back face (flat)
	width: number,
	height: number,
	depth: number, -- cavity depth (back face to the sides' front ends)
	cavity: Vector3, -- centre of the cavity on its floor
}

local FURNITURE_KINDS = {
	Bookshelf = true,
	Chair = true,
	Armchair = true,
	Bench = true,
	Desk = true,
	MapCabinet = true,
	Stove = true,
	Clock = true,
} :: { [string]: boolean }

local function nichesOf(s: Scene, objects: { Model }): { Niche }
	local out: { Niche } = {}
	for _, m in objects do
		if m:GetAttribute("Indoor") ~= nil or FURNITURE_KINDS[kindOf(m)] then
			continue
		end
		local back: Rec? = nil
		local sides: { Rec } = {}
		for _, c in m:GetChildren() do
			if c:IsA("BasePart") then
				local r = s.byPart[c]
				if r then
					if string.match(c.Name, "^Back") and not back then
						back = r
					elseif string.match(c.Name, "^Side") or string.match(c.Name, "^Wall[LR]") then
						table.insert(sides, r)
					end
				end
			end
		end
		if not back or #sides < 2 then
			continue
		end
		local b = back :: Rec
		if not LogicLint.ROCKY[b.part.Material] then
			continue
		end
		-- the cavity: between the sides; the back's thin horizontal axis points away from it
		local mid = Vector3.zero
		for _, r in sides do
			mid += r.cf.Position
		end
		mid /= #sides
		local toBack = flat(b.cf.Position - mid)
		local R, L = flat(b.cf.RightVector), flat(b.cf.LookVector)
		local thinAxis, thin, wide
		if b.half.X <= b.half.Z then
			thinAxis, thin, wide = R, b.half.X, b.half.Z
		else
			thinAxis, thin, wide = L, b.half.Z, b.half.X
		end
		thinAxis = unitOr(thinAxis, Vector3.new(0, 0, 1))
		local n = if toBack:Dot(thinAxis) >= 0 then thinAxis else -thinAxis
		local u = Vector3.new(-n.Z, 0, n.X)
		local height = b.hi.Y - b.lo.Y
		if
			2 * thin > LogicLint.NICHE_MAX_BACK -- a rock mass, not a niche's back wall
			or 2 * wide < LogicLint.AVATAR_WIDTH
			or 2 * wide > LogicLint.NICHE_MAX_WIDTH
			or height < LogicLint.AVATAR * 0.75
		then
			continue
		end
		-- the sides must sit on both sides of the cavity
		local left, right = false, false
		for _, r in sides do
			local d = flat(r.cf.Position - b.cf.Position):Dot(u)
			if d < -wide * 0.4 then
				left = true
			elseif d > wide * 0.4 then
				right = true
			end
		end
		if not (left and right) then
			continue
		end
		local depth = 0
		for _, r in sides do
			local ext = math.abs(flat(r.cf.Position - b.cf.Position):Dot(n))
				+ (math.abs(r.cf.RightVector:Dot(n)) * r.half.X + math.abs(r.cf.LookVector:Dot(n)) * r.half.Z)
			depth = math.max(depth, ext - thin)
		end
		local cavity = flat(b.cf.Position) - n * (thin + depth / 2) + Vector3.new(0, b.lo.Y, 0)
		table.insert(out, {
			model = m,
			back = b,
			n = n,
			u = u,
			width = 2 * wide,
			height = height,
			depth = depth,
			cavity = cavity,
		})
	end
	return out
end

-- A walk-in mouth: a dark, thin, upright, avatar-sized panel (the black of an adit or a mine).
type Mouth = { model: Instance, panel: Rec, n: Vector3, u: Vector3, width: number, height: number, front: number }

local function mouthsOf(s: Scene): { Mouth }
	local out: { Mouth } = {}
	for _, r in s.recs do
		if not r.opaque or r.walk then
			continue
		end
		local c = r.part.Color
		if luminance(c) > 0.12 or r.part.Material == Enum.Material.Neon then
			continue
		end
		local h = r.half
		local R, L = r.cf.RightVector, r.cf.LookVector
		-- thin along a horizontal axis, upright
		local thinAxis, thin, wide
		if h.X <= h.Z and h.X <= h.Y and math.abs(R.Y) < 0.2 then
			thinAxis, thin, wide = R, h.X, h.Z
		elseif h.Z <= h.X and h.Z <= h.Y and math.abs(L.Y) < 0.2 then
			thinAxis, thin, wide = L, h.Z, h.X
		else
			continue
		end
		local height = r.hi.Y - r.lo.Y
		-- an opening an avatar walks into (a furnace door or a cart's mouth is smaller)
		if thin > 0.4 or 2 * wide < LogicLint.DOOR_WIDTH or height < LogicLint.AVATAR * LogicLint.MOUTH_MIN then
			continue
		end
		local n0 = unitOr(flat(thinAxis), Vector3.new(0, 0, 1))
		-- the open side is the one with more free room in front (rays at mid height)
		local mid = r.cf.Position
		local function room(dir: Vector3): number
			local a = mid + dir * (thin + 0.05)
			-- a mass flush against the panel: the probe starts in it (a ray would not see it)
			for _, q in query(s, a - Vector3.one * 0.05, a + Vector3.one * 0.05) do
				if q ~= r and q.solid and q.opaque and inside(q, a, 0.01) then
					return 0
				end
			end
			local hit, t = firstHit(s, a, a + dir * 12, function(q: Rec): boolean
				return q ~= r and q.solid and q.opaque
			end)
			return if hit then t * 12 else 12
		end
		-- a tunnel's lining: another dark upright panel parallel to it across the tunnel, overlapping it
		local u0 = Vector3.new(-n0.Z, 0, n0.X)
		local lining = false
		for _, q in query(s, r.lo - Vector3.one * 25, r.hi + Vector3.one * 25) do
			if q ~= r and q.opaque and luminance(q.part.Color) <= 0.15 then
				local qa = if q.half.X <= q.half.Z then q.cf.RightVector else q.cf.LookVector
				local qthin = math.min(q.half.X, q.half.Z)
				local off = flat(q.cf.Position - mid)
				local across = math.abs(off:Dot(n0))
				if
					qthin <= 0.4
					and math.abs(flat(qa):Dot(n0)) > 0.95
					and across >= 2
					and across <= 25
					and math.abs(off:Dot(u0)) < wide
					and math.abs(q.cf.Position.Y - mid.Y) < height / 2
				then
					lining = true
					break
				end
			end
		end
		if lining then
			continue
		end
		local fwd, bwd = room(n0), room(-n0)
		local front = if fwd >= bwd then n0 else -n0
		table.insert(out, {
			model = r.top,
			panel = r,
			n = -front, -- outward normal of the back: into the mass
			u = Vector3.new(-front.Z, 0, front.X),
			width = 2 * wide,
			height = height,
			front = math.max(fwd, bwd),
		})
	end
	return out
end

-- Share of points behind a face (centre `c`, across `u` half `hw`, height lo..hi, outward `n`) that lie
-- in a massive part not accepted by `skip`.
local function backing(
	s: Scene,
	c: Vector3,
	u: Vector3,
	hw: number,
	lo: number,
	hi: number,
	n: Vector3,
	minSize: number,
	skip: (Rec) -> boolean
): number
	local total, covered = 0, 0
	for _, fu in { -0.6, 0, 0.6 } do
		for _, fy in { 0.2, 0.5, 0.8 } do
			for _, d in { 0.8, 2.5 } do
				local p = Vector3.new(c.X, lo + (hi - lo) * fy, c.Z) + u * (fu * hw) + n * d
				total += 1
				for _, r in query(s, p - Vector3.one * 0.05, p + Vector3.one * 0.05) do
					if r.solid and r.visible and not skip(r) then
						local sz = r.half * 2
						local mx = math.max(sz.X, sz.Y, sz.Z)
						local mn = math.min(sz.X, sz.Y, sz.Z)
						if mx >= minSize and mn >= 1.2 and inside(r, p, 0) then
							covered += 1
							break
						end
					end
				end
			end
		end
	end
	return covered / total
end

local function ruleOrphan(ctx: Ctx, niches: { Niche }, mouths: { Mouth })
	local s = ctx.s
	for _, ni in niches do
		local b = ni.back
		local thin = if b.half.X <= b.half.Z then b.half.X else b.half.Z
		local faceC = flat(b.cf.Position) + ni.n * thin
		local share = backing(
			s,
			faceC,
			ni.u,
			ni.width / 2,
			b.lo.Y,
			b.hi.Y,
			ni.n,
			ni.height * 0.6,
			function(r: Rec): boolean
				return isUnder(r, ni.model)
			end
		)
		if share < LogicLint.BACKED_MIN then
			add(
				ctx,
				"orphan",
				"error",
				ni.model,
				b.cf.Position,
				string.format(
					"%s: a niche (back %.0fx%.0f) standing free: %.0f%% of its back is set into rock, a wall or a building (min %.0f%%)",
					kindOf(ni.model),
					ni.width,
					ni.height,
					share * 100,
					LogicLint.BACKED_MIN * 100
				)
			)
		end
	end
	for _, mo in mouths do
		local p = mo.panel
		local thin = math.min(p.half.X, p.half.Z)
		local faceC = flat(p.cf.Position) + mo.n * thin
		local share = backing(
			s,
			faceC,
			mo.u,
			mo.width / 2,
			p.lo.Y,
			p.hi.Y,
			mo.n,
			mo.height * 0.6,
			function(r: Rec): boolean
				return r == p
			end
		)
		if share < LogicLint.BACKED_MIN then
			add(
				ctx,
				"orphan",
				"error",
				mo.model,
				p.cf.Position,
				string.format(
					"%s: a dark mouth (%.0fx%.0f, %s) with nothing behind it: %.0f%% set into a mass",
					mo.model.Name,
					mo.width,
					mo.height,
					p.part.Name,
					share * 100
				)
			)
		end
	end
end

-- Rule 3 helpers: stairs and ladders -------------------------------------------------------------------------

type Tread = { r: Rec, c: Vector3, top: number, ax: Vector3, az: Vector3, hx: number, hz: number }
type Flight = {
	model: Instance,
	treads: { Tread },
	dir: Vector3, -- flat, up the flight
	rise: number,
	run: number,
	width: number,
}

local function treadOf(r: Rec): Tread?
	if not r.solid or not r.visible or not r.part:IsA("Part") then
		return nil
	end
	if (r.part :: Part).Shape ~= Enum.PartType.Block then
		return nil
	end
	local up, hu, a1, h1, a2, h2 = upAxis(r.cf, r.half)
	if up.Y < 0.97 then
		return nil
	end
	if math.min(h1, h2) * 2 < 0.8 or math.max(h1, h2) * 2 < 1.8 then
		return nil
	end
	return {
		r = r,
		c = flat(r.cf.Position),
		top = r.cf.Position.Y + up.Y * hu,
		ax = unitOr(flat(a1), Vector3.xAxis),
		az = unitOr(flat(a2), Vector3.zAxis),
		hx = h1,
		hz = h2,
	}
end

-- half extent of a tread along a flat direction
local function extentAlong(t: Tread, d: Vector3): number
	return math.abs(t.ax:Dot(d)) * t.hx + math.abs(t.az:Dot(d)) * t.hz
end

local STAIR_WORDS = { "stair", "step", "flight", "tread" }

local function flightsOf(s: Scene, objects: { Model }): { Flight }
	local out: { Flight } = {}
	local done: { [Instance]: boolean } = {}
	local function scan(m: Instance, hinted: boolean)
		-- groups of parts by name stem (trailing digits stripped), direct children of `m` and its
		-- sub-models that are not objects themselves
		local groups: { [string]: { Tread } } = {}
		local function collect(node: Instance)
			for _, c in node:GetChildren() do
				if c:IsA("BasePart") then
					local stem = string.gsub(c.Name, "%-?%d+$", "")
					local named = string.find(stem, "Tread") ~= nil
						or string.find(stem, "Step") ~= nil
						or string.find(stem, "Stair") ~= nil
					if hinted or named then
						local r = s.byPart[c]
						local t = if r then treadOf(r) else nil
						if t then
							groups[stem] = groups[stem] or {}
							table.insert(groups[stem], t)
						end
					end
				elseif (c:IsA("Model") or c:IsA("Folder")) and not identityOf(c, m) then
					collect(c)
				end
			end
		end
		collect(m)
		for _, list in groups do
			if #list < 3 then
				continue
			end
			-- next step of each tread: higher by a rise, ahead by a run, about as wide
			local nextOf: { [Tread]: Tread } = {}
			local hasPrev: { [Tread]: boolean } = {}
			for _, a in list do
				local best: Tread? = nil
				local bestRun = math.huge
				for _, b in list do
					if b ~= a then
						local rise = b.top - a.top
						local v = b.c - a.c
						local run = v.Magnitude
						if rise >= 0.15 and rise <= LogicLint.STAIR_RISE_MAX and run >= 0.5 and run <= 4 then
							local d = v / run
							local aligned = math.max(math.abs(d:Dot(a.ax)), math.abs(d:Dot(a.az)))
							local perp = Vector3.new(-d.Z, 0, d.X)
							local wa, wb = extentAlong(a, perp) * 2, extentAlong(b, perp) * 2
							local ratio = wb / math.max(wa, 1e-3)
							if
								aligned >= 0.85
								and ratio >= 0.7
								and ratio <= 1.45
								and math.abs(v:Dot(perp)) <= 0.35 * wa
							then
								if run < bestRun then
									best, bestRun = b, run
								end
							end
						end
					end
				end
				if best then
					nextOf[a] = best
					hasPrev[best] = true
				end
			end
			local used: { [Tread]: boolean } = {}
			-- longest chains first: start from treads nobody steps up to
			local starts: { Tread } = {}
			for _, a in list do
				if not hasPrev[a] and nextOf[a] then
					table.insert(starts, a)
				end
			end
			table.sort(starts, function(x, y)
				return x.top < y.top
			end)
			for _, a in starts do
				if used[a] then
					continue
				end
				local chain = { a }
				local first = nextOf[a] :: Tread
				local rise0 = first.top - a.top
				local run0 = (first.c - a.c).Magnitude
				local dir0 = (first.c - a.c) / run0
				local cur = a
				while nextOf[cur] and not used[nextOf[cur]] and #chain < 200 do
					local b = nextOf[cur]
					local rise = b.top - cur.top
					local v = b.c - cur.c
					local run = v.Magnitude
					if
						math.abs(rise - rise0) > 0.35 * rise0
						or math.abs(run - run0) > 0.4 * run0
						or (v / run):Dot(dir0) < 0.85
					then
						break
					end
					table.insert(chain, b)
					cur = b
				end
				if #chain >= 3 then
					for _, t in chain do
						used[t] = true
					end
					local bottom, topT = chain[1], chain[#chain]
					local dir = unitOr(topT.c - bottom.c, dir0)
					local perp = Vector3.new(-dir.Z, 0, dir.X)
					local width = math.huge
					for _, t in chain do
						width = math.min(width, extentAlong(t, perp) * 2)
					end
					table.insert(out, {
						model = m,
						treads = chain,
						dir = dir,
						rise = (topT.top - bottom.top) / (#chain - 1),
						run = (topT.c - bottom.c).Magnitude / (#chain - 1),
						width = width,
					})
				end
			end
		end
	end
	for _, m in objects do
		if not done[m] then
			done[m] = true
			scan(m, anyMatch(labelOf(m), STAIR_WORDS))
		end
	end
	return out
end

type Ladder = { model: Instance, rungs: { Rec }, bottom: Rec, topR: Rec, toward: Vector3, u: Vector3, width: number }

local function laddersOf(s: Scene, objects: { Model }): { Ladder }
	local out: { Ladder } = {}
	for _, m in objects do
		local groups: { [string]: { Rec } } = {}
		for _, c in m:GetChildren() do
			if c:IsA("BasePart") and string.find(c.Name, "Rung") then
				local stem = string.gsub(c.Name, "%-?%d+$", "")
				local r = s.byPart[c]
				if r then
					groups[stem] = groups[stem] or {}
					table.insert(groups[stem], r)
				end
			end
		end
		for _, list in groups do
			if #list < 3 then
				continue
			end
			table.sort(list, function(a, b)
				return a.cf.Position.Y < b.cf.Position.Y
			end)
			local bottom, topR = list[1], list[#list]
			-- across the ladder: each rung's long horizontal axis
			local h = bottom.half
			local axis = if h.X >= h.Y and h.X >= h.Z
				then bottom.cf.RightVector
				elseif h.Z >= h.Y then bottom.cf.LookVector
				else bottom.cf.UpVector
			local u = unitOr(flat(axis), Vector3.xAxis)
			local lean = flat(topR.cf.Position - bottom.cf.Position)
			local n = Vector3.new(-u.Z, 0, u.X)
			local toward = n
			if lean.Magnitude > 0.3 then
				toward = if lean:Dot(n) >= 0 then n else -n
			else
				-- an upright ladder: it stands against the side with something solid close behind it
				local mid = (bottom.cf.Position + topR.cf.Position) / 2
				local function near(dir: Vector3): number
					local _, t = firstHit(s, mid, mid + dir * 3, function(q: Rec): boolean
						return q.solid
							and q.visible
							and string.find(q.part.Name, "Rung") == nil
							and string.find(q.part.Name, "Rail") == nil
					end)
					return t
				end
				toward = if near(n) <= near(-n) then n else -n
			end
			table.insert(out, {
				model = m :: Instance,
				rungs = list,
				bottom = bottom,
				topR = topR,
				toward = toward,
				u = u,
				width = 2 * math.max(h.X, h.Y, h.Z),
			})
		end
	end
	return out
end

-- Blocking solids in a clear box in front of / beyond a point: centre `c` on the floor `floorY`, `d` the
-- direction the box extends (flat), width across, depth along d; vertical band floor + lift .. + AVATAR.
local function clearBox(
	s: Scene,
	c: Vector3,
	floorY: number,
	d: Vector3,
	width: number,
	depth: number,
	lift: number,
	skip: (Rec) -> boolean
): { Rec }
	local h = LogicLint.AVATAR - lift
	local centre = Vector3.new(c.X, floorY + lift + h / 2, c.Z) + d * (depth / 2)
	local cf = CFrame.lookAt(centre, centre + d)
	return solidsIn(s, cf, Vector3.new(width, h, depth), skip)
end

-- Severity of a blocked clear box: small loose things (a stool, a bucket: every blocking part under
-- SMALL_BLOCKER studs across) only narrow the way (warn); anything larger blocks it (`base`).
local function blockSeverity(hits: { Rec }, base: string): string
	for _, r in hits do
		local _, _, _, h1, _, h2 = upAxis(r.cf, r.half)
		if math.max(h1, h2) * 2 > LogicLint.SMALL_BLOCKER then
			return base
		end
	end
	return "warn"
end

local function names(list: { Rec }, limit: number): string
	local seen: { [string]: boolean } = {}
	local out: { string } = {}
	for _, r in list do
		local n = r.top.Name .. (if r.top ~= r.part then "." .. r.part.Name else "")
		if not seen[n] then
			seen[n] = true
			table.insert(out, n)
			if #out >= limit then
				break
			end
		end
	end
	return table.concat(out, ", ")
end

-- Rule 3: endpoints ---------------------------------------------------------------------------------------------

-- `half`: half the width across the rails at the end (rail edges included), `bottom`: the rails' foot
type TrackEnd = { model: Model, at: Vector3, dir: Vector3, top: number, bottom: number, half: number }

local function trackEndsOf(s: Scene, objects: { Model }): { TrackEnd }
	local out: { TrackEnd } = {}
	for _, m in objects do
		local rails: { Rec } = {}
		local sleepers = 0
		for _, c in m:GetChildren() do
			if c:IsA("BasePart") then
				if string.match(c.Name, "^Sleeper") then
					sleepers += 1
				elseif string.match(c.Name, "^Rail") then
					local r = s.byPart[c]
					if r then
						local h = r.half
						if
							math.max(h.X, h.Y, h.Z)
							>= 2 * math.max(math.min(h.X, h.Y), math.min(h.Y, h.Z), math.min(h.X, h.Z))
						then
							table.insert(rails, r)
						end
					end
				end
			end
		end
		if #rails < 4 or sleepers < 4 then
			continue
		end
		type E = { p: Vector3, d: Vector3, r: Rec }
		local ends: { E } = {}
		for _, r in rails do
			local h = r.half
			local axis, len
			if h.X >= h.Y and h.X >= h.Z then
				axis, len = r.cf.RightVector, h.X
			elseif h.Z >= h.Y then
				axis, len = r.cf.LookVector, h.Z
			else
				axis, len = r.cf.UpVector, h.Y
			end
			table.insert(ends, { p = r.cf.Position + axis * len, d = axis, r = r })
			table.insert(ends, { p = r.cf.Position - axis * len, d = -axis, r = r })
		end
		local loose: { E } = {}
		for _, e in ends do
			local joined = false
			for _, q in rails do
				if q ~= e.r and inside(q, e.p, 0.6) then
					joined = true
					break
				end
			end
			if not joined then
				table.insert(loose, e)
			end
		end
		-- cluster loose ends (both rails of one end) within 6 studs
		local taken: { [E]: boolean } = {}
		for _, e in loose do
			if taken[e] then
				continue
			end
			local sum, dsum, n, topY, bottomY = e.p, e.d, 1, e.r.hi.Y, e.r.lo.Y
			local members = { e }
			taken[e] = true
			for _, q in loose do
				if not taken[q] and (q.p - e.p).Magnitude <= 6 then
					taken[q] = true
					sum += q.p
					dsum += q.d
					n += 1
					topY = math.max(topY, q.r.hi.Y)
					bottomY = math.min(bottomY, q.r.lo.Y)
					table.insert(members, q)
				end
			end
			local at = sum / n
			local dir = unitOr(flat(dsum), flat(e.d))
			local across = Vector3.new(-dir.Z, 0, dir.X)
			local half = 0
			for _, q in members do
				local _, _, _, h1, _, h2 = upAxis(q.r.cf, q.r.half)
				half = math.max(half, math.abs(flat(q.p - at):Dot(across)) + math.min(h1, h2))
			end
			table.insert(out, { model = m, at = at, dir = dir, top = topY, bottom = bottomY, half = half })
		end
	end
	return out
end

local LAMP_ATTACH = { "Chain", "Hook", "Bracket", "Arm", "Rope", "Hanger" }
local DESTINATION_WORDS =
	{ "mine", "adit", "station", "depot", "shed", "smelter", "smithy", "tunnel", "platform", "yard" }
local STOP_WORDS = { "buffer", "stop", "bumper", "chock" }

local function ruleEndpoint(ctx: Ctx, objects: { Model }, flights: { Flight }, ladders: { Ladder }, mouths: { Mouth })
	local s = ctx.s
	-- rail tracks
	for _, e in trackEndsOf(s, objects) do
		local ok = false
		for _, r in query(s, e.at - Vector3.one * 5, e.at + Vector3.one * 5) do
			if anyMatch(string.lower(r.part.Name), STOP_WORDS) then
				ok = true
				break
			end
		end
		if not ok then
			for _, r in query(s, e.at - Vector3.one * 10, e.at + Vector3.one * 10) do
				if r.top ~= e.model and anyMatch(labelOf(r.top), DESTINATION_WORDS) then
					ok = true
					break
				end
			end
		end
		if not ok then
			add(
				ctx,
				"endpoint",
				"error",
				e.model,
				e.at,
				`rails end in the open at {fmt(e.at)}: no buffer stop or destination`
			)
		end
		-- not into a solid, not under rubble: a rail end reads as an end with a stud of clear ground round
		-- it (owner rev 140: "the rails end under the rubble"; the fix kept the lumps 1+ stud off)
		local back, ahead = LogicLint.RAIL_END_BACK, 0.6
		local m = LogicLint.RAIL_END_MARGIN
		local h = e.top + 1.5 - e.bottom
		local centre = Vector3.new(e.at.X, e.bottom + h / 2, e.at.Z) + e.dir * ((ahead - back) / 2)
		local into = solidsIn(
			s,
			CFrame.lookAt(centre, centre + e.dir),
			Vector3.new(2 * (e.half + m), h, back + ahead),
			function(r: Rec): boolean
				return not r.visible or r.walk or isUnder(r, e.model) or anyMatch(string.lower(r.part.Name), STOP_WORDS)
			end
		)
		if #into > 0 then
			add(ctx, "endpoint", "error", e.model, e.at, `rails run into or end under {names(into, 3)}`)
		end
	end
	-- stairs arrive on a landing
	for _, f in flights do
		local topT = f.treads[#f.treads]
		local ahead = extentAlong(topT, f.dir)
		local landed = false
		for _, k in { 0.6, 1.4, 2.2 } do
			local p = topT.c + f.dir * (ahead + k)
			local y = floorAt(s, p.X, p.Z, topT.top + math.max(f.rise, LogicLint.STEP) + 0.1, topT.top - 1.2)
			if y then
				landed = true
				break
			end
		end
		if not landed then
			add(
				ctx,
				"endpoint",
				"error",
				f.model,
				topT.r.cf.Position,
				`stair ({#f.treads} steps from {topT.r.part.Name}) leads nowhere: no walkable landing at its top`
			)
		end
	end
	-- ladders reach a surface and stand on one
	for _, l in ladders do
		local own = function(r: Rec): boolean
			return isUnder(r, l.model)
				and (string.find(r.part.Name, "Rung") ~= nil or string.find(r.part.Name, "Rail") ~= nil)
		end
		local topP = l.topR.cf.Position
		local reached = false
		for _, rad in { 0.6, 1.4, 2.2 } do
			for k = 0, 7 do
				local a = k / 8 * math.pi * 2
				local p = topP + Vector3.new(math.cos(a), 0, math.sin(a)) * rad
				if floorAt(s, p.X, p.Z, topP.Y + 2.5, topP.Y - 1.5, own) then
					reached = true
					break
				end
			end
			if reached then
				break
			end
		end
		if not reached then
			add(
				ctx,
				"endpoint",
				"error",
				l.model,
				topP,
				`ladder ({#l.rungs} rungs) leads nowhere: no surface at its top`
			)
		end
		local bp = l.bottom.cf.Position
		local footY = floorAt(s, bp.X, bp.Z, bp.Y + 0.2, bp.Y - 3, own)
		if not footY and bp.Y - 3 > s.groundY then
			add(
				ctx,
				"endpoint",
				"error",
				l.model,
				bp,
				`ladder ({#l.rungs} rungs) hangs in the air: nothing under its foot`
			)
		end
	end
	-- mouths have depth: the dark panel sits at the back of a recess with cheeks
	for _, mo in mouths do
		local p = mo.panel
		local thin = math.min(p.half.X, p.half.Z)
		local front = -mo.n
		local recessed = true
		for _, dd in { 1.5, 3.0 } do
			local c = p.cf.Position + front * (thin + dd)
			local both = 0
			for _, side in { mo.u, -mo.u } do
				local a = c
				local hit = firstHit(s, a, a + side * (mo.width / 2 + 1.5), function(q: Rec): boolean
					return q ~= p and q.opaque
				end, true)
				if hit then
					both += 1
				end
			end
			if both < 2 then
				recessed = false
			end
		end
		if not recessed then
			add(
				ctx,
				"endpoint",
				"error",
				mo.model,
				p.cf.Position,
				string.format(
					"%s: a flat dark panel (%.0fx%.0f, %s) as an opening, no recess or cheeks (reads as a painted hole)",
					mo.model.Name,
					mo.width,
					mo.height,
					p.part.Name
				)
			)
		end
	end
	-- lamps: on a surface or hanging from something, not sunk into rock or walls
	for _, m in objects do
		local label = labelOf(m)
		if not (string.find(label, "lamp") or string.find(label, "lantern")) then
			continue
		end
		-- the innermost lamp only (a gate with lamp models is checked through them)
		local nested = false
		for _, d in m:GetDescendants() do
			if d:IsA("Model") and (string.find(labelOf(d), "lamp") or string.find(labelOf(d), "lantern")) then
				nested = true
				break
			end
		end
		if nested then
			continue
		end
		local mine = partsOf(s, m)
		if #mine == 0 then
			continue
		end
		local lo, hi = boundsOf(mine)
		local attach: { Rec } = {}
		for _, r in mine do
			if anyMatch(r.part.Name, LAMP_ATTACH) then
				table.insert(attach, r)
			end
		end
		local function foreign(r: Rec): boolean
			return not isUnder(r, m)
		end
		-- sunk: any part above the base meets another visible part
		local sunk: { Rec } = {}
		for _, r in mine do
			local isBase = r.lo.Y <= lo.Y + 0.35
				or string.find(r.part.Name, "Plinth") ~= nil
				or string.find(r.part.Name, "Base") ~= nil
				or string.find(r.part.Name, "Foot") ~= nil
			if isBase or anyMatch(r.part.Name, LAMP_ATTACH) or not r.visible then
				continue
			end
			for _, q in query(s, r.lo, r.hi) do
				if q.visible and foreign(q) and boxesOverlap(r.cf, r.half, q.cf, q.half, 0.02) then
					table.insert(sunk, q)
					break
				end
			end
		end
		if #sunk > 0 then
			add(ctx, "endpoint", "error", m, (lo + hi) / 2, `lamp sunk into {names(sunk, 3)}`)
		end
		-- supported
		if #attach > 0 then
			local held = false
			for _, r in attach do
				for _, q in query(s, r.lo - Vector3.one * 0.15, r.hi + Vector3.one * 0.15) do
					if q.visible and foreign(q) and q.hi.Y >= r.hi.Y - 0.3 then
						held = true
						break
					end
				end
				if held then
					break
				end
			end
			if not held then
				add(ctx, "endpoint", "error", m, (lo + hi) / 2, "hanging lamp hangs from nothing")
			end
		else
			local c = (lo + hi) / 2
			local y = floorAt(s, c.X, c.Z, lo.Y + 0.5, lo.Y - 0.6, function(r: Rec): boolean
				return isUnder(r, m)
			end)
			if not y and lo.Y - s.groundY > 0.4 then
				add(
					ctx,
					"endpoint",
					"error",
					m,
					c,
					string.format("lamp stands on nothing (%.1f studs over the ground)", lo.Y - s.groundY)
				)
			end
		end
	end
end

-- Doors of dwellings ------------------------------------------------------------------------------------------------

type Door = {
	model: Instance, -- the dwelling
	part: Rec?, -- a door panel (nil: an opening between jambs)
	c: Vector3, -- bottom centre of the opening
	out: Vector3, -- flat, away from the dwelling
	u: Vector3,
	width: number,
	height: number,
	arch: boolean,
}

local function dwellingsOf(objects: { Model }): { Model }
	local out: { Model } = {}
	for _, m in objects do
		local label = labelOf(m)
		if anyMatch(label, LogicLint.DWELLINGS) and not string.find(label, "lamp") then
			table.insert(out, m)
		end
	end
	return out
end

local function doorsOf(s: Scene, dwellings: { Model }): { Door }
	local out: { Door } = {}
	for _, m in dwellings do
		local mine = partsOf(s, m)
		local lo, hi = boundsOf(mine)
		local centre = flat((lo + hi) / 2)
		local arch = m:GetAttribute("Architectural") ~= nil
		local jl, jr, head = nil, nil, nil
		for _, r in mine do
			local n = r.part.Name
			if n == "DoorJambL" then
				jl = r
			elseif n == "DoorJambR" then
				jr = r
			elseif n == "DoorHead" then
				head = r
			elseif (string.match(n, "^Door%d*$") or string.match(n, "Door$")) and r.visible and r.part.Parent == m then
				local h = r.half
				local thinAxis, wide
				if h.X <= h.Z then
					thinAxis, wide = r.cf.RightVector, h.Z
				else
					thinAxis, wide = r.cf.LookVector, h.X
				end
				local t = unitOr(flat(thinAxis), Vector3.zAxis)
				local outDir = if flat(r.cf.Position - centre):Dot(t) >= 0 then t else -t
				table.insert(out, {
					model = m :: Instance,
					part = r :: Rec?,
					c = Vector3.new(r.cf.Position.X, r.lo.Y, r.cf.Position.Z),
					out = outDir,
					u = Vector3.new(-outDir.Z, 0, outDir.X),
					width = 2 * wide,
					height = r.hi.Y - r.lo.Y,
					arch = arch,
				})
			end
		end
		if jl and jr and head then
			local a, b = (jl :: Rec).cf.Position, (jr :: Rec).cf.Position
			local mid = flat((a + b) / 2)
			local u = unitOr(flat(b - a), Vector3.xAxis)
			local t = Vector3.new(-u.Z, 0, u.X)
			local outDir = if (mid - centre):Dot(t) >= 0 then t else -t
			local floorY = floorAt(s, mid.X, mid.Z, (head :: Rec).lo.Y - 0.1, (jl :: Rec).lo.Y - 1) or (jl :: Rec).lo.Y
			local inner = flat(b - a).Magnitude - ((jl :: Rec).half.X + (jr :: Rec).half.X)
			table.insert(out, {
				model = m :: Instance,
				part = nil :: Rec?,
				c = Vector3.new(mid.X, floorY, mid.Z),
				out = outDir,
				u = u,
				width = math.max(inner, 0),
				height = (head :: Rec).lo.Y - floorY,
				arch = arch,
			})
		end
	end
	return out
end

local function ruleDoors(ctx: Ctx, doors: { Door })
	local s = ctx.s
	for _, d in doors do
		local inst: Instance = if d.part then (d.part :: Rec).part else d.model
		local who = `{d.model.Name} door`
		-- a floor at the threshold, in front
		local p = d.c + d.out * 1.0
		local fy = floorAt(s, p.X, p.Z, d.c.Y + 1, d.c.Y - 1.5)
		if wants(ctx, "endpoint") and not fy and d.c.Y - s.groundY > 0.6 then
			add(ctx, "endpoint", "error", inst, d.c, `{who}: no floor in front of the threshold`)
		end
		if d.part and wants(ctx, "endpoint") then
			-- a door panel sits in a wall: something right behind it or at its sides
			local r = d.part :: Rec
			local thin = math.min(r.half.X, r.half.Z)
			local mounted = false
			for _, q in
				{
					r.cf.Position - d.out * (thin + 0.3) + Vector3.new(0, -d.height * 0.25, 0),
					r.cf.Position - d.out * (thin + 0.3) + Vector3.new(0, d.height * 0.25, 0),
					r.cf.Position + d.u * (d.width / 2 + 0.3),
					r.cf.Position - d.u * (d.width / 2 + 0.3),
				}
			do
				for _, o in query(s, q - Vector3.one * 0.05, q + Vector3.one * 0.05) do
					if o ~= r and o.visible and inside(o, q, 0.05) then
						mounted = true
						break
					end
				end
				if mounted then
					break
				end
			end
			if not mounted then
				add(ctx, "endpoint", "error", inst, d.c, `{who}: stands free, no wall around it`)
			end
		elseif wants(ctx, "endpoint") then
			-- an opening: free room behind it (an interior)
			local a = d.c + Vector3.new(0, 3, 0) - d.out * 0.5
			local hit = firstHit(s, a, a - d.out * 4, solidRec, true)
			if hit then
				add(
					ctx,
					"endpoint",
					"error",
					d.model,
					d.c,
					`{who}: the doorway is blocked behind by {names({ hit :: Rec }, 1)}`
				)
			end
		end
		-- scale against the avatar
		if wants(ctx, "scale") then
			local A = LogicLint.AVATAR
			local sev = if d.arch then "error" else "warn"
			if d.height < A then
				add(
					ctx,
					"scale",
					sev,
					inst,
					d.c,
					string.format(
						"%s: %.1f studs tall, shorter than the avatar (%.1f; doors %.1f+)",
						who,
						d.height,
						A,
						A * LogicLint.DOOR_MIN
					)
				)
			elseif d.height < A * LogicLint.DOOR_MIN then
				add(
					ctx,
					"scale",
					"warn",
					inst,
					d.c,
					string.format("%s: %.1f studs tall (doors %.1f+)", who, d.height, A * LogicLint.DOOR_MIN)
				)
			end
			if d.width < LogicLint.DOOR_WIDTH * 0.75 then
				add(
					ctx,
					"scale",
					sev,
					inst,
					d.c,
					string.format("%s: %.1f studs wide (doors %.1f+)", who, d.width, LogicLint.DOOR_WIDTH)
				)
			end
		end
		-- the front is clear
		if wants(ctx, "blocked") then
			local skip = function(r: Rec): boolean
				return isUnder(r, d.model) or r.walk or anyMatch(r.part.Name, LogicLint.DOOR_HARDWARE)
			end
			local hits = clearBox(
				s,
				d.c + d.out * 0.3,
				d.c.Y,
				d.out,
				math.max(d.width - 0.2, 1),
				LogicLint.CLEAR_DEPTH + 0.5,
				LogicLint.STEP,
				skip
			)
			if #hits > 0 then
				-- a decor prop's door (an igloo's) is not walked through: a warning
				local sev = blockSeverity(hits, if d.arch then "error" else "warn")
				add(ctx, "blocked", sev, inst, d.c, `{who}: blocked in front by {names(hits, 3)}`)
			end
		end
	end
end

-- Rule 4: scale ------------------------------------------------------------------------------------------------------

local function ruleScale(ctx: Ctx, objects: { Model }, dwellings: { Model }, flights: { Flight })
	local s = ctx.s
	for _, m in objects do
		local kind = m:GetAttribute("PropKind")
		if type(kind) ~= "string" then
			continue
		end
		for _, row in LogicLint.SCALE do
			if string.find(kind, row.match) then
				local mine = partsOf(s, m)
				local vis: { Rec } = {}
				local surface: Rec? = nil
				local surfaceArea = 0
				for _, r in mine do
					if r.visible and not anyMatch(r.part.Name, LogicLint.SCALE_SKIP) then
						table.insert(vis, r)
						local up, _, _, h1, _, h2 = upAxis(r.cf, r.half)
						if up.Y > 0.9 and 4 * h1 * h2 > surfaceArea then
							surface, surfaceArea = r, 4 * h1 * h2
						end
					end
				end
				if #vis > 0 then
					local lo, hi = boundsOf(vis)
					local h = hi.Y - lo.Y
					if row.surface and surface then
						-- a table or desk: the height of its top, not of what stands on it
						h = (surface :: Rec).hi.Y - lo.Y
					end
					local msg = string.format(
						"%s %.1f studs tall (plausible %.1f-%.1f next to a %.1f avatar)",
						row.what,
						h,
						row.lo,
						row.hi,
						LogicLint.AVATAR
					)
					if h < row.lo * 0.7 or h > row.hi * 1.4 then
						add(ctx, "scale", "error", m, (lo + hi) / 2, msg)
					elseif h < row.lo or h > row.hi then
						add(ctx, "scale", "warn", m, (lo + hi) / 2, msg)
					end
				end
				break
			end
		end
	end
	-- eaves over the head
	for _, m in dwellings do
		local mine = partsOf(s, m)
		local lo = boundsOf(mine)
		local floorTop = lo.Y
		for _, r in mine do
			if string.match(r.part.Name, "^Floor") then
				floorTop = math.max(floorTop, r.hi.Y)
			end
		end
		local eaves = math.huge
		for _, r in mine do
			if string.match(r.part.Name, "^Roof") and r.visible then
				eaves = math.min(eaves, r.lo.Y)
			end
		end
		if eaves < math.huge then
			local need = LogicLint.AVATAR + LogicLint.EAVES_OVER_HEAD
			if eaves - floorTop < need then
				add(
					ctx,
					"scale",
					if m:GetAttribute("Architectural") ~= nil then "error" else "warn",
					m,
					Vector3.new(lo.X, eaves, lo.Z),
					string.format(
						"%s: eaves %.1f studs over its floor (an avatar needs %.1f)",
						m.Name,
						eaves - floorTop,
						need
					)
				)
			end
		end
	end
	-- stairs a character walks up
	for _, f in flights do
		local at = f.treads[1].r.cf.Position
		if f.rise > LogicLint.STAIR_RISE_WALK then
			add(
				ctx,
				"scale",
				"warn",
				f.model,
				at,
				string.format("stair rise %.2f studs a step (walkable %.1f)", f.rise, LogicLint.STAIR_RISE_WALK)
			)
		end
		if f.run < LogicLint.STAIR_RUN_MIN then
			add(
				ctx,
				"scale",
				"warn",
				f.model,
				at,
				string.format("stair run %.2f studs a step (min %.1f)", f.run, LogicLint.STAIR_RUN_MIN)
			)
		end
		if f.width < LogicLint.AVATAR_WIDTH then
			add(
				ctx,
				"scale",
				"error",
				f.model,
				at,
				string.format("stair %.1f studs wide, narrower than an avatar (%.1f)", f.width, LogicLint.AVATAR_WIDTH)
			)
		end
	end
	-- a telescope's eyepiece at an observer's eye over the platform
	for _, m in objects do
		if m:GetAttribute("PropKind") ~= "Telescope" then
			continue
		end
		local eye: Rec? = nil
		for _, r in partsOf(s, m) do
			if string.find(r.part.Name, "Eyepiece") then
				eye = r
			end
		end
		if not eye then
			continue
		end
		local ep = (eye :: Rec).cf.Position
		local best = -math.huge
		for _, r in query(s, ep - Vector3.new(2.5, 20, 2.5), ep + Vector3.new(2.5, 0, 2.5)) do
			if r.solid and r.visible and not isUnder(r, m) and r.hi.Y <= ep.Y - 1 then
				local up, _, _, h1, _, h2 = upAxis(r.cf, r.half)
				-- a floor an observer stands on: level and at least 2 studs each way (not a post or a stool)
				if up.Y > 0.9 and math.min(h1, h2) * 2 >= 2 then
					best = math.max(best, r.hi.Y)
				end
			end
		end
		if best > -math.huge then
			local dy = ep.Y - best
			if dy < LogicLint.EYEPIECE.lo or dy > LogicLint.EYEPIECE.hi then
				add(
					ctx,
					"scale",
					"error",
					m,
					ep,
					string.format(
						"eyepiece %.1f studs over the highest floor within reach (an observer's eye %.1f-%.1f)",
						dy,
						LogicLint.EYEPIECE.lo,
						LogicLint.EYEPIECE.hi
					)
				)
			end
		end
	end
end

-- Rule 5: materials ----------------------------------------------------------------------------------------------------

local function ruleMaterial(ctx: Ctx)
	local s = ctx.s
	type Agg = {
		inst: Instance,
		label: string?,
		mat: string,
		bad: { string },
		worst: number,
		at: Vector3,
		neon: number,
		neonBig: number,
	}
	local per: { [any]: Agg } = {}
	local order: { any } = {}
	-- one finding per object; loose parts (walls' icicles) per parent and name stem
	local function agg(r: Rec): Agg
		local k: any = r.top
		local inst: Instance = r.top
		local label: string? = nil
		if r.top == r.part and r.part.Parent then
			inst = r.part.Parent :: Instance
			label = (string.gsub(r.part.Name, "[%d_%-]+$", ""))
			k = `{inst:GetFullName()}|{label}`
		end
		local a = per[k]
		if not a then
			a = {
				inst = inst,
				label = label,
				mat = r.part.Material.Name,
				bad = {},
				worst = 0,
				at = r.cf.Position,
				neon = 0,
				neonBig = 0,
			}
			per[k] = a
			table.insert(order, k)
		end
		return a
	end
	for _, r in s.recs do
		if not r.visible then
			continue
		end
		local p = r.part
		local face = largestFace(r.half * 2)
		local native = LogicLint.NATIVE[p.Material]
		if native and face >= 3 then
			local h, sat, v = p.Color:ToHSV()
			if not native(h, sat, v) then
				local a = agg(r)
				a.mat = p.Material.Name
				table.insert(a.bad, p.Name)
				if face > a.worst then
					a.worst, a.at = face, r.cf.Position
				end
			end
		end
		-- a part's own material waiver (on it or a model inside the object) keeps it out of the object's glow
		-- area (spec rev 153: the molten pool's melt is a waived glow inside the crater)
		if
			p.Material == Enum.Material.Neon
			and r.opaque
			and p.Transparency < 0.4
			and not r.structure
			and not (r.top ~= p and LogicLint.waiver(p, r.top, "material"))
		then
			local a = agg(r)
			a.neon += face
			a.neonBig = math.max(a.neonBig, face)
		end
		-- texture shading on a large part
		if face >= LogicLint.SHADE_FACE then
			local shading: string? = nil
			for _, c in p:GetChildren() do
				if c.ClassName == "Decal" or c.ClassName == "Texture" or c.ClassName == "SurfaceAppearance" then
					shading = c.ClassName
					break
				end
			end
			if shading then
				add(
					ctx,
					"material",
					"error",
					p,
					r.cf.Position,
					string.format(
						"%s on a large part (face %.0f studs^2): texture shading is for small decor only",
						shading,
						face
					)
				)
			elseif not LogicLint.VARIANTS[p.MaterialVariant] then
				add(
					ctx,
					"material",
					"warn",
					p,
					r.cf.Position,
					string.format(
						"MaterialVariant %s (not the palette's) on a large part (face %.0f studs^2): texture shading is for small decor only",
						p.MaterialVariant,
						face
					)
				)
			end
		end
	end
	for _, k in order do
		local a = per[k]
		local inst = a.inst
		local who = if a.label then `{a.label}*: ` else ""
		if #a.bad > 0 then
			local sev = if a.worst >= LogicLint.TEXTURE_FACE then "error" else "warn"
			add(
				ctx,
				"material",
				sev,
				inst,
				a.at,
				string.format(
					"%s%s on a colour its texture does not read on (%d part(s): %s; largest face %.0f studs^2)",
					who,
					a.mat,
					#a.bad,
					table.concat(a.bad, ", ", 1, math.min(#a.bad, 4)),
					a.worst
				)
			)
		end
		if a.neonBig > LogicLint.NEON_FACE or a.neon > LogicLint.NEON_TOTAL then
			add(
				ctx,
				"material",
				"warn",
				inst,
				a.at,
				string.format(
					"%sopaque Neon %.0f studs^2 (largest face %.0f): too large a glow area",
					who,
					a.neon,
					a.neonBig
				)
			)
		end
	end
end

-- Rule 6: style -------------------------------------------------------------------------------------------------------

local function ruleStyle(ctx: Ctx)
	local s = ctx.s
	local landmarks: { Instance } = {}
	for _, d in s.root:GetDescendants() do
		if d:IsA("Model") then
			local a = d:GetAttribute("Architectural")
			if d.Name == "Landmark" or (type(a) == "string" and string.find(string.lower(a), "landmark")) then
				table.insert(landmarks, d)
			end
		end
	end
	for _, lm in landmarks do
		local slabs: { Rec } = {}
		local tilted = 0
		for _, r in partsOf(s, lm) do
			if not r.visible then
				continue
			end
			local sz = r.half * 2
			local tilt = tiltOf(r.cf)
			if LogicLint.ROCKY[r.part.Material] and tilt >= LogicLint.TILT_MIN and math.max(sz.X, sz.Y, sz.Z) >= 2 then
				tilted += 1
			end
			-- terraces are built mass: a prop's tiers (a blocky pine) are not
			local owner = r.part:FindFirstAncestorWhichIsA("Model")
			local isProp = owner ~= nil and owner ~= lm and owner:GetAttribute("PropKind") ~= nil
			if tilt < 2 and not isProp then
				local up, hu, _, h1, _, h2 = upAxis(r.cf, r.half)
				local _ = up
				if math.min(h1, h2) * 2 >= 6 and hu * 2 <= 0.6 * math.min(h1, h2) * 2 then
					table.insert(slabs, r)
				end
			end
		end
		-- the deepest stack of concentric slabs, each smaller and centred on the one below
		local depthOf: { [Rec]: number } = {}
		local nextOf: { [Rec]: Rec } = {}
		local function depth(r: Rec): number
			if depthOf[r] then
				return depthOf[r]
			end
			depthOf[r] = 1
			local best = 1
			for _, q in slabs do
				if q ~= r then
					local gap = q.lo.Y - r.hi.Y
					local qs, rs = q.hi - q.lo, r.hi - r.lo
					local off = flat(q.cf.Position - r.cf.Position)
					if
						gap >= -0.6
						and gap <= 1.5
						and qs.X <= rs.X + 0.1
						and qs.Z <= rs.Z + 0.1
						and (qs.X < rs.X - 0.5 or qs.Z < rs.Z - 0.5)
						and math.abs(off.X) <= 0.3 * rs.X / 2
						and math.abs(off.Z) <= 0.3 * rs.Z / 2
					then
						local dq = 1 + depth(q)
						if dq > best then
							best, nextOf[r] = dq, q
						end
					end
				end
			end
			depthOf[r] = best
			return best
		end
		local levels, base = 0, nil :: Rec?
		for _, r in slabs do
			local d = depth(r)
			if d > levels then
				levels, base = d, r
			end
		end
		if base and levels >= LogicLint.TERRACE_LEVELS and tilted >= LogicLint.CRAG_TILTED then
			local chain: { Rec } = {}
			local node: Rec? = base
			while node do
				table.insert(chain, node)
				node = nextOf[node]
			end
			add(
				ctx,
				"style",
				"warn",
				lm,
				(base :: Rec).cf.Position,
				string.format(
					"mixes smooth terraces (%d stacked flat slabs: %s) with a natural crag (%d tilted rock pieces): two visual languages",
					levels,
					names(chain, 4),
					tilted
				)
			)
		end
	end
end

-- Rule 7: unclear objects ---------------------------------------------------------------------------------------------------

local function ruleUnclear(ctx: Ctx)
	local s = ctx.s
	local function walk(node: Instance)
		for _, c in node:GetChildren() do
			if c:IsA("Folder") then
				if
					not STRUCTURE_FOLDERS[c.Name]
					and not DECOR_FOLDERS[c.Name]
					and c:GetAttribute("Architectural") == nil
				then
					walk(c)
				end
			elseif c:IsA("Model") then
				if c:GetAttribute("PropKind") ~= nil or c:GetAttribute("Architectural") ~= nil then
					continue
				end
				if c.Name == "Landmark" then
					walk(c)
					continue
				end
				local mine = partsOf(s, c)
				local vis: { Rec } = {}
				local total, biggest = 0, 0
				for _, r in mine do
					if r.visible then
						table.insert(vis, r)
						local v = 8 * r.half.X * r.half.Y * r.half.Z
						total += v
						biggest = math.max(biggest, v)
					end
				end
				if #vis == 0 then
					continue
				end
				local lo, hi = boundsOf(vis)
				local tall = hi.Y - lo.Y
				if tall < 0.8 then
					continue -- a flat sheet: a surface, not an object
				end
				if #vis <= 2 or biggest > 0.8 * total then
					add(
						ctx,
						"unclear",
						"warn",
						c,
						(lo + hi) / 2,
						string.format(
							"%d visible part(s), the largest %.0f%% of it, no PropKind or Architectural: an unnamed block",
							#vis,
							biggest / math.max(total, 1e-6) * 100
						)
					)
				end
			end
		end
	end
	walk(s.root)
end

-- Rule 8: blocked approaches ----------------------------------------------------------------------------------------------------

local function decorFootprint(s: Scene, m: Instance): (Vector3?, Vector3?)
	-- the parts reaching down to the foot band
	local list: { Rec } = {}
	local all = partsOf(s, m)
	if #all == 0 then
		return nil, nil
	end
	local lo = boundsOf(all)
	for _, r in all do
		if r.visible and r.lo.Y <= lo.Y + 3 then
			table.insert(list, r)
		end
	end
	if #list == 0 then
		return nil, nil
	end
	return boundsOf(list)
end

local function ruleBlocked(
	ctx: Ctx,
	objects: { Model },
	flights: { Flight },
	ladders: { Ladder },
	mouths: { Mouth },
	niches: { Niche }
)
	local s = ctx.s
	local A = LogicLint.AVATAR
	-- decor models (and landmark pieces with a PropKind): candidates for corridors and footprints
	local decor: { Model } = {}
	for _, m in objects do
		local parent = m.Parent
		local inLandmark = parent ~= nil and parent:IsA("Model") and parent.Name == "Landmark"
		local isDecor = parent ~= nil
			and inDecor(m, s.root)
			and m:GetAttribute("PropKind") ~= nil
			and identityOf(parent, s.root) == nil
		if
			(isDecor or (inLandmark and m:GetAttribute("PropKind") ~= nil))
			and m:GetAttribute("Architectural") == nil
		then
			table.insert(decor, m)
		end
	end
	-- the landmark's approach corridor (Biome: Approach from the landmark or from ApproachFrom, to the path)
	local landmark = s.root:FindFirstChild("Landmark")
	local field = s.root:FindFirstChild("IceField")
	if landmark and field then
		local door, from = landmark:GetAttribute("Approach"), landmark:GetAttribute("ApproachFrom")
		local lmPos, lmR = field:GetAttribute("Landmark"), field:GetAttribute("LandmarkRadius")
		local pathW = field:GetAttribute("PathWidth")
		local count = field:GetAttribute("PathCount")
		if typeof(door) == "Vector3" and typeof(lmPos) == "Vector3" and type(count) == "number" then
			local pts: { Vector3 } = {}
			for i = 1, count do
				local p = field:GetAttribute(`Path{i}`)
				if typeof(p) == "Vector3" then
					table.insert(pts, p)
				end
			end
			local half = (if type(pathW) == "number" then pathW else 10) / 2
			local function onPath(p: Vector3): boolean
				for i = 1, #pts - 1 do
					local a, b = flat(pts[i]), flat(pts[i + 1])
					local ab = b - a
					local t = math.clamp((flat(p) - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
					if (flat(p) - (a + ab * t)).Magnitude < half then
						return true
					end
				end
				return false
			end
			local dir = unitOr(flat(door), Vector3.xAxis)
			local start = if typeof(from) == "Vector3" then flat(from) else flat(lmPos)
			local reach = if typeof(from) == "Vector3" then 0 else (if type(lmR) == "number" then lmR else 0)
			local limit = reach + (if typeof(from) == "Vector3" then 300 else 80)
			local r0 = reach
			while reach < limit and not onPath(start + dir * reach) do
				reach += 2
			end
			if reach > r0 then
				local a = start + dir * r0
				local len = reach - r0
				local W = LogicLint.APPROACH_HALF
				local perp = Vector3.new(-dir.Z, 0, dir.X)
				local function overlaps(lo: Vector3, hi: Vector3): boolean
					-- the footprint box against the corridor rectangle (separating axes)
					local c = flat((lo + hi) / 2)
					local ex, ez = (hi.X - lo.X) / 2, (hi.Z - lo.Z) / 2
					local mid = a + dir * (len / 2)
					local d = c - mid
					for _, ax in { Vector3.xAxis, Vector3.zAxis, dir, perp } do
						local rr = ex * math.abs(ax.X) + ez * math.abs(ax.Z)
						local rc = (len / 2) * math.abs(dir:Dot(ax)) + W * math.abs(perp:Dot(ax))
						if math.abs(d:Dot(ax)) > rr + rc then
							return false
						end
					end
					return true
				end
				for _, m in decor do
					local lo, hi = decorFootprint(s, m)
					if lo and hi and overlaps(lo, hi) then
						add(
							ctx,
							"blocked",
							"error",
							m,
							(lo + hi) / 2,
							string.format(
								"in the landmark's approach corridor (%.0f studs from %s towards the path)",
								len,
								fmt(a)
							)
						)
					end
				end
				-- architecture in the corridor's middle lane
				local laneCf = CFrame.lookAt(
					Vector3.new(a.X, s.groundY + LogicLint.STEP + (A - LogicLint.STEP) / 2, a.Z) + dir * (len / 2),
					Vector3.new(a.X, s.groundY + LogicLint.STEP + (A - LogicLint.STEP) / 2, a.Z) + dir * len
				)
				local hits = solidsIn(
					s,
					laneCf,
					Vector3.new(LogicLint.AVATAR_WIDTH * 2, A - LogicLint.STEP, len),
					function(r: Rec): boolean
						return r.walk or r.decor or not r.visible or (r.top:GetAttribute("KeepClear") ~= nil)
					end
				)
				if #hits > 0 then
					add(
						ctx,
						"blocked",
						"error",
						hits[1].top,
						a,
						`the approach to the landmark is blocked by {names(hits, 3)}`
					)
				end
			end
		end
	end
	-- KeepClear footprints
	for _, m in objects do
		if m:GetAttribute("KeepClear") then
			local mine = partsOf(s, m)
			if #mine == 0 then
				continue
			end
			local lo, hi = boundsOf(mine)
			local c = flat((lo + hi) / 2)
			local rad = math.max(hi.X - lo.X, hi.Z - lo.Z) / 2
			for _, d in decor do
				local flo, fhi = decorFootprint(s, d)
				if flo and fhi then
					local q = flat(c):Max(flat(flo)):Min(flat(fhi))
					if (q - c).Magnitude < rad then
						add(ctx, "blocked", "error", d, (flo + fhi) / 2, `on the KeepClear footprint of {m.Name}`)
					end
				end
			end
		end
	end
	-- stair feet and top landings (the steps of any flight are walked on: the next flight of a
	-- switchback starting at this one's top is not in the way)
	local inFlight: { [Rec]: boolean } = {}
	for _, f in flights do
		for _, t in f.treads do
			inFlight[t.r] = true
		end
	end
	for _, f in flights do
		local skip = function(r: Rec): boolean
			if inFlight[r] or r.walk then
				return true
			end
			if isUnder(r, f.model) then
				local _, _, _, h1, _, h2 = upAxis(r.cf, r.half)
				return math.min(h1, h2) * 2 <= 0.6 -- posts and rails of the stair's own build
			end
			return false
		end
		local depth = math.max(1.5 * f.run, LogicLint.CLEAR_DEPTH)
		local width = math.max(f.width - 0.3, 1)
		local lift = math.max(f.rise, LogicLint.STEP) + 0.1
		local b0 = f.treads[1]
		local footY = b0.top - f.rise
		local footC = b0.c - f.dir * extentAlong(b0, f.dir)
		local hits = clearBox(s, footC, footY, -f.dir, width, depth, lift, skip)
		if #hits > 0 then
			add(
				ctx,
				"blocked",
				blockSeverity(hits, "error"),
				f.model,
				Vector3.new(footC.X, footY, footC.Z),
				string.format("stair foot (%s) blocked by %s", b0.r.part.Name, names(hits, 3))
			)
		end
		local t1 = f.treads[#f.treads]
		local topC = t1.c + f.dir * extentAlong(t1, f.dir)
		hits = clearBox(s, topC, t1.top, f.dir, width, depth, lift, skip)
		if #hits > 0 then
			add(
				ctx,
				"blocked",
				blockSeverity(hits, "error"),
				f.model,
				Vector3.new(topC.X, t1.top, topC.Z),
				string.format("stair top (%s) blocked by %s", t1.r.part.Name, names(hits, 3))
			)
		end
	end
	-- ladder feet: the side a climber stands on (away from what it leans on)
	for _, l in ladders do
		local skip = function(r: Rec): boolean
			return isUnder(r, l.model)
					and (string.find(r.part.Name, "Rung") ~= nil or string.find(r.part.Name, "Rail") ~= nil)
				or r.walk
		end
		local bp = l.bottom.cf.Position
		local footY = floorAt(s, bp.X, bp.Z, bp.Y + 0.2, bp.Y - 3, skip) or s.groundY
		local hits = clearBox(
			s,
			flat(bp) - l.toward * 0.4,
			footY,
			-l.toward,
			math.max(l.width, 1),
			LogicLint.CLEAR_DEPTH,
			LogicLint.STEP,
			function(r: Rec): boolean
				-- the ladder's own prop (a scaffold's deck, a frozen prop's ice shell) is not in the way
				return r.walk or isUnder(r, l.model)
			end
		)
		if #hits > 0 then
			add(ctx, "blocked", blockSeverity(hits, "error"), l.model, bp, `ladder foot blocked by {names(hits, 3)}`)
		end
	end
	-- mouth and niche fronts: other objects in the way
	for _, mo in mouths do
		local p = mo.panel
		local front = -mo.n
		local entry = flat(p.cf.Position) + front * math.min(mo.front, 12)
		local hits = clearBox(
			s,
			entry,
			p.lo.Y,
			front,
			math.min(mo.width, 6),
			4,
			LogicLint.STEP,
			function(r: Rec): boolean
				return r.top == mo.model or r.walk or not r.visible
			end
		)
		if #hits > 0 then
			add(
				ctx,
				"blocked",
				blockSeverity(hits, "error"),
				mo.model,
				entry,
				`the mouth ({p.part.Name}) is blocked in front by {names(hits, 3)}`
			)
		end
	end
	for _, ni in niches do
		local b = ni.back
		local thin = if b.half.X <= b.half.Z then b.half.X else b.half.Z
		local entry = flat(b.cf.Position) - ni.n * (thin + ni.depth)
		local hits = clearBox(
			s,
			entry,
			b.lo.Y,
			-ni.n,
			math.max(ni.width - 3.2, 1),
			3,
			LogicLint.STEP,
			function(r: Rec): boolean
				return isUnder(r, ni.model) or r.walk or not r.visible
			end
		)
		if #hits > 0 then
			add(ctx, "blocked", "warn", ni.model, entry, `the niche's opening is blocked by {names(hits, 3)}`)
		end
	end
end

-- Driver -------------------------------------------------------------------------------------------------------------------------

local SEVERITY = { error = 1, warn = 2 } :: { [string]: number }

local function sortFindings(list: { Finding })
	table.sort(list, function(a, b)
		if a.severity ~= b.severity then
			return (SEVERITY[a.severity] or 9) < (SEVERITY[b.severity] or 9)
		end
		if a.zone ~= b.zone then
			return a.zone < b.zone
		end
		if a.rule ~= b.rule then
			return a.rule < b.rule
		end
		if a.path ~= b.path then
			return a.path < b.path
		end
		return a.message < b.message
	end)
end

-- The areas of a world root: { id, root } (hub, every biome, the Heartwood); a single area otherwise.
function LogicLint.zones(root: Instance, zone: string?): { { id: string, root: Instance } }
	local out = {}
	local hub = root:FindFirstChild("Hub")
	if hub then
		table.insert(out, { id = "hub", root = hub })
	end
	local biomes = root:FindFirstChild("Biomes")
	if biomes then
		for _, c in biomes:GetChildren() do
			local id = c:GetAttribute("Biome")
			if type(id) == "string" then
				table.insert(out, { id = id, root = c })
			end
		end
	end
	local heart = root:FindFirstChild("Heartwood")
	if heart then
		table.insert(out, { id = "heartwood", root = heart })
	end
	if #out == 0 then
		local id = root:GetAttribute("Biome")
		table.insert(out, { id = zone or (if type(id) == "string" then id else root.Name), root = root })
	end
	return out
end

-- Checks one area (`zoneRoot`, id `zone`) of the world `world`. Returns findings and waived findings.
function LogicLint.checkZone(
	zoneRoot: Instance,
	zone: string,
	world: Instance,
	options: Options?
): ({ Finding }, { Finding })
	local o: Options = options or {}
	local s = newScene(zoneRoot, zone, world, o.groundY or LogicLint.GROUND_Y)
	local ctx: Ctx = { s = s, rules = o.rules, out = {}, waived = {}, seen = {} }
	local objects = objectsOf(s)
	local niches = nichesOf(s, objects)
	local mouths = mouthsOf(s)
	local flights = flightsOf(s, objects)
	local ladders = laddersOf(s, objects)
	local dwellings = dwellingsOf(objects)
	if wants(ctx, "hidden") then
		ruleHidden(ctx, o, objects)
	end
	if wants(ctx, "orphan") then
		ruleOrphan(ctx, niches, mouths)
	end
	if wants(ctx, "endpoint") then
		ruleEndpoint(ctx, objects, flights, ladders, mouths)
	end
	ruleDoors(ctx, doorsOf(s, dwellings))
	if wants(ctx, "scale") then
		ruleScale(ctx, objects, dwellings, flights)
	end
	if wants(ctx, "material") then
		ruleMaterial(ctx)
	end
	if wants(ctx, "style") then
		ruleStyle(ctx)
	end
	if wants(ctx, "unclear") then
		ruleUnclear(ctx)
	end
	if wants(ctx, "blocked") then
		ruleBlocked(ctx, objects, flights, ladders, mouths, niches)
	end
	return ctx.out, ctx.waived
end

-- Every secret's sight numbers (rule 1's walk and roam tests), in area then name order. For probes,
-- reports and tests.
function LogicLint.sights(root: Instance, options: Options?): { Sight }
	local o: Options = options or {}
	local out: { Sight } = {}
	for _, z in LogicLint.zones(root, o.zone) do
		local s = newScene(z.root, z.id, root, o.groundY or LogicLint.GROUND_Y)
		for _, sec in secretsOf(s, o, objectsOf(s)) do
			if sec.model then
				table.insert(out, sightOf(s, sec, sec.model :: Model))
			end
		end
	end
	return out
end

-- What the rules found to check in each area (names): niches, mouths, stair flights, ladders, track
-- ends, dwellings, doors and secrets. For coverage reports and tests.
function LogicLint.survey(root: Instance, options: Options?): { [string]: { [string]: { string } } }
	local o: Options = options or {}
	local out: { [string]: { [string]: { string } } } = {}
	for _, z in LogicLint.zones(root, o.zone) do
		local s = newScene(z.root, z.id, root, o.groundY or LogicLint.GROUND_Y)
		local objects = objectsOf(s)
		local list: { [string]: { string } } = {
			niches = {},
			mouths = {},
			flights = {},
			ladders = {},
			trackEnds = {},
			dwellings = {},
			doors = {},
			secrets = {},
		}
		for _, n in nichesOf(s, objects) do
			table.insert(list.niches, pathOf(n.model, root))
		end
		for _, m in mouthsOf(s) do
			table.insert(list.mouths, pathOf(m.panel.part, root))
		end
		for _, f in flightsOf(s, objects) do
			table.insert(list.flights, `{pathOf(f.treads[1].r.part, root)} x{#f.treads}`)
		end
		for _, l in laddersOf(s, objects) do
			table.insert(list.ladders, pathOf(l.bottom.part, root))
		end
		for _, e in trackEndsOf(s, objects) do
			table.insert(list.trackEnds, `{pathOf(e.model, root)} {fmt(e.at)}`)
		end
		local dwellings = dwellingsOf(objects)
		for _, d in dwellings do
			table.insert(list.dwellings, pathOf(d, root))
		end
		for _, d in doorsOf(s, dwellings) do
			table.insert(list.doors, `{pathOf(d.model, root)} {string.format("%.1fx%.1f", d.width, d.height)}`)
		end
		for _, sec in secretsOf(s, o, objects) do
			table.insert(list.secrets, `{sec.name}{if sec.walkIn then " (hideout)" else ""}`)
		end
		out[z.id] = list
	end
	return out
end

-- Checks a built world (Workspace.World or a detached build) or a single area. Returns the findings
-- (errors first) and the findings waived by LogicOk.
function LogicLint.check(root: Instance, options: Options?): ({ Finding }, { Finding })
	local o: Options = options or {}
	local all: { Finding } = {}
	local waived: { Finding } = {}
	for _, z in LogicLint.zones(root, o.zone) do
		local f, w = LogicLint.checkZone(z.root, z.id, root, o)
		table.move(f, 1, #f, #all + 1, all)
		table.move(w, 1, #w, #waived + 1, waived)
	end
	sortFindings(all)
	sortFindings(waived)
	return all, waived
end

-- Counts per rule and zone: { [rule]: { [zone]: { error: n, warn: n } } }.
function LogicLint.counts(findings: { Finding }): { [string]: { [string]: { error: number, warn: number } } }
	local out: { [string]: { [string]: { error: number, warn: number } } } = {}
	for _, f in findings do
		out[f.rule] = out[f.rule] or {}
		local byZone = out[f.rule]
		byZone[f.zone] = byZone[f.zone] or { error = 0, warn = 0 }
		local c = byZone[f.zone]
		if f.severity == "error" then
			c.error += 1
		else
			c.warn += 1
		end
	end
	return out
end

function LogicLint.format(findings: { Finding }, limit: number?): string
	local errors, warns = 0, 0
	for _, f in findings do
		if f.severity == "error" then
			errors += 1
		else
			warns += 1
		end
	end
	local lines = { `logic lint: {errors} error(s), {warns} warning(s)` }
	local max = limit or 40
	for i, f in findings do
		if i > max then
			table.insert(lines, `  ... {#findings - max} more`)
			break
		end
		table.insert(lines, `  [{f.severity}] {f.rule} {f.zone} {f.path} {fmt(f.position)}: {f.message}`)
	end
	return table.concat(lines, "\n")
end

return LogicLint
