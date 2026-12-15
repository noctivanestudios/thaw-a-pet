--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- SCAR-05, the Heartwood's west move (owner 2026-12-09, option 2): how much of the giant tree's crown the
-- Radiant Scar's star beam and its floating debris (SCAR-02) hide from the two far cameras of
-- Heartwood.cameras: the Scar's entry and the far (entry) end of the Polar Expanse.
--
-- Builds the whole world offline (world_env.luau) and casts one ray per screen pixel (1280 x 720,
-- vertical field of view 70 degrees, the Roblox default) over the crown's screen box. A crown ray is one
-- that hits a crown part (every tree part but the trunk and its seams). It is blocked when, in front of
-- that hit, it meets:
--   * glow: the light column's camera-facing Beam ("Glow", 12 studs wide at the foot, 20 at the head);
--   * core: the column's Neon part (2.4 studs square);
--   * debris: a part of a model with the `Floating` attribute (the star shards, earth chunks and
--     crystal floaters over the crater).
-- An "edge" ray lies within EDGE pixels of the crown's silhouette; the rest are interior. The gap is
-- the narrowest horizontal distance, in pixels and degrees, between the crown's silhouette and the
-- glow (or the debris) in the same screen row (0 when they overlap). "Other" counts, apart, the crown
-- rays any other part of the Polar Expanse or the Scar hides (walls, Polar's landmark). Every shape
-- counts as its box.
--
-- 2026-12-09 (Studio QA V38, V41): the cameras come from Heartwood.cameras(root), so the Polar camera is
-- the one Heartwood.polarCamera picks from the built geometry; each camera also prints Heartwood.farView
-- (eye gap, hidden crown samples, beam boxes crossing crown boxes). Another engine's Random is emulated
-- with `--salt N`: every Random.new(seed) becomes Random.new(mix(seed, N)), so every roll in the build
-- (landmark sides, debris turns, the crown's limb jitter) comes out as from a different generator.
-- `--unpinned` drops Biome.LANDMARK_SIDE (the Scar's crater side rolls again, as before build 37).
--
--   lune run tools/sim/heartwood_sight.luau [--salt N] [--unpinned]   the two cameras at HeartwoodLayout.TREE
--   lune run tools/sim/heartwood_sight.luau --scan [--xs -70,-60]
--       the same measure with the crown moved to other tree x (default -90..50 by 10) at the layout's z
--       and 30 studs either way, 2-pixel rays (for choosing the place)
local env = require("./lune_env")
require("./world_env").install(env)
local process = require("@lune/process")

local saltAt = table.find(process.args, "--salt")
local salt = if saltAt then tonumber(process.args[saltAt + 1]) or 0 else 0
if salt ~= 0 then
	local plain = env.Random.new
	env.Random.new = function(seed: number?)
		local s = math.floor(seed or 0) % 4294967296
		return plain((s * 2654435761 + salt * 2246822519 + 374761393) % 4294967296)
	end
end

local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Shared = env.game:GetService("ReplicatedStorage").Shared
local World = env.require(WB.World)
local Heartwood = env.require(WB.Heartwood)
local HL = env.require(Shared.HeartwoodLayout)

local W, H = 1280, 720
local F = (H / 2) / math.tan(math.rad(35))
local EDGE = 3 -- pixels: a blocked crown ray this close to the silhouette counts as the crown's edge
local MARGIN = 260 -- pixels beyond the crown's box searched for the glow and the debris (the gap)
local CAMS = { scar_entry = true, polar_far_end = true }

-- a part as plain numbers: centre, axes, half size, bounding radius
local function box(p, dx: number?, dz: number?)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
	local h = p.Size / 2
	return {
		px = x + (dx or 0),
		py = y,
		pz = z + (dz or 0),
		ax = { r00, r10, r20 },
		ay = { r01, r11, r21 },
		az = { r02, r12, r22 },
		hx = h.X,
		hy = h.Y,
		hz = h.Z,
		rad = h.Magnitude,
		part = p,
	}
end

-- the ray's entry distance into box b (nil when it misses it within tmax)
local function hitBox(b, ox, oy, oz, dx, dy, dz, tmax): number?
	local cx, cy, cz = b.px - ox, b.py - oy, b.pz - oz
	local proj = cx * dx + cy * dy + cz * dz
	if proj < -b.rad or proj - b.rad > tmax then
		return nil
	end
	if cx * cx + cy * cy + cz * cz - proj * proj > b.rad * b.rad then
		return nil
	end
	local t0, t1 = 0, tmax
	for k = 1, 3 do
		local a = if k == 1 then b.ax elseif k == 2 then b.ay else b.az
		local h = if k == 1 then b.hx elseif k == 2 then b.hy else b.hz
		local lo = -(cx * a[1] + cy * a[2] + cz * a[3])
		local ld = dx * a[1] + dy * a[2] + dz * a[3]
		if math.abs(ld) < 1e-9 then
			if math.abs(lo) > h then
				return nil
			end
		else
			local u, v = (-h - lo) / ld, (h - lo) / ld
			if u > v then
				u, v = v, u
			end
			if u > t0 then
				t0 = u
			end
			if v < t1 then
				t1 = v
			end
			if t0 > t1 then
				return nil
			end
		end
	end
	return t0
end

local function firstHit(list, ox, oy, oz, dx, dy, dz, tmax): (number?, any)
	local best: number? = nil
	local which = nil
	for _, b in list do
		local t = hitBox(b, ox, oy, oz, dx, dy, dz, best or tmax)
		if t and (best == nil or t < best) then
			best = t
			which = b
		end
	end
	return best, which
end

if table.find(process.args, "--unpinned") then
	env.require(WB.Biome).LANDMARK_SIDE = {}
end

-- the world: the tree's crown, the column, its glow and the floating debris
local root = World.buildDetached()
local hw = root:FindFirstChild("Heartwood")
local scar = root:FindFirstChild("Biomes"):FindFirstChild("Biome_sanctum")
local tree = hw:FindFirstChild(Heartwood.TREE_NAME)
local crownParts = {}
for _, d in tree:GetDescendants() do
	if d:IsA("BasePart") and not string.match(d.Name, "^Trunk") and not string.match(d.Name, "^Seam") then
		table.insert(crownParts, d)
	end
end
local column = scar:FindFirstChild("LightColumn", true):FindFirstChild("Column")
local glowBeam = column:FindFirstChildWhichIsA("Beam")
local colBox = box(column)
local ends =
	{ column.CFrame * Vector3.new(-column.Size.X / 2, 0, 0), column.CFrame * Vector3.new(column.Size.X / 2, 0, 0) }
local foot = if ends[1].Y < ends[2].Y then ends[1] else ends[2]
local head = if ends[1].Y < ends[2].Y then ends[2] else ends[1]
local axis = (head - foot).Unit
local axisLen = (head - foot).Magnitude
local w0, w1 = glowBeam.Width0, glowBeam.Width1
local debris = {}
local debrisModels = 0
for _, d in scar:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("Floating") ~= nil then
		debrisModels += 1
		for _, p in d:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.95 then
				table.insert(debris, box(p))
			end
		end
	end
end
print(
	string.format(
		"beam foot (%.1f, %.1f, %.1f) head y %.0f, glow %g-%g wide; debris %d parts in %d models; crown %d parts",
		foot.X,
		foot.Y,
		foot.Z,
		head.Y,
		w0,
		w1,
		#debris,
		debrisModels,
		#crownParts
	)
)

-- the camera-facing glow ribbon: the plane through the axis facing the eye; hit when the crossing lies
-- on the axis's length and within half the width there
local function hitGlow(ex, ey, ez, dx, dy, dz, tmax): number?
	local fx, fy, fz = foot.X - ex, foot.Y - ey, foot.Z - ez
	local along = -(fx * axis.X + fy * axis.Y + fz * axis.Z)
	local nx, ny, nz = -fx - axis.X * along, -fy - axis.Y * along, -fz - axis.Z * along
	local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
	nx, ny, nz = nx / nl, ny / nl, nz / nl
	local den = dx * nx + dy * ny + dz * nz
	if math.abs(den) < 1e-9 then
		return nil
	end
	local t = (fx * nx + fy * ny + fz * nz) / den
	if t <= 0 or t > tmax then
		return nil
	end
	local qx, qy, qz = ex + dx * t - foot.X, ey + dy * t - foot.Y, ez + dz * t - foot.Z
	local s = qx * axis.X + qy * axis.Y + qz * axis.Z
	if s < 0 or s > axisLen then
		return nil
	end
	local lx, ly, lz = qx - axis.X * s, qy - axis.Y * s, qz - axis.Z * s
	local half = (w0 + (w1 - w0) * s / axisLen) / 2
	if lx * lx + ly * ly + lz * lz > half * half then
		return nil
	end
	return t
end

-- measure one camera (eye, looking at `at`) against the crown moved by (dx, dz)
local function measure(eye: Vector3, at: Vector3, dxT: number, dzT: number, step: number, others: { BasePart }?)
	local crown = {}
	for _, p in crownParts do
		table.insert(crown, box(p, dxT, dzT))
	end
	local cf = CFrame.lookAt(eye, at)
	local R, U, L = cf.RightVector, cf.UpVector, cf.LookVector
	local function project(q: Vector3): (number?, number?)
		local v = q - eye
		local z = v:Dot(L)
		if z <= 0 then
			return nil, nil
		end
		return W / 2 + F * v:Dot(R) / z, H / 2 - F * v:Dot(U) / z
	end
	local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in crownParts do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local sxp, syp =
						project(p.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z) + Vector3.new(dxT, 0, dzT))
					if sxp then
						x0, x1 = math.min(x0, sxp), math.max(x1, sxp)
						y0, y1 = math.min(y0, syp), math.max(y1, syp)
					end
				end
			end
		end
	end
	x0, x1 = math.floor(x0 / step) * step, math.ceil(x1 / step) * step
	y0, y1 = math.floor(y0 / step) * step, math.ceil(y1 / step) * step
	-- the other parts that can stand in front of the crown's screen box
	local near = {}
	for _, p in others or {} do
		local v = p.Position - eye
		local z = v:Dot(L)
		local rad = (p.Size / 2).Magnitude
		if z + rad > 0 then
			local sx, sy = W / 2 + F * v:Dot(R) / math.max(z, 1), H / 2 - F * v:Dot(U) / math.max(z, 1)
			local rp = if z > rad then F * rad / (z - rad) else math.huge
			if sx + rp >= x0 and sx - rp <= x1 and sy + rp >= y0 and sy - rp <= y1 then
				table.insert(near, box(p))
			end
		end
	end
	local ex, ey, ez = eye.X, eye.Y, eye.Z
	local mask: { [number]: { [number]: boolean } } = {}
	local blocked: { { x: number, y: number, why: string } } = {}
	local out = {
		crown = 0,
		glow = 0,
		core = 0,
		debris = 0,
		any = 0,
		edge = 0,
		other = 0,
		otherBy = {},
		gapGlow = math.huge,
		gapDebris = math.huge,
	}
	for py = y0, y1, step do
		local row: { [number]: boolean } = {}
		mask[py] = row
		local crownXs: { number } = {}
		local glowXs: { number } = {}
		local debrisXs: { number } = {}
		for px = x0 - MARGIN, x1 + MARGIN, step do
			local d = (L * F + R * (px - W / 2) - U * (py - H / 2)).Unit
			local dx, dy, dz = d.X, d.Y, d.Z
			local tc = if px >= x0 and px <= x1 then firstHit(crown, ex, ey, ez, dx, dy, dz, 1e5) else nil
			local tg = hitGlow(ex, ey, ez, dx, dy, dz, tc or 1e5)
			local td = firstHit(debris, ex, ey, ez, dx, dy, dz, tc or 1e5)
			if tg then
				table.insert(glowXs, px)
			end
			if td then
				table.insert(debrisXs, px)
			end
			if tc then
				row[px] = true
				table.insert(crownXs, px)
				out.crown += 1
				local tk = hitBox(colBox, ex, ey, ez, dx, dy, dz, tc)
				if tg or tk or td then
					out.any += 1
					out.glow += if tg then 1 else 0
					out.core += if tk then 1 else 0
					out.debris += if td then 1 else 0
					table.insert(blocked, { x = px, y = py })
				end
				if #near > 0 then
					local to, ob = firstHit(near, ex, ey, ez, dx, dy, dz, tc)
					if to then
						out.other += 1
						local key = ob.part:GetFullName()
						out.otherBy[key] = (out.otherBy[key] or 0) + 1
					end
				end
			end
		end
		for _, cx in crownXs do
			for _, gx in glowXs do
				out.gapGlow = math.min(out.gapGlow, math.abs(cx - gx))
			end
			for _, gx in debrisXs do
				out.gapDebris = math.min(out.gapDebris, math.abs(cx - gx))
			end
		end
	end
	for _, b in blocked do
		local edge = false
		local k = math.ceil(EDGE / step)
		for oy = -k, k do
			for ox = -k, k do
				local r = mask[b.y + oy * step]
				if not (r and r[b.x + ox * step]) then
					edge = true
				end
			end
		end
		if edge then
			out.edge += 1
		end
	end
	return out
end

local function deg(px: number): string
	if px == math.huge then
		return "none in range"
	end
	return string.format("%d px (%.1f deg)", px, math.deg(math.atan(px / F)))
end

local function report(name: string, r)
	print(
		string.format(
			"  %-14s crown rays %5d  blocked %4d (%.1f %%): glow %d, core %d, debris %d; edge %d, interior %d",
			name,
			r.crown,
			r.any,
			100 * r.any / math.max(r.crown, 1),
			r.glow,
			r.core,
			r.debris,
			r.edge,
			r.any - r.edge
		)
	)
	print(string.format("  %-14s gap crown-glow %s, crown-debris %s", "", deg(r.gapGlow), deg(r.gapDebris)))
	print(
		string.format(
			"  %-14s other parts in front of the crown: %d rays (%.1f %%)",
			"",
			r.other,
			100 * r.other / math.max(r.crown, 1)
		)
	)
	local by = {}
	for k, n in r.otherBy do
		table.insert(by, { k = k, n = n })
	end
	table.sort(by, function(a, b)
		return a.n > b.n
	end)
	for i = 1, math.min(#by, 4) do
		print(string.format("  %-14s   %d %s", "", by[i].n, by[i].k))
	end
end

-- the look target of a camera: its look ray over the tree's foot (as Heartwood.cameras aims it)
local function aim(cf: CFrame, treeAt: Vector3): Vector3
	local eye, l = cf.Position, cf.LookVector
	local flat = Vector3.new(treeAt.X - eye.X, 0, treeAt.Z - eye.Z).Magnitude
	local lf = Vector3.new(l.X, 0, l.Z).Magnitude
	return treeAt + Vector3.new(0, eye.Y + l.Y * flat / lf, 0)
end

local cams = {}
for _, c in Heartwood.cameras(root) do
	if CAMS[c.name] then
		cams[c.name] = c.cframe
	end
end
local scan = table.find(process.args, "--scan") ~= nil
local sides = {}
for _, z in root:FindFirstChild("Biomes"):GetChildren() do
	table.insert(sides, string.format("%s %+d", z:GetAttribute("Biome"), z:GetAttribute("LandmarkSide") or 0))
end
table.sort(sides)
print(string.format("salt %d; landmark sides: %s", salt, table.concat(sides, ", ")))
print(string.format("tree at (%.0f, %.0f); crater (column) x %.1f", HL.TREE.X, HL.TREE.Z, column.Position.X))
local ctx = Heartwood.viewContext(root)
print(string.format("view context: crown %d, beam %d, solid %d boxes", #ctx.crown, #ctx.beam, #ctx.solid))
local function farReport(name: string, cf)
	local v = Heartwood.farView(ctx, cf)
	local by = {}
	for k, n in v.hiddenBy do
		table.insert(by, string.format("%d %s", n, k))
	end
	table.sort(by)
	print(
		string.format(
			"  %-14s farView: eye gap %.1f studs, hidden %d/%d samples, beam boxes crossing crown boxes %d, box gap %s px%s",
			name,
			v.eyeGap,
			v.hidden,
			v.samples,
			v.overlaps,
			if v.gapPx == math.huge then "-" else string.format("%.1f", v.gapPx),
			if #by > 0 then " (" .. table.concat(by, "; ") .. ")" else ""
		)
	)
	print(string.format("  %-14s   narrowest: %s", "", v.gapPair))
end
if not scan then
	local others = {}
	local polar = root:FindFirstChild("Biomes"):FindFirstChild("Biome_polar")
	for _, zone in { polar, scar } do
		for _, d in zone:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 and d ~= column then
				local a = d:FindFirstAncestorWhichIsA("Model")
				local floating = false
				while a do
					if a:GetAttribute("Floating") ~= nil then
						floating = true
					end
					a = a.Parent
				end
				if not floating then
					table.insert(others, d)
				end
			end
		end
	end
	for _, name in { "scar_entry", "polar_far_end" } do
		local cf = cams[name]
		local p = cf.Position
		print(string.format("%s eye (%.1f, %.1f, %.1f)", name, p.X, p.Y, p.Z))
		farReport(name, cf)
		report(name, measure(p, aim(cf, HL.TREE), 0, 0, 1, others))
	end
	-- the Polar camera's first choice (Heartwood.cameras without a world: unchecked)
	for _, c in Heartwood.cameras() do
		if c.name == "polar_far_end" then
			local p = c.cframe.Position
			print(string.format("polar first choice (unchecked) eye (%.1f, %.1f, %.1f)", p.X, p.Y, p.Z))
			farReport("polar_first", c.cframe)
		end
	end
else
	-- tree x (absolute) from --xs a,b,c (default -90..50 by 10), at the layout's z and 30 studs either way
	local xs = {}
	local i = table.find(process.args, "--xs")
	if i and process.args[i + 1] then
		for v in string.gmatch(process.args[i + 1], "[^,]+") do
			table.insert(xs, tonumber(v))
		end
	else
		for x = -90, 50, 10 do
			table.insert(xs, x)
		end
	end
	for _, dz in { 0, -30, 30 } do
		for _, x in xs do
			local dx = x - HL.TREE.X
			local line = string.format("tree x %4.0f z %6.0f:", x, HL.TREE.Z + dz)
			for _, name in { "scar_entry", "polar_far_end" } do
				local cf = cams[name]
				local r = measure(cf.Position, aim(cf, HL.TREE + Vector3.new(dx, 0, dz)), dx, dz, 2)
				line ..= string.format(
					"  %s %d/%d (int %d) gap glow %s debris %s",
					name,
					r.any,
					r.crown,
					r.any - r.edge,
					if r.gapGlow == math.huge then "-" else tostring(r.gapGlow),
					if r.gapDebris == math.huge then "-" else tostring(r.gapDebris)
				)
			end
			print(line)
		end
	end
end
