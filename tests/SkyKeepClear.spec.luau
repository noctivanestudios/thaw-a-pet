--!strict
-- Owner 2026-12-10, on the Heartwood's giant tree: "А хмари щось крізь це дерево пролітають. Щоб і полярне
-- с'яйво такого не робило, бо буде некрасиво" (clouds fly through the tree; the aurora must not either).
-- Config/SkyData.KEEP_CLEAR (the tree's envelope from Shared/HeartwoodLayout), Logic/SkyLogic.keepClear and
-- .seen (clouds), Logic/AuroraLogic.keepClear (pillars). Checks, each against geometry this spec computes
-- itself (not the logic's own margin and fade):
-- 1. the envelope (HeartwoodLayout TREE, TREE_REACH, TREE_TOP) holds every part of the built tree, at most
--    TREE_SLACK loose, and the sky's keep-clear list takes it from the layout (needs the world builders:
--    `--dom` offline, or Studio);
-- 2. from cameras over the Heartwood (a grid, the court, the gate, the far edge, under the crown), on its
--    approach (the Radiant Scar, the Polar Expanse) at eye height and zoomed out, with the sky rig lagging,
--    at many server times and for several cloud layouts, no visible cloud section comes within CLEARANCE
--    of the tree's envelope;
-- 3. clouds away from the tree are untouched (the same visibility as before the fix) and from the lobby and
--    the first zones the number of clouds drawn is the same: no hole in the sky away from the tree;
-- 4. along walks at 60 frames a second (into the Heartwood, round the trunk, a zoom out and in, standing while
--    the clouds drift through) no cloud's Transparency jumps by more than STEP in one frame (never a pop);
-- 5. the aurora: from every reachable spot no visible pillar stands in the tree's envelope or shows in front
--    of it (a brute-force march along the sight lines through its bottom face), and any dimmed pillar lines
--    up with the tree;
-- 6. the guard works when it has to (a landmark tall enough to reach the aurora, injected): pillars in and in
--    front of it are hidden, the rest of the sky keeps its pillars, and a pillar's factor changes smoothly
--    between the client's updates while the player walks.
-- Runs offline: `lune run tools/sim/run_specs.luau --dom SkyKeepClear.spec` (1 needs --dom), and in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkyData = require(Shared.Config.SkyData)
local SkyLogic = require(Shared.Logic.SkyLogic)
local AuroraData = require(Shared.Config.AuroraData)
local AuroraLogic = require(Shared.Logic.AuroraLogic)
local Biomes = require(Shared.Config.Biomes)
local HubLayout = require(Shared.HubLayout)
local HL = require(Shared.HeartwoodLayout)
local Breath = require(script.Parent:WaitForChild("Breath")) :: any

-- the tree's envelope (check 1 proves it holds the built tree)
local TREE = HL.TREE
local REACH = HL.TREE_REACH
local TOP = HL.TREE.Y + HL.TREE_TOP
local BOTTOM = HL.TREE.Y

local CLEARANCE = 8 -- studs every visible cloud section and pillar keeps from the envelope
local STEP = 0.03 -- the largest change of a cloud's Transparency in one frame (a pop is more)
local AWAY = 140 -- a cloud whose outline is this far or more from the envelope is untouched
local DT = 1 / 60
local SPEED = 40 -- studs per second: faster than any walk
local SEEDS = { SkyData.SEED, 7, 90210 }
local TIMES: { number } = {}
for i = 1, 12 do
	-- server times about the live one (1.8e9 s), spread over the layers' wrap periods
	table.insert(TIMES, 1.8e9 + i * 7919.37 + (i * i) % 13 * 311.9)
end

local function check(problems: { string }, ok: boolean, message: string)
	if not ok and #problems < 12 then
		table.insert(problems, message)
	end
end

local function report(problems: { string })
	if #problems > 0 then
		error(table.concat(problems, "\n"))
	end
end

local function fmt(v: Vector3): string
	return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

local layouts: { [number]: { SkyLogic.Cloud } } = {}
local function clouds(seed: number): { SkyLogic.Cloud }
	local list = layouts[seed]
	if not list then
		list = if seed == SkyData.SEED then SkyLogic.clouds() else SkyLogic.layout(seed)
		layouts[seed] = list
	end
	return list :: { SkyLogic.Cloud }
end

-- The gap between a cloud centred at world `at` and the envelope, studs (0 or less: they meet), from its
-- sections' squares and its block's height.
local function cloudGap(c: SkyLogic.Cloud, at: Vector3): number
	local S = c.section
	local wx, wz = 0, 0
	for _, q in c.cells do
		wx, wz = math.max(wx, q[1] + 1), math.max(wz, q[2] + 1)
	end
	local lo, hi = at.Y - SkyData.THICK / 2, at.Y + SkyData.THICK / 2
	local dv = math.max(0, lo - TOP, BOTTOM - hi)
	local best = math.huge
	for _, q in c.cells do
		local qx = at.X + (q[1] + 0.5) * S - wx * S / 2
		local qz = at.Z + (q[2] + 0.5) * S - wz * S / 2
		local ex = math.max(math.abs(qx - TREE.X) - S / 2, 0)
		local ez = math.max(math.abs(qz - TREE.Z) - S / 2, 0)
		local dh = math.max(0, math.sqrt(ex * ex + ez * ez) - REACH)
		best = math.min(best, math.sqrt(dh * dh + dv * dv))
	end
	return best
end

-- the outline's horizontal gap to the envelope's side (for "away from the tree")
local function sideGap(c: SkyLogic.Cloud, at: Vector3): number
	local d = Vector3.new(at.X - TREE.X, 0, at.Z - TREE.Z).Magnitude
	return d - SkyLogic.reach(c) - REACH
end

-- what the client draws: the Transparency of a shown cloud (1: not drawn)
local function drawn(seen: number): number
	local step = SkyLogic.step(seen)
	return if step > 0 then SkyLogic.alpha(step) else 1
end

-- the visibility before the fix (the edge fade and the clear-sky zones only), as the client computed it
-- (plain numbers: a Vector3's magnitude is float32)
local function before(c: SkyLogic.Cloud, at: Vector3, cam: Vector3): number
	return math.min(
		SkyLogic.fade(math.sqrt((at.X - cam.X) ^ 2 + (at.Z - cam.Z) ^ 2)),
		SkyLogic.clear(at.X, at.Z, c.width * 0.71)
	)
end

-- camera spots (XZ, the ground at 0)
local function heartwoodSpots(): { Vector3 }
	local out: { Vector3 } = {}
	local r = HL.RECT
	for x = r.minX + 6, r.maxX - 6, 42 do
		for z = r.minZ + 6, r.maxZ - 6, 42 do
			table.insert(out, Vector3.new(x, 0, z))
		end
	end
	table.insert(out, HL.COURT.centre) -- the court
	table.insert(out, Vector3.new(HL.ARRIVAL.Position.X, 0, HL.ARRIVAL.Position.Z)) -- the arrival
	table.insert(out, Vector3.new(HL.GATE_X, 0, HL.GATE_Z)) -- the gate
	table.insert(out, Vector3.new(TREE.X, 0, r.minZ + 4)) -- the far edge, behind the trunk
	table.insert(out, Vector3.new(r.minX + 4, 0, r.minZ + 4))
	table.insert(out, Vector3.new(r.maxX - 4, 0, r.minZ + 4))
	table.insert(out, Vector3.new(TREE.X + 70, 0, TREE.Z)) -- at the trunk's foot, under the crown
	return out
end

local function approachSpots(): { Vector3 }
	local out: { Vector3 } = {}
	for _, id in { "sanctum", Biomes.list[#Biomes.list - 1].id } do
		local b = Biomes.byId[id]
		local hx, hz = b.size.X / 2 - 10, b.size.Y / 2 - 10
		for _, f in { { -1, -1 }, { 1, -1 }, { 0, 0 }, { -1, 1 }, { 1, 1 }, { 0, -1 } } do
			table.insert(out, Vector3.new(b.origin.X + f[1] * hx, 0, b.origin.Z + f[2] * hz))
		end
	end
	return out
end

-- far from the tree: the lobby and the first zones
local function farSpots(): { Vector3 }
	local out: { Vector3 } = {
		Vector3.new(0, 0, 0),
		Vector3.new(-HubLayout.LOBBY_HALF_X + 10, 0, HubLayout.LOBBY_MAX_Z - 10),
	}
	for i = 1, 5 do
		table.insert(out, Biomes.list[i].origin)
	end
	return out
end

-- eye heights over the ground: standing, on a root, zoomed out (the camera reaches about 400 studs up)
local EYES = { 6, 60, 200, 380 }
-- the sky rig's height lag from the eye (it chases the camera with a lag; it re-centres past 400)
local LAGS = { 0, -180, 120 }

-- the sky rig's height for an eye and a lag: it never sinks under the lowest eye (it follows the camera)
local function rigY(cam: Vector3, lag: number): number
	return math.max(5, cam.Y + lag)
end

-- A pillar seen from `eye`: the least gap (studs, the larger of horizontal and vertical) between the
-- envelope and the sight lines from the eye through its bottom face (a 5 x 5 grid of points), at the
-- pillar and beyond it, by brute force (marched in steps of at most 5 studs); `bound` or more is reported
-- as `bound` (a line that provably stays that far off is not marched: it only rises past the pillar).
type Envelope = { centre: Vector3, radius: number, top: number, bottom: number }
local TREE_ENV: Envelope = { centre = TREE, radius = REACH, top = TOP, bottom = BOTTOM }

-- the distance from (0, 0) to the segment a-b (XZ)
local function segDist(ax: number, az: number, bx: number, bz: number): number
	local ux, uz = bx - ax, bz - az
	local uu = ux * ux + uz * uz
	local k = if uu > 0 then math.clamp(-(ax * ux + az * uz) / uu, 0, 1) else 0
	local x, z = ax + k * ux, az + k * uz
	return math.sqrt(x * x + z * z)
end

local function pillarGap(base: Vector3, size: number, eye: Vector3, env: Envelope, bound: number): number
	if base.Y - env.top >= bound then
		return bound
	end
	local best = bound
	for i = 0, 4 do
		for j = 0, 4 do
			local q = base + Vector3.new((i / 4 - 0.5) * size, 0, (j / 4 - 0.5) * size)
			local d = q - eye
			-- past `last` the line is over the top by `bound` or more
			local last = 1
			if d.Y > 0 then
				last = math.max(1, (env.top + bound - eye.Y) / d.Y)
			end
			local far = eye + d * last
			local off = segDist(q.X - env.centre.X, q.Z - env.centre.Z, far.X - env.centre.X, far.Z - env.centre.Z)
			if off - env.radius >= best then
				continue
			end
			local len = d.Magnitude
			local steps = math.clamp(math.ceil((last - 1) * len / 5), 1, 3000)
			for k = 0, steps do
				local s = 1 + (last - 1) * k / steps
				local p = eye + d * s
				local h = Vector3.new(p.X - env.centre.X, 0, p.Z - env.centre.Z).Magnitude - env.radius
				local v = math.max(p.Y - env.top, env.bottom - p.Y)
				best = math.min(best, math.max(h, v))
			end
		end
	end
	return best
end

-- every reachable camera spot over the whole world (lobby corners, each zone's corners and centre, the
-- Heartwood)
local function worldSpots(): { Vector3 }
	local out: { Vector3 } = {
		Vector3.new(-HubLayout.LOBBY_HALF_X, 0, HubLayout.LOBBY_MAX_Z),
		Vector3.new(HubLayout.LOBBY_HALF_X, 0, HubLayout.LOBBY_MAX_Z),
		Vector3.new(0, 0, 0),
	}
	for _, b in Biomes.list do
		local hx, hz = b.size.X / 2, b.size.Y / 2
		for _, f in { { -1, -1 }, { 1, -1 }, { 0, 0 }, { -1, 1 }, { 1, 1 } } do
			table.insert(out, Vector3.new(b.origin.X + f[1] * hx, 0, b.origin.Z + f[2] * hz))
		end
	end
	for _, p in heartwoodSpots() do
		table.insert(out, p)
	end
	return out
end

-- the sky rig's offset from the eye (a lag, under the 400-stud re-centre)
local RIG_LAGS = { Vector3.zero, Vector3.new(0, -300, 0), Vector3.new(0, 200, 250), Vector3.new(-220, -150, -220) }

return function(runner: any)
	-- each test starts with a breath, and the long loops take one too (tests/Breath)
	local t = Breath.tests(runner)
	-- 1 ----------------------------------------------------------------------------------------------------
	t.test("1. the tree's envelope in the shared layout holds the built tree, snugly; the sky reads it", function()
		local problems = {}
		local entry: SkyData.Volume? = nil
		for _, v in SkyData.KEEP_CLEAR do
			if v.id == "heartwoodTree" then
				entry = v
			end
		end
		check(problems, entry ~= nil, "no keep-clear entry for the Heartwood's tree")
		if entry then
			check(problems, entry.centre == HL.TREE, "the entry is not at HeartwoodLayout.TREE")
			check(problems, entry.radius == HL.TREE_REACH, "the entry's radius is not HeartwoodLayout.TREE_REACH")
			check(problems, entry.top == TOP and entry.bottom == BOTTOM, "the entry's heights are not the layout's")
		end
		local WB = ServerStorage:FindFirstChild("WorldBuilders")
		if not WB then
			report(problems)
			t.skip("needs the world builders (Studio, or --dom offline)")
			return
		end
		local Heartwood = require(WB:WaitForChild("Heartwood")) :: any
		local Bounds = require(WB:WaitForChild("Bounds")) :: any
		local Kit = require(WB:WaitForChild("Kit")) :: any
		local root = Instance.new("Model")
		root.Name = "World"
		local hw = Heartwood.build(Bounds.buildHeartwood(root), nil)
		Kit.square = true
		local tree: Instance? = hw:FindFirstChild(Heartwood.TREE_NAME)
		check(problems, tree ~= nil, "no tree built")
		local top, reach, n = -math.huge, 0, 0
		if tree then
			for _, d in tree:GetDescendants() do
				if d:IsA("BasePart") then
					n += 1
					local h = d.Size / 2
					for _, sx in { -1, 1 } do
						for _, sy in { -1, 1 } do
							for _, sz in { -1, 1 } do
								local p = d.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
								top = math.max(top, p.Y)
								reach = math.max(reach, Vector3.new(p.X - TREE.X, 0, p.Z - TREE.Z).Magnitude)
							end
						end
					end
				end
			end
		end
		root:Destroy()
		check(problems, n > 100, `the tree has only {n} parts`)
		check(problems, top <= TOP, string.format("the tree rises to %.1f, over the envelope's %d", top, TOP))
		check(
			problems,
			reach <= REACH,
			string.format("the tree reaches %.1f out, past the envelope's %d", reach, REACH)
		)
		check(
			problems,
			TOP - top <= HL.TREE_SLACK and REACH - reach <= HL.TREE_SLACK,
			string.format("the envelope is loose: top %.1f of %d, reach %.1f of %d", top, TOP, reach, REACH)
		)
		report(problems)
	end)

	-- 2 ----------------------------------------------------------------------------------------------------
	t.test("2. no visible cloud comes near the tree, from the Heartwood and its approach, at any time", function()
		local problems = {}
		local spots = heartwoodSpots()
		for _, p in approachSpots() do
			Breath.take()
			table.insert(spots, p)
		end
		local samples, near = 0, 0
		for _, seed in SEEDS do
			for _, c in clouds(seed) do
				Breath.take()
				for _, p in spots do
					for _, eye in EYES do
						local cam = Vector3.new(p.X, p.Y + eye, p.Z)
						for _, lag in LAGS do
							for _, time in TIMES do
								local at = SkyLogic.centre(c, cam, time, rigY(cam, lag))
								local seen = SkyLogic.seen(c, at, cam)
								samples += 1
								-- every section lies within reach of the centre: farther off, the gap is wider
								if drawn(seen) < 1 and sideGap(c, at) < 200 then
									local gap = cloudGap(c, at)
									near += if gap < 200 then 1 else 0
									check(
										problems,
										gap >= CLEARANCE,
										string.format(
											"seed %d: a cloud (%s, %d sections) shows %.2f visible %.1f studs from the tree at %s, camera %s",
											seed,
											c.size,
											#c.cells,
											1 - drawn(seen),
											gap,
											fmt(at),
											fmt(cam)
										)
									)
								end
							end
						end
					end
				end
			end
		end
		-- the samples reach the tree's neighbourhood (not a vacuous pass)
		check(problems, near > 100, `only {near} of {samples} drawn clouds came within 200 studs of the tree`)
		report(problems)
	end)

	-- 3 ----------------------------------------------------------------------------------------------------
	t.test("3. no hole away from the tree: far clouds untouched, the same count from the lobby and zones", function()
		local problems = {}
		local spots = heartwoodSpots()
		for _, p in approachSpots() do
			Breath.take()
			table.insert(spots, p)
		end
		local hidden = 0
		for _, seed in SEEDS do
			for _, c in clouds(seed) do
				Breath.take()
				for _, p in spots do
					for _, eye in EYES do
						local cam = Vector3.new(p.X, p.Y + eye, p.Z)
						for _, time in TIMES do
							local at = SkyLogic.centre(c, cam, time, cam.Y)
							local now, was = SkyLogic.seen(c, at, cam), before(c, at, cam)
							check(problems, now <= was, "a cloud shows more than before the fix")
							if now < was then
								hidden += 1
								check(
									problems,
									sideGap(c, at) < AWAY,
									string.format(
										"a cloud %.0f studs from the tree is dimmed (%.2f, was %.2f)",
										sideGap(c, at),
										now,
										was
									)
								)
							end
						end
					end
				end
			end
		end
		check(problems, hidden > 0, "no cloud near the tree was ever dimmed")
		for _, seed in SEEDS do
			for _, p in farSpots() do
				Breath.take()
				for _, eye in EYES do
					local cam = Vector3.new(p.X, p.Y + eye, p.Z)
					for _, time in TIMES do
						local count, countBefore = 0, 0
						for _, c in clouds(seed) do
							local at = SkyLogic.centre(c, cam, time, cam.Y)
							count += if drawn(SkyLogic.seen(c, at, cam)) < 1 then 1 else 0
							countBefore += if drawn(before(c, at, cam)) < 1 then 1 else 0
						end
						check(
							problems,
							count == countBefore,
							`seed {seed}: {count} clouds drawn at {fmt(cam)}, {countBefore} before the fix`
						)
					end
				end
			end
		end
		report(problems)
	end)

	-- 4 ----------------------------------------------------------------------------------------------------
	t.test("4. a cloud fades in and out near the tree without a pop, frame by frame", function()
		local problems = {}
		-- the walks: (eye position at u in 0..1, duration in seconds)
		type Walk = { name: string, at: (u: number) -> Vector3, seconds: number }
		local court = HL.COURT.centre
		local arrival = HL.ARRIVAL.Position
		local polar = Biomes.list[#Biomes.list - 1].origin
		local function line(a: Vector3, b: Vector3): (number) -> Vector3
			return function(u: number): Vector3
				return a:Lerp(b, u)
			end
		end
		local around = 130
		local walks: { Walk } = {
			-- from the Polar Expanse through the Scar into the Heartwood, at eye height
			{
				name = "approach",
				at = line(polar + Vector3.new(0, 6, 0), Vector3.new(arrival.X, 6, arrival.Z)),
				seconds = (polar - arrival).Magnitude / SPEED,
			},
			-- the gate to the court, round the trunk and out to the far edge
			{
				name = "round the trunk",
				at = function(u: number): Vector3
					local a = u * 2 * math.pi
					return Vector3.new(TREE.X + math.sin(a) * around, 6, TREE.Z + math.cos(a) * around)
				end,
				seconds = 2 * math.pi * around / SPEED,
			},
			{
				name = "court to far edge",
				at = line(Vector3.new(court.X, 6, court.Z), Vector3.new(HL.RECT.maxX - 8, 6, HL.RECT.minZ + 8)),
				seconds = 360 / SPEED,
			},
			-- a zoom out and back in at the court (under the rig's 400-stud re-centre)
			{
				name = "zoom",
				at = function(u: number): Vector3
					local k = 0.5 - 0.5 * math.cos(u * 2 * math.pi * 3)
					return Vector3.new(court.X, 6 + 290 * k, court.Z)
				end,
				seconds = 9,
			},
			-- standing at the court while the clouds drift past the crown
			{
				name = "standing",
				at = function(_u: number): Vector3
					return Vector3.new(court.X, 6, court.Z)
				end,
				seconds = 120,
			},
		}
		local frames, changes, worst = 0, 0, 0
		for _, seed in { SEEDS[1], SEEDS[2] } do
			local list = clouds(seed)
			for wi, walk in walks do
				Breath.take()
				for ti = 1, 3 do
					local time0 = TIMES[(wi * 3 + ti) % #TIMES + 1]
					local n = math.ceil(walk.seconds / DT)
					local cam = walk.at(0)
					local rig = cam
					local last: { number } = {}
					for f = 0, n do
						cam = walk.at(f / n)
						rig = AuroraLogic.follow(rig, cam, DT)
						local time = time0 + f * DT
						for i, c in list do
							local at = SkyLogic.centre(c, cam, time, rig.Y)
							local a = drawn(SkyLogic.seen(c, at, cam))
							local prev = last[i]
							if prev then
								local jump = math.abs(a - prev)
								worst = math.max(worst, jump)
								changes += if jump > 0 then 1 else 0
								check(
									problems,
									jump <= STEP,
									string.format(
										"seed %d, %s: a cloud's Transparency jumps %.3f -> %.3f in one frame at %s",
										seed,
										walk.name,
										prev,
										a,
										fmt(at)
									)
								)
							end
							last[i] = a
							if a < 1 and sideGap(c, at) < CLEARANCE then
								check(
									problems,
									cloudGap(c, at) >= CLEARANCE,
									`seed {seed}, {walk.name}: a drawn cloud meets the tree at {fmt(at)}`
								)
							end
						end
						frames += 1
					end
				end
			end
		end
		-- the walks did see clouds fade (not a vacuous pass)
		check(problems, changes > 200, `only {changes} fade steps in {frames} frames`)
		report(problems)
	end)

	-- 5 ----------------------------------------------------------------------------------------------------
	t.test("5. no aurora pillar stands in the tree or shows in front of it, from anywhere in the world", function()
		local problems = {}
		local pillars = AuroraLogic.pillars()
		local dimmed, marched = 0, 0
		for _, p in worldSpots() do
			Breath.take()
			for _, eye in EYES do
				local cam = Vector3.new(p.X, p.Y + eye, p.Z)
				for _, lag in RIG_LAGS do
					local rig = cam + lag
					rig = Vector3.new(rig.X, math.max(5, rig.Y), rig.Z)
					for _, pl in pillars do
						local base = rig + pl.base
						local k = AuroraLogic.keepClear(base, pl.size, cam)
						local bound = AWAY + pl.size
						-- only a pillar whose base is under the envelope's top (and the bound) can come near it
						if base.Y < TOP + bound then
							marched += 1
							local gap = pillarGap(base, pl.size, cam, TREE_ENV, bound)
							if k > 0 then
								check(
									problems,
									gap >= CLEARANCE,
									string.format(
										"a pillar shows (%.2f) %.1f studs from the tree's envelope: base %s, camera %s",
										k,
										gap,
										fmt(base),
										fmt(cam)
									)
								)
							end
							if k < 1 then
								dimmed += 1
								check(problems, gap < bound, `a pillar {gap} studs off the tree is dimmed`)
							end
						elseif k < 1 then
							check(problems, false, `a pillar high over the tree is dimmed at {fmt(base)}`)
						end
					end
				end
			end
		end
		check(problems, marched > 0, "no pillar came low enough to march")
		report(problems)
		-- no pillar is near the tree from where players stand: nothing is dimmed today (the guard waits for a
		-- taller landmark or a lower aurora; test 6 shows it works)
		t.expect(`{dimmed} pillars dimmed`).toBe("0 pillars dimmed")
	end)

	-- 6 ----------------------------------------------------------------------------------------------------
	t.test("6. a landmark that reaches the aurora: pillars in and in front of it hidden, smoothly", function()
		local problems = {}
		-- a hypothetical spire in the Heartwood, through the aurora's main layer, and a second landmark (the list)
		local spire: SkyData.Volume = { id = "spire", centre = TREE, radius = 260, bottom = 0, top = 1500 }
		local tower: SkyData.Volume =
			{ id = "tower", centre = Biomes.list[3].origin, radius = 120, bottom = 0, top = 1300 }
		local volumes = { spire, tower }
		local envs: { Envelope } = {
			{ centre = spire.centre, radius = spire.radius, top = spire.top, bottom = spire.bottom },
			{ centre = tower.centre, radius = tower.radius, top = tower.top, bottom = tower.bottom },
		}
		local pillars = AuroraLogic.pillars()
		local spots = { Vector3.new(0, 0, 0), Biomes.list[2].origin, Biomes.list[6].origin, Biomes.byId.sanctum.origin }
		table.insert(spots, HL.COURT.centre)
		table.insert(spots, Vector3.new(HL.RECT.minX + 10, 0, HL.RECT.minZ + 10))
		local hidden, kept, total = 0, 0, 0
		for _, p in spots do
			Breath.take()
			for _, eye in { 6, 200 } do
				local cam = Vector3.new(p.X, p.Y + eye, p.Z)
				for _, pl in pillars do
					local base = cam + pl.base
					local k = AuroraLogic.keepClear(base, pl.size, cam, volumes)
					total += 1
					local bound = AWAY + pl.size
					local gap = bound
					for _, env in envs do
						gap = math.min(gap, pillarGap(base, pl.size, cam, env, bound))
					end
					if k > 0 then
						check(
							problems,
							gap >= CLEARANCE,
							string.format("a pillar shows (%.2f) %.1f studs from a landmark at %s", k, gap, fmt(base))
						)
					end
					if k == 0 then
						hidden += 1
					else
						kept += 1
					end
					if k < 1 then
						check(problems, gap < bound, string.format("a pillar %.0f studs off is dimmed", gap))
					end
				end
			end
		end
		check(problems, hidden > 20, `only {hidden} pillars hidden by the landmarks`)
		check(problems, kept > total * 0.7, `only {kept} of {total} pillars kept: a hole away from the landmarks`)
		-- smooth: walking at SPEED, the client updates each pillar every SLICES / 10 s; its factor changes by
		-- no more than the flicker's own step in that time (about 0.26)
		local every = AuroraData.SLICES / 10
		local worst = 0
		for _, pair in
			{ { Biomes.byId.sanctum.origin, HL.COURT.centre }, { Biomes.list[2].origin, Biomes.list[4].origin } }
		do
			local a, b = pair[1] + Vector3.new(0, 6, 0), pair[2] + Vector3.new(0, 6, 0)
			local n = math.ceil((b - a).Magnitude / SPEED / every)
			local cam, rig = a, a
			local last: { number } = {}
			for f = 0, n do
				cam = a:Lerp(b, f / n)
				rig = AuroraLogic.follow(rig, cam, every)
				for i, pl in pillars do
					local k = AuroraLogic.keepClear(rig + pl.base, pl.size, cam, volumes)
					if last[i] then
						worst = math.max(worst, math.abs(k - last[i]))
					end
					last[i] = k
				end
			end
		end
		check(problems, worst <= 0.26, string.format("a pillar's factor jumps %.2f between updates", worst))
		report(problems)
	end)
end
