--!nocheck
-- (Lune script, not Roblox code.) The Heartwood field's capacity (SCAR-05 AC4; owner 2026-12-09, the
-- three-times tree at the centre keeps 120 studs round it clear): builds the Scar and the Heartwood as
-- tests/HeartwoodWorld.spec does, then places the 16 inner blocks as the spec does for 40 seeds, with 1, 2,
-- 3 and 5 tries per slot (Systems/Ice tries a slot that found no place again the next second), and prints
-- how many seeds came up short of 16. From the repository root:
--
--   lune run tools/sim/heartwood_field_capacity.luau
local env = require("./lune_env")
require("./world_env").install(env)
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Shared = env.game:GetService("ReplicatedStorage").Shared
local Kit = env.require(WB.Kit)
local Biome = env.require(WB.Biome)
local Bounds = env.require(WB.Bounds)
local Heartwood = env.require(WB.Heartwood)
local Materials = env.require(WB.Materials)
local CoplanarLint = env.require(WB.CoplanarLint)
local HL = env.require(Shared.HeartwoodLayout)
local IceSpawnLogic = env.require(Shared.Logic.IceSpawnLogic)
local IceLogic = env.require(Shared.Logic.IceLogic)
local Instance = require("./world_env").Instance
local Random = env.Random

local root = Instance.new("Model")
root.Name = "World"
local biomes = Instance.new("Folder")
biomes.Name = "Biomes"
biomes.Parent = root
Materials.apply(Biome.build(biomes, HL.ZONE), HL.ZONE)
Kit.square = true
local scar = biomes:FindFirstChild(`Biome_{HL.ZONE}`)
local hw = Heartwood.build(Bounds.buildHeartwood(root), scar)
Materials.apply(hw, HL.ZONE)
Kit.square = true
CoplanarLint.resolveDecor(root)

local function under(node, name)
	local a = node.Parent
	while a and a ~= hw do
		if a.Name == name then
			return true
		end
		a = a.Parent
	end
	return false
end
local function group(p)
	local a = p
	local last = nil
	while a and a.Parent ~= hw do
		last = a
		a = a.Parent
	end
	-- a is the top child of hw; report Dressing's child
	if a and a.Name == "Dressing" and last then
		local b = p
		while b.Parent ~= a do
			b = b.Parent
		end
		return "Dressing." .. b.Name
	end
	return a and a.Name or "?"
end
local folder = hw:FindFirstChild("Field")
local function trial(skip, seed, attempts)
	attempts = attempts or 1
	local field = IceSpawnLogic.fromAttributes(folder:GetAttributes())
	field.keepOut = function(p, radius)
		return not HL.fieldSpot(p, radius)
	end
	local solid = {}
	for _, p in hw:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and not Bounds.isBoundary(p) and not under(p, "Ground") and not under(p, "Path") then
			if not skip[group(p)] then
				local lo, hi = Bounds.aabb(p)
				table.insert(solid, { lo = lo, hi = hi, g = group(p) })
			end
		end
	end
	local placed = {}
	local hits = {}
	local function blocked(cf, size)
		local probe = Instance.new("Part")
		probe.Size = size
		probe.CFrame = cf
		local lo, hi = Bounds.aabb(probe)
		probe:Destroy()
		for _, list in { solid, placed } do
			for _, b in list do
				if lo.X < b.hi.X and hi.X > b.lo.X and lo.Y < b.hi.Y and hi.Y > b.lo.Y and lo.Z < b.hi.Z and hi.Z > b.lo.Z then
					hits[b.g or "block"] = (hits[b.g or "block"] or 0) + 1
					return true
				end
			end
		end
		return false
	end
	local rng = Random.new(seed)
	local counts, others, n = {}, {}, 0
	for _ = 1, HL.FIELD_BLOCKS do
		local cls = IceSpawnLogic.pickClass(HL.ZONE, counts, rng)
		local size = IceLogic.shapeSize(HL.ZONE, 0.8 + rng:NextNumber() * 0.8)
		local cf = nil
		for _ = 1, attempts do
			cf = IceSpawnLogic.find(field, cls, size, others, {}, rng, blocked)
			if cf then
				break
			end
		end
		if cf then
			n += 1
			counts[cls] = (counts[cls] or 0) + 1
			table.insert(others, { pos = cf.Position, gap = IceSpawnLogic.band(cls).gap })
			local probe = Instance.new("Part")
			probe.Size = size
			probe.CFrame = cf * CFrame.new(0, size.Y / 2, 0)
			local lo, hi = Bounds.aabb(probe)
			probe:Destroy()
			table.insert(placed, { lo = lo, hi = hi })
		end
	end
	local hs = {}
	for k, v in hits do
		table.insert(hs, k .. "=" .. v)
	end
	table.sort(hs)
	return n, table.concat(hs, " ")
end

for _, attempts in { 1, 2, 3, 5 } do
	local fails, total, worst = 0, 0, 16
	for seed = 147, 186 do
		local n = trial({}, seed, attempts)
		total += 1
		if n < 16 then
			fails += 1
		end
		worst = math.min(worst, n)
	end
	print(string.format("attempts %d: %d of %d seeds short of 16 (worst %d)", attempts, fails, total, worst))
end
