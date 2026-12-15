--!strict
-- Pure blocky-sky rules (Config/SkyData): the cloud layout (deterministic; three layers at their own heights,
-- each scattered at random and evenly, no clumps, in every weather share; a size mix), the shape of each
-- cloud (3-15 equal square sections edge to edge in a compact, balanced outline; no mirror or turn symmetry
-- and no two clouds share one), the closed mesh that draws it (one block of height, rounded top to bottom
-- where a corner sticks out, no faces inside, a toned underside), where a cloud hangs as its layer's wind
-- carries it, how much of it shows (the edge fade, clear-sky zones, tall landmarks: owner 2026-12-10, no
-- cloud through the Heartwood's tree) and which clouds a weather shows.

local SkyData = require(script.Parent.Parent.Config.SkyData)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Stream = require(script.Parent.Stream)

local SkyLogic = {}

-- A cloud's closed mesh in studs round the centre of its outline's box: Y from -THICK/2 to THICK/2.
-- Triangles wind counter-clockwise seen from outside (the engine draws that side).
export type Mesh = {
	verts: { Vector3 },
	tris: { { number } },
	tones: { Color3 }, -- per vertex: its colour (x the cloud colour; SkyData.TONE), blended across each face
}

export type Cloud = {
	pos: Vector3, -- centre of the bounding square, rig space (studs; Y: the underside's height above the camera)
	cells: { { number } }, -- sections {x, z}, in sections, min corner at 0, 0
	footprint: string, -- the outline, the same for every turn and mirror (no two clouds share one)
	width: number, -- the longer side of the outline's bounding box, studs
	side: number, -- the bounding square's side, studs (the outline centred in it)
	rank: number, -- normalised place in the layer, compared to coverage
	layer: number, -- 1 near (low, fastest) .. #SkyData.LAYERS far (high, slowest)
	speed: number, -- its layer's wind, studs per second along SkyData.WIND
	section: number, -- the side of its equal square sections, studs
	size: string, -- its size class (SkyData.SIZES id)
}

local clouds: { Cloud }? = nil

local function key(x: number, z: number): string
	return `{x},{z}`
end

-- The 8 turns and mirrors of a set of cells, each moved to the origin and sorted, as strings.
local function forms(cells: { { number } }): { string }
	local out = {}
	for turn = 0, 7 do
		local pts: { { number } } = {}
		for _, c in cells do
			local x, z = c[1], c[2]
			for _ = 1, turn % 4 do
				x, z = -z, x
			end
			if turn >= 4 then
				x = -x
			end
			table.insert(pts, { x, z })
		end
		local mx, mz = math.huge, math.huge
		for _, p in pts do
			mx, mz = math.min(mx, p[1]), math.min(mz, p[2])
		end
		local keys: { string } = {}
		for _, p in pts do
			table.insert(keys, key(p[1] - mx, p[2] - mz))
		end
		table.sort(keys)
		table.insert(out, table.concat(keys, ";"))
	end
	return out
end

-- Whether a set of cells looks the same after some turn or mirror (symmetric).
function SkyLogic.symmetric(cells: { { number } }): boolean
	local f = forms(cells)
	for i = 2, 8 do
		if f[i] == f[1] then
			return true
		end
	end
	return false
end

-- The outline, the same string for every turn and mirror.
function SkyLogic.footprint(cells: { { number } }): string
	local best = ""
	for i, s in forms(cells) do
		if i == 1 or s < best then
			best = s
		end
	end
	return best
end

-- The GRID cells a set of boxes covers.
function SkyLogic.raster(rects: { { number } }): { { number } }
	local seen: { [string]: boolean } = {}
	local out: { { number } } = {}
	for _, r in rects do
		for x = r[1], r[3] do
			for z = r[2], r[4] do
				if not seen[key(x, z)] then
					seen[key(x, z)] = true
					table.insert(out, { x, z })
				end
			end
		end
	end
	return out
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Whether an outline (sections {x, z}, min corner 0, 0) is balanced (owner 2026-12-04: "щоб розташування
-- секцій хмар не було незбалансованим"): its box's sides differ by at most one section, it fills at least
-- FILL of the box (from 5 sections), the sections' mean sits within OFF_CENTRE of a side from the box's
-- middle, at most one section hangs on by a single side (two below 6 sections), no two sections touch only
-- at a corner, and it has no hole.
function SkyLogic.balanced(cells: { { number } }): boolean
	local n = #cells
	local set: { [string]: boolean } = {}
	local w, d = 0, 0
	local mx, mz = 0, 0
	for _, c in cells do
		set[key(c[1], c[2])] = true
		w, d = math.max(w, c[1] + 1), math.max(d, c[2] + 1)
		mx += c[1] + 0.5
		mz += c[2] + 0.5
	end
	if math.abs(w - d) > 1 or (n >= 5 and n / (w * d) < SkyData.FILL) then
		return false
	end
	if math.abs(mx / n - w / 2) > SkyData.OFF_CENTRE * w or math.abs(mz / n - d / 2) > SkyData.OFF_CENTRE * d then
		return false
	end
	local leaves = 0
	for _, c in cells do
		local around = 0
		for _, e in DIRS do
			around += if set[key(c[1] + e[1], c[2] + e[2])] then 1 else 0
		end
		leaves += if around <= 1 then 1 else 0
	end
	if leaves > (if n >= 6 then 1 else 2) then
		return false
	end
	for x = -1, w - 1 do
		for z = -1, d - 1 do
			local a, b = set[key(x, z)] == true, set[key(x + 1, z)] == true
			local c, e = set[key(x, z + 1)] == true, set[key(x + 1, z + 1)] == true
			if (a and e and not b and not c) or (b and c and not a and not e) then
				return false
			end
		end
	end
	-- a hole: a free cell inside the box that the outside cannot reach
	local outside: { [string]: boolean } = { [key(-1, -1)] = true }
	local stack: { { number } } = { { -1, -1 } }
	while #stack > 0 do
		local p = table.remove(stack) :: { number }
		for _, e in DIRS do
			local x, z = p[1] + e[1], p[2] + e[2]
			local k = key(x, z)
			if x >= -1 and x <= w and z >= -1 and z <= d and not set[k] and not outside[k] then
				outside[k] = true
				table.insert(stack, { x, z })
			end
		end
	end
	for x = 0, w - 1 do
		for z = 0, d - 1 do
			if not set[key(x, z)] and not outside[key(x, z)] then
				return false
			end
		end
	end
	return true
end

local function grid(x: number, z: number): number
	-- Shape growth probes two cells outside a MAX_SPAN (5) grid. Integer keys avoid
	-- constructing strings for every adjacent cell of every rejected candidate.
	return x * 32 + z
end

-- A cloud's outline of `lo`..`hi` sections: sections added one at a time on a side of the outline so far, a
-- free spot with more sections around it far more likely (compact), within MAX_SPAN each way. Regrown while
-- the outline is unbalanced, symmetric or already used by another cloud. Three sections can only make a
-- line or an L, both symmetric; the L (mirrored only along its diagonal) is allowed so small clouds exist
-- (owner: "від 3").
local function shape(
	rng: Stream.Stream,
	used: { [string]: boolean },
	lo: number,
	hi: number,
	extra: boolean
): ({ { number } }, string)
	local cells: { { number } } = {}
	local fp = ""
	for _ = 1, 3 do
		rng.next(0, 1) -- the first draws of nearby seeds are alike: skip them
	end
	for _ = 1, 1600 do
		-- any count of the class's range (the small outlines run out fast: no two clouds alike, so a used
		-- count draws again)
		local n = rng.int(lo, hi)
		cells = { { 0, 0 } }
		local set: { [number]: boolean } = { [grid(0, 0)] = true }
		local x0, x1, z0, z1 = 0, 0, 0, 0
		while #cells < n do
			local spots: { { number } } = {}
			local seen: { [number]: boolean } = {}
			local total = 0
			for _, c in cells do
				for _, d in DIRS do
					local x, z = c[1] + d[1], c[2] + d[2]
					local k = grid(x, z)
					local span = math.max(x1, x) - math.min(x0, x) < SkyData.MAX_SPAN
						and math.max(z1, z) - math.min(z0, z) < SkyData.MAX_SPAN
					if not set[k] and not seen[k] and span then
						seen[k] = true
						local around = 0
						for _, e in DIRS do
							around += if set[grid(x + e[1], z + e[2])] then 1 else 0
						end
						local w = if extra then around else around * around * around
						total += w
						table.insert(spots, { x, z, w })
					end
				end
			end
			local pick = rng.next(0, total)
			local chosen = spots[#spots]
			for _, sp in spots do
				pick -= sp[3]
				if pick <= 0 then
					chosen = sp
					break
				end
			end
			table.insert(cells, { chosen[1], chosen[2] })
			set[grid(chosen[1], chosen[2])] = true
			x0, x1 = math.min(x0, chosen[1]), math.max(x1, chosen[1])
			z0, z1 = math.min(z0, chosen[2]), math.max(z1, chosen[2])
		end
		for _, c in cells do
			c[1] -= x0
			c[2] -= z0
		end
		if not SkyLogic.balanced(cells) then
			continue
		end
		local variants = forms(cells)
		fp = variants[1]
		local symmetric = false
		for i = 2, 8 do
			symmetric = symmetric or variants[i] == variants[1]
			fp = if variants[i] < fp then variants[i] else fp
		end
		local smallL = #cells == 3 and x1 - x0 == 1 and z1 - z0 == 1
		if (smallL or not symmetric) and not used[fp] then
			used[fp] = true
			return cells, fp
		end
	end
	error("No distinct balanced sky outline within retry budget")
end

-- An outline as few non-overlapping rectangles {x0, z0, x1, z1} (greedy: the longest run along X from the
-- lowest free cell, grown along Z while the whole run is free), so a transparent cloud has no faces inside.
function SkyLogic.slabs(cells: { { number } }): { { number } }
	local free: { [string]: boolean } = {}
	local order = table.clone(cells)
	table.sort(order, function(a, b)
		return if a[2] ~= b[2] then a[2] < b[2] else a[1] < b[1]
	end)
	for _, c in order do
		free[key(c[1], c[2])] = true
	end
	local out: { { number } } = {}
	for _, c in order do
		if free[key(c[1], c[2])] then
			local x0, z0 = c[1], c[2]
			local x1 = x0
			while free[key(x1 + 1, z0)] do
				x1 += 1
			end
			local z1 = z0
			while true do
				local row = true
				for x = x0, x1 do
					row = row and free[key(x, z1 + 1)] == true
				end
				if not row then
					break
				end
				z1 += 1
			end
			for x = x0, x1 do
				for z = z0, z1 do
					free[key(x, z)] = nil
				end
			end
			table.insert(out, { x0, z0, x1, z1 })
		end
	end
	return out
end

-- The closed mesh of an outline (sections {x, z}, min corner 0, 0). Each section's top and bottom are a
-- convex outline fanned from the section's middle: its corners, a quarter circle of ARC steps (radius
-- CORNER of a side) where the corner sticks out (no section on either side of it). Shared sides use
-- just the same two endpoints on each section. The walls follow the outline, one quad per run or arc step.
-- `section`: the side of the squares, studs (SkyData.SECTION when left out). Tones: SkyLogic.tone.
function SkyLogic.mesh(cells: { { number } }, section: number?): Mesh
	local S = section or SkyData.SECTION
	local r = S * SkyData.CORNER
	local M = SkyData.ARC
	local h = SkyData.THICK / 2
	local set: { [string]: boolean } = {}
	local w, d = 0, 0
	for _, c in cells do
		set[key(c[1], c[2])] = true
		w, d = math.max(w, c[1] + 1), math.max(d, c[2] + 1)
	end
	local ox, oz = w * S / 2, d * S / 2
	local verts: { Vector3 } = {}
	local tris: { { number } } = {}
	local index: { [string]: number } = {}
	local walls = 0
	local function vert(group: string, x: number, y: number, z: number): number
		local k = string.format("%s|%.4f|%.4f|%.4f", group, x, y, z)
		local i = index[k]
		if not i then
			table.insert(verts, Vector3.new(x, y, z))
			i = #verts
			index[k] = i
		end
		return i
	end
	-- a triangle turned to face along (nx, ny, nz)
	local function tri(a: number, b: number, c: number, nx: number, ny: number, nz: number)
		local A, B, C = verts[a], verts[b], verts[c]
		local ux, uy, uz = B.X - A.X, B.Y - A.Y, B.Z - A.Z
		local vx, vy, vz = C.X - A.X, C.Y - A.Y, C.Z - A.Z
		local cx, cy, cz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		if cx * nx + cy * ny + cz * nz < 0 then
			b, c = c, b
		end
		table.insert(tris, { a, b, c })
	end
	-- a wall between two outline points, facing along (nx, nz)
	local function wall(x1: number, z1: number, x2: number, z2: number, nx: number, nz: number)
		walls += 1
		local g = "w" .. walls
		local a, b = vert(g, x1, -h, z1), vert(g, x2, -h, z2)
		local c, e = vert(g, x2, h, z2), vert(g, x1, h, z1)
		tri(a, b, c, nx, 0, nz)
		tri(a, c, e, nx, 0, nz)
	end
	-- the corners in walking order and the side that leaves each: {corner sx, sz, side dx, dz}
	local CORNERS = { { -1, -1, 1, 0 }, { 1, -1, 0, 1 }, { 1, 1, -1, 0 }, { -1, 1, 0, -1 } }
	for _, c in cells do
		local x0, z0 = c[1] * S - ox, c[2] * S - oz
		local ring: { { number } } = {}
		local runs: { { number } } = {} -- outline runs {x1, z1, x2, z2, nx, nz}
		for ci, k in CORNERS do
			local sx, sz = k[1], k[2]
			local px, pz = x0 + (if sx > 0 then S else 0), z0 + (if sz > 0 then S else 0)
			local rounded = not set[key(c[1] + sx, c[2])] and not set[key(c[1], c[2] + sz)]
			-- the side arriving at this corner runs along the previous corner's leaving direction
			local prev = CORNERS[(ci + 2) % 4 + 1]
			local inx, inz = prev[3], prev[4]
			local outx, outz = k[3], k[4]
			if rounded then
				-- a quarter circle round the inner point C = P - r * (sx, sz): from the arriving point
				-- P - r * in (unit a from C) to the leaving point P + r * out (unit b from C)
				local cx, cz = px - sx * r, pz - sz * r
				local ax, az = sx - inx, sz - inz
				local bx, bz = sx + outx, sz + outz
				for step = 0, M do
					local qx, qz
					if step == 0 then
						qx, qz = cx + r * ax, cz + r * az
					elseif step == M then
						qx, qz = cx + r * bx, cz + r * bz
					else
						local t = (step / M) * math.pi / 2
						qx = cx + r * (ax * math.cos(t) + bx * math.sin(t))
						qz = cz + r * (az * math.cos(t) + bz * math.sin(t))
					end
					table.insert(ring, { qx, qz })
					if step > 0 then
						local mt = ((step - 0.5) / M) * math.pi / 2
						local last = ring[#ring - 1]
						local nx = ax * math.cos(mt) + bx * math.sin(mt)
						local nz = az * math.cos(mt) + bz * math.sin(mt)
						wall(last[1], last[2], qx, qz, nx, nz)
					end
				end
			else
				table.insert(ring, { px, pz })
			end
			-- the leaving side: shared with a section (no wall) or on the outline (one run)
			local nx, nz = outz, -outx -- this side's outward normal (the walk keeps the inside on its left)
			if not set[key(c[1] + nx, c[2] + nz)] then
				local nextc = CORNERS[ci % 4 + 1]
				local nextRounded = not set[key(c[1] + nextc[1], c[2])] and not set[key(c[1], c[2] + nextc[2])]
				local a1 = if rounded then r else 0
				local a2 = if nextRounded then S - r else S
				table.insert(runs, { px + outx * a1, pz + outz * a1, px + outx * a2, pz + outz * a2, nx, nz })
			end
		end
		for _, run in runs do
			wall(run[1], run[2], run[3], run[4], run[5], run[6])
		end
		local mx, mz = x0 + S / 2, z0 + S / 2
		for _, y in { h, -h } do
			local g = if y > 0 then "t" else "b"
			local centre = vert(g, mx, y, mz)
			for i = 1, #ring do
				local p1, p2 = ring[i], ring[i % #ring + 1]
				tri(centre, vert(g, p1[1], y, p1[2]), vert(g, p2[1], y, p2[2]), 0, y, 0)
			end
		end
	end
	-- tones: the top white; the underside and each wall's foot by the distance from the sections' middle
	local cx, cz = 0, 0
	for _, c in cells do
		cx += (c[1] + 0.5) * S - ox
		cz += (c[2] + 0.5) * S - oz
	end
	cx, cz = cx / #cells, cz / #cells
	local reach = 0
	for _, v in verts do
		reach = math.max(reach, math.sqrt((v.X - cx) ^ 2 + (v.Z - cz) ^ 2))
	end
	local tones: { Color3 } = table.create(#verts)
	for i, v in verts do
		tones[i] = if v.Y > 0
			then SkyData.TONE.top
			else SkyLogic.tone(math.sqrt((v.X - cx) ^ 2 + (v.Z - cz) ^ 2) / reach)
	end
	return { verts = verts, tris = tris, tones = tones }
end

-- The underside's tone `t` of the way (0..1) from a cloud's middle to its farthest outline point: from the
-- grey-blue core to the lighter rim, straight.
function SkyLogic.tone(t: number): Color3
	local a, b = SkyData.TONE.core, SkyData.TONE.rim
	local k = math.clamp(t, 0, 1)
	return Color3.new(a.R + (b.R - a.R) * k, a.G + (b.G - a.G) * k, a.B + (b.B - a.B) * k)
end

-- The size classes (SkyData.SIZES indices) of a layer's `count` clouds in order, so that every prefix keeps
-- the mix (a smooth weighted round robin: each step every class earns its share and the richest is taken;
-- the seeded start credits make each layer's order its own).
local function classes(rng: Stream.Stream, count: number): { number }
	local credit: { number } = {}
	for i = 1, #SkyData.SIZES do
		credit[i] = rng.next(0, 1)
	end
	local out: { number } = {}
	for _ = 1, count do
		local best = 1
		for i, s in SkyData.SIZES do
			credit[i] += s.share
		end
		for i = 2, #credit do
			best = if credit[i] > credit[best] then i else best
		end
		credit[best] -= 1
		table.insert(out, best)
	end
	return out
end

-- Every cloud for a seed. Each layer (SkyData.LAYERS) is scattered at random and evenly over the wrap square
-- on its own (owner 2026-12-05: no clumps; rev 108: layers), each cloud on a spot of its own in its layer.
-- Progressive Poisson-disc darts: the k-th cloud of a layer tries random spots and keeps the free ones, a
-- spot being free when it is at least SPACING x (field side) / sqrt(k) from every earlier cloud of the layer
-- and the cloud's bounding square keeps GAP sections from every other one of the layer (squares, so clouds
-- never touch); of the first PICK free spots it takes the one farthest from the rest. Distances are measured
-- round the square's seams (the clouds wrap). With no free spot the spacing shrinks a little. So the first k
-- clouds of a layer are spread for their own number, and the rank is the place in the layer's list: a
-- weather showing a share (and Low effects, a smaller share) shows an even, random-looking part of every
-- layer. Layers do not keep apart from one another: they drift at their own speeds and pass over and under.
function SkyLogic.layout(seed: number, regenerate: boolean?): { Cloud }
	local rng = Stream.new(seed)
	local L = SkyData.WRAP
	local gap = SkyData.GAP * SkyData.SECTION
	local out: { Cloud } = {}
	local used: { [string]: boolean } = {}
	local function wrap(d: number): number
		return (d + L) % (2 * L) - L
	end
	local g = 0
	local layers: { { Cloud } } = {}
	local function fill(li: number, limit: number)
		local layer = SkyData.LAYERS[li]
		local mine = layers[li]
		local first = #mine + 1
		local order = classes(Stream.new(seed + li * 7919), layer.count)
		for k = first, limit do
			g += 1
			local size = SkyData.SIZES[order[k]]
			local probe = Stream.new(seed + g * 31) -- the shape and height draws, kept apart from placement
			if seed == SkyData.SEED and not regenerate then
				for _ = 1, SkyData.SHAPE_SKIPS[g] or 0 do
					probe.next(0, 1)
				end
			end
			local lo, hi = size.sections[1], size.sections[2]
			-- The small compact outlines are mostly used by the time the storm bank starts.
			if k > layer.base then
				lo = math.max(lo, hi - 1)
			end
			local cells, fp = shape(probe, used, lo, hi, k > layer.base)
			local wx, wz = 0, 0
			for _, cc in cells do
				wx, wz = math.max(wx, cc[1] + 1), math.max(wz, cc[2] + 1)
			end
			local section = SkyData.SECTION * size.scale
			local side = math.max(wx, wz) * section -- the bounding square
			local r = SkyData.SPACING * 2 * L / math.sqrt(#mine + 1)
			local bx, bz, far = 0, 0, -1
			for _ = 1, SkyData.SHRINKS do
				local found = 0
				for _ = 1, SkyData.TRIES do
					local x, z = rng.next(-L, L), rng.next(-L, L)
					local near = math.huge
					for _, o in mine do
						local dx, dz = math.abs(wrap(x - o.pos.X)), math.abs(wrap(z - o.pos.Z))
						local need = (side + o.side) / 2 + gap
						local d2 = dx * dx + dz * dz
						if (dx < need and dz < need) or d2 < r * r then
							near = -1
							break
						end
						near = math.min(near, d2)
					end
					if near >= 0 then
						found += 1
						if near > far then
							bx, bz, far = x, z, near
						end
						if found >= SkyData.PICK then
							break
						end
					end
				end
				if far >= 0 then
					break
				end
				r *= 0.9 -- no room at this spacing: a little closer
			end
			if far >= 0 then
				table.insert(mine, {
					pos = Vector3.new(bx, probe.next(layer.altitude[1], layer.altitude[2]), bz),
					cells = cells,
					footprint = fp,
					width = side,
					side = side,
					rank = 0,
					layer = li,
					speed = layer.speed,
					section = section,
					size = size.id,
				})
			else
				used[fp] = nil -- no free spot: the outline stays free for another cloud
			end
		end
		for i = first, #mine do
			local c = mine[i]
			c.rank = (i - 0.5) / layer.count
			table.insert(out, c)
		end
	end
	-- Generate both fair-weather banks before drawing any more random numbers for storms.
	for li, layer in SkyData.LAYERS do
		layers[li] = {}
		fill(li, layer.base)
	end
	for li, layer in SkyData.LAYERS do
		fill(li, layer.count)
	end
	return out
end

-- Every cloud of the game's sky (SkyData.SEED), cached.
function SkyLogic.clouds(): { Cloud }
	if not clouds then
		clouds = SkyLogic.layout(SkyData.SEED)
	end
	return clouds :: { Cloud }
end

-- The highest cloud top above the camera, studs (the aurora stays over it).
function SkyLogic.ceiling(): number
	local top = 0
	for _, c in SkyLogic.clouds() do
		top = math.max(top, c.pos.Y + SkyData.THICK)
	end
	return top
end

-- Triangles in the whole set (the budget).
function SkyLogic.triCount(): number
	local count = 0
	for _, c in SkyLogic.clouds() do
		count += #SkyLogic.mesh(c.cells, c.section).tris
	end
	return count
end

-- How visible a cloud is at `dist` studs (horizontal) from the camera: 1, fading to 0 before the wrap.
function SkyLogic.fade(dist: number): number
	local L = SkyData.WRAP
	return 1 - math.clamp((dist - SkyData.FADE[1] * L) / ((SkyData.FADE[2] - SkyData.FADE[1]) * L), 0, 1)
end

-- Where a cloud's centre hangs at server time `t` for a camera at `cam` (XZ): its place in the world moved
-- by its layer's wind (`speed` studs per second along WIND), wrapped into the square of side 2 x WRAP
-- centred on the camera. The height is the caller's. Plain numbers throughout: a Vector3 is float32, and
-- with t about 1.8e9 its wind offset could only move in 512-stud steps (gate 7: clouds stood still, then
-- jumped).
function SkyLogic.place(pos: Vector3, cam: Vector3, t: number, speed: number): Vector3
	local u = SkyData.WIND.Unit
	local L = SkyData.WRAP
	local run = speed * t -- studs along the wind (a double: exact enough at any server time)
	local x = (pos.X + u.X * run - cam.X + L) % (2 * L) - L
	local z = (pos.Z + u.Z * run - cam.Z + L) % (2 * L) - L
	return Vector3.new(cam.X + x, pos.Y, cam.Z + z)
end

-- Spec rev 143: the walled rects of the zones that keep a clear sky (SkyData.CLEAR_ZONES).
local clearRects: { { minX: number, maxX: number, minZ: number, maxZ: number } }? = nil
local function rects(): { { minX: number, maxX: number, minZ: number, maxZ: number } }
	if not clearRects then
		local out = {}
		for _, id in SkyData.CLEAR_ZONES do
			local b = Biomes.byId[id]
			if b then
				local hx, hz = b.size.X / 2, b.size.Y / 2
				table.insert(
					out,
					{ minX = b.origin.X - hx, maxX = b.origin.X + hx, minZ = b.origin.Z - hz, maxZ = b.origin.Z + hz }
				)
			end
		end
		clearRects = out
	end
	return clearRects :: any
end

-- Spec rev 143: how much of a cloud shows when its centre hangs over world (x, z) and its outline reaches
-- `reach` studs from that centre: 0 while any of it is over a clear zone, 1 once its edge is CLEAR_MARGIN
-- or more away from every clear zone, linear between.
function SkyLogic.clear(x: number, z: number, reach: number): number
	local k = 1
	for _, r in rects() do
		local dx = math.max(r.minX - x, 0, x - r.maxX)
		local dz = math.max(r.minZ - z, 0, z - r.maxZ)
		local edge = math.sqrt(dx * dx + dz * dz) - reach
		k = math.min(k, math.clamp(edge / SkyData.CLEAR_MARGIN, 0, 1))
	end
	return k
end

-- How far a cloud's outline reaches from its centre, studs (the half-diagonal of its bounding square, a
-- little over): every section lies within it.
function SkyLogic.reach(c: Cloud): number
	return c.side * 0.71
end

-- Where a cloud's centre (the middle of its block) hangs in the world at server time `t` for a camera at
-- `cam`: its layer's wind round the camera (place), its underside its own altitude over `baseY` (the sky
-- rig's lagged height, Controllers/WeatherController).
function SkyLogic.centre(c: Cloud, cam: Vector3, t: number, baseY: number): Vector3
	local at = SkyLogic.place(c.pos, cam, t, c.speed)
	return Vector3.new(at.X, baseY + c.pos.Y + SkyData.THICK / 2, at.Z)
end

-- Owner 2026-12-10 (SkyData.KEEP_CLEAR): how much of a cloud shows whose block is centred at world `at` and
-- reaches `reach` studs round it: 0 while it is within KEEP_CLEAR_MARGIN of a landmark's envelope (so it
-- is gone before it touches), 1 once it is KEEP_CLEAR_FADE further off, linear in the distance between
-- (horizontal and vertical together, so a camera rising over the tree brings the clouds back smoothly too).
-- `volumes`: the landmarks (default SkyData.KEEP_CLEAR). Plain numbers, no allocation.
function SkyLogic.keepClear(at: Vector3, reach: number, volumes: { SkyData.Volume }?): number
	local k = 1
	local half = SkyData.THICK / 2
	local m = SkyData.KEEP_CLEAR_MARGIN
	for _, v in volumes or SkyData.KEEP_CLEAR do
		local dx, dz = at.X - v.centre.X, at.Z - v.centre.Z
		local dh = math.max(0, math.sqrt(dx * dx + dz * dz) - reach - v.radius - m)
		local dv = math.max(0, (at.Y - half) - (v.top + m), (v.bottom - m) - (at.Y + half))
		k = math.min(k, math.clamp(math.sqrt(dh * dh + dv * dv) / SkyData.KEEP_CLEAR_FADE, 0, 1))
	end
	return k
end

-- How much of a cloud centred at world `at` shows for a camera at `cam` (0..1): the edge fade, no cloud over
-- a clear-sky zone (rev 143) and none through a landmark (keepClear).
function SkyLogic.seen(c: Cloud, at: Vector3, cam: Vector3, volumes: { SkyData.Volume }?): number
	local reach = SkyLogic.reach(c)
	local dx, dz = at.X - cam.X, at.Z - cam.Z
	return math.min(
		SkyLogic.fade(math.sqrt(dx * dx + dz * dz)),
		SkyLogic.clear(at.X, at.Z, reach),
		SkyLogic.keepClear(at, reach, volumes)
	)
end

-- The fade step the client draws for a visibility (0..FADE_STEPS), and a shown cloud's Transparency at a
-- step (fully transparent at 0).
function SkyLogic.step(seen: number): number
	return math.round(math.clamp(seen, 0, 1) * SkyData.FADE_STEPS)
end

function SkyLogic.blend(current: number, shown: boolean, dt: number): number
	return math.clamp(current + (if shown then dt else -dt) / SkyData.FADE_TIME, 0, 1)
end

-- Dark, fully overcast skies need less sky colour bleeding through their underside.
function SkyLogic.storm(share: number, tint: Color3): number
	return math.clamp((share - 0.7) / 0.3, 0, 1) * math.clamp((0.35 - math.max(tint.R, tint.G, tint.B)) / 0.18, 0, 1)
end

function SkyLogic.alpha(step: number, storm: number?): number
	local transparency = SkyData.TRANSPARENCY + (SkyData.STORM_TRANSPARENCY - SkyData.TRANSPARENCY) * (storm or 0)
	return 1 - (1 - transparency) * step / SkyData.FADE_STEPS
end

function SkyLogic.coverage(li: number, share: number, low: boolean): number
	local layer = SkyData.LAYERS[li]
	local extra = math.clamp((share - SkyData.FAIR_SHARE) / (1 - SkyData.FAIR_SHARE), 0, 1)
	return (share * layer.base + extra * (layer.count - layer.base))
		* (if low then SkyData.LOW_SHARE else 1)
		/ layer.count
end

function SkyLogic.shows(c: Cloud, share: number, low: boolean): boolean
	return c.rank < SkyLogic.coverage(c.layer, share, low)
end

return SkyLogic
