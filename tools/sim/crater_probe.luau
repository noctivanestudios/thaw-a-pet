--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Owner 2026-12-09 (the crater's butterfly ejecta): builds the Radiant Scar offline (world_env.luau) and
-- reports the crater and its ejecta (world/Ejecta): the landmark's parts (SCAR-02-AC3 cap 313), the
-- ejecta's cells and parts per tone, the share of cell area in the wings, the downrange lobe and the
-- forbidden zone, the zone's patches it took, the thrown blocks, the zone's lights, emitters and Neon, and
-- the placement, connection, coplanar and round-shape lints over the zone; round 3 (owner 2026-12-09) the
-- infection's spread (world/Ejecta, Ground/Spread): its parts and tones, the gold cover by distance from the
-- crater and by the Polar and Heartwood walls, the zone patches left and the decor's stages by distance.
-- With `--dump <file.json>` it writes every visible part of the zone and the ejecta cameras (Ejecta.cameras) for
-- tools/sim/heartwood_render.py (the same JSON). The offline Random is not Roblox's: the ejecta itself is
-- pure maths and lands the same in Studio; the zone's patches and decor it gives way to do not. From the
-- repository root:
--
--   lune run tools/sim/crater_probe.luau [--dump <file.json>] [--old <dir>]
local env = require("./lune_env")
require("./world_env").install(env)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Vector3, Enum = roblox.Vector3, roblox.Enum
for i, a in process.args do
	if a == "--old" then
		local dir = process.args[i + 1]
		for _, f in fs.readDir(dir) do
			env.overrides[`world/{f}`] = `{dir}/{f}`
		end
	end
end
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Kit = env.require(WB.Kit)
local Biome = env.require(WB.Biome)
local Materials = env.require(WB.Materials)
local Ejecta = env.require(WB.Ejecta)
local PlacementLint = env.require(WB.PlacementLint)
local ConnectLint = env.require(WB.ConnectLint)
local CoplanarLint = env.require(WB.CoplanarLint)
local RoundLint = env.require(WB.RoundLint)
local LogicLint = env.require(WB.LogicLint)

local root = env.globals.Instance.new("Model")
root.Name = "World"
local biomes = Kit.folder(root, "Biomes")
local t0 = os.clock()
local zone = Biome.build(biomes, "sanctum")
Materials.apply(zone, "sanctum")
print(string.format("Radiant Scar built in %.1f s", os.clock() - t0))

local function parts(r)
	local n = 0
	for _, d in r:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end
local lm = zone.Landmark
print(`landmark parts {parts(lm)} (cap 313); zone parts {parts(zone)}`)
for _, c in lm.Crater:GetChildren() do
	print(string.format("  Crater.%-10s %4d", c.Name, parts(c)))
end
local em, li, neon = 0, 0, 0
for _, d in zone:GetDescendants() do
	if d:IsA("ParticleEmitter") then
		em += 1
	elseif d:IsA("PointLight") then
		li += 1
	elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
		neon += 1
	end
end
print(`zone lights {li} (cap 6), emitters {em} (cap 10), Neon {neon} (cap 110)`)

-- the ejecta
local folder = zone.Ground:FindFirstChild(Ejecta.FOLDER)
local centre, travel, across =
	folder:GetAttribute("Centre"), folder:GetAttribute("Travel"), folder:GetAttribute("Across")
local cs = Ejecta.CELL
local byTone, byLevel, minW = {}, {}, math.huge
-- area by sector (round 2): the two wings, the tongue, the downrange notches, the uprange V, the rest
local area = { plus = 0, minus = 0, tongue = 0, notch = 0, vee = 0, other = 0, total = 0 }
local reach = { plus = 0, minus = 0, down = 0 }
local grid = {} -- "i,j" -> { tone, level }
local hueLo, hueHi, valLo = math.huge, -math.huge, math.huge
for _, d in folder:GetChildren() do
	local t, lv = d:GetAttribute("Tone"), d:GetAttribute("Level")
	byTone[t] = (byTone[t] or 0) + 1
	byLevel[lv] = (byLevel[lv] or 0) + 1
	minW = math.min(minW, d.Size.X, d.Size.Z)
	local h, _, v = d.Color:ToHSV()
	hueLo, hueHi, valLo = math.min(hueLo, h * 360), math.max(hueHi, h * 360), math.min(valLo, v)
	for a = -d.Size.X / 2 + cs / 2, d.Size.X / 2, cs do
		for b = -d.Size.Z / 2 + cs / 2, d.Size.Z / 2, cs do
			local q = d.CFrame:PointToWorldSpace(Vector3.new(a, 0, b))
			local rel = Vector3.new(q.X - centre.X, 0, q.Z - centre.Z)
			local u, v = rel:Dot(travel), rel:Dot(across)
			grid[`{math.floor(u / cs)},{math.floor(v / cs)}`] = { t, lv }
			local phi = math.deg(math.atan2(v, u))
			local ap = math.abs(phi)
			local cellArea = cs * cs
			area.total += cellArea
			if ap >= 128 then
				area.vee += cellArea
			elseif ap <= 14 then
				area.tongue += cellArea
				reach.down = math.max(reach.down, u)
			elseif ap < 40 then
				area.notch += cellArea
			elseif ap >= 40 then
				if v > 0 then
					area.plus += cellArea
					reach.plus = math.max(reach.plus, v)
				else
					area.minus += cellArea
					reach.minus = math.max(reach.minus, -v)
				end
			else
				area.other += cellArea
			end
		end
	end
end
local tones, levels = {}, {}
for t = 1, #Ejecta.TONES do
	table.insert(tones, `{t}:{byTone[t] or 0}`)
end
for l = 0, Ejecta.LEVELS do
	table.insert(levels, `{l}:{byLevel[l] or 0}`)
end
print(
	`ejecta cells {folder:GetAttribute("Cells")}, parts {#folder:GetChildren()} (cap {Ejecta.MAX_CELL_PARTS}), tones (parts) {table.concat(
		tones,
		" "
	)}, levels (parts) {table.concat(levels, " ")}, narrowest part side {minW}, raised cells {folder:GetAttribute(
		"Raised"
	)}, trimmed {folder:GetAttribute("Trimmed")}`
)
print(string.format("  colours: hue %.0f-%.0f deg, value >= %.2f", hueLo, hueHi, valLo))
print(
	string.format(
		"  area %.0f: wing +v %.0f, wing -v %.0f (wings %.0f%%), tongue %.0f, downrange notches %.0f, uprange V %.0f",
		area.total,
		area.plus,
		area.minus,
		100 * (area.plus + area.minus) / area.total,
		area.tongue,
		area.notch,
		area.vee
	)
)
print(string.format("  reach from the centre: +v %.0f, -v %.0f, downrange %.0f", reach.plus, reach.minus, reach.down))
-- clumps and steps, cell by cell
local lone, steps, edgeHigh, cellsN = 0, 0, 0, 0
local Landmarks = env.require(WB.Landmarks)
for name, c in grid do
	cellsN += 1
	local i, j = string.match(name, "^(-?%d+),(-?%d+)$")
	i, j = tonumber(i), tonumber(j)
	local same, nb = false, 0
	for dj = -1, 1 do
		for di = -1, 1 do
			if di ~= 0 or dj ~= 0 then
				local o = grid[`{i + di},{j + dj}`]
				if o then
					nb += 1
					if o[1] == c[1] then
						same = true
					end
					if math.abs(o[2] - c[2]) > 1 then
						steps += 1
					end
				else
					local nu, nv = (i + di + 0.5) * cs, (j + dj + 0.5) * cs
					if c[2] > 1 and Ejecta.rimGap(Landmarks.SANCTUM_BOWL, nu, nv) >= Ejecta.INNER then
						edgeHigh += 1
					end
				end
			end
		end
	end
	if nb > 0 and not same then
		lone += 1
	end
end
print(
	`  cells {cellsN}: lone-tone cells {lone}, neighbour steps over one level {steps}, raised edges over one level {edgeHigh}`
)
print(
	`  thrown blocks {zone:GetAttribute("EjectaThrown")} ({parts(lm.Crater:FindFirstChild(Ejecta.THROWN))} parts), zone patches taken {zone:GetAttribute(
		"EjectaPatchesTaken"
	)}`
)
-- nothing (but the crater) stands sunk in a raised cell
local sunk = 0
local raisedParts = {}
for _, d in folder:GetChildren() do
	if d:GetAttribute("Level") > 0 then
		table.insert(raisedParts, d)
	end
end
for _, d in zone:GetDescendants() do
	if
		d:IsA("BasePart")
		and not d:IsDescendantOf(zone.Ground)
		and not d:IsDescendantOf(lm.Crater)
		and d.Transparency < 0.95
	then
		local p = d.Position
		local lo = p.Y - d.Size.Y / 2
		for _, c in raisedParts do
			local top = c.Position.Y + c.Size.Y / 2
			local l = c.CFrame:PointToObjectSpace(p)
			if math.abs(l.X) < c.Size.X / 2 and math.abs(l.Z) < c.Size.Z / 2 and lo < top - 0.05 and p.Y > -2 then
				sunk += 1
				print("  sunk in a step: " .. d:GetFullName())
				break
			end
		end
	end
end
print(`  parts standing sunk in a raised cell: {sunk}`)
-- the path's distance to the nearest cell (edge)
local fa = zone.IceField:GetAttributes()
local pts = {}
for k = 1, fa.PathCount do
	table.insert(pts, fa[`Path{k}`])
end
local function toPath(q)
	local best = math.huge
	for k = 1, #pts - 1 do
		local a, c = pts[k], pts[k + 1]
		local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
		local tt = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
		local p = a + ab * tt
		best = math.min(best, Vector3.new(q.X - p.X, 0, q.Z - p.Z).Magnitude)
	end
	return best
end
local nearest = math.huge
for _, d in folder:GetChildren() do
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local q = d.CFrame:PointToWorldSpace(Vector3.new(sx * d.Size.X / 2, 0, sz * d.Size.Z / 2))
			nearest = math.min(nearest, toPath(q) - fa.PathWidth / 2)
		end
	end
end
print(string.format("  nearest cell corner to the path's edge: %.1f studs", nearest))
local gate = Vector3.new(0, 0, -3894)
local gateNear = math.huge
for _, d in folder:GetChildren() do
	gateNear = math.min(gateNear, Vector3.new(d.Position.X - gate.X, 0, d.Position.Z - gate.Z).Magnitude)
end
for _, d in lm.Crater:FindFirstChild(Ejecta.THROWN):GetChildren() do
	gateNear = math.min(gateNear, Vector3.new(d.Position.X - gate.X, 0, d.Position.Z - gate.Z).Magnitude)
end
print(string.format("  nearest ejecta part to the Heartwood gate (0, -3894): %.0f studs", gateNear))

-- round 3, the infection's spread (owner 2026-12-09): its cells, parts and tones, its cover of the zone's
-- ground by distance from the crater (a gradient: densest by it, thinning to the walls), by the Polar wall
-- (north) and the Heartwood wall (south), its gap to the path, the zone patches left, the decor by stage and
-- distance
local sf = zone.Ground:FindFirstChild(Ejecta.SPREAD_FOLDER)
if sf then
	local sTone, sMin, sNear, sGate = {}, math.huge, math.huge, math.huge
	local band = {} -- 30-stud band from the crater centre -> { spread area, zone area }
	local polar, south = { 0, 0 }, { 0, 0 }
	local o = zone.Ground.Base and zone.Ground.Base.Position or Vector3.new(0, 0, -3662)
	local hz = 232
	-- the gold ground's cover: the spread and the ejecta's cells
	local gold = table.clone(sf:GetChildren())
	for _, d in folder:GetChildren() do
		table.insert(gold, d)
	end
	for _, d in sf:GetChildren() do
		local t = d:GetAttribute("Tone")
		sTone[t] = (sTone[t] or 0) + 1
		sMin = math.min(sMin, d.Size.X, d.Size.Z)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local q = d.CFrame:PointToWorldSpace(Vector3.new(sx * d.Size.X / 2, 0, sz * d.Size.Z / 2))
				sNear = math.min(sNear, toPath(q) - fa.PathWidth / 2)
			end
		end
		sGate = math.min(
			sGate,
			Vector3.new(d.Position.X - gate.X, 0, d.Position.Z - gate.Z).Magnitude - math.max(d.Size.X, d.Size.Z) / 2
		)
	end
	for _, d in gold do
		for a = -d.Size.X / 2 + cs / 2, d.Size.X / 2, cs do
			for b = -d.Size.Z / 2 + cs / 2, d.Size.Z / 2, cs do
				local q = d.CFrame:PointToWorldSpace(Vector3.new(a, 0, b))
				local r = Vector3.new(q.X - centre.X, 0, q.Z - centre.Z).Magnitude
				local k = math.floor(r / 30)
				band[k] = band[k] or { 0, 0 }
				band[k][1] += cs * cs
			end
		end
	end
	-- the zone's ground by band (every ground stud but the path's strip), sampled on a 3-stud grid
	local polarZ, southZ = o.Z + hz - 60, o.Z - hz + 60
	for x = o.X - 138 + 1.5, o.X + 138, 3 do
		for z = o.Z - hz + 1.5, o.Z + hz, 3 do
			local q = Vector3.new(x, 0, z)
			if toPath(q) > fa.PathWidth / 2 then
				local r = Vector3.new(q.X - centre.X, 0, q.Z - centre.Z).Magnitude
				local k = math.floor(r / 30)
				band[k] = band[k] or { 0, 0 }
				band[k][2] += 9
				if z > polarZ then
					polar[2] += 9
				elseif z < southZ then
					south[2] += 9
				end
			end
		end
	end
	for _, d in gold do
		for a = -d.Size.X / 2 + cs / 2, d.Size.X / 2, cs do
			for b = -d.Size.Z / 2 + cs / 2, d.Size.Z / 2, cs do
				local q = d.CFrame:PointToWorldSpace(Vector3.new(a, 0, b))
				if q.Z > polarZ then
					polar[1] += 9
				elseif q.Z < southZ then
					south[1] += 9
				end
			end
		end
	end
	local tl = {}
	for t = 1, #Ejecta.TONES do
		table.insert(tl, `{t}:{sTone[t] or 0}`)
	end
	print(
		`spread cells {sf:GetAttribute("Cells")}, parts {#sf:GetChildren()} (cap {Ejecta.SPREAD.MAX_PARTS}), trimmed {sf:GetAttribute(
			"Trimmed"
		)}, tones (parts) {table.concat(tl, " ")}, narrowest side {sMin}`
	)
	local bl = {}
	for k = 0, 9 do
		if band[k] and band[k][2] > 0 then
			table.insert(bl, string.format("%d-%d %.0f%%", k * 30, k * 30 + 30, 100 * band[k][1] / band[k][2]))
		end
	end
	print("  gold ground (spread + ejecta) cover by distance from the crater centre: " .. table.concat(bl, ", "))
	print(
		string.format(
			"  cover within 60 studs of the Polar wall %.0f%%, of the Heartwood wall %.0f%%",
			100 * polar[1] / polar[2],
			100 * south[1] / south[2]
		)
	)
	print(
		string.format(
			"  nearest spread corner to the path's edge: %.1f studs; to the Heartwood gate %.0f studs",
			sNear,
			sGate
		)
	)
	-- round 4 (owner 2026-12-09: patches up to the walls and in every corner): the floor inside the walls'
	-- faces (side walls 120 studs from the origin, end walls 223), its outer band (within 40 studs of a face)
	-- by quadrant: gold cover and the gold parts there; the corners (60 x 60); gold parts touching a face;
	-- the wall stains
	local fx, fz, bandW = 120, 223, 40
	local quad, corner = {}, {}
	local function qk(x, z)
		return `{if x < o.X then "W" else "E"}{if z < o.Z then "S" else "N"}`
	end
	for x = o.X - fx + 1.5, o.X + fx, 3 do
		for z = o.Z - fz + 1.5, o.Z + fz, 3 do
			local q = Vector3.new(x, 0, z)
			local ex, ez = fx - math.abs(x - o.X), fz - math.abs(z - o.Z)
			if math.min(ex, ez) < bandW and toPath(q) > fa.PathWidth / 2 then
				local k = qk(x, z)
				quad[k] = quad[k] or { 0, 0, {} }
				quad[k][2] += 9
				if ex < 60 and ez < 60 then
					corner[k] = corner[k] or { 0, 0, {} }
					corner[k][2] += 9
				end
			end
		end
	end
	local touching = 0
	for _, d in gold do
		local hit = false
		for a = -d.Size.X / 2 + cs / 2, d.Size.X / 2, cs do
			for b = -d.Size.Z / 2 + cs / 2, d.Size.Z / 2, cs do
				local q = d.CFrame:PointToWorldSpace(Vector3.new(a, 0, b))
				local ex, ez = fx - math.abs(q.X - o.X), fz - math.abs(q.Z - o.Z)
				local k = qk(q.X, q.Z)
				if math.min(ex, ez) < bandW and quad[k] then
					quad[k][1] += cs * cs
					quad[k][3][d] = true
				end
				if ex < 60 and ez < 60 and corner[k] then
					corner[k][1] += cs * cs
					corner[k][3][d] = true
				end
				if math.min(ex, ez) < 3 then
					hit = true
				end
			end
		end
		if hit then
			touching += 1
		end
	end
	local ql, cl = {}, {}
	local bandGold, bandArea = 0, 0
	for _, k in { "WN", "EN", "WS", "ES" } do
		local qd, cn = quad[k], corner[k]
		local np, nc = 0, 0
		for _ in qd[3] do
			np += 1
		end
		for _ in cn[3] do
			nc += 1
		end
		bandGold += qd[1]
		bandArea += qd[2]
		table.insert(ql, string.format("%s %.0f%% (%d parts)", k, 100 * qd[1] / qd[2], np))
		table.insert(cl, string.format("%s %.0f%% (%d parts)", k, 100 * cn[1] / cn[2], nc))
	end
	print(
		string.format("  outer band (within %d studs of a wall face): %.0f%% gold; ", bandW, 100 * bandGold / bandArea)
			.. table.concat(ql, ", ")
	)
	print("  corners (60 x 60): " .. table.concat(cl, ", "))
	local stainFolder = if Ejecta.STAINS then zone.Ground:FindFirstChild(Ejecta.STAINS.FOLDER) else nil
	local stainParts = if stainFolder then #stainFolder:GetChildren() else 0
	print(
		`  gold parts with a cell within 3 studs of a wall face: {touching}; wall stains {sf:GetAttribute("Stains")} ({stainParts} parts)`
	)
	if stainFolder then
		for _, d in stainFolder:GetChildren() do
			if string.find(d.Name, "Band$") then
				print(
					string.format(
						"    %s at (%.1f, %.1f) %.1f wide, %.1f tall",
						d.Name,
						d.Position.X,
						d.Position.Z,
						d.Size.Z,
						d.Size.Y
					)
				)
			end
		end
	end
end
local left = {}
for _, d in zone.Ground.Patches:GetChildren() do
	local k = `{d:GetAttribute("Ground")}:{string.match(d.Name, "^%a+")}`
	left[k] = (left[k] or 0) + 1
end
local ll = {}
for k, n in left do
	table.insert(ll, `{k} {n}`)
end
table.sort(ll)
print("  zone patches left: " .. table.concat(ll, ", "))
local stages = {} -- stage -> { by 60-stud band }
for _, d in zone:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("Bloom") then
		local p = d:GetPivot().Position
		local k = math.floor(Vector3.new(p.X - centre.X, 0, p.Z - centre.Z).Magnitude / 60)
		local st = d:GetAttribute("Bloom")
		stages[st] = stages[st] or {}
		stages[st][k] = (stages[st][k] or 0) + 1
	end
end
for _, st in { "hallowed", "turning", "wild" } do
	local row = {}
	for k = 0, 4 do
		table.insert(row, tostring((stages[st] or {})[k] or 0))
	end
	print(`  decor {st} by 60-stud band from the crater: {table.concat(row, "/")}`)
end

-- lints over the zone
local res = PlacementLint.check(root)
print(`placement lint: {#res.fails} fail(s), {#res.warns} warning(s)`)
if #res.fails > 0 then
	print(PlacementLint.format(res, 12))
end
local ws = env.game:GetService("Workspace")
ws:SetAttribute("OfflineDom", true)
root.Parent = ws
local ok, islands = pcall(ConnectLint.check, root)
root.Parent = nil
if ok then
	print(`connect lint: {#islands} floating island(s)`)
	if #islands > 0 then
		print(ConnectLint.format(islands, 12))
	end
else
	print("connect lint error: " .. tostring(islands))
end
-- as World.build does: decor that meets a face in one plane is pulled apart (round 3: the lint's plane test
-- at the world's far offset also pairs faces a fraction of a degree apart)
local resolved = CoplanarLint.resolveDecor(root)
print(`coplanar: decor faces pulled apart (World.build's pass): {resolved}`)
local found = CoplanarLint.check(root, CoplanarLint.skipBuried)
local onCrater = {}
for _, fd in found do
	for _, part in { fd.a, fd.b } do
		if
			part:IsDescendantOf(lm.Crater)
			or part:IsDescendantOf(folder)
			or part:IsDescendantOf(zone.Ground.Patches)
			or (
				zone.Ground:FindFirstChild(Ejecta.SPREAD_FOLDER)
				and part:IsDescendantOf(zone.Ground[Ejecta.SPREAD_FOLDER])
			)
		then
			table.insert(onCrater, fd)
			break
		end
	end
end
print(
	`coplanar: {#found} overlap(s) in the zone, {#onCrater} on the crater, the ejecta, the spread or the zone's patches`
)
if #onCrater > 0 then
	print(CoplanarLint.format(onCrater, 20, root))
end
local round = RoundLint.check(zone, root)
print(`round shapes: {#round}`)
local findings, waived = LogicLint.check(root)
local errs, warns = 0, 0
for _, f in findings do
	if f.severity == "error" then
		errs += 1
	else
		warns += 1
	end
end
print(`logic lint: {errs} error(s), {warns} warning(s), {#waived} waived`)
if #findings > 0 then
	print(LogicLint.format(findings, 20))
end

-- the cameras; round 4 (Studio build 54): for each view, the length of its sight line through the box of a
-- visible part outside the ground and the view's `accept` (0: ClearEye keeps the eye), and the eye's height
local cams = Ejecta.cameras(root)
local sightBoxes = {}
for _, d in zone:GetDescendants() do
	if d:IsA("BasePart") and d.Transparency < 0.6 and not d:IsDescendantOf(zone.Ground) then
		local lo, hi = d.Position, d.Position
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local q =
						d.CFrame:PointToWorldSpace(Vector3.new(sx * d.Size.X / 2, sy * d.Size.Y / 2, sz * d.Size.Z / 2))
					lo, hi = lo:Min(q), hi:Max(q)
				end
			end
		end
		table.insert(sightBoxes, { lo = lo, hi = hi, part = d })
	end
end
local function through(eye, target, accept)
	local d = target - eye
	local len, u = d.Magnitude, d.Unit
	local inside, first = 0, nil
	for _, b in sightBoxes do
		if not (accept and b.part:IsDescendantOf(accept)) then
			local t0, t1 = 0, len
			for _, a in
				{ { eye.X, u.X, b.lo.X, b.hi.X }, { eye.Y, u.Y, b.lo.Y, b.hi.Y }, { eye.Z, u.Z, b.lo.Z, b.hi.Z } }
			do
				if math.abs(a[2]) < 1e-9 then
					if a[1] < a[3] or a[1] > a[4] then
						t0, t1 = 1, 0
					end
				else
					local ta, tb = (a[3] - a[1]) / a[2], (a[4] - a[1]) / a[2]
					t0, t1 = math.max(t0, math.min(ta, tb)), math.min(t1, math.max(ta, tb))
				end
			end
			if t1 > t0 then
				inside += t1 - t0
				first = first or b.part:GetFullName()
			end
		end
	end
	return inside, first
end
for _, v in Ejecta.views(root) do
	local l = (v.target - v.eye).Unit
	local inside, first = through(v.eye, v.target, v.accept)
	print(
		string.format(
			"camera %-10s (%.1f, %.1f, %.1f) look (%.3f, %.3f, %.3f), %.0f studs to its target, %.1f studs of it through other parts' boxes%s",
			v.name,
			v.eye.X,
			v.eye.Y,
			v.eye.Z,
			l.X,
			l.Y,
			l.Z,
			(v.target - v.eye).Magnitude,
			inside,
			if first then ` (first {first})` else ""
		)
	)
end

for i, v in process.args do
	if v == "--dump" and process.args[i + 1] then
		local out = { parts = {}, cameras = {} }
		for _, d in zone:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				local c = d.Color
				local shape = "block"
				if d:IsA("WedgePart") then
					shape = "wedge"
				elseif d:IsA("Part") and d.Shape ~= Enum.PartType.Block then
					shape = string.lower(d.Shape.Name)
				end
				table.insert(out.parts, {
					size = { d.Size.X, d.Size.Y, d.Size.Z },
					cframe = { d.CFrame:GetComponents() },
					color = { c.R, c.G, c.B },
					material = d.Material.Name,
					transparency = d.Transparency,
					shape = shape,
				})
			end
		end
		for _, c in cams do
			table.insert(out.cameras, { name = c.name, cframe = { c.cframe:GetComponents() } })
		end
		fs.writeFile(process.args[i + 1], serde.encode("json", out, false))
		print(`wrote {#out.parts} parts and {#out.cameras} cameras to {process.args[i + 1]}`)
	end
end
