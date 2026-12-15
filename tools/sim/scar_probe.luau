--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Spec rev 153: builds the Radiant Scar offline (world_env.luau) and reports the crater's pit: the
-- landmark's parts per piece (the SCAR-02-AC3 budget), the ground cut (Landmarks.groundCut) and the
-- base pieces round it, the pool's hazard boxes and what lies on the ground over the cut. From the
-- repository root:
--
--   lune run tools/sim/scar_probe.luau [--old <dir>]
local env = require("./lune_env")
require("./world_env").install(env)
local fs = require("@lune/fs")
local process = require("@lune/process")
for i, a in process.args do
	if a == "--old" then
		local dir = process.args[i + 1]
		for _, f in fs.readDir(dir) do
			env.overrides[`world/{f}`] = `{dir}/{f}`
		end
	end
end
local WB = env.game:GetService("ServerStorage").WorldBuilders
local Biome = env.require(WB.Biome)
local Landmarks = env.require(WB.Landmarks)
local Bounds = env.require(WB.Bounds)
local root = env.globals.Instance.new("Model")
root.Name = "World"
local biomes = env.globals.Instance.new("Folder")
biomes.Name = "Biomes"
biomes.Parent = root
local area = Biome.build(biomes, "sanctum")

local function parts(r)
	local n = 0
	for _, d in r:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end
local lm = area.Landmark
print(`landmark parts {parts(lm)} (budget 313)`)
local rows = {}
for _, c in lm:GetChildren() do
	table.insert(rows, { c.Name, parts(c) })
	if c.Name == "Crater" then
		for _, g in c:GetChildren() do
			table.insert(rows, { `  Crater.{g.Name}`, parts(g) })
		end
	end
end
table.sort(rows, function(a, b)
	return a[2] > b[2]
end)
local seen = {}
for _, r in rows do
	if r[2] > 0 then
		local key = r[1]
		seen[key] = (seen[key] or 0) + 1
		if seen[key] == 1 then
			print(string.format("  %-24s %4d", r[1], r[2]))
		end
	end
end
local cuts = Landmarks.groundCut and Landmarks.groundCut("sanctum") or {}
print(`ground cut: {#cuts} rectangles`)
for _, c in cuts do
	print(string.format("  x %.0f..%.0f  z %.0f..%.0f", c.x0, c.x1, c.z0, c.z1))
end
local bases = 0
for _, d in area.Ground:GetChildren() do
	if d.Name == "Base" then
		bases += 1
	end
end
print(`ground: {bases} base pieces`)
-- anything (outside the landmark and the ground's base) lying near ground level over a cut
local over = 0
for _, d in area:GetDescendants() do
	if d:IsA("BasePart") and not d:IsDescendantOf(lm) and d.Name ~= "Base" and d.Name ~= "Outer" then
		local lo, hi = Bounds.aabb(d)
		if lo.Y < 1.5 then
			for _, c in cuts do
				if lo.X < c.x1 - 0.5 and hi.X > c.x0 + 0.5 and lo.Z < c.z1 - 0.5 and hi.Z > c.z0 + 0.5 then
					over += 1
					if over <= 10 then
						print(`  over the cut: {d:GetFullName()}`)
					end
					break
				end
			end
		end
	end
end
print(`parts over the cut: {over}`)
local hz = 0
for _, d in lm:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("Hazard") then
		hz += 1
	end
end
print(`hazard boxes: {hz}`)
local column = lm.LightColumn.Column
local foot = column:FindFirstChild("Foot")
print(`column centre y {column.Position.Y}, size {column.Size}, foot local {foot.Position}, foot world y {column.CFrame:PointToWorldSpace(foot.Position).Y}, right {column.CFrame.RightVector}`)
