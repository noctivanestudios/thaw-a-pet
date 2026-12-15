--!strict
-- The blocky world (owner 2026-12-08, design/owner-input/2026-12-08-no-round-shapes.md: no balls, circles,
-- ovals or cylinders in world models, "rework all"; the map-wide pass of 2026-12-09, BUILD_VERSION 33).
-- Unit: world/RoundLint names every round part and mesh (Ball, Cylinder, round SpecialMesh, CylinderMesh,
-- MeshPart, union) and lets through only what its allowlist holds (owner-approved, none so far); the
-- stepped replacements (Logic/StepRows rows, Kit.wheelPieces, Props.octagon) are blocks and flat wedges
-- that butt. World: a fresh build has no round part in any area and World.lint fails any it would have.
-- Offline: lune run tools/sim/run_specs.luau --dom RoundShapes.spec (the world build needs --dom).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WB = ServerStorage:WaitForChild("WorldBuilders")
local StepRows = require(Shared.Logic.StepRows) :: any

-- Reads a source file (Studio: the ModuleScript's Source in plugin context; offline: the file), or nil.
local function source(instancePath: { string }, file: string): string?
	local okStudio, fromStudio = pcall(function()
		local node: Instance = game
		for _, name in instancePath do
			local child = node:FindFirstChild(name)
			if not child then
				return nil
			end
			node = child
		end
		return (node :: any).Source
	end)
	if okStudio and type(fromStudio) == "string" then
		return fromStudio
	end
	local okFile, fromFile = pcall(function()
		local fs = (require :: any)("@lune/fs")
		return fs.readFile(file)
	end)
	return if okFile and type(fromFile) == "string" then fromFile else nil
end

-- `text` without its comments.
local function code(text: string): string
	return (string.gsub(string.gsub(text, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", ""))
end

-- What makes a client effect round in source: round part shapes, round meshes and round handle
-- adornments, and the classes RoundLint cannot see into.
local ROUND_TOKENS = {
	"PartType.Ball",
	"PartType.Cylinder",
	"MeshType.Sphere",
	"MeshType.Cylinder",
	"MeshType.Head",
	"CylinderMesh",
	"SphereHandleAdornment",
	"CylinderHandleAdornment",
	'"MeshPart"',
	'"SpecialMesh"',
	'"UnionOperation"',
}

local function overlapArea(a: any, b: any): number
	local w = math.min(a.x1, b.x1) - math.max(a.x0, b.x0)
	local d = math.min(a.z1, b.z1) - math.max(a.z0, b.z0)
	return if w > 1e-6 and d > 1e-6 then w * d else 0
end

return function(t: any)
	local okDom = pcall(function()
		local _ = (Instance.new("Model") :: any).PivotTo
	end)

	t.test("StepRows: rows butt, `cover` holds the whole outline, the middle chords stay near it", function()
		local circles = { { x = 0, z = 0, r = 14 }, { x = 11, z = 4, r = 10 }, { x = -9, z = -6, r = 9 } }
		for _, cover in { false, true } do
			local rows = StepRows.of(circles, 2.5, cover)
			t.expect(#rows >= 8).toBe(true)
			for i, a in rows do
				t.expect(a.x1 > a.x0 and a.z1 > a.z0).toBe(true)
				-- on the grid: every row line a multiple of the depth
				local k = a.z0 / 2.5
				t.expect(math.abs(k - math.round(k)) < 1e-6).toBe(true)
				for j = i + 1, #rows do
					t.expect(overlapArea(a, rows[j])).toBe(0)
				end
			end
			for _, c in circles do
				for k = 0, 23 do
					local ang = k * math.pi / 12
					local inside =
						StepRows.inside(rows, c.x + math.cos(ang) * c.r * 0.6, c.z + math.sin(ang) * c.r * 0.6)
					t.expect(inside).toBe(true)
					if cover then
						t.expect(
							StepRows.inside(rows, c.x + math.cos(ang) * c.r * 0.99, c.z + math.sin(ang) * c.r * 0.99)
						)
							.toBe(true)
					end
				end
			end
			-- no row corner farther than one row depth past the outline
			for _, r in rows do
				for _, p in { { r.x0, r.z0 }, { r.x1, r.z0 }, { r.x0, r.z1 }, { r.x1, r.z1 } } do
					local near = math.huge
					for _, c in circles do
						near = math.min(near, math.sqrt((p[1] - c.x) ^ 2 + (p[2] - c.z) ^ 2) - c.r)
					end
					t.expect(near <= 2.5 + 1e-6).toBe(true)
				end
			end
		end
		-- `bridge`: two runs of one row a slit apart are one row with it, two without (P02, the Birch pond)
		local pair = { { x = -5, z = 0, r = 4.9 }, { x = 5, z = 0, r = 4.9 } }
		local apart = StepRows.of(pair, 2, false, 0)
		local joined = StepRows.of(pair, 2, false, 0, 1.5)
		-- rows with their middles at z = +-1 (runs 0.41 apart) join; at z = +-3 (2.25 apart) they stay two
		t.expect(#apart).toBe(#joined + 2)
		local across = 0
		for _, r in joined do
			if r.x0 < 0 and r.x1 > 0 then
				across += 1
			end
		end
		t.expect(across).toBe(2)
		for _, r in apart do
			t.expect(r.x0 < 0 and r.x1 > 0).toBe(false)
		end
		-- a sheet laid on a rim (Props.discs): the rim's rows cover its outline on the grid, the sheet's rows
		-- follow their middles on a grid half a row off, so no side faces share a line and every sheet row
		-- lies inside the rim's rows, even where the rim is only a little wider than the sheet
		for _, case in { { grow = 1.5, depth = 2 }, { grow = 0.4, depth = 4 } } do
			local rim = StepRows.of(
				{ { x = 0, z = 0, r = 10.5 + case.grow }, { x = 7, z = 3, r = 6.5 + case.grow } },
				case.depth,
				true,
				0
			)
			local sheet = StepRows.of(
				{ { x = 0, z = 0, r = 10.5 }, { x = 7, z = 3, r = 6.5 } },
				case.depth,
				false,
				case.depth / 2
			)
			t.expect(#sheet >= 4).toBe(true)
			for _, sh in sheet do
				local k = (sh.z0 - case.depth / 2) / case.depth
				t.expect(math.abs(k - math.round(k)) < 1e-6).toBe(true)
				local held = 0
				for _, r in rim do
					t.expect(math.abs(sh.z0 - r.z0) > 1e-6 and math.abs(sh.z1 - r.z1) > 1e-6).toBe(true)
					held += overlapArea(sh, r)
				end
				t.expect(math.abs(held - (sh.x1 - sh.x0) * (sh.z1 - sh.z0)) < 1e-6).toBe(true)
			end
		end
	end)

	t.test("RoundLint: Ball, Cylinder and round meshes fail, blocks and wedges pass, the allowlist holds", function()
		if not okDom then
			t.skip("needs Instances (Studio, or run_specs --dom)")
		end
		local RoundLint = require(WB:WaitForChild("RoundLint")) :: any
		t.expect(next(RoundLint.ALLOW)).toBe(nil) -- the owner has approved no round world part
		local root = Instance.new("Model")
		root.Name = "World"
		local area = Instance.new("Model")
		area.Name = "Hub"
		area.Parent = root
		local function part(name: string, shape: Enum.PartType?): Part
			local p = Instance.new("Part")
			p.Name = name
			if shape then
				p.Shape = shape
			end
			p.Parent = area
			return p
		end
		part("Block")
		local ball = part("Ball", Enum.PartType.Ball)
		part("Cyl", Enum.PartType.Cylinder)
		local w = Instance.new("WedgePart")
		w.Name = "Wedge"
		w.Parent = area
		local sphere = Instance.new("SpecialMesh")
		sphere.MeshType = Enum.MeshType.Sphere
		sphere.Parent = part("Holder")
		local brick = Instance.new("SpecialMesh")
		brick.MeshType = Enum.MeshType.Brick
		brick.Parent = part("Holder2")
		local mp = Instance.new("MeshPart")
		mp.Name = "Mesh"
		mp.Parent = area
		t.expect(RoundLint.kind(ball)).toBe("Ball")
		t.expect(RoundLint.kind(sphere)).toBe("SpecialMesh:Sphere")
		t.expect(RoundLint.kind(brick)).toBe(nil)
		t.expect(RoundLint.kind(w)).toBe(nil)
		t.expect(RoundLint.pathOf(ball, root)).toBe("Hub/Ball")
		local kinds = {}
		for _, f in RoundLint.check(area, root) do
			t.expect(f.check).toBe("round")
			t.expect(f.severity).toBe("fail")
			table.insert(kinds, f.kind)
		end
		table.sort(kinds)
		t.expect(table.concat(kinds, ",")).toBe("Ball,Cylinder,MeshPart,SpecialMesh:Sphere")
		-- an allowlisted path (a pattern) passes, with its reason; nothing else changes
		RoundLint.ALLOW["Hub/Ba%a+"] = "test only"
		local ok, err = pcall(function()
			t.expect(RoundLint.allowed(ball, root)).toBe("test only")
			t.expect(#RoundLint.check(area, root)).toBe(3)
		end)
		RoundLint.ALLOW["Hub/Ba%a+"] = nil
		if not ok then
			error(err, 0)
		end
		root:Destroy()
	end)

	t.test("stepped replacements: wheels, octagon and polygon are blocks and wedges that butt", function()
		if not okDom then
			t.skip("needs Instances (Studio, or run_specs --dom)")
		end
		local Kit = require(WB:WaitForChild("Kit")) :: any
		local Props = require(WB:WaitForChild("Props")) :: any
		-- a cart wheel: a stepped disc inside its 1.4 square, the planks butting the middle one
		local small = Kit.wheelPieces(1.4, 0.4)
		t.expect(#small).toBe(4)
		t.expect(small[1].suffix).toBe("")
		for _, p in small do
			local c = p.offset.Position
			t.expect(math.abs(c.Y) + p.size.Y / 2 <= 0.7 + 1e-6 and math.abs(c.Z) + p.size.Z / 2 <= 0.7 + 1e-6)
				.toBe(true)
		end
		-- a sheave: eight rim planks of two thicknesses (no shared face where they cross), two spokes
		-- thinner than the rim and than each other, a hub proud of everything
		local big = Kit.wheelPieces(5.5, 0.44, true)
		t.expect(#big).toBe(11)
		local thick: { [number]: number } = {}
		for k = 1, 8 do
			thick[k] = big[k].size.X
		end
		-- faces where pieces cross lie more than CoplanarLint.EPS (0.025) apart: half the thickness difference
		local EPS = 0.025
		for k = 1, 8 do
			t.expect(math.abs(thick[k] - thick[k % 8 + 1]) / 2 > EPS).toBe(true)
		end
		t.expect((thick[1] - big[9].size.X) / 2 > EPS and (big[9].size.X - big[10].size.X) / 2 > EPS).toBe(true)
		t.expect((big[11].size.X - thick[2]) / 2 > EPS).toBe(true)
		-- an octagon: 3 blocks and 4 flat wedges whose top faces tile the octagon's area
		local m = Instance.new("Model")
		local parts =
			Props.octagon(m, "Court", CFrame.new(10, 0, -5), 20, 0.5, 0.3, Color3.new(1, 1, 1), Enum.Material.Pavement)
		t.expect(#parts).toBe(7)
		local area = 0
		for i, p in parts do
			t.expect(p:IsA("Part") or p:IsA("WedgePart")).toBe(true)
			local top = p.Position.Y
				+ math.abs(p.CFrame.UpVector.Y) * p.Size.Y / 2
				+ math.abs(p.CFrame.RightVector.Y) * p.Size.X / 2
				+ math.abs(p.CFrame.LookVector.Y) * p.Size.Z / 2
			t.expect(math.abs(top - 0.5) < 1e-4).toBe(true)
			area += if i <= 3 then p.Size.X * p.Size.Z else p.Size.Y * p.Size.Z / 2
		end
		-- a regular octagon of inradius 20: 8 * 20^2 * tan(22.5 degrees)
		t.expect(math.abs(area - 8 * 400 * math.tan(math.pi / 8)) < 1e-3).toBe(true)
		local poly = Props.polygon(m, "Floor", CFrame.new(), 12, 18, function(k: number): Vector3
			local a = k * math.pi / 6
			return Vector3.new(math.sin(a), 0, -math.cos(a))
		end, 1.9, 0.3, Color3.new(1, 1, 1), Enum.Material.Wood)
		t.expect(#poly).toBe(24)
		local sum = 0
		for _, p in poly do
			t.expect(p:IsA("WedgePart")).toBe(true)
			sum += p.Size.Y * p.Size.Z / 2
		end
		t.expect(math.abs(sum - 12 * 18 * 18 * math.tan(math.pi / 12)) < 1e-3).toBe(true)
		-- a mitred octagonal band (the hub crater's rim, the court's kerb): every point of the band lies in
		-- exactly one piece and no point outside it in any (Studio review 2 2026-12-09, P09: the mitre
		-- triangles lay mirrored, a notch at each outer corner and an overlap at each inner one). A WedgePart
		-- holds the local points with (y + h/2) / h <= (z + d/2) / d: its right angle at (-Y, +Z).
		local function holds(p: BasePart, q: Vector3): boolean
			local l = p.CFrame:PointToObjectSpace(q)
			local h = p.Size / 2
			local e = 1e-6
			if math.abs(l.X) > h.X + e or math.abs(l.Y) > h.Y + e or math.abs(l.Z) > h.Z + e then
				return false
			end
			if p:IsA("WedgePart") then
				return (l.Y + h.Y) / p.Size.Y <= (l.Z + h.Z) / p.Size.Z + e
			end
			return true
		end
		local ringCf = CFrame.new(4, 0, 7) * CFrame.Angles(0, 0.3, 0)
		local ri, ro, band = 9, 11.5, 0.6
		local ring = Props.octagonRing(m, "Rim", ringCf, ri, ro, 0.6, band, function(): Color3
			return Color3.new(1, 1, 1)
		end, Enum.Material.Cobblestone)
		t.expect(#ring).toBe(24)
		local bad: { string } = {}
		for k = 0, 359 do
			local ang = math.rad(k + 0.37)
			-- the octagon's apothem along this direction: r / cos(the angle off the nearest flat's normal)
			local off = (ang + math.pi / 8) % (math.pi / 4) - math.pi / 8
			for _, f in { -0.1, 0.02, 0.25, 0.5, 0.75, 0.98, 1.1 } do
				local rad = (ri + (ro - ri) * f) / math.cos(off)
				local q = ringCf * Vector3.new(math.cos(ang) * rad, 0.6 - band / 2, math.sin(ang) * rad)
				local n = 0
				for _, p in ring do
					if holds(p, q) then
						n += 1
					end
				end
				local want = if f > 0 and f < 1 then 1 else 0
				if n ~= want then
					table.insert(bad, string.format("%d deg, %.2f of the band: %d pieces", k, f, n))
				end
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		m:Destroy()
	end)

	t.test("the map-wide pass: no round part in any area of a fresh world build", function()
		if not okDom then
			t.skip("needs Instances (Studio, or run_specs --dom)")
		end
		local World = require(WB:WaitForChild("World")) :: any
		local RoundLint = require(WB:WaitForChild("RoundLint")) :: any
		local root = World.buildDetached()
		local found: { string } = {}
		for _, d in root:GetDescendants() do
			local kind = RoundLint.kind(d)
			if kind and not RoundLint.allowed(d, root) then
				table.insert(found, `{RoundLint.pathOf(d, root)} ({kind})`)
			end
		end
		if #found > 0 then
			error(`{#found} round part(s):\n{table.concat(found, "\n", 1, math.min(#found, 30))}`)
		end
		-- and World.lint names a round part as a failure of its area (a build error under strict install)
		local hub = root:FindFirstChild("Hub") :: Instance
		local p = Instance.new("Part")
		p.Name = "StrayBall"
		p.Shape = Enum.PartType.Ball
		p.Parent = hub
		local rounds = 0
		for _, f in World.lint(root).hub.fails do
			if f.check == "round" then
				rounds += 1
				t.expect(f.members[1]).toBe("Hub/StrayBall")
			end
		end
		t.expect(rounds).toBe(1)
		root:Destroy()
	end)

	-- SOC-02-AC3 (closing fix 2026-12-10, B1 F5): the comet's head and impact flash were neon Balls and its
	-- shockwave a Cylinder disc, drawn by the client (Effects/CometFall), so no world lint saw them.
	t.test("comet FX (SOC-02-AC3): the fall and impact code names no round shape; every part is CometParts'", function()
		local files = {
			{
				name = "Effects/CometFall",
				path = { "StarterPlayer", "StarterPlayerScripts", "Client", "Effects", "CometFall" },
				file = "src/client/Effects/CometFall.luau",
			},
			{
				name = "Shared/CometParts",
				path = { "ReplicatedStorage", "Shared", "CometParts" },
				file = "src/shared/CometParts.luau",
			},
		}
		local texts: { [string]: string } = {}
		for _, f in files do
			local text = source(f.path, f.file)
			if not text then
				t.skip("needs the sources (Studio plugin context or the offline runner)")
			end
			texts[f.name] = code(text :: string)
		end
		local found: { string } = {}
		for name, text in texts do
			for _, token in ROUND_TOKENS do
				if string.find(text, token, 1, true) then
					table.insert(found, `{name}: {token}`)
				end
			end
		end
		table.sort(found)
		t.expect(table.concat(found, "; ")).toBe("")
		-- the client effect makes no part and sets no shape itself: the lint below covers every part it shows
		local fall = texts["Effects/CometFall"]
		for _, banned in { 'Instance.new("Part")', 'Instance.new("WedgePart")', ".Shape =" } do
			t.expect(`{banned} {string.find(fall, banned, 1, true) == nil}`).toBe(`{banned} true`)
		end
		for _, needed in { "CometParts.head(", "CometParts.flash(", "CometParts.ring(", "CometParts.burst(" } do
			t.expect(`{needed} {string.find(fall, needed, 1, true) ~= nil}`).toBe(`{needed} true`)
		end
	end)

	t.test("comet FX (SOC-02-AC3): head, flash, shockwave and burst are blocks; RoundLint finds nothing", function()
		if not okDom then
			t.skip("needs Instances (Studio, or run_specs --dom)")
		end
		local RoundLint = require(WB:WaitForChild("RoundLint")) :: any
		local CometParts = require(Shared:WaitForChild("CometParts")) :: any
		local CometFallLogic = require(Shared.Logic.CometFallLogic) :: any
		local FX = CometFallLogic.FX
		local root = Instance.new("Model")
		root.Name = "World"
		local folder = Instance.new("Folder")
		folder.Name = "CometFx"
		folder.Parent = root
		local at = Vector3.new(40, 2, -60)
		local face = (at - Vector3.new(160, 260, 30)).Unit
		local head = CometParts.head(folder)
		head.CFrame = CometParts.headFrame(at + Vector3.new(0, 100, 0), face)
		local flash = CometParts.flash(folder, at)
		local frame = CometParts.ringFrame(at, face)
		local bars = CometParts.ring(folder, frame)
		CometParts.burst(folder, at)
		-- the lint the world uses: no round part or mesh
		local kinds: { string } = {}
		for _, f in RoundLint.check(folder, root) do
			table.insert(kinds, `{f.members[1]} ({f.kind})`)
		end
		t.expect(table.concat(kinds, "; ")).toBe("")
		-- and plain blocks: every part a Part with the Block shape, the budget unchanged in kind
		local parts = 0
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				t.expect(`{d.Name} {d.ClassName} {(d :: any).Shape}`).toBe(`{d.Name} Part {Enum.PartType.Block}`)
				t.expect(d.Anchored and not d.CanCollide and not d.CanQuery and not d.CanTouch).toBe(true)
			end
		end
		t.expect(parts).toBe(CometParts.PARTS)
		-- the head and the flash are cubes (the head FX.head on an edge), turned corner first
		t.expect((head.Size - Vector3.one * FX.head).Magnitude < 1e-5).toBe(true)
		t.expect(flash.Size.X == flash.Size.Y and flash.Size.Y == flash.Size.Z).toBe(true)
		local up = math.abs(flash.CFrame.UpVector.Y)
		t.expect(up < 0.99).toBe(true) -- not standing flat on a face
		-- the shockwave: four flat bars round the frame's centre, sides square to the fall's heading
		t.expect(#bars).toBe(4)
		for _, bar in bars do
			t.expect(math.abs(bar.Size.Y - FX.ring.thick) < 1e-5).toBe(true) -- float32 sizes
			t.expect(math.abs(bar.CFrame.UpVector.Y - 1) < 1e-5).toBe(true)
			t.expect(math.abs(bar.Position.Y - (at.Y + 0.3)) < 1e-4).toBe(true)
		end
		root:Destroy()
	end)
end
