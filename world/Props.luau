--!strict
-- Part-built prop library (GAME_SPEC §7, revision 2: "detail level of the reference genre").
-- Every prop is one Model whose pivot is the centre of its footprint on the ground (y = 0 local),
-- built from layered blocks with real materials so it reads at phone size: trees with layered
-- canopies, X-braced fences, lanterns, rocks, bushes, flowers, crates, barrels, benches, banners
-- and striped awnings. Deterministic: callers pass sizes, colours and yaw (no hidden randomness,
-- except where an explicit `rng` is passed).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local StepRows = require(ReplicatedStorage.Shared.Logic.StepRows)

local Props = {}

-- Icicle tips carry this tag: Warm Front's meltwater drips from them (WeatherController).
Props.ICICLE_TAG = "Icicle"

local M = Enum.Material

export type Style = {
	leaf: Color3?,
	leaf2: Color3?,
	trunk: Color3?,
	stone: Color3?,
	stoneMaterial: Enum.Material?,
	wood: Color3?,
	woodDark: Color3?,
	trim: Color3?,
	glow: Color3?,
}

Props.DEFAULT = {
	leaf = Color3.fromHex("#6FB24E"),
	leaf2 = Color3.fromHex("#8CC860"),
	trunk = Color3.fromHex("#7A5233"),
	stone = Color3.fromHex("#A9A49A"),
	stoneMaterial = M.Slate,
	wood = Color3.fromHex("#B07A4A"),
	woodDark = Color3.fromHex("#5C3D28"),
	trim = Color3.fromHex("#EADBC0"),
	glow = Color3.fromHex("#FFB45C"),
}

local function pick(style: Style?, key: string): any
	local s = style :: any
	if s and s[key] ~= nil then
		return s[key]
	end
	return (Props.DEFAULT :: any)[key]
end

-- Places a block whose bottom-centre sits at local (x, y, z) of `cf`, turned by `turn` around Y.
local function block(
	m: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	x: number,
	y: number,
	z: number,
	turn: number,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Kit.part(
		m,
		name,
		size,
		cf * CFrame.new(x, y + size.Y / 2, z) * CFrame.Angles(0, turn, 0),
		color,
		{ material = material or M.SmoothPlastic }
	)
	return p
end
Props.block = block

-- Organic flat shapes (lakes, pools, shores): overlapping discs inside a w x d oval, so water never
-- reads as a rectangle. A disc at a point with oval "radius" s (0..1) gets at most (1 - s) * the
-- short semi-axis, which keeps every disc inside the oval. A shore reuses the layout with `grow`.
export type Disc = { x: number, z: number, d: number }

function Props.discLayout(w: number, d: number, rng: Random): { Disc }
	local a, b = w / 2, d / 2
	local minR = math.min(a, b)
	local alongX = a >= b
	local function room(x: number, z: number): number
		local s = math.sqrt((x / a) ^ 2 + (z / b) ^ 2)
		return math.max(0, 1 - s) * minR
	end
	local discs: { Disc } = {}
	local cx, cz = (rng:NextNumber() - 0.5) * 0.08 * w, (rng:NextNumber() - 0.5) * 0.08 * d
	table.insert(discs, { x = cx, z = cz, d = 2 * room(cx, cz) * (0.9 + rng:NextNumber() * 0.1) })
	-- a new lobe must overlap a disc already placed by at least 1 stud; otherwise it slides towards
	-- the centre disc (and shrinks to the room there) until it does
	local function connect(x: number, z: number, r: number): (number, number, number)
		for _ = 1, 8 do
			for _, o in discs do
				if math.sqrt((x - o.x) ^ 2 + (z - o.z) ^ 2) < r + o.d / 2 - 1 then
					return x, z, r
				end
			end
			x, z = x + (cx - x) * 0.2, z + (cz - z) * 0.2
			r = math.max(r, room(x, z) * 0.9)
		end
		return x, z, r
	end
	-- lobes along the long axis (uneven reach on each side) and two bulges off it
	for _, t in { -0.7, -0.42, 0.4, 0.66 } do
		local tt = t + (rng:NextNumber() - 0.5) * 0.14
		local side = (rng:NextNumber() - 0.5) * 0.4
		local x = if alongX then tt * a else side * a
		local z = if alongX then side * b else tt * b
		local r = room(x, z) * (0.9 + rng:NextNumber() * 0.1)
		if r > 0.8 then
			x, z, r = connect(x, z, r)
			table.insert(discs, { x = x, z = z, d = 2 * r })
		end
	end
	for _ = 1, 2 do
		local ang = rng:NextNumber() * math.pi * 2
		local k = 0.35 + rng:NextNumber() * 0.2
		local x, z = math.cos(ang) * a * k, math.sin(ang) * b * k
		local r = room(x, z) * (0.85 + rng:NextNumber() * 0.15)
		if r > 0.8 then
			x, z, r = connect(x, z, r)
			table.insert(discs, { x = x, z = z, d = 2 * r })
		end
	end
	return discs
end

-- Overlapping flat parts z-fight (flicker as the camera moves, owner review 2026-12-03) unless their
-- tops are clearly apart: 0.002-0.01 studs was not enough at play distance. LAYER_STEP is the height
-- between two overlapping flat layers.
Props.LAYER_STEP = 0.04
-- Top of the lowest walk layer (paths, walks, plazas, gate floors stack up from here in LAYER_STEP
-- steps); ground patches and rings stay below it.
Props.WALK_TOP = 0.44

-- Height levels for flat discs that may overlap: each disc takes the lowest level (from `minLevel`)
-- that no disc it overlaps already holds (greedy colouring), so any two overlapping discs differ by
-- at least one level. Discs are {x, z, r}; returns one level per disc, 0-based.
-- Spec rev 153: under Kit.square the discs are built as squares (side 2r, turned with the layout's
-- frame), which overlap wherever their x and z spans both meet, so that is the test then.
function Props.levels(discs: { { x: number, z: number, r: number } }, minLevel: number?): { number }
	local out = {}
	for i, a in discs do
		local used: { [number]: boolean } = {}
		for j = 1, i - 1 do
			local b = discs[j]
			local meet = if Kit.square
				then math.abs(a.x - b.x) < a.r + b.r and math.abs(a.z - b.z) < a.r + b.r
				else math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) < a.r + b.r
			if meet then
				used[out[j]] = true
			end
		end
		local level = minLevel or 0
		while used[level] do
			level += 1
		end
		out[i] = level
	end
	return out
end

export type PatchRect = { x0: number, x1: number, z0: number, z1: number, tone: number }

-- The cells of one square patch (world/Biome's ground patches, the hub's snow shades) about `base` studs
-- across, from `seed`: rectangles in the patch's own
-- frame (x, z), each in one tone, that butt without overlapping; and the patch's reach (the radius of
-- the circle round its centre that holds it). Pure (its own Random), so the zone's streams do not move.
-- `thin` (Studio review 2026-12-09, V20) takes out tone strips one cell wide (see below); the Scar's and
-- the Heartwood's patches are built without it (their builders are other branches' work).
function Props.patchCells(base: number, seed: number, cell: number?, thin: boolean?): ({ PatchRect }, number)
	local rng = Random.new(seed)
	local cs = cell or math.clamp(base / 4.5, 1.5, 4.5) -- a cell's side (`cell`: the caller's)
	local want = math.max(5, math.floor(base * base * 0.45 / (cs * cs) + 0.5))
	-- grown from the middle: each step takes a free neighbour of the clump, weighted towards cells with
	-- more taken neighbours (compact, with ragged steps) and stretched along a random axis
	local stretch = 0.55 + rng:NextNumber() * 0.9 -- < 1: wider along x, > 1: deeper along z
	local cells: { [number]: number } = {} -- key -> tone (0 while untoned)
	local function key(i: number, j: number): number
		return (j + 64) * 128 + (i + 64)
	end
	local function at(k: number): (number, number)
		return k % 128 - 64, k // 128 - 64
	end
	local list: { number } = { key(0, 0) }
	cells[key(0, 0)] = 0
	local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	while #list < want do
		local cand: { { k: number, w: number } } = {}
		local total = 0
		for _, k in list do
			local i, j = at(k)
			for _, d in DIRS do
				local ni, nj = i + d[1], j + d[2]
				local nk = key(ni, nj)
				if cells[nk] == nil and math.abs(ni) < 60 and math.abs(nj) < 60 then
					local n = 0
					for _, e in DIRS do
						if cells[key(ni + e[1], nj + e[2])] ~= nil then
							n += 1
						end
					end
					local w = n * n * (if d[1] ~= 0 then 1 / stretch else stretch)
					table.insert(cand, { k = nk, w = w })
					total += w
				end
			end
		end
		local pickAt = rng:NextNumber() * total
		local chosen = cand[#cand].k
		for _, c in cand do
			pickAt -= c.w
			if pickAt <= 0 then
				chosen = c.k
				break
			end
		end
		if cells[chosen] == nil then
			cells[chosen] = 0
			table.insert(list, chosen)
		end
	end
	-- no holes: a free cell the outside cannot reach (4-neighbours) inside the clump's box is filled
	local i0, i1, j0, j1 = math.huge, -math.huge, math.huge, -math.huge
	for _, k in list do
		local i, j = at(k)
		i0, i1, j0, j1 = math.min(i0, i), math.max(i1, i), math.min(j0, j), math.max(j1, j)
	end
	local outside: { [number]: boolean } = {}
	local queue: { number } = {}
	for i = i0 - 1, i1 + 1 do
		for j = j0 - 1, j1 + 1 do
			if i == i0 - 1 or i == i1 + 1 or j == j0 - 1 or j == j1 + 1 then
				outside[key(i, j)] = true
				table.insert(queue, key(i, j))
			end
		end
	end
	local head = 1
	while head <= #queue do
		local k = queue[head]
		head += 1
		local i, j = at(k)
		for _, d in DIRS do
			local ni, nj = i + d[1], j + d[2]
			local nk = key(ni, nj)
			if ni >= i0 and ni <= i1 and nj >= j0 and nj <= j1 and not outside[nk] and cells[nk] == nil then
				outside[nk] = true
				table.insert(queue, nk)
			end
		end
	end
	for i = i0, i1 do
		for j = j0, j1 do
			local k = key(i, j)
			if cells[k] == nil and not outside[k] then
				cells[k] = 0
				table.insert(list, k)
			end
		end
	end
	-- tones: the patch's own (2, now and then lighter or darker) under one or two clumps of the others,
	-- each grown inside the patch from one of its cells
	local own = if rng:NextNumber() < 0.6 then 2 elseif rng:NextNumber() < 0.5 then 1 else 3
	for _, k in list do
		cells[k] = own
	end
	local others = if own == 2 then { 1, 3 } else { 2, if own == 1 then 3 else 1 }
	local spots = if #list >= 12 then 2 else 1
	for s = 1, spots do
		local tone = others[if spots == 1 then rng:NextInteger(1, 2) else s]
		local size = math.max(2, math.floor(#list * (0.12 + rng:NextNumber() * 0.16)))
		local grown = { list[rng:NextInteger(1, #list)] }
		cells[grown[1]] = tone
		for _ = 1, size * 6 do
			if #grown >= size then
				break
			end
			local from = grown[rng:NextInteger(1, #grown)]
			local i, j = at(from)
			local d = DIRS[rng:NextInteger(1, 4)]
			local nk = key(i + d[1], j + d[2])
			if cells[nk] == own then
				cells[nk] = tone
				table.insert(grown, nk)
			end
		end
	end
	-- no strips one cell wide (Studio review 2026-12-09, V20: a narrow band of another tone between two
	-- slabs read as a seam): a cell of the patch's own tone with one spot's cells on both sides (along x
	-- or z) takes that spot's tone, then every spot cell without a neighbour of its tone along x, or along
	-- z, goes back to the patch's own tone until none is left (no draws: the stream does not move)
	local function toneAt(i: number, j: number): number?
		return cells[key(i, j)]
	end
	local fill: { number } = if thin then list else {}
	for _, k in fill do
		local i, j = at(k)
		if cells[k] == own then
			local l, r, u, d = toneAt(i - 1, j), toneAt(i + 1, j), toneAt(i, j - 1), toneAt(i, j + 1)
			if l and l ~= own and l == r then
				cells[k] = l
			elseif u and u ~= own and u == d then
				cells[k] = u
			end
		end
	end
	local thinned = thin == true
	while thinned do
		thinned = false
		for _, k in list do
			local t = cells[k]
			if t ~= own then
				local i, j = at(k)
				if
					(toneAt(i - 1, j) ~= t and toneAt(i + 1, j) ~= t)
					or (toneAt(i, j - 1) ~= t and toneAt(i, j + 1) ~= t)
				then
					cells[k] = own
					thinned = true
				end
			end
		end
	end
	-- rectangles: runs along x per row (one tone), then a run grows down over the rows below while they
	-- hold the same run
	local done: { [number]: boolean } = {}
	local rects: { PatchRect } = {}
	local ci, cj = (i0 + i1) / 2, (j0 + j1) / 2
	local reach = 0
	for j = j0, j1 do
		local i = i0
		while i <= i1 do
			local k = key(i, j)
			local tone = cells[k]
			if tone and not done[k] then
				local e = i
				while e + 1 <= i1 and cells[key(e + 1, j)] == tone and not done[key(e + 1, j)] do
					e += 1
				end
				local f = j
				local grows = true
				while grows and f + 1 <= j1 do
					for x = i, e do
						local kk = key(x, f + 1)
						if cells[kk] ~= tone or done[kk] then
							grows = false
							break
						end
					end
					if grows then
						f += 1
					end
				end
				for x = i, e do
					for z = j, f do
						done[key(x, z)] = true
					end
				end
				local r = {
					x0 = (i - ci - 0.5) * cs,
					x1 = (e - ci + 0.5) * cs,
					z0 = (j - cj - 0.5) * cs,
					z1 = (f - cj + 0.5) * cs,
					tone = tone,
				}
				table.insert(rects, r)
				for _, cx in { r.x0, r.x1 } do
					for _, cz in { r.z0, r.z1 } do
						reach = math.max(reach, math.sqrt(cx * cx + cz * cz))
					end
				end
				i = e + 1
			else
				i += 1
			end
		end
	end
	return rects, reach
end

-- A flat right triangle (map-wide pass 2026-12-09: polygon floors without a round part): a WedgePart lying
-- flat with its right angle at `corner` (world; only its x and z count), one leg `la` long along the
-- horizontal unit vector `a`, the other `lb` long along `b` (horizontal, at right angles to `a`), its top
-- at world height `top`, `thick` thick. Built as the path's mitre joints are (world/Biome).
function Props.flatTriangle(
	parent: Instance,
	name: string,
	corner: Vector3,
	a: Vector3,
	la: number,
	b: Vector3,
	lb: number,
	top: number,
	thick: number,
	color: Color3,
	mat: Enum.Material
): WedgePart
	local y, z = a, -b
	local centre = Vector3.new(corner.X, top - thick / 2, corner.Z) + a * (la / 2) + b * (lb / 2)
	local w = Kit.wedge(parent, name, Vector3.new(thick, la, lb), CFrame.fromMatrix(centre, y:Cross(z), y, z), color)
	w.Material = mat
	return w
end

-- A flat regular octagon in the frame `cf` (yaw only; its flats face the frame's +-X and +-Z), inradius
-- `ri`, its top at local height `top`, `thick` thick: three butting blocks across the middle and a flat
-- right triangle in each corner (no round part, nothing overlaps). The first part keeps `name`.
function Props.octagon(
	parent: Instance,
	name: string,
	cf: CFrame,
	ri: number,
	top: number,
	thick: number,
	color: Color3,
	mat: Enum.Material
): { BasePart }
	local h = ri * math.tan(math.pi / 8) -- half a side
	local out: { BasePart } = {}
	table.insert(
		out,
		Kit.part(parent, name, Vector3.new(2 * ri, thick, 2 * h), cf * CFrame.new(0, top - thick / 2, 0), color, {
			material = mat,
		})
	)
	for k, sz in { -1, 1 } do
		table.insert(
			out,
			Kit.part(
				parent,
				`{name}Side{k}`,
				Vector3.new(2 * h, thick, ri - h),
				cf * CFrame.new(0, top - thick / 2, sz * (h + ri) / 2),
				color,
				{ material = mat }
			)
		)
	end
	local worldTop = (cf * CFrame.new(0, top, 0)).Position.Y
	for k, c in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		table.insert(
			out,
			Props.flatTriangle(
				parent,
				`{name}Corner{k}`,
				cf * Vector3.new(c[1] * h, 0, c[2] * h),
				cf:VectorToWorldSpace(Vector3.new(c[1], 0, 0)),
				ri - h,
				cf:VectorToWorldSpace(Vector3.new(0, 0, c[2])),
				ri - h,
				worldTop,
				thick,
				color,
				mat
			)
		)
	end
	return out
end

-- A mitred octagonal band in the frame `cf` (yaw only; its flats face the frame's +-X and +-Z, like
-- Props.octagon's), from inradius `ri` out to `ro`, its top at local height `top`, `thick` thick. Each
-- side is a block as long as the octagon's side on the inner edge and a flat right triangle at each end
-- out to the outer edge, whose long side lies on the corner's radial line, the neighbour's triangle's
-- too: nothing overlaps (Studio review 2026-12-09, V13: corner stones over overlapping sides). The
-- triangle's right angle is at the block's outer end, one leg back along the block's end to the inner
-- corner, the other along the outer edge to the outer corner (Studio review 2 2026-12-09, P09: with the
-- right angle at the inner corner the triangle lay mirrored, overlapping its neighbour's at the inner
-- corner and leaving a notch at the outer one). Side k
-- (k = 0 .. 7, its middle at angle k * 45 degrees from +X towards +Z) is coloured `tone(k)`. The
-- side blocks are named `{name}{k}`, their triangles `{name}{k}Mitre1` / `Mitre2`.
function Props.octagonRing(
	parent: Instance,
	name: string,
	cf: CFrame,
	ri: number,
	ro: number,
	top: number,
	thick: number,
	tone: (number) -> Color3,
	mat: Enum.Material
): { BasePart }
	local out: { BasePart } = {}
	local T = math.tan(math.pi / 8)
	local d = ro - ri
	local inner = ri * T -- half the side on the inner edge
	local worldTop = (cf * CFrame.new(0, top, 0)).Position.Y
	for k = 0, 7 do
		local a = k * math.pi / 4
		local u = cf:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local t = cf:VectorToWorldSpace(Vector3.new(-math.sin(a), 0, math.cos(a)))
		local c = tone(k)
		local mid = cf * Vector3.new(math.cos(a) * (ri + d / 2), top - thick / 2, math.sin(a) * (ri + d / 2))
		table.insert(
			out,
			Kit.part(
				parent,
				`{name}{k}`,
				Vector3.new(d, thick, 2 * inner),
				CFrame.fromMatrix(mid, u, Vector3.yAxis),
				c,
				{
					material = mat,
				}
			)
		)
		for j, sgn in { -1, 1 } do
			local corner = cf * Vector3.new(math.cos(a) * ro, 0, math.sin(a) * ro) + t * (sgn * inner)
			table.insert(
				out,
				Props.flatTriangle(parent, `{name}{k}Mitre{j}`, corner, -u, d, t * sgn, d * T, worldTop, thick, c, mat)
			)
		end
	end
	return out
end

-- A flat regular polygon of `n` sides round the frame `cf`'s origin (yaw only), apothem `apothem`, side
-- k's middle facing `faces(k)` (a horizontal unit vector, k = 0 .. n - 1), top at local height `top`,
-- `thick` thick: two flat right triangles per side (centre, side middle, corner), butting at one top.
-- The observatory's 12-sided floor and foundation (map-wide pass: they were discs).
function Props.polygon(
	parent: Instance,
	name: string,
	cf: CFrame,
	n: number,
	apothem: number,
	faces: (number) -> Vector3,
	top: number,
	thick: number,
	color: Color3,
	mat: Enum.Material
): { BasePart }
	local out: { BasePart } = {}
	local half = apothem * math.tan(math.pi / n)
	local worldTop = (cf * CFrame.new(0, top, 0)).Position.Y
	for k = 0, n - 1 do
		local u = faces(k)
		local mid = cf.Position + u * apothem
		local t = Vector3.new(0, 1, 0):Cross(u)
		for j, side in { 1, -1 } do
			table.insert(
				out,
				Props.flatTriangle(
					parent,
					`{name}{2 * k + j}`,
					mid,
					-u,
					apothem,
					t * side,
					half,
					worldTop,
					thick,
					color,
					mat
				)
			)
		end
	end
	return out
end

-- The row depth of a disc layout built square (Props.discs): a sixth of its narrow side, 1.5-5 studs.
-- It depends on the layout alone (not on `grow`), so a rim and the sheet on it share their row lines.
function Props.rowDepth(layout: { Disc }): number
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, c in layout do
		x0, x1 = math.min(x0, c.x - c.d / 2), math.max(x1, c.x + c.d / 2)
		z0, z1 = math.min(z0, c.z - c.d / 2), math.max(z1, c.z + c.d / 2)
	end
	return math.clamp(math.min(x1 - x0, z1 - z0) / 6, 1.5, 5)
end

-- Builds a layout as flat cylinders whose bottoms sit at local height y of `cf` (turned with it).
-- Overlapping discs sit on different levels (Props.levels, LAYER_STEP apart), so their tops never
-- flicker. Returns the parts and the highest top (local y): a layer laid over this one starts at
-- least LAYER_STEP above it. Keep these opaque: overlapping transparent discs show darker lenses.
-- Map-wide pass (2026-12-09, owner: no circles or ovals in world models; Kit.square, the default): the
-- layout is built as stepped rows of blocks instead (Logic/StepRows on Props.rowDepth's grid in the
-- frame of `cf`) that butt at one top. A rim (`grow` > 0) and the sheet laid on it (`grow` 0) take grids
-- half a row apart, so none of their side faces share a plane. The rim's rows cover its outline (each
-- row as wide as the outline's widest chord in it) and the sheet's follow its row middles, so every
-- sheet row lies inside the two rim rows under it: the sheet never pokes past the rim. Runs of one row
-- at most ROW_BRIDGE apart are one block (Studio review 2026-12-09, P02: a 0.13 slit between two slabs of
-- the Birch pond's ice showed as a straight seam). The rim under a bridged sheet run still holds it: a rim
-- grown by `grow` covers a gap up to `grow` wide at the sheet row's middle, and every caller's rim grows by
-- 3 or more.
Props.ROW_BRIDGE = 1.5
function Props.discRows(layout: { Disc }, grow: number): { StepRows.Rect }
	local circles: { StepRows.Circle } = {}
	for _, c in layout do
		table.insert(circles, { x = c.x, z = c.z, r = (c.d + grow) / 2 })
	end
	local depth = Props.rowDepth(layout)
	return StepRows.of(circles, depth, grow > 0, if grow > 0 then 0 else depth / 2, Props.ROW_BRIDGE)
end

function Props.discs(
	parent: Instance,
	name: string,
	cf: CFrame,
	layout: { Disc },
	grow: number,
	y: number,
	thickness: number,
	color: Color3,
	mat: Enum.Material,
	collide: boolean?
): ({ Part }, number)
	local parts = {}
	if Kit.square then
		for k, r in Props.discRows(layout, grow) do
			table.insert(
				parts,
				Kit.part(
					parent,
					`{name}{k}`,
					Vector3.new(r.x1 - r.x0, thickness, r.z1 - r.z0),
					cf * CFrame.new((r.x0 + r.x1) / 2, y + thickness / 2, (r.z0 + r.z1) / 2),
					color,
					{ material = mat, collide = collide }
				)
			)
		end
		return parts, y + thickness
	end
	local circles = {}
	for _, c in layout do
		table.insert(circles, { x = c.x, z = c.z, r = (c.d + grow) / 2 })
	end
	local levels = Props.levels(circles)
	local top = y + thickness
	for k, c in layout do
		local dd = c.d + grow
		local lift = levels[k] * Props.LAYER_STEP
		local part = Kit.part(
			parent,
			`{name}{k}`,
			Vector3.new(thickness, dd, dd),
			cf * CFrame.new(c.x, y + thickness / 2 + lift, c.z) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			{ material = mat, shape = Enum.PartType.Cylinder, collide = collide }
		)
		table.insert(parts, part)
		top = math.max(top, y + thickness + lift)
	end
	return parts, top
end

local function frame(pos: Vector3, yaw: number): CFrame
	return CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
end
Props.frame = frame

local function finish(m: Model, pos: Vector3, yaw: number, kind: string?): Model
	m.WorldPivot = frame(pos, yaw)
	if kind then
		m:SetAttribute("PropKind", kind)
	end
	return m
end
Props.finish = finish

-- Shade a colour (f < 1 darker, f > 1 lighter).
function Props.shade(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

-- Round broadleaf tree: root flare, trunk with a side branch, four-block layered canopy.
function Props.tree(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local trunk, leaf, leaf2 = pick(style, "trunk"), pick(style, "leaf"), pick(style, "leaf2")
	block(m, "Root", cf, Vector3.new(2.6, 0.8, 2.6) * s, 0, 0, 0, math.rad(45), Props.shade(trunk, 0.85), M.Wood)
	block(m, "Trunk", cf, Vector3.new(1.6, 7.5, 1.6) * s, 0, 0, 0, 0, trunk, M.Wood)
	block(m, "Branch", cf, Vector3.new(3.2, 0.8, 0.8) * s, 1.4 * s, 4.6 * s, 0, math.rad(20), trunk, M.Wood)
	block(m, "Canopy", cf, Vector3.new(8, 5, 8) * s, 0, 6.2 * s, 0, math.rad(12), leaf, M.LeafyGrass)
	block(m, "Canopy2", cf, Vector3.new(6, 4, 6) * s, 1.6 * s, 9.4 * s, -1 * s, math.rad(40), leaf2, M.LeafyGrass)
	block(
		m,
		"Canopy3",
		cf,
		Vector3.new(5, 3.6, 5) * s,
		-2.4 * s,
		7.75 * s, -- top 11.35 s: clear of Canopy's top (11.2 s), which it overlaps
		2 * s,
		math.rad(70),
		Props.shade(leaf, 1.08),
		M.LeafyGrass
	)
	block(
		m,
		"Canopy4",
		cf,
		Vector3.new(3.6, 2.6, 3.6) * s,
		0.4 * s,
		12.6 * s,
		0.4 * s,
		math.rad(25),
		leaf2,
		M.LeafyGrass
	)
	return finish(m, pos, yaw, "Tree")
end

-- Stepped conifer: four square tiers turned 45 degrees in turn, small tip.
function Props.pine(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local trunk, leaf, leaf2 = pick(style, "trunk"), pick(style, "leaf"), pick(style, "leaf2")
	block(m, "Trunk", cf, Vector3.new(1.4, 4, 1.4) * s, 0, 0, 0, 0, trunk, M.Wood)
	local widths = { 9, 7.2, 5.4, 3.6 }
	local y = 3 * s
	for i, wdt in widths do
		block(
			m,
			`Tier{i}`,
			cf,
			Vector3.new(wdt, 2.8, wdt) * s,
			0,
			y,
			0,
			if i % 2 == 0 then math.rad(45) else 0,
			if i % 2 == 0 then leaf2 else leaf,
			M.LeafyGrass
		)
		y += 2.4 * s
	end
	block(m, "Tip", cf, Vector3.new(1.4, 2, 1.4) * s, 0, y, 0, math.rad(45), leaf2, M.LeafyGrass)
	return finish(m, pos, yaw, "Pine")
end

-- Birch: pale trunk with dark marks and a light, lifted canopy.
function Props.birch(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local leaf, leaf2 = pick(style, "leaf"), pick(style, "leaf2")
	local bark = Color3.fromHex("#EDE6D6")
	local mark = Color3.fromHex("#3D3A36")
	block(m, "Trunk", cf, Vector3.new(1.2, 10, 1.2) * s, 0, 0, 0, 0, bark, M.SmoothPlastic)
	for i, h in { 1.6, 3.9, 6.3, 8.4 } do
		local side = if i % 2 == 0 then 1 else -1
		-- proud of the trunk by 0.04-0.06 s: near-flush faces flickered (0.01 s)
		block(m, `Mark{i}`, cf, Vector3.new(0.58, 0.25, 1.32) * s, side * 0.36 * s, h * s, 0, 0, mark)
	end
	block(m, "Canopy", cf, Vector3.new(6, 4.4, 6) * s, 0, 8.6 * s, 0, math.rad(20), leaf, M.LeafyGrass)
	block(
		m,
		"Canopy2",
		cf,
		Vector3.new(4.4, 3.4, 4.4) * s,
		0.8 * s,
		12 * s,
		-0.6 * s,
		math.rad(55),
		leaf2,
		M.LeafyGrass
	)
	block(
		m,
		"Canopy3",
		cf,
		Vector3.new(3.4, 2.6, 3.4) * s,
		-1.6 * s,
		10.5 * s, -- top 13.1 s: clear of Canopy's top (13 s), which it overlaps
		1.4 * s,
		math.rad(80),
		leaf2,
		M.LeafyGrass
	)
	return finish(m, pos, yaw, "Birch")
end

-- Low bush (Studio review 2026-12-09, V16: three clumps of near-equal height read as two plain boxes): a
-- stepped leafy mound, wide and low at the foot, a smaller clump turned on it and a tuft on top, a low
-- side clump in a darker green, all turned differently and none sharing a top; two winter berries sit on
-- the foot clump's top where the clumps above leave it open (each 0.1+ clear of their sides).
function Props.bush(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local leaf, leaf2 = pick(style, "leaf"), pick(style, "leaf2")
	block(m, "Clump", cf, Vector3.new(4.2, 1.6, 3.6) * s, 0, -0.1 * s, 0, 0, leaf, M.LeafyGrass)
	block(m, "Clump2", cf, Vector3.new(3, 1.6, 2.6) * s, 0.5 * s, 1.2 * s, 0.3 * s, math.rad(30), leaf2, M.LeafyGrass)
	block(
		m,
		"Tuft",
		cf,
		Vector3.new(1.8, 0.9, 1.6) * s,
		0.3 * s,
		2.6 * s,
		-0.1 * s,
		math.rad(70),
		Props.shade(leaf, 1.12),
		M.LeafyGrass
	)
	block(
		m,
		"Clump3",
		cf,
		Vector3.new(2.2, 1.4, 2.0) * s,
		-1.9 * s,
		-0.1 * s,
		-0.6 * s,
		math.rad(55),
		Props.shade(leaf, 0.9),
		M.LeafyGrass
	)
	for k, b in
		{
			{ x = -1.5, z = 1.4, c = Color3.fromRGB(200, 69, 74) },
			{ x = 1.7, z = -1.4, c = Color3.fromRGB(178, 58, 64) },
		}
	do
		block(
			m,
			`Berry{k}`,
			cf,
			Vector3.new(0.5, 0.5, 0.5) * s,
			b.x * s,
			1.5 * s,
			b.z * s,
			0.3 * k,
			b.c,
			M.SmoothPlastic
		)
	end
	return finish(m, pos, yaw, "Bush")
end

-- Rock cluster: one big stone, one medium, one pebble, each turned differently.
function Props.rock(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = pick(style, "stone")
	local mat = pick(style, "stoneMaterial")
	block(m, "Stone", cf, Vector3.new(4, 2.4, 3.2) * s, 0, -0.2 * s, 0, 0, stone, mat)
	block(
		m,
		"Stone2",
		cf,
		Vector3.new(2.6, 1.8, 2.2) * s,
		2.2 * s,
		-0.2 * s,
		0.8 * s,
		math.rad(38),
		Props.shade(stone, 0.9),
		mat
	)
	block(
		m,
		"Pebble",
		cf,
		Vector3.new(1.3, 0.9, 1.1) * s,
		-2.3 * s,
		-0.1 * s,
		1.1 * s,
		math.rad(62),
		Props.shade(stone, 1.08),
		mat
	)
	return finish(m, pos, yaw, "Rock")
end

-- A cluster of flowers on short stems (count 3..6). The stems and blooms are walked through (Studio B68-2,
-- CatchEngine CAT-04-AC3: a fleeing pet's knee-high eyes, Systems/Catch, never see a 0.18-stud stem or a
-- bloom on it at hip height, so a runner ran through a CanCollide bloom, and a player snagged on one); the
-- leaf pad at their foot stays solid, so ice blocks still keep off the cluster.
function Props.flowers(
	parent: Instance,
	name: string,
	pos: Vector3,
	yaw: number,
	s: number,
	colors: { Color3 },
	rng: Random
): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stem = Color3.fromHex("#4E8F3A")
	local n = rng:NextInteger(3, 6)
	for i = 1, n do
		local a = (i / n) * math.pi * 2 + rng:NextNumber() * 0.6
		local r = (0.5 + rng:NextNumber() * 1.1) * s
		local h = (0.8 + rng:NextNumber() * 0.7) * s
		local x, z = math.cos(a) * r, math.sin(a) * r
		block(m, `Stem{i}`, cf, Vector3.new(0.18, h, 0.18), x, 0, z, 0, stem).CanCollide = false
		local bloom = block(
			m,
			`Bloom{i}`,
			cf,
			Vector3.new(0.7, 0.45, 0.7) * s,
			x,
			h,
			z,
			math.rad(45),
			colors[(i - 1) % #colors + 1]
		)
		bloom.CanCollide = false
	end
	block(
		m,
		"Leaves",
		cf,
		Vector3.new(2.4, 0.35, 2.2) * s,
		0,
		0,
		0,
		math.rad(15),
		Color3.fromHex("#5DA043"),
		M.LeafyGrass
	)
	return finish(m, pos, yaw, "Flowers")
end

-- Every lantern built in the current area, so scattered decor never adds a lamp right next to one
-- (owner review 2026-12-03: three lamps stood together by a pen). Reset at the start of each area.
local lampSpots: { Vector3 } = {}
Props.LAMP_SPACING = 20 -- studs between any two lanterns in an area

function Props.resetLamps()
	table.clear(lampSpots)
end

-- True when no lantern stands within LAMP_SPACING of `pos` (measured flat).
function Props.lampFree(pos: Vector3): boolean
	for _, q in lampSpots do
		if Vector3.new(q.X - pos.X, 0, q.Z - pos.Z).Magnitude < Props.LAMP_SPACING then
			return false
		end
	end
	return true
end

-- Lantern post: stone plinth, wooden post, cross collar, framed lantern with a glowing core.
function Props.lamp(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	table.insert(lampSpots, pos)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local post, trim, glow = pick(style, "woodDark"), pick(style, "trim"), pick(style, "glow")
	local h = 8 * s
	block(m, "Plinth", cf, Vector3.new(1.8, 0.7, 1.8), 0, 0, 0, 0, trim)
	block(m, "Post", cf, Vector3.new(0.7, h, 0.7), 0, 0.7, 0, 0, post, M.Wood)
	block(m, "Collar", cf, Vector3.new(1.2, 0.35, 1.2), 0, h * 0.62, 0, math.rad(45), post, M.Wood)
	local top = 0.7 + h
	block(m, "Base", cf, Vector3.new(1.9, 0.3, 1.9), 0, top, 0, 0, post)
	for i, c in { Vector2.new(-0.8, -0.8), Vector2.new(0.8, -0.8), Vector2.new(-0.8, 0.8), Vector2.new(0.8, 0.8) } do
		block(m, `Bar{i}`, cf, Vector3.new(0.22, 1.7, 0.22), c.X, top + 0.3, c.Y, 0, post)
	end
	block(m, "Core", cf, Vector3.new(1.2, 1.4, 1.2), 0, top + 0.45, 0, 0, glow, M.Neon)
	block(m, "Roof", cf, Vector3.new(2.3, 0.4, 2.3), 0, top + 2, 0, 0, post)
	block(m, "Roof2", cf, Vector3.new(1.4, 0.4, 1.4), 0, top + 2.4, 0, math.rad(45), post)
	block(m, "Finial", cf, Vector3.new(0.4, 0.6, 0.4), 0, top + 2.8, 0, 0, trim)
	return finish(m, pos, yaw, "Lamp")
end

-- Fence from `a` to `b` (both on the ground): posts with caps, two rails and X braces per bay.
-- `joined`: the fence continues one that ends at `a`, whose end post stands there already (a second
-- post in the same place z-fights). Rails run between the end posts' faces, so the rails of two
-- fences meeting at a post never overlap; the two braces of an X sit 0.06 apart (coplanar braces
-- flickered where they cross).
export type FenceStyle = {
	post: Color3?,
	rail: Color3?,
	height: number?,
	bay: number?,
	braces: boolean?,
	joined: boolean?,
	-- painted (SmoothPlastic) instead of the wood materials, which fold to the TP_Wood variant and read
	-- as brick on posts and rails (Studio review 2026-12-09)
	paint: boolean?,
}

function Props.fence(parent: Instance, name: string, a: Vector3, b: Vector3, fs: FenceStyle?): Model
	local m = Kit.model(parent, name)
	local f: FenceStyle = fs or {} :: FenceStyle
	local post = f.post or Color3.fromHex("#4A3426")
	local rail = f.rail or Color3.fromHex("#B5703E")
	local h = f.height or 3.6
	local bay = f.bay or 6
	local braces = f.braces ~= false
	local postMat = if f.paint then M.SmoothPlastic else M.Wood
	local railMat = if f.paint then M.SmoothPlastic else M.WoodPlanks
	local dir = b - a
	local len = dir.Magnitude
	local n = math.max(1, math.round(len / bay))
	local seg = len / n
	-- local frame: +X runs from a to b, +Y up
	local cf = CFrame.fromMatrix(a, dir.Unit, Vector3.yAxis)
	for i = if f.joined then 1 else 0, n do
		local x = i * seg
		block(m, `Post{i}`, cf, Vector3.new(0.8, h, 0.8), x, 0, 0, 0, post, postMat)
		block(m, `Cap{i}`, cf, Vector3.new(1.1, 0.35, 1.1), x, h, 0, 0, Props.shade(post, 1.25), postMat)
	end
	local railLen = len - 0.8
	block(m, "RailTop", cf, Vector3.new(railLen, 0.5, 0.36), len / 2, h - 0.9, 0, 0, rail, railMat)
	block(m, "RailLow", cf, Vector3.new(railLen, 0.5, 0.36), len / 2, 0.6, 0, 0, rail, railMat)
	if braces then
		local y0, y1 = 1.1, h - 0.9
		local dh = y1 - y0
		local inner = seg - 0.8
		local length = math.sqrt(inner * inner + dh * dh)
		local angle = math.atan2(dh, inner)
		for i = 0, n - 1 do
			local cx = (i + 0.5) * seg
			for k, sign in { 1, -1 } do
				local mid = cf * CFrame.new(cx, (y0 + y1) / 2, (k - 1.5) * 0.06)
				Kit.part(
					m,
					`Brace{i}_{k}`,
					Vector3.new(length, 0.4, 0.2), -- faces 0.05 inside the rails' faces
					mid * CFrame.Angles(0, 0, sign * angle),
					rail,
					{ material = railMat }
				)
			end
		end
	end
	m.WorldPivot = cf
	m:SetAttribute("Architectural", "fence")
	return m
end

function Props.crate(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local wood, dark = pick(style, "wood"), pick(style, "woodDark")
	block(m, "Box", cf, Vector3.new(2.6, 2.6, 2.6) * s, 0, 0, 0, 0, wood, M.WoodPlanks)
	block(m, "BandLow", cf, Vector3.new(2.7, 0.3, 2.7) * s, 0, 0.35 * s, 0, 0, dark, M.Wood)
	block(m, "BandTop", cf, Vector3.new(2.7, 0.3, 2.7) * s, 0, 1.95 * s, 0, 0, dark, M.Wood)
	return finish(m, pos, yaw, "Crate")
end

function Props.barrel(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local wood, dark = pick(style, "wood"), pick(style, "woodDark")
	local function cyl(nm: string, d: number, h: number, y: number, c: Color3, mat: Enum.Material)
		Kit.part(
			m,
			nm,
			Vector3.new(h, d, d),
			cf * CFrame.new(0, y + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			c,
			{ material = mat, shape = Enum.PartType.Cylinder }
		)
	end
	cyl("Body", 2.2 * s, 2.8 * s, 0, wood, M.WoodPlanks)
	cyl("Hoop", 2.32 * s, 0.25 * s, 0.5 * s, dark, M.SmoothPlastic)
	cyl("Hoop2", 2.32 * s, 0.25 * s, 2.05 * s, dark, M.SmoothPlastic)
	return finish(m, pos, yaw, "Barrel")
end

function Props.bench(parent: Instance, name: string, pos: Vector3, yaw: number, style: Style?): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local wood, dark = pick(style, "wood"), pick(style, "woodDark")
	block(m, "LegL", cf, Vector3.new(0.4, 1.5, 1.6), -2.1, 0, 0, 0, dark, M.Wood)
	block(m, "LegR", cf, Vector3.new(0.4, 1.5, 1.6), 2.1, 0, 0, 0, dark, M.Wood)
	block(m, "Seat", cf, Vector3.new(5.4, 0.4, 1.8), 0, 1.5, 0, 0, wood, M.WoodPlanks)
	block(m, "Back", cf, Vector3.new(5.4, 1.3, 0.3), 0, 2.2, 0.75, 0, wood, M.WoodPlanks)
	-- the posts start inside the seat (at the seat's underside height they flickered from below)
	block(m, "BackPostL", cf, Vector3.new(0.4, 2.12, 0.4), -2.1, 1.58, 0.75, 0, dark, M.Wood)
	block(m, "BackPostR", cf, Vector3.new(0.4, 2.12, 0.4), 2.1, 1.58, 0.75, 0, dark, M.Wood)
	return finish(m, pos, yaw, "Bench")
end

-- Banner on a pole with a crossbar and a two-colour cloth.
function Props.banner(
	parent: Instance,
	name: string,
	pos: Vector3,
	yaw: number,
	h: number,
	c1: Color3,
	c2: Color3
): Model
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local pole = Color3.fromHex("#4A3426")
	block(m, "Foot", cf, Vector3.new(1.4, 0.5, 1.4), 0, 0, 0, 0, Props.DEFAULT.trim)
	block(m, "Pole", cf, Vector3.new(0.45, h, 0.45), 0, 0.5, 0, 0, pole, M.Wood)
	block(m, "Bar", cf, Vector3.new(3.6, 0.3, 0.3), 0, h - 0.4, 0, 0, pole, M.Wood)
	block(m, "Cloth", cf, Vector3.new(3, 4.6, 0.16), 0, h - 5, 0.05, 0, c1, M.Fabric)
	block(m, "Stripe", cf, Vector3.new(3.02, 0.7, 0.2), 0, h - 2.2, 0.05, 0, c2, M.Fabric)
	block(m, "TipL", cf, Vector3.new(1.2, 0.9, 0.16), -0.9, h - 5.9, 0.05, 0, c1, M.Fabric)
	block(m, "TipR", cf, Vector3.new(1.2, 0.9, 0.16), 0.9, h - 5.9, 0.05, 0, c1, M.Fabric)
	block(m, "Top", cf, Vector3.new(0.6, 0.6, 0.6), 0, h + 0.5, 0, math.rad(45), Props.DEFAULT.glow)
	return finish(m, pos, yaw, "Banner")
end

-- Striped awning: `cf` is the centre of its back edge (against a wall), local -Z points out.
function Props.awning(
	parent: Instance,
	name: string,
	cf: CFrame,
	width: number,
	depth: number,
	c1: Color3,
	c2: Color3
): Model
	local m = Kit.model(parent, name)
	local stripes = math.max(4, math.round(width / 2.4))
	local sw = width / stripes
	local pitch = math.rad(18)
	for i = 0, stripes - 1 do
		local x = -width / 2 + (i + 0.5) * sw
		Kit.part(
			m,
			`Stripe{i}`,
			Vector3.new(sw, 0.3, depth),
			cf * CFrame.new(x, 0, -depth / 2 * math.cos(pitch)) * CFrame.Angles(-pitch, 0, 0) * CFrame.new(0, 0, 0),
			if i % 2 == 0 then c1 else c2,
			{ material = M.Fabric }
		)
	end
	-- scalloped valance along the front edge
	-- the stripes pivot on their middle, so the front edge is depth/2 x sin(pitch) below `cf`; the
	-- tabs hang from it (they used to hang 1.2 studs lower, in the air)
	local front = cf * CFrame.new(0, -math.sin(pitch) * depth / 2 - 0.45, -math.cos(pitch) * depth)
	for i = 0, stripes - 1 do
		local x = -width / 2 + (i + 0.5) * sw
		Kit.part(
			m,
			`Tab{i}`,
			Vector3.new(sw * 0.86, 1, 0.22),
			front * CFrame.new(x, 0, 0),
			if i % 2 == 0 then c1 else c2,
			{ material = M.Fabric }
		)
	end
	-- the valance's underside, for Props.icicles (local to `cf`)
	m:SetAttribute("ValanceY", -math.sin(pitch) * depth / 2 - 0.45 - 0.5)
	m:SetAttribute("ValanceZ", -math.cos(pitch) * depth)
	m.WorldPivot = cf
	m:SetAttribute("Architectural", "awning")
	return m
end

-- A few icicles hanging from a front edge: `edge` is the centre of the edge's underside, its X axis
-- runs along the edge (`width` studs). Uneven count, spacing and length from `rng`; each icicle is a
-- body and a thinner tip (tagged ICICLE_TAG) that overlap, the body's top flush with the edge's
-- underside. Sunk 0.05 into the edge, a body that met the end of an awning tab had a 0.05-stud strip
-- of its side in the tab's end face, and it flickered (Codex audit 2026-12-04 row 10: Base2 Icicle1
-- and Tab2, Base8 Tab8 and Icicle3); flush, the two faces share no area. The bottom stays where it was.
-- `maxDrop` (studs, optional): no icicle hangs further than this below the edge (Props.icicleDrop); the
-- lengths shrink to fit with the same draws, so the places do not move (spec rev 130: the pen gallery).
function Props.icicles(parent: Instance, edge: CFrame, width: number, color: Color3, rng: Random, maxDrop: number?)
	local lo, hi = 0.9, 2.5
	if maxDrop then
		hi = math.min(hi, (maxDrop + 0.05) / 1.475)
		lo = math.min(lo, hi * 0.65)
	end
	local count = rng:NextInteger(3, 5)
	local slot = width / count
	for k = 1, count do
		-- one icicle per slot, at an uneven place inside it, so they never bunch or line up evenly
		local x = -width / 2 + (k - 1 + 0.2 + rng:NextNumber() * 0.6) * slot
		local len = lo + rng:NextNumber() * (hi - lo)
		local w = 0.32 + rng:NextNumber() * 0.16
		Kit.part(
			parent,
			`Icicle{k}`,
			Vector3.new(w, len - 0.05, w),
			edge * CFrame.new(x, -(len - 0.05) / 2, 0),
			color,
			{ material = M.Glacier, transparency = 0.12, collide = false, query = false }
		)
		local tip = Kit.part(
			parent,
			`IcicleTip{k}`,
			Vector3.new(w * 0.5, len * 0.55, w * 0.5),
			edge * CFrame.new(x, -len - len * 0.2 + 0.05, 0),
			color,
			{ material = M.Glacier, transparency = 0.12, collide = false, query = false }
		)
		CollectionService:AddTag(tip, Props.ICICLE_TAG)
	end
end

-- How far below its edge an icicle of length `len` reaches (its tip's lower end, Props.icicles).
function Props.icicleDrop(len: number): number
	return 1.475 * len - 0.05
end

return Props
