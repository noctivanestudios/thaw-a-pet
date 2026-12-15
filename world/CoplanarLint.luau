--!strict
-- CoplanarLint: two visible faces that lie in one plane, face the same way and overlap z-fight: the
-- renderer cannot tell which one is in front, so the overlap flickers as the camera moves (owner
-- review 2026-12-03: "it flickers when you walk"). Thaw patches, ponds and walks were stacked 0.002 to
-- 0.01 studs apart, and path slabs and wall segments overlapped at exactly one height or face.
--
-- Faces checked: the six faces of a block (Part, Block shape) and the two flat ends of a cylinder.
-- A face that points down counts only when it is raised (centre above DOWN_MIN_Y): the camera looks up
-- at the underside of arches, lintels and bridges (owner review 2026-12-04: the gate cap and the ice
-- bridge flickered from below), while a slab's buried underside is never seen. Parts that are
-- (nearly) invisible are skipped. Two faces z-fight when their normals agree, their planes are less than EPS
-- apart and their outlines overlap by more than MIN_OVERLAP (touching edges are fine).

local ConnectLint = require(script.Parent.ConnectLint)

local CoplanarLint = {}

CoplanarLint.EPS = 0.025 -- faces closer than this along their normal count as one plane
CoplanarLint.DOWN_MIN_Y = 1.5 -- down faces below this height are buried or on the ground
local MIN_OVERLAP = 0.05
local BUCKET = 0.1

export type Finding = {
	a: BasePart,
	b: BasePart,
	gap: number, -- distance between the two planes (studs)
	normal: Vector3,
}

type Face = {
	part: BasePart,
	n: Vector3,
	d: number, -- plane offset along n
	c: Vector3, -- face centre
	u: Vector3,
	v: Vector3,
	hu: number,
	hv: number,
	round: boolean, -- a cylinder end: a disc of radius hu
}

local function faces(p: BasePart, out: { Face })
	if not p:IsA("Part") then
		return
	end
	local shape = (p :: Part).Shape
	local cf, s = p.CFrame, p.Size
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local pos = cf.Position
	local function add(n: Vector3, h: number, u: Vector3, v: Vector3, hu: number, hv: number, round: boolean)
		local c = pos + n * h
		if n.Y < -0.5 and c.Y < CoplanarLint.DOWN_MIN_Y then
			return
		end
		local f: Face = { part = p, n = n, d = n:Dot(c), c = c, u = u, v = v, hu = hu, hv = hv, round = round }
		table.insert(out, f)
	end
	if shape == Enum.PartType.Block then
		local hx, hy, hz = s.X / 2, s.Y / 2, s.Z / 2
		add(R, hx, U, L, hy, hz, false)
		add(-R, hx, U, L, hy, hz, false)
		add(U, hy, R, L, hx, hz, false)
		add(-U, hy, R, L, hx, hz, false)
		add(L, hz, R, U, hx, hy, false)
		add(-L, hz, R, U, hx, hy, false)
	elseif shape == Enum.PartType.Cylinder then
		local r = math.min(s.Y, s.Z) / 2
		add(R, s.X / 2, U, L, r, r, true)
		add(-R, s.X / 2, U, L, r, r, true)
	end
end

-- 2D overlap of two faces in one plane (projected on the first face's axes)
local function overlap(a: Face, b: Face): boolean
	local dc = b.c - a.c
	if a.round and b.round then
		return dc.Magnitude < a.hu + b.hu - MIN_OVERLAP
	end
	-- separating axes: the edge directions of both outlines (a disc counts as its square outline,
	-- then the corner case is refined below)
	local axes = { a.u, a.v, b.u, b.v }
	for _, ax in axes do
		local ra = a.hu * math.abs(a.u:Dot(ax)) + a.hv * math.abs(a.v:Dot(ax))
		local rb = b.hu * math.abs(b.u:Dot(ax)) + b.hv * math.abs(b.v:Dot(ax))
		if math.abs(dc:Dot(ax)) > ra + rb - MIN_OVERLAP then
			return false
		end
	end
	if a.round or b.round then
		-- disc against rectangle: the closest point of the rectangle must lie inside the disc
		local disc, rect = if a.round then a else b, if a.round then b else a
		local d = disc.c - rect.c
		local x = math.clamp(d:Dot(rect.u), -rect.hu, rect.hu)
		local y = math.clamp(d:Dot(rect.v), -rect.hv, rect.hv)
		local closest = rect.c + rect.u * x + rect.v * y
		return (disc.c - closest).Magnitude < disc.hu - MIN_OVERLAP
	end
	return true
end

local function nkey(n: Vector3): string
	return `{math.round(n.X * 200)},{math.round(n.Y * 200)},{math.round(n.Z * 200)}`
end

-- A raised down face that sits wholly on other parts' top faces (a pedestal on its deck, a post on a
-- terrace) is hidden. A face that overhangs its support (a post cap wider than its post) still shows
-- its rim from below, so every corner (and the centre) must lie on a top face in the same plane.
local function onTop(p: Vector3, y: number, tops: { [number]: { Face } }, self: BasePart): boolean
	local k0 = math.floor(y / BUCKET)
	for k = k0 - 1, k0 + 1 do
		local bucket = tops[k]
		if not bucket then
			continue
		end
		for _, g in bucket do
			if g.part ~= self and math.abs(g.c.Y - y) < CoplanarLint.EPS then
				local dc = p - g.c
				local tol = 0.02
				local inside = if g.round
					then Vector3.new(dc.X, 0, dc.Z).Magnitude <= g.hu + tol
					else math.abs(dc:Dot(g.u)) <= g.hu + tol and math.abs(dc:Dot(g.v)) <= g.hv + tol
				if inside then
					return true
				end
			end
		end
	end
	return false
end

local function resting(f: Face, tops: { [number]: { Face } }): boolean
	local pts = { f.c }
	if f.round then
		for i = 0, 7 do
			local a = i * math.pi / 4
			table.insert(pts, f.c + f.u * (math.cos(a) * f.hu) + f.v * (math.sin(a) * f.hu))
		end
	else
		for _, su in { -1, 1 } do
			for _, sv in { -1, 1 } do
				table.insert(pts, f.c + f.u * (su * f.hu) + f.v * (sv * f.hv))
			end
		end
	end
	for _, p in pts do
		if not onTop(p, f.c.Y, tops, f.part) then
			return false
		end
	end
	return true
end

-- All coplanar overlaps under `root` (visible parts only). `skip(part)` may exclude parts.
function CoplanarLint.check(root: Instance, skip: ((BasePart) -> boolean)?, yieldBuild: boolean?): { Finding }
	local all: { Face } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not (skip and skip(d)) then
			faces(d, all)
		end
	end
	local tops: { [number]: { Face } } = {}
	for _, f in all do
		if f.n.Y > 0.999 then
			local k = math.floor(f.c.Y / BUCKET)
			tops[k] = tops[k] or {}
			table.insert(tops[k], f)
		end
	end
	local list: { Face } = {}
	for _, f in all do
		if not (f.n.Y < -0.999 and resting(f, tops)) then
			table.insert(list, f)
		end
	end
	local buckets: { [string]: { Face } } = {}
	local function key(f: Face, k: number): string
		return `{nkey(f.n)}|{k}`
	end
	for _, f in list do
		local k = key(f, math.floor(f.d / BUCKET))
		local b = buckets[k]
		if not b then
			b = {}
			buckets[k] = b
		end
		table.insert(b, f)
	end
	local out: { Finding } = {}
	local seen: { [BasePart]: { [BasePart]: boolean } } = {}
	-- Whole-map comparisons run during boot. Let Studio service the next frame
	-- on large builds, keeping the same face order and every overlap check.
	for i, f in list do
		if yieldBuild and i % 8192 == 0 then
			task.wait()
		end
		local k0 = math.floor(f.d / BUCKET)
		for k = k0, k0 + 1 do
			local b = buckets[key(f, k)]
			if b then
				for _, g in b do
					if
						g.part ~= f.part
						and math.abs(g.d - f.d) < CoplanarLint.EPS
						and f.n:Dot(g.n) > 0.999
						and (k > k0 or f.d <= g.d)
					then
						local pa, pb = f.part, g.part
						local s = seen[pa]
						if not (s and s[pb]) and overlap(f, g) then
							seen[pa] = seen[pa] or {}
							seen[pa][pb] = true
							seen[pb] = seen[pb] or {}
							seen[pb][pa] = true
							table.insert(out, { a = pa, b = pb, gap = math.abs(g.d - f.d), normal = f.n })
						end
					end
				end
			end
		end
	end
	return out
end

-- The big ground volumes (Base, Outer, Snowfield, Sea) end in planes buried inside the neighbouring
-- area's ground: not checked.
local BURIED = { Base = true, Outer = true, Snowfield = true, Sea = true }
function CoplanarLint.skipBuried(p: BasePart): boolean
	local parent = p.Parent
	return BURIED[p.Name] == true and parent ~= nil and (parent.Name == "Ground" or parent.Name == "Backdrop")
end

-- The decor prop (PropKind model) or Backdrop a part belongs to, nil for structure.
function CoplanarLint.decorOf(p: Instance, root: Instance): Instance?
	local a = p.Parent
	while a and a ~= root do
		if a:GetAttribute("PropKind") ~= nil or a.Name == "Backdrop" then
			return a
		end
		a = a.Parent
	end
	return nil
end

-- The axis of `p` along `n` (1 = X, 2 = Y, 3 = Z), its sign and the part's size on it; nil when the
-- part has no face that points along `n` (or is not a block / cylinder end).
local function faceAxis(p: BasePart, n: Vector3): (number?, number, number)
	if not p:IsA("Part") then
		return nil, 0, 0
	end
	local shape = (p :: Part).Shape
	local cf, s = p.CFrame, p.Size
	-- local +X, +Y, +Z (LookVector is local -Z): pullIn shifts along these in object space
	local axes = { cf.XVector, cf.YVector, cf.ZVector }
	local sizes = { s.X, s.Y, s.Z }
	for i, ax in axes do
		local dot = ax:Dot(n)
		if math.abs(dot) > 0.999 and (shape == Enum.PartType.Block or (shape == Enum.PartType.Cylinder and i == 1)) then
			return i, if dot > 0 then 1 else -1, sizes[i]
		end
	end
	return nil, 0, 0
end

-- Pulls the face of `p` that points along `n` inwards by `step`: the part shrinks on that side
-- only, the opposite face stays.
-- The size and frame of `p` with its face along `axis` (`sign`) pulled in by `step`.
local function pulled(p: BasePart, axis: number, sign: number, step: number): (Vector3, CFrame)
	local grow =
		Vector3.new(if axis == 1 then -step else 0, if axis == 2 then -step else 0, if axis == 3 then -step else 0)
	local shift = Vector3.new(
		if axis == 1 then -sign * step / 2 else 0,
		if axis == 2 then -sign * step / 2 else 0,
		if axis == 3 then -sign * step / 2 else 0
	)
	return p.Size + grow, p.CFrame * CFrame.new(shift)
end

local function pullIn(p: BasePart, axis: number, sign: number, step: number)
	local size, cf = pulled(p, axis, sign, step)
	p.Size = size
	p.CFrame = cf
end

local CLEAR = 0.035 -- a moved face ends at least this far from every other face plane near it

-- How to clear the face of `p` that points along `n` from every same-facing plane of the parts
-- around it: the smallest pull inwards (0.05 and up, at most 60 % of the part's depth), else for a
-- part too thin for that a small shift of the whole part along `n` (both its faces on that axis
-- must end clear). A move that `holds` rejects (it would split the prop: keepsWhole) is no fit. Returns
-- "pull" or "shift" and the amount, or nil when nothing fits.
local function clearMove(
	p: BasePart,
	n: Vector3,
	size: number,
	around: { BasePart },
	axis: number,
	sign: number,
	holds: (Vector3, CFrame) -> boolean
): (string?, number)
	local d0 = n:Dot(p.Position) + size / 2 -- the face plane along n
	local e0 = -n:Dot(p.Position) + size / 2 -- the opposite face's plane along -n
	local front: { number } = {}
	local back: { number } = {}
	local list: { Face } = {}
	for _, q in around do
		if q ~= p then
			table.clear(list)
			faces(q, list)
			for _, g in list do
				local dot = g.n:Dot(n)
				if dot > 0.999 then
					table.insert(front, g.d)
				elseif dot < -0.999 then
					table.insert(back, g.d)
				end
			end
		end
	end
	local function clear(planes: { number }, d: number): boolean
		for _, q in planes do
			if math.abs(q - d) < CLEAR then
				return false
			end
		end
		return true
	end
	local step = 0.05
	while step <= size * 0.6 do
		if clear(front, d0 - step) and holds(pulled(p, axis, sign, step)) then
			return "pull", step
		end
		step += 0.02
	end
	for _, t in { -0.04, 0.04, -0.06, 0.06, -0.08, 0.08, -0.1, 0.1, -0.13, 0.13 } do
		if clear(front, d0 + t) and clear(back, e0 - t) and holds(p.Size, p.CFrame + n * t) then
			return "shift", t
		end
	end
	return nil, 0
end

-- Whether `p` of the prop `own` at a new size and frame leaves the prop in no more pieces than now
-- (ConnectLint's links between its visible parts). Studio B69: a frost cap whose underside the pass pulled
-- up off its stone, with the stone's top pulled down, floated 0.07 over it (World.spec's ConnectLint). A
-- move that keeps every part `p` touches is fine at once; one that parts it from some counts the pieces.
local function keepsWhole(own: Instance?, p: BasePart): (Vector3, CFrame) -> boolean
	if not own or p.Transparency >= 0.95 then
		return function(_: Vector3, _: CFrame): boolean
			return true
		end
	end
	local parts: { BasePart } = {}
	local near: { BasePart } = {}
	for _, q in own:GetDescendants() do
		if q:IsA("BasePart") and q.Transparency < 0.95 then
			table.insert(parts, q)
			if q ~= p and ConnectLint.linked(p.CFrame, p.Size, q.CFrame, q.Size) then
				table.insert(near, q)
			end
		end
	end
	local function pieces(sz: Vector3, cf: CFrame): number
		local up: { number } = {}
		for i = 1, #parts do
			up[i] = i
		end
		local function find(i: number): number
			while up[i] ~= i do
				up[i] = up[up[i]]
				i = up[i]
			end
			return i
		end
		local count = #parts
		for i = 1, #parts - 1 do
			local a = parts[i]
			local ca, sa = if a == p then cf else a.CFrame, if a == p then sz else a.Size
			for j = i + 1, #parts do
				local b = parts[j]
				local cb, sb = if b == p then cf else b.CFrame, if b == p then sz else b.Size
				if find(i) ~= find(j) and ConnectLint.linked(ca, sa, cb, sb) then
					up[find(i)] = find(j)
					count -= 1
				end
			end
		end
		return count
	end
	local now: number? = nil
	return function(sz: Vector3, cf: CFrame): boolean
		local all = true
		for _, q in near do
			if not ConnectLint.linked(cf, sz, q.CFrame, q.Size) then
				all = false
				break
			end
		end
		if all then
			return true
		end
		if now == nil then
			now = pieces(p.Size, p.CFrame)
		end
		return pieces(sz, cf) <= (now :: number)
	end
end

-- Decor props are placed at random, so two of their faces can meet in one plane anywhere (a prop on
-- a ledge, two props in a clump, a rung against a rail at a small scale). The world build calls this
-- after placing decor: every coplanar overlap that involves a decor part pulls that part's face (the
-- smaller decor part's, when both are decor) inwards, to a depth clear of every other face plane of
-- the props involved (a thin part shifts a little instead), so nothing flickers (owner review 2026-12-04). Structure is never moved: its
-- overlaps are fixed in the builders (World.spec). Returns the number of faces moved.
function CoplanarLint.resolveDecor(root: Instance): number
	local moved = 0
	local function partsOf(m: Instance?, extra: BasePart): { BasePart }
		local out: { BasePart } = { extra }
		if m then
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(out, d)
				end
			end
		end
		return out
	end
	for _ = 1, 4 do
		local n = 0
		local done: { [BasePart]: boolean } = {}
		for _, f in CoplanarLint.check(root, CoplanarLint.skipBuried, true) do
			if done[f.a] or done[f.b] then
				continue -- one move per part per pass; the next pass sees the new faces
			end
			local da, db = CoplanarLint.decorOf(f.a, root), CoplanarLint.decorOf(f.b, root)
			if not (da or db) then
				continue
			end
			local order = { f.a, f.b }
			if not da then
				order = { f.b }
			elseif not db then
				order = { f.a }
			elseif f.b.Size.X * f.b.Size.Y * f.b.Size.Z < f.a.Size.X * f.a.Size.Y * f.a.Size.Z then
				order = { f.b, f.a }
			end
			for _, p in order do
				local axis, sign, size = faceAxis(p, f.normal)
				if axis then
					local other = if p == f.a then f.b else f.a
					local own = CoplanarLint.decorOf(p, root)
					local around = partsOf(own, other)
					for _, q in partsOf(CoplanarLint.decorOf(other, root), other) do
						table.insert(around, q)
					end
					local kind, amount = clearMove(p, f.normal, size, around, axis :: number, sign, keepsWhole(own, p))
					if kind == "pull" then
						pullIn(p, axis, sign, amount)
					elseif kind == "shift" then
						p.CFrame = p.CFrame + f.normal * amount
					end
					if kind then
						done[p] = true
						n += 1
						break
					end
				end
			end
		end
		moved += n
		if n == 0 then
			break
		end
	end
	return moved
end

function CoplanarLint.format(found: { Finding }, limit: number, root: Instance?): string
	local lines = { `{#found} coplanar overlaps` }
	for i = 1, math.min(#found, limit) do
		local f = found[i]
		local function name(p: BasePart): string
			return if root then string.sub(p:GetFullName(), #root:GetFullName() + 2) else p:GetFullName()
		end
		table.insert(
			lines,
			string.format(
				"  %s ~ %s (gap %.3f, n %.1f,%.1f,%.1f)",
				name(f.a),
				name(f.b),
				f.gap,
				f.normal.X,
				f.normal.Y,
				f.normal.Z
			)
		)
	end
	return table.concat(lines, "\n")
end

return CoplanarLint
