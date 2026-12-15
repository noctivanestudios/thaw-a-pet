--!strict
-- Fixed cameras for the Radiant Scar crater's butterfly ejecta (feat/crater-butterfly, BUILD_VERSION 45;
-- rounds 2-3 feat/crater-polish, BUILD_VERSION 50; owner 2026-12-09). Run with Studio MCP execute_luau in the EDIT datamodel after
-- tools/studio/rebuild-edit-world.luau. Read-only apart from the camera.
--
--   VIEW = ""                     list every view (name and camera position) and change nothing
--   VIEW = "crater_top"           set the camera to that view
--
-- The views come from the built crater (world/Ejecta.views): `crater_top` high over the crater with the
-- wings across the screen (the owner's top view), `crater_34` the high three-quarter view from uprange
-- over the forbidden zone (round 2), `zone_polar` the owner's view high over the zone from the Polar side
-- looking down at the crater (round 3, the infection's spread), `entry_eye` a player's eye on the zone path
-- from the entry with the clearest sight of it, `path_wing` a player's eye on the path beside the wing on its side (round 2), `wing_low` a low three-quarter view over the longer wing towards
-- the crater. tools/studio/ClearEye then keeps each eye or moves it to the nearest clear one. Round 4 (polish
-- build 55): the eye-level views pass the crater as `accept` (a sight line may run through the berm and the
-- thrown blocks, their subject) and look at a point at eye height over it, so ClearEye keeps their eyes.
local VIEW = ""

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local tools = ServerStorage:FindFirstChild("StudioTools")
local eyeModule = tools and tools:FindFirstChild("ClearEye")
assert(eyeModule, "no ServerStorage.StudioTools.ClearEye: Rojo has not synced it yet")
local ClearEye = (require :: any)(eyeModule:Clone())
-- Edit-mode require caches modules: Ejecta runs from a fresh copy of the builders
local builders = ServerStorage:FindFirstChild("WorldBuilders")
assert(builders, "no ServerStorage.WorldBuilders: Rojo has not synced it yet")
local wb = builders:Clone()
local Ejecta = (require :: any)(wb:FindFirstChild("Ejecta"))
type View = { eye: Vector3, target: Vector3, accept: Instance?, fixed: boolean? }

local world = Workspace:FindFirstChild("World")
assert(world, "no Workspace.World: run rebuild-edit-world first")

local views: { [string]: View } = {}
local list = Ejecta.views(world)
for _, v in list do
	-- the high views look down from over open ground: keep them as computed
	views[v.name] = {
		eye = v.eye,
		target = v.target,
		accept = v.accept,
		fixed = v.name == "crater_top" or v.name == "crater_34" or v.name == "zone_polar",
	}
end
wb:Destroy()
return ClearEye.run(views, VIEW, `{#list} crater views`)
