--!strict
-- The hub's walk surfaces (owner 2026-12-09, screenshot 35: "in the hub, see this layer overlap? it's a
-- problem"): the cobblestone walks, plaza and court were slabs stacked a layer step (0.04) apart, so every
-- covering slab's outline showed as a seam with the pattern shifted inside it. Checks world/SurfaceLint
-- itself, then the hub as World builds it: no walk surface over or under another (or a grass or snow patch)
-- with less than SurfaceLint.STEP between their tops; every paving piece at Props.WALK_TOP, axis-aligned,
-- on Hub.GRID (and the walks and paving a whole number of 2 x GRID a side, so the cobble map runs on across
-- a joint); and the walks' ends closed by what they meet (no gap left where a slab used to run under).

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WB = ServerStorage:WaitForChild("WorldBuilders")
local SurfaceLint = require(WB:WaitForChild("SurfaceLint")) :: any
local Hub = require(WB:WaitForChild("Hub")) :: any
local Kit = require(WB:WaitForChild("Kit")) :: any
local Props = require(WB:WaitForChild("Props")) :: any
local Materials = require(WB:WaitForChild("Materials")) :: any
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout")) :: any

local function slab(parent: Instance, name: string, size: Vector3, cf: CFrame, mat: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Material = mat or Enum.Material.Cobblestone
	p.Parent = parent
	return p
end

-- an area with a Ground folder
local function area(): (Model, Folder)
	local m = Instance.new("Model")
	local g = Instance.new("Folder")
	g.Name = "Ground"
	g.Parent = m
	return m, g
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-3
end

local function onGrid(v: number, step: number): boolean
	local q = v / step
	return math.abs(q - math.round(q)) < 1e-4
end

return function(t: any)
	t.test("SurfaceLint: an overlap under STEP apart is a seam; edge to edge, a clear step and patches pass", function()
		local m, g = area()
		-- two paving slabs a layer step apart, overlapping: one seam
		slab(g, "A", Vector3.new(10, 0.3, 10), CFrame.new(0, 0.29, 0))
		slab(g, "B", Vector3.new(10, 0.3, 10), CFrame.new(6, 0.33, 0))
		t.expect(#SurfaceLint.check(m)).toBe(1)
		-- edge to edge at one top: none
		local m2, g2 = area()
		slab(g2, "A", Vector3.new(10, 0.3, 10), CFrame.new(0, 0.29, 0))
		slab(g2, "B", Vector3.new(10, 0.3, 10), CFrame.new(10, 0.29, 0))
		t.expect(#SurfaceLint.check(m2)).toBe(0)
		-- a turned square over a square at nearly one top: a seam (the old plaza)
		local m3, g3 = area()
		slab(g3, "Plaza", Vector3.new(20, 0.3, 20), CFrame.new(0, 0.37, 0))
		slab(g3, "Plaza2", Vector3.new(20, 0.3, 20), CFrame.new(0, 0.41, 0) * CFrame.Angles(0, math.rad(45), 0))
		t.expect(#SurfaceLint.check(m3)).toBe(1)
		-- a clear step (0.3) over a grass patch: fine; a grass patch 0.1 under a walk: a seam
		local m4, g4 = area()
		slab(g4, "Walk", Vector3.new(10, 0.3, 4), CFrame.new(0, 0.29, 0))
		slab(g4, "Grass", Vector3.new(6, 0.2, 6), CFrame.new(0, 0.04, 0), Enum.Material.Grass)
		slab(g4, "Grass2", Vector3.new(6, 0.2, 6), CFrame.new(20, 0.04, 0), Enum.Material.Grass)
		slab(g4, "Grass3", Vector3.new(6, 0.2, 6), CFrame.new(20, 0.08, 3), Enum.Material.Grass)
		t.expect(#SurfaceLint.check(m4)).toBe(0) -- two patches over each other are not paving
		local m5, g5 = area()
		slab(g5, "Walk", Vector3.new(10, 0.3, 4), CFrame.new(0, 0.29, 0))
		slab(g5, "Grass", Vector3.new(6, 0.2, 6), CFrame.new(0, 0.24, 0), Enum.Material.Grass)
		t.expect(#SurfaceLint.check(m5)).toBe(1)
		-- flat triangles (Props.flatTriangle) are their triangle: two that share a hypotenuse do not overlap
		local m6, g6 = area()
		local X, Z = Vector3.xAxis, Vector3.zAxis
		local a1 = Props.flatTriangle(
			g6,
			"T1",
			Vector3.new(0, 0, 0),
			X,
			8,
			Z,
			8,
			0.44,
			0.3,
			Color3.new(1, 1, 1),
			Enum.Material.Pavement
		)
		local a2 = Props.flatTriangle(
			g6,
			"T2",
			Vector3.new(8, 0, 8),
			-X,
			8,
			-Z,
			8,
			0.44,
			0.3,
			Color3.new(1, 1, 1),
			Enum.Material.Pavement
		)
		t.expect(#SurfaceLint.check(m6)).toBe(0)
		-- and one turned onto the other overlaps
		a2.CFrame = a1.CFrame
		t.expect(#SurfaceLint.check(m6)).toBe(1)
	end)

	-- the hub as World builds it
	local world = Instance.new("Model")
	world.Name = "World"
	Kit.square = true
	local hub = Hub.build(world)
	Materials.apply(hub, "hub")
	local ground = hub:FindFirstChild("Ground") :: Instance

	t.test("Wildlife Spotlight is square to the tower with room to pass on either side", function()
		local stand = assert(hub:FindFirstChild("WildlifeSpotlight"))
		local foot = assert(stand:FindFirstChild("Footing")) :: BasePart
		t.expect(near(foot.Position.X, HubLayout.TOWER_CENTER.X)).toBe(true)
		t.expect(near(foot.CFrame.RightVector.X, 1)).toBe(true)
		t.expect(near(foot.Position.Y - foot.Size.Y / 2, Props.WALK_TOP)).toBe(true)
		local tower = assert(hub:FindFirstChild("HeatTower"))
		local base = assert(assert(tower:FindFirstChild("Body")):FindFirstChild("Step1")) :: BasePart
		local gap = (base.Position.Z - base.Size.Z / 2) - (foot.Position.Z + foot.Size.Z / 2)
		t.expect(gap >= 8 and gap < 9).toBe(true)
		local main = assert(ground:FindFirstChild("MainWalkMid")) :: BasePart
		for _, name in { "SpotlightWest", "SpotlightEast" } do
			local side = assert(ground:FindFirstChild(name)) :: BasePart
			t.expect(near(math.abs(side.Position.X) - side.Size.X / 2, main.Size.X / 2)).toBe(true)
			t.expect(main.Size.X / 2 + side.Size.X - foot.Size.X / 2 >= 11).toBe(true)
			t.expect(side.Position.Z - side.Size.Z / 2 < foot.Position.Z - foot.Size.Z / 2 - 8).toBe(true)
			t.expect(near(side.Position.Z + side.Size.Z / 2, Hub.walks().plaza.z0)).toBe(true)
		end
	end)

	t.test("the hub's walk surfaces have no seams (SurfaceLint: no overlap under 0.3 studs of step)", function()
		local found = SurfaceLint.check(hub)
		if #found > 0 then
			error(SurfaceLint.format(found, 20, hub))
		end
		-- and the lint sees the whole network
		local paving = 0
		for _, s in SurfaceLint.collect(hub) do
			if s.paving then
				paving += 1
			end
		end
		t.expect(paving >= 20).toBe(true)
	end)

	-- the hub's paving: the Ground folder's paving (its walks, the plaza, the court, their kerbs, the sill)
	local pieces: { BasePart } = {}
	for _, d in ground:GetChildren() do
		if d:IsA("BasePart") and d.Material == Enum.Material.Cobblestone then
			table.insert(pieces, d)
		end
	end
	local function rectOf(p: BasePart): (number, number, number, number)
		local c, s = p.Position, p.Size
		return c.X - s.X / 2, c.X + s.X / 2, c.Z - s.Z / 2, c.Z + s.Z / 2
	end

	t.test("every hub paving piece: one top (WALK_TOP), axis-aligned, edges on the grid, walks whole tiles", function()
		local bad: { string } = {}
		local G = Hub.GRID
		for _, p in pieces do
			local cf = p.CFrame
			local aligned = p:IsA("Part")
				and (p :: Part).Shape == Enum.PartType.Block
				and cf.RightVector:Dot(Vector3.xAxis) > 0.9999
				and cf.UpVector.Y > 0.9999
			local top = cf.Position.Y + p.Size.Y / 2
			local x0, x1, z0, z1 = rectOf(p)
			-- (the sill's north edge is the gate floor's, the lobby's edge, half a stud off the grid)
			local sillEdge = p.Name == "GateSill" and near(z0, HubLayout.LOBBY_MIN_Z)
			local edges = onGrid(x0, G) and onGrid(x1, G) and (onGrid(z0, G) or sillEdge) and onGrid(z1, G)
			-- kerbs and the sill are one cell wide in their own tone; every other piece is whole 2 x GRID tiles
			local edging = p:GetAttribute("Walkway") == "kerb" or p.Name == "GateSill"
			local whole = edging or (onGrid(x1 - x0, 2 * G) and onGrid(z1 - z0, 2 * G))
			if not (aligned and near(top, Props.WALK_TOP) and edges and whole) then
				table.insert(bad, string.format("%s top %.3f x %.2f..%.2f z %.2f..%.2f", p.Name, top, x0, x1, z0, z1))
			end
			if not edging then
				t.expect(`{p.Name} walkway {p:GetAttribute("Walkway") ~= nil}`).toBe(`{p.Name} walkway true`)
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
		t.expect(#pieces >= 20).toBe(true)
		-- no turned square left on the plaza (the old TowerPlaza2 / TowerInner)
		t.expect(ground:FindFirstChild("TowerPlaza2")).toBe(nil)
		t.expect(ground:FindFirstChild("TowerInner")).toBe(nil)
	end)

	t.test("each walk's ends are closed by what it meets (edge to edge, its whole width)", function()
		-- how much of the segment from `a` to `b` (an edge of `p`) other paving pieces' edges cover
		local function covered(p: BasePart, x0: number, x1: number, z0: number, z1: number): number
			local spans: { { number } } = {}
			local alongX = near(z0, z1)
			for _, q in pieces do
				if q ~= p then
					local qx0, qx1, qz0, qz1 = rectOf(q)
					if alongX and (near(qz0, z0) or near(qz1, z0)) then
						table.insert(spans, { math.max(x0, qx0), math.min(x1, qx1) })
					elseif not alongX and (near(qx0, x0) or near(qx1, x0)) then
						table.insert(spans, { math.max(z0, qz0), math.min(z1, qz1) })
					end
				end
			end
			table.sort(spans, function(a, b)
				return a[1] < b[1]
			end)
			local sum, reach = 0, if alongX then x0 else z0
			for _, s in spans do
				local lo, hi = math.max(s[1], reach), s[2]
				if hi > lo then
					sum += hi - lo
					reach = hi
				end
			end
			return sum
		end
		local bad: { string } = {}
		local checked = 0
		for _, p in pieces do
			local n = p.Name
			if n:match("^MainWalk") or n:match("^Cross%-?1_%d$") or n == "SouthWalk" then
				checked += 1
				local x0, x1, z0, z1 = rectOf(p)
				local ends: { { number } }
				if (x1 - x0) > (z1 - z0) then
					ends = { { x0, x0, z0, z1 }, { x1, x1, z0, z1 } }
				else
					ends = { { x0, x1, z0, z0 }, { x0, x1, z1, z1 } }
				end
				for _, e in ends do
					local len = math.max(e[2] - e[1], e[4] - e[3])
					local c = covered(p, e[1], e[2], e[3], e[4])
					if c < len - 1e-3 then
						table.insert(
							bad,
							string.format("%s end at (%.1f, %.1f): %.1f of %.1f closed", n, e[1], e[3], c, len)
						)
					end
				end
			end
		end
		t.expect(checked).toBe(3 + 4 + 1)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	t.test("the cross walks lie in front of their pens and the plaza and court reach round tower and crater", function()
		local W = Hub.walks()
		for _, pair in { { W.crossN, 2 }, { W.crossS, 4 } } do
			local r, pen = pair[1], HubLayout.base(pair[2]).cframe.Position
			t.expect(math.abs((r.z0 + r.z1) / 2 - pen.Z) <= 1).toBe(true)
		end
		local tw = HubLayout.TOWER_CENTER
		t.expect(W.plaza.x0 < tw.X - 24 and W.plaza.x1 > tw.X + 24).toBe(true)
		t.expect(W.plaza.z0 < tw.Z - 24 and W.plaza.z1 > tw.Z + 24).toBe(true)
		-- the court keeps at least 6 studs round the crater's rim (its octagon's corners 19.5 out)
		for _, row in Hub.COURT_ROWS do
			local dz, half = row[1], row[2]
			local reach = math.sqrt(dz * dz + half * half)
			t.expect(half >= HubLayout.CORE_RADIUS + 2 + 6 or reach >= 19.5 + 6).toBe(true)
		end
	end)
end
