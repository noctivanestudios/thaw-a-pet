--!strict
-- Walkways and what stands beside them (owner 2026-12-04: a snow drift lying on the Birch path; "the
-- benches and lamps in the lobby are placed illogically").
--
-- Walkways are the parts with the attribute `Walkway` (zone paths and bends, lobby walks, plazas, the
-- crater court, gate floors, the Forge's rails). Two passes run after an area's decor is placed:
--   tidy       every prop (decor, or a landmark piece with a PropKind; not architecture) whose ground
--              footprint (PlacementLint.footprint) comes within PlacementLint.WALK_CLEARANCE of a
--              walkway moves straight away from it to the first spot that keeps the clearance from
--              every walkway, lands on no other prop's footprint and is not `blocked`; a prop with no
--              such spot within TIDY_PUSH studs is removed. No random draws: the layout stays as drawn.
--              Keep-out floors (attribute `KeepOut`: the lobby's pens, floor and stall) count as
--              walkways here (QA 2026-12-04: a drift on Base8's floor; lint "keepout").
--   furniture  lamps and benches are path furniture, not scattered decor: lamps stand just outside the
--              clearance along walkway edges at a steady spacing, at junctions and round plazas;
--              benches stand beside a walkway facing it, next to a lamp, alone or in pairs. Both are
--              Architectural ("path lamps", "path benches") in the area's Dressing/Furniture folder,
--              so PlacementLint checks them (reach, facing, tilt, touch). Natural decor that a piece
--              of furniture would touch gives way (removed) when no nearby spot is free: the furniture
--              follows the walkways, the clumps do not.

local Props = require(script.Parent.Props)
local PlacementLint = require(script.Parent.PlacementLint)

local Walkways = {}

Walkways.TIDY_PUSH = 8 -- studs a prop may move off a walkway before it is removed instead
Walkways.CLEAR = PlacementLint.WALK_CLEARANCE + 0.2 -- furniture keeps this (a little over the rule)
Walkways.OFF = 2.8 -- furniture centre beyond a walkway edge (lamp plinth and bench are 1.8 deep)
Walkways.SLIDE = 1.5 -- studs between the spots tried along an edge when the first one is taken
Walkways.BENCH_GAP = 4.6 -- lamp centre to bench centre along the edge (lamp roof 2.3, bench 5.4)

type Walk = PlacementLint.Walk
type Rect = PlacementLint.Rect
type Offender = { e: PlacementLint.Entry, inst: Instance, foot: Rect, w: Walk }

local LAMP_FOOT, LAMP_BOX = 0.9, 1.15 -- plinth and roof half widths (Props.lamp)
local BENCH_HX, BENCH_HZ, BENCH_TOP = 2.7, 0.9, 3.6 -- Props.bench

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function grow(r: Rect, by: number): Rect
	return { c = r.c, ax = r.ax, az = r.az, hx = r.hx + by, hz = r.hz + by }
end

local function moved(r: Rect, by: Vector3): Rect
	return { c = r.c + by, ax = r.ax, az = r.az, hx = r.hx, hz = r.hz }
end

-- The flat unit direction that leads straight off walkway `w` from the point `p`.
local function awayFrom(w: Walk, p: Vector3): Vector3
	local q = PlacementLint.closestPoint(w, p)
	local d = flat(p) - q
	if d.Magnitude > 1e-3 then
		return d.Unit
	end
	-- inside: out through the nearer edge
	local rel = flat(p) - w.c
	if w.round then
		return if rel.Magnitude > 1e-3 then rel.Unit else Vector3.xAxis
	end
	local x, z = rel:Dot(w.ax), rel:Dot(w.az)
	if w.hx - math.abs(x) < w.hz - math.abs(z) then
		return w.ax * (if x < 0 then -1 else 1)
	end
	return w.az * (if z < 0 then -1 else 1)
end

local function shift(inst: Instance, by: Vector3)
	if inst:IsA("Model") then
		inst:PivotTo(inst:GetPivot() + by)
	elseif inst:IsA("BasePart") then
		inst.CFrame += by
	end
end

-- PlacementLint pattern failures among the props of `kinds` under `root` (only those families: the
-- whole area's analysis costs a second per zone), keyed by check, kind and members.
local function patternFails(root: Instance, centre: Vector3?, kinds: { [string]: boolean }): { [string]: { string } }
	local out: { [string]: { string } } = {}
	local entries = {}
	for _, e in PlacementLint.collect(root) do
		if kinds[e.kind] then
			table.insert(entries, e)
		end
	end
	for _, f in PlacementLint.analyze(entries, { center = centre }).fails do
		if f.check == "row" or f.check == "mirror" or f.check == "grid" or f.check == "even" then
			out[`{f.check}|{f.kind}|{table.concat(f.members, ",")}`] = f.members
		end
	end
	return out
end

-- Moves or removes every prop under `root` that stands on or beside a walkway or a keep-out floor
-- (`KeepOut`: the lobby's pens, QA 2026-12-04; see the header). `blocked(p)`: where a moved prop's
-- centre must not end (gates, clearings, structures). A moved prop that completes a row, mirror, grid
-- or even spacing (PlacementLint, mirror axis `centre`) is removed instead. Returns the number of
-- props moved and removed.
function Walkways.tidy(root: Instance, blocked: ((Vector3) -> boolean)?, centre: Vector3?): (number, number)
	local walks = PlacementLint.walksOf(root)
	for _, k in PlacementLint.keepOutsOf(root) do
		table.insert(walks, k) -- props keep the same clearance off a pen's floor
	end
	if #walks == 0 then
		return 0, 0
	end
	local entries = PlacementLint.collect(root)
	local need = PlacementLint.WALK_CLEARANCE + 0.05
	local offenders: { Offender } = {}
	for _, e in entries do
		local inst, foot = e.inst, e.foot
		if inst and foot and (e.decor or e.hasKind) and not e.arch then
			local g, w = PlacementLint.nearestWalk(foot, walks)
			if w and g < need then
				table.insert(offenders, { e = e, inst = inst, foot = foot, w = w })
			end
		end
	end
	if #offenders == 0 then
		return 0, 0
	end
	local kinds: { [string]: boolean } = {}
	for _, o in offenders do
		kinds[o.e.kind] = true
	end
	local before = patternFails(root, centre, kinds)
	local movedProps: { Instance } = {}
	local nMoved, nRemoved = 0, 0
	for _, o in offenders do
		local e, inst, foot = o.e, o.inst, o.foot
		local dir = awayFrom(o.w, foot.c)
		local done = false
		for k = 1, math.floor(Walkways.TIDY_PUSH / 0.5) do
			local by = dir * (k * 0.5)
			local f = moved(foot, by)
			local ok = PlacementLint.nearestWalk(f, walks) >= need and not (blocked and blocked(e.pos + by))
			if ok then
				-- never onto another prop's footprint it did not stand on already
				for _, q in entries do
					local qf = q.foot
					if
						q ~= e
						and qf
						and q.inst
						and q.inst.Parent
						and PlacementLint.overlaps(f, qf)
						and not PlacementLint.overlaps(foot, qf)
					then
						ok = false
						break
					end
				end
			end
			if ok then
				shift(inst, by)
				e.foot = f
				done = true
				break
			end
		end
		if done then
			nMoved += 1
			table.insert(movedProps, inst)
		else
			inst:Destroy()
			nRemoved += 1
		end
	end
	-- a move that lined props up: the moved member gives way (names repeat across clusters, so the
	-- moved props are matched by name and the check runs again)
	for _ = 1, if nMoved > 0 then 3 else 0 do
		local culprits: { [string]: boolean } = {}
		local any = false
		for key, members in patternFails(root, centre, kinds) do
			if not before[key] then
				for _, name in members do
					culprits[name] = true
					any = true
				end
			end
		end
		if not any then
			break
		end
		for _, inst in movedProps do
			if inst.Parent and culprits[inst.Name] then
				inst:Destroy()
				nMoved -= 1
				nRemoved += 1
			end
		end
	end
	return nMoved, nRemoved
end

-- Furniture --------------------------------------------------------------------------------------

type Box = { rect: Rect, y0: number, y1: number, inst: Instance?, natural: boolean }

export type Layout = {
	folder: Folder,
	walks: { Walk },
	style: Props.Style?,
	blocked: ((Vector3) -> boolean)?,
	boxes: { Box },
	lamps: { Model },
	benches: { Model },
	cleared: number,
}

-- A furniture layout for the area `root`: its walkways, the boxes furniture keeps TOUCH from (landmark
-- structure, architecture and other furniture; natural decor may give way) and the folder it goes in
-- (`dressing`.Furniture). `blocked(p)`: where furniture must not stand.
function Walkways.layout(
	root: Instance,
	dressing: Instance,
	style: Props.Style?,
	blocked: ((Vector3) -> boolean)?
): Layout
	local folder = dressing:FindFirstChild("Furniture")
	if not (folder and folder:IsA("Folder")) then
		local f = Instance.new("Folder")
		f.Name = "Furniture"
		f.Parent = dressing
		folder = f
	end
	local boxes: { Box } = {}
	for _, e in PlacementLint.collect(root) do
		table.insert(boxes, {
			rect = PlacementLint.rect(e.pos, e.yaw, e.size.X / 2, e.size.Z / 2),
			y0 = e.minY,
			y1 = e.minY + e.size.Y,
			inst = e.inst,
			natural = e.decor and not e.arch,
		})
	end
	return {
		folder = folder :: Folder,
		walks = PlacementLint.walksOf(root),
		style = style,
		blocked = blocked,
		boxes = boxes,
		lamps = {},
		benches = {},
		cleared = 0,
	}
end

-- The walkway called `name`.
function Walkways.find(L: Layout, name: string): Walk
	for _, w in L.walks do
		if w.name == name then
			return w
		end
	end
	error(`no walkway {name}`)
end

-- The long axis of a slab walkway, its cross axis and its half width.
local function axes(w: Walk): (Vector3, Vector3, number)
	if w.hz >= w.hx then
		return w.az, w.ax, w.hx
	end
	return w.ax, w.az, w.hz
end

-- A spot `off` studs beyond the edge of the slab walkway `w`, `t` studs from its centre along its long
-- axis, on side `side` (+1 or -1 across), and the direction along the edge.
function Walkways.beside(w: Walk, t: number, side: number, off: number?): (Vector3, Vector3)
	local long, across, half = axes(w)
	return w.c + long * t + across * side * (half + (off or Walkways.OFF)), long
end

-- A spot `off` studs beyond the rim of the round walkway `w` at angle `a` (radians, from +X towards
-- +Z), and the direction along the rim.
function Walkways.around(w: Walk, a: number, off: number?): (Vector3, Vector3)
	local d = Vector3.new(math.cos(a), 0, math.sin(a))
	return w.c + d * (w.hx + (off or Walkways.OFF)), Vector3.new(-d.Z, 0, d.X)
end

-- The yaw that turns local -Z (a bench's front) towards the flat direction `d`.
local function faceYaw(d: Vector3): number
	return math.atan2(-d.X, -d.Z)
end

-- Whether a box at `rect` (y0..y1) keeps TOUCH from every solid box; natural decor in the way is
-- collected in `hits` (or makes the spot fail when `hits` is nil).
local function free(L: Layout, rect: Rect, y0: number, y1: number, hits: { Box }?): boolean
	local t = PlacementLint.TOUCH / 2 + 0.1
	local a = grow(rect, t)
	for _, b in L.boxes do
		if (not b.inst or b.inst.Parent) and y0 < b.y1 + 0.4 and b.y0 < y1 + 0.4 then
			if PlacementLint.overlaps(a, grow(b.rect, t)) then
				if not (b.natural and hits) then
					return false
				end
				table.insert(hits :: { Box }, b)
			end
		end
	end
	return true
end

-- Whether a footprint keeps the walkway clearance and stands within reach of one.
local function reachable(L: Layout, foot: Rect): (boolean, Walk?)
	local g, w = PlacementLint.nearestWalk(foot, L.walks)
	return g >= Walkways.CLEAR and g <= PlacementLint.FURNITURE_REACH - 0.5, w
end

type Fit = { pos: Vector3, yaw: number, box: Rect, y1: number }

-- Tries `pos`, then spots SLIDE apart along `along`, for a piece of furniture. `fit(p)` returns the
-- piece's placement at p or nil. The first spot with no natural decor in the way wins; failing that,
-- the first spot that only natural decor blocks, which is cleared.
local function settle(L: Layout, pos: Vector3, along: Vector3?, fit: (Vector3) -> Fit?): Fit?
	local tries = { 0 }
	if along then
		tries = { 0, 1, -1, 2, -2 }
	end
	local fallback: Fit? = nil
	local fallbackHits: { Box } = {}
	for _, k in tries do
		local p = if along then pos + along * (k * Walkways.SLIDE) else pos
		local f = fit(p)
		if f then
			local hits: { Box } = {}
			if free(L, f.box, 0, f.y1, hits) then
				if #hits == 0 then
					return f
				elseif not fallback then
					fallback, fallbackHits = f, hits
				end
			end
		end
	end
	if fallback then
		for _, b in fallbackHits do
			local inst = b.inst
			if inst and inst.Parent then
				inst:Destroy()
				L.cleared += 1
			end
		end
	end
	return fallback
end

local function addBox(L: Layout, f: Fit)
	table.insert(L.boxes, { rect = f.box, y0 = 0, y1 = f.y1, inst = nil, natural = false })
end

-- A lamp at `pos` (or a free spot SLIDE steps along `along`), its plinth square to the nearest
-- walkway's edge. Nil when no spot fits (clearance, reach, LAMP_SPACING, blocked, structure).
function Walkways.lamp(L: Layout, pos: Vector3, along: Vector3?, s: number?): Model?
	local scale = s or 1
	local f = settle(L, pos, along, function(p: Vector3): Fit?
		if not Props.lampFree(p) or (L.blocked and L.blocked(p)) then
			return nil
		end
		local _, w = PlacementLint.nearestWalk(PlacementLint.rect(p, 0, LAMP_FOOT, LAMP_FOOT), L.walks)
		if not w then
			return nil
		end
		local toward = PlacementLint.closestPoint(w, p) - flat(p)
		if toward.Magnitude < 1e-3 then
			return nil -- on the walkway
		end
		local yaw = faceYaw(toward.Unit)
		if not reachable(L, PlacementLint.rect(p, yaw, LAMP_FOOT, LAMP_FOOT)) then
			return nil
		end
		return { pos = p, yaw = yaw, box = PlacementLint.rect(p, yaw, LAMP_BOX, LAMP_BOX), y1 = 3.9 + 8 * scale }
	end)
	if not f then
		return nil
	end
	addBox(L, f)
	local m = Props.lamp(L.folder, `Lamp{#L.lamps + 1}`, f.pos, f.yaw, scale, L.style)
	m:SetAttribute("Architectural", "path lamps")
	table.insert(L.lamps, m)
	return m
end

-- A bench at `pos` (or a free spot SLIDE steps along `along`) facing the nearest walkway, its back
-- to the snow. Nil when no spot fits.
function Walkways.bench(L: Layout, pos: Vector3, along: Vector3?): Model?
	local f = settle(L, pos, along, function(p: Vector3): Fit?
		if L.blocked and L.blocked(p) then
			return nil
		end
		local _, w = PlacementLint.nearestWalk(PlacementLint.rect(p, 0, BENCH_HZ, BENCH_HZ), L.walks)
		if not w then
			return nil
		end
		local toward = PlacementLint.closestPoint(w, p) - flat(p)
		if toward.Magnitude < 1e-3 then
			return nil -- on the walkway
		end
		local yaw = faceYaw(toward.Unit)
		local foot = PlacementLint.rect(p, yaw, BENCH_HX, BENCH_HZ)
		if not reachable(L, foot) then
			return nil
		end
		return { pos = p, yaw = yaw, box = foot, y1 = BENCH_TOP }
	end)
	if not f then
		return nil
	end
	addBox(L, f)
	local m = Props.bench(L.folder, `Bench{#L.benches + 1}`, f.pos, f.yaw, L.style)
	m:SetAttribute("Architectural", "path benches")
	table.insert(L.benches, m)
	return m
end

-- A bench beside `lamp`, BENCH_GAP along `along` from it (or the other way when that side is taken).
function Walkways.benchBy(L: Layout, lamp: Model?, along: Vector3): Model?
	if not lamp then
		return nil
	end
	local p = lamp:GetPivot().Position
	return Walkways.bench(L, p + along * Walkways.BENCH_GAP, nil)
		or Walkways.bench(L, p - along * Walkways.BENCH_GAP, nil)
end

-- Lamps along one edge of the slab walkway `w`, from `t0` to `t1` (studs from its centre along its
-- long axis) every `spacing` studs. `side` +1/-1 picks the edge; `stagger` alternates the edges.
-- Returns the lamps placed.
function Walkways.lampLine(
	L: Layout,
	w: Walk,
	t0: number,
	t1: number,
	spacing: number,
	side: number,
	stagger: boolean,
	s: number?
): { Model }
	local out: { Model } = {}
	local n = math.max(0, math.floor((t1 - t0) / spacing + 1e-6))
	local sd = side
	for i = 0, n do
		local p, long = Walkways.beside(w, t0 + i * spacing, sd)
		local m = Walkways.lamp(L, p, long, s)
		if m then
			table.insert(out, m)
		end
		if stagger then
			sd = -sd
		end
	end
	return out
end

-- Removes natural decor whose box touches a piece of furniture (lint "touch"); returns the count.
function Walkways.clear(L: Layout): number
	local pieces: { Box } = {}
	for _, list in { L.lamps, L.benches } do
		for _, m in list do
			local cf, size = m:GetBoundingBox()
			local _, yaw = cf:ToOrientation()
			table.insert(pieces, {
				rect = PlacementLint.rect(cf.Position, yaw, size.X / 2, size.Z / 2),
				y0 = cf.Position.Y - size.Y / 2,
				y1 = cf.Position.Y + size.Y / 2,
				natural = false,
			})
		end
	end
	local n = 0
	local t = PlacementLint.TOUCH / 2 + 0.05
	for _, b in L.boxes do
		local inst = b.inst
		if b.natural and inst and inst.Parent then
			for _, f in pieces do
				local yOverlap = b.y0 < f.y1 + PlacementLint.TOUCH and f.y0 < b.y1 + PlacementLint.TOUCH
				if yOverlap and PlacementLint.overlaps(grow(f.rect, t), grow(b.rect, t)) then
					inst:Destroy()
					n += 1
					break
				end
			end
		end
	end
	L.cleared += n
	return n
end

return Walkways
