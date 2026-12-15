--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Regions = require(Shared.Logic.ThawRegions) :: any
local Trace = require(Shared.Logic.TraceLogic) :: any
local Sides = require(Shared.Logic.SideCracks) :: any

local function cross(a: Vector2, b: Vector2, p: Vector2): number
	return (b.X - a.X) * (p.Y - a.Y) - (b.Y - a.Y) * (p.X - a.X)
end

local function mask(plan: any, m: any): ({ boolean }, number)
	local detached: { boolean } = {}
	local count = 0
	local share = Regions.closedLength(m) / plan.total
	for i, t in plan.plates do
		detached[i] = Regions.detached(m, t, share, not t.outer or detached[t.outer])
		if detached[i] then
			assert(not t.core and (not t.outer or detached[t.outer]), "isolated plate or open centre")
			count += 1
		end
	end
	return detached, count
end

-- Independent point containment on the actual surviving triangles. Probe
-- the bends, the middle of each segment, the rim and both side branches.
local function check(plan: any, m: any, layout: any, seed: number)
	local gone, count = mask(plan, m)
	local function backed(p: Vector2)
		for i, t in plan.plates do
			if
				not gone[i]
				and cross(t.a, t.b, p) <= 1e-5
				and cross(t.b, t.c, p) <= 1e-5
				and cross(t.c, t.a, p) <= 1e-5
			then
				return
			end
		end
		error("exposed trace or pet at " .. tostring(p) .. " seed " .. seed)
	end
	for _, y in { -0.84, -0.6, -0.25, 0, 0.25 } do
		for _, x in { -0.18, 0, 0.18 } do
			backed(Vector2.new(2 * m.sx * x, 2 * m.sy * y))
		end
	end
	for layer, lines in m.layers do
		for k, l in lines do
			if l.open <= 0 then
				continue
			end
			for i = 2, #l.xs do
				local a, b = Vector2.new(l.xs[i - 1], l.ys[i - 1]), Vector2.new(l.xs[i], l.ys[i])
				local normal = Vector2.new(a.Y - b.Y, b.X - a.X).Unit * 0.1125
				for j = 0, math.ceil((b - a).Magnitude / 0.06) do
					local p = a:Lerp(b, j / math.ceil((b - a).Magnitude / 0.06))
					backed(p)
					backed(p + normal)
					backed(p - normal)
				end
			end
			for _, c in Sides.forLine(m, layout, seed, layer, k, false) do
				local a, b, d = Vector2.new(c.rx, c.ry), Vector2.new(c.kx, c.ky), Vector2.new(c.tx, c.ty)
				backed(a:Lerp(b, 0.5))
				backed(b)
				backed(b:Lerp(d, 0.5))
				backed(d)
			end
		end
	end
	return count
end

local function dambuilder(scale: Vector2, quiet: boolean): (any, any, any)
	local seed = 983452669
	-- Actual fitted face 1 from the Studio replay. Keep exact float32
	-- coordinates here so a different Lune RNG cannot change the case.
	local layout: { { { shape: { kind: string }?, points: { Vector2 } } } } = {
		{
			{
				shape = { kind = "star" },
				points = {
					Vector2.new(-0.139312744, 0.945046306),
					Vector2.new(-0.409811705, 0.155506626),
					Vector2.new(-0.890568733, -0.149118558),
					Vector2.new(-0.516317964, -0.747080326),
					Vector2.new(-0.549457192, -1.61048973),
					Vector2.new(0.00910122413, -1.17478371),
					Vector2.new(0.559907198, -1.4696933),
					Vector2.new(0.442700803, -0.551777065),
					Vector2.new(0.69636631, 0.218696162),
					Vector2.new(0.182140216, 0.265544832),
					Vector2.new(-0.139312744, 0.945046306),
				},
			},
		},
		{
			{
				points = {
					Vector2.new(-1.16806114, 1.70000005),
					Vector2.new(-1.16481149, 1.26328599),
					Vector2.new(-1.06871676, 0.885515332),
					Vector2.new(-0.865614533, 0.486433387),
					Vector2.new(-0.540490627, 0.0283905901),
					Vector2.new(-0.178532839, -0.363859802),
					Vector2.new(0.142210215, -0.613673151),
					Vector2.new(0.568612993, -0.849120021),
					Vector2.new(0.771094561, -0.933702886),
				},
			},
			{
				points = {
					Vector2.new(-0.386314213, 1.70000005),
					Vector2.new(0.131350249, 1.04740059),
					Vector2.new(0.0109429788, 0.608817399),
					Vector2.new(0.708308101, 0.429894477),
					Vector2.new(0.880840838, -0.194000572),
					Vector2.new(1.22853732, -0.100304924),
				},
			},
		},
	}
	local m = Trace.state(layout, scale, 0.174, 0.1)
	return Regions.plan(m, layout, seed, quiet), m, layout
end

return function(t: any)
	t.test("THAW | distant frost covers the entire face with the same rim in both effects modes", function()
		for _, quiet in { false, true } do
			local far = Regions.plates(Vector2.one, quiet, true)
			local near = Regions.plates(Vector2.one, quiet)
			t.expect(#far * 2).toBe(20)
			local area = 0
			for i, p in far do
				local outer = near[1 + (i - 1) * (#near / #far)]
				t.expect(p.a == outer.a and p.b == outer.b).toBe(true)
				t.expect(p.b == far[i % #far + 1].a and p.c == far[1].c).toBe(true)
				local twice = -cross(p.a, p.b, p.c)
				t.expect(twice > 0 and p.threshold == 1).toBe(true)
				area += twice / 2
			end
			t.expect(math.abs(area - 4) < 1e-5).toBe(true)
		end
	end)

	t.test("THAW | resting facets match the focused face in both effects modes", function()
		for _, quiet in { false, true } do
			local resting = Regions.plates(Vector2.one, quiet)
			t.expect(2 * #resting).toBe(if quiet then 60 else 100)
			local scale = Vector2.new(1.28, 2)
			local plan = Regions.plan({ sx = scale.X / 2, sy = scale.Y / 2, layers = {} }, {}, 42, quiet)
			t.expect(#plan.plates).toBe(#resting)
			for i, tile in resting do
				local target = plan.plates[i]
				for _, point in { "a", "b", "c" } do
					t.expect((tile[point] * scale - target[point]).Magnitude < 1e-6).toBe(true)
				end
			end
		end
	end)

	t.test("THAW | each strip covers the face once and stays connected to a permanent pet core", function()
		for _, quiet in { true, false } do
			local plan, m = dambuilder(Vector2.one, quiet)
			local area = 0
			for _, p in plan.plates do
				local twice = -cross(p.a, p.b, p.c)
				assert(twice > 0.001, "inverted or collapsed triangle")
				area += twice / 2
				if p.outer then
					local prev = plan.plates[p.outer]
					local shared = 0
					for _, v in { p.a, p.b, p.c } do
						if v == prev.a or v == prev.b or v == prev.c then
							shared += 1
						end
					end
					assert(shared == 2, "strip lost a shared edge")
				end
				if p.core then
					assert(not Regions.detached(m, p, 1, true), "premature pet release")
				end
			end
			t.expect(math.abs(area - 16) < 0.0001).toBe(true)
		end
	end)

	t.test("THAW | an entire crossing and a grazing rim both hold their backing", function()
		local tri = { a = Vector2.zero, b = Vector2.yAxis, c = Vector2.xAxis }
		t.expect(Regions.crosses(tri, Vector2.new(-1, 0.5), Vector2.new(2, 0.5), 0)).toBe(true)
		t.expect(Regions.crosses(tri, Vector2.new(0.1, -0.1), Vector2.new(0.3, -0.1), 0.12)).toBe(true)
		t.expect(Regions.crosses(tri, Vector2.new(0.1, -0.2), Vector2.new(0.3, -0.2), 0.12)).toBe(false)
	end)

	t.test("THAW | the Dambuilder star never cuts out the pet or the next layer in either order", function()
		for _, quiet in { true, false } do
			for _, first in { 1, 2 } do
				local plan, m, layout = dambuilder(Vector2.new(1, 0.653846204), quiet)
				t.expect(#m.layers).toBe(2)
				t.expect(layout[1][1].shape.kind).toBe("star")
				t.expect(#m.layers[2]).toBe(2)
				m.layers[1][1].open = 1
				t.expect(check(plan, m, layout, 983452669)).toBe(0)
				m.layers[1][1].open = 0
				m.layer = 2
				local before = check(plan, m, layout, 983452669)
				t.expect(before > 0).toBe(true)
				m.layers[2][first].open = 0
				m.layers[2][3 - first].open = 1
				local after = check(plan, m, layout, 983452669)
				t.expect(after > before).toBe(true)
				m.layers[2][first].open = 1
				t.expect(check(plan, m, layout, 983452669)).toBe(before)
				m.layers[1][1].open = 1
				m.layer = 1
				t.expect(check(plan, m, layout, 983452669)).toBe(0)
			end
		end
	end)

	t.test("THAW | three dense layers keep every open path on ice through the last sample", function()
		for _, quiet in { true, false } do
			for _, count in { 7, 10 } do
				local scale = if count == 7 then Vector2.new(0.64, 1) else Vector2.new(1, 0.67)
				local layers = {}
				for i = 1, 3 do
					layers[i] = {}
					for j = 1, count do
						local x = 3.1 * ((j - 1) / (count - 1) - 0.5)
						table.insert(
							layers[i],
							{ points = { Vector2.new(x, -1.5), Vector2.new(x + 0.04 * i, 0), Vector2.new(x, 1.5) } }
						)
					end
				end
				local m = Trace.state(layers, scale, 0.1, 0.1)
				local plan = Regions.plan(m, layers, 42, quiet)
				for i, lines in m.layers do
					m.layer = i
					for j, l in lines do
						l.open = 1
						if j == 1 or j == count then
							check(plan, m, layers, 42)
						end
						l.open = 0
					end
				end
				check(plan, m, layers, 42)
			end
		end
	end)
end
