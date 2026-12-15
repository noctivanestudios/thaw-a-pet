--!strict
-- LogicLint (world/LogicLint.luau) must flag decor that makes no sense where it stands and pass the
-- same objects built sensibly: one synthetic good and bad case per rule, plus LogicOk waivers.
-- Every case builds its own small detached world (no Workspace, no engine physics), so the spec runs
-- the same offline (tools/sim/run_specs.luau --dom) and in Studio.

local ServerStorage = game:GetService("ServerStorage")

local LogicLint = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("LogicLint")) :: any

local ORANGE = Color3.fromRGB(255, 106, 42)
local PALE_BLUE = Color3.fromRGB(200, 225, 245)
local ROCK = Color3.fromRGB(120, 112, 104)
local DARK = Color3.fromRGB(12, 12, 14)
local WOOD = Color3.fromRGB(140, 98, 60)

type Opts = { material: Enum.Material?, color: Color3?, transparency: number?, collide: boolean? }

local function part(parent: Instance, name: string, size: Vector3, at: Vector3 | CFrame, opts: Opts?): Part
	local o: Opts = opts or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = if typeof(at) == "CFrame" then at else CFrame.new(at :: Vector3)
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Color = o.color or ROCK
	p.Transparency = o.transparency or 0
	p.CanCollide = if o.collide == nil then true else o.collide
	p.Parent = parent
	return p
end

local function model(parent: Instance, name: string, attrs: { [string]: any }?): Model
	local m = Instance.new("Model")
	m.Name = name
	if attrs then
		for k, v in attrs do
			m:SetAttribute(k, v)
		end
	end
	m.Parent = parent
	return m
end

local function folder(parent: Instance, name: string): Folder
	local f = parent:FindFirstChild(name)
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = name
	nf.Parent = parent
	return nf
end

-- A world with one area "test": ground top at y 0, a Dressing folder and a Landmark model.
type World = { root: Model, zone: Model, dressing: Folder, landmark: Model }

local function newWorld(): World
	local root = Instance.new("Model")
	root.Name = "World"
	local zone = model(folder(root, "Biomes"), "Biome_test", { Biome = "test" })
	part(folder(zone, "Ground"), "Base", Vector3.new(600, 2, 600), Vector3.new(0, -1, 0), { color = PALE_BLUE })
	return {
		root = root,
		zone = zone,
		dressing = folder(zone, "Dressing"),
		landmark = model(zone, "Landmark"),
	}
end

local function run(w: World, rule: string): ({ any }, { any })
	return LogicLint.check(w.root, { rules = { [rule] = true } })
end

-- findings of `rule` (and severity, and a message fragment) in a list
local function count(list: { any }, rule: string, severity: string?, text: string?): number
	local n = 0
	for _, f in list do
		if
			f.rule == rule
			and (severity == nil or f.severity == severity)
			and (text == nil or string.find(f.message, text, 1, true) ~= nil)
		then
			n += 1
		end
	end
	return n
end

local function show(list: { any }): string
	return LogicLint.format(list, 10)
end

-- Builders --------------------------------------------------------------------------------------------

-- A walk-in nook (Back + SideL/SideR + Ledge) with its spot at `spot` on the ground; the opening faces
-- `facing` (+1: +Z, -1: -Z). Rock-like, 10 wide, 8 tall, 4 deep.
local function nook(parent: Instance, name: string, kind: string, spot: Vector3, facing: number): Model
	local m = model(parent, name, { PropKind = kind })
	local s = facing
	local rock = { material = Enum.Material.Rock, color = ROCK }
	part(m, "Back", Vector3.new(10, 8, 1.2), spot + Vector3.new(0, 4, -2.6 * s), rock)
	part(m, "SideL", Vector3.new(1.2, 8, 4), spot + Vector3.new(-5.6, 4, -0.4 * s), rock)
	part(m, "SideR", Vector3.new(1.2, 8, 4), spot + Vector3.new(5.6, 4, -0.4 * s), rock)
	part(m, "Ledge", Vector3.new(12.4, 1, 5), spot + Vector3.new(0, 8.5, -0.6 * s), rock)
	part(m, "Ember", Vector3.new(0.6, 0.6, 0.6), spot + Vector3.new(1, 0.3, -1 * s), { color = ORANGE })
	m.WorldPivot = CFrame.lookAt(spot, spot + Vector3.new(0, 0, s))
	return m
end

local function anchor(w: World, name: string, at: Vector3, kind: string)
	local c = Instance.new("Configuration")
	c.Name = name
	c:SetAttribute("At", at)
	c:SetAttribute("Area", "test")
	c:SetAttribute("Kind", kind)
	c.Parent = folder(w.root, "SecretAnchors")
end

-- A walkway along X at z = `z` (eyes over it).
local function walk(w: World, z: number)
	local p = part(folder(w.zone, "Path"), "Walk", Vector3.new(80, 1, 8), Vector3.new(0, -0.45, z), {
		color = PALE_BLUE,
	})
	p:SetAttribute("Walkway", true)
end

-- A stair of `n` stacked blocks rising along +X from x0 (each 2 deep, 1 higher, 4 wide) and,
-- optionally, a landing at its top. Returns the model.
local function stairs(parent: Instance, x0: number, z: number, n: number, landing: boolean): Model
	local m = model(parent, "Steps", { Architectural = "stone stairs" })
	for k = 1, n do
		part(m, `S{k}`, Vector3.new(2, k, 4), Vector3.new(x0 + 2 * k, k / 2, z), { color = WOOD })
	end
	if landing then
		part(m, "Landing", Vector3.new(6, n, 4), Vector3.new(x0 + 2 * n + 4, n / 2, z), { color = WOOD })
	end
	return m
end

-- An upright ladder of 5 rungs at (x, z) standing against a platform behind it (-Z), or alone.
local function ladder(w: World, x: number, z: number, platform: boolean): Model
	local m = model(w.dressing, "Scaffold", { PropKind = "Scaffold" })
	for k = 1, 5 do
		part(m, `Rung{k}`, Vector3.new(3, 0.25, 0.25), Vector3.new(x, 1 + (k - 1) * 1.5, z), { color = WOOD })
	end
	if platform then
		local deck = model(w.landmark, "Platform", { Architectural = "timber platform" })
		part(deck, "Block", Vector3.new(8, 7.5, 8), Vector3.new(x, 3.75, z - 4.4))
	end
	return m
end

-- A cabin (12 x 9 x 10 walls) at (x, z) with a door panel on its +Z face.
local function cabin(w: World, x: number, z: number, doorSize: Vector3): Model
	local m = model(w.landmark, "Cabin", { Architectural = "log cabin" })
	part(m, "Walls", Vector3.new(12, 9, 10), Vector3.new(x, 4.5, z), { color = WOOD })
	part(m, "Door", doorSize, Vector3.new(x, doorSize.Y / 2, z + 5.15), { color = DARK })
	return m
end

return function(t: any)
	-- Rule 1: hidden -------------------------------------------------------------------------------------

	t.test("hidden: a hideout facing the walk in the open is in plain sight", function()
		local w = newWorld()
		walk(w, 0)
		nook(w.dressing, "RockHollow", "RockHollow", Vector3.new(0, 0, -18), 1)
		anchor(w, "sec.nook", Vector3.new(0, 0.1, -18), "RockHollow")
		local f = run(w, "hidden")
		t.expect(count(f, "hidden", "error", "in plain sight")).toBe(1)
		t.expect(count(f, "hidden", "warn", "sides on show")).toBe(1)
	end)

	t.test("hidden: the same hideout set into a crag, opening away from the walk, passes", function()
		local w = newWorld()
		walk(w, 0)
		nook(w.dressing, "RockHollow", "RockHollow", Vector3.new(0, 0, -18), -1)
		local crag = model(w.landmark, "Crag", { Architectural = "crag" })
		part(crag, "Front", Vector3.new(26, 12, 10), Vector3.new(0, 6, -10.5), { material = Enum.Material.Rock })
		part(crag, "WingL", Vector3.new(7, 12, 8), Vector3.new(-9.8, 6, -19.4), { material = Enum.Material.Rock })
		part(crag, "WingR", Vector3.new(7, 12, 8), Vector3.new(9.8, 6, -19.4), { material = Enum.Material.Rock })
		anchor(w, "sec.nook", Vector3.new(0, 0.1, -18), "RockHollow")
		local f = run(w, "hidden")
		if count(f, "hidden") ~= 0 then
			error(show(f))
		end
	end)

	t.test("hidden: a secret on a ledge with no climb is unreachable; a step makes it findable", function()
		for _, withStep in { false, true } do
			local w = newWorld()
			local ledge = model(w.landmark, "Ledge", { Architectural = "rock ledge" })
			part(ledge, "Block", Vector3.new(10, 14, 10), Vector3.new(40, 7, -40))
			local box = model(w.dressing, "Lunchbox", { PropKind = "Lunchbox" })
			for k = 1, 3 do
				part(box, `Part{k}`, Vector3.new(1, 0.6, 0.8), Vector3.new(42, 14 + 0.3 * k, -40), { color = WOOD })
			end
			anchor(w, "sec.lunch", Vector3.new(38, 14.1, -40), "Lunchbox")
			if withStep then
				part(ledge, "Step", Vector3.new(6, 7, 6), Vector3.new(32, 3.5, -40))
			end
			local f = run(w, "hidden")
			t.expect(count(f, "hidden", "error", "no climb")).toBe(if withStep then 0 else 1)
			-- a climb-gated spot gets no roam verdict (its route is the hiding)
			t.expect(count(f, "hidden", nil, "ground samples")).toBe(0)
		end
	end)

	-- owner 2026-12-09 ("You call it a secret. It stood in literally the most visible place in the zone. If
	-- you make secrets - hide them properly"): every secret anchor, whatever its kind, gets the walk test
	-- (walk eyes within 60) and the roam test (ground samples 8-24 studs round it)

	-- A stone lantern (6 tall) with its spot at its window, at (x, z).
	local function lantern(w: World, name: string, x: number, z: number)
		local m = model(w.dressing, "StoneLantern", { PropKind = "StoneLantern" })
		part(m, "Base", Vector3.new(1.8, 0.6, 1.8), Vector3.new(x, 0.3, z))
		part(m, "Pillar", Vector3.new(0.8, 2.4, 0.8), Vector3.new(x, 1.8, z))
		part(m, "Firebox", Vector3.new(1.3, 1.2, 1.3), Vector3.new(x, 3.6, z))
		part(m, "Window", Vector3.new(0.7, 0.6, 0.12), Vector3.new(x, 3.8, z - 0.68), { color = DARK })
		part(m, "Cap", Vector3.new(2.2, 1.6, 2.2), Vector3.new(x, 5, z))
		anchor(w, name, Vector3.new(x, 3.8, z - 0.68), "StoneLantern")
	end

	-- A rock pocket round (x, z): a back wall and two cheeks `h` tall (a cover model of its own, as the
	-- secret props' covers), the mouth open to +Z.
	local function pocket(w: World, x: number, z: number, h: number, kind: string?)
		local m = model(w.dressing, "Cover", { PropKind = kind or "Outcrop" })
		local rock = { material = Enum.Material.Rock }
		part(m, "Back", Vector3.new(11, h, 2.5), Vector3.new(x, h / 2, z - 4), rock)
		part(m, "CheekL", Vector3.new(2.5, h, 7), Vector3.new(x - 4.5, h / 2, z), rock)
		part(m, "CheekR", Vector3.new(2.5, h, 7), Vector3.new(x + 4.5, h / 2, z), rock)
	end

	t.test("hidden: a secret standing bare on open ground is an error even far from every walk (roam)", function()
		local w = newWorld()
		lantern(w, "sec.lantern#1", 0, 0)
		local f = run(w, "hidden")
		t.expect(count(f, "hidden", "error", "bare on open ground")).toBe(1)
		t.expect(count(f, "hidden", nil, "walk eyes")).toBe(0) -- no walk at all
	end)

	t.test("hidden: the same secret tucked in a rock pocket 7+ tall passes the roam test", function()
		local w = newWorld()
		lantern(w, "sec.lantern#1", 0, 0)
		pocket(w, 0, 0, 8)
		local f = run(w, "hidden")
		if count(f, "hidden") ~= 0 then
			error(show(f))
		end
		local sight = LogicLint.sights(w.root)[1]
		t.expect(sight.roam ~= nil and sight.roam < LogicLint.ROAM_WARN).toBe(true)
	end)

	t.test("hidden: shrubs under 5 studs are no cover; the same pocket 3 tall still leaves it bare", function()
		local w = newWorld()
		lantern(w, "sec.lantern#1", 0, 0)
		pocket(w, 0, 0, 3, "Shrub")
		t.expect(count(run(w, "hidden"), "hidden", "error", "bare on open ground")).toBe(1)
	end)

	t.test("hidden: a secret in the open 25 studs from a walk is in plain sight; 70 studs away no walk test", function()
		for _, z in { -25, -70 } do
			local w = newWorld()
			walk(w, 0)
			lantern(w, "sec.lantern#1", 0, z)
			local f = run(w, "hidden")
			t.expect(`{z}:{count(f, "hidden", "error", "in plain sight")}`).toBe(`{z}:{if z == -25 then 1 else 0}`)
			t.expect(`{z}:{count(f, "hidden", "error", "bare on open ground")}`).toBe(`{z}:1`)
		end
	end)

	-- Studio B69 (A3): the Heartwood's shrine bell passed the walk and roam tests, yet a corridor of playable
	-- ground saw it from up to 144 studs (no Walkway out there). The far test samples all the ground FAR_MIN to
	-- FAR_RANGE round a spot; for a FAR_GATED secret a share of FAR_SHARE or a sightline FAR_LONG out is an
	-- error. Here: a lantern in a pocket open to +Z on a bare plain is in view across it; a cliff across the
	-- mouth 28 studs out hides it; a 2-stud slit in that cliff is a sightline; an ungated secret is measured
	-- (LogicLint.sights) but not judged.
	t.test("hidden (Studio B69): the far test catches a gated secret seen across the zone or down a slit", function()
		local function scene(cliff: boolean, slit: boolean, name: string): ({ any }, any)
			local w = newWorld()
			lantern(w, name, 0, 0)
			pocket(w, 0, 0, 8)
			if cliff then
				local m = model(w.landmark, "Cliff", { Architectural = "cliff" })
				local rock = { material = Enum.Material.Rock }
				local gap = if slit then 2 else 0
				part(m, "WestRun", Vector3.new(120, 12, 4), Vector3.new(-60 - gap / 2, 6, 28), rock)
				part(m, "EastRun", Vector3.new(120, 12, 4), Vector3.new(60 + gap / 2, 6, 28), rock)
			end
			local f = run(w, "hidden")
			return f, LogicLint.sights(w.root)[1]
		end
		LogicLint.FAR_GATED["sec.farTest"] = "a test gate"
		local ok, err = pcall(function()
			local open, sight = scene(false, false, "sec.farTest")
			t.expect(sight.farSamples >= LogicLint.FAR_MIN_SAMPLES).toBe(true)
			t.expect(sight.farSeen / sight.farSamples >= LogicLint.FAR_SHARE).toBe(true)
			t.expect(count(open, "hidden", "error", "in view across the zone")).toBe(1)
			local hid, hidSight = scene(true, false, "sec.farTest")
			t.expect(hidSight.farMax < LogicLint.FAR_LONG).toBe(true)
			if count(hid, "hidden") ~= 0 then
				error(show(hid))
			end
			local slit, slitSight = scene(true, true, "sec.farTest")
			t.expect(slitSight.farMax >= LogicLint.FAR_LONG).toBe(true)
			t.expect(count(slit, "hidden", "error", "across the zone")).toBe(1)
			-- ungated: the same open plain is measured, not judged
			local plain, plainSight = scene(false, false, "sec.other")
			t.expect(plainSight.farSeen > 0).toBe(true)
			t.expect(count(plain, "hidden", nil, `{LogicLint.FAR_MIN}-{LogicLint.FAR_RANGE} studs`)).toBe(0)
		end)
		LogicLint.FAR_GATED["sec.farTest"] = nil
		if not ok then
			error(err, 0)
		end
	end)

	t.test("hidden (Studio B69): the shrine bell is gated by the far test", function()
		t.expect(LogicLint.FAR_GATED["sec.shrineBell"] ~= nil).toBe(true)
	end)

	t.test("hidden: SECRET_OK and an anchor's LogicOk waive a secret's findings with their reason", function()
		-- (no secret is waived by name in the game: the shrine bell's waiver went with feat/heartwood-flare)
		t.expect(next(LogicLint.SECRET_OK)).toBe(nil)
		local w = newWorld()
		lantern(w, "sec.byName", 0, 0)
		lantern(w, "sec.other", 60, 60)
		local anchors = w.root:FindFirstChild("SecretAnchors") :: Instance
		(anchors:FindFirstChild("sec.other") :: Instance):SetAttribute("LogicOk", "hidden: a test waiver")
		LogicLint.SECRET_OK["sec.byName"] = "hidden: waived by name"
		local ok, f, waived = pcall(run, w, "hidden")
		LogicLint.SECRET_OK["sec.byName"] = nil
		if not ok then
			error(f, 0)
		end
		t.expect(count(f, "hidden")).toBe(0)
		t.expect(count(waived, "hidden", "error", "bare on open ground")).toBe(2)
		local reasons: { [string]: boolean } = {}
		for _, x in waived do
			reasons[x.waived] = true
		end
		t.expect(reasons["waived by name"]).toBe(true)
		t.expect(reasons["a test waiver"]).toBe(true)
	end)

	-- Rule 2: orphan niches and mouths ---------------------------------------------------------------------

	t.test("orphan: a niche standing free is flagged; set into a cliff it passes", function()
		for _, backed in { false, true } do
			local w = newWorld()
			nook(w.dressing, "Hollow", "RockHollow", Vector3.new(0, 0, 0), 1)
			if backed then
				local cliff = model(w.landmark, "Cliff", { Architectural = "cliff" })
				part(cliff, "Mass", Vector3.new(24, 14, 8), Vector3.new(0, 7, -7.2), { material = Enum.Material.Rock })
			end
			local f = run(w, "orphan")
			t.expect(count(f, "orphan", "error", "standing free")).toBe(if backed then 0 else 1)
		end
	end)

	t.test("orphan + endpoint: a flat dark panel as a mine mouth; a recessed mouth in rock passes", function()
		for _, built in { false, true } do
			local w = newWorld()
			local adit = model(w.landmark, "Adit", { Architectural = "mine adit" })
			part(adit, "Dark", Vector3.new(8, 9, 0.3), Vector3.new(0, 4.5, 0), { color = DARK })
			if built then
				local rock = { material = Enum.Material.Rock }
				part(adit, "Mass", Vector3.new(24, 14, 8), Vector3.new(0, 7, -4.2), rock)
				part(adit, "CheekL", Vector3.new(3, 10, 4), Vector3.new(-5.5, 5, 2.2), rock)
				part(adit, "CheekR", Vector3.new(3, 10, 4), Vector3.new(5.5, 5, 2.2), rock)
				part(adit, "Lintel", Vector3.new(14, 2, 4), Vector3.new(0, 10, 2.2), rock)
			end
			local o = run(w, "orphan")
			local e = run(w, "endpoint")
			t.expect(count(o, "orphan", "error", "dark mouth")).toBe(if built then 0 else 1)
			t.expect(count(e, "endpoint", "error", "flat dark panel")).toBe(if built then 0 else 1)
		end
	end)

	-- Rule 3: endpoints --------------------------------------------------------------------------------------

	local function track(w: World, buffers: boolean, rubble: boolean)
		local m = model(w.landmark, "Track", { Architectural = "mine rail track" })
		for i, z in { -60, -57 } do
			for k, x in { 10, 30 } do
				part(m, `Rail{i}_{k}`, Vector3.new(20, 0.4, 0.3), Vector3.new(x, 0.6, z), { color = DARK })
			end
		end
		for k = 1, 6 do
			part(m, `Sleeper{k}`, Vector3.new(1, 0.3, 5), Vector3.new(3 + 6.5 * k, 0.15, -58.5), { color = WOOD })
		end
		if buffers then
			part(m, "BufferWest", Vector3.new(1, 2, 5), Vector3.new(-0.8, 1, -58.5), { color = WOOD })
			part(m, "BufferEast", Vector3.new(1, 2, 5), Vector3.new(40.8, 1, -58.5), { color = WOOD })
		end
		if rubble then
			local r = model(w.landmark, "Rubble", { PropKind = "RubblePile" })
			part(r, "Stone", Vector3.new(6, 3, 6), Vector3.new(40, 1.5, -58.5), { material = Enum.Material.Rock })
		end
	end

	t.test("endpoint: rails ending in the open or under rubble; buffer stops at both ends pass", function()
		local w = newWorld()
		track(w, false, false)
		t.expect(count(run(w, "endpoint"), "endpoint", "error", "rails end in the open")).toBe(2)
		w = newWorld()
		track(w, true, false)
		local good = run(w, "endpoint")
		if count(good, "endpoint") ~= 0 then
			error(show(good))
		end
		w = newWorld()
		track(w, true, true)
		t.expect(count(run(w, "endpoint"), "endpoint", "error", "rails run into")).toBe(1)
	end)

	t.test("endpoint: a stair with no landing leads nowhere; with a landing it passes", function()
		for _, landing in { false, true } do
			local w = newWorld()
			stairs(w.landmark, 60, -60, 5, landing)
			t.expect(count(run(w, "endpoint"), "endpoint", "error", "leads nowhere")).toBe(if landing then 0 else 1)
		end
	end)

	t.test("endpoint: a ladder to nothing leads nowhere; against a platform it passes", function()
		for _, platform in { false, true } do
			local w = newWorld()
			ladder(w, 80, -60.6, platform)
			t.expect(count(run(w, "endpoint"), "endpoint", "error", "ladder")).toBe(if platform then 0 else 1)
		end
	end)

	t.test("endpoint: a lamp sunk into a rock ledge is flagged; a free-standing lamp passes", function()
		for _, sunk in { false, true } do
			local w = newWorld()
			local lamp = model(w.dressing, "Lamp1", { PropKind = "Lamp" })
			part(lamp, "Base", Vector3.new(1.2, 0.4, 1.2), Vector3.new(100, 0.2, -60), { color = DARK })
			part(lamp, "Post", Vector3.new(0.5, 8, 0.5), Vector3.new(100, 4, -60), { color = DARK })
			part(lamp, "Lantern", Vector3.new(1.2, 1.5, 1.2), Vector3.new(100, 8.5, -60), { color = ORANGE })
			if sunk then
				local ledge = model(w.landmark, "Ledge", { Architectural = "rock ledge" })
				part(
					ledge,
					"Block",
					Vector3.new(6, 3, 6),
					Vector3.new(102.5, 8, -60),
					{ material = Enum.Material.Rock }
				)
			end
			t.expect(count(run(w, "endpoint"), "endpoint", "error", "lamp sunk")).toBe(if sunk then 1 else 0)
		end
	end)

	-- Rule 4: scale ------------------------------------------------------------------------------------------

	t.test("scale: a doll-house door is flagged; a door at player scale passes", function()
		local w = newWorld()
		cabin(w, 0, 0, Vector3.new(2.6, 4.6, 0.3))
		t.expect(count(run(w, "scale"), "scale", "error", "shorter than the avatar")).toBe(1)
		w = newWorld()
		cabin(w, 0, 0, Vector3.new(4, 8, 0.3))
		t.expect(count(run(w, "scale"), "scale")).toBe(0)
	end)

	t.test("scale: furniture against the avatar; a table is measured by its top, not what stands on it", function()
		for _, tall in { 12, 3.8 } do
			local w = newWorld()
			local chair = model(w.dressing, "Chair1", { PropKind = "Chair" })
			part(chair, "Seat", Vector3.new(2, 0.4, 2), Vector3.new(0, 1.8, 0), { color = WOOD })
			part(
				chair,
				"Back",
				Vector3.new(2, tall - 2, 0.3),
				Vector3.new(0, 2 + (tall - 2) / 2, -0.9),
				{ color = WOOD }
			)
			for k, x in { -0.8, 0.8 } do
				part(chair, `Leg{k}`, Vector3.new(0.3, 1.6, 0.3), Vector3.new(x, 0.8, 0.8), { color = WOOD })
			end
			t.expect(count(run(w, "scale"), "scale", "error", "a chair")).toBe(if tall > 6 then 1 else 0)
		end
		local w = newWorld()
		local tbl = model(w.dressing, "MapTable", { PropKind = "MapTable" })
		part(tbl, "Top", Vector3.new(5, 0.3, 3), Vector3.new(0, 2.95, 0), { color = WOOD })
		for k, x in { -2, 2 } do
			part(tbl, `Trestle{k}`, Vector3.new(0.5, 2.8, 2.4), Vector3.new(x, 1.4, 0), { color = WOOD })
		end
		part(tbl, "OrreryPost", Vector3.new(0.2, 2.5, 0.2), Vector3.new(1.5, 4.35, 0), { color = ORANGE })
		part(tbl, "Sun", Vector3.new(0.8, 0.8, 0.8), Vector3.new(1.5, 6, 0), { color = ORANGE })
		t.expect(count(run(w, "scale"), "scale")).toBe(0)
	end)

	t.test("scale: a telescope eyepiece far from an observer's eye over its platform", function()
		for _, eyeY in { 8.3, 11.5 } do
			local w = newWorld()
			local gallery = model(w.landmark, "Gallery", { Architectural = "observing gallery" })
			part(
				gallery,
				"Dais",
				Vector3.new(5, 6, 5),
				Vector3.new(150, 3, -100),
				{ material = Enum.Material.Sandstone }
			)
			part(gallery, "Deck", Vector3.new(6, 0.4, 6), Vector3.new(150, 6.2, -100), { color = WOOD })
			part(gallery, "Post1", Vector3.new(0.4, 3.2, 0.4), Vector3.new(152.6, 8, -97.6), { color = WOOD })
			local scope = model(w.landmark, "Telescope", { PropKind = "Telescope" })
			part(scope, "Mount", Vector3.new(0.5, 3, 0.5), Vector3.new(149, 7.9, -100), { color = DARK })
			part(scope, "Tube", Vector3.new(1, 1, 6), Vector3.new(149, eyeY + 0.5, -98), { color = DARK })
			part(scope, "Eyepiece", Vector3.new(0.4, 0.4, 0.6), Vector3.new(149, eyeY, -101.2), { color = DARK })
			t.expect(count(run(w, "scale"), "scale", "error", "eyepiece")).toBe(if eyeY < 10 then 1 else 0)
		end
	end)

	t.test("scale: eaves under the avatar's head are flagged; a roof that clears it passes", function()
		for _, eaves in { 5, 8 } do
			local w = newWorld()
			local hut = model(w.landmark, "Hut", { Architectural = "hut" })
			part(hut, "Floor", Vector3.new(10, 1, 10), Vector3.new(0, 0.5, 0), { color = WOOD })
			part(hut, "Roof", Vector3.new(12, 1, 12), Vector3.new(0, eaves + 0.5, 0), { color = WOOD })
			t.expect(count(run(w, "scale"), "scale", "error", "eaves")).toBe(if eaves < 7 then 1 else 0)
		end
	end)

	-- Rule 5: materials ----------------------------------------------------------------------------------------

	t.test(
		"material: Glacier on orange, a big Neon panel and a decal on a big part; their sensible twins pass",
		function()
			local w = newWorld()
			local bad = model(w.dressing, "FrozenFall", { PropKind = "FrozenFall" })
			part(
				bad,
				"Fall",
				Vector3.new(4, 4, 1),
				Vector3.new(0, 2, 0),
				{ material = Enum.Material.Glacier, color = ORANGE }
			)
			local sign = model(w.dressing, "Sign", { PropKind = "Sign" })
			part(sign, "Glow", Vector3.new(10, 10, 0.5), Vector3.new(20, 5, 0), { material = Enum.Material.Neon })
			local wall = model(w.landmark, "Wall", { Architectural = "wall" })
			local slab = part(wall, "Slab", Vector3.new(10, 10, 1), Vector3.new(40, 5, 0))
			Instance.new("Decal").Parent = slab
			local f = run(w, "material")
			t.expect(count(f, "material", "error", "Glacier on a colour")).toBe(1)
			t.expect(count(f, "material", "warn", "opaque Neon")).toBe(1)
			t.expect(count(f, "material", "error", "Decal on a large part")).toBe(1)

			w = newWorld()
			local good = model(w.dressing, "IceFall", { PropKind = "IceFall" })
			part(
				good,
				"Fall",
				Vector3.new(4, 4, 1),
				Vector3.new(0, 2, 0),
				{ material = Enum.Material.Glacier, color = PALE_BLUE }
			)
			local lamp = model(w.dressing, "Lantern", { PropKind = "Lantern" })
			part(lamp, "Core", Vector3.new(2, 2, 2), Vector3.new(20, 1, 0), { material = Enum.Material.Neon })
			local crate = model(w.dressing, "Crate", { PropKind = "Crate" })
			local lid = part(crate, "Lid", Vector3.new(2, 0.3, 2), Vector3.new(40, 2, 0), { color = WOOD })
			Instance.new("Decal").Parent = lid
			-- spec rev 153: a glow waived on its own part (the crater's molten melt) is not the object's
			local pit = model(w.landmark, "Pit", { Architectural = "pit" })
			part(pit, "Bank", Vector3.new(12, 1, 12), Vector3.new(80, 0.5, 0))
			local melt = part(pit, "Melt", Vector3.new(10, 0.5, 10), Vector3.new(80, 1.2, 0), {
				material = Enum.Material.Neon,
				color = ORANGE,
			})
			melt:SetAttribute("LogicOk", "material: a molten pool glows by design")
			f = run(w, "material")
			if count(f, "material") ~= 0 then
				error(show(f))
			end
		end
	)

	-- Rule 6: style ------------------------------------------------------------------------------------------------

	local function crag(w: World)
		local m = model(w.landmark, "Crag", { Architectural = "crag" })
		for k = 1, 8 do
			local a = k / 8 * math.pi * 2
			part(
				m,
				`Rock{k}`,
				Vector3.new(4, 6, 4),
				CFrame.new(30 + 12 * math.cos(a), 3, 12 * math.sin(a))
					* CFrame.Angles(0, a, 0)
					* CFrame.Angles(math.rad(14), 0, 0),
				{ material = Enum.Material.Rock }
			)
		end
	end

	t.test("style: stacked smooth terraces next to a natural crag; a crag alone or a pine's tiers pass", function()
		local w = newWorld()
		crag(w)
		local mon = model(w.landmark, "Monument", { Architectural = "monument" })
		for k, size in { 20, 14, 8 } do
			part(
				mon,
				`Terrace{k}`,
				Vector3.new(size, 2, size),
				Vector3.new(0, 2 * k - 1, 0),
				{ material = Enum.Material.Rock }
			)
		end
		t.expect(count(run(w, "style"), "style", "warn", "smooth terraces")).toBe(1)

		w = newWorld()
		crag(w)
		local pine = model(w.landmark, "Pine", { PropKind = "Pine" })
		for k, size in { 12, 9, 6 } do
			part(pine, `Tier{k}`, Vector3.new(size, 1.2, size), Vector3.new(0, 2 + 1.2 * k, 0), { color = WOOD })
		end
		t.expect(count(run(w, "style"), "style")).toBe(0)
	end)

	-- Rule 7: unclear ---------------------------------------------------------------------------------------------

	t.test("unclear: a bare block in a landmark with no PropKind is flagged; a named prop passes", function()
		local w = newWorld()
		local blob = model(w.landmark, "Blob")
		part(blob, "Block", Vector3.new(4, 4, 4), Vector3.new(0, 2, 0))
		local crate = model(w.landmark, "Crate", { PropKind = "Crate" })
		part(crate, "Box", Vector3.new(3, 3, 3), Vector3.new(10, 1.5, 0), { color = WOOD })
		local f = run(w, "unclear")
		t.expect(count(f, "unclear", "warn")).toBe(1)
		t.expect(string.find(f[1].path, "Blob", 1, true) ~= nil).toBe(true)
	end)

	-- Rule 8: blocked ---------------------------------------------------------------------------------------------

	t.test("blocked: a rock at a stair's foot is an error (owner, Amber Quarry); a clear foot passes", function()
		for _, rock in { false, true } do
			local w = newWorld()
			stairs(w.landmark, 60, -60, 5, true)
			if rock then
				local bench = model(w.landmark, "Bench", { Architectural = "quarry bench" })
				part(bench, "Rock", Vector3.new(3, 4, 4), Vector3.new(59, 2, -60), { material = Enum.Material.Rock })
			end
			local f = run(w, "blocked")
			t.expect(count(f, "blocked", "error", "stair foot")).toBe(if rock then 1 else 0)
			t.expect(count(f, "blocked")).toBe(if rock then 1 else 0)
		end
	end)

	t.test("blocked: a stool on a stair's top landing only narrows it (warn)", function()
		local w = newWorld()
		stairs(w.landmark, 60, -60, 5, true)
		local stool = model(w.landmark, "Stool", { PropKind = "Stool" })
		part(stool, "Seat", Vector3.new(1.2, 0.2, 1.2), Vector3.new(72.5, 7.5, -60), { color = WOOD })
		part(stool, "Leg", Vector3.new(0.3, 2.4, 0.3), Vector3.new(72.5, 6.2, -60), { color = WOOD })
		local f = run(w, "blocked")
		t.expect(count(f, "blocked", "warn", "stair top")).toBe(1)
		t.expect(count(f, "blocked", "error")).toBe(0)
	end)

	t.test("blocked: a crate at a ladder's foot and in front of a cabin door; clear fronts pass", function()
		for _, crate in { false, true } do
			local w = newWorld()
			ladder(w, 80, -60.6, true)
			cabin(w, 0, 0, Vector3.new(4, 8, 0.3))
			if crate then
				local c1 = model(w.dressing, "Crate1", { PropKind = "Crate" })
				part(c1, "Box", Vector3.new(3, 3, 3), Vector3.new(80, 1.5, -58.5), { color = WOOD })
				local c2 = model(w.dressing, "Crate2", { PropKind = "Crate" })
				part(c2, "Box", Vector3.new(4, 4, 4), Vector3.new(0, 2, 7.6), { color = WOOD })
			end
			local f = run(w, "blocked")
			t.expect(count(f, "blocked", "error", "ladder foot")).toBe(if crate then 1 else 0)
			t.expect(count(f, "blocked", "error", "Cabin door")).toBe(if crate then 1 else 0)
		end
	end)

	t.test("blocked: decor on a KeepClear footprint or in the landmark's approach corridor", function()
		for _, inside in { false, true } do
			local w = newWorld()
			local keep = model(w.landmark, "Mine", { Architectural = "mine", KeepClear = true })
			part(keep, "Mass", Vector3.new(10, 10, 10), Vector3.new(200, 5, 0), { material = Enum.Material.Rock })
			w.landmark:SetAttribute("Approach", Vector3.new(0, 0, 1))
			local field = folder(w.zone, "IceField")
			field:SetAttribute("Landmark", Vector3.new(0, 0, -300))
			field:SetAttribute("LandmarkRadius", 10)
			field:SetAttribute("PathCount", 2)
			field:SetAttribute("Path1", Vector3.new(-100, 0, -260))
			field:SetAttribute("Path2", Vector3.new(100, 0, -260))
			field:SetAttribute("PathWidth", 10)
			local a = model(w.dressing, "Rock1", { PropKind = "Boulder" })
			part(a, "Stone", Vector3.new(2, 2, 2), Vector3.new(if inside then 203 else 230, 1, 3))
			local b = model(w.dressing, "Barrel1", { PropKind = "Barrel" })
			part(b, "Body", Vector3.new(2, 3, 2), Vector3.new(if inside then 2 else 20, 1.5, -280), { color = WOOD })
			local f = run(w, "blocked")
			t.expect(count(f, "blocked", "error", "KeepClear")).toBe(if inside then 1 else 0)
			t.expect(count(f, "blocked", "error", "approach corridor")).toBe(if inside then 1 else 0)
		end
	end)

	-- Waivers and report -------------------------------------------------------------------------------------------

	t.test("LogicOk waives the named rules (or all rules for a plain reason) and keeps the finding", function()
		local function freeNiche(ok: string?): ({ any }, { any })
			local w = newWorld()
			local m = nook(w.dressing, "Hollow", "RockHollow", Vector3.new(0, 0, 0), 1)
			if ok then
				m:SetAttribute("LogicOk", ok)
			end
			return run(w, "orphan")
		end
		local f, waived = freeNiche("orphan, hidden: backed by terrain cut in Studio")
		t.expect(count(f, "orphan")).toBe(0)
		t.expect(#waived).toBe(1)
		t.expect(waived[1].waived).toBe("backed by terrain cut in Studio")
		f, waived = freeNiche("scale: a reason for another rule")
		t.expect(count(f, "orphan")).toBe(1)
		t.expect(#waived).toBe(0)
		f, waived = freeNiche("a plain reason waives every rule")
		t.expect(count(f, "orphan")).toBe(0)
		t.expect(waived[1].waived).toBe("a plain reason waives every rule")
	end)

	t.test("findings are well formed, errors first; counts and format summarise them", function()
		local w = newWorld()
		cabin(w, 0, 0, Vector3.new(2.6, 4.6, 0.3))
		nook(w.dressing, "Hollow", "RockHollow", Vector3.new(40, 0, 0), 1)
		local hut = model(w.landmark, "Hut", { Architectural = "hut" })
		part(hut, "Floor", Vector3.new(10, 1, 10), Vector3.new(80, 0.5, 0), { color = WOOD })
		part(hut, "Roof", Vector3.new(12, 1, 12), Vector3.new(80, 6.5, 0), { color = WOOD })
		local sign = model(w.dressing, "Sign", { PropKind = "Sign" })
		part(sign, "Glow", Vector3.new(10, 10, 0.5), Vector3.new(120, 5, 0), { material = Enum.Material.Neon })
		local f = LogicLint.check(w.root)
		t.expect(#f >= 3).toBe(true)
		local known = {}
		for _, r in LogicLint.RULES do
			known[r] = true
		end
		local sawWarn = false
		for _, x in f do
			t.expect(known[x.rule]).toBe(true)
			t.expect(x.severity == "error" or x.severity == "warn").toBe(true)
			t.expect(x.zone).toBe("test")
			t.expect(typeof(x.position)).toBe("Vector3")
			t.expect(string.sub(x.path, 1, 7)).toBe("Biomes/")
			if x.severity == "warn" then
				sawWarn = true
			else
				t.expect(sawWarn).toBe(false) -- errors first
			end
		end
		local c = LogicLint.counts(f)
		t.expect(c.orphan.test.error).toBe(1)
		t.expect(c.scale.test.error >= 2).toBe(true)
		t.expect(string.find(LogicLint.format(f), "logic lint:", 1, true) ~= nil).toBe(true)
	end)
end
