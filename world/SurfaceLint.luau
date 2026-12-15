--!strict
-- SurfaceLint: walk surfaces that overlap in plan at nearly one height show their joint (owner
-- 2026-12-09, the hub's cobblestone: "see this layer overlap? it's a problem"). The hub's paths were
-- stacked slabs a LAYER_STEP (0.04) apart: each covering slab's outline showed as a thin dark seam with
-- the cobble pattern shifted inside it, and its turned squares drew diagonal lines across the plaza.
-- Rule: two ground surfaces of an area, at least one of them paving, may not overlap in plan unless
-- their tops are at least STEP apart (a clear step that reads as a kerb, not a seam). Pieces of one
-- surface join edge to edge at one top instead.
--
-- Ground surfaces: the flat parts (a block, or a wedge lying on its side as a flat triangle) of the
-- area's `Ground` folder and every part with the `Walkway` attribute in the area (gate floors), visible
-- and flat (an axis within about 2.5 degrees of world up). Paving: a `Walkway` part or a paving material
-- (Cobblestone, Pavement, Concrete: the hub's stone before and after the palette fold). Two ground
-- patches (snow drifts on the snowfield, grass over frost) are not paving and are not checked here
-- (CoplanarLint keeps them from z-fighting).

local SurfaceLint = {}

SurfaceLint.STEP = 0.3 -- studs: tops closer than this over an overlap are a seam
SurfaceLint.MIN_AREA = 0.05 -- square studs of overlap that count (touching edges are fine)
local TOL = 1e-3 -- a step of exactly STEP passes (0.44 - 0.14 is 0.2999...)
local FLAT = 0.999 -- |axis.Y| of the up axis

local PAVING: { [Enum.Material]: boolean } = {
	[Enum.Material.Cobblestone] = true,
	[Enum.Material.Pavement] = true,
	[Enum.Material.Concrete] = true,
}

export type Surface = {
	part: BasePart,
	top: number,
	poly: { Vector2 }, -- plan outline (X, Z), counter-clockwise
	lo: Vector2,
	hi: Vector2,
	paving: boolean,
}

export type Finding = {
	a: BasePart,
	b: BasePart,
	dy: number, -- |top a - top b|
	area: number, -- plan overlap (square studs)
}

local function cross(o: Vector2, a: Vector2, b: Vector2): number
	return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
end

local function ccw(poly: { Vector2 }): { Vector2 }
	local s = 0
	for i, p in poly do
		local q = poly[i % #poly + 1]
		s += p.X * q.Y - q.X * p.Y
	end
	if s < 0 then
		local out = {}
		for i = #poly, 1, -1 do
			table.insert(out, poly[i])
		end
		return out
	end
	return poly
end

local function polyArea(poly: { Vector2 }): number
	local s = 0
	for i, p in poly do
		local q = poly[i % #poly + 1]
		s += p.X * q.Y - q.X * p.Y
	end
	return math.abs(s) / 2
end

-- Area of the intersection of two convex counter-clockwise polygons (Sutherland-Hodgman).
local function overlapArea(subject: { Vector2 }, clip: { Vector2 }): number
	local out = subject
	for i, a in clip do
		local b = clip[i % #clip + 1]
		local input = out
		out = {}
		if #input == 0 then
			return 0
		end
		local s = input[#input]
		for _, e in input do
			local eIn, sIn = cross(a, b, e) >= 0, cross(a, b, s) >= 0
			if eIn ~= sIn then
				local ds, de = cross(a, b, s), cross(a, b, e)
				local t = ds / (ds - de)
				table.insert(out, s + (e - s) * t)
			end
			if eIn then
				table.insert(out, e)
			end
			s = e
		end
	end
	if #out < 3 then
		return 0
	end
	return polyArea(out)
end

local function flat(v: Vector3): Vector2
	return Vector2.new(v.X, v.Z)
end

-- The part's plan outline and top, or nil when it is not a flat block or a flat triangle.
function SurfaceLint.surfaceOf(p: BasePart): Surface?
	if p.Transparency >= 0.9 then
		return nil
	end
	local cf, s = p.CFrame, p.Size
	-- the part's local axes (+Z is the back vector, -LookVector)
	local axes = { cf.RightVector, cf.UpVector, -cf.LookVector }
	local dims = { s.X, s.Y, s.Z }
	local up = 0
	for i = 1, 3 do
		if math.abs(axes[i].Y) > FLAT then
			up = i
		end
	end
	if up == 0 then
		return nil
	end
	local pos = cf.Position
	local corners: { Vector3 } = {}
	if p:IsA("WedgePart") then
		-- only a wedge lying on its side (its X axis up) is flat: its triangle in the Y-Z plane, the full
		-- bottom (-Y) and back (+Z) faces meeting at the right angle
		if up ~= 1 then
			return nil
		end
		local hy, hz = dims[2] / 2, dims[3] / 2
		local Y, Z = axes[2], axes[3]
		corners = { pos - Y * hy - Z * hz, pos - Y * hy + Z * hz, pos + Y * hy + Z * hz }
	elseif p:IsA("Part") and (p :: Part).Shape == Enum.PartType.Block then
		local a, b = if up == 1 then 2 else 1, if up == 3 then 2 else 3
		local A, B = axes[a] * (dims[a] / 2), axes[b] * (dims[b] / 2)
		corners = { pos - A - B, pos + A - B, pos + A + B, pos - A + B }
	else
		return nil
	end
	local poly: { Vector2 } = {}
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	for _, c in corners do
		local q = flat(c)
		table.insert(poly, q)
		lo, hi = lo:Min(q), hi:Max(q)
	end
	return {
		part = p,
		top = pos.Y + dims[up] / 2,
		poly = ccw(poly),
		lo = lo,
		hi = hi,
		paving = p:GetAttribute("Walkway") ~= nil or PAVING[p.Material] == true,
	}
end

-- The ground surfaces of `area` (see the header).
function SurfaceLint.collect(area: Instance): { Surface }
	local out: { Surface } = {}
	local seen: { [BasePart]: boolean } = {}
	local function add(p: BasePart)
		if seen[p] then
			return
		end
		seen[p] = true
		local s = SurfaceLint.surfaceOf(p)
		if s then
			table.insert(out, s)
		end
	end
	local ground = area:FindFirstChild("Ground")
	if ground then
		for _, d in ground:GetDescendants() do
			if d:IsA("BasePart") then
				add(d)
			end
		end
	end
	for _, d in area:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Walkway") ~= nil then
			add(d)
		end
	end
	return out
end

-- Every pair of ground surfaces of `area`, at least one paving, that overlap in plan by more than
-- MIN_AREA with tops less than STEP apart.
function SurfaceLint.check(area: Instance): { Finding }
	local surfaces = SurfaceLint.collect(area)
	table.sort(surfaces, function(a, b)
		return a.lo.X < b.lo.X
	end)
	local out: { Finding } = {}
	for i, a in surfaces do
		for j = i + 1, #surfaces do
			local b = surfaces[j]
			if b.lo.X >= a.hi.X then
				break
			end
			if
				(a.paving or b.paving)
				and b.lo.Y < a.hi.Y
				and a.lo.Y < b.hi.Y
				and math.abs(a.top - b.top) < SurfaceLint.STEP - TOL
			then
				local ov = overlapArea(a.poly, b.poly)
				if ov > SurfaceLint.MIN_AREA then
					table.insert(out, { a = a.part, b = b.part, dy = math.abs(a.top - b.top), area = ov })
				end
			end
		end
	end
	return out
end

local function rel(p: Instance, root: Instance?): string
	if root then
		local names = {}
		local node: Instance? = p
		while node and node ~= root do
			table.insert(names, 1, node.Name)
			node = node.Parent
		end
		return table.concat(names, ".")
	end
	return p:GetFullName()
end

-- The findings of `area` as placement-lint failures (check "seam"; World.lint adds them to the hub's).
function SurfaceLint.lint(
	area: Instance,
	root: Instance?
): { { check: string, severity: string, kind: string, members: { string }, detail: string } }
	local out = {}
	for _, f in SurfaceLint.check(area) do
		table.insert(out, {
			check = "seam",
			severity = "fail",
			kind = "walk surface",
			members = { rel(f.a, root), rel(f.b, root) },
			detail = string.format(
				"walk surfaces overlap (%.2f sq studs) with tops %.3f apart: a seam (owner 2026-12-09); join them edge to edge at one top or step them %.1f apart",
				f.area,
				f.dy,
				SurfaceLint.STEP
			),
		})
	end
	return out
end

-- A readable report of `findings` (at most `limit` lines).
function SurfaceLint.format(findings: { Finding }, limit: number?, root: Instance?): string
	local lines = { `{#findings} walk-surface overlaps under {SurfaceLint.STEP} studs of step:` }
	for i, f in findings do
		if limit and i > limit then
			table.insert(lines, `  ... {#findings - limit} more`)
			break
		end
		table.insert(
			lines,
			string.format("  %s / %s: step %.3f, overlap %.2f sq studs", rel(f.a, root), rel(f.b, root), f.dy, f.area)
		)
	end
	return table.concat(lines, "\n")
end

return SurfaceLint
