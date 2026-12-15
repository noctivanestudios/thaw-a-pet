--!nocheck
-- (Lune script, not Roblox code.) COR-02 (R12 rev 147): how many Core Ice lines one face holds under the
-- rev 115 layout rules (Logic/SeamLayout: no crossing, the gap, MIN_SEAM, Trace.SEAM_FILL) with the
-- lobby's layout metric (Config/Trace SEAM_METRIC.lobby) and IceLogic.layout's count override, for
-- n + 3 lines per layer (EventIceLogic.lines without the cap). A layer is "short" when a seam came out
-- under SeamLayout.need of its drawn length. From the repository root:
--
--   lune run tools/sim/core_ice_probe.luau [seeds]
--
-- Measured 2026-12-08 (24 seeds): up to 10 lines every layer fits; 11 has a short layer now and then;
-- 12 and more failed often. Dense event overrides now partition the face above 10.

local process = require("@lune/process")
local env = require("./lune_env")
local Random = env.Random
local Shared = env.game:GetService("ReplicatedStorage").Shared
local Trace = env.require(Shared.Config.Trace)
local IceLogic = env.require(Shared.Logic.IceLogic)
local SeamLayout = env.require(Shared.Logic.SeamLayout)
local CoreIceLogic = env.require(Shared.Logic.CoreIceLogic)

local SEEDS = tonumber(process.args[1] or "") or 24
local _ = Random -- lune_env installs Roblox's Random for the layout

print(string.format("Core Ice face %d x %d studs, lobby metric, %d seeds per count", CoreIceLogic.SIZE, CoreIceLogic.SIZE, SEEDS))
print("lines | short layers | short seams | worst fill | mean ms per layout")
for lines = 7, CoreIceLogic.LINES_SPEC_MAX do
	local badLayers, shortSeams, worst = 0, 0, math.huge
	local t0 = os.clock()
	for seed = 1, SEEDS do
		local counts = { lines, lines, lines }
		local lay = IceLogic.layout(CoreIceLogic.RARITY, seed * 7919 + lines, CoreIceLogic.CLASS, CoreIceLogic.LOBBY, counts)
		for _, layer in lay do
			local bad = false
			if #layer ~= lines then
				bad = true
			end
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
