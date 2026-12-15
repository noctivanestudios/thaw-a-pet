--!strict
-- One dominant landmark per biome (GAME_SPEC §7), so a gate shot names its biome even with the UI
-- hidden. Each builder returns its footprint radius; the biome keeps spawns, paths and dressing
-- outside it and keeps it clear of the walls. Regular architecture (terraces, stairs, colonnades,
-- fence rings, the Forge's rail track) sits in sub-models with an `Architectural` reason; everything else
-- around a landmark is placed irregularly and is checked by PlacementLint.

local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local LakeIce = require(script.Parent.LakeIce)
local Scenery = require(script.Parent.Scenery)
local Hallow = require(script.Parent.Hallow) -- spec rev 137: the Sanctuary is the heart of the bloom
local PineHouse = require(script.Parent.PineHouse) -- owner 2026-12-08/09: the Pine house at player scale
local Bounds = require(script.Parent.Bounds)
local Biomes = require(game:GetService("ReplicatedStorage").Shared.Config.Biomes)
local SunGateLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.SunGateLogic)
local HazardLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.HazardLogic)
local StepRows = require(game:GetService("ReplicatedStorage").Shared.Logic.StepRows)
local Ejecta = require(script.Parent.Ejecta) -- owner 2026-12-09: the crater's ejecta tones on its berm

local Landmarks = {}

type Biome = Biomes.Biome

local M = Enum.Material
local hex = Color3.fromHex
local shade = Props.shade

local function B(
	m: Instance,
	name: string,
	size: Vector3,
	p: Vector3,
	x: number,
	y: number,
	z: number,
	turn: number,
	color: Color3,
	mat: Enum.Material?
): Part
	return Props.block(m, name, CFrame.new(p), size, x, y, z, turn, color, mat)
end

local function arch(parent: Instance, name: string, reason: string): Model
	local m = Kit.model(parent, name)
	m:SetAttribute("Architectural", reason)
	return m
end

local function cylinderAt(m: Instance, name: string, cf: CFrame, d: number, h: number, c: Color3, mat: Enum.Material?)
	return Kit.part(
		m,
		name,
		Vector3.new(h, d, d),
		cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		c,
		{ material = mat or M.SmoothPlastic, shape = Enum.PartType.Cylinder }
	)
end

-- `keep(q, r)` (optional): false where a prop of footprint radius `r` may not stand at `q` (spec rev 137:
-- the Sanctuary's props keep off its terraces and stairs). Without it nothing changes.
type Keep = (q: Vector3, r: number) -> boolean

-- Circles the scattered pieces (ringOf, groveOf) keep off while world/Biome builds a landmark: the zone's
-- reserved spots (Secrets.reserve: owner 2026-12-10, every secret's footprint with its cover, so the
-- engine's Random never lays a piece on one). Nil outside a build.
Landmarks.keepOff = nil :: { { c: Vector3, r: number } }?

local function reserved(q: Vector3, r: number): boolean
	local keepOff: { { c: Vector3, r: number } }? = Landmarks.keepOff
	if not keepOff then
		return false
	end
	for _, k in keepOff do
		if Vector3.new(q.X - k.c.X, 0, q.Z - k.c.Z).Magnitude < k.r + r then
			return true
		end
	end
	return false
end

-- Props scattered in a band around a point: random angles and radii with a minimum gap, so the
-- result never reads as an evenly spaced arc.
local function ringOf(
	m: Instance,
	kind: string,
	count: number,
	b: Biome,
	p: Vector3,
	r0: number,
	r1: number,
	s0: number,
	s1: number,
	rng: Random,
	arc: { number }?,
	keep: Keep?
)
	local a0 = if arc then arc[1] else 0
	local a1 = if arc then arc[2] else math.pi * 2
	local placed: { Vector3 } = {}
	local gap = Scenery.radius(kind) * s1 * 1.6 + 1
	local tries = 0
	while #placed < count and tries < count * 40 do
		tries += 1
		local a = a0 + (a1 - a0) * rng:NextNumber()
		local r = r0 + rng:NextNumber() * (r1 - r0)
		local q = p + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local ok = (keep == nil or keep(q, Scenery.radius(kind) * s1)) and not reserved(q, Scenery.radius(kind) * s1)
		for _, other in placed do
			if (other - q).Magnitude < gap then
				ok = false
				break
			end
		end
		if ok then
			table.insert(placed, q)
			Scenery.place(
				kind,
				m,
				`{kind}{#placed}`,
				q,
				rng:NextNumber() * math.pi * 2,
				s0 + rng:NextNumber() * (s1 - s0),
				b,
				rng
			)
		end
	end
end

-- A grove: a few groups of uneven size, tight inside a group, open between groups (how trees
-- grow; an even scatter of single trees reads as planted).
local function groveOf(
	m: Instance,
	kind: string,
	groups: number,
	b: Biome,
	p: Vector3,
	r0: number,
	r1: number,
	s0: number,
	s1: number,
	rng: Random,
	arc: { number },
	keep: Keep?
)
	local n = 0
	for g = 1, groups do
		local a = arc[1] + (arc[2] - arc[1]) * ((g - 1 + 0.15 + rng:NextNumber() * 0.7) / groups)
		local r = r0 + rng:NextNumber() * (r1 - r0)
		local centre = p + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local count = rng:NextInteger(1, 3)
		local start = rng:NextNumber() * math.pi * 2
		for k = 1, count do
			local off = if k == 1
				then Vector3.zero
				else Vector3.new(math.cos(start + k * 2.3), 0, math.sin(start + k * 2.3)) * (6 + rng:NextNumber() * 5)
			if
				keep and not keep(centre + off, Scenery.radius(kind) * s1)
				or reserved(centre + off, Scenery.radius(kind) * s1)
			then
				continue
			end
			n += 1
			Scenery.place(
				kind,
				m,
				`{kind}{n}`,
				centre + off,
				rng:NextNumber() * math.pi * 2,
				s0 + rng:NextNumber() * (s1 - s0),
				b,
				rng
			)
		end
	end
end

-- The Forge's railway (spec rev 134). Sleepers top out here: above every ground patch level (thaw discs
-- reach 0.34), so no sleeper top shares a plane with a patch (CoplanarLint).
Landmarks.SLEEPER_TOP = 0.42

-- Points every `step` studs (by arc length) along a Catmull-Rom curve through `pts` (flat, y = 0),
-- from the first point to the last (both kept).
function Landmarks.railLine(pts: { Vector3 }, step: number): { Vector3 }
	local ext = table.clone(pts)
	table.insert(ext, 1, pts[1] * 2 - pts[2])
	table.insert(ext, pts[#pts] * 2 - pts[#pts - 1])
	local dense: { Vector3 } = {}
	for i = 2, #ext - 2 do
		local p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
		for k = 0, 23 do
			local t = k / 24
			local t2, t3 = t * t, t * t * t
			table.insert(
				dense,
				(p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (p1 * 3 - p0 - p2 * 3 + p3) * t3) * 0.5
			)
		end
	end
	table.insert(dense, pts[#pts])
	local out = { dense[1] }
	local acc = 0
	for i = 2, #dense do
		local a, c = dense[i - 1], dense[i]
		local seg = (c - a).Magnitude
		while acc + seg >= step do
			a = a:Lerp(c, (step - acc) / seg)
			table.insert(out, a)
			seg = (c - a).Magnitude
			acc = 0
		end
		acc += seg
	end
	-- the last point is the curve's end: a short remainder joins the last stretch
	if (out[#out] - dense[#dense]).Magnitude < step * 0.4 then
		out[#out] = dense[#dense]
	else
		table.insert(out, dense[#dense])
	end
	return out
end

-- The flat unit direction of a point list at point `i` (central difference, one-sided at the ends).
function Landmarks.tangent(list: { Vector3 }, i: number): Vector3
	local a, c = list[math.max(i - 1, 1)], list[math.min(i + 1, #list)]
	local v = c - a
	return Vector3.new(v.X, 0, v.Z).Unit
end

type Mass = { n: string, s: Vector3, x: number, y: number, z: number, t: number }
type Lump = { s: Vector3, x: number, y: number, z: number, a: Vector3 }

-- An ore cart (spec rev 134): an open iron tub on four wheels, ore heaped in it (`ore`: the glow of the
-- nuggets in the heap; nil: empty). `cf`: the frame under its middle on the rail tops (or the ground), -Z
-- along the track. `tip`: rolled onto its side by that angle about its long axis and lifted so its lowest
-- corner meets the ground (derailed). Studio review V24 (2026-12-09): the tub was a solid box under a rim
-- slab that covered its top, so the loaded cart read as a closed crate with ore heaped on its lid. The tub
-- is open now: a floor, two long walls with a lip on top and two end walls set 0.06 inside the long walls'
-- ends and 0.06 over their feet (no shared face); the heap fills it to under the rim, with dark lumps and
-- two glowing nuggets standing proud of it. Its outside is the old box's (3.6 x 2.4 x 5, the lips 3.9 x 5.3
-- over the top).
local function oreCart(parent: Instance, name: string, cf: CFrame, body: Color3, ore: Color3?, tip: number?): Model
	local m = Kit.model(parent, name)
	local f = if tip then cf * CFrame.new(0, 1.95, 0) * CFrame.Angles(0, 0, tip) * CFrame.new(0, -1.6, 0) else cf
	-- the floor (rust darkened: the tub's dark inside, which a tipped cart shows; rev 140 review: not black)
	Kit.part(m, "Floor", Vector3.new(3.5, 0.4, 4.76), f * CFrame.new(0, 0.6, 0), shade(body, 0.45), {
		material = M.CorrodedMetal,
	})
	for s = -1, 1, 2 do
		local side = if s < 0 then "L" else "R"
		Kit.part(m, `Wall{side}`, Vector3.new(0.3, 2.1, 5), f * CFrame.new(s * 1.65, 1.75, 0), body, {
			material = M.CorrodedMetal,
		})
		Kit.part(m, `Lip{side}`, Vector3.new(0.5, 0.25, 5.3), f * CFrame.new(s * 1.7, 2.875, 0), shade(body, 0.7), {
			material = M.Metal,
		})
		Kit.part(
			m,
			if s < 0 then "WallBack" else "WallFront",
			Vector3.new(3.1, 1.98, 0.29),
			f * CFrame.new(0, 1.75, s * 2.295),
			shade(body, 0.9),
			{ material = M.CorrodedMetal }
		)
	end
	for k, w in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		-- 0.15 proud of the tub's side (flush, the two faces flickered); a stepped plank wheel (Kit.wheelPieces,
		-- map-wide pass 2026-12-09: no round parts)
		local wf = f * CFrame.new(w.X * 1.75, 0.7, w.Y * 1.6)
		for _, piece in Kit.wheelPieces(1.4, 0.4) do
			Kit.part(
				m,
				`Wheel{k}{piece.suffix}`,
				piece.size,
				wf * piece.offset,
				if piece.suffix == "Hub" then hex("#55555C") else hex("#3A3A40"),
				{ material = M.Metal }
			)
		end
	end
	if ore then
		-- the heap: level with the walls' inside 0.03 short of them, its top 0.33 under the lips; lumps and
		-- nuggets tilted on it (no level top, so none shares a plane), all inside the walls
		local rock, rock2 = hex("#3A2E2A"), hex("#4A3A32")
		Kit.part(m, "Load", Vector3.new(2.94, 1.7, 4.26), f * CFrame.new(0, 1.62, 0), rock, { material = M.Basalt })
		for k, l in
			{
				{ s = Vector3.new(1.1, 0.8, 1.2), p = Vector3.new(-0.6, 2.55, -1.2), a = Vector3.new(0.3, 0.5, 0.2) },
				{ s = Vector3.new(1.0, 0.7, 1.0), p = Vector3.new(0.55, 2.5, 0.3), a = Vector3.new(-0.2, 1.1, 0.25) },
				{
					s = Vector3.new(0.9, 0.65, 0.9),
					p = Vector3.new(-0.4, 2.5, 1.35),
					a = Vector3.new(0.25, 2.0, -0.15),
				},
			}
		do
			Kit.part(
				m,
				`Ore{k}`,
				l.s,
				f * CFrame.new(l.p) * CFrame.Angles(l.a.X, l.a.Y, l.a.Z),
				if k == 2 then rock2 else rock,
				{ material = M.Basalt }
			)
		end
		for k, n in
			{
				{ s = Vector3.new(0.5, 0.45, 0.5), p = Vector3.new(0.4, 2.58, -1.0), a = Vector3.new(0.3, 0.7, 0.2) },
				{
					s = Vector3.new(0.45, 0.4, 0.45),
					p = Vector3.new(-0.65, 2.55, 0.4),
					a = Vector3.new(-0.25, 1.4, 0.3),
				},
			}
		do
			Kit.part(
				m,
				`Nugget{k}`,
				n.s,
				f * CFrame.new(n.p) * CFrame.Angles(n.a.X, n.a.Y, n.a.Z),
				ore,
				{ material = M.Neon, castShadow = false }
			)
		end
	end
	m:SetAttribute("PropKind", "Cart")
	m.WorldPivot = cf
	return m
end

-- A pile of spare sleepers (spec rev 134): two on the ground, two across them, one askew on top. The
-- upper ones sit 0.04 apart in height (their tops never share a plane). `cf`: on the ground.
local function sleeperPile(parent: Instance, name: string, cf: CFrame, wood: Color3): Model
	local m = Kit.model(parent, name)
	for k, s in
		{
			{ x = 0, y = 0.21, z = -0.9, yaw = 0.06, roll = 0 },
			{ x = 0.2, y = 0.21, z = 1, yaw = -0.05, roll = 0 },
			{ x = -0.4, y = 0.63, z = 0.1, yaw = math.rad(84), roll = 0 },
			{ x = 0.9, y = 0.67, z = 0, yaw = math.rad(97), roll = 0 },
			{ x = 0.3, y = 1.08, z = 0.3, yaw = 0.5, roll = 0.12 },
		}
	do
		Kit.part(
			m,
			`Sleeper{k}`,
			Vector3.new(4.4, 0.42, 0.9),
			cf * CFrame.new(s.x, s.y, s.z) * CFrame.Angles(0, s.yaw, s.roll),
			if k % 2 == 0 then shade(wood, 1.15) else wood,
			{ material = M.Wood }
		)
	end
	m:SetAttribute("PropKind", "SleeperPile")
	m.WorldPivot = cf
	return m
end

-- A cast ingot (spec rev 144; owner 2026-12-08: "make the ingots prettier, some shading"): a trapezoid
-- bar, its top narrower than its foot, the long sides bevelled by two wedges a shade darker than the
-- top; shaded metal (SmoothPlastic with a little reflectance), not Neon, which has no shading. `cf`: the
-- bar's bottom centre, its length along Z. Symmetric in its own x, so a mirrored frame keeps its shape.
Landmarks.INGOT = { foot = 1.3, top = 0.86, h = 0.48, len = 2.5 }
local function ingot(parent: Instance, name: string, cf: CFrame, color: Color3)
	local I = Landmarks.INGOT
	local bevel = (I.foot - I.top) / 2
	Kit.part(
		parent,
		name,
		Vector3.new(I.top, I.h, I.len),
		cf * CFrame.new(0, I.h / 2, 0),
		color,
		{ material = M.SmoothPlastic, reflectance = 0.2 }
	)
	for _, s in { -1, 1 } do
		-- a wedge is tall at its back (+Z): the back against the bar, the slope falling outwards
		local w = Kit.wedge(
			parent,
			`{name}Side{if s < 0 then "L" else "R"}`,
			Vector3.new(I.len, I.h, bevel),
			cf * CFrame.new(s * (I.top + bevel) / 2, I.h / 2, 0) * CFrame.Angles(0, -s * math.pi / 2, 0),
			shade(color, 0.86)
		)
		w.Reflectance = 0.2
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
	end
end

-- Slow grey smoke from a chimney top (one cheap emitter; the built-in soft round sprite).
local function smoke(part: BasePart, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Smoke"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(hex("#6E6870"), hex("#B4AEB4"))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 7) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(5, 7)
	e.Rate = rate
	e.Speed = NumberRange.new(4, 6)
	e.SpreadAngle = Vector2.new(10, 10)
	e.Acceleration = Vector3.new(0.8, 0.4, 0.5)
	e.RotSpeed = NumberRange.new(-15, 15)
	e.Rotation = NumberRange.new(0, 360)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = part
end

-- A few embers rising from a glowing mouth (its front face), or (`up`) sparks flying up off a fire
-- (rev 144: the brazier's sparks were faint).
local function sparks(part: BasePart, up: boolean?)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Embers"
	e.Color = ColorSequence.new(hex("#FFC46A"), hex("#FF5A1F"))
	e.LightEmission = 1
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if up then 0.3 else 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = if up then NumberRange.new(0.8, 1.6) else NumberRange.new(1.2, 2.2)
	e.Rate = if up then 9 else 5
	e.Speed = if up then NumberRange.new(3, 6) else NumberRange.new(2, 4)
	e.SpreadAngle = if up then Vector2.new(25, 25) else Vector2.new(30, 30)
	e.Acceleration = Vector3.new(0, 3, 0)
	e.EmissionDirection = if up then Enum.NormalId.Top else Enum.NormalId.Front
	e.Parent = part
end

-- A thin column of dark smoke out of a mine shaft (rev 144: from the zone path, about 190 studs off, the
-- cave was hard to find; this rises some 70 studs, far above the wall top and the headframe, and reads
-- through the haze). One emitter; `drift` (world space) leans it gently away from the wall.
local function plume(part: BasePart, drift: Vector3)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Smoke"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hex("#6A5048")),
		ColorSequenceKeypoint.new(0.25, hex("#57525A")),
		ColorSequenceKeypoint.new(1, hex("#8E8992")),
	})
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.6),
		NumberSequenceKeypoint.new(0.5, 6),
		NumberSequenceKeypoint.new(1, 10),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(0.08, 0.3),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(9, 12)
	e.Rate = 3
	e.Speed = NumberRange.new(5, 6.5)
	e.SpreadAngle = Vector2.new(6, 6)
	e.Acceleration = drift + Vector3.new(0, 0.3, 0)
	e.RotSpeed = NumberRange.new(-10, 10)
	e.Rotation = NumberRange.new(0, 360)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = part
end

local BUILDERS: { [string]: (Model, Biome, Vector3, Random) -> number } = {}

-- The flat distance from `q` to the segment `a`-`c` (y ignored).
local function segFlat(q: Vector3, a: Vector3, c: Vector3): number
	local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
	local aq = Vector3.new(q.X - a.X, 0, q.Z - a.Z)
	local t = math.clamp(aq:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (aq - ab * t).Magnitude
end

-- The Birch pond's fence (Studio review 2026-12-09, V26: the 16-sided ring read as a circle against the
-- blocky direction). It follows the stepped shore MARGIN studs out in straight runs: the shore's circles
-- (the pond's layout grown by the shore's 8 and the margin) cut into rows on the shore's own grid
-- (Props.rowDepth, Logic/StepRows covering), the rows' ends joined into one closed outline of runs along
-- x and z. The end rows stop at the outline's own reach (a covering row runs to its grid line), and a row
-- shallower than ROW_MIN joins its neighbour. Where a row's end lies less than JOG from its neighbour's,
-- both take the outer one, so every jog in the fence is a real step. A gate GATE wide (two taller posts
-- with caps, both leaves standing open outwards at different angles) sits on the southernmost run the
-- pier's line crosses (as near that line as the run allows), and one bay along the longest run on the
-- far half is broken out (its top rail lies in the snow). The posts, rails and braces are Props.fence's.
local FENCE = { MARGIN = 3, ROW_MIN = 3, JOG = 4, GATE = 8, PIER_X = 8 }
type BirchFence = { segs: { { Vector3 } }, gate: Vector3, approach: Vector3 }
local function birchFence(m: Model, b: Biome, p: Vector3, layout: { Props.Disc }): BirchFence
	local post, rail = hex("#EDE6D8"), hex("#D9CDB6")
	local circles = {}
	local zMin, zMax = math.huge, -math.huge
	for _, c in layout do
		local r = (c.d + 8) / 2 + FENCE.MARGIN
		table.insert(circles, { x = c.x, z = c.z, r = r })
		zMin, zMax = math.min(zMin, c.z - r), math.max(zMax, c.z + r)
	end
	-- one span per row (the outline is one connected shape: its rows' extremes)
	type Row = { z0: number, z1: number, x0: number, x1: number }
	local rows: { Row } = {}
	for _, r in StepRows.of(circles, Props.rowDepth(layout), true, 0) do
		local last = rows[#rows]
		if last and last.z0 == r.z0 then
			last.x0, last.x1 = math.min(last.x0, r.x0), math.max(last.x1, r.x1)
		else
			table.insert(rows, { z0 = r.z0, z1 = r.z1, x0 = r.x0, x1 = r.x1 })
		end
	end
	rows[1].z0 = math.max(rows[1].z0, zMin)
	rows[#rows].z1 = math.min(rows[#rows].z1, zMax)
	local function absorb(into: Row, from: Row)
		into.z0, into.z1 = math.min(into.z0, from.z0), math.max(into.z1, from.z1)
		into.x0, into.x1 = math.min(into.x0, from.x0), math.max(into.x1, from.x1)
	end
	if #rows > 1 and rows[1].z1 - rows[1].z0 < FENCE.ROW_MIN then
		absorb(rows[2], table.remove(rows, 1) :: Row)
	end
	if #rows > 1 and rows[#rows].z1 - rows[#rows].z0 < FENCE.ROW_MIN then
		absorb(rows[#rows - 1], table.remove(rows) :: Row)
	end
	-- small jogs taken out, on each side on its own: a run of rows within JOG of the run's outermost end
	-- takes that end
	local function settle(get: (Row) -> number, set: (Row, number) -> (), outer: (number, number) -> number)
		local i = 1
		while i <= #rows do
			local j, ext = i, get(rows[i])
			while j + 1 <= #rows and math.abs(get(rows[j + 1]) - ext) < FENCE.JOG do
				j += 1
				ext = outer(ext, get(rows[j]))
			end
			for k = i, j do
				set(rows[k], ext)
			end
			i = j + 1
		end
	end
	settle(function(r)
		return r.x1
	end, function(r, v)
		r.x1 = v
	end, math.max)
	settle(function(r)
		return r.x0
	end, function(r, v)
		r.x0 = v
	end, math.min)
	-- the outline's corners, anticlockwise seen from above with +z south: along the first row's north
	-- edge, up the east ends, back along the last row's south edge and down the west ends
	local pts: { Vector2 } = {}
	local function add(x: number, z: number)
		local q = Vector2.new(x, z)
		local n = #pts
		if n > 0 and (pts[n] - q).Magnitude < 1e-3 then
			return
		end
		-- a corner between two runs along one line is no corner
		if n >= 2 then
			local a, c = pts[n - 1], pts[n]
			if
				(math.abs(a.X - c.X) < 1e-3 and math.abs(c.X - q.X) < 1e-3)
				or (math.abs(a.Y - c.Y) < 1e-3 and math.abs(c.Y - q.Y) < 1e-3)
			then
				pts[n] = q
				return
			end
		end
		table.insert(pts, q)
	end
	local n = #rows
	add(rows[1].x0, rows[1].z0)
	for k = 1, n do
		add(rows[k].x1, rows[k].z0)
		add(rows[k].x1, rows[k].z1)
	end
	for k = n, 1, -1 do
		add(rows[k].x0, rows[k].z1)
		add(rows[k].x0, rows[k].z0)
	end
	-- the closing corner is the first one again
	if (pts[#pts] - pts[1]).Magnitude < 1e-3 then
		table.remove(pts)
	end
	type Run = { a: Vector2, c: Vector2 }
	local runs: { Run } = {}
	for i, q in pts do
		table.insert(runs, { a = q, c = pts[i % #pts + 1] })
	end
	-- the gate: on the southernmost run along x (long enough for it) that the pier's line crosses, else
	-- on the southernmost one
	local gi, gz, crossed = 0, -math.huge, false
	for i, r in runs do
		local lo, hi = math.min(r.a.X, r.c.X), math.max(r.a.X, r.c.X)
		local cross = FENCE.PIER_X >= lo and FENCE.PIER_X <= hi
		if math.abs(r.a.Y - r.c.Y) < 1e-3 and hi - lo >= FENCE.GATE + 3 then
			if (cross and not crossed) or (cross == crossed and r.a.Y > gz) then
				gi, gz, crossed = i, r.a.Y, cross
			end
		end
	end
	assert(gi > 0, "birch fence: no run for the gate")
	local gr = runs[gi]
	local half = FENCE.GATE / 2
	local glo, ghi = math.min(gr.a.X, gr.c.X), math.max(gr.a.X, gr.c.X)
	local gx = math.clamp(FENCE.PIER_X, glo + half + 1.5, ghi - half - 1.5)
	local dir = if gr.c.X > gr.a.X then 1 else -1
	-- the chain starts past the gate and runs round to it, so every run after the first shares its
	-- start post with the run before (Props.fence `joined`)
	local chain: { Run } = { { a = Vector2.new(gx + dir * half, gz), c = gr.c } }
	for k = 1, #runs - 1 do
		table.insert(chain, runs[(gi + k - 1) % #runs + 1])
	end
	table.insert(chain, { a = gr.a, c = Vector2.new(gx - dir * half, gz) })
	-- a broken bay on the longest run on the far (north) half, a little off its middle
	local brk = Random.new(b.seed + 4447)
	local bi, blen = 0, 12
	for i, r in chain do
		local len = (r.c - r.a).Magnitude
		if (r.a.Y + r.c.Y) / 2 < 0 and len > blen then
			bi, blen = i, len
		end
	end
	local open: { [number]: boolean } = {}
	if bi > 0 then
		local r = chain[bi]
		local u = (r.c - r.a).Unit
		local w = 5 + brk:NextNumber() * 1.5
		local s0 = 2.5 + brk:NextNumber() * (blen - w - 5)
		local a1, c1 = r.a + u * s0, r.a + u * (s0 + w)
		table.remove(chain, bi)
		table.insert(chain, bi, { a = c1, c = r.c })
		table.insert(chain, bi, { a = r.a, c = a1 })
		open[bi + 1] = true
	end
	local ring = arch(m, "Fence", "fence round the pond, a gate at the pier")
	local segs: { { Vector3 } } = {}
	local function world(v: Vector2): Vector3
		return p + Vector3.new(v.X, 0, v.Y)
	end
	for i, r in chain do
		if (r.c - r.a).Magnitude > 0.5 then
			Props.fence(ring, `Run{i}`, world(r.a), world(r.c), {
				post = post,
				rail = rail,
				height = 3.2,
				bay = 6,
				joined = i > 1 and not open[i],
				paint = true,
			})
			table.insert(segs, { world(r.a), world(r.c) })
		end
	end
	if bi > 0 then
		-- the broken bay's top rail lies in the snow on the pond side
		local r1, r2 = chain[bi], chain[bi + 1]
		local u = (r2.a - r1.c).Unit
		local mid = world((r1.c + r2.a) / 2)
		local inward = Vector3.new(-u.Y, 0, u.X) * (if (mid - p):Dot(Vector3.new(-u.Y, 0, u.X)) > 0 then -1 else 1)
		local along = Vector3.new(u.X, 0, u.Y)
		Kit.part(
			ring,
			"FallenRail",
			Vector3.new((r2.a - r1.c).Magnitude * 0.85, 0.36, 0.5),
			CFrame.fromMatrix(mid + inward * 1.1 + Vector3.new(0, 0.16, 0), along, Vector3.yAxis)
				* CFrame.Angles(0, 0.22, 0),
			rail,
			{ material = M.SmoothPlastic }
		)
		table.insert(segs, { world(r1.c), world(r2.a) })
	end
	-- the gate: two taller posts round the runs' end posts, each leaf hung on one and standing open
	-- outwards (south), the west one further than the east one
	local gate = world(Vector2.new(gx, gz))
	local GP = 1.3
	for k, side in { -1, 1 } do
		local at = gate + Vector3.new(side * half, 0, 0)
		B(ring, `GatePost{k}`, Vector3.new(GP, 4.4, GP), at, 0, 0, 0, 0, Props.shade(post, 0.93), M.SmoothPlastic)
		B(ring, `GateCap{k}`, Vector3.new(GP + 0.4, 0.4, GP + 0.4), at, 0, 4.4, 0, 0, post, M.SmoothPlastic)
		local swing = math.rad(if side < 0 then 74 else 58)
		local d = Vector3.new(-side * math.cos(swing), 0, math.sin(swing))
		local hinge = at + Vector3.new(-side * (GP / 2 - 0.1), 0, 0)
		local L = half - GP / 2 - 0.25
		local leaf = CFrame.fromMatrix(hinge, d, Vector3.yAxis)
		for j, y in { 0.8, 2.5 } do
			-- (each ends 0.1 inside the stile: flush, their ends lay on its outer face)
			Kit.part(
				ring,
				`Leaf{k}Rail{j}`,
				Vector3.new(L - 0.1, 0.4, 0.25),
				leaf * CFrame.new((L - 0.1) / 2, y, 0),
				rail,
				{
					material = M.SmoothPlastic,
				}
			)
		end
		Kit.part(
			ring,
			`Leaf{k}Stile`,
			Vector3.new(0.35, 2.6, 0.35),
			leaf * CFrame.new(L - 0.175, 1.65, 0),
			post,
			{ material = M.SmoothPlastic }
		)
		local rise = 1.7
		Kit.part(
			ring,
			`Leaf{k}Brace`,
			Vector3.new(math.sqrt((L - 0.6) ^ 2 + rise * rise), 0.3, 0.14), -- faces 0.055 inside the rails'
			leaf * CFrame.new((L - 0.35) / 2, 1.65, 0) * CFrame.Angles(0, 0, math.atan2(rise, L - 0.6)),
			rail,
			{ material = M.SmoothPlastic }
		)
	end
	table.insert(segs, { gate + Vector3.new(-half - 1, 0, 0), gate + Vector3.new(half + 1, 0, 0) })
	return { segs = segs, gate = gate, approach = gate + Vector3.new(0, 0, 4) }
end

-- 1. Birch Backwater: a frozen pond with a pier, a birch fence around it and a birch grove behind
BUILDERS.birch = function(m, b, p, rng)
	-- organic pond: overlapping discs inside a 52 x 36 oval, the pebble shore follows the same outline.
	-- The pond is frozen like the rest of the world (owner review 2026-12-03: open green water with
	-- lily pads, "where is the ice?"): pale ice with white cracks, no lilies.
	local here = CFrame.new(p)
	local layout = Props.discLayout(52, 36, rng)
	-- the shore and the ice in one architectural piece (map-wide pass 2026-12-09: their stepped rows would
	-- otherwise read to PlacementLint as rows of decor)
	local lake = arch(m, "Lake", "frozen pond and shore")
	local _, shoreTop = Props.discs(lake, "Shore", here, layout, 8, 0, 0.3, hex("#CDBB8E"), M.Pebble)
	local iceY = shoreTop + Props.LAYER_STEP - 0.3
	local face, iceTop = Props.discs(lake, "Ice", here, layout, 0, iceY, 0.3, LakeIce.COLOR, LakeIce.MATERIAL)
	for _, part in face do
		LakeIce.polish(part)
	end
	if Kit.square then
		local rows = Props.discRows(layout, 0)
		local lobes = {}
		for _, disc in layout do
			table.insert(lobes, { x = disc.x, z = disc.z, r = disc.d / 2 })
		end
		local frost = Kit.model(lake, "Frost")
		LakeIce.rim(frost, here, rows, iceTop)
		LakeIce.glints(frost, here, rows, lobes, iceTop, 3, Random.new(b.seed + 7310))
	end
	-- Keep the old detail draws so the fence and grove stay in place.
	for _ = 1, 7 do
		rng:NextInteger(1, #layout)
		rng:NextNumber()
		rng:NextNumber()
	end
	-- pier into the pond from the south shore (towards arriving players)
	local dock = arch(m, "Dock", "pier")
	B(dock, "Deck", Vector3.new(6, 0.5, 16), p, 8, 0.7, 14, 0, hex("#B07A4A"), M.WoodPlanks)
	for i, c in
		{
			Vector2.new(5.4, 7),
			Vector2.new(10.6, 7),
			Vector2.new(5.4, 14),
			Vector2.new(10.6, 14),
			Vector2.new(5.4, 21),
			Vector2.new(10.6, 21),
		}
	do
		B(dock, `Post{i}`, Vector3.new(0.7, 2.2, 0.7), p, c.X, -0.2, c.Y, 0, hex("#5C3D28"), M.Wood)
	end
	-- the fence round the shore in straight runs with a gate at the pier and a broken bay (Studio review
	-- V26: the 16-sided ring read as a circle); the props round the pond keep off its line
	local fence = birchFence(m, b, p, layout)
	local function clearOfFence(q: Vector3, r: number): boolean
		for _, s in fence.segs do
			if segFlat(q, s[1], s[2]) < r + 1 then
				return false
			end
		end
		return (Vector3.new(q.X, 0, q.Z) - fence.approach).Magnitude >= r + 4
	end
	-- stones at uneven spots just outside the fence (inside it the shore is too narrow for them), reeds
	ringOf(m, "rock", 6, b, p, 31, 38, 0.4, 0.8, rng, { math.pi * 0.7, math.pi * 2.25 }, clearOfFence)
	-- two reed beds at the water's edge, each a few clumps of uneven size
	local clump = 0
	for bed = 1, 2 do
		local a = (bed - 1) * math.pi * 0.9 + 0.6 + rng:NextNumber() * 0.8
		local centre = p + Vector3.new(math.cos(a) * 23, 0, math.sin(a) * 15)
		for _ = 1, rng:NextInteger(2, 3) do
			clump += 1
			local q = centre + Vector3.new((rng:NextNumber() - 0.5) * 7, 0, (rng:NextNumber() - 0.5) * 5)
			local reeds = Kit.model(m, `Reeds{clump}`)
			reeds:SetAttribute("PropKind", "Reeds")
			for k = 1, rng:NextInteger(3, 5) do
				local h = 2.5 + rng:NextNumber() * 2
				local x, z = (rng:NextNumber() - 0.5) * 2, (rng:NextNumber() - 0.5) * 2
				B(reeds, `Stalk{k}`, Vector3.new(0.2, h, 0.2), q, x, 0, z, 0, hex("#5E8F3E"))
				B(reeds, `Head{k}`, Vector3.new(0.35, 0.9, 0.35), q, x, h, z, 0, hex("#6A4A2A"))
			end
		end
	end
	-- birch grove behind the pond, uneven spacing and heights
	groveOf(
		m,
		"birch",
		4,
		b,
		p + Vector3.new(0, 0, -6),
		34,
		50,
		1.6,
		2.6,
		rng,
		{ math.pi * 1.05, math.pi * 1.95 },
		clearOfFence
	)
	ringOf(
		m,
		"bush",
		4,
		b,
		p + Vector3.new(0, 0, -4),
		31,
		37,
		0.9,
		1.3,
		rng,
		{ math.pi * 1.1, math.pi * 1.9 },
		clearOfFence
	)
	-- the bench and the lantern stand outside the gate, by the way in to the pier
	local g = fence.gate
	Props.bench(m, "Bench", g + Vector3.new(8.5, 0, 3.6), math.rad(200), Scenery.STYLE.birch.props)
	Props.lamp(m, "Lamp", g + Vector3.new(-FENCE.GATE / 2 - 1.6, 0, 1.9), 0.3, 0.9, Scenery.STYLE.birch.props)
	return 48
end

-- 2. Amber Quarry (spec rev 146; owner 2026-12-08 on the stepped mound under the rev 140 adit: "Looks
-- weird. The cave's style doesn't match the pyramid's style ... think carefully, it's the location's
-- calling card"; design/owner-input/2026-12-08-amber-landmark.md). One natural ochre rock hill that
-- miners have cut into. Chunky weathered rock (the adit crag's language: boxes with small tilts, dark
-- tones) forms the back, a west shoulder, an east spur and a peak; the side towards the entry and the
-- path is cut into three quarry benches under the summit face: lighter fresh rock with darker strata
-- bands, glowing amber nodules in a few clusters, broken edges, rubble at every foot, snow only on the
-- flat tops. Miners' timber stairs zigzag up the faces (four flights with landings and handrails, plank
-- walks, a ladder) to the summit, where the rev 140 adit stands in its knoll of natural rock. Quarry
-- dressing at the foot in clumps of uneven size: a timber derrick lifting a cut block off the lowest
-- bench, stacks of cut blocks, an amber crate, a wheelbarrow, a sorting bench, a tool rack and raw amber
-- chunks set aside. Laid out in the quarry frame (`Quarry.FRAME`: x along the cut faces, z out of them,
-- turned 25 degrees from the entry towards the path) of the landmark frame (x towards the zone path),
-- mirrored when the path lies on -X.
local Quarry = {}
Quarry.TURN = math.rad(25)
Quarry.FRAME = CFrame.new(2, 0, 6) * CFrame.Angles(0, Quarry.TURN, 0)
Quarry.SUMMIT = 28 -- the summit plateau's top: the adit's knoll and the landing rest on it (CoplanarLint)
-- the adit's mouth on the summit (centre of the portal's plane; the tunnel runs towards -Z)
Quarry.ADIT = CFrame.new(0.5, 0, -7)
-- the Top Terrace cairn's spot on the summit (quarry frame), west of the adit's rock and the stair landing;
-- owner 2026-12-09 ("hide them properly"): 2 studs further back from the summit's front rim (was z -3.5),
-- with a low crest of rock on its downhill side (world/Secrets.crest), so it no longer breaks the skyline
Quarry.CAIRN = Vector3.new(-21, 0, -5.5)
-- the cairn's spot in the landmark frame (x towards the path; Y: the top it stands on), for world/Secrets
Landmarks.AMBER_CAIRN = (Quarry.FRAME * CFrame.new(Quarry.CAIRN)).Position + Vector3.new(0, Quarry.SUMMIT, 0)
-- downhill from the cairn (out of the cut faces, the quarry frame's +Z) in the landmark frame
Landmarks.AMBER_DOWNHILL = Quarry.FRAME.ZVector
-- the west ridge crag's turn (quarry frame): its long side across the line from it to the cairn
Landmarks.AMBER_RIDGE_YAW = 0.81

type QSlab = { n: string, x0: number, x1: number, z0: number, z1: number, top: number, yaw: number, c: Color3 }
-- a strata row or an amber cluster on a cut face: the slab, its front (+z) or east (+x) face, where
-- along the face (slab frame) and at which height
type QFace = { s: string, east: boolean?, u0: number, u1: number, lo: number, top: number }
type QNodes = { s: string, east: boolean?, u: number, y: number, n: number, ang: number, light: boolean? }

BUILDERS.amber = function(m, b, p, rng)
	local pal = b.palette
	local d = if p.X < b.origin.X then 1 else -1 -- the path's side (+1 east)
	local Q = Quarry.FRAME
	local SP, SAND = M.SmoothPlastic, M.Sandstone
	-- weathered natural rock (the adit crag's tones), fresh cut faces, strata, amber, timber, rope, snow.
	-- The cut faces are lighter tones of the natural rock's hue (review 1: yellower faces read olive under
	-- the zone's blue haze, a second material); amber is a deep orange, Neon only in small pieces (review
	-- 1: lemon-yellow Neon chunks glared like stickers).
	local rock, rockDark, rockLit = pal.wall, shade(pal.wall, 0.86), shade(pal.wall, 1.12)
	local cut, cut2, strata = hex("#D1915E"), hex("#C68650"), hex("#A86C3E")
	local amber, amberMid, amberDeep = hex("#D9661C"), hex("#E1731E"), hex("#B8501A")
	local wood, woodLit, woodDark = hex("#8A5A34"), hex("#A67045"), hex("#5C3D28")
	local rope, iron, frost = hex("#7A6A52"), hex("#3A3A40"), hex("#F6F8FB")
	-- the quarry frame to the world: mirrored in x when d < 0 (M R M with M = diag(-1, 1, 1) is still a
	-- rotation; blocks and cylinders are symmetric in their own x, so they keep their shapes)
	local function W(cf: CFrame): CFrame
		cf = Q * cf
		if d < 0 then
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			cf = CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
		end
		return CFrame.new(p) * cf
	end
	local function P(
		parent: Instance,
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		return Kit.part(parent, name, size, W(cf), color, { material = mat, shape = shape })
	end
	-- the frame of a block of `size` at quarry (x, z) turned by `a` (radians about x, y, z), lowered until
	-- its lowest corner is `sink` under `y` (it sits in what it stands on)
	local function seat(size: Vector3, x: number, y: number, z: number, a: Vector3, sink: number): CFrame
		local rot = CFrame.Angles(a.X, a.Y, a.Z)
		local ext = math.abs(rot.RightVector.Y) * size.X / 2
			+ math.abs(rot.UpVector.Y) * size.Y / 2
			+ math.abs(rot.LookVector.Y) * size.Z / 2
		return CFrame.new(x, y - sink + ext, z) * rot
	end
	-- a beam or rope of section `w` from `a` to `c` (quarry frame; never vertical)
	local function span(parent: Instance, name: string, a: Vector3, c: Vector3, w: number, color: Color3): Part
		return P(parent, name, Vector3.new(w, w, (c - a).Magnitude), CFrame.lookAt((a + c) / 2, c), color, SP)
	end
	-- a loose rock of uneven size, tone and tilt sitting `sink` into the top `y` at quarry (x, z)
	local function stone(parent: Instance, name: string, x: number, y: number, z: number, s: number, color: Color3)
		local size = Vector3.new(1 + rng:NextNumber() * 0.6, 0.7 + rng:NextNumber() * 0.4, 0.9 + rng:NextNumber() * 0.5)
			* s
		local a =
			Vector3.new((rng:NextNumber() - 0.5) * 0.5, rng:NextNumber() * math.pi, (rng:NextNumber() - 0.5) * 0.5)
		P(parent, name, size, seat(size, x, y, z, a, 0.3), color, SAND)
	end
	-- the frame of a block of `size` resting on the level top plane `frame` at (dx, dz), turned by `a`: the
	-- highest corner of its underside 0.3 under the plane, so no gap shows under a leaning block
	local function settle(frame: CFrame, size: Vector3, a: Vector3, dx: number, dz: number): CFrame
		local rot = CFrame.Angles(a.X, a.Y, a.Z)
		local lift = math.abs(rot.RightVector.Y) * size.X / 2 + math.abs(rot.LookVector.Y) * size.Z / 2
		return frame * CFrame.new(dx, rot.UpVector.Y * size.Y / 2 - 0.3 - lift, dz) * rot
	end
	-- an uneven snow cap of two overlapping slabs on the level top plane `frame` (review 1: one rectangle per
	-- top read as white tiles); the smaller slab sits 0.05 deeper and stands higher (CoplanarLint)
	local function snowCap(parent: Instance, name: string, frame: CFrame, sx: number, sz: number)
		-- drifts half a stud thick and more (review 2: thin sheets read as paper)
		P(parent, name, Vector3.new(sx, 0.5, sz), frame * CFrame.new(0, 0.25, 0), frost, M.Snow)
		P(
			parent,
			`{name}B`,
			Vector3.new(sx * 0.55, 0.8, sz * 0.6),
			frame * CFrame.new(sx * 0.32, 0.35, -sz * 0.28) * CFrame.Angles(0, 0.21, 0),
			frost,
			M.Snow
		)
	end
	-- a natural crag (the adit crag's language: boxes with small tilts, stepping down outwards): a nearly
	-- level base buried just under the ground, a big leaning crag on its inner part up to about `h`, a
	-- loose rock off-centre on some, chipped chunks on the base's outer step and an uneven snow drift there.
	-- Each crag has its own value of the rock's colour (review 2: one flat brown and a small block centred
	-- on a big one read as stacked boxes).
	local HILL_CENTRE = Vector3.new(-4, 0, -14)
	local function crag(
		parent: Instance,
		name: string,
		x: number,
		z: number,
		h: number,
		r: number,
		snow: boolean,
		fixedYaw: number?
	)
		local function sign(): number
			return if rng:NextNumber() < 0.5 then -1 else 1
		end
		local v = 0.88 + rng:NextNumber() * 0.24
		local function tone(k: number): Color3
			return shade(rock, v * k)
		end
		-- (the draw is made either way, so the stream is the same)
		local yaw = rng:NextNumber() * math.pi
		yaw = fixedYaw or yaw
		local hb = h * (0.45 + rng:NextNumber() * 0.15)
		local bs = Vector3.new(r * (1.7 + rng:NextNumber() * 0.3), hb + 1.15, r * (1.5 + rng:NextNumber() * 0.3))
		local base = seat(bs, x, 0, z, Vector3.new(sign() * 0.012, yaw, sign() * 0.012), 1.15)
		P(parent, name, bs, base, tone(0.94), SAND)
		local top = base * CFrame.new(0, bs.Y / 2, 0)
		-- the outward direction in the base's frame: the crag leans back on the inner part
		local out = base:VectorToObjectSpace(Vector3.new(x - HILL_CENTRE.X, 0, z - HILL_CENTRE.Z))
		out = if out.Magnitude > 0.1 then Vector3.new(out.X, 0, out.Z).Unit else Vector3.new(0, 0, 1)
		local side = Vector3.new(-out.Z, 0, out.X)
		local cs = Vector3.new(bs.X * 0.74, h - hb + 1.2, bs.Z * 0.7)
		local ca = Vector3.new(
			sign() * (0.09 + rng:NextNumber() * 0.1),
			(rng:NextNumber() - 0.5) * 0.5,
			sign() * (0.09 + rng:NextNumber() * 0.1)
		)
		local cf = settle(top, cs, ca, -out.X * bs.X * 0.1, -out.Z * bs.Z * 0.1)
		P(parent, `{name}Crag`, cs, cf, tone(1.04), SAND)
		if h > 13 and rng:NextNumber() < 0.55 then
			local rs = Vector3.new(r * 0.55, r * 0.38, r * 0.5) * (0.85 + rng:NextNumber() * 0.3)
			local ra = Vector3.new(sign() * (0.14 + rng:NextNumber() * 0.14), rng:NextNumber() * 3, sign() * 0.16)
			P(
				parent,
				`{name}Cap`,
				rs,
				settle(cf * CFrame.new(0, cs.Y / 2, 0), rs, ra, sign() * cs.X * 0.28, sign() * cs.Z * 0.22),
				tone(0.9),
				SAND
			)
		end
		-- chipped chunks on the outer step's corners
		for k, sgn in { -1, 1 } do
			if k == 1 or h > 12 then
				local s = Vector3.new(r * 0.42, r * 0.3, r * 0.36) * (0.8 + rng:NextNumber() * 0.4)
				local at = out * 0.36 + side * sgn * 0.3
				P(
					parent,
					`{name}Chip{k}`,
					s,
					settle(
						top,
						s,
						Vector3.new(sign() * (0.15 + rng:NextNumber() * 0.15), rng:NextNumber() * 3, sign() * 0.18),
						at.X * bs.X,
						at.Z * bs.Z
					),
					tone(1.1),
					SAND
				)
			end
		end
		if snow then
			snowCap(
				parent,
				`{name}Snow`,
				top * CFrame.new(out.X * bs.X * 0.28, 0, out.Z * bs.Z * 0.28),
				bs.X * 0.38,
				bs.Z * 0.36
			)
		end
	end
	-- the hill: the natural rock summit (its cut face is a skin of fresh rock, below) wrapped in crags that
	-- step down to the ground: a peak and a high west ridge that comes forward over the west ends of the
	-- benches, a lower back and an east spur falling towards the derrick yard (review 1: one big box per
	-- mass read as stacked crates on a square plan, so the outline is lopsided now and each mass is a crag)
	local hill = arch(m, "Hill", "natural rock hill cut by the quarry")
	P(hill, "Summit", Vector3.new(38, Quarry.SUMMIT + 1, 32), CFrame.new(-5, (Quarry.SUMMIT - 1) / 2, -16), rock, SAND)
	for _, c in
		{
			{ n = "Peak", x = -21, z = -27, h = 36, r = 7, snow = true },
			{ n = "RidgeW", x = -31, z = -15, h = 30, r = 7.5, snow = true },
			{ n = "RidgeW2", x = -27, z = -1, h = 24, r = 7, snow = true },
			{ n = "Buttress", x = -22, z = 5, h = 27, r = 5.5, snow = false },
			{ n = "RidgeW3", x = -22, z = 12, h = 16.5, r = 6, snow = true },
			{ n = "RidgeW4", x = -27, z = 21, h = 10, r = 5.5, snow = true },
			{ n = "FootW", x = -36, z = 25, h = 5.5, r = 4, snow = false },
			{ n = "ShoulderW", x = -39, z = 7, h = 12, r = 5, snow = true },
			{ n = "ShoulderW2", x = -41, z = -7, h = 16, r = 5.5, snow = false },
			{ n = "BackN", x = -7, z = -38, h = 31, r = 8, snow = true },
			{ n = "BackN2", x = 8, z = -37, h = 23, r = 7, snow = true },
			{ n = "BackNW", x = -24, z = -40, h = 21, r = 6, snow = false },
			{ n = "BackNE", x = 19, z = -33, h = 18, r = 6, snow = true },
			{ n = "CrownE", x = 14, z = -21, h = 30, r = 6, snow = false },
			{ n = "SpurE", x = 25, z = -24, h = 22, r = 7, snow = true },
			{ n = "SpurE2", x = 31, z = -11, h = 15, r = 6, snow = true },
			{ n = "FootE", x = 37, z = -1, h = 9, r = 4.5, snow = false },
			-- spurs of natural rock the quarrymen left: over the west ends of the two lower benches and over
			-- the east end of the top one (review 2: rock must swallow the bench ends)
			{ n = "SpurA", x = -19, z = 22, h = 11, r = 4.5, snow = true },
			{ n = "SpurB", x = -12, z = 12, h = 17.5, r = 4, snow = false },
			{ n = "SpurC", x = 21, z = -2, h = 24.5, r = 4.5, snow = false },
			{ n = "FootNE", x = 30, z = -36, h = 11, r = 5, snow = false },
		}
	do
		-- owner 2026-12-10 (secrets polish): the west ridge's crag stands with its long side across the line
		-- to the Top Terrace's cairn (quarry frame), so its top never leans into the cairn's notch on the
		-- summit whatever the engine's Random draws (in a third of salted layouts it did: the cairn was not
		-- built)
		crag(hill, c.n, c.x, c.z, c.h, c.r, c.snow, if c.n == "RidgeW" then Landmarks.AMBER_RIDGE_YAW else nil)
	end
	-- fallen rocks in two small clumps at the natural feet
	for i, c in { { x = -46, z = -19, n = 3 }, { x = 1, z = -48, n = 2 } } do
		for k = 1, c.n do
			local a = rng:NextNumber() * math.pi * 2
			local rr = if k == 1 then 0 else 2 + rng:NextNumber() * 1.2
			stone(
				hill,
				`Fallen{i}_{k}`,
				c.x + math.cos(a) * rr,
				0,
				c.z + math.sin(a) * rr,
				(if k == 1 then 3.2 else 1.8) * (0.85 + rng:NextNumber() * 0.3),
				if k == 1 then rockDark else rockLit
			)
		end
	end
	-- a snow field on the summit west of the adit's rock (the rock fills the summit's middle, spec rev 146)
	snowCap(hill, "SummitSnow", CFrame.new(-19, Quarry.SUMMIT, -19.5) * CFrame.Angles(0, 0.03, 0), 8, 5.5)
	-- loose rock on the summit: behind the adit's rock and at the east end of the plank walk
	for i, c in { { x = 4, z = -30 }, { x = 12.5, z = -1.5 } } do
		for k = 1, 2 do
			local a = rng:NextNumber() * math.pi * 2
			local rr = if k == 1 then 0 else 1.3
			stone(
				hill,
				`SummitRock{i}_{k}`,
				c.x + math.cos(a) * rr,
				Quarry.SUMMIT,
				c.z + math.sin(a) * rr,
				if k == 1 then 1.8 else 1.1,
				if k == 1 then rockDark else rockLit
			)
		end
	end

	-- the cut: three benches of fresh rock under the summit's cut face, each of three or four blocks whose
	-- fronts, heights and headings differ (review 1: full-width benches with parallel edges read as a
	-- ziggurat); the west ends run into the ridge's crags, the east ends step down towards the spur. The
	-- blocks that carry stairs (A2, A3, B2, C2) are not turned.
	local cutM = arch(m, "Cut", "quarry benches cut into the hill")
	local SLABS: { QSlab } = {
		{ n = "BenchA1", x0 = -24, x1 = -9, z0 = -8, z1 = 22.5, top = 5.0, yaw = 0.09, c = cut },
		{ n = "BenchA2", x0 = -10, x1 = 14, z0 = -9, z1 = 24.5, top = 7.4, yaw = -0.015, c = cut2 },
		{ n = "BenchA3", x0 = 12, x1 = 28, z0 = -10, z1 = 25.5, top = 7.8, yaw = 0, c = cut },
		{ n = "BenchA4", x0 = 27.5, x1 = 32.5, z0 = -9, z1 = 12, top = 4.0, yaw = -0.12, c = cut2 },
		{ n = "BenchB1", x0 = -18, x1 = -3, z0 = -10, z1 = 18.5, top = 11.6, yaw = 0.1, c = cut },
		{ n = "BenchB2", x0 = -4, x1 = 20.5, z0 = -11, z1 = 15.5, top = 14.5, yaw = 0, c = cut2 },
		{ n = "BenchB3", x0 = 19, x1 = 26.5, z0 = -10, z1 = 10.5, top = 10.2, yaw = -0.14, c = cut },
		{ n = "BenchC0", x0 = -22, x1 = -13, z0 = -12, z1 = 3.0, top = 17.6, yaw = 0.12, c = cut },
		{ n = "BenchC1", x0 = -14, x1 = 2, z0 = -12, z1 = 9.5, top = 21.0, yaw = 0.04, c = cut2 },
		{ n = "BenchC2", x0 = 0, x1 = 20, z0 = -13, z1 = 7.0, top = 21.5, yaw = 0, c = cut },
		{ n = "BenchC3", x0 = 18, x1 = 24.5, z0 = -13, z1 = 3.5, top = 17.4, yaw = -0.1, c = cut2 },
	}
	local slab: { [string]: { cf: CFrame, s: Vector3 } } = {}
	for _, s in SLABS do
		local size = Vector3.new(s.x1 - s.x0, s.top + 1, s.z1 - s.z0)
		local cf = CFrame.new((s.x0 + s.x1) / 2, (s.top - 1) / 2, (s.z0 + s.z1) / 2) * CFrame.Angles(0, s.yaw, 0)
		slab[s.n] = { cf = cf, s = size }
		P(cutM, s.n, size, cf, s.c, SAND)
	end
	-- the summit's cut face: a skin of fresh rock 0.15 proud of the natural summit's front (its west end
	-- left natural, behind the ridge's buttress)
	slab.Face = { cf = CFrame.new(-1.1, 22.95, -0.675), s = Vector3.new(29.8, 9.9, 1.65) }
	P(cutM, "SummitFace", slab.Face.s, slab.Face.cf, cut, SAND)
	-- a point on a slab's front (+z) or east (+x) face: `u` along it, absolute height `y`, `out` off it
	local function onFace(name: string, east: boolean?, u: number, y: number, out: number): CFrame
		local q = slab[name]
		local ly = y - q.cf.Y
		if east then
			return q.cf * CFrame.new(q.s.X / 2 + out, ly, u) * CFrame.Angles(0, math.rad(90), 0)
		end
		return q.cf * CFrame.new(u, ly, q.s.Z / 2 + out)
	end
	-- darker strata: rock layers at the same heights through the whole cut, so a layer runs on across
	-- neighbouring blocks (review 2: short staggered pieces per face read as brick courses). On each face a
	-- layer is one or two long lengths, 1.2-1.6 studs thick and slightly off level; a face shows the layers
	-- that lie between the top below it (`lo`) and its own top.
	local LAYERS = { 1.9, 4.5, 9.0, 11.8, 16.3, 19.1, 23.4, 26.1 }
	local FACES: { QFace } = {
		{ s = "BenchA1", u0 = -6.5, u1 = 6.5, lo = 0, top = 5.0 },
		{ s = "BenchA2", u0 = -11, u1 = 11, lo = 0, top = 7.4 },
		{ s = "BenchA3", u0 = -7, u1 = 7, lo = 0, top = 7.8 },
		{ s = "BenchA3", east = true, u0 = 5.6, u1 = 17.5, lo = 0, top = 7.8 },
		{ s = "BenchA4", u0 = -2, u1 = 2, lo = 0, top = 4.0 },
		{ s = "BenchB1", u0 = -6.5, u1 = 6.5, lo = 5.0, top = 11.6 },
		{ s = "BenchB2", u0 = -11.5, u1 = 11.5, lo = 7.4, top = 14.5 },
		{ s = "BenchB3", u0 = -3, u1 = 3, lo = 7.8, top = 10.2 },
		{ s = "BenchC0", u0 = -3.5, u1 = 3.5, lo = 11.6, top = 17.6 },
		{ s = "BenchC1", u0 = -7, u1 = 7, lo = 11.6, top = 21.0 },
		{ s = "BenchC2", u0 = -9, u1 = 9, lo = 14.5, top = 21.5 },
		{ s = "BenchC3", u0 = -2.5, u1 = 2.5, lo = 10.2, top = 17.4 },
		{ s = "Face", u0 = -14, u1 = 14, lo = 21, top = 28 },
	}
	local band = 0
	for _, f in FACES do
		for _, y in LAYERS do
			if y < f.lo + 0.8 or y > f.top - 0.9 then
				continue
			end
			local width = f.u1 - f.u0
			local u0 = f.u0 + 0.3 + rng:NextNumber() * 0.5
			local u1 = f.u1 - 0.3 - rng:NextNumber() * 0.5
			local cuts = { u0, u1 }
			if width >= 12 then
				-- one break somewhere in the middle half
				local at = u0 + (u1 - u0) * (0.3 + rng:NextNumber() * 0.4)
				local gap = 0.6 + rng:NextNumber() * 1.0
				cuts = { u0, at - gap / 2, at + gap / 2, u1 }
			end
			local h = 1.2 + rng:NextNumber() * 0.4
			for k = 1, #cuts, 2 do
				local a, c = cuts[k], cuts[k + 1]
				band += 1
				P(
					cutM,
					`Strata{band}`,
					Vector3.new(c - a, h, 0.3),
					onFace(f.s, f.east, (a + c) / 2, y, 0.03) * CFrame.Angles(0, 0, (rng:NextNumber() - 0.5) * 0.05),
					if band % 2 == 0 then strata else shade(strata, 1.06),
					SAND
				)
			end
		end
	end
	-- amber in the faces: four clusters of chunky nodules set half into the rock along short veins, matte
	-- deep orange with one glowing core each (review 2: turned cubes read as yellow stickers floating in
	-- front of the face, and Neon glared lemon-yellow)
	local NODES: { QNodes } = {
		{ s = "BenchA2", u = 4, y = 3.2, n = 4, ang = 0.6, light = true },
		{ s = "BenchA3", east = true, u = 12, y = 3.2, n = 4, ang = -0.5 },
		{ s = "BenchB2", u = 6, y = 10.4, n = 4, ang = -0.4 },
		{ s = "Face", u = 8.1, y = 24.8, n = 4, ang = 0.4 },
	}
	for c, v in NODES do
		local core: Part? = nil
		for i = 1, v.n do
			local t = (i - 1) * 1.15 * (if i % 2 == 0 then 1 else -1)
			local jit = (rng:NextNumber() - 0.5) * 0.6
			local size = if i == 1
				then Vector3.new(1.9, 1.5, 1.3) * (0.9 + rng:NextNumber() * 0.2)
				else Vector3.new(1.1, 0.85, 1.0) * (0.8 + rng:NextNumber() * 0.4)
			local piece = P(
				cutM,
				`Amber{c}_{i}`,
				size,
				onFace(
					v.s,
					v.east,
					v.u + math.cos(v.ang) * t - math.sin(v.ang) * jit,
					v.y + math.sin(v.ang) * t + math.cos(v.ang) * jit,
					0
				)
					* CFrame.Angles(
						(rng:NextNumber() - 0.5) * 0.4,
						(rng:NextNumber() - 0.5) * 0.4,
						rng:NextNumber() * math.pi / 2
					),
				if i == 1 then amber elseif i % 2 == 0 then amberMid else amberDeep,
				if i == 1 then M.Neon else SP
			)
			if i == 1 then
				core = piece
			end
		end
		if v.light and core then
			local glow = Instance.new("PointLight")
			glow.Color = amber
			glow.Range = 9
			glow.Brightness = 0.6
			glow.Parent = core
		end
	end
	-- broken lips: chunks of fresh rock half off the bench edges
	for i, r in
		{
			{ x = -11, z = 21.9, y = 5.0, s = Vector3.new(2.2, 1.1, 1.8), a = Vector3.new(-0.12, 1.2, 0.08) },
			{ x = -6, z = 24.4, y = 7.4, s = Vector3.new(3.0, 1.5, 2.2), a = Vector3.new(0.1, 0.4, -0.12) },
			{ x = 27.3, z = 23.2, y = 7.8, s = Vector3.new(2.4, 1.2, 2.6), a = Vector3.new(0.12, -0.5, 0.1) },
			{ x = -5.5, z = 17.9, y = 11.6, s = Vector3.new(2.8, 1.4, 2.2), a = Vector3.new(0.14, 0.8, 0.1) },
			{ x = 17.5, z = 15.0, y = 14.5, s = Vector3.new(2.6, 1.3, 2.0), a = Vector3.new(-0.08, 0.6, 0.12) },
			{ x = -4.5, z = 9.4, y = 21.0, s = Vector3.new(2.4, 1.2, 2.0), a = Vector3.new(-0.1, 0.3, -0.14) },
			{ x = 16, z = 6.9, y = 21.5, s = Vector3.new(2.2, 1.1, 1.8), a = Vector3.new(0.12, 1.4, 0.1) },
			{ x = -15.6, z = 0.1, y = Quarry.SUMMIT, s = Vector3.new(2.4, 1.4, 2.0), a = Vector3.new(0.1, 0.5, -0.1) },
		}
	do
		P(cutM, `Lip{i}`, r.s, seat(r.s, r.x, r.y, r.z, r.a, 0.6), if i % 2 == 0 then cut2 else cut, SAND)
	end
	-- rubble at the foot of the faces, in small clumps (on the ground or the bench below)
	local pile = 0
	for _, c in
		{
			{ x = -12.5, z = 25.3, y = 0, n = 3 },
			{ x = 2.5, z = 26.6, y = 0, n = 2 },
			{ x = 29.6, z = 23, y = 0, n = 2 },
			{ x = -12.5, z = 20.5, y = 5.0, n = 2 },
			{ x = 24.5, z = 16.5, y = 7.8, n = 2 },
			{ x = -16.5, z = 8, y = 11.6, n = 2 },
			{ x = -1.5, z = 11.5, y = 14.5, n = 2 },
			{ x = -10, z = 7, y = 21.0, n = 3 },
			{ x = 14.5, z = 4.2, y = 21.5, n = 2 },
		}
	do
		for k = 1, c.n do
			pile += 1
			local a = rng:NextNumber() * math.pi * 2
			local r = if k == 1 then 0 else 0.9 + rng:NextNumber() * 0.9
			stone(
				cutM,
				`Rubble{pile}`,
				c.x + math.cos(a) * r,
				c.y,
				c.z + math.sin(a) * r * 0.6,
				(if k == 1 then 1.7 else 1.1) * (0.8 + rng:NextNumber() * 0.4),
				if pile % 4 == 0 then rockLit elseif pile % 2 == 0 then cut2 else cut
			)
		end
	end
	-- snow on the flat bench tops in uneven caps, set in from the edges and off the stairs
	for i, s in
		{
			{ x = 21.5, z = 20, y = 7.8, sx = 6.4, sz = 4.2, yaw = -0.05 },
			{ x = 30, z = 4, y = 4.0, sx = 3.2, sz = 5.4, yaw = -0.1 },
			{ x = -7, z = 14.5, y = 11.6, sx = 3.6, sz = 2.8, yaw = 0.16 },
			{ x = 23, z = 3, y = 10.2, sx = 3.6, sz = 5.4, yaw = -0.2 },
			{ x = -17, z = -1, y = 17.6, sx = 3.6, sz = 4.6, yaw = 0.18 },
			{ x = 10.5, z = 3, y = 21.5, sx = 6.4, sz = 3.6, yaw = -0.05 },
		}
	do
		snowCap(cutM, `Snow{i}`, CFrame.new(s.x, s.y, s.z) * CFrame.Angles(0, s.yaw, 0), s.sx, s.sz)
	end

	-- miners' timber: four flights against the faces with landings on the bench above, handrails on the
	-- open side; plank walks; a ladder. Treads rise under a stud (the character steps up them).
	local timber = arch(m, "Timberwork", "miners' timber stairs, landings, plank walks and a ladder")
	local G = 1.35 -- tread going
	-- a flight against the face at `zf` from the top `y0` (foot at `xa`, rising towards `s` = +1 / -1 in x)
	-- to the bench top `y1`; `yPost`: the top the landing's outer post stands on
	local function flight(
		name: string,
		xa: number,
		s: number,
		zf: number,
		y0: number,
		y1: number,
		n: number,
		yPost: number
	)
		local yL = y1 + 0.3
		local r = (yL - y0) / n
		local th = math.atan(r / G)
		for k = 1, n - 1 do
			P(
				timber,
				`{name}Tread{k}`,
				Vector3.new(G + 0.12, 0.35, 3.8),
				CFrame.new(xa + s * (k - 0.5) * G, y0 + k * r - 0.175, zf + 2),
				if k % 2 == 0 then wood else woodLit,
				SP
			)
		end
		local l0, l1 = (n - 1) * G - 0.1, (n - 1) * G + 4
		P(
			timber,
			`{name}Landing`,
			Vector3.new(l1 - l0, 0.3, 7.1),
			CFrame.new(xa + s * (l0 + l1) / 2, yL - 0.15, zf + 0.55),
			woodLit,
			SP
		)
		-- the stringers' top edge meets each tread's underside at its middle
		local function edge(t: number): number
			return y0 + t * r / G + 0.5 * r - 0.35
		end
		-- two stringers set in under the treads (Studio review 2026-12-09, V33: the inner one lay against the
		-- face, out of sight, so the treads seemed to hang from one); the treads overhang each by 0.3
		local t0, t1 = -0.5, (n - 1) * G + 0.2
		local drop = 0.4 / math.cos(th)
		for k, z in { zf + 0.55, zf + 3.45 } do
			P(
				timber,
				`{name}Stringer{k}`,
				Vector3.new((t1 - t0) / math.cos(th), 0.8, 0.3),
				CFrame.new(xa + s * (t0 + t1) / 2, edge((t0 + t1) / 2) - drop, z) * CFrame.Angles(0, 0, s * th),
				woodDark,
				SP
			)
		end
		-- the handrail on the open side, its posts against the treads' ends (V33: at 3.95 they cut 0.1 into
		-- the treads at the foot)
		local zr = zf + 4.05
		local ta, tb = 0.7, (n - 1) * G - 0.6
		for k, t in { ta, tb } do
			P(
				timber,
				`{name}Post{k}`,
				Vector3.new(0.3, 3.7, 0.3),
				CFrame.new(xa + s * t, edge(t) + 1.55, zr),
				woodDark,
				SP
			)
		end
		span(
			timber,
			`{name}Rail`,
			Vector3.new(xa + s * (ta - 0.2), edge(ta - 0.2) + 3.25, zr),
			Vector3.new(xa + s * (tb + 0.2), edge(tb + 0.2) + 3.25, zr),
			0.2, -- thinner than the 0.3 posts (0.25 left 0.025 between their faces)
			wood
		)
		-- the landing's outer corner stands on a post
		P(
			timber,
			`{name}LandingPost`,
			Vector3.new(0.4, yL - 0.2 - yPost, 0.4),
			CFrame.new(xa + s * (l1 - 0.3), (yL - 0.3 + yPost - 0.1) / 2, zf + 3.8),
			woodDark,
			SP
		)
		-- rock packed under the upper part of the flight in two steps, so nobody walks in under the treads
		-- and gets wedged where the headroom shrinks (Play check: the navigator walked under flight 2);
		-- what stays open above the packing is too low to stand in
		local L = (n - 1) * G
		for k, span2 in { { 0.4, 0.7 }, { 0.7, 1 } } do
			local pa, pb = span2[1] * L, math.min(span2[2] * L, L - 0.2)
			local kt = math.floor(pa / G) + 1 -- the tread over the packing's low end
			local topY = y0 + kt * r - 0.4
			P(
				timber,
				`{name}Packing{k}`,
				-- between the stringers (0.05 clear of each)
				Vector3.new(pb - pa, topY - (yPost - 0.1), if k == 1 then 2.5 else 2.4),
				CFrame.new(xa + s * (pa + pb) / 2, (topY + yPost - 0.1) / 2, zf + 2),
				if k == 1 then rockDark else shade(rockDark, 0.92),
				SAND
			)
		end
	end
	flight("Flight1", 27, -1, 25.5, 0, 7.8, 9, 0) -- ground to bench A, the foot on the path side
	-- the foot 2.5 east of bench B1's turned corner (it reaches x -1.6 at the flight's z): at x -1 the
	-- corner's rock filled the foot (LogicLint blocked, world lint debt 2026-12-09); the pocket between them
	-- is 3.1 wide on bench A, so a player turns onto the first tread from the plank walk
	flight("Flight2", 1.5, 1, 15.5, 7.4, 14.5, 8, 7.4)
	flight("Flight3", 14, -1, 7.0, 14.5, 21.5, 8, 14.5)
	flight("Flight4", 0, -1, 0.15, 21.5, Quarry.SUMMIT, 8, 21.0) -- to the summit, west of the adit
	-- plank walks: along bench A from the first landing to the second flight, and on the summit's front
	-- from the last landing to the adit
	for k, w in
		{
			{ x0 = -3.3, x1 = 11.4, z = 20.35, y = 7.4 },
			{ x0 = -3.6, x1 = 10.8, z = 21.35, y = 7.4 },
			{ x0 = -2.9, x1 = 11.6, z = 22.35, y = 7.4 },
			{ x0 = -9.2, x1 = 7.3, z = -3.0, y = Quarry.SUMMIT },
			{ x0 = -9.0, x1 = 6.8, z = -2.0, y = Quarry.SUMMIT },
			{ x0 = -9.25, x1 = 7.6, z = -1.0, y = Quarry.SUMMIT },
		}
	do
		P(
			timber,
			`Plank{k}`,
			Vector3.new(w.x1 - w.x0, 0.3, 0.9),
			CFrame.new((w.x0 + w.x1) / 2, w.y + 0.15, w.z + 0.45),
			if k % 2 == 0 then wood else woodLit,
			SP
		)
	end
	-- the landing in front of the adit (spec rev 146, owner "let's make this bigger"): three wide boards
	-- from the portal to the summit walk, so the walk widens into a deck about 13 by 6 before the mouth
	for k, w in
		{
			{ x0 = -6.0, x1 = 7.0, z = -6.3 },
			{ x0 = -6.6, x1 = 7.5, z = -5.2 },
			{ x0 = -5.4, x1 = 7.2, z = -4.1 },
		}
	do
		P(
			timber,
			`Landing{k}`,
			Vector3.new(w.x1 - w.x0, 0.3, 1),
			CFrame.new((w.x0 + w.x1) / 2, Quarry.SUMMIT + 0.15, w.z + 0.5),
			if k % 2 == 0 then woodLit else wood,
			SP
		)
	end
	-- a ladder leaning on bench B's edge from bench A, east of the second landing
	local la, lb = Vector3.new(0, 7.7, 17.4), Vector3.new(0, 14.9, 15.6)
	for k, x in { 16.5, 17.9 } do
		span(timber, `LadderRail{k}`, la + Vector3.new(x, 0, 0), lb + Vector3.new(x, 0, 0), 0.28, woodDark)
	end
	for k = 1, 5 do
		local q = la:Lerp(lb, (k - 0.35) / 5.4)
		P(timber, `LadderRung{k}`, Vector3.new(1.6, 0.2, 0.2), CFrame.new(17.2, q.Y, q.Z), wood, SP)
	end

	-- the mine adit in the summit rock (spec rev 140's design; spec rev 146, owner 2026-12-08 "let's make this
	-- bigger": the mouth was barely taller than an avatar and the summit had no main feature). The adit is
	-- rev 140's scaled up: the cross-section doubles and the depth grows by half, so the mouth is 9.6 wide
	-- and 11.3 high under the lintel (over two avatars) and the tunnel runs 15 studs into the rock. The
	-- rock mass round it (two cheeks, a back cheek, a roof slab, a back wall, a crown, a brow over the
	-- lintel and a leaning spire, tilted rocks over the boxes' corners) rises about 24 studs over the
	-- summit, the hill's highest point, so the adit reads as the goal of the climb. Inside: a dark earth
	-- floor, plank linings, a ceiling and a black back, three timber sets receding into the dark (each
	-- darker than the last), a lantern under the middle one, rubble and planks at the back. A timber portal
	-- with corner braces frames the mouth; a plank landing in front of it joins the summit walk (Timberwork).
	-- Nobody walks in past the first set (an invisible seal). Every lining stands 0.2 off the rock it covers
	-- (CoplanarLint). `AF`: the mouth's centre on the summit in the quarry frame (u across the mouth, v out
	-- of the hill: the portal's plane is v = 0).
	local mine = arch(m, "Mine", "mine adit in the summit rock")
	local AF = Quarry.ADIT
	local topY = Quarry.SUMMIT
	local floorY = topY + 0.2
	local knollLit = shade(rock, 1.12)
	local function A(
		name: string,
		size: Vector3,
		u: number,
		y: number,
		v: number,
		turn: number,
		color: Color3,
		mat: Enum.Material
	): Part
		return P(mine, name, size, AF * CFrame.new(u, y + size.Y / 2, v) * CFrame.Angles(0, turn, 0), color, mat)
	end
	-- the rock mass: the cheeks either side of the tunnel (their faces 5.2 off its axis), a back cheek, the
	-- roof slab over the tunnel, the back wall behind it and a crown on the roof
	A("KnollL", Vector3.new(8.2, 11.6, 8.4), -9.3, topY, -4.7, 0, rock, SAND)
	A("KnollLB", Vector3.new(10.1, 14.2, 9.3), -10.35, topY, -13.15, 0, shade(rock, 0.92), SAND)
	A("KnollR", Vector3.new(7.4, 12.4, 17.4), 8.9, topY, -9.2, 0, knollLit, SAND)
	A("Roof", Vector3.new(13.6, 4.8, 17.6), 0, topY + 11.6, -8.8, 0, knollLit, SAND)
	A("Back", Vector3.new(28, 14.8, 5.8), -0.4, topY, -18.05, 0, rock, SAND)
	local crownSize = Vector3.new(10.8, 2.8, 8.7)
	P(
		mine,
		"Crown",
		crownSize,
		settle(AF * CFrame.new(0, topY + 16.4, 0), crownSize, Vector3.new(0.07, 0.08, -0.06), 0.8, -11.96),
		rock,
		SAND
	)
	-- tilted rocks resting on the summit and on the mass's tops break the boxes' edges and corners (review
	-- round 1 of rev 140: "a square shed on the top tier"; adit review 1 of rev 146: the crown and back read
	-- as boxes, a thin spire as a chimney); the brow overhangs the lintel, a thick leaning spire is the
	-- hill's highest point and two slabs lean on the back wall. Rocks on the summit lean little, so the mass
	-- stays grounded (SpatialAudit).
	for i, r in
		{
			{ s = Vector3.new(7, 8.6, 6.4), top = 0, u = -12.6, v = -2.4, a = Vector3.new(0.05, 0.35, -0.06) },
			{ s = Vector3.new(7.6, 6, 7), top = 11.6, u = -9.8, v = -5.4, a = Vector3.new(0.15, -0.4, 0.1) },
			{ s = Vector3.new(6, 5, 5.4), top = 14.2, u = -11.5, v = -14.2, a = Vector3.new(-0.12, 0.9, 0.16) },
			{ s = Vector3.new(5.6, 7.2, 5.8), top = 0, u = 10.8, v = -2.4, a = Vector3.new(-0.05, -0.3, 0.06) },
			{ s = Vector3.new(7.6, 6, 8.4), top = 12.4, u = 9.2, v = -8.2, a = Vector3.new(-0.12, 0.5, -0.15) },
			{ s = Vector3.new(10, 4.4, 7.6), top = 16.4, u = -1.2, v = -3, a = Vector3.new(0.1, 0.25, 0.06) },
			{ s = Vector3.new(12, 7.2, 6.4), top = 14.8, u = -7.4, v = -18.2, a = Vector3.new(0.14, -0.2, 0.2) },
			{ s = Vector3.new(9.2, 6, 5.8), top = 14.8, u = 7.4, v = -17.8, a = Vector3.new(-0.18, 0.6, -0.12) },
			{ s = Vector3.new(8.4, 7, 7.4), top = 16.4, u = -3.6, v = -13.2, a = Vector3.new(0.16, 0.4, -0.12) },
			{ s = Vector3.new(9, 9.6, 5), top = 0, u = -8, v = -22.6, a = Vector3.new(0.05, -0.25, 0.04) },
			{ s = Vector3.new(7.4, 8, 5.4), top = 0, u = 9.5, v = -22.4, a = Vector3.new(-0.04, 0.35, 0.05) },
		}
	do
		P(
			mine,
			`Rock{i}`,
			r.s,
			settle(AF * CFrame.new(0, topY + r.top, 0), r.s, r.a, r.u, r.v),
			if i % 3 == 0 then shade(rock, 0.9) elseif i % 3 == 1 then knollLit else rock,
			SAND
		)
	end
	-- snow drifted on the east cheek's top against the back wall
	snowCap(mine, "MassSnow", AF * CFrame.new(9.2, topY + 12.4, -14.6) * CFrame.Angles(0, -0.06, 0), 5.2, 4.6)
	-- the tunnel's skin: floor (from the portal's front to the black back), linings, ceiling and the back
	A("Floor", Vector3.new(9.6, 0.2, 15.6), 0, topY, -7.2, 0, hex("#2C2119"), SP)
	for side = -1, 1, 2 do
		A(`Lining{side}`, Vector3.new(0.4, 11, 14.2), side * 4.8, floorY, -7.83, 0, hex("#2C1E15"), SP)
	end
	A("Ceiling", Vector3.new(9.2, 0.4, 14.2), 0, topY + 11, -7.83, 0, hex("#1C130D"), SP)
	A("DarkBack", Vector3.new(9.4, 11, 0.4), 0, topY + 0.1, -14.9, 0, hex("#140F0C"), SP)
	-- three timber sets receding into the dark, each darker than the one in front; the skin, the rubble and
	-- a short lantern light keep the tunnel dark behind the second set (adit review 1: an evenly lit room)
	local setWood = hex("#6A4226")
	for k, sv in { -3.99, -8.05, -11.82 } do
		local c = shade(setWood, 1 - k * 0.25)
		for side = -1, 1, 2 do
			A(`Set{k}Post{side}`, Vector3.new(1, 9.44, 1), side * 4.1, floorY, sv, 0, c, SP)
		end
		A(`Set{k}Cap`, Vector3.new(9.2, 1, 0.87), 0, floorY + 9.44, sv, 0, c, SP)
	end
	-- a lantern hangs from the middle set's cap: the warm light that shows the tunnel's depth
	A("LanternChain", Vector3.new(0.2, 1.2, 0.2), 0, floorY + 8.24, -8.05, 0, hex("#2A2A30"), M.Metal)
	A("LanternCap", Vector3.new(1.2, 0.4, 1.2), 0, floorY + 7.84, -8.05, 0, hex("#2A2A30"), M.Metal)
	local lanternGlass =
		A("LanternGlass", Vector3.new(0.9, 1.2, 0.9), 0, floorY + 6.64, -8.05, 0, hex("#FFB050"), M.Neon)
	A("LanternBase", Vector3.new(1.1, 0.24, 1.1), 0, floorY + 6.4, -8.05, 0, hex("#2A2A30"), M.Metal)
	local lanternLight = Instance.new("PointLight")
	lanternLight.Color = hex("#FFB050")
	lanternLight.Range = 9
	lanternLight.Brightness = 1
	lanternLight.Parent = lanternGlass
	-- rubble fallen at the back and two old planks (one leaning on the wall, one on the floor)
	for i, r in
		{
			{ s = Vector3.new(4.4, 2.8, 2.6), u = -2.6, y = 0, v = -13.4, a = Vector3.new(0.12, 0.4, 0.1) },
			{ s = Vector3.new(3.6, 2.4, 2.3), u = 2.6, y = 0, v = -13.7, a = Vector3.new(-0.1, 1.1, 0.14) },
			{ s = Vector3.new(2.8, 2, 1.9), u = 0.2, y = 1.8, v = -14, a = Vector3.new(0.18, 0.7, -0.12) },
			{ s = Vector3.new(2.2, 1.6, 1.45), u = 2.8, y = 0, v = -10.95, a = Vector3.new(-0.14, 2.1, 0.1) },
		}
	do
		P(
			mine,
			`Rubble{i}`,
			r.s,
			AF * CFrame.new(r.u, floorY + r.y + r.s.Y / 2 - 0.2, r.v) * CFrame.Angles(r.a.X, r.a.Y, r.a.Z),
			if i % 2 == 0 then shade(rock, 0.6) else shade(rock, 0.7),
			SAND
		)
	end
	P(
		mine,
		"PlankLeaning",
		Vector3.new(0.4, 8.4, 1.3),
		AF * CFrame.new(-3.8, floorY + 4.1, -10.1) * CFrame.Angles(0, 0.1, math.rad(12)),
		hex("#7A5838"),
		SP
	)
	P(
		mine,
		"PlankFloor",
		Vector3.new(6.4, 0.3, 1),
		AF * CFrame.new(0.8, floorY + 0.15, -2.7) * CFrame.Angles(0, 0.45, 0),
		shade(hex("#7A5838"), 0.85),
		SP
	)
	-- the portal at the mouth: two posts, a lintel set into the roof slab and corner braces (smooth timber
	-- like the stairs: texture shading is for small props only)
	for side = -1, 1, 2 do
		A(`Post{side}`, Vector3.new(1.8, 11.52, 1.3), side * 5.7, topY, 0, 0, setWood, SP)
		P(
			mine,
			`Brace{side}`,
			Vector3.new(0.9, 3.8, 0.9),
			AF * CFrame.new(side * 3.7, topY + 10.1, 0) * CFrame.Angles(0, 0, side * math.rad(45)),
			hex("#4A2E1C"),
			SP
		)
	end
	A("Lintel", Vector3.new(15.2, 1.8, 1.6), 0, topY + 11.52, 0, 0, setWood, SP)
	-- nobody walks in past the first set
	Kit.part(
		mine,
		"Seal",
		Vector3.new(9.6, 11, 0.4),
		W(AF * CFrame.new(0, floorY + 5.5, -6)),
		hex("#140F0C"),
		{ transparency = 1, query = false, touch = false }
	)
	Props.lamp(
		mine,
		"MineLamp",
		W(AF * CFrame.new(9, topY, 3.2)).Position,
		d * Quarry.TURN,
		1.35,
		Scenery.STYLE.amber.props
	)

	-- quarry dressing in clumps of uneven size at the foot (each a prop with its own PropKind)
	local function prop(name: string, kind: string, x: number, z: number, yaw: number): (Model, CFrame)
		local o = Kit.model(m, name)
		o:SetAttribute("PropKind", kind)
		local f = CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)
		o.WorldPivot = W(f)
		return o, f
	end
	-- a stack of cut blocks on two skids
	local function cutBlocks(name: string, x: number, z: number, yaw: number, s: number)
		local o, F = prop(name, "CutBlocks", x, z, yaw)
		P(o, "Skid1", Vector3.new(0.5, 0.4, 4.6) * s, F * CFrame.new(-1 * s, 0.2 * s, 0), woodDark, SP)
		P(o, "Skid2", Vector3.new(0.5, 0.44, 4.4) * s, F * CFrame.new(1.1 * s, 0.22 * s, 0.2 * s), woodDark, SP)
		P(
			o,
			"BlockA",
			Vector3.new(3, 2.2, 2.4) * s,
			F * CFrame.new(-0.2 * s, 1.5 * s, -1.1 * s) * CFrame.Angles(0, 0.04, 0),
			cut,
			SAND
		)
		P(
			o,
			"BlockB",
			Vector3.new(2.8, 2, 2.3) * s,
			F * CFrame.new(0.3 * s, 1.44 * s, 1.3 * s) * CFrame.Angles(0, -0.06, 0),
			cut2,
			SAND
		)
		P(
			o,
			"BlockC",
			Vector3.new(2.6, 1.8, 2.2) * s,
			F * CFrame.new(0.1 * s, 3.5 * s, 0.1 * s) * CFrame.Angles(0, 0.35, 0),
			cut,
			SAND
		)
	end
	-- a raw amber chunk set aside on a bed of rock: three tilted crystals, one of them glowing (review 1:
	-- one big lemon Neon block glared like a sticker); tilted, so no snow lid lands on them
	local function rawAmber(name: string, x: number, z: number, yaw: number, s: number, glow: boolean)
		local o, F = prop(name, "RawAmber", x, z, yaw)
		P(
			o,
			"Bed",
			Vector3.new(3.2, 0.8, 2.7) * s,
			F * CFrame.new(0, 0.2 * s, 0) * CFrame.Angles(0.05, 0.3, -0.04),
			rockLit,
			SAND
		)
		P(
			o,
			"Chunk1",
			Vector3.new(1.6, 2.4, 1.4) * s,
			F * CFrame.new(-0.4 * s, 1.45 * s, 0.1 * s) * CFrame.Angles(0.3, 0.4, 0.28),
			amberMid,
			SP
		)
		local core = P(
			o,
			"Chunk2",
			Vector3.new(1.1, 1.7, 1) * s,
			F * CFrame.new(0.75 * s, 1.15 * s, -0.4 * s) * CFrame.Angles(-0.25, 1.2, -0.3),
			amber,
			M.Neon
		)
		P(
			o,
			"Chunk3",
			Vector3.new(1, 1, 0.9) * s,
			F * CFrame.new(-0.2 * s, 0.75 * s, -0.95 * s) * CFrame.Angles(0.35, 2.1, 0.15),
			amberDeep,
			SP
		)
		if glow then
			local light = Instance.new("PointLight")
			light.Color = amber
			light.Range = 10
			light.Brightness = 0.9
			light.Parent = core
		end
	end
	-- the derrick yard on the path side: a timber derrick lifting a cut block off bench A, its winch,
	-- a stack of blocks, raw amber, an amber crate and a wheelbarrow
	do
		-- an A-frame derrick 1.6 times the first one's size (review 1: a 13-stud pole read as a stick
		-- against the rock and its block was lost)
		local k = 1.6
		local o, F = prop("Derrick", "Derrick", 35, 18.5, 0.15)
		local function at(x: number, y: number, z: number): CFrame
			return F * CFrame.new(x * k, y * k, z * k)
		end
		local function v(x: number, y: number, z: number): Vector3
			return F * Vector3.new(x * k, y * k, z * k)
		end
		P(o, "SillA", Vector3.new(7, 0.6, 0.8) * k, at(0.6, 0.3, 0), woodDark, SP)
		P(o, "SillB", Vector3.new(0.8, 0.7, 6.2) * k, at(0.15, 0.35, 0.3), woodDark, SP)
		-- two legs from the sill's ends meet under the cap; a cross brace between them
		span(o, "LegA", v(0.15, 0.5, -2.4), v(0, 12.9, 0), 0.75 * k, wood)
		span(o, "LegB", v(0.15, 0.5, 2.9), v(0, 12.9, 0), 0.75 * k, wood)
		span(o, "Brace", v(0.12, 5, -1.7), v(0.12, 5, 2.1), 0.4 * k, woodDark)
		P(o, "MastCap", Vector3.new(1.2, 0.6, 1.6) * k, at(0, 13.1, 0), woodDark, SP)
		-- the boom from a heel block on the sill, raised to 52 degrees over the bench
		P(o, "Heel", Vector3.new(1, 1, 1) * k, at(-0.45, 1.1, 0), woodDark, SP)
		local foot = Vector3.new(-0.45, 1.6, 0)
		local tip = foot + Vector3.new(-math.cos(math.rad(52)), math.sin(math.rad(52)), 0) * 14
		span(o, "Boom", v(foot.X, foot.Y, 0), v(tip.X, tip.Y, 0), 0.7 * k, wood)
		span(o, "Stay", v(0, 13, 0), v(tip.X, tip.Y, 0), 0.16 * k, rope)
		span(o, "BackStay", v(0.2, 12.9, 0), v(6.2, 0.4, 1.8), 0.16 * k, rope)
		P(o, "Stake", Vector3.new(0.45, 1.1, 0.45) * k, at(6.2, 0.25, 1.8), woodDark, SP)
		-- the hoist: a rope, a hook and a cut block in a sling, just lifted off the bench
		local blockY = 6.75
		P(o, "Rope", Vector3.new(0.16, tip.Y + 0.15 - 8.3, 0.16) * k, at(tip.X, (tip.Y + 0.15 + 8.3) / 2, 0), rope, SP)
		P(o, "Hook", Vector3.new(0.5, 0.6, 0.5) * k, at(tip.X, blockY + 1.33, 0), iron, M.Metal)
		P(o, "Block", Vector3.new(2.4, 2, 2.2) * k, at(tip.X, blockY, 0) * CFrame.Angles(0, 0.2, 0), cut, SAND)
		P(o, "Sling", Vector3.new(2.56, 2.14, 0.3) * k, at(tip.X, blockY, 0) * CFrame.Angles(0, 0.2, 0), rope, SP)
		-- the winch at the legs' foot
		P(
			o,
			"Drum",
			Vector3.new(1.4, 1, 1) * k,
			at(1.5, 1.25, 0) * CFrame.Angles(0, math.rad(90), 0),
			woodDark,
			SP,
			Enum.PartType.Cylinder
		)
		for c, z in { -0.8, 0.8 } do
			P(o, `Cheek{c}`, Vector3.new(0.9, 2.1, 0.2) * k, at(1.5, 1.05, z), wood, SP)
		end
		P(o, "Crank", Vector3.new(0.2, 0.9, 0.2) * k, at(1.5, 1.5, 1), iron, M.Metal)
	end
	cutBlocks("CutBlocks", 40.5, 25.5, 0.5, 1)
	rawAmber("RawAmber", 41, 9, 1.1, 1, true)
	do
		-- an open crate heaped with amber
		local o, F = prop("AmberCrate", "AmberCrate", 31.5, 31.5, -0.3)
		P(o, "Floor", Vector3.new(2.5, 0.3, 2.5), F * CFrame.new(0, 0.15, 0), woodDark, SP)
		for k, z in { -1.175, 1.175 } do
			P(
				o,
				`Side{k}`,
				Vector3.new(2.6, 1.8, 0.25),
				F * CFrame.new(0, 0.9, z),
				if k == 1 then wood else woodLit,
				SP
			)
			P(
				o,
				`End{k}`,
				Vector3.new(0.25, 1.75, 2.1),
				F * CFrame.new(z, 0.875, 0),
				if k == 1 then woodLit else wood,
				SP
			)
		end
		P(o, "Heap", Vector3.new(2, 1.3, 2), F * CFrame.new(0, 0.95, 0), amberDeep, SP)
		for k, a in
			{
				{ s = Vector3.new(1.1, 1, 0.9), x = -0.4, y = 1.75, z = -0.3, r = Vector3.new(0.3, 0.5, 0.2) },
				{ s = Vector3.new(0.9, 0.9, 1), x = 0.45, y = 1.8, z = 0.35, r = Vector3.new(-0.2, 1.1, 0.3) },
				{ s = Vector3.new(0.8, 0.7, 0.8), x = 0.1, y = 2.3, z = -0.1, r = Vector3.new(0.4, 0.2, -0.3) },
			}
		do
			P(
				o,
				`Amber{k}`,
				a.s,
				F * CFrame.new(a.x, a.y, a.z) * CFrame.Angles(a.r.X, a.r.Y, a.r.Z),
				if k == 3 then amber else amberMid,
				if k == 3 then M.Neon else SP
			)
		end
	end
	do
		local o, F = prop("Wheelbarrow", "Wheelbarrow", 25.5, 33.5, 2.4)
		P(o, "Tray", Vector3.new(2.2, 0.9, 3), F * CFrame.new(0, 1.3, 0), hex("#6E7378"), M.Metal)
		P(o, "TrayInside", Vector3.new(1.9, 0.1, 2.7), F * CFrame.new(0, 1.78, 0), iron, SP)
		-- a stepped plank wheel (Kit.wheelPieces; map-wide pass 2026-12-09: no round parts)
		for _, piece in Kit.wheelPieces(1.3, 0.35) do
			P(
				o,
				`Wheel{piece.suffix}`,
				piece.size,
				F * CFrame.new(0, 0.65, -1.75) * piece.offset,
				if piece.suffix == "Hub" then iron else hex("#2E2E33"),
				SP
			)
		end
		for k, x in { -0.8, 0.8 } do
			P(o, `Handle{k}`, Vector3.new(0.22, 0.22, 2.6), F * CFrame.new(x, 1.1, 2.3), woodDark, SP)
			P(o, `Leg{k}`, Vector3.new(0.22, 0.9, 0.22), F * CFrame.new(x, 0.45, 1.05), woodDark, SP)
		end
		P(
			o,
			"Load",
			Vector3.new(0.9, 0.8, 0.9),
			F * CFrame.new(0.2, 2.0, -0.4) * CFrame.Angles(0.3, 0.6, 0.2),
			amberMid,
			SP
		)
		P(
			o,
			"LoadRock",
			Vector3.new(1, 0.7, 0.9),
			F * CFrame.new(-0.35, 1.95, 0.6) * CFrame.Angles(-0.2, 1.3, 0.15),
			cut2,
			SAND
		)
	end
	-- the sorting corner at the foot towards the entry: a trestle table of sorted amber, a bucket, a tool
	-- rack against the face, raw amber
	do
		local o, F = prop("SortingBench", "SortingBench", 4, 32.5, -0.12)
		P(o, "Top", Vector3.new(5, 0.3, 2.2), F * CFrame.new(0, 3, 0), woodLit, SP)
		for k, c in { Vector2.new(-2.1, -0.8), Vector2.new(2.1, -0.8), Vector2.new(-2.1, 0.8), Vector2.new(2.1, 0.8) } do
			P(o, `Leg{k}`, Vector3.new(0.3, 2.85, 0.3), F * CFrame.new(c.X, 1.425, c.Y), woodDark, SP)
		end
		for k, a in { Vector3.new(-1.4, 0.7, 0.2), Vector3.new(-0.3, 0.55, -0.4), Vector3.new(1.1, 0.6, 0.3) } do
			P(
				o,
				`Amber{k}`,
				Vector3.new(a.Y, a.Y * 0.85, a.Y),
				F * CFrame.new(a.X, 3.15 + a.Y * 0.4, a.Z) * CFrame.Angles(0.4 * k, k, 0.3),
				if k == 1 then amber else amberMid,
				if k == 1 then M.Neon else SP
			)
		end
		P(
			o,
			"Bucket",
			Vector3.new(1.1, 1, 1),
			F * CFrame.new(-0.8, 0.55, 1.9) * CFrame.Angles(0, 0, math.rad(90)),
			hex("#6E7378"),
			M.Metal,
			Enum.PartType.Cylinder
		)
	end
	do
		local o, F = prop("ToolRack", "ToolRack", -5, 27.2, 0.06)
		for k, x in { -1.6, 1.6 } do
			P(o, `Post{k}`, Vector3.new(0.35, 3.6, 0.35), F * CFrame.new(x, 1.8, 0), woodDark, SP)
		end
		P(o, "RailLow", Vector3.new(3.9, 0.3, 0.3), F * CFrame.new(0, 1, 0.05), wood, SP)
		P(o, "RailTop", Vector3.new(3.9, 0.3, 0.3), F * CFrame.new(0, 3, 0.05), wood, SP)
		-- a pick, a shovel and a sledge leaning on the top rail, their feet on the ground in front
		local lean = CFrame.Angles(-0.18, 0, 0)
		for k, x in { -0.9, 0.1, 1.0 } do
			local h = F * CFrame.new(x, 1.55, 0.5) * lean
			P(o, `Handle{k}`, Vector3.new(0.2, 3.2, 0.2), h, if k == 2 then woodLit else wood, SP)
			if k == 1 then
				P(o, "PickHead", Vector3.new(1.7, 0.26, 0.26), h * CFrame.new(0, 1.55, 0), iron, M.Metal)
			elseif k == 2 then
				P(o, "ShovelBlade", Vector3.new(0.8, 1, 0.12), h * CFrame.new(0, -1.05, 0.05), hex("#6E7378"), M.Metal)
			else
				P(o, "SledgeHead", Vector3.new(0.45, 0.45, 0.8), h * CFrame.new(0, 1.5, 0), iron, M.Metal)
			end
		end
	end
	rawAmber("RawAmber2", -1, 35.5, 2.2, 0.85, false)
	-- set aside at the west foot
	cutBlocks("CutBlocks2", -31, 34, -0.7, 0.9)
	rawAmber("RawAmber3", -25, 32.5, 0.4, 0.9, false)
	-- the zone's ice slabs keep off the quarry's working side (the dressing stands there): they break out
	-- of the ground behind the hill (world/Biome `EncaseAway`; the sector is off the hill's axes)
	m:SetAttribute("EncaseAway", Vector3.new(d * 0.75, 0, 0.66).Unit)
	return 62
end

-- 3. Coral Tide: a coral arch over a reef line, with stepped tide pools
BUILDERS.coral = function(m, b, p, rng)
	local archM = arch(m, "ReefArch", "coral arch")
	local c1, c2 = hex("#FF7F6E"), hex("#FF9AC0")
	B(archM, "FootL", Vector3.new(10, 3, 8), p, -14, 0, -6, 0.2, hex("#D9CBB0"), M.Limestone)
	B(archM, "FootR", Vector3.new(9, 3, 8), p, 15, 0, -4, -0.3, hex("#D9CBB0"), M.Limestone)
	B(archM, "LegL", Vector3.new(6, 20, 6), p, -14, 3, -6, 0.2, c1)
	B(archM, "LegR", Vector3.new(5.4, 17, 5.4), p, 15, 3, -4, -0.3, c1)
	B(archM, "SpanL", Vector3.new(16, 5, 6), p, -6, 21, -5, 0.05, c2)
	B(archM, "SpanR", Vector3.new(14, 5, 6), p, 8, 19, -4.5, -0.1, c2)
	B(archM, "Crown", Vector3.new(10, 4, 5), p, 1, 24, -5, 0, shade(c2, 1.1))
	-- knobs grow on the top of whatever piece is under them (crown 28, left span 26, right span 24);
	-- one used to float over the right leg
	for i = 1, 5 do
		local x = -13 + (i - 1) * 6 + rng:NextNumber() * 2
		local top = if x >= -4 and x <= 6 then 28 elseif x < 2 then 26 else 24
		B(archM, `Knob{i}`, Vector3.new(2, 2, 2), p, x, top - 0.6, -5, i, hex("#FFB26E"))
	end
	-- reef formations along an uneven arc behind the arch
	ringOf(m, "coral", 7, b, p + Vector3.new(0, 0, 6), 26, 38, 1.4, 2.3, rng, { math.pi * 1.05, math.pi * 1.95 })
	-- three tide pools at different sizes and heights in front
	local pools = {
		{ x = -18, z = 22, w = 18, d = 12, h = 1.2 },
		{ x = 6, z = 30, w = 14, d = 10, h = 2.2 },
		{ x = 24, z = 18, w = 11, d = 9, h = 3.2 },
	}
	for i, pl in pools do
		local pool = arch(m, `Pool{i}`, "tide pool rim")
		local here = CFrame.new(p + Vector3.new(pl.x, 0, pl.z)) * CFrame.Angles(0, 0.1 * i, 0)
		local layout = Props.discLayout(pl.w, pl.d, rng)
		local _, rimTop = Props.discs(pool, "Rim", here, layout, 3, 0, pl.h, hex("#D9CBB0"), M.Limestone)
		-- frozen over like every pool in the Great Freeze (owner review 2026-12-03: "where is the ice?")
		local iceY = rimTop + Props.LAYER_STEP - 0.3
		local _, iceTop = Props.discs(pool, "Ice", here, layout, 0, iceY, 0.3, hex("#CFEFF0"), M.Ice)
		Scenery.place(
			"starfish",
			pool,
			"Star",
			p + Vector3.new(pl.x + 2, iceTop, pl.z),
			rng:NextNumber() * 6,
			1,
			b,
			rng
		)
	end
	-- a beached rowing boat with a mast
	local boat = Kit.model(m, "Boat")
	boat:SetAttribute("PropKind", "Boat")
	local bcf = CFrame.new(p + Vector3.new(-36, 0, 30)) * CFrame.Angles(0, 0.6, 0)
	Kit.part(
		boat,
		"Hull",
		Vector3.new(5, 1.6, 12),
		bcf * CFrame.new(0, 0.8, 0),
		hex("#9A6A42"),
		{ material = M.WoodPlanks }
	)
	Kit.part(boat, "Keel", Vector3.new(3, 0.8, 10), bcf * CFrame.new(0, 0.1, 0), hex("#7A5233"), { material = M.Wood })
	Kit.part(
		boat,
		"Seat",
		Vector3.new(4.6, 0.4, 1.2),
		bcf * CFrame.new(0, 1.6, 1),
		hex("#B07A4A"),
		{ material = M.WoodPlanks }
	)
	Kit.part(
		boat,
		"Mast",
		Vector3.new(0.5, 9, 0.5),
		bcf * CFrame.new(0, 6, -1.5),
		hex("#5C3D28"),
		{ material = M.Wood }
	)
	Kit.part(
		boat,
		"Sail",
		Vector3.new(0.2, 6, 4.4),
		bcf * CFrame.new(0, 7, -3.9),
		hex("#F2EEE0"),
		{ material = M.Fabric }
	)
	Kit.part(boat, "Stripe", Vector3.new(0.25, 1, 4.4), bcf * CFrame.new(0, 7.6, -3.9), c1, { material = M.Fabric })
	ringOf(m, "palm", 3, b, p, 44, 52, 1.2, 1.6, rng, { math.pi * 0.15, math.pi * 0.85 })
	return 54
end

-- 4. Pine Gorge: two cliff masses with a timber gate between them and a Japanese mountain house. The
-- house (world/PineHouse; owner 2026-12-08: "if we make houses, then at a normal scale"; 2026-12-09: "the
-- house at normal scale ... the one in Japanese style") replaces the doll-house cabin (13 x 7 walls, a
-- 4.6-stud door) on the same spot beside the eastern cliff, its door towards the zone's entry: a walk-in
-- house with a furnished room. The gate's posts are square (owner 2026-12-08: no round shapes).
-- The house's middle (its frame's origin) from the landmark's centre: a little nearer the gate than the
-- old cabin (44, 30), so the bigger house keeps inside the old cabin's reach.
Landmarks.PINE_HOUSE = Vector3.new(35, 0, 30.5)
-- A model with this tag is an indoor space (its pivot, `IndoorRadius`, `IndoorTop`): the client's weather
-- stops its falling snow while the camera is inside (Controllers/WeatherController reads the same name)
Landmarks.INDOOR_TAG = "Indoor"
BUILDERS.pine = function(m, b, p, rng)
	local pal = b.palette
	for side = -1, 1, 2 do
		local cliff = arch(m, `Cliff{if side < 0 then "W" else "E"}`, "gorge cliff")
		local x0 = side * 30
		local y = 0
		for k, sz in { Vector3.new(26, 18, 44), Vector3.new(20, 14, 34), Vector3.new(14, 12, 24) } do
			local jitter = (rng:NextNumber() - 0.5) * 4
			B(
				cliff,
				`Rock{k}`,
				sz,
				p,
				x0 + side * (k - 1) * 4 + jitter,
				y,
				-6 + (k - 1) * 3,
				side * 0.06 * k,
				shade(pal.wall, 1 + k * 0.05),
				M.Rock
			)
			y += sz.Y
		end
		B(cliff, "Moss", Vector3.new(14.6, 0.8, 24.6), p, x0 + side * 8, y, 0, side * 0.18, hex("#4F7A4A"), M.Grass)
		Scenery.place(
			"pine",
			cliff,
			"TopPine",
			p + Vector3.new(x0 + side * 9, y + 0.8, -4 + rng:NextNumber() * 6),
			rng:NextNumber() * 6,
			1.3,
			b,
			rng
		)
	end
	-- timber gate across the gorge mouth. Studio review 2026-12-09 (V07): the stock Wood (the TP_Wood
	-- variant) read as brick on parts this big, so the posts and beams are painted timber like the
	-- house's (PineHouse TIMBER, SmoothPlastic), each post on a stone footing like its plinth; the ice
	-- slabs keep EncaseMargin studs clear of the gate (one filled the approach and buried the lamps)
	local gate = arch(m, "TimberGate", "timber gate")
	gate:SetAttribute("EncaseMargin", 14)
	local gz = 18
	local timber, beam = hex("#5A3B28"), hex("#3E2B1F")
	for side = -1, 1, 2 do
		-- square posts (were 3-stud cylinders), a little wider than the lower beam so its faces stay inside
		B(gate, `Footing{side}`, Vector3.new(4.4, 1.2, 4.4), p, side * 12, -0.2, gz, 0, hex("#6F757D"), M.Rock)
		B(gate, `Post{side}`, Vector3.new(3, 23, 3), p, side * 12, 1, gz, 0, timber, M.SmoothPlastic)
		Props.lamp(gate, `GateLamp{side}`, p + Vector3.new(side * 15.5, 0, gz + 2.5), 0, 0.8, Scenery.STYLE.pine.props)
	end
	B(gate, "Beam", Vector3.new(32, 3, 3.4), p, 0, 22, gz, 0, beam, M.SmoothPlastic)
	B(gate, "Beam2", Vector3.new(26, 2, 2.6), p, 0, 17.5, gz, 0, beam, M.SmoothPlastic)
	-- the roof sits on the beam (25.2 left a 0.2-stud gap above its top at 25)
	B(gate, "RoofL", Vector3.new(17, 1, 5), p, -8, 25, gz, 0, hex("#8A3E2E"), M.ClayRoofTiles)
	-- a step higher than RoofL, whose middle it overlaps (one height flickered)
	-- and 0.05 lower, so the two undersides are not one plane either (seen from below, 2026-12-04)
	B(gate, "RoofR", Vector3.new(17, 1.1, 5.1), p, 8, 24.95, gz, 0, hex("#8A3E2E"), M.ClayRoofTiles)
	B(gate, "Sign", Vector3.new(10, 2.6, 0.5), p, 0, 18.6, gz + 1.6, 0, hex("#B07A4A"), M.SmoothPlastic)
	-- the house beside the eastern cliff, its door towards the entry (+Z); everything it holds stays
	-- within the footprint radius (its farthest corner about 60.6 studs out, the old cabin's 62.6)
	local house, vent = PineHouse.build(m, CFrame.new(p + Landmarks.PINE_HOUSE))
	smoke(vent, 2)
	-- indoors: no falling snow while the camera is in the room (WeatherController; a cylinder round the
	-- house's pivot over the room)
	CollectionService:AddTag(house, Landmarks.INDOOR_TAG)
	house:SetAttribute("IndoorRadius", 10)
	house:SetAttribute("IndoorTop", PineHouse.WALL_TOP + 5)
	Scenery.place("stump", m, "Stump", p + Vector3.new(-22, 0, 34), 1.3, 1.2, b, rng)
	return 60
end

-- 5. Obsidian Forge (spec rev 134; owner 2026-12-08: "remove the railway in Amber and add it in the
-- Forge; it must lead to a large abandoned, collapsed mine, a placeholder for future zones; it should
-- look organic; make the smelter and the smithy prettier, beside the railway rather than on the
-- mountain"). Spec rev 140 (owner 2026-12-08: "the cave must be in the side wall; the smelter and the
-- smithies a bit to the side, so they don't get in the way of walking to the cave"): the collapsed
-- mine is cut into the zone's side wall on the landmark's side. A basalt outcrop of the wall's own
-- rock (cheeks, a hood, a brow and two shoulders, every top a jump and a margin below the wall top)
-- frames a mouth 16 wide and 13.5 high, dark inside (back, linings, ceiling); a scree of rubble up to
-- two boards nailed across the timber frame, the lintel snapped and half of it fallen, a miner's lamp
-- inside; nobody gets in (an invisible seal behind the boards). The headframe stands on the brow over
-- the shaft. A straight walk runs from the zone path to the mouth (the landmark's `Approach` from
-- `ApproachFrom`: Biome keeps decor, vents and secrets off it); the railway leaves the mouth along that
-- walk and curves away from it, towards the exit, into the work yard, past the smithy to a buffer stop beside the
-- smelter's ore bunker. The smelter is a stepped brick blast furnace with iron bands, a glowing tap
-- hole pouring into a runner channel and a casting bed, and a tall smoking flue; the smithy an open
-- timber shed under a rusty pitched roof, open to the track, with a hearth of glowing coals, a hood and
-- a smoking chimney, an anvil, a frozen quench trough, a tool rack, bellows and coal. Laid out in a
-- local frame (x towards the zone path, z towards the entry; mirrored when the path lies on -X). The
-- yard stays inside the footprint radius (52); the crag, the mine, the headframe and the first
-- stretch of the track stand outside it against the wall (`KeepClear`).
BUILDERS.forge = function(m, b, p, rng)
	local pal = b.palette
	local frost = (Scenery.STYLE[b.id].props :: any).frost or hex("#EEF3FA")
	local d = if p.X < b.origin.X then 1 else -1 -- the path's side (+1 east)
	-- the local frame to the world: mirrored in x when d < 0 (M R M with M = diag(-1, 1, 1) is still a
	-- rotation; blocks, cylinders and wedges are symmetric in their own x, so they keep their shapes)
	local function W(cf: CFrame): CFrame
		if d < 0 then
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			cf = CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
		end
		return CFrame.new(p) * cf
	end
	local function at(x: number, z: number): Vector3
		return p + Vector3.new(d * x, 0, z)
	end
	local function P(
		parent: Instance,
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		return Kit.part(parent, name, size, W(cf), color, { material = mat, shape = shape })
	end
	-- a block whose bottom centre sits at (x, y, z) of the local frame `f`, turned by `turn`
	local function S(
		parent: Instance,
		name: string,
		f: CFrame,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		turn: number,
		color: Color3,
		mat: Enum.Material
	): (Part, CFrame)
		local cf = f * CFrame.new(x, y + size.Y / 2, z) * CFrame.Angles(0, turn, 0)
		return P(parent, name, size, cf, color, mat), cf
	end
	-- a square painted timber `w` thick from `a` to `c` (points in the frame `f`)
	local function beam(parent: Instance, name: string, f: CFrame, a: Vector3, c: Vector3, w: number, color: Color3)
		local wa, wc = f * a, f * c
		local size = Vector3.new(w, w, (wc - wa).Magnitude)
		return P(parent, name, size, CFrame.lookAt((wa + wc) / 2, wc), color, M.SmoothPlastic)
	end
	-- tilted lumps (no lump has a level top, so none can share a plane with another)
	-- (`k`: built that many times bigger than listed)
	local function lumps(parent: Instance, prefix: string, f: CFrame, list: { Lump }, colors: { Color3 }, k: number?)
		local s = k or 1
		for i, r in list do
			P(
				parent,
				`{prefix}{i}`,
				r.s * s,
				f * CFrame.new(r.x * s, (r.y + r.s.Y / 2) * s, r.z * s) * CFrame.Angles(r.a.X, r.a.Y, r.a.Z),
				colors[(i - 1) % #colors + 1],
				M.Basalt
			)
		end
	end
	local glow = hex("#FF7A2E")
	local basalt = pal.wall
	local stone = shade(pal.wall, 1.75)
	local brick, brickDark = hex("#5E4038"), hex("#46302B")
	local timber, timberDark = hex("#8A5A33"), hex("#5C3D28")
	local rust = hex("#9A5A36")
	local iron = hex("#4A4D57")
	local dark = hex("#140F0C")
	local ore = { hex("#3A2E2A"), hex("#4A3A32"), shade(pal.wall, 1.6) }

	-- the side wall on the landmark's side (local x; the path is on +x) and the mine's axis (local z)
	local wallX = d * (b.origin.X - p.X) - b.size.X / 2
	local zc = 16
	local D = 14 -- the outcrop stands this far out of the wall face; the mouth is its front
	local mouthX = wallX + D
	-- every rock top stays a jump and a margin below the wall's lowest top (Biome.wallTopMin), so no
	-- climb from the rubble reaches the wall top (World.spec reach test)
	local rockTop = (Scenery.STYLE[b.id] :: any).wallHeight - 5 - Bounds.REACH_UP - 1.5
	-- the mine's frame: origin on the ground in the middle of the mouth, -Z out of the mouth (towards the
	-- yard and the path), +Z into the rock (the wall face at z = D), +X towards the entry
	local pf = CFrame.lookAt(Vector3.new(mouthX, 0, zc), Vector3.new(mouthX + 1, 0, zc))
	local OPEN_W, OPEN_H = 16, 13.5

	-- the crag: the wall's own basalt standing out round the mouth; every mass runs 1.4 to 2.9 into the
	-- wall (the backs, at different depths, never share a plane) and the tops step down to the sides
	local crag = arch(m, "Crag", "obsidian crag in the side wall")
	crag:SetAttribute("KeepClear", true)
	local masses: { Mass } = {
		{ n = "CheekL", s = Vector3.new(12, rockTop - 1.5, 17), x = -14, y = 0, z = 7.5, t = 0 },
		{ n = "CheekR", s = Vector3.new(11, rockTop - 3, 16.7), x = 13.5, y = 0, z = 8.1, t = 0 },
		{ n = "Hood", s = Vector3.new(19, rockTop - 0.5 - OPEN_H, 16.3), x = 0, y = OPEN_H, z = 7.55, t = 0 },
		{ n = "BrowL", s = Vector3.new(12, 3, 12.2), x = -12, y = rockTop - 3.6, z = 10.6, t = 0.06 },
		{ n = "BrowC", s = Vector3.new(12, 3.5, 12.6), x = -3, y = rockTop - 3.5, z = 10.3, t = 0.02 },
		{ n = "BrowR", s = Vector3.new(12, 3, 12.4), x = 9.5, y = rockTop - 4.2, z = 10.5, t = -0.05 },
		{ n = "ShoulderL", s = Vector3.new(10, rockTop - 9, 12.4), x = -24, y = 0, z = 9.2, t = 0.06 },
		{ n = "ShoulderR", s = Vector3.new(9, rockTop - 12, 12.9), x = 22.5, y = 0, z = 10.45, t = -0.08 },
	}
	local rockCf: { [string]: CFrame } = {}
	local rockSize: { [string]: Vector3 } = {}
	for i, r in masses do
		local _, cf =
			S(crag, r.n, pf, r.s, r.x, r.y, r.z, r.t, if i % 2 == 0 then shade(basalt, 1.25) else basalt, M.Basalt)
		rockCf[r.n], rockSize[r.n] = cf, r.s
	end
	-- the Great Freeze: snow on every top, icicles under the hood over the mouth
	for _, host in { "CheekL", "CheekR", "Hood", "BrowL", "BrowC", "BrowR", "ShoulderL", "ShoulderR" } do
		local s = rockSize[host]
		P(
			crag,
			`Snow{host}`,
			Vector3.new(s.X + 0.4, 0.5, s.Z + 0.4),
			rockCf[host] * CFrame.new(0, s.Y / 2 + 0.2, 0),
			frost,
			M.Snow
		)
	end
	Props.icicles(crag, W(pf * CFrame.new(0, OPEN_H, -0.7)), 13, frost:Lerp(b.ice.color, 0.35), rng, 2.2)
	-- tilted faces stand proud of the masses' fronts and two jags break the mouth's upper corners, so the
	-- crag reads as rock and the mouth as a hole in it, not a doorway in a box (review round 1); all clear
	-- of the timber frame, the boards and the icicles
	-- (round 2: plates 1.5 thick read as boards leaning on the wall; these are chunky blocks half sunk
	-- into the masses, standing 2-4 proud of their fronts, and two on the hood break its snow strip)
	lumps(crag, "Face", pf, {
		{ s = Vector3.new(7, 8, 6), x = -16.5, y = 0, z = -0.5, a = Vector3.new(0.06, 0.4, 0.05) },
		{ s = Vector3.new(6, 6.5, 5.5), x = -12.8, y = 6.8, z = -0.3, a = Vector3.new(-0.1, -0.35, 0.12) },
		{ s = Vector3.new(5, 5, 4.5), x = -17.5, y = 12.5, z = 0.5, a = Vector3.new(0.12, 0.6, -0.1) },
		{ s = Vector3.new(7.5, 7, 6), x = 15, y = 0, z = -0.2, a = Vector3.new(-0.05, -0.45, -0.06) },
		{ s = Vector3.new(5.5, 6, 5), x = 12.6, y = 7, z = 0.2, a = Vector3.new(0.1, 0.3, -0.12) },
		{ s = Vector3.new(4.5, 4, 4.5), x = 16.5, y = 12.4, z = 1, a = Vector3.new(-0.1, -0.7, 0.1) },
		{ s = Vector3.new(6.5, 4, 5), x = -4.5, y = 14.6, z = 0.6, a = Vector3.new(0.12, 0.25, 0.08) },
		{ s = Vector3.new(5.5, 3.6, 4.6), x = 3.6, y = 15.2, z = 0.4, a = Vector3.new(-0.1, -0.3, -0.1) },
	}, { shade(basalt, 1.3), shade(basalt, 1.1), shade(basalt, 1.45) })
	lumps(crag, "Jag", pf, {
		{ s = Vector3.new(3, 3.6, 2.2), x = -9.7, y = 11.4, z = -2.1, a = Vector3.new(0.15, 0.35, 0.45) },
		{ s = Vector3.new(2.8, 3.8, 2), x = 9.9, y = 10.8, z = -1.8, a = Vector3.new(-0.12, -0.3, -0.5) },
	}, { shade(basalt, 1.2), shade(basalt, 1.35) })
	-- boulders at the shoulders' feet break the outline (low: a step onto a shoulder, never higher)
	lumps(crag, "Boulder", pf, {
		{ s = Vector3.new(3.4, 2.4, 3), x = 26.5, y = 0, z = 2.4, a = Vector3.new(0.15, 0.3, 0.1) },
		{ s = Vector3.new(3.8, 2.8, 3.4), x = -28.5, y = 0, z = 0.6, a = Vector3.new(0.1, 0.7, -0.12) },
		{ s = Vector3.new(2.6, 1.9, 2.4), x = 18.5, y = 0, z = -1.2, a = Vector3.new(-0.1, 1.3, 0.14) },
	}, { shade(basalt, 1.15), shade(basalt, 1.4) })
	-- a lava pool at the left shoulder's foot: a deep orange glow in an uneven ring of boulders and a crust
	local lp = pf * CFrame.new(-20.5, 0, -6.5) * CFrame.Angles(0, 0.4, 0)
	P(crag, "Lava", Vector3.new(5.6, 0.4, 4), lp * CFrame.new(0, 0.2, 0), hex("#FF5A1F"), M.Neon)
	P(
		crag,
		"LavaCrust",
		Vector3.new(1.8, 0.5, 1.3),
		lp * CFrame.new(1.2, 0.2, 0.6) * CFrame.Angles(0.06, 0.5, -0.05),
		hex("#2A1E1A"),
		M.Basalt
	)
	lumps(crag, "PoolRock", lp, {
		{ s = Vector3.new(3.4, 1.6, 2.4), x = -3.1, y = 0, z = 0.6, a = Vector3.new(0.1, 0.3, 0.12) },
		{ s = Vector3.new(2.4, 1.2, 2), x = 2.9, y = 0, z = -1.3, a = Vector3.new(-0.08, 1.1, 0.1) },
		{ s = Vector3.new(2.8, 1.4, 1.8), x = 0.6, y = 0, z = 2.4, a = Vector3.new(0.12, -0.2, -0.1) },
		{ s = Vector3.new(1.6, 1, 1.5), x = -1.4, y = 0, z = -2.3, a = Vector3.new(0.15, 0.8, 0.2) },
	}, { shade(basalt, 1.1), shade(basalt, 1.3) })

	-- the mine's headframe on the brow, over the shaft: the mine's silhouette from the gate, above the
	-- wall top; an A-frame of two legs with a diagonal brace, back stays (one snapped), a crosshead
	-- carrying a spoked sheave, askew. Out of reach on the brow, so it does not collide (no step for the
	-- reach test).
	local head = arch(m, "Headframe", "mine headframe")
	local H = 1.25
	local hf = pf * CFrame.new(-4, rockTop + 0.4, 9.2)
	local headWood = hex("#5A4030")
	local function hb(name: string, a: Vector3, c: Vector3, w: number, color: Color3)
		beam(head, name, hf, a * H, c * H, w * H, color)
	end
	hb("LegL", Vector3.new(-3.5, 0, -2.2), Vector3.new(-0.9, 14, 0), 0.9, headWood)
	hb("LegR", Vector3.new(3.5, 0, -2.2), Vector3.new(0.9, 14, 0), 0.9, headWood)
	hb("Brace", Vector3.new(-3, 1.5, -1.9), Vector3.new(1.4, 11, -0.4), 0.55, shade(headWood, 1.1))
	hb("StayL", Vector3.new(-3, 0, 2.8), Vector3.new(-0.8, 12.6, 0.4), 0.7, shade(headWood, 0.85))
	hb("StayR", Vector3.new(3, 0, 2.8), Vector3.new(2.1, 6.2, 1.8), 0.7, shade(headWood, 0.85))
	hb("Tie", Vector3.new(-2.3, 6.5, -1.2), Vector3.new(2.3, 6.5, -1.2), 0.6, shade(headWood, 1.1))
	hb("Crosshead", Vector3.new(-1.9, 14.3, 0.1), Vector3.new(1.9, 14.3, 0.1), 0.8, headWood)
	-- a lamp hangs from the crosshead (review round 2: the mine could not be found from the path; this
	-- warm point stands over the wall top)
	P(head, "LampChain", Vector3.new(0.12, 0.9 * H, 0.12), hf * CFrame.new(-1.2 * H, 13.45 * H, 0.1 * H), iron, M.Metal)
	P(head, "LampCap", Vector3.new(1, 0.3, 1), hf * CFrame.new(-1.2 * H, 13 * H - 0.15, 0.1 * H), iron, M.Metal)
	local headGlass = P(
		head,
		"LampGlass",
		Vector3.new(0.8, 1.1, 0.8),
		hf * CFrame.new(-1.2 * H, 13 * H - 0.85, 0.1 * H),
		hex("#FFB050"),
		M.Neon
	)
	P(head, "LampBase", Vector3.new(0.95, 0.22, 0.95), hf * CFrame.new(-1.2 * H, 13 * H - 1.51, 0.1 * H), iron, M.Metal)
	local headLight = Instance.new("PointLight")
	headLight.Color = hex("#FF9A3C")
	headLight.Range = 18
	headLight.Brightness = 2
	headLight.Parent = headGlass
	-- the sheave (map-wide pass 2026-12-09: was a disc): an octagonal rim of dark planks, a spoke cross and a
	-- hub standing proud of it (Kit.wheelPieces; every face its own plane)
	local wf = hf * CFrame.new(0, 16.6 * H, 0.1 * H) * CFrame.Angles(0.15, math.pi / 2, 0)
	for _, piece in Kit.wheelPieces(5.5, 0.44, true) do
		local kind = string.match(piece.suffix, "^%a*")
		P(
			head,
			if piece.suffix == "" then "Sheave" elseif kind == "Rim" then `Sheave{piece.suffix}` else piece.suffix,
			piece.size,
			wf * piece.offset,
			if kind == "Hub" then shade(iron, 1.3) elseif kind == "Spoke" then iron else hex("#34363E"),
			M.Metal
		)
	end
	P(
		head,
		"Rope",
		Vector3.new(0.14, 5.5 * H, 0.14),
		hf * CFrame.new(2.05 * H, 13.85 * H, 0.1 * H),
		hex("#2A2420"),
		M.SmoothPlastic
	)
	-- rev 144: the shaft between the legs, a dark hole in the brow's snow inside a timber collar, smoking:
	-- a thin dark column over the headframe marks the mine from the zone path (the brazier's smoke moved
	-- here). The snow on the brow tops out at y 0.05 of this frame; the sills' bottoms differ (raised
	-- down faces count for CoplanarLint) and their ends stop short of each other's faces.
	local shaftAt = hf * CFrame.new(0.3, 0, 0.6)
	local vent = P(head, "Shaft", Vector3.new(2.9, 0.1, 2.9), shaftAt * CFrame.new(0, 0.1, 0), dark, M.SmoothPlastic)
	for s = -1, 1, 2 do
		P(
			head,
			`ShaftSill{s}`,
			Vector3.new(0.5, 0.47, 3.9),
			shaftAt * CFrame.new(s * 1.65, 0.215, 0),
			shade(headWood, 0.9),
			M.SmoothPlastic
		)
		P(
			head,
			`ShaftCross{s}`,
			Vector3.new(4.1, 0.47, 0.5),
			shaftAt * CFrame.new(0, 0.265, s * 1.65),
			headWood,
			M.SmoothPlastic
		)
	end
	-- leaning away from the wall (local +x is out of the mouth towards the path; mirrored with the side)
	plume(vent, Vector3.new(0.25 * d, 0, 0.08))
	for _, part in head:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end

	-- the collapsed mine in the mouth
	local mine = arch(m, "Mine", "collapsed mine in the side wall")
	mine:SetAttribute("KeepClear", true)
	local function MP(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		rot: CFrame,
		c: Color3,
		mat: Enum.Material
	)
		return P(mine, name, size, pf * CFrame.new(x, y, z) * rot, c, mat)
	end
	local level = CFrame.identity
	-- painted timber: the plank texture read as brick beside the furnace (owner review round 1)
	local postWood, beamWood, boardWood = hex("#4A3222"), hex("#6B4A30"), hex("#7A5838")
	-- dark inside: the back, the linings and the ceiling, each 0.1+ off the rock faces (CoplanarLint)
	local half = OPEN_W / 2
	MP(
		"Dark",
		Vector3.new(OPEN_W - 0.6, OPEN_H - 0.2, 0.4),
		0,
		(OPEN_H - 0.2) / 2,
		D - 1.2,
		level,
		dark,
		M.SmoothPlastic
	)
	for side = -1, 1, 2 do
		MP(
			`Lining{side}`,
			Vector3.new(0.2, OPEN_H - 0.3, D - 1.6),
			side * (half - 0.2),
			(OPEN_H - 0.3) / 2,
			(D - 1.2) / 2,
			level,
			hex("#241A14"),
			M.SmoothPlastic
		)
	end
	MP("Ceiling", Vector3.new(OPEN_W - 0.6, 0.2, D - 1.6), 0, OPEN_H - 0.2, (D - 1.2) / 2, level, dark, M.SmoothPlastic)
	-- the cave-in: a scree from the back of the mouth spilling out over the rails
	local K = 1.1
	lumps(mine, "Rubble", pf, {
		{ s = Vector3.new(5.2, 3.8, 4.6), x = -4.2, y = 0, z = 2.5, a = Vector3.new(0.05, 0.4, 0.12) },
		{ s = Vector3.new(4.6, 3.2, 4.2), x = 1.2, y = 0, z = 3.6, a = Vector3.new(0.1, -0.3, 0.04) },
		{ s = Vector3.new(4, 3.4, 3.8), x = 4.8, y = 0, z = 1.8, a = Vector3.new(-0.06, 0.8, -0.1) },
		{ s = Vector3.new(3.4, 2.4, 3), x = -3.8, y = 0, z = -1.8, a = Vector3.new(0.15, 1.2, 0.05) },
		{ s = Vector3.new(2.6, 1.8, 2.4), x = 3.6, y = 0, z = -3.6, a = Vector3.new(-0.08, 0.5, 0.2) },
		{ s = Vector3.new(2, 1.4, 1.8), x = -4.6, y = 0, z = -3.2, a = Vector3.new(0.2, 2, -0.07) },
		{ s = Vector3.new(1.2, 1, 1.1), x = -3.2, y = 0, z = -6.2, a = Vector3.new(0.1, 0.9, 0.25) },
		{ s = Vector3.new(4.4, 3, 4), x = -2.2, y = 3, z = 4.4, a = Vector3.new(0.1, 0.7, -0.15) },
		{ s = Vector3.new(3.8, 2.8, 3.6), x = 3.4, y = 2.8, z = 4.8, a = Vector3.new(-0.1, -0.5, 0.1) },
		{ s = Vector3.new(3, 2.2, 2.8), x = -5, y = 3.4, z = 5, a = Vector3.new(0.08, 1.3, 0.2) },
		{ s = Vector3.new(4.2, 3, 3.4), x = -3.4, y = 3.2, z = 0.6, a = Vector3.new(-0.12, 0.35, 0.09) },
		{ s = Vector3.new(3.8, 2.8, 3.2), x = 2.4, y = 3, z = 0.2, a = Vector3.new(0.09, -0.8, -0.14) },
		{ s = Vector3.new(3.6, 2.6, 3.4), x = 0.4, y = 5.6, z = 6, a = Vector3.new(0.12, 0.2, 0.1) },
		{ s = Vector3.new(2.8, 2.2, 2.6), x = -3.6, y = 6, z = 6.8, a = Vector3.new(-0.05, 0.9, -0.2) },
		{ s = Vector3.new(2.6, 2, 2.6), x = 4, y = 5.4, z = 6.6, a = Vector3.new(0.2, 1.6, 0.06) },
		{ s = Vector3.new(2.4, 1.8, 2.2), x = -0.6, y = 8, z = 7.6, a = Vector3.new(0.07, 0.6, 0.3) },
	}, { stone, hex("#4A4440"), shade(basalt, 1.45) }, K)
	-- pit props broken in the fall: one sticking out of the scree, one lying in front of it
	beam(mine, "Prop1", pf, Vector3.new(-7.4, 0.6, -8.2), Vector3.new(-4.6, 0.62, -11.9), 1.1 * K, beamWood)
	beam(mine, "Prop2", pf, Vector3.new(3.6, 0.55, -2.9) * K, Vector3.new(6.3, 4.6, 2.4) * K, K, postWood)
	-- the timber frame set into the mouth: the left half of the lintel still up (cracked, sagging), the
	-- right half fallen from its post into the rubble, two boards nailed across the gap above the scree
	for side = -1, 1, 2 do
		MP(
			`Post{side}`,
			Vector3.new(1.3, OPEN_H - 0.25, 1.3),
			side * (half - 1),
			(OPEN_H - 0.25) / 2,
			0.3,
			level,
			postWood,
			M.SmoothPlastic
		)
	end
	MP(
		"Lintel",
		Vector3.new(8.6, 1.2, 1.4),
		-3.4,
		OPEN_H - 1.1,
		0.3,
		CFrame.Angles(0, 0, math.rad(-4)),
		beamWood,
		M.SmoothPlastic
	)
	beam(mine, "LintelFallen", pf, Vector3.new(6.4, OPEN_H - 1.3, -0.3), Vector3.new(2.2, 3.1, 2.4), 1.3, beamWood)
	MP(
		"BoardA",
		Vector3.new(14.6, 0.9, 0.3),
		0,
		9.2,
		-0.6,
		CFrame.Angles(0, 0, math.rad(14)),
		boardWood,
		M.SmoothPlastic
	)
	MP(
		"BoardB",
		Vector3.new(14.6, 0.8, 0.3),
		0.3,
		8.2,
		-0.95,
		CFrame.Angles(0, 0, math.rad(-11)),
		shade(boardWood, 0.8),
		M.SmoothPlastic
	)
	-- a miner's lamp still hangs from the lintel's sound half, behind the boards: the warm light in the
	-- mouth
	MP("LampChain", Vector3.new(0.12, 1.4, 0.12), -5, OPEN_H - 2.2, 0.3, level, iron, M.Metal)
	MP("LampCap", Vector3.new(1.1, 0.3, 1.1), -5, OPEN_H - 3.05, 0.3, level, iron, M.Metal)
	local lampGlass = MP("LampGlass", Vector3.new(0.8, 1.1, 0.8), -5, OPEN_H - 3.75, 0.3, level, hex("#FFB050"), M.Neon)
	MP("LampBase", Vector3.new(1, 0.25, 1), -5, OPEN_H - 4.425, 0.3, level, iron, M.Metal)
	local lampLight = Instance.new("PointLight")
	lampLight.Color = hex("#FF9A3C")
	lampLight.Range = 22
	lampLight.Brightness = 3
	lampLight.Parent = lampGlass
	local bz = pf * CFrame.new(-9, 0, -4.2) * CFrame.Angles(0, 0.5, 0)
	for i, a in { 0, 2.1, 4.2 } do
		local foot = bz * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 1.1)
		beam(mine, `BrazierLeg${i}`, CFrame.identity, foot.Position, (bz * CFrame.new(0, 3, 0)).Position, 0.25, iron)
	end
	P(mine, "BrazierBasket", Vector3.new(1.9, 0.9, 1.9), bz * CFrame.new(0, 3.35, 0), shade(iron, 0.9), M.Metal)
	-- rev 144 (rev 140 review: "the coals read as flat yellow blocks; the sparks are faint"): a heap of
	-- chunky dark coals, every one tilted its own way, the fire glowing deep orange in the gaps between
	-- them and one hot ember on top throwing sparks up (the light sits in the heap)
	for i, c in
		{
			{ s = Vector3.new(0.9, 0.6, 0.8), x = -0.45, y = 4, z = 0.35, a = Vector3.new(0.25, 0.4, 0.15) },
			{ s = Vector3.new(0.8, 0.55, 0.85), x = 0.45, y = 3.98, z = 0.4, a = Vector3.new(-0.2, 1.1, 0.2) },
			{ s = Vector3.new(0.85, 0.6, 0.7), x = 0.4, y = 4, z = -0.45, a = Vector3.new(0.18, 2, -0.22) },
			{ s = Vector3.new(0.75, 0.5, 0.8), x = -0.5, y = 3.96, z = -0.4, a = Vector3.new(-0.15, 2.7, 0.25) },
			{ s = Vector3.new(0.7, 0.5, 0.6), x = 0.15, y = 4.42, z = 0.2, a = Vector3.new(0.3, 0.8, -0.2) },
			{ s = Vector3.new(0.55, 0.45, 0.6), x = -0.3, y = 4.38, z = -0.2, a = Vector3.new(-0.25, 1.9, 0.3) },
		}
	do
		P(
			mine,
			`BrazierCoal{i}`,
			c.s,
			bz * CFrame.new(c.x, c.y, c.z) * CFrame.Angles(c.a.X, c.a.Y, c.a.Z),
			({ hex("#2B2422"), hex("#3A2C26"), hex("#221C1C"), hex("#4A2A20") })[(i - 1) % 4 + 1],
			M.SmoothPlastic
		)
	end
	local embers: { BasePart } = {}
	for i, e in
		{
			{
				s = Vector3.new(0.5, 0.36, 0.42),
				x = 0,
				y = 3.98,
				z = 0.62,
				a = Vector3.new(0.1, 0.5, 0.05),
				c = "#E8481A",
			},
			{
				s = Vector3.new(0.46, 0.34, 0.4),
				x = -0.05,
				y = 3.96,
				z = -0.6,
				a = Vector3.new(-0.1, 1.4, 0.1),
				c = "#FF5A1F",
			},
			{
				s = Vector3.new(0.4, 0.36, 0.46),
				x = 0.66,
				y = 4.02,
				z = 0,
				a = Vector3.new(0.05, 2.3, -0.1),
				c = "#F0521C",
			},
			{ s = Vector3.new(0.34, 0.3, 0.34), x = -0.08, y = 4.6, z = 0, a = Vector3.new(0, 0.6, 0), c = "#FF9A3C" },
		}
	do
		table.insert(
			embers,
			P(
				mine,
				`BrazierEmber{i}`,
				e.s,
				bz * CFrame.new(e.x, e.y, e.z) * CFrame.Angles(e.a.X, e.a.Y, e.a.Z),
				hex(e.c),
				M.Neon
			)
		)
	end
	local fireLight = Instance.new("PointLight")
	fireLight.Color = glow
	fireLight.Range = 26
	fireLight.Brightness = 2.5
	fireLight.Parent = embers[1]
	sparks(embers[4], true)
	-- rev 144: the collapse smoulders: a few embers glow in the scree's crest behind the boards, a warm
	-- core in the dark mouth that carries further than the lamp (the mine fire the shaft smokes from)
	for i, g in
		{
			{
				s = Vector3.new(2, 1.3, 1.8),
				x = 1.9,
				y = 8.65,
				z = 7.4,
				a = Vector3.new(0.2, 0.5, 0.15),
				c = "#D8461A",
			},
			{
				s = Vector3.new(1.6, 1.1, 1.5),
				x = -2.6,
				y = 9.05,
				z = 8.6,
				a = Vector3.new(-0.15, 1.2, 0.2),
				c = "#FF5A1F",
			},
			{
				s = Vector3.new(1.2, 0.9, 1.1),
				x = -0.2,
				y = 10.55,
				z = 9.3,
				a = Vector3.new(0.1, 2.1, -0.15),
				c = "#F06A24",
			},
		}
	do
		P(
			mine,
			`Smoulder{i}`,
			g.s,
			pf * CFrame.new(g.x, g.y + g.s.Y / 2, g.z) * CFrame.Angles(g.a.X, g.a.Y, g.a.Z),
			hex(g.c),
			M.Neon
		)
	end
	-- nobody gets in: an invisible seal right behind the boards, the whole opening
	Kit.part(
		mine,
		"Seal",
		Vector3.new(OPEN_W - 0.4, OPEN_H - 0.1, 0.4),
		W(pf * CFrame.new(0, (OPEN_H - 0.1) / 2, -0.1)),
		dark,
		{ transparency = 1, query = false, touch = false }
	)
	-- left behind beside the walk (never on it): a derailed cart on its side, its mouth and its spilled
	-- ore towards the yard, and two piles of spare sleepers
	local tipped = oreCart(
		mine,
		"OldCart",
		W(pf * CFrame.new(-13.5, 0, -8) * CFrame.Angles(0, -1.8, 0)),
		hex("#8E5434"),
		nil,
		-- the roll is applied after the mirror W, so it takes the side's sign (with d = -1 the tub opened
		-- away from the yard: round 3 review)
		math.rad(84) * d
	)
	lumps(tipped, "Spill", pf, {
		{ s = Vector3.new(1.4, 1, 1.3), x = -12.85, y = 0, z = -10.7, a = Vector3.new(0.2, 0.4, 0.1) },
		{ s = Vector3.new(1.1, 0.8, 1), x = -12.4, y = 0, z = -12.3, a = Vector3.new(-0.1, 1.2, 0.2) },
		{ s = Vector3.new(0.9, 0.7, 0.9), x = -14.2, y = 0, z = -11.9, a = Vector3.new(0.15, 2.1, -0.1) },
		{ s = Vector3.new(0.8, 0.6, 0.7), x = -11.2, y = 0, z = -11.6, a = Vector3.new(-0.12, 0.6, 0.18) },
	}, ore)
	P(
		tipped,
		"SpillEmber",
		Vector3.new(0.7, 0.5, 0.7),
		pf * CFrame.new(-13, 0.25, -13.3) * CFrame.Angles(0.1, 0.7, 0.15),
		glow,
		M.Neon
	)
	sleeperPile(mine, "Sleepers1", W(pf * CFrame.new(13.5, 0, -8.5) * CFrame.Angles(0, -0.4, 0)), timberDark)
	sleeperPile(
		mine,
		"Sleepers2",
		W(pf * CFrame.new(-19, 0, -14.5) * CFrame.Angles(0, 1.1, 0)),
		shade(timberDark, 1.15)
	)
	-- the walk from the zone path ends at the scree's foot, straight out of the mouth (Biome keeps it
	-- clear of decor, vents and secrets)
	m:SetAttribute("Approach", Vector3.new(d, 0, 0))
	m:SetAttribute("ApproachFrom", at(mouthX + 9, zc))
	-- the ice slabs round the landmark's foot stay in the third towards the exit, off the walk
	m:SetAttribute("EncaseAway", Vector3.new(0, 0, 1))

	-- the railway (Architectural: rails are regular): out of the rubble along the walk, then a gentle S
	-- away from it into the yard, past the smithy to a buffer stop beside the smelter's ore bunker.
	-- Catmull-Rom through the control points, resampled by arc length; the rail lengths alternate width
	-- and height by a hair so their overlapping joints never share a face (CoplanarLint); the sleepers
	-- top out at 0.42, above every ground patch level (thaw discs reach 0.34); the ones nearest the mine
	-- lie skewed or are missing (abandoned). Rev 144 (rev 140 review: "the rails end under the rubble"):
	-- the rails begin half a stud past the second point, at a timber stop in front of the scree (its
	-- flanking lumps 1+ studs off the rail ends, the stop 0.5+ off every lump); the curve, the yard and
	-- every later rail are unchanged (the rail names start at _2).
	local ctrl = {
		Vector3.new(mouthX + 1.5, 0, zc),
		Vector3.new(mouthX + 8, 0, zc + 0.2),
		Vector3.new(mouthX + 18, 0, zc + 0.8),
		Vector3.new(mouthX + 34, 0, zc - 2),
		Vector3.new(-36, 0, 8),
		Vector3.new(-20, 0, 0),
		Vector3.new(-4, 0, -7),
		Vector3.new(12, 0, -11),
	}
	local line = Landmarks.railLine(ctrl, 4.5)
	local ties = Landmarks.railLine(ctrl, 2.5)
	local track = arch(m, "Track", "rail track")
	local TOP = Landmarks.SLEEPER_TOP
	local E = line[#line]
	local tE = Landmarks.tangent(line, #line)
	local tS = Landmarks.tangent(line, 2)
	local S0 = line[2] + tS * 0.5 -- where the rails begin by the mine
	for k, q in ties do
		if k == 7 or k == 11 or (q - E).Magnitude < 1 or (q - S0):Dot(tS) < 0.3 then
			continue -- two missing by the mine; none under either stop or past the mine's
		end
		local skew = if k <= 12 then (rng:NextNumber() - 0.5) * 0.5 else 0
		P(
			track,
			`Sleeper{k}`,
			Vector3.new(4.4, TOP, 0.9),
			CFrame.lookAt(q, q + Landmarks.tangent(ties, k)) * CFrame.new(0, TOP / 2, 0) * CFrame.Angles(0, skew, 0),
			if k % 3 == 0 then shade(timberDark, 1.12) else timberDark,
			M.Wood
		)
	end
	for side = -1, 1, 2 do
		local pts = {}
		for i, q in line do
			local t = Landmarks.tangent(line, i)
			table.insert(pts, q + Vector3.new(-t.Z, 0, t.X) * 1.5 * side)
		end
		pts[2] += S0 - line[2]
		for i = 2, #pts - 1 do
			local a, c = pts[i], pts[i + 1]
			local alt = i % 2
			local h = 0.44 + alt * 0.06
			P(
				track,
				`Rail{side}_{i}`,
				Vector3.new(0.4 + alt * 0.08, h, (c - a).Magnitude + 0.12),
				CFrame.lookAt((a + c) / 2, c) + Vector3.new(0, TOP + h / 2, 0),
				hex("#7D828C"),
				M.Metal
			):SetAttribute("Walkway", "rail track") -- loose props keep PlacementLint.WALK_CLEARANCE off it
		end
	end
	-- rev 144: the mine's end stop, all timber: a sill across the line behind the rail ends, two posts on
	-- it, a bumper beam on their faces and two struts back to the ground (inside the gap between the
	-- scree's flanking lumps; every piece 0.5+ off the rubble)
	local scf = CFrame.lookAt(S0, S0 + tS) -- +Z past the rail ends, towards the mine
	P(track, "MineStopSill", Vector3.new(4, 0.5, 0.8), scf * CFrame.new(0, 0.25, 0.5), timberDark, M.Wood)
	for s = -1, 1, 2 do
		P(
			track,
			`MineStopPost{s}`,
			Vector3.new(0.7, 1.6, 0.7),
			scf * CFrame.new(s * 1.5, 1.3, 0.45),
			postWood,
			M.SmoothPlastic
		)
		beam(
			track,
			`MineStopStrut{s}`,
			scf,
			Vector3.new(s * 1.5, 1.75, 0.75),
			Vector3.new(s * 1, 0.05, 2),
			0.45,
			shade(postWood, 1.15)
		)
	end
	P(track, "MineStopBeam", Vector3.new(4, 0.8, 0.7), scf * CFrame.new(0, 1.75, -0.25), beamWood, M.SmoothPlastic)
	-- buffer stop: a beam across the rail ends on two posts, a plate on its face
	local bcf = CFrame.lookAt(E, E - tE) -- -Z back along the track
	for side = -1, 1, 2 do
		P(
			track,
			`BufferPost{side}`,
			Vector3.new(0.7, 1.4, 0.7),
			bcf * CFrame.new(side * 1.5, 1.2, 0.35),
			hex("#3E2A1E"),
			M.SmoothPlastic
		)
	end
	P(track, "BufferSleeper", Vector3.new(4.6, 0.5, 0.9), bcf * CFrame.new(0, 0.25, 0.35), timberDark, M.Wood)
	P(track, "Buffer", Vector3.new(4.6, 0.8, 0.8), bcf * CFrame.new(0, 1.7, 0.35), hex("#8E2F24"), M.SmoothPlastic)
	P(
		track,
		"BufferPlate",
		Vector3.new(3, 0.4, 0.12),
		bcf * CFrame.new(0, 1.75, -0.11),
		hex("#D8D2C4"),
		M.SmoothPlastic
	)
	-- a loaded cart waits at the bunker, its wheels on the rail tops (no frost cap: the yard is warm)
	local cartAt = E - tE * 6
	local cart = oreCart(
		m,
		"Cart",
		W(CFrame.lookAt(cartAt, cartAt + tE) + Vector3.new(0, TOP + 0.47, 0)),
		rust,
		glow:Lerp(hex("#FFD27A"), 0.2)
	)
	cart:SetAttribute("PropKind", nil)
	cart:SetAttribute("Architectural", "cart on the track")

	-- the smelter beside the last stretch, on the side away from the walk; its tap hole looks down the
	-- line towards the path. In its frame the track runs at x = 14.
	local side = Vector3.new(tE.Z, 0, -tE.X)
	local s0 = E - tE * 7 + side * 14
	local sf = CFrame.lookAt(s0, s0 + tE)
	local smelter = arch(m, "Smelter", "smelter")
	S(smelter, "Plinth", sf, Vector3.new(14, 1.2, 14), 0, 0, 0, 0, stone, M.Basalt)
	S(smelter, "Hearth", sf, Vector3.new(11, 8, 11), 0, 1.2, 0, 0, brick, M.Brick)
	S(smelter, "BandLow", sf, Vector3.new(11.5, 0.7, 11.5), 0, 3.5, 0, 0, rust, M.CorrodedMetal)
	S(smelter, "BandHigh", sf, Vector3.new(11.5, 0.7, 11.5), 0, 7.6, 0, 0, rust, M.CorrodedMetal)
	S(smelter, "Shaft", sf, Vector3.new(8.6, 6.5, 8.6), 0, 9.2, 0, 0, brickDark, M.Brick)
	S(smelter, "Throat", sf, Vector3.new(6.4, 5, 6.4), 0, 15.7, 0, 0, brick, M.Brick)
	S(smelter, "Collar", sf, Vector3.new(7.2, 0.9, 7.2), 0, 20.7, 0, 0, rust, M.CorrodedMetal)
	S(smelter, "Flue", sf, Vector3.new(3.4, 13, 3.4), 0, 21.6, 0, 0, brickDark, M.Brick)
	S(smelter, "FlueBand", sf, Vector3.new(4, 0.8, 4), 0, 29, 0, 0, rust, M.CorrodedMetal)
	local flueGlow = S(smelter, "FlueGlow", sf, Vector3.new(3, 0.4, 3), 0, 34.4, 0, 0, glow, M.Neon)
	smoke(flueGlow, 3.5)
	-- the tap hole: a brick arch round a glowing mouth; molten metal pours over the plinth's edge into a
	-- runner channel and on to the casting bed
	for s = -1, 1, 2 do
		S(smelter, `Jamb{s}`, sf, Vector3.new(1.2, 4.2, 1), s * 2.2, 1.2, -5.8, 0, brickDark, M.Brick)
	end
	S(smelter, "Arch", sf, Vector3.new(5.6, 1.1, 1.2), 0, 5.4, -5.8, 0, brickDark, M.Brick)
	S(smelter, "Mouth", sf, Vector3.new(3.2, 4.2, 0.2), 0, 1.2, -5.6, 0, hex("#1A0D08"), M.SmoothPlastic)
	local tap = S(smelter, "TapHole", sf, Vector3.new(1.8, 2.2, 0.3), 0, 1.3, -5.75, 0, hex("#FF5A1F"), M.Neon)
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 22
	light.Brightness = 2
	light.Parent = tap
	sparks(tap)
	S(smelter, "Pour", sf, Vector3.new(1.2, 0.15, 1.5), 0, 1.2, -6.55, 0, glow, M.Neon)
	P(smelter, "Fall", Vector3.new(1, 1.25, 0.3), sf * CFrame.new(0, 0.625, -7.2), glow, M.Neon)
	-- rev 144 (owner 2026-12-08: "make the ingots prettier, some shading"; the runner and the ingots were
	-- flat Neon bars): the runner is a glowing core strip between darker crust banks with two floes of
	-- crust on it; it fills an iron mould on the ground, the fresh ingot in it still molten under broken
	-- crust; behind the mould, on the casting bed, the cast ingots lie in a small stack (two side by side,
	-- one across them) and one apart, turned: shaded gold and bronze bars.
	for s = -1, 1, 2 do
		S(smelter, `Curb{s}`, sf, Vector3.new(0.5, 0.9, 5.5), s * 0.85, 0, -9.8, 0, stone, M.Basalt)
		-- the crust banks rise from the core towards the curbs
		P(
			smelter,
			`RunnerCrust{s}`,
			Vector3.new(0.34, 0.2, 5.2 - (s + 1) * 0.15),
			sf * CFrame.new(s * 0.4, 0.4, -9.85 + s * 0.05) * CFrame.Angles(0, 0, s * 0.08),
			if s < 0 then hex("#3B2A24") else hex("#46322A"),
			M.SmoothPlastic
		)
	end
	S(smelter, "Runner", sf, Vector3.new(1.1, 0.3, 5.3), 0, 0, -9.85, 0, hex("#2C1D18"), M.SmoothPlastic)
	S(smelter, "RunnerCore", sf, Vector3.new(0.5, 0.12, 5.25), 0, 0.3, -9.85, 0, hex("#FF621E"), M.Neon)
	for i, f in { Vector3.new(0.03, -8.9, 0.3), Vector3.new(-0.04, -11.3, -0.4) } do
		P(
			smelter,
			`RunnerFloe{i}`,
			Vector3.new(0.36 - i * 0.03, 0.07, 0.62 - i * 0.08),
			sf * CFrame.new(f.X, 0.45, f.Y) * CFrame.Angles(0.05 * i, f.Z, -0.04),
			hex("#4A3028"),
			M.SmoothPlastic
		)
	end
	-- the mould at the runner's end: the molten top just over its rim, three plates of crust on it
	S(smelter, "Mould", sf, Vector3.new(1.9, 0.5, 3), 0, 0, -14.1, 0, hex("#2E3036"), M.Metal)
	S(smelter, "Molten", sf, Vector3.new(1.55, 0.08, 2.65), 0, 0.5, -14.1, 0, hex("#F2601C"), M.Neon)
	for i, c in
		{
			{ s = Vector3.new(1, 0.06, 0.85), x = -0.15, y = 0.6, z = -13.35, a = Vector3.new(0.04, 0.3, -0.05) },
			{ s = Vector3.new(0.9, 0.06, 0.75), x = 0.2, y = 0.605, z = -14.45, a = Vector3.new(-0.05, -0.45, 0.04) },
			{ s = Vector3.new(0.75, 0.05, 0.6), x = -0.28, y = 0.595, z = -14.94, a = Vector3.new(0.03, 0.8, 0.05) },
		}
	do
		P(
			smelter,
			`MouldCrust{i}`,
			c.s,
			sf * CFrame.new(c.x, c.y, c.z) * CFrame.Angles(c.a.X, c.a.Y, c.a.Z),
			({ hex("#5C2716"), hex("#4A1F12"), hex("#6B3019") })[i],
			M.SmoothPlastic
		)
	end
	S(smelter, "Bed", sf, Vector3.new(6, 0.7, 4.6), -0.3, 0, -18.1, 0, stone, M.Basalt)
	local I = Landmarks.INGOT
	for k, ing in
		{
			{ x = -2.35, y = 0.7, z = -18.4, yaw = 0.06, c = "#D6A23C" },
			{ x = -0.8, y = 0.7, z = -18.2, yaw = -0.04, c = "#C99234" },
			{ x = -1.55, y = 0.7 + I.h, z = -18.35, yaw = 1.62, c = "#E0B24E" },
			{ x = 1.5, y = 0.7, z = -17.6, yaw = 0.42, c = "#B9823A" },
		}
	do
		ingot(smelter, `Ingot{k}`, W(sf * CFrame.new(ing.x, ing.y, ing.z) * CFrame.Angles(0, ing.yaw, 0)), hex(ing.c))
	end
	-- the ore bunker between the furnace and the track: a timber bin heaped with ore, open to the cart
	S(smelter, "BinBack", sf, Vector3.new(0.6, 3.2, 6.4), 7.75, 0, 0, 0, timberDark, M.Wood)
	for s = -1, 1, 2 do
		S(smelter, `BinSide{s}`, sf, Vector3.new(3.4, 2.6, 0.6), 9.45, 0, s * 2.7, 0, timber, M.Wood)
	end
	-- (Studio review V24, 2026-12-09: the lumps reached through the bin's back and sides) every lump's turned
	-- box keeps 0.1 or more inside the bin's back (x 8.05) and sides (z +-2.4); one may stand out of the open front
	lumps(smelter, "BinOre", sf, {
		{ s = Vector3.new(2.2, 1.6, 2.2), x = 9.6, y = 0, z = -0.85, a = Vector3.new(0.08, 0.3, 0.06) },
		{ s = Vector3.new(2.0, 1.5, 2.0), x = 10.1, y = 0, z = 0.85, a = Vector3.new(-0.08, 1.1, 0.1) },
		{ s = Vector3.new(1.8, 1.4, 1.8), x = 9.5, y = 1.4, z = 0.1, a = Vector3.new(0.15, 0.6, -0.1) },
	}, ore)
	P(
		smelter,
		"BinEmber",
		Vector3.new(1, 0.8, 1),
		sf * CFrame.new(9.8, 1.8, -1.3) * CFrame.Angles(0.3, 0.9, 0.2),
		glow,
		M.Neon
	)

	-- the smithy on the same side as the smelter, beside the bend, open to the track (the walk passes on
	-- the track's other side); its front posts 6 studs off the line (round 1: a corner post stood 3
	-- studs from it, the eave over the rail)
	local k0 = 1
	for i, q in line do
		if math.abs(q.X + 28) < math.abs(line[k0].X + 28) then
			k0 = i
		end
	end
	local tm = line[math.min(k0 + 2, #line)] - line[math.max(k0 - 2, 1)]
	local look = Vector3.new(-tm.Z, 0, tm.X).Unit -- left of the line's run: towards the walk
	local c0 = line[k0] - look * 12
	local smf = CFrame.lookAt(c0, c0 + look)
	local smithyWood = hex("#4E3524")
	local smithy = arch(m, "Smithy", "smithy")
	S(smithy, "Floor", smf, Vector3.new(15, 0.5, 11), 0, 0, 0, 0, stone, M.Basalt)
	S(smithy, "BackWall", smf, Vector3.new(13.6, 4.6, 1), 0, 0.5, 4.6, 0, brick, M.Brick)
	for i, c in { Vector2.new(-6.6, -4.4), Vector2.new(6.6, -4.4), Vector2.new(-6.6, 4.4), Vector2.new(6.6, 4.4) } do
		S(smithy, `Post{i}`, smf, Vector3.new(1, 9, 1), c.X, 0.5, c.Y, 0, smithyWood, M.SmoothPlastic)
	end
	S(smithy, "EaveF", smf, Vector3.new(15, 0.8, 1), 0, 9.5, -4.4, 0, hex("#6B4A30"), M.SmoothPlastic)
	S(smithy, "EaveB", smf, Vector3.new(15.1, 0.8, 1), 0, 9.5, 4.4, 0, hex("#6B4A30"), M.SmoothPlastic)
	-- the rusty pitched roof: each plane's underside runs through an eave's top (10.3 at 4.4 out) up to
	-- the ridge (13 over the middle), 1.4 of overhang; a ridge cap where they meet
	-- corrugated iron: raised ribs down each plane (round 1: one flat plane read as orange plastic)
	local pitch = math.atan2(2.7, 4.4)
	for s = -1, 1, 2 do
		local rcf = smf * CFrame.new(0, 11.22, s * 2.9) * CFrame.Angles(s * pitch, 0, 0) * CFrame.new(0, 0.25, -s * 0.1)
		P(smithy, `Roof{s}`, Vector3.new(16 + (s + 1) * 0.1, 0.5, 7), rcf, hex("#7A4026"), M.CorrodedMetal)
		for i, x in { -7.1, -3.6, 0.1, 3.5, 7 } do
			P(
				smithy,
				`Rib{s}_{i}`,
				Vector3.new(0.35, 0.18, 7.1),
				rcf * CFrame.new(x, 0.32, 0),
				hex("#A65F38"),
				M.CorrodedMetal
			)
		end
	end
	S(smithy, "Ridge", smf, Vector3.new(16.6, 0.6, 1.2), 0, 13.3, 0, 0, hex("#3E2A1E"), M.SmoothPlastic)
	-- the hearth against the back wall: glowing coals, a hood, the chimney up through the roof
	S(smithy, "Hearth", smf, Vector3.new(5.6, 3.2, 3.6), -2.4, 0.5, 2.3, 0, brick, M.Brick)
	local coals = S(smithy, "Coals", smf, Vector3.new(4, 0.5, 2), -2.4, 3.45, 1.9, 0, glow, M.Neon)
	local fire = Instance.new("PointLight")
	fire.Color = glow
	fire.Range = 14
	fire.Brightness = 1.5
	fire.Parent = coals
	S(smithy, "Hood", smf, Vector3.new(5, 1.4, 3.2), -2.4, 6.6, 2.7, 0, brickDark, M.Brick)
	S(smithy, "Chimney", smf, Vector3.new(2.4, 12, 2.4), -2.4, 3.7, 4.2, 0, brick, M.Brick)
	S(smithy, "ChimneyBand", smf, Vector3.new(2.9, 0.6, 2.9), -2.4, 13.6, 4.2, 0, rust, M.CorrodedMetal)
	local cap = S(smithy, "ChimneyCap", smf, Vector3.new(3, 0.5, 3), -2.4, 15.7, 4.2, 0, brickDark, M.Brick)
	smoke(cap, 2.5)
	-- bellows on the hearth's left, coal on its right
	S(smithy, "Bellows", smf, Vector3.new(1.6, 1.2, 2.8), -6, 0.5, 2.2, 0, hex("#6A4A38"), M.Wood)
	local top =
		Kit.wedge(smithy, "BellowsTop", Vector3.new(1.6, 0.8, 2.8), W(smf * CFrame.new(-6, 2.1, 2.2)), hex("#7A5A44"))
	top.Material = M.Wood
	S(smithy, "Nozzle", smf, Vector3.new(1.4, 0.4, 0.4), -4.7, 0.9, 2.2, 0, iron, M.Metal)
	lumps(smithy, "Coal", smf, {
		{ s = Vector3.new(1.4, 0.9, 1.2), x = 1.6, y = 0.5, z = 2.8, a = Vector3.new(0.1, 0.4, 0.15) },
		{ s = Vector3.new(1.1, 0.8, 1), x = 2.7, y = 0.5, z = 3.3, a = Vector3.new(-0.12, 1.3, 0.1) },
		{ s = Vector3.new(0.9, 0.7, 0.9), x = 2, y = 1.2, z = 3, a = Vector3.new(0.2, 0.7, -0.15) },
	}, { hex("#1C1A20"), hex("#26232B") })
	-- the anvil on its stump in front of the hearth, a glowing bar on it
	local acf = smf * CFrame.new(-1.6, 0, -1.2) * CFrame.Angles(0, 0.3, 0)
	S(smithy, "Stump", acf, Vector3.new(2.2, 2, 2.2), 0, 0.5, 0, 0, timberDark, M.Wood)
	S(smithy, "AnvilFoot", acf, Vector3.new(2, 0.6, 1.2), 0, 2.5, 0, 0, iron, M.Metal)
	S(smithy, "AnvilWaist", acf, Vector3.new(1.1, 0.7, 0.9), 0, 3.1, 0, 0, iron, M.Metal)
	S(smithy, "AnvilFace", acf, Vector3.new(2.8, 0.7, 1.2), 0, 3.8, 0, 0, shade(iron, 1.25), M.Metal)
	S(smithy, "AnvilHorn", acf, Vector3.new(1.3, 0.45, 0.7), 1.95, 3.9, 0, 0, shade(iron, 1.25), M.Metal)
	S(smithy, "Bar", acf, Vector3.new(0.9, 0.3, 0.45), -0.5, 4.5, 0.1, 0.4, glow, M.Neon)
	-- the quench trough, its water frozen solid
	S(smithy, "Trough", smf, Vector3.new(4.4, 1.6, 1.8), 4.2, 0.5, -0.8, -0.1, timber, M.Wood)
	S(smithy, "TroughIce", smf, Vector3.new(3.8, 0.12, 1.2), 4.2, 2.1, -0.8, -0.1, hex("#CFE8F2"), M.Glacier)
	-- the tool rack between the right-hand posts: hammers and tongs hang from a bar
	S(smithy, "Rack", smf, Vector3.new(0.4, 0.4, 7.8), 6.6, 6.4, 0, 0, timberDark, M.Wood)
	S(smithy, "Hammer1", smf, Vector3.new(0.25, 2.2, 0.25), 6.45, 4.5, -2.2, 0, timber, M.Wood)
	S(smithy, "Hammer1Head", smf, Vector3.new(0.5, 0.5, 1.1), 6.45, 4.4, -2.2, 0, iron, M.Metal)
	S(smithy, "Tongs1", smf, Vector3.new(0.18, 2.6, 0.18), 6.45, 4.1, 0.25, 0, iron, M.Metal)
	S(smithy, "Tongs2", smf, Vector3.new(0.18, 2.6, 0.18), 6.45, 4.15, 0.6, 0, shade(iron, 1.2), M.Metal)
	S(smithy, "Hammer2", smf, Vector3.new(0.25, 2, 0.25), 6.45, 4.7, 2.4, 0, timber, M.Wood)
	S(smithy, "Hammer2Head", smf, Vector3.new(0.45, 0.45, 0.9), 6.45, 4.6, 2.4, 0, iron, M.Metal)

	-- obsidian spires in two clumps of uneven size off the yard and the walk; slag tipped behind the
	-- smelter
	for i, sp in
		{
			-- (nearest-neighbour gaps 11, 14 and 11: a tight trio on the entry side of the walk, a pair beyond
			-- the smithy towards the exit; an even spread of five failed PlacementLint "even" once settle() nudged them)
			Vector3.new(-17, 1.6, 33),
			Vector3.new(-25, 1.2, 41),
			Vector3.new(-8, 1.4, 44),
			Vector3.new(-44, 1.7, -22),
			Vector3.new(-37, 1.1, -31),
		}
	do
		Scenery.place("spire", m, `spire{i}`, at(sp.X, sp.Z), rng:NextNumber() * math.pi * 2, sp.Y, b, rng)
	end
	-- (slag within 47 of the centre: a pebble nudged by settle() stays inside the footprint)
	for i, sl in { Vector2.new(15, -40), Vector2.new(7, -43), Vector2.new(19, -35.5) } do
		Scenery.place(
			"slag",
			m,
			`Slag{i}`,
			at(sl.X, sl.Y),
			rng:NextNumber() * math.pi * 2,
			1.2 + rng:NextNumber() * 0.5,
			b,
			rng
		)
	end
	return 52
end

-- 6. Mushroom Grotto: a stepped dome carried by giant mushroom columns, glowing crystals around
-- The Grotto's spring (Studio review 2026-12-09, V28: "a flat purple glowing plane that does not read as
-- liquid"), built as the zone's approved pond is (Scenery grottoPond): open water in a stepped outline
-- (the layout's rows on its own grid, Logic/StepRows) held by a kerb of light stone a little higher than
-- the water. One water box spans the rows' whole extent (0.3 under the kerb all round, so no side shows)
-- over one dark bed; see-through with a sheen, so what lies under it gives the depth: light stone shelves
-- in the shallows along some row ends, the dark bed, and in the deep middle a violet glow (the spring's
-- light). At one end the spring wells out of a stepped rock: a stream runs out of a slot over a stone lip
-- and falls into the pool (stacked see-through blocks round a glowing core), with foam and splash chunks
-- where it lands; two short flecks of light lie on the surface. Heights over
-- the snow (the bed clears the highest thaw patch, 0.34). Own stream (seed + SPRING_STREAM), so the
-- landmark's stream draws as before. Returns the bed's top (the crystal cluster stands on it).
local SPRING = { BED = 0.38, GLOW = 0.44, SHELF = 0.52, WATER = 0.68, BANK = 0.86, TERRACE = 0.14, RIM = 1.4 }
local SPRING_STREAM = 4453
local function grottoSpring(m: Model, b: Biome, cf: CFrame, layout: { Props.Disc }): number
	local S = SPRING
	local rng = Random.new(b.seed + SPRING_STREAM)
	local stones = { hex("#9A90B8"), hex("#8A80A8"), hex("#A79EC4") }
	local function box(name: string, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, c: Color3)
		return Kit.part(
			m,
			name,
			Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			cf * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
			c,
			{ material = M.SmoothPlastic }
		)
	end
	local circles = {}
	for _, c in layout do
		table.insert(circles, { x = c.x, z = c.z, r = c.d / 2 })
	end
	local depth = Props.rowDepth(layout)
	type Row = { x0: number, x1: number, z0: number, z1: number }
	local rows: { Row } = {}
	for _, r in StepRows.of(circles, depth, false, depth / 2) do
		local last = rows[#rows]
		if last and last.z0 == r.z0 then
			last.x0, last.x1 = math.min(last.x0, r.x0), math.max(last.x1, r.x1)
		elseif r.x1 - r.x0 >= 1.5 then
			table.insert(rows, { x0 = r.x0, x1 = r.x1, z0 = r.z0, z1 = r.z1 })
		end
	end
	local x0, x1 = math.huge, -math.huge
	for _, r in rows do
		x0, x1 = math.min(x0, r.x0), math.max(x1, r.x1)
	end
	local z0, z1 = rows[1].z0, rows[#rows].z1
	-- the bed, the deep glow and the water
	box("Bed", x0 - 0.3, x1 + 0.3, -0.05, S.BED, z0 - 0.3, z1 + 0.3, hex("#241D38"))
	local gw, gd = (x1 - x0) * 0.5, (z1 - z0) * 0.45
	local gx, gz = (x0 + x1) / 2, (z0 + z1) / 2
	local glow = box("Glow", gx - gw / 2, gx + gw / 2, S.BED, S.GLOW, gz - gd / 2, gz + gd / 2, hex("#7A5AE0"))
	glow.Material = M.Neon
	local light = Instance.new("PointLight")
	light.Color = hex("#B98CFF")
	light.Range = 18
	light.Brightness = 1.2
	light.Parent = glow
	local water = box("Water", x0 - 0.3, x1 + 0.3, S.BED, S.WATER, z0 - 0.3, z1 + 0.3, hex("#6A62D0"))
	water.Transparency = 0.42
	water.Reflectance = 0.3
	water.CanCollide = false
	-- the kerb: a piece beyond each row's ends out to its own reach, the end shores beyond the first and
	-- last rows; each piece 0-2 terrace steps over the kerb height, in one of three stone tones
	local piece = 0
	local function kerb(xa: number, xb: number, za: number, zb: number): Part?
		if xb - xa < 0.05 or zb - za < 0.05 then
			return nil
		end
		piece += 1
		local top = S.BANK + rng:NextInteger(0, 2) * S.TERRACE
		return box(`Kerb{piece}`, xa, xb, -0.05, top, za, zb, stones[rng:NextInteger(1, #stones)])
	end
	local function reach(): number
		return S.RIM * (0.75 + rng:NextNumber() * 0.6)
	end
	local wl, wr = x0, x1 -- the side kerbs' farthest outer edges: the end shores span them
	for _, r in rows do
		local l, rr = x0 - reach(), x1 + reach()
		kerb(l, r.x0, r.z0, r.z1)
		kerb(r.x1, rr, r.z0, r.z1)
		wl, wr = math.min(wl, l), math.max(wr, rr)
	end
	-- each end shore in two pieces of their own reach, split somewhere along it
	for _, e in { { z = z0, dir = -1 }, { z = z1, dir = 1 } } do
		local split = wl + (wr - wl) * (0.35 + rng:NextNumber() * 0.3)
		for _, span in { { wl, split }, { split, wr } } do
			local d = reach()
			kerb(span[1], span[2], math.min(e.z, e.z + e.dir * d), math.max(e.z, e.z + e.dir * d))
		end
	end
	-- shallows: a light shelf under the water along most row ends, 0.2 into the kerb (0.1 inside the bed's
	-- and the water's ends), at most half the row's width out and 0.15 inside its z span, so no face of it
	-- lies on a face of the bed, the water, the kerb or the other end's shelf
	for k, r in rows do
		for _, side in { -1, 1 } do
			if rng:NextNumber() < 0.7 then
				local sw = math.min(0.8 + rng:NextNumber() * 0.9, (r.x1 - r.x0) / 2 - 0.15)
				local span = r.z1 - r.z0 - 0.3
				local sd = span * (0.5 + rng:NextNumber() * 0.4)
				local sz = r.z0 + 0.15 + (span - sd) * rng:NextNumber()
				local edge = if side < 0 then r.x0 else r.x1
				local xa, xb = edge - side * sw, edge + side * 0.2
				box(
					`Shelf{k}{if side < 0 then "L" else "R"}`,
					math.min(xa, xb),
					math.max(xa, xb),
					S.BED - 0.1,
					S.SHELF,
					sz,
					sz + sd,
					hex("#B8B0D6")
				)
			end
		end
	end
	-- the source: a stepped rock on the north kerb with a dark slot over a stone lip; the water runs out of
	-- the slot over the lip and falls into the pool (Studio review 2 2026-12-09, P04b: a thin pale strip
	-- under the lip barely read as water). The fall is four stacked see-through blocks, each a little wider
	-- and further out than the one above (the arc of falling water), round a thin glowing core, landing in
	-- a foam patch with a raised middle and splash chunks against the stream's foot. Every block butts or
	-- sits 0.02-0.04 into the next, so no two faces share a plane; nothing round.
	local first = rows[1]
	local sx = first.x0 + (first.x1 - first.x0) * (0.3 + rng:NextNumber() * 0.4)
	local face = z0 - 0.15 -- the rock's front face, just back from the water's edge
	local rockTop = S.BANK + 1.9
	box("SourceRock", sx - 1.4, sx + 1.3, -0.05, rockTop, face - 1.9, face, hex("#6E6490"))
	box("SourceRock2", sx - 0.9, sx + 1.0, rockTop, rockTop + 1.1, face - 1.6, face - 0.5, hex("#7E74A0"))
	-- a low step on the rock's right shoulder, so the source reads as a stepped crag, not one box
	box("SourceRock3", sx + 0.55, sx + 1.25, rockTop, rockTop + 0.5, face - 0.45, face - 0.05, hex("#766C98"))
	local lipY = rockTop - 0.85
	box("Lip", sx - 0.45, sx + 0.45, lipY, lipY + 0.3, face, face + 0.7, hex("#9A90B8"))
	box("Mouth", sx - 0.4, sx + 0.4, lipY + 0.3, rockTop - 0.12, face, face + 0.05, hex("#241D38"))
	local function wet(
		name: string,
		xa: number,
		xb: number,
		ya: number,
		yb: number,
		za: number,
		zb: number,
		c: Color3,
		t: number
	): Part
		local part = box(name, xa, xb, ya, yb, za, zb, c)
		part.Transparency = t
		part.CanCollide = false
		return part
	end
	local fallColor = hex("#B9B0FA")
	wet("LipFlow", sx - 0.34, sx + 0.34, lipY + 0.24, lipY + 0.36, face - 0.05, face + 0.78, fallColor, 0.3)
	-- the fall: four blocks from just under the flow's top down into the pool
	local fallTop, fallFoot = lipY + 0.31, S.WATER - 0.1
	local h = (fallTop - fallFoot) / 4
	local back = face + 0.74 -- the top block's back face, 0.04 in front of the lip's
	local fall = {
		{ w = 0.62, d = 0.22, dz = 0, dx = 0 },
		{ w = 0.7, d = 0.26, dz = 0.03, dx = 0.02 },
		{ w = 0.66, d = 0.3, dz = 0.07, dx = -0.03 },
		{ w = 0.84, d = 0.34, dz = 0.1, dx = 0.01 },
	}
	local c1 = back + fall[1].d / 2
	for k, f in fall do
		local cx, cz = sx + f.dx, c1 + f.dz
		local y1 = fallTop - (k - 1) * h
		local seg =
			wet(`Trickle{k}`, cx - f.w / 2, cx + f.w / 2, y1 - h, y1, cz - f.d / 2, cz + f.d / 2, fallColor, 0.32)
		seg.Reflectance = 0.2
	end
	-- the light core inside every block of the fall, from under the pool's surface to under the top
	local core = wet(
		"TrickleCore",
		sx - 0.1,
		sx + 0.1,
		S.WATER - 0.04,
		fallTop - 0.05,
		c1 - 0.03,
		c1 + 0.05,
		hex("#EEEAFF"),
		0.15
	)
	core.Material = M.Neon
	-- foam where the fall lands: a patch on the water, a raised middle, splash chunks against the foot, and two
	-- flecks drifting off down the pool; each kept `m` inside the rows it lies over (a different `m` for
	-- tiles that stack, so two cut at one row end never share a side face)
	local function overWater(xa: number, xb: number, za: number, zb: number, keep: number): (number, number)
		for _, r in rows do
			if r.z1 > za and r.z0 < zb then
				xa, xb = math.max(xa, r.x0 + keep), math.min(xb, r.x1 - keep)
			end
		end
		return xa, xb
	end
	local foamColor = hex("#E6E1FF")
	local foam = {
		{ name = "Foam1", x0 = -0.85, x1 = 0.8, za = 0.5, zb = 1.6, y0 = -0.02, y1 = 0.04, m = 0.1 },
		{ name = "Foam2", x0 = -0.6, x1 = 0.55, za = 0.68, zb = 1.38, y0 = 0.02, y1 = 0.09, m = 0.2 },
		{ name = "Splash1", x0 = -0.56, x1 = -0.38, za = 0.9, zb = 1.06, y0 = 0.07, y1 = 0.27, m = 0.3 },
		{ name = "Splash2", x0 = 0.4, x1 = 0.53, za = 0.9, zb = 1.05, y0 = 0.07, y1 = 0.21, m = 0.3 },
		{ name = "Splash3", x0 = -0.12, x1 = 0.1, za = 1.09, zb = 1.26, y0 = 0.07, y1 = 0.17, m = 0.3 },
		{ name = "Foam3", x0 = -0.62, x1 = -0.02, za = 1.75, zb = 2.2, y0 = -0.02, y1 = 0.05, m = 0.1 },
		{ name = "Foam4", x0 = 0.1, x1 = 0.6, za = 2.35, zb = 2.75, y0 = -0.02, y1 = 0.06, m = 0.1 },
	}
	for _, f in foam do
		local xa, xb = overWater(sx + f.x0, sx + f.x1, face + f.za, face + f.zb, f.m)
		if xb - xa > 0.08 then
			wet(f.name, xa, xb, S.WATER + f.y0, S.WATER + f.y1, face + f.za, face + f.zb, foamColor, 0.12)
		end
	end
	-- two short flecks of light on the open water
	for k = 1, 2 do
		local r = rows[math.clamp(math.floor(#rows / 2) + k - 1, 1, #rows)]
		local len = 0.9 + rng:NextNumber() * 0.6
		local cx = r.x0 + 1 + rng:NextNumber() * math.max(r.x1 - r.x0 - 2 - len, 0) + len / 2
		local cz = r.z0 + (r.z1 - r.z0) * (0.3 + rng:NextNumber() * 0.4)
		local fleck = box(
			`Fleck{k}`,
			cx - len / 2,
			cx + len / 2,
			S.WATER - 0.02,
			S.WATER + 0.03,
			cz - 0.12,
			cz + 0.12,
			hex("#C9C1FF")
		)
		fleck.Transparency = 0.35
		fleck.CanCollide = false
	end
	return S.BED
end

BUILDERS.grotto = function(m, b, p, rng)
	local pal = b.palette
	local vault = arch(m, "Vault", "mushroom colonnade")
	local caps = { hex("#E86FB3"), hex("#B88AF0"), hex("#E86FB3"), hex("#6FC7E8"), hex("#B88AF0"), hex("#E86FB3") }
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + (rng:NextNumber() - 0.5) * 0.18
		local q = p + Vector3.new(math.cos(a) * 26, 0, math.sin(a) * 26)
		cylinderAt(vault, `Stem{i}`, CFrame.new(q), 4.2, 18, hex("#E8DCF2"))
		B(vault, `Gills{i}`, Vector3.new(12, 0.6, 12), q, 0, 17.4, 0, a, shade(caps[i + 1], 0.7))
		B(vault, `Cap{i}`, Vector3.new(14, 4, 14), q, 0, 18, 0, a, caps[i + 1])
		B(vault, `Spot{i}`, Vector3.new(2, 0.4, 2), q, 3, 22, 2, a, hex("#F7F0FF"), M.Neon)
	end
	local y = 22
	local w = 62
	for k = 1, 4 do
		B(
			vault,
			`Dome{k}`,
			Vector3.new(w, 4, w),
			p,
			0,
			y,
			0,
			if k % 2 == 0 then math.rad(45) else 0,
			if k % 2 == 0 then pal.ground2 else pal.wall,
			M.Rock
		)
		y += 4
		w *= 0.72
	end
	B(vault, "Lantern", Vector3.new(5, 5, 5), p, 0, y, 0, math.rad(45), hex("#B98CFF"), M.Neon)
	-- a glowing spring under the vault (owner playtest 2026-12-03: a flat neon sheet read as nothing;
	-- Studio review 2026-12-09, V28: the flat purple Neon plane still did not read as liquid)
	local spring = arch(m, "Spring", "glowing spring in a stone kerb")
	local poolAt = CFrame.new(p + Vector3.new(1, 0, 2)) * CFrame.Angles(0, 0.3, 0)
	local layout = Props.discLayout(16, 12, rng)
	local bedTop = grottoSpring(spring, b, poolAt, layout)
	Scenery.place("crystal", m, "SpringCrystal", p + Vector3.new(1, bedTop, 2), 0.4, 1.5, b, rng)
	ringOf(m, "crystal", 5, b, p, 33, 42, 1, 1.6, rng)
	ringOf(m, "mushroomSmall", 6, b, p, 12, 20, 0.9, 1.4, rng)
	return 46
end

-- 7. Polar Observatory (spec rev 135; owner 2026-12-08: "make the observatory prettier: a real, full
-- building at normal scale, with an interior inside"). A round stone hall (a 12-sided drum on a stone
-- foundation) under a navy dome of panels with an open slit; a great brass refractor on a stone pier
-- pokes out through the slit. The door (7 x 9.9 studs) faces the zone path, turned towards the entry,
-- under a timber porch with a lantern and two steps; a stone walk leads out to the snow. A keeper's
-- wing with a lit window, a smoking chimney and a closed store door leans on the drum's side.
-- Inside (floor 1.9 studs up, walls 15.7 studs tall, open up into the dome): the telescope on its
-- pier with a stair and a railed gallery to the eyepiece, a writing desk with books, an astrolabe and
-- a lamp, a bookshelf, a map table with an orrery, a map cabinet, a globe, a stove with a wood box
-- and an armchair on a rug, a floor lamp, a round rug at the door and three charts on the walls.
-- Laid out in the observatory's frame (Landmarks.observatoryFrame). Every piece stays inside the
-- footprint radius (50); the scenery round it keeps 6 studs inside it.
local OBS = {
	TURN = math.rad(30), -- the door turns this far from facing the path towards the zone's entry
	FOUND_R = 21, -- the round stone foundation, top FOUND_TOP
	FOUND_TOP = 1.6,
	-- the drum's walls, jambs and pilasters stand 0.15 into the foundation (map-wide pass: the 12-sided
	-- foundation is flat wedges, so their bottoms no longer rest on a round top; set in, they are hidden)
	WALL_FOOT = 1.45,
	FLOOR_R = 17.9, -- the wooden floor's reach (its edge runs inside the walls)
	FLOOR_A = 18.2, -- the 12-sided floor's apothem (map-wide pass): between the walls' 17.4 and 19
	FLOOR_TOP = 1.9,
	A_OUT = 19, -- outer apothem of the 12-sided drum
	WALL_T = 1.6, -- so the hall's inner apothem is 17.4
	WALL_TOP = 17.6,
	DOOR_HALF = 3.5, -- the door opening: 7 wide, from the threshold to DOOR_TOP
	THRESH_TOP = 1.96,
	DOOR_TOP = 11.9,
	WINDOWS = { 2, 5, 7, 10 }, -- panels with a window (panel i faces i * 30 degrees round from the door)
	CORNICE_IN = 17,
	CORNICE_OUT = 19.7,
	CORNICE_H = 1.2,
	DOME_Y = 18.8, -- the dome's centre: the cornice top
	DOME_R = 18.2,
	DOME_BANDS = { { 0, 25 }, { 25, 50 }, { 50, 72 } }, -- the panel rings (elevation, degrees); a crown above
	DOME_T = 0.8, -- the facets' thickness (inwards from the dome's surface)
	SLIT = 1, -- the panel column left open: the telescope's azimuth (30 degrees)
	PIER_TOP = 10.5,
	PIVOT_Y = 15.8, -- the tube clears the pier's cap and turntable; the eyepiece is at head height on the deck
	TILT = math.rad(35), -- the tube's elevation
	TUBE = { -6, 26 }, -- the tube from / to (studs along it from the pivot)
	-- the observing bridge (owner 2026-12-08: "a more normal little bridge to the telescope"): its deck
	-- in the telescope's frame T (x across the tube, z back along it from the pier), at a height that puts
	-- a standing observer's eye (4.7 over the deck) at the eyepiece (11.5); the deck runs under the
	-- eyepiece, the stair rises along +Z to its front edge
	DECK_TOP = 6.8,
	BRIDGE = { x0 = -2.6, x1 = 8.0, z0 = 4.6, z1 = 9.6 },
	BRIDGE_POSTS = { xs = { -2.0, 3.2, 7.4 }, zs = { 5.2, 9.0 } }, -- 0.7-stud posts, floor to rail
	STAIR = { x0 = 3.6, x1 = 7.0, risers = 6, run = 1.2 },
	CHAIR = Vector3.new(0, 0, 7.9), -- the observer's chair on the deck, facing the eyepiece (-Z)
}
Landmarks.OBS = OBS

-- The observatory's frame: origin the hall's centre on the ground, local -Z out of the door (towards
-- the zone path, turned OBS.TURN towards the entry, +Z), +Y up. `pathSide`: +1 when the path is on +X.
function Landmarks.observatoryFrame(p: Vector3, pathSide: number): CFrame
	local look = Vector3.new(pathSide * math.cos(OBS.TURN), 0, math.sin(OBS.TURN))
	return CFrame.lookAt(p, p + look)
end

-- An upright cylinder whose bottom centre sits at (x, y, z) of `cf`.
local function vcyl(
	m: Instance,
	name: string,
	cf: CFrame,
	x: number,
	y: number,
	z: number,
	d: number,
	h: number,
	c: Color3,
	mat: Enum.Material?
): Part
	return Kit.part(
		m,
		name,
		Vector3.new(h, d, d),
		cf * CFrame.new(x, y + h / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		c,
		{ material = mat or M.SmoothPlastic, shape = Enum.PartType.Cylinder }
	)
end

-- A cylinder from world point `a` to `c`.
local function rod(
	m: Instance,
	name: string,
	a: Vector3,
	c: Vector3,
	d: number,
	color: Color3,
	mat: Enum.Material?
): Part
	return Kit.part(
		m,
		name,
		Vector3.new((c - a).Magnitude, d, d),
		CFrame.lookAt((a + c) / 2, c) * CFrame.Angles(0, math.rad(90), 0),
		color,
		{ material = mat or M.SmoothPlastic, shape = Enum.PartType.Cylinder }
	)
end

local function ballAt(m: Instance, name: string, cf: CFrame, d: number, c: Color3, mat: Enum.Material?): Part
	return Kit.part(
		m,
		name,
		Vector3.new(d, d, d),
		cf,
		c,
		{ material = mat or M.SmoothPlastic, shape = Enum.PartType.Ball }
	)
end

local function warmLight(part: BasePart, range: number, brightness: number, color: Color3?, shadows: boolean?)
	local l = Instance.new("PointLight")
	l.Color = color or hex("#FFC27A")
	l.Range = range
	l.Brightness = brightness
	l.Shadows = shadows == true
	l.Parent = part
end

-- `PropKind` and the pivot; indoor furniture carries `Indoor` (no frost cap, Scenery.frostCaps)
local function prop(m: Model, kind: string, cf: CFrame, outdoor: boolean?): Model
	m:SetAttribute("PropKind", kind)
	if not outdoor then
		m:SetAttribute("Indoor", true)
	end
	m.WorldPivot = cf
	return m
end

-- Interior props: `cf` is the centre of the footprint on the floor, local -Z the front. Furniture is
-- painted (SmoothPlastic): the wood texture (TP_Wood) on small parts read as red brick (review, iter 1).
local PAINT = M.SmoothPlastic
local BRASS = hex("#C9A24E")
local IRON = hex("#34363E")
local PARCHMENT = hex("#E6D6AE")
local NAVY = hex("#1E2B52")

-- A writing desk: two drawer pedestals under the top, a stack of books, an open book, a brass astrolabe
-- on a stand and a green-shaded lamp (a warm light).
local function obsDesk(parent: Instance, cf: CFrame, wood: Color3): Model
	local d = Kit.model(parent, "Desk")
	for i, sx in { -1, 1 } do
		Props.block(d, `Pedestal{i}`, cf, Vector3.new(1.4, 2.9, 2.3), sx * 2.1, 0, 0.1, 0, wood, PAINT)
	end
	Props.block(d, "Top", cf, Vector3.new(5.8, 0.35, 2.7), 0, 2.9, 0, 0, shade(wood, 0.8), PAINT)
	local top = 3.25
	Props.block(d, "Book1", cf, Vector3.new(1.3, 0.3, 0.9), 1.9, top, -0.2, 0.12, hex("#9C3B3B"))
	Props.block(d, "Book2", cf, Vector3.new(1.15, 0.26, 0.85), 1.95, top + 0.3, -0.25, -0.1, hex("#3E6B4A"))
	Props.block(d, "Book3", cf, Vector3.new(1.0, 0.32, 0.8), 1.85, top + 0.56, -0.2, 0.25, hex("#2E3F6E"))
	Props.block(d, "Cover", cf, Vector3.new(1.9, 0.08, 1.3), -0.5, top, -0.3, 0.18, hex("#6E2A2A"))
	Props.block(d, "Pages", cf, Vector3.new(1.75, 0.12, 1.15), -0.5, top + 0.08, -0.3, 0.18, hex("#F2E8D0"))
	Props.block(d, "Stand", cf, Vector3.new(0.4, 0.5, 0.4), 0.7, top, 0.75, 0, IRON)
	Kit.part(
		d,
		"Astrolabe",
		Vector3.new(0.12, 1.2, 1.2),
		cf * CFrame.new(0.7, top + 1.1, 0.75) * CFrame.Angles(0, math.rad(90), 0),
		BRASS,
		{ shape = Enum.PartType.Cylinder }
	)
	vcyl(d, "LampBase", cf, -2.2, top, 0.7, 0.8, 0.15, IRON)
	Props.block(d, "LampStem", cf, Vector3.new(0.15, 1.3, 0.15), -2.2, top + 0.15, 0.7, 0, IRON)
	Props.block(d, "LampShade", cf, Vector3.new(1.0, 0.55, 1.0), -2.2, top + 1.35, 0.7, 0, hex("#3E7A5A"))
	local bulb =
		Props.block(d, "LampBulb", cf, Vector3.new(0.5, 0.2, 0.5), -2.2, top + 1.15, 0.7, 0, hex("#FFD58A"), M.Neon)
	warmLight(bulb, 16, 2.2)
	return prop(d, "Desk", cf)
end

local function obsChair(parent: Instance, cf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "Chair")
	for i, sx in { -1, 1 } do
		Props.block(c, `Side{i}`, cf, Vector3.new(0.3, 1.9, 1.7), sx * 0.8, 0, 0, 0, shade(wood, 0.9), PAINT)
	end
	Props.block(c, "Seat", cf, Vector3.new(1.9, 0.3, 1.9), 0, 1.9, 0, 0, wood, PAINT)
	Props.block(c, "Back", cf, Vector3.new(1.9, 2.4, 0.3), 0, 2.2, 0.8, 0, wood, PAINT)
	return prop(c, "Chair", cf)
end

-- A tall bookshelf: plinth, sides, back, top, two shelves and three uneven groups of books per level.
local function obsBookshelf(parent: Instance, cf: CFrame, wood: Color3): Model
	local s = Kit.model(parent, "Bookshelf")
	Props.block(s, "Plinth", cf, Vector3.new(6.4, 0.4, 1.7), 0, 0, 0, 0, shade(wood, 0.8), PAINT)
	for i, sx in { -1, 1 } do
		Props.block(s, `Side{i}`, cf, Vector3.new(0.4, 7.0, 1.7), sx * 3.0, 0.4, 0, 0, wood, PAINT)
	end
	Props.block(s, "Back", cf, Vector3.new(5.6, 7.0, 0.3), 0, 0.4, 0.7, 0, shade(wood, 0.75), PAINT)
	Props.block(s, "Top", cf, Vector3.new(6.6, 0.4, 1.8), 0, 7.4, 0, 0, shade(wood, 0.8), PAINT)
	Props.block(s, "Shelf1", cf, Vector3.new(5.6, 0.25, 1.4), 0, 2.7, 0.05, 0, wood, PAINT)
	Props.block(s, "Shelf2", cf, Vector3.new(5.6, 0.25, 1.4), 0, 5.0, 0.05, 0, wood, PAINT)
	-- per level: x, width, height of each group of books (colours in `tones`)
	local levels: { { y: number, books: { Vector3 } } } = {
		{ y = 0.4, books = { Vector3.new(-1.85, 1.6, 1.9), Vector3.new(-0.3, 1.1, 1.6), Vector3.new(1.5, 1.3, 2.0) } },
		{ y = 2.95, books = { Vector3.new(-1.7, 1.4, 1.7), Vector3.new(0.05, 0.9, 1.4), Vector3.new(1.7, 1.2, 0.6) } },
		{ y = 5.25, books = { Vector3.new(-1.6, 1.0, 1.8), Vector3.new(0.3, 1.5, 1.5), Vector3.new(1.9, 0.8, 1.6) } },
	}
	local tones = { "#9C3B3B", "#3E6B4A", "#2E3F6E", "#B08A52", "#7A2E3A", "#5A6E8E", "#2E5A7A", "#6B4A30", "#8E6A2E" }
	for l, level in levels do
		for k, bk in level.books do
			local tone = hex(tones[(l - 1) * 3 + k])
			Props.block(s, `Books{l}_{k}`, cf, Vector3.new(bk.Y, bk.Z, 1.1), bk.X, level.y, 0.0, 0, tone)
		end
	end
	return prop(s, "Bookshelf", cf)
end

-- A low map cabinet with drawer lines and two rolled charts on top.
local function obsCabinet(parent: Instance, cf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "MapCabinet")
	Props.block(c, "Body", cf, Vector3.new(4.6, 2.8, 1.9), 0, 0, 0, 0, wood, PAINT)
	Props.block(c, "Top", cf, Vector3.new(4.9, 0.25, 2.1), 0, 2.8, 0, 0, shade(wood, 0.8), PAINT)
	for k, y in { 0.95, 1.9 } do
		Props.block(c, `Drawer{k}`, cf, Vector3.new(4.2, 0.12, 0.08), 0, y, -0.98, 0, IRON)
	end
	for k, z in { -0.35, 0.4 } do
		Kit.part(
			c,
			`Scroll{k}`,
			Vector3.new(3.0 - k * 0.4, 0.45, 0.45),
			cf * CFrame.new(-0.2 + k * 0.3, 3.05 + 0.225, z) * CFrame.Angles(0, 0.08 * k, 0),
			if k == 1 then PARCHMENT else shade(PARCHMENT, 0.9),
			{ shape = Enum.PartType.Cylinder }
		)
	end
	return prop(c, "MapCabinet", cf)
end

-- A globe on a turned stand: base, post, the ocean ball with two land patches, a brass horizon ring
-- and a tilted axis.
local function obsGlobe(parent: Instance, cf: CFrame, wood: Color3): Model
	local g = Kit.model(parent, "Globe")
	vcyl(g, "Base", cf, 0, 0, 0, 1.8, 0.3, wood, PAINT)
	Props.block(g, "Post", cf, Vector3.new(0.35, 2.0, 0.35), 0, 0.3, 0, 0, wood, PAINT)
	local c = cf * CFrame.new(0, 3.2, 0)
	ballAt(g, "Ball", c, 2.2, hex("#3D7CC9"))
	vcyl(g, "Ring", c, 0, -0.07, 0, 2.7, 0.14, BRASS)
	Kit.part(g, "Axis", Vector3.new(3.0, 0.14, 0.14), c * CFrame.Angles(0, 0, math.rad(67)), BRASS, {
		shape = Enum.PartType.Cylinder,
	})
	for k, a in { { 0.5, 0.35, 1.0, 0.8 }, { -0.9, -0.3, 0.7, 0.9 } } do
		-- a land patch tangent to the ball's front face (yaw, pitch); on a square globe (Kit.square, the
		-- map-wide pass) a plate set 0.02 into one of its faces (the front, then the right), clear of the ring
		local at = if Kit.square
			then c * CFrame.Angles(0, if k == 1 then 0 else -math.pi / 2, 0) * CFrame.new(
				if k == 1 then 0.3 else -0.3,
				if k == 1 then 0.5 else -0.55,
				-1.14
			)
			else c * CFrame.Angles(0, a[1], 0) * CFrame.Angles(a[2], 0, 0) * CFrame.new(0, 0, -1.04)
		Kit.part(g, `Land{k}`, Vector3.new(a[3], a[4], 0.12), at, hex("#7FA35A"))
	end
	return prop(g, "Globe", cf)
end

-- A map table on two trestles with a star chart, a rolled map and a brass orrery (a glowing sun, two
-- planets on arms).
local function obsMapTable(parent: Instance, cf: CFrame, wood: Color3): Model
	local t = Kit.model(parent, "MapTable")
	for i, sx in { -1, 1 } do
		Props.block(t, `Trestle{i}`, cf, Vector3.new(0.5, 2.9, 2.4), sx * 2.0, 0, 0, 0, shade(wood, 0.9), PAINT)
	end
	Props.block(t, "Top", cf, Vector3.new(5.4, 0.3, 3.3), 0, 2.9, 0, 0, wood, PAINT)
	local top = 3.2
	Props.block(t, "Chart", cf, Vector3.new(3.0, 0.06, 2.2), -0.9, top, 0.15, 0.08, NAVY)
	for k, s in { { -1.6, 0.6 }, { -0.5, 0.0 }, { -0.1, 0.8 } } do
		Props.block(
			t,
			`Star{k}`,
			cf,
			Vector3.new(0.22, 0.04, 0.22),
			s[1],
			top + 0.06,
			s[2],
			0.4,
			hex("#E8F0FF"),
			M.Neon
		)
	end
	Kit.part(t, "Scroll", Vector3.new(2.6, 0.4, 0.4), cf * CFrame.new(-0.8, top + 0.2, -1.25), PARCHMENT, {
		shape = Enum.PartType.Cylinder,
	})
	local o = cf * CFrame.new(1.7, top, 0.2)
	vcyl(t, "OrreryBase", o, 0, 0, 0, 1.3, 0.3, BRASS)
	Props.block(t, "OrreryPost", o, Vector3.new(0.15, 1.3, 0.15), 0, 0.3, 0, 0, BRASS)
	ballAt(t, "Sun", o * CFrame.new(0, 2.0, 0), 0.8, hex("#FFC85A"), M.Neon)
	-- arms: length, turn, height on the post, planet size
	local arms = { { 1.5, 0.6, 1.0, 0.42 }, { 1.0, -1.8, 1.4, 0.32 } }
	local planetTones = { hex("#5C8FD6"), hex("#D0644A") }
	for k, arm in arms do
		local a = o * CFrame.new(0, arm[3], 0) * CFrame.Angles(0, arm[2], 0)
		local len = arm[1]
		Kit.part(t, `Arm{k}`, Vector3.new(len, 0.08, 0.08), a * CFrame.new(len / 2, 0, 0), BRASS)
		ballAt(t, `Planet{k}`, a * CFrame.new(len, 0, 0), arm[4], planetTones[k])
	end
	return prop(t, "MapTable", cf)
end

-- A cast-iron stove on legs: a glowing door (a warm light), a top plate with a kettle, and a pipe up
-- and back into the wall (`toWall`: studs from the stove's centre to the wall's inner face, behind it).
local function obsStove(parent: Instance, cf: CFrame, toWall: number): Model
	local s = Kit.model(parent, "Stove")
	for i, sx in { -1, 1 } do
		Props.block(s, `Leg{i}`, cf, Vector3.new(0.3, 0.6, 1.8), sx * 0.85, 0, 0, 0, IRON)
	end
	Props.block(s, "Body", cf, Vector3.new(2.2, 2.4, 2.0), 0, 0.6, 0, 0, hex("#2F3036"))
	Props.block(s, "Plate", cf, Vector3.new(2.5, 0.2, 2.3), 0, 3.0, 0, 0, IRON)
	local glow = Props.block(s, "Fire", cf, Vector3.new(1.0, 0.8, 0.06), 0, 1.2, -1.02, 0, hex("#FF8A3C"), M.Neon)
	warmLight(glow, 18, 2.6, hex("#FF9A4A"), true)
	vcyl(s, "Pipe", cf, 0, 3.2, 0.45, 0.75, 8.6, IRON)
	rod(
		s,
		"Flue",
		(cf * CFrame.new(0, 11.4, 0.1)).Position,
		(cf * CFrame.new(0, 11.4, toWall + 0.8)).Position,
		0.75,
		IRON
	)
	-- where the flue enters the wall (it read as ending in mid-air, review round 2)
	Props.block(s, "Collar", cf, Vector3.new(1.5, 1.5, 0.12), 0, 11.4 - 0.75, toWall - 0.06, 0, IRON)
	vcyl(s, "Kettle", cf, -0.5, 3.2, -0.35, 0.9, 0.6, hex("#7A3B2E"))
	vcyl(s, "Lid", cf, -0.5, 3.8, -0.35, 0.35, 0.15, IRON)
	return prop(s, "Stove", cf)
end

local function obsWoodBox(parent: Instance, cf: CFrame, wood: Color3): Model
	local w = Kit.model(parent, "WoodBox")
	Props.block(w, "Box", cf, Vector3.new(1.8, 1.2, 1.2), 0, 0, 0, 0, wood, PAINT)
	-- the top log rests on the two below: in their groove when round, on their tops when square (Kit.square)
	local topY = if Kit.square then 1.75 else 1.65
	for k, l in { { -0.15, 1.25, -0.25, 0.1 }, { 0.2, 1.25, 0.25, -0.15 }, { 0, topY, 0, 0.3 } } do
		Kit.part(
			w,
			`Log{k}`,
			Vector3.new(1.7, 0.5, 0.5),
			cf * CFrame.new(l[1], l[2], l[3]) * CFrame.Angles(0, l[4], 0),
			hex("#6B4A30"),
			{ shape = Enum.PartType.Cylinder, material = PAINT }
		)
	end
	return prop(w, "WoodBox", cf)
end

local function obsArmchair(parent: Instance, cf: CFrame, wood: Color3): Model
	local a = Kit.model(parent, "Armchair")
	local cloth = hex("#8E3B3B")
	Props.block(a, "Base", cf, Vector3.new(2.4, 0.9, 2.3), 0, 0, 0, 0, shade(wood, 0.7), PAINT)
	Props.block(a, "Cushion", cf, Vector3.new(1.5, 0.45, 1.8), 0, 0.9, -0.15, 0, cloth)
	Props.block(a, "Back", cf, Vector3.new(2.4, 2.6, 0.5), 0, 0.9, 0.9, 0, shade(cloth, 0.9))
	for i, sx in { -1, 1 } do
		Props.block(a, `Arm{i}`, cf, Vector3.new(0.45, 1.0, 1.8), sx * 0.975, 0.9, -0.15, 0, shade(cloth, 0.85))
	end
	return prop(a, "Armchair", cf)
end

-- A rug: a border, the field and a diamond in the middle (rectangular), or three discs (round: w nil).
local function obsRug(parent: Instance, cf: CFrame, colors: { Color3 }, w: number?, dz: number?): Model
	local r = Kit.model(parent, "Rug")
	if w and dz then
		Props.block(r, "Border", cf, Vector3.new(w, 0.06, dz), 0, 0, 0, 0, colors[1])
		Props.block(r, "Field", cf, Vector3.new(w - 0.9, 0.06, dz - 0.9), 0, 0.06, 0, 0, colors[2])
		Props.block(r, "Diamond", cf, Vector3.new(1.4, 0.06, 1.4), 0, 0.12, 0, math.rad(45), colors[3])
	else
		vcyl(r, "Border", cf, 0, 0, 0, 6.2, 0.06, colors[1])
		vcyl(r, "Field", cf, 0, 0.06, 0, 5.2, 0.06, colors[2])
		vcyl(r, "Star", cf, 0, 0.12, 0, 1.8, 0.06, colors[3])
	end
	return prop(r, "Rug", cf)
end

local function obsFloorLamp(parent: Instance, cf: CFrame): Model
	local l = Kit.model(parent, "FloorLamp")
	vcyl(l, "Base", cf, 0, 0, 0, 1.1, 0.2, IRON)
	Props.block(l, "Pole", cf, Vector3.new(0.22, 5.2, 0.22), 0, 0.2, 0, 0, BRASS)
	Props.block(l, "Shade", cf, Vector3.new(1.4, 0.9, 1.4), 0, 5.2, 0, 0, hex("#EADBB8"))
	local bulb = Props.block(l, "Bulb", cf, Vector3.new(0.7, 0.25, 0.7), 0, 4.95, 0, 0, hex("#FFD58A"), M.Neon)
	warmLight(bulb, 20, 2.2)
	return prop(l, "FloorLamp", cf)
end

-- A longcase clock: plinth, case, a glazed door with the pendulum's bob, a hood with the dial.
local function obsClock(parent: Instance, cf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "Clock")
	Props.block(c, "Plinth", cf, Vector3.new(1.9, 0.7, 1.3), 0, 0, 0, 0, shade(wood, 0.75), PAINT)
	Props.block(c, "Case", cf, Vector3.new(1.5, 4.6, 1.1), 0, 0.7, 0.05, 0, wood, PAINT)
	Props.block(c, "Door", cf, Vector3.new(0.9, 2.6, 0.1), 0, 1.4, -0.53, 0, hex("#2A2F3A"))
	Kit.part(
		c,
		"Bob",
		Vector3.new(0.06, 0.55, 0.55),
		cf * CFrame.new(0, 2.0, -0.6) * CFrame.Angles(0, math.rad(90), 0),
		BRASS,
		{
			shape = Enum.PartType.Cylinder,
		}
	)
	Props.block(c, "Hood", cf, Vector3.new(1.9, 1.7, 1.35), 0, 5.3, 0.02, 0, shade(wood, 0.85), PAINT)
	Kit.part(
		c,
		"Dial",
		Vector3.new(0.08, 1.2, 1.2),
		cf * CFrame.new(0, 6.15, -0.71) * CFrame.Angles(0, math.rad(90), 0),
		PARCHMENT,
		{
			shape = Enum.PartType.Cylinder,
		}
	)
	Props.block(c, "Hand", cf, Vector3.new(0.08, 0.5, 0.04), 0, 6.15, -0.77, math.rad(0), IRON)
	return prop(c, "Clock", cf)
end

-- The observer's chair on the bridge (replaces the round-seated stool, owner 2026-12-08: no round
-- shapes): four legs with a footrest bar, a square seat 1.6 over the deck and a slatted back; local -Z
-- the way the observer faces. A seated eye (about 2.5 over the seat) comes to the eyepiece's height.
local function obsObserverChair(parent: Instance, cf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "ObserverChair")
	for i, q in { Vector2.new(-0.6, -0.6), Vector2.new(0.6, -0.6), Vector2.new(-0.6, 0.6), Vector2.new(0.6, 0.6) } do
		Props.block(c, `Leg{i}`, cf, Vector3.new(0.25, 1.4, 0.25), q.X, 0, q.Y, 0, shade(wood, 0.85), PAINT)
	end
	Props.block(c, "Footrest", cf, Vector3.new(1.2, 0.18, 0.18), 0, 0.45, -0.6, 0, shade(wood, 0.75), PAINT)
	Props.block(c, "Seat", cf, Vector3.new(1.6, 0.25, 1.6), 0, 1.4, 0, 0, wood, PAINT)
	for i, sx in { -0.6, 0.6 } do
		Props.block(c, `BackPost{i}`, cf, Vector3.new(0.25, 2.2, 0.25), sx, 1.65, 0.6, 0, shade(wood, 0.85), PAINT)
	end
	Props.block(c, "BackRail", cf, Vector3.new(1.5, 0.5, 0.2), 0, 3.15, 0.6, 0, wood, PAINT)
	Props.block(c, "BackSlat", cf, Vector3.new(0.5, 1.3, 0.12), 0, 1.85, 0.62, 0, shade(wood, 0.92), PAINT)
	return prop(c, "ObserverChair", cf)
end

-- Wall charts (in the hall's model): `wf` sits on the wall's inner face at the chart's bottom edge,
-- local -Z out into the hall. A frame board, the chart, and its picture in thin pieces.
local function chartBoard(c: Model, wf: CFrame, w: number, h: number, inner: Color3, wood: Color3)
	Props.block(c, "Frame", wf, Vector3.new(w, h, 0.2), 0, 0, -0.08, 0, wood, PAINT)
	Props.block(c, "Sheet", wf, Vector3.new(w - 0.6, h - 0.6, 0.1), 0, 0.3, -0.21, 0, inner)
end

local function onChart(
	c: Model,
	name: string,
	wf: CFrame,
	x: number,
	y: number,
	size: Vector3,
	rot: number,
	color: Color3,
	mat: Enum.Material?,
	sink: number?
): Part
	-- on the sheet's face, 0.01 into it (`sink`: further in, so a piece's faces clear another's)
	local z = -0.26 - size.Z / 2 + 0.01 + (sink or 0)
	return Kit.part(c, name, size, wf * CFrame.new(x, y, z) * CFrame.Angles(0, 0, rot), color, {
		material = mat or M.SmoothPlastic,
	})
end

local function obsStarChart(parent: Instance, wf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "StarChart")
	chartBoard(c, wf, 3.8, 4.8, NAVY, wood)
	local pts = { Vector2.new(-0.9, 3.9), Vector2.new(0.25, 3.1), Vector2.new(0.95, 1.95), Vector2.new(-0.35, 1.2) }
	for k, q in pts do
		onChart(c, `Star{k}`, wf, q.X, q.Y, Vector3.new(0.34, 0.34, 0.06), math.rad(45), hex("#F4F8FF"), M.Neon)
		local n = pts[k + 1]
		if n then
			local dv = n - q
			onChart(
				c,
				`Line{k}`,
				wf,
				(q.X + n.X) / 2,
				(q.Y + n.Y) / 2,
				Vector3.new(0.08, dv.Magnitude, 0.06),
				math.atan2(dv.Y, dv.X) - math.pi / 2,
				hex("#8FA8D8"),
				nil,
				0.03 -- the stars' faces 0.03 in front of the lines' (one plane flickered)
			)
		end
	end
	return prop(c, "StarChart", wf)
end

local function obsWorldMap(parent: Instance, wf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "WallMap")
	chartBoard(c, wf, 5.2, 3.6, PARCHMENT, wood)
	for k, l in { { -1.3, 2.1, 1.5, 1.1, 0.3 }, { 0.6, 1.4, 1.2, 1.4, -0.4 }, { 1.6, 2.4, 0.8, 0.6, 0.9 } } do
		onChart(c, `Land{k}`, wf, l[1], l[2], Vector3.new(l[3], l[4], 0.05), l[5], hex("#8FA86A"))
	end
	return prop(c, "WallMap", wf)
end

local function obsPlanetChart(parent: Instance, wf: CFrame, wood: Color3): Model
	local c = Kit.model(parent, "PlanetChart")
	chartBoard(c, wf, 3.2, 4.6, NAVY, wood)
	-- the sun and three planets: x, y, diameter
	local discs = {
		Vector3.new(-0.4, 3.4, 1.4),
		Vector3.new(0.55, 2.5, 0.5),
		Vector3.new(-0.3, 1.65, 0.7),
		Vector3.new(0.6, 0.9, 0.4),
	}
	local discTones = { hex("#F2C14E"), hex("#5C8FD6"), hex("#D0644A"), hex("#7FB38A") }
	for k, d in discs do
		onChart(c, `Disc{k}`, wf, d.X, d.Y, Vector3.new(d.Z, d.Z, 0.05), 0, discTones[k])
	end
	-- the discs were cylinders facing the hall; since the map-wide pass (Kit.square, 2026-12-09) they stay
	-- the square plates onChart lays on the board
	for _, part in c:GetChildren() do
		if not Kit.square and part:IsA("Part") and part.Name:match("^Disc") then
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(0.05, part.Size.X, part.Size.X)
			part.CFrame = part.CFrame * CFrame.Angles(0, math.rad(90), 0)
		end
	end
	return prop(c, "PlanetChart", wf)
end

BUILDERS.polar = function(m, b, p, rng)
	local pal = b.palette
	local style = Scenery.STYLE[b.id]
	local frost = (style.props :: any).frost or hex("#EEF3FA")
	local pathSide = if p.X < b.origin.X then 1 else -1
	local F = Landmarks.observatoryFrame(p, pathSide)
	-- the zone's ice slabs (world/Biome) stand farther out and only behind it on the right, away from the
	-- wing (they crowded the porch, then framed the back as a mirrored pair); a clear walk to the path
	m:SetAttribute("EncaseFrom", 34)
	m:SetAttribute("Approach", F.LookVector)
	m:SetAttribute("EncaseAway", (F * CFrame.Angles(0, math.rad(40), 0)).LookVector)
	local stone = hex("#8C7A66") -- warm carved stone against the cold snow
	local trim = hex("#B8A88E")
	local footing = hex("#6F7B8E")
	local wood = hex("#7A5A3E")
	local timber = hex("#5A3D28") -- painted beams and posts
	local roof = hex("#4A5468")
	local domeA, domeB = hex("#36528F"), hex("#5476B8")
	local glass = hex("#BFDDF2")
	local Cy, R = OBS.DOME_Y, OBS.DOME_R
	local tan15 = math.tan(math.rad(15))
	local function at(x: number, y: number, z: number): Vector3
		return (F * CFrame.new(x, y, z)).Position
	end
	-- a block whose bottom centre sits at (x, y, z) of the frame, turned by `turn`
	local function box(
		parent: Instance,
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		turn: number,
		c: Color3,
		mat: Enum.Material?
	): Part
		return Props.block(parent, name, F, size, x, y, z, turn, c, mat)
	end
	-- panel i's frame: local -Z out through the panel's middle (azimuth i * 30 degrees from the door)
	local function panel(i: number): CFrame
		return F * CFrame.Angles(0, -i * math.pi / 6, 0)
	end

	-- the hall ------------------------------------------------------------------------------------
	local obs = arch(m, "Observatory", "observatory hall and dome")
	-- the foundation and the floor are 12-sided like the drum (map-wide pass 2026-12-09: they were discs),
	-- each side's middle facing a panel's: the foundation's apothem holds the old disc's 12-gon, the floor's
	-- edge runs inside the walls (between the inner apothem 17.4 and the outer 19)
	local function facing(k: number): Vector3
		return (F * CFrame.Angles(0, -k * math.pi / 6, 0)).LookVector
	end
	Props.polygon(
		obs,
		"Foundation",
		F,
		12,
		OBS.FOUND_R * math.cos(math.pi / 12),
		facing,
		OBS.FOUND_TOP,
		OBS.FOUND_TOP + 0.4,
		footing,
		M.Rock
	)
	Props.polygon(obs, "Floor", F, 12, OBS.FLOOR_A, facing, OBS.FLOOR_TOP, OBS.FLOOR_TOP - OBS.FOUND_TOP, wood, M.Wood)
	local W = 2 * OBS.A_OUT * tan15
	local aMid = OBS.A_OUT - OBS.WALL_T / 2
	local aIn = OBS.A_OUT - OBS.WALL_T
	for i = 0, 11 do
		local pf = panel(i)
		-- neighbouring panels' corners overlap: their tops (and the cornices on them) sit a step apart
		local lift = (i % 2) * 0.06
		local top = OBS.WALL_TOP + lift
		local function piece(name: string, u0: number, u1: number, y0: number, y1: number)
			Kit.part(
				obs,
				name,
				Vector3.new(u1 - u0, y1 - y0, OBS.WALL_T),
				pf * CFrame.new((u0 + u1) / 2, (y0 + y1) / 2, -aMid),
				stone,
				{ material = M.Sandstone }
			)
		end
		if i == 0 then
			local h = OBS.DOOR_HALF
			piece("DoorJambL", -W / 2, -h, OBS.WALL_FOOT, top)
			piece("DoorJambR", h, W / 2, OBS.WALL_FOOT, top)
			piece("DoorHead", -h, h, OBS.DOOR_TOP, top)
			-- a stone lintel proud of the wall, a little lower than the opening's top (one plane flickered)
			Kit.part(
				obs,
				"Lintel",
				Vector3.new(2 * h + 1.8, 1.2, 0.5),
				pf * CFrame.new(0, OBS.DOOR_TOP + 0.5, -(OBS.A_OUT + 0.23)),
				trim,
				{
					material = M.Sandstone,
				}
			)
			Kit.part(
				obs,
				"Threshold",
				Vector3.new(2 * h, OBS.THRESH_TOP - OBS.FOUND_TOP, 2.4),
				pf * CFrame.new(0, (OBS.FOUND_TOP + OBS.THRESH_TOP) / 2, -(aMid + 0.0)),
				trim,
				{ material = M.Sandstone }
			)
		elseif table.find(OBS.WINDOWS, i) then
			local hw, lo, hi = 1.8, 6.5, 13.5
			piece(`Wall{i}L`, -W / 2, -hw, OBS.WALL_FOOT, top)
			piece(`Wall{i}R`, hw, W / 2, OBS.WALL_FOOT, top)
			piece(`Wall{i}Sill`, -hw, hw, OBS.WALL_FOOT, lo)
			piece(`Wall{i}Head`, -hw, hw, hi, top)
			Kit.part(
				obs,
				`Glass{i}`,
				Vector3.new(2 * hw, hi - lo, 0.2),
				pf * CFrame.new(0, (lo + hi) / 2, -aMid),
				glass,
				{
					transparency = 0.45,
				}
			)
			-- an outside sill with snow on it
			Kit.part(
				obs,
				`Ledge{i}`,
				Vector3.new(2 * hw + 0.8, 0.4, 0.9),
				pf * CFrame.new(0, lo - 0.14, -(OBS.A_OUT + 0.43)),
				trim,
				{
					material = M.Sandstone,
				}
			)
			Kit.part(
				obs,
				`LedgeSnow{i}`,
				Vector3.new(2 * hw + 0.3, 0.3 + (i % 3) * 0.04, 0.7),
				pf * CFrame.new(0, lo + 0.06 + (0.3 + (i % 3) * 0.04) / 2, -(OBS.A_OUT + 0.45)),
				frost,
				{ material = M.Snow }
			)
		else
			piece(`Wall{i}`, -W / 2, W / 2, OBS.WALL_FOOT, top)
		end
		-- the cornice: the dome's track, a ledge on both sides of the wall
		local Wc = 2 * OBS.CORNICE_OUT * tan15
		Kit.part(
			obs,
			`Cornice{i}`,
			Vector3.new(Wc, OBS.CORNICE_H, OBS.CORNICE_OUT - OBS.CORNICE_IN),
			pf * CFrame.new(0, top + OBS.CORNICE_H / 2, -(OBS.CORNICE_IN + OBS.CORNICE_OUT) / 2),
			trim,
			{ material = M.Sandstone }
		)
		-- snow on the ledge round the dome's foot, on most segments, uneven
		if rng:NextNumber() < 0.75 then
			local len = 3.5 + rng:NextNumber() * 4.5
			local th = 0.35 + rng:NextNumber() * 0.35
			local u = (rng:NextNumber() * 2 - 1) * (4.6 - len / 2)
			Kit.part(
				obs,
				`CorniceSnow{i}`,
				Vector3.new(len, th, 0.85),
				pf * CFrame.new(u, top + OBS.CORNICE_H + th / 2, -19.175),
				frost,
				{ material = M.Snow }
			)
		end
	end

	-- pale stone pilasters on the drum's corners (the back read as a plain silo, review round 2); none
	-- beside the door (the porch roof covers those corners) or where the wing joins
	for i = 0, 11 do
		if i == 0 or i == 8 or i == 9 or i == 11 then
			continue
		end
		local a = (i + 0.5) * math.pi / 6
		Kit.part(
			obs,
			`Pilaster{i}`,
			Vector3.new(1.3, OBS.WALL_TOP - 0.3 - OBS.WALL_FOOT, 1.3),
			F
				* CFrame.Angles(0, -a, 0)
				* CFrame.new(0, (OBS.WALL_FOOT + OBS.WALL_TOP - 0.3) / 2, -(OBS.A_OUT / math.cos(math.rad(15)) - 0.2)),
			trim,
			{ material = M.Sandstone }
		)
	end

	-- the dome (spec rev 140, owner 2026-12-08: "the textures on the roof overlap each other"): a
	-- twelve-sided polyhedral dome, every facet the exact trapezoid between the sphere's points at its
	-- ring's elevations, so neighbouring facets meet edge to edge and never overlap. Rectangular
	-- panels (rev 135) were as wide as a ring's foot and stuck out past the narrower top as triangles
	-- over the next column, and each ring ran 0.3 into the next. A facet is a rectangle as wide as its
	-- top edge with a right-angled WedgePart on each side; all three share the outer plane and the
	-- slab runs DOME_T inwards, so at every convex joint the slabs cross inside each other. Three
	-- rings of twelve columns, one column left open (the slit) with brass rails along its edges, and a
	-- crown of twelve triangles to the apex under a brass finial.
	do
		local h = math.rad(15)
		local t = OBS.DOME_T
		local bands = table.clone(OBS.DOME_BANDS)
		table.insert(bands, { OBS.DOME_BANDS[#OBS.DOME_BANDS][2], 90 })
		-- the ring's foot and top (panel frame: centre on the axis, -Z out through the column's middle)
		local function ring(e: number): (Vector3, number)
			local rho = R * math.cos(e)
			return Vector3.new(0, Cy + R * math.sin(e), -rho * math.cos(h)), rho * math.sin(h)
		end
		for j = 0, 11 do
			local pj = panel(j)
			local c = if j % 2 == 0 then domeA else domeB
			for k, band in bands do
				local crown = k == #bands
				if j == OBS.SLIT and not crown then
					continue
				end
				local B0, hb = ring(math.rad(band[1]))
				local T0, ht = ring(math.rad(band[2]))
				local L = (T0 - B0).Magnitude
				local v = (T0 - B0).Unit -- up the facet
				local n = v:Cross(Vector3.xAxis) -- out of the facet
				local mid = (B0 + T0) / 2 - n * (t / 2)
				local name = if crown then `DomeCrown{j}` else `Dome{j}_{k}`
				if ht > 0.01 then
					Kit.part(obs, name, Vector3.new(2 * ht, L, t), pj * CFrame.fromMatrix(mid, Vector3.xAxis, v), c)
				end
				-- the side wedges: right angle at the foot beside the rectangle, the slope along the edge
				local dw = hb - ht
				for _, s in { -1, 1 } do
					local zAxis = Vector3.xAxis * -s -- the wedge's +Z (its tall back) faces the rectangle
					local wcf = pj
						* CFrame.fromMatrix(mid + Vector3.xAxis * s * (ht + dw / 2), v:Cross(zAxis), v, zAxis)
					local wp = Kit.wedge(obs, `{name}{if s < 0 then "L" else "R"}`, Vector3.new(t, L, dw), wcf, c)
					wp.TopSurface = Enum.SurfaceType.Smooth
					wp.BottomSurface = Enum.SurfaceType.Smooth
				end
				-- brass rails along the slit's edges, standing 0.15 proud of the facet's edge (so no
				-- side shares the wedge's slope plane) and sunk 0.05 into it
				local side = if j == OBS.SLIT - 1 then 1 elseif j == OBS.SLIT + 1 then -1 else 0
				if side ~= 0 and not crown then
					local rw, rh = 0.6, 0.45
					local a = B0 + Vector3.xAxis * side * hb
					local top = T0 + Vector3.xAxis * side * ht
					local e = (top - a).Unit
					local q = n:Cross(e)
					if q.X * side > 0 then
						q = -q -- in the facet, from the edge towards the column's middle
					end
					local centre = (a + top) / 2 + q * (rw / 2 - 0.15) + n * (rh / 2 - 0.05)
					Kit.part(
						obs,
						`Rail{j}_{k}`,
						Vector3.new(rw, rh, (top - a).Magnitude + 0.24),
						pj * CFrame.fromMatrix(centre, q, n),
						BRASS
					)
				end
			end
		end
		-- the finial on the apex: a brass collar over the crown's point, a post and a ball
		local apexY = Cy + R
		vcyl(obs, "FinialCollar", CFrame.new(p), 0, apexY - 0.4, 0, 2.2, 0.6, BRASS)
		vcyl(obs, "FinialPost", CFrame.new(p), 0, apexY + 0.2, 0, 0.7, 1.4, BRASS)
		ballAt(obs, "FinialBall", CFrame.new(p + Vector3.new(0, apexY + 1.6 + 0.6, 0)), 1.4, BRASS)
	end

	-- wall charts (in the hall: they hang on its walls)
	local function wallAt(i: number, u: number, y: number): CFrame
		return panel(i) * CFrame.new(u, y, -aIn) * CFrame.Angles(0, math.pi, 0)
	end
	obsStarChart(obs, wallAt(1, 0.6, 6.2), timber)
	obsWorldMap(obs, wallAt(3, 0, 6.6), timber)
	obsPlanetChart(obs, wallAt(11, -0.8, 6.0), timber)
	obs.WorldPivot = F -- the observatory's frame (tests read the layout from it)
	-- indoors: no falling snow while the camera is in the hall (WeatherController; a cylinder round the
	-- pivot's axis, from the ground to the dome's top)
	CollectionService:AddTag(obs, Landmarks.INDOOR_TAG)
	obs:SetAttribute("IndoorRadius", OBS.A_OUT)
	obs:SetAttribute("IndoorTop", OBS.DOME_Y + OBS.DOME_R)

	-- the telescope: a stone pier, a fork mount and a long brass tube out through the slit ------------
	-- (the tube, its shield and finder do not collide: nobody climbs it out of the slit)
	local T = panel(OBS.SLIT) -- local -Z: the tube's azimuth; +X across it
	local scope = Kit.model(m, "Telescope")
	-- a slender cast-iron column on a stone foot (a 3.6-stud stone block read as filler, review round 2)
	local column = hex("#3F4450")
	Props.block(scope, "PierFoot", T, Vector3.new(3.6, 1.1, 3.6), 0, OBS.FLOOR_TOP, 0, 0, trim, M.Sandstone)
	Props.block(scope, "Pier", T, Vector3.new(2.2, OBS.PIER_TOP - OBS.FLOOR_TOP, 2.2), 0, OBS.FLOOR_TOP, 0, 0, column)
	Props.block(scope, "PierBand", T, Vector3.new(2.6, 0.5, 2.6), 0, OBS.PIER_TOP - 2.2, 0, 0, BRASS)
	Props.block(scope, "PierCap", T, Vector3.new(4.6, 0.8, 4.6), 0, OBS.PIER_TOP, 0, 0, column)
	vcyl(scope, "Turntable", T, 0, OBS.PIER_TOP + 0.8, 0, 4.4, 0.6, BRASS)
	local forkY = OBS.PIER_TOP + 1.4
	for i, sx in { -1, 1 } do
		Props.block(scope, `Fork{i}`, T, Vector3.new(0.6, OBS.PIVOT_Y + 1.0 - forkY, 1.4), sx * 2.1, forkY, 0, 0, IRON)
	end
	Kit.part(scope, "Axle", Vector3.new(5.0, 0.8, 0.8), T * CFrame.new(0, OBS.PIVOT_Y, 0), IRON, {
		shape = Enum.PartType.Cylinder,
	})
	local pivot = T * CFrame.new(0, OBS.PIVOT_Y, 0) * CFrame.Angles(OBS.TILT, 0, 0) -- local -Z along the tube
	local function along(t: number, off: number?): Vector3
		return (pivot * CFrame.new(0, off or 0, -t)).Position
	end
	local function tubePart(
		name: string,
		t0: number,
		t1: number,
		d: number,
		c: Color3,
		mat: Enum.Material?,
		off: number?
	): Part
		local part = rod(scope, name, along(t0, off), along(t1, off), d, c, mat)
		part.CanCollide = false
		return part
	end
	tubePart("Tube", OBS.TUBE[1], OBS.TUBE[2], 3.2, BRASS)
	tubePart("Shield", OBS.TUBE[2] - 3, OBS.TUBE[2] + 0.6, 3.7, shade(BRASS, 0.85))
	tubePart("Lens", OBS.TUBE[2] + 0.0, OBS.TUBE[2] + 0.3, 3.1, hex("#9CC8F0"), M.Neon)
	tubePart("BandA", -2.5, -2.0, 3.5, IRON)
	tubePart("BandB", 14, 14.5, 3.5, IRON)
	tubePart("Focuser", OBS.TUBE[1] - 1.2, OBS.TUBE[1], 1.1, IRON)
	tubePart("Eyepiece", OBS.TUBE[1] - 1.8, OBS.TUBE[1] - 1.2, 0.7, BRASS)
	tubePart("Finder", 4, 10, 0.8, shade(BRASS, 0.9), nil, 1.98)
	prop(scope, "Telescope", T * CFrame.new(0, OBS.FLOOR_TOP, 0))

	-- the observing bridge (owner 2026-12-08: "a more normal little bridge to the telescope"; the rev 135
	-- gallery was a stone box beside the tube with a thin rail and a stool): a timber deck on six square
	-- posts behind the pier, running under the eyepiece, braced, railed all round but at the stair's
	-- head; a closed timber stair with stringers, newels and handrails up along +Z to its front edge;
	-- the observer's chair at the deck's end facing the eyepiece (x across the tube, z back along it)
	local gal = Kit.model(m, "Gallery")
	gal:SetAttribute("Architectural", "observing bridge and stair")
	local Bd, SP, ST = OBS.BRIDGE, OBS.BRIDGE_POSTS, OBS.STAIR
	local top = OBS.DECK_TOP
	local function gbox(
		name: string,
		x0: number,
		x1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number,
		c: Color3,
		mat: Enum.Material?
	): Part
		return Kit.part(
			gal,
			name,
			Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			T * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
			c,
			{ material = mat or PAINT }
		)
	end
	local beam = shade(timber, 1.1)
	gbox("Deck", Bd.x0, Bd.x1, top - 0.4, top, Bd.z0, Bd.z1, wood, M.Wood)
	-- the frame under the deck: two long beams on the post lines, three cross beams
	local bx0, bx1 = SP.xs[1], SP.xs[#SP.xs]
	for i, z in SP.zs do
		gbox(`Beam{i}`, Bd.x0, Bd.x1, top - 1.0, top - 0.4, z - 0.25, z + 0.25, beam)
	end
	for i, x in SP.xs do
		-- 0.1 into the deck and 0.1 under the long beams, ends 0.15 short of the deck's: no shared faces
		gbox(`CrossBeam{i}`, x - 0.25, x + 0.25, top - 1.1, top - 0.3, Bd.z0 + 0.15, Bd.z1 - 0.15, beam)
	end
	-- posts from the floor to over the rails (their caps stand 0.2 over the top rail)
	local railTop = top + 3.4
	for i, x in SP.xs do
		for j, z in SP.zs do
			gbox(`Post{i}_{j}`, x - 0.35, x + 0.35, OBS.FLOOR_TOP, railTop + 0.2, z - 0.35, z + 0.35, timber)
		end
	end
	-- diagonal braces on the back and the far end (inside the post lines, below the deck)
	local function brace(name: string, a: Vector3, c: Vector3)
		local pa, pc = (T * CFrame.new(a)).Position, (T * CFrame.new(c)).Position
		Kit.part(gal, name, Vector3.new(0.25, 0.5, (pc - pa).Magnitude), CFrame.lookAt((pa + pc) / 2, pc), beam)
	end
	local zb = SP.zs[2] - 0.475 -- against the back posts' inner faces
	brace("BraceBackA", Vector3.new(bx0 + 0.4, OBS.FLOOR_TOP + 0.6, zb), Vector3.new(SP.xs[2] - 0.4, top - 1.1, zb))
	brace("BraceBackB", Vector3.new(bx1 - 0.4, OBS.FLOOR_TOP + 0.6, zb), Vector3.new(SP.xs[2] + 0.4, top - 1.1, zb))
	local xe = bx0 + 0.475
	brace("BraceEnd", Vector3.new(xe, OBS.FLOOR_TOP + 0.6, SP.zs[1] + 0.4), Vector3.new(xe, top - 1.1, SP.zs[2] - 0.4))
	-- rails: a top and a middle rail round the deck, open over the stair's head (between posts 2 and 3
	-- on the front)
	for _, h in { { y = railTop - 0.3, t = 0.3, n = "Rail" }, { y = top + 1.5, t = 0.25, n = "MidRail" } } do
		local y0, y1 = h.y, h.y + h.t
		gbox(`{h.n}Back`, bx0, bx1, y0, y1, SP.zs[2] - 0.12, SP.zs[2] + 0.12, timber)
		gbox(`{h.n}Front`, bx0, SP.xs[2], y0, y1, SP.zs[1] - 0.12, SP.zs[1] + 0.12, timber)
		-- the end rails butt between the back and front rails (no shared top faces at the corners)
		gbox(`{h.n}End`, bx0 - 0.12, bx0 + 0.12, y0, y1, SP.zs[1] + 0.12, SP.zs[2] - 0.12, timber)
		gbox(`{h.n}Side`, bx1 - 0.12, bx1 + 0.12, y0, y1, SP.zs[1] + 0.12, SP.zs[2] - 0.12, timber)
	end
	-- the stair: six risers of equal height from the hall's floor to the deck; treads on two stringers,
	-- closed risers, a newel post at the foot of each side and a handrail up to the deck's corner posts
	local rise = (top - OBS.FLOOR_TOP) / ST.risers
	local foot = Bd.z0 - (ST.risers - 1) * ST.run -- the first tread's front edge
	for k = 1, ST.risers - 1 do
		local z0 = foot + (k - 1) * ST.run
		local y = OBS.FLOOR_TOP + k * rise
		gbox(`Tread{k}`, ST.x0, ST.x1, y - 0.35, y, z0, z0 + ST.run, wood, M.Wood)
		gbox(`Riser{k}`, ST.x0, ST.x1, y - rise, y - 0.35, z0, z0 + 0.2, timber)
	end
	for i, x in { ST.x0 - 0.125, ST.x1 + 0.125 } do
		-- the stringer's top edge runs 0.3 over the treads' front edges, from the floor to the deck beam
		local a = (T * CFrame.new(x, OBS.FLOOR_TOP + 0.3, foot - 0.2)).Position
		local c = (T * CFrame.new(x, top - 0.1, Bd.z0)).Position
		local run = (c - a).Unit
		local down = -T.UpVector
		local n = (down - run * down:Dot(run)).Unit -- across the stringer, downwards
		Kit.part(
			gal,
			`Stringer{i}`,
			Vector3.new(0.25, 1.0, (c - a).Magnitude),
			CFrame.lookAt((a + c) / 2 + n * 0.5, c + n * 0.5, -n),
			timber
		)
	end
	local newelTop = OBS.FLOOR_TOP + 3.4
	for i, x in { ST.x0 - 0.4, ST.x1 + 0.4 } do
		gbox(`Newel{i}`, x - 0.3, x + 0.3, OBS.FLOOR_TOP, newelTop, foot - 0.6, foot, timber)
		-- the handrail from the newel's top to the deck's corner post (posts 2 and 3 on the front line)
		local px = if i == 1 then SP.xs[2] else SP.xs[3]
		local hr0 = (T * CFrame.new(x, newelTop - 0.2, foot - 0.3)).Position
		local hr1 = (T * CFrame.new(px, railTop - 0.15, SP.zs[1] - 0.35)).Position
		Kit.part(
			gal,
			`Handrail{i}`,
			Vector3.new(0.3, 0.3, (hr1 - hr0).Magnitude),
			CFrame.lookAt((hr0 + hr1) / 2, hr1),
			timber
		)
		-- a baluster halfway up, from the stringer to the handrail
		local zm = foot + (Bd.z0 - foot) / 2
		local yHand = (newelTop - 0.2)
			+ (railTop - 0.15 - newelTop + 0.2) * ((zm - foot + 0.3) / (SP.zs[1] - 0.35 - foot + 0.3))
		local yStr = OBS.FLOOR_TOP
			+ 0.3
			+ (top - 0.1 - OBS.FLOOR_TOP - 0.3) * ((zm - foot + 0.2) / (Bd.z0 - foot + 0.2))
		local bx = x + (px - x) * ((zm - foot + 0.3) / (SP.zs[1] - 0.35 - foot + 0.3))
		gbox(`Baluster{i}`, bx - 0.12, bx + 0.12, yStr - 0.2, yHand, zm - 0.12, zm + 0.12, timber)
	end
	gal.WorldPivot = CFrame.new(at(0, 0, 0))
	obsObserverChair(m, T * CFrame.new(OBS.CHAIR.X, top, OBS.CHAIR.Z), wood)

	-- the furniture round the hall: a wall prop stands with its back to panel i (depth: its depth)
	local function against(i: number, depth: number, u: number, gap: number?, turn: number?): CFrame
		return panel(i)
			* CFrame.new(u, OBS.FLOOR_TOP, -(aIn - depth / 2 - (gap or 0.05)))
			* CFrame.Angles(0, math.pi + (turn or 0), 0)
	end
	local function floorAt(x: number, z: number, yaw: number): CFrame
		return F * CFrame.new(x, OBS.FLOOR_TOP, z) * CFrame.Angles(0, yaw, 0)
	end
	local desk = against(8, 2.7, 0.4)
	obsDesk(m, desk, wood)
	obsChair(m, desk * CFrame.new(0.3, 0, -2.5) * CFrame.Angles(0, math.pi + 0.25, 0), wood)
	obsFloorLamp(m, floorAt(14.2, -4.4, 0.3))
	obsBookshelf(m, against(6, 1.7, -0.6), wood)
	obsCabinet(m, against(3, 2.1, 0.3), wood)
	obsStove(m, against(9, 2.3, -0.3, 0.6), 1.75)
	obsWoodBox(m, against(10, 1.2, 3.2, 0.3, 0.2), wood)
	obsClock(m, against(4, 1.35, 0.6), wood)
	-- the armchair turned to the stove, a rug between them
	local stoveAt = at(-15.85, 0, -0.3)
	local chairAt = at(-9.4, 0, 1.8)
	local toStove = Vector3.new(stoveAt.X - chairAt.X, 0, stoveAt.Z - chairAt.Z)
	obsArmchair(m, CFrame.lookAt(chairAt, chairAt + toStove) + Vector3.new(0, OBS.FLOOR_TOP, 0), wood)
	obsRug(m, floorAt(-11.7, 0.5, math.rad(-6)), { hex("#7A2E3A"), hex("#A8443E"), hex("#E0B860") }, 5.4, 4.0)
	obsRug(m, floorAt(0.2, -12.2, 0), { hex("#2E3F6E"), hex("#4A5E8E"), hex("#E0B860") })
	obsGlobe(m, floorAt(-10.6, -7.6, 0.7), wood)
	obsMapTable(m, floorAt(10.2, -9.4, math.rad(-62)), wood)

	-- the porch: a stone floor and two steps, timber posts on stone footings, a pitched roof with
	-- snow and icicles, a gable, the door's two leaves standing open and a lantern ------------------------
	local porch = arch(m, "Porch", "observatory porch")
	local doorZ = -OBS.A_OUT
	box(porch, "Floor", Vector3.new(13, 2.14, 8.7), 0, -0.3, -22.15, 0, footing, M.Rock)
	box(porch, "Step2", Vector3.new(9, 1.53, 1.5), 0, -0.3, -27.25, 0, trim, M.Sandstone)
	box(porch, "Step1", Vector3.new(9, 0.92, 1.5), 0, -0.3, -28.75, 0, trim, M.Sandstone)
	for i, sx in { -1, 1 } do
		box(porch, `Footing{i}`, Vector3.new(1.6, 0.8, 1.6), sx * 5.6, 1.84, -25.6, 0, trim, M.Sandstone)
		box(porch, `Post{i}`, Vector3.new(1, 12.6 - 2.64, 1), sx * 5.6, 2.64, -25.6, 0, timber)
		box(porch, `Plate{i}`, Vector3.new(0.8, 0.8, 7.1), sx * 5.6, 12.6, -21.55, 0, timber)
	end
	box(porch, "Beam", Vector3.new(12.4, 0.8, 1.0), 0, 12.6, -25.6, 0, timber)
	local pitch = math.rad(30)
	local ridgeY = 13.4 + 6.0 * math.tan(pitch) -- the roof's underside over the middle
	for i, s in { -1, 1 } do
		local q = F * CFrame.new(0, ridgeY, 0) * CFrame.Angles(0, 0, -s * pitch)
		Kit.part(porch, `Roof{i}`, Vector3.new(8.48, 0.5, 9.3 + i * 0.1), q * CFrame.new(s * 4.04, 0.25, -22.3), roof)
		Kit.part(
			porch,
			`RoofSnow{i}`,
			Vector3.new(7.6, 0.4 + i * 0.04, 8.2),
			q * CFrame.new(s * 4.1, 0.7 + i * 0.02, -22.7),
			frost,
			{
				material = M.Snow,
			}
		)
		Props.icicles(
			porch,
			q * CFrame.new(s * 8.28, 0, -22.3) * CFrame.Angles(0, math.rad(90), 0),
			7.6,
			hex("#CFE6F7"),
			rng,
			2.2
		)
		local wedge = Kit.wedge(
			porch,
			`Gable{i}`,
			Vector3.new(0.5, ridgeY - 13.4, 6.0),
			F
				* CFrame.fromMatrix(
					Vector3.new(s * 3.0, 13.4 + (ridgeY - 13.4) / 2, -25.6),
					Vector3.new(0, 0, s),
					Vector3.new(0, 1, 0)
				),
			wood
		)
		wedge.Material = PAINT
	end
	box(
		porch,
		"Ridge",
		Vector3.new(1.2, 0.5, 9.8),
		0,
		ridgeY + 0.5 / math.cos(pitch) - 0.15,
		-22.35,
		0,
		frost, -- snow along the ridge (a grey ridge end read as a tiny chimney, review round 2)
		M.Snow
	)
	for i, s in { -1, 1 } do
		-- hinged at the opening's edges, swung out against the porch
		local yaw = if s > 0 then math.rad(75) else math.rad(105)
		local dir = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
		local hinge = Vector3.new(s * OBS.DOOR_HALF, 0, doorZ)
		local c = hinge + dir * 1.75
		local leafCf = F * CFrame.new(c.X, 1.86 + 4.95, c.Z) * CFrame.Angles(0, yaw, 0)
		Kit.part(porch, `Leaf{i}`, Vector3.new(3.5, 9.9, 0.35), leafCf, wood)
		-- planks: two grooves down the outer face, two iron straps across, a ring handle
		for k, x in { -0.6, 0.55 } do
			Kit.part(
				porch,
				`Groove{i}_{k}`,
				Vector3.new(0.1, 9.5, 0.1),
				leafCf * CFrame.new(x, 0, -0.17), -- faces 0.05 off the straps' (one plane flickered)
				shade(wood, 0.7)
			)
		end
		for k, y in { -3.0, 3.0 } do
			Kit.part(porch, `Strap{i}_{k}`, Vector3.new(3.2, 0.3, 0.1), leafCf * CFrame.new(0, y, -0.22), IRON)
		end
		Kit.part(porch, `Handle{i}`, Vector3.new(0.5, 0.5, 0.12), leafCf * CFrame.new(-1.2, 0, -0.24), BRASS)
	end
	local lantern = Kit.model(porch, "Lantern")
	box(lantern, "Chain", Vector3.new(0.2, 1.0, 0.2), 0, 11.6, -25.6, 0, IRON)
	box(lantern, "Cap", Vector3.new(1.0, 0.3, 1.0), 0, 11.3, -25.6, 0, IRON)
	local core = box(lantern, "Core", Vector3.new(0.7, 1.0, 0.7), 0, 10.3, -25.6, 0, hex("#FFC46B"), M.Neon)
	box(lantern, "Base", Vector3.new(0.9, 0.2, 0.9), 0, 10.1, -25.6, 0, IRON)
	warmLight(core, 18, 2)
	prop(lantern, "Lantern", F * CFrame.new(0, 10.1, -25.6), true)
	porch.WorldPivot = CFrame.new(at(0, 0, -23))

	-- the walk out to the snow: stone flags of uneven length with snow in the joints (a walkway: decor
	-- keeps off it; one long grey strip read as asphalt)
	local walk = arch(m, "Approach", "observatory approach")
	local z0 = -29.5
	for k, row in { { 2.9, -0.8 }, { 3.4, 0.7 }, { 2.6, -0.2 }, { 3.2, 1.0 }, { 2.7, -0.5 } } do
		local len, split = row[1], row[2]
		-- two flags a row, 0.25 apart at `split` (x), the row 0.2-0.4 from the next
		for j, side in { -1, 1 } do
			local x0 = if side < 0 then -3 else split + 0.125
			local x1 = if side < 0 then split - 0.125 else 3
			local flag = box(
				walk,
				`Flag{k}_{j}`,
				Vector3.new(x1 - x0, 0.3 + ((k + j) % 3) * 0.03, len - (j - 1) * 0.15),
				(x0 + x1) / 2,
				Props.WALK_TOP - 0.3,
				z0 - len / 2 - (j - 1) * 0.08,
				0,
				shade(trim, 0.94 + ((k * 2 + j) % 3) * 0.04),
				M.Sandstone
			)
			flag:SetAttribute("Walkway", "observatory approach")
		end
		z0 -= len + 0.2 + (k % 2) * 0.2
	end
	walk.WorldPivot = CFrame.new(at(0, 0, -37.25))

	-- the keeper's wing on the drum's left: stone walls on a plinth, a pitched roof with snow, a
	-- smoking chimney (the stove's flue), a lit window and a closed store door on the gable end -----
	local wing = arch(m, "Wing", "keeper's wing")
	box(wing, "Plinth", Vector3.new(11.8, 1.3, 12.1), -24.2, -0.3, 0, 0, footing, M.Rock)
	box(wing, "Body", Vector3.new(11.2, 8.8, 11.5), -23.9, 1.0, 0, 0, stone, M.Sandstone)
	local wPitch = math.rad(35)
	local wRidge = 9.8 + 5.75 * math.tan(wPitch)
	for i, s in { -1, 1 } do
		local q = F * CFrame.new(-24.15, wRidge, 0) * CFrame.Angles(s * wPitch, 0, 0)
		Kit.part(wing, `Roof{i}`, Vector3.new(12.2 + i * 0.1, 0.5, 8.26), q * CFrame.new(0, 0.25, s * 3.93), roof)
		Kit.part(
			wing,
			`RoofSnow{i}`,
			Vector3.new(11.6, 0.4 + i * 0.04, 7.6),
			q * CFrame.new(-0.25, 0.7 + i * 0.02, s * 4.1),
			frost,
			{
				material = M.Snow,
			}
		)
		local wedge = Kit.wedge(
			wing,
			`Gable{i}`,
			Vector3.new(0.5, wRidge - 9.8, 5.75),
			F
				* CFrame.fromMatrix(
					Vector3.new(-29.5, 9.8 + (wRidge - 9.8) / 2, s * 2.875),
					Vector3.new(-s, 0, 0),
					Vector3.new(0, 1, 0)
				),
			stone
		)
		wedge.Material = M.Sandstone
	end
	box(
		wing,
		"Ridge",
		Vector3.new(12.25, 0.5, 1.0),
		-24.325,
		wRidge + 0.5 / math.cos(wPitch) - 0.15,
		0,
		0,
		frost, -- snow along the ridge (a grey ridge end read as a tiny chimney, review round 2)
		M.Snow
	)
	Props.icicles(wing, F * CFrame.new(-24.15, 9.8 - 0.85 * math.tan(wPitch), -6.6), 10, hex("#CFE6F7"), rng, 2.4)
	box(wing, "Chimney", Vector3.new(2.0, 6.4, 2.0), -26.8, 9.8, 2.6, 0, footing, M.Rock)
	local cap = box(wing, "ChimneyCap", Vector3.new(2.6, 0.5, 2.6), -26.8, 16.2, 2.6, 0, shade(footing, 0.8), M.Rock)
	smoke(cap, 3)
	box(wing, "WindowFrame", Vector3.new(3.0, 3.6, 0.3), -23.5, 4.4, -5.88, 0, timber)
	box(wing, "WindowGlow", Vector3.new(2.4, 3.0, 0.1), -23.5, 4.7, -6.06, 0, hex("#FFC97A"), M.Neon)
	box(wing, "MullionV", Vector3.new(0.15, 3.0, 0.06), -23.5, 4.7, -6.13, 0, timber)
	box(wing, "MullionH", Vector3.new(2.4, 0.15, 0.06), -23.5, 6.1, -6.16, 0, timber)
	box(wing, "StoreDoor", Vector3.new(0.3, 7.8, 4.2), -29.63, 1.0, 0, 0, wood)
	for k, y in { 3.0, 7.0 } do
		box(wing, `StoreStrap{k}`, Vector3.new(0.08, 0.3, 3.8), -29.82, y, 0, 0, IRON)
	end
	box(wing, "StoreStep", Vector3.new(1.8, 0.75, 5.0), -30.8, -0.25, 0, 0, trim, M.Sandstone)
	wing.WorldPivot = CFrame.new(at(-24, 0, 0))

	-- round it: drifts against the foundation, ice shards and snow pines behind, firewood and crates by
	-- the store door; clumps of uneven size, kept off the porch, the walk and the wing
	local function blocked(v: Vector3, keep: number): boolean
		local r = Vector3.new(v.X, 0, v.Z).Magnitude
		return r < OBS.FOUND_R + keep
			or r > 44
			or (math.abs(v.X) < 9 + keep / 2 and v.Z < -15 and v.Z > -47)
			or (v.X < -15 and v.X > -35 - keep / 2 and math.abs(v.Z) < 9.5 + keep / 2)
	end
	local n = 0
	-- `gap`: how far a clump's other members stand from its first (pines need room for their crowns)
	local function clumps(kind: string, list: { { number } }, s0: number, s1: number, keep: number, gap: number)
		for _, c in list do
			local a = math.rad(c[1] + rng:NextNumber() * (c[2] - c[1]))
			local r = c[3] + rng:NextNumber() * (c[4] - c[3])
			local centre = Vector3.new(math.sin(a) * r, 0, -math.cos(a) * r)
			local start = rng:NextNumber() * math.pi * 2
			for k = 1, c[5] do
				local off = if k == 1
					then Vector3.zero
					else Vector3.new(math.cos(start + k * 2.3), 0, math.sin(start + k * 2.3))
						* (gap + rng:NextNumber() * 3)
				local v = centre + off
				if not blocked(v, keep) then
					n += 1
					Scenery.place(
						kind,
						m,
						`{kind}{n}`,
						at(v.X, 0, v.Z),
						rng:NextNumber() * math.pi * 2,
						s0 + rng:NextNumber() * (s1 - s0),
						b,
						rng
					)
				end
			end
		end
	end
	clumps(
		"drift",
		{ { 40, 70, 22.6, 24, 2 }, { 150, 195, 22.6, 24, 3 }, { 312, 330, 22.6, 23.5, 1 } },
		0.9,
		1.3,
		1.4,
		4.5
	)
	clumps("iceShard", { { 110, 145, 33, 38, 2 }, { 165, 185, 30, 34, 1 } }, 1.1, 1.6, 6, 4.5)
	clumps("snowPine", { { 300, 318, 38, 41, 2 }, { 95, 108, 36, 38, 1 } }, 1.0, 1.3, 8, 9)
	Scenery.place("logPile", m, "LogPile", at(-33.2, 0, -4.6), F.LookVector.X + 0.4, 1.0, b, rng)
	local _ = pal
	return 50
end

-- 8. Radiant Scar (internal id sanctum): the crater of the star-core
-- Spec rev 147 (owner 2026-12-08: "remove the monument in part 1; in its place a crater of something that
-- started the spread of divinity in this land; the shards of earth and of that thing hanging in the sky
-- stay; the tree is already a consequence"): the Sun Gate, its hill, the cleft crystals and the heart tree
-- are gone. A lopsided bowl (Hallow.CRATER: about 82 x 66) with a thrown-up far rim, low broken lips on its
-- sides and a low lip uprange (the way the core came in, from the zone path's side); the half-buried,
-- cracked star-core in it with the light column rising out of it; the 8 R34 star shards (were the Sun
-- Gate's rays) and floating earth chunks hanging over it among the rev 143 crystal shards. Owner 2026-12-09
-- ("asteroids don't really have" a tail; "an impact at a very sharp angle — the crater would look
-- elongated, the ejecta should resemble butterfly wings"): the furrow is gone, the bowl reaches 6 studs
-- farther uprange, and world/Ejecta lays the oblique impact's ejecta round it (wings across the travel, a
-- forbidden zone uprange, a lobe downrange) in the zone's yellow; the berm's outer slopes take its deepest
-- tones, but uprange. Local frame: +x points at the zone path (mirrored with the landmark's side), +z at
-- the entry; ground y 0.

-- A point of the crater frame in the landmark frame (x, z): `u` studs along the core's travel, `v` across
-- towards the path side.
function Landmarks.craterXZ(u: number, v: number): Vector2
	local C = Hallow.CRATER
	local t = C.TRAVEL.Unit
	return C.CENTRE + t * u + Vector2.new(-t.Y, t.X) * v
end

Landmarks.SANCTUM = {
	RADIUS = 56, -- the footprint (as rev 143: the pockets, the path and the ice spawns keep their places)
	CORE_TOP = 14, -- the star-core stood about this high out of the old level floor (rev 147)
	-- spec rev 153 (owner 2026-12-08: "if it is a liquid, make it look like a liquid"; "a player who steps
	-- into the pool takes real damage"): the bowl is a real pit cut into the zone's ground (Biome cuts its
	-- base where Landmarks.groundCut says), the berm's slopes run down to a bank round one stepped pool of
	-- molten star-gold, and the star-core lies half sunk in it
	PIT = -4.5, -- the bottom of everything that fills the pit (the slopes, the bank, the pool's bed)
	BASE_CUT = -4.6, -- the top of the zone base's low layer under the cut
	SHORE_TOP = -2.2, -- the bank round the pool
	POOL_TOP = -2.5, -- the molten surface (a 0.3 step under the bank; round 1: 0.55 read as trim)
	POOL_BED = -4.6, -- what a player wading in stands on: the zone's base under the cut (the melt is not solid)
	SHORE_REACH = 10.5, -- studs in from the rim line where a berm slope meets the bank
	-- the star-core rests this much lower than on the rev 147 floor; its body's lowest corner then lies 1.4
	-- studs into the pit's floor, under the pool (round 2: 2.4 put it 3.5 in, and SpatialAudit read the
	-- crater as sunk)
	CORE_SINK = 0.3,
	COLUMN = 900, -- studs of light column above its foot (inside the core)
	SHARD_Y = { 40, 90 }, -- the star shards hang between these heights
	-- landmark frame x, z (world/Secrets mirrors them with the side): the star-core and Lantern 4 uprange in
	-- the ejecta's forbidden zone (where the furrow's head was). Owner 2026-12-09: the Hidden Shrine in the
	-- far rim's notch is gone (its secret moves to the Heartwood's keeper shrine)
	CORE = Landmarks.craterXZ(Hallow.CRATER.CORE, 0),
	LANTERN = Landmarks.craterXZ(-Hallow.CRATER.UPRANGE, 9.5),
}
-- the tag on every floating piece's parts (Controllers/HallowFloatController bobs them)
Landmarks.FLOAT_TAG = "HallowFloat"

-- The mirror image of a landmark-frame CFrame across x = 0 (`ux` -1), still a proper rotation: boxes,
-- wedges and cylinders are symmetric across their own x, so the mirrored part is the mirrored shape.
local function mirrorX(cf: CFrame, ux: number): CFrame
	if ux > 0 then
		return cf
	end
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

type RimMass = {
	phi: number, -- degrees from the core's travel, towards the path side positive
	len: number, -- along the rim
	dep: number, -- across the rim
	top: number, -- its highest point
	tilt: number, -- degrees it leans out of the bowl (its strata dip outwards, the inner face steep)
	kind: string, -- "rock", "earth" or turned "gold" / "pearl" stone
	off: number?, -- studs out (+) or in (-) from the rim line
	yaw: number?,
	roll: number?,
	snow: boolean?,
}

-- studs from the landmark's centre the berm's outer slope may reach (Biome keeps the zone's decor the
-- landmark radius + 10 from it; the far rim stands near the footprint's edge, so its outer slope is short)
local APRON_REACH = 62

-- Slabs of rock and turned stone thrown up on the rim (round from the far side, phi 0, where the core's
-- travel threw the ground up, to the low uprange lip, phi 180). Review round 1 of the first build (five
-- even boxes in an arc read as a ring of crates): the far rim is two jagged banks of overlapping slabs of
-- uneven size leaning hard out of the bowl, with a notch between them (phi about 0-47) where the Hidden
-- Shrine stood (owner 2026-12-09: the shrine is gone, the notch stays); the sides keep low broken lips. Heights, widths, lean and gaps vary all the way round.
local RIM: { RimMass } = {
	-- the far bank on the hidden side
	{ phi = -84, len = 6, dep = 4, top = 3.6, tilt = 18, kind = "rock" },
	{ phi = -58, len = 9, dep = 5, top = 6.2, tilt = 34, kind = "earth", snow = true },
	{ phi = -47, len = 12, dep = 6, top = 8.8, tilt = 27, kind = "rock", snow = true, yaw = 8 },
	{ phi = -36, len = 7, dep = 4.5, top = 6.9, tilt = 33, kind = "gold", yaw = -15, off = 0.3 },
	{ phi = -24, len = 11, dep = 7, top = 10.4, tilt = 31, kind = "rock", snow = true, roll = 8 },
	{ phi = -12, len = 8, dep = 5, top = 7.6, tilt = 32, kind = "pearl", yaw = 12, off = -0.8 },
	{ phi = -6, len = 9, dep = 6, top = 9.3, tilt = 24, kind = "earth", snow = true, roll = -6 },
	-- the far bank on the path side (after the shrine's notch)
	{ phi = 53, len = 9, dep = 6, top = 8.4, tilt = 29, kind = "rock", snow = true, yaw = -7 },
	{ phi = 58, len = 6.5, dep = 4, top = 6, tilt = 33, kind = "gold", off = 0.3 },
	{ phi = 66, len = 9, dep = 5, top = 5.2, tilt = 22, kind = "pearl", yaw = 10 },
	{ phi = 79, len = 6, dep = 4, top = 3.9, tilt = 16, kind = "rock" },
	-- the low broken lips of the sides (2-3 studs; rev 153: 2.8-3.5, on the berm's crest of 2)
	{ phi = 92, len = 7, dep = 4, top = 3.4, tilt = 14, kind = "rock", off = 0.6 },
	{ phi = 104, len = 6, dep = 3.5, top = 2.9, tilt = 10, kind = "earth", yaw = -12 },
	{ phi = 119, len = 8, dep = 4, top = 3.3, tilt = 16, kind = "gold", off = -0.4 },
	{ phi = 140, len = 5, dep = 3, top = 2.8, tilt = 8, kind = "rock", yaw = 17 },
	{ phi = 154, len = 4.4, dep = 3.3, top = 3.5, tilt = 19, roll = -14, yaw = 24, kind = "rock", off = 0.3 },
	{ phi = -99, len = 8, dep = 4, top = 3.5, tilt = 15, kind = "earth", off = 0.4 },
	{ phi = -113, len = 5, dep = 3, top = 2.9, tilt = 9, kind = "rock", yaw = 14 },
	{ phi = -127, len = 7, dep = 4, top = 3.2, tilt = 14, kind = "pearl", off = -0.6 },
	{ phi = -147, len = 6, dep = 3.5, top = 3, tilt = 11, kind = "earth", off = 0.7, yaw = -6 }, -- (2026-12-09)
	{ phi = -158, len = 5.5, dep = 3, top = 2.9, tilt = 10, kind = "gold" },
}

-- The berm: the ground the impact heaved up round the bowl, a slope up from the pit to a crest on the rim
-- line and a gentler one down outside. Spec rev 153 (owner 2026-12-08: "no balls, circles or ovals in
-- the world's models; stepped square forms"): the rim line is a stepped outline in the crater frame, four
-- butted rows across the travel { v0, v1, u0, u1 } (lopsided, no mirror; the far side stays inside the
-- landmark's footprint), its corners filled by corner wedges (no end of a slope shows). The crest is one
-- height all round (the rim's slabs throw the far side up); uprange (where the core came in) a lower
-- stretch of the near side (MOUTH: v0, v1, crest) the crest steps down into along the side (a hip), and the
-- third row's far side is a notch: stepped in, with a short outer slope (the Hidden Shrine stood there
-- until 2026-12-09). Owner 2026-12-09 (an impact at a very sharp angle: "the crater would look elongated"):
-- the rows reach 3-6 studs farther uprange (82 x 66, was 76 x 66); the far side stays (APRON_REACH).
local BOWL: { { number } } = {
	{ -33, -14, -34, 28 },
	{ -14, 8, -44, 38 },
	{ 8, 26, -37, 28.5 },
	{ 26, 33, -23, 20 },
}
Landmarks.SANCTUM_BOWL = BOWL
type BowlSide = { a: Vector2, b: Vector2, d: Vector2, n: Vector2 }
type BermSeg = {
	a: Vector2,
	b: Vector2,
	n: Vector2,
	crest: number,
	reach: number,
	din: number,
	dout: number,
	inColor: Color3,
	outColor: Color3,
	outMat: Enum.Material,
	outVariant: string, -- owner 2026-12-09: the ejecta's gold is bound to the snow variant ("" for plain snow)
}
local CREST = 2 -- the berm's crest over the snow
local BERM_FOOT = -0.3 -- the outer slope's foot, just under the snow
local MOUTH = { v0 = -7.5, v1 = 4.8, crest = 0.9 }
-- the shrine's notch: the sides beyond this u round the third row's far side have 2-stud outer slopes
local NOTCH_U = 28.5
-- the bank reaches this far under the slopes from the rim line (less than SHORE_REACH: hidden under them)
local BANK_IN = 9

-- Spec rev 153: the molten pool (crater frame, u along the travel, v across): stepped rows across the
-- travel, widest through the core, the narrow ends uneven (no round parts, no mirror). Each row is
-- { v0, v1, u0, u1 }; the rows butt (v1 of one is v0 of the next).
local POOL: { { number } } = {
	{ -12, -8, -5, 9 },
	{ -8, -3, -10, 14 },
	{ -3, 5, -13, 16 },
	{ 5, 9, -9, 11 },
	{ 9, 12, -2, 6 },
}
Landmarks.SANCTUM_POOL = POOL
-- (owner 2026-12-09: the three blocks thrown out over the rim are now world/Ejecta's thrown blocks)
-- Owner 2026-12-09: glowing cracks in the bank nearest the pool (crater frame u, v of each crack's first
-- corner and its stepped rectangles { u0, u1, v0, v1 } from there, 1.5-stud steps)
local GLOW_CRACKS: { { u: number, v: number, rects: { { number } } } } = {
	{ u = -4, v = -15, rects = { { 0, 3, 0, -1.5 }, { 1.5, 4.5, -1.5, -3 }, { 3, 4.5, -3, -4.5 } } },
	{ u = 1, v = 13.7, rects = { { 0, 1.5, 0, 3 }, { 1.5, 3, 1.5, 4.5 } } },
	{ u = -21, v = -2, rects = { { 0, -3, 0, 1.5 }, { -1.5, -4.5, 1.5, 3 } } },
}
local GLOW_CRACK = Color3.fromHex("#FFA22E")
Landmarks.SANCTUM_GLOW_CRACKS = #GLOW_CRACKS

-- The 8 star shards (R34; were the Sun Gate's rays): offsets from the core in the landmark frame, their
-- heights and lengths. Review round 1 (a loose helix at one distance from the column): a cluster of three
-- low and close, loners far out, uneven gaps in height and distance.
local SHARDS: { { x: number, z: number, y: number, len: number } } = {
	{ x = -7, z = 4, y = 42, len = 8 },
	{ x = 5, z = 7, y = 47, len = 6.5 },
	{ x = -2, z = -9, y = 49.5, len = 7 },
	{ x = 24, z = -6, y = 61, len = 7.5 },
	{ x = -16, z = 13, y = 66, len = 6 },
	{ x = 12, z = 21, y = 78, len = 8.5 },
	{ x = -27, z = -12, y = 83, len = 6.5 },
	{ x = 3, z = -5, y = 90, len = 7 },
}

-- Earth chunks torn out by the impact and lifted by the bloom (offsets from the core; s: studs across).
-- Spec rev 153 (owner 2026-12-08: "more chunks and shards higher up along the beam"): a rising column of
-- debris over the rev 147 five, thinning and shrinking as it climbs. Review round 1 (bunched low and on
-- one vertical line with the column): uneven clumps on different bearings, 20-30 studs off the column,
-- with clear gaps (about 101-116, 139-150, a loner at 166, 188-201, the last pieces at 211-215); never a
-- stack or a helix. No roots (round 1: the dark rod under each read as a glitch).
local CHUNKS: { { x: number, z: number, y: number, s: number } } = {
	{ x = 23, z = -15, y = 34, s = 9 },
	{ x = -27, z = 3, y = 46, s = 11 },
	{ x = 4, z = 27, y = 54, s = 7 },
	{ x = -15, z = -27, y = 65, s = 8 },
	{ x = 29, z = 21, y = 72, s = 6.5 },
	{ x = -19, z = 11, y = 101, s = 7 },
	{ x = -25, z = 17, y = 116, s = 4.5 },
	{ x = 17, z = 19, y = 139, s = 6 },
	{ x = -15, z = -22, y = 166, s = 5 },
	{ x = 18, z = -14, y = 188, s = 4.5 },
	{ x = 24, z = -7, y = 201, s = 3.5 },
	{ x = -5, z = 20, y = 211, s = 3 },
}

-- The rev 143 crystal shards, close round the light column (offsets from the core; size: the main
-- prism's length; c: index into Hallow.CRYSTALS). Dark rock read as tumbling debris there (rev 143 review),
-- so these stay crystal with a glowing core; the earth chunks hang farther out. Rev 153: more of them up
-- the column, in the chunks' clumps (`lite`: the main prism and its top point).
local FLOATERS: { { x: number, y: number, z: number, size: number, c: number, lite: boolean? } } = {
	{ x = -6, y = 56, z = -2.3, size = 7, c = 1 },
	{ x = 7, y = 63, z = 2.2, size = 9, c = 2 },
	{ x = -3, y = 71, z = -6.3, size = 6, c = 3 },
	{ x = 5.5, y = 79, z = -3.8, size = 7.5, c = 1 },
	{ x = -8, y = 86, z = 3.2, size = 5, c = 2 },
	{ x = -14, y = 109, z = 7, size = 6, c = 3, lite = true },
	{ x = 21, y = 150, z = 13, size = 5.5, c = 1, lite = true },
	{ x = 13, y = 194, z = -19, size = 4.5, c = 2, lite = true },
	{ x = -10, y = 215, z = 12, size = 3.5, c = 1, lite = true },
}
Landmarks.SANCTUM_FLOATERS = #FLOATERS
Landmarks.SANCTUM_SHARDS = #SHARDS
Landmarks.SANCTUM_CHUNKS = #CHUNKS

-- Props round the crater (crater frame u, v; Scenery kind; scale), outside the rim; the bloom transforms
-- them. A spot whose prop would touch the crater's stone or another prop is skipped. (2026-12-09: the two
-- crystal blooms beside the furrow went with it; the ejecta's forbidden zone uprange stays clear.)
local CRATER_PROPS: { { u: number, v: number, kind: string, s: number } } = {
	{ u = -63, v = 12, kind = "lightLily", s = 1.25 },
	{ u = -30, v = -40, kind = "rowan", s = 1.15 },
	{ u = 2, v = -45, kind = "fir", s = 1.3 },
	{ u = -2, v = 47, kind = "boulder", s = 1.2 },
	{ u = 10, v = 42, kind = "crystalBloom", s = 1.1 },
}

-- Spec rev 153: where a zone's ground opens under its landmark (world x/z rectangles; Biome cuts its base
-- down to Landmarks.SANCTUM.BASE_CUT there). The crater fills the pit itself: its slopes, bank and pool
-- reach the pit's bottom. Measured from the built parts on a 1-stud grid, so the cut follows whatever the
-- crater is: a cell must open where the crater's surface lies under the ground; the opening grows through
-- every neighbour that is not filled from the pit's bottom to the ground (`full`), and an opening that
-- would meet a cell the crater does not reach down into is a build error (the zone's ground would show
-- its cut side there). Rows then merge into as few rectangles as the full cells allow.
export type Cut = { x0: number, x1: number, z0: number, z1: number }
local CUTS: { [string]: { Cut } } = {}

function Landmarks.groundCut(id: string): { Cut }
	return CUTS[id] or {}
end

-- true when the visible part `d` holds the point `q` (blocks, wedges and corner wedges)
local function holds(d: BasePart, q: Vector3): boolean
	local l = d.CFrame:PointToObjectSpace(q)
	local h = d.Size / 2
	if math.abs(l.X) > h.X or math.abs(l.Y) > h.Y or math.abs(l.Z) > h.Z then
		return false
	end
	if d:IsA("WedgePart") then
		-- the solid half: the slope rises from the bottom front edge (-Z) to the top back edge (+Z)
		return (l.Y + h.Y) * h.Z <= (l.Z + h.Z) * h.Y
	elseif d:IsA("CornerWedgePart") then
		-- rev 153: the apex edge at +X, -Z; the top falls to the -X and +Z edges
		return (l.Y + h.Y) <= 2 * h.Y * (1 - math.max((h.X - l.X) / (2 * h.X), (l.Z + h.Z) / (2 * h.Z)))
	end
	return true
end

type CutSpan = { r0: number, r1: number, a0: number, a1: number }

local function measureCut(holder: Instance, bottom: number): { Cut }
	local parts: { BasePart } = {}
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	local boxes: { { lo: Vector3, hi: Vector3 } } = {}
	for _, d in holder:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.5 then
			local a, z = Bounds.aabb(d)
			if a.Y < 0 then
				table.insert(parts, d)
				table.insert(boxes, { lo = a, hi = z })
				lo, hi = lo:Min(a), hi:Max(z)
			end
		end
	end
	if #parts == 0 then
		return {}
	end
	local x0, z0 = math.floor(lo.X) - 2, math.floor(lo.Z) - 2
	local nx, nz = math.ceil(hi.X) + 2 - x0, math.ceil(hi.Z) + 2 - z0
	-- each cell's parts (by their boxes)
	local bucket: { [number]: { BasePart } } = {}
	for k, d in parts do
		local bx = boxes[k]
		for i = math.max(0, math.floor(bx.lo.X - x0)), math.min(nx - 1, math.floor(bx.hi.X - x0)) do
			for j = math.max(0, math.floor(bx.lo.Z - z0)), math.min(nz - 1, math.floor(bx.hi.Z - z0)) do
				local key = j * nx + i
				local list = bucket[key]
				if not list then
					list = {}
					bucket[key] = list
				end
				table.insert(list, d)
			end
		end
	end
	local function solid(key: number, y: number): boolean
		local list = bucket[key]
		if not list then
			return false
		end
		local q = Vector3.new(x0 + key % nx + 0.5, y, z0 + key // nx + 0.5)
		for _, d in list do
			if holds(d, q) then
				return true
			end
		end
		return false
	end
	local deep: { [number]: boolean } = {}
	local full: { [number]: boolean } = {}
	local open: { [number]: boolean } = {}
	local queue: { number } = {}
	for key = 0, nx * nz - 1 do
		if bucket[key] and solid(key, bottom) then
			deep[key] = true
			local high = solid(key, -0.1)
			full[key] = high and solid(key, -1) and solid(key, -2.5)
			if not high then
				open[key] = true
				table.insert(queue, key)
			end
		end
	end
	local leaks: { string } = {}
	local head = 1
	while head <= #queue do
		local key = queue[head]
		head += 1
		if not full[key] then
			local i, j = key % nx, key // nx
			for di = -1, 1 do
				for dj = -1, 1 do
					local n = (j + dj) * nx + i + di
					if not open[n] then
						if deep[n] then
							open[n] = true
							table.insert(queue, n)
						elseif #leaks < 6 then
							-- what fills the opening's cell and what stands in the leaking one
							local names: { string } = {}
							local lists: { { BasePart } } = { bucket[key] or {}, bucket[n] or {} }
							for _, list in lists do
								for _, d in list do
									table.insert(names, d.Name)
								end
								table.insert(names, "|")
							end
							table.insert(
								leaks,
								`({x0 + i + di + 0.5}, {z0 + j + dj + 0.5}) from ({x0 + i + 0.5}, {z0 + j + 0.5}) [{table.concat(
									names,
									" "
								)}]`
							)
						end
					end
				end
			end
		end
	end
	assert(#leaks == 0, `the ground cut under the crater leaks next to: {table.concat(leaks, " ")}`)
	-- rows: each row's openings (runs of open cells; full cells between two runs join them) and how far
	-- full cells let each widen. Spec rev 153: the stepped rim line can cross a row twice, so a row may
	-- hold two openings with the crater's outside (ground left standing) between them
	local rowSpans: { [number]: { CutSpan } } = {}
	for j = 0, nz - 1 do
		local spans: { CutSpan } = {}
		local i = 0
		while i < nx do
			if open[j * nx + i] then
				local r0, r1 = i, i
				local k = i + 1
				while k < nx and (open[j * nx + k] or full[j * nx + k]) do
					if open[j * nx + k] then
						r1 = k
					end
					k += 1
				end
				local a0, a1 = r0, r1
				while a0 > 0 and full[j * nx + a0 - 1] do
					a0 -= 1
				end
				while a1 < nx - 1 and full[j * nx + a1 + 1] do
					a1 += 1
				end
				table.insert(spans, { r0 = r0, r1 = r1, a0 = a0, a1 = a1 })
				i = k
			else
				i += 1
			end
		end
		if #spans > 0 then
			rowSpans[j] = spans
		end
	end
	-- bands: consecutive rows whose openings pair up (as many, each within the other's widening) merge
	-- into one band of rectangles sharing its z range
	local cuts: { Cut } = {}
	local band: { CutSpan }? = nil
	local j0, jLast = 0, -2
	local function close()
		local b = band
		if b then
			for _, sp in b do
				table.insert(cuts, { x0 = x0 + sp.r0, x1 = x0 + sp.r1 + 1, z0 = z0 + j0, z1 = z0 + jLast + 1 })
			end
		end
		band = nil
	end
	for j = 0, nz - 1 do
		local spans = rowSpans[j]
		if not spans then
			close()
		else
			local b = band
			local fits = b ~= nil and jLast == j - 1 and #b == #spans
			if b and fits then
				for k, sp in spans do
					local o = b[k]
					fits = fits
						and math.max(o.a0, sp.a0) <= math.min(o.r0, sp.r0)
						and math.max(o.r1, sp.r1) <= math.min(o.a1, sp.a1)
				end
			end
			if b and fits then
				for k, sp in spans do
					local o = b[k]
					b[k] = {
						r0 = math.min(o.r0, sp.r0),
						r1 = math.max(o.r1, sp.r1),
						a0 = math.max(o.a0, sp.a0),
						a1 = math.min(o.a1, sp.a1),
					}
				end
			else
				close()
				band = table.clone(spans)
				j0 = j
			end
			jLast = j
		end
	end
	close()
	return cuts
end

BUILDERS.sanctum = function(m, b, p, rng)
	local S = Landmarks.SANCTUM
	local C = Hallow.CRATER
	-- +1 when the zone path passes on the +x side (the landmark is pushed to the other side, Biome)
	local ux = if p.X < b.origin.X then 1 else -1
	-- landmark frame -> world: positions and turns mirror with the side
	local function W(cf: CFrame): CFrame
		return CFrame.new(p) * mirrorX(cf, ux)
	end
	local up = Vector3.yAxis
	local T = Vector3.new(C.TRAVEL.X, 0, C.TRAVEL.Y).Unit -- the core's heading (towards the far rim)
	local N = T:Cross(up) -- across: towards the path side
	local centre = Vector3.new(C.CENTRE.X, 0, C.CENTRE.Y)
	-- a point of the crater frame (landmark frame)
	local function at(u: number, v: number): Vector3
		return centre + T * u + N * v
	end
	local core = at(C.CORE, 0)
	-- spec rev 153: the rim line, BOWL's stepped outline walked anticlockwise in the crater frame (x = u,
	-- y = v): each side from `a` to `b`, `d` along it, `n` out of the bowl
	local sides: { BowlSide } = {}
	local function addSide(a: Vector2, z: Vector2)
		if (z - a).Magnitude > 1e-6 then
			local d = (z - a).Unit
			table.insert(sides, { a = a, b = z, d = d, n = Vector2.new(d.Y, -d.X) })
		end
	end
	do
		local first, last = BOWL[1], BOWL[#BOWL]
		addSide(Vector2.new(first[3], first[1]), Vector2.new(first[4], first[1]))
		for i, r in BOWL do
			addSide(Vector2.new(r[4], r[1]), Vector2.new(r[4], r[2]))
			local nxt = BOWL[i + 1]
			if nxt then
				addSide(Vector2.new(r[4], r[2]), Vector2.new(nxt[4], r[2]))
			end
		end
		addSide(Vector2.new(last[4], last[2]), Vector2.new(last[3], last[2]))
		for i = #BOWL, 1, -1 do
			local r = BOWL[i]
			addSide(Vector2.new(r[3], r[2]), Vector2.new(r[3], r[1]))
			local prev = BOWL[i - 1]
			if prev then
				addSide(Vector2.new(r[3], r[1]), Vector2.new(prev[3], r[1]))
			end
		end
	end
	-- where the ray from the bowl's centre at `phi` (radians from the travel) meets the rim line: its
	-- distance and that side's outward normal (crater frame)
	local function rimHit(phi: number): (number, Vector2)
		local dir = Vector2.new(math.cos(phi), math.sin(phi))
		local best, normal = math.huge, Vector2.new(1, 0)
		for _, sd in sides do
			local t: number? = nil
			if math.abs(sd.d.X) < 0.5 then
				if math.abs(dir.X) > 1e-6 then
					t = sd.a.X / dir.X
				end
			elseif math.abs(dir.Y) > 1e-6 then
				t = sd.a.Y / dir.Y
			end
			if t and t > 0 and t < best then
				local q = dir * t
				local e = 1e-4
				if
					q.X >= math.min(sd.a.X, sd.b.X) - e
					and q.X <= math.max(sd.a.X, sd.b.X) + e
					and q.Y >= math.min(sd.a.Y, sd.b.Y) - e
					and q.Y <= math.max(sd.a.Y, sd.b.Y) + e
				then
					best, normal = t, sd.n
				end
			end
		end
		assert(best < math.huge, `a ray from the bowl's centre misses the rim line at {math.deg(phi)} ({#sides} sides)`)
		return best, normal
	end
	-- the bowl's walls: torn earth, warm brown (review round 2: walls in the floor's colour read as one raised
	-- plaza; rev 153 round 2: the gold-turned stretches read as more yellow floor and as a gold furrow strip at
	-- the mouth, so the only gold in the pit is the pool and the core)
	local WALL_EARTH, BAKED_EARTH = hex("#9C7148"), hex("#8A5E38")
	-- the cracks' glow: orange gold (the bloom's pale glow read white on the pearl)
	local CRACK = hex("#FFB627")
	local function colorOf(kind: string, i: number): (Color3, Enum.Material)
		-- review round 2: the zone folds Rock into its pale sandstone, which read grey and mauve on the
		-- rim; the earth is painted warm brown and the rock kept for a few slabs, warmed
		if kind == "gold" then
			return shade(hex("#E8AE3A"), 0.96 + (i % 3) * 0.03), M.SmoothPlastic
		elseif kind == "pearl" then
			return shade(hex("#F6E7C4"), 0.97 + (i % 2) * 0.03), M.SmoothPlastic
		elseif kind == "earth" then
			return shade(WALL_EARTH, 0.94 + (i % 4) * 0.05), M.SmoothPlastic
		end
		return shade(hex("#8F8070"), 0.9 + (i % 4) * 0.045), M.Rock
	end
	local SNOW = hex("#F3F6FA")
	-- the crater: its rim, berm, pit and pool and the star-core in it (one piece of ground for ConnectLint)
	local crater = arch(m, "Crater", "the star-core's impact crater")

	-- the rim: slabs of rock and turned stone thrown up on the berm's crest, down to a stud under the
	-- ground, leaning hard out of the bowl, with snow on the high ones
	local rim = arch(crater, "Rim", "the crater's rim")
	for i, spec in RIM do
		local phi = math.rad(spec.phi)
		-- rev 153: on the stepped rim line, square to its side, the inner face about on the crest line
		local r, nn = rimHit(phi)
		local out = T * nn.X + N * nn.Y
		local base = at(math.cos(phi) * r, math.sin(phi) * r) + out * (spec.dep * 0.45 + (spec.off or 0) * 0.5)
		-- X along the rim, Z out of the bowl; a lean about X moves the top outwards
		local turn = CFrame.fromMatrix(Vector3.zero, up:Cross(out), up)
			* CFrame.Angles(0, math.rad(spec.yaw or 0), 0)
			* CFrame.Angles(math.rad(spec.tilt), 0, math.rad(spec.roll or 0))
		local ry, uy, ly = math.abs(turn.RightVector.Y), math.abs(turn.UpVector.Y), math.abs(turn.LookVector.Y)
		local hgt = ((spec.top + 1) - ry * spec.len - ly * spec.dep) / uy
		local cf = CFrame.new(base + Vector3.new(0, (spec.top - 1) / 2, 0)) * turn
		local color, mat = colorOf(spec.kind, i)
		Kit.part(rim, `Mass{i}`, Vector3.new(spec.len, hgt, spec.dep), W(cf), color, { material = mat })
		if spec.snow then
			-- inset from the mass's edges and sunk a little into its top (no shared plane)
			Kit.part(
				rim,
				`Mass{i}Snow`,
				Vector3.new(spec.len - 0.8, 0.4, spec.dep - 0.8),
				W(cf * CFrame.new(0, hgt / 2 + 0.12, 0)),
				SNOW,
				{ material = M.Snow }
			)
		end
	end
	-- (the blocks thrown over the rim are world/Ejecta's, Crater/Thrown; their nine draws are still taken,
	-- so the debris' turns over the crater stay as they were)
	for _ = 1, 9 do
		rng:NextNumber()
	end

	-- a block in the crater frame: u0-u1 along the travel, v0-v1 across, y0-y1 up
	local function slab(
		holder: Instance,
		name: string,
		u0: number,
		u1: number,
		v0: number,
		v1: number,
		y0: number,
		y1: number,
		color: Color3,
		props: Kit.Props?
	): Part
		local cf = CFrame.fromMatrix(at((u0 + u1) / 2, (v0 + v1) / 2) + Vector3.new(0, (y0 + y1) / 2, 0), T, up)
		return Kit.part(holder, name, Vector3.new(u1 - u0, y1 - y0, v1 - v0), W(cf), color, props)
	end
	-- the berm (rev 153): along each side of the rim line an inner slope from the crest down to the pit's
	-- bottom (it reaches the bank's level SHORE_REACH in, a little uneven) and an outer slope to the snow,
	-- each exactly the side's length, so two sides' slopes meet only at a corner, where a corner wedge
	-- fills what they leave (outside a convex corner the outer slopes' corner, inside a reflex one the
	-- inner slopes'). Where the crest steps down along a side (the low uprange lip) the higher stretch ends
	-- in a hip: two corner wedges running its slopes down along the side into the lower one. Owner
	-- 2026-12-09 ("near the crater make it yellow ... it's really the start of the infection"): the outer
	-- slopes are the ejecta's deepest golds (world/Ejecta), densest at the rim; only those facing uprange,
	-- in its forbidden zone, stay snow.
	local berm = arch(crater, "Berm", "the ground the impact heaved up round the bowl")
	-- studs out along `n` from `q` (landmark frame) before APRON_REACH
	local function room(q: Vector3, n: Vector3): number
		local bo = q:Dot(n)
		return -bo + math.sqrt(math.max(0, bo * bo - q:Dot(q) + APRON_REACH * APRON_REACH))
	end
	-- a corner wedge: its apex edge on the ground point `q` (landmark frame) from `y0` up `h`; its two
	-- upright faces look along f1 and f2 (out of it); it runs l1 back from the first and l2 back from the
	-- second, its top falling from the apex edge to their far edges
	local function cornerWedge(
		name: string,
		q: Vector3,
		f1: Vector3,
		l1: number,
		f2: Vector3,
		l2: number,
		y0: number,
		h: number,
		color: Color3,
		mat: Enum.Material
	): BasePart
		local pos = W(CFrame.new(q - f1 * (l1 / 2) - f2 * (l2 / 2) + Vector3.new(0, y0 + h / 2, 0))).Position
		-- the upright faces in the world (mirrored with the side); a corner wedge's are +X and -Z
		local g1, g2 = Vector3.new(f1.X * ux, f1.Y, f1.Z), Vector3.new(f2.X * ux, f2.Y, f2.Z)
		local x, size = g2, Vector3.new(l2, h, l1)
		if g1:Cross(g2):Dot(up) > 0 then
			x, size = g1, Vector3.new(l1, h, l2)
		end
		local cw = Instance.new("CornerWedgePart")
		cw.Name = name
		cw.Anchored = true
		cw.Size = size
		cw.CFrame = CFrame.fromMatrix(pos, x, up)
		cw.Color = color
		cw.Material = mat
		cw.Parent = berm
		return cw
	end
	local function frame(v: Vector2): Vector3
		return T * v.X + N * v.Y
	end
	local segs: { { BermSeg } } = {}
	for k, sd in sides do
		local list: { BermSeg } = {}
		local stops: { { from: Vector2, crest: number } } = { { from = sd.a, crest = CREST } }
		local lo, hi = math.min(sd.a.Y, sd.b.Y), math.max(sd.a.Y, sd.b.Y)
		-- the side's middle seen from the bowl's centre: in the ejecta's forbidden zone uprange it stays snow
		local mid2 = (sd.a + sd.b) / 2
		local snowy = math.abs(math.deg(math.atan2(mid2.Y, mid2.X))) > Ejecta.FORBID[1]
		if sd.n.X < -0.5 and lo < MOUTH.v0 and hi > MOUTH.v1 then
			-- the near side through the low uprange lip (walked from +v to -v)
			stops = {
				{ from = sd.a, crest = CREST },
				{ from = Vector2.new(sd.a.X, MOUTH.v1), crest = MOUTH.crest },
				{ from = Vector2.new(sd.a.X, MOUTH.v0), crest = CREST },
			}
		end
		for j, st in stops do
			local nextStop = stops[j + 1]
			local a, e = st.from, if nextStop then nextStop.from else sd.b
			local crest = st.crest
			local reach = S.SHORE_REACH + (k % 3) * 0.6
			-- Carry the two shoulders just past the mouth's centre at bank height. Otherwise the
			-- reflex corners expose a narrow strip of dark bank running up the middle of the slope.
			local mouthRow = BOWL[2]
			if math.abs(sd.n.Y) > 0.5 and math.min(sd.a.X, sd.b.X) == mouthRow[3] then
				reach = (mouthRow[2] - mouthRow[1]) / 2 + (if sd.n.Y > 0 then 0.4 else 0.7)
			end
			local n3 = frame(sd.n)
			local dout = (crest * 2.4 + 1.5)
			local notch = BOWL[3]
			if
				math.min(sd.a.X, sd.b.X) >= NOTCH_U - 1e-6
				and math.min(sd.a.Y, sd.b.Y) >= notch[1] - 1e-6
				and math.max(sd.a.Y, sd.b.Y) <= notch[2] + 1e-6
			then
				dout = 2
			end
			dout = math.min(dout, room(at(a.X, a.Y), n3) - 1, room(at(e.X, e.Y), n3) - 1)
			assert(dout >= 2, `the berm's outer slope at side {k} has no room`)
			table.insert(list, {
				a = a,
				b = e,
				n = sd.n,
				crest = crest,
				reach = reach,
				din = reach / (crest - S.SHORE_TOP) * (crest - S.PIT),
				dout = dout,
				inColor = if k % 4 == 2 then BAKED_EARTH else shade(WALL_EARTH, 0.92 + (k % 3) * 0.06),
				outColor = if snowy then shade(SNOW, 0.99 - (k % 2) * 0.015) else Ejecta.TONES[1 + (k % 2)],
				outMat = M.Snow,
				outVariant = if snowy then "" else Hallow.GROUND_VARIANT,
			})
		end
		table.insert(segs, list)
	end
	local nSeg = 0
	for k, list in segs do
		for j, sg in list do
			nSeg += 1
			local pa, pb = at(sg.a.X, sg.a.Y), at(sg.b.X, sg.b.Y)
			local n3 = frame(sg.n)
			local mid, len = (pa + pb) / 2, (pb - pa).Magnitude
			Kit.wedge(
				berm,
				`Berm{nSeg}In`,
				Vector3.new(len, sg.crest - S.PIT, sg.din),
				W(
					CFrame.fromMatrix(
						mid - n3 * (sg.din / 2) + Vector3.new(0, (sg.crest + S.PIT) / 2, 0),
						up:Cross(n3),
						up
					)
				),
				sg.inColor
			)
			local wo = Kit.wedge(
				berm,
				`Berm{nSeg}Out`,
				Vector3.new(len, sg.crest - BERM_FOOT, sg.dout),
				W(
					CFrame.fromMatrix(
						mid + n3 * (sg.dout / 2) + Vector3.new(0, (sg.crest + BERM_FOOT) / 2, 0),
						-up:Cross(n3),
						up
					)
				),
				sg.outColor
			)
			wo.Material = sg.outMat
			wo.MaterialVariant = sg.outVariant
			-- a hip where the next stretch of this side is lower (or the last one was): the slopes run down
			-- along the side from the stretch's end `e`, heading `sign` along the side
			local function hip(o: BermSeg?, e: Vector2, sign: number)
				if o and o.crest < sg.crest - 1e-6 then
					local q = at(e.X, e.Y)
					local d3 = frame((sg.b - sg.a).Unit * sign)
					local hIn, hOut = sg.crest - S.SHORE_TOP, sg.crest - BERM_FOOT
					-- Unequal, gradual shoulders taper the snow into the low lip.
					local grade = if sign > 0 then 0.38 else 0.56
					local tag = if sign > 0 then "B" else "A"
					cornerWedge(
						`Hip{nSeg}{tag}In`,
						q,
						n3,
						sg.reach,
						-d3,
						hIn / grade,
						S.SHORE_TOP,
						hIn,
						sg.inColor,
						M.SmoothPlastic
					)
					cornerWedge(
						`Hip{nSeg}{tag}Out`,
						q,
						-n3,
						sg.dout,
						-d3,
						hOut / grade,
						BERM_FOOT,
						hOut,
						sg.outColor,
						sg.outMat
					).MaterialVariant =
						sg.outVariant
				end
			end
			hip(list[j + 1], sg.b, 1)
			hip(list[j - 1], sg.a, -1)
		end
		-- the corner after this side
		local s1, s2 = list[#list], segs[k % #segs + 1][1]
		assert(math.abs(s1.crest - s2.crest) < 1e-6, "a corner of the rim line joins two crests")
		local d1, d2 = (s1.b - s1.a).Unit, (s2.b - s2.a).Unit
		local q = at(s1.b.X, s1.b.Y)
		if d1.X * d2.Y - d1.Y * d2.X > 0 then
			-- convex: the outer slopes' corner
			cornerWedge(
				`Corner{k}`,
				q,
				-frame(d1),
				s2.dout,
				-frame(s1.n),
				s1.dout,
				BERM_FOOT,
				s1.crest - BERM_FOOT,
				s1.outColor,
				s1.outMat
			).MaterialVariant =
				s1.outVariant
		else
			-- reflex: the inner slopes' corner
			cornerWedge(
				`Corner{k}`,
				q,
				-frame(d1),
				s2.din,
				frame(d2),
				s1.din,
				S.PIT,
				s1.crest - S.PIT,
				s1.inColor,
				M.SmoothPlastic
			)
		end
	end

	-- Spec rev 153: the pit's floor. The bank: one level of baked dark earth, the rim line's outline drawn
	-- in by BANK_IN (so its edge lies under the slopes) less the pool's rows; butted pieces in bands
	-- across the travel, merged where neighbouring bands match
	local pit = arch(crater, "Pit", "the pit the star-core punched into the ground")
	-- (round 2: a mid brown bank left the pool without contrast; scorched dark earth makes the melt glow)
	local BANK = hex("#5C3A22")
	assert(BANK_IN < S.SHORE_REACH - 0.5, "the bank's edge must lie under the slopes")
	local vlo, vhi = BOWL[1][1] + BANK_IN, BOWL[#BOWL][2] - BANK_IN
	local cutsV: { number } = { vlo, vhi }
	for _, r in BOWL do
		for _, v in { r[1] - BANK_IN, r[1] + BANK_IN, r[2] - BANK_IN, r[2] + BANK_IN } do
			if v > vlo and v < vhi then
				table.insert(cutsV, v)
			end
		end
	end
	for _, row in POOL do
		table.insert(cutsV, row[1])
		table.insert(cutsV, row[2])
	end
	table.sort(cutsV)
	local bands: { { v0: number, v1: number, pieces: { { number } } } } = {}
	for k = 1, #cutsV - 1 do
		local a, e = cutsV[k], cutsV[k + 1]
		if e - a > 1e-6 then
			local uL, uR = -math.huge, math.huge
			for _, r in BOWL do
				if r[1] < e + BANK_IN and r[2] > a - BANK_IN then
					uL, uR = math.max(uL, r[3] + BANK_IN), math.min(uR, r[4] - BANK_IN)
				end
			end
			local pieces = { { uL, uR } }
			for _, row in POOL do
				if row[1] <= a + 1e-6 and row[2] >= e - 1e-6 then
					assert(uL < row[3] - 1 and row[4] + 1 < uR, "the pool must lie inside the bank")
					pieces = { { uL, row[3] }, { row[4], uR } }
				end
			end
			local last = bands[#bands]
			local same = last ~= nil and #last.pieces == #pieces
			if last and same then
				for i, pc in pieces do
					same = same
						and math.abs(last.pieces[i][1] - pc[1]) < 1e-6
						and math.abs(last.pieces[i][2] - pc[2]) < 1e-6
				end
			end
			if last and same then
				last.v1 = e
			else
				table.insert(bands, { v0 = a, v1 = e, pieces = pieces })
			end
		end
	end
	local nBank = 0
	for _, band in bands do
		for _, pc in band.pieces do
			nBank += 1
			slab(pit, `Bank{nBank}`, pc[1], pc[2], band.v0, band.v1, S.PIT, S.SHORE_TOP, BANK)
		end
	end
	-- owner 2026-12-09 ("a touch of glow in cracks nearest the pool"): three short stepped cracks in the
	-- scorched bank between the pool and the slopes' feet, on both wings' sides and uprange, glowing as the
	-- melt does; flush with the bank (a step over it), outside the hazard box, nothing to stand on or hit
	for c, crack in GLOW_CRACKS do
		for k, r in crack.rects do
			local glow = slab(
				pit,
				`Glow{c}_{k}`,
				crack.u + math.min(r[1], r[2]),
				crack.u + math.max(r[1], r[2]),
				crack.v + math.min(r[3], r[4]),
				crack.v + math.max(r[3], r[4]),
				S.SHORE_TOP - 0.16,
				S.SHORE_TOP + 0.04,
				GLOW_CRACK,
				{ material = M.Neon, collide = false, query = false, touch = false, castShadow = false }
			)
			glow:SetAttribute("LogicOk", "material: a crack in the scorched bank glows with the melt by design")
		end
	end

	-- the pool of molten star-gold: the melt from the pit's bottom up (glowing, not solid: a player wades
	-- in it to the knees, on the zone's base under the cut) and a glossy skin on top, over the rows' whole
	-- box (the bank covers what lies outside the rows, so the pool's outline is the rows' steps)
	local pool = arch(crater, "Pool", "the pool of molten star-gold in the pit")
	-- (the melt and the skin reach half a stud under the bank all round: no face of theirs meets a bank's)
	local pu0, pu1, pv0, pv1 = math.huge, -math.huge, POOL[1][1] - 0.5, POOL[#POOL][2] + 0.5
	for _, row in POOL do
		pu0, pu1 = math.min(pu0, row[3] - 0.5), math.max(pu1, row[4] + 0.5)
	end
	local melt = slab(
		pool,
		"Melt",
		pu0,
		pu1,
		pv0,
		pv1,
		S.PIT + 0.05,
		S.POOL_TOP - 0.12,
		hex("#FF7A10"),
		{ material = M.Neon, collide = false, query = false, touch = false, castShadow = false }
	)
	melt:SetAttribute("LogicOk", "material: the molten pool glows by design, under its glossy skin")
	slab(
		pool,
		"Skin",
		pu0,
		pu1,
		pv0,
		pv1,
		S.POOL_TOP - 0.12,
		S.POOL_TOP,
		hex("#FFA42A"),
		-- round 2: a skin at 0.55 hid the melt's glow under a flat pale yellow; now a thin glossy sheen
		{ transparency = 0.78, reflectance = 0.3, collide = false, query = false, touch = false, castShadow = false }
	)
	-- the hazard: one invisible box over the pool's whole box, from under its bed to a little over the
	-- molten surface (Systems/Hazards burns whoever has their feet in it); the bank round the rows stands
	-- above its top, so only a player wading in counts
	local hazard = slab(
		pool,
		"Hazard",
		pu0,
		pu1,
		pv0,
		pv1,
		S.POOL_BED - 0.25,
		S.POOL_TOP + 0.1,
		hex("#FF8A00"),
		{ transparency = 1, collide = false, query = false, touch = false, castShadow = false }
	)
	hazard:SetAttribute("Hazard", "moltenPool")
	hazard:SetAttribute("AuditIgnore", "the pool's invisible hazard box")
	CollectionService:AddTag(hazard, HazardLogic.TAG)
	-- heat rising off the melt and its glow on the pit's walls
	local heat = Instance.new("ParticleEmitter")
	heat.Name = "Heat"
	heat.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	heat.Color = ColorSequence.new(hex("#FFE08A"), hex("#FF9A1E"))
	heat.LightEmission = 1
	heat.LightInfluence = 0
	heat.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	heat.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	heat.Lifetime = NumberRange.new(1.6, 2.6)
	heat.Rate = 7
	heat.Speed = NumberRange.new(1.2, 2.6)
	heat.EmissionDirection = Enum.NormalId.Top
	heat.SpreadAngle = Vector2.new(12, 12)
	heat.Drag = 0.6
	heat.Parent = melt
	local glowAt = Instance.new("Attachment")
	glowAt.Name = "Glow"
	glowAt.Position = melt.CFrame:PointToObjectSpace(W(CFrame.new(at(-6, 4) + Vector3.new(0, 1.5, 0))).Position)
	glowAt.Parent = melt
	local poolLight = Instance.new("PointLight")
	poolLight.Name = "PoolLight"
	poolLight.Color = hex("#FFB347")
	poolLight.Range = 26
	poolLight.Brightness = 1.6
	poolLight.Shadows = false
	poolLight.Parent = glowAt
	-- glints drifting slowly along the surface and fading in and out (the client tweens them: FloatDrift,
	-- FloatTwinkle), and plates of cooled crust riding on it (a slight bob): what makes it read as a
	-- liquid rather than paint. Round 1 (white strips read as road markings): short warm flecks; round 2
	-- (still dashes): small hot squares, mostly on the open melt before the core.
	-- { u, v, length along u, width, drift along u }
	for k, g in
		{
			{ -11.5, 2, 1.1, 0.8, 1.2 },
			{ -9, -1.5, 0.8, 0.7, -1 },
			{ -6, 4.2, 1.2, 0.8, 1.1 },
			{ -5.5, -5, 0.9, 0.6, -0.9 },
			{ -12, -2.5, 0.7, 0.6, 1 },
			{ -4, 6.8, 1, 0.7, -0.8 },
			{ 14.2, -1.6, 0.9, 0.7, -0.6 },
			{ -1, -10, 1, 0.6, 1 },
		}
	do
		local glint = slab(
			pool,
			`Glint{k}`,
			g[1] - g[3] / 2,
			g[1] + g[3] / 2,
			g[2] - g[4] / 2,
			g[2] + g[4] / 2,
			S.POOL_TOP + 0.01,
			S.POOL_TOP + 0.07,
			hex("#FFE15A"),
			{
				material = M.Neon,
				transparency = 0.1,
				collide = false,
				query = false,
				touch = false,
				castShadow = false,
			}
		)
		glint:SetAttribute("FloatAmp", 0)
		glint:SetAttribute(
			"FloatDrift",
			W(CFrame.new(at(g[1] + g[5], g[2]))).Position - W(CFrame.new(at(g[1], g[2]))).Position
		)
		glint:SetAttribute("FloatTwinkle", 0.85)
		glint:SetAttribute("FloatPeriod", 5 + rng:NextNumber() * 3)
		glint:SetAttribute("FloatPhase", rng:NextNumber() * 5)
		CollectionService:AddTag(glint, Landmarks.FLOAT_TAG)
	end
	-- { u, v, width along u, depth along v }; the first carries a second plate, the rest are single flakes
	for k, c in
		{
			{ -11, -0.5, 2.4, 1.8 },
			{ 14.5, 1, 1.4, 1.8 },
			{ -7, 6.5, 1.4, 1.2 },
			{ -8.5, -5.5, 1.8, 1.3 },
			{ -3.6, 2.8, 1, 1.4 },
		}
	do
		local amp, period, phase = 0.06, 3.5 + rng:NextNumber() * 1.5, rng:NextNumber() * 4
		local plates: { { w: number, d: number, y0: number, y1: number, color: Color3 } } = {
			{ w = c[3], d = c[4], y0 = S.POOL_TOP - 0.1, y1 = S.POOL_TOP + 0.1, color = hex("#4E3118") },
			{ w = c[3] * 0.55, d = c[4] * 0.6, y0 = S.POOL_TOP + 0.05, y1 = S.POOL_TOP + 0.2, color = hex("#6E4626") },
		}
		if k > 1 then
			plates[2] = nil -- the small flakes: one plate
		end
		for s, spec in plates do
			local du, dv = (if s == 2 then c[3] * 0.12 else 0), (if s == 2 then -c[4] * 0.1 else 0)
			local plate = slab(
				pool,
				`Crust{k}{if s == 1 then "" else "Top"}`,
				c[1] + du - spec.w / 2,
				c[1] + du + spec.w / 2,
				c[2] + dv - spec.d / 2,
				c[2] + dv + spec.d / 2,
				spec.y0,
				spec.y1,
				spec.color,
				{ collide = false, query = false, touch = false }
			)
			plate:SetAttribute("FloatAmp", amp)
			plate:SetAttribute("FloatPeriod", period)
			plate:SetAttribute("FloatPhase", phase)
			CollectionService:AddTag(plate, Landmarks.FLOAT_TAG)
		end
	end

	-- the star-core: a half-buried fallen star of pearl and gold, a diamond body with points jutting out of
	-- it, split by two glowing cracks (Neon plates through the body, showing as lines round it); one warm
	-- light over it. X along its travel. Review round 1: the box with gold bands round it read as a parcel
	-- and the cracks inside it did not show. Rev 153: it lies sunk in the molten pool it made; the body is
	-- gold-led pearl (debt 3: the pale pearl read white-grey under the cold grade)
	local star = arch(crater, "StarCore", "the fallen star-core")
	local KF = CFrame.fromMatrix(core - Vector3.new(0, S.CORE_SINK, 0), T, up)
	-- round 2: the pale golds read khaki and beige under the cold grade; warmer, more saturated, a little sheen
	local PEARL, PEARL2, GOLD = hex("#FFD27A"), hex("#FFEDC2"), hex("#FFA526")
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3): CFrame
		Kit.part(star, name, size, W(cf), color, { material = M.SmoothPlastic, reflectance = 0.15 })
		return cf
	end
	local body = piece(
		"ShellA",
		Vector3.new(11, 11, 11),
		KF * CFrame.new(-1, 3.6, -0.6) * CFrame.Angles(math.rad(35), math.rad(45), math.rad(10)),
		PEARL
	)
	local side = piece(
		"ShellB",
		Vector3.new(8, 9, 8),
		KF * CFrame.new(4.6, 2.6, 2.8) * CFrame.Angles(math.rad(-20), math.rad(15), math.rad(40)),
		hex("#FFB63C")
	)
	-- the points: square prisms turned on their long axis, jutting out of the body at uneven angles (the
	-- long one trails back uprange, the way it came)
	for i, pt in
		{
			{
				at = Vector3.new(-1.5, 8, 0),
				size = Vector3.new(2.6, 12, 2.6),
				tilt = Vector3.new(0, 0, 25),
				c = PEARL2,
			},
			{
				at = Vector3.new(3, 6.5, -1.5),
				size = Vector3.new(2.2, 9, 2.2),
				tilt = Vector3.new(-12, 0, -32),
				c = GOLD,
			},
			{ at = Vector3.new(0.5, 5, 4), size = Vector3.new(2, 7.5, 2), tilt = Vector3.new(52, 20, 0), c = PEARL2 },
			{
				at = Vector3.new(-2.5, 3, -4.5),
				size = Vector3.new(1.8, 6, 1.8),
				tilt = Vector3.new(-60, -15, 0),
				c = GOLD,
			},
		}
	do
		piece(
			`Point{i}`,
			pt.size,
			KF
				* CFrame.new(pt.at)
				* CFrame.Angles(math.rad(pt.tilt.X), math.rad(pt.tilt.Y), math.rad(pt.tilt.Z))
				* CFrame.Angles(0, math.rad(45), 0),
			pt.c
		)
	end
	-- the cracks: thin glowing plates through the body and the side piece, a little larger than them, so
	-- each shows as a glowing line round its piece
	local crack = Kit.part(
		star,
		"Crack1",
		Vector3.new(0.9, 12.4, 12.4),
		W(body * CFrame.new(1.4, 0, 0)),
		CRACK,
		{ material = M.Neon, castShadow = false }
	)
	-- (LogicLint reads each plate's whole face as glow; only its rim shows outside the body)
	crack:SetAttribute("LogicOk", "material: a crack plate through the core, only its glowing rim shows")
	local crack2 = Kit.part(
		star,
		"Crack2",
		Vector3.new(9.4, 10.4, 0.8),
		W(side * CFrame.new(0, 0, -0.9) * CFrame.Angles(0, 0, math.rad(12))),
		CRACK,
		{ material = M.Neon, castShadow = false }
	)
	crack2:SetAttribute("LogicOk", "material: a crack plate through the core, only its glowing rim shows")
	-- one warm light over the core (inside the body it lit nothing outside), motes rising from the crack
	local glow = Instance.new("Attachment")
	glow.Name = "Glow"
	glow.Position = crack.CFrame:PointToObjectSpace(W(CFrame.new(core + Vector3.new(0, 15 - S.CORE_SINK, 0))).Position)
	glow.Parent = crack
	Hallow.light(crack, 36, 2.4)
	local light = crack:FindFirstChild("BloomLight")
	if light then
		light.Parent = glow
	end
	Hallow.motes(crack, 5, 0.7)
	-- a spalled fragment lying on the bank, half sunk in the baked earth
	for i, f in { { u = -17, v = 8.5, s = 2.6, a = 0.4 } } do
		Kit.part(
			star,
			`Fragment{i}`,
			Vector3.new(f.s * 1.2, f.s, f.s * 0.9),
			W(
				CFrame.new(at(f.u, f.v) + Vector3.new(0, S.SHORE_TOP + f.s * 0.2, 0))
					* CFrame.Angles(math.rad(14 + i * 9), f.a, math.rad(11 * i))
			),
			if i == 1 then GOLD else PEARL2,
			{ material = M.SmoothPlastic, reflectance = 0.08 }
		)
	end

	-- the light column: out of the core into the sky, seen from every zone (a thin glowing square core
	-- and a soft camera-facing glow round it; nothing to stand on or hit). Rev 153 (owner: "the beam does
	-- not reach all the way down"): its foot is deep in the core's body and the glow starts there; it rises
	-- 900 studs (rev 147: 340, its end showed from far off)
	local column = arch(m, "LightColumn", "the star-core's light column")
	local foot = 2 - S.CORE_SINK -- low in the body (its centre stands 3.6 over the core's frame)
	local colPart = Kit.part(
		column,
		"Column",
		Vector3.new(S.COLUMN, 2.4, 2.4),
		W(CFrame.fromMatrix(core + Vector3.new(0, foot + S.COLUMN / 2, 0), up, T)),
		Hallow.GLOW,
		{
			material = M.Neon,
			transparency = 0.45,
			collide = false,
			query = false,
			touch = false,
			castShadow = false,
		}
	)
	-- the part's X runs up or down depending on the landmark's mirror: the foot is the lower end
	local rise = if colPart.CFrame.RightVector.Y > 0 then 1 else -1
	local a0 = Instance.new("Attachment")
	a0.Name = "Foot"
	a0.Position = Vector3.new(-rise * S.COLUMN / 2, 0, 0)
	a0.Parent = colPart
	local a1 = Instance.new("Attachment")
	a1.Name = "Head"
	a1.Position = Vector3.new(rise * S.COLUMN / 2, 0, 0)
	a1.Parent = colPart
	local beam = Instance.new("Beam")
	beam.Name = "Glow"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(hex("#FFE9B0"), hex("#FFF6DC"))
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.2, 0.68),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Width0 = 12
	beam.Width1 = 20
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.Parent = colPart

	-- everything that hangs over the crater: never solid; the client bobs each piece as one (FloatAmp,
	-- FloatPeriod, FloatPhase shared by its parts); `Floating` tells ConnectLint it hangs on purpose.
	-- Rev 153 (owner: "the floating blocks bob slowly up and down"): 0.6-1.4 studs over 4-8 s
	local function float(pieces: { BasePart })
		local amp, period, phase = 0.6 + rng:NextNumber() * 0.8, 4 + rng:NextNumber() * 4, rng:NextNumber() * 8
		for _, part in pieces do
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part:SetAttribute("FloatAmp", amp)
			part:SetAttribute("FloatPeriod", period)
			part:SetAttribute("FloatPhase", phase)
			CollectionService:AddTag(part, Landmarks.FLOAT_TAG)
		end
	end
	local function hanging(name: string, reason: string): Model
		local f = arch(m, name, reason)
		f:SetAttribute("Floating", reason)
		f:SetAttribute("AuditIgnore", "hangs in the air on purpose")
		return f
	end

	-- R34 (ZON-09, rev 147): the 8 star shards, one per biome in Biomes order (attribute SunRay = the biome
	-- index, tag SunRay); each player's own view lights the shards of their complete Bestiary biomes
	-- (Controllers/SunGateController, Logic/SunGateLogic). A shard is a gold or pearl crystal grown out of a
	-- piece of the core's shell, with a band round its middle: the band is the part that lights (built dim).
	-- Review round 1: the dim bronze crystal itself read as a charcoal peg.
	local shards = hanging("StarShards", "star shards of the core, lifted over the crater")
	for k, s in SHARDS do
		local at3 = core + Vector3.new(s.x, s.y, s.z)
		local turn = CFrame.Angles(
			math.rad(15 + rng:NextNumber() * 30) * (if k % 2 == 0 then 1 else -1),
			rng:NextNumber() * math.pi * 2,
			math.rad((rng:NextNumber() - 0.5) * 36)
		)
		-- review round 2: at 6-8.5 studs the shards read as small pegs from the ground
		local len = s.len * 1.3
		local w = len * 0.28
		local axis = CFrame.new(at3) * turn
		local crystal = Kit.part(
			shards,
			`Shard{k}Crystal`,
			Vector3.new(w, len, w),
			W(axis * CFrame.Angles(0, math.rad(45), 0)),
			Hallow.CRYSTALS[if k % 3 == 0 then 2 else 1],
			{ transparency = 0.08, reflectance = 0.15 }
		)
		local ray = Kit.part(
			shards,
			`Shard{k}`,
			Vector3.new(w * 1.14, len * 0.26, w * 1.14),
			W(axis * CFrame.new(0, len * 0.06, 0) * CFrame.Angles(0, math.rad(45), 0)),
			SunGateLogic.DIM_COLOR,
			{ material = M.Foil }
		)
		ray:SetAttribute("SunRay", k)
		CollectionService:AddTag(ray, SunGateLogic.TAG)
		local shellPart = Kit.part(
			shards,
			`Shard{k}Shell`,
			Vector3.new(w * 1.7, len * 0.32, w * 1.35),
			W(axis * CFrame.new(0, -len * 0.42, w * 0.12) * CFrame.Angles(0, math.rad(18), math.rad(9))),
			PEARL,
			{ material = M.SmoothPlastic, reflectance = 0.08 }
		)
		local tip = Kit.part(
			shards,
			`Shard{k}Tip`,
			Vector3.new(w * 0.7, w * 0.7, w * 0.7),
			W(axis * CFrame.new(0, len / 2, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0)),
			hex("#F6D27A"),
			{ material = M.SmoothPlastic }
		)
		float({ crystal, ray, shellPart, tip })
	end

	-- earth chunks torn out by the impact, lifted by the bloom (rock with a snow cap and hanging roots)
	local chunks = hanging("Chunks", "earth torn out by the impact, lifted over the crater")
	for i, c in CHUNKS do
		local cf = W(CFrame.new(core + Vector3.new(c.x, c.y, c.z)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0))
			* CFrame.Angles(math.rad((rng:NextNumber() - 0.5) * 16), 0, math.rad((rng:NextNumber() - 0.5) * 16))
		float(Hallow.earthChunk(chunks, `Chunk{i}`, cf, c.s, rng))
	end

	-- the rev 143 crystal shards, close round the light column
	local floaters = hanging("Floaters", "crystal shards lifted by the bloom")
	for i, f in FLOATERS do
		local pos = core + Vector3.new(f.x, f.y, f.z)
		local color = Hallow.CRYSTALS[f.c]
		local tilt = CFrame.Angles(
			math.rad(12 + rng:NextNumber() * 22),
			rng:NextNumber() * math.pi * 2,
			math.rad((rng:NextNumber() - 0.5) * 30)
		)
		local w = f.size * 0.3
		local main = CFrame.new(pos) * tilt * CFrame.Angles(0, math.rad(45), 0)
		local pieces: { BasePart } = {
			Kit.part(
				floaters,
				`Shard{i}`,
				Vector3.new(w, f.size, w),
				W(main),
				color,
				{ transparency = 0.12, reflectance = 0.2 }
			),
		}
		-- a point at each end (the prism tapers to them) and a smaller prism grown out of its side (the
		-- high, lighter ones: the top point only)
		for e = if f.lite then 1 else -1, 1, 2 do
			table.insert(
				pieces,
				Kit.part(
					floaters,
					`Shard{i}Tip{if e > 0 then "Top" else "Foot"}`,
					Vector3.new(w * 0.72, w * 0.72, w * 0.72),
					W(main * CFrame.new(0, e * f.size / 2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45))),
					color,
					{ transparency = 0.12, reflectance = 0.2 }
				)
			)
		end
		if not f.lite then
			table.insert(
				pieces,
				Kit.part(
					floaters,
					`Shard{i}Side`,
					Vector3.new(w * 0.6, f.size * 0.55, w * 0.6),
					W(
						main
							* CFrame.new(0, -f.size * 0.1, 0)
							* CFrame.Angles(0, 0, math.rad(38))
							* CFrame.new(0, f.size * 0.25, 0)
					),
					Hallow.CRYSTALS[(f.c % 3) + 1],
					{ transparency = 0.12, reflectance = 0.2 }
				)
			)
		end
		-- the glowing core along the main prism (it reads as lit from the column; the high ones are too
		-- small for it to show)
		if not f.lite then
			table.insert(
				pieces,
				Kit.part(
					floaters,
					`Shard{i}Core`,
					Vector3.new(w * 0.35, f.size * 0.7, w * 0.35),
					W(main),
					Hallow.GLOW,
					{ material = M.Neon, castShadow = false }
				)
			)
		end
		float(pieces)
	end

	-- axis-aligned pivots on the landmark's pieces (a model takes its first part's turn otherwise, and
	-- Biome reads a bounding box's size as world x/z when it keeps the ice slabs off the architecture:
	-- review round 1 found a slab on the furrow's mouth, since gone)
	for _, whole in { crater, column, shards, chunks, floaters } do
		whole.WorldPivot = W(CFrame.new(core))
	end

	-- spec rev 153: where the zone's ground opens for the pit
	CUTS[b.id] = measureCut(crater, Landmarks.SANCTUM.PIT + 0.1)

	-- props round the crater, clear of its stone (rim, berm, core: the parts at ground level) and of
	-- each other; the bloom turns them (Scenery.place). A spot is tried, then nudged out of the bowl or
	-- along the rim; a prop whose low parts' boxes still reach a stone's box is taken away again
	local stone: { BasePart } = {}
	local boxes: { { lo: Vector3, hi: Vector3 } } = {}
	for _, holder in { rim, berm, pit, pool, star } do
		for _, d in holder:GetChildren() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				if lo.Y < 1 then
					table.insert(stone, d)
					table.insert(boxes, { lo = lo, hi = hi })
				end
			end
		end
	end
	-- studs (flat) from `q` to the nearest point of `d`'s box at the height of its centre (the
	-- diagonal strips' and slopes' world-axis boxes are far bigger than the parts)
	local function gap(q: Vector3, d: BasePart): number
		local h = d.Size / 2
		local l = d.CFrame:PointToObjectSpace(Vector3.new(q.X, d.Position.Y, q.Z))
		local c = d.CFrame:PointToWorldSpace(
			Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))
		)
		return Vector3.new(q.X - c.X, 0, q.Z - c.Z).Magnitude
	end
	local function reaches(model: Model): boolean
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 3.9 then
				local lo, hi = Bounds.aabb(d)
				for _, k in boxes do
					if lo.X < k.hi.X and hi.X > k.lo.X and lo.Z < k.hi.Z and hi.Z > k.lo.Z then
						return true
					end
				end
			end
		end
		return false
	end
	local NUDGES = { { 0, 0 }, { 3, 0 }, { 0, 4 }, { 0, -4 }, { 6, 0 }, { 3, 5 }, { 3, -5 }, { 9, 0 } }
	local placed: { Vector3 } = {}
	for i, spec in CRATER_PROPS do
		local r = Scenery.radius(spec.kind) * spec.s
		local outward = Vector3.new(spec.u, 0, spec.v).Unit
		local along = Vector3.new(-outward.Z, 0, outward.X)
		for _, n in NUDGES do
			local cu, cv = spec.u + outward.X * n[1] + along.X * n[2], spec.v + outward.Z * n[1] + along.Z * n[2]
			local q = W(CFrame.new(at(cu, cv))).Position
			local ok = (q - p).Magnitude + r <= S.RADIUS + 4 and not reserved(q, r)
			for _, d in stone do
				if ok and gap(q, d) < r + 1 then
					ok = false
				end
			end
			for _, o in placed do
				if ok and Vector3.new(q.X - o.X, 0, q.Z - o.Z).Magnitude < r + 5 then
					ok = false
				end
			end
			if ok then
				local grown =
					Scenery.place(spec.kind, m, `{spec.kind}{i}`, q, rng:NextNumber() * math.pi * 2, spec.s, b, rng)
				if not reaches(grown) then
					table.insert(placed, q)
					break
				end
				grown:Destroy()
			end
		end
	end
	return S.RADIUS
end

-- Builds the landmark; returns its footprint radius.
function Landmarks.build(root: Model, b: Biome, pos: Vector3, rng: Random): number
	local m = Kit.model(root, "Landmark")
	local builder = BUILDERS[b.id]
	if builder then
		return builder(m, b, pos, rng)
	end
	return 30
end

return Landmarks
