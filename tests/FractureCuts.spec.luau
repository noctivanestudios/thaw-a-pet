--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Cuts = require(Shared.Logic.FractureCuts) :: any
local Regions = require(Shared.Logic.ThawRegions) :: any
local Trace = require(Shared.Logic.TraceLogic) :: any

return function(t: any)
	t.test("THAW | four cuts tile the idle and focused face with the same snow and core budgets", function()
		for _, quiet in { false, true } do
			local original = Regions.plates(Vector2.one, quiet)
			local seen: { [number]: boolean } = {}
			for seed = 100, 103 do
				local cut = Cuts.forSeed(seed)
				assert(cut == Cuts.forSeed(seed + 4), "unstable cut selection")
				local idle = Regions.plates(Vector2.one, quiet, nil, cut)
				assert(#idle == (if quiet then 30 else 50), "changed wedge budget")
				local scale = Vector2.new(1.28, 2)
				local plan = Regions.plan({ sx = scale.X / 2, sy = scale.Y / 2, layers = {} }, {}, seed, quiet, cut)
				local area, snow, first, rank = 0, 0, 0, 1
				for i, p in idle do
					local a, b, c = p.a, p.b, p.c
					local twice = (b.Y - a.Y) * (c.X - a.X) - (b.X - a.X) * (c.Y - a.Y)
					assert(twice > 0.001, "inverted or collapsed triangle")
					area += twice / 2
					if a.Y == 1 and b.Y == 1 then
						snow += b.X - a.X
					end
					if p.threshold < rank then
						first, rank = i, p.threshold
					end
					for _, key in { "a", "b", "c" } do
						assert((p[key] * scale - plan.plates[i][key]).Magnitude < 1e-6, "focus changed cut")
						if p.core or seed == 100 then
							assert(p[key] == original[i][key], "changed classic geometry or pet guard")
						end
					end
				end
				assert(not seen[first], "repeated opening chip")
				seen[first] = true
				assert(math.abs(area - 4) < 1e-5 and math.abs(snow - 2) < 1e-5, "incomplete face or snow")
			end
		end
	end)

	t.test("THAW | all cuts wait for a whole seam and keep the later layer supported", function()
		local layout = {
			{ { points = { Vector2.new(-1.5, -1.3), Vector2.new(1.5, 1.3) } } },
			{ { points = { Vector2.new(-1.5, 1.4), Vector2.new(1.5, -1.4) } } },
		}
		for seed = 100, 103 do
			for _, quiet in { true, false } do
				local m = Trace.state(layout, Vector2.one, 0.174, 0.1)
				local plan = Regions.plan(m, layout, seed, quiet, Cuts.forSeed(seed))
				m.layers[1][1].open = 1
				assert(Regions.closedLength(m) == 0, "partial seam counted as closed")
				for _, plate in plan.plates do
					assert(not Regions.detached(m, plate, 0, true), "early chip")
				end
				m.layers[1][1].open = 0
				m.layer = 2
				local share = Regions.closedLength(m) / plan.total
				local removed: { boolean } = {}
				local count = 0
				for i, p in plan.plates do
					removed[i] = Regions.detached(m, p, share, not p.outer or removed[p.outer])
					if removed[i] then
						count += 1
						assert(not p.core, "lost pet core")
						assert(
							not Regions.crosses(p, layout[2][1].points[1], layout[2][1].points[2], 0.1125),
							"lost backing for later seam"
						)
					end
				end
				assert(count > 0, "no visible chip at half progress")
			end
		end
	end)
end
