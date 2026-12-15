--!strict
-- Runners and low snow drifts (spec rev 86, Studio gate 2026-12-05, CAT-03). In 3 chases a runner's
-- ground point lay inside a drift (Dressing drift*.WindwardA / WindwardB, 1.2-1.6 studs, collidable).
-- Real, not a bounding-box artefact: the runner's eyes are rays at knee height (1 stud), most of a
-- drift is lower than that, so it waded through the low ends with its feet under the snow. A drift
-- is now ground the runner steps over (CatchLogic.RUNNER_GROUND): Systems/Catch leaves drifts out of
-- the eyes and puts them in the floor; re-frozen blocks still stand only on Ground and Path.
-- The drifts here are the world builder's own (Scenery), measured with their exact wedge shapes.
-- Offline: lune run tools/sim/run_specs.luau --dom RunnerGround.spec

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local DT = 0.1

type Wedge = { part: BasePart, planes: { { any } } }

-- A WedgePart's solid in its own space (tall at +Z, the slope rising from the front-bottom edge):
-- |x| <= sx/2, y >= -sy/2, z <= sz/2 and y * sz - z * sy <= 0.
local function wedgeOf(p: BasePart): Wedge
	local s = p.Size
	return {
		part = p,
		planes = {
			{ Vector3.new(1, 0, 0), s.X / 2 },
			{ Vector3.new(-1, 0, 0), s.X / 2 },
			{ Vector3.new(0, -1, 0), s.Y / 2 },
			{ Vector3.new(0, 0, 1), s.Z / 2 },
			{ Vector3.new(0, s.Z, -s.Y).Unit, 0 },
		},
	}
end

-- Where the ray o + d t (0 <= t <= tmax) enters the wedge, nil when it misses or starts inside (as
-- Workspace:Raycast).
local function enter(w: Wedge, o: Vector3, d: Vector3, tmax: number): number?
	local cf = w.part.CFrame
	local lo, ld = cf:PointToObjectSpace(o), cf:VectorToObjectSpace(d)
	local t0, t1, entered = 0, tmax, false
	for _, q in w.planes do
		local n, c = q[1] :: Vector3, q[2] :: number
		local num, den = c - n:Dot(lo), n:Dot(ld)
		if math.abs(den) < 1e-9 then
			if num < 0 then
				return nil
			end
		elseif den > 0 then
			t1 = math.min(t1, num / den)
		elseif num / den > t0 then
			t0, entered = num / den, true
		end
		if t0 > t1 then
			return nil
		end
	end
	return if entered then t0 else nil
end

local function near(w: Wedge, x: number, z: number, r: number): boolean
	local c = w.part.Position
	return math.abs(c.X - x) < r and math.abs(c.Z - z) < r
end

-- The highest drift surface at or below `fromY` over (x, z), nil when none is there.
local function driftTop(wedges: { Wedge }, x: number, z: number, fromY: number): number?
	local top: number? = nil
	for _, w in wedges do
		if near(w, x, z, 8) then
			local t = enter(w, Vector3.new(x, fromY, z), Vector3.new(0, -1, 0), fromY + 2)
			if t and (top == nil or fromY - t > (top :: number)) then
				top = fromY - t
			end
		end
	end
	return top
end

-- A field of the builder's drifts on flat ground (y = 0), detached from the Workspace.
local function driftField(count: number, half: number, seed: number): ({ Wedge }, { Model })
	local Scenery = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Scenery")) :: any
	local polar = Biomes.byId.polar
	local root = Instance.new("Folder")
	local rng = Random.new(seed)
	local wedges: { Wedge } = {}
	local models: { Model } = {}
	Scenery.resetRegistry()
	for i = 1, count do
		local pos = Vector3.new(rng:NextNumber(-half, half), 0, rng:NextNumber(-half, half))
		local m = Scenery.place(
			"drift",
			root,
			`drift{i}`,
			pos,
			rng:NextNumber() * math.pi * 2,
			0.8 + rng:NextNumber() * 0.7,
			polar,
			rng
		)
		table.insert(models, m)
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(wedges, wedgeOf(d))
			end
		end
	end
	Scenery.resetRegistry()
	return wedges, models
end

-- The old eyes (gate 2026-12-05): a knee-high ray that sees the drift wedges.
local function kneeProbe(wedges: { Wedge })
	return function(o: Vector3, dir: Vector3, range: number): (number, Vector3?)
		local from = Vector3.new(o.X, o.Y + 1, o.Z)
		local best = range
		for _, w in wedges do
			if near(w, from.X, from.Z, range + 8) then
				local t = enter(w, from, dir, range)
				if t and t < best then
					best = t
				end
			end
		end
		return best, if best < range then -dir else nil
	end
end

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Chases `arch` over the field for `seconds`: the owner walks at 16 studs/s at it and stops 3 studs
-- short. Returns the deepest its ground point lay under a drift's snow, the ticks it stood on a
-- drift, the slowest fleeing tick (share of its top speed) and the highest it stood.
local function chase(arch: string, wedges: { Wedge }, walkOver: boolean, seed: number): (number, number, number, number)
	local start = Vector3.new(0, 0, 0)
	local r = CatchLogic.newRunner(start, Vector3.new(0, 0, 1))
	local w: any = {
		owner = start - Vector3.new(0, 0, 8),
		others = {},
		home = start,
		boundsCentre = Vector3.zero,
		boundsHalf = Vector2.new(70, 70),
		speedMult = 1,
		maxSpeed = CatchLogic.speedCap(0),
		floorY = 0,
	}
	if walkOver then
		-- rev 86: the eyes do not see drifts; the floor is the ground and the drifts' tops
		w.floor = function(x: number, z: number, fromY: number): number?
			local top = driftTop(wedges, x, z, fromY)
			return if top and top > 0 then top else 0
		end
	else
		w.probe = kneeProbe(wedges)
	end
	local top = math.min(CatchLogic.TUNING[arch].speed, CatchLogic.speedCap(0))
	local rng = Random.new(seed)
	local deepest, onDrift, slowest, highest = 0, 0, math.huge, -math.huge
	local now = 0
	while now < 20 - 1e-9 do
		now += DT
		local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
		if to.Magnitude > 3 then
			w.owner += to.Unit * math.min(1.6, to.Magnitude - 3)
		end
		w.home = r.pos -- the leash never in the way: this is about the ground
		local before = r.pos
		CatchLogic.steer(r, arch, w, DT, rng)
		local snow = driftTop(wedges, r.pos.X, r.pos.Z, r.pos.Y + 4)
		if snow and snow > 0 then
			deepest = math.max(deepest, snow - r.pos.Y)
			if r.pos.Y > 0.05 then
				onDrift += 1
			end
		end
		highest = math.max(highest, r.pos.Y)
		if now > 0.5 and not r.vanished and not r.blinked and hdist(r.pos, w.owner) < 20 then
			slowest = math.min(slowest, hdist(r.pos, before) / DT / top)
		end
	end
	return deepest, onDrift, slowest, highest
end

return function(t: any)
	local wedges: { Wedge }, models: { Model } = {}, {}
	local ok, built = pcall(function()
		wedges, models = driftField(90, 70, 86)
	end)

	t.test("rev 86: the world's snow drifts are ground runners walk over, under CLIMB", function()
		if not ok then
			t.skip(`needs an instance tree (Studio or --dom): {built}`)
		end
		t.expect(#models).toBe(90)
		local tallest = 0
		for _, m in models do
			t.expect(CatchLogic.RUNNER_GROUND[m:GetAttribute("PropKind")]).toBe(true)
			local cf, size = m:GetBoundingBox()
			for gx = -1, 1, 0.1 do
				for gz = -1, 1, 0.1 do
					local p = cf:PointToWorldSpace(Vector3.new(gx * size.X / 2, 0, gz * size.Z / 2))
					tallest = math.max(tallest, driftTop(wedges, p.X, p.Z, 10) or 0)
				end
			end
		end
		-- a player walks over them; a runner may stand at most CLIMB above the zone floor
		t.expect(tallest > 1).toBe(true)
		t.expect(tallest <= CatchLogic.CLIMB - 0.3).toBe(true)
		-- nothing else is walked over
		local kinds = 0
		for _ in CatchLogic.RUNNER_GROUND do
			kinds += 1
		end
		t.expect(kinds).toBe(1)
	end)

	t.test("gate 2026-12-05: runners step over low drifts, never wade through them, and drifts add no stall", function()
		if not ok then
			t.skip(`needs an instance tree (Studio or --dom): {built}`)
		end
		local oldDeep, newOn = 0, 0
		local flatSlow: { string } = {}
		for _, a in Archetypes.list do
			for seed = 1, 3 do
				-- the old wiring: knee-high eyes that see the wedges, flat floor. Its feet go under the snow.
				local deepOld = chase(a.id, wedges, false, seed)
				oldDeep = math.max(oldDeep, deepOld)
				-- rev 86: over the drifts, never under their snow, never above CLIMB, never a stall
				local deep, on, slowest, highest = chase(a.id, wedges, true, seed)
				newOn += on
				-- QA 2026-12-05 eve: Studio's Random gave the jumper's seed 3 a slowest tick of 0.347 x top.
				-- Offline, 25 seeds show the same slow ticks on flat ground with no drift at all (the
				-- steering in this close chase: the owner 3 studs behind, the leash on the pet), so "a
				-- stall" here is one the drifts add: the same chase on flat ground is the baseline.
				-- Absolute "no stop-go" stays with Catch.spec.
				local _, _, flatSlowest = chase(a.id, {}, true, seed)
				if flatSlowest < 0.4 then
					table.insert(flatSlow, string.format("%s %d: %.2f", a.id, seed, flatSlowest))
				end
				local stall = slowest < math.min(0.4, flatSlowest) - 0.05
				if deep > 0.02 or highest > CatchLogic.CLIMB + 1e-6 or stall then
					error(
						`{a.id} seed {seed}: {deep} studs under the snow, highest {highest}, slowest {slowest} x top (flat ground {flatSlowest})`,
						0
					)
				end
			end
		end
		print(
			string.format(
				"rev 86 drifts: old eyes %.2f studs under the snow at worst; %d ticks on drifts now; flat-ground slow ticks: %s",
				oldDeep,
				newOn,
				if #flatSlow > 0 then table.concat(flatSlow, ", ") else "none"
			)
		)
		-- the defect is real with the old eyes (a ground point well under a drift's snow) ...
		t.expect(oldDeep > 0.3).toBe(true)
		-- ... and the runners now really cross drifts (on top of them)
		t.expect(newOn > 20).toBe(true)
	end)

	-- Codex audit 2026-12-05 P2: the zone-wide re-freeze search took its base from the runners' floor
	-- (floorProvider -> floorAt, drifts included) while the search round the pet used the Ground/Path
	-- ground; the placement box starts above the base, so a drift crest passed, and a parked prize stands
	-- straight from its search. The wiring, read from the server source (no engine offline; the
	-- behaviour is CatchEngine.spec "Codex P2 ..." in Play): every re-freeze search takes the re-freeze
	-- ground, never the runners' floor, and the base is checked again as the block stands. Fails on the
	-- old Systems/Catch (zoneSpot called floorProvider; no base check).
	t.test(
		"Codex P2: every re-freeze search stands blocks on Ground/Path; the base is rechecked as it stands",
		function()
			local fs: any = nil
			pcall(function()
				fs = (require :: any)("@lune/fs")
			end)
			if not fs then
				t.skip("reads the server source (offline runner)")
			end
			local code = string.gsub(fs.readFile("src/server/Systems/Catch.luau"), "%-%-[^\n]*", "")
			-- a top-level function's body: from its header to the first `end` at the start of a line
			local function body(header: string): string
				local a = string.find(code, header, 1, true)
				t.expect(`{header} found {a ~= nil}`).toBe(`{header} found true`)
				if not a then
					return ""
				end
				local b = string.find(code, "\nend\n", a, true)
				return string.sub(code, a, b or #code)
			end
			local searches = {
				"local function refreezeSpot(",
				"function Catch.zoneSpot(",
				"function Catch.recheckSpot(",
			}
			if string.find(code, "function Catch.spotNear(", 1, true) then
				table.insert(searches, "function Catch.spotNear(") -- QA catchNear's search (2026-12-05)
			end
			for _, header in searches do
				local text = body(header)
				for _, runnerFloor in { "floorProvider", "floorAt" } do
					local uses = string.find(text, runnerFloor, 1, true) ~= nil
					t.expect(`{header} uses {runnerFloor}: {uses}`).toBe(`{header} uses {runnerFloor}: false`)
				end
			end
			t.expect(string.find(body("function Catch.zoneSpot("), "groundAt", 1, true) ~= nil).toBe(true)
			-- the base, again as it stands: the grown ice's recheck and a parked prize's spot
			local recheck = body("function Catch.recheckSpot(")
			t.expect(select(2, string.gsub(recheck, "onGround%(", "")) >= 2).toBe(true)
			local parked = body("local function tickParked(")
			local check, stand = string.find(parked, "onGround(", 1, true), string.find(parked, "standBlock(", 1, true)
			t.expect(`{check ~= nil and stand ~= nil and check < stand}`).toBe("true")
		end
	)
end
