--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Ice fit check (CNT-02, owner 2026-12-04: "the pet's size inside the ice must match the size it
-- will be after the thaw"). For every species, every block class it may hold (rev 38 minimum class)
-- and both ends of the class's size range, the pet at its world size (PetLogic.worldScale, the
-- runner's and follower's scale) against the block of its home zone's shape at that size
-- (IceLogic.shapeSize: the block before any growth). Prints the cases where the pet does not fit
-- the hold box (IceLogic.HOLD) and how much the block grows (IceLogic.blockSize with the pet).
--
--   lune run tools/sim/ice_fit_probe.luau

local roblox = require("@lune/roblox")
local env = require("./lune_env")
for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local IceClasses = env.require(Shared.Config.IceClasses)
local IceLogic = env.require(Shared.Logic.IceLogic)
local PetLogic = env.require(Shared.Logic.PetLogic)

local HOLD = IceLogic.HOLD
local rows = {}
local checked, misses = 0, 0
local worst = { ratio = 0 }
local missSpecies = {}
for _, sp in Pets.list do
	for _, cls in IceClasses.list do
		if not IceLogic.holds(cls.id, sp.id) then
			continue
		end
		for _, sz in { cls.size[1], cls.size[2] } do
			checked += 1
			local pet = PetLogic.worldBox(sp.id, sz)
			local block = IceLogic.shapeSize(sp.biome, sz)
			local need = math.max(pet.X / (block.X * HOLD.X), pet.Y / (block.Y * HOLD.Y), pet.Z / (block.Z * HOLD.Z))
			if need > 1 + 1e-9 then
				misses += 1
				local grown = IceLogic.blockSize(sp.biome, sz, pet)
				missSpecies[sp.id] = missSpecies[sp.id]
					or { sp = sp, need = 0, classes = {}, block = block, grown = grown, pet = pet, sz = sz }
				local m = missSpecies[sp.id]
				if need > m.need then
					m.need, m.block, m.grown, m.pet, m.sz = need, block, grown, pet, sz
				end
				m.classes[cls.id] = true
				if need > worst.ratio then
					worst = { ratio = need, sp = sp.id, cls = cls.id, sz = sz }
				end
			end
		end
	end
end

local list = {}
for _, m in missSpecies do
	table.insert(list, m)
end
table.sort(list, function(a, b)
	return a.need > b.need
end)
local function v(x)
	return string.format("%.2f x %.2f x %.2f", x.X, x.Y, x.Z)
end
for _, m in list do
	local cls = {}
	for _, c in IceClasses.list do
		if m.classes[c.id] then
			table.insert(cls, c.id)
		end
	end
	table.insert(
		rows,
		string.format(
			"%-20s %-6s %-7s x%.2f  sz %.2f  pet %s  block %s -> %s  (%s)",
			m.sp.id,
			m.sp.sizeClass,
			m.sp.biome,
			m.need,
			m.sz,
			v(m.pet),
			v(m.block),
			v(m.grown),
			table.concat(cls, ",")
		)
	)
end
for _, r in rows do
	print(r)
end
print(string.format("checked %d species x class x size-end cases; %d do not fit; %d species", checked, misses, #list))
if worst.sp then
	print(string.format("worst: %s in %s at %.2f needs the block x%.2f", worst.sp, worst.cls, worst.sz, worst.ratio))
end
-- every grown block holds its pet
local bad = 0
for _, sp in Pets.list do
	for _, cls in IceClasses.list do
		if IceLogic.holds(cls.id, sp.id) then
			for _, sz in { cls.size[1], cls.size[2] } do
				local pet = PetLogic.worldBox(sp.id, sz)
				if not IceLogic.fits(IceLogic.blockSize(sp.biome, sz, pet), pet) then
					bad += 1
				end
			end
		end
	end
end
print(`after growth: {bad} cases still do not fit`)
