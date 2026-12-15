--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Builds the world offline (world_env.luau: an instance tree without the engine) and runs
-- world/LogicLint.luau on it: the semantic findings per rule and zone. The offline Random is not
-- Roblox's, so decor placed at random lands elsewhere than in Studio; landmarks, secrets' rules and
-- structure are the same. From the repository root:
--
--   lune run tools/sim/logic_lint.luau                     the whole world (about a minute)
--   lune run tools/sim/logic_lint.luau --zones forge,amber only these biomes (faster; no hub)
--   lune run tools/sim/logic_lint.luau --rules orphan,hidden
--   lune run tools/sim/logic_lint.luau --md                 a markdown findings table
--   lune run tools/sim/logic_lint.luau --limit 400          findings listed (default 200)

local process = require("@lune/process")
local env = require("./lune_env")
require("./world_env").install(env)

local zones, rules, md, limit = nil, nil, false, 200
do
	local i = 1
	while i <= #process.args do
		local a = process.args[i]
		if a == "--zones" then
			zones = string.split(process.args[i + 1], ",")
			i += 1
		elseif a == "--rules" then
			rules = {}
			for _, r in string.split(process.args[i + 1], ",") do
				rules[r] = true
			end
			i += 1
		elseif a == "--md" then
			md = true
		elseif a == "--limit" then
			limit = tonumber(process.args[i + 1])
			i += 1
		end
		i += 1
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local LogicLint = env.require(WB.LogicLint)

local t0 = os.clock()
local root
if zones then
	local Kit = env.require(WB.Kit)
	local Biome = env.require(WB.Biome)
	local Materials = env.require(WB.Materials)
	root = env.globals.Instance.new("Model")
	root.Name = "World"
	local folder = Kit.folder(root, "Biomes")
	for _, id in zones do
		Materials.apply(Biome.build(folder, id), id)
	end
else
	local World = env.require(WB.World)
	root = World.buildDetached()
end
local t1 = os.clock()
local findings, waived = LogicLint.check(root, { rules = rules })
local t2 = os.clock()
print(string.format("built in %.1f s, linted in %.1f s", t1 - t0, t2 - t1))

-- counts per rule x zone
local counts = LogicLint.counts(findings)
local zoneSet, zoneList = {}, {}
for _, f in findings do
	if not zoneSet[f.zone] then
		zoneSet[f.zone] = true
		table.insert(zoneList, f.zone)
	end
end
table.sort(zoneList)
local header = { "rule" }
for _, z in zoneList do
	table.insert(header, z)
end
table.insert(header, "total")
print(table.concat(header, "\t"))
for _, r in LogicLint.RULES do
	local row = { r }
	local te, tw = 0, 0
	for _, z in zoneList do
		local c = counts[r] and counts[r][z]
		if c then
			table.insert(row, `{c.error}e/{c.warn}w`)
			te += c.error
			tw += c.warn
		else
			table.insert(row, "-")
		end
	end
	table.insert(row, `{te}e/{tw}w`)
	print(table.concat(row, "\t"))
end

local function pos(v)
	return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end
if md then
	print("| # | Sev | Rule | Zone | Object | Position | Why |")
	print("|---|---|---|---|---|---|---|")
	for i, f in findings do
		if i > limit then
			break
		end
		local msg = string.gsub(f.message, "|", "/")
		print(`| {i} | {f.severity} | {f.rule} | {f.zone} | {f.path} | {pos(f.position)} | {msg} |`)
	end
else
	print(LogicLint.format(findings, limit))
end
if #waived > 0 then
	print(`waived by LogicOk: {#waived}`)
	for _, f in waived do
		print(`  [{f.severity}] {f.rule} {f.zone} {f.path}: {f.message} (LogicOk: {f.waived})`)
	end
end

-- what the rules found to check (coverage): niches, mouths, flights, ladders, track ends, doors, secrets
if table.find(process.args, "--survey") then
	local survey = LogicLint.survey(root)
	local zonesSorted = {}
	for z in survey do
		table.insert(zonesSorted, z)
	end
	table.sort(zonesSorted)
	for _, z in zonesSorted do
		for _, k in { "niches", "mouths", "flights", "ladders", "trackEnds", "dwellings", "doors", "secrets" } do
			local l = survey[z][k]
			if #l > 0 then
				print(`{z} {k} ({#l}): {table.concat(l, "; ")}`)
			end
		end
	end
end
