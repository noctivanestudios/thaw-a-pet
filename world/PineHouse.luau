--!strict
-- The Pine Gorge house (owner 2026-12-08: "if we make houses, then at a normal scale", the cabin beside
-- the timber gate was a doll-house; 2026-12-09: "the house at normal scale ... the one in Japanese
-- style"). A walk-in Japanese mountain house at player scale, built of square forms only (owner
-- 2026-12-08: no balls, circles or ovals in world models):
--   outside  a grey stone plinth; white plaster walls in a dark timber frame (corner posts, door jambs,
--            a head beam round the house at door-head height, dark boards along the foot of the walls);
--            a sliding door standing open with a short indigo curtain over the doorway; three paper
--            (shoji) windows at eye height; a gable roof of red clay tiles (the gate's) with a dark ridge,
--            raised ridge ends and a small smoke gable over the hearth; a lower pent roof on three posts
--            over a timber veranda across the front; a step stone at the door; a stack of split logs
--            against the right wall under the eaves.
--   inside   a wooden floor with two tatami mats, a square sunken hearth (irori) with glowing coals and
--            an iron kettle hanging from a tie beam, three floor cushions round it, a staircase chest, a
--            display alcove (a board, a hanging scroll with an ink mountain, a vase with a pine sprig),
--            a paper floor lantern, a low tea table with a teapot and two cups; open up to the roof.
-- Player scale (R15 avatar about 5.2 studs, LogicLint 5.5): the doorway 4.4 wide and 8.0 tall over the
-- floor (1.5 avatars), the walls 11.2 over the floor, the eaves 10.0 over it (the pent roof's 7.3 over
-- the veranda), the windows' middle 5.5 over the floor. The house frame H: origin the middle of the
-- footprint on the ground, +Z out of the door wall, +X to the right seen from the front.

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)

local PineHouse = {}

local M = Enum.Material
local hex = Color3.fromHex
local shadeOf = Props.shade

-- measures (studs, in H); World.spec and tools/sim/houses_probe.luau read them
PineHouse.HALF_W = 9 -- the walls' outer faces: x = +-9
PineHouse.HALF_D = 6.5 -- z = +-6.5
PineHouse.WALL = 0.8
PineHouse.FLOOR_TOP = 1.2
PineHouse.WALL_TOP = 12.4
PineHouse.DOOR = { x0 = -5.4, x1 = -1.0, top = 9.2 } -- the opening between the jambs, over FLOOR_TOP
PineHouse.PITCH = math.rad(30)
PineHouse.EAVE = 2.0 -- the main roof's overhang front and back (and at the gables)
PineHouse.VERANDA = 10.2 -- the veranda's front edge (z)
PineHouse.FOOT = { x = 11.9, zFront = 11.9 } -- half extents of everything (x: the log stack; z: the step stone)
PineHouse.HEARTH = Vector3.new(2.0, 0, -0.6) -- the irori's middle (the smoke gable stands over it)

local PLASTER = hex("#EEE6D4")
local TIMBER = hex("#3E2B1F")
local BOARD = hex("#4A3426")
local FLOORWOOD = hex("#7A5A3E")
local STONE = hex("#6F757D")
local TILE = hex("#8A3E2E")
local RIDGE = hex("#4A4C52")
local SHOJI = hex("#FFE6B0")
local PAINT = M.SmoothPlastic

-- a block by its extents in the frame `H`
local function box(
	parent: Instance,
	name: string,
	H: CFrame,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3,
	mat: Enum.Material?
): Part
	return Kit.part(
		parent,
		name,
		Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		H * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color,
		{ material = mat or PAINT }
	)
end

-- a roof plane x0..x1 wide whose underside runs from (zA, yA) up to (zB, yB), `t` thick
local function plane(
	parent: Instance,
	name: string,
	H: CFrame,
	x0: number,
	x1: number,
	zA: number,
	yA: number,
	zB: number,
	yB: number,
	t: number,
	color: Color3,
	mat: Enum.Material?
): Part
	local x = (x0 + x1) / 2
	local a, b = Vector3.new(x, yA, zA), Vector3.new(x, yB, zB)
	return Kit.part(
		parent,
		name,
		Vector3.new(x1 - x0, t, (b - a).Magnitude),
		H * CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, t / 2, 0),
		color,
		{ material = mat or PAINT }
	)
end

-- interior furniture: `PropKind`, `Indoor` (no frost cap, Scenery.frostCaps), the pivot on its floor
local function prop(m: Model, kind: string, cf: CFrame, outdoor: boolean?): Model
	m:SetAttribute("PropKind", kind)
	if not outdoor then
		m:SetAttribute("Indoor", true)
	end
	m.WorldPivot = cf
	return m
end

local function warmLight(part: BasePart, range: number, brightness: number, color: Color3)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
end

local function noCollide(...: BasePart)
	for _, p in { ... } do
		p.CanCollide = false
	end
end

-- A paper window through a wall: a dark frame block through the wall's thickness, a glowing paper panel
-- on each face and a lattice over it (three panes outside, four inside). `axis` "z": in a front/back
-- wall (the window spans x0..x1 at the wall plane z = c); "x": in a side wall (spans z0..z1 at x = c).
-- `out`: +1 / -1, the outside of the wall along that axis.
local function window(
	house: Instance,
	H: CFrame,
	name: string,
	axis: string,
	c: number,
	a0: number,
	a1: number,
	out: number
)
	local y0, y1 = 4.8, 8.6
	local half = PineHouse.WALL / 2 + 0.1 -- the frame stands 0.1 proud of both faces
	local function slab(
		n: string,
		u0: number,
		u1: number,
		v0: number,
		v1: number,
		w0: number,
		w1: number,
		col: Color3,
		mat: Enum.Material?
	)
		-- u along the wall, v up, w across it (outwards = +out)
		local lo, hi = c + out * w0, c + out * w1
		local d0, d1 = math.min(lo, hi), math.max(lo, hi)
		if axis == "z" then
			return box(house, n, H, u0, u1, v0, v1, d0, d1, col, mat)
		end
		return box(house, n, H, d0, d1, v0, v1, u0, u1, col, mat)
	end
	slab(`{name}Frame`, a0, a1, y0, y1, -half, half, TIMBER)
	local p0, p1, q0, q1 = a0 + 0.25, a1 - 0.25, y0 + 0.25, y1 - 0.25
	slab(`{name}PaperOut`, p0, p1, q0, q1, half, half + 0.1, SHOJI, M.Neon)
	slab(`{name}PaperIn`, p0, p1, q0, q1, -half - 0.1, -half, SHOJI, M.Neon)
	-- lattice: the uprights flush on the paper, the crossbar a step further out and set into them (its
	-- back face inside the uprights, 0.04 off the paper between them: no coplanar crossings)
	local third = (p1 - p0) / 3
	for k = 1, 2 do
		local u = p0 + third * k
		slab(`{name}BarOut{k}`, u - 0.07, u + 0.07, q0, q1, half + 0.1, half + 0.18, TIMBER)
	end
	local mid = (q0 + q1) / 2
	slab(`{name}RailOut`, p0, p1, mid - 0.07, mid + 0.07, half + 0.14, half + 0.26, TIMBER)
	local um = (p0 + p1) / 2
	slab(`{name}BarIn`, um - 0.07, um + 0.07, q0, q1, -half - 0.18, -half - 0.1, TIMBER)
	slab(`{name}RailIn`, p0, p1, mid - 0.07, mid + 0.07, -half - 0.26, -half - 0.14, TIMBER)
end

-- The house's shell (model "House", Architectural) in `parent`; its furniture as separate props in
-- `parent`. Returns the house model and the smoke gable's body (for the hearth's smoke).
function PineHouse.build(parent: Instance, H: CFrame): (Model, BasePart)
	local house = Kit.model(parent, "House")
	house:SetAttribute("Architectural", "Japanese mountain house")
	local W, D, T = PineHouse.HALF_W, PineHouse.HALF_D, PineHouse.WALL
	local F, TOP = PineHouse.FLOOR_TOP, PineHouse.WALL_TOP
	local iw, id = W - T, D - T -- the inner faces: x = +-8.2, z = +-5.7
	local dx0, dx1, dTop = PineHouse.DOOR.x0, PineHouse.DOOR.x1, PineHouse.DOOR.top

	-- footing, floor, veranda, step ------------------------------------------------------------------
	-- Studio review 2026-12-09 (V06): the veranda's side (0.6 out), the plinth's (0.4) and the floor's (0)
	-- were three planes, so the deck's edge stood proud and stepped against the sill at the corner. Now
	-- the floor runs out over the plinth as a sill 0.4 wide and the veranda lies on the same lines: one
	-- side plane from the ground to the deck, one top
	box(house, "Plinth", H, -W - 0.4, W + 0.4, 0, 0.9, -D - 0.4, D + 0.4, STONE, M.Rock)
	box(house, "Floor", H, -W - 0.4, W + 0.4, 0.9, F, -D - 0.4, D, FLOORWOOD, M.WoodPlanks)
	local vz = PineHouse.VERANDA
	box(house, "Veranda", H, -W - 0.4, W + 0.4, 0.9, F, D, vz, FLOORWOOD, M.WoodPlanks)
	box(house, "VerandaSkirt", H, -W - 0.4, W + 0.4, 0, 0.9, vz - 0.4, vz - 0.1, BOARD)
	box(house, "VerandaSkirtL", H, -W - 0.4, -W - 0.1, 0, 0.9, D + 0.4, vz - 0.4, BOARD)
	box(house, "VerandaSkirtR", H, W + 0.1, W + 0.4, 0, 0.9, D + 0.4, vz - 0.4, BOARD)
	local doorMid = (dx0 + dx1) / 2
	box(house, "StepStone", H, doorMid - 1.4, doorMid + 1.4, 0, 0.6, vz + 0.1, vz + 1.7, STONE, M.Rock)
	-- two tatami mats on the left of the room (the tea corner); thin enough to walk over
	box(house, "Tatami1", H, -iw + 0.1, -5.15, F, F + 0.12, -3.8, 2.2, hex("#CDBF86"))
	box(house, "Tatami2", H, -5.05, -2.1, F, F + 0.12, -3.8, 2.2, hex("#C8BA80"))

	-- the timber frame: corner posts, the door jambs, the alcove post in the back wall -----------------
	for i, c in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		local x0 = if c.X < 0 then -W - 0.1 else W - 0.9
		local z0 = if c.Y < 0 then -D - 0.1 else D - 0.9
		box(house, `Post{i}`, H, x0, x0 + 1.0, F, TOP, z0, z0 + 1.0, TIMBER)
	end
	box(house, "DoorJambL", H, dx0 - 0.8, dx0, F, TOP, D - 0.9, D + 0.1, TIMBER)
	box(house, "DoorJambR", H, dx1, dx1 + 0.8, F, TOP, D - 0.9, D + 0.1, TIMBER)
	-- (its top 0.1 under the wall's, so the two tops are not one face)
	box(house, "BackPost", H, -3.7, -2.7, F, TOP - 0.1, -D - 0.1, -D + 0.9, TIMBER)

	-- plaster walls between the posts; the door's opening; the windows pierce the walls -----------------
	local fx0, fx1 = -W + 0.9, W - 0.9 -- the front and back walls run between the corner posts
	box(house, "FrontWallL", H, fx0, dx0 - 0.8, F, TOP, id, D, PLASTER)
	box(house, "OverDoorWall", H, dx0, dx1, dTop, TOP, id, D, PLASTER)
	box(house, "FrontWallR", H, dx1 + 0.8, fx1, F, TOP, id, D, PLASTER)
	box(house, "BackWall", H, fx0, fx1, F, TOP, -D, -id, PLASTER)
	box(house, "SideWallL", H, -W, -iw, F, TOP, -D + 0.9, D - 0.9, PLASTER)
	box(house, "SideWallR", H, iw, W, F, TOP, -D + 0.9, D - 0.9, PLASTER)
	window(house, H, "WinF", "z", D - T / 2, 3.6, 7.4, 1)
	window(house, H, "WinL", "x", -W + T / 2, -2.6, 1.0, -1)
	window(house, H, "WinR", "x", W - T / 2, -1.0, 2.6, 1)

	-- the head beam round the house at door-head height (over the doorway it is the door's head), and
	-- dark boards along the foot of the walls; both stand proud of the posts
	box(house, "DoorHead", H, -W - 0.35, W + 0.35, dTop, dTop + 0.65, D, D + 0.3, TIMBER)
	box(house, "HeadBack", H, -W - 0.35, W + 0.35, dTop, dTop + 0.65, -D - 0.3, -D, TIMBER)
	box(house, "HeadL", H, -W - 0.3, -W, dTop, dTop + 0.65, -D, D, TIMBER)
	box(house, "HeadR", H, W, W + 0.3, dTop, dTop + 0.65, -D, D, TIMBER)
	local kTop = 4.0
	box(house, "BoardsFL", H, fx0, dx0 - 0.8, F, kTop, D, D + 0.2, BOARD)
	box(house, "BoardsFR", H, dx1 + 0.8, fx1, F, kTop, D, D + 0.2, BOARD)
	box(house, "BoardsB", H, fx0, fx1, F, kTop, -D - 0.2, -D, BOARD)
	box(house, "BoardsL", H, -W - 0.2, -W, F, kTop, -D + 0.9, D - 0.9, BOARD)
	box(house, "BoardsR", H, W, W + 0.2, F, kTop, -D + 0.9, D - 0.9, BOARD)

	-- the sliding door, slid open to the right in front of the wall, and the curtain over the doorway
	box(house, "DoorLeaf", H, dx1 + 0.1, dx1 + 0.1 + 4.4, F, dTop, D + 0.3, D + 0.55, hex("#7A5636"))
	for k, y in { 3.0, 5.6, 8.0 } do
		box(house, `DoorLeafRail{k}`, H, dx1 + 0.3, dx1 + 4.3, y, y + 0.22, D + 0.55, D + 0.65, TIMBER)
	end
	local noren = hex("#2E3F6E")
	local half = (dx1 - dx0) / 2
	for k, s in { -1, 1 } do
		local n = box(
			house,
			`Noren{k}`,
			H,
			doorMid + (if s < 0 then -half + 0.1 else 0.05),
			doorMid + (if s < 0 then -0.05 else half - 0.1),
			dTop - 1.6,
			dTop + 0.2,
			D + 0.32,
			D + 0.38,
			noren
		)
		n.CanCollide = false
		n.CanQuery = false
	end

	-- the inside: open up to the roof, two tie beams (the hearth's kettle hangs from one) and a ridge beam
	local hx = PineHouse.HEARTH.X
	box(house, "TieBeam1", H, hx - 0.35, hx + 0.35, TOP - 0.7, TOP, -id, id, TIMBER)
	box(house, "TieBeam2", H, -5.0, -4.3, TOP - 0.7, TOP, -id, id, TIMBER)
	local tan = math.tan(PineHouse.PITCH)
	local ridgeY = TOP + D * tan -- the roof's underside over the middle
	box(house, "RidgeBeam", H, -iw, iw, ridgeY - 0.95, ridgeY - 0.35 * tan, -0.35, 0.35, TIMBER)

	-- gables: plaster triangles over the side walls, their slopes on the roof's underside
	for e = -1, 1, 2 do
		for s = -1, 1, 2 do
			local g = Kit.wedge(
				house,
				`Gable{if e < 0 then "L" else "R"}{if s < 0 then "B" else "F"}`,
				Vector3.new(T, ridgeY - TOP, D),
				H
					* CFrame.fromMatrix(
						Vector3.new(e * (W - T / 2), TOP + (ridgeY - TOP) / 2, s * D / 2),
						Vector3.new(-s, 0, 0),
						Vector3.new(0, 1, 0)
					),
				PLASTER
			)
			g.Material = PAINT
		end
	end

	-- the main roof: two planes of clay tiles meeting over the middle, a dark ridge with raised ends ----
	local over = PineHouse.EAVE
	local rx = W + 2.0 -- the planes run 2 studs past the gables
	local eaveY = TOP - over * tan
	for s = -1, 1, 2 do
		plane(
			house,
			`Roof{if s < 0 then "Back" else "Front"}`,
			H,
			-rx,
			rx,
			s * (D + over),
			eaveY,
			0,
			ridgeY,
			0.6,
			TILE,
			M.ClayRoofTiles
		)
	end
	local topAt = function(z: number): number -- the planes' upper face
		return ridgeY - math.abs(z) * tan + 0.6 / math.cos(PineHouse.PITCH)
	end
	local capY = topAt(0.8)
	box(house, "RoofRidge", H, -rx + 0.6, rx - 0.6, capY, capY + 0.92, -0.8, 0.8, RIDGE)
	for k, s in { -1, 1 } do
		local x0 = if s < 0 then -rx - 0.3 else rx - 0.6
		box(house, `RidgeEnd{k}`, H, x0, x0 + 0.9, capY - 0.25, capY + 1.55, -0.9, 0.9, RIDGE)
	end
	-- the smoke gable over the hearth: a dark louvre box on the ridge under its own small gable roof
	local vx0, vx1 = hx - 3.6, hx + 3.6
	local vTop = capY + 0.92
	local vEave = vTop + 1.05
	local vent = box(house, "VentBody", H, vx0 + 0.4, vx1 - 0.4, vTop, vEave + 0.7 * tan, -0.8, 0.8, TIMBER)
	local vRidge = vEave + 1.5 * tan
	for s = -1, 1, 2 do
		plane(
			house,
			`RoofVent{if s < 0 then "B" else "F"}`,
			H,
			vx0,
			vx1,
			s * 1.5,
			vEave,
			0,
			vRidge,
			0.35,
			TILE,
			M.ClayRoofTiles
		)
	end
	local vCap = vRidge - 0.35 * tan + 0.35 / math.cos(PineHouse.PITCH)
	box(house, "VentRidge", H, vx0 + 0.2, vx1 - 0.2, vCap, vCap + 0.35, -0.35, 0.35, RIDGE)

	-- the pent roof over the veranda, on a beam and three posts (regular: architecture)
	local pentIn, pentOut = 9.9, 9.9 - (vz + 0.2 - D) * math.tan(math.rad(20))
	plane(house, "RoofPent", H, -W - 0.6, W + 0.6, vz + 0.2, pentOut, D, pentIn, 0.45, TILE, M.ClayRoofTiles)
	local beamTop = pentIn - (vz - 0.35 - D) * math.tan(math.rad(20)) - 0.05
	box(house, "PentBeam", H, -W - 0.4, W + 0.4, beamTop - 0.8, beamTop, vz - 1.05, vz - 0.35, TIMBER)
	for k, x in { -W + 0.05, 1.4, W - 0.05 } do
		box(house, `PentPost{k}`, H, x - 0.35, x + 0.35, F, beamTop - 0.8, vz - 1.05, vz - 0.35, TIMBER)
	end

	house.WorldPivot = H

	-- furniture (props in `parent`) ------------------------------------------------------------------
	local function at(x: number, z: number, yaw: number?): CFrame
		return H * CFrame.new(x, F, z) * CFrame.Angles(0, yaw or 0, 0)
	end
	-- the hearth: a square frame on the floor, ash, glowing coals and a charred log, and the kettle on a
	-- hook from the tie beam over it (the hook and kettle hang from the house's beam, so they are part of
	-- the house's model; they do not collide: nobody walks into the fire)
	do
		local m = Kit.model(parent, "Irori")
		local hz = PineHouse.HEARTH.Z
		local function b(
			n: string,
			x0: number,
			x1: number,
			y0: number,
			y1: number,
			z0: number,
			z1: number,
			c: Color3,
			mat: Enum.Material?
		)
			return box(m, n, H, hx + x0, hx + x1, F + y0, F + y1, hz + z0, hz + z1, c, mat)
		end
		local frame = hex("#4A3020")
		b("FrameN", -1.9, 1.9, 0, 0.3, -1.9, -1.4, frame)
		b("FrameS", -1.9, 1.9, 0, 0.3, 1.4, 1.9, frame)
		b("FrameW", -1.9, -1.4, 0, 0.3, -1.4, 1.4, frame)
		b("FrameE", 1.4, 1.9, 0, 0.3, -1.4, 1.4, frame)
		b("Ash", -1.4, 1.4, 0, 0.12, -1.4, 1.4, hex("#9A948C"))
		local coals = b("Coals", -0.5, 0.5, 0.12, 0.32, -0.5, 0.5, hex("#FF7A2E"), M.Neon)
		warmLight(coals, 16, 1.3, hex("#FF9A4A"))
		b("Log", -1.1, 0.2, 0.12, 0.42, 0.25, 0.55, hex("#2A2220"))
		local function hang(
			n: string,
			x0: number,
			x1: number,
			y0: number,
			y1: number,
			z0: number,
			z1: number,
			c: Color3
		)
			return box(house, n, H, hx + x0, hx + x1, F + y0, F + y1, hz + z0, hz + z1, c)
		end
		local hook = hang("Hook", -0.11, 0.11, 3.35, TOP - 0.7 - F, -0.11, 0.11, hex("#8A6A3A"))
		local lever = hang("HookLever", -0.6, 0.6, 5.2, 5.6, -0.15, 0.15, hex("#6A4A2A"))
		local iron = hex("#34363E")
		local kettle = hang("Kettle", -0.6, 0.6, 2.2, 3.2, -0.6, 0.6, iron)
		local lid = hang("KettleLid", -0.3, 0.3, 3.2, 3.35, -0.3, 0.3, shadeOf(iron, 1.25))
		local spout = hang("KettleSpout", 0.6, 1.1, 2.75, 3.0, -0.12, 0.12, iron)
		noCollide(hook, lever, kettle, lid, spout)
		prop(m, "Irori", at(hx, hz))
	end
	-- three floor cushions round the hearth, each turned a little its own way
	do
		local m = Kit.model(parent, "Cushions")
		for k, c in
			{
				{ x = hx - 2.9, z = -0.6, yaw = 0.12, col = hex("#3A4E7A") },
				{ x = hx + 0.1, z = 2.4, yaw = -0.08, col = hex("#8A3A3A") },
				{ x = hx + 3.1, z = -0.4, yaw = 0.25, col = hex("#B08A3A") },
			}
		do
			local cf = at(c.x, c.z, c.yaw)
			Props.block(m, `Cushion{k}`, cf, Vector3.new(1.8, 0.3, 1.8), 0, 0, 0, 0, c.col)
			Props.block(m, `Tuft{k}`, cf, Vector3.new(0.3, 0.08, 0.3), 0, 0.3, 0, 0, shadeOf(c.col, 0.6))
		end
		prop(m, "Zabuton", at(hx, 0.4))
	end
	-- a staircase chest (three boxes stepping up to the right) against the back wall
	do
		local m = Kit.model(parent, "StepChest")
		local wood = hex("#6A4428")
		local z0, z1 = -id + 0.1, -id + 1.9
		for k, s in { { 3.4, 5.0, 1.6 }, { 5.0, 6.5, 3.2 }, { 6.5, iw - 0.2, 4.8 } } do
			box(m, `Box{k}`, H, s[1], s[2], F, F + s[3], z0, z1, if k == 2 then shadeOf(wood, 0.92) else wood)
			local mid = F + s[3] - 0.8
			box(m, `Drawer{k}`, H, s[1] + 0.15, s[2] - 0.15, mid - 0.04, mid + 0.04, z1, z1 + 0.06, shadeOf(wood, 0.55))
			local cx = (s[1] + s[2]) / 2
			box(m, `Handle{k}`, H, cx - 0.25, cx + 0.25, mid - 0.45, mid - 0.3, z1, z1 + 0.12, hex("#2A2C32"))
		end
		prop(m, "StepChest", at(5.7, (z0 + z1) / 2))
	end
	-- the display alcove: a raised board, the alcove post on its corner and a lintel across its top, a
	-- hanging scroll on a cord from the lintel with an ink mountain (no lettering) and a square vase with
	-- a pine sprig; every piece holds on to the next, down to the board
	do
		local m = Kit.model(parent, "Tokonoma")
		local bz0, bz1 = -id + 0.1, -3.9
		box(m, "Board", H, -iw + 0.1, -3.8, F, F + 0.4, bz0, bz1, hex("#5A3A24"))
		local wz = -id -- the back wall's inner face
		box(m, "ScrollMount", H, -6.85, -5.25, 4.6, 9.4, wz, wz + 0.06, hex("#4E5A3A"))
		box(m, "ScrollPaper", H, -6.6, -5.5, 5.2, 8.8, wz + 0.06, wz + 0.1, hex("#EDE3C8"))
		-- each piece's faces 0.03+ from the paper's and each other's (CoplanarLint.EPS 0.025)
		box(m, "Ink1", H, -6.35, -5.75, 5.8, 6.4, wz + 0.09, wz + 0.14, hex("#3A3C40"))
		box(m, "Ink2", H, -6.2, -5.95, 6.4, 6.85, wz + 0.09, wz + 0.18, hex("#3A3C40"))
		box(m, "RodTop", H, -7.0, -5.1, 9.4, 9.6, wz, wz + 0.2, TIMBER)
		box(m, "RodBottom", H, -7.0, -5.1, 4.4, 4.6, wz, wz + 0.2, TIMBER)
		box(m, "Cord", H, -6.1, -6.0, 9.6, 10.4, wz + 0.05, wz + 0.15, hex("#2A2620"))
		box(m, "Lintel", H, -iw, -3.8, 10.4, 10.9, wz + 0.02, bz1, TIMBER)
		box(m, "AlcovePost", H, -4.15, -3.8, F + 0.4, 10.4, bz1 - 0.35, bz1, TIMBER)
		box(m, "Vase", H, -4.9, -4.4, F + 0.4, F + 1.3, -5.0, -4.5, hex("#8AA08A"))
		box(m, "Sprig", H, -4.75, -4.55, F + 1.3, F + 2.1, -4.85, -4.65, hex("#5A3E26"))
		box(m, "Needles", H, -5.1, -4.3, F + 1.9, F + 2.3, -5.05, -4.45, hex("#3F6A4A"))
		prop(m, "Tokonoma", at(-6.0, (bz0 + bz1) / 2))
	end
	-- a paper floor lantern in the front-left corner
	do
		local m = Kit.model(parent, "Andon")
		local cx, cz = -7.3, 4.6
		box(m, "Base", H, cx - 0.55, cx + 0.55, F, F + 0.2, cz - 0.55, cz + 0.55, TIMBER)
		local paper =
			box(m, "Paper", H, cx - 0.4, cx + 0.4, F + 0.2, F + 2.4, cz - 0.4, cz + 0.4, hex("#FFE2A8"), M.Neon)
		warmLight(paper, 10, 0.9, hex("#FFD08A"))
		for k, c in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
			local x, z = cx + c.X * 0.4, cz + c.Y * 0.4
			box(m, `Corner{k}`, H, x - 0.07, x + 0.07, F + 0.2, F + 2.4, z - 0.07, z + 0.07, TIMBER)
		end
		box(m, "Top", H, cx - 0.55, cx + 0.55, F + 2.4, F + 2.55, cz - 0.55, cz + 0.55, TIMBER)
		prop(m, "Andon", at(cx, cz))
	end
	-- a low tea table on the tatami with a teapot and two cups
	do
		local m = Kit.model(parent, "Chabudai")
		local x0, x1, z0, z1 = -7.0, -4.2, -2.6, -0.2
		local mat = F + 0.12 -- on the tatami
		local top = mat + 1.0
		local wood = hex("#6E4A2E")
		box(m, "Top", H, x0, x1, top - 0.25, top, z0, z1, wood)
		for k, c in
			{
				Vector2.new(x0 + 0.2, z0 + 0.2),
				Vector2.new(x1 - 0.45, z0 + 0.2),
				Vector2.new(x0 + 0.2, z1 - 0.45),
				Vector2.new(x1 - 0.45, z1 - 0.45),
			}
		do
			box(m, `Leg{k}`, H, c.X, c.X + 0.25, mat, top - 0.25, c.Y, c.Y + 0.25, shadeOf(wood, 0.8))
		end
		local pot = hex("#4A5A6A")
		box(m, "Teapot", H, -5.9, -5.35, top, top + 0.45, -1.65, -1.1, pot)
		box(m, "TeapotLid", H, -5.75, -5.5, top + 0.45, top + 0.55, -1.5, -1.25, shadeOf(pot, 1.2))
		box(m, "TeapotSpout", H, -5.35, -5.1, top + 0.15, top + 0.3, -1.45, -1.3, pot)
		box(m, "Cup1", H, -6.5, -6.2, top, top + 0.25, -0.95, -0.65, hex("#E8E2D0"))
		box(m, "Cup2", H, -4.95, -4.65, top, top + 0.25, -2.15, -1.85, hex("#E8E2D0"))
		prop(m, "Chabudai", at((x0 + x1) / 2, (z0 + z1) / 2))
	end
	-- outside: split logs stacked square against the right wall, under the gable's overhang
	do
		local m = Kit.model(parent, "Woodpile")
		local bark = hex("#7A5233")
		local z0, z1 = -5.2, -1.6
		-- three, two and one logs (left edges, studs), each a little longer or shorter than its neighbours
		local rows: { { y: number, xs: { number } } } = {
			{ y = 0, xs = { 9.4, 10.25, 11.1 } },
			{ y = 0.8, xs = { 9.8, 10.65 } },
			{ y = 1.6, xs = { 10.2 } },
		}
		local n = 0
		for _, row in rows do
			for _, x in row.xs do
				n += 1
				local col = if n % 2 == 0 then bark else shadeOf(bark, 1.12)
				box(m, `Log{n}`, H, x, x + 0.8, row.y, row.y + 0.8, z0 + (n % 2) * 0.15, z1 - (n % 3) * 0.12, col)
			end
		end
		box(m, "StakeA", H, 11.95, 12.15, 0, 2.2, z0 + 0.1, z0 + 0.3, shadeOf(bark, 0.8))
		box(m, "StakeB", H, 11.95, 12.15, 0, 2.2, z1 - 0.3, z1 - 0.1, shadeOf(bark, 0.8))
		prop(m, "Woodpile", at(10.6, (z0 + z1) / 2) * CFrame.new(0, -F, 0), true)
	end
	return house, vent
end

return PineHouse
