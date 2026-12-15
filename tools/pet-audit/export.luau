--!nocheck
-- Pet audit exporter (Lune 0.11). Runs the canonical PetBuilder headless and dumps every part of
-- every species x variant to JSON for the offline renderer and the geometry metrics.
--
--   lune run tools/pet-audit/export.luau <shared-dir> <out.json> [speciesId,speciesId,...]
--
-- <shared-dir> is a copy of src/shared (it must hold PetBuilder.luau, PetParts/ and Config/Pets.luau).
-- The harness turns the folder into ModuleScripts, gives each chunk its own `script` and a
-- `require` that resolves Instances, and wraps PetParts/Kit.add (in memory only) to record the
-- role, primitive and finish of every part. Nothing in the builder is changed.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Instance = roblox.Instance

local args = process.args
local sharedDir = args[1]
local outPath = args[2]
local only = args[3]
if not sharedDir or not outPath then
	error("usage: lune run export.luau <shared-dir> <out.json> [ids]")
end

-- 1. folder -> Instance tree of ModuleScripts
local function load(dir: string, parent: any, name: string): any
	local folder = Instance.new("Folder")
	folder.Name = name
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			load(path, folder, entry)
		elseif string.sub(entry, -5) == ".luau" or string.sub(entry, -4) == ".lua" then
			local base = string.gsub(string.gsub(entry, "%.luau$", ""), "%.lua$", "")
			local ms = Instance.new("ModuleScript")
			ms.Name = base
			ms.Source = fs.readFile(path)
			ms.Parent = folder
		elseif string.sub(entry, -5) == ".json" then
			-- Rojo turns a .json file into a ModuleScript that returns the decoded data (Config/EconomyData)
			local ms = Instance.new("ModuleScript")
			ms.Name = string.gsub(entry, "%.json$", "")
			ms.Source = "return game:GetService('HttpService'):JSONDecode(" .. string.format("%q", fs.readFile(path)) .. ")"
			ms.Parent = folder
		end
	end
	folder.Parent = parent
	return folder
end

local Shared = load(sharedDir, nil, "Shared")

-- 2. require() for ModuleScript instances
local cache = {}
local function req(target: any): any
	if cache[target] ~= nil then
		return cache[target]
	end
	assert(typeof(target) == "Instance" and target.ClassName == "ModuleScript", "require: not a ModuleScript")
	local env = {
		script = target,
		require = req,
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Enum = roblox.Enum,
		game = { GetService = function() return { JSONDecode = function(_, text) return serde.decode("json", text) end } end },
	}
	local chunk = luau.load(target.Source, { debugName = target:GetFullName(), environment = env })
	local result = chunk()
	cache[target] = result
	return result
end

-- 3. record roles through Kit.add (side table keyed by part)
local Kit = req(Shared.PetParts.Kit)
local info = {}
local order = 0
local rawAdd = Kit.add
Kit.add = function(ctx, shape, name, paint, cf, size, finish)
	local part = rawAdd(ctx, shape, name, paint, cf, size, finish)
	order += 1
	local role = if typeof(paint) == "Color3" then "fixed" else paint
	info[part] = { kit = shape, role = role, finish = finish, order = order }
	return part
end

local Pets = req(Shared.Config.Pets)
local PetBuilder = req(Shared.PetBuilder)
-- the left-right mirror check the spec runs (tests/PetSymmetry.luau, from the repository root)
local symmetryPath = "tests/PetSymmetry.luau"
local PetSymmetry = if fs.isFile(symmetryPath)
	then luau.load(fs.readFile(symmetryPath), {
		debugName = symmetryPath,
		environment = { Enum = roblox.Enum, CFrame = roblox.CFrame, Vector3 = roblox.Vector3 },
	})()
	else nil

local function v3(v): { number }
	return { v.X, v.Y, v.Z }
end

local function cfr(cf): { number }
	return { cf:GetComponents() }
end

local function hex(c): string
	return "#" .. string.upper(c:ToHex())
end

-- record the face the eyes were sized on (Features.eyes): head box, eye mode and eye height, before
-- the recipe scale, for tools/pet-audit/eyes.py
local Features = req(Shared.PetParts.Features)
local face = nil
local rawEyes = Features.eyes
Features.eyes = function(ctx, A)
	rawEyes(ctx, A)
	local first = A.eyes[1]
	face = {
		headSize = v3(A.headSize),
		bodySize = v3(A.bodySize),
		hasHead = ctx.model:FindFirstChild("Head") ~= nil,
		eyeMode = A.eyeMode,
		eyeScale = A.eyeScale,
		eyeStyle = ctx.flags.eyeStyle,
		eyeStalk = ctx.flags.eyeStalk,
		d = if first then first.d else nil,
	}
end

local function dumpModel(model, sp, variant: string)
	local parts = {}
	local emitters = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local mesh = d:FindFirstChildOfClass("SpecialMesh")
			local rec = info[d] or {}
			table.insert(parts, {
				name = d.Name,
				className = d.ClassName,
				shape = if d:IsA("Part") then d.Shape.Name else nil,
				mesh = if mesh
					then {
						meshType = mesh.MeshType.Name,
						scale = v3(mesh.Scale),
						offset = v3(mesh.Offset),
					}
					else nil,
				size = v3(d.Size),
				cframe = cfr(d.CFrame),
				color = hex(d.Color),
				rgb = { d.Color.R, d.Color.G, d.Color.B },
				material = d.Material.Name,
				transparency = d.Transparency,
				reflectance = d.Reflectance,
				castShadow = d.CastShadow,
				anchored = d.Anchored,
				canCollide = d.CanCollide,
				canQuery = d.CanQuery,
				canTouch = d.CanTouch,
				kit = rec.kit,
				role = rec.role,
				finish = rec.finish,
				order = rec.order,
				rig = d:GetAttribute("Rig"),
				oneSided = d:GetAttribute("OneSided"),
			})
		elseif d:IsA("ParticleEmitter") then
			table.insert(emitters, {
				name = d.Name,
				parent = d.Parent.Name,
				rate = d.Rate,
				texture = d.Texture,
				color = hex(d.Color.Keypoints[1].Value),
			})
		elseif not d:IsA("SpecialMesh") then
			table.insert(emitters, { name = d.Name, className = d.ClassName, parent = d.Parent.Name })
		end
	end
	table.sort(parts, function(a, b)
		return (a.order or 0) < (b.order or 0)
	end)
	local pp = model.PrimaryPart
	-- Vector3 attributes (the wing rig pivots) as arrays: serde cannot encode userdata
	local attrs = {}
	for k, v in model:GetAttributes() do
		attrs[k] = if typeof(v) == "Vector3" then v3(v) else v
	end
	return {
		species = sp.id,
		name = sp.name,
		biome = sp.biome,
		rarity = sp.rarity,
		sizeClass = sp.sizeClass,
		number = sp.number,
		plan = sp.plan,
		palette = sp.c,
		recipe = sp.p,
		fx = sp.fx,
		feature = sp.feature,
		variant = variant,
		primaryPart = if pp then pp.Name else nil,
		pivot = if pp then cfr(pp.CFrame * pp.PivotOffset) else nil,
		attributes = attrs,
		parts = parts,
		extras = emitters,
		-- parts with no mirror partner (nil when tests/PetSymmetry.luau is not there)
		asymmetric = if PetSymmetry then PetSymmetry.check(model, PetBuilder.speciesScale(sp.id)) else nil,
	}
end

local wanted = nil
if only and only ~= "" then
	wanted = {}
	for id in string.gmatch(only, "[^,]+") do
		wanted[id] = true
	end
end

local out = { builder = "PetBuilder", variants = PetBuilder.VARIANTS, maxParts = PetBuilder.MAX_PARTS, species = {} }
local failures = {}
local count = 0
local asymmetric = {}
for _, sp in Pets.list do
	if wanted == nil or wanted[sp.id] then
		local entry = { id = sp.id, variants = {} }
		for _, v in PetBuilder.VARIANTS do
			face = nil
			local ok, res = pcall(PetBuilder.build, sp.id, v)
			if ok then
				entry.variants[v] = dumpModel(res, sp, v)
				entry.variants[v].face = face
				local misses = entry.variants[v].asymmetric
				if misses and #misses > 0 and v == "normal" then
					table.insert(asymmetric, `{sp.id}: {PetSymmetry.describe(misses)}`)
				end
				res:Destroy()
				count += 1
			else
				table.insert(failures, { species = sp.id, variant = v, error = tostring(res) })
			end
		end
		table.insert(out.species, entry)
	end
end
out.failures = failures
-- Bestiary catalogue for the gallery (tools/pet-audit/gallery.py): number = index in Pets.NUMBERED
-- (what the Bestiary shows as "#001"), display name, rarity tier/name/colour, zone name.
do
	local Rarities = req(Shared.Config.Rarities)
	local Biomes = req(Shared.Config.Biomes)
	local zoneName = {}
	for i, b in Biomes.list do
		zoneName[b.id] = { name = b.name, order = i }
	end
	local rarityOf = {}
	for _, r in Rarities.list do
		rarityOf[r.id] = r
	end
	local catalog = {}
	for n, id in Pets.NUMBERED do
		local sp = Pets.byId[id]
		local r = rarityOf[sp.rarity]
		table.insert(catalog, {
			number = n,
			id = id,
			name = sp.name,
			rarity = sp.rarity,
			rarityName = r.name,
			rarityTier = r.tier,
			rarityColor = "#" .. string.upper(r.color:ToHex()),
			zone = zoneName[sp.biome].name,
			zoneOrder = zoneName[sp.biome].order,
		})
	end
	out.catalog = catalog
end
fs.writeFile(outPath, serde.encode("json", out, false))
print(`exported {#out.species} species, {count} models, {#failures} failures -> {outPath}`)
for _, f in failures do
	print(`FAIL {f.species}/{f.variant}: {f.error}`)
end
if PetSymmetry then
	print(`[pet-audit] symmetry: {#asymmetric} of {#out.species} species have unmirrored parts`)
	for _, line in asymmetric do
		print(`[pet-audit] asymmetric {line}`)
	end
end
