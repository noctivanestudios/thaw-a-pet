--!strict
-- WLD-01: the sign is a near-field cue. Tall scattered props must leave the first view
-- clear, even after the wall / walk passes have moved them. Studio checks the FTUE lens.
local builders = game:GetService("ServerStorage"):WaitForChild("WorldBuilders")
local Hub = require(builders:WaitForChild("Hub")) :: any
local Kit = require(builders:WaitForChild("Kit")) :: any
local PlacementLint = require(builders:WaitForChild("PlacementLint")) :: any
local SpatialAudit = require(builders:WaitForChild("SpatialAudit")) :: any

return function(t: any)
	local world = Instance.new("Model")
	world.Name = "World"
	Kit.square = true
	local hub = Hub.build(world)
	t.test("the tower conductor ends at the storm target and never blocks player queries", function()
		local layout = require(game:GetService("ReplicatedStorage").Shared.HubLayout)
		local rod = hub.HeatTower.LightningRod
		local tip = rod.Tip
		assert(
			(tip.Position + Vector3.yAxis * tip.Size.Y / 2 - layout.LIGHTNING_TIP).Magnitude < 0.001,
			"strike endpoint"
		)
		for _, piece in rod:GetChildren() do
			assert(piece.Anchored and not piece.CanCollide and not piece.CanQuery and not piece.CanTouch, piece.Name)
			local supported = false
			for _, lower in hub.HeatTower:GetDescendants() do
				if
					lower:IsA("BasePart")
					and math.abs(lower.Position.Y + lower.Size.Y / 2 - piece.Position.Y + piece.Size.Y / 2) < 0.001
					and math.abs(lower.Position.X - piece.Position.X) < (lower.Size.X + piece.Size.X) / 2
					and math.abs(lower.Position.Z - piece.Position.Z) < (lower.Size.Z + piece.Size.Z) / 2
				then
					supported = true
					break
				end
			end
			assert(supported, piece.Name)
		end
	end)
	t.test("the Birch sign appears on the approach, after the first frozen silhouette", function()
		local sign = hub.ZoneGate.Sign
		local distance = sign.SurfaceGui.MaxDistance
		t.expect(sign.Transparency).toBe(1)
		t.expect(sign.SurfaceGui.Plaque.BackgroundColor3).toBe(sign.Color)
		t.expect(distance >= 90 and distance < (sign.Position - Vector3.new(0, 7, 8)).Magnitude).toBe(true)
	end)
	t.test("hub dressing clears pen walls and the collision boundary at every height", function()
		local walls = hub.Boundary:GetChildren()
		for _, pen in hub.Bases:GetChildren() do
			table.insert(walls, pen.BackWall)
			table.insert(walls, pen.BackCap)
		end
		for _, p in hub.Dressing:GetDescendants() do
			if p:IsA("BasePart") then
				for _, wall in walls do
					assert(
						SpatialAudit.penetration(p.CFrame, p.Size, wall.CFrame, wall.Size) < 0.001,
						`{p:GetFullName()} overlaps {wall:GetFullName()}`
					)
				end
			end
		end
	end)
	t.test("the first field stays clear of tall scatter and the hub passes PlacementLint", function()
		local lint = PlacementLint.check(hub, { center = Vector3.zero })
		assert(#lint.fails == 0, PlacementLint.format(lint))
		for family, member in SpatialAudit.rowMembers(hub.Dressing) do
			error(`{family} row at {member:GetFullName()}`)
		end
		local seen = 0
		local from = Vector3.new(0, 7.21, 8.48)
		-- Eye to either edge of the initial field (including the occluded Reedling in QA).
		for _, e in PlacementLint.collect(hub) do
			if
				not e.decor
				or e.arch
				or not e.inst
				or not string.find(e.inst:GetFullName(), "Dressing.Cluster", 1, true)
			then
				continue
			end
			seen += 1
			for _, p in e.inst:GetDescendants() do
				if not p:IsA("BasePart") then
					continue
				end
				for x = -70, 70, 10 do
					local to = Vector3.new(x, 1, -225)
					local ray = CFrame.lookAt((from + to) * 0.5, to)
					local size = Vector3.new(0.25, 0.25, (to - from).Magnitude)
					assert(SpatialAudit.penetration(ray, size, p.CFrame, p.Size) == 0, p:GetFullName())
				end
			end
		end
		assert(seen > 60, "expected a dressed hub")
	end)
	world:Destroy()
end
