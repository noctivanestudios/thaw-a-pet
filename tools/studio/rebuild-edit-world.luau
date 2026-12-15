--!strict
-- Rebuilds Workspace.World in the Studio EDIT datamodel from the current builders.
-- Run with Studio MCP execute_luau (datamodel_type "Edit") after every commit that changes world/
-- or Config/Biomes. Play rebuilds the world from code on its own (World.ensure), but the Edit view
-- keeps whatever was saved in the place: on 2026-12-03 the owner saw frozen creatures at the gates
-- in Edit hours after commit b5744ca had removed them from the builders.
-- Edit-mode require caches modules, so the builders and Shared run from fresh clones.
assert(game.PlaceId == 91425961797923, "wrong place")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local origShared = RS:FindFirstChild("Shared")
local builders = SS:FindFirstChild("WorldBuilders")
assert(origShared and builders, "Rojo has not synced Shared and WorldBuilders yet")
-- clone both trees before anything is moved, so a failed clone leaves the place untouched
local cloneShared = origShared:Clone()
local wb = builders:Clone()
origShared.Parent = nil
cloneShared.Parent = RS
-- strict: a world that fails PlacementLint is a build error and is not saved into the place (the
-- old one stays); `res` then holds the failures
local ok, res = pcall(function()
	local World = (require :: any)(wb:FindFirstChild("World"))
	return World.ensure({ strict = true }):GetAttribute("Signature")
end)
-- always put the original Shared back
cloneShared:Destroy()
origShared.Parent = RS
wb:Destroy()
return `ok={ok} signature={res}`
