--!strict
-- SCAR-05 (GAME_SPEC §7, R46, R13, R34, R35; spec rev 147): the Heartwood as built (world/Heartwood). Builds
-- the Radiant Scar and the Heartwood detached (as World.buildDetached does for them) and checks:
-- AC1: the floor, walls, ledges and backdrop on the HeartwoodLayout rect and the WorldLimits boxes, the
--      gate passage at x = 0 through the Scar's far wall (open below the gate top, the arch's Sign and
--      radiant ice in the Gate model), PlacementLint and ConnectLint (offline in the emulated Workspace,
--      --dom; in Studio on the installed world) and no coplanar faces.
-- AC2: exactly one giant tree, 600-680 studs tall with a crown 330+ studs across both ways, Persistent,
--      at most 450 parts; nothing round; no door, stair, hole, portal or arch in the tree or its roots;
--      nothing in the crown can be stood on.
-- AC3 (owner 2026-12-09, build 56: the climbable ramps replaced by buttresses): 5-7 different buttress fins
--      with one smooth top edge each (no stair-steps, no slabs), field roots of bevelled logs that dive
--      under the snow (crossings), wall roots without zig-zags; the court is level and clear of props and
--      parts.
-- AC4: the field (tag HeartwoodLayout.FIELD_TAG) for 16 blocks of the Scar's tables; 16 blocks placed the
--      way Systems/Ice places them land in the clearings: never in the court, on a root or in the decor.
--      The slot keys inner#n and the shared rest clocks are an engine check (Studio, Systems/Ice).
-- AC5: the budget (parts without ice blocks, lights, emitters, Neon, materials).
-- The Great Ice contract (SCAR-06): stage 1-3 parts tagged GreatTreeGlow, an emitter under a stage-3 part,
-- the court's floor under its centre. AC6 (the six cameras) is the visual judge's: Heartwood.cameras.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SecretLogic = require(Shared.Logic.SecretLogic) :: any
local WB = ServerStorage:WaitForChild("WorldBuilders")
local Kit = require(WB:WaitForChild("Kit")) :: any
local Biome = require(WB:WaitForChild("Biome")) :: any
local Bounds = require(WB:WaitForChild("Bounds")) :: any
local Heartwood = require(WB:WaitForChild("Heartwood")) :: any
local Materials = require(WB:WaitForChild("Materials")) :: any
local PlacementLint = require(WB:WaitForChild("PlacementLint")) :: any
local ConnectLint = require(WB:WaitForChild("ConnectLint")) :: any
local CoplanarLint = require(WB:WaitForChild("CoplanarLint")) :: any
local HeartwoodLayout = require(Shared.HeartwoodLayout) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local WorldLimits = require(Shared.Logic.WorldLimits) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local HL = HeartwoodLayout
local EPS = 1e-3
local FORBIDDEN = { "door", "stair", "step", "hole", "portal", "arch", "gate", "tunnel" }

local function flatDist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function parts(node: Instance): { BasePart }
	local out: { BasePart } = {}
	for _, d in node:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- Whether `p` lies inside the part's box (grown by `grow`).
local function inside(part: BasePart, p: Vector3, grow: number): boolean
	local l = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	return math.abs(l.X) <= h.X + grow and math.abs(l.Y) <= h.Y + grow and math.abs(l.Z) <= h.Z + grow
end

local function under(node: Instance, ancestorName: string, root: Instance): boolean
	local a = node.Parent
	while a and a ~= root do
		if a.Name == ancestorName then
			return true
		end
		a = a.Parent
	end
	return false
end

-- the Scar and the Heartwood, built as World.buildDetached builds them
local function build(): (Model, Instance, Model)
	local root = Instance.new("Model")
	root.Name = "World"
	local biomes = Instance.new("Folder")
	biomes.Name = "Biomes"
	biomes.Parent = root
	Materials.apply(Biome.build(biomes, HL.ZONE), HL.ZONE)
	Kit.square = true
	local scar = biomes:FindFirstChild(`Biome_{HL.ZONE}`) :: Instance
	local hw = Heartwood.build(Bounds.buildHeartwood(root), scar)
	Materials.apply(hw, HL.ZONE)
	Kit.square = true
	CoplanarLint.resolveDecor(root)
	return root, scar, hw
end

return function(t: any)
	local root, scar, hw = build()
	local tree = hw:FindFirstChild(Heartwood.TREE_NAME) :: Model
	local roots = hw:FindFirstChild(Heartwood.ROOTS_NAME) :: Model

	-- AC1 ------------------------------------------------------------------------------------------------

	t.test("SCAR-05 AC1 the floor and walls stand on the Heartwood's rect and its world-limit boxes", function()
		local f = HL.FACES
		local r = WorldLimits.heartwoodRect()
		for _, k in { "minX", "maxX", "minZ", "maxZ" } do
			t.expect(math.abs((r :: any)[k] - (f :: any)[k]) < EPS).toBe(true)
		end
		local base = (hw:FindFirstChild("Ground") :: Instance):FindFirstChild("Base") :: BasePart
		local lo, hi = Bounds.aabb(base)
		t.expect(math.abs(hi.Y) < EPS).toBe(true)
		t.expect(lo.X <= f.minX and hi.X >= f.maxX and lo.Z <= f.minZ and hi.Z >= HL.PASSAGE.minZ).toBe(true)
		local walls = hw:FindFirstChild("Walls") :: Instance
		local function face(name: string): (Vector3, Vector3)
			local p = walls:FindFirstChild(name) :: BasePart
			if not p then
				error(`no wall body {name}`)
			end
			return Bounds.aabb(p)
		end
		local _, wHi = face("W")
		local eLo = face("E")
		local _, farHi = face("Far")
		t.expect(math.abs(wHi.X - f.minX) < EPS).toBe(true)
		t.expect(math.abs(eLo.X - f.maxX) < EPS).toBe(true)
		t.expect(math.abs(farHi.Z - f.minZ) < EPS).toBe(true)
		-- the walls are at least the Scar's lowest wall top, and every wall part stays in the wall band
		local bad: { string } = {}
		for _, p in parts(walls) do
			local a, b = Bounds.aabb(p)
			local inWall = a.X < f.minX + 14 or b.X > f.maxX - 14 or a.Z < f.minZ + 14 or b.Z > f.maxZ - 30
			if not inWall then
				table.insert(bad, p.Name)
			end
		end
		if #bad > 0 then
			error(`wall parts away from the walls: {table.concat(bad, ", ", 1, math.min(#bad, 10))}`)
		end
		-- the backdrop lies outside every walled footprint
		for _, p in parts(hw:FindFirstChild("Backdrop") :: Instance) do
			local a, b = Bounds.aabb(p)
			if b.Y > 0 then
				for _, rr in Bounds.footprints(0) do
					if a.X < rr.maxX and b.X > rr.minX and a.Z < rr.maxZ and b.Z > rr.minZ then
						table.insert(bad, p:GetFullName())
						break
					end
				end
			end
		end
		if #bad > 0 then
			error(`backdrop inside the walls: {table.concat(bad, ", ", 1, math.min(#bad, 10))}`)
		end
	end)

	t.test(
		"SCAR-05 AC1 the gate passage at x = 0 is cut through the Scar's far wall and open below the gate top",
		function()
			local sw = scar:FindFirstChild("Walls") :: Instance
			local nw = sw:FindFirstChild("NW")
			local ne = sw:FindFirstChild("NE")
			if not (nw and nw:IsA("BasePart") and ne and ne:IsA("BasePart")) or sw:FindFirstChild("N") then
				error("the Scar's far wall is not cut into NW and NE runs")
			end
			local _, nwHi = Bounds.aabb(nw)
			local neLo = Bounds.aabb(ne)
			t.expect(math.abs(nwHi.X - HL.PASSAGE.minX) < EPS).toBe(true)
			t.expect(math.abs(neLo.X - HL.PASSAGE.maxX) < EPS).toBe(true)
			t.expect(HL.GATE_X).toBe(0)
			-- nothing solid in the passage below the gate top but the seal (the floor lies under y 1)
			local bad: { string } = {}
			local pz0, pz1 = HL.PASSAGE.minZ, HL.PASSAGE.maxZ
			for _, p in parts(root) do
				if p.CanCollide and p.Name ~= "Seal" and not Bounds.isBoundary(p) then
					local a, b = Bounds.aabb(p)
					if
						a.X < HL.PASSAGE.maxX - 2
						and b.X > HL.PASSAGE.minX + 2
						and a.Z < pz1 - EPS
						and b.Z > pz0 + EPS
						and a.Y < HL.GATE_TOP - 1
						and b.Y > 1
					then
						table.insert(bad, p:GetFullName())
					end
				end
			end
			if #bad > 0 then
				error(`solid parts in the gate passage: {table.concat(bad, ", ", 1, math.min(#bad, 10))}`)
			end
			-- the gate's arch: a Sign facing the Scar (+Z), the radiant ice (not solid), the passage floor
			local gate = hw:FindFirstChild("Gate") :: Instance
			local sign = gate:FindFirstChild("Sign")
			if not (sign and sign:IsA("BasePart")) then
				error("no Sign in the Heartwood's gate")
			end
			t.expect(sign.CFrame.LookVector.Z < -0.99 or sign.CFrame.LookVector.Z > 0.99).toBe(true)
			t.expect(sign.Position.Z > HL.PASSAGE.maxZ - 0.5).toBe(true)
			local ice = gate:FindFirstChild("Ice")
			if not ice then
				error("no radiant ice in the Heartwood's gate")
			end
			t.expect(#parts(ice) >= 2).toBe(true)
			for _, p in parts(ice) do
				t.expect(p.CanCollide).toBe(false)
			end
			local floor = gate:FindFirstChild("Floor") :: BasePart
			t.expect(floor:GetAttribute("Walkway")).toBe("gate floor")
			t.expect(gate:FindFirstChild("Seal") ~= nil).toBe(true)
		end
	)

	t.test("SCAR-05 AC1 the Heartwood passes placement lint, connect lint and has no coplanar faces", function()
		local lint = PlacementLint.check(hw, { center = HL.CENTRE })
		if #lint.fails > 0 then
			error(PlacementLint.format(lint, 8))
		end
		local live = Workspace:FindFirstChild("World")
		local islands
		if live and live:FindFirstChild("Heartwood") and live:FindFirstChild("Heartwood"):FindFirstChild("Field") then
			islands = ConnectLint.check(live:FindFirstChild("Heartwood") :: Instance)
		elseif Workspace:GetAttribute("OfflineDom") == true then
			root.Parent = Workspace
			local ok, result = pcall(ConnectLint.check, hw)
			root.Parent = nil
			if not ok then
				error(result, 0)
			end
			islands = result
		else
			t.skip("ConnectLint needs the world in the Workspace (offline --dom, or the installed world)")
			return
		end
		if #islands > 0 then
			error(ConnectLint.format(islands, 20))
		end
		local found = CoplanarLint.check(hw, CoplanarLint.skipBuried)
		if #found > 0 then
			error(CoplanarLint.format(found, 20, root))
		end
	end)

	-- AC2 ------------------------------------------------------------------------------------------------

	-- owner 2026-12-09: three times bigger (Heartwood.TREE_SCALE), at the Heartwood's centre
	t.test("SCAR-05 AC2 exactly one giant tree: 600-680 tall, crown 330+ across, Persistent, <= 450 parts", function()
		local n = 0
		for _, d in root:GetDescendants() do
			if
				d:IsA("Model") and (d.Name == Heartwood.TREE_NAME or d:GetAttribute("PropKind") == Heartwood.TREE_NAME)
			then
				n += 1
			end
		end
		t.expect(n).toBe(1)
		t.expect(tree.ModelStreamingMode).toBe(Enum.ModelStreamingMode.Persistent)
		local list = parts(tree)
		t.expect(#list <= Heartwood.BUDGET.tree).toBe(true)
		local top, minX, maxX, minZ, maxZ = -math.huge, math.huge, -math.huge, math.huge, -math.huge
		local collideTop = -math.huge
		for _, p in list do
			local a, b = Bounds.aabb(p)
			top = math.max(top, b.Y)
			if string.match(p.Name, "^Pad%d+[AB]$") then
				minX, maxX = math.min(minX, a.X), math.max(maxX, b.X)
				minZ, maxZ = math.min(minZ, a.Z), math.max(maxZ, b.Z)
			end
			if p.CanCollide then
				collideTop = math.max(collideTop, b.Y)
			end
		end
		t.expect(`height {math.floor(top)}: {top >= 600 and top <= 680}`).toBe(`height {math.floor(top)}: true`)
		t.expect(
			`crown {math.floor(maxX - minX)} x {math.floor(maxZ - minZ)}: {maxX - minX >= 330 and maxZ - minZ >= 330}`
		)
			.toBe(`crown {math.floor(maxX - minX)} x {math.floor(maxZ - minZ)}: true`)
		-- the trunk's foot stands at the layout's tree point; nothing above the lower trunk can be stood on
		local pivot = tree:GetPivot().Position
		t.expect(flatDist(pivot, HL.TREE) < EPS).toBe(true)
		t.expect(flatDist(HL.TREE, HL.CENTRE) < EPS).toBe(true)
		-- no part past Roblox's 2,048-stud limit (the scaled pads are the largest)
		local largest = 0
		for _, p in list do
			largest = math.max(largest, p.Size.X, p.Size.Y, p.Size.Z)
		end
		t.expect(`largest part {math.floor(largest)}: {largest <= 2048}`)
			.toBe(`largest part {math.floor(largest)}: true`)
		t.expect(`collidable up to {collideTop}: {collideTop < 75}`).toBe(`collidable up to {collideTop}: true`)
	end)

	t.test(
		"SCAR-05 AC2 the tree and its roots are blocky and hint at nothing beyond (no door, stair, hole, portal)",
		function()
			local bad: { string } = {}
			for _, node in { tree :: Instance, roots :: Instance } do
				for _, d in node:GetDescendants() do
					local name = string.lower(d.Name)
					for _, w in FORBIDDEN do
						if string.find(name, w, 1, true) then
							table.insert(bad, `{d:GetFullName()} ({w})`)
						end
					end
				end
			end
			-- nothing round anywhere in the Heartwood (owner 2026-12-08: no balls, circles or ovals)
			for _, p in parts(hw) do
				if p:IsA("Part") and (p :: Part).Shape ~= Enum.PartType.Block then
					table.insert(bad, `{p:GetFullName()} is {(p :: Part).Shape.Name}`)
				elseif not (p:IsA("Part") or p:IsA("WedgePart")) then
					table.insert(bad, `{p:GetFullName()} is a {p.ClassName}`)
				end
			end
			if #bad > 0 then
				error(table.concat(bad, "\n", 1, math.min(#bad, 20)))
			end
		end
	)

	t.test("Heartwood's golden tree seams sit flush on a wooden face", function()
		local wood: { BasePart } = {}
		local veins: { BasePart } = {}
		for _, p in parts(tree :: Instance) do
			if string.match(p.Name, "^Seam") then
				table.insert(veins, p)
			elseif
				string.match(p.Name, "^Trunk")
				or string.match(p.Name, "^Bark")
				or string.match(p.Name, "^Limb")
				or string.match(p.Name, "^Leader")
			then
				table.insert(wood, p)
			end
		end
		t.expect(#veins >= 25).toBe(true)

		local bad: { string } = {}
		for _, vein in veins do
			-- The four outer corners must lie just above a single wooden face.
			local axisX = vein.Size.X < vein.Size.Z
			local across = if axisX then Vector3.zAxis * (vein.Size.Z / 2) else Vector3.xAxis * (vein.Size.X / 2)
			local depth = if axisX then Vector3.xAxis * (vein.Size.X / 2) else Vector3.zAxis * (vein.Size.Z / 2)
			local up = Vector3.yAxis * (vein.Size.Y / 2)
			local backed = false
			for _, bark in wood do
				for _, side in { -1, 1 } do
					local normal = vein.CFrame:VectorToWorldSpace(depth.Unit * side)
					local localNormal = bark.CFrame:VectorToObjectSpace(normal)
					local face = Vector3.new(math.abs(localNormal.X), math.abs(localNormal.Y), math.abs(localNormal.Z))
					if math.max(face.X, face.Y, face.Z) < 0.9999 then
						continue
					end
					local centre = bark.CFrame:PointToObjectSpace(vein.CFrame:PointToWorldSpace(depth * side))
					local proud = centre:Dot(localNormal) - bark.Size:Dot(face) / 2
					if proud <= 0 or proud > 0.09 then
						continue
					end
					backed = true
					for _, x in { -1, 1 } do
						for _, y in { -1, 1 } do
							local corner = vein.CFrame:PointToWorldSpace(depth * side + across * x + up * y)
							if not inside(bark, corner - normal * (proud + 0.002), 0.002) then
								backed = false
							end
						end
					end
					if backed then
						break
					end
				end
				if backed then
					break
				end
			end
			if not backed or vein.CanCollide or vein.CanQuery or vein.CastShadow then
				table.insert(bad, vein.Name)
			end
		end
		t.expect(table.concat(bad, ", ")).toBe("")
	end)

	t.test("Heartwood gold wraps the undersides and rims of the crown", function()
		local rims = 0
		for _, leaf in tree:GetChildren() do
			if not (leaf:IsA("BasePart") and string.match(leaf.Name, "^Pad%d+E$")) then
				continue
			end
			local underside, side = false, false
			local h = leaf.Size / 2
			for _, line in leaf:GetChildren() do
				if line:IsA("Beam") and line.Name == "LeafVein" then
					local a, b = (line.Attachment0 :: Attachment).Position, (line.Attachment1 :: Attachment).Position
					local middle = (a + b) / 2
					local function onFace(point: Vector3): boolean
						local delta =
							math.max(math.abs(point.X) - h.X, math.abs(point.Y) - h.Y, math.abs(point.Z) - h.Z)
						return delta > 0 and delta < 0.09
					end
					t.expect(onFace(a) and onFace(middle) and onFace(b)).toBe(true)
					underside = underside or middle.Y < -h.Y
					side = side or math.abs(middle.X) > h.X or math.abs(middle.Z) > h.Z
				end
			end
			t.expect(underside and side).toBe(true)
			rims += 1
		end
		t.expect(rims >= #Heartwood.CROWN.limbs).toBe(true)
	end)

	t.test("Heartwood gold stays off walls and covers all sides of the trunk", function()
		for _, p in parts(hw:FindFirstChild("Walls") :: Instance) do
			t.expect(string.match(p.Name, "^Seam") == nil).toBe(true)
			t.expect(p.Material == Enum.Material.Neon).toBe(false)
		end
		local sectors = { 0, 0, 0, 0 }
		for _, p in parts(tree) do
			local offset = p.Position - HL.TREE
			if string.match(p.Name, "^Seam") and offset.Y < Heartwood.TREE.split * Heartwood.TREE_SCALE * 0.7 then
				local sector = math.floor((math.atan2(offset.Z, offset.X) + math.pi) * 2 / math.pi) % 4 + 1
				sectors[sector] += 1
			end
		end
		for _, count in sectors do
			t.expect(count >= 2).toBe(true)
		end
	end)

	t.test("Heartwood buttress veins enter the trunk and stay on their first bevel", function()
		local bark: { BasePart } = {}
		for _, p in parts(tree) do
			if string.match(p.Name, "^Trunk") or string.match(p.Name, "^Bark") then
				table.insert(bark, p)
			end
		end
		local issues: { string } = {}
		for _, fin in roots:GetChildren() do
			if not string.match(fin.Name, "^Buttress%d+$") then
				continue
			end
			local side = if fin:GetAttribute("VeinSide") == 1 then "R" else "L"
			local vein = fin:FindFirstChild(`Vein1{side}`)
			local bevel = fin:FindFirstChild(`Bevel1{side}`)
			if not (vein and vein:IsA("BasePart") and bevel and bevel:IsA("BasePart")) then
				table.insert(issues, `{fin.Name} missing inner vein or bevel`)
				continue
			end
			local inner = vein.CFrame:PointToWorldSpace(Vector3.new(0, 0, vein.Size.Z / 2))
			local joined = false
			for _, part in bark do
				if inside(part, inner, -0.1) then
					joined = true
					break
				end
			end
			if not joined then
				table.insert(issues, `{fin.Name} vein starts outside the trunk`)
			end
			local slope = bevel.Size.Y / bevel.Size.Z
			for _, x in { -1, 1 } do
				for _, z in { -1, 1 } do
					local corner = vein.CFrame:PointToWorldSpace(Vector3.new(x, 1, z) * (vein.Size / 2))
					local p = bevel.CFrame:PointToObjectSpace(corner)
					local proud = (p.Y - p.Z * slope) / math.sqrt(1 + slope ^ 2)
					if
						proud <= 0
						or proud > 0.05
						or math.abs(p.X) > bevel.Size.X / 2 + 0.03
						or math.abs(p.Z) > bevel.Size.Z / 2 + 0.03
					then
						table.insert(issues, `{fin.Name} floating corner: relief {proud}`)
					end
				end
			end
		end
		t.expect(table.concat(issues, "\n")).toBe("")
	end)

	-- AC3 ------------------------------------------------------------------------------------------------

	t.test("owner 2026-12-09: buttress roots at the trunk, massive field roots with crossings, no slabs", function()
		local bad: { string } = {}
		-- 5-7 buttress fins, each different: tallest where it joins the trunk (25-70), 4-9 thick there, its
		-- foot 35-110 out from the trunk's face; at least one forks
		local fins, forks = 0, 0
		local seen: { [string]: boolean } = {}
		for _, m in roots:GetChildren() do
			if not string.match(m.Name, "^Buttress%d+$") then
				continue
			end
			fins += 1
			local top, thick, out = m:GetAttribute("Top"), m:GetAttribute("Thick"), m:GetAttribute("Out")
			if not (type(top) == "number" and top >= 25 and top <= 70) then
				table.insert(bad, `{m.Name} top {top}`)
			end
			if not (type(thick) == "number" and thick >= 4 and thick <= 9) then
				table.insert(bad, `{m.Name} thick {thick}`)
			end
			if not (type(out) == "number" and out >= 35 and out <= 110) then
				table.insert(bad, `{m.Name} foot {out} out`)
			end
			local key = `{top}/{out}`
			if seen[key] then
				table.insert(bad, `{m.Name} repeats another fin ({key})`)
			end
			seen[key] = true
			if m:FindFirstChild("ForkBody1") or m:FindFirstChild("ForkSlope1") then
				forks += 1
			end
			-- owner 2026-12-10 ("where is the thickening of the roots near the trunk?"; build 69, image 43: "it
			-- should be wide at the trunk"): at the trunk the fin is 16-32 studs across, 2.5+ times its outer
			-- thickness (Flare: its width there)
			local flare = m:GetAttribute("Flare")
			if
				not (
					type(flare) == "number"
					and type(thick) == "number"
					and flare >= 16
					and flare <= 32
					and flare >= 2.5 * thick
				)
			then
				table.insert(bad, `{m.Name} flare {flare} at the trunk (thick {thick})`)
			end
			-- (build 69, image 43) and it tapers all the way out: narrower at every point than the last, its
			-- foot matching the next log instead of pinching to a point (owner 2026-12-12)
			local i = tonumber(string.match(m.Name, "%d+")) :: number
			local az = Heartwood.buttressBearings()[i]
			local prof = Heartwood.buttressProfile(Heartwood.BUTTRESSES[i], Vector3.new(math.cos(az), 0, math.sin(az)))
			for j = 3, #prof.widths do
				if prof.widths[j] > prof.widths[j - 1] - 0.5 then
					table.insert(bad, `{m.Name} widens at point {j}: {prof.widths[j - 1]} -> {prof.widths[j]}`)
				end
			end
			if prof.widths[#prof.widths] > prof.widths[2] * 0.65 then
				table.insert(bad, `{m.Name} foot {prof.widths[#prof.widths]} of {prof.widths[2]} at the trunk`)
			end
			-- only bark: bodies and their sloped tops, the flare's shoulders, bevels and crests, the bark relief,
			-- veins, moss, rootlets (not solid) and fungus shelves: no flat collars or
			-- slabs on top
			for _, d in m:GetChildren() do
				if d:IsA("BasePart") then
					local ok = string.match(d.Name, "^Fork") and string.sub(d.Name, 5) or d.Name
					if
						not (
							string.match(ok, "^Body%d+$")
							or string.match(ok, "^Slope%d+$")
							or string.match(ok, "^Shoulder%d+[RL]Body$")
							or string.match(ok, "^Shoulder%d+[RL]Slope$")
							or string.match(ok, "^Bevel%d+[RL]%d?$")
							or string.match(ok, "^Crest%d+[RL]$")
							or string.match(ok, "^Ridge%d+[RL]$")
							or string.match(ok, "^Plate%d+[RL]$")
							or string.match(ok, "^Vein")
							or string.match(ok, "^Moss%d+[ABC]$")
							or string.match(ok, "^Rootlet%d+[AB]$") and not (d :: BasePart).CanCollide
							-- (Studio B69, A4.1: upright bark slabs on the flanks, not solid: nothing on top)
							or string.match(ok, "^Bark%d+[RL]$") and not (d :: BasePart).CanCollide and (d :: BasePart).CFrame.UpVector.Y > 0.99
							-- (Studio B69, A2: the invisible solid guard over a tip, Heartwood.TIP_GUARD)
							or ok == "TipGuard" and (d :: BasePart).Transparency >= 1 and (d :: BasePart).CanCollide
						)
					then
						table.insert(bad, `{m.Name}.{d.Name}: not a fin's piece`)
					end
				elseif not (d:IsA("Model") and string.match(d.Name, "^Shelf%d+$")) then
					table.insert(bad, `{m.Name}.{d.Name}: not a fin's piece`)
				end
			end
			-- the top edge is one smooth slope: each segment's edge goes on from the last one's lower end
			-- (no stair-steps)
			for _, prefix in { "", "Fork" } do
				local j = 1
				while m:FindFirstChild(`{prefix}Slope{j + 1}`) do
					local w0 = m:FindFirstChild(`{prefix}Slope{j}`)
					local w1 = m:FindFirstChild(`{prefix}Slope{j + 1}`) :: BasePart
					if w0 and w0:IsA("BasePart") then
						local lowEnd = w0.CFrame * Vector3.new(0, -w0.Size.Y / 2, -w0.Size.Z / 2)
						local l = w1.CFrame:PointToObjectSpace(lowEnd)
						local edge = -w1.Size.Y / 2 + w1.Size.Y * (l.Z + w1.Size.Z / 2) / w1.Size.Z
						if math.abs(l.Z) > w1.Size.Z / 2 + 0.05 or math.abs(l.Y - edge) > 0.3 then
							table.insert(bad, `{m.Name}: step {l.Y - edge} from {w0.Name} to {w1.Name}`)
						end
					end
					j += 1
				end
			end
		end
		t.expect(`fins {fins}: {fins >= 5 and fins <= 7}`).toBe(`fins {fins}: true`)
		t.expect(forks >= 1).toBe(true)
		-- the field roots: half-buried bevelled logs 5.4-21 wide, each diving under the snow somewhere past its
		-- buttress (a crossing), across the field; the wall roots: no zig-zag up the face
		local field, wall = 0, 0
		for _, m in roots:GetChildren() do
			if string.match(m.Name, "^SurfaceRoot%d+$") then
				field += 1
				local dives = 0
				for _, d in m:GetChildren() do
					local j = tonumber(string.match(d.Name, "^Log(%d+)$"))
					if j and d:IsA("BasePart") then
						local bevel = m:FindFirstChild(`{d.Name}BevelR`) :: BasePart?
						local w = d.Size.X + if bevel then 2 * (bevel.Size.Z - 0.15) else 0
						if w < 5.4 or w > 21 then
							table.insert(bad, `{m.Name}.{d.Name} {w} wide`)
						end
						local topLine = d.CFrame * CFrame.new(0, d.Size.Y / 2, 0)
						local ends = {
							(topLine * Vector3.new(0, 0, d.Size.Z / 2)).Y,
							(topLine * Vector3.new(0, 0, -d.Size.Z / 2)).Y,
						}
						if j >= 2 and math.min(ends[1], ends[2]) < 0 then
							dives += 1
						end
					end
				end
				if dives == 0 then
					table.insert(bad, `{m.Name}: no crossing`)
				end
			elseif string.match(m.Name, "^WallRoot%d+$") then
				wall += 1
				local base = m:FindFirstChild("Climb1")
				if base and base:IsA("BasePart") then
					local foot = base.CFrame * Vector3.new(0, base.Size.Y / 2, base.Size.Z / 2)
					if foot.Y >= 0 then
						table.insert(bad, `{m.Name}: exposed foot at {foot.Y}`)
					end
				end
				if not m:FindFirstChild("Branch1") or not m:FindFirstChild("Branch2") then
					table.insert(bad, `{m.Name}: incomplete fork`)
				end
				for k = 1, 4 do
					local c0, c1 = m:FindFirstChild(`Climb{k}`), m:FindFirstChild(`Climb{k + 1}`)
					if c0 and c1 and c0:IsA("BasePart") and c1:IsA("BasePart") then
						if c1.Size.X >= c0.Size.X then
							table.insert(bad, `{m.Name}: no taper after Climb{k}`)
						end
						local turn =
							math.deg(math.acos(math.clamp(c0.CFrame.LookVector:Dot(c1.CFrame.LookVector), -1, 1)))
						if turn > 40 then
							table.insert(bad, `{m.Name}: Climb{k} to Climb{k + 1} turns {turn} degrees`)
						end
					else
						table.insert(bad, `{m.Name}: missing Climb{k} or Climb{k + 1}`)
					end
				end
			end
		end
		t.expect(`field roots {field}: {field >= 6}`).toBe(`field roots {field}: true`)
		t.expect(wall > 0).toBe(true)
		if #bad > 0 then
			error(table.concat(bad, "\n", 1, math.min(#bad, 20)))
		end
	end)

	-- The drapes curl over the crest. A flat strip and two upright end boards
	-- can still pass a walkability check, so inspect the visible ridge itself.
	t.test("Heartwood wall roots roll over the crest and taper on the far side", function()
		local surfaces = parts(hw:FindFirstChild("Walls") :: Instance)
		for _, p in parts(scar:FindFirstChild("Walls") :: Instance) do
			table.insert(surfaces, p)
		end
		for i, spec in Heartwood.WALL_ROOTS do
			if not spec.drape then
				continue
			end
			local m = roots:FindFirstChild(`WallRoot{i}`)
			if not m and spec.side == "gate" and roots:GetAttribute(`WallRootSkip{i}`) then
				continue -- the Scar's floor is occupied
			end
			assert(m, `missing drape {i}`)
			local neck = m:FindFirstChild("Climb5") :: BasePart
			local direction = neck.CFrame.LookVector
			local width = math.huge
			assert(not m:FindFirstChild("Over"), `{m.Name} has a board across the wall`)
			local tine1 = m:FindFirstChild("Tine1")
			local tine2 = m:FindFirstChild("Tine2")
			assert(
				tine1 and tine1:IsA("WedgePart") and tine2 and tine2:IsA("WedgePart"),
				`{m.Name} missing fork on the crest`
			)
			assert(
				not tine1.CanCollide and not tine2.CanCollide and tine2.Size.Z < tine1.Size.Z,
				`{m.Name} bad crest fork`
			)
			assert(tine2.CFrame.RightVector.Y < -0.15, `{m.Name} crest fork does not dive into the snow`)
			local n = if spec.side == "gate" then 13 else 10
			for j = 1, n do
				local a, b = m:FindFirstChild(`Wrap{j}`), m:FindFirstChild(`Wrap{j}BevelR`)
				assert(a and a:IsA("WedgePart") and b and b:IsA("WedgePart"), `{m.Name} incomplete turn {j}`)
				assert(not a.CanCollide and not b.CanCollide, `{m.Name} climbable turn {j}`)
				local nextDir = a.CFrame.RightVector
				local bend = math.deg(math.acos(math.clamp(direction:Dot(nextDir), -1, 1)))
				assert(bend <= 40, `{m.Name} turn {j} bends {bend} degrees`)
				assert(a.Size.Z + b.Size.Z < width, `{m.Name} turn {j} does not taper`)
				-- Both cheeks can touch the wall, but their shared high edge
				-- must stay exposed until the last, deliberately buried tip.
				if j < n then
					local margin = if j >= 2 and j <= 7 then 0.75 else 0.25
					for sample = -2, 2 do
						local ridge = a.CFrame * Vector3.new(a.Size.X * sample / 4, a.Size.Y / 2, a.Size.Z / 2)
						for _, p in surfaces do
							if p.Transparency < 1 and inside(p, ridge, margin) then
								error(`{m.Name} ridge {j} sinks into {p.Name} at {ridge}`)
							end
						end
					end
				end
				if j >= 2 and j <= 7 then
					-- Even bevelled planks can have a modest slope. Limit each facet
					-- to a third of the wall and require a bend in plan at the crest.
					assert(a.Size.X <= HL.WALL_THICK / 3 + 0.4, `{m.Name} long board at turn {j}`)
					assert(a.Size.Z + b.Size.Z < 4.1, `{m.Name} broad cuff at turn {j}`)
					if j == 4 then
						local incoming = Vector3.new(direction.X, 0, direction.Z).Unit
						local outgoing = Vector3.new(nextDir.X, 0, nextDir.Z).Unit
						assert(incoming:Dot(outgoing) < 0.97, `{m.Name} straight across the snow`)
					end
					if j <= 3 then
						assert(nextDir.Y > 0.1, `{m.Name} flat inner crest {j}`)
					else
						assert(nextDir.Y < -0.03, `{m.Name} flat outer crest {j}`)
					end
				end
				if j == n and spec.side == "gate" then
					local tip = a.CFrame * (a.Size * 0.5)
					assert(tip.Y < 0, `{m.Name} exposed tip at {tip.Y}`)
				end
				direction, width = nextDir, a.Size.Z + b.Size.Z
			end
		end
	end)

	-- Studio QA of build 60 (A5, FAIL): a player walked up Buttress3's top edge from the snow to 58 studs
	-- with no jump (Humanoid.MaxSlopeAngle is not set anywhere in the game: the engine's 89). Heartwood.climb
	-- (the method: docs/notes/RADIANT-SCAR-147.md "Heartwood flare") finds every standing spot on a 1-stud
	-- grid and floods them from the snow: no buttress spot is reached by walking, nor with base-speed jumps.
	-- Studio QA of build 66 (A-1): at Boots level 8 (a running jump of 13 studs) a shard of the shrine's
	-- curtain carried a player onto Buttress6 and the grove onto Buttress4: nor with those jumps (CLIMB.fast).
	t.test("Studio QA of build 60: no way up a buttress from the snow, walking or jumping at base speed", function()
		local bad = {}
		local ways: { { jumps: boolean, hop: number? } } =
			{ { jumps = false }, { jumps = true }, { jumps = true, hop = Heartwood.CLIMB.fast } }
		for _, way in ways do
			local jumps, hop = way.jumps, way.hop
			local c = Heartwood.climb(hw, jumps, hop)
			for i in Heartwood.BUTTRESSES do
				local g = c.groups[`Buttress{i}`]
				t.expect(g ~= nil and g.spots > 0).toBe(true)
				if g and g.reached > 0 then
					table.insert(
						bad,
						`{if hop then `hop {hop}` elseif jumps then "jumps" else "walk"}: Buttress{i} {g.reached} of {g.spots} spots, {g.entry or "?"}`
					)
				end
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- Studio B69 (A2, High): 8 of 63 bot running jumps at the fins' true tips of build 69 ended standing on a
	-- fin (feet 10.8-12.0; the collision solver pops a character up at a narrow end of overlapping pieces),
	-- while the climb check said 0. The check now adds CLIMB.pop to a jump within CLIMB.popNear of a tip:
	-- with the tip guards switched off (build 69's tips) it must find the way up, and every fin and fork
	-- carries its guard (invisible, solid, up to TIP_GUARD.top over its tip).
	t.test(
		"Studio B69 A2: an invisible guard over every fin's tip; without them the climb check finds the pop",
		function()
			local G = Heartwood.TIP_GUARD
			local guards: { BasePart } = {}
			for i in Heartwood.BUTTRESSES do
				local bm = roots:FindFirstChild(`Buttress{i}`) :: Model
				for _, pair in { { "TipGuard", "Tip" }, { "ForkTipGuard", "ForkTip" } } do
					local guard = bm:FindFirstChild(pair[1]) :: BasePart?
					local tip = bm:GetAttribute(pair[2])
					if pair[1] == "TipGuard" or guard or tip then
						t.expect(`Buttress{i} {pair[1]} {guard ~= nil} {typeof(tip)}`)
							.toBe(`Buttress{i} {pair[1]} true Vector3`)
						local g = guard :: BasePart
						table.insert(guards, g)
						t.expect(`{g.Name} {g.Transparency} {g.CanCollide}`).toBe(`{g.Name} 1 true`)
						t.expect(g.Position.Y + g.Size.Y / 2 >= G.top - 0.01).toBe(true)
						-- over the tip at the fin's height there (the guard starts 0.5 under the top)
						local at = tip :: Vector3
						local bottom = g.Position.Y - g.Size.Y / 2
						t.expect(`{pair[1]}{i} holds its tip {inside(g, Vector3.new(at.X, bottom + 0.6, at.Z), 0.01)}`)
							.toBe(`{pair[1]}{i} holds its tip true`)
					end
				end
			end
			for _, g in guards do
				g.CanCollide = false
			end
			local ok, c = pcall(Heartwood.climb, hw, true)
			for _, g in guards do
				g.CanCollide = true
			end
			if not ok then
				error(c, 0)
			end
			local reached = 0
			for i in Heartwood.BUTTRESSES do
				local grp = (c :: any).groups[`Buttress{i}`]
				if grp and grp.reached > 0 then
					reached += 1
				end
			end
			t.expect(`fins reached without the guards: {reached > 0}`).toBe("fins reached without the guards: true")
		end
	)

	-- Owner 2026-12-10, image 50 ("why does a part of the root seem to be missing? ... it does not look like it
	-- goes smoothly under the ground, it looks as if it is just cut off"): every fin's and fork's last piece
	-- ends under the snow (its outer end's top at most 0.5 over the ground), the dive is never solid (no slope
	-- to walk up), and a field root out of a fin starts in the fin's dive (no snow between them).
	t.test(
		"owner image 50: every fin dives into the snow with no end face above it, its field root out of the dive",
		function()
			local D = Heartwood.FOOT_DIVE
			local bad = {}
			for i in Heartwood.BUTTRESSES do
				local bm = roots:FindFirstChild(`Buttress{i}`) :: Model
				for _, prefix in { "", "Fork" } do
					local last = 0
					local bySeg: { [number]: { BasePart } } = {}
					for _, d in bm:GetChildren() do
						local j = string.match(d.Name, `^{prefix}Body(%d+)$`)
							or string.match(d.Name, `^{prefix}Slope(%d+)$`)
						if j and d:IsA("BasePart") then
							local n = tonumber(j) :: number
							last = math.max(last, n)
							bySeg[n] = bySeg[n] or {}
							table.insert(bySeg[n], d)
						end
					end
					if last == 0 then
						t.expect(prefix).toBe("Fork") -- every fin has its pieces; a fork may not exist
						continue
					end
					for _, p in bySeg[last] do
						t.expect(p.CFrame.UpVector.Y > 0.999).toBe(true)
						-- the outer end's top: a wedge's front edge is its bottom, a block's end is its top
						local top = if p:IsA("WedgePart")
							then p.Position.Y - p.Size.Y / 2
							else p.Position.Y + p.Size.Y / 2
						if top > 0.5 then
							table.insert(bad, `Buttress{i} {p.Name}: outer end's top {string.format("%.2f", top)}`)
						end
						if p.CanCollide then
							table.insert(bad, `Buttress{i} {p.Name}: the dive is solid`)
						end
					end
					local diveEnd = bm:GetAttribute(if prefix == "" then "DiveEnd" else "ForkDiveEnd")
					t.expect(`Buttress{i}{prefix} {typeof(diveEnd)}`).toBe(`Buttress{i}{prefix} Vector3`)
					t.expect((diveEnd :: Vector3).Y < 0).toBe(true)
				end
				local diveEnd = bm:GetAttribute("DiveEnd") :: Vector3
				for _, sm in roots:GetChildren() do
					if sm:GetAttribute("Fin") == i then
						local start = sm:GetAttribute("Start") :: Vector3
						local last = 0
						for _, child in bm:GetChildren() do
							last = math.max(last, tonumber(string.match(child.Name, "^Slope(%d+)$")) or 0)
						end
						local endWidth = (bm:FindFirstChild(`Slope{last}`) :: BasePart).Size.X
						local first = sm:FindFirstChild("Log1") :: BasePart
						local bevel = sm:FindFirstChild("Log1BevelR") :: BasePart?
						local width = first.Size.X + if bevel then 2 * (bevel.Size.Z - 0.15) else 0
						if width > endWidth + 0.05 or width < endWidth * 0.76 then
							table.insert(bad, `{sm.Name} width jumps from {endWidth} to {width}`)
						end
						for _, side in { "L", "R" } do
							local seam = bm:FindFirstChild(`Vein{last - D.pieces + 1}{side}`) :: BasePart
							t.expect(seam.Material).toBe(Enum.Material.Neon)
							t.expect(seam.Color).toBe(Color3.fromRGB(255, 201, 63))
						end
						local gap = Vector3.new(start.X - diveEnd.X, 0, start.Z - diveEnd.Z).Magnitude
						if gap > D.overlap + 0.05 or start.Y > 0.05 then
							table.insert(
								bad,
								`{sm.Name}: starts {string.format("%.2f", gap)} from Buttress{i}'s dive end`
							)
						end
					end
				end
			end
			if #bad > 0 then
				error(table.concat(bad, "\n"))
			end
		end
	)

	t.test("SCAR-05 AC3 the court is level and clear of props and parts", function()
		local court = hw:FindFirstChild(Heartwood.COURT_NAME) :: Instance
		local plaza = court:FindFirstChild("Plaza") :: BasePart
		t.expect(plaza.CFrame.UpVector.Y > 0.9999).toBe(true)
		local c = HL.COURT.centre
		local rad = HL.COURT.radius
		t.expect(math.abs(plaza.Position.Y + plaza.Size.Y / 2 - Heartwood.COURT_TOP) < 0.01).toBe(true)
		-- the plaza covers the court's middle; the Great Ice's ray finds its floor there
		t.expect(inside(plaza, Vector3.new(c.X, plaza.Position.Y, c.Z), 0)).toBe(true)
		-- nothing solid or visible stands in the court at ankle, waist or head height (the crown is far above)
		local cand: { BasePart } = {}
		for _, p in parts(root) do
			if not p:IsDescendantOf(court) and not Bounds.isBoundary(p) and p.Transparency < 0.95 then
				local a, b = Bounds.aabb(p)
				if a.X < c.X + rad and b.X > c.X - rad and a.Z < c.Z + rad and b.Z > c.Z - rad and a.Y < 8 then
					table.insert(cand, p)
				end
			end
		end
		local bad: { [string]: boolean } = {}
		local top = Heartwood.COURT_TOP
		for x = -rad, rad, 2 do
			for z = -rad, rad, 2 do
				if x * x + z * z <= rad * rad then
					for _, y in { top + 0.3, top + 2.5, top + 5.5 } do
						local q = Vector3.new(c.X + x, y, c.Z + z)
						for _, p in cand do
							if inside(p, q, 0) then
								bad[p:GetFullName()] = true
							end
						end
					end
				end
			end
		end
		local list = {}
		for k in bad do
			table.insert(list, k)
		end
		table.sort(list)
		if #list > 0 then
			error(`in the court: {table.concat(list, ", ", 1, math.min(#list, 12))}`)
		end
		-- no decor prop's pivot within the court (with room for its footprint)
		for _, d in (hw:FindFirstChild("Dressing") :: Instance):GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil then
				t.expect(flatDist(d:GetPivot().Position, c) > rad + 3).toBe(true)
			end
		end
	end)

	-- AC4 ------------------------------------------------------------------------------------------------

	t.test("SCAR-05 AC4 the field: 16 blocks of the Scar's tables land in the clearings", function()
		local folder = hw:FindFirstChild("Field") :: Instance
		t.expect(CollectionService:HasTag(folder, HL.FIELD_TAG)).toBe(true)
		t.expect(CollectionService:HasTag(folder, "IceField")).toBe(false)
		t.expect(folder:GetAttribute("Part")).toBe(HL.PART)
		t.expect(HL.PART).toBe("inner")
		t.expect(folder:GetAttribute("Blocks")).toBe(HL.FIELD_BLOCKS)
		t.expect(HL.FIELD_BLOCKS).toBe(16)
		local field = IceSpawnLogic.fromAttributes(folder:GetAttributes())
		t.expect(field ~= nil).toBe(true)
		t.expect(field.biome).toBe(HL.ZONE)
		field.keepOut = function(p: Vector3, radius: number): boolean
			return not HL.fieldSpot(p, radius)
		end
		-- Systems/Ice's engine query: anything but the ground, the path and placed blocks blocks a spot
		local solid: { { lo: Vector3, hi: Vector3 } } = {}
		for _, p in parts(hw) do
			if
				p.CanCollide
				and not Bounds.isBoundary(p)
				and not under(p, "Ground", hw)
				and not under(p, "Path", hw)
			then
				local lo, hi = Bounds.aabb(p)
				table.insert(solid, { lo = lo, hi = hi })
			end
		end
		local placed: { { lo: Vector3, hi: Vector3 } } = {}
		local function blocked(cf: CFrame, size: Vector3): boolean
			local probe = Instance.new("Part")
			probe.Size = size
			probe.CFrame = cf
			local lo, hi = Bounds.aabb(probe)
			probe:Destroy()
			for _, list in { solid, placed } do
				for _, b in list do
					if
						lo.X < b.hi.X
						and hi.X > b.lo.X
						and lo.Y < b.hi.Y
						and hi.Y > b.lo.Y
						and lo.Z < b.hi.Z
						and hi.Z > b.lo.Z
					then
						return true
					end
				end
			end
			return false
		end
		local rng = Random.new(147)
		-- owner 2026-12-09: every block is a walk from the gate (a reached cell beside its footprint)
		local walk = Heartwood.walkability(hw)
		local counts: { [string]: number } = {}
		local others = {}
		local rootParts = parts(roots)
		local n = 0
		for _ = 1, HL.FIELD_BLOCKS do
			local cls = IceSpawnLogic.pickClass(HL.ZONE, counts, rng)
			-- the zone's block shape at a pet size from small to big (before it grows round its pet)
			local size = IceLogic.shapeSize(HL.ZONE, 0.8 + rng:NextNumber() * 0.8)
			-- a slot that finds no place tries again the next second (IceSpawnLogic.TRIES): three tries
			-- each. Owner 2026-12-09, the three-times tree at the centre keeps 120 studs round it clear, so
			-- one try alone came up short on 4 of 40 seeds (14 of 16 at worst) and two filled all 40; with
			-- build 56's buttresses and field roots one try comes up short on 16 of 40 (13 at worst), two on
			-- 2 of 40 (15 at worst) and three fill all 40 (tools/sim/heartwood_field_capacity.luau,
			-- docs/notes/RADIANT-SCAR-147.md): a slot fills within 2 s
			local cf = IceSpawnLogic.find(field, cls, size, others, {}, rng, blocked)
			for _ = 1, 2 do
				if not cf then
					cf = IceSpawnLogic.find(field, cls, size, others, {}, rng, blocked)
				end
			end
			if cf then
				n += 1
				counts[cls] = (counts[cls] or 0) + 1
				local p = cf.Position
				local r = IceSpawnLogic.footprint(size)
				t.expect(flatDist(p, HL.COURT.centre) >= HL.COURT.radius + r).toBe(true)
				t.expect(flatDist(p, HL.TREE) >= HL.ROOT_REACH + r).toBe(true)
				t.expect(HL.inRect(HL.RECT, p.X, p.Z)).toBe(true)
				t.expect(`block at ({math.floor(p.X)}, {math.floor(p.Z)}) reached: {walk.near(p, r + 3)}`)
					.toBe(`block at ({math.floor(p.X)}, {math.floor(p.Z)}) reached: true`)
				for _, rp in rootParts do
					local hit = inside(rp, p + Vector3.new(0, 1, 0), r)
					t.expect(`{rp:GetFullName()}: {hit}`).toBe(`{rp:GetFullName()}: false`)
				end
				table.insert(others, { pos = p, gap = IceSpawnLogic.band(cls).gap })
				local probe = Instance.new("Part")
				probe.Size = size
				probe.CFrame = cf * CFrame.new(0, size.Y / 2, 0)
				local lo, hi = Bounds.aabb(probe)
				probe:Destroy()
				table.insert(placed, { lo = lo, hi = hi })
			end
		end
		t.expect(`placed {n}`).toBe(`placed {HL.FIELD_BLOCKS}`)
		-- the keep-out rejects the court and the roots for any footprint
		t.expect(IceSpawnLogic.reject(field, "small", HL.COURT.centre, 2, {}, {}) ~= nil).toBe(true)
	end)

	-- AC5 and the Great Ice contract ----------------------------------------------------------------------

	t.test("SCAR-05 AC5 the Heartwood keeps its budget", function()
		local b = Heartwood.budget(hw)
		local cap = Heartwood.BUDGET
		local ok = b.parts <= cap.parts
			and b.tree <= cap.tree
			and b.lights <= cap.lights
			and b.emitters <= cap.emitters
			and b.neon <= cap.neon
			and b.materials <= cap.materials
		t.expect(
			`parts {b.parts} tree {b.tree} lights {b.lights} emitters {b.emitters} neon {b.neon} materials {b.materials}: {ok}`
		).toBe(
			`parts {b.parts} tree {b.tree} lights {b.lights} emitters {b.emitters} neon {b.neon} materials {b.materials}: true`
		)
		-- owner 2026-12-09 (the grove, the roots through the zone, the golden aura and veins; reasons in
		-- world/Heartwood BUDGET and docs/notes/RADIANT-SCAR-147.md)
		t.expect(cap.parts).toBe(3000)
		t.expect(cap.tree).toBe(450)
		t.expect(cap.lights).toBe(9)
		t.expect(cap.emitters).toBe(8)
		t.expect(cap.neon).toBe(125)
		t.expect(cap.materials).toBe(8)
	end)

	t.test("owner 2026-12-09: passages through the zone: the gate reaches the court and the field", function()
		local w = Heartwood.walkability(hw)
		t.expect(w.court).toBe(true)
		-- every clearing a block can stand in is a walk from the gate, but for a few cells in corners
		-- between roots and walls (no block fits there: the field test below lands all 16 in reach)
		t.expect(`field {w.fieldReached} / {w.fieldOpen}: {w.fieldReached >= w.fieldOpen * 0.99}`)
			.toBe(`field {w.fieldReached} / {w.fieldOpen}: true`)
	end)

	t.test("owner 2026-12-09: the golden aura: tagged emitters with a low rate, shafts, no round parts", function()
		local emitters, shafts = 0, 0
		for _, d in tree:GetDescendants() do
			if d:IsA("ParticleEmitter") and CollectionService:HasTag(d, HL.AURA_TAG) then
				emitters += 1
				local base, low = d:GetAttribute("BaseRate"), d:GetAttribute("LowRate")
				t.expect(type(base) == "number" and type(low) == "number").toBe(true)
				t.expect((low :: number) < (base :: number) and (low :: number) >= 0).toBe(true)
				t.expect(d.Rate).toBe(base)
				-- each fills an invisible box of the tree (no round part)
				local holder = d.Parent :: Part
				t.expect(holder.Transparency).toBe(1)
				t.expect(holder.CanCollide).toBe(false)
				t.expect(holder.Shape).toBe(Enum.PartType.Block)
			elseif d:IsA("Beam") and string.match(d.Name, "^Shaft") then
				shafts += 1
			end
		end
		-- glints, foot motes, falling leaves and the glow pool's haze (Studio QA R2 P06)
		t.expect(emitters).toBe(4)
		t.expect(shafts).toBe(4)
	end)

	t.test("each light shaft opens below a crown face with a clear amber light on its axis", function()
		local solids = parts(tree)
		local function position(a: Attachment): Vector3
			return (a.Parent :: BasePart).CFrame * a.Position
		end
		-- Clip the first 40 studs against all three slabs in the part's local frame.
		-- A thin leaf or rim can pass between discrete sample points.
		local function blocksAxis(p: BasePart, top: Vector3, down: Vector3): boolean
			local origin = p.CFrame:PointToObjectSpace(top)
			local direction = p.CFrame:VectorToObjectSpace(down)
			local lo, hi = 0, 40
			local function clip(x: number, d: number, half: number): boolean
				if math.abs(d) < 1e-7 then
					return math.abs(x) <= half
				end
				local a, b = (-half - x) / d, (half - x) / d
				lo = math.max(lo, math.min(a, b))
				hi = math.min(hi, math.max(a, b))
				return lo <= hi
			end
			return clip(origin.X, direction.X, p.Size.X / 2)
				and clip(origin.Y, direction.Y, p.Size.Y / 2)
				and clip(origin.Z, direction.Z, p.Size.Z / 2)
		end
		for i = 1, 4 do
			local beam = tree:FindFirstChild(`Shaft{i}`, true) :: Beam
			local top = position(beam.Attachment0 :: Attachment)
			local down = (position(beam.Attachment1 :: Attachment) - top).Unit
			local light = tree:FindFirstChild(`CrownLight{i}`, true) :: PointLight
			local lamp = position(light.Parent :: Attachment)
			t.expect((lamp - top - down * Heartwood.UNDER_LIGHT_DROP).Magnitude < EPS).toBe(true)
			t.expect(light.Enabled and light.Range > (lamp - top).Magnitude).toBe(true)
			t.expect(light.Range <= 42 and light.Brightness > 0 and not light.Shadows).toBe(true)
			t.expect(light.Color.R > light.Color.G and light.Color.G > light.Color.B).toBe(true)
			local seated = false
			for _, p in solids do
				if p.Transparency >= 1 then
					continue
				end
				if p.Name:match("^Pad") and inside(p, top + Vector3.yAxis * 0.15, 0) then
					seated = true
				end
				if blocksAxis(p, top, down) or inside(p, lamp, 1) then
					error(`Shaft{i} obscured by {p.Name}`)
				end
			end
			t.expect(seated).toBe(true)
		end
	end)

	t.test("owner 2026-12-09: the Hidden Shrine's bell in the keeper's shrine, its anchor in SecretAnchors", function()
		local anchors = root:FindFirstChild("SecretAnchors")
		if not SecretLogic.ENABLED then
			t.expect(anchors == nil).toBe(true)
			t.expect(hw:FindFirstChild("KeeperShrine", true) == nil).toBe(true)
			return
		end
		t.expect(anchors ~= nil).toBe(true)
		local found = (anchors :: Instance):FindFirstChild(Heartwood.SHRINE_SECRET)
		t.expect(found ~= nil and found:IsA("Configuration")).toBe(true)
		local c = found :: Instance
		t.expect(Heartwood.SHRINE_SECRET).toBe("sec.shrineBell")
		local at = c:GetAttribute("At") :: Vector3
		t.expect(c:GetAttribute("Area")).toBe(HL.ZONE)
		t.expect(c:GetAttribute("Part")).toBe(HL.PART)
		t.expect(c:GetAttribute("Kind")).toBe("KeeperShrine")
		t.expect(c:GetAttribute("Prompt")).toBe(true)
		-- inside the Heartwood's walls
		t.expect(HL.inRect(HL.FACES, at.X, at.Z)).toBe(true)
		-- the prompt: on the bell at the anchor, one verb, no object text, 8 studs, line of sight
		local shrine = hw:FindFirstChild("KeeperShrine", true) :: Model
		local bell = shrine:FindFirstChild("Bell") :: BasePart
		t.expect((bell.Position - at).Magnitude < 0.75).toBe(true)
		local maybe = bell:FindFirstChildWhichIsA("ProximityPrompt")
		t.expect(maybe ~= nil).toBe(true)
		local prompt = maybe :: ProximityPrompt
		t.expect(prompt.ActionText).toBe("Ring")
		t.expect(prompt.ObjectText).toBe("")
		t.expect(prompt.HoldDuration).toBe(0)
		t.expect(prompt.MaxActivationDistance).toBe(8)
		t.expect(prompt.RequiresLineOfSight).toBe(true)
		-- the bell's spot has a floor (the slab) within 3 studs under it, and a player can stand in reach
		local slab = shrine:FindFirstChild("Slab") :: BasePart
		local slabTop = slab.Position.Y + slab.Size.Y / 2
		t.expect(at.Y - slabTop > 0 and at.Y - slabTop <= 3).toBe(true)
		t.expect(Heartwood.walkability(hw).near(at, 9)).toBe(true)
		-- nothing in the Workspace-bound world is named after the secret
		for _, d in hw:GetDescendants() do
			t.expect(string.find(d.Name, "sec.", 1, true) == nil).toBe(true)
		end
		-- no small decor pond (owner 2026-12-09: ponds only in the hub)
		for _, d in hw:GetDescendants() do
			local kind = d:GetAttribute("PropKind")
			t.expect(`{d.Name}: {type(kind) == "string" and string.find(kind, "Pond", 1, true) ~= nil}`)
				.toBe(`{d.Name}: false`)
		end
	end)

	t.test("SCAR-05 the Great Ice contract: stage 1-3 glow parts, petals under a stage-3 part", function()
		local stages: { [number]: number } = {}
		local petals = false
		-- (the world here is detached, so its tags are read per instance, not with GetTagged)
		for _, p in hw:GetDescendants() do
			if CollectionService:HasTag(p, Heartwood.GLOW_TAG) then
				local s = tonumber(p:GetAttribute("Stage")) or 0
				t.expect(s == 1 or s == 2 or s == 3).toBe(true)
				stages[s] = (stages[s] or 0) + 1
				if s == 3 and p:FindFirstChildWhichIsA("ParticleEmitter") then
					petals = true
				end
				if s == 1 then
					t.expect(p:IsDescendantOf(roots)).toBe(true)
					assert(p:IsA("BasePart"))
					if p.Material ~= Enum.Material.Neon then
						local line = p:FindFirstChild("Sap")
						assert(line and line:IsA("Beam"), "unlit root vein " .. p:GetFullName())
						t.expect(line.LightInfluence).toBe(0)
						t.expect(line.Segments).toBe(1)
						assert(line.Attachment0 and line.Attachment1, "incomplete root vein " .. p:GetFullName())
						local length = (line.Attachment0.Position - line.Attachment1.Position).Magnitude
						t.expect(length + EPS >= p.Size.Z).toBe(true)
					end
				else
					t.expect(p:IsDescendantOf(tree)).toBe(true)
				end
			end
		end
		t.expect((stages[1] or 0) > 0 and (stages[2] or 0) > 0 and (stages[3] or 0) > 0).toBe(true)
		t.expect(petals).toBe(true)
	end)

	t.test(
		"Studio QA V38 (2026-12-09): the Scar's crater stands on HeartwoodLayout.CRATER_SIDE in every engine",
		function()
			t.expect(scar:GetAttribute("LandmarkSide")).toBe(HL.CRATER_SIDE)
			local column = scar:FindFirstChild("LightColumn", true) :: Instance
			local part = column:FindFirstChild("Column") :: BasePart
			local side = if part.Position.X < HL.GATE_X then -1 else 1
			t.expect(side).toBe(HL.CRATER_SIDE)
			-- the Scar's entry camera sees the crown from clear air (the beam's crossing is measured by
			-- tools/sim/heartwood_sight and reported, not gated: owner 2026-12-09)
			local ctx = Heartwood.viewContext(root)
			for _, c in Heartwood.cameras(root) do
				if c.name == "scar_entry" then
					local v = Heartwood.farView(ctx, c.cframe)
					t.expect(v.eyeGap >= Heartwood.EYE_CLEAR).toBe(true)
				end
			end
		end
	)

	t.test("Studio QA 2026-12-09: no camera stands in geometry; the fixed views keep their frames clear", function()
		local ctx = Heartwood.viewContext(root)
		local fixed = { "scar_entry", "crater_rim", "heartwood_gate", "court", "buttress_side", "polar_far_end" }
		local seen: { [string]: boolean } = {}
		local bad: { string } = {}
		for _, c in Heartwood.cameras(root) do
			seen[c.name] = true
			local v = Heartwood.farView(ctx, c.cframe)
			if v.eyeGap < Heartwood.EYE_CLEAR then
				table.insert(bad, `{c.name}: eye gap {v.eyeGap}`)
			end
			if table.find(fixed, c.name) and v.nearBlocked > Heartwood.NEAR_SHARE then
				table.insert(bad, `{c.name}: {v.nearBlocked} of its frame blocked near`)
			end
		end
		for _, name in fixed do
			if not seen[name] then
				table.insert(bad, `{name}: missing`)
			end
		end
		-- the decor close-ups: clear eyes; the keeper's shrine (the Hidden Shrine's bell) and a fallen leaf
		-- (D01) among them
		for _, c in Heartwood.decorCameras(root) do
			seen[c.name] = true
			local v = Heartwood.farView(ctx, c.cframe)
			if v.eyeGap < Heartwood.EYE_CLEAR then
				table.insert(bad, `{c.name}: eye gap {v.eyeGap}`)
			end
		end
		t.expect(seen.shrine_close == true).toBe(SecretLogic.ENABLED)
		for _, name in { "leaf_close", "buttress_eye", "bay_view" } do
			if not seen[name] then
				table.insert(bad, `{name}: missing`)
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("owner 2026-12-09: the grove round the tree: clumps in the roots' wedges, shelves on the roots", function()
		local found = hw:FindFirstChild("Grove", true)
		t.expect(found ~= nil).toBe(true)
		local grove = found :: Instance
		local lines = Heartwood.rootLines()
		local bad: { string } = {}
		local props, saplings, shrines = 0, 0, 0
		for _, m in grove:GetChildren() do
			local kind = m:GetAttribute("PropKind")
			if not (m:IsA("Model") and type(kind) == "string" and #parts(m) >= 3) then
				table.insert(bad, `{m.Name}: not a multi-part prop with a PropKind`)
				continue
			end
			props += 1
			local k = kind :: string
			if string.match(k, "^Willow") or string.match(k, "^Rowan") or string.match(k, "^Fir") then
				saplings += 1
			elseif k == "KeeperShrine" then
				shrines += 1
			end
			local p = (m :: Model):GetPivot().Position
			if flatDist(p, HL.TREE) < Heartwood.TRUNK_KEEP then
				table.insert(bad, `{m.Name} at the trunk`)
			end
			if flatDist(p, HL.COURT.centre) < HL.COURT.radius then
				table.insert(bad, `{m.Name} in the court`)
			end
			for _, l in lines do
				local ab = Vector3.new(l.b.X - l.a.X, 0, l.b.Z - l.a.Z)
				local ap = Vector3.new(p.X - l.a.X, 0, p.Z - l.a.Z)
				local u = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
				if (ap - ab * u).Magnitude < l.half then
					table.insert(bad, `{m.Name} on a root`)
				end
			end
		end
		local shelves = 0
		for _, d in roots:GetDescendants() do
			if d:IsA("Model") and string.match(d.Name, "^Shelf%d+$") then
				shelves += 1
			end
		end
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
		t.expect(`grove props {props}: {props >= 10}`).toBe(`grove props {props}: true`)
		t.expect(saplings >= 2).toBe(true)
		t.expect(shrines).toBe(if SecretLogic.ENABLED then 1 else 0)
		-- the walk's lanterns are path furniture (Dressing.Furniture, World.spec checks them)
		local lamps = 0
		local furniture = hw:FindFirstChild("Furniture", true)
		local pieces: { Instance } = if furniture then furniture:GetChildren() else {}
		for _, d in pieces do
			if d:GetAttribute("PropKind") == "Lamp" then
				lamps += 1
			end
		end
		t.expect(lamps).toBe(Heartwood.WALK_LAMPS)
		t.expect(`shelves {shelves}: {shelves >= 3}`).toBe(`shelves {shelves}: true`)
	end)

	t.test("SCAR-05 the six cameras and R13: everything a player can stand on stays in the height band", function()
		local cams = Heartwood.cameras()
		t.expect(#cams).toBe(6)
		t.expect(Biomes.list[Biomes.byId[HL.ZONE].index - 1].id).toBe("polar")
		local highest = -math.huge
		for _, p in parts(hw) do
			if p.CanCollide and not Bounds.isBoundary(p) then
				local a, b = Bounds.aabb(p)
				local cx, cz = (a.X + b.X) / 2, (a.Z + b.Z) / 2
				if HL.inRect(HL.FACES, cx, cz) then
					highest = math.max(highest, b.Y)
				end
			end
		end
		t.expect(highest + 3 + Bounds.REACH_UP < WorldLimits.WALL_TOP).toBe(true)
	end)
end
