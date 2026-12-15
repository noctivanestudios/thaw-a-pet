--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Studio-like layouts offline (secrets-polish 2026-12-10): Studio's Random is not the offline xorshift, so
-- the decor, the landmarks' random pieces, the clearings and even each zone's landmark side come out
-- differently there. This builds the areas again under other Randoms (each seed mixed with a salt; salt 0
-- is the plain offline build) and reports, per salt and area, what Studio would show: secret props that
-- had to search for room (`[secrets] ... searching round it` / `no room`), decor cleared for them, the
-- LogicLint hidden findings and the approach-corridor findings (rule blocked), and PlacementLint
-- failures. From the repository root:
--
--   lune run tools/sim/secrets_sweep.luau                         every secret area, salts 0-7
--   lune run tools/sim/secrets_sweep.luau --areas polar --salts 16
--   lune run tools/sim/secrets_sweep.luau --areas birch,grotto --from 3 --salts 2

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")
require("./world_env").install(env)

local areas = { "hub", "birch", "amber", "coral", "pine", "grotto", "polar", "sanctum" }
local from, salts = 0, 8
do
	local i = 1
	while i <= #process.args do
		local a = process.args[i]
		if a == "--areas" then
			areas = string.split(process.args[i + 1], ",")
			i += 1
		elseif a == "--salts" then
			salts = tonumber(process.args[i + 1])
			i += 1
		elseif a == "--from" then
			from = tonumber(process.args[i + 1])
			i += 1
		end
		i += 1
	end
end

-- Random.new(seed) on a seed mixed with the current salt (a multiplicative hash, so nearby seeds do not
-- give nearby xorshift streams)
local Base = env.Random
local salt = 0
env.globals.Random = {
	new = function(seed: number?)
		if salt == 0 or seed == nil then
			return Base.new(seed)
		end
		local s = (math.floor(seed) * 2654435761 + salt * 40503 + 977) % 4294967296
		return Base.new(s)
	end,
}
local notes: { string } = {}
env.globals.warn = function(...)
	local line = table.concat(table.pack(...), " ")
	if string.find(line, "[secrets]", 1, true) then
		table.insert(notes, line)
	end
end

local WB = env.game:GetService("ServerStorage").WorldBuilders
local G = env.globals
local Kit = env.require(WB.Kit)
local Biome = env.require(WB.Biome)
local Hub = env.require(WB.Hub)
local Materials = env.require(WB.Materials)
local LogicLint = env.require(WB.LogicLint)
local PlacementLint = env.require(WB.PlacementLint)
local Biomes = env.require(env.game:GetService("ReplicatedStorage").Shared.Config.Biomes)

local totals = { moved = 0, hiddenErr = 0, hiddenWarn = 0, corridor = 0, placement = 0 }
for k = from, from + salts - 1 do
	salt = k
	for _, id in areas do
		table.clear(notes)
		local root = G.Instance.new("Model")
		root.Name = "World"
		Kit.square = true
		local area
		if id == "hub" then
			area = Hub.build(root)
			Materials.apply(area, "hub")
		else
			area = Biome.build(Kit.folder(root, "Biomes"), id)
			Materials.apply(area, id)
		end
		local anchors = root:FindFirstChild("SecretAnchors")
		local cleared = if anchors then anchors:GetAttribute(`Cleared_{id}`) or 0 else 0
		local findings, waived = LogicLint.check(root, { rules = { hidden = true, blocked = true } })
		local lines = {}
		for _, n in notes do
			table.insert(lines, "  " .. n)
			totals.moved += 1
		end
		for _, f in findings do
			local corridor = f.rule == "blocked" and string.find(f.message, "approach corridor", 1, true) ~= nil
			if f.rule == "hidden" or corridor then
				table.insert(lines, `  [{f.severity}] {f.rule} {f.path}: {f.message}`)
				if f.rule == "hidden" then
					if f.severity == "error" then
						totals.hiddenErr += 1
					else
						totals.hiddenWarn += 1
					end
				elseif f.severity == "error" then
					totals.corridor += 1
				end
			end
		end
		local centre = if id == "hub" then roblox.Vector3.zero else Biomes.get(id).origin
		local placement = PlacementLint.check(area, { center = centre })
		if #placement.fails > 0 then
			totals.placement += #placement.fails
			table.insert(lines, "  " .. PlacementLint.format(placement, 4))
		end
		local side = area:GetAttribute("LandmarkSide")
		print(
			string.format(
				"salt %d %-8s side %s cleared %d  %d note(s)%s",
				k,
				id,
				tostring(side or "-"),
				cleared,
				#lines,
				if #waived > 0 then string.format(" (%d waived)", #waived) else ""
			)
		)
		for _, l in lines do
			print(l)
		end
	end
end
print(
	string.format(
		"TOTAL moved %d, hidden errors %d, hidden warnings %d, corridor errors %d, placement fails %d",
		totals.moved,
		totals.hiddenErr,
		totals.hiddenWarn,
		totals.corridor,
		totals.placement
	)
)
