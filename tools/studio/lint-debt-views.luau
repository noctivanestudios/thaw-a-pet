--!strict
-- Fixed cameras for the world lint debt visual check (feat/world-barrier-crests, BUILD_VERSION 34). Run
-- with Studio MCP execute_luau in the EDIT datamodel after tools/studio/rebuild-edit-world.luau.
-- Read-only apart from the camera. The hideouts' own views (eye, high, in) are in secret-views.luau
-- (sec.owlHollow, sec.echoCave); the views here add their crags from behind.
--
--   VIEW = ""                      list every view (name and camera position) and change nothing
--   VIEW = "pine.barrier:eye"      player eye 30 studs in front of the Pine exit's frost barrier
--   VIEW = "amber.flight2:foot"    player eye on the plank walk, at the foot of the quarry's second flight
--   VIEW = "birch.fence:gate"      the Studio visual review point fixes (BUILD_VERSION 39), listed below
--
-- The cameras come from the built parts' own frames, so they frame the same view in every build even
-- though Studio's layout differs from the offline one (Roblox's Random). An eye that lands inside
-- geometry or behind a wall in that layout is replaced at run time by the nearest clear one round its
-- target (tools/studio/ClearEye, synced to ServerStorage.StudioTools; BUILD_VERSION 43, Studio review 2:
-- P04 and P14 sat inside a crystal and an ice case); the list says "kept", "moved" or "blocked".
local VIEW = ""

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local tools = ServerStorage:FindFirstChild("StudioTools")
local eyeModule = tools and tools:FindFirstChild("ClearEye")
assert(eyeModule, "no ServerStorage.StudioTools.ClearEye: Rojo has not synced it yet")
local ClearEye = (require :: any)(eyeModule:Clone())
type View = { eye: Vector3, target: Vector3, accept: Instance?, fixed: boolean? }

local world = Workspace:FindFirstChild("World")
assert(world, "no Workspace.World: run rebuild-edit-world first")
local biomes = world:FindFirstChild("Biomes") :: Instance

local function zoneOf(zone: string): Instance
	local b = biomes:FindFirstChild(`Biome_{zone}`)
	assert(b, `no Biome_{zone}`)
	return b
end

local views: { [string]: View } = {}
local function view(name: string, from: CFrame, eyeAt: Vector3, lookAt: Vector3, accept: Instance?)
	views[name] = ClearEye.inFrame(from, eyeAt, lookAt, accept)
end

-- frost barriers: X is the exit's frame on the ground (local -Z towards the zone the player stands in),
-- recovered from the sheet (BUILD_VERSION 39: from 0.2 up to the bridge's underside at H + 0.25, so
-- H + 0.05 tall); BUILD_VERSION 43: no crest chunks under the bridge any more (P18/P19)
for _, zone in { "pine", "polar" } do
	local barrier = zoneOf(zone):FindFirstChild("FrostBarrier")
	local sheet = barrier and barrier:FindFirstChild("Sheet", true) :: BasePart?
	assert(sheet, `no frost barrier sheet in {zone}`)
	local H = sheet.Size.Y - 0.05
	local X = sheet.CFrame * CFrame.new(0, -sheet.Size.Y / 2 - 0.2, 0)
	view(`{zone}.barrier:eye`, X, Vector3.new(4, 5, -30), Vector3.new(0, H - 2, 0), barrier)
	view(`{zone}.barrier:close`, X, Vector3.new(-6, H - 1, -12), Vector3.new(2, H, 0), barrier)
	view(
		`{zone}.barrier:high`,
		X * CFrame.Angles(0, math.rad(25), 0),
		Vector3.new(0, H + 14, -34),
		Vector3.new(0, H - 3, 0),
		barrier
	)
end

-- the Amber quarry's second flight: T is its first tread (the quarry frame: +X up the flight, +Z out of the
-- faces towards the path; bench B1's corner is 3 studs to -X)
local timber = zoneOf("amber"):FindFirstChild("Timberwork", true)
local tread = timber and timber:FindFirstChild("Flight2Tread1") :: BasePart?
assert(tread, "no Flight2Tread1 in the Amber quarry")
local T = tread.CFrame
view("amber.flight2:foot", T, Vector3.new(-2, 4.6, 6.5), Vector3.new(1.5, 1, 0))
view("amber.flight2:pocket", T, Vector3.new(4, 5.2, 4.5), Vector3.new(-3.5, 0.5, 0))
view("amber.flight2:high", T, Vector3.new(-4, 14, 16), Vector3.new(2, 0, -1))

-- the hideouts' crags from behind and the side (front -Z: the mouth). BUILD_VERSION 39 (V34: in Studio's
-- layout an encasement slab stood between the fixed back camera and the Pine crag): the back camera is
-- straight behind, 26 studs off at a player's eye; ClearEye swings it round the back when it is blocked
for _, zone in { "pine", "grotto" } do
	local crag = zoneOf(zone):FindFirstChild("HideoutCrag", true) :: Model?
	if crag then
		local P = crag.WorldPivot
		view(`{zone}.crag:back`, P, Vector3.new(0, 6, 26), Vector3.new(0, 5, 2), crag)
		view(`{zone}.crag:side`, P, Vector3.new(24, 5, 4), Vector3.new(0, 5, 2), crag)
		-- the back's two courses and the snow on the ledge between them, close
		view(`{zone}.crag:ledge`, P, Vector3.new(-3, 4.5, 15), Vector3.new(-2, 4.5, 4), crag)
	end
end

-- Studio visual review point fixes (BUILD_VERSION 39): one or more views per fixed item, each from the
-- built parts. A view whose part a build lacks is left out.
-- a camera `offset` (world axes) from `x`'s centre (raised by `lift`), looking at it
local function look(name: string, x: Instance?, offset: Vector3, lift: number?)
	local v = ClearEye.around(x, offset, lift)
	if v then
		views[name] = v
	end
end
local function landmarkOf(zone: string): Instance?
	return zoneOf(zone):FindFirstChild("Landmark")
end
local function firstProp(zone: string, kind: string): Model?
	for _, d in zoneOf(zone):GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") == kind then
			return d
		end
	end
	return nil
end

-- V26 the Birch pond's fence: the gate (the pond side is -Z of it), the whole fence from high, the broken bay
local fence = landmarkOf("birch") and (landmarkOf("birch") :: Instance):FindFirstChild("Fence")
local g1 = fence and fence:FindFirstChild("GatePost1") :: BasePart?
local g2 = fence and fence:FindFirstChild("GatePost2") :: BasePart?
if g1 and g2 then
	local mid = (g1.Position + g2.Position) / 2
	views["birch.fence:gate"] =
		{ eye = mid + Vector3.new(3, 3.2, 18), target = mid + Vector3.new(0, 0.5, 0), accept = fence }
	views["birch.fence:leaf"] = {
		eye = g1.Position + Vector3.new(-3, 1.5, 7),
		target = g1.Position + Vector3.new(1.5, -0.5, 1.5),
		accept = fence,
	}
end
look("birch.fence:high", fence, Vector3.new(0, 72, 62))
look("birch.fence:break", fence and fence:FindFirstChild("FallenRail"), Vector3.new(9, 5, 9))

-- V28 the Grotto spring (kerb, shallows, glow, the source's fall and foam) and a mushroom's cap; P04b
-- (BUILD_VERSION 43): the fall from the front and from the side, low
local spring = landmarkOf("grotto") and (landmarkOf("grotto") :: Instance):FindFirstChild("Spring")
look("grotto.spring:close", spring, Vector3.new(10, 4.2, 9))
look("grotto.spring:high", spring, Vector3.new(4, 20, 14))
look("grotto.spring:source", spring and spring:FindFirstChild("TrickleCore"), Vector3.new(3, 1.5, 7))
look("grotto.spring:fall", spring and spring:FindFirstChild("TrickleCore"), Vector3.new(-5, 0.8, 3.5))
local shroom = firstProp("grotto", "Mushroom")
look("grotto.mushroom:cap", shroom and shroom:FindFirstChild("CapTop"), Vector3.new(4, 4, 4))
look("grotto.mushroom:stem", shroom and shroom:FindFirstChild("Stem"), Vector3.new(6, 0.5, 6))

-- V37 the Echo Cave's mushrooms (front -Z of the cave's pivot)
local cave = zoneOf("grotto"):FindFirstChild("CaveGrotto", true) :: Model?
if cave then
	view("grotto.echo:mouth", cave.WorldPivot, Vector3.new(1.5, 5, -17), Vector3.new(0, 4, 0))
	view("grotto.echo:high", cave.WorldPivot, Vector3.new(-8, 16, -20), Vector3.new(0, 4, -3))
end

-- V11 an igloo's doorway (the door faces the igloo's local -Z, 9.6 out)
local igloo = firstProp("polar", "Igloo")
if igloo then
	view("polar.igloo:door", igloo.WorldPivot, Vector3.new(0.8, 4.5, -19), Vector3.new(0, 4, -9.6))
end

-- P02 (BUILD_VERSION 43) the Birch pond's ice, low across it from the fence's broken bay
look(
	"birch.pond:low",
	landmarkOf("birch") and (landmarkOf("birch") :: Instance):FindFirstChild("Lake"),
	Vector3.new(16, 3, 18)
)

-- V07 the Pine gate's lamps and footings, the approach from the entry side (+Z of the gate)
local gate = landmarkOf("pine") and (landmarkOf("pine") :: Instance):FindFirstChild("TimberGate")
look("pine.gate:footing", gate and gate:FindFirstChild("Footing-1"), Vector3.new(-5, 3.5, 9), 1)
look("pine.gate:approach", gate, Vector3.new(4, -6, 44))

-- V13 the hub crater's mitred rim and V12 the court's kerb and joint bands; P09 (BUILD_VERSION 43): the
-- outer corner, low, where the jog showed
local hub = world:FindFirstChild("Hub")
local crater = hub and hub:FindFirstChild("CoreCrater")
look("hub.crater:mitre", crater and crater:FindFirstChild("Rim1Mitre2"), Vector3.new(5, 4, 7))
local mitre = crater and crater:FindFirstChild("Rim1Mitre2") :: BasePart?
if crater and mitre then
	local out = mitre.Position - (crater :: Model):GetBoundingBox().Position
	out = Vector3.new(out.X, 0, out.Z).Unit
	views["hub.crater:corner"] =
		{ eye = mitre.Position + out * 6 + Vector3.new(0, 1.6, 0), target = mitre.Position, accept = mitre }
end
local ground = hub and hub:FindFirstChild("Ground")
look("hub.court:kerb", ground and ground:FindFirstChild("CourtKerb2"), Vector3.new(6, 4.5, 12))
look("hub.court:band", ground and ground:FindFirstChild("CourtBand2_2"), Vector3.new(8, 5, 10))

-- V33 the Amber flight from the open side, low: both stringers under the treads, the rail posts
view("amber.flight2:under", T, Vector3.new(4, 0.6, 8), Vector3.new(4, 1.5, -1))

-- V06 the Pine house's veranda corner: deck, sill and plinth on one plane (H: the house's pivot, door +Z)
local house = landmarkOf("pine") and (landmarkOf("pine") :: Instance):FindFirstChild("House") :: Model?
if house then
	view("pine.house:veranda", house.WorldPivot, Vector3.new(-14, 2.4, 12.5), Vector3.new(-9.2, 1, 7.5))
end

-- V16 a bush, V20 a ground patch low, V45 a drift (the Forge's), each the zone's first
local bush = firstProp("pine", "Bush")
look("pine.bush:eye", bush, Vector3.new(6, 2.5, 6))
look("forge.drift:eye", firstProp("forge", "Drift"), Vector3.new(7, 3.5, 7))
look("forge.drift:high", firstProp("forge", "Drift"), Vector3.new(12, 16, 12))
local patches = zoneOf("coral"):FindFirstChild("Ground")
patches = patches and patches:FindFirstChild("Patches")
look("coral.patch:low", patches and patches:FindFirstChild("Thaw3_1"), Vector3.new(9, 3.5, 9))

return ClearEye.run(views, VIEW)
