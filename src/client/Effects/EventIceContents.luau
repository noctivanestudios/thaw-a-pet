--!strict
-- Event rewards roll separately for each contributor. Enclose the source of the
-- event instead of implying a particular species, rarity or guaranteed payout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared.Theme)
local Variants = require(Shared.Config.Variants)

local EventIceContents = {}
local V = Vector3.new
local C = CFrame.new
local turn = CFrame.Angles
local glow = Enum.Material.Neon
type Add = (string, Vector3, CFrame, Color3, Enum.Material?, Enum.PartType?) -> ()

-- A compact Heat Tower: its three copper windings, dark iron and amber furnace.
local function reactor(add: Add)
	local iron = Color3.fromHex("#3A3D45")
	local copper = Color3.fromHex("#B8743A")
	local hot = Theme.world.heatCore
	local function band(name: string, y: number, diameter: number, height: number, color: Color3, lit: boolean)
		add(
			name,
			V(height, diameter, diameter),
			C(0, y, 0) * turn(0, 0, math.pi / 2),
			color,
			if lit then glow else Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	local shaft = turn(0, math.rad(24), 0)
	add("Furnace", V(2.8, 5.2, 2.8), shaft, hot, glow)
	for k, y in { -1.65, 0, 1.65 } do
		band(`Coil{k}`, y, 5, 0.82, copper, false)
		band(`CoilGlow{k}`, y, 5.12, 0.34, Theme.GLOW.coinsGlow, true)
	end
	for _, sign in { -1, 1 } do
		band("IronCap", sign * 2.4, 4.2, 0.54, iron, false)
		band("Terminal", sign * 2.84, 2.7, 0.38, copper, false)
		band("Ember", sign * 3.16, 1.6, 0.3, hot, true)
	end
end

-- The Heartwood's pearl bud opens over broad, plum-coloured petals. Each
-- petal is a tilted diamond with a smaller amber face sunk into the outside.
-- Dark rims keep the individual petals legible under the warm court light.
local function blossom(add: Add)
	local pearl = Variants.byId.radiant.highlight or Theme.ICE_WHITE
	local plum = Color3.fromHex("#391533")
	local berry = Color3.fromHex("#701638")
	local amber = Color3.fromHex("#FF762A")
	local leaf = Color3.fromHex("#12343A")
	local stem = turn(0, math.rad(33), 0)
	add("Stem", V(0.79, 2.8, 0.79), stem * C(0, -2.2, 0), leaf)
	for _, yaw in { 38, 197 } do
		local branch = turn(0, math.rad(yaw), 0) * C(0, -2.17, 1.19)
		add("Leaf", V(1.48, 0.64, 2.8), branch * turn(math.rad(-29), 0, 0), leaf)
	end
	local bud = C(0, 1.49, 0) * turn(0, math.rad(29), 0)
	add("Bud", V(1.93, 2.85, 1.93), bud, pearl, glow)
	add("Heart", V(2.46, 1.67, 2.46), bud * C(0, -0.19, 0), Theme.GLOW.coinsGlow, glow)
	add("Crown", V(1.14, 0.64, 1.14), bud * C(0, 1.69, 0), amber, glow)
	for i, yaw in { 21, 91, 167, 233, 305 } do
		local open = if i % 2 == 0 then 53 else 42
		local axis = turn(0, math.rad(yaw), 0) * C(0, -1.42, 0.03) * turn(math.rad(open), 0, 0)
		local diamond = axis * C(0, 2.05, 0) * turn(0, 0, math.pi / 4)
		add("Petal", V(3.14, 3.14, 0.86), diamond, if open == 53 then plum else berry)
		add("Inlay", V(1.89, 1.89, 0.23), diamond * C(0.23, 0.23, 0.5), amber, glow)
	end
end
-- Local ten-unit design space. IceController owns the model, its part budget
-- and its destruction on crack, despawn or stream-out. No independent tick.
function EventIceContents.build(visual: Model, block: BasePart): number
	local kind = block:GetAttribute("Kind")
	if kind ~= "core" and kind ~= "great" then
		return 0
	end
	local size = block.Size
	local scale = math.min(size.X, size.Y, size.Z) / 10
	local contents = Instance.new("Model")
	contents.Name = if kind == "core" then "HeatReactor" else "RadiantBlossom"
	local count = 0
	local function add(
		name: string,
		dims: Vector3,
		pose: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Shape = shape or Enum.PartType.Block
		p.Material = material or Enum.Material.SmoothPlastic
		p.Size = dims * scale
		p.Color = color
		p.CFrame = block.CFrame * (C(pose.Position * scale) * pose.Rotation)
		p.Parent = contents
		count += 1
	end
	if kind == "core" then
		reactor(add)
	else
		blossom(add)
	end
	contents.Parent = visual
	return count
end

return EventIceContents
