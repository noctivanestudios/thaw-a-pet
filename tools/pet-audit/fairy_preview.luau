--!nocheck
-- Render source: the same runtime and 60 Hz step as the reveal card, sampled at 30 fps.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local env = require("../sim/lune_env")
for _, k in
	{
		"Instance",
		"Enum",
		"ColorSequence",
		"ColorSequenceKeypoint",
		"NumberSequence",
		"NumberSequenceKeypoint",
		"NumberRange",
	}
do
	env.globals[k] = roblox[k]
end
local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local Anim = env.require(Shared.Logic.PetAnim)
local Audit = env.require(env.game:GetService("ServerStorage").Tests.PetAnimAudit)
local preview = {}
for i, id in { "moon_maid", "cloud_courier", "aurora_princess" } do
	local pet = Audit.pet(Pets.byId[id])
	local rig = pet.rig
	local rt = Anim.newRuntime(rig, pet.rest0, pet.size0, pet.height, "view", i * 0.227)
	local clip = { names = {}, frames = {} }
	preview[id] = clip
	for j, p in rig.parts do
		clip.names[j] = p.name
	end
	for frame = -58, 300 do
		if frame == 40 + 60 * (i - 1) then
			Anim.react(rt)
		end
		Anim.update(rt, 1 / 60, 0, "move", false, 1, roblox.CFrame.identity)
		if frame > 0 and frame % 2 == 0 then
			local row = {}
			for j = 1, #rig.parts do
				row[j] = { rt.pose[j]:GetComponents() }
			end
			table.insert(clip.frames, row)
		end
	end
end
fs.writeFile(require("@lune/process").args[1] .. "/clip.json", serde.encode("json", preview))
