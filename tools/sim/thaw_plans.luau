--!strict
-- Lune comparison of fracture planning cost, without a heater or a renderer.
-- Keep guard order: the same number of guards on the wrong plates is a failure.
local env = require("./lune_env")
local V = require("@lune/roblox").Vector2
local shared = env.game:GetService("ReplicatedStorage").Shared
local ice = env.require(shared.Logic.IceLogic)
local trace = env.require(shared.Logic.TraceLogic)
local regions = env.require(shared.Logic.ThawRegions)
-- Ordered guard checksums from the original per-segment solver (1fac8cb7)
-- on the same seeds and both quality settings. Timings are informational.
local reference = { birch = 873764331, coral = 343943640, polar = 904655755, sanctum = 367491536 }
local cases = {
	{ "birch", "small", "common" },
	{ "coral", "medium", "rare" },
	{ "polar", "large", "epic" },
	{ "sanctum", "core", "celestial" },
}
for _, case in cases do
	local results, layers, total, hash = {}, 0, 0, 0
	for i = 1, 12 do
		local seed = 104729 * i + 209
		local scale = if i % 2 == 0 then V.new(1, 0.67) else V.new(0.7, 1)
		local layout = ice.fit(ice.layout(case[3], seed, case[2], case[1]), scale)
		local staged, shell = ice.stages(layout, case[1] == "coral")
		if case[1] == "coral" then
			assert(shell > 0 and shell < #staged)
		end
		local m = trace.state(staged, scale, 0.174, 0.1)
		layers += #staged
		for _, quiet in { false, true } do
			local before = os.clock()
			local plan = regions.plan(m, staged, seed, quiet)
			table.insert(results, (os.clock() - before) * 1000)
			for j, plate in plan.plates do
				for _, guard in plate.guards do
					total += 1
					hash = (hash * 131 + 1000000 * i + 10000 * j + 100 * guard.layer + guard.seam) % 1000000007
				end
			end
		end
	end
	table.sort(results)
	assert(hash == reference[case[1]], `changed plate guards in {case[1]} ({hash})`)
	print(
		string.format(
			"%s | %d layers, %d guards, hash %d | normal + Low median %.3f ms, p90 %.3f ms",
			case[1],
			layers,
			total,
			hash,
			results[12],
			results[22]
		)
	)
end
