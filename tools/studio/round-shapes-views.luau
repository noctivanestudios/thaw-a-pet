--!strict
-- Fixed cameras for the map-wide round-shapes pass (feat/world-round-shapes, BUILD_VERSION 33): every kind
-- of part that was round and is stepped now. Run with Studio MCP execute_luau in the EDIT datamodel after
-- tools/studio/rebuild-edit-world.luau. Read-only apart from the camera.
--
--   VIEW = ""                     list every view (name and camera position) and change nothing
--   VIEW = "forge.sheave:eye"     set the camera to that view
--
-- Every view is found from the built parts (names below), so it frames the same thing in every build even
-- though Studio's layout differs from the offline one. Views whose part a build lacks are left out.
local VIEW = ""

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- an eye inside geometry or behind a wall in Studio's layout is replaced at run time by the nearest clear
-- one round its target (tools/studio/ClearEye, synced to ServerStorage.StudioTools; Studio review 2,
-- BUILD_VERSION 43); the list says "kept", "moved" or "blocked"
local tools = ServerStorage:FindFirstChild("StudioTools")
local eyeModule = tools and tools:FindFirstChild("ClearEye")
assert(eyeModule, "no ServerStorage.StudioTools.ClearEye: Rojo has not synced it yet")
local ClearEye = (require :: any)(eyeModule:Clone())
type View = { eye: Vector3, target: Vector3, accept: Instance?, fixed: boolean? }

local world = Workspace:FindFirstChild("World")
assert(world, "no Workspace.World: run rebuild-edit-world first")
local biomes = world:FindFirstChild("Biomes") :: Instance

local views: { [string]: View } = {}

-- a camera `offset` (world axes) away from `x`'s centre, looking at it (raised by `lift`)
local function look(name: string, x: Instance?, offset: Vector3, lift: number?)
	local v = ClearEye.around(x, offset, lift)
	if v then
		views[name] = v
	end
end

local function find(parent: Instance?, path: string): Instance?
	local node = parent
	for name in string.gmatch(path, "[^/]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

local EYE = Vector3.new(14, 5, 14) -- a player's eye a little way off
local HIGH = Vector3.new(30, 38, 30) -- an elevated view

-- the hub: the court and crater floor, the Heat Tower's core, the warm field, a snow shade
local hub = world:FindFirstChild("Hub")
look("hub.court:high", find(hub, "Ground/CoreCourt"), Vector3.new(0, 48, 52))
look("hub.court:eye", find(hub, "Ground/CoreCourt"), Vector3.new(24, 5, 30))
look("hub.crater:floor", find(hub, "CoreCrater/Floor"), Vector3.new(10, 9, 22))
look("hub.tower:core", find(hub, "HeatTower/Core"), Vector3.new(18, 2, 18))
look("hub.warm:high", find(hub, "Ground/Warmth/Green1"), Vector3.new(60, 70, 90))
look("hub.warm:edge", find(hub, "Ground/Warmth/Frost1"), Vector3.new(0, 6, -22))
look("hub.snow:high", find(hub, "Ground/SnowShade/Shade1_1"), Vector3.new(16, 24, 16))
look("hub.snow:eye", find(hub, "Ground/SnowShade/Shade5_1"), Vector3.new(14, 5, 10))

-- every zone: a ground patch, a frozen pond, a path bend (the mitre joint's wedge)
for _, zone in biomes:GetChildren() do
	local id = zone:GetAttribute("Biome")
	if type(id) == "string" then
		look(`{id}.patch:eye`, find(zone, "Ground/Patches/Thaw3_1"), EYE)
		look(`{id}.patch:high`, find(zone, "Ground/Patches/Thaw5_1"), HIGH)
		look(`{id}.pond:eye`, find(zone, "Dressing/Pond1"), Vector3.new(16, 6, 18))
		look(`{id}.bend:eye`, find(zone, "Path/Joint3_1"), Vector3.new(10, 5, 12))
	end
end

-- the landmarks' pieces
local function landmark(id: string): Instance?
	return find(biomes, `Biome_{id}/Landmark`)
end
look("forge.sheave:eye", find(landmark("forge"), "Headframe/Sheave"), Vector3.new(9, -4, 9))
look("forge.cart:eye", find(landmark("forge"), "Cart"), Vector3.new(6, 3, 6))
look("forge.oldcart:eye", find(landmark("forge"), "Mine/OldCart"), Vector3.new(6, 3, 6))
look("amber.wheelbarrow:eye", find(landmark("amber"), "Wheelbarrow"), Vector3.new(5, 3, 5))
look("amber.derrick:drum", find(landmark("amber"), "Derrick/Drum"), Vector3.new(5, 2, 5))
look("amber.bench:bucket", find(landmark("amber"), "SortingBench"), Vector3.new(5, 3, 5))
look("amber.orecart:eye", find(biomes, "Biome_amber/Dressing/OreCart"), Vector3.new(6, 3, 6))
look("birch.lake:high", find(landmark("birch"), "Lake/Ice1"), Vector3.new(30, 34, 34))
look("coral.pool:eye", find(landmark("coral"), "Pool1"), Vector3.new(10, 6, 12))
look("grotto.spring:eye", find(landmark("grotto"), "Spring"), Vector3.new(12, 6, 12))
look("polar.slick:high", find(biomes, "Biome_polar/Slick/SlickIce1"), Vector3.new(26, 30, 26))
look("polar.slick:eye", find(biomes, "Biome_polar/Slick/SlickIce2"), Vector3.new(20, 5, 20))
look("polar.obs:foundation", find(landmark("polar"), "Observatory/Foundation1"), Vector3.new(8, 4, 8))
look("polar.obs:floor", find(landmark("polar"), "Observatory/Floor13"), Vector3.new(3, 6, 1), 0.5)
look("polar.obs:globe", find(landmark("polar"), "Globe"), Vector3.new(3, 2, 4))
look("polar.obs:telescope", find(landmark("polar"), "Telescope/Tube"), Vector3.new(10, 4, 10))
look("polar.logpile:eye", find(landmark("polar"), "LogPile"), Vector3.new(6, 3, 6))
look("polar.woodbox:eye", find(landmark("polar"), "WoodBox"), Vector3.new(4, 3, 4))

return ClearEye.run(views, VIEW)
