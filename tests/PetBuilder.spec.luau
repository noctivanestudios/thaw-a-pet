--!strict
-- CNT-01 phase 1: every catalogue species builds into its canonical part model within the pet
-- budget (GAME_SPEC §13: at most 40 parts), every recipe value (plan, ears, snout, tail, fx) has a
-- builder, the model contract holds (anchored, no collision or queries, bottom-centre pivot facing
-- -Z, eyes), sizes are sane per body plan and no two species of one plan come out alike.
-- Pet visual audit 2026-12-03: no part of any species or variant floats free of the body (true
-- shapes, 0.05 stud tolerance); all parts form one touching group grown from Body. Parts that float
-- on purpose (halos, dream bubbles) are allowed per species and part name with a reason
-- (FLOATING_OK; likeness re-check 2026-12-04).
-- Owner 2026-12-04 (cubes and rectangles, not ovals or balls): every part is a Block or Wedge with no
-- mesh, no two same-facing faces share a plane (z-fighting), every eye lies flat on a forward face
-- with nothing in front of it, and no two species share a part-size signature.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets"))
-- Every recipe this spec builds: the catalogue and (spec rev 159) the shelved species, whose models stay
-- in the repo for their return (Config/Pets.SHELVED), so a restored one needs no art fix
local RECIPES = table.clone(Pets.list)
table.move(Pets.shelved, 1, #Pets.shelved, #RECIPES + 1, RECIPES)
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))
local FiveStarForms = require(Shared:WaitForChild("PetParts"):WaitForChild("FiveStarForms"))
local PetSymmetry = require(script.Parent:WaitForChild("PetSymmetry"))
local Breath = require(script.Parent:WaitForChild("Breath")) :: any
local PetAnim = require(Shared:WaitForChild("Logic"):WaitForChild("PetAnim"))
local Archetypes = require(Shared:WaitForChild("Config"):WaitForChild("Archetypes"))

-- height / length / width at species scale 1, in studs: {min, max} per axis
local RANGES: { [string]: { h: { number }, l: { number }, w: { number } } } = {
	-- spec rev 84 (pet likeness): low-slung diggers and armoured quads (mole, armadillo, pangolin)
	-- stand lower than the old 2.2 floor on purpose
	quad = { h = { 1.8, 6.5 }, l = { 3.0, 7.5 }, w = { 1.3, 6.0 } },
	sitter = { h = { 2.6, 5.5 }, l = { 1.6, 5.0 }, w = { 1.4, 6.0 } },
	lizard = { h = { 0.8, 3.0 }, l = { 3.5, 8.0 }, w = { 1.3, 5.0 } },
	turtle = { h = { 1.1, 4.5 }, l = { 3.0, 5.5 }, w = { 2.3, 5.5 } },
	-- spec rev 84: the grub rests curled in a C (likeness re-check 2026-12-04; blind re-check 2: the C
	-- stands upright, facing forwards, the head on top)
	serpent = { h = { 1.0, 5.0 }, l = { 2.2, 9.0 }, w = { 1.0, 5.0 } },
	insect = { h = { 1.0, 3.5 }, l = { 2.5, 5.0 }, w = { 1.8, 6.0 } },
	bird = { h = { 1.8, 4.5 }, l = { 1.8, 5.0 }, w = { 1.2, 6.0 } },
	fish = { h = { 1.0, 3.5 }, l = { 2.0, 6.5 }, w = { 0.8, 3.5 } },
	whale = { h = { 1.4, 4.5 }, l = { 3.5, 8.0 }, w = { 2.0, 5.0 } },
	frog = { h = { 1.5, 3.5 }, l = { 1.8, 4.0 }, w = { 1.8, 4.0 } },
	owl = { h = { 2.8, 5.5 }, l = { 1.6, 4.0 }, w = { 1.8, 6.5 } },
	crab = { h = { 1.0, 3.6 }, l = { 1.8, 4.0 }, w = { 3.0, 5.5 } },
	seal = { h = { 1.8, 3.5 }, l = { 3.0, 6.0 }, w = { 1.6, 4.0 } },
	blob = { h = { 1.8, 3.5 }, l = { 1.8, 4.0 }, w = { 1.8, 4.0 } },
	-- spec rev 148 (BST-02): living objects (jar, crate, shrine) on stubby feet
	object = { h = { 1.8, 4.5 }, l = { 1.6, 4.0 }, w = { 1.6, 4.0 } },
	-- spec rev 148 (BST-04): upright golems, wide at the fists
	golem = { h = { 2.2, 6.0 }, l = { 1.2, 4.0 }, w = { 2.2, 5.0 } },
	penguin = { h = { 2.6, 4.0 }, l = { 1.4, 3.5 }, w = { 1.6, 3.5 } },
	star = { h = { 0.5, 2.0 }, l = { 3.0, 5.0 }, w = { 3.0, 5.0 } },
	jelly = { h = { 2.5, 4.0 }, l = { 1.8, 3.5 }, w = { 1.8, 3.5 } },
	seahorse = { h = { 2.8, 4.5 }, l = { 1.4, 3.5 }, w = { 0.8, 2.5 } },
	octopus = { h = { 2.5, 4.0 }, l = { 2.5, 5.0 }, w = { 2.5, 5.0 } },
	ray = { h = { 0.6, 2.0 }, l = { 3.0, 5.5 }, w = { 4.0, 6.5 } },
	bat = { h = { 2.6, 4.5 }, l = { 1.0, 3.0 }, w = { 3.5, 6.5 } },
	snail = { h = { 2.0, 3.8 }, l = { 2.5, 5.0 }, w = { 1.0, 2.5 } },
	hydra = { h = { 3.0, 5.0 }, l = { 3.0, 6.0 }, w = { 2.5, 6.0 } },
	wyvern = { h = { 3.5, 6.0 }, l = { 3.5, 7.0 }, w = { 2.0, 7.0 } },
	crane = { h = { 4.2, 6.0 }, l = { 2.5, 5.0 }, w = { 1.0, 3.5 } },
	-- spec rev 148 batch D (BST-05): a seed or a mushroom on root feet, a bloom on a stem; a wisp
	-- standing on its tail tip
	plant = { h = { 2.2, 5.5 }, l = { 1.4, 3.5 }, w = { 1.6, 4.0 } },
	heroine = { h = { 3.4, 4.1 }, l = { 1.3, 2.0 }, w = { 2.45, 3.7 } },
	spirit = { h = { 2.5, 4.5 }, l = { 1.2, 3.0 }, w = { 1.2, 3.0 } },
}

-- Authored wing spans must stay readable without changing every animal on the same body plan.
-- These ranges cover the resting tip-to-tip span at recipe scale one.
local WING_SPAN: { [string]: { number } } = {
	cinder_griffin = { 7.3, 7.5 },
	cloud_crane = { 7, 7.2 },
	sir_briar = { 4, 4.25 },
	ice_wyvern = { 6.75, 7 },
	obsidian_drake = { 5.75, 6 },
	spore_dragon = { 5.65, 5.9 },
	solar_phoenix = { 6.95, 7.15 },
	starlight_moth = { 5.9, 6.1 },
	moon_maid = { 4.45, 4.65 },
	cloud_courier = { 4.75, 4.95 },
	aurora_princess = { 4.25, 4.45 },
	astrolabe_crane = { 7.2, 7.4 },
	auric_scarab = { 6.8, 7 },
	moonveil_ray = { 6.8, 7 },
	seraph_owl = { 7.5, 7.7 },
	sphinx_cat = { 7.6, 7.8 },
	sundial_mantis = { 6.8, 7 },
	veiled_eye = { 7.8, 8 },
}

-- The lifted primary feathers and fairy wing tips overhang the original body plans.
local WING_HEIGHT: { [string]: { number } } = {
	solar_phoenix = { 4.65, 4.85 },
	moon_maid = { 4, 4.15 },
	cloud_courier = { 3.95, 4.15 },
	aurora_princess = { 4.25, 4.45 },
}
local WING_DEPTH: { [string]: { number } } = {
	sir_briar = { 2, 2.15 },
	moon_maid = { 2.05, 2.25 },
	cloud_courier = { 2.25, 2.45 },
	aurora_princess = { 2.05, 2.25 },
}

local function partsOf(model: Model): { BasePart }
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- a Wedge part's six corners in units of its half size
local WEDGE_CORNERS = {
	Vector3.new(-1, -1, -1),
	Vector3.new(1, -1, -1),
	Vector3.new(1, -1, 1),
	Vector3.new(-1, -1, 1),
	Vector3.new(-1, 1, 1),
	Vector3.new(1, 1, 1),
}

local function isWedge(part: BasePart): boolean
	return part:IsA("Part") and (part :: Part).Shape == Enum.PartType.Wedge
end

-- half-extent of a part along a unit axis, honouring the wedge shape
local function extent(part: BasePart, axis: Vector3): number
	local cf = part.CFrame
	local h = part.Size / 2
	if isWedge(part) then
		local l = cf:VectorToObjectSpace(axis)
		local hi, lo = -math.huge, math.huge
		for _, v in WEDGE_CORNERS do
			local s = (v * h):Dot(l)
			hi = math.max(hi, s)
			lo = math.min(lo, s)
		end
		return math.max(hi, -lo)
	end
	local ax, ay, az = cf.XVector:Dot(axis), cf.YVector:Dot(axis), cf.ZVector:Dot(axis)
	return math.abs(ax) * h.X + math.abs(ay) * h.Y + math.abs(az) * h.Z
end

-- bounds in the pivot's frame
local function boundsIn(model: Model, frame: CFrame): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, part in partsOf(model) do
		local rel = frame:ToObjectSpace(part.CFrame)
		local c = rel.Position
		local ext = Vector3.new(extent(part, frame.XVector), extent(part, frame.YVector), extent(part, frame.ZVector))
		lo = lo:Min(c - ext)
		hi = hi:Max(c + ext)
	end
	return lo, hi
end

local function pivotOf(model: Model): CFrame
	local pp = model.PrimaryPart :: BasePart
	return pp.CFrame * pp.PivotOffset
end

local function structure(model: Model): string
	local names = {}
	for _, part in partsOf(model) do
		table.insert(names, (string.gsub(part.Name, "%d+$", "")))
	end
	table.sort(names)
	return table.concat(names, ",")
end

local function contains(list: { string }, value: string): boolean
	return table.find(list, value) ~= nil
end

-- connectivity --------------------------------------------------------------------------------------

-- every part must be within this many studs (at the built scale) of the part chain grown from Body
local GAP_TOL = 0.05

-- Parts that float free of the body on purpose carry PetBuilder.DETACHED. A part may carry it only
-- when its species and part name (trailing digits dropped) are listed here, with the reason (owner
-- rule "every pet cute, never broken": nothing floating or detached unless it is the point).
-- `whole`: the listed parts must still touch one another as one piece (a halo's four bars are one
-- ring, not loose sticks). An entry that no longer matches a detached part is an error too.
type Floating = { why: string, whole: boolean? }
local FLOATING_OK: { [string]: { [string]: Floating } } = {
	halo_unicorn = { Halo = { why = "a halo hovers over the head, as halos do", whole = true } },
	-- seraph_owl is not listed: its halo floated close over the crown and still read as a loose
	-- tilted rod from the side (blind re-check 2, 2026-12-04); it now has no halo (likeness round 4)
	dream_tapir = { Bubble = { why = "dream bubbles drift up from the trunk tip one by one" } },
}

type Support = (Vector3) -> Vector3

-- support function (furthest point along a direction) of a part's true shape. Pets are built from
-- Blocks and Wedges only (the shape test below enforces it); any other shape fails loudly here
-- rather than being measured as its box.
local function supportOf(part: BasePart): Support
	local cf = part.CFrame
	local h = part.Size / 2
	local shape = if part:IsA("Part") then (part :: Part).Shape else nil
	if shape == Enum.PartType.Wedge then
		-- full bottom (-Y) and back (+Z) faces; the slope runs from the top back edge to the bottom
		-- front edge
		local verts = {}
		for _, v in WEDGE_CORNERS do
			table.insert(verts, cf * (v * h))
		end
		return function(d: Vector3): Vector3
			local best, at = -math.huge, verts[1]
			for _, v in verts do
				local s = v:Dot(d)
				if s > best then
					best, at = s, v
				end
			end
			return at
		end
	elseif shape ~= Enum.PartType.Block then
		error(`{part:GetFullName()} is not a Block or Wedge`)
	end
	return function(d: Vector3): Vector3
		local l = cf:VectorToObjectSpace(d)
		local sx = if l.X >= 0 then 1 else -1
		local sy = if l.Y >= 0 then 1 else -1
		local sz = if l.Z >= 0 then 1 else -1
		return cf * (h * Vector3.new(sx, sy, sz))
	end
end

-- GJK boolean test: do the convex shapes A and B intersect? (kevinmoran/GJK, simplex up to a
-- tetrahedron). The search direction is renormalised every step (Vector3 is float32). A run that
-- does not settle in 64 steps sits on the boundary and counts as touching.
local function intersects(sa: Support, sb: Support, start: Vector3): boolean
	local function S(d: Vector3): Vector3
		return sa(d) - sb(-d)
	end
	local dir = if start.Magnitude > 1e-6 then start.Unit else Vector3.xAxis
	local c = S(dir)
	if c.Magnitude < 1e-9 then
		return true
	end
	dir = -c.Unit
	local b = S(dir)
	if b:Dot(dir) < 0 then
		return false
	end
	local cb = c - b
	dir = cb:Cross(-b):Cross(cb)
	if dir.Magnitude < 1e-9 then
		dir = cb:Cross(Vector3.xAxis)
		if dir.Magnitude < 1e-9 then
			dir = cb:Cross(Vector3.zAxis)
		end
	end
	local a, d = Vector3.zero, Vector3.zero
	local dim = 2
	for _ = 1, 64 do
		if dir.Magnitude < 1e-9 then
			return true
		end
		dir = dir.Unit
		a = S(dir)
		if a:Dot(dir) < 0 then
			return false
		end
		dim += 1
		if dim == 3 then
			local n = (b - a):Cross(c - a)
			local ao = -a
			dim = 2
			if (b - a):Cross(n):Dot(ao) > 0 then
				c = a
				dir = (b - a):Cross(ao):Cross(b - a)
			elseif n:Cross(c - a):Dot(ao) > 0 then
				b = a
				dir = (c - a):Cross(ao):Cross(c - a)
			else
				dim = 3
				if n:Dot(ao) > 0 then
					d, c, b = c, b, a
					dir = n
				else
					d, b = b, a
					dir = -n
				end
			end
		else
			local abc = (b - a):Cross(c - a)
			local acd = (c - a):Cross(d - a)
			local adb = (d - a):Cross(b - a)
			local ao = -a
			dim = 3
			if abc:Dot(ao) > 0 then
				d, c, b = c, b, a
				dir = abc
			elseif acd:Dot(ao) > 0 then
				b = a
				dir = acd
			elseif adb:Dot(ao) > 0 then
				c, d, b = d, b, a
				dir = adb
			else
				return true
			end
		end
	end
	return true
end

type Reach = { parts: { BasePart }, near: (number, number) -> boolean }

-- the touch test over a list of parts: two parts touch when their true shapes are within GAP_TOL
local function reachOf(parts: { BasePart }): Reach
	local sup: { Support } = {}
	local lo: { Vector3 } = {}
	local hi: { Vector3 } = {}
	for i, part in parts do
		sup[i] = supportOf(part)
		local e = Vector3.new(extent(part, Vector3.xAxis), extent(part, Vector3.yAxis), extent(part, Vector3.zAxis))
		lo[i] = part.CFrame.Position - e
		hi[i] = part.CFrame.Position + e
	end
	local function near(i: number, j: number): boolean
		local gapLo = lo[j] - hi[i]
		local gapHi = lo[i] - hi[j]
		if math.max(gapLo.X, gapLo.Y, gapLo.Z, gapHi.X, gapHi.Y, gapHi.Z) > GAP_TOL then
			return false
		end
		local si, sj = sup[i], sup[j]
		local grown = function(dir: Vector3): Vector3
			return si(dir) + dir.Unit * GAP_TOL
		end
		return intersects(grown, sj, parts[i].CFrame.Position - parts[j].CFrame.Position)
	end
	return { parts = parts, near = near }
end

-- the indices reached from `root` through chains of touching parts (one connected group)
local function groupOf(r: Reach, root: number): { [number]: boolean }
	local seen: { [number]: boolean } = { [root] = true }
	local queue = { root }
	local at = 1
	while at <= #queue do
		local i = queue[at]
		at += 1
		for j = 1, #r.parts do
			if not seen[j] and r.near(i, j) then
				seen[j] = true
				table.insert(queue, j)
			end
		end
	end
	return seen
end

-- Connectivity of one built pet: every part not marked detached must belong to the one group of
-- touching parts grown from Body (so each touches or overlaps another and nothing hangs as a
-- separate island). Returns the names of the parts outside that group; the detached parts that
-- `allowed` (FLOATING_OK of the species) does not list; and the allowed `whole` names whose parts
-- fall apart into more than one piece.
local function floatingParts(model: Model, allowed: { [string]: Floating }?): ({ string }, { string }, { string })
	local ok = allowed or {}
	local parts: { BasePart } = {}
	local badDetached = {}
	local loose: { [string]: { BasePart } } = {}
	for _, part in partsOf(model) do
		if part:GetAttribute(PetBuilder.DETACHED) == true then
			local base = (string.gsub(part.Name, "%d+$", ""))
			if ok[base] then
				loose[base] = loose[base] or {}
				table.insert(loose[base], part)
			else
				table.insert(badDetached, part.Name)
			end
		else
			table.insert(parts, part)
		end
	end
	local root = 0
	for i, part in parts do
		if part.Name == "Body" then
			root = i
		end
	end
	if root == 0 then
		return { "(no Body)" }, badDetached, {}
	end
	local seen = groupOf(reachOf(parts), root)
	local out = {}
	for i, part in parts do
		if not seen[i] then
			table.insert(out, part.Name)
		end
	end
	table.sort(out)
	table.sort(badDetached)
	local broken = {}
	for name, list in loose do
		if ok[name].whole then
			local whole = groupOf(reachOf(list), 1)
			for i = 1, #list do
				if not whole[i] then
					table.insert(broken, name)
					break
				end
			end
		end
	end
	table.sort(broken)
	return out, badDetached, broken
end

-- faces and z-fighting ------------------------------------------------------------------------------

type Face = { n: Vector3, d: number, verts: { Vector3 } }

local V3 = Vector3.new
-- the real faces of a Block and a Wedge, corners in units of the half size
local BOX_FACES: { { Vector3 } } = {
	{ V3(1, -1, -1), V3(1, 1, -1), V3(1, 1, 1), V3(1, -1, 1) },
	{ V3(-1, -1, -1), V3(-1, 1, -1), V3(-1, 1, 1), V3(-1, -1, 1) },
	{ V3(-1, 1, -1), V3(1, 1, -1), V3(1, 1, 1), V3(-1, 1, 1) },
	{ V3(-1, -1, -1), V3(1, -1, -1), V3(1, -1, 1), V3(-1, -1, 1) },
	{ V3(-1, -1, 1), V3(1, -1, 1), V3(1, 1, 1), V3(-1, 1, 1) },
	{ V3(-1, -1, -1), V3(1, -1, -1), V3(1, 1, -1), V3(-1, 1, -1) },
}
local WEDGE_FACES: { { Vector3 } } = {
	{ V3(1, -1, -1), V3(1, -1, 1), V3(1, 1, 1) },
	{ V3(-1, -1, -1), V3(-1, -1, 1), V3(-1, 1, 1) },
	{ V3(-1, -1, -1), V3(1, -1, -1), V3(1, -1, 1), V3(-1, -1, 1) },
	{ V3(-1, -1, 1), V3(1, -1, 1), V3(1, 1, 1), V3(-1, 1, 1) },
	{ V3(-1, -1, -1), V3(1, -1, -1), V3(1, 1, 1), V3(-1, 1, 1) },
}
-- the centroid of a Wedge in units of its half size
local WEDGE_CENTROID = V3(0, -1 / 3, 1 / 3)

local function facesOf(part: BasePart): { Face }
	local cf, h = part.CFrame, part.Size / 2
	local wedge = isWedge(part)
	local inner = if wedge then cf * (WEDGE_CENTROID * h) else cf.Position
	local out = {}
	local list: { { Vector3 } } = if wedge then WEDGE_FACES else BOX_FACES
	for _, f in list do
		local verts = {}
		local mid = Vector3.zero
		for _, v in f do
			local w = cf * (v * h)
			table.insert(verts, w)
			mid += w
		end
		mid /= #verts
		local n = (verts[2] - verts[1]):Cross(verts[3] - verts[1]).Unit
		if n:Dot(mid - inner) < 0 then
			n = -n
		end
		table.insert(out, { n = n, d = n:Dot(mid), verts = verts })
	end
	return out
end

-- how deep two convex polygons lying in one plane (normal n) overlap: the smallest overlap of their
-- projections over the edge normals of both (<= 0 when they only share an edge or are apart)
local function overlapDepth(a: { Vector3 }, b: { Vector3 }, n: Vector3): number
	local best = math.huge
	for _, poly in { a, b } do
		for i = 1, #poly do
			local axis = n:Cross(poly[i % #poly + 1] - poly[i])
			if axis.Magnitude < 1e-9 then
				continue
			end
			axis = axis.Unit
			local lo1, hi1, lo2, hi2 = math.huge, -math.huge, math.huge, -math.huge
			for _, v in a do
				local x = v:Dot(axis)
				lo1, hi1 = math.min(lo1, x), math.max(hi1, x)
			end
			for _, v in b do
				local x = v:Dot(axis)
				lo2, hi2 = math.min(lo2, x), math.max(hi2, x)
			end
			best = math.min(best, math.min(hi1, hi2) - math.max(lo1, lo2))
		end
	end
	return best
end

-- same-facing faces closer than this (studs, at the built scale) z-fight where they overlap
local FLUSH_TOL = 0.02

-- two parts the renderer cannot tell apart where they overlap (mirrored twins meeting at the
-- middle): flicker between them cannot show
local function sameSurface(a: BasePart, b: BasePart): boolean
	local ca, cb = a.Color, b.Color
	return math.abs(ca.R - cb.R) + math.abs(ca.G - cb.G) + math.abs(ca.B - cb.B) < 1e-4
		and a.Material == b.Material
		and a.Transparency == b.Transparency
		and a.Reflectance == b.Reflectance
end

-- the pairs of parts with a same-facing face in (nearly) the same plane, overlapping by more than
-- 0.01 studs, that look different: the renderer flickers between them
local function zFights(model: Model): { string }
	local list = {}
	for _, part in partsOf(model) do
		table.insert(list, { part = part, faces = facesOf(part) })
	end
	local out = {}
	for i = 1, #list do
		for j = i + 1, #list do
			if sameSurface(list[i].part, list[j].part) then
				continue
			end
			local hit = false
			for _, fa in list[i].faces do
				for _, fb in list[j].faces do
					if
						fa.n:Dot(fb.n) > 0.9999
						and math.abs(fa.d - fb.d) < FLUSH_TOL
						and overlapDepth(fa.verts, fb.verts, fa.n) > 0.01
					then
						hit = true
						break
					end
				end
				if hit then
					break
				end
			end
			if hit then
				table.insert(out, `{list[i].part.Name}~{list[j].part.Name}`)
			end
		end
	end
	return out
end

-- eyes ---------------------------------------------------------------------------------------------

-- parts of an eye: never the face an eye sits on, and allowed in front of the eye's middle
local EYE_PARTS = { "Eye", "EyeShine", "Pupil", "EyeRim" }

local function isEyePart(part: BasePart): boolean
	return contains(EYE_PARTS, (string.gsub(part.Name, "%d+$", "")))
end

-- is the point inside the part's true shape (within `tol`)?
local function inside(part: BasePart, p: Vector3, tol: number): boolean
	local h = part.Size / 2
	local l = part.CFrame:PointToObjectSpace(p)
	if math.abs(l.X) > h.X + tol or math.abs(l.Y) > h.Y + tol or math.abs(l.Z) > h.Z + tol then
		return false
	end
	if isWedge(part) then
		-- the slope runs from the bottom front edge to the top back edge; the solid is behind it
		return l.Z / h.Z - l.Y / h.Y >= -tol
	end
	return true
end

-- what is wrong with the eyes of a model ("" when nothing): every eye lies flat on a face of a part
-- behind it, looks forwards and nothing covers its middle
-- Spec rev 145: a flying eye (recipe `p.eye`, PetParts/Plans flyingEye) is one big eye, so it has
-- exactly one, on the centre line; every other pet has at least two.
local function eyeProblems(model: Model, oneEye: boolean?): string
	local pivot = pivotOf(model)
	local parts = partsOf(model)
	local eyes = {}
	for _, part in parts do
		if string.match(part.Name, "^Eye%d*$") then
			table.insert(eyes, part)
		end
	end
	if oneEye then
		if #eyes ~= 1 then
			return `{#eyes} eyes (one big eye expected)`
		end
		if math.abs(pivot:PointToObjectSpace(eyes[1].CFrame.Position).X) > 0.01 then
			return "the one eye is off the centre line"
		end
	elseif #eyes < 2 then
		return `{#eyes} eyes`
	end
	for _, eye in eyes do
		local cf = eye.CFrame
		local look = cf.LookVector
		if look:Dot(pivot.LookVector) < 0.5 then
			return `{eye.Name} does not look forwards`
		end
		local behind = cf * Vector3.new(0, 0, eye.Size.Z / 2 + 0.04)
		local carrier: BasePart? = nil
		for _, part in parts do
			if not isEyePart(part) and inside(part, behind, 1e-3) then
				carrier = part
				break
			end
		end
		if not carrier then
			return `{eye.Name} has no face behind it`
		end
		local c = (carrier :: BasePart).CFrame
		local flat =
			math.max(math.abs(c.XVector:Dot(look)), math.abs(c.YVector:Dot(look)), math.abs(c.ZVector:Dot(look)))
		if flat < 0.98 then
			return `{eye.Name} does not lie flat on {(carrier :: BasePart).Name}`
		end
		-- the middle and four points 30% out towards the corners stay uncovered along the eye's line
		-- of sight, out past the whole pet: nothing on it and nothing floating in front of it (the
		-- shine and a pupil may stand in front)
		local w, hgt = eye.Size.X * 0.3, eye.Size.Y * 0.3
		local lo, hi = boundsIn(model, pivot)
		local reach = (hi - lo).Magnitude
		for _, at in
			{ Vector2.zero, Vector2.new(-w, -hgt), Vector2.new(w, -hgt), Vector2.new(-w, hgt), Vector2.new(w, hgt) }
		do
			local d = eye.Size.Z / 2 + 0.02
			while d <= reach do
				local front = cf * Vector3.new(at.X, at.Y, -d)
				for _, part in parts do
					if part ~= eye and inside(part, front, 0) then
						local base = (string.gsub(part.Name, "%d+$", ""))
						if base ~= "Pupil" and base ~= "EyeShine" then
							return `{part.Name} covers {eye.Name}`
						end
					end
				end
				d += 0.05
			end
		end
	end
	return ""
end

-- wings ---------------------------------------------------------------------------------------------

-- Owner report 2026-12-04 ("what's with the wings"): the Ice Wyvern's membrane plates were each
-- turned their own way, so they crossed and stacked at odd angles. Every wing is now flat and one
-- rig group a side (`Rig` = "WingL" / "WingR", pivot attribute `RigWingL` / `RigWingR`): its panels
-- lie edge to edge in one plane and its bones stand proud of them.

-- parts that carry or mark a wing's panels and may pass through them by design
local WING_BONES = {
	"WingArm",
	"WingFinger",
	"WingCovert",
	"WingVein",
	"WingClaw",
	"CapSpot",
	"WingEyeSpot",
	"WingStar",
	"WingLine",
}
-- two wing panels may touch but never overlap by more than this (studs, at the built scale)
local PANEL_TOL = 0.02
-- the torso parts a wing roots in
local TORSO = { "Body", "BodyCore", "Belly", "Thorax", "ThoraxCore" }

local function baseOf(part: BasePart): string
	return (string.gsub(part.Name, "%d+$", ""))
end

local function isWinged(sp: Pets.Species): boolean
	for _, fx in sp.fx do
		if string.sub(fx, 1, 6) == "wings_" or fx == "six_wings" then
			return true
		end
	end
	return sp.plan == "bat"
		or sp.plan == "bird"
		or sp.plan == "owl"
		or sp.plan == "crane"
		or (sp.plan == "insect" and (sp.p.wings ~= nil or sp.p.bee == true))
end

local function wingParts(model: Model, group: string): { BasePart }
	local out = {}
	for _, part in partsOf(model) do
		if part:GetAttribute(PetBuilder.RIG) == group then
			table.insert(out, part)
		end
	end
	return out
end

-- corners, face normals and edge directions of a part's true shape (Block or Wedge)
local function hullOf(part: BasePart): ({ Vector3 }, { Vector3 }, { Vector3 })
	local cf, h = part.CFrame, part.Size / 2
	local verts = {}
	local axes = { cf.XVector, cf.YVector, cf.ZVector }
	if isWedge(part) then
		for _, v in WEDGE_CORNERS do
			table.insert(verts, cf * (v * h))
		end
		-- the slope runs from the top back edge to the bottom front edge
		local along = (cf.YVector * h.Y + cf.ZVector * h.Z).Unit
		local normal = (cf.YVector * h.Z - cf.ZVector * h.Y).Unit
		return verts, { cf.XVector, cf.YVector, cf.ZVector, normal }, { cf.XVector, cf.YVector, cf.ZVector, along }
	end
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(verts, cf * (h * Vector3.new(sx, sy, sz)))
			end
		end
	end
	return verts, axes, axes
end

-- how deep two parts overlap (separating axis test over face normals and edge cross products); 0
-- when they only touch or are apart
local function penetration(a: BasePart, b: BasePart): number
	local va, na, ea = hullOf(a)
	local vb, nb, eb = hullOf(b)
	local axes = table.clone(na)
	for _, n in nb do
		table.insert(axes, n)
	end
	for _, x in ea do
		for _, y in eb do
			local c = x:Cross(y)
			if c.Magnitude > 1e-4 then
				table.insert(axes, c.Unit)
			end
		end
	end
	local best = math.huge
	for _, ax in axes do
		local loA, hiA, loB, hiB = math.huge, -math.huge, math.huge, -math.huge
		for _, v in va do
			local d = v:Dot(ax)
			loA, hiA = math.min(loA, d), math.max(hiA, d)
		end
		for _, v in vb do
			local d = v:Dot(ax)
			loB, hiB = math.min(loB, d), math.max(hiB, d)
		end
		local o = math.min(hiA - loB, hiB - loA)
		if o <= 0 then
			return 0
		end
		best = math.min(best, o)
	end
	return best
end

-- the wing panels (both wings) overlapping each other by more than PANEL_TOL
local function panelOverlaps(model: Model): { string }
	local panels = {}
	for _, group in { "WingL", "WingR" } do
		for _, part in wingParts(model, group) do
			if not contains(WING_BONES, baseOf(part)) then
				table.insert(panels, part)
			end
		end
	end
	local out = {}
	for i = 1, #panels do
		for j = i + 1, #panels do
			local d = penetration(panels[i], panels[j])
			if d > PANEL_TOL then
				table.insert(out, `{panels[i].Name}~{panels[j].Name} {string.format("%.3f", d)}`)
			end
		end
	end
	return out
end

-- "" when the left wing is the mirror image of the right: every left part has a right part of the
-- same name and size whose centre mirrors across the pivot's x = 0 and whose axes mirror (a wedge's
-- Y and Z with their sign, as it is not symmetric about them), within 0.01 studs
local function wingMirror(model: Model): string
	local pivot = pivotOf(model)
	local left, right = wingParts(model, "WingL"), wingParts(model, "WingR")
	if #left ~= #right then
		return `{#left} left wing parts, {#right} right`
	end
	local used: { [number]: boolean } = {}
	for _, l in left do
		local cl = pivot:ToObjectSpace(l.CFrame)
		local want = Vector3.new(-cl.X, cl.Y, cl.Z)
		local found = false
		for j, r in right do
			if used[j] or baseOf(r) ~= baseOf(l) or (r.Size - l.Size).Magnitude > 0.01 then
				continue
			end
			local cr = pivot:ToObjectSpace(r.CFrame)
			if (cr.Position - want).Magnitude > 0.01 then
				continue
			end
			local ok = true
			for i, ax in { cl.XVector, cl.YVector, cl.ZVector } do
				local m = Vector3.new(-ax.X, ax.Y, ax.Z)
				local other = ({ cr.XVector, cr.YVector, cr.ZVector })[i]
				local dot = m:Dot(other)
				if (isWedge(l) and i > 1 and dot < 0.9999) or math.abs(dot) < 0.9999 then
					ok = false
				end
			end
			if ok then
				used[j] = true
				found = true
				break
			end
		end
		if not found then
			return `{l.Name} has no mirror on the right`
		end
	end
	return ""
end

-- are two parts within GAP_TOL of each other (true shapes)?
local function touching(a: BasePart, b: BasePart): boolean
	local function box(p: BasePart): (Vector3, Vector3)
		local e = Vector3.new(extent(p, Vector3.xAxis), extent(p, Vector3.yAxis), extent(p, Vector3.zAxis))
		return p.CFrame.Position - e, p.CFrame.Position + e
	end
	local loA, hiA = box(a)
	local loB, hiB = box(b)
	local g1, g2 = loB - hiA, loA - hiB
	if math.max(g1.X, g1.Y, g1.Z, g2.X, g2.Y, g2.Z) > GAP_TOL then
		return false
	end
	local sa, sb = supportOf(a), supportOf(b)
	local grown = function(dir: Vector3): Vector3
		return sa(dir) + dir.Unit * GAP_TOL
	end
	return intersects(grown, sb, a.CFrame.Position - b.CFrame.Position)
end

-- the parts of wing `group` not hanging on the torso through the wing's own parts (each part must
-- touch the torso or a wing part that does)
local function looseWingParts(model: Model, group: string): { string }
	local parts = wingParts(model, group)
	local torso = {}
	for _, part in partsOf(model) do
		if contains(TORSO, baseOf(part)) and part:GetAttribute(PetBuilder.RIG) == nil then
			table.insert(torso, part)
		end
	end
	local seen: { [number]: boolean } = {}
	local queue = {}
	for i, part in parts do
		for _, body in torso do
			if touching(part, body) then
				seen[i] = true
				table.insert(queue, i)
				break
			end
		end
	end
	local at = 1
	while at <= #queue do
		local i = queue[at]
		at += 1
		for j, part in parts do
			if not seen[j] and touching(parts[i], part) then
				seen[j] = true
				table.insert(queue, j)
			end
		end
	end
	local out = {}
	for i, part in parts do
		if not seen[i] then
			table.insert(out, part.Name)
		end
	end
	return out
end

-- thin parts and what holds them on ---------------------------------------------------------------
-- (blind re-check 2, 2026-12-04: the owner rule "never broken" covers parts that only look stuck
-- on. A part hanging on thin parts alone, a lantern on a rod, is not checked here: eye stalks,
-- antenna tips, a crane's head on its neck and tufts on thin tails hang the same way on purpose.)

-- a part is thin when its smallest side is under this share of the model's height (a stalk, a rod,
-- a plate seen edge on)
local THIN = 0.08

local function isThin(part: BasePart, height: number): boolean
	local s = part.Size
	return math.min(s.X, s.Y, s.Z) < THIN * height
end

-- the parts of a model that are not marked detached, and the model's height
local function attachedParts(model: Model): ({ BasePart }, number)
	local parts = {}
	for _, part in partsOf(model) do
		if part:GetAttribute(PetBuilder.DETACHED) ~= true then
			table.insert(parts, part)
		end
	end
	local lo, hi = boundsIn(model, pivotOf(model))
	return parts, hi.Y - lo.Y
end

-- the corners of the region where part `a` meets part `b` grown by GAP_TOL: each point where three
-- of their face planes cross that lies inside both (none when they are apart)
local function contactCorners(a: BasePart, b: BasePart): { Vector3 }
	local planes: { { n: Vector3, d: number } } = {}
	for _, f in facesOf(a) do
		table.insert(planes, { n = f.n, d = f.d })
	end
	for _, f in facesOf(b) do
		table.insert(planes, { n = f.n, d = f.d + GAP_TOL })
	end
	local out = {}
	local m = #planes
	for i = 1, m - 2 do
		for j = i + 1, m - 1 do
			for k = j + 1, m do
				local n1, n2, n3 = planes[i].n, planes[j].n, planes[k].n
				local c23 = n2:Cross(n3)
				local det = n1:Dot(c23)
				if math.abs(det) > 1e-6 then
					local x = (c23 * planes[i].d + n3:Cross(n1) * planes[j].d + n1:Cross(n2) * planes[k].d) / det
					local within = true
					for _, p in planes do
						if p.n:Dot(x) > p.d + 1e-4 then
							within = false
							break
						end
					end
					if within then
						table.insert(out, x)
					end
				end
			end
		end
	end
	return out
end

-- the spread of a point cloud along its second principal axis (eigenvectors of its covariance by
-- Jacobi rotations): about the width of a contact patch, near zero for a line or a point
local function secondExtent(pts: { Vector3 }): number
	if #pts < 2 then
		return 0
	end
	local mean = Vector3.zero
	for _, p in pts do
		mean += p
	end
	mean /= #pts
	local c = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
	for _, p in pts do
		local d = { p.X - mean.X, p.Y - mean.Y, p.Z - mean.Z }
		for r = 1, 3 do
			for s = 1, 3 do
				c[r][s] += d[r] * d[s]
			end
		end
	end
	local v = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
	for _ = 1, 50 do
		local p, q = 1, 2
		if math.abs(c[1][3]) > math.abs(c[p][q]) then
			p, q = 1, 3
		end
		if math.abs(c[2][3]) > math.abs(c[p][q]) then
			p, q = 2, 3
		end
		if math.abs(c[p][q]) < 1e-12 then
			break
		end
		local theta = (c[q][q] - c[p][p]) / (2 * c[p][q])
		local tn = (if theta >= 0 then 1 else -1) / (math.abs(theta) + math.sqrt(theta * theta + 1))
		local cs = 1 / math.sqrt(tn * tn + 1)
		local sn = tn * cs
		for k = 1, 3 do
			local kp, kq = c[k][p], c[k][q]
			c[k][p], c[k][q] = cs * kp - sn * kq, sn * kp + cs * kq
		end
		for k = 1, 3 do
			local pk, qk = c[p][k], c[q][k]
			c[p][k], c[q][k] = cs * pk - sn * qk, sn * pk + cs * qk
		end
		for k = 1, 3 do
			local kp, kq = v[k][p], v[k][q]
			v[k][p], v[k][q] = cs * kp - sn * kq, sn * kp + cs * kq
		end
	end
	local order = { 1, 2, 3 }
	table.sort(order, function(a: number, b: number): boolean
		return c[a][a] > c[b][b]
	end)
	local axis = Vector3.new(v[1][order[2]], v[2][order[2]], v[3][order[2]])
	local lo, hi = math.huge, -math.huge
	for _, p in pts do
		local x = (p - mean):Dot(axis)
		lo, hi = math.min(lo, x), math.max(hi, x)
	end
	return hi - lo
end

-- The thin parts whose every contact is an edge or a point, not a face: where each meets another
-- part (the other part grown by GAP_TOL) is narrower across than half the thin part's smallest
-- side, so it looks stuck on by a corner (a fin or a bar touching only along one edge)
local function heldByEdge(model: Model): { string }
	local parts, height = attachedParts(model)
	local r = reachOf(parts)
	local out = {}
	for i, part in parts do
		if isThin(part, height) then
			local best, touched = 0, false
			for j, other in parts do
				if j ~= i and r.near(i, j) then
					local pts = contactCorners(part, other)
					if #pts >= 2 then
						touched = true
						best = math.max(best, secondExtent(pts))
					end
				end
			end
			local s = part.Size
			if touched and best < 0.5 * math.min(s.X, s.Y, s.Z) then
				table.insert(out, `{part.Name} {string.format("%.3f", best)}`)
			end
		end
	end
	table.sort(out)
	return out
end

return function(runner: any)
	-- each test starts with a breath, and the long loops take one too (tests/Breath)
	local t = Breath.tests(runner)
	t.test("EVO-01 final anatomy keeps every part attached, clear of the eyes and free of seams", function()
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			local m = PetBuilder.build(sp.id, "normal", { stars = 5, sparkle = false })
			local function check(label: string, errors: { string })
				if #errors > 0 then
					table.insert(bad, `{sp.id} {label} {table.concat(errors, ",")}`)
				end
			end
			local floating, detached, broken = floatingParts(m, FLOATING_OK[sp.id])
			check("floating", floating)
			check("detached", detached)
			check("broken", broken)
			check("seams", zFights(m))
			check("edge", heldByEdge(m))
			local eyes = eyeProblems(m, sp.p.eye == true)
			if eyes ~= "" then
				table.insert(bad, `{sp.id} eyes {eyes}`)
			end
			-- A hand-made form (PetParts/FiveStarForms) places, layers and mirrors its new detail as its
			-- reviewed Blender scene does (one-sided sprouts, layered feathers; art review in
			-- Archive/2026-12-14/Art/evo213/final-validation). The wing-panel and symmetry rules hold for
			-- the parts it keeps from the base form.
			local ruled = m
			local form = FiveStarForms.get(sp.id)
			if form then
				ruled = m:Clone()
				for _, spec in form.parts do
					local part = if spec.inherited then nil else ruled:FindFirstChild(spec.name)
					if part then
						part:Destroy()
					end
				end
			end
			if isWinged(sp) then
				check("wings", panelOverlaps(ruled))
				for _, group in { "WingL", "WingR" } do
					check(group, looseWingParts(m, group))
				end
			end
			local misses = PetSymmetry.check(ruled, PetBuilder.speciesScale(sp.id))
			if #misses > 0 then
				table.insert(bad, `{sp.id} {PetSymmetry.describe(misses)}`)
			end
			if ruled ~= m then
				ruled:Destroy()
			end
			m:Destroy()
		end
		t.expect(table.concat(bad, "\n")).toBe("")
	end)
	t.test("every catalogue and shelved species builds within 40 parts", function()
		local counts = {}
		local over = {}
		for _, sp in RECIPES do
			Breath.take()
			local ok, res = pcall(PetBuilder.build, sp.id)
			if not ok then
				error(`{sp.id} failed: {res}`)
			end
			local model = res :: Model
			local n = #partsOf(model)
			table.insert(counts, n)
			if n > PetBuilder.MAX_PARTS then
				table.insert(over, `{sp.id}={n}`)
			end
			model:Destroy()
		end
		t.expect(#counts).toBe(#Pets.NUMBERED + #Pets.shelved) -- every recipe (rev 159: 151 + the shelved 1)
		t.expect(table.concat(over, " ")).toBe("")
		table.sort(counts)
		print(`PetBuilder parts: min {counts[1]} median {counts[math.ceil(#counts / 2)]} max {counts[#counts]}`)
	end)

	t.test("every variant builds for every species within budget", function()
		for _, sp in RECIPES do
			Breath.take()
			for _, v in PetBuilder.VARIANTS do
				local model = PetBuilder.build(sp.id, v)
				if #partsOf(model) > PetBuilder.MAX_PARTS then
					error(`{sp.id}/{v} over budget`)
				end
				model:Destroy()
			end
		end
	end)

	t.test("pets are cubes and rectangles: Block and Wedge parts only, no meshes", function()
		-- owner 2026-12-04: no ovals or balls (no SpecialMesh, Ball or Cylinder), every species and variant
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			for _, v in PetBuilder.VARIANTS do
				local model = PetBuilder.build(sp.id, v, { sparkle = false })
				for _, d in model:GetDescendants() do
					if d:IsA("DataModelMesh") then
						table.insert(bad, `{sp.id}/{v}.{d.Parent and d.Parent.Name}: {d.ClassName}`)
					elseif d:IsA("BasePart") then
						local shape = if d:IsA("Part") then (d :: Part).Shape else nil
						if shape ~= Enum.PartType.Block and shape ~= Enum.PartType.Wedge then
							table.insert(bad, `{sp.id}/{v}.{d.Name}: {d.ClassName} {tostring(shape)}`)
						end
					end
				end
				model:Destroy()
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("no two same-facing faces share a plane (no z-fighting)", function()
		-- variants only recolour, so the normal build carries every species' geometry
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id)
			local found = zFights(model)
			if #found > 0 then
				table.insert(bad, `{sp.id}: {table.concat(found, ",")}`)
			end
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("the z-fight check finds coplanar overlapping faces and only those", function()
		local model = Instance.new("Model")
		local function part(name: string, cf: CFrame, size: Vector3, wedge: boolean?): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = if wedge then Enum.PartType.Wedge else Enum.PartType.Block
			p.Size = size
			p.CFrame = cf
			p.Color = Color3.new(0.5, 0.5, 0.5)
			p.Parent = model
			return p
		end
		part("Body", CFrame.identity, Vector3.new(2, 2, 2))
		-- top face level with Body's, another colour
		part("Lid", CFrame.new(0, 0.9, 0), Vector3.new(1, 0.2, 1)).Color = Color3.new(1, 0, 0)
		-- mirrored twins meeting at the middle, painted alike: nothing can flicker
		part("Pad", CFrame.new(-0.3, 0, -1.05), Vector3.new(1, 1, 0.1))
		part("Pad", CFrame.new(0.3, 0, -1.05), Vector3.new(1, 1, 0.1))
		part("Step", CFrame.new(0, -0.9, 0), Vector3.new(1, 0.25, 1)) -- bottom face 0.025 below
		part("Side", CFrame.new(1.5, 0, 0), Vector3.new(1, 2, 2)) -- shares a face, facing away
		part("Ramp", CFrame.new(0, 0.5, -1.5), Vector3.new(1, 1, 1), true) -- slope in the open
		t.expect(table.concat(zFights(model), ",")).toBe("Body~Lid")
		model:Destroy()
	end)

	t.test(
		"the connectivity check measures true shapes (gaps over 0.05 only), finds islands, unlisted and broken floaters",
		function()
			local model = Instance.new("Model")
			local function part(name: string, cf: CFrame, size: Vector3, wedge: boolean?): BasePart
				local p = Instance.new("Part")
				p.Name = name
				p.Anchored = true
				p.Shape = if wedge then Enum.PartType.Wedge else Enum.PartType.Block
				p.Size = size
				p.CFrame = cf
				p.Parent = model
				return p
			end
			local one = Vector3.new(1, 1, 1)
			part("Body", CFrame.identity, Vector3.new(2, 2, 2))
			part("A", CFrame.new(1.6, 0, 0), one) -- 0.10 gap
			part("B", CFrame.new(0, 1.53, 0), one) -- 0.03 gap: touching
			-- a wedge whose box touches the body's bottom back edge with its empty corner: 0.71 off
			part("C", CFrame.new(0, -1.5, 1.5), one, true)
			-- the same wedge in front of the body touches it with its top back edge
			part("W", CFrame.new(0, -1.5, -1.5), one, true)
			-- a small cube turned 45 degrees off the top right edge: boxes overlap, true gap 0.15
			part("D", CFrame.new(1.25, 1.25, 0) * CFrame.Angles(0, 0, math.rad(45)), Vector3.new(0.4, 0.4, 0.4))
			part("E", CFrame.new(0, -1.2, 0), Vector3.new(1, 0.5, 1)) -- overlaps
			part("F", CFrame.new(0, -1.62, 0), Vector3.new(0.3, 0.3, 0.3)) -- 0.02 under E only
			-- a halo of two touching bars, allowed for this pet by name
			local allow: { [string]: Floating } = { Halo = { why = "test", whole = true } }
			local halo = part("Halo", CFrame.new(0, 5, 0), Vector3.new(1, 0.2, 0.2))
			local halo2 = part("Halo2", CFrame.new(0.5, 5, 0.5), Vector3.new(0.2, 0.2, 1))
			halo:SetAttribute(PetBuilder.DETACHED, true)
			halo2:SetAttribute(PetBuilder.DETACHED, true)
			local floating, badDetached, broken = floatingParts(model, allow)
			t.expect(table.concat(floating, ",")).toBe("A,C,D")
			t.expect(#badDetached).toBe(0)
			t.expect(#broken).toBe(0)
			-- the same halo on a pet that does not list it, and a detached part under another name
			local _, notListed = floatingParts(model)
			t.expect(table.concat(notListed, ",")).toBe("Halo,Halo2")
			local stray = part("Leg", CFrame.new(0, 7, 0), Vector3.new(0.5, 0.5, 0.5))
			stray:SetAttribute(PetBuilder.DETACHED, true)
			local _, wrong = floatingParts(model, allow)
			t.expect(table.concat(wrong, ",")).toBe("Leg")
			-- a halo bar knocked loose from the ring
			halo2.CFrame = CFrame.new(3, 5, 0.5)
			local _, _, split = floatingParts(model, allow)
			t.expect(table.concat(split, ",")).toBe("Halo")
			-- a second island: two parts touching each other but not the body
			part("IslandA", CFrame.new(0, -4, 0), Vector3.new(0.6, 0.6, 0.6))
			part("IslandB", CFrame.new(0, -4.55, 0), Vector3.new(0.6, 0.6, 0.6))
			local islands = floatingParts(model, allow)
			t.expect(table.concat(islands, ",")).toBe("A,C,D,IslandA,IslandB")
			model:Destroy()
		end
	)

	t.test("every part of every species and variant touches the body (no floating parts)", function()
		-- a part counts as attached when it is within 0.05 studs of a part already attached, starting
		-- from Body, so every part touches or overlaps another and all of them form one group; only
		-- the parts FLOATING_OK lists for the species may float (marked PetBuilder.DETACHED)
		local bad = {}
		local used: { [string]: boolean } = {}
		for _, sp in RECIPES do
			Breath.take()
			for _, v in PetBuilder.VARIANTS do
				local model = PetBuilder.build(sp.id, v, { sparkle = false })
				local floating, badDetached, broken = floatingParts(model, FLOATING_OK[sp.id])
				if #floating > 0 then
					table.insert(bad, `{sp.id}/{v}: {table.concat(floating, ",")}`)
				end
				if #badDetached > 0 then
					table.insert(bad, `{sp.id}/{v}: marked detached {table.concat(badDetached, ",")}`)
				end
				if #broken > 0 then
					table.insert(bad, `{sp.id}/{v}: {table.concat(broken, ",")} falls apart`)
				end
				for _, part in partsOf(model) do
					if part:GetAttribute(PetBuilder.DETACHED) == true then
						used[`{sp.id}.{string.gsub(part.Name, "%d+$", "")}`] = true
					end
				end
				model:Destroy()
			end
		end
		-- no stale entries: every allowed name still floats on its species
		for id, names in FLOATING_OK do
			for name, entry in names do
				t.expect(#entry.why > 0).toBe(true)
				if not used[`{id}.{name}`] then
					table.insert(bad, `FLOATING_OK {id}.{name} matches no detached part`)
				end
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("no thin part is stuck on by an edge or a corner alone", function()
		-- variants only repaint, so the default build of each species stands for all of them
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id, nil, { sparkle = false })
			local edged = heldByEdge(model)
			if #edged > 0 then
				table.insert(bad, `{sp.id}: {table.concat(edged, ",")}`)
			end
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("the edge check catches a fin on its edge and passes a sunk or lying one", function()
		local function part(model: Model, name: string, cf: CFrame, size: Vector3): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CFrame = cf
			p.Size = size
			p.Parent = model
			return p
		end
		-- a body 4 tall (thin is under 0.32 there) and a fin 0.3 thick
		local function body(): Model
			local model = Instance.new("Model")
			model.PrimaryPart = part(model, "Body", CFrame.new(0, 2, 0), Vector3.new(4, 4, 4))
			return model
		end
		local size = Vector3.new(1.4, 0.3, 1)
		local tilt = CFrame.Angles(0, 0, math.rad(45))
		-- the fin's lowest edge, tilted 45 degrees, just meets the top
		local lift = 0.7 * math.sin(math.rad(45)) + 0.15 * math.cos(math.rad(45))
		local m = body()
		part(m, "Fin", CFrame.new(0, 4 + lift, 0) * tilt, size)
		t.expect(#heldByEdge(m)).toBe(1)
		m:Destroy()
		-- the same fin sunk into the top
		m = body()
		part(m, "Fin", CFrame.new(0, 4 + lift - 0.3, 0) * tilt, size)
		t.expect(table.concat(heldByEdge(m), ",")).toBe("")
		m:Destroy()
		-- lying flat on the top
		m = body()
		part(m, "Fin", CFrame.new(0, 4.15, 0), size)
		t.expect(table.concat(heldByEdge(m), ",")).toBe("")
		m:Destroy()
	end)

	t.test("every recipe value in the catalogue has a builder", function()
		local missing = {}
		for _, sp in RECIPES do
			Breath.take()
			if not contains(PetBuilder.PLANS, sp.plan) then
				table.insert(missing, `{sp.id}: plan {sp.plan}`)
			end
			for _, fx in sp.fx do
				if not contains(PetBuilder.FX, fx) then
					table.insert(missing, `{sp.id}: fx {fx}`)
				end
			end
			local p = sp.p
			if p.ears ~= nil and not contains(PetBuilder.EARS, p.ears) then
				table.insert(missing, `{sp.id}: ears {p.ears}`)
			end
			if p.snout ~= nil and not contains(PetBuilder.SNOUTS, p.snout) then
				table.insert(missing, `{sp.id}: snout {p.snout}`)
			end
			if p.tail ~= nil and not contains(PetBuilder.TAILS, p.tail) then
				table.insert(missing, `{sp.id}: tail {p.tail}`)
			end
		end
		t.expect(table.concat(missing, "; ")).toBe("")
		-- rev 148 (BST-00-AC5): no plan count pin; every plan has an animation family and a default
		-- archetype, and so do the four new plans before their modules fill (object, golem, plant, spirit)
		local plans = table.clone(PetBuilder.PLANS)
		for _, id in { "object", "golem", "plant", "spirit" } do
			if not contains(plans, id) then
				table.insert(plans, id)
			end
		end
		local orphans = {}
		for _, plan in plans do
			if PetAnim.PLAN_FAMILY[plan] == nil or Archetypes.BY_PLAN[plan] == nil then
				table.insert(orphans, plan)
			end
		end
		t.expect(table.concat(orphans, ",")).toBe("")
		t.expect(#PetBuilder.PLANS >= 25).toBe(true)
	end)

	t.test("every fx id adds visible parts", function()
		-- building a species with and without one fx must differ in parts, or the fx changes the eyes
		local seen: { [string]: boolean } = {}
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			for _, fx in sp.fx do
				if seen[fx] then
					continue
				end
				seen[fx] = true
				local with = PetBuilder.build(sp.id)
				local copy = table.clone(sp)
				copy.fx = {}
				for _, other in sp.fx do
					if other ~= fx then
						table.insert(copy.fx, other)
					end
				end
				local plain = PetBuilder.buildSpecies(copy)
				local a, b = structure(with), structure(plain)
				local eyeA = (with:FindFirstChild("Eye") :: BasePart).Color
				local eyeB = (plain:FindFirstChild("Eye") :: BasePart).Color
				if a == b and eyeA == eyeB then
					table.insert(bad, fx)
				end
				with:Destroy()
				plain:Destroy()
			end
		end
		t.expect(table.concat(bad, " ")).toBe("")
	end)

	t.test("model contract: anchored, no collision or queries, pivot at bottom centre facing -Z", function()
		local target = CFrame.new(10, 5, -20) * CFrame.Angles(0, math.rad(30), 0)
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id, nil, { cframe = target })
			local pp = model.PrimaryPart
			if not pp or pp.Name ~= "Body" then
				error(`{sp.id}: PrimaryPart must be Body`)
			end
			for _, part in partsOf(model) do
				if not part.Anchored or part.CanCollide or part.CanQuery or part.CanTouch then
					error(`{sp.id}.{part.Name}: physics flags`)
				end
			end
			local pivot = pivotOf(model)
			if
				(pivot.Position - target.Position).Magnitude > 1e-3
				or pivot.LookVector:Dot(target.LookVector) < 0.999
			then
				error(`{sp.id}: pivot not at the requested CFrame`)
			end
			local lo, hi = boundsIn(model, pivot)
			if math.abs(lo.Y) > 0.02 then
				error(`{sp.id}: lowest point {lo.Y} not on the pivot`)
			end
			if math.abs(lo.X + hi.X) > 0.05 or math.abs(lo.Z + hi.Z) > 0.05 then
				error(`{sp.id}: pivot not centred ({lo} .. {hi})`)
			end
			model:Destroy()
		end
	end)

	t.test("every pet has two eyes lying flat on a forward face, uncovered", function()
		local bad = {}
		local oneEyed = 0
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id)
			if sp.p.eye then
				oneEyed += 1
			end
			local problem = eyeProblems(model, sp.p.eye == true)
			if problem ~= "" then
				table.insert(bad, `{sp.id}: {problem}`)
			end
			-- the first eye sits in the front half of the model
			local eye = model:FindFirstChild("Eye") :: BasePart
			local pivot = pivotOf(model)
			local lo, hi = boundsIn(model, pivot)
			local rel = pivot:PointToObjectSpace(eye.CFrame.Position)
			if rel.Z > (lo.Z + hi.Z) / 2 + 0.25 * (hi.Z - lo.Z) then
				table.insert(bad, `{sp.id}: eyes at the back`)
			end
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		t.expect(oneEyed).toBe(2) -- Glimmeye and the veiled eye
	end)

	t.test("the eye check finds eyes off the face, turned away or covered", function()
		local function pet(eyeAt: CFrame, cover: boolean?, float: boolean?): Model
			local model = Instance.new("Model")
			local function part(name: string, cf: CFrame, size: Vector3): BasePart
				local p = Instance.new("Part")
				p.Name = name
				p.Size = size
				p.CFrame = cf
				p.Parent = model
				return p
			end
			local body = part("Body", CFrame.new(0, 1, 0), Vector3.new(2, 2, 2))
			body.PivotOffset = CFrame.new(0, -1, 0)
			model.PrimaryPart = body
			part("Eye", CFrame.new(-0.5, 1.3, -1.02), Vector3.new(0.3, 0.4, 0.1))
			part("Eye", eyeAt, Vector3.new(0.3, 0.4, 0.1))
			if cover then
				part("Mask", CFrame.new(0.5, 1.3, -1.1), Vector3.new(0.6, 0.6, 0.1))
			end
			if float then
				-- floats free a stud in front of the eye, in its line of sight
				part("Bubble", CFrame.new(0.5, 1.25, -2.1), Vector3.new(0.4, 0.4, 0.4))
			end
			return model
		end
		local good = CFrame.new(0.5, 1.3, -1.02)
		t.expect(eyeProblems(pet(good))).toBe("")
		t.expect(eyeProblems(pet(CFrame.new(0.5, 1.3, -1.4)))).toBe("Eye has no face behind it")
		t.expect(eyeProblems(pet(good * CFrame.Angles(0, math.rad(120), 0)))).toBe("Eye does not look forwards")
		t.expect(eyeProblems(pet(good, true))).toBe("Mask covers Eye")
		t.expect(eyeProblems(pet(good, false, true))).toBe("Bubble covers Eye")
		-- rev 145: a one-eyed pet with two eyes fails
		t.expect(eyeProblems(pet(good), true)).toBe("2 eyes (one big eye expected)")
	end)

	-- Owner 2026-12-10 (the eyes did not read as one style): every eye drawn by Features.eyes is
	-- Features.EYE_BAND of its face high (the head, or the body on a plan without a Head part) unless
	-- the plan places it itself, it sits on a stalk or it is closed; it keeps its drawn shape (EYE_W
	-- wide for its height, 1.1 times that for a glow eye); its highlight and the eye itself lie inside
	-- what frames them. EYE_UNIT_OPEN lists the faces where Kit.snug finds no clear spot and the z-fight
	-- guard still grows the eye (none since the ironclad golem's eyes moved off its face plate's edges).
	local EYE_UNIT_OPEN: { [string]: string } = {}
	t.test("one eye style: eye height within the band, drawn shape, shine and eye inside the frame", function()
		local Features = require(Shared:WaitForChild("PetParts"):WaitForChild("Features")) :: any
		local band = Features.EYE_BAND
		local seen: any = nil
		local rawEyes = Features.eyes
		Features.eyes = function(ctx: any, A: any)
			rawEyes(ctx, A)
			seen = {
				eyes = table.clone(A.eyes),
				face = if ctx.model:FindFirstChild("Head") then A.headSize else A.bodySize,
				top = A.eyeMode == "top",
				own = A.eyeMode == "fixed"
					or ctx.flags.eyeStyle == "blind"
					or (tonumber(ctx.flags.eyeStalk) or 0) > 0
					or ctx.flags.eyeOwnSize == true,
				style = ctx.flags.eyeStyle,
			}
		end
		local bad = {}
		local ok, err = pcall(function()
			for _, sp in RECIPES do
				seen = nil
				local model = PetBuilder.build(sp.id)
				local k = PetBuilder.speciesScale(sp.id)
				local s = seen :: any
				for _, e in (if s then s.eyes else {}) do
					local part = e.part :: BasePart
					local h = part.Size.Y / k
					local faceH = if s.top then s.face.Z else s.face.Y
					if not s.own and (h < band[1] * faceH - 1e-3 or h > band[2] * faceH + 1e-3) then
						table.insert(bad, `{sp.id}: eye {string.format("%.2f", h / faceH)} of the face`)
					end
					if s.style == "blind" or EYE_UNIT_OPEN[sp.id] then
						continue
					end
					local wide = if s.style == "glow" then 1.1 * Features.EYE_W else Features.EYE_W
					if math.abs(part.Size.X / part.Size.Y - wide) > 1e-3 then
						table.insert(
							bad,
							`{sp.id}: {part.Name} is {string.format("%.2f", part.Size.X / part.Size.Y)} wide`
						)
					end
					for _, other in model:GetChildren() do
						if not other:IsA("BasePart") then
							continue
						end
						local base = string.gsub(other.Name, "%d+$", "")
						local rel = part.CFrame:PointToObjectSpace(other.CFrame.Position)
						if
							(base ~= "EyeShine" and base ~= "EyeRim")
							or math.abs(rel.X) + math.abs(rel.Y) > part.Size.Y
						then
							continue
						end
						if base == "EyeShine" then
							local inX = math.abs(rel.X) + other.Size.X / 2 <= part.Size.X / 2 + 1e-3
							local inY = math.abs(rel.Y) + other.Size.Y / 2 <= part.Size.Y / 2 + 1e-3
							if not (inX and inY) then
								table.insert(bad, `{sp.id}: {other.Name} out past {part.Name}`)
							end
						else
							local inX = math.abs(rel.X) + part.Size.X / 2 <= other.Size.X / 2 + 1e-3
							local inY = math.abs(rel.Y) + part.Size.Y / 2 <= other.Size.Y / 2 + 1e-3
							if not (inX and inY) then
								table.insert(bad, `{sp.id}: {part.Name} out past {other.Name}`)
							end
						end
					end
				end
				model:Destroy()
			end
		end)
		Features.eyes = rawEyes
		t.expect(ok and "" or tostring(err)).toBe("")
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	-- Codex blind eye review 2026-12-10: on these faces the eye (its frame where it has one) keeps a
	-- gap of face colour from the smile, the blush and the melon, seen from the front, and the frame
	-- is centred on the eye (an even border all round)
	local FACE_GAP = {
		"tidestar",
		"clockwork_centipede",
		"manta_glider",
		"lanternwhale",
		"shell_hermit",
		"will_o_wisp",
		"ironclad_golem",
		"beluga",
	}
	t.test("eye faces: a clear gap to the smile, blush and melon, even frames", function()
		local function baseName(part: BasePart): string
			return (string.gsub(part.Name, "%d+$", ""))
		end
		-- the box of `part` seen along the eye's look direction, in the eye's frame
		local function rect(frame: CFrame, part: BasePart): (number, number, number, number)
			local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local p = frame:PointToObjectSpace(part.CFrame * (part.Size / 2 * Vector3.new(sx, sy, sz)))
						x0, y0, x1, y1 = math.min(x0, p.X), math.min(y0, p.Y), math.max(x1, p.X), math.max(y1, p.Y)
					end
				end
			end
			return x0, y0, x1, y1
		end
		local bad = {}
		for _, id in FACE_GAP do
			local model = PetBuilder.build(id)
			local k = PetBuilder.speciesScale(id)
			local parts = partsOf(model)
			for _, eye in parts do
				if baseName(eye) ~= "Eye" then
					continue
				end
				local unit = eye
				for _, rim in parts do
					if
						baseName(rim) == "EyeRim"
						and (rim.CFrame.Position - eye.CFrame.Position).Magnitude < 0.5 * k
					then
						unit = rim
						local rel = eye.CFrame:PointToObjectSpace(rim.CFrame.Position)
						if math.abs(rel.X) > 0.002 * k or math.abs(rel.Y) > 0.002 * k then
							table.insert(bad, `{id}: {rim.Name} off centre`)
						end
					end
				end
				local ux0, uy0, ux1, uy1 = rect(eye.CFrame, unit)
				for _, other in parts do
					local b = baseName(other)
					if b ~= "Mouth" and b ~= "Blush" and b ~= "Melon" then
						continue
					end
					local x0, y0, x1, y1 = rect(eye.CFrame, other)
					local dx, dy = math.max(x0 - ux1, ux0 - x1), math.max(y0 - uy1, uy0 - y1)
					local gap = if dx > 0 and dy > 0 then math.sqrt(dx * dx + dy * dy) else math.max(dx, dy)
					if gap < 0.05 * k then
						table.insert(bad, `{id}: {unit.Name} {string.format("%.3f", gap / k)} from {other.Name}`)
					end
				end
			end
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("every species has its own part sizes (no two share a size signature)", function()
		-- the sorted part sizes at recipe scale 1: two species with the same list are one shape in two
		-- colours
		local seen: { [string]: string } = {}
		local twins = {}
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id, nil, { scale = 1 / PetBuilder.speciesScale(sp.id) })
			local sizes = {}
			for _, part in partsOf(model) do
				local v = part.Size
				table.insert(sizes, string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z))
			end
			table.sort(sizes)
			local sig = table.concat(sizes, " ")
			if seen[sig] then
				table.insert(twins, `{seen[sig]}~{sp.id}`)
			end
			seen[sig] = sp.id
			model:Destroy()
		end
		t.expect(table.concat(twins, " ")).toBe("")
	end)

	t.test("sizes are sane per body plan", function()
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id)
			local s = PetBuilder.speciesScale(sp.id)
			local lo, hi = boundsIn(model, pivotOf(model))
			local size = (hi - lo) / s
			local r = RANGES[sp.plan]
			local function check(axis: string, value: number, range: { number })
				if value < range[1] or value > range[2] then
					table.insert(bad, `{sp.id} {axis}={string.format("%.2f", value)}`)
				end
			end
			check("h", size.Y, WING_HEIGHT[sp.id] or r.h)
			check("l", size.Z, WING_DEPTH[sp.id] or r.l)
			check("w", size.X, WING_SPAN[sp.id] or r.w)
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("no two species of one plan share colours or structure", function()
		local byPlan: { [string]: { { id: string, colors: string, shape: string } } } = {}
		for _, sp in RECIPES do
			Breath.take()
			local model = PetBuilder.build(sp.id)
			local list = byPlan[sp.plan] or {}
			byPlan[sp.plan] = list
			table.insert(list, { id = sp.id, colors = table.concat(sp.c, ""), shape = structure(model) })
			model:Destroy()
		end
		local twins = {}
		for _, list in byPlan do
			for i = 1, #list do
				for j = i + 1, #list do
					if list[i].colors == list[j].colors or list[i].shape == list[j].shape then
						table.insert(twins, `{list[i].id}~{list[j].id}`)
					end
				end
			end
		end
		t.expect(table.concat(twins, " ")).toBe("")
	end)

	t.test("variants change the look; tint flattens it", function()
		local normal = PetBuilder.build("birch_fawn")
		local golden = PetBuilder.build("birch_fawn", "golden")
		local crystal = PetBuilder.build("birch_fawn", "crystal")
		local frost = PetBuilder.build("birch_fawn", "frost", { sparkle = false })
		local body = function(m: Model): BasePart
			return m:FindFirstChild("Body") :: BasePart
		end
		t.expect(body(golden).Color ~= body(normal).Color).toBe(true)
		t.expect(body(frost).Color ~= body(normal).Color).toBe(true)
		t.expect(body(crystal).Transparency > 0).toBe(true)
		t.expect(body(golden):FindFirstChild("VariantSparkle") ~= nil).toBe(true)
		t.expect(body(frost):FindFirstChild("VariantSparkle")).toBe(nil)
		t.expect(body(normal):FindFirstChild("VariantSparkle")).toBe(nil)
		-- eyes keep their colour on every variant
		t.expect((golden:FindFirstChild("Eye") :: BasePart).Color)
			.toBe((normal:FindFirstChild("Eye") :: BasePart).Color)
		local tint = Color3.fromRGB(28, 34, 48)
		local flat = PetBuilder.build("solar_phoenix", "golden", { tint = tint })
		for _, part in partsOf(flat) do
			t.expect(part.Color).toBe(tint)
			t.expect(part.Material).toBe(Enum.Material.SmoothPlastic)
		end
		for _, m in { normal, golden, crystal, frost, flat } do
			m:Destroy()
		end
	end)

	t.test("scale option scales the model; recipe scale applies", function()
		local a = PetBuilder.build("pinch_crab")
		local b = PetBuilder.build("pinch_crab", nil, { scale = 2 })
		local ha, hb = a:GetAttribute("Height") :: number, b:GetAttribute("Height") :: number
		t.expect(math.abs(hb / ha - 2) < 1e-3).toBe(true)
		local big = PetBuilder.build("templeback")
		local _, hi = boundsIn(big, pivotOf(big))
		t.expect(hi.Y > 3).toBe(true)
		for _, m in { a, b, big } do
			m:Destroy()
		end
	end)

	t.test("bad input errors", function()
		t.expect(function()
			PetBuilder.build("no_such_pet")
		end).toThrow()
		t.expect(function()
			PetBuilder.build("birch_fawn", "rainbow")
		end).toThrow()
	end)

	t.test("every winged species has a left and a right wing rig group pivoting at its shoulder", function()
		-- ANM-01 flaps each wing as one group about its pivot; the static pose is the built model
		local bad = {}
		local count = 0
		for _, sp in RECIPES do
			Breath.take()
			if not isWinged(sp) then
				continue
			end
			count += 1
			for _, k in { 1, 2.6 } do
				local model = PetBuilder.build(sp.id, nil, { scale = k, sparkle = false })
				local scale = k * PetBuilder.speciesScale(sp.id)
				local pivot = pivotOf(model)
				-- the torso: the body and the thorax (a luna moth's wings seat on the thorax's back; 2026-12-09)
				local torso: { BasePart } = {}
				for _, part in partsOf(model) do
					if contains(TORSO, baseOf(part)) and part:GetAttribute(PetBuilder.RIG) == nil then
						table.insert(torso, part)
					end
				end
				local at: { [string]: Vector3 } = {}
				for _, group in { "WingL", "WingR" } do
					local p = model:GetAttribute(PetBuilder.RIG_PIVOT .. group)
					if typeof(p) ~= "Vector3" then
						table.insert(bad, `{sp.id}: no pivot {group}`)
						continue
					end
					at[group] = p
					if #wingParts(model, group) < 3 then
						table.insert(bad, `{sp.id}: {group} has {#wingParts(model, group)} parts`)
					end
					-- the shoulder lies in the torso, at most 0.12 studs (at scale 1) off a torso part's box
					local off = math.huge
					for _, part in torso do
						local rel = part.CFrame:PointToObjectSpace(pivot * p)
						local h = part.Size / 2
						local d = Vector3.new(
							math.max(math.abs(rel.X) - h.X, 0),
							math.max(math.abs(rel.Y) - h.Y, 0),
							math.max(math.abs(rel.Z) - h.Z, 0)
						)
						off = math.min(off, d.Magnitude)
					end
					if off > 0.12 * scale then
						table.insert(bad, `{sp.id}: {group} pivot {string.format("%.2f", off)} off the torso`)
					end
				end
				local l, r = at.WingL, at.WingR
				if l and r and (Vector3.new(-l.X, l.Y, l.Z) - r).Magnitude > 0.01 then
					table.insert(bad, `{sp.id}: pivots not mirrored`)
				end
				model:Destroy()
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- 16 winged species in the catalogue (2026-12-04); beetle wing cases are the body
		t.expect(count >= 16).toBe(true)
	end)

	t.test("wings are flat and clean: panels never overlap, the wings mirror, every part hangs on", function()
		local bad = {}
		for _, sp in RECIPES do
			Breath.take()
			if not isWinged(sp) then
				continue
			end
			local model = PetBuilder.build(sp.id)
			local over = panelOverlaps(model)
			if #over > 0 then
				table.insert(bad, `{sp.id} overlap: {table.concat(over, ", ")}`)
			end
			local mirror = wingMirror(model)
			if mirror ~= "" then
				table.insert(bad, `{sp.id} mirror: {mirror}`)
			end
			for _, group in { "WingL", "WingR" } do
				local loose = looseWingParts(model, group)
				if #loose > 0 then
					table.insert(bad, `{sp.id} {group} loose: {table.concat(loose, ",")}`)
				end
			end
			-- the span stays inside the plan's width limit
			local s = PetBuilder.speciesScale(sp.id)
			local pivot = pivotOf(model)
			local reach = 0
			for _, group in { "WingL", "WingR" } do
				for _, part in wingParts(model, group) do
					local c = pivot:PointToObjectSpace(part.CFrame.Position)
					reach = math.max(reach, math.abs(c.X) + extent(part, pivot.XVector))
				end
			end
			local limit = (WING_SPAN[sp.id] or RANGES[sp.plan].w)[2] / 2
			if reach / s > limit then
				table.insert(bad, `{sp.id} span {string.format("%.2f", 2 * reach / s)} over {2 * limit}`)
			end
			model:Destroy()
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("a luna moth's wing is bent at its folds; the night moth's stays one plane", function()
		-- Studio QA 2026-12-09: the Starlight Moth's flat wing, edge on, read as a stick across its body.
		-- A panel's normal is its thinnest axis; the angle between two panels' planes in degrees.
		local function normal(part: BasePart): Vector3
			local s, cf = part.Size, part.CFrame
			if s.X <= s.Y and s.X <= s.Z then
				return cf.XVector
			elseif s.Y <= s.Z then
				return cf.YVector
			end
			return cf.ZVector
		end
		local function bend(model: Model, group: string, a: string, b: string): number
			local pa: BasePart?, pb: BasePart? = nil, nil
			for _, part in wingParts(model, group) do
				if part.Name == a or part.Name == a .. "2" then
					pa = part
				elseif part.Name == b or part.Name == b .. "2" then
					pb = part
				end
			end
			assert(pa and pb, `{group}: {a} or {b} missing`)
			local d = normal(pa :: BasePart):Dot(normal(pb :: BasePart))
			return math.deg(math.acos(math.clamp(math.abs(d), 0, 1)))
		end
		local luna = PetBuilder.build("starlight_moth")
		for _, group in { "WingL", "WingR" } do
			t.expect(math.abs(bend(luna, group, "Wing", "WingTip") - 25) < 0.5).toBe(true)
			t.expect(math.abs(bend(luna, group, "Wing", "WingLow") - 25) < 0.5).toBe(true)
			t.expect(bend(luna, group, "WingLow", "WingTail") < 0.5).toBe(true)
			t.expect(bend(luna, group, "WingLow", "WingLowTip") < 0.5).toBe(true)
		end
		luna:Destroy()
		local moth = PetBuilder.build("night_moth")
		for _, group in { "WingL", "WingR" } do
			t.expect(bend(moth, group, "Wing", "WingTip") < 0.5).toBe(true)
			t.expect(bend(moth, group, "Wing", "WingLow") < 0.5).toBe(true)
		end
		moth:Destroy()
	end)

	t.test("the wing checks catch crossing panels, a lopsided wing and a loose panel", function()
		local model = Instance.new("Model")
		local function part(name: string, group: string?, cf: CFrame, size: Vector3): BasePart
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.Size = size
			p.CFrame = cf
			if group then
				p:SetAttribute(PetBuilder.RIG, group)
			end
			p.Parent = model
			return p
		end
		local body = part("Body", nil, CFrame.new(0, 1, 0), Vector3.new(2, 2, 2))
		body.PivotOffset = CFrame.new(0, -1, 0)
		model.PrimaryPart = body
		-- a clean pair: two panels edge to edge in one plane, mirrored left and right
		local tip = body
		for _, s in { -1, 1 } do
			local g = if s < 0 then "WingL" else "WingR"
			part("WingSkin", g, CFrame.new(s * 1.5, 1.5, 0), Vector3.new(1, 1, 0.08))
			tip = part("WingSkin", g, CFrame.new(s * 2.5, 1.5, 0), Vector3.new(1, 1, 0.08))
		end
		t.expect(#panelOverlaps(model)).toBe(0)
		t.expect(wingMirror(model)).toBe("")
		t.expect(#looseWingParts(model, "WingR")).toBe(0)
		-- the old wyvern fault: a second plate turned its own way across the first
		local cross = part(
			"WingSkin",
			"WingR",
			CFrame.new(2.2, 1.6, 0) * CFrame.Angles(0, math.rad(35), 0),
			Vector3.new(1, 0.8, 0.1)
		)
		t.expect(#panelOverlaps(model) > 0).toBe(true)
		cross:Destroy()
		-- the right tip panel nudged 0.05 studs: the wings no longer mirror
		local nudge = tip
		nudge.CFrame += Vector3.new(0, 0.05, 0)
		t.expect(wingMirror(model) ~= "").toBe(true)
		nudge.CFrame -= Vector3.new(0, 0.05, 0)
		-- a panel floating 0.1 studs past the wing tip
		part("WingSkin", "WingR", CFrame.new(3.6, 1.5, 0), Vector3.new(1, 1, 0.08))
		t.expect(table.concat(looseWingParts(model, "WingR"), ",")).toBe("WingSkin")
		model:Destroy()
	end)

	t.test("every species is symmetric left to right, at scales 1 and 2.6 and in every variant", function()
		-- owner report 2026-12-04 (the hootlet's face plates, the beaver's feet): every part off the
		-- centre plane has a mirror twin (place, size, colour, material, turn); parts one-sided on
		-- purpose carry a OneSided reason from PetSymmetry.ONE_SIDED
		local bad = {}
		local function check(id: string, variant: string?, k: number)
			local model = PetBuilder.build(id, variant, { scale = k, sparkle = false })
			local misses = PetSymmetry.check(model, k * PetBuilder.speciesScale(id))
			if #misses > 0 then
				table.insert(bad, `{id}/{variant or "normal"}@{k}: {PetSymmetry.describe(misses)}`)
			end
			model:Destroy()
		end
		for _, sp in RECIPES do
			Breath.take()
			check(sp.id, nil, 2.6)
			for _, v in PetBuilder.VARIANTS do
				check(sp.id, v, 1)
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("the symmetry check catches a missing twin, a nudged twin, a wrong turn and a wrong paint", function()
		local model = Instance.new("Model")
		local function part(name: string, cf: CFrame, size: Vector3, wedge: boolean?): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = if wedge then Enum.PartType.Wedge else Enum.PartType.Block
			p.Size = size
			p.CFrame = cf
			p.Color = Color3.new(0.5, 0.5, 0.5)
			p.Parent = model
			return p
		end
		local body = part("Body", CFrame.new(0, 1, 0), Vector3.new(2, 2, 2))
		model.PrimaryPart = body
		body.PivotOffset = CFrame.new(0, -1, 0)
		part("Head", CFrame.new(0, 2.5, -0.5), Vector3.new(1.4, 1, 1))
		-- a mirrored pair of tilted wedges (a wedge mirrors about its own X only)
		local function mirrorOf(cf: CFrame): CFrame
			local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
		end
		local tilt = CFrame.Angles(math.rad(20), math.rad(30), math.rad(10))
		local wedge = part("Ear", CFrame.new(-0.5, 3.2, -0.4) * tilt, Vector3.new(0.3, 0.5, 0.4), true)
		local twin = part("Ear", mirrorOf(wedge.CFrame), Vector3.new(0.3, 0.5, 0.4), true)
		t.expect(#PetSymmetry.check(model, 1)).toBe(0)
		-- the twin nudged by the z-fight guard (0.045 studs)
		twin.CFrame += Vector3.new(0, 0.045, 0)
		t.expect(#PetSymmetry.check(model, 1)).toBe(2)
		-- the twin turned the same way as the left one, not mirrored
		twin.CFrame = CFrame.new(mirrorOf(wedge.CFrame).Position) * wedge.CFrame.Rotation
		t.expect(#PetSymmetry.check(model, 1)).toBe(2)
		twin.CFrame = mirrorOf(wedge.CFrame)
		-- the twin painted another colour
		twin.Color = Color3.new(1, 0, 0)
		t.expect(#PetSymmetry.check(model, 1)).toBe(2)
		twin.Color = wedge.Color
		t.expect(#PetSymmetry.check(model, 1)).toBe(0)
		-- a centre part turned off the centre plane
		local horn =
			part("Horn", CFrame.new(0, 3.2, -0.6) * CFrame.Angles(0, 0, math.rad(15)), Vector3.new(0.2, 0.6, 0.2))
		t.expect(PetSymmetry.describe(PetSymmetry.check(model, 1))).toBe("Horn (centre part not symmetric)")
		horn.CFrame = CFrame.new(0, 3.2, -0.6)
		-- a lone part: a bug unless marked one-sided with a known reason
		local spot = part("Spot", CFrame.new(0.7, 1.5, 0.5), Vector3.new(0.3, 0.1, 0.3))
		t.expect(PetSymmetry.describe(PetSymmetry.check(model, 1))).toBe("Spot (no mirrored partner)")
		spot:SetAttribute(PetSymmetry.ATTRIBUTE, "because")
		t.expect(PetSymmetry.describe(PetSymmetry.check(model, 1))).toBe('Spot (unknown OneSided "because")')
		spot:SetAttribute(PetSymmetry.ATTRIBUTE, "one_light")
		t.expect(#PetSymmetry.check(model, 1)).toBe(0)
		model:Destroy()
	end)
end
