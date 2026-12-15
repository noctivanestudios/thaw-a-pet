--!strict
-- Game copy of C:/Noctivane/Tools/Creative/studio/SpatialAudit.luau (studio tool, penetration shared with Hub); used by CORE-06-AC2.
-- Noctivane SpatialAudit: read-only spatial and material validation of a built area in Roblox Studio.
-- Finds floating and sunk objects, clipping, odd tilts, scale outliers, rows/grids and mirrored
-- layouts, empty and cluttered cells, material soup and default-material overuse, and proposes
-- camera positions for the screenshot review set. Changes nothing.
--
-- Run through Studio MCP `execute_luau` (Edit mode, or the Server datamodel in a playtest):
--   local SA = (function() <contents of this file> end)()
--   return SA.report(workspace.World.Village, { cell = 40, ground = { workspace.World.Village.Paving } })
--   return SA.views(workspace.World.Village, { front = Vector3.new(0, 0, -1) })  -- for screen_capture
--
-- "Placed objects" are the Models and BaseParts that are children of `root` or of Folders under it
-- (Models are not descended into). Objects with the attribute `AuditIgnore` (on themselves or an
-- ancestor below root) are skipped: use it for things that hover or tilt on purpose.

local Workspace = game:GetService("Workspace")

local SpatialAudit = {}

local DEFAULTS = {
	floatTol = 0.6, -- studs of air under an object before it "floats"
	sinkTol = 1.5, -- studs below the ground surface before it "sinks"
	overlapTol = 0.6, -- interpenetration depth that counts as clipping
	tiltMax = 8, -- degrees off vertical before a model counts as tilted
	cell = 32, -- studs per density cell
	rowMin = 4, -- objects in a line that make a "row"
	top = 12, -- findings listed per category
}

local function opt(o: { [string]: any }?, key: string): any
	if o and o[key] ~= nil then
		return o[key]
	end
	return (DEFAULTS :: any)[key]
end

local function ignored(inst: Instance, root: Instance): boolean
	local node: Instance? = inst
	while node and node ~= root do
		if node:GetAttribute("AuditIgnore") then
			return true
		end
		node = node.Parent
	end
	return false
end

local function collect(root: Instance, out: { Instance })
	for _, child in root:GetChildren() do
		if child:IsA("Folder") then
			collect(child, out)
		elseif child:IsA("Model") or child:IsA("BasePart") then
			table.insert(out, child)
		end
	end
end

local function bounds(inst: Instance): (CFrame, Vector3)
	if inst:IsA("Model") then
		return inst:GetBoundingBox()
	end
	local p = inst :: BasePart
	return p.CFrame, p.Size
end

local function family(name: string): string
	-- "Gift_C", "Lamp3", "DeckPost-1_0" -> "Gift", "Lamp", "DeckPost"
	local base = string.match(name, "^([%a]+)") or name
	return base
end

local function short(inst: Instance, root: Instance): string
	local path = inst.Name
	local node = inst.Parent
	while node and node ~= root and node.Parent do
		path = node.Name .. "/" .. path
		node = node.Parent
	end
	return path
end

local function fmt(v: Vector3): string
	return string.format("(%d, %d, %d)", math.floor(v.X + 0.5), math.floor(v.Y + 0.5), math.floor(v.Z + 0.5))
end

local function corners(cf: CFrame, size: Vector3): { Vector3 }
	local h = size / 2
	local out = {}
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(out, cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)))
			end
		end
	end
	return out
end

local function aabb(cf: CFrame, size: Vector3): (Vector3, Vector3)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, c in corners(cf, size) do
		lo, hi = lo:Min(c), hi:Max(c)
	end
	return lo, hi
end

-- Interpenetration depth of two oriented boxes along their six face axes (0 = apart).
function SpatialAudit.penetration(a: CFrame, as: Vector3, b: CFrame, bs: Vector3): number
	local depth = math.huge
	local d = b.Position - a.Position
	local axes = { a.RightVector, a.UpVector, a.LookVector, b.RightVector, b.UpVector, b.LookVector }
	local function radius(cf: CFrame, s: Vector3, axis: Vector3): number
		return math.abs(cf.RightVector:Dot(axis)) * s.X / 2
			+ math.abs(cf.UpVector:Dot(axis)) * s.Y / 2
			+ math.abs(cf.LookVector:Dot(axis)) * s.Z / 2
	end
	for _, axis in axes do
		local overlap = radius(a, as, axis) + radius(b, bs, axis) - math.abs(d:Dot(axis))
		if overlap <= 0 then
			return 0
		end
		depth = math.min(depth, overlap)
	end
	return depth
end

local function median(list: { number }): number
	table.sort(list)
	local n = #list
	if n == 0 then
		return 0
	end
	return if n % 2 == 1 then list[(n + 1) // 2] else (list[n // 2] + list[n // 2 + 1]) / 2
end

type Item = { inst: Instance, cf: CFrame, size: Vector3, lo: Vector3, hi: Vector3, fam: string, parts: { BasePart }? }

-- Visible parts of a placed object (cached on the item): clipping is judged part against part, so a
-- sparse model (string lights, a fence) does not clip everything inside its bounding box.
local function partsOf(it: Item): { BasePart }
	if it.parts then
		return it.parts
	end
	local out: { BasePart } = {}
	if it.inst:IsA("BasePart") then
		table.insert(out, it.inst)
	else
		for _, d in it.inst:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				table.insert(out, d)
			end
		end
	end
	it.parts = out
	return out
end

local function gather(root: Instance): { Item }
	local raw: { Instance } = {}
	collect(root, raw)
	local items: { Item } = {}
	for _, inst in raw do
		if not ignored(inst, root) then
			local ok, cf, size = pcall(bounds, inst)
			if ok and size.Magnitude > 0.05 then
				local lo, hi = aabb(cf, size)
				table.insert(items, { inst = inst, cf = cf, size = size, lo = lo, hi = hi, fam = family(inst.Name) })
			end
		end
	end
	return items
end

-- Floating and sunk objects. Support = anything under the object; ground = Terrain plus `ground`.
local function grounding(items: { Item }, o: { [string]: any }?): ({ string }, { string })
	local floatTol, sinkTol = opt(o, "floatTol"), opt(o, "sinkTol")
	local groundList: { Instance } = { Workspace.Terrain }
	for _, g in (o and o.ground or {}) :: { Instance } do
		table.insert(groundList, g)
	end
	local onlyGround = RaycastParams.new()
	onlyGround.FilterType = Enum.RaycastFilterType.Include
	onlyGround.FilterDescendantsInstances = groundList
	local floating, sunk = {}, {}
	for _, it in items do
		local centre = Vector3.new((it.lo.X + it.hi.X) / 2, it.lo.Y, (it.lo.Z + it.hi.Z) / 2)
		-- Ground surface under the object (from above, ground only): an object whose bottom is at or
		-- below it stands on the ground (or is sunk, see below) and cannot float.
		local top = Vector3.new(centre.X, it.hi.Y + 1, centre.Z)
		local surface = Workspace:Raycast(top, Vector3.new(0, -(it.hi.Y - it.lo.Y) - 80, 0), onlyGround)
		if not (surface and surface.Position.Y >= it.lo.Y - floatTol) then
			local anything = RaycastParams.new()
			anything.FilterType = Enum.RaycastFilterType.Exclude
			anything.FilterDescendantsInstances = { it.inst }
			-- Start just inside the object's bottom so a support it rests on is hit from above.
			local lift = math.clamp((it.hi.Y - it.lo.Y) * 0.5, 0.5, 4)
			local below = Workspace:Raycast(centre + Vector3.new(0, lift, 0), Vector3.new(0, -60 - lift, 0), anything)
			local gap = if below then centre.Y - below.Position.Y else 60
			if gap > floatTol then
				table.insert(
					floating,
					{ gap = gap, text = string.format("%-40s gap %.1f at %s", it.inst.Name, gap, fmt(centre)) }
				)
			end
		end
		if surface then
			local depth = surface.Position.Y - it.lo.Y
			local height = it.hi.Y - it.lo.Y
			if depth > sinkTol then
				local what = if depth >= height * 0.9
					then "BURIED (hidden)"
					else string.format("%.1f of %.1f studs below ground", depth, height)
				table.insert(
					sunk,
					{ gap = depth, text = string.format("%-40s %s at %s", it.inst.Name, what, fmt(centre)) }
				)
			end
		end
	end
	local function sorted(list: { any }): { string }
		table.sort(list, function(a, b)
			return a.gap > b.gap
		end)
		local out = {}
		for i, f in list do
			if i > opt(o, "top") then
				table.insert(out, `... {#list - opt(o, "top")} more`)
				break
			end
			table.insert(out, f.text)
		end
		return out
	end
	return sorted(floating), sorted(sunk)
end

local function clipping(items: { Item }, o: { [string]: any }?, root: Instance): ({ string }, number)
	local tol = opt(o, "overlapTol")
	local hits = {}
	for i = 1, #items do
		local a = items[i]
		for j = i + 1, #items do
			local b = items[j]
			if
				a.lo.X < b.hi.X
				and b.lo.X < a.hi.X
				and a.lo.Y < b.hi.Y
				and b.lo.Y < a.hi.Y
				and a.lo.Z < b.hi.Z
				and b.lo.Z < a.hi.Z
			then
				-- Fully inside the other (a prop on a big slab's footprint) is placement, not clipping.
				local inside = (a.lo.X >= b.lo.X and a.hi.X <= b.hi.X and a.lo.Z >= b.lo.Z and a.hi.Z <= b.hi.Z)
					or (b.lo.X >= a.lo.X and b.hi.X <= a.hi.X and b.lo.Z >= a.lo.Z and b.hi.Z <= a.hi.Z)
				local depth = 0
				for _, pa in partsOf(a) do
					for _, pb in partsOf(b) do
						depth = math.max(depth, SpatialAudit.penetration(pa.CFrame, pa.Size, pb.CFrame, pb.Size))
					end
				end
				if depth > tol and not (inside and math.min(a.size.Y, b.size.Y) < 1.6) then
					table.insert(hits, {
						d = depth,
						text = string.format("%s <-> %s  %.1f studs", short(a.inst, root), short(b.inst, root), depth),
					})
				end
			end
		end
	end
	table.sort(hits, function(x, y)
		return x.d > y.d
	end)
	local out = {}
	for i = 1, math.min(#hits, opt(o, "top")) do
		table.insert(out, hits[i].text)
	end
	return out, #hits
end

local function tilts(items: { Item }, o: { [string]: any }?): { string }
	local limit = math.cos(math.rad(opt(o, "tiltMax")))
	local out = {}
	for _, it in items do
		local cf = if it.inst:IsA("Model") then (it.inst :: Model):GetPivot() else it.cf
		local up = cf.UpVector.Y
		-- A part lying on its side (up axis horizontal) is a deliberate orientation, not a tilt.
		if up < limit and math.abs(up) > 0.15 and #out < opt(o, "top") then
			table.insert(
				out,
				string.format(
					"%-40s %.0f deg off vertical",
					it.inst.Name,
					math.deg(math.acos(math.clamp(math.abs(up), 0, 1)))
				)
			)
		end
	end
	return out
end

local function scaleOutliers(items: { Item }, o: { [string]: any }?): { string }
	local groups: { [string]: { Item } } = {}
	for _, it in items do
		groups[it.fam] = groups[it.fam] or {}
		table.insert(groups[it.fam], it)
	end
	local out = {}
	for fam, list in groups do
		if #list >= 3 then
			local dims = {}
			for _, it in list do
				table.insert(dims, math.max(it.size.X, it.size.Y, it.size.Z))
			end
			local m = median(table.clone(dims))
			for k, it in list do
				local r = dims[k] / math.max(m, 0.01)
				if (r > 1.8 or r < 0.55) and #out < opt(o, "top") then
					table.insert(out, string.format("%-40s %.1fx the %s median", it.inst.Name, r, fam))
				end
			end
		end
	end
	return out
end

-- Rows (>= rowMin of one family on a line with even spacing) and mirror layouts.
local function patterns(
	items: { Item },
	o: { [string]: any }?,
	seeds: { [string]: Instance }?
): ({ string }, { string })
	local rowMin = opt(o, "rowMin")
	local groups: { [string]: { Vector2 } } = {}
	local members: { [string]: { Instance } } = {}
	for _, it in items do
		if seeds then
			members[it.fam] = members[it.fam] or {}
			table.insert(members[it.fam], it.inst)
		end
		groups[it.fam] = groups[it.fam] or {}
		table.insert(groups[it.fam], Vector2.new((it.lo.X + it.hi.X) / 2, (it.lo.Z + it.hi.Z) / 2))
	end
	local rows, mirrors = {}, {}
	for fam, pts in groups do
		local n = #pts
		local centre = Vector2.zero
		for _, p in pts do
			centre += p
		end
		centre /= math.max(n, 1)
		if n >= rowMin and n <= 400 then
			local best, bestCv = 0, 1
			for i = 1, n do
				for j = i + 1, n do
					local dir = pts[j] - pts[i]
					if dir.Magnitude > 1 then
						dir = dir.Unit
						local along = {}
						for _, p in pts do
							local d = p - pts[i]
							if math.abs(d.X * dir.Y - d.Y * dir.X) < 1.5 then
								table.insert(along, d:Dot(dir))
							end
						end
						if #along >= rowMin and #along > best then
							table.sort(along)
							local gaps, sum = {}, 0
							for k = 2, #along do
								table.insert(gaps, along[k] - along[k - 1])
								sum += along[k] - along[k - 1]
							end
							local mean = sum / #gaps
							local var = 0
							for _, g in gaps do
								var += (g - mean) ^ 2
							end
							local cv = math.sqrt(var / #gaps) / math.max(mean, 0.01)
							if cv < 0.15 then
								best, bestCv = #along, cv
								if seeds then
									seeds[fam] = members[fam][j]
								end
							end
						end
					end
				end
			end
			if best >= rowMin then
				table.insert(
					rows,
					string.format("%-20s %d of %d in an evenly spaced line (spacing CV %.2f)", fam, best, n, bestCv)
				)
			end
			-- Mirror across the vertical planes through the family's centre (x = cx, z = cz).
			for _, axis in { "X", "Z" } do
				local paired = 0
				for _, p in pts do
					local m = if axis == "X"
						then Vector2.new(2 * centre.X - p.X, p.Y)
						else Vector2.new(p.X, 2 * centre.Y - p.Y)
					for _, q in pts do
						if (q - m).Magnitude < 1.5 and (q - p).Magnitude > 3 then
							paired += 1
							break
						end
					end
				end
				if paired >= 4 and paired / n >= 0.6 then
					table.insert(
						mirrors,
						string.format(
							"%-20s %d of %d mirrored across %s = %.0f",
							fam,
							paired,
							n,
							string.lower(axis),
							if axis == "X" then centre.X else centre.Y
						)
					)
				end
			end
		end
	end
	return rows, mirrors
end

local function density(items: { Item }, o: { [string]: any }?): { string }
	local cell = opt(o, "cell")
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, it in items do
		lo, hi = lo:Min(it.lo), hi:Max(it.hi)
	end
	local nx = math.clamp(math.ceil((hi.X - lo.X) / cell), 1, 48)
	local nz = math.clamp(math.ceil((hi.Z - lo.Z) / cell), 1, 48)
	local sx, sz = (hi.X - lo.X) / nx, (hi.Z - lo.Z) / nz
	local grid = {}
	for _, it in items do
		local p = (it.lo + it.hi) / 2
		local gx = math.clamp(math.floor((p.X - lo.X) / sx) + 1, 1, nx)
		local gz = math.clamp(math.floor((p.Z - lo.Z) / sz) + 1, 1, nz)
		local k = gz * 100 + gx
		grid[k] = (grid[k] or 0) + 1
	end
	local empty, busy, peak = 0, 0, 0
	local lines = {
		string.format(
			"density map, %d x %d cells of %.0f x %.0f studs, rows = +z down, '.' empty, 1-9 objects, '#' 10+",
			nx,
			nz,
			sx,
			sz
		),
	}
	for gz = 1, nz do
		local row = {}
		for gx = 1, nx do
			local c = grid[gz * 100 + gx] or 0
			peak = math.max(peak, c)
			if c == 0 then
				empty += 1
			elseif c >= 10 then
				busy += 1
			end
			table.insert(row, if c == 0 then "." elseif c >= 10 then "#" else tostring(c))
		end
		table.insert(lines, "  " .. table.concat(row))
	end
	table.insert(
		lines,
		2,
		string.format(
			"empty cells %d%%, cluttered cells (10+) %d, busiest cell %d",
			math.floor(empty / (nx * nz) * 100 + 0.5),
			busy,
			peak
		)
	)
	return lines
end

local function materials(root: Instance): { string }
	local area: { [string]: number } = {}
	local colors: { [string]: boolean } = {}
	local total, parts = 0, 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not ignored(d, root) then
			local s = d.Size
			local a = 2 * (s.X * s.Y + s.Y * s.Z + s.X * s.Z)
			local key = d.Material.Name
			if d.MaterialVariant ~= "" then
				key ..= "/" .. d.MaterialVariant
			end
			area[key] = (area[key] or 0) + a
			total += a
			parts += 1
			local c = d.Color
			colors[string.format("%d,%d,%d", c.R * 8 // 1, c.G * 8 // 1, c.B * 8 // 1)] = true
		end
	end
	local keys = {}
	for k in area do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return area[a] > area[b]
	end)
	local list, default, nColors = {}, 0, 0
	for _, k in keys do
		table.insert(list, string.format("%s %d%%", k, math.floor(area[k] / math.max(total, 1) * 100 + 0.5)))
		if k == "Plastic" or k == "SmoothPlastic" then
			default += area[k]
		end
	end
	for _ in colors do
		nColors += 1
	end
	local out = {
		string.format(
			"%d visible parts, %d materials, %d colour buckets (8 levels per channel)",
			parts,
			#keys,
			nColors
		),
		"by surface area: " .. table.concat(list, ", "),
	}
	local share = default / math.max(total, 1)
	if share > 0.7 then
		table.insert(
			out,
			string.format(
				"WARN default plastic covers %d%% of the surface: give large surfaces a palette material",
				math.floor(share * 100 + 0.5)
			)
		)
	end
	if #keys > 8 then
		table.insert(out, "WARN more than 8 materials in one area: check for material soup")
	end
	return out
end

-- One actual member of the longest detected row in each family. Builders may
-- thin that row, then re-check the changed set of objects. This query is read-only.
function SpatialAudit.rowMembers(root: Instance): { [string]: Instance }
	local seeds: { [string]: Instance } = {}
	patterns(gather(root), nil, seeds)
	return seeds
end

function SpatialAudit.report(root: Instance, o: { [string]: any }?): string
	local items = gather(root)
	local floating, sunk = grounding(items, o)
	local clips, nClips = clipping(items, o, root)
	local tilted = tilts(items, o)
	local outliers = scaleOutliers(items, o)
	local rows, mirrors = patterns(items, o)
	local lines = { `SpatialAudit {root:GetFullName()}: {#items} placed objects` }
	local function section(title: string, list: { string }, count: number?)
		table.insert(lines, string.format("\n[%s] %d", title, count or #list))
		for _, l in list do
			table.insert(lines, "  " .. l)
		end
	end
	section("floating", floating)
	section("sunk", sunk)
	section("clipping", clips, nClips)
	section("tilted", tilted)
	section("scale outliers", outliers)
	section("rows / grids", rows)
	section("mirrored", mirrors)
	section("density", density(items, o))
	section("materials", materials(root))
	return table.concat(lines, "\n")
end

-- Camera positions for the standard screenshot set around `root` (pass each to screen_capture as
-- camera_position / look_at_position). `front` = the direction players arrive from (default -Z);
-- `focus` = the landmark to frame (default the area's centre); `eye` = eye height above the ground.
function SpatialAudit.views(
	root: Instance,
	o: { [string]: any }?
): { [string]: { camera: { number }, look: { number } } }
	local items = gather(root)
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, it in items do
		lo, hi = lo:Min(it.lo), hi:Max(it.hi)
	end
	local centre = (lo + hi) / 2
	local front: Vector3 = (o and o.front or Vector3.new(0, 0, -1)).Unit
	local side = Vector3.new(-front.Z, 0, front.X)
	local span = math.max(hi.X - lo.X, hi.Z - lo.Z)
	local focus: Vector3 = o and o.focus or centre
	local function groundAt(p: Vector3): number
		local hit = Workspace:Raycast(Vector3.new(p.X, hi.Y + 50, p.Z), Vector3.new(0, -(hi.Y - lo.Y) - 200, 0))
		return if hit then hit.Position.Y else lo.Y
	end
	local eye = o and o.eye or 5
	local entry = centre + front * span * 0.45
	local function v(cam: Vector3, look: Vector3)
		return { camera = { cam.X, cam.Y, cam.Z }, look = { look.X, look.Y, look.Z } }
	end
	local entryEye = Vector3.new(entry.X, groundAt(entry) + eye, entry.Z)
	return {
		player = v(entryEye, Vector3.new(focus.X, entryEye.Y + 2, focus.Z)),
		traversal = v(
			Vector3.new(centre.X, groundAt(centre) + eye, centre.Z) + front * 6,
			Vector3.new(centre.X, groundAt(centre) + eye, centre.Z) - front * span * 0.4
		),
		elevated = v(focus + front * span * 0.55 + side * span * 0.35 + Vector3.new(0, span * 0.35, 0), focus),
		overhead = v(centre + Vector3.new(0, span * 0.9, 0) + front * 1, centre),
		focal = v(focus + front * 40 + side * 18 + Vector3.new(0, 8, 0), focus + Vector3.new(0, 10, 0)),
		promo = v(
			focus + front * span * 0.3 - side * span * 0.2 + Vector3.new(0, 14, 0),
			focus + Vector3.new(0, 18, 0)
		),
	}
end

return SpatialAudit
