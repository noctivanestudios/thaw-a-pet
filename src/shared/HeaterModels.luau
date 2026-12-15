--!strict
-- Part-built heater models (GAME_SPEC §3 Heaters, §4 Upgrades, §7; UPG-01, HTR-01): one recipe per
-- heater tier in EconomyData.json order, built from plain Parts (no meshes, no uploads, no Toolbox).
-- The server wraps the model in a Tool in the character's hand (Systems/HeaterTool, seen by every
-- player); the Upgrades panel shows the next tier in a ViewportFrame.
--
-- HTR-01: the twelve looks read as a ladder from a small plastic hand warmer to a sun cannon. Every
-- tier is bigger (bounding volume), has more parts (<= 60) and its own beam colour (pairwise CIE76
-- distance >= 30, tests/Heaters.spec.luau); materials climb from plastic to metal, glass orbs and
-- ivory with gold. The recipe is data: a body, a nozzle and counts of optional features; `build`
-- turns it into parts.
--
-- Model space follows Tool grip space: the grip point (`Handle`) sits at the origin, the nozzle
-- points along -Z (forward when held, identity Tool.Grip) and +Y is up. A `Tip` attachment marks the
-- nozzle mouth where the heat beam starts; the container carries attributes HeaterTier, HeaterId,
-- HeaterName, BeamColor (beam end, glow) and BeamCore (beam start).
--
-- The grip is a toy pistol's, gripped in the fist. Owner screenshots 2026-12-04, five rounds:
-- - a hand-sized grip block and the fingers poked through each other in patches;
-- - then a long pistol grip hanging below the fist, which read as a box on a stick;
-- - then, from the front-left, the grip still showed as a column under the lowest finger and the
--   trigger guard hung below the fist like a broken bracket;
-- - then a slim post hidden in the fist under a flat frame: the body rested on the fist like a
--   camera on a tripod, the guard was a loose L in front of the knuckles, and from the palm side
--   (the owner's raised view) the fist was plainly empty.
-- The owner's closed-fist hand is solid: the fingers loop round a vertical axis in front of the
-- grip point, their backs on the right (+X), their tips tucked in on the left 0.15-0.2 short of the
-- palm and thumb pad, and nothing can pass through it. So the handle is a real one that the fist
-- swallows, in three pieces of the body's colour (GRIP): a raked back strap from the frame down
-- into the hand between the thumb web and the index finger, a straight panel through the fist that
-- shows from the palm side as a strip between the fingertips and the palm (a raked face there showed
-- as a triangle pasted over the fingers), and a raked end under the fist with a butt plate (STUB).
-- Side faces keep clear of the finger surfaces (FINGERS) so nothing flickers in patches. A Frame (an
-- orb's Mount) as wide as the handle covers its top and stops just above the index finger
-- (FRAME_Y), and the trigger guard is a square ring of the frame's colour hanging from it in front
-- of the knuckles, with a thin dark trigger at its back (GUARD; a bar running on into the fingers
-- read as an open bracket). From the owner's raised view (OWNER_VIEW) nothing else may hide the
-- fingers: ribs stay above the body's bottom, side pods and tanks ride high, a wide box rides higher.
-- `Handle` stays a small invisible weld root at the hand's RightGripAttachment
-- (Systems/HeaterTool.seat).

local EconomyData = require(script.Parent.Config.EconomyData) :: any

local HeaterModels = {}

export type Body = "box" | "cylinder" | "capsule" | "orb"
export type Nozzle = "stub" | "barrel" | "cone" | "bell" | "fork" | "trident" | "ring" | "gatling"
export type Crest = "none" | "dial" | "stack" | "tail" | "burst" | "panels" | "orbit" | "sun"

export type Recipe = {
	id: string, -- EconomyData heaters[tier].id
	body: Body,
	len: number, -- body length along Z (an orb's diameter)
	width: number, -- body width (X) of a box; cylinders and orbs are round (diameter = height)
	height: number, -- body height (Y), the diameter of round bodies
	color: Color3, -- body
	accent: Color3, -- grip, nozzle metal, fittings
	trim: Color3, -- stripes, spikes, panels, rays
	glow: Color3, -- Neon parts, the light and the beam colour (BeamColor)
	core: Color3, -- beam start colour (BeamCore) and vents
	material: Enum.Material, -- body material
	nozzle: Nozzle,
	nozzleLength: number,
	nozzleWidth: number,
	rings: number, -- glowing coils around the nozzle
	fins: number, -- cooling fins across the body top
	tanks: number, -- 0, 1 (top canister) or 2 (side canisters)
	pods: boolean, -- two side pods along the body
	vents: number, -- glowing vent slits per side
	sight: boolean,
	stock: boolean,
	guard: boolean, -- trigger and trigger guard
	spikes: number, -- star points around the muzzle
	crest: Crest, -- the tier's signature piece
	crestCount: number, -- its segments, spikes or rays
}

local hex = Color3.fromHex
local Mat = Enum.Material

-- The owner's RightHand (closed-fist mesh) in grip space, measured 2026-12-04 with precise collision
-- raycasts, weld on RightGripAttachment (HeaterTool.seat keeps it there):
-- - the finger loop spans x -0.16..0.23, z -0.48..0.05; the index finger is the top one (y
--   0.12..0.28, front at z -0.43), the fingers' top is 0.28 and the fist's underside -0.34..-0.37;
-- - behind z 0.05 are the palm (to z 0.5, the wrist) and, on the left, the thumb pad (x to -0.45,
--   up to y 0.36).
-- FIST is that box round the grip: only the handle's pieces reach into it.
HeaterModels.FIST = { min = Vector3.new(-0.3, -0.34, -0.48), max = Vector3.new(0.23, 0.28, 0.3) }
-- The finger surfaces the grip's side faces keep clear of (no near-coplanar faces, so no patches):
-- the fingertips on the left reach x -0.16 at most and end at z 0.05, where the palm's edge starts
-- (it covers x -0.18 from z 0.07 back); the finger backs on the right stay right of x 0.12 over the
-- middle of the fist.
HeaterModels.FINGERS = { tipsX = -0.16, tipsEnd = 0.05, palmEdge = 0.07, backsX = 0.12, top = 0.28 }
-- The handle (grip space), `left`..`right` across x. The raked pieces lean `rake` degrees (bottom
-- further back): `front` is the raked front face's z at y 0 and `depth` the handle front to back.
-- - the back strap: the back `strapDepth` of the handle, its axis from `strapBottom` (inside the
--   hand) up to `top` (just inside the body or frame);
-- - the panel: straight, `panelFront`..`panelBack` in z (its front behind the fingertips' last
--   bit), right side `panelRight`, from `panelBottom` up to `top`;
-- - the end: the full handle from `endTop` (inside the fist) down to `toe`, the lowest point of its
--   front edge, 0.12 under the fist.
HeaterModels.GRIP = {
	rake = 18,
	left = -0.18,
	right = 0.1,
	front = -0.15,
	depth = 0.36,
	top = 0.35,
	strapDepth = 0.2,
	strapBottom = 0.2,
	panelFront = -0.04,
	panelBack = 0.12,
	panelRight = 0.03,
	panelBottom = -0.34,
	endTop = -0.28,
	toe = -0.46,
}
-- The bottom of the Frame (or the orb's Mount) under the body: just above the index finger, which
-- sits inside the trigger guard.
HeaterModels.FRAME_Y = 0.3
-- How far anything shows below the fist: the grip's slanted end (0.12 at its toe) and its butt plate.
HeaterModels.STUB = 0.16
-- The owner's raised view of the fist (owner-image17, grip space): a camera above, left of and in
-- front of the hand, and points on the curled fingers' left side it must see past every part but the
-- handle, frame and guard.
HeaterModels.OWNER_VIEW = {
	camera = Vector3.new(-1.05, 0.9, -0.6),
	fingers = {
		Vector3.new(-0.17, 0.05, -0.4),
		Vector3.new(-0.17, 0.05, -0.1),
		Vector3.new(-0.17, 0.15, -0.25),
		Vector3.new(-0.17, 0.22, -0.4),
		Vector3.new(-0.17, 0.22, -0.1),
	},
}
-- The trigger guard, a square ring under the frame in front of the knuckles: a front post at `z`, a
-- bar at height `y` (level with the gap between the index and middle fingers) and a back post at
-- `back`, just clear of the knuckles (FIST.min.Z); bars `t` thick.
HeaterModels.GUARD = { y = 0.05, z = -0.7, back = -0.515, t = 0.06 }

-- Bigger, busier and brighter with each tier. Beam colours: tests/Heaters.spec.luau (CIE76 >= 30).
HeaterModels.recipes = {
	{ -- 1 Pocket Heater: a small blaster with a rear sight. Owner 2026-12-04 (raised over-the-shoulder view):
		-- the fist-sized box with a short wide lens read as a camcorder sitting on the fist, so the body
		-- is a slim slide reaching past the knuckles, the nozzle a thin muzzle, and the trigger guard on;
		-- the sight is two small posts at the back of the slide.
		id = "pocket",
		body = "box",
		len = 1.0,
		width = 0.38, -- as wide as the handle, so the frame under it covers the handle's top
		height = 0.3,
		color = hex("#D9532B"),
		accent = hex("#3A3F4B"),
		trim = hex("#F2C9A0"),
		glow = hex("#FF9A3C"),
		core = hex("#FFD27A"),
		material = Mat.SmoothPlastic,
		nozzle = "stub",
		nozzleLength = 0.3,
		nozzleWidth = 0.16,
		rings = 0,
		fins = 0,
		tanks = 0,
		pods = false,
		vents = 0,
		sight = true,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "none", -- the top dial read as a camera mode dial from above (Studio QA 2026-12-04)
		crestCount = 0,
	},
	{ -- 2 Heat Gun: a hair-dryer gun with a stepped cone
		id = "heatgun",
		body = "cylinder",
		len = 0.95,
		width = 0.5,
		height = 0.5,
		color = hex("#E8A33A"),
		accent = hex("#2E3440"),
		trim = hex("#F5E3C0"),
		glow = hex("#FF3B2F"),
		core = hex("#FFB59A"),
		material = Mat.SmoothPlastic,
		nozzle = "cone",
		nozzleLength = 0.42,
		nozzleWidth = 0.44,
		rings = 0,
		fins = 2,
		tanks = 0,
		pods = false,
		vents = 0,
		sight = false,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "none",
		crestCount = 0,
	},
	{ -- 3 Thermal Blaster: a boxy blaster with a fuel can and a sight
		id = "blaster",
		body = "box",
		len = 1.2,
		width = 0.6,
		height = 0.56,
		color = hex("#C0392B"),
		accent = hex("#2B2F38"),
		trim = hex("#AEB6C0"),
		glow = hex("#FFE01F"),
		core = hex("#FFF6B8"),
		material = Mat.SmoothPlastic,
		nozzle = "barrel",
		nozzleLength = 0.48,
		nozzleWidth = 0.4,
		rings = 0,
		fins = 3,
		tanks = 1,
		pods = false,
		vents = 0,
		sight = true,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "none",
		crestCount = 0,
	},
	{ -- 4 Flame Lance: a long copper lance with a forked tip and a stock
		id = "lance",
		body = "cylinder",
		len = 2.1, -- 1.9 fell below the Thermal Blaster's volume once raked grips reached back under the palm
		width = 0.46,
		height = 0.46,
		color = hex("#B5562A"),
		accent = hex("#3A3F4B"), -- steel fittings (tan ones read as cardboard, HTR-01 judge 2)
		trim = hex("#E0B070"),
		glow = hex("#2E9BFF"),
		core = hex("#D6ECFF"),
		material = Mat.Metal,
		nozzle = "fork",
		nozzleLength = 0.7,
		nozzleWidth = 0.5,
		rings = 3,
		fins = 0,
		tanks = 0,
		pods = false,
		vents = 1,
		sight = false,
		stock = true,
		guard = true,
		spikes = 0,
		crest = "none",
		crestCount = 0,
	},
	{ -- 5 Magma Cannon: a fat rock cannon with lava cracks and a flared bell
		id = "magma",
		body = "cylinder",
		len = 1.4,
		width = 0.72,
		height = 0.72,
		color = hex("#2E2A2A"),
		accent = hex("#4A3F3A"),
		trim = hex("#7A2E1A"),
		glow = hex("#FF1F7A"),
		core = hex("#FF9A3C"),
		material = Mat.Slate,
		nozzle = "bell",
		nozzleLength = 0.6,
		nozzleWidth = 0.78,
		rings = 1,
		fins = 3,
		tanks = 1,
		pods = false,
		vents = 1,
		sight = false,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "none",
		crestCount = 0,
	},
	{ -- 6 Plasma Reactor: a glass reactor orb with a ringed emitter and side pods
		id = "plasma",
		body = "orb",
		len = 1.0,
		width = 1.0,
		height = 1.0,
		color = hex("#B7A6E8"),
		accent = hex("#3C4A63"),
		trim = hex("#C9D2E3"),
		glow = hex("#9B4DFF"),
		core = hex("#E6D1FF"),
		material = Mat.Glass,
		nozzle = "ring",
		nozzleLength = 0.85,
		nozzleWidth = 0.42,
		rings = 4, -- HTR-01 judge: 5 coils made it read above tiers 7 and 8
		fins = 0,
		tanks = 0,
		pods = true,
		vents = 0,
		sight = true,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "none",
		crestCount = 0,
	},
	{ -- 7 Star Furnace: a brass furnace with a chimney, twin canisters and a star crown
		id = "furnace",
		body = "box",
		len = 1.75,
		width = 0.86,
		height = 0.8,
		color = hex("#C99A2E"),
		accent = hex("#3A2F22"),
		trim = hex("#F2D27A"),
		glow = hex("#29E8FF"),
		core = hex("#FFFFFF"),
		material = Mat.Metal,
		nozzle = "cone",
		nozzleLength = 0.62,
		nozzleWidth = 0.66,
		rings = 0,
		fins = 4,
		tanks = 2,
		pods = false,
		vents = 1,
		sight = false,
		stock = false,
		guard = true,
		spikes = 4,
		crest = "stack",
		crestCount = 0,
	},
	{ -- 8 Comet Torch: a streamlined torch with a glowing comet tail
		id = "comet",
		body = "cylinder",
		len = 1.9,
		width = 0.86,
		height = 0.86,
		color = hex("#2F5D8A"),
		accent = hex("#D8E6F2"),
		trim = hex("#9FC4E8"),
		glow = hex("#3DFF6E"),
		core = hex("#E3FFE9"),
		material = Mat.Metal,
		nozzle = "cone",
		nozzleLength = 0.66,
		nozzleWidth = 0.58,
		rings = 3,
		fins = 3,
		tanks = 1,
		pods = true,
		vents = 1,
		sight = true,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "tail",
		crestCount = 5,
	},
	{ -- 9 Nova Lance: a white lance with a trident tip and a star burst behind
		id = "nova",
		body = "cylinder",
		len = 2.3,
		width = 0.8,
		height = 0.8,
		color = hex("#E4EAF3"),
		accent = hex("#5A4F86"),
		trim = hex("#FF9BEF"),
		glow = hex("#FF45E0"),
		core = hex("#FFE3F8"),
		material = Mat.SmoothPlastic,
		nozzle = "trident",
		nozzleLength = 0.8,
		nozzleWidth = 0.56,
		rings = 3,
		fins = 2,
		tanks = 0,
		pods = true,
		vents = 2,
		sight = false,
		stock = true,
		guard = true,
		spikes = 0,
		crest = "burst",
		crestCount = 6,
	},
	{ -- 10 Solar Forge: a forge cannon with a triple barrel and solar wings
		id = "solar",
		body = "box",
		len = 2.5,
		width = 1.15,
		height = 0.86,
		color = hex("#9C3A1E"),
		accent = hex("#E8B33A"),
		trim = hex("#23345C"),
		glow = hex("#B6FF2E"),
		core = hex("#FFF7B0"),
		material = Mat.Metal,
		nozzle = "gatling",
		nozzleLength = 0.85,
		nozzleWidth = 0.86,
		rings = 3,
		fins = 5,
		tanks = 1,
		pods = false,
		vents = 2,
		sight = true,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "panels",
		crestCount = 0,
	},
	{ -- 11 Aurora Engine: a big glass engine orb wrapped in two glowing orbits
		id = "aurora",
		body = "orb",
		len = 1.4,
		width = 1.4,
		height = 1.4,
		color = hex("#9FE8DA"),
		accent = hex("#1F3B4D"),
		trim = hex("#A98BFF"),
		glow = hex("#00FFC8"),
		core = hex("#C9B8FF"),
		material = Mat.Glass,
		nozzle = "ring",
		nozzleLength = 1.0,
		nozzleWidth = 0.5,
		rings = 4,
		fins = 0,
		tanks = 0, -- a top canister on the orb read as a hat on the player's head (HTR-01 judge 2)
		pods = true,
		vents = 0,
		sight = false,
		stock = false,
		guard = true,
		spikes = 0,
		crest = "orbit",
		crestCount = 10,
	},
	{ -- 12 Divine Sun: an ivory and gold sun cannon with a rayed sun and a halo
		id = "divine",
		body = "capsule",
		len = 2.4,
		width = 1.0,
		height = 1.0,
		color = hex("#F0E2B6"),
		accent = hex("#E8B33A"),
		trim = hex("#FFD86B"),
		glow = hex("#FFF1B8"),
		core = hex("#FFFFFF"),
		material = Mat.SmoothPlastic,
		nozzle = "bell",
		nozzleLength = 0.72,
		nozzleWidth = 0.96,
		rings = 4,
		fins = 3,
		tanks = 0,
		pods = true,
		vents = 0,
		sight = false,
		stock = false,
		guard = true,
		spikes = 0, -- star points on the wide bell read as flat boards (HTR-01 judge 2)
		crest = "sun",
		crestCount = 12,
	},
} :: { Recipe }

-- Every EconomyData heater has the recipe of the same index and id (tests/Upgrades.spec.luau).
for i, h in EconomyData.heaters do
	local r = HeaterModels.recipes[i]
	assert(r and r.id == h.id, `HeaterModels recipe {i} must be {h.id}`)
end

function HeaterModels.recipe(tier: number): Recipe
	local list = HeaterModels.recipes
	return list[math.clamp(math.floor(if tier == tier then tier else 1), 1, #list)]
end

-- Cylinders in Roblox run along X; these turn one to run along Z (the heater's length) or Y.
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)
local ALONG_Y = CFrame.Angles(0, 0, math.rad(90))
-- 12 ray directions (icosahedron vertices) for the Divine Sun
local PHI = (1 + math.sqrt(5)) / 2
local RAYS = {
	Vector3.new(0, 1, PHI),
	Vector3.new(0, -1, PHI),
	Vector3.new(0, 1, -PHI),
	Vector3.new(0, -1, -PHI),
	Vector3.new(1, PHI, 0),
	Vector3.new(-1, PHI, 0),
	Vector3.new(1, -PHI, 0),
	Vector3.new(-1, -PHI, 0),
	Vector3.new(PHI, 0, 1),
	Vector3.new(-PHI, 0, 1),
	Vector3.new(PHI, 0, -1),
	Vector3.new(-PHI, 0, -1),
}

local function newPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Anchored = false
	p.Parent = parent
	return p
end

-- Builds the heater of `tier` into `container` (a Model, or a Tool for the held heater), placed in
-- grip space at `origin` (default identity). Every part is welded to `Handle`, nothing is anchored
-- unless `anchored` (ViewportFrame previews). Returns the Handle.
function HeaterModels.build(tier: number, container: Instance, origin: CFrame?, anchored: boolean?): BasePart
	local t = math.clamp(math.floor(if tier == tier then tier else 1), 1, #EconomyData.heaters)
	local r = HeaterModels.recipe(t)
	local o = origin or CFrame.identity
	local heater = EconomyData.heaters[t]

	-- the grip point: a small invisible weld root inside the fist (the visible grip is built below)
	local handle = newPart(container, "Handle", Vector3.one * 0.2, o, r.accent, Mat.SmoothPlastic)
	handle.Transparency = 1
	local parts: { BasePart } = {}
	local function add(
		name: string,
		s: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = newPart(container, name, s, o * cf, color, mat)
		if shape then
			p.Shape = shape
		end
		table.insert(parts, p)
		return p
	end
	-- a cylinder of `length` and `d` running along Z, centred at `at`
	local function cylZ(name: string, length: number, d: number, at: CFrame, color: Color3, mat: Enum.Material): Part
		return add(name, Vector3.new(length, d, d), at * ALONG_Z, color, mat, Enum.PartType.Cylinder)
	end
	local function cylY(name: string, length: number, d: number, at: CFrame, color: Color3, mat: Enum.Material): Part
		return add(name, Vector3.new(length, d, d), at * ALONG_Y, color, mat, Enum.PartType.Cylinder)
	end
	local function ball(name: string, d: number, at: CFrame, color: Color3, mat: Enum.Material): Part
		return add(name, Vector3.one * d, at, color, mat, Enum.PartType.Ball)
	end

	local round = r.body ~= "box"
	local w = if round then r.height else r.width
	local h = r.height
	local len = r.len
	-- a wide box rides higher on a taller frame: on the fist, its left flank hid the fingers from the
	-- raised left view (tier review 2026-12-04; HeaterModels.OWNER_VIEW)
	local lift = if r.body == "box" then math.max(0, (w - 0.6) * 0.5) else 0
	local bodyY = 0.42 + h / 2 - 0.08 + lift
	-- The body starts just behind the hand and runs forward; an orb sits forward of the grip on its
	-- mount. Anything that overhangs behind the hand covers the player's face from the usual
	-- over-the-shoulder view (HTR-01 judge 2).
	local backZ = if r.body == "orb" then 0.22 + 0.12 * len - 0.45 else 0.22
	local frontZ = backZ - len
	local midZ = (backZ + frontZ) / 2
	local mid = CFrame.new(0, bodyY, midZ)

	-- body
	if r.body == "box" then
		add("Body", Vector3.new(w, h, len), mid, r.color, r.material)
		add(
			"Stripe",
			Vector3.new(w + 0.04, h * 0.18, len * 0.7),
			mid * CFrame.new(0, h * 0.18, 0),
			r.trim,
			Mat.SmoothPlastic
		)
	elseif r.body == "cylinder" then
		cylZ("Body", len, h, mid, r.color, r.material)
		cylZ("BackCap", 0.08, h * 0.82, CFrame.new(0, bodyY, backZ + 0.03), r.accent, Mat.Metal)
	elseif r.body == "capsule" then
		cylZ("Body", len - h, h, mid, r.color, r.material)
		ball("BackDome", h, CFrame.new(0, bodyY, backZ - h / 2), r.color, r.material)
		ball("FrontDome", h * 0.98, CFrame.new(0, bodyY, frontZ + h / 2), r.accent, Mat.Metal)
	else -- orb: a glass shell with a glowing core, a ring round its equator, a collar behind and a
		-- mount block that seats the round shell on the grip
		local glass = ball("Body", len, mid, r.color, r.material)
		glass.Transparency = 0.35
		ball("Core", len * 0.55, mid, r.glow, Mat.Neon)
		cylY("Equator", 0.08, len * 1.15, mid, r.accent, Mat.Metal)
		cylZ("Collar", 0.14, len * 0.62, CFrame.new(0, bodyY, backZ - 0.02), r.accent, Mat.Metal)
	end
	local orb = r.body == "orb"
	-- the frame under the body: from in front of the guard post back over the index finger, its
	-- bottom just above that finger (FRAME_Y), covering the handle's top. A box body's frame is in
	-- the body's colour; a round body's is a metal block reaching into the body and over the grip's
	-- top; an orb's Mount seats the round shell the same way.
	local fy = HeaterModels.FRAME_Y
	local guard = HeaterModels.GUARD
	local fz0 = math.max(frontZ + 0.02, guard.z - guard.t / 2 - 0.04)
	if orb then
		-- up into the shell's lower half, so the orb reads as set in a housing the hand holds (a low
		-- block under it read as a camera on a tripod, tier review 2026-12-04)
		local mountTop = bodyY - h * 0.12
		local mz1 = 0.14
		add(
			"Mount",
			Vector3.new(0.38, mountTop - fy, mz1 - fz0),
			CFrame.new(0, (mountTop + fy) / 2, (fz0 + mz1) / 2),
			r.accent,
			Mat.Metal
		)
	else
		local fw, top, fz1
		if r.body == "box" then
			-- as wide as the handle (and no wider than the body), back over the handle's top: a narrow
			-- frame left the handle's top showing in steps under the slide
			fw, top, fz1 = math.clamp(w - 0.01, 0.37, 0.4), bodyY - h / 2 + 0.02, math.min(0.14, backZ - 0.02)
			if lift > 0 then
				-- a lifted box's frame runs its whole length, a lower deck rather than a riser under its back
				fz0 = frontZ + 0.04
			end
		else
			fw, top, fz1 = math.clamp(h * 0.72, 0.38, 0.4), bodyY, 0.14
			if r.body == "capsule" then
				-- a capsule ends in a dome: keep the frame's top corners inside it
				local rad = h / 2
				fz1 = math.min(fz1, backZ - rad + math.sqrt(rad * rad - (fw / 2) ^ 2) - 0.03)
			end
		end
		add(
			"Frame",
			Vector3.new(fw, top - fy, fz1 - fz0),
			CFrame.new(0, (top + fy) / 2, (fz0 + fz1) / 2),
			if r.body == "box" then r.color else r.accent,
			if r.body == "box" then r.material else Mat.Metal
		)
	end

	-- nozzle: from the body front forward to the mouth at tipZ
	local nl, nw = r.nozzleLength, r.nozzleWidth
	local tipZ = frontZ - nl
	local function atZ(z: number, dy: number?): CFrame
		return CFrame.new(0, bodyY + (dy or 0), z)
	end
	local mouth = nw * 0.55 -- width of the glowing mouth
	local rim = nw * 0.5 -- outer radius of the front-most nozzle piece (star points sit on it)
	if r.nozzle == "stub" then
		cylZ("Nozzle", nl + 0.04, nw, atZ(frontZ - nl / 2 + 0.02), r.accent, Mat.SmoothPlastic)
	elseif r.nozzle == "barrel" then
		cylZ("Barrel", nl + 0.04, nw * 0.78, atZ(frontZ - nl / 2 + 0.02), r.accent, Mat.Metal)
		cylZ("Muzzle", nl * 0.25, nw, atZ(tipZ + nl * 0.125), r.accent, Mat.Metal)
	elseif r.nozzle == "cone" then
		-- a stepped cone narrowing to the mouth
		cylZ("Collar", nl * 0.4 + 0.04, nw, atZ(frontZ - nl * 0.2 + 0.02), r.accent, Mat.Metal)
		cylZ("Neck", nl * 0.35, nw * 0.76, atZ(frontZ - nl * 0.575), r.accent, Mat.Metal)
		cylZ("Mouth", nl * 0.25, nw * 0.56, atZ(tipZ + nl * 0.125), r.trim, Mat.Metal)
		mouth = nw * 0.4
		rim = nw * 0.28
	elseif r.nozzle == "bell" then
		-- a throat flaring out to a wide bell
		cylZ("Throat", nl * 0.45 + 0.04, nw * 0.62, atZ(frontZ - nl * 0.225 + 0.02), r.accent, Mat.Metal)
		cylZ("Flare", nl * 0.3, nw * 0.76, atZ(frontZ - nl * 0.6), r.accent, Mat.Metal)
		cylZ("Bell", nl * 0.25, nw, atZ(tipZ + nl * 0.125), r.trim, Mat.Metal)
		mouth = nw * 0.7
	elseif r.nozzle == "fork" or r.nozzle == "trident" then
		cylZ("Nozzle", nl * 0.5 + 0.04, nw * 0.6, atZ(frontZ - nl * 0.25 + 0.02), r.accent, Mat.Metal)
		local prongs: { Vector2 } = if r.nozzle == "fork"
			then { Vector2.new(-0.45, 0), Vector2.new(0.45, 0) }
			else { Vector2.new(-0.42, -0.24), Vector2.new(0.42, -0.24), Vector2.new(0, 0.48) }
		for i, pr in prongs do
			add(
				`Prong{i}`,
				Vector3.new(0.12, 0.12, nl),
				CFrame.new(pr.X * nw, bodyY + pr.Y * nw, frontZ - nl / 2),
				r.accent,
				Mat.Metal
			)
		end
		mouth = nw * 0.4
	elseif r.nozzle == "ring" then
		cylZ("Nozzle", nl + 0.04, nw * 0.45, atZ(frontZ - nl / 2 + 0.02), r.accent, Mat.Metal)
		mouth = nw * 0.36
	else -- gatling: three barrels round a hub, a front plate holding them
		cylZ("Hub", nl * 0.25 + 0.04, nw, atZ(frontZ - nl * 0.125 + 0.02), r.accent, Mat.Metal)
		for i = 1, 3 do
			local a = math.rad(90 + 120 * (i - 1))
			local x, y = math.cos(a) * nw * 0.3, math.sin(a) * nw * 0.3
			cylZ(`Barrel{i}`, nl, nw * 0.3, CFrame.new(x, bodyY + y, frontZ - nl / 2), r.color, Mat.Metal)
		end
		cylZ("FrontPlate", 0.08, nw * 0.95, atZ(tipZ + nl * 0.3), r.accent, Mat.Metal)
		mouth = nw * 0.3
	end

	-- glowing mouth (the beam starts here) with the heater's own warm light
	local glow = cylZ("Glow", 0.06, mouth, atZ(tipZ + 0.02), r.glow, Mat.Neon)
	local light = Instance.new("PointLight")
	light.Color = r.glow
	light.Range = 3 + 0.4 * t
	light.Brightness = 1
	light.Shadows = false
	light.Parent = glow
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, bodyY, tipZ - 0.02) -- in Handle space (the Handle sits at `origin`)
	tip.Parent = handle

	-- glowing coils around the nozzle, from the body forward. On a fork or trident they wrap only the
	-- inner nozzle, on a bell only its throat (coils threaded on thin prongs or a thin throat read as
	-- discs on a skewer, HTR-01 judge 2).
	local forked = r.nozzle == "fork" or r.nozzle == "trident"
	local coil = nw
		* (if r.nozzle == "ring" then 1.05 elseif r.nozzle == "bell" then 0.74 elseif forked then 0.66 else 0.9)
	local span = if forked then nl * 0.5 elseif r.nozzle == "bell" then nl * 0.45 else nl
	for i = 1, r.rings do
		local z = frontZ - (i - 0.5) * (span / math.max(r.rings, 1)) * 0.9
		cylZ(`Ring{i}`, 0.07, coil, atZ(z), r.glow, Mat.Neon)
	end

	-- star points round the muzzle: rooted in the rim of the mouth piece and swept back along the
	-- nozzle, so they read as a crown on the muzzle (not loose bars in front of it, HTR-01 judge)
	for i = 1, r.spikes do
		local a = math.rad(360 * (i - 1) / r.spikes + 45)
		local sl = nw * 0.4
		add(
			`Spike{i}`,
			Vector3.new(0.09, sl, 0.09),
			CFrame.new(0, bodyY, tipZ + 0.1)
				* CFrame.Angles(0, 0, a)
				* CFrame.new(0, rim - 0.04, 0)
				* CFrame.Angles(math.rad(40), 0, 0)
				* CFrame.new(0, sl / 2, 0),
			r.trim,
			Mat.Metal
		)
	end

	-- cooling ribs round the body, proud of its top and sides but flush with its bottom: ribs that
	-- reached below the body lay on the index finger like straps (tier review 2026-12-04)
	for i = 1, r.fins do
		local z = backZ - len * (i / (r.fins + 1))
		if r.body == "box" then
			add(`Fin{i}`, Vector3.new(w + 0.08, h + 0.04, 0.06), CFrame.new(0, bodyY + 0.02, z), r.accent, Mat.Metal)
		else
			cylZ(`Fin{i}`, 0.06, h + 0.06, CFrame.new(0, bodyY + 0.03, z), r.accent, Mat.Metal)
		end
	end

	-- glowing vent slits on both sides (behind the side pods when there are pods)
	local ventZ = midZ + len * (if r.pods then 0.3 else 0.1)
	for i = 1, r.vents do
		for side = -1, 1, 2 do
			add(
				`Vent{i}{if side < 0 then "L" else "R"}`,
				Vector3.new(0.04, h * 0.1, len * 0.22),
				CFrame.new(side * (w / 2 + 0.005), bodyY - h * 0.12 + (i - 1) * h * 0.2, ventZ),
				r.core,
				Mat.Neon
			)
		end
	end

	-- fuel canisters: one on top or two on the sides. The top one sits on the front half: from the
	-- usual over-the-shoulder view the back of the heater overlaps the player's face, so nothing tall
	-- or glowing stands there (HTR-01 judge 2). Side ones ride on the body's centre line: lower, they
	-- hid the fist from the raised left view (tier review 2026-12-04).
	local tankZ = if orb then midZ else midZ - len * 0.15
	local tankY = bodyY + h * 0.55
	local tankD = h * 0.42
	local tankLen = len * 0.42
	if r.tanks == 1 then
		cylZ("Tank", tankLen, tankD, CFrame.new(0, tankY, tankZ), r.accent, Mat.Metal)
		cylZ("TankGlow", len * 0.12, h * 0.44, CFrame.new(0, tankY, tankZ), r.glow, Mat.Neon)
	elseif r.tanks >= 2 then
		for side = -1, 1, 2 do
			local x = side * (w / 2 + h * 0.17)
			local tag = if side < 0 then "L" else "R"
			cylZ(`Tank{tag}`, len * 0.5, h * 0.34, CFrame.new(x, bodyY, midZ + len * 0.08), r.accent, Mat.Metal)
			cylZ(`TankGlow{tag}`, len * 0.1, h * 0.36, CFrame.new(x, bodyY, midZ + len * 0.08), r.glow, Mat.Neon)
		end
	end

	-- side pods with glowing tips (an orb carries slimmer ones just above its equator ring, sunk into
	-- the shell; under the ring they hid the fist from the raised left view, tier review 2026-12-04)
	if r.pods then
		local d = h * (if orb then 0.28 else 0.34)
		local podY = bodyY + h * (if orb then 0.1 else 0.08)
		for side = -1, 1, 2 do
			local x = side * (if orb then h * 0.42 + d / 2 else w / 2 + d / 2 - 0.02)
			local tag = if side < 0 then "L" else "R"
			local podLen = len * 0.62
			local zc = midZ - len * 0.12
			cylZ(`Pod{tag}`, podLen, d, CFrame.new(x, podY, zc), r.accent, Mat.Metal)
			cylZ(`PodGlow{tag}`, 0.06, d * 0.7, CFrame.new(x, podY, zc - podLen / 2 - 0.02), r.glow, Mat.Neon)
		end
	end

	-- the sight rides on the front end of the top canister, or on the front half of an orb; a plain
	-- body (the Pocket Heater) has a small rear sight instead, a low dull notch at the back of the
	-- slide (a glowing pill on the front third read as a lamp, owner 2026-12-04; two tall posts apart
	-- read as loose blocks)
	if r.sight and r.tanks ~= 1 and not orb then
		for side = -1, 1, 2 do
			add(
				`RearSight{if side < 0 then "L" else "R"}`,
				Vector3.new(0.05, 0.05, 0.05),
				CFrame.new(side * 0.04, bodyY + h / 2 + 0.02, backZ - 0.06),
				r.accent,
				Mat.SmoothPlastic
			)
		end
	elseif r.sight then
		local sz, sy
		if r.tanks == 1 then
			sz = tankZ - tankLen / 2 + 0.17
			sy = tankY + tankD / 2 - 0.02
		else
			sz = midZ - len * 0.3
			-- an orb's top curves away under the base
			sy = bodyY + math.sqrt(math.max((h / 2) ^ 2 - (len * 0.3) ^ 2, 0)) - 0.03
		end
		add("SightBase", Vector3.new(0.1, 0.1, 0.32), CFrame.new(0, sy + 0.02, sz), r.accent, Mat.Metal)
		-- a tinted glass lens, not Neon: a glowing lens read as a lamp (owner 2026-12-04, tier 1)
		cylZ("SightLens", 0.2, 0.12, CFrame.new(0, sy + 0.12, sz), r.glow, Mat.Glass)
	end

	-- a short, low butt cap (a long stock reached back into the player's cheek, HTR-01 judge 2)
	if r.stock then
		local sl = 0.2
		add(
			"Stock",
			Vector3.new(w * 0.5, h * 0.6, sl),
			CFrame.new(0, bodyY - h * 0.12, backZ + sl / 2 - 0.02),
			r.accent,
			Mat.Metal
		)
		add(
			"ButtPad",
			Vector3.new(w * 0.56, h * 0.7, 0.06),
			CFrame.new(0, bodyY - h * 0.12, backZ + sl),
			r.trim,
			Mat.SmoothPlastic
		)
	end

	-- the handle, in three pieces of the body's colour (a glass orb's in its metal accent) so slide,
	-- handle and end read as one object (GRIP, FINGERS, STUB)
	local grip = HeaterModels.GRIP
	local rake = math.rad(grip.rake)
	local cosR, sinR = math.cos(rake), math.sin(rake)
	local function gripFront(y: number): number -- the raked front face's z at height y
		return grip.front - y * math.tan(rake)
	end
	local tilt = CFrame.Angles(-rake, 0, 0) -- the top leans forward
	local gripColor = if orb then r.accent else r.color
	local gripMat = if orb or r.material == Mat.Glass then Mat.Metal else r.material
	local gx, gw = (grip.left + grip.right) / 2, grip.right - grip.left
	-- a raked piece `depth` deep, its axis from height y0 up to y1; `back` lays its back face on the
	-- handle's back face, else its front face on the handle's front face
	local function raked(name: string, depth: number, y0: number, y1: number, back: boolean): Part
		local yc = (y0 + y1) / 2
		local zc = gripFront(yc) + (if back then grip.depth - depth / 2 else depth / 2) / cosR
		return add(name, Vector3.new(gw, (y1 - y0) / cosR, depth), CFrame.new(gx, yc, zc) * tilt, gripColor, gripMat)
	end
	-- the back strap: from inside the hand up into the frame, between the thumb web and the index finger
	raked("GripStrap", grip.strapDepth, grip.strapBottom, grip.top, true)
	-- the panel through the fist: straight, so from the palm side it shows as an even strip between the
	-- fingertips and the palm
	add(
		"Grip",
		Vector3.new(grip.panelRight - grip.left, grip.top - grip.panelBottom, grip.panelBack - grip.panelFront),
		CFrame.new(
			(grip.left + grip.panelRight) / 2,
			(grip.top + grip.panelBottom) / 2,
			(grip.panelFront + grip.panelBack) / 2
		),
		gripColor,
		gripMat
	)
	-- the end under the fist, and a butt plate hanging under its end face, square to it (a plate over
	-- the end face touched the palm heel at its back corner)
	local lowY = grip.toe + sinR * grip.depth / 2 -- the end face's centre
	raked("GripEnd", grip.depth, lowY, grip.endTop, false)
	local plate = 0.035
	add(
		"GripBase",
		Vector3.new(gw + 0.02, plate, grip.depth + 0.02),
		CFrame.new(gx, lowY, gripFront(lowY) + grip.depth / 2 / cosR) * tilt * CFrame.new(0, -plate / 2, 0),
		r.accent,
		Mat.SmoothPlastic
	)

	if r.guard then
		-- a closed trigger guard hanging from the frame in front of the knuckles, in the frame's colour so
		-- it reads as one moulded piece with it: a square ring (front post, bar, back post) with a thin
		-- dark trigger at its back, the front of the opening clear (a thin dark L that ended at the
		-- knuckles read as loose, a bar into the fingers as an open bracket, a chamfer as a zigzag, and a
		-- loop under the fist as a broken bracket)
		local gy, gz, gb, gt = guard.y, guard.z, guard.back, guard.t
		local box = r.body == "box"
		local gColor = if box then r.color else r.accent
		local gMat = if box then r.material else Mat.Metal
		local postTop = fy + 0.02
		local postLow = gy - gt / 2
		add(
			"GuardPost",
			Vector3.new(gt, postTop - postLow, gt),
			CFrame.new(0, (postTop + postLow) / 2, gz),
			gColor,
			gMat
		)
		add("Guard", Vector3.new(gt, gt, gb - gz), CFrame.new(0, gy, (gz + gb) / 2), gColor, gMat)
		add(
			"GuardBack",
			Vector3.new(gt, postTop - postLow, gt),
			CFrame.new(0, (postTop + postLow) / 2, gb),
			gColor,
			gMat
		)
		add(
			"Trigger",
			Vector3.new(0.04, 0.12, 0.035),
			CFrame.new(0, fy - 0.06, gb - gt / 2 - 0.04) * CFrame.Angles(math.rad(12), 0, 0),
			r.accent,
			Mat.Metal
		)
	end

	-- the tier's signature piece
	if r.crest == "dial" then
		local top = bodyY + h / 2
		cylY("Dial", 0.06, 0.2, CFrame.new(0, top + 0.03, midZ - len * 0.1), r.trim, Mat.SmoothPlastic)
		add("Needle", Vector3.new(0.03, 0.03, 0.08), CFrame.new(0, top + 0.07, midZ - len * 0.12), r.glow, Mat.Neon)
	elseif r.crest == "stack" then
		-- a short, stout chimney with a glowing throat over the front half of the furnace (a tall one
		-- further back read as a stalk out of the player's head, HTR-01 judges 1 and 2)
		local sh = h * 0.34
		local sz = midZ - len * 0.2
		local top = bodyY + h / 2
		cylY("Stack", sh + 0.04, 0.32, CFrame.new(0, top + sh / 2 - 0.02, sz), r.accent, Mat.Metal)
		cylY("StackCap", 0.08, 0.42, CFrame.new(0, top + sh, sz), r.trim, Mat.Metal)
		cylY("StackGlow", 0.04, 0.26, CFrame.new(0, top + sh + 0.05, sz), r.glow, Mat.Neon)
	elseif r.crest == "tail" then
		-- comet streamers: glowing strips over the upper half of the body running back from the nozzle,
		-- the side ones longest, a short blaze on top in front of the canister (a tail trailing behind
		-- the grip read as ear-muffs on the player, HTR-01 judge 2)
		local n = r.crestCount
		for i = 1, n do
			local k = i - (n + 1) / 2
			local a = math.rad(90 + 40 * k)
			local sl = len * (if k == 0 then 0.14 else 0.5 + 0.16 * math.abs(k))
			local rr = h / 2 + 0.015
			add(
				`Tail{i}`,
				Vector3.new(0.07, 0.07, sl),
				CFrame.new(math.cos(a) * rr, bodyY + math.sin(a) * rr, frontZ + 0.04 + sl / 2),
				r.glow,
				Mat.Neon
			)
		end
	elseif r.crest == "burst" then
		-- a nova star collar all round the front of the body, long and short points swept forward (a fan
		-- over the back cap read as spikes out of the player's head, HTR-01 judges 1 and 2)
		for i = 1, r.crestCount do
			local a = math.rad(360 * (i - 1) / r.crestCount + 90) -- a long point straight up
			local sl = if i % 2 == 1 then h * 0.5 else h * 0.32
			add(
				`Burst{i}`,
				Vector3.new(0.08, sl, 0.08),
				CFrame.new(0, bodyY, frontZ + 0.1)
					* CFrame.Angles(0, 0, a)
					* CFrame.new(0, h / 2 - 0.06, 0)
					* CFrame.Angles(math.rad(-25), 0, 0)
					* CFrame.new(0, sl / 2, 0),
				r.trim,
				Mat.Neon
			)
		end
	elseif r.crest == "panels" then
		-- a solar panel flush on each flank of the front half: a dark glass cell bank in a gold frame
		-- with two glowing cell lines (wings standing off the body read as a board in front of the
		-- player's face, HTR-01 judges 1 and 2)
		local pl = len * 0.42
		local ph = h * 0.56
		local pz = midZ - len * 0.22
		for side = -1, 1, 2 do
			local tag = if side < 0 then "L" else "R"
			local x = side * w / 2
			add(
				`Frame{tag}`,
				Vector3.new(0.04, ph + 0.08, pl + 0.08),
				CFrame.new(x + side * 0.01, bodyY, pz),
				r.accent,
				Mat.Metal
			)
			add(`Panel{tag}`, Vector3.new(0.04, ph, pl), CFrame.new(x + side * 0.03, bodyY, pz), r.trim, Mat.Glass)
			for j = 1, 2 do
				add(
					`PanelGlow{tag}{j}`,
					Vector3.new(0.03, 0.04, pl * 0.92),
					CFrame.new(x + side * 0.055, bodyY + (if j == 1 then ph * 0.2 else -ph * 0.2), pz),
					r.glow,
					Mat.Neon
				)
			end
		end
		-- no power cell under the body: a block hanging below the gun read as a table leg ("looks
		-- broken", HTR-01 judge 3)
	elseif r.crest == "orbit" then
		-- two orbits of glowing segments hugging the engine orb, crossing in an X (rolled 30 degrees
		-- each way) and tipped only slightly up at the back, staying under the collar's top (orbits
		-- passing high over the back read as a visor on the player's head, HTR-01 judge 2; orbits whose
		-- back halves ran low hung glowing segments over the fingers and through the mount, tier review
		-- 2026-12-04)
		local radius = len * 0.55
		local k = r.crestCount
		local seg = 2 * radius * math.sin(math.pi / k) * 1.02
		local planes = { CFrame.Angles(math.rad(-10), 0, math.rad(-30)), CFrame.Angles(math.rad(-10), 0, math.rad(30)) }
		for j, plane in planes do
			for i = 1, k do
				local a = 2 * math.pi * (i - 1) / k
				add(
					`Orbit{j}_{i}`,
					Vector3.new(0.07, 0.07, seg),
					mid * plane * CFrame.Angles(0, a, 0) * CFrame.new(radius, 0, 0),
					if (i + j) % 2 == 0 then r.glow else r.core,
					Mat.Neon
				)
			end
		end
	elseif r.crest == "sun" then
		-- a rayed sun seated on a short gold mount over the front half of the cannon, framed by an
		-- upright sun wheel (a sun high on a thin post read as a loose sign, and one further back with
		-- a flat ring as a halo on the player's head, HTR-01 judges 1 and 2)
		local sr = h * 0.32
		local gap = 0.06
		local top = bodyY + h / 2
		local sun = CFrame.new(0, top + sr + gap, midZ - len * 0.18)
		cylY("SunPost", gap + 0.24, 0.3, CFrame.new(0, top + gap / 2, sun.Position.Z), r.accent, Mat.Metal)
		ball("Sun", sr * 2, sun, r.glow, Mat.Neon)
		for i, dir in RAYS do
			local u = dir.Unit
			local rl = if i % 2 == 1 then sr * 0.95 else sr * 0.6
			local from = sun.Position + u * (sr * 0.85)
			add(
				`Ray{i}`,
				Vector3.new(0.07, 0.07, rl),
				CFrame.lookAt(from + u * (rl / 2), from + u * rl),
				r.trim,
				Mat.Neon
			)
		end
		local hr = sr * 1.45
		local k = 10
		local seg = 2 * hr * math.sin(math.pi / k) * 1.02
		for i = 1, k do
			local a = 2 * math.pi * (i - 1) / k
			add(
				`Halo{i}`,
				Vector3.new(0.06, 0.06, seg),
				sun * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, a, 0) * CFrame.new(hr, 0, 0),
				r.accent,
				Mat.Metal
			)
		end
	end

	for _, p in parts do
		if anchored then
			p.Anchored = true
		else
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = p
			weld.Parent = p
		end
	end
	handle.Anchored = anchored == true
	container:SetAttribute("HeaterTier", t)
	container:SetAttribute("HeaterId", r.id)
	container:SetAttribute("HeaterName", heater.name)
	container:SetAttribute("BeamColor", r.glow)
	container:SetAttribute("BeamCore", r.core)
	return handle
end

return HeaterModels
