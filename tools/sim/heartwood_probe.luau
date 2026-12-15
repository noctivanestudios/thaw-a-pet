--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- SCAR-05 (spec rev 147): builds the whole world offline (world_env.luau) and reports the Heartwood: its
-- budget against GAME_SPEC §13 (parts, the tree's parts, lights, emitters, Neon, materials), the tree's
-- height and crown, the roots' walks, and the placement, connection and coplanar lints over it. With
-- `--dump <file.json>` it also writes every part of the Polar Expanse, the Radiant Scar and the Heartwood
-- (size, CFrame, colour, material, transparency) and the six fixed cameras for tools/sim/heartwood_render.py.
-- From the repository root:
--
--   lune run tools/sim/heartwood_probe.luau [--dump <file.json>] [--foot-cams]
local env = require("./lune_env")
require("./world_env").install(env)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local roblox = require("@lune/roblox")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Shared = env.game:GetService("ReplicatedStorage").Shared
local World = env.require(WB.World)
local Heartwood = env.require(WB.Heartwood)
local PlacementLint = env.require(WB.PlacementLint)
local ConnectLint = env.require(WB.ConnectLint)
local CoplanarLint = env.require(WB.CoplanarLint)
local HL = env.require(Shared.HeartwoodLayout)

local t0 = os.clock()
local root = World.buildDetached()
print(string.format("world built in %.1f s", os.clock() - t0))
local hw = root:FindFirstChild("Heartwood")

-- budget
local b = Heartwood.budget(hw)
local cap = Heartwood.BUDGET
print(
	string.format(
		"parts %d / %d   tree %d / %d   lights %d / %d   emitters %d / %d   neon %d / %d   materials %d / %d",
		b.parts,
		cap.parts,
		b.tree,
		cap.tree,
		b.lights,
		cap.lights,
		b.emitters,
		cap.emitters,
		b.neon,
		cap.neon,
		b.materials,
		cap.materials
	)
)
print("  materials: " .. table.concat(b.materialList, ", "))
local groups = {}
for _, c in hw:GetChildren() do
	local n = 0
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	if c:IsA("BasePart") then
		n += 1
	end
	table.insert(groups, string.format("%s %d", c.Name, n))
end
print("  by group: " .. table.concat(groups, ", "))
-- the grove round the tree (owner 2026-12-09) and the fungus shelves on the roots
local grove = hw:FindFirstChild("Grove", true)
if grove then
	local items = {}
	for _, c in grove:GetChildren() do
		local n = 0
		for _, d in c:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		local p = c:GetPivot().Position
		local bcf, bsize = c:GetBoundingBox()
		table.insert(
			items,
			string.format(
				"%s %s %d parts at (%.0f, %.0f), %.0f x %.0f, top %.0f",
				c.Name,
				tostring(c:GetAttribute("PropKind")),
				n,
				p.X,
				p.Z,
				bsize.X,
				bsize.Z,
				bcf.Position.Y + bsize.Y / 2
			)
		)
	end
	table.sort(items)
	print(string.format("grove: %d props", #items))
	for k, v in grove:GetAttributes() do
		print(string.format("  %s = %s", k, tostring(v)))
	end
	for _, line in items do
		print("  " .. line)
	end
end
-- the Hidden Shrine's anchor (owner 2026-12-09: sec.shrineBell in the keeper's shrine)
local anchors = root:FindFirstChild("SecretAnchors")
local bellAnchor = if anchors then anchors:FindFirstChild("sec.shrineBell") else nil
if bellAnchor then
	local at = bellAnchor:GetAttribute("At") :: Vector3
	print(
		string.format(
			"shrine anchor: at (%.1f, %.1f, %.1f) area %s kind %s prompt %s",
			at.X,
			at.Y,
			at.Z,
			tostring(bellAnchor:GetAttribute("Area")),
			tostring(bellAnchor:GetAttribute("Kind")),
			tostring(bellAnchor:GetAttribute("Prompt"))
		)
	)
else
	print("shrine anchor: MISSING")
end
-- walkability (owner 2026-12-09: passages through the zone)
do
	local t0 = os.clock()
	local w = Heartwood.walkability(hw)
	print(
		string.format(
			"walk: %d open cells, %d reached from the gate; court %s; field cells %d / %d reached (%.1f s)",
			w.open,
			w.reached,
			tostring(w.court),
			w.fieldReached,
			w.fieldOpen,
			os.clock() - t0
		)
	)
end
local shelves = 0
for _, d in hw:GetDescendants() do
	if d:IsA("Model") and string.match(d.Name, "^Shelf%d+$") then
		shelves += 1
	end
end
print(string.format("fungus shelves on the roots: %d", shelves))
local rootsModel = hw:FindFirstChild(Heartwood.ROOTS_NAME)
for k, v in if rootsModel then rootsModel:GetAttributes() else {} do
	if k ~= "PropKind" then
		print(string.format("  %s = %s", k, tostring(v)))
	end
end
-- Studio QA 2026-12-09 (D07/D08): the surface roots, the wall roots, the root bows, the mounds and the litter
local function models(pattern)
	local out = {}
	for _, d in hw:GetDescendants() do
		if d:IsA("Model") and string.match(d.Name, pattern) then
			local bcf, bsize = d:GetBoundingBox()
			table.insert(
				out,
				string.format(
					"%s (%.0f, %.0f) %.0f x %.0f top %.1f",
					d.Name,
					bcf.Position.X,
					bcf.Position.Z,
					bsize.X,
					bsize.Z,
					bcf.Position.Y + bsize.Y / 2
				)
			)
		end
	end
	table.sort(out)
	return out
end
for _, pat in { "^Buttress%d+$", "^SurfaceRoot%d+$", "^WallRoot%d+$" } do
	local list = models(pat)
	print(string.format("%s: %d", pat, #list))
	for _, line in list do
		print("  " .. line)
	end
end
local mounds, litter = {}, {}
for _, d in hw:GetDescendants() do
	if d:IsA("BasePart") then
		local m = string.match(d.Name, "^Mound(%d+)_")
		local l = string.match(d.Name, "^Litter(%d+)_")
		if m then
			mounds[m] = true
		end
		if l then
			litter[l] = true
		end
	end
end
local function count(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end
print(string.format("mounds %d, litter patches %d", count(mounds), count(litter)))
local furniture = hw:FindFirstChild("Furniture", true)
for _, c in if furniture then furniture:GetChildren() else {} do
	local p = c:GetPivot().Position
	print(string.format("furniture: %s %s at (%.1f, %.1f)", c.Name, tostring(c:GetAttribute("PropKind")), p.X, p.Z))
end

-- the tree
local tree = hw:FindFirstChild(Heartwood.TREE_NAME)
local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
local clo, chi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
for _, d in tree:GetDescendants() do
	if d:IsA("BasePart") then
		local a, z = env.require(WB.Bounds).aabb(d)
		lo, hi = lo:Min(a), hi:Max(z)
		if string.match(d.Name, "^Pad%d+[AB]$") then
			clo, chi = clo:Min(a), chi:Max(z)
		end
	end
end
print(
	string.format(
		"tree: height %.1f (base %.1f)  crown %.1f x %.1f  streaming %s",
		hi.Y,
		lo.Y,
		chi.X - clo.X,
		chi.Z - clo.Z,
		tostring(tree.ModelStreamingMode)
	)
)
print(string.format("crown cover of the zone (from above): %.1f %%", Heartwood.crownCover(tree, 4) * 100))
print(`glow pool cells {hw:GetAttribute("GlowCells")}, wall seams {hw:GetAttribute("WallSeams")}`)
do
	-- the largest part of the Heartwood (Roblox's 2,048-stud cap on a part's size) and its trunk base
	local big, bigName = 0, ""
	for _, d in hw:GetDescendants() do
		if d:IsA("BasePart") then
			local m = math.max(d.Size.X, d.Size.Y, d.Size.Z)
			if m > big then
				big, bigName = m, d.Name
			end
		end
	end
	print(string.format("largest part: %.1f studs (%s)", big, bigName))
end

-- the buttresses (owner 2026-12-09): each fin's bearing, its height at the trunk's real face, how far its
-- foot lies from that face, its thickness there and its parts; the steepest step of its top edge
for i, az in Heartwood.buttressBearings() do
	local spec = Heartwood.BUTTRESSES[i]
	local fin = rootsModel and rootsModel:FindFirstChild(`Buttress{i}`)
	local n, shelvesHere = 0, 0
	if fin then
		for _, d in fin:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
			elseif d:IsA("Model") and string.match(d.Name, "^Shelf%d+$") then
				shelvesHere += 1
			end
		end
	end
	print(
		string.format(
			"  buttress %d az %4d  top at the trunk %.1f  foot %s studs out  thick %s  %s  parts %d  shelves %d",
			i,
			spec.az,
			fin and fin:GetAttribute("Top") or -1,
			tostring(fin and fin:GetAttribute("Out")),
			tostring(fin and fin:GetAttribute("Thick")),
			if spec.fork then "forked" else "      ",
			n,
			shelvesHere
		)
	)
	local _ = az
end

-- lints over the Heartwood
local lint = World.lint(root)
local res = lint.heartwood
print(`placement lint: {#res.fails} fail(s), {#res.warns} warning(s)`)
if #res.fails > 0 or #res.warns > 0 then
	print(PlacementLint.format(res, 12))
end
local ws = env.game:GetService("Workspace")
ws:SetAttribute("OfflineDom", true)
root.Parent = ws
local ok, islands = pcall(ConnectLint.check, root)
root.Parent = nil
if not ok then
	print("connect lint error: " .. tostring(islands))
else
	local mine = {}
	for _, isl in islands do
		table.insert(mine, isl)
	end
	print(`connect lint: {#mine} floating island(s)`)
	if #mine > 0 then
		print(ConnectLint.format(mine, 20))
	end
end
local found = CoplanarLint.check(root, CoplanarLint.skipBuried)
print(`coplanar: {#found} overlap(s) in the world`)
if #found > 0 then
	print(CoplanarLint.format(found, 20, root))
end

-- the six fixed cameras for the visual judge (Heartwood.cameras; Polar's from the built geometry) and the
-- grove's close-up and eye-level ones (Heartwood.decorCameras)
local cams = Heartwood.cameras(root)
for _, c in Heartwood.decorCameras(root) do
	table.insert(cams, c)
end
-- `--foot-cams`: a camera beside each buttress's foot at eye height, back along the fin and off its side,
-- looking out along it to where it goes under the snow and the field root goes on (owner 2026-12-10, image
-- 50: "the root looks cut off"); the first of a few spots that stands clear of every part and sees the foot
-- with nothing solid in between (sampled every stud)
if table.find(process.args, "--foot-cams") then
	local solids = {}
	for _, d in hw:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			table.insert(solids, d)
		end
	end
	local function inside(q, pad)
		for _, d in solids do
			local l = d.CFrame:PointToObjectSpace(q)
			if
				math.abs(l.X) < d.Size.X / 2 + pad
				and math.abs(l.Y) < d.Size.Y / 2 + pad
				and math.abs(l.Z) < d.Size.Z / 2 + pad
			then
				return true
			end
		end
		return false
	end
	local function clear(eye, at)
		if inside(eye, 1.5) then
			return false
		end
		local v = at - eye
		local n = math.floor(v.Magnitude)
		for k = 1, n - 6 do
			if inside(eye + v.Unit * k, 0) then
				return false
			end
		end
		return true
	end
	for i, az in Heartwood.buttressBearings() do
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local prof = Heartwood.buttressProfile(Heartwood.BUTTRESSES[i], out)
		local n = #prof.points
		local tip = prof.points[n]
		local d = Vector3.new(tip.X - prof.points[n - 1].X, 0, tip.Z - prof.points[n - 1].Z).Unit
		for _, s in { 1, -1 } do
			local side = Vector3.new(-d.Z, 0, d.X) * s
			local at = tip + d * 4 + Vector3.new(0, 4, 0)
			local pick = nil
			for _, o in { { 10, 14 }, { 4, 16 }, { 16, 18 }, { -2, 18 }, { 10, 24 }, { 22, 24 }, { 0, 28 } } do
				local eye = tip - d * o[1] + side * o[2] + Vector3.new(0, 6, 0)
				if clear(eye, at) then
					pick = eye
					break
				end
			end
			if pick then
				table.insert(cams, { name = `foot{i}{if s > 0 then "R" else "L"}`, cframe = CFrame.lookAt(pick, at) })
			else
				print(`foot{i}{if s > 0 then "R" else "L"}: no clear spot`)
			end
		end
	end
end
print("cameras (position -> looking along):")
for _, c in cams do
	local p, l = c.cframe.Position, c.cframe.LookVector
	print(string.format("  %-15s (%.1f, %.1f, %.1f) look (%.3f, %.3f, %.3f)", c.name, p.X, p.Y, p.Z, l.X, l.Y, l.Z))
end

local args = process.args
for i, v in args do
	if v == "--dump" and args[i + 1] then
		local out = { parts = {}, cameras = {} }
		local function add(container)
			for _, d in container:GetDescendants() do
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
		end
		local biomes = root:FindFirstChild("Biomes")
		add(biomes:FindFirstChild("Biome_polar"))
		add(biomes:FindFirstChild("Biome_sanctum"))
		add(hw)
		for _, c in cams do
			table.insert(out.cameras, { name = c.name, cframe = { c.cframe:GetComponents() } })
		end
		fs.writeFile(args[i + 1], serde.encode("json", out, false))
		print(`wrote {#out.parts} parts to {args[i + 1]}`)
	end
end
