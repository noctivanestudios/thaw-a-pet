--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Ice = require(Shared.Logic.IceLogic) :: any
local Shapes = require(Shared.Logic.SeamShapes) :: any
local Trace = require(Shared.Config.Trace) :: any
local Beam = require(Shared.Logic.BeamLogic) :: any
local Melt = require(Shared.Logic.TraceLogic) :: any
local Overheat = require(Shared.Logic.OverheatLogic) :: any
local Geom = require(Shared.Logic.SeamGeom) :: any

return function(t: any)
	t.test("Birch | entry and resync keep drawable cracks on either side of Shatter", function()
		for _, cls in { "small", "medium", "large" } do
			for i = 1, 32 do
				local layers = Ice.layout("common", i * 731, cls, "birch")
				local s = Melt.state(layers, Vector2.new(1, 1), 0.05, 0.06)
				local function check()
					local lines = Beam.layerLines(s)
					assert(#lines == #layers[1] and #lines > 0, "blank or missing Birch contour")
					for _, l in lines do
						local pieces = Geom.pieces(l.xs, l.ys, l.cum, l.h, #l.melt)
						assert(#pieces > 0 and not Melt.lineClosed(l), "invisible fresh crack")
					end
				end
				for _, ratio in { 1, 999, 1000, 3000 } do
					Melt.setTool(s, Overheat.tool({ zone = "birch", ratio = ratio }), 1)
					check()
					local sync = Melt.snapshot(s)
					s = Melt.state(layers, Vector2.new(1, 1), 0.05, 0.06)
					Melt.restore(s, sync)
					assert(Melt.shatterReady(s) == (ratio >= 1000), "incorrect press prompt")
					check()
				end
				Melt.sample(s, 1.99, 1.99, Trace.START)
				assert(Melt.complete(s) and #Beam.layerLines(s) == 0, "press must still break the ice")
			end
		end
	end)

	t.test("Trace variety | the opening varies on Common ice and on multi-layer blocks", function()
		for _, pair in { { "common", "small" }, { "legendary", "large" } } do
			local single, multiple = 0, 0
			for i = 1, 160 do
				local layers = Ice.layout(pair[1], i * 731, pair[2], "birch")
				if #layers[1] > 1 then
					multiple += 1
				else
					single += 1
				end
			end
			print(pair[1], "Birch first face single / multiple", single, multiple)
			assert(single > 0 and multiple >= 48, "opening lacks variety")
		end
	end)

	t.test("Trace variety | cumulative shape pools unlock in order", function()
		local rng = Random.new(196)
		local pool = { circle = true, oval = true, square = true, star = true } :: { [string]: boolean }
		for _, unlock in Trace.SHAPE_UNLOCKS do
			for _, kind in unlock.kinds do
				pool[kind] = true
			end
			local seen: { [string]: boolean } = {}
			for _ = 1, 1000 do
				local kind = Shapes.kind(rng, "big", unlock.zone)
				assert(pool[kind], "early unlock: " .. kind)
				seen[kind] = true
				assert(pool[Shapes.kind(rng, "cluster", unlock.zone)], "locked cluster appeared")
			end
			for kind in pool do
				assert(seen[kind], "missing " .. kind .. " in " .. unlock.zone)
			end
		end
	end)

	t.test("Trace variety | rare parasol is one deterministic block draw, never an event override", function()
		assert(Ice.PARASOL_ODDS == 10000, "wrong odds")
		local first = 0
		for i = 1, 200000 do
			if Ice.parasol(i) then
				first = i
				break
			end
		end
		assert(first > 0, "rare roll unreachable")
		print("parasol example seed", first)
		for _, unlock in Trace.SHAPE_UNLOCKS do
			local layers = Ice.layout("rare", first, "large", unlock.zone)
			assert(Ice.styleOf(layers[1][1]) == "parasol", unlock.zone)
			assert(#layers[1] == 1 and layers[1][1].shape, "unexpected rare outline count")
			if unlock.zone == "coral" then
				local staged, outer = Ice.stages(layers, true)
				assert(outer > 0 and outer < #staged, "missing inner face")
			end
		end
		for _, layer in Ice.layout("legendary", first, "core", "lobby", { 7, 7, 7 }) do
			assert(#layer == 7, "event count changed")
			for _, seam in layer do
				assert(Ice.styleOf(seam) ~= "parasol", "rare event override")
			end
		end
	end)
end
