--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Northern lights numbers for tuning (Config/AuroraData, Logic/AuroraLogic): lines and their lengths,
-- pillars and beams with every effect and with Low effects, and pillars per compass octant and distance
-- ring (near < 900 studs, middle < 1700, far). With `--json <path>` it also writes the layout (pillars and
-- clouds) for the offline preview (tools/aurora_preview.py). From the repository root:
--
--   lune run tools/sim/aurora_stats.luau [--json build/aurora_layout.json]

local env = require("./lune_env")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Shared = env.game:GetService("ReplicatedStorage").Shared
local AuroraData = env.require(Shared.Config.AuroraData)
local AuroraLogic = env.require(Shared.Logic.AuroraLogic)
local SkyData = env.require(Shared.Config.SkyData)
local SkyLogic = env.require(Shared.Logic.SkyLogic)

local lens = {}
for _, l in AuroraLogic.lines() do
	table.insert(lens, #l.cells)
end
print(`lines: {#lens} ({table.concat(lens, " ")})`)
for _, low in { false, true } do
	local n, grid = 0, {}
	for _, p in AuroraLogic.pillars() do
		if AuroraLogic.drawn(p, low) then
			n += 1
			local o, ring = AuroraLogic.bin(p.base)
			grid[o] = grid[o] or { 0, 0, 0 }
			grid[o][ring] += 1
		end
	end
	print(`{if low then "LOW" else "FULL"}: {n} pillars, {AuroraLogic.beamCount(low)} beams`)
	local rows = {}
	for o = 1, 8 do
		local g = grid[o] or { 0, 0, 0 }
		table.insert(rows, `{g[1]}/{g[2]}/{g[3]}`)
	end
	print(`  octants N..NW near/mid/far: {table.concat(rows, "  ")}`)
end

local args = process.args
if args[1] == "--json" and args[2] then
	local pillars = {}
	for _, p in AuroraLogic.pillars() do
		table.insert(pillars, {
			x = p.base.X,
			y = p.base.Y,
			z = p.base.Z,
			h = p.height,
			line = p.line,
			fx = p.faceX,
			fz = p.faceZ,
			bottom = p.bottom,
			period = p.period,
			phase = p.phase,
		})
	end
	local clouds = {}
	for _, c in SkyLogic.clouds() do
		local blocks = {}
		-- the sections as boxes (rounded corners as squares)
		local S = c.section
		local wx, wz = 0, 0
		for _, cc in c.cells do
			wx, wz = math.max(wx, cc[1] + 1), math.max(wz, cc[2] + 1)
		end
		for _, cc in c.cells do
			local x = c.pos.X + (cc[1] + 0.5 - wx / 2) * S
			local z = c.pos.Z + (cc[2] + 0.5 - wz / 2) * S
			table.insert(blocks, { x = x, y = c.pos.Y + SkyData.THICK / 2, z = z, sx = S, sy = SkyData.THICK, sz = S })
		end
		table.insert(clouds, { blocks = blocks, rank = c.rank, layer = c.layer, size = c.size })
	end
	fs.writeFile(
		args[2],
		serde.encode("json", {
			cell = AuroraData.CELL,
			lowLines = AuroraData.LOW_LINES,
			exposure = AuroraData.EXPOSURE,
			flicker = AuroraData.FLICKER,
			alpha = AuroraData.ALPHA,
			bottomFaceAlpha = AuroraData.BOTTOM_FACE_ALPHA,
			lowSet = (function()
				local out = {}
				for _, p in AuroraLogic.pillars() do
					if AuroraLogic.drawn(p, true) then
						out[tostring(p.line)] = true
					end
				end
				return out
			end)(),
			colors = (function()
				local out = {}
				for _, k in AuroraData.COLORS do
					table.insert(out, { t = k.t, hex = k.color:ToHex() })
				end
				return out
			end)(),
			pillars = pillars,
			clouds = clouds,
			cloudNight = SkyData.NIGHT:ToHex(),
		})
	)
	print(`wrote {args[2]}`)
end
