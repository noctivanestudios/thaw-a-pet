--!strict
-- Placement lint for code-built worlds (owner rule, 2026-12-03: "no rows, no symmetry, no objects you
-- cannot recognise"). The builders run it after every build and the tests require zero failures.
--
-- Placed decor = children of folders named Dressing / Clusters / Scenery / Slick (recursing into Folders,
-- never into Models). Structure = direct children of Landmark models. Anything tagged with the
-- attribute `Architectural` (a short reason string, on itself or an ancestor) is exempt from the
-- pattern checks: fences, stairs, colonnades and terraces are regular on purpose.
--
-- Failures:
--   bare      decor that is a single block or a model of fewer than 3 parts, or has no PropKind
--   row       4+ objects of one kind evenly spaced on a line (3 = warning when they also face alike)
--   mirror    a kind (4+) whose members pair up across an axis (or the whole area's decor does)
--   grid      a kind (6+) sitting on a few repeated X and Z values
--   even      a kind (5+) whose neighbour distances are nearly equal (arcs, rings, lines)
--   ground    decor floating above or sunk below the ground (unless marked Elevated)
--   path      a prop (decor, or a landmark piece with a PropKind) whose ground footprint lies within
--             WALK_CLEARANCE of a walkway (owner 2026-12-04: a snow drift on the Birch path). Walkways
--             are parts with the attribute `Walkway` (paths, walks, plazas, gate floors, rail track);
--             the ground footprint is the prop's parts that reach below FOOT_BAND (a canopy may hang
--             over a path, a trunk or drift may not). Architecture is exempt (a level crossing).
--   keepout   the same clearance from a keep-out floor: parts with the attribute `KeepOut` (the
--             lobby's pens: each base's paved floor with its stall; QA 2026-12-04: a snow drift on
--             Base8's floor behind its shelves, drifts against the pens' back kerbs). A keep-out
--             floor is no walkway: path furniture neither reaches for it nor faces it.
-- Path furniture (PropKind Lamp or Bench placed as decor; owner 2026-12-04: "benches and lamps in
-- the lobby are placed illogically"), checked whether or not it is Architectural:
--   reach     furniture whose footprint is farther than FURNITURE_REACH from every walkway
--   facing    a bench whose front (its LookVector) is more than BENCH_FACING off the way to the
--             nearest walkway
--   tilt      a lamp with any part tilted more than TILT_MAX
--   touch     furniture whose box meets another prop's box (TOUCH apart at least)
-- Warnings: uniformYaw (4+ of a kind facing the same way), uniformScale (4+ of a kind the same size).

local PlacementLint = {}

-- `Slick` (ZON-08, R32): the Polar slick sheets are decor in organic clumps (GAME_SPEC §4 World)
local DECOR_FOLDERS = { Dressing = true, Clusters = true, Scenery = true, Slick = true }

PlacementLint.WALK_CLEARANCE = 1.5 -- studs between a prop's ground footprint and a walkway's edge
PlacementLint.FOOT_BAND = 3 -- parts whose bottom lies below this height make the ground footprint
PlacementLint.FURNITURE = { Lamp = true, Bench = true } :: { [string]: boolean }
PlacementLint.FURNITURE_REACH = 6 -- furniture stands within this many studs of a walkway's edge
PlacementLint.BENCH_FACING = 30 -- degrees
PlacementLint.TILT_MAX = 1 -- degrees
PlacementLint.TOUCH = 0.3 -- studs between furniture and any other prop

-- An oriented rectangle on the ground: centre, unit axes and half extents (studs).
export type Rect = { c: Vector3, ax: Vector3, az: Vector3, hx: number, hz: number }
-- A walkway or keep-out floor footprint: a rectangle, or a disc of radius hx (`round`).
export type Walk = { name: string, c: Vector3, ax: Vector3, az: Vector3, hx: number, hz: number, round: boolean }

export type Entry = {
	name: string,
	kind: string,
	pos: Vector3, -- footprint centre
	yaw: number, -- radians
	size: Vector3,
	minY: number,
	parts: number,
	decor: boolean,
	arch: boolean,
	elevated: boolean,
	hasKind: boolean,
	-- optional (derived from pos, yaw, size and minY when absent):
	foot: Rect?, -- ground footprint
	look: Vector3?, -- the front (flat LookVector of the pivot)
	tilt: number?, -- largest tilt of any part from upright, degrees
	inst: Instance?, -- the prop (collect sets it; generators move or remove props through it)
}

export type Finding = { check: string, severity: string, kind: string, members: { string }, detail: string }

export type Options = {
	groundY: number?,
	center: Vector3?,
	rowMin: number?,
	rowTol: number?,
	maxSpacing: number?,
	mirrorTol: number?,
	mirrorShare: number?,
	evenCv: number?,
	walks: { Walk }?, -- the area's walkways: the path and furniture checks run only when given
	keepOut: { Walk }?, -- the area's keep-out floors: the keepout check runs only when given
}

local function stripKind(name: string): string
	local k = string.gsub(name, "[%d_%-]+$", "")
	return if k == "" then name else k
end

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function flatOf(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Ground-plane geometry ---------------------------------------------------------------------------

-- The rectangle centred on `c` (flat), turned by `yaw` (radians, as CFrame.Angles(0, yaw, 0)).
function PlacementLint.rect(c: Vector3, yaw: number, hx: number, hz: number): Rect
	return {
		c = flatOf(c),
		ax = Vector3.new(math.cos(yaw), 0, -math.sin(yaw)),
		az = Vector3.new(math.sin(yaw), 0, math.cos(yaw)),
		hx = hx,
		hz = hz,
	}
end

local function corners(r: Rect): { Vector3 }
	local x, z = r.ax * r.hx, r.az * r.hz
	return { r.c + x + z, r.c + x - z, r.c - x - z, r.c - x + z }
end

-- Distance from the flat point `p` to the rectangle (0 inside).
local function pointGap(r: Rect, p: Vector3): number
	local d = flatOf(p) - r.c
	local dx = math.max(math.abs(d:Dot(r.ax)) - r.hx, 0)
	local dz = math.max(math.abs(d:Dot(r.az)) - r.hz, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Separating axis test of two rectangles.
local function rectsOverlap(a: Rect, b: Rect): boolean
	local d = b.c - a.c
	for _, u in { a.ax, a.az, b.ax, b.az } do
		local ra = a.hx * math.abs(a.ax:Dot(u)) + a.hz * math.abs(a.az:Dot(u))
		local rb = b.hx * math.abs(b.ax:Dot(u)) + b.hz * math.abs(b.az:Dot(u))
		if math.abs(d:Dot(u)) > ra + rb then
			return false
		end
	end
	return true
end

-- Whether two rectangles overlap (touching counts).
function PlacementLint.overlaps(a: Rect, b: Rect): boolean
	return rectsOverlap(a, b)
end

-- Edge-to-edge distance between a footprint and a walkway (0 when they overlap). For two convex
-- outlines the closest pair always includes a corner of one of them.
function PlacementLint.gap(a: Rect, w: Walk): number
	if w.round then
		return math.max(0, pointGap(a, w.c) - w.hx)
	end
	if rectsOverlap(a, w :: any) then
		return 0
	end
	local best = math.huge
	for _, p in corners(a) do
		best = math.min(best, pointGap(w :: any, p))
	end
	for _, p in corners(w :: any) do
		best = math.min(best, pointGap(a, p))
	end
	return best
end

-- The walkway nearest to the footprint `a` and its gap (math.huge and nil when there is none).
function PlacementLint.nearestWalk(a: Rect, walks: { Walk }): (number, Walk?)
	local best, which = math.huge, nil
	for _, w in walks do
		local g = PlacementLint.gap(a, w)
		if g < best then
			best, which = g, w
		end
	end
	return best, which
end

-- The point of walkway `w` nearest to the flat point `p`.
function PlacementLint.closestPoint(w: Walk, p: Vector3): Vector3
	local d = flatOf(p) - w.c
	if w.round then
		local m = d.Magnitude
		return if m <= w.hx or m < 1e-6 then flatOf(p) else w.c + d / m * w.hx
	end
	local lx = math.clamp(d:Dot(w.ax), -w.hx, w.hx)
	local lz = math.clamp(d:Dot(w.az), -w.hz, w.hz)
	return w.c + w.ax * lx + w.az * lz
end

-- Ground footprint of a prop: the box (in the prop's own yaw frame) of its visible parts whose
-- bottom lies below groundY + FOOT_BAND; nil when every part is higher (a prop up on a ledge).
function PlacementLint.footprint(inst: Instance, groundY: number?): Rect?
	local g = (groundY or 0) + PlacementLint.FOOT_BAND
	local pivot: CFrame
	local parts: { BasePart } = {}
	if inst:IsA("Model") then
		pivot = inst:GetPivot()
		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
	elseif inst:IsA("BasePart") then
		pivot = inst.CFrame
		table.insert(parts, inst)
	else
		return nil
	end
	local ax = flatOf(pivot.RightVector)
	if ax.Magnitude < 1e-3 then
		ax = flatOf(pivot.UpVector)
	end
	ax = ax.Unit
	local az = Vector3.new(-ax.Z, 0, ax.X)
	local origin = flatOf(pivot.Position)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, p in parts do
		if p.Transparency < 0.95 then
			local cf, s = p.CFrame, p.Size
			local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
			local ey = (math.abs(R.Y) * s.X + math.abs(U.Y) * s.Y + math.abs(L.Y) * s.Z) / 2
			if cf.Position.Y - ey < g then
				local rel = flatOf(cf.Position) - origin
				local cx, cz = rel:Dot(ax), rel:Dot(az)
				local ex = (math.abs(R:Dot(ax)) * s.X + math.abs(U:Dot(ax)) * s.Y + math.abs(L:Dot(ax)) * s.Z) / 2
				local ez = (math.abs(R:Dot(az)) * s.X + math.abs(U:Dot(az)) * s.Y + math.abs(L:Dot(az)) * s.Z) / 2
				minX, maxX = math.min(minX, cx - ex), math.max(maxX, cx + ex)
				minZ, maxZ = math.min(minZ, cz - ez), math.max(maxZ, cz + ez)
			end
		end
	end
	if minX == math.huge then
		return nil
	end
	return {
		c = origin + ax * (minX + maxX) / 2 + az * (minZ + maxZ) / 2,
		ax = ax,
		az = az,
		hx = (maxX - minX) / 2,
		hz = (maxZ - minZ) / 2,
	}
end

-- Footprints of every BasePart under `root` with the attribute `attr` (a flat slab, or a cylinder
-- lying on its side as a disc), named by the part (`qualify`: "Base8.Kerb", its parent's name first).
local function slabsOf(root: Instance, attr: string, qualify: boolean): { Walk }
	local out: { Walk } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute(attr) ~= nil then
			local name = if qualify and d.Parent then `{d.Parent.Name}.{d.Name}` else d.Name
			local cf, s = d.CFrame, d.Size
			local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
			if d:IsA("Part") and (d :: Part).Shape == Enum.PartType.Cylinder and math.abs(R.Y) > 0.99 then
				local r = math.min(s.Y, s.Z) / 2
				table.insert(out, {
					name = name,
					c = flatOf(cf.Position),
					ax = Vector3.xAxis,
					az = Vector3.zAxis,
					hx = r,
					hz = r,
					round = true,
				})
			else
				local ax = flatOf(R)
				if ax.Magnitude < 1e-3 then
					ax = flatOf(U)
				end
				ax = ax.Unit
				local az = Vector3.new(-ax.Z, 0, ax.X)
				table.insert(out, {
					name = name,
					c = flatOf(cf.Position),
					ax = ax,
					az = az,
					hx = (math.abs(R:Dot(ax)) * s.X + math.abs(U:Dot(ax)) * s.Y + math.abs(L:Dot(ax)) * s.Z) / 2,
					hz = (math.abs(R:Dot(az)) * s.X + math.abs(U:Dot(az)) * s.Y + math.abs(L:Dot(az)) * s.Z) / 2,
					round = false,
				})
			end
		end
	end
	return out
end

-- Walkway footprints under `root`: every BasePart with the attribute `Walkway`.
function PlacementLint.walksOf(root: Instance): { Walk }
	return slabsOf(root, "Walkway", false)
end

-- Keep-out floor footprints under `root`: every BasePart with the attribute `KeepOut` (a reason).
function PlacementLint.keepOutsOf(root: Instance): { Walk }
	return slabsOf(root, "KeepOut", true)
end

-- Largest tilt of any part of `inst` from upright (degrees).
local function tiltOf(inst: Instance): number
	local worst = 1
	if inst:IsA("BasePart") then
		worst = inst.CFrame.UpVector.Y
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			worst = math.min(worst, d.CFrame.UpVector.Y)
		end
	end
	return math.deg(math.acos(math.clamp(worst, -1, 1)))
end

local function archOf(inst: Instance, stop: Instance): boolean
	local node: Instance? = inst
	while node and node ~= stop do
		if node:GetAttribute("Architectural") ~= nil then
			return true
		end
		node = node.Parent
	end
	return false
end

-- Lowest world Y of a part, whatever its rotation.
local function bottomOf(p: BasePart): number
	local cf, s = p.CFrame, p.Size
	local ey = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
	return cf.Position.Y - ey
end

-- The box of `parts` in an upright frame turned by `yaw` (as CFrame.Angles(0, yaw, 0)): its flat
-- centre, its size (X and Z along the turned axes, Y the world height) and its lowest world Y.
local function uprightBox(parts: { BasePart }, yaw: number): (Vector3, Vector3, number)
	local ax = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local az = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	local loX, loY, loZ = math.huge, math.huge, math.huge
	local hiX, hiY, hiZ = -math.huge, -math.huge, -math.huge
	for _, p in parts do
		local cf, s = p.CFrame, p.Size
		local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
		local pos = cf.Position
		local cx, cz = pos:Dot(ax), pos:Dot(az)
		local ex = (math.abs(R:Dot(ax)) * s.X + math.abs(U:Dot(ax)) * s.Y + math.abs(L:Dot(ax)) * s.Z) / 2
		local ez = (math.abs(R:Dot(az)) * s.X + math.abs(U:Dot(az)) * s.Y + math.abs(L:Dot(az)) * s.Z) / 2
		local bottom = bottomOf(p)
		local top = 2 * pos.Y - bottom
		loX, hiX = math.min(loX, cx - ex), math.max(hiX, cx + ex)
		loZ, hiZ = math.min(loZ, cz - ez), math.max(hiZ, cz + ez)
		loY, hiY = math.min(loY, bottom), math.max(hiY, top)
	end
	local centre = ax * (loX + hiX) / 2 + az * (loZ + hiZ) / 2
	return centre, Vector3.new(hiX - loX, hiY - loY, hiZ - loZ), loY
end

local function entryOf(inst: Instance, root: Instance, decor: boolean): Entry?
	if inst:IsA("Model") then
		local list: { BasePart } = {}
		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
		if #list == 0 then
			return nil
		end
		-- the box is upright, turned only by the pivot's yaw. Never the model's own box: it follows
		-- the pivot's whole rotation, and a slick sheet (lobes are cylinders turned 90 degrees about Z)
		-- got a pivot whose Y axis lay flat, so 0.3-stud sheets read "sunk 13.9-20.0 studs" in Studio
		-- (round 5; the offline DOM boxes an unset pivot on world axes, so it passed there)
		local cf = inst:GetPivot()
		local pos, size, minY = uprightBox(list, yawOf(cf))
		local parts = #list
		local kindAttr = inst:GetAttribute("PropKind")
		local look = flatOf(cf.LookVector)
		return {
			name = inst.Name,
			kind = if type(kindAttr) == "string" then kindAttr else stripKind(inst.Name),
			pos = pos,
			yaw = yawOf(cf),
			size = size,
			minY = minY,
			parts = parts,
			decor = decor,
			arch = archOf(inst, root),
			elevated = inst:GetAttribute("Elevated") ~= nil,
			hasKind = type(kindAttr) == "string",
			foot = PlacementLint.footprint(inst),
			look = if look.Magnitude > 1e-3 then look.Unit else nil,
			tilt = tiltOf(inst),
			inst = inst :: Instance,
		}
	elseif inst:IsA("BasePart") then
		if inst.Transparency >= 1 then
			return nil -- markers and invisible blockers
		end
		local kindAttr = inst:GetAttribute("PropKind")
		return {
			name = inst.Name,
			kind = if type(kindAttr) == "string" then kindAttr else stripKind(inst.Name),
			pos = Vector3.new(inst.Position.X, 0, inst.Position.Z),
			yaw = yawOf(inst.CFrame),
			size = inst.Size,
			minY = bottomOf(inst),
			parts = 1,
			decor = decor,
			arch = archOf(inst, root),
			elevated = inst:GetAttribute("Elevated") ~= nil,
			hasKind = type(kindAttr) == "string",
			foot = PlacementLint.footprint(inst),
			tilt = tiltOf(inst),
			inst = inst :: Instance,
		}
	end
	return nil
end

-- Collects decor and landmark structure entries under `root`.
function PlacementLint.collect(root: Instance): { Entry }
	local out: { Entry } = {}
	local function walkDecor(folder: Instance)
		for _, child in folder:GetChildren() do
			if child:IsA("Folder") then
				walkDecor(child)
			else
				local e = entryOf(child, root, true)
				if e then
					table.insert(out, e)
				end
			end
		end
	end
	local function walk(node: Instance)
		for _, child in node:GetChildren() do
			if child:IsA("Folder") and DECOR_FOLDERS[child.Name] then
				walkDecor(child)
			elseif child:IsA("Model") and child.Name == "Landmark" then
				for _, piece in child:GetChildren() do
					local e = entryOf(piece, root, false)
					if e then
						table.insert(out, e)
					end
				end
			elseif child:IsA("Folder") or (child:IsA("Model") and child:GetAttribute("Area") ~= nil) then
				walk(child)
			end
		end
	end
	walk(root)
	return out
end

local function names(list: { Entry }): { string }
	local out = {}
	for _, e in list do
		table.insert(out, e.name)
	end
	table.sort(out)
	return out
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function angleDiff(a: number, b: number): number
	local d = (a - b) % (2 * math.pi)
	if d > math.pi then
		d = 2 * math.pi - d
	end
	return d
end

-- Pure analysis on entries (unit-testable without Instances).
function PlacementLint.analyze(entries: { Entry }, options: Options?): { fails: { Finding }, warns: { Finding } }
	local o: Options = options or {} :: Options
	local groundY = o.groundY or 0
	local rowMin = o.rowMin or 4
	local rowTol = o.rowTol or 0.12
	local maxSpacing = o.maxSpacing or 48
	local mirrorTol = o.mirrorTol or 1.6
	local mirrorShare = o.mirrorShare or 0.6
	local fails: { Finding } = {}
	local warns: { Finding } = {}
	local function add(sev: string, check: string, kind: string, members: { Entry }, detail: string)
		local f = { check = check, severity = sev, kind = kind, members = names(members), detail = detail }
		table.insert(if sev == "fail" then fails else warns, f)
	end

	-- per-entry checks (path furniture counts even when it is Architectural)
	for _, e in entries do
		if e.decor and (not e.arch or PlacementLint.FURNITURE[e.kind]) then
			if e.parts < 3 then
				add("fail", "bare", e.kind, { e }, `{e.parts} part(s): decor must be a recognisable multi-part prop`)
			elseif not e.hasKind then
				add("fail", "bare", e.kind, { e }, "decor without a PropKind attribute")
			end
			if not e.elevated then
				local gap = e.minY - groundY
				if gap > 0.4 then
					add("fail", "ground", e.kind, { e }, string.format("floats %.2f studs above the ground", gap))
				elseif gap < -1.2 then
					add("fail", "ground", e.kind, { e }, string.format("sunk %.2f studs into the ground", -gap))
				end
			end
		end
	end

	-- walkways and path furniture
	local band = groundY + PlacementLint.FOOT_BAND
	local function footOf(e: Entry): Rect?
		if e.foot then
			return e.foot
		end
		if e.minY >= band then
			return nil
		end
		return PlacementLint.rect(e.pos, e.yaw, e.size.X / 2, e.size.Z / 2)
	end
	local walks = o.walks
	if walks and #walks > 0 then
		for _, e in entries do
			local furniture = e.decor and PlacementLint.FURNITURE[e.kind] == true
			if (e.decor or e.hasKind) and (not e.arch or furniture) then
				local foot = footOf(e)
				if foot then
					local g, w = PlacementLint.nearestWalk(foot, walks)
					if w and g < PlacementLint.WALK_CLEARANCE then
						add(
							"fail",
							"path",
							e.kind,
							{ e },
							string.format(
								"%.2f studs from walkway %s (clearance %.1f)",
								g,
								w.name,
								PlacementLint.WALK_CLEARANCE
							)
						)
					end
					if furniture and w then
						if g > PlacementLint.FURNITURE_REACH then
							add(
								"fail",
								"reach",
								e.kind,
								{ e },
								string.format(
									"%.1f studs from the nearest walkway (max %d)",
									g,
									PlacementLint.FURNITURE_REACH
								)
							)
						end
						if e.kind == "Bench" then
							local look = e.look or Vector3.new(-math.sin(e.yaw), 0, -math.cos(e.yaw))
							local to = PlacementLint.closestPoint(w, foot.c) - foot.c
							if to.Magnitude > 1e-3 then
								local off = math.deg(math.acos(math.clamp(look:Dot(to.Unit), -1, 1)))
								if off > PlacementLint.BENCH_FACING then
									add(
										"fail",
										"facing",
										e.kind,
										{ e },
										string.format("faces %.0f degrees away from walkway %s", off, w.name)
									)
								end
							end
						end
					end
				end
			end
		end
	end
	-- keep-out floors (pens): the same clearance, never a walkway
	local keep = o.keepOut
	if keep and #keep > 0 then
		for _, e in entries do
			local furniture = e.decor and PlacementLint.FURNITURE[e.kind] == true
			if (e.decor or e.hasKind) and (not e.arch or furniture) then
				local foot = footOf(e)
				if foot then
					local g, w = PlacementLint.nearestWalk(foot, keep)
					if w and g < PlacementLint.WALK_CLEARANCE then
						add(
							"fail",
							"keepout",
							e.kind,
							{ e },
							string.format(
								"%.2f studs from keep-out floor %s (clearance %.1f)",
								g,
								w.name,
								PlacementLint.WALK_CLEARANCE
							)
						)
					end
				end
			end
		end
	end
	for _, e in entries do
		if e.decor and PlacementLint.FURNITURE[e.kind] then
			if e.kind == "Lamp" and (e.tilt or 0) > PlacementLint.TILT_MAX then
				add("fail", "tilt", e.kind, { e }, string.format("tilted %.1f degrees", e.tilt or 0))
			end
			-- its box against every other prop's box, TOUCH apart
			local t = PlacementLint.TOUCH / 2
			local a = PlacementLint.rect(e.pos, e.yaw, e.size.X / 2 + t, e.size.Z / 2 + t)
			for _, q in entries do
				if q ~= e then
					local b = PlacementLint.rect(q.pos, q.yaw, q.size.X / 2 + t, q.size.Z / 2 + t)
					local yOverlap = e.minY < q.minY + q.size.Y + PlacementLint.TOUCH
						and q.minY < e.minY + e.size.Y + PlacementLint.TOUCH
					if yOverlap and rectsOverlap(a, b) then
						add("fail", "touch", e.kind, { e, q }, `touches {q.name}`)
					end
				end
			end
		end
	end

	-- families
	local families: { [string]: { Entry } } = {}
	for _, e in entries do
		if not e.arch then
			local key = (if e.decor then "d:" else "s:") .. e.kind
			families[key] = families[key] or {}
			table.insert(families[key], e)
		end
	end

	local seenRows: { [string]: boolean } = {}
	for key, fam in families do
		local kind = string.sub(key, 3)
		local n = #fam
		-- rows: chains of evenly spaced, collinear members
		if n >= 3 then
			for i = 1, n do
				for j = 1, n do
					if i ~= j then
						local a, b = fam[i], fam[j]
						local step = flat(b.pos - a.pos)
						local d = step.Magnitude
						local tol0 = math.max(1, rowTol * d)
						local isStart = true
						for _, c in fam do
							if c ~= a and c ~= b and (flat(c.pos - (a.pos - step))).Magnitude <= tol0 then
								isStart = false -- only start chains at an end, so one row = one finding
								break
							end
						end
						if isStart and d >= 1 and d <= maxSpacing then
							local chain = { a, b }
							local last = b
							local tol = math.max(1, rowTol * d)
							while #chain < n do
								local want = last.pos + step
								local found: Entry? = nil
								for _, c in fam do
									if not table.find(chain, c) and (flat(c.pos - want)).Magnitude <= tol then
										found = c
										break
									end
								end
								if not found then
									break
								end
								table.insert(chain, found)
								last = found
							end
							if #chain >= 3 then
								local id = table.concat(names(chain), ",")
								if not seenRows[id] then
									seenRows[id] = true
									local alike = true
									for _, c in chain do
										if angleDiff(c.yaw, a.yaw) > math.rad(10) then
											alike = false
										end
									end
									if #chain >= rowMin then
										add(
											"fail",
											"row",
											kind,
											chain,
											string.format("%d in a line, spacing %.1f", #chain, d)
										)
									elseif alike then
										add(
											"warn",
											"row",
											kind,
											chain,
											string.format("3 in a line facing alike, spacing %.1f", d)
										)
									end
								end
							end
						end
					end
				end
			end
		end
		-- mirror: members pairing up across an axis through the family centroid or the area centre
		if n >= 4 then
			local c = Vector3.zero
			for _, e in fam do
				c += e.pos
			end
			c /= n
			local axes = { c }
			if o.center then
				table.insert(axes, o.center)
			end
			for _, ax in axes do
				for _, axis in { "X", "Z" } do
					local paired = 0
					for _, e in fam do
						local r = if axis == "X"
							then Vector3.new(2 * ax.X - e.pos.X, 0, e.pos.Z)
							else Vector3.new(e.pos.X, 0, 2 * ax.Z - e.pos.Z)
						if (flat(r - e.pos)).Magnitude > mirrorTol then
							for _, q in fam do
								if q ~= e and (flat(q.pos - r)).Magnitude <= mirrorTol then
									paired += 1
									break
								end
							end
						end
					end
					if paired / n >= mirrorShare then
						add("fail", "mirror", kind, fam, `{paired}/{n} mirrored across {axis}`)
					end
				end
			end
		end
		-- even: members spaced too evenly. Arcs, rings, lines and grids show a tiny spread of
		-- nearest-neighbour distances AND a second neighbour as close as the first (one on each
		-- side). Natural clumps can have similar nearest distances, but their second neighbour
		-- sits in another clump, so they pass.
		if n >= 5 then
			local nn: { number } = {}
			local chained = 0
			for _, e in fam do
				local d1, d2 = math.huge, math.huge
				for _, q in fam do
					if q ~= e then
						local d = (flat(q.pos - e.pos)).Magnitude
						if d < d1 then
							d1, d2 = d, d1
						elseif d < d2 then
							d2 = d
						end
					end
				end
				table.insert(nn, d1)
				if d1 > 0 and d2 / d1 < 1.2 then
					chained += 1
				end
			end
			local mean = 0
			for _, v in nn do
				mean += v
			end
			mean /= n
			local sq = 0
			for _, v in nn do
				sq += (v - mean) ^ 2
			end
			local cv = if mean > 0 then math.sqrt(sq / n) / mean else 0
			if mean > 0 and cv < (o.evenCv or 0.12) and chained / n >= 0.5 then
				add(
					"fail",
					"even",
					kind,
					fam,
					string.format("%d evenly spaced (neighbour spread %.2f, %d chained)", n, cv, chained)
				)
			end
		end
		-- grid: few repeated X and Z values
		if n >= 6 then
			local xs, zs = {}, {}
			for _, e in fam do
				xs[math.round(e.pos.X / 2)] = true
				zs[math.round(e.pos.Z / 2)] = true
			end
			local nx, nz = 0, 0
			for _ in xs do
				nx += 1
			end
			for _ in zs do
				nz += 1
			end
			if nx <= n / 2 and nz <= n / 2 then
				add("fail", "grid", kind, fam, `{n} on {nx} x {nz} lines`)
			end
		end
		-- uniform facing / size (decor only)
		if n >= 4 and string.sub(key, 1, 2) == "d:" then
			local sx, sy = 0, 0
			for _, e in fam do
				sx += math.cos(e.yaw)
				sy += math.sin(e.yaw)
			end
			local r = math.sqrt(sx * sx + sy * sy) / n
			if r > 0.995 then
				add("warn", "uniformYaw", kind, fam, `{n} facing the same way`)
			end
			local mean, sq = 0, 0
			for _, e in fam do
				mean += e.size.Magnitude
			end
			mean /= n
			for _, e in fam do
				sq += (e.size.Magnitude - mean) ^ 2
			end
			if mean > 0 and math.sqrt(sq / n) / mean < 0.02 then
				add("warn", "uniformScale", kind, fam, `{n} of identical size`)
			end
		end
	end

	-- whole-area mirror (all decor, any kind)
	if o.center then
		local decor = {}
		for _, e in entries do
			if e.decor and not e.arch then
				table.insert(decor, e)
			end
		end
		local n = #decor
		if n >= 8 then
			for _, axis in { "X", "Z" } do
				local paired = 0
				for _, e in decor do
					local ax = o.center :: Vector3
					local r = if axis == "X"
						then Vector3.new(2 * ax.X - e.pos.X, 0, e.pos.Z)
						else Vector3.new(e.pos.X, 0, 2 * ax.Z - e.pos.Z)
					for _, q in decor do
						if q ~= e and q.kind == e.kind and (flat(q.pos - r)).Magnitude <= mirrorTol then
							paired += 1
							break
						end
					end
				end
				if paired / n >= 0.4 then
					add("fail", "mirror", "*", decor, `{paired}/{n} decor mirrored across the area {axis} axis`)
				end
			end
		end
	end
	return { fails = fails, warns = warns }
end

-- Lints an area: its decor and landmark entries, against its own walkways and keep-out floors
-- unless `options.walks` / `options.keepOut` name others.
function PlacementLint.check(root: Instance, options: Options?): { fails: { Finding }, warns: { Finding } }
	local o: Options = table.clone(options or {} :: Options)
	if o.walks == nil then
		o.walks = PlacementLint.walksOf(root)
	end
	if o.keepOut == nil then
		o.keepOut = PlacementLint.keepOutsOf(root)
	end
	return PlacementLint.analyze(PlacementLint.collect(root), o)
end

function PlacementLint.format(result: { fails: { Finding }, warns: { Finding } }, limit: number?): string
	local lines = { `fails={#result.fails} warns={#result.warns}` }
	local max = limit or 12
	for _, list in { result.fails, result.warns } do
		for i, f in list do
			if i > max then
				table.insert(lines, `  ... {#list - max} more`)
				break
			end
			local who = table.concat(f.members, ",", 1, math.min(#f.members, 5))
			table.insert(lines, `  [{f.severity}] {f.check} {f.kind}: {f.detail} ({who})`)
		end
	end
	return table.concat(lines, "\n")
end

return PlacementLint
