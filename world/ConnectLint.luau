--!strict
-- ConnectLint: every prop and landmark is one solid piece (owner review 2026-12-03: the Heat
-- Tower's cap floated beside its cage posts, and the core crater's rim had open corners).
--
-- Within each outermost Model that carries `PropKind` or `Architectural`, visible parts are linked
-- when their oriented boxes touch or overlap (TOL studs). A linked group is fine when one of its
-- parts rests on something outside the model (a short ray down from under it hits the ground,
-- terrain or another model). Any other group floats in the air: a build error. A model with the
-- attribute `Floating` (a reason string) is skipped: it hangs on purpose (spec rev 143).
--
-- Runs on a world that is in the Workspace (the rays need it). Known limits: balls, cylinders and
-- wedges are treated as their boxes, so a near miss on a round part can pass; gaps along a seam
-- (two pieces meeting with an open corner) are found only when they leave a piece floating, and
-- the spatial audit's screenshots stay the check for those. Any hit under a part's top within its
-- footprint counts as support (that is how pieces sunk into rock or set into a wall pass), so a
-- piece that only overlaps an unrelated model also passes (Codex review 2026-12-03, kept).

local Workspace = game:GetService("Workspace")

local ConnectLint = {}

local TOL = 0.05 -- parts closer than this touch
local DROP = 0.35 -- a group rests on something within this distance below it

export type Island = {
	model: string,
	parts: { string },
	lift: number, -- distance from the island's lowest point down to what is under it (studs; -1 none)
}

local function visible(p: BasePart): boolean
	return p.Transparency < 0.95
end

local function boxOf(cf: CFrame, size: Vector3): (Vector3, Vector3)
	local h = size / 2
	local e = Vector3.new(
		math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z,
		math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z,
		math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
	)
	return cf.Position - e, cf.Position + e
end

local function aabb(p: BasePart): (Vector3, Vector3)
	return boxOf(p.CFrame, p.Size)
end

-- Oriented boxes touch or overlap (separating axis test, both boxes grown by TOL).
local function touchesBox(ca: CFrame, sa: Vector3, cb: CFrame, sb: Vector3): boolean
	local A = { ca.RightVector, ca.UpVector, ca.LookVector }
	local B = { cb.RightVector, cb.UpVector, cb.LookVector }
	local ha, hb = sa / 2, sb / 2
	local ea = { ha.X + TOL, ha.Y + TOL, ha.Z + TOL }
	local eb = { hb.X + TOL, hb.Y + TOL, hb.Z + TOL }
	local d = cb.Position - ca.Position
	local function separated(L: Vector3): boolean
		if L.Magnitude < 1e-6 then
			return false
		end
		local ra = math.abs(A[1]:Dot(L)) * ea[1] + math.abs(A[2]:Dot(L)) * ea[2] + math.abs(A[3]:Dot(L)) * ea[3]
		local rb = math.abs(B[1]:Dot(L)) * eb[1] + math.abs(B[2]:Dot(L)) * eb[2] + math.abs(B[3]:Dot(L)) * eb[3]
		return math.abs(d:Dot(L)) > ra + rb
	end
	for i = 1, 3 do
		if separated(A[i]) or separated(B[i]) then
			return false
		end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if separated(A[i]:Cross(B[j])) then
				return false
			end
		end
	end
	return true
end

local function touches(a: BasePart, b: BasePart): boolean
	return touchesBox(a.CFrame, a.Size, b.CFrame, b.Size)
end

-- Whether two boxes are linked as the check links two parts of a model: their world boxes within TOL of
-- each other, and their oriented boxes touching (TOL). For builders that move a part of a prop and must
-- keep it on the piece it rests on (CoplanarLint.resolveDecor, Studio B69).
function ConnectLint.linked(ca: CFrame, sa: Vector3, cb: CFrame, sb: Vector3): boolean
	local li, hi = boxOf(ca, sa)
	local lj, hj = boxOf(cb, sb)
	return li.X <= hj.X + TOL
		and lj.X <= hi.X + TOL
		and li.Y <= hj.Y + TOL
		and lj.Y <= hi.Y + TOL
		and li.Z <= hj.Z + TOL
		and lj.Z <= hi.Z + TOL
		and touchesBox(ca, sa, cb, sb)
end

-- True when something outside the part's model is under it or holds it: rays from just above the
-- part's top down to DROP below its bottom (`params` excludes the model). Starting above the part
-- also counts pieces sunk into the ground or set into a wall (a ray that starts inside terrain or a
-- part does not hit the surface it starts in).
local function rests(p: BasePart, params: RaycastParams): boolean
	local lo, hi = aabb(p)
	local c = (lo + hi) / 2
	local ex, ez = (hi.X - lo.X) * 0.4, (hi.Z - lo.Z) * 0.4
	local length = hi.Y - lo.Y + 0.1 + DROP
	for _, o in
		{
			Vector3.zero,
			Vector3.new(ex, 0, ez),
			Vector3.new(-ex, 0, ez),
			Vector3.new(ex, 0, -ez),
			Vector3.new(-ex, 0, -ez),
		}
	do
		if Workspace:Raycast(Vector3.new(c.X + o.X, hi.Y + 0.1, c.Z + o.Z), Vector3.new(0, -length, 0), params) then
			return true
		end
	end
	return false
end

-- A light core: a glowing or glass piece set inside a lamp's housing (the nearest model's other
-- parts enclose it), which needs no contact.
local function enclosedLight(group: { number }, parts: { BasePart }, lows: { Vector3 }, highs: { Vector3 }): boolean
	local inGroup: { [BasePart]: boolean } = {}
	local glo, ghi = lows[group[1]], highs[group[1]]
	for _, i in group do
		local p = parts[i]
		if p.Material ~= Enum.Material.Neon and p.Material ~= Enum.Material.Glass then
			return false
		end
		inGroup[p] = true
		glo, ghi = glo:Min(lows[i]), ghi:Max(highs[i])
	end
	local holder = parts[group[1]]:FindFirstAncestorWhichIsA("Model")
	if not holder then
		return false
	end
	local olo, ohi = nil :: Vector3?, nil :: Vector3?
	for i, p in parts do
		if not inGroup[p] and p:IsDescendantOf(holder) then
			olo = if olo then olo:Min(lows[i]) else lows[i]
			ohi = if ohi then ohi:Max(highs[i]) else highs[i]
		end
	end
	if not olo or not ohi then
		return false
	end
	local slack = Vector3.new(0.1, 0.1, 0.1)
	local lo2, hi2 = olo - slack, ohi + slack
	return glo.X >= lo2.X and glo.Y >= lo2.Y and glo.Z >= lo2.Z and ghi.X <= hi2.X and ghi.Y <= hi2.Y and ghi.Z <= hi2.Z
end

local function checkModel(model: Model, out: { Island })
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and visible(d) then
			table.insert(parts, d)
		end
	end
	local n = #parts
	if n == 0 then
		return
	end
	local lows, highs = {}, {}
	for i, p in parts do
		lows[i], highs[i] = aabb(p)
	end
	-- union-find over touching pairs
	local parent = {}
	for i = 1, n do
		parent[i] = i
	end
	local function find(i: number): number
		while parent[i] ~= i do
			parent[i] = parent[parent[i]]
			i = parent[i]
		end
		return i
	end
	for i = 1, n - 1 do
		local li, hi = lows[i], highs[i]
		for j = i + 1, n do
			local lj, hj = lows[j], highs[j]
			if
				li.X <= hj.X + TOL
				and lj.X <= hi.X + TOL
				and li.Y <= hj.Y + TOL
				and lj.Y <= hi.Y + TOL
				and li.Z <= hj.Z + TOL
				and lj.Z <= hi.Z + TOL
				and find(i) ~= find(j)
				and touches(parts[i], parts[j])
			then
				parent[find(i)] = find(j)
			end
		end
	end
	local groups: { [number]: { number } } = {}
	for i = 1, n do
		local r = find(i)
		local g = groups[r]
		if not g then
			g = {}
			groups[r] = g
		end
		table.insert(g, i)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.IgnoreWater = true
	for _, g in groups do
		-- lowest parts first: they are the ones that could rest on something
		table.sort(g, function(a, b)
			return lows[a].Y < lows[b].Y
		end)
		local held = false
		for _, i in g do
			if rests(parts[i], params) then
				held = true
				break
			end
		end
		if not held and not enclosedLight(g, parts, lows, highs) then
			local names = {}
			for k = 1, math.min(4, #g) do
				table.insert(names, parts[g[k]].Name)
			end
			-- how far it floats: a long ray from the lowest part
			local lo = lows[g[1]]
			local hit = Workspace:Raycast(Vector3.new(lo.X, lo.Y + 0.1, lo.Z), Vector3.new(0, -60, 0), params)
			table.insert(out, {
				model = model:GetFullName(),
				parts = names,
				lift = if hit then math.floor((lo.Y - hit.Position.Y) * 100 + 0.5) / 100 else -1,
			})
		end
	end
end

local function tagged(i: Instance): boolean
	return i:GetAttribute("PropKind") ~= nil or i:GetAttribute("Architectural") ~= nil
end

-- Floating islands in every outermost prop or landmark under `root` (which must be in the Workspace).
function ConnectLint.check(root: Instance): { Island }
	local out: { Island } = {}
	local count = 0
	-- rays ignore CanQuery = false parts (backdrop hills, decor): let them count as ground while
	-- the check runs, then restore them
	local unqueried: { BasePart } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and not d.CanQuery then
			d.CanQuery = true
			table.insert(unqueried, d)
		end
	end
	local function walk(i: Instance)
		for _, c in i:GetChildren() do
			if c:IsA("Model") and tagged(c) then
				-- spec rev 143: a model marked `Floating` (a reason) hangs in the air on purpose (the
				-- Sanctuary's shards over its source); everything else must rest on something
				if c:GetAttribute("Floating") == nil then
					checkModel(c, out)
				end
				count += 1
				if count % 200 == 0 then
					task.wait()
				end
			else
				walk(c)
			end
		end
	end
	walk(root)
	for _, p in unqueried do
		p.CanQuery = false
	end
	return out
end

function ConnectLint.format(islands: { Island }, limit: number?): string
	local lines = { `{#islands} floating piece(s):` }
	for k, island in islands do
		if limit and k > limit then
			table.insert(lines, `... and {#islands - limit} more`)
			break
		end
		table.insert(lines, `{island.model}: {table.concat(island.parts, ", ")} (lift {island.lift})`)
	end
	return table.concat(lines, "\n")
end

return ConnectLint
