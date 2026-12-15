--!strict
-- CAT-03-AC8 on a jittery connection (Studio 2026-12-05: under 25 +- 150 ms jitter each way the drawn
-- temple_mouse was in the net 1.08-1.11 s before it counted). Pure: runs offline (lune run
-- tools/sim/run_specs.luau CatchLag.spec) and in Studio. tests/LagModel.luau simulates the server's
-- ticks and range rule, the ordered replication stream with per-packet jitter, the game's own
-- SnapshotLogic buffer and draw smoothing, and an owner who keeps the DRAWN pet just inside 0.8 x the
-- net radius (the hardest honest chase for the rule). The server's own smoothing of the owner's
-- character is not documented; the model allows up to 0.05 s of it on the ground and 0.1 s more in the
-- air (QA 2026-12-05 eve: the late flags left came at the chase start and while the owner hopped).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local SnapshotLogic = require(Shared.Logic.SnapshotLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local LagModel = require(ServerStorage:WaitForChild("Tests"):WaitForChild("LagModel")) :: any

local function close(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9)
end

-- The model runs hundreds of chases without yielding: a short wait every 50 ms of work keeps a Studio
-- runTests under its script timeout (QA 2026-12-05 eve: FocusFrame.spec round 9 S11 hit it).
local lastBreath = os.clock()
local function breathe()
	if os.clock() - lastBreath > 0.05 then
		pcall(function() -- Lune without the DOM shim has no task library
			task.wait()
		end)
		lastBreath = os.clock()
	end
end

-- one direction of a connection (seconds): minimum delay, jitter on top, its spread
local CLEAN = { min = 0.005, jitter = 0 }
local FIBER = { min = 0.008, jitter = 0 } -- Studio's Ideal Fiber preset (8 ms each way)
local STUDIO = { min = 0.025, jitter = 0.15 } -- Studio's 25 + 150 ms (NetworkSettings, each way)
local SKEWED = { min = 0.025, jitter = 0.15, shape = "skewed" }
local SLOW = { min = 0.1, jitter = 0.15 } -- a 350 ms round trip on average, jittery
local G4 = { down = { min = 0.045, jitter = 0.02 }, up = { min = 0.055, jitter = 0.03 } } -- Studio's 4G preset
-- s of the pet's run it may be drawn off its path on a jittery link (3 studs at the rev 21 Sanctuary
-- Vaulter's 22.6 studs/s; rev 116)
local JITTER_OFF_S = 3 / 22.6
local CONNECTIONS = {
	{ name = "clean", down = CLEAN, up = CLEAN },
	{ name = "4G", down = G4.down, up = G4.up },
	-- GetNetworkPing read 128-161 ms in Studio at 25 + 150 each way (the uniform mean is 200)
	{ name = "studio", down = STUDIO, up = STUDIO, ping = 0.145 },
	{ name = "studio skewed", down = SKEWED, up = SKEWED },
	{ name = "350 ms jittery", down = SLOW, up = SLOW, ping = 0.35 },
}

-- the chases: Sanctum's tiny Vaulter (temple_mouse) at the zone's Boots with the Studio profile's net 3
-- and at the zone's net, and Birch's runner at Boots 0 (accel: CatchLogic.ACCEL x the zone's speed)
local function chases(): { { name: string, speed: number, walk: number, radius: number, accel: number } }
	local sanctum, birch = Biomes.list[8], Biomes.list[1]
	local gear = sanctum.rules.gear
	local function top(arch: string, zone: number, zoneGear: number): number
		return math.min(Archetypes.byId[arch].tuning.speed * CatchLogic.zoneSpeed(zone), CatchLogic.speedCap(zoneGear))
	end
	return {
		{
			name = "sanctum vaulter net 3",
			speed = top("jumper", 8, gear),
			walk = CatchLogic.speedCap(gear),
			radius = CatchLogic.netRadius(3),
			accel = CatchLogic.ACCEL * CatchLogic.zoneSpeed(8),
		},
		{
			name = "sanctum vaulter zone net",
			speed = top("jumper", 8, gear),
			walk = CatchLogic.speedCap(gear),
			radius = CatchLogic.netRadius(gear),
			accel = CatchLogic.ACCEL * CatchLogic.zoneSpeed(8),
		},
		{
			name = "birch runner boots 0",
			speed = top("runner", 1, birch.rules.gear),
			walk = CatchLogic.speedCap(0),
			radius = CatchLogic.netRadius(0),
			accel = CatchLogic.ACCEL,
		},
		-- spec rev 167: a dash runs up to TRICK_OVER over the zone's walk. The look-back must cover the drawn
		-- pet at that speed too; the owner here is faster than the dash (x1.3, as the walk is over a run) so
		-- the rule, not the owner's legs, is what is tested (a real dash lasts at most 1.2 s)
		{
			name = "sanctum dash zone net",
			speed = CatchLogic.speedCap(gear) + CatchLogic.TRICK_OVER,
			walk = (CatchLogic.speedCap(gear) + CatchLogic.TRICK_OVER) * 1.3,
			radius = CatchLogic.netRadius(gear),
			accel = CatchLogic.ACCEL * CatchLogic.zoneSpeed(8),
		},
	}
end

local function drawMax(p: number, trip: number?): number
	return CatchLogic.drawLagMax(p, trip)
end

-- The cap QA ran on 2026-12-05 eve (round 2, main f4605cd): half the ping as the owner's trip,
-- UP_MARGIN 0.1, never under half the ping + one tick.
local function round2Cap(p: number, _trip: number?): number
	return math.max(CatchLogic.rewind(p) - p / 2 - CatchLogic.DRAW_SMOOTH_LAG - 0.1, p / 2 + CatchLogic.TICK)
end

return function(t: any)
	t.test("CAT-03-AC8 a high-speed owner prediction eases out before a possible cut", function()
		local track = SnapshotLogic.new()
		SnapshotLogic.push(track, 0, CFrame.new(), 0.01)
		SnapshotLogic.push(track, 0.1, CFrame.new(5.76, 0, 0), 0.11)
		local cf = SnapshotLogic.sample(track, 0.22, 0.16, 0.01)
		t.expect(cf.Position.X > 5.76 and cf.Position.X < 8).toBe(true)
		local late = SnapshotLogic.sample(track, 0.22, 0.16, 0.12)
		t.expect(late.Position.X > 9).toBe(true)
	end)

	t.test("CAT-03-AC8 drawLagMax: the drawn lag the look-back covers, with the measured pose trip", function()
		local function owner(p: number, trip: number?): number
			return if trip then math.max(p / 2, math.min(trip, p)) else p / 2
		end
		-- the drawn lag (with its smoothing), the owner's trip and UP_MARGIN fit in the look-back over
		-- AC8's whole range (up to a 350 ms round trip) with half the ping as the trip or a measured one
		-- up to 0.6 x the ping (Studio 25 + 150 ms: about the whole ping; see below)
		for p = 0, 0.35, 0.01 do
			for _, k in { 0, 0.5, 0.6 } do
				local trip = if k > 0 then k * p else nil
				local used = CatchLogic.drawLagMax(p, trip)
					+ CatchLogic.DRAW_SMOOTH_LAG
					+ owner(p, trip)
					+ CatchLogic.UP_MARGIN
				t.expect(`{p} {k}: {used <= CatchLogic.rewind(p) + 1e-9}`).toBe(`{p} {k}: true`)
			end
		end
		-- QA 2026-12-05 eve: ping 0.13 s and poses 0.13 s on the way; round 2 drew 0.225 s behind
		t.expect(close(round2Cap(0.13), 0.225)).toBe(true)
		t.expect(close(CatchLogic.drawLagMax(0.13, 0.13), 0.43 - 0.13 - 0.04 - 0.2)).toBe(true)
		t.expect(close(CatchLogic.drawLagMax(0.13), 0.43 - 0.065 - 0.04 - 0.2)).toBe(true)
		-- a trip over the ping counts as the ping for the owner's position (it is not held behind late
		-- poses); the poses themselves keep their trip for the floor below
		t.expect(close(CatchLogic.drawLagMax(0.13, 0.3), math.max(0.43 - 0.13 - 0.24, 0.3 + 0.1 - 0.25))).toBe(true)
		-- the floors: never under DRAW_LAG_MIN, never more than DRAW_AHEAD_MAX past what a steady stream
		-- can have delivered (the poses' trip + one tick)
		t.expect(CatchLogic.DRAW_AHEAD_MAX).toBe(SnapshotLogic.MAX_EXTRAPOLATE)
		for _, p in { 0, 0.05, 0.13, 0.35, 0.6, 2 } do
			for _, trip in { 0, p / 2, p, 2 * p, 1 } do
				local cap = CatchLogic.drawLagMax(p, trip)
				t.expect(cap >= CatchLogic.DRAW_LAG_MIN - 1e-9).toBe(true)
				local down = math.max(p / 2, trip)
				t.expect(cap >= down + CatchLogic.TICK - CatchLogic.DRAW_AHEAD_MAX - 1e-9).toBe(true)
			end
		end
		t.expect(close(CatchLogic.drawLagMax(2), 1 + CatchLogic.TICK - CatchLogic.DRAW_AHEAD_MAX)).toBe(true)
		-- bad pings count as none; a bad trip as not measured
		t.expect(CatchLogic.drawLagMax(0 / 0)).toBe(CatchLogic.drawLagMax(0))
		t.expect(CatchLogic.drawLagMax(-1)).toBe(CatchLogic.drawLagMax(0))
		t.expect(CatchLogic.drawLagMax(nil)).toBe(CatchLogic.drawLagMax(0))
		for _, bad in { 0 / 0, -1, math.huge } do
			t.expect(CatchLogic.drawLagMax(0.13, bad)).toBe(CatchLogic.drawLagMax(0.13))
		end
		-- the server's rule is unchanged (AC8): 0.2 s + ping + 0.1 s within 0.25-0.6 s
		t.expect(close(CatchLogic.rewind(0.145), 0.2 + 0.145 + 0.1)).toBe(true)
		t.expect(CatchLogic.REWIND).toBe(0.25)
		t.expect(CatchLogic.REWIND_MAX).toBe(0.6)
	end)

	t.test("CAT-03-AC8 the pose trip: the client clock at a new pose less its stamp, followed slowly", function()
		t.expect(SnapshotLogic.tripStep(nil, 0.13)).toBe(0.13) -- the first sample sets it
		t.expect(close(SnapshotLogic.tripStep(0.13, 0.23) :: number, 0.13 + 0.1 * SnapshotLogic.TRIP_GAIN)).toBe(true)
		t.expect(SnapshotLogic.tripStep(0.13, 0 / 0)).toBe(0.13) -- ignored
		t.expect(SnapshotLogic.tripStep(nil, 0 / 0)).toBe(nil)
		t.expect(SnapshotLogic.tripStep(nil, -0.02)).toBe(0) -- a clock a hair behind
		t.expect(SnapshotLogic.tripStep(nil, 30)).toBe(SnapshotLogic.TRIP_MAX) -- a stale first stamp
		-- a steady 0.13 s with jitter settles near its mean
		local est: number? = nil
		local rng = Random.new(5)
		for _ = 1, 400 do
			est = SnapshotLogic.tripStep(est, 0.13 + (rng:NextNumber() - 0.5) * 0.06)
		end
		t.expect(math.abs((est :: number) - 0.13) < 0.02).toBe(true)
		-- the model measures what Studio did: under 25 + 150 ms each way a pose takes about the ping
		local chase = chases()[1]
		local r = LagModel.run({
			speed = chase.speed,
			walk = chase.walk,
			radius = chase.radius,
			down = STUDIO,
			up = STUDIO,
			ping = 0.13,
			seconds = 6,
			drawMax = drawMax,
		})
		t.expect(r.trip > 0.1 and r.trip < 0.18).toBe(true)
	end)

	t.test("CAT-03-AC8 a snapshot floor draws no further back than it; the vanish look keeps up", function()
		local track = SnapshotLogic.new()
		-- poses every 0.1 s along X (1 stud per 0.1 s), each seen 0.3 s after its stamp
		for i = 0, 10 do
			local st = i * 0.1
			SnapshotLogic.push(track, st, CFrame.new(i, 0, 0), st + 0.3, 0)
		end
		local now = 1.3
		local own = SnapshotLogic.sample(track, now) :: CFrame
		-- the buffer's own time: 1.3 - 0.3 - DELAY = 0.84 s, x 8.4
		t.expect(close(own.Position.X, 8.4, 1e-6)).toBe(true)
		t.expect(track.lead).toBe(0)
		-- a floor later than that moves the drawn time up to it; one earlier changes nothing
		local floored = SnapshotLogic.sample(track, now, 0.95) :: CFrame
		t.expect(close(floored.Position.X, 9.5, 1e-6)).toBe(true)
		t.expect(close(track.lead :: number, 0.11, 1e-6)).toBe(true)
		local early = SnapshotLogic.sample(track, now, 0.5) :: CFrame
		t.expect(close(early.Position.X, 8.4, 1e-6)).toBe(true)
		t.expect(track.lead).toBe(0)
		-- past the newest pose it extrapolates at most MAX_EXTRAPOLATE, horizontally
		local ahead = SnapshotLogic.sample(track, now, 5) :: CFrame
		t.expect(close(ahead.Position.X, 10 + SnapshotLogic.MAX_EXTRAPOLATE * 10, 1e-6)).toBe(true)
		t.expect(SnapshotLogic.sample(track, now, 0 / 0) ~= nil).toBe(true) -- a bad floor is ignored
		-- a vanish shows when the drawn pose reaches it: DELAY after arrival, less the floor's lead
		local look = { vanished = false, pendingVanish = false, pendingAt = 0 }
		SnapshotLogic.vanishStep(look, true, 2, 0.11)
		t.expect(close(look.pendingAt, 2 + SnapshotLogic.DELAY - 0.11)).toBe(true)
		local plain = { vanished = false, pendingVanish = false, pendingAt = 0 }
		SnapshotLogic.vanishStep(plain, true, 2)
		t.expect(close(plain.pendingAt, 2 + SnapshotLogic.DELAY)).toBe(true)
		local far = { vanished = false, pendingVanish = false, pendingAt = 0 }
		SnapshotLogic.vanishStep(far, true, 2, 1)
		t.expect(far.pendingAt).toBe(2)
	end)

	t.test("CAT-03-AC8 jitter model: the pet drawn in the net counts, also on a jittery connection", function()
		local list = chases()
		-- before (the snapshot buffer alone): the model sees what Studio saw; clean stays clean
		local studio, clean = 0, 0
		for seed = 1, 3 do
			local base: any = { speed = list[1].speed, walk = list[1].walk, radius = list[1].radius, hold = 0.05 }
			base.seed = seed
			base.down, base.up, base.ping = STUDIO, STUDIO, 0.145
			studio += LagModel.run(base).misses
			base.down, base.up, base.ping = CLEAN, CLEAN, nil
			clean += LagModel.run(base).misses
			breathe()
		end
		t.expect(studio > 0).toBe(true)
		t.expect(clean).toBe(0)

		-- after: the own runner drawn at most drawLagMax(ping, trip) behind the server clock
		local failures: { string } = {}
		for _, chase in list do
			for _, link in CONNECTIONS do
				for _, hold in { 0, 0.05 } do
					for _, path in { "away", "zigzag" } do
						for seed = 1, 2 do
							local r = LagModel.run({
								speed = chase.speed,
								walk = chase.walk,
								radius = chase.radius,
								down = link.down,
								up = link.up,
								ping = link.ping,
								hold = hold,
								path = path,
								seed = seed,
								seconds = 8,
								drawMax = drawMax,
							})
							breathe()
							local where = `{chase.name}, {link.name}, hold {hold}, {path}, seed {seed}`
							if r.misses > 0 then
								table.insert(failures, `{where}: {r.misses} ticks covered but out of range`)
							end
							if r.covered < r.ticks * 0.9 then
								table.insert(failures, `{where}: the owner lost the pet ({r.covered}/{r.ticks})`)
							end
							-- never drawn further back than the cap (+ smoothing and a frame); the largest cap
							-- is the one with no measured trip
							local cap = CatchLogic.drawLagMax(r.ping) + CatchLogic.DRAW_SMOOTH_LAG + LagModel.FRAME
							if r.drawLag.max > cap + 1e-3 then
								table.insert(failures, `{where}: drawn {r.drawLag.max} s behind, cap {cap}`)
							end
							-- the visual cost of drawing ahead of the newest pose: off the runner's real path
							-- by at most 0.75 studs on a clean link or 4G, 3 studs on the jittery ones. Rev 116:
							-- a faster pet strays further in the same time, so on the jittery links the bound
							-- is 3 studs or JITTER_OFF_S of the pet's run, whichever is more (the Sanctuary
							-- Vaulter at its rev 116 27.1 studs/s strays 3.25 studs at 350 ms, bound 3.6)
							local off = if link.name == "clean" or link.name == "4G"
								then 0.75
								else math.max(3, chase.speed * JITTER_OFF_S)
							if r.offPath.max > off then
								table.insert(failures, `{where}: drawn {r.offPath.max} studs off its path`)
							end
						end
					end
				end
			end
		end
		t.expect(#failures == 0 and "ok" or table.concat(failures, "; ")).toBe("ok")
	end)

	-- QA 2026-12-05 eve (Studio, main f4605cd, temple_mouse at Boots 21, net 3, client chaser on the drawn
	-- pet): late flags of 0.53 s at a chase start and 0.27 s mid-chase walking with no jitter; hopping
	-- 0.6 s at the start and 0.5 s mid-chase; under 25 + 150 ms jitter hopping 1.13 s at the start and
	-- 0.67 s mid-chase; the real pet 0 in all; poses took about the whole ping. The model's chase from
	-- the release (`start`) and owner hops (`hop`, the server's view of an owner in the air 0.1 s staler,
	-- 0.15 s on the clean link) reproduce them with round 2's cap and pass with the measured trip and
	-- UP_MARGIN 0.2.
	t.test("CAT-03-AC8 QA 2026-12-05 eve: the chase start and owner hops count too", function()
		local list = chases()
		local links = {
			{ name = "fiber", down = FIBER, up = FIBER },
			{ name = "4G", down = G4.down, up = G4.up },
			{ name = "studio 25+150", down = STUDIO, up = STUDIO, ping = 0.13 },
			{ name = "350 ms jittery", down = SLOW, up = SLOW, ping = 0.35 },
		}
		local cases: { any } = {
			{ name = "start", start = true, hop = false, airHold = 0 },
			{ name = "hops", start = false, hop = true, airHold = 0.1 },
			{ name = "start + hops", start = true, hop = true, airHold = 0.1 },
		}
		local function run(chase: any, link: any, case: any, path: string, seed: number, cap: any, air: number?): any
			local r = LagModel.run({
				speed = chase.speed,
				walk = chase.walk,
				radius = chase.radius,
				accel = chase.accel,
				down = link.down,
				up = link.up,
				ping = link.ping,
				hold = 0.05,
				path = path,
				seed = seed,
				seconds = if case.start then 4 else 6,
				start = case.start,
				hop = case.hop,
				airHold = air or case.airHold,
				drawMax = cap,
			})
			breathe()
			return r
		end
		-- before: round 2's cap misses at the start while hopping under jitter, and all along while
		-- hopping on a clean link once the server's view in the air is 0.15 s staler
		local vaulter = list[1]
		local jitterStart, cleanHop, worstStart = 0, 0, 0
		for seed = 1, 3 do
			local r = run(vaulter, links[3], cases[3], "away", seed, round2Cap)
			jitterStart += r.misses
			worstStart = math.max(worstStart, r.startLate)
			cleanHop += run(vaulter, links[1], cases[2], "away", seed, round2Cap, 0.15).misses
		end
		t.expect(jitterStart > 0).toBe(true)
		t.expect(worstStart >= 0.3).toBe(true)
		t.expect(cleanHop > 0).toBe(true)
		-- after: none, from the release on, with no trip measured yet (the session's first chase)
		local failures: { string } = {}
		for _, chase in { list[1], list[3] } do
			for _, link in links do
				for _, case in cases do
					for _, path in { "away", "zigzag" } do
						for seed = 1, 2 do
							local r = run(chase, link, case, path, seed, drawMax)
							if r.misses > 0 then
								table.insert(
									failures,
									`{chase.name}, {link.name}, {case.name}, {path}, seed {seed}: {r.misses} ticks late (longest {r.late} s)`
								)
							end
						end
					end
				end
			end
			-- the clean link with the staler air view
			for seed = 1, 2 do
				local r = run(chase, links[1], cases[3], "away", seed, drawMax, 0.15)
				if r.misses > 0 then
					table.insert(failures, `{chase.name}, fiber, start + hops in the air 0.15, seed {seed}: {r.misses}`)
				end
			end
		end
		t.expect(#failures == 0 and "ok" or table.concat(failures, "; ")).toBe("ok")
	end)

	t.test("CAT-05 standing reach includes the low arc and excludes only the lifted crest on screen", function()
		-- Keep XZ inside the ring throughout. The root is 3 studs above the floor.
		-- Both trails stay within 6 studs of it, but only the second drawn crest
		-- (8.6 + 1.1) clears the owner's reach. No packet loss or jumping.
		local function arc(peak: number)
			return LagModel.run({
				path = "flight",
				speed = 5,
				walk = 32,
				radius = 20,
				keep = 0.2,
				down = { min = 0, jitter = 0 },
				up = { min = 0, jitter = 0 },
				flyPeak = peak,
				seconds = 6,
			})
		end
		local low, high = arc(7.2), arc(8.6)
		t.expect(low.ticks > 30).toBe(true)
		t.expect(low.covered).toBe(low.ticks)
		t.expect(high.covered < low.covered).toBe(true)
		t.expect(low.misses + high.misses).toBe(0)
	end)

	-- CAT-05-AC2 (rev 173): a flight chase over a 50-350 ms jittery link. The server steps the act (a 0.4 s
	-- tell at 0.3 x, the arc, a 0.4 s landing at 0.5 x) at 10 Hz; the client's SnapshotLogic must never take
	-- a pose for a jump (the arc's steps stay under CUT), and AC8 holds through the tell and the landing
	-- (covered on screen within 6 studs of the owner's height: never at the arc's top).
	t.test(
		"CAT-05-AC2 a flight chase on a 50-350 ms jittery link: no false teleport, AC8 through tell and landing",
		function()
			local function flyer(zone: number): { name: string, speed: number, walk: number, radius: number }
				local gear = Biomes.list[zone].rules.gear
				local walk = CatchLogic.speedCap(gear)
				return {
					name = `zone {zone} flyer`,
					speed = math.min(Archetypes.byId.flyer.tuning.speed * CatchLogic.zoneSpeed(zone), walk),
					walk = walk,
					radius = CatchLogic.netRadius(gear),
				}
			end
			local links: { { name: string, down: any, up: any, ping: number? } } = {
				{ name = "studio", down = STUDIO, up = STUDIO, ping = 0.145 },
				{ name = "studio skewed", down = SKEWED, up = SKEWED },
			}
			local failures: { string } = {}
			local actCovered, flights = 0, 0
			for _, zone in { 3, 5, 8 } do
				local chase = flyer(zone)
				for _, shape in { { 10, 5 }, { 16, 9 }, { 22, 12 }, { 28, 14 } } do
					for _, link in links do
						for _, hold in { 0, 0.05 } do
							for seed = 1, 2 do
								local r = LagModel.run({
									speed = chase.speed,
									walk = chase.walk,
									radius = chase.radius,
									down = link.down,
									up = link.up,
									ping = link.ping,
									hold = hold,
									path = "flight",
									flyLength = shape[1],
									flyPeak = shape[2],
									seed = seed,
									seconds = 20,
									drawMax = drawMax,
								})
								breathe()
								flights += 3
								actCovered += r.actCovered
								local where =
									`{chase.name}, {shape[1]} long {shape[2]} high, {link.name}, hold {hold}, seed {seed}`
								if r.cuts > 0 then
									table.insert(failures, `{where}: {r.cuts} poses drawn as a teleport`)
								end
								if r.misses > 0 then
									table.insert(
										failures,
										`{where}: {r.misses} ticks covered but out of range ({r.late} s)`
									)
								end
							end
						end
					end
				end
			end
			t.expect(#failures == 0 and "ok" or table.concat(failures, "; ")).toBe("ok")
			-- the tell and the landing were really covered on screen (AC8 held through them, not skipped)
			t.expect(actCovered > flights).toBe(true)
			-- the path itself: the model's arc steps (a tick apart) under CUT, its top over HEIGHT_TOL
			local probe = flyer(8)
			local worst, top = 0, 0
			local prev: Vector3? = nil
			local case = { speed = probe.speed, walk = probe.walk, flyLength = 28, flyPeak = 14 }
			local tt = 0
			while tt <= 6 do
				local at = LagModel.flightAt(case, tt)
				if prev then
					worst = math.max(worst, (at - prev).Magnitude)
				end
				top = math.max(top, at.Y)
				prev = at
				tt += CatchLogic.TICK
			end
			t.expect(worst < SnapshotLogic.CUT).toBe(true)
			t.expect(top > CatchLogic.STAND + CatchLogic.HEIGHT_TOL).toBe(true)
		end
	)
end
