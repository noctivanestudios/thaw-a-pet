--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Builds the whole world offline (world_env.luau: an instance tree without the engine) and reports
-- PlacementLint per area: failures by check, props on walkways, path furniture and drifts. The offline
-- Random is not Roblox's, so the layout differs from Studio's; the rules and shapes are the same. From
-- the repository root:
--
--   lune run tools/sim/world_probe.luau                 the builders in world/
--   lune run tools/sim/world_probe.luau --old <dir>     world/<file> replaced by <dir>/<file> for every
--                                                       file in <dir> (an older version of the
--                                                       builders, e.g. from `git show`); walkways are
--                                                       then found by name when no part carries the
--                                                       Walkway attribute
--   lune run tools/sim/world_probe.luau --list path     also print every finding of that check

local fs = require("@lune/fs")
local process = require("@lune/process")
local env = require("./lune_env")
require("./world_env").install(env)

local oldDir, listCheck
do
	local i = 1
	while i <= #process.args do
		local a = process.args[i]
		if a == "--old" then
			oldDir = process.args[i + 1]
			i += 1
		elseif a == "--list" then
			listCheck = process.args[i + 1]
			i += 1
		end
		i += 1
	end
end
if oldDir then
	for _, f in fs.readDir(oldDir) do
		env.overrides[`world/{f}`] = `{oldDir}/{f}`
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local World = env.require(WB.World)
local PlacementLint = env.require(WB.PlacementLint)

local t0 = os.clock()
local root = World.buildDetached()
print(string.format("built in %.1f s", os.clock() - t0))

-- walkways by name, for builds from before the Walkway attribute (2026-12-04)
local HUB_WALKS = {
	TowerPlaza = true,
	TowerPlaza2 = true,
	TowerInner = true,
	MainWalk = true,
	CoreCourt = true,
	GateApron = true,
}
local tagged = 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("Walkway") ~= nil then
		tagged += 1
	end
end
if tagged == 0 then
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local parent = d.Parent
			local byName = HUB_WALKS[d.Name]
				or string.match(d.Name, "^Cross") ~= nil
				or string.match(d.Name, "^Walk%-?1$") ~= nil
			local inPath = parent and parent.Name == "Path"
			local gateFloor = d.Name == "Floor" and parent and (parent.Name == "ExitGate" or parent.Name == "ZoneGate")
			if byName or inPath or gateFloor then
				d:SetAttribute("Walkway", true)
				tagged += 1
			end
		end
	end
	print(`walkways tagged by name: {tagged}`)
end

local areas = {}
local hub = root:FindFirstChild("Hub")
if hub then
	table.insert(areas, hub)
end
for _, b in root.Biomes:GetChildren() do
	table.insert(areas, b)
end

local totals = {}
local parts, drifts, driftParts = 0, 0, 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	elseif d:IsA("Model") and d:GetAttribute("PropKind") == "Drift" then
		drifts += 1
		for _, q in d:GetDescendants() do
			if q:IsA("BasePart") then
				driftParts += 1
			end
		end
	end
end
print(string.format("parts %d  drifts %d (%d parts)", parts, drifts, driftParts))
print("area        decor  lamps benches  tidy moved/removed  fails by check")
local lint = World.lint(root) -- the same options as the build's lint (area centres)
for _, area in areas do
	local result = lint[if area.Name == "Hub" then "hub" else area:GetAttribute("Biome")]
	local decor, lamps, benches = 0, 0, 0
	for _, e in PlacementLint.collect(area) do
		if e.decor then
			decor += 1
			if e.kind == "Lamp" then
				lamps += 1
			elseif e.kind == "Bench" then
				benches += 1
			end
		end
	end
	local byCheck = {}
	for _, f in result.fails do
		byCheck[f.check] = (byCheck[f.check] or 0) + 1
		totals[f.check] = (totals[f.check] or 0) + 1
		if listCheck == f.check then
			print(`    [{area.Name}] {f.check} {f.kind}: {f.detail} ({table.concat(f.members, ",")})`)
		end
	end
	local keys = {}
	for k in byCheck do
		table.insert(keys, k)
	end
	table.sort(keys)
	local s = {}
	for _, k in keys do
		table.insert(s, `{k}={byCheck[k]}`)
	end
	local tidy = `{area:GetAttribute("TidyMoved") or "-"}/{area:GetAttribute("TidyRemoved") or "-"}`
	print(string.format("%-12s %5d %6d %7d  %18s  %s", area.Name, decor, lamps, benches, tidy, table.concat(s, " ")))
end
local keys = {}
for k in totals do
	table.insert(keys, k)
end
table.sort(keys)
local s = {}
for _, k in keys do
	table.insert(s, `{k}={totals[k]}`)
end
print(`total fails: {if #s > 0 then table.concat(s, " ") else "none"}`)
