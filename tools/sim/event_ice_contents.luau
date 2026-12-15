--!strict
-- Offline geometry and ownership probe. Run from the repo root with
-- lune run tools/sim/event_ice_contents.luau
local env = require("./lune_env")
local dom = require("./world_env")
local rb = require("@lune/roblox")
dom.install(env)
local contents = env.require({ _file = "src/client/Effects/EventIceContents.luau" })
local V, C = rb.Vector3, rb.CFrame
local block = dom.Instance.new("Part")
block.CFrame = C.new(45, 12, -76) * C.Angles(0, 0.61, 0)
for kind, side in { core = 11, great = 16, normal = 4 } do
	local visual = dom.Instance.new("Model")
	block.Size = V.one * side
	block:SetAttribute("Kind", kind)
	local count = contents.build(visual, block)
	if kind == "normal" then
		assert(count == 0 and #visual:GetChildren() == 0)
		continue
	end
	local model = assert(visual:FindFirstChild(if kind == "core" then "HeatReactor" else "RadiantBlossom"))
	assert(#model:GetChildren() == count and count > 0 and count <= 16)
	local extent = V.zero
	for _, p in model:GetChildren() do
		assert(p:IsA("BasePart") and p.Anchored and not (p.CanCollide or p.CanTouch or p.CanQuery or p.CastShadow))
		local cf = block.CFrame:ToObjectSpace(p.CFrame)
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					local point = cf * (V.new(x, y, z) * p.Size)
					extent = extent:Max(V.new(math.abs(point.X), math.abs(point.Y), math.abs(point.Z)))
				end
			end
		end
	end
	assert(math.max(extent.X, extent.Y, extent.Z) <= side * 0.43, "intersects shell")
	assert(math.min(extent.X, extent.Y, extent.Z) >= side * 0.24, "too small")
	visual:Destroy()
	assert(model.Parent == nil)
	print(kind, count, extent / side)
end
