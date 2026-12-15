--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Pet size and ice block probe: for each species, its box at PetBuilder scale 1 (length, height, width),
-- its world scale and world box at size 1 (PetLogic: the runner, follower and the pet in its ice block),
-- the box on the exhibit pad (ExhibitSize.baseScale of the world box, before any slot cap), its block at
-- size 1 (IceLogic.blockFor: the zone's shape grown to hold the pet), the pet's share of the block's
-- height and the free ice over and under the pet (IceLogic.petLift). With no ids: the tiny class.
--
--   lune run tools/sim/pet_block_probe.luau [id,id,...]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
for _, k in { "Instance", "Enum", "ColorSequence", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local IceLogic = env.require(Shared.Logic.IceLogic)
local PetLogic = env.require(Shared.Logic.PetLogic)
local ExhibitSize = env.require(Shared.Config.ExhibitSize)

local ids = {}
if process.args[1] and process.args[1] ~= "" then
	for id in string.gmatch(process.args[1], "[^,]+") do
		table.insert(ids, id)
	end
else
	for _, sp in Pets.list do
		if sp.sizeClass == "tiny" then
			table.insert(ids, sp.id)
		end
	end
end

local function v(x)
	return string.format("%5.2f x %5.2f x %5.2f", x.X, x.Y, x.Z)
end
print("species              class  zone     box@1 (L x H x W)     world  world box (L x H x W)  exhibit box          block@sz1              H share  over/under")
for _, id in ids do
	local sp = Pets.byId[id]
	if not sp then
		print(`unknown species {id}`)
		continue
	end
	local box = PetLogic.speciesBox(id)
	local scale = PetLogic.worldScale(id, 1)
	local world = PetLogic.worldBox(id, 1)
	local block = IceLogic.blockFor(sp.biome, { sp = id, sz = 1 })
	local lift = if IceLogic.petLift then IceLogic.petLift(id, 1, block) else IceLogic.PET_LIFT
	local under = block.Y * lift
	local over = block.Y - under - world.Y
	print(
		string.format(
			"%-20s %-6s %-8s %s  %5.3f  %s  %s  %s  %5.2f   %4.2f/%4.2f",
			id,
			sp.sizeClass,
			sp.biome,
			v(box),
			scale,
			v(world),
			v(world * ExhibitSize.baseScale),
			v(block),
			world.Y / block.Y,
			over,
			under
		)
	)
end
