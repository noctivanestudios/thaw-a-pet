--!strict
-- Part kit for PetBuilder. Pets are built from cubes and rectangles only (owner 2026-12-04: "not
-- ovals or balls"): Block parts, plus Wedges where a slope reads better (ears, beaks, fins, spikes).
-- No SpecialMesh, Ball or Cylinder. Round masses (bodies, heads) are stepped boxes: a wide slab and
-- a tall core whose union is a box with every edge stepped in (a bevelled, voxel-like silhouette).
--
-- Pet space: x right, y up, the pet faces -Z; `V(x, y, f)` and `T(x, y, f)` take "f" as forwards so
-- recipes read naturally. Pure Instance construction, no services, so it runs the same on server,
-- client, in tests and under Lune (offline pet audit: read `part.CFrame.Position`, never
-- `part.Position`).

local Kit = {}

export type Shape = "block" | "wedge"
-- "b" body, "s" secondary, "a" accent, "eye", "shine", "rim" or a literal colour ("fixed")
export type Paint = string | Color3
-- nil = matte, "neon" = glowing, "glass" = see-through, "shiny" = reflective, "mark" = matte, but a
-- marking the variants keep: opaque and only about a third of the tint (PetBuilder applyVariant),
-- "solid" = matte and never see-through (it takes the variant's full tint)
export type Finish = string?

export type Rec = {
	part: BasePart,
	shape: Shape,
	role: string,
	finish: string?,
	-- where a hand-made part was drawn before Kit.settle moved it (PetParts/FiveStarForms)
	drawn: { cf: CFrame, size: Vector3 }?,
}

export type Eye = { cf: CFrame, d: number, part: BasePart }

export type Anatomy = {
	body: CFrame,
	bodySize: Vector3,
	head: CFrame,
	headSize: Vector3,
	-- rear attachment of the tail, pet orientation; tailScale sizes the tail; tailMode picks its pose
	tailBase: CFrame,
	tailScale: number,
	tailMode: string,
	tailTip: Vector3,
	neck: CFrame,
	neckR: number,
	hold: Vector3,
	feet: { CFrame },
	wingRoot: Vector3, -- right shoulder; mirror x for the left
	wingScale: number,
	earTips: { Vector3 },
	eyes: { Eye },
	eyeMode: string, -- "front" | "side" | "top" | "fixed"
	eyeScale: number,
	eyeSpread: number,
	eyeY: number,
	eyePos: { CFrame }, -- explicit eye frames when eyeMode == "fixed"
	nose: Vector3,
	-- head-local height of the top of the snout (the eyes stay above it); -inf without one
	snoutTop: number,
	segs: { { cf: CFrame, size: Vector3 } },
	-- `fold`: a bent wing's outer half (panel x > 0) turned by it, in the panel's own frame
	wingFrames: { { cf: CFrame, size: Vector3, fold: CFrame? } },
	joints: { Vector3 },
	shell: CFrame?,
	shellSize: Vector3?,
	ground: number,
	size: number, -- characteristic length (studs at scale 1) for sizing fx
	defaults: { [string]: string },
}

export type Ctx = {
	model: Model,
	pal: { [string]: Color3 },
	recs: { Rec },
	p: { [string]: any },
	has: { [string]: boolean },
	flags: { [string]: any },
	plan: string,
	speciesId: string,
	count: { [string]: number },
	-- rig group -> pivot in pet space (Kit.rig; PetBuilder writes it to the model)
	rigs: { [string]: Vector3 },
}

-- Spec rev 148 (BST-00): a body plan and an fx handler, typed here so the per-family plan and fx
-- modules (PetParts/Plans*.luau, PetParts/Fx*.luau) need neither Plans nor Fx.
export type PlanFn = (ctx: Ctx, A: Anatomy) -> ()
export type FxHandler = {
	pre: ((ctx: Ctx) -> ())?, -- build flags before the plan runs
	shape: ((ctx: Ctx, A: Anatomy) -> ())?, -- after the plan, before the eyes
	post: ((ctx: Ctx, A: Anatomy) -> ())?, -- last, on the finished anatomy
}

local rad = math.rad

Kit.C = {
	eye = Color3.fromHex("#1E1A26"),
	shine = Color3.fromHex("#FFFFFF"),
	rim = Color3.fromHex("#EFE8D8"),
	white = Color3.fromHex("#F4F1EA"),
	ivory = Color3.fromHex("#F1E6CC"),
	dark = Color3.fromHex("#2A2530"),
	gold = Color3.fromHex("#F2C14E"),
	goldDeep = Color3.fromHex("#C98F1E"),
	leaf = Color3.fromHex("#6FB04A"),
	moss = Color3.fromHex("#7FA65A"),
	pink = Color3.fromHex("#F29BB2"),
	red = Color3.fromHex("#D9473F"),
	flameO = Color3.fromHex("#FF8A2B"),
	flameY = Color3.fromHex("#FFD24A"),
	flameR = Color3.fromHex("#FF5A36"),
	star = Color3.fromHex("#FFF0A8"),
	auroraG = Color3.fromHex("#6FF2C0"),
	auroraC = Color3.fromHex("#6FD8FF"),
	auroraV = Color3.fromHex("#C49BFF"),
	pearl = Color3.fromHex("#F7EEF4"),
	stone = Color3.fromHex("#D8CDB6"),
	smoke = Color3.fromHex("#B9B4B0"),
	crystal = Color3.fromHex("#A77BEA"),
	amber = Color3.fromHex("#FFB320"),
	teal = Color3.fromHex("#4FF0D2"),
	blueFace = Color3.fromHex("#5DA9E8"),
}

-- step of a stepped mass (bodies, heads) as a share of its smallest side
Kit.BEVEL = 0.12
-- same-facing parallel faces closer than FLUSH z-fight; such a face is moved to STEP from the other
Kit.FLUSH = 0.03
Kit.STEP = 0.045

-- pet-space vector / CFrame with f = forwards (-Z)
function Kit.V(x: number, y: number, f: number): Vector3
	return Vector3.new(x, y, -f)
end

function Kit.T(x: number, y: number, f: number): CFrame
	return CFrame.new(x, y, -f)
end

-- degrees: pitch > 0 lifts the nose, yaw > 0 turns to the pet's left, roll > 0 lifts its right side
function Kit.R(pitch: number, yaw: number, roll: number): CFrame
	return CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
end

function Kit.lum(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

-- a frame at `pos` whose Y axis points along `dir` (robust for any direction)
function Kit.alongY(pos: Vector3, dir: Vector3, hint: Vector3?): CFrame
	local y = if dir.Magnitude > 1e-6 then dir.Unit else Vector3.yAxis
	local h = hint or Vector3.new(0, 0, -1)
	if math.abs(y:Dot(h.Unit)) > 0.95 then
		h = if math.abs(y.X) < 0.9 then Vector3.xAxis else Vector3.zAxis
	end
	local x = h:Cross(y).Unit
	local z = x:Cross(y).Unit
	return CFrame.fromMatrix(pos, x, y, z)
end

-- a frame with explicit X axis and an approximate Y axis (orthonormalised)
function Kit.frame(pos: Vector3, xAxis: Vector3, yHint: Vector3): CFrame
	local x = xAxis.Unit
	local z = x:Cross(yHint).Unit
	local y = z:Cross(x).Unit
	return CFrame.fromMatrix(pos, x, y, z)
end

-- a frame at `pos` looking along `look` (-Z) with `up` as the up hint
function Kit.facing(pos: Vector3, look: Vector3, up: Vector3): CFrame
	local z = -look.Unit
	local x = up:Cross(z)
	if x.Magnitude < 1e-4 then
		x = Vector3.new(0, 0, 1):Cross(z)
		if x.Magnitude < 1e-4 then
			x = Vector3.xAxis
		end
	end
	x = x.Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix(pos, x, y, z)
end

local function axis(v: Vector3, i: number): number
	return if i == 1 then v.X elseif i == 2 then v.Y else v.Z
end

local function unitAxis(i: number): Vector3
	return if i == 1 then Vector3.xAxis elseif i == 2 then Vector3.yAxis else Vector3.zAxis
end

local function withAxis(v: Vector3, i: number, value: number): Vector3
	return if i == 1
		then Vector3.new(value, v.Y, v.Z)
		elseif i == 2 then Vector3.new(v.X, value, v.Z)
		else Vector3.new(v.X, v.Y, value)
end

-- stepped masses ------------------------------------------------------------------------------------

-- the step (studs) of a stepped mass of `size`; `bevel` is a share of the smallest side
function Kit.stepOf(size: Vector3, bevel: number?): number
	local b = bevel or Kit.BEVEL
	if b <= 0 then
		return 0
	end
	return math.clamp(b * math.min(size.X, size.Y, size.Z), 0.04, 0.4)
end

-- the two boxes of a stepped mass: a wide slab (full width and length, height less two steps) and
-- a tall core (full height, width and length less two steps); `c` 0 gives one plain box
function Kit.steps(size: Vector3, c: number): (Vector3, Vector3?)
	if c <= 0 then
		return size, nil
	end
	return Vector3.new(size.X, size.Y - 2 * c, size.Z), Vector3.new(size.X - 2 * c, size.Y, size.Z - 2 * c)
end

-- A point on a main face of the stepped mass (cf, size): the face of its bounding box that a ray
-- from the centre along the local direction `dir` leaves through, with the point clamped onto the
-- part of that face that is really there (the slab's sides and front, the core's top and bottom)
-- less `margin`. Returns the point, the outward normal, the face frame (Y = normal; X along the
-- mass's right, or its forwards on a side face), the half extents of the face region along the
-- frame's X and Z, and the centre of the face.
function Kit.face(
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	bevel: number?,
	margin: number?
): (Vector3, Vector3, CFrame, number, number, Vector3)
	local h = size / 2
	local d = if dir.Magnitude > 1e-9 then dir.Unit else Vector3.yAxis
	local c = Kit.stepOf(size, bevel)
	-- the bounding-box face the ray leaves through
	local k, best = 3, -1
	for i = 1, 3 do
		local q = math.abs(axis(d, i)) / axis(h, i)
		if q > best then
			k, best = i, q
		end
	end
	local s = if axis(d, k) >= 0 then 1 else -1
	local p = d * (axis(h, k) / math.abs(axis(d, k)))
	-- the real face region: X/Z faces belong to the slab (y within h.Y - c), Y faces to the core
	local m = margin or 0
	local limit =
		Vector3.new(if k == 2 then h.X - c else h.X, if k == 2 then h.Y else h.Y - c, if k == 2 then h.Z - c else h.Z)
	local clamped = p
	for i = 1, 3 do
		if i ~= k then
			local lim = math.max(axis(limit, i) - m, 0)
			clamped = withAxis(clamped, i, math.clamp(axis(clamped, i), -lim, lim))
		end
	end
	local nLocal = unitAxis(k) * s
	-- in-plane axes: X along the mass's right (forwards on a side face)
	local xi = if k == 1 then 3 else 1
	local zi = 6 - k - xi
	local xLocal = unitAxis(xi) * (if k == 1 then -1 else 1)
	local pos = cf * clamped
	local n = cf:VectorToWorldSpace(nLocal)
	local xw = cf:VectorToWorldSpace(xLocal)
	local frame = CFrame.fromMatrix(pos, xw, n, xw:Cross(n))
	local centre = cf * (nLocal * axis(h, k))
	return pos, n, frame, math.max(axis(limit, xi) - m, 0), math.max(axis(limit, zi) - m, 0), centre
end

-- point on a main face of a stepped mass (cf, size) along local direction `dir`
function Kit.surf(cf: CFrame, size: Vector3, dir: Vector3, bevel: number?): Vector3
	local p = Kit.face(cf, size, dir, bevel)
	return p
end

-- outward face normal at the point Kit.surf would return
function Kit.normal(cf: CFrame, size: Vector3, dir: Vector3, bevel: number?): Vector3
	local _, n = Kit.face(cf, size, dir, bevel)
	return n
end

-- frame lying flat on that face (Y along the normal), sunk by `inset` studs
function Kit.onSurf(cf: CFrame, size: Vector3, dir: Vector3, inset: number?, bevel: number?): CFrame
	local _, n, frame = Kit.face(cf, size, dir, bevel)
	return frame - n * (inset or 0)
end

local function uniqueName(ctx: Ctx, name: string): string
	local n = (ctx.count[name] or 0) + 1
	ctx.count[name] = n
	return if n == 1 then name else name .. n
end

local function paintOf(ctx: Ctx, paint: Paint): (Color3, string)
	if typeof(paint) == "Color3" then
		return paint :: Color3, "fixed"
	end
	local key = paint :: string
	local c = ctx.pal[key]
	assert(c, `unknown paint {key}`)
	return c, key
end

-- the faces a Wedge really has, as {axis, sign}: its bottom (-Y), back (+Z) and the two triangular
-- sides; its slope is never parallel to a box face
local WEDGE_FACES = { { 1, 1 }, { 1, -1 }, { 2, -1 }, { 3, 1 } }

local function hasFace(shape: Shape, i: number, s: number): boolean
	if shape ~= "wedge" then
		return true
	end
	for _, f in WEDGE_FACES do
		if f[1] == i and f[2] == s then
			return true
		end
	end
	return false
end

local function axisVec(cf: CFrame, i: number): Vector3
	return if i == 1 then cf.XVector elseif i == 2 then cf.YVector else cf.ZVector
end

-- corners of the face (axis i, sign s) of a part, in order around the face: four for a box face,
-- three for a wedge's triangular side (its top front corner is cut away)
local CORNERS_2D = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }

local function faceVerts(cf: CFrame, size: Vector3, shape: Shape, i: number, s: number): { Vector3 }
	local h = size / 2
	local a = if i == 1 then 2 else 1
	local b = if i == 3 then 2 else 3
	local out = {}
	for _, uv in CORNERS_2D do
		local v = withAxis(withAxis(withAxis(Vector3.zero, i, s), a, uv[1]), b, uv[2])
		if not (shape == "wedge" and i == 1 and v.Y > 0 and v.Z < 0) then
			table.insert(out, cf * (v * h))
		end
	end
	return out
end

-- how deep two convex polygons lying in planes with normal n overlap when seen along n: the
-- smallest overlap of their projections over the edge normals of both (<= 0 when apart)
local function overlapDepth(a: { Vector3 }, b: { Vector3 }, n: Vector3): number
	local best = math.huge
	for _, poly in { a, b } do
		for k = 1, #poly do
			local ax = n:Cross(poly[k % #poly + 1] - poly[k])
			if ax.Magnitude < 1e-9 then
				continue
			end
			ax = ax.Unit
			local lo1, hi1, lo2, hi2 = math.huge, -math.huge, math.huge, -math.huge
			for _, v in a do
				local x = v:Dot(ax)
				lo1, hi1 = math.min(lo1, x), math.max(hi1, x)
			end
			for _, v in b do
				local x = v:Dot(ax)
				lo2, hi2 = math.min(lo2, x), math.max(hi2, x)
			end
			best = math.min(best, math.min(hi1, hi2) - math.max(lo1, lo2))
		end
	end
	return best
end

-- the offset (along n) nearest `mine` that stays `gap` clear of every plane in `planes`, or nil;
-- growing the part comes first (moving a face inwards could pull it off what it rests on)
local function clearOf(planes: { number }, mine: number, gap: number, minDelta: number): number?
	local best, bestCost = nil, math.huge
	for _, p in planes do
		for _, cand in { p + Kit.STEP, p - Kit.STEP } do
			local ok = cand - mine >= minDelta
			for _, q in planes do
				if math.abs(cand - q) < gap - 1e-6 then
					ok = false
					break
				end
			end
			local cost = math.abs(cand - mine) + (if cand < mine then 10 else 0)
			if ok and cost < bestCost then
				best, bestCost = cand, cost
			end
		end
	end
	return best
end

-- When a face of the new part lies in the same plane as (within FLUSH of), faces the same way as
-- and overlaps a face of an earlier part (any part with a parallel face, also one turned about the
-- face normal), the two would z-fight: move the new face to the nearest offset STEP clear of every
-- such plane (FLUSH clear when the planes crowd), keeping the part at least 0.05 thick.
local function unflush(ctx: Ctx, shape: Shape, cf: CFrame, size: Vector3): (CFrame, Vector3)
	for _ = 1, 4 do
		local moved = false
		for i = 1, 3 do
			for _, s in { 1, -1 } do
				if not hasFace(shape, i, s) then
					continue
				end
				local n = axisVec(cf, i) * s
				local mine = cf.Position:Dot(n) + axis(size, i) / 2
				local poly: { Vector3 }? = nil
				local planes: { number } = {}
				local flush = false
				for _, rec in ctx.recs do
					local o = rec.part
					local ocf = o.CFrame
					for j = 1, 3 do
						local dot = axisVec(ocf, j):Dot(n)
						if math.abs(dot) > 0.9999 then
							local os = if dot > 0 then 1 else -1
							local theirs = ocf.Position:Dot(n) + axis(o.Size, j) / 2
							if hasFace(rec.shape, j, os) and math.abs(theirs - mine) < Kit.STEP + Kit.FLUSH then
								poly = poly or faceVerts(cf, size, shape, i, s)
								local other = faceVerts(ocf, o.Size, rec.shape, j, os)
								if overlapDepth(poly :: { Vector3 }, other, n) > 0.005 then
									table.insert(planes, theirs)
									flush = flush or math.abs(theirs - mine) < Kit.FLUSH
								end
							end
							break
						end
					end
				end
				if flush then
					local minDelta = 0.05 - axis(size, i)
					local target = clearOf(planes, mine, Kit.STEP, minDelta)
						or clearOf(planes, mine, Kit.FLUSH + 0.002, minDelta)
					if target then
						local delta = target - mine
						size = withAxis(size, i, axis(size, i) + delta)
						cf = cf + n * (delta / 2)
						moved = true
					end
				end
			end
		end
		if not moved then
			break
		end
	end
	return cf, size
end

-- the mean of a polygon's corners
local function polyMid(poly: { Vector3 }): Vector3
	local sum = Vector3.zero
	for _, v in poly do
		sum += v
	end
	return sum / #poly
end

-- area of a convex polygon given in order around it
local function polyArea(poly: { Vector3 }): number
	local sum = Vector3.zero
	for k = 1, #poly do
		sum += poly[k]:Cross(poly[k % #poly + 1])
	end
	return sum.Magnitude / 2
end

-- The z-fight guard for hand-made parts (PetParts/FiveStarForms), which must keep their drawn look
-- and their drawn layering. Where a face of the new part lies within FLUSH (or `closest`) of a
-- same-facing face of an earlier part that it overlaps, both faces on that axis move to the cheapest
-- place clear of every such face: at least `closest` (the least gap, in build units, that still
-- reads clear at the built size), preferably FLUSH + 0.002, then 0.026; on the side each face was
-- drawn on against the earlier part's drawn place (`rec.drawn`; exactly flush, the smaller face in
-- front) unless `alike(rec)` says the two parts look the same there; with at least half the drawn
-- thickness. The cost is the distance moved, plus 0.05 for each smaller gap and 1 for each drawn
-- side given up, so a face keeps every drawn side it can. Kit.add's rule (STEP clear, growing first)
-- would hide markings under grown panels and thicken details.
function Kit.settle(
	ctx: Ctx,
	shape: Shape,
	cf: CFrame,
	size: Vector3,
	closest: number?,
	alike: ((Rec) -> boolean)?
): (CFrame, Vector3)
	local drawnCf, drawnSize = cf, size
	local least = closest or 0.026
	local gaps = { math.max(Kit.FLUSH + 0.002, least), math.max(0.026, least), least }
	local near = math.max(Kit.FLUSH, least)
	local window = gaps[1] + near + 0.04
	for _ = 1, 4 do
		local moved = false
		for i = 1, 3 do
			local axisN = axisVec(cf, i)
			local centre = cf.Position:Dot(axisN)
			local half = axis(size, i) / 2
			-- the two faces on this axis, in coordinates along it: where they are, and the earlier faces
			-- each must keep clear of, with the side (+1 beyond, -1 short of) it was drawn on (0: either)
			local at: { [number]: number } = { [1] = centre + half, [-1] = centre - half }
			local planes: { [number]: { number } } = { [1] = {}, [-1] = {} }
			local sides: { [number]: { number } } = { [1] = {}, [-1] = {} }
			local flush = false
			for _, s in { 1, -1 } do
				if not hasFace(shape, i, s) then
					continue
				end
				local n = axisN * s
				local mine = s * at[s]
				local poly: { Vector3 }? = nil
				local drawnPoly = faceVerts(drawnCf, drawnSize, shape, i, s)
				-- how far a face lies in front of this one: a nearly parallel face is measured at both
				-- faces' middles, each along its own normal, and the nearer reading counts
				local function ahead(verts: { Vector3 }, other: { Vector3 }, on: Vector3): number
					local a, b = polyMid(verts), polyMid(other)
					local x, y = on:Dot(b) - on:Dot(a), n:Dot(b) - n:Dot(a)
					return if math.abs(x) < math.abs(y) then x else y
				end
				for _, rec in ctx.recs do
					local o = rec.part
					local ocf = o.CFrame
					for j = 1, 3 do
						local dot = axisVec(ocf, j):Dot(n)
						if math.abs(dot) > 0.9999 then
							local os = if dot > 0 then 1 else -1
							local theirs = ocf.Position:Dot(n) + axis(o.Size, j) / 2
							if hasFace(rec.shape, j, os) and math.abs(theirs - mine) < window then
								poly = poly or faceVerts(cf, size, shape, i, s)
								local other = faceVerts(ocf, o.Size, rec.shape, j, os)
								if overlapDepth(poly :: { Vector3 }, other, n) > 0.005 then
									local on = axisVec(ocf, j) * os
									theirs = mine + ahead(poly :: { Vector3 }, other, on)
									local side = 0
									if not (alike and alike(rec)) then
										local d = rec.drawn
										local was = if d
											then ahead(drawnPoly, faceVerts(d.cf, d.size, rec.shape, j, os), on)
											else ahead(drawnPoly, other, on)
										side = if was < -1e-4
											then 1
											elseif was > 1e-4 then -1
											elseif polyArea(poly :: { Vector3 }) <= polyArea(other) then 1
											else -1
									end
									table.insert(planes[s], s * theirs)
									table.insert(sides[s], s * side)
									flush = flush
										or (
											if side == 0
												then math.abs(mine - theirs) < near
												else side * (mine - theirs) < near
										)
								end
							end
							break
						end
					end
				end
			end
			if not flush then
				continue
			end
			local thick = at[1] - at[-1]
			local minT = math.min(thick, math.max(0.01, 0.5 * axis(drawnSize, i)))
			-- what a place costs a face (nil: not clear of every face)
			local function cost(s: number, x: number): number?
				local c = math.abs(x - at[s])
				local gap = math.huge
				for k, q in planes[s] do
					local d = x - q
					if math.abs(d) < least - 1e-6 then
						return nil
					end
					gap = math.min(gap, math.abs(d))
					if sides[s][k] * d < 0 then
						c += 1
					end
				end
				if gap < gaps[1] - 1e-6 then
					c += 0.05
				end
				if gap < gaps[2] - 1e-6 then
					c += 0.05
				end
				return c
			end
			-- the places worth trying: where each face is, clear of each earlier face at each gap, and
			-- the other face's places at the current and at the least thickness
			local own: { [number]: { number } } = { [1] = { at[1] }, [-1] = { at[-1] } }
			for _, s in { 1, -1 } do
				for _, q in planes[s] do
					for _, gap in gaps do
						table.insert(own[s], q + gap)
						table.insert(own[s], q - gap)
					end
				end
			end
			local tries: { [number]: { number } } = { [1] = table.clone(own[1]), [-1] = table.clone(own[-1]) }
			for _, b in own[-1] do
				table.insert(tries[1], b + thick)
				table.insert(tries[1], b + minT)
			end
			for _, t in own[1] do
				table.insert(tries[-1], t - thick)
				table.insert(tries[-1], t - minT)
			end
			local priced: { [number]: { { x: number, c: number } } } = { [1] = {}, [-1] = {} }
			for _, s in { 1, -1 } do
				for _, x in tries[s] do
					local c = cost(s, x)
					if c then
						table.insert(priced[s], { x = x, c = c })
					end
				end
			end
			local top, bottom, best = at[1], at[-1], math.huge
			for _, t in priced[1] do
				for _, b in priced[-1] do
					if t.x - b.x >= minT - 1e-9 and t.c + b.c < best then
						top, bottom, best = t.x, b.x, t.c + b.c
					end
				end
			end
			if math.abs(top - at[1]) > 1e-6 or math.abs(bottom - at[-1]) > 1e-6 then
				size = withAxis(size, i, top - bottom)
				cf = cf + axisN * ((top + bottom) / 2 - centre)
				moved = true
			end
		end
		if not moved then
			break
		end
	end
	return cf, size
end

-- the parts each open Kit.pair side has added (innermost last)
local pairLogs: { { Rec } } = {}

-- forgets any pair left open by a build that errored
function Kit.newBuild()
	table.clear(pairLogs)
end

function Kit.add(
	ctx: Ctx,
	shape: Shape,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	finish: Finish
): BasePart
	local part = Instance.new("Part")
	part.Shape = if shape == "wedge" then Enum.PartType.Wedge else Enum.PartType.Block
	local color, role = paintOf(ctx, paint)
	part.Name = uniqueName(ctx, name)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	local fit = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	local at, sized = unflush(ctx, shape, cf, fit)
	part.Size = sized
	part.CFrame = at
	if finish == "neon" then
		part.Material = Enum.Material.Neon
	elseif finish == "glass" then
		part.Transparency = 0.35
		part.Reflectance = 0.15
	elseif finish == "shiny" then
		part.Reflectance = 0.2
	end
	part.Parent = ctx.model
	local rec: Rec = { part = part :: BasePart, shape = shape, role = role, finish = finish }
	table.insert(ctx.recs, rec)
	local log = pairLogs[#pairLogs]
	if log then
		table.insert(log, rec)
	end
	return part
end

-- a box centred on `cf`
function Kit.box(ctx: Ctx, name: string, paint: Paint, cf: CFrame, size: Vector3, finish: Finish): BasePart
	return Kit.add(ctx, "block", name, paint, cf, size, finish)
end
Kit.block = Kit.box

-- The z-fight guard in Kit.add clears a flush face by growing the part, which changes the outline
-- of a part whose outline is its look (an eye grown wider or taller, a highlight past its eye's
-- edge). Kit.snug finds where a group of such boxes can sit as drawn: the offset along their
-- shared local X or Y, in 0.015 steps up to STEP + FLUSH, at which the guard leaves the X and Y size
-- of every box alone (the guard may still change their depth). `boxes` are {cf, size} in world
-- space, one rotation for all; the offset applies on the right of each cf. On X the shift towards
-- `inward` (a world direction, the centre line from the part) comes first, so mirrored twins shift
-- as mirror images; on Y down comes first. The identity when nothing needs moving or nothing helps;
-- the second value is false when nothing helps.
function Kit.snug(ctx: Ctx, boxes: { { cf: CFrame, size: Vector3 } }, inward: Vector3?): (CFrame, boolean)
	local function keeps(off: CFrame): boolean
		for _, b in boxes do
			local fit = b.size:Max(Vector3.one * 0.05)
			local _, sized = unflush(ctx, "block", b.cf * off, fit)
			if math.abs(sized.X - fit.X) > 1e-4 or math.abs(sized.Y - fit.Y) > 1e-4 then
				return false
			end
		end
		return true
	end
	if #boxes == 0 or keeps(CFrame.identity) then
		return CFrame.identity, true
	end
	local right = boxes[1].cf.RightVector
	local xFirst = if inward and right:Dot(inward) < 0 then -1 else 1
	for i = 1, 5 do
		local step = 0.015 * i
		for _, off in
			{
				Vector3.new(xFirst * step, 0, 0),
				Vector3.new(-xFirst * step, 0, 0),
				Vector3.new(0, -step, 0),
				Vector3.new(0, step, 0),
			}
		do
			local at = CFrame.new(off)
			if keeps(at) then
				return at, true
			end
		end
	end
	return CFrame.identity, false
end

-- A stepped mass (bodies, heads, big round parts): the slab is `name`, the core `name .. "Core"`.
-- Returns the slab. `bevel` 0 builds one plain box.
function Kit.mass(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	finish: Finish,
	bevel: number?
): BasePart
	local slab, core = Kit.steps(size, Kit.stepOf(size, bevel))
	local part = Kit.box(ctx, name, paint, cf, slab, finish)
	if core then
		Kit.box(ctx, name .. "Core", paint, cf, core, finish)
	end
	return part
end

-- right-angle wedge: full bottom and back (+Z) faces, the slope faces forwards (-Z) and up
function Kit.wedge(ctx: Ctx, name: string, paint: Paint, cf: CFrame, size: Vector3, finish: Finish): BasePart
	return Kit.add(ctx, "wedge", name, paint, cf, size, finish)
end

-- a square-section limb from p0 to p1 (side `d`, or `d` x `depth`), each end running `d` x 0.2 past
-- its point so neighbouring segments overlap at the joint
function Kit.seg(
	ctx: Ctx,
	name: string,
	paint: Paint,
	p0: Vector3,
	p1: Vector3,
	d: number,
	finish: Finish,
	_shape: string?,
	depth: number?
): BasePart
	local mid = (p0 + p1) / 2
	local dir = p1 - p0
	local cf = Kit.alongY(mid, dir)
	return Kit.box(ctx, name, paint, cf, Vector3.new(d, dir.Magnitude + d * 0.4, depth or d), finish)
end

-- a post standing on the ground from y0 up to y1 at (x, z) (pet space, z = -forwards)
function Kit.post(
	ctx: Ctx,
	name: string,
	paint: Paint,
	x: number,
	z: number,
	y0: number,
	y1: number,
	d: number,
	depth: number?
): BasePart
	return Kit.box(ctx, name, paint, CFrame.new(x, (y0 + y1) / 2, z), Vector3.new(d, y1 - y0, depth or d))
end

-- flat plate from p0 to p1 (its long axis), thin along `normal`
function Kit.plate(
	ctx: Ctx,
	name: string,
	paint: Paint,
	p0: Vector3,
	p1: Vector3,
	normal: Vector3,
	width: number,
	thick: number,
	finish: Finish
): BasePart
	local dir = p1 - p0
	local y = dir.Unit
	local z = normal - y * normal:Dot(y)
	if z.Magnitude < 1e-4 then
		z = Kit.alongY(Vector3.zero, y).ZVector
	end
	z = z.Unit
	local x = y:Cross(z)
	local cf = CFrame.fromMatrix((p0 + p1) / 2, x, y, z)
	return Kit.box(ctx, name, paint, cf, Vector3.new(width, dir.Magnitude + width * 0.1, thick), finish)
end

-- tapering chain of square segments through `pts`; returns the parts
-- `p0` moved in towards the centre line of the box (cf, size), sideways only, until the end at `p0`
-- of a Kit.seg limb from it to `p1` (side `d`) lies inside the box by `margin`: a shoulder set into
-- a body never pokes a corner out of its side (owner 2026-12-05: the squirrel's arms stuck out of the
-- body at the top). Returns `p0` unchanged when it already fits. With `core` (the tall core of a
-- stepped mass, Kit.steps) a corner also fits inside the core, so a shoulder above the slab's top
-- still finds a seat (Codex pet review 2026-12-10: the Lumenbark Bear's shoulders found none, and
-- their corners stuck out of its flanks).
function Kit.seat(
	cf: CFrame,
	size: Vector3,
	p0: Vector3,
	p1: Vector3,
	d: number,
	margin: number?,
	core: Vector3?
): Vector3
	local m = margin or 0.04
	local half = size / 2 - Vector3.new(m, m, m)
	local coreHalf = if core then core / 2 - Vector3.new(m, m, m) else nil
	local function within(c: Vector3, h: Vector3): boolean
		return math.abs(c.X) <= h.X and math.abs(c.Y) <= h.Y and math.abs(c.Z) <= h.Z
	end
	local function fits(q: Vector3): boolean
		local dir = p1 - q
		local frame = Kit.alongY((q + p1) / 2, dir)
		local hl = dir.Magnitude / 2 + d * 0.2
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local c = cf:PointToObjectSpace(frame * Vector3.new(sx * d / 2, -hl, sz * d / 2))
				if not within(c, half) and not (coreHalf and within(c, coreHalf)) then
					return false
				end
			end
		end
		return true
	end
	local onLine = cf:PointToWorldSpace(Vector3.new(0, cf:PointToObjectSpace(p0).Y, cf:PointToObjectSpace(p0).Z))
	local STEPS = 24
	for k = 0, STEPS do
		local q = p0:Lerp(onLine, k / STEPS)
		if fits(q) then
			return q
		end
	end
	return p0
end

function Kit.chain(
	ctx: Ctx,
	name: string,
	paint: Paint,
	pts: { Vector3 },
	d0: number,
	d1: number,
	finish: Finish
): { BasePart }
	local out = {}
	local n = #pts - 1
	for i = 1, n do
		local t = if n > 1 then (i - 1) / (n - 1) else 0
		local d = d0 + (d1 - d0) * t
		table.insert(out, Kit.seg(ctx, name, paint, pts[i], pts[i + 1], d, finish))
	end
	return out
end

-- flat square patch lying on a main face of a stepped mass, kept inside that face and standing
-- 0.04 proud of it (w across, l along the face frame's Z)
function Kit.patch(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	w: number,
	l: number?,
	finish: Finish,
	bevel: number?,
	throughFlanks: boolean?
): BasePart
	local len = l or w
	local pos, _, frame, hx, hz, centre = Kit.face(cf, size, dir, bevel)
	-- Leave clearance from the stepped upper edge: unflush would otherwise lift a
	-- flush inlay through the shoulder, exposing its bridge in front and rear views.
	if throughFlanks then
		hz -= Kit.STEP
	end
	local wx = math.min(w, 2 * hx)
	local lz = math.min(len, 2 * hz)
	-- keep the whole patch on the face region (centred on the face plane: half its thickness
	-- stands proud)
	local off = pos - centre
	local u = math.clamp(off:Dot(frame.XVector), -(hx - wx / 2), hx - wx / 2)
	local v = math.clamp(off:Dot(frame.ZVector), -(hz - lz / 2), hz - lz / 2)
	local at = frame.Rotation + (centre + frame.XVector * u + frame.ZVector * v)
	if throughFlanks then
		return Kit.box(ctx, name, paint, at - frame.YVector * (size.X / 2), Vector3.new(wx, size.X + 0.08, lz), finish)
	end
	return Kit.box(ctx, name, paint, at, Vector3.new(wx, 0.08, lz), finish)
end

-- spike from a face point outwards along the normal (plus a lean): a wedge whose back runs up the
-- spike's rear edge, so from the side it reads as a pointed triangle
function Kit.spike(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	len: number,
	w: number,
	lean: Vector3?,
	finish: Finish,
	bevel: number?
): BasePart
	local p, n = Kit.face(cf, size, dir, bevel, w * 0.5)
	return Kit.spikeAt(ctx, name, paint, p, (n + (lean or Vector3.zero)).Unit, cf, len, w, finish)
end

-- a spike standing at the point `p` along the unit direction `out`, its flat back towards the
-- back of `cf` (a wedge, sunk 0.3 w into the surface)
function Kit.spikeAt(
	ctx: Ctx,
	name: string,
	paint: Paint,
	p: Vector3,
	out: Vector3,
	cf: CFrame,
	len: number,
	w: number,
	finish: Finish
): BasePart
	local base = p - out * (w * 0.3)
	local tip = p + out * len
	local back = -cf.LookVector
	back = back - out * back:Dot(out)
	if back.Magnitude < 1e-3 then
		back = cf.UpVector - out * cf.UpVector:Dot(out)
	end
	back = back.Unit
	local x = out:Cross(back)
	local frame = CFrame.fromMatrix((base + tip) / 2, x, out, back)
	return Kit.wedge(ctx, name, paint, frame, Vector3.new(w, (tip - base).Magnitude, w * 1.1), finish)
end

-- `cf` mirrored across the pet's centre plane (x = 0), turned about its own X so it stays a proper
-- frame: a box or a wedge (symmetric about its own X) lands exactly on the mirror image
function Kit.mirror(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

-- how far the z-fight guard can move a part's centre (it grows faces outwards, a STEP at a time)
-- plus slack: a right part centred closer than this to its left twin's mirror image is that twin,
-- nudged (its size may have grown by several steps)
local SNAP_POS = 0.12

-- Calls fn(-1) for the left and fn(1) for the right side, then lays every right part exactly on the
-- mirror image of its left twin (the same call order). Owner report 2026-12-04 (the hootlet's face
-- disc plates, the beaver's feet): the z-fight guard in Kit.add moved whichever twin came second
-- when the two met at the middle, so mirrored pieces came out different. Twins that overlap at the
-- middle have the same paint, so their shared faces cannot show z-fighting. Only nudged twins snap:
-- a pair built around an anchor off the centre line (a serpent's winding segment) keeps its own
-- places. Paint stays per side (a side that paints differently is a bug the symmetry spec reports).
function Kit.pair(fn: (s: number) -> ())
	table.insert(pairLogs, {})
	fn(-1)
	local left = table.remove(pairLogs) :: { Rec }
	table.insert(pairLogs, {})
	fn(1)
	local right = table.remove(pairLogs) :: { Rec }
	assert(#left == #right, `Kit.pair: the sides built {#left} and {#right} parts`)
	for i, l in left do
		local r = right[i]
		assert(
			l.shape == r.shape and string.gsub(l.part.Name, "%d+$", "") == string.gsub(r.part.Name, "%d+$", ""),
			`Kit.pair: side parts differ ({l.part.Name}, {r.part.Name})`
		)
		local m = Kit.mirror(l.part.CFrame)
		if (r.part.CFrame.Position - m.Position).Magnitude < SNAP_POS then
			r.part.Size = l.part.Size
			r.part.CFrame = m
		end
	end
	-- an enclosing pair sees both sides as parts of its own side
	local outer = pairLogs[#pairLogs]
	if outer then
		table.move(left, 1, #left, #outer + 1, outer)
		table.move(right, 1, #right, #outer + 1, outer)
	end
end

-- Builds a list of placements given as offsets with x out to the right: an offset with x = 0 once
-- (s = 0), any other through Kit.pair on both sides (s = -1 then 1, with x = s * |x|), so the twins
-- are exact mirror images. A list holds the centre line and one side only, so it cannot come out
-- lopsided. `k` numbers the entries in list order (sizes that vary along a list vary per entry).
function Kit.sides(list: { Vector3 }, build: (d: Vector3, s: number, k: number) -> ())
	for k, d in list do
		if math.abs(d.X) < 1e-6 then
			build(d, 0, k)
		else
			Kit.pair(function(s: number)
				build(Vector3.new(s * math.abs(d.X), d.Y, d.Z), s, k)
			end)
		end
	end
end

-- Matching gold inlays on opposite flanks can share one bar. Only its ends are visible.
-- Keep separate patches on translucent bodies, including their matching frozen silhouettes.
function Kit.flankInlay(ctx: Ctx, name: string, paint: Paint, A: Anatomy, d: Vector3, w: number)
	local B = A.bodySize
	local n = Kit.normal(A.body, B, d)
	if ctx.flags.translucentBody or math.abs(n:Dot(A.body.XVector)) < 0.999 then
		Kit.sides({ d }, function(q: Vector3)
			Kit.patch(ctx, name, paint, A.body, B, q, w, w, "shiny")
		end)
		return
	end
	Kit.patch(ctx, name, paint, A.body, B, d, w, w, "shiny", nil, true)
end

-- part attribute: why a part is one-sided on purpose (a key of tests/PetSymmetry.luau ONE_SIDED)
Kit.ONE_SIDED = "OneSided"

function Kit.oneSided(why: string, parts: { BasePart })
	for _, part in parts do
		part:SetAttribute(Kit.ONE_SIDED, why)
	end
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

-- half-extent of a part along a unit axis (its true shape: box or wedge)
function Kit.extent(rec: Rec, along: Vector3): number
	local part = rec.part
	local cf = part.CFrame
	local h = part.Size / 2
	if rec.shape == "wedge" then
		local l = cf:VectorToObjectSpace(along)
		local hi, lo = -math.huge, math.huge
		for _, v in WEDGE_CORNERS do
			local s = (v * h):Dot(l)
			hi = math.max(hi, s)
			lo = math.min(lo, s)
		end
		-- extents are measured from the centre: the farther side bounds it
		return math.max(hi, -lo)
	end
	local ax = cf.XVector:Dot(along)
	local ay = cf.YVector:Dot(along)
	local az = cf.ZVector:Dot(along)
	return math.abs(ax) * h.X + math.abs(ay) * h.Y + math.abs(az) * h.Z
end

-- low and high reach of a part along a unit axis, relative to its centre (wedges are lopsided)
function Kit.reach(rec: Rec, along: Vector3): (number, number)
	local part = rec.part
	local cf = part.CFrame
	local h = part.Size / 2
	if rec.shape == "wedge" then
		local l = cf:VectorToObjectSpace(along)
		local hi, lo = -math.huge, math.huge
		for _, v in WEDGE_CORNERS do
			local s = (v * h):Dot(l)
			hi = math.max(hi, s)
			lo = math.min(lo, s)
		end
		return lo, hi
	end
	local e = Kit.extent(rec, along)
	return -e, e
end

-- wings and rig groups ------------------------------------------------------------------------------
--
-- Owner 2026-12-04 ("what's with the wings"): a wing is flat. Every part of one wing lies in one
-- plane, the wing frame. Bones (arm, finger struts, covert bar) are thicker than the panels
-- (membrane bays, feathers), so they stand proud of both faces, and the panels lie edge to edge in
-- the plane, never over each other. The old wings were separate plates, each turned its own way,
-- so they crossed and stacked at odd angles.

-- part attribute naming the part's rig group ("WingL", "WingR"); PetBuilder writes each group's
-- pivot to the model as `Rig<group>` (ANM-01: a flap turns the group about the pet's forward axis)
Kit.RIG = "Rig"
-- membrane / feather / finger / arm thickness across the wing plane (studs before scale): each
-- step at least 0.04 from the next, so no two wing faces lie flush
Kit.WING_PANEL = 0.08
Kit.WING_STRUT = 0.18
Kit.WING_BONE = 0.27

-- a direction `raise` degrees up from level and `sweep` degrees back from straight out to the
-- right (Vector3 z is backwards)
function Kit.spread(raise: number, sweep: number): Vector3
	local r, w = rad(raise), rad(sweep)
	return Vector3.new(math.cos(r) * math.cos(w), math.sin(r), math.cos(r) * math.sin(w))
end

-- The frame of one wing: at `root` (the right shoulder; side `s` = -1 mirrors it to the left) with
-- X running out along the leading edge (`along`, given for the right side) and Y up in the wing
-- plane (the wing hangs along `hang`, made square to X); Z is the wing's normal. The left frame is
-- the right one mirrored, so both wings are exact mirror images.
function Kit.wingFrame(root: Vector3, s: number, along: Vector3, hang: Vector3): CFrame
	local m = Vector3.new(s, 1, 1)
	local u = (along * m).Unit
	local h = hang * m
	h = (h - u * h:Dot(u)).Unit
	local up = -h
	return CFrame.fromMatrix(Vector3.new(s * math.abs(root.X), root.Y, root.Z), u, up, u:Cross(up))
end

-- a box in a wing frame spanning x0..x1 along the leading edge and y0..y1 up the plane, `thick`
-- across it
function Kit.wingBox(
	ctx: Ctx,
	name: string,
	paint: Paint,
	frame: CFrame,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	thick: number,
	finish: Finish
): BasePart
	local cf = frame * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0)
	return Kit.box(ctx, name, paint, cf, Vector3.new(x1 - x0, y1 - y0, thick), finish)
end

-- a right-triangle panel in a wing frame: the right angle at (px, py), one leg `dx` along the
-- leading edge and one leg `dy` up the plane (either may be negative); a Wedge lying flat in the
-- plane, `thick` across it
function Kit.wingTri(
	ctx: Ctx,
	name: string,
	paint: Paint,
	frame: CFrame,
	px: number,
	py: number,
	dx: number,
	dy: number,
	thick: number,
	finish: Finish
): BasePart
	local sx, sy = if dx < 0 then -1 else 1, if dy < 0 then -1 else 1
	local at = frame * CFrame.new(px + dx / 2, py + dy / 2, 0)
	-- the Wedge's right angle is its bottom back edge: local +Y runs up the dy leg, local -Z out
	-- along the dx leg
	local y = frame.YVector * sy
	local z = -frame.XVector * sx
	local cf = CFrame.fromMatrix(at.Position, y:Cross(z), y, z)
	return Kit.wedge(ctx, name, paint, cf, Vector3.new(thick, math.abs(dy), math.abs(dx)), finish)
end

export type FeatherWingSpec = {
	span: number, -- the covert bar, shoulder to wrist
	covert: number, -- the covert bar's height in the plane
	feathers: { number }, -- lengths below the covert, inner to outer (each an equal share of the span)
	tip: number, -- the tip feather hanging from the wrist: its length
	tipOut: number, -- how far the tip feather's point reaches out past the wrist
	from: number?, -- where the feathers start along the covert (default 0, the shoulder)
}

-- A spread feathered wing in `frame`: a covert bar along the leading edge, flight feathers hanging
-- from it edge to edge (longer outwards: a stepped trailing edge), and a pointed tip feather
-- hanging from the wrist and sweeping out (a Wedge, its long edge against the last feather).
-- `paints` cycle over the feathers; the covert takes `covertPaint`. Returns the parts.
function Kit.featherWing(
	ctx: Ctx,
	frame: CFrame,
	spec: FeatherWingSpec,
	covertPaint: Paint,
	paints: { Paint },
	finish: Finish
): { BasePart }
	local S, c = spec.span, spec.covert
	local from = spec.from or 0
	local out = {}
	local n = #spec.feathers
	local top = -c / 2
	for i, len in spec.feathers do
		local x0 = from + (S - from) * (i - 1) / n
		local x1 = from + (S - from) * i / n
		table.insert(
			out,
			Kit.wingBox(
				ctx,
				"Feather",
				paints[(i - 1) % #paints + 1],
				frame,
				x0,
				x1,
				-c - len,
				top,
				Kit.WING_PANEL,
				finish
			)
		)
	end
	local tipPaint = paints[n % #paints + 1]
	table.insert(
		out,
		Kit.wingTri(
			ctx,
			"Feather",
			tipPaint,
			frame,
			S,
			-c - spec.tip,
			spec.tipOut,
			spec.tip + c / 2,
			Kit.WING_PANEL,
			finish
		)
	)
	table.insert(out, Kit.wingBox(ctx, "WingCovert", covertPaint, frame, -c * 0.5, S + c * 0.3, -c, 0, Kit.WING_STRUT))
	return out
end

export type FoldedWingSpec = {
	length: number, -- covert plus flight feathers, front to back along the flank
	height: number, -- the covert's height
	tip: number, -- the pointed tip past the flight feathers
	open: number?, -- degrees the trailing edge stands out from the flank (default 0)
	-- the covert's share of the length when it covers the full height and the flight feathers only
	-- the back end (a crane's black bustle); nil: the covert is a band along the top
	split: number?,
}

-- A folded wing lying on the flank in `frame` (X back along the body, Y up, Z out of the flank): the
-- covert band along the top from the shoulder, the flight feather band under it reaching further
-- back, and a pointed tip (a Wedge) ending the flight band, so the wing tapers to the back like a
-- bird's. One flat plane, edge to edge, so it never reads as cards stuck on at angles.
function Kit.foldedWing(
	ctx: Ctx,
	frame: CFrame,
	spec: FoldedWingSpec,
	covertPaint: Paint,
	featherPaint: Paint,
	thick: number,
	finish: Finish
): { BasePart }
	local L, h = spec.length, spec.height
	if spec.split then
		-- owner review 2026-12-04: a dark flight band along the whole bottom edge read as a tray
		-- under the body; here the feathers only end the wing at the back
		local x = L * spec.split
		return {
			Kit.wingBox(ctx, "Wing", covertPaint, frame, 0, x, -h, 0, thick, finish),
			Kit.wingBox(ctx, "WingFeather", featherPaint, frame, x, L, -h, -h * 0.15, thick, finish),
			Kit.wingTri(ctx, "WingTip", featherPaint, frame, L, -h, spec.tip, h * 0.6, thick, finish),
		}
	end
	local band = -h * 0.52
	return {
		Kit.wingBox(ctx, "Wing", covertPaint, frame, 0, L * 0.72, band, 0, thick, finish),
		Kit.wingBox(ctx, "WingFeather", featherPaint, frame, L * 0.06, L, -h, band, thick, finish),
		Kit.wingTri(ctx, "WingTip", featherPaint, frame, L, -h, spec.tip, h + band, thick, finish),
	}
end

-- A folded wing on each flank (Kit.foldedWing), each its own rig group pivoting at its shoulder:
-- the covert's front top corner at `shoulder` (the right side, on the flank), running along `back`
-- (the right side's direction along the flank) with the bottom held 7 degrees out and the trailing
-- edge `spec.open` degrees out, so the wing shows from the front too (held 14 degrees out, the
-- flight feathers stood off the flank like a tray from the side). The inner face sinks 0.04 into
-- the flank at the shoulder, so the wing is hinged on the body and never floats.
function Kit.foldedWings(
	ctx: Ctx,
	back: Vector3,
	shoulder: Vector3,
	spec: FoldedWingSpec,
	covert: Paint,
	feathers: Paint,
	finish: Finish
)
	local thick = 0.2
	Kit.pair(function(s: number)
		local root = Vector3.new(math.abs(shoulder.X) + thick / 2 - 0.04, shoulder.Y, shoulder.Z)
		local o = math.rad(spec.open or 0)
		local along = Vector3.new(math.sin(o), back.Y * math.cos(o), back.Z * math.cos(o))
		local frame = Kit.wingFrame(root, s, along, Vector3.new(0.12, -1, 0))
		local parts = Kit.foldedWing(ctx, frame, spec, covert, feathers, thick, finish)
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
	end)
end

export type OwlWingSpec = {
	length: number, -- front to back along the flank
	height: number, -- the shoulder to the bottom of the longest feather
	cap: number, -- the covert cap's height
	tip: number, -- how far the point reaches back past the last feather
	open: number?, -- degrees the back edge stands out from the flank (default 0)
}

-- An owl's wing folded upright on the flank in `frame` (X back along the body, Y up): a thick covert
-- cap from the shoulder and three thinner flight feathers hanging from it side by side, longer
-- towards the back, the last ending in a point that reaches back past the body over the tail. From
-- the front it tapers from a shoulder to a thin tip like a folded wing (an even slat read as an arm);
-- the middle feather is thinner still, so each feather shows.
function Kit.owlWing(
	ctx: Ctx,
	frame: CFrame,
	spec: OwlWingSpec,
	covertPaint: Paint,
	featherPaint: Paint,
	thick: number,
	finish: Finish
): { BasePart }
	local L, c = spec.length, spec.cap
	local w = L / 3
	local longest = spec.height - c
	local out = { Kit.wingBox(ctx, "Wing", covertPaint, frame, 0, L, -c, 0, thick, finish) }
	-- thinner pieces move in towards the body, so their inner faces stay on the cap's
	-- Move along the actual panel normal. World X also slides the tips into
	-- the cap on tilted wings, leaving a narrow strip of overlapping paint.
	local inward = frame.ZVector * -math.sign(frame.Position.X * frame.ZVector.X)
	for i = 1, 3 do
		local len = longest * (0.5 + 0.1 * i)
		local t = thick * (if i == 2 then 0.45 else 0.62)
		-- each feather's inner face on the cap's, so it hangs flush on the flank
		local f = Kit.wingBox(ctx, "WingFeather", featherPaint, frame, (i - 1) * w, i * w, -c - len, -c, t, finish)
		f.CFrame += inward * ((thick - t) / 2)
		table.insert(out, f)
	end
	-- the point: from the last feather's bottom back corner, back past the body
	local tip = Kit.wingTri(
		ctx,
		"WingTip",
		featherPaint,
		frame,
		L,
		-c - longest * 0.8,
		spec.tip,
		longest * 0.42,
		thick * 0.62,
		finish
	)
	tip.CFrame += inward * (thick * 0.19)
	table.insert(out, tip)
	return out
end

-- An owl's wing (Kit.owlWing) on each flank, each its own rig group pivoting at its shoulder: the
-- cap's front top corner at `shoulder` (the right side, on the flank), running along `back` with the
-- back edge `spec.open` degrees out and the bottom held 4 degrees out, so it hugs the flank (owner
-- review 2026-12-04: wings held 14 degrees out splayed like arms from the front). The inner face
-- sinks 0.04 into the flank at the shoulder.
function Kit.owlWings(
	ctx: Ctx,
	back: Vector3,
	shoulder: Vector3,
	spec: OwlWingSpec,
	covert: Paint,
	feathers: Paint,
	finish: Finish
)
	local thick = 0.32
	Kit.pair(function(s: number)
		local root = Vector3.new(math.abs(shoulder.X) + thick / 2 - 0.04, shoulder.Y, shoulder.Z)
		local o = math.rad(spec.open or 0)
		local along = Vector3.new(math.sin(o), back.Y * math.cos(o), back.Z * math.cos(o))
		local frame = Kit.wingFrame(root, s, along, Vector3.new(0.07, -1, 0))
		local parts = Kit.owlWing(ctx, frame, spec, covert, feathers, thick, finish)
		-- the hinge on the flank, at the cap's inner face
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position - Vector3.new(s * thick / 2, 0, 0), parts)
	end)
end

-- marks `parts` as the rig group `group` turning about `pivot` (pet space)
function Kit.rig(ctx: Ctx, group: string, pivot: Vector3, parts: { BasePart })
	for _, part in parts do
		part:SetAttribute(Kit.RIG, group)
	end
	ctx.rigs[group] = pivot
end

-- adds `parts` to the rig group `group` (markings on a wing move with it)
function Kit.join(group: string, parts: { BasePart })
	for _, part in parts do
		part:SetAttribute(Kit.RIG, group)
	end
end

-- the rig group of the wing on side `s`
function Kit.wingGroup(s: number): string
	return if s < 0 then "WingL" else "WingR"
end

export type BatWingSpec = {
	span: number, -- the arm, shoulder to wrist
	depth: number, -- membrane depth of the outer bay (below the arm's centre line)
	bone: number, -- the arm's height in the plane; finger struts are 0.65 of it
	inner: number?, -- depth of the inner bay as a share of `depth` (default 0.6)
	seam: number?, -- where the middle finger stands, as a share of the span (default 0.52)
	from: number?, -- where the inner bay starts along the arm (default 0, the shoulder)
	claw: Paint?, -- a thumb claw on the wrist in this paint
}

-- A bat / dragon wing in `frame` (Kit.wingFrame): the arm along the leading edge from inside the
-- shoulder to the wrist; two finger struts hanging square from it (one at the wrist, one at the
-- seam); a membrane bay between the body and the seam and one between the seam and the wrist,
-- meeting under the middle finger. The outer bay is deeper than the inner one and each finger runs
-- past the membrane, so the trailing edge steps down to two finger tips like a bat wing. Returns the
-- parts.
function Kit.batWing(
	ctx: Ctx,
	frame: CFrame,
	spec: BatWingSpec,
	bonePaint: Paint,
	skinPaint: Paint,
	finish: Finish
): { BasePart }
	local S, D, b = spec.span, spec.depth, spec.bone
	local seam = S * (spec.seam or 0.52)
	local inner = D * (spec.inner or 0.6)
	local from = spec.from or 0
	local f = b * 0.65
	local out = {}
	-- the membrane's top edge hides inside the arm; the bays meet at the seam, edge to edge
	table.insert(out, Kit.wingBox(ctx, "WingSkin", skinPaint, frame, from, seam, -inner, 0, Kit.WING_PANEL, finish))
	table.insert(out, Kit.wingBox(ctx, "WingSkin", skinPaint, frame, seam, S, -D, 0, Kit.WING_PANEL, finish))
	-- the arm runs from inside the shoulder to a knuckle just past the wrist finger
	table.insert(
		out,
		Kit.wingBox(ctx, "WingArm", bonePaint, frame, -b * 0.6, S + b * 0.6, -b / 2, b / 2, Kit.WING_BONE)
	)
	-- finger struts cover the seam and the outer edge, and reach below the membrane
	table.insert(
		out,
		Kit.wingBox(ctx, "WingFinger", bonePaint, frame, seam - f / 2, seam + f / 2, -D - 0.12 * D, 0, Kit.WING_STRUT)
	)
	table.insert(
		out,
		Kit.wingBox(ctx, "WingFinger", bonePaint, frame, S - f / 2, S + f / 2, -D - 0.3 * D, 0, Kit.WING_STRUT)
	)
	if spec.claw then
		-- a thorn on the knuckle, its upright back edge outwards: X across the plane, Y up, Z out
		local h = b * 1.3
		local at = frame * CFrame.new(S + b * 0.1, b / 2 + h / 2, 0)
		local cf = CFrame.fromMatrix(at.Position, -frame.ZVector, frame.YVector, frame.XVector)
		table.insert(out, Kit.wedge(ctx, "WingClaw", spec.claw, cf, Vector3.new(Kit.WING_STRUT, h, b * 0.9)))
	end
	return out
end

-- Bat / dragon wing pose per body plan (Kit.batWing): the shoulder sits `inset` in from
-- A.wingRoot's x and `lift` above it; the arm climbs `raise` degrees and sweeps `sweep` back; the
-- membrane hangs `twist` degrees back from straight down; span, depth and bone are times
-- A.wingScale. Raised and swept back, the wing stays clear of the face from the side and shows its
-- membrane from the front, the side and behind.
export type BatPose = {
	inset: number,
	lift: number,
	raise: number,
	sweep: number,
	twist: number,
	span: number,
	depth: number,
	bone: number,
}
Kit.BAT_POSE = {
	wyvern = { inset = 0.15, lift = 0.1, raise = 30, sweep = 28, twist = 38, span = 1.65, depth = 1.3, bone = 0.18 },
	quad = { inset = 0.12, lift = 0.0, raise = 32, sweep = 30, twist = 40, span = 1.6, depth = 1.2, bone = 0.18 },
	bat = { inset = 0.1, lift = 0.0, raise = 20, sweep = 24, twist = 36, span = 1.5, depth = 1.05, bone = 0.17 },
} :: { [string]: BatPose }

-- one bat / dragon wing on each side, each its own rig group pivoting at its shoulder. Bones in
-- the darker of body and accent; the membrane in the secondary colour, warmed halfway to the accent
-- when the secondary is dark (an ember membrane on a black drake, not a black slab).
function Kit.batWings(ctx: Ctx, A: Anatomy, claw: boolean)
	local pose = Kit.BAT_POSE[ctx.plan] or Kit.BAT_POSE.quad
	local w = A.wingScale
	local pal = ctx.pal
	local bone: Paint = if Kit.lum(pal.a) < Kit.lum(pal.b) then "a" else "b"
	local skin: Paint = if Kit.lum(pal.s) < 0.3 then pal.s:Lerp(pal.a, 0.5) else "s"
	local root = Vector3.new(math.abs(A.wingRoot.X) - pose.inset, A.wingRoot.Y + pose.lift, A.wingRoot.Z)
	local along = Kit.spread(pose.raise, pose.sweep)
	local t = math.rad(pose.twist)
	local hang = Vector3.new(0, -math.cos(t), math.sin(t))
	Kit.pair(function(s: number)
		local frame = Kit.wingFrame(root, s, along, hang)
		local parts = Kit.batWing(ctx, frame, {
			span = pose.span * w,
			depth = pose.depth * w,
			bone = pose.bone * w,
			claw = if claw then (if bone == "a" then "b" else "a") else nil,
		}, bone, skin)
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
	end)
end

-- shells, rings and overlays ----------------------------------------------------------------------

export type Shell = { cf: CFrame, size: Vector3 }

-- attribute on parts that float free of the body on purpose (smoke, bubbles, halos); the
-- connectivity test in PetBuilder.spec skips them
Kit.DETACHED = "Detached"

function Kit.detached(part: BasePart): BasePart
	part:SetAttribute(Kit.DETACHED, true)
	return part
end

-- distance from `origin` along `dir` to where the ray leaves the box (cf, size), and the outward
-- face normal there; nil when the origin is not inside the box
function Kit.boxExit(cf: CFrame, size: Vector3, origin: Vector3, dir: Vector3): (number?, Vector3)
	local h = size / 2
	local o = cf:PointToObjectSpace(origin)
	if math.abs(o.X) > h.X + 1e-6 or math.abs(o.Y) > h.Y + 1e-6 or math.abs(o.Z) > h.Z + 1e-6 then
		return nil, Vector3.zero
	end
	local d = cf:VectorToObjectSpace(dir.Unit)
	local t, nLocal = math.huge, Vector3.zero
	for i = 1, 3 do
		local di, oi, hi = axis(d, i), axis(o, i), axis(h, i)
		if di > 1e-9 then
			local s = (hi - oi) / di
			if s < t then
				t, nLocal = s, unitAxis(i)
			end
		elseif di < -1e-9 then
			local s = (-hi - oi) / di
			if s < t then
				t, nLocal = s, -unitAxis(i)
			end
		end
	end
	if t == math.huge then
		return nil, Vector3.zero
	end
	return t, cf:VectorToWorldSpace(nLocal)
end

-- distance from `origin` along `dir` to where the ray leaves the box (cf, size); nil when the
-- origin is not inside it
function Kit.rayExit(cf: CFrame, size: Vector3, origin: Vector3, dir: Vector3): number?
	local t = Kit.boxExit(cf, size, origin, dir)
	return t
end

-- the base name of a part: trailing digits dropped, and the core of a stepped mass counts as the
-- mass ("BodyCore" -> "Body")
function Kit.baseName(name: string): string
	local base = (string.gsub(name, "%d+$", ""))
	if string.sub(base, -4) == "Core" and #base > 4 then
		base = string.sub(base, 1, -5)
	end
	return base
end

-- the box parts built so far whose base name is in `names`
function Kit.shells(ctx: Ctx, names: { string }): { Shell }
	local out: { Shell } = {}
	for _, rec in ctx.recs do
		if rec.shape == "block" and table.find(names, Kit.baseName(rec.part.Name)) then
			table.insert(out, { cf = rec.part.CFrame, size = rec.part.Size })
		end
	end
	return out
end

-- where a ray from `origin` along `dir` leaves the union of the `shells` that contain the origin
-- (the farthest exit), with the outward face normal there; nil when no shell contains the origin
function Kit.exit(shells: { Shell }, origin: Vector3, dir: Vector3): (Vector3?, Vector3?)
	local best, normal = -1, nil :: Vector3?
	for _, s in shells do
		local t, n = Kit.boxExit(s.cf, s.size, origin, dir)
		if t and t > best then
			best, normal = t, n
		end
	end
	if not normal then
		return nil, nil
	end
	return origin + dir.Unit * best, normal
end

-- `n` points around the Y axis of `cf` at angles `from`..`to` (degrees, 0 = the frame's -Z, 90 =
-- its +X), each `gap` outside the shells in that direction (or `r0` from the centre when no shell
-- contains the centre)
function Kit.hoop(
	cf: CFrame,
	shells: { Shell },
	r0: number,
	gap: number,
	n: number,
	from: number?,
	to: number?
): { Vector3 }
	local a0, a1 = from or 0, to or 360 * (n - 1) / n
	local pts = {}
	for i = 0, n - 1 do
		local a = math.rad(a0 + (a1 - a0) * i / math.max(n - 1, 1))
		local dir = cf:VectorToWorldSpace(Vector3.new(math.sin(a), 0, -math.cos(a)))
		local p = Kit.exit(shells, cf.Position, dir)
		local r = if p then (p - cf.Position).Magnitude else r0
		table.insert(pts, cf.Position + dir * (r + gap))
	end
	return pts
end

-- a chain of square bars through `pts` (closed unless `open`); with the ring's plane `normal`
-- every bar keeps one face square to it, so neighbouring bars share exact planes (Kit.add then
-- keeps them apart) instead of crossing at a sliver angle
function Kit.loop(
	ctx: Ctx,
	name: string,
	paint: Paint,
	pts: { Vector3 },
	d: number,
	finish: Finish,
	open: boolean?,
	normal: Vector3?
): { BasePart }
	local out = {}
	local n = #pts
	local function bar(p0: Vector3, p1: Vector3)
		if normal then
			local dir = p1 - p0
			local cf = Kit.alongY((p0 + p1) / 2, dir, normal)
			table.insert(out, Kit.box(ctx, name, paint, cf, Vector3.new(d, dir.Magnitude + d * 0.4, d), finish))
		else
			table.insert(out, Kit.seg(ctx, name, paint, p0, p1, d, finish))
		end
	end
	-- a bar whose mirror image is another bar of the loop is built with it through Kit.pair (the
	-- left one first), so a symmetric loop comes out symmetric
	local bars = {}
	for i = 1, if open then n - 1 else n do
		table.insert(bars, { pts[i], pts[i % n + 1] })
	end
	local function flip(v: Vector3): Vector3
		return Vector3.new(-v.X, v.Y, v.Z)
	end
	local function near(a: Vector3, b: Vector3): boolean
		return (a - b).Magnitude < 1e-4
	end
	local used = {}
	for i, b in bars do
		if used[i] then
			continue
		end
		used[i] = true
		local twin = nil
		for j = i + 1, #bars do
			local c = bars[j]
			if
				not used[j]
				and (
					(near(c[1], flip(b[1])) and near(c[2], flip(b[2])))
					or (near(c[1], flip(b[2])) and near(c[2], flip(b[1])))
				)
			then
				twin = c
				used[j] = true
				break
			end
		end
		if twin then
			local left = if b[1].X + b[2].X < 0 then b else twin :: { Vector3 }
			Kit.pair(function(s: number)
				if s < 0 then
					bar(left[1], left[2])
				else
					bar(flip(left[1]), flip(left[2]))
				end
			end)
		else
			bar(b[1], b[2])
		end
	end
	return out
end

-- A square collar of four bars around the Y axis of `cf` (open in the middle, so nothing fills the
-- neck it wraps and no slab shows through a crystal body): each bar `gap` outside the shells in
-- its direction (`r0` where no shell contains the centre). Returns the bars, front first.
function Kit.collar(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	shells: { Shell },
	r0: number,
	gap: number,
	d: number,
	finish: Finish
): { BasePart }
	local function reach(dir: Vector3): number
		local p = Kit.exit(shells, cf.Position, cf:VectorToWorldSpace(dir))
		return (if p then (p - cf.Position).Magnitude else r0) + gap + d / 2
	end
	local rx = math.max(reach(Vector3.xAxis), reach(-Vector3.xAxis))
	local zf, zb = reach(Vector3.new(0, 0, -1)), reach(Vector3.zAxis)
	local out = {}
	table.insert(out, Kit.box(ctx, name, paint, cf * CFrame.new(0, 0, -zf), Vector3.new(2 * rx + d, d, d), finish))
	table.insert(
		out,
		Kit.box(ctx, name, paint, cf * CFrame.new(0, 0, zb), Vector3.new(2 * rx + d, d * 0.98, d), finish)
	)
	Kit.pair(function(s: number)
		local zc = (zb - zf) / 2
		table.insert(
			out,
			Kit.box(
				ctx,
				name,
				paint,
				cf * CFrame.new(s * rx, 0, zc),
				Vector3.new(d, d * 0.96, zf + zb - d * 0.2),
				finish
			)
		)
	end)
	return out
end

-- An overlay box (a belly) on a host part. Its faces never sit level with the host's: Kit.add moves
-- a face that would z-fight STEP out or in.
function Kit.overlay(
	ctx: Ctx,
	name: string,
	paint: Paint,
	_host: Shell,
	cf: CFrame,
	size: Vector3,
	finish: Finish
): BasePart
	return Kit.box(ctx, name, paint, cf, size, finish)
end

return Kit
