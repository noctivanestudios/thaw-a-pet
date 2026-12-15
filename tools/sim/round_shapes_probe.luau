--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Round shapes in the world (owner 2026-12-08, design/owner-input/2026-12-08-no-round-shapes.md: no
-- balls, circles, ovals or cylinders that read as round in world models). Builds the whole world
-- offline (world_env.luau) and lists every part whose Shape is not Block (Ball and Cylinder are round;
-- a Wedge or CornerWedge shape is listed apart), every mesh that can be round (SpecialMesh of any
-- type but Brick/Wedge, CylinderMesh, MeshPart, unions), per area (hub, each zone, the Heartwood,
-- the bounds) and per builder function (the first frames outside world/Kit that set the shape),
-- with the allowlist of world/RoundLint (owner-approved exceptions) marked.
--
--   lune run tools/sim/round_shapes_probe.luau                     summary per area and builder
--   lune run tools/sim/round_shapes_probe.luau --out <file>        also writes the full list

local process = require("@lune/process")
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
require("./world_env").install(env)

local Enum = roblox.Enum

local outFile = nil
do
	local i = 1
	while i <= #process.args do
		if process.args[i] == "--out" then
			outFile = process.args[i + 1]
			i += 1
		end
		i += 1
	end
end

-- who sets a part's Shape: the first frames outside Kit.luau and this probe
local function origin(): string
	local chain = {}
	for level = 3, 40 do
		local src, line, name = debug.info(level, "sln")
		if src == nil then
			break
		end
		-- chunk names look like `[string "world/Kit.luau"]` (lune_env) or a script path
		local file = string.match(src, "([%w_]+)%.luau") or string.match(src, "([%w_]+)$") or src
		if file ~= "Kit" and file ~= "round_shapes_probe" and file ~= "world_env" and src ~= "[C]" then
			table.insert(chain, `{if name and name ~= "" then name else "?"}@{file}:{line}`)
			if #chain == 2 then
				break
			end
		end
	end
	return table.concat(chain, " < ")
end

-- hook the offline Instance's property writes: a non-Block Shape remembers its origin (kept in the
-- part's property table, so Clone carries it)
local probe = env.globals.Instance.new("Part")
local meta = getmetatable(probe)
local rawNew = meta.__newindex
meta.__newindex = function(self, k, v)
	if k == "Shape" and v ~= Enum.PartType.Block then
		rawget(self, "_p").__Origin = origin()
	end
	rawNew(self, k, v)
end
local rawInstanceNew = env.globals.Instance.new
env.globals.Instance.new = function(className, parent)
	local o = rawInstanceNew(className, parent)
	if className == "SpecialMesh" or className == "CylinderMesh" or className == "MeshPart" or className == "UnionOperation" then
		rawget(o, "_p").__Origin = origin()
	end
	return o
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local World = env.require(WB.World)
local RoundLint = nil
if WB:FindFirstChild("RoundLint") then
	RoundLint = env.require(WB.RoundLint)
end

local root = World.buildDetached()

-- area of an instance: hub, a zone id, heartwood, or the top-level folder's name
local function areaOf(inst)
	local node = inst
	while node and node.Parent ~= root do
		local id = node:GetAttribute("Biome")
		if type(id) == "string" and node.Parent and node.Parent.Name == "Biomes" then
			return id
		end
		node = node.Parent
	end
	if node == nil then
		return "?"
	end
	return string.lower(node.Name)
end

-- path below the area root (Biome_x / Landmark / Model / part)
local function pathOf(inst)
	local names = {}
	local node = inst
	while node and node ~= root do
		table.insert(names, 1, node.Name)
		if node:GetAttribute("Biome") and node.Parent and node.Parent.Name == "Biomes" then
			break
		end
		node = node.Parent
	end
	return table.concat(names, "/")
end

local rows = {}
local partsIn, patchesIn = {}, {} -- every BasePart per area, and the ground patches' parts
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		local a = areaOf(d)
		partsIn[a] = (partsIn[a] or 0) + 1
		if d.Parent and d.Parent.Name == "Patches" then
			patchesIn[a] = (patchesIn[a] or 0) + 1
		end
	end
	local kind = nil
	if d:IsA("Part") then
		local s = d.Shape
		if s == Enum.PartType.Ball then
			kind = "Ball"
		elseif s == Enum.PartType.Cylinder then
			kind = "Cylinder"
		elseif s ~= Enum.PartType.Block then
			kind = `Shape:{s.Name}` -- Wedge / CornerWedge shape (angular, listed apart)
		end
	end
	local cls = d.ClassName
	if cls == "SpecialMesh" then
		local mt = d.MeshType
		if mt ~= Enum.MeshType.Brick and mt ~= Enum.MeshType.Wedge then
			kind = `SpecialMesh:{if mt then mt.Name else "?"}`
		end
	elseif cls == "CylinderMesh" or cls == "MeshPart" or cls == "UnionOperation" then
		kind = cls
	end
	if kind then
		local allowed = RoundLint and RoundLint.allowed(d) or nil
		table.insert(rows, {
			area = areaOf(d),
			kind = kind,
			origin = rawget(d, "_p").__Origin or "?",
			path = pathOf(d),
			size = d:IsA("BasePart") and d.Size or nil,
			allowed = allowed,
		})
	end
end
table.sort(rows, function(a, b)
	if a.area ~= b.area then
		return a.area < b.area
	end
	if a.origin ~= b.origin then
		return a.origin < b.origin
	end
	return a.path < b.path
end)

-- every area, also those with none
local areas = { hub = 0 }
for _, c in root.Biomes:GetChildren() do
	areas[c:GetAttribute("Biome")] = 0
end
for _, c in root:GetChildren() do
	if c.Name ~= "Biomes" and c.Name ~= "Hub" then
		areas[string.lower(c.Name)] = 0
	end
end
local round, angular, allowedCount = 0, 0, 0
local byArea, byBuilder = {}, {}
for _, r in rows do
	local isRound = string.sub(r.kind, 1, 6) ~= "Shape:"
	if isRound and not r.allowed then
		round += 1
		areas[r.area] = (areas[r.area] or 0) + 1
	elseif isRound then
		allowedCount += 1
	else
		angular += 1
	end
	local key = `{r.area} | {r.kind} | {r.origin}{if r.allowed then " | ALLOWED" else ""}`
	byBuilder[key] = byBuilder[key] or { n = 0, sample = r.path }
	byBuilder[key].n += 1
	byArea[r.area] = true
end

local lines = {}
local function out(s)
	table.insert(lines, s)
	print(s)
end
out(`round world parts (not allowlisted): {round}; allowlisted: {allowedCount}; wedge/cornerwedge shapes: {angular}`)
local names = {}
for a in areas do
	table.insert(names, a)
end
table.sort(names)
for _, a in names do
	out(`  {a}: {areas[a]} round; {partsIn[a] or 0} parts ({patchesIn[a] or 0} in ground patches)`)
end
out("by area | kind | builder (first frames outside Kit) : count  e.g. path")
local keys = {}
for k in byBuilder do
	table.insert(keys, k)
end
table.sort(keys)
for _, k in keys do
	out(`  {k} : {byBuilder[k].n}  e.g. {byBuilder[k].sample}`)
end

if outFile then
	local full = table.clone(lines)
	table.insert(full, "")
	table.insert(full, "full list: area | kind | builder | path | size")
	for _, r in rows do
		local s = if r.size then string.format("%.2f x %.2f x %.2f", r.size.X, r.size.Y, r.size.Z) else "-"
		table.insert(
			full,
			`{r.area} | {r.kind} | {r.origin} | {r.path} | {s}{if r.allowed then " | ALLOWED: " .. r.allowed else ""}`
		)
	end
	fs.writeFile(outFile, table.concat(full, "\n") .. "\n")
	print(`wrote {#rows} rows to {outFile}`)
end
