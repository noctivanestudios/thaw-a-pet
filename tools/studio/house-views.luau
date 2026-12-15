--!strict
-- Fixed cameras for the houses-at-player-scale visual check (feat/world-houses, BUILD_VERSION 30). Run
-- with Studio MCP execute_luau in the EDIT datamodel after tools/studio/rebuild-edit-world.luau.
-- Read-only apart from the camera.
--
--   VIEW = ""                    list every view (name and camera position) and change nothing
--   VIEW = "pine.house:front"    player eye (5 studs up) 26 studs in front of the Pine Gorge house
--   VIEW = "polar.bridge:deck"   a standing head on the observatory's bridge, facing the eyepiece
--
-- The cameras come from the models' own frames (the house's pivot, the bridge's deck, each igloo's
-- pivot), so they frame the same view in every build even though Studio's layout differs from the
-- offline one (Roblox's Random can put the house's landmark on the other side).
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

local function landmarkOf(zone: string): Instance
	local b = biomes:FindFirstChild(`Biome_{zone}`)
	local l = b and b:FindFirstChild("Landmark")
	assert(l, `no landmark in {zone}`)
	return l
end

local views: { [string]: View } = {}
local function view(name: string, from: CFrame, eyeAt: Vector3, lookAt: Vector3)
	views[name] = ClearEye.inFrame(from, eyeAt, lookAt)
end

-- the Pine Gorge house: H is its middle on the ground, the door side +Z, the doorway at x -5.4..-1.0
local pine = landmarkOf("pine")
local house = pine:FindFirstChild("House") :: Model
assert(house, "no Pine Gorge house (BUILD_VERSION 30)")
local H = house.WorldPivot
view("pine.house:front", H, Vector3.new(-2, 5, 26), Vector3.new(0, 6, 0))
view("pine.house:door", H, Vector3.new(-3.2, 5, 15), Vector3.new(-3.2, 5, 0))
view("pine.house:side", H, Vector3.new(24, 5, 12), Vector3.new(0, 6, 0))
view("pine.house:high", H * CFrame.Angles(0, math.rad(35), 0), Vector3.new(0, 30, 42), Vector3.new(0, 5, 0))
view("pine.house:in", H, Vector3.new(-3.2, 5.7, 4.6), Vector3.new(2, 3, -4))
view("pine.house:in2", H, Vector3.new(7, 5.7, -4.4), Vector3.new(-3.2, 4, 5.5))
view("pine.house:joints", H, Vector3.new(-12.5, 3, 9), Vector3.new(-9, 2, 6.5)) -- veranda / wall / plinth corner
local gate = pine:FindFirstChild("TimberGate") :: Model
if gate then
	local box = gate:GetBoundingBox()
	view("pine.gate:eye", box, Vector3.new(0, -7, 30), Vector3.new(0, -2, 0))
end

-- the observatory's bridge: T is the telescope's frame (x across the tube, z back along it), recovered
-- from the deck (built at T * (2.7, DECK_TOP - 0.2, 7.1))
local polar = landmarkOf("polar")
local gallery = polar:FindFirstChild("Gallery") :: Model
local deck = gallery and gallery:FindFirstChild("Deck") :: BasePart
assert(deck, "no observing bridge (BUILD_VERSION 30)")
local T = deck.CFrame * CFrame.new(-2.7, -(6.8 - 0.2), -7.1)
view("polar.bridge:foot", T, Vector3.new(5.3, 6.4, -6.5), Vector3.new(5.3, 6.5, 6))
view("polar.bridge:side", T, Vector3.new(13, 6.5, 2), Vector3.new(3, 7, 7))
view("polar.bridge:high", T, Vector3.new(-8, 15, 13), Vector3.new(3, 6, 5))
local scope = polar:FindFirstChild("Telescope")
local eyepiece = scope and scope:FindFirstChild("Eyepiece", true) :: BasePart?
if eyepiece then
	local e = T:PointToObjectSpace(eyepiece.Position)
	view("polar.bridge:deck", T, Vector3.new(e.X + 1.5, 6.8 + 4.7, 9.2), e)
	view("polar.bridge:chair", T, Vector3.new(e.X - 3, 9.5, e.Z + 1.5), Vector3.new(0, 7.5, 7.9))
end

-- igloos: the door faces each igloo's local -Z
local n = 0
for _, d in biomes:GetDescendants() do
	if d:IsA("Model") and d:GetAttribute("PropKind") == "Igloo" then
		n += 1
		local P = d.WorldPivot
		view(`polar.igloo#{n}:eye`, P, Vector3.new(3, 5, -26), Vector3.new(0, 4, 0))
		view(
			`polar.igloo#{n}:high`,
			P * CFrame.Angles(0, math.rad(30), 0),
			Vector3.new(0, 22, -34),
			Vector3.new(0, 4, 0)
		)
	end
end

return ClearEye.run(views, VIEW)
