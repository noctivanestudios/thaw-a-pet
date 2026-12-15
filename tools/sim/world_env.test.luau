--!strict
-- Offline DOM controls. Run with lune run tools/sim/world_env.test.luau.
local roblox = (require :: any)("@lune/roblox")
local env = (require :: any)("./lune_env")
local dom = (require :: any)("./world_env")
dom.install(env)
local g = env.globals
local ws = env.game:GetService("Workspace")
assert(g.workspace == ws, "workspace alias must use the service's ray index")
for _, class in { "PointLight", "SpotLight", "SurfaceLight" } do
	local light = g.Instance.new(class)
	assert(light:IsA(class) and light:IsA("Light") and light:IsA("Instance"), class)
	light:Destroy()
end

local vec = roblox.Vector3.new
local cf = roblox.CFrame
local shape = roblox.Enum.PartType
local p = g.Instance.new("Part", ws)
assert(not p:IsA("Light"), "light ancestry must not apply to other classes")
local cases = 0
local function check(o: any, d: any, point: any?, normal: any?)
	local frame = p.CFrame
	local result = ws:Raycast(frame:PointToWorldSpace(o), frame:VectorToWorldSpace(d))
	cases += 1
	local label = `ray {cases} ({p.Shape})`
	if not point then
		assert(not result, `{label} should miss`)
		return
	end
	assert(result and result.Instance == p, `{label} missed`)
	assert((result.Position - frame:PointToWorldSpace(point)).Magnitude < 1e-4, `{label} position`)
	assert(math.abs(result.Distance - (point - o).Magnitude) < 1e-4, `{label} distance`)
	assert((result.Normal - frame:VectorToWorldSpace(normal)).Magnitude < 1e-4, `{label} normal`)
end

for _, frame in { cf.new(), cf.new(-18, 12, 32) * cf.Angles(0.3, 0.4, 0.7) } do
	p.CFrame = frame
	p.Size = vec(4, 2, 2)
	p.Shape = shape.Cylinder
	check(vec(3, 0.8, 0.8), vec(-6, 0, 0)) -- box corner, outside the cap
	check(vec(3, 0.4, 0.4), vec(-6, 0, 0), vec(2, 0.4, 0.4), vec(1, 0, 0))
	check(vec(-4, 2, 0), vec(4, -3, 0), vec(-2, 0.5, 0), vec(-1, 0, 0))
	check(vec(1, 2, 0.6), vec(0, -4, 0), vec(1, 0.8, 0.6), vec(0, 0.8, 0.6))
	check(vec(0, 0.9, 0.6), vec(0, -1, 0), vec(0, 0.8, 0.6), vec(0, 0.8, 0.6)) -- inside box
	check(vec(3, 2, 0), vec(0, -4, 0)) -- outside axial extent
	check(vec(1, 0, 0), vec(2, 0, 0)) -- starts inside
	check(vec(0, 2, 0), vec(0, -0.5, 0)) -- segment too short
	p.Size = vec(2, 2, 2)
	p.Shape = shape.Ball
	check(vec(3, 0.8, 0.8), vec(-6, 0, 0))
	check(vec(3, 0, 0.6), vec(-6, 0, 0), vec(0.8, 0, 0.6), vec(0.8, 0, 0.6))
	check(vec(0, 0, 0), vec(2, 0, 0))
	check(vec(2, 0, 0), vec(2, 0, 0))
	p.Shape = shape.Block
	check(vec(3, 0.8, 0.8), vec(-6, 0, 0), vec(1, 0.8, 0.8), vec(1, 0, 0))
end
p:Destroy()
print(`PASS: workspace, three Light classes, {cases} primitive raycasts`)
