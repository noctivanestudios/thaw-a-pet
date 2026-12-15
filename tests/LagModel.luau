--!strict
-- Offline model of what an owner's screen shows during a chase on a jittery connection (CAT-03-AC8,
-- 2026-12-05: Studio saw the drawn pet counted in range 1.1 s late under 25 +- 150 ms jitter). Pure:
-- no Instances, no services; used by tests/CatchLag.spec.luau and `catch_sim.luau --lag`.
--
-- One true clock for every peer. Per step:
-- * Server: the runner moves along a scripted path; every CatchLogic.TICK it records its trail,
--   publishes the stamped pose (the Pose attribute) and decides "in range" exactly as Systems/Catch
--   does (CatchLogic.nearOwner with the look-back rule under test, the owner as the server sees them).
-- * Server to client (inbound): the pose goes out in the replication pass of its frame; each packet
--   waits min + jitter; reliable ordered delivery, so a late packet holds back the ones after it. The
--   client reads the attribute once per frame (two poses that land between frames: only the newer).
-- * Client: the game's own SnapshotLogic buffer (push on arrival, sample every frame with its clock
--   offset adaptation) and CatchController's DRAW_SMOOTH, so the drawn pet lags the server by the
--   interpolation buffer + the one-way trip, as in the game.
-- * Owner: walks to keep the DRAWN pet at `keep` x net radius (default 0.79: just inside the 0.8 x
--   radius of CAT-03-AC8), at most at their walk speed: the hardest honest chase for that rule.
-- * Client to server (outbound): the character's position, `upRate` times a second, each packet
--   min + jitter late, newest wins (physics is sequenced); the server uses it `hold` s older (its own
--   smoothing of a remote character: not documented by Roblox, so a parameter).
-- * GetNetworkPing: the links' mean round trip, unless `ping` gives the reading.
--
-- AC8 check at every server tick, with the client's state at that moment: the drawn pet (or the real
-- one) has been within 0.8 x radius of the owner's true position for more than 0.2 s, but the server
-- does not count it in range: a miss. `late` is how long the drawn pet had been covered when the
-- server first counted it (what the Studio probe called a late flag).
--
-- Studio 2026-12-05 eve (main f4605cd, temple_mouse at Boots 21, net 3): the late flags left after the
-- drawLagMax cap came at the start of a chase (0.53 s; 1.13 s under jitter) and while the owner
-- bunny-hopped (0.5 s; 0.67 s under jitter); the pose trip measured on the client (server clock at
-- arrival less the stamp) was 0.115 s at p10 and about 0.13 s at the median against a ping/2 of 0.065 s.
-- Two cases cover that:
-- * `start`: the chase from its release. The runner stands in the block (the release pose and the
--   first trail entry, t = 0); the server's first tick comes 0-1 TICK later and already moves a whole
--   TICK (its loop's dt), bolting at CatchLogic.START x its speed and speeding up at `accel`; the owner
--   stands `startGap` x radius behind the block and moves after `react` s; AC8 is checked from t = 0.
-- * `hop`: the owner bunny-hops (7.2-stud jumps, straight back up on landing) and the server's view of
--   them while they are in the air is `airHold` s older than on the ground (Roblox does not document
--   how the server smooths a remote falling character: a parameter, like `hold`).
-- The client measures the pose trip as the game does (SnapshotLogic.tripStep) and passes it with the
-- ping to `drawMax`.
-- CAT-05 (rev 173): path "flight" flees along +X and plays the flight act at each of `flights` (s) as the
-- server steps it: the tell (TWISTS.flight.tell s at tellMult x speed), the arc (CatchLogic.flyAt over
-- flyAir(flyLength, walk) s, `flyPeak` high), the landing (landFor s at landMult x speed), then runs on.
-- The pet counts as covered on screen only within HEIGHT_TOL of the owner's height (the ring's own rule:
-- in range only within 6 studs of the owner's height), so the arc's top is never a miss; `cuts` counts
-- the poses the client's SnapshotLogic took for a jump (a false teleport) and `actCovered` the server
-- ticks in a tell or a landing with the drawn pet covered (AC8 is held through them).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic)
local SnapshotLogic = require(ReplicatedStorage.Shared.Logic.SnapshotLogic)
local Archetypes = require(ReplicatedStorage.Shared.Config.Archetypes)

local LagModel = {}

LagModel.FRAME = 1 / 60 -- client and server frame
LagModel.DRAW_SMOOTH = 25 -- CatchController.DRAW_SMOOTH (1/s)
LagModel.COVER = 0.8 -- share of the net radius (CAT-03-AC8)
LagModel.HOLD_FOR = 0.2 -- s covered before it must count (CAT-03-AC8)

-- One direction of the connection, seconds. `shape`: how the jitter is spread over [0, jitter]:
-- "uniform" (mean jitter / 2) or "skewed" (product of two uniforms, mean jitter / 4: most packets
-- quick, a few late; the Studio ping reading of 128-161 ms at 25 + 150 ms each way fits it better).
export type Link = { min: number, jitter: number, shape: string? }

export type Case = {
	speed: number, -- runner studs/s
	walk: number, -- owner's walk speed, studs/s
	radius: number, -- net radius
	down: Link,
	up: Link,
	path: string?, -- "away" (straight away from the owner, the worst case) | "circle" | "zigzag"
	keep: number?,
	upRate: number?, -- character updates per second to the server (default 30)
	downRate: number?, -- inbound packets per second in the same ordered stream (default 60: other
	-- replication rides along, so a late packet holds the pose behind it; 10: the poses alone)
	hold: number?, -- s the server shows the remote character behind its newest update (default 0)
	ping: number?, -- the GetNetworkPing reading (default: mean round trip of the links)
	seconds: number?,
	seed: number?,
	rewind: ((ping: number) -> number)?, -- the look-back rule (default CatchLogic.rewind)
	-- the client's cap on how far behind the server clock it draws the pet (CatchLogic.drawLagMax), from
	-- the ping and the pose trip it measured (SnapshotLogic.tripStep; nil before the first pose); nil:
	-- the snapshot buffer alone (the game before 2026-12-05)
	drawMax: ((ping: number, trip: number?) -> number)?,
	clockError: number?, -- s the client's server clock (GetServerTimeNow) runs ahead of the server's
	start: boolean?, -- the chase from its release (see the header); default: already running at t = 0
	accel: number?, -- studs/s² it speeds up at from the bolt (default CatchLogic.ACCEL)
	startGap: number?, -- x radius the owner stands behind the block at the release (default 0.6)
	react: number?, -- s from the release before the owner moves (default 0)
	from: number?, -- s: AC8 is checked after this (default 2; 0 with `start`)
	hop: boolean?, -- the owner bunny-hops
	airHold: number?, -- extra s the server's view of the owner is behind while they are in the air
	trip: number?, -- s: the pose trip the client starts with (measured on earlier chases; nil: none)
	flights: { number }?, -- path "flight": when each flight's tell starts (s; default 3, 10, 17)
	flyLength: number?, -- path "flight": studs from take-off to touch-down (default 22)
	flyPeak: number?, -- path "flight": the arc's height (default 12)
}

export type Stats = { mean: number, p95: number, max: number }

export type Result = {
	misses: number, -- server ticks that broke the AC8 rule
	late: number, -- longest run of such ticks (s): covered on screen, not counted (the Studio "late flag")
	ticks: number,
	covered: number, -- server ticks with the drawn pet covered more than 0.2 s
	drawLag: Stats, -- how far behind the server the drawn pet is (s of path)
	ownerLag: Stats, -- how far behind the true owner the server's view of them is (s)
	ping: number,
	lookBack: number,
	need: Stats, -- drawLag + ownerLag: the look-back that would cover every frame
	extrapolated: number, -- share of client frames drawn past the newest pose (a visual cost)
	startLate: number, -- longest such run that began in the first 2 s (the chase start with `start`)
	offPath: Stats, -- studs the drawn pet is off the path the runner really ran (extrapolated past a turn)
	trip: number, -- the client's pose trip estimate at the end (0: none)
	cuts: number, -- poses the client's SnapshotLogic took for a jump (a false teleport)
	actCovered: number, -- server ticks in a flight's tell or landing with the drawn pet covered
}

-- The honest connection profiles the lag specs replay (tests/CatchLag.spec's links; SAFE-03's honest
-- session in tests/Suspicion.spec runs every one of them). One link is used both ways unless the profile
-- gives `down` and `up`. SPIKE adds stalls of both directions on top (tests/Beam.spec "lag spike").
LagModel.PROFILES = {
	CLEAN = { min = 0.005, jitter = 0 },
	FIBER = { min = 0.008, jitter = 0 }, -- Studio's Ideal Fiber preset (8 ms each way)
	STUDIO = { min = 0.025, jitter = 0.15 }, -- Studio's 25 + 150 ms (NetworkSettings, each way)
	SKEWED = { min = 0.025, jitter = 0.15, shape = "skewed" },
	SLOW = { min = 0.1, jitter = 0.15 }, -- a 350 ms round trip on average, jittery
	G4 = { down = { min = 0.045, jitter = 0.02 }, up = { min = 0.055, jitter = 0.03 } }, -- Studio's 4G preset
} :: { [string]: any }

LagModel.JUMP = 7.2 -- studs: the default jump (CAT-03-AC8: "jumping (7.2 studs) or bunny-hopping")
LagModel.GRAVITY = 196.2
-- s in the air per hop, and one hop (in the air, then one frame on the ground before the next)
LagModel.AIR = 2 * math.sqrt(2 * LagModel.JUMP / LagModel.GRAVITY)
LagModel.HOP = LagModel.AIR + 1 / 60

local function jitterOf(link: Link, rng: Random): number
	local u = rng:NextNumber()
	if link.shape == "skewed" then
		u *= rng:NextNumber()
	end
	return link.min + link.jitter * u
end

function LagModel.meanOneWay(link: Link): number
	return link.min + link.jitter * (if link.shape == "skewed" then 0.25 else 0.5)
end

local function stats(xs: { number }): Stats
	if #xs == 0 then
		return { mean = 0, p95 = 0, max = 0 }
	end
	local sorted = table.clone(xs)
	table.sort(sorted)
	local sum = 0
	for _, x in sorted do
		sum += x
	end
	return {
		mean = sum / #sorted,
		p95 = sorted[math.max(1, math.ceil(#sorted * 0.95))],
		max = sorted[#sorted],
	}
end

-- Where the runner is on `path` once it has run `d` studs (`leg`: a zigzag leg's length).
local function pathAt(path: string, d: number, leg: number): Vector3
	if path == "circle" then
		local r = 30
		local a = d / r
		return Vector3.new(r * math.sin(a), 0, r - r * math.cos(a))
	elseif path == "zigzag" then
		-- legs of 1.2 s at full speed, 60 degrees apart: a runner cutting left and right while it flees
		-- along +X
		local n = math.floor(d / leg)
		local at = Vector3.zero
		local function dir(i: number): Vector3
			local a = if i % 2 == 0 then math.rad(30) else math.rad(-30)
			return Vector3.new(math.cos(a), 0, math.sin(a))
		end
		for i = 0, n - 1 do
			at += dir(i) * leg
		end
		return at + dir(n) * (d - n * leg)
	end
	return Vector3.new(d, 0, 0)
end

local function hdist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Path "flight": where the runner is t s into the chase and the stage of the act ("run", "tell", "air",
-- "land").
local function flightAt(case: Case, t: number): (Vector3, string)
	local tw = Archetypes.TWISTS.flight
	local v = case.speed
	local L = case.flyLength or 22
	local peak = case.flyPeak or 12
	local air = CatchLogic.flyAir(L, case.walk)
	local x, last = 0, 0
	local starts: { number } = case.flights or { 3, 10, 17 }
	for _, s in starts do
		if t < s then
			break
		end
		x += v * (s - last)
		if t < s + tw.tell then
			return Vector3.new(x + v * tw.tellMult * (t - s), 0, 0), "tell"
		end
		x += v * tw.tellMult * tw.tell
		local up = s + tw.tell
		if t < up + air then
			local from = Vector3.new(x, 0, 0)
			local along = CatchLogic.flyProgress((t - up) / air, CatchLogic.flyDelay(L, case.walk, air))
			return CatchLogic.flyAt(from, from + Vector3.new(L, 0, 0), peak, along), "air"
		end
		x += L
		local down = up + air
		if t < down + tw.landFor then
			return Vector3.new(x + v * tw.landMult * (t - down), 0, 0), "land"
		end
		x += v * tw.landMult * tw.landFor
		last = down + tw.landFor
	end
	return Vector3.new(x + v * (t - last), 0, 0), "run"
end
LagModel.flightAt = flightAt

function LagModel.run(case: Case): Result
	local rng = Random.new(case.seed or 1)
	local path = case.path or "away"
	-- Catch sends the lifted pose over the network, but checks the trail
	-- against the unlifted runner. The airborne act has no idle flutter.
	local visualLift = if path == "flight" then Vector3.new(0, CatchLogic.TUNING.flyer.lift, 0) else Vector3.zero
	local keep = case.keep or 0.79
	local upRate = case.upRate or 30
	local hold = case.hold or 0
	local seconds = case.seconds or 20
	local R = case.radius
	local ping = case.ping or (LagModel.meanOneWay(case.down) + LagModel.meanOneWay(case.up))
	local rule: (number) -> number = case.rewind or function(p: number): number
		return CatchLogic.rewind(p)
	end
	local lookBack = rule(ping)
	local F = LagModel.FRAME
	local from = case.from or (if case.start then 0 else 2)
	local airHold = if case.hop then case.airHold or 0 else 0
	local clockError = case.clockError or 0

	-- the runner: studs run after t s of running (with `start`: the bolt, then speeding up)
	local leg = case.speed * 1.2
	local v0 = if case.start then case.speed * CatchLogic.START else case.speed
	local accel = case.accel or CatchLogic.ACCEL
	local t1 = if case.start and accel > 0 then math.max(0, (case.speed - v0) / accel) else 0
	local function distAt(t: number): number
		if t <= 0 then
			return 0
		elseif t < t1 then
			return v0 * t + accel * t * t / 2
		end
		return v0 * t1 + accel * t1 * t1 / 2 + case.speed * (t - t1)
	end
	-- with `start`, the server's first tick (frame-aligned, 1-6 frames after the release) already moves
	-- it a whole TICK
	local first0 = 0
	local function runAt(t: number): Vector3
		if path == "flight" then
			return (flightAt(case, t))
		end
		if case.start then
			if t < first0 - 1e-9 then
				return pathAt(path, 0, leg)
			end
			return pathAt(path, distAt(t - first0 + CatchLogic.TICK), leg)
		end
		return pathAt(path, case.speed * t, leg)
	end

	-- server: poses published (stamp, arrival at the client), in order
	local poses: { { t: number, pos: Vector3, arrive: number } } = {}
	local lastArrive = 0
	local trail: CatchLogic.Trail = {}
	local nextTick = 0
	-- outbound character updates (sent at, arrives at), newest wins
	local ups: { { sent: number, arrive: number } } = {}
	local nextUp = 0
	-- the owner's true history (client frames)
	local ownerHist: { { t: number, pos: Vector3 } } = {}

	local track = SnapshotLogic.new()
	local seenIndex = 0 -- newest pose the client has read
	local trip: number? = case.trip -- the client's pose trip estimate (SnapshotLogic.tripStep)
	local drawn: Vector3? = nil
	-- The arena floor is Y=0. The server compares the pet with the
	-- validated standing root, including while a jump is grounded for reach.
	local origin = pathAt(path, 0, leg)
	local gap = (if case.start then case.startGap or 0.6 else keep) * R
	local owner = Vector3.new(origin.X - gap, CatchLogic.STAND, origin.Z)
	local visFor, realFor = 0, 0
	local frames, ahead = 0, 0

	local result: Result = {
		misses = 0,
		late = 0,
		ticks = 0,
		covered = 0,
		drawLag = { mean = 0, p95 = 0, max = 0 },
		offPath = { mean = 0, p95 = 0, max = 0 },
		ownerLag = { mean = 0, p95 = 0, max = 0 },
		ping = ping,
		lookBack = lookBack,
		need = { mean = 0, p95 = 0, max = 0 },
		extrapolated = 0,
		startLate = 0,
		trip = 0,
		cuts = 0,
		actCovered = 0,
	}
	local drawLags, ownerLags, needs = {}, {}, {}
	local offs: { number } = {}

	local function ownerAt(t: number): Vector3
		for i = #ownerHist, 1, -1 do
			local h = ownerHist[i]
			if h.t <= t then
				local nx = ownerHist[i + 1]
				if nx then
					return h.pos:Lerp(nx.pos, (t - h.t) / (nx.t - h.t))
				end
				return h.pos
			end
		end
		return if ownerHist[1] then ownerHist[1].pos else owner
	end

	-- the owner in the air (bunny hops from t = 0, one frame on the ground between them)
	local function airborne(t: number): boolean
		return case.hop == true and t >= 0 and t % LagModel.HOP < LagModel.AIR
	end

	-- the server's view of the owner at time t: the newest update that has arrived, `hold` older (and
	-- `airHold` more while it shows them in the air)
	local function seenAt(t: number): (Vector3, number)
		local newest = -math.huge
		for i = #ups, 1, -1 do
			local u = ups[i]
			if u.arrive <= t and u.sent > newest then
				newest = u.sent
			end
			if u.sent < t - 2 then
				break
			end
		end
		if newest == -math.huge then
			return ownerAt(0), t
		end
		local at = newest - hold - (if airborne(newest) then airHold else 0)
		return ownerAt(at), t - at
	end

	-- the moment on the path the drawn position belongs to: nearest 10 ms sample over the last 1.2 s,
	-- then 1 ms around it. Compare in runner coordinates so a cosmetic
	-- vertical offset cannot move the nearest sample up or down the slope.
	local function drawnTime(p: Vector3, now: number): number
		local function scan(a: number, b: number, step: number): number
			local best, bestD = a, math.huge
			local t = a
			while t >= b do
				local d = (runAt(t) - p).Magnitude
				if d < bestD then
					best, bestD = t, d
				end
				t -= step
			end
			return best
		end
		local coarse = scan(now, now - 1.2, 0.01)
		return scan(coarse + 0.01, coarse - 0.01, 0.001)
	end

	local steps = math.floor(seconds / F)
	local phase = rng:NextNumber() * F -- the client's frames are not the server's
	if case.start then
		first0 = F * math.max(1, math.ceil(rng:NextNumber() * CatchLogic.TICK / F - 1e-9))
		nextTick = first0
	end
	local every = math.max(1, math.floor((1 / (case.downRate or 60)) / F + 0.5)) -- frames between packets
	local missSince: number? = nil
	for k = 0, steps do
		local now = k * F
		-- server frame: a Catch tick when due (task.wait(TICK) resumes on the first frame after it)
		local pose: Vector3? = nil
		if case.start and k == 0 then
			-- the release: the pose and the trail's first entry at the block, no range check yet
			local at = runAt(0)
			pose = at + visualLift
			CatchLogic.record(trail, now, at)
		elseif now + 1e-9 >= nextTick then
			nextTick = now + CatchLogic.TICK
			local pos = runAt(now)
			pose = pos + visualLift
			CatchLogic.record(trail, now, pos)
			if now > from then -- AC8 from here (the steady cases: after the clock offset settles)
				local seen, lag = seenAt(now)
				local near = CatchLogic.nearOwner(pos, trail, now, seen, R, lookBack)
				result.ticks += 1
				table.insert(ownerLags, lag)
				local covered = visFor > LagModel.HOLD_FOR + 1e-6 or realFor > LagModel.HOLD_FOR + 1e-6
				if visFor > LagModel.HOLD_FOR + 1e-6 then
					result.covered += 1
					if path == "flight" then
						local _, stage = flightAt(case, now)
						if stage == "tell" or stage == "land" then
							result.actCovered += 1
						end
					end
				end
				if covered and not near then
					result.misses += 1
					local since = missSince or now
					missSince = since
					local run = now - since + CatchLogic.TICK
					result.late = math.max(result.late, run)
					if since < 2 then
						result.startLate = math.max(result.startLate, run)
					end
				else
					missSince = nil
				end
			end
		end
		-- the replication pass of this frame: a packet when there is traffic (always with a pose)
		if pose or k % every == 0 then
			local send = now + rng:NextNumber() * F
			local arrive = math.max(lastArrive, send + jitterOf(case.down, rng))
			lastArrive = arrive
			if pose then
				table.insert(poses, { t = now, pos = pose, arrive = arrive })
			end
		end
		-- client frame (offset by `phase`; the step stands for the frame that ends in it)
		local c = now + phase
		local newest = seenIndex
		for i = seenIndex + 1, #poses do
			if poses[i].arrive <= c then
				newest = i
			else
				break
			end
		end
		if newest ~= seenIndex then
			seenIndex = newest
			local p = poses[newest]
			if SnapshotLogic.push(track, p.t, CFrame.new(p.pos), c, 0) and track.snaps[#track.snaps].cut then
				result.cuts += 1
			end
			-- the trip as the controller measures it: its server clock on the frame it reads the pose
			trip = SnapshotLogic.tripStep(trip, c + clockError - p.t)
		end
		local drawMax = case.drawMax
		local floor = if drawMax then c + clockError - drawMax(ping, trip) else nil
		local cf = SnapshotLogic.sample(track, c, floor, trip)
		local rt = SnapshotLogic.renderTime(track, c)
		local newestSnap = track.snaps[#track.snaps]
		if c > 2 and rt and newestSnap then
			frames += 1
			if rt + (track.lead or 0) > newestSnap.t then
				ahead += 1 -- past the newest pose: extrapolated (a visual cost, not a range one)
			end
		end
		if cf then
			local pos = cf.Position
			local d = drawn
			drawn = if d then d:Lerp(pos, 1 - math.exp(-LagModel.DRAW_SMOOTH * F)) else pos
		end
		local shown = drawn or runAt(0)
		-- the owner keeps the drawn pet `keep` x radius away, at most at walk speed (from `react` s)
		if c >= (case.react or 0) then
			local away = Vector3.new(owner.X - shown.X, 0, owner.Z - shown.Z)
			local goal = shown + (if away.Magnitude > 1e-6 then away.Unit else Vector3.new(-1, 0, 0)) * (keep * R)
			local step = Vector3.new(goal.X - owner.X, 0, goal.Z - owner.Z)
			if step.Magnitude > case.walk * F then
				step = step.Unit * case.walk * F
			end
			owner += step
		end
		table.insert(ownerHist, { t = c, pos = owner })
		if c >= nextUp then
			nextUp = c + 1 / upRate
			table.insert(ups, { sent = c, arrive = c + jitterOf(case.up, rng) })
		end
		-- coverage on the owner's screen (drawn, once there is a pet to draw) and of the real pet, within
		-- HEIGHT_TOL of the owner's height (the ring's rule; only a flight leaves the ground)
		local function covers(at: Vector3): boolean
			return CatchLogic.inRange(at, owner, LagModel.COVER * R)
		end
		visFor = if drawn ~= nil and covers(shown) then visFor + F else 0
		local real = runAt(c)
		realFor = if covers(real) then realFor + F else 0
		if c > 2 and k % 6 == 0 and drawn then
			local at = drawnTime(drawn - visualLift, c)
			local lag = c - at
			table.insert(offs, hdist(drawn, runAt(at)))
			table.insert(drawLags, lag)
		end
	end
	result.drawLag = stats(drawLags)
	result.offPath = stats(offs)
	result.ownerLag = stats(ownerLags)
	for i = 1, math.min(#drawLags, #ownerLags) do
		table.insert(needs, drawLags[i] + ownerLags[i])
	end
	result.need = stats(needs)
	result.extrapolated = if frames > 0 then ahead / frames else 0
	result.trip = trip or 0
	return result
end

return LagModel
