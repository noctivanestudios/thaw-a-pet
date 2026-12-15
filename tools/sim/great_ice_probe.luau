--!nocheck
-- (Lune script, not Roblox code.) SCAR-06 (R47 rev 147): how many Great Ice lines one face holds under the
-- rev 115 layout rules (Logic/SeamLayout: no crossing, the gap, MIN_SEAM, Trace.SEAM_FILL) with a layout
-- metric (Config/Trace SEAM_METRIC of the biome id passed) and IceLogic.layout's count override, for
-- n + 4 lines per layer (EventIceLogic.lines without the cap). A layer is "short" when it came out with
-- fewer lines than asked or a seam came out under SeamLayout.need. The block is a cube, so both side
-- faces have the scale (1, 1). From the repository root:
--
--   lune run tools/sim/great_ice_probe.luau [seeds] [biome ...]
--   lune run tools/sim/great_ice_probe.luau --lengths [seeds]
--   lune run tools/sim/great_ice_probe.luau --samples [--check]
--
-- Default biomes: the Great Ice's layout biome (Config/GreatIce.LAYOUT_BIOME) and "sanctum" for
-- comparison. Measured numbers: docs/notes/RADIANT-SCAR-147.md "SCAR-06 as built".
--
-- `--lengths` (spec rev 156, the Great Ice at the reference pace): how unequal the built block's lines
-- are, for the line-level event model in tools/sim/great_ice_sim.mjs (a line's work is its length's
-- share of the block's). For every built count (Config/GreatIce.STRENGTH lo..hi) it prints each line's
-- length over its layer's mean (quantiles and the coefficient of variation) and each layer's total over
-- the block's mean layer.

local process = require("@lune/process")
local env = require("./lune_env")
local Random = env.Random
local Shared = env.game:GetService("ReplicatedStorage").Shared
local Trace = env.require(Shared.Config.Trace)
local GreatIce = env.require(Shared.Config.GreatIce)
local IceLogic = env.require(Shared.Logic.IceLogic)
local SeamLayout = env.require(Shared.Logic.SeamLayout)

-- Store whole cubes so the model retains long final lines and unequal layers, including
-- the dependencies between them. Integers in millionths of face width. No Studio needed.
if process.args[1] == "--samples" then
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local core = env.require(Shared.Logic.CoreIceLogic)
	local path = "tools/sim/event_lines.json"
	local rows = {}
	for _, cfg in { core, GreatIce } do
		local key = if cfg == core then "core" else "great"
		local n = cfg.STRENGTH.lo
		local samples = {}
		for seed = 1, 128 do
			local cube = {}
			local layout = IceLogic.layout(cfg.RARITY, seed * 7919 + n, cfg.CLASS, cfg.LOBBY or cfg.LAYOUT_BIOME, { n, n, n })
			assert(#layout == cfg.STRENGTH.layers)
			for _, layer in layout do
				assert(#layer == n, "missing event line")
				for _, seam in layer do
					table.insert(cube, math.round(seam.length * 1e6))
				end
			end
			table.insert(samples, serde.encode("json", cube))
		end
		table.insert(rows, '"' .. key .. '":[\n' .. table.concat(samples, ",\n") .. "\n]")
	end
	local body = "{\n" .. table.concat(rows, ",\n") .. "\n}\n"
	if process.args[2] == "--check" then
		assert(fs.readFile(path):gsub("\r\n", "\n") == body, "stale sampled lengths, rerun --samples")
	else
		fs.writeFile(path, body)
	end
	print("128 seeded whole cubes per event verified")
	process.exit(0)
end

if process.args[1] == "--lengths" then
	local seeds = tonumber(process.args[2] or "") or 24
	local s = GreatIce.STRENGTH
	local function q(list, p)
		table.sort(list)
		return list[math.max(1, math.min(#list, math.floor(p * (#list - 1)) + 1))]
	end
	print(
		string.format(
			"Great Ice line lengths, biome %s, %d seeds per count (line / its layer's mean; layer / the block's mean layer)",
			GreatIce.LAYOUT_BIOME,
			seeds
		)
	)
	print("lines | line min / p10 / p25 / p50 / p75 / p90 / max | line CV | layer min / max")
	for lines = s.lo, s.hi do
		local rel, layerRel = {}, {}
		local sum, sum2 = 0, 0
		for seed = 1, seeds do
			local lay = IceLogic.layout(
				GreatIce.RARITY,
				seed * 7919 + lines,
				GreatIce.CLASS,
				GreatIce.LAYOUT_BIOME,
				{ lines, lines, lines }
			)
			local totals, all = {}, 0
			for li, layer in lay do
				local tot = 0
				for _, seam in layer do
					tot += seam.length
				end
				totals[li] = tot
				all += tot
				local mean = tot / math.max(1, #layer)
				for _, seam in layer do
					local r = seam.length / mean
					table.insert(rel, r)
					sum += r
					sum2 += r * r
				end
			end
			for _, tot in totals do
				table.insert(layerRel, tot / (all / #totals))
			end
		end
		local m = sum / #rel
		local cv = math.sqrt(math.max(0, sum2 / #rel - m * m)) / m
		print(
			string.format(
				"%5d | %.2f / %.2f / %.2f / %.2f / %.2f / %.2f / %.2f | %.2f | %.2f / %.2f",
				lines,
				q(rel, 0),
				q(rel, 0.1),
				q(rel, 0.25),
				q(rel, 0.5),
				q(rel, 0.75),
				q(rel, 0.9),
				q(rel, 1),
				cv,
				q(layerRel, 0),
				q(layerRel, 1)
			)
		)
	end
	process.exit(0)
end

local SEEDS = tonumber(process.args[1] or "") or 24
local biomes = {}
for i = 2, #process.args do
	table.insert(biomes, process.args[i])
end
if #biomes == 0 then
	biomes = { GreatIce.LAYOUT_BIOME, "sanctum" }
end
local _ = Random -- lune_env installs Roblox's Random for the layout

for _, biome in biomes do
	local k = Trace.SEAM_METRIC[biome] or Trace.SEAM_METRIC.default
	print(
		string.format("Great Ice layout, biome %s (metric %.2f x %.2f), %d seeds per count", biome, k[1], k[2], SEEDS)
	)
	print("lines | short layers | short seams | worst fill | mean ms per layout")
	for lines = 7, 14 do
		local badLayers, shortSeams, worst = 0, 0, math.huge
		local t0 = os.clock()
		for seed = 1, SEEDS do
			local counts = { lines, lines, lines }
			local lay = IceLogic.layout(GreatIce.RARITY, seed * 7919 + lines, GreatIce.CLASS, biome, counts)
			for _, layer in lay do
				local bad = #layer ~= lines
				for _, seam in layer do
					local need = SeamLayout.need(Trace.MIN_SEAM)
					worst = math.min(worst, seam.length / Trace.MIN_SEAM)
					if seam.length < need then
						shortSeams += 1
						bad = true
					end
				end
				if bad then
					badLayers += 1
				end
			end
		end
		print(
			string.format(
				"%5d | %5d of %d | %5d of %d | %.2f | %.1f",
				lines,
				badLayers,
				SEEDS * 3,
				shortSeams,
				SEEDS * 3 * lines,
				worst,
				1000 * (os.clock() - t0) / SEEDS
			)
		)
	end
	print("")
end
