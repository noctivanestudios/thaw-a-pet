--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Spec rev 137 (rev 143: the hill): builds the Sanctuary offline (world_env.luau) and reports its budget and the bloom:
-- parts, emitters, lights and Neon parts per folder, materials, props per stage (wild / turning /
-- hallowed), the surviving pockets and what stands in them, and the veins. The offline Random is not
-- Roblox's, so the layout differs from Studio's; the rules and the field (math.noise) are the same.
-- From the repository root:
--
--   lune run tools/sim/sanctum_probe.luau

local env = require("./lune_env")
local roblox = require("@lune/roblox")
local Vector2, Vector3, Enum = roblox.Vector2, roblox.Vector3, roblox.Enum
require("./world_env").install(env)
-- --old <dir>: world/<file> replaced by <dir>/<file> (an older version, e.g. from `git show`), for a
-- before/after budget
local fs = require("@lune/fs")
local process = require("@lune/process")
for i, a in process.args do
	if a == "--old" then
		local dir = process.args[i + 1]
		for _, f in fs.readDir(dir) do
			env.overrides[`world/{f}`] = `{dir}/{f}`
		end
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local Biome = env.require(WB.Biome)
local Hallow = env.require(WB.Hallow)
local Materials = env.require(WB.Materials)

local root = env.globals.Instance.new("Model")
root.Name = "World"
local biomes = env.globals.Instance.new("Folder")
biomes.Name = "Biomes"
biomes.Parent = root
local area = Biome.build(biomes, "sanctum")
Materials.apply(area, "sanctum")

local function count(r)
	local parts, em, li, neon = 0, 0, 0, 0
	local mats = {}
	for _, d in r:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			mats[d.Material.Name] = (mats[d.Material.Name] or 0) + 1
			if d.Material == Enum.Material.Neon then
				neon += 1
			end
		elseif d:IsA("ParticleEmitter") then
			em += 1
		elseif d:IsA("PointLight") then
			li += 1
		end
	end
	return parts, em, li, neon, mats
end

local parts, em, li, neon, mats = count(area)
local names = {}
for k, v in mats do
	table.insert(names, `{k}={v}`)
end
table.sort(names)
print(`sanctum: parts {parts}, emitters {em}, lights {li}, neon {neon}`)
print(`materials ({#names}): {table.concat(names, ", ")}`)
for _, c in area:GetChildren() do
	local p, e, l, n = count(c)
	print(string.format("  %-10s parts %5d  emitters %d  lights %d  neon %d", c.Name, p, e, l, n))
end
print(
	`stages: wild {area:GetAttribute("HallowWild")}, turning {area:GetAttribute("HallowTurning")}, hallowed {area:GetAttribute(
		"HallowHallowed"
	)}`
)
local heart = area:GetAttribute("HallowHeart")
print(`heart {heart}`)
local k = 1
while area:GetAttribute(`HallowPocket{k}`) do
	local c = area:GetAttribute(`HallowPocket{k}`)
	local r = area:GetAttribute(`HallowPocketR{k}`)
	local inside = {}
	for _, d in area:GetDescendants() do
		local stage = d:GetAttribute("Bloom")
		if stage and d:IsA("Model") then
			local p = d:GetPivot().Position
			if Vector2.new(p.X - c.X, p.Z - c.Z).Magnitude < r then
				inside[stage] = (inside[stage] or 0) + 1
			end
		end
	end
	print(
		string.format(
			"pocket %d at (%.0f, %.0f) r %.0f, %.0f from the heart: wild %d, turning %d, hallowed %d",
			k,
			c.X,
			c.Z,
			r,
			Vector2.new(c.X - heart.X, c.Z - heart.Z).Magnitude,
			inside.wild or 0,
			inside.turning or 0,
			inside.hallowed or 0
		)
	)
	k += 1
end
local veins = area.Ground:FindFirstChild("Veins")
print(`veins: {veins and #veins:GetChildren() or 0} segments`)
local kinds = {}
for _, d in area:GetDescendants() do
	local kind = d:GetAttribute("PropKind")
	if kind and d:IsA("Model") then
		kinds[kind] = (kinds[kind] or 0) + 1
	end
end
local list = {}
for kind, n in kinds do
	table.insert(list, `{kind} {n}`)
end
table.sort(list)
print(`kinds: {table.concat(list, ", ")}`)

-- Review round 3 diagnostics: landmark props reaching into the terraces or the stairs, light lilies
-- whose parts overlap another prop's ground-level parts (boxes, so a rough count), gold ground discs
-- within Hallow.GOLD_PATH_GAP of the path's edge.
local function aabb(p)
	local cf, h = p.CFrame, p.Size / 2
	local e = Vector3.new(
		math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z,
		math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z,
		math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
	)
	return cf.Position - e, cf.Position + e
end
local function overlap(a0, a1, b0, b1)
	return a0.X < b1.X and a1.X > b0.X and a0.Z < b1.Z and a1.Z > b0.Z
end
local lm = area.Landmark
local blocks = {}
for _, name in { "Rim", "Berm", "Thrown", "Furrow", "StarCore", "Hill", "Steps", "Source", "Terraces", "Stairs" } do -- 2026-12-09 / rev 147 / 143 / 137 (--old)
	local folder = lm:FindFirstChild(name, true)
	for _, d in if folder then folder:GetDescendants() else {} do
		if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 1 then
			local lo, hi = aabb(d)
			table.insert(blocks, { lo, hi, d.Name })
		end
	end
end
local inTerraces = 0
for _, prop in lm:GetChildren() do
	if prop:IsA("Model") and prop:GetAttribute("PropKind") and not prop:GetAttribute("Elevated") then
		local hit = false
		for _, d in prop:GetDescendants() do
			if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 3.9 then
				local lo, hi = aabb(d)
				for _, blk in blocks do
					if overlap(lo, hi, blk[1], blk[2]) then
						hit = true
						print(`  {prop.Name}.{d.Name} reaches into {blk[3]}`)
					end
				end
			end
		end
		if hit then
			inTerraces += 1
		end
	end
end
local grounded = {}
for _, m in area:GetDescendants() do
	if
		m:IsA("Model")
		and m:GetAttribute("PropKind")
		and m:GetAttribute("PropKind") ~= "LightLily"
		and m:GetAttribute("PropKind") ~= "Snowdrop"
	then
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") and d.Position.Y - d.Size.Y / 2 < 0.5 and d.CanCollide then
				local lo, hi = aabb(d)
				table.insert(grounded, { lo, hi, `{m.Name}.{d.Name}` })
			end
		end
	end
end
local lilies, lilyHits = 0, 0
for _, m in area:GetDescendants() do
	if m:IsA("Model") and (m:GetAttribute("PropKind") == "LightLily" or m:GetAttribute("PropKind") == "Snowdrop") then
		lilies += 1
		local hit = false
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") then
				local lo, hi = aabb(d)
				for _, blk in grounded do
					if overlap(lo, hi, blk[1], blk[2]) then
						hit = true
						print(
							`  {m:GetAttribute("PropKind")} {m.Name}.{d.Name} at {math.floor(d.Position.X)},{math.floor(
								d.Position.Z
							)} overlaps {blk[3]}`
						)
					end
				end
			end
		end
		if hit then
			lilyHits += 1
		end
	end
end
local fa = area.IceField:GetAttributes()
local function toPath(q)
	local best = math.huge
	for seg = 1, fa.PathCount - 1 do
		local a, c = fa[`Path{seg}`], fa[`Path{seg + 1}`]
		local ab = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
		local t = math.clamp(Vector3.new(q.X - a.X, 0, q.Z - a.Z):Dot(ab) / ab:Dot(ab), 0, 1)
		local f = a + ab * t
		best = math.min(best, Vector2.new(q.X - f.X, q.Z - f.Z).Magnitude)
	end
	return best
end
local gold = Hallow.GROUND.hallowed:ToHex()
local golds, goldNear = 0, 0
for _, d in area.Ground:GetDescendants() do
	if d:IsA("BasePart") and d.Parent.Name == "Patches" and d.Color:ToHex() == gold then
		golds += 1
		if toPath(d.Position) - d.Size.Z / 2 - fa.PathWidth / 2 < (Hallow.GOLD_PATH_GAP or 4) then
			goldNear += 1
		end
	end
end
print(
	`round 3: landmark props in the hill/steps {inTerraces}; lilies and snowdrops {lilies}, overlapping a prop {lilyHits}; gold discs {golds}, within the path gap {goldNear}`
)
