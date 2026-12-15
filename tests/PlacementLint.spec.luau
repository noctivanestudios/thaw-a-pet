--!strict
-- PlacementLint must reject rows, mirrored layouts, even arcs, grids, bare blocks and floating
-- decor, and must accept organic clumped placement and architectural regularity.

local ServerStorage = game:GetService("ServerStorage")

local PlacementLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("PlacementLint")) :: any

type Entry = any

local function entry(kind: string, x: number, z: number, yaw: number?, scale: number?, extra: { [string]: any }?): Entry
	local s = scale or 1
	local e = {
		name = kind,
		kind = kind,
		pos = Vector3.new(x, 0, z),
		yaw = yaw or 0,
		size = Vector3.new(4, 9, 4) * s,
		minY = 0,
		parts = 5,
		decor = true,
		arch = false,
		elevated = false,
		hasKind = true,
	}
	if extra then
		for k, v in extra do
			(e :: any)[k] = v
		end
	end
	return e :: any
end

local function checks(result: any, severity: string): { [string]: boolean }
	local set = {}
	local list: { any } = if severity == "fail" then result.fails else result.warns
	for _, f in list do
		set[f.check] = true
	end
	return set
end

-- Organic placement: clumps of 1-3 around scattered centres, varied yaw and size.
local function organic(seed: number): { Entry }
	local rng = Random.new(seed)
	local list = {}
	local centres = { { -90, -60 }, { 40, -110 }, { 110, 20 }, { -30, 70 }, { 70, 120 }, { -120, 110 } }
	for _, c in centres do
		local cx = c[1] + rng:NextNumber() * 14
		local cz = c[2] + rng:NextNumber() * 14
		for k = 1, rng:NextInteger(1, 3) do
			local a = rng:NextNumber() * math.pi * 2
			local d = if k == 1 then 0 else 6 + rng:NextNumber() * 6
			table.insert(
				list,
				entry(
					"Tree",
					cx + math.cos(a) * d,
					cz + math.sin(a) * d,
					rng:NextNumber() * 6,
					0.8 + rng:NextNumber() * 0.6
				)
			)
		end
		table.insert(
			list,
			entry(
				"Rock",
				cx + 9 + rng:NextNumber() * 5,
				cz - 7 - rng:NextNumber() * 5,
				rng:NextNumber() * 6,
				0.7 + rng:NextNumber()
			)
		)
	end
	return list
end

-- A straight walkway along Z (10 wide, 60 long) centred on the origin, and a round one (a bend).
local function slabWalk(): any
	return { name = "Path1", c = Vector3.zero, ax = Vector3.xAxis, az = Vector3.zAxis, hx = 5, hz = 30, round = false }
end
local function discWalk(): any
	return {
		name = "Bend2",
		c = Vector3.new(0, 0, 40),
		ax = Vector3.xAxis,
		az = Vector3.zAxis,
		hx = 5.2,
		hz = 5.2,
		round = true,
	}
end

-- A prop entry whose ground footprint is `hx` x `hz` (half extents) at (x, z), turned by `yaw`.
local function footed(
	kind: string,
	x: number,
	z: number,
	hx: number,
	hz: number,
	yaw: number?,
	extra: { [string]: any }?
): Entry
	local e = entry(kind, x, z, yaw, 1, extra)
	e.size = Vector3.new(hx * 2, 3, hz * 2)
	e.foot = PlacementLint.rect(Vector3.new(x, 0, z), yaw or 0, hx, hz)
	return e
end

return function(t: any)
	t.test("a prop on a walkway fails; the same prop beside it passes (path)", function()
		local walks = { slabWalk(), discWalk() }
		-- a drift (5.5 x 3.7) lying across the path's edge, then 2.25 studs clear of it
		local on = PlacementLint.analyze({ footed("Drift", 6, 0, 2.75, 1.85) }, { walks = walks })
		local beside = PlacementLint.analyze({ footed("Drift", 10, 0, 2.75, 1.85) }, { walks = walks })
		t.expect(checks(on, "fail").path).toBe(true)
		t.expect(#beside.fails).toBe(0)
		-- within the clearance but not touching still fails (1 stud off the edge)
		local close = PlacementLint.analyze({ footed("Rock", 8, 0, 2, 2) }, { walks = walks })
		t.expect(checks(close, "fail").path).toBe(true)
		-- round walkways (bends): measured from the rim
		local onBend = PlacementLint.analyze({ footed("Rock", 0, 46, 1, 1) }, { walks = walks })
		local byBend = PlacementLint.analyze({ footed("Rock", 0, 48.5, 1, 1) }, { walks = walks })
		t.expect(checks(onBend, "fail").path).toBe(true)
		t.expect(#byBend.fails).toBe(0)
	end)

	t.test("only the ground footprint counts: a canopy may hang over a path, architecture may cross it", function()
		local walks = { slabWalk() }
		-- a tree whose trunk stands 1.9 studs off the edge, its crown reaching over the path
		local tree = footed("Tree", 7.5, 0, 0.6, 0.6)
		tree.size = Vector3.new(12, 14, 12)
		t.expect(#PlacementLint.analyze({ tree }, { walks = walks }).fails).toBe(0)
		-- a level crossing lies on the path on purpose
		local crossing = footed("Crossing", 0, 0, 6, 2.6, 0, { arch = true })
		t.expect(#PlacementLint.analyze({ crossing }, { walks = walks }).fails).toBe(0)
		-- without walkways the rule does not run (areas without paths)
		t.expect(#PlacementLint.analyze({ footed("Drift", 0, 0, 2.75, 1.85) }).fails).toBe(0)
	end)

	t.test("path furniture: far from a walkway, facing away, tilted or touching a prop fails", function()
		local walks = { slabWalk() }
		local function run(list: { Entry }): { [string]: boolean }
			return checks(PlacementLint.analyze(list, { walks = walks }), "fail")
		end
		local lamp = footed("Lamp", 7.8, 0, 0.9, 0.9, 0, { arch = true, tilt = 0 })
		t.expect(next(run({ lamp }))).toBe(nil)
		-- out in the snow, 12 studs from the edge
		local far = footed("Lamp", 17.9, 0, 0.9, 0.9, 0, { arch = true, tilt = 0 })
		t.expect(run({ far }).reach).toBe(true)
		-- leaning
		local leaning = footed("Lamp", 7.8, 0, 0.9, 0.9, 0, { arch = true, tilt = 6 })
		t.expect(run({ leaning }).tilt).toBe(true)
		-- a bench beside the path facing it (its front is -X: yaw 90 degrees), then facing away and
		-- sideways
		local facing = footed("Bench", 7.7, 10, 2.7, 0.9, math.rad(90), { arch = true, look = Vector3.new(-1, 0, 0) })
		local away = footed("Bench", 7.7, 10, 2.7, 0.9, math.rad(90), { arch = true, look = Vector3.new(1, 0, 0) })
		local sideways = footed("Bench", 8.6, 10, 2.7, 0.9, 0, { arch = true, look = Vector3.new(0, 0, -1) })
		t.expect(next(run({ facing }))).toBe(nil)
		t.expect(run({ away }).facing).toBe(true)
		t.expect(run({ sideways }).facing).toBe(true)
		-- a lamp inside a tree's crown
		local tree = footed("Tree", 10, 1, 0.6, 0.6)
		tree.size = Vector3.new(8, 12, 8)
		t.expect(run({ lamp, tree }).touch).toBe(true)
	end)

	t.test("instance probe: walkways and footprints come from the parts (Walkway attribute)", function()
		-- Lune's Roblox DOM (the default offline runner) has no GetBoundingBox; Studio and --dom do
		if not pcall(function()
			local _ = (Instance.new("Model") :: any).GetBoundingBox
		end) then
			t.skip("needs GetBoundingBox (Studio, or run_specs --dom)")
		end
		local root = Instance.new("Model")
		local path = Instance.new("Part")
		path.Name = "Path1"
		path.Size = Vector3.new(10, 0.3, 60)
		path.CFrame = CFrame.new(0, 0.29, 0)
		path:SetAttribute("Walkway", "path")
		path.Parent = root
		local dressing = Instance.new("Folder")
		dressing.Name = "Dressing"
		dressing.Parent = root
		-- a three-part prop (a low mound and two stones), its pivot on the ground at its centre
		local m = Instance.new("Model")
		m.Name = "drift1"
		m:SetAttribute("PropKind", "Drift")
		for i, size in { Vector3.new(5, 1.2, 3.5), Vector3.new(2, 0.8, 2), Vector3.new(1.5, 0.6, 1.5) } do
			local p = Instance.new("Part")
			p.Name = `Mound{i}`
			p.Anchored = true
			p.Size = size
			p.CFrame = CFrame.new(6 + (i - 2) * 1.2, size.Y / 2, 0)
			p.Parent = m
		end
		m.WorldPivot = CFrame.new(6, 0, 0)
		m.Parent = dressing
		t.expect(#PlacementLint.walksOf(root)).toBe(1)
		t.expect(checks(PlacementLint.check(root), "fail").path).toBe(true)
		m:PivotTo(CFrame.new(11, 0, 0))
		local result = PlacementLint.check(root)
		root:Destroy()
		if #result.fails > 0 then
			error(PlacementLint.format(result, 4))
		end
	end)

	-- Studio round 5 (ZON-08): a slick sheet's lobes are cylinders turned 90 degrees about Z; the
	-- model's pivot took that rotation, its box's Y axis lay flat and the lint called sheets whose tops
	-- sit 0.3 studs above the ground "sunk 13.9-20.0 studs". The ground check reads the parts' lowest
	-- world point, so the pivot's rotation no longer matters, and a really sunk sheet still fails.
	t.test("instance probe: a thin sheet with a rotated pivot is grounded; sunk or floating it fails", function()
		if not pcall(function()
			local _ = (Instance.new("Model") :: any).PivotTo
		end) then
			t.skip("needs PivotTo (Studio, or run_specs --dom)")
		end
		local root = Instance.new("Model")
		local slick = Instance.new("Folder")
		slick.Name = "Slick"
		slick.Parent = root
		local m = Instance.new("Model")
		m.Name = "SlickIce1"
		m:SetAttribute("PropKind", "SlickIce")
		local lobes = { { 0, 0, 14 }, { 11, 4, 10 }, { -9, -6, 9 }, { 3, -12, 7 } }
		for k, l in lobes do
			local p = Instance.new("Part")
			p.Name = `Lobe{k}`
			p.Anchored = true
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(0.2, 2 * l[3], 2 * l[3])
			-- tops 0.3 + 0.04 per lobe above the ground at y 0 (SlickLogic.parts)
			p.CFrame = CFrame.new(l[1], 0.3 + (k - 1) * 0.04 - 0.1, l[2]) * CFrame.Angles(0, 0, math.rad(90))
			p.Parent = m
		end
		-- the pivot Studio gave the sheet: the first lobe's rotation (its Y axis lies along world X)
		m.WorldPivot = (m:FindFirstChild("Lobe1") :: BasePart).CFrame
		m.Parent = slick
		local function groundFails(): { string }
			local out = {}
			for _, f in PlacementLint.check(root, { groundY = 0 }).fails do
				if f.check == "ground" then
					table.insert(out, f.detail)
				end
			end
			return out
		end
		local sheet = PlacementLint.collect(root)[1]
		t.expect(math.abs(sheet.minY - 0.1) < 1e-3).toBe(true)
		t.expect(sheet.size.Y < 0.5).toBe(true) -- the sheet's height, not its width
		local grounded = groundFails()
		t.expect(#grounded).toBe(0)
		m:PivotTo(m:GetPivot() - Vector3.new(0, 2, 0))
		local sunk = groundFails()
		m:PivotTo(m:GetPivot() + Vector3.new(0, 3, 0))
		local floating = groundFails()
		root:Destroy()
		t.expect(#sunk).toBe(1)
		t.expect(string.find(sunk[1], "sunk 1.90", 1, true) ~= nil).toBe(true)
		t.expect(#floating).toBe(1)
		t.expect(string.find(floating[1], "floats 1.10", 1, true) ~= nil).toBe(true)
	end)

	-- QA 2026-12-04: a snow drift lay on Base8's paved floor behind the shelves and two more against
	-- the pens' back kerbs. A pen's kerb (floor and stall) is a keep-out floor: decor keeps the walkway
	-- clearance off it, but it is no walkway for path furniture.
	t.test("a prop on or beside a keep-out floor fails (keepout); furniture does not count it as a walk", function()
		-- a pen: 38 x 40 centred at (158, 0) like the lobby's Base8 (its back kerb at x 177)
		local pen = {
			name = "Base8.Kerb",
			c = Vector3.new(158, 0, 0),
			ax = Vector3.xAxis,
			az = Vector3.zAxis,
			hx = 19,
			hz = 20,
			round = false,
		}
		local keepOut = { pen }
		local function run(list: { Entry }, walks: { any }?): { [string]: boolean }
			return checks(PlacementLint.analyze(list, { keepOut = keepOut, walks = walks }), "fail")
		end
		-- inside the stall behind the shelves, straddling the back kerb, 1 stud off it, 2.25 clear
		t.expect(run({ footed("Drift", 172, 4, 2.75, 1.85) }).keepout).toBe(true)
		t.expect(run({ footed("Drift", 178, 0, 2.75, 1.85) }).keepout).toBe(true)
		t.expect(run({ footed("Drift", 179, 0, 1, 1) }).keepout).toBe(true)
		t.expect(next(run({ footed("Drift", 180.5, 0, 1.25, 1.25) }))).toBe(nil)
		-- the pen's own architecture is not decor; a canopy over the kerb is not a footprint
		t.expect(next(run({ footed("Fence", 150, 0, 1, 18, 0, { arch = true }) }))).toBe(nil)
		local tree = footed("Tree", 179.6, 0, 0.6, 0.6)
		tree.size = Vector3.new(10, 14, 10)
		t.expect(next(run({ tree }))).toBe(nil)
		-- path furniture keeps off it too, and neither reaches for it nor faces it: a lamp 2.2 studs
		-- from a pen but 12 from the walk is out of reach; a bench by the walk faces the walk, not the
		-- pen 1.6 studs behind its back (nearer than the walk)
		local walks = { slabWalk() }
		local lamp = footed("Lamp", 17.9, 0, 0.9, 0.9, 0, { arch = true, tilt = 0 })
		local pen2 = table.clone(pen)
		pen2.c = Vector3.new(40, 0, 0)
		keepOut = { pen2 }
		local byPen = run({ lamp }, walks)
		t.expect(byPen.reach and not byPen.keepout).toBe(true)
		local onPen = footed("Lamp", 25, 0, 0.9, 0.9, 0, { arch = true, tilt = 0 })
		t.expect(run({ onPen }, walks).keepout).toBe(true)
		local bench = footed("Bench", 7.7, 10, 2.7, 0.9, math.rad(90), { arch = true, look = Vector3.new(-1, 0, 0) })
		pen2.c = Vector3.new(29.2, 0, 10)
		t.expect(next(run({ bench }, walks))).toBe(nil)
		-- without keep-out floors the rule does not run
		t.expect(#PlacementLint.analyze({ footed("Drift", 172, 4, 2.75, 1.85) }).fails).toBe(0)
	end)

	t.test("instance probe: keep-out floors come from the KeepOut attribute; tidy clears them", function()
		if not pcall(function()
			local _ = (Instance.new("Model") :: any).GetBoundingBox
		end) then
			t.skip("needs GetBoundingBox (Studio, or run_specs --dom)")
		end
		local Walkways = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Walkways")) :: any
		local root = Instance.new("Model")
		local bases = Instance.new("Folder")
		bases.Name = "Bases"
		bases.Parent = root
		local base = Instance.new("Model")
		base.Name = "Base8"
		base:SetAttribute("Architectural", "base")
		base.Parent = bases
		local kerb = Instance.new("Part")
		kerb.Name = "Kerb"
		kerb.Size = Vector3.new(40, 0.6, 38)
		kerb.CFrame = CFrame.new(158, 0.3, 0)
		kerb:SetAttribute("KeepOut", "pen")
		kerb.Parent = base
		local dressing = Instance.new("Folder")
		dressing.Name = "Dressing"
		dressing.Parent = root
		local function drift(name: string, x: number): Model
			local m = Instance.new("Model")
			m.Name = name
			m:SetAttribute("PropKind", "Drift")
			for i, size in { Vector3.new(5, 1.2, 3.5), Vector3.new(2, 0.8, 2), Vector3.new(1.5, 0.6, 1.5) } do
				local p = Instance.new("Part")
				p.Name = `Mound{i}`
				p.Anchored = true
				p.Size = size
				p.CFrame = CFrame.new(x + (i - 2) * 1.2, size.Y / 2, 0)
				p.Parent = m
			end
			m.WorldPivot = CFrame.new(x, 0, 0)
			m.Parent = dressing
			return m
		end
		local deep = drift("drift2", 168) -- on the floor, inside the stall
		local edge = drift("drift3", 178.5) -- against the back kerb
		local keep = PlacementLint.keepOutsOf(root)
		t.expect(#keep).toBe(1)
		t.expect(keep[1].name).toBe("Base8.Kerb")
		t.expect(#PlacementLint.walksOf(root)).toBe(0) -- a keep-out floor is no walkway
		local before = PlacementLint.check(root)
		t.expect(#before.fails).toBe(2)
		t.expect(checks(before, "fail").keepout).toBe(true)
		-- the generator's last pass: the edge drift moves straight off, the deep one (more than
		-- TIDY_PUSH from a free spot) is removed
		local moved, removed = Walkways.tidy(root, nil, nil)
		t.expect(moved).toBe(1)
		t.expect(removed).toBe(1)
		t.expect(deep.Parent).toBe(nil)
		t.expect(edge.Parent ~= nil).toBe(true)
		local after = PlacementLint.check(root)
		root:Destroy()
		if #after.fails > 0 then
			error(PlacementLint.format(after, 4))
		end
	end)

	t.test("evenly spaced collinear row fails", function()
		local list = {}
		for i = 0, 4 do
			table.insert(list, entry("Bush", -40 + i * 18, 30, i * 1.3, 1 + i * 0.07))
		end
		t.expect(checks(PlacementLint.analyze(list), "fail").row).toBe(true)
	end)

	t.test("mirrored layout fails", function()
		local list = {}
		local rng = Random.new(7)
		for _ = 1, 5 do
			local x, z = 20 + rng:NextNumber() * 80, -80 + rng:NextNumber() * 160
			table.insert(list, entry("Rock", x, z, rng:NextNumber() * 6, 0.8 + rng:NextNumber() * 0.5))
			table.insert(list, entry("Rock", -x, z, rng:NextNumber() * 6, 0.8 + rng:NextNumber() * 0.5))
		end
		t.expect(checks(PlacementLint.analyze(list, { center = Vector3.zero }), "fail").mirror).toBe(true)
	end)

	t.test("evenly spaced arc fails", function()
		local list = {}
		for i = 0, 6 do
			local a = math.pi + i * math.pi / 6
			table.insert(list, entry("Tree", 200 + math.cos(a) * 40, 90 + math.sin(a) * 40, i * 0.9, 1 + (i % 3) * 0.1))
		end
		t.expect(checks(PlacementLint.analyze(list), "fail").even).toBe(true)
	end)

	t.test("grid fails", function()
		local list = {}
		local n = 0
		for gx = 0, 2 do
			for gz = 0, 2 do
				n += 1
				table.insert(list, entry("Crate", 50 + gx * 22, 60 + gz * 22, n * 0.7, 1 + (n % 4) * 0.05))
			end
		end
		t.expect(checks(PlacementLint.analyze(list), "fail").grid).toBe(true)
	end)

	t.test("bare block and missing PropKind fail", function()
		local r1 = PlacementLint.analyze({ entry("Block", 0, 0, 0, 1, { parts = 1 }) })
		local r2 = PlacementLint.analyze({ entry("Thing", 0, 0, 0, 1, { hasKind = false }) })
		t.expect(checks(r1, "fail").bare).toBe(true)
		t.expect(checks(r2, "fail").bare).toBe(true)
	end)

	t.test("floating and sunk decor fail unless elevated", function()
		local floating = PlacementLint.analyze({ entry("Rock", 0, 0, 0, 1, { minY = 2 }) })
		local sunk = PlacementLint.analyze({ entry("Rock", 0, 0, 0, 1, { minY = -3 }) })
		local elevated = PlacementLint.analyze({ entry("Lamp", 0, 0, 0, 1, { minY = 6, elevated = true }) })
		t.expect(checks(floating, "fail").ground).toBe(true)
		t.expect(checks(sunk, "fail").ground).toBe(true)
		t.expect(#elevated.fails).toBe(0)
	end)

	t.test("architectural regularity passes", function()
		local list = {}
		for i = 0, 7 do
			table.insert(list, entry("FencePost", i * 8, 0, 0, 1, { arch = true }))
		end
		t.expect(#PlacementLint.analyze(list).fails).toBe(0)
	end)

	t.test("organic clumped placement passes", function()
		for seed = 1, 5 do
			local result = PlacementLint.analyze(organic(seed), { center = Vector3.zero })
			if #result.fails > 0 then
				error(`seed {seed}: {PlacementLint.format(result, 4)}`)
			end
		end
	end)
end
