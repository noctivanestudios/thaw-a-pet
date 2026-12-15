--!strict
-- CAT-01 (unit): catch ring rates, drain, pause, tiring, leash and zone bounds, steering cost, and
-- how clients draw a runner between the server's 10 Hz stamped positions (SnapshotLogic).
-- CAT-03 (rev 21): the runner's perception (never a wall when an open line exists), fluid motion
-- (no stop-go), tricks, the owner's-view range and the zone speed. Obstacles here are shapes with
-- their own probe; the server's raycast probe is covered by CatchEngine.spec.
-- Rev 27: runners stand only on ground a player can walk (never more than CLIMB above the zone
-- floor, never on prop tops or ledges), the Flyer flutters low, a duckling is not a Flyer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local SnapshotLogic = require(Shared.Logic.SnapshotLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local EconomyData = require(Shared.Config.EconomyData) :: any

local function close(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- A probe over round obstacles { x, z, r } and straight walls { n = inward unit normal, d = offset }
-- (free side: p:Dot(n) > d), as CatchLogic.Probe.
local function shapeProbe(circles: { { number } }, walls: { { n: Vector3, d: number } }?)
	return function(o: Vector3, dir: Vector3, range: number): (number, Vector3?)
		local best, normal = range, nil
		for _, c in circles do
			local mx, mz = o.X - c[1], o.Z - c[2]
			local b = mx * dir.X + mz * dir.Z
			local cc = mx * mx + mz * mz - c[3] * c[3]
			if not (cc > 0 and b > 0) and b * b - cc >= 0 then
				local t = math.max(0, -b - math.sqrt(b * b - cc))
				if t < best then
					best = t
					local h = Vector3.new(o.X + dir.X * t - c[1], 0, o.Z + dir.Z * t - c[2])
					normal = if h.Magnitude > 1e-6 then h.Unit else -dir
				end
			end
		end
		local wallList: { { n: Vector3, d: number } } = walls or {}
		for _, w in wallList do
			local toward = -dir:Dot(w.n)
			if toward > 1e-6 then
				local t = math.max(0, (o:Dot(w.n) - w.d) / toward)
				if t < best then
					best, normal = t, w.n
				end
			end
		end
		return best, normal
	end
end

local function world(owner: Vector3, home: Vector3, probe: any?, half: Vector2?): any
	return {
		owner = owner,
		others = {},
		home = home,
		boundsCentre = home,
		boundsHalf = half or Vector2.new(500, 500),
		speedMult = 1,
		probe = probe,
	}
end

-- An owner that walks at `walk` straight at the runner's position REWIND ago (what its screen shows).
local function chase(arch: string, seconds: number, probe: any?, walk: number?, seed: number?)
	local home = Vector3.new(0, 0, 0)
	local r = CatchLogic.newRunner(home, Vector3.new(0, 0, 1))
	local w = world(Vector3.new(0, 0, -12), home, probe)
	local trail = {}
	CatchLogic.record(trail, 0, home)
	local rng = Random.new(seed or 3)
	local frames = {}
	local tNow = 0
	while tNow < seconds do
		tNow += 0.1
		local seen = CatchLogic.posAt(trail, tNow - CatchLogic.REWIND) :: Vector3
		local to = Vector3.new(seen.X - w.owner.X, 0, seen.Z - w.owner.Z)
		if to.Magnitude > 1e-3 then
			w.owner += to.Unit * math.min((walk or 16) * 0.1, to.Magnitude)
		end
		local before = r.pos
		CatchLogic.steer(r, arch, w, 0.1, rng)
		CatchLogic.record(trail, tNow, r.pos)
		table.insert(frames, {
			t = tNow,
			moved = hdist(r.pos, before) / 0.1,
			pos = r.pos,
			owner = w.owner,
			vanished = r.vanished,
			blinked = r.blinked,
		})
	end
	return frames, r
end

return function(t: any)
	t.test("CAT-01-AC1 stacked boosts taper below three seconds without flattening upgrades", function()
		local function hold(mult: number)
			return 1 / CatchLogic.fillRate("common", "runner", 0, 0, 0, 1, mult)
		end
		t.expect(close(hold(1), 3)).toBe(true)
		t.expect(close(hold(1.5), 2.25)).toBe(true)
		t.expect(close(hold(2.4), 9 / 4.75)).toBe(true)
		t.expect(hold(2.4) < hold(2.3)).toBe(true)
		t.expect(1 / CatchLogic.fillRate("common", "runner", 0, 48, 30, 1, 2.4) > 1.5).toBe(true)
		-- Forge with a Net 20 should still reward Catch talent plus Live Catch.
		local forge = 1 / CatchLogic.fillRate("common", "runner", 12, 32, 20, 5, 2.4)
		t.expect(forge >= 1.9 and forge < 2).toBe(true)
	end)

	t.test("CAT-01-AC1 ring fills at net rate / resist in range and Heavy fills slower", function()
		local runner = CatchLogic.fillRate("common", "runner", 0, 0, 0)
		local heavy = CatchLogic.fillRate("common", "heavy", 0, 0, 0)
		-- common: catch midpoint 3 s at net rate 1 (rev 51, owner: "double all of them"; was 1.5 s)
		t.expect(close(runner, 1 / 3)).toBe(true)
		t.expect(heavy < runner).toBe(true)
		t.expect(close(heavy, runner / 1.6)).toBe(true)
		-- Net levels speed it up (+6 %/level and the gear factor), zone gear slows it
		t.expect(CatchLogic.fillRate("common", "runner", 0, 0, 10) > runner).toBe(true)
		t.expect(CatchLogic.fillRate("common", "runner", 9, 0, 0) < runner).toBe(true)
		-- 1 s in range then the ring is 1/3
		local ring = 0
		for _ = 1, 10 do
			ring = CatchLogic.stepRing(ring, true, 0, 0.1, runner, false)
		end
		t.expect(close(ring, runner * 1, 1e-9)).toBe(true)
	end)

	t.test("CAT-03 R199 keeps matched gear and softens excessive leads in all zones", function()
		for _, zone in EconomyData.zones do
			for _, delta in { -3, 0, 1, 2, 3 } do
				local gear = math.max(0, zone.gear + delta)
				local factor = CatchLogic.gearFactor(zone.gear, gear * EconomyData.boots.perGear, gear)
				t.expect(close(factor, 1.2 ^ (zone.gear - gear))).toBe(true)
			end
			local previous = 0
			for net = 0, EconomyData.net.maxLevel do
				local factor = CatchLogic.gearFactor(zone.gear, EconomyData.boots.maxLevel, net)
				t.expect(factor > 1.2 ^ -5).toBe(true)
				local rate = CatchLogic.fillRate("common", "runner", zone.gear, EconomyData.boots.maxLevel, net)
				t.expect(rate > previous).toBe(true)
				previous = rate
			end
		end
		t.expect(close(CatchLogic.fillRate("common", "runner", 12, 20, 20, 5), 0.2892305242270355)).toBe(true)
		t.expect(close(CatchLogic.fillRate("common", "runner", 12, 32, 20, 5), 0.3261756524000345)).toBe(true)
	end)

	t.test("Late-zone excess gear keeps every Net step useful with purchased equipment", function()
		local previous = 0
		for _, row in { { 5, 25, 16 }, { 6, 32, 20 }, { 7, 41, 26 }, { 8, 47, 30 } } do
			local zone = EconomyData.zones[row[1]]
			local hold = 1 / CatchLogic.fillRate("common", "runner", zone.gear, row[2], row[3], row[1])
			t.expect(hold > previous).toBe(true)
			previous = hold
			local last = 0
			for net = 0, EconomyData.net.maxLevel do
				local rate = CatchLogic.fillRate("common", "runner", zone.gear, row[2], net, row[1], 2.4)
				t.expect(rate > last and rate < 1 / 1.5).toBe(true)
				last = rate
			end
		end
	end)

	-- Owner after Amber (rev 51): "in the new zone I don't feel catching got harder time-wise, only
	-- that the pets are faster", then "rebalance the net catch time: double all of them, and add a
	-- per-zone multiplier". The chase curve itself is gated offline by
	-- `lune run tools/sim/catch_sim.luau --check` (gear-matched median rises every zone).
	t.test(
		"CAT-03 rev 51 catch times doubled, x 1.10 per zone: later zones hold longer, rarity proportions kept",
		function()
			local c = EconomyData.catch
			t.expect(c.zoneTimeStep).toBe(0.1)
			t.expect(c.zoneRunUp >= 0).toBe(true)
			-- every rarity's catch range doubled (Common [1, 2] -> [2, 4], Divine [12, 20] -> [24, 40])
			local doubled =
				{ { 2, 4 }, { 4, 6 }, { 6, 10 }, { 8, 12 }, { 10, 16 }, { 12, 20 }, { 16, 24 }, { 20, 30 }, { 24, 40 } }
			for i, r in EconomyData.rarities do
				t.expect(`{r.id} {r.catch[1]}-{r.catch[2]}`).toBe(`{r.id} {doubled[i][1]}-{doubled[i][2]}`)
			end
			-- no zone, or zone 1: rarity x archetype resist
			t.expect(close(CatchLogic.ringSeconds("common", "runner", nil), 3)).toBe(true)
			t.expect(close(CatchLogic.ringSeconds("common", "runner", 1), 3)).toBe(true)
			t.expect(
				close(
					CatchLogic.fillRate("common", "runner", 0, 0, 0, 1),
					CatchLogic.fillRate("common", "runner", 0, 0, 0)
				)
			).toBe(true)
			local step = 1 + c.zoneTimeStep
			local adjustment = { 0, 0.25, 0, 0, 0, -0.35, -0.75, 0 }
			local pg = EconomyData.boots.perGear or 1 -- rev 100: Speed levels per gear step
			for zi, b in Biomes.list do
				local gear = b.rules.gear
				local netGain = 1 + EconomyData.net.rateStep * gear
				local approach = c.zoneRunUp * (zi - 1) + adjustment[zi]
				for _, rarity in { "common", "rare", "divine" } do
					local base = CatchLogic.rarityResist(rarity) * CatchLogic.archetypeResist("heavy")
					local want = netGain * (base * step ^ (zi - 1) + approach)
					t.expect(close(CatchLogic.ringSeconds(rarity, "heavy", zi), want, 1e-9)).toBe(true)
				end
				-- The matched Net cancels gear compensation, leaving resistance and approach.
				local held = 1 / CatchLogic.fillRate("common", "runner", gear, gear * pg, gear, zi)
				t.expect(close(held, 3 * step ^ (zi - 1) + approach, 1e-9)).toBe(true)
				-- an owner with the zone's gear holds a Common pet longer in every later zone ...
				local matched = CatchLogic.fillRate("common", "runner", gear, gear * pg, gear, zi)
				if zi > 1 then
					local prev = Biomes.list[zi - 1].rules.gear
					t.expect(matched < CatchLogic.fillRate("common", "runner", prev, prev * pg, prev, zi - 1))
						.toBe(true)
					-- ... while Net above the zone still helps and an owner behind it still fills (slower)
					t.expect(CatchLogic.fillRate("common", "runner", gear, gear * pg, gear + 3, zi) > matched)
						.toBe(true)
					local behind = CatchLogic.fillRate("common", "runner", gear, (gear - 3) * pg, gear - 3, zi)
					t.expect(behind > 0 and behind < matched).toBe(true)
				end
				-- the rarity resist is unchanged: Rare needs more than Common in every zone
				t.expect(CatchLogic.ringSeconds("rare", "runner", zi) > CatchLogic.ringSeconds("common", "runner", zi))
					.toBe(true)
			end
			-- garbage zone indices fall back to the edges (never NaN, never below zone 1)
			t.expect(close(CatchLogic.ringSeconds("common", "runner", 0), 3)).toBe(true)
			t.expect(close(CatchLogic.ringSeconds("common", "runner", 0 / 0), 3)).toBe(true)
			t.expect(CatchLogic.ringSeconds("common", "runner", 99))
				.toBe(CatchLogic.ringSeconds("common", "runner", #Biomes.list))
		end
	)

	t.test("CAT-01-AC1 ring drains 10 %/s only after 1 s out of range; paused while vanished", function()
		local ring = 0.5
		local out = 0
		-- first second out of range: no drain
		for _ = 1, 10 do
			ring = CatchLogic.stepRing(ring, false, out, 0.1, 1, false)
			out += 0.1
		end
		t.expect(close(ring, 0.5, 1e-9)).toBe(true)
		-- the next second drains 0.1
		for _ = 1, 10 do
			ring = CatchLogic.stepRing(ring, false, out, 0.1, 1, false)
			out += 0.1
		end
		t.expect(close(ring, 0.4, 1e-6)).toBe(true)
		-- vanished: nothing changes either way
		t.expect(CatchLogic.stepRing(0.4, true, 0, 0.1, 1, true)).toBe(0.4)
		t.expect(CatchLogic.stepRing(0.4, false, 5, 0.1, 1, true)).toBe(0.4)
	end)

	t.test("Steady (PET-META hook 4): drain and grace come from the ringDrain / ringGrace stats", function()
		-- a longer grace holds the ring where the default would already drain
		local g = CatchLogic.DRAIN_DELAY + 1
		t.expect(CatchLogic.stepRing(0.5, false, CatchLogic.DRAIN_DELAY + 0.5, 0.1, 1, false))
			.toBe(0.5 - CatchLogic.DRAIN * 0.1)
		t.expect(CatchLogic.stepRing(0.5, false, CatchLogic.DRAIN_DELAY + 0.5, 0.1, 1, false, nil, g)).toBe(0.5)
		-- a slower drain past the grace
		local slow = CatchLogic.DRAIN / 2
		t.expect(close(CatchLogic.stepRing(0.5, false, 9, 0.1, 1, false, slow, g), 0.5 - slow * 0.1, 1e-9)).toBe(true)
		-- the defaults stay what they were
		t.expect(CatchLogic.stepRing(0.5, false, 9, 0.1, 1, false))
			.toBe(CatchLogic.stepRing(0.5, false, 9, 0.1, 1, false, CatchLogic.DRAIN, CatchLogic.DRAIN_DELAY))
	end)

	t.test("CAT-01-AC1 the pet slows by 30 % after 25 s", function()
		local fresh = CatchLogic.speed("runner", 10, 5)
		local tired = CatchLogic.speed("runner", 25, 5)
		t.expect(close(tired, fresh * 0.7)).toBe(true)
		t.expect(CatchLogic.REFREEZE_DIST).toBe(60)
		t.expect(CatchLogic.REFREEZE_OUT).toBe(20)
	end)

	-- rev 36 (owner: "the runaway pet re-freezes rather quickly")
	t.test("CAT-01 rev 36 a chase never re-freezes while the owner keeps within CHASE_DIST", function()
		local function run(dist: number, seconds: number, near: boolean?): (string?, number)
			local c = { outFor = 0, giveUpFor = 0, farFor = 0 }
			local tt = 0
			while tt < seconds do
				tt += 0.1
				local why = CatchLogic.refreezeStep(c, true, near == true, false, dist, 0.1)
				if why then
					return why, tt
				end
			end
			return nil, tt
		end
		-- chasing 20 studs behind, out of net range: no re-freeze before REFREEZE_MAX_OUT
		local why, at = run(20, 59)
		t.expect(why).toBe(nil)
		why, at = run(20, 70)
		t.expect(why).toBe("timeout")
		t.expect(math.abs(at - CatchLogic.REFREEZE_MAX_OUT) < 0.15).toBe(true)
		-- given up 40 studs away: re-freezes after REFREEZE_OUT
		why, at = run(40, 30)
		t.expect(why).toBe("timeout")
		t.expect(math.abs(at - CatchLogic.REFREEZE_OUT) < 0.15).toBe(true)
		-- far away: after FAR_GRACE, not at once
		why, at = run(70, 10)
		t.expect(why).toBe("far")
		t.expect(math.abs(at - CatchLogic.FAR_GRACE) < 0.15).toBe(true)
		-- in net range: never
		why = run(5, 120, true)
		t.expect(why).toBe(nil)
	end)

	t.test("CAT-01 rev 36 closing in resets the give-up clock; a failed movement check freezes it", function()
		local c = { outFor = 0, giveUpFor = 0, farFor = 0 }
		for _ = 1, 150 do
			CatchLogic.refreezeStep(c, true, false, false, 40, 0.1) -- 15 s given up
		end
		t.expect(CatchLogic.refreezeStep(c, true, false, false, 20, 0.1)).toBe(nil) -- back on its heels
		t.expect(c.giveUpFor).toBe(0)
		for _ = 1, 300 do
			t.expect(CatchLogic.refreezeStep(c, false, false, false, 40, 0.1)).toBe(nil) -- check failed
		end
		t.expect(c.giveUpFor).toBe(0)
	end)

	-- rev 40 (Codex audit 2.5): a vanish used to count as net contact and restart both clocks
	t.test("CAT-01 rev 40 a Phantom vanish pauses the re-freeze clocks; only net contact resets them", function()
		local c = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local function steps(n: number, near: boolean, vanished: boolean, dist: number): string?
			local why = nil
			for _ = 1, n do
				why = why or CatchLogic.refreezeStep(c, true, near, vanished, dist, 0.1)
			end
			return why
		end
		-- 15 s given up 40 studs away, then a 1.2 s vanish: the clocks hold, neither count nor reset
		t.expect(steps(150, false, false, 40)).toBe(nil)
		local out, giveUp = c.outFor, c.giveUpFor
		t.expect(close(giveUp, 15, 1e-6)).toBe(true)
		t.expect(steps(12, false, true, 40)).toBe(nil)
		t.expect(close(c.outFor, out, 1e-9) and close(c.giveUpFor, giveUp, 1e-9)).toBe(true)
		-- the owner running into net range of the unseen pet is not contact either, and coming
		-- within CHASE_DIST while it is unseen does not reset the give-up clock
		t.expect(steps(5, true, true, 5)).toBe(nil)
		t.expect(close(c.giveUpFor, giveUp, 1e-9)).toBe(true)
		-- out of sight time never counts: the 20 s limit comes 5 s of visible giving up later
		local why = nil
		local tt = 0
		while not why and tt < 10 do
			why = CatchLogic.refreezeStep(c, true, false, false, 40, 0.1)
			tt += 0.1
		end
		t.expect(why).toBe("timeout")
		t.expect(math.abs(tt - (CatchLogic.REFREEZE_OUT - 15)) < 0.15).toBe(true)
		-- real net contact (in range and visible) resets both clocks
		local d = { outFor = 30, giveUpFor = 12, farFor = 0 }
		CatchLogic.refreezeStep(d, true, true, false, 5, 0.1)
		t.expect(d.outFor + d.giveUpFor).toBe(0)
		-- many vanish cycles in a 60 s out-of-range chase within CHASE_DIST: the 60 s limit counts
		-- visible time only, and still ends the chase
		local e = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local visible, total = 0, 0
		local ended = nil
		while not ended and total < 200 do
			local vanished = (total % 4) >= 2.8 -- the Phantom's rhythm: 1.2 s of every 4 s unseen
			ended = CatchLogic.refreezeStep(e, true, false, vanished, 20, 0.1)
			if not vanished then
				visible += 0.1
			end
			total += 0.1
		end
		t.expect(ended).toBe("timeout")
		t.expect(math.abs(visible - CatchLogic.REFREEZE_MAX_OUT) < 0.25).toBe(true)
		-- far away still re-freezes, seen or not
		local f = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local farWhy = nil
		for _ = 1, 40 do
			farWhy = farWhy or CatchLogic.refreezeStep(f, true, false, true, 70, 0.1)
		end
		t.expect(farWhy).toBe("far")
	end)

	t.test("CAT-01-AC2 runners stay within 45 studs of the block and inside the zone", function()
		local b = Biomes.list[1]
		local half = Vector2.new(b.size.X / 2 - 6, b.size.Y / 2 - 6)
		local worst = 0
		local outside = 0
		local inside = 0
		-- props round the block, as in a zone (rev 21: the runner sees them)
		local circles = {}
		local rngC = Random.new(17)
		local home = b.origin + Vector3.new(half.X - 10, 0, half.Y - 10)
		for _ = 1, 24 do
			local x, z = rngC:NextNumber(-40, 40), rngC:NextNumber(-40, 40)
			if math.sqrt(x * x + z * z) > 8 then
				table.insert(circles, { home.X + x, home.Z + z, rngC:NextNumber(1, 3.5) })
			end
		end
		for _, a in Archetypes.list do
			for _, probe in { false, true } do
				-- a block near the zone corner, owner chasing straight at the pet
				local r = CatchLogic.newRunner(home, Vector3.new(0, 0, 1))
				local w = world(home - Vector3.new(6, 0, 6), home, if probe then shapeProbe(circles) else nil)
				w.boundsCentre, w.boundsHalf = b.origin, half
				local rng = Random.new(5)
				for _ = 1, 600 do
					CatchLogic.steer(r, a.id, w, 0.1, rng)
					local toPet = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
					if toPet.Magnitude > 1 then
						w.owner += toPet.Unit * math.min(16 * 0.1, toPet.Magnitude - 1) -- owner walks at 16
					end
					worst = math.max(worst, hdist(r.pos, home))
					if
						math.abs(r.pos.X - b.origin.X) > half.X + 1e-6
						or math.abs(r.pos.Z - b.origin.Z) > half.Y + 1e-6
					then
						outside += 1
					end
					if probe then
						for _, c in circles do
							if hdist(r.pos, Vector3.new(c[1], 0, c[2])) < c[3] then
								inside += 1
							end
						end
					end
				end
			end
		end
		if worst > CatchLogic.LEASH + 1e-3 or outside > 0 or inside > 0 then
			error(`leash {worst}, ticks outside the zone {outside}, inside a prop {inside}`)
		end
	end)

	t.test("CAT-01-AC2 a block outside its zone (e.g. a QA block at the base) keeps the runner at the block", function()
		local b = Biomes.list[2] or Biomes.list[1]
		-- inside the zone: the zone's rectangle minus the margin, as before
		local c1, h1 = CatchLogic.bounds(b.origin + Vector3.new(5, 0, 5), b.origin, b.size)
		t.expect(c1).toBe(b.origin)
		t.expect(close(h1.X, b.size.X / 2 - CatchLogic.ZONE_MARGIN)).toBe(true)
		-- far outside it (the hub base): the leash square round the block
		local base = b.origin + Vector3.new(b.size.X * 3, 0, b.size.Y * 3)
		local c2, h2 = CatchLogic.bounds(base, b.origin, b.size)
		t.expect(c2).toBe(base)
		t.expect(h2.X).toBe(CatchLogic.LEASH)
		-- one steering step from the base stays near the base (the zone clamp used to pull it across the map)
		local r = CatchLogic.newRunner(base, Vector3.new(0, 0, 1))
		local w = world(base - Vector3.new(4, 0, 0), base)
		w.boundsCentre, w.boundsHalf = c2, h2
		CatchLogic.steer(r, "runner", w, 0.1, Random.new(2))
		t.expect((r.pos - base).Magnitude < 5).toBe(true)
	end)

	t.test("CAT-06 a tell supersedes the old flee line and its half-finished turn", function()
		local w = world(Vector3.new(2, 0, 0), Vector3.zero)
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
		r.line = Vector3.zAxis
		r.lineAge, r.lineBlocked, r.wander = 3, 0.4, 0.75
		r.hairpin, r.hairpinTo = -1, -Vector3.zAxis
		for _ = 1, 7 do
			CatchLogic.stunTellStep(r, w, 0.1, Vector3.xAxis, 6)
		end
		t.expect(close(r.pos.X, 4.2)).toBe(true)
		t.expect(r.line).toBe(Vector3.xAxis)
		t.expect(r.lineAge + r.lineBlocked + math.abs(r.wander) + math.abs(r.hairpin)).toBe(0)
		CatchLogic.steer(r, "runner", w, 0.1, Random.new(2))
		-- A normal first step can weave slightly, while still following the lane.
		t.expect(r.pos.X > 4.2 and r.heading.X > math.cos(math.rad(3))).toBe(true)
		t.expect(r.line).toBe(Vector3.xAxis)
	end)

	t.test("CAT-06 a winding runner turns back within the marked lane without changing its strike", function()
		for _, side in { -1, 1 } do
			local w = world(Vector3.zero, Vector3.zero)
			w.twist = "stun"
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.wind = side * math.rad(160)
			r.windRef = r.heading
			local lane = Vector3.new(side * 0.5, 0, -math.sqrt(0.75))
			local cross = Vector3.new(lane.Z, 0, -lane.X)
			local first = 0
			for n = 1, 7 do
				local before = r.pos
				CatchLogic.stunTellStep(r, w, 0.1, lane, 6)
				local offset = r.pos:Dot(cross)
				t.expect(math.abs(offset) < 1.5 and (r.pos - before):Dot(lane) > 0).toBe(true)
				t.expect(close((r.pos - before).Magnitude, 0.6)).toBe(true)
				t.expect(r.heading).toBe(lane)
				t.expect(r.line).toBe(lane)
				if n == 1 then
					first = offset
					t.expect(first * side > 0).toBe(true)
				else
					t.expect(close(first, offset)).toBe(true)
				end
			end
			t.expect(math.abs(r.wind) < math.rad(55)).toBe(true)
			t.expect(close(r.age, 0.7)).toBe(true)
		end
	end)

	t.test("CAT-05 slips and long straights preserve the actual turn even when facing memory disagrees", function()
		for _, side in { -1, 1 } do
			local function route(gap: boolean)
				local w = world(-Vector3.zAxis * 15, Vector3.zero)
				w.twist = "flight"
				w.floor = function(x: number): number?
					return if gap and x * side < 0 then nil else 0
				end
				local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
				r.speed, r.cooldown, r.twistCd = 14, 10, 10
				-- The last ground step was +Z after sliding 20 degrees sideways.
				r.trackPos = -Vector3.zAxis
				r.travel = Vector3.new(-side * math.sin(math.rad(20)), 0, math.cos(math.rad(20)))
				r.wind = -side * math.rad(60)
				if side > 0 then
					r.rightArc = math.rad(315)
				else
					r.leftArc = math.rad(315)
				end
				r.line = Vector3.new(side, 0, 0)
				CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2))
				t.expect(close(if side > 0 then r.rightArc else r.leftArc, math.rad(335))).toBe(true)
				t.expect(r.pos.Z > 0 and r.supported == r.pos).toBe(true)
				return side * r.pos.X
			end
			t.expect(route(false) < 0).toBe(true)
			t.expect(route(true) > 0).toBe(true)
		end
	end)

	t.test("CAT-06 a long approach can need a pivot before the fading wind changes sign", function()
		for _, side in { -1, 1 } do
			local w = world(Vector3.zero, Vector3.zero)
			w.twist = "stun"
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.travel, r.wind = Vector3.zAxis, -side * math.rad(20)
			if side > 0 then
				r.rightArc = math.rad(260)
			else
				r.leftArc = math.rad(260)
			end
			local angle = math.rad(115)
			local lane = Vector3.new(side * math.sin(angle), 0, math.cos(angle))
			local cross = Vector3.new(lane.Z, 0, -lane.X)
			for _ = 1, 7 do
				local before = r.pos
				CatchLogic.stunTellStep(r, w, 0.1, lane, 6)
				t.expect(r.heading).toBe(lane)
				t.expect(close((r.pos - before).Magnitude, 0.6) and (r.pos - before):Dot(lane) > 0).toBe(true)
				t.expect(math.abs(r.pos:Dot(cross)) < 1.5).toBe(true)
			end
			t.expect(r.pos:Dot(cross) * side > 0).toBe(true)
			-- +115 via the other side unwinds 245 degrees of the original 260.
			t.expect(close(if side > 0 then r.rightArc else r.leftArc, math.rad(15))).toBe(true)
			t.expect(close(if side > 0 then r.leftArc else r.rightArc, math.rad(245))).toBe(true)
		end
	end)

	t.test("CAT-06 a straight tangent can continue an orbit even without turning its nose", function()
		for _, side in { -1, 1 } do
			local function tangent(centre: string)
				local w = world(Vector3.zero, Vector3.zero)
				w.twist = "stun"
				local direction = Vector3.xAxis * side
				local r = CatchLogic.newRunner(Vector3.zAxis * 10, direction)
				r.trackOwner, r.trackPos, r.travel = w.owner, r.pos - direction, direction
				r.speed, r.cooldown, r.twistCd, r.line = 14, 10, 10, direction
				if centre == "owner" then
					if side > 0 then
						r.orbitRight = math.rad(310)
					else
						r.orbitLeft = math.rad(310)
					end
				elseif centre == "block" then
					if side > 0 then
						r.homeRight = math.rad(310)
					else
						r.homeLeft = math.rad(310)
					end
				end
				CatchLogic.steer(r, "runner", w, 0.1, Random.new(2))
				t.expect(r.rightArc == 0 and r.leftArc == 0).toBe(true)
				return side * r.pos.X
			end
			local straight = tangent("neither")
			t.expect(straight > 1).toBe(true)
			t.expect(tangent("owner") < straight and tangent("block") < straight).toBe(true)
		end
	end)

	t.test("CAT-06 a crossing resets the bearing without charging half an orbit", function()
		local w = world(Vector3.zero, Vector3.zero)
		w.twist = "stun"
		local r = CatchLogic.newRunner(-Vector3.zAxis * 4, Vector3.zAxis)
		r.trackOwner = w.owner
		r.bearing, r.homeBearing = -Vector3.zAxis, -Vector3.zAxis
		r.orbitRight, r.homeRight = math.pi, math.pi
		for _ = 1, 11 do
			CatchLogic.stunTellStep(r, w, 0.1, Vector3.zAxis, 8)
		end
		t.expect(r.bearing.Z > 3 and r.homeBearing.Z > 3).toBe(true)
		t.expect(close(r.orbitRight, math.pi) and close(r.homeRight, math.pi)).toBe(true)
		t.expect(r.orbitLeft == 0 and r.homeLeft == 0).toBe(true)
	end)

	t.test("CAT-05 switching off flight discards a pending detour", function()
		local w = world(-Vector3.zAxis * 15, Vector3.zero)
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
		r.trackPos, r.travel = -Vector3.zAxis, Vector3.zAxis
		r.rightArc = math.rad(350)
		r.speed, r.cooldown, r.twistCd = 14, 10, 10
		r.line = Vector3.xAxis
		CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2))
		t.expect(r.pos.X > 0 and r.trackPos == nil and r.travel == nil).toBe(true)
		t.expect(r.rightArc == 0 and r.leftArc == 0).toBe(true)
	end)

	t.test("A flyer waits when its only open swoop would continue a tight loop", function()
		local function swoop(side: number, blocked: boolean, wound: boolean): string
			local wall = { n = Vector3.new(side, 0, 0), d = -5 }
			local w = world(Vector3.new(0, 0, -4), Vector3.zero, if blocked then shapeProbe({}, { wall }) else nil)
			w.twist = "flight"
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.speed = 14
			r.line = Vector3.zAxis
			r.wind = if wound then side * math.rad(120) else 0
			CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2))
			return (CatchLogic.state(r))
		end
		for _, side in { -1, 1 } do
			t.expect(swoop(side, true, false)).toBe("cutTell")
			t.expect(swoop(side, false, true)).toBe("cutTell")
			t.expect(swoop(side, true, true)).toBe("running")
		end
	end)

	t.test("Swoops recover when the lane reopens and allow a fresh reversal", function()
		local w = world(Vector3.new(0, 0, -4), Vector3.zero, shapeProbe({}, { { n = Vector3.xAxis, d = -5 } }))
		w.twist = "flight"
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
		r.speed, r.line, r.wind = 14, Vector3.zAxis, math.rad(120)
		local rng = Random.new(2)
		CatchLogic.steer(r, "flyer", w, 0.1, rng)
		t.expect((CatchLogic.state(r))).toBe("running")
		w.probe = shapeProbe({})
		for _ = 1, 3 do
			w.owner = r.pos - Vector3.zAxis * 4
			CatchLogic.steer(r, "flyer", w, 0.1, rng)
			if r.act then
				break
			end
		end
		t.expect((CatchLogic.state(r))).toBe("cutTell")
		t.expect((r.act :: any).dir.X < 0).toBe(true)

		local fresh = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
		fresh.speed = 14
		w.owner = Vector3.zAxis * 4
		CatchLogic.steer(fresh, "flyer", w, 0.1, rng)
		t.expect((CatchLogic.state(fresh))).toBe("cutTell")
	end)

	t.test("CAT-05 a tired flyer chooses a dry swoop landing and waits if neither side has one", function()
		local function swoop(age: number, wetSide: number)
			local w = world(Vector3.new(0, 0, -4), Vector3.zero)
			w.twist = "flight"
			w.slick = function(x: number)
				return math.abs(x) > 2 and (wetSide == 0 or x * wetSide > 0)
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.age, r.speed, r.line = age, 14, Vector3.zAxis
			CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2))
			return r.act
		end
		t.expect(swoop(1, 0) ~= nil).toBe(true)
		t.expect(swoop(CatchLogic.TIRE_AFTER, 0) == nil).toBe(true)
		for _, side in { -1, 1 } do
			local act = swoop(CatchLogic.TIRE_AFTER, side)
			t.expect(act ~= nil and act.dir.X * side < 0).toBe(true)
		end
	end)

	t.test("CAT-05 the dry line owns the final step on a tired Polar flyer", function()
		local function turn(twist: string, iceField: boolean)
			local w = world(-Vector3.zAxis * 15, Vector3.zero)
			w.twist = twist
			if iceField then
				w.slick = function(x: number)
					return x < -15
				end
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.age, r.speed, r.cooldown, r.twistCd = CatchLogic.TIRE_AFTER, 14, 10, 10
			r.trackPos, r.travel = -Vector3.zAxis, Vector3.zAxis
			r.rightArc, r.line = math.rad(335), Vector3.xAxis
			CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2))
			return r.pos.X
		end
		t.expect(turn("flight", true) > 0).toBe(true)
		t.expect(turn("flight", false) < 0).toBe(true)
		t.expect(turn("stun", true) < 0).toBe(true)
	end)

	t.test("A forced flyer hairpin scores the actual swing around a wall on either side", function()
		local function route(side: number, slick: boolean): { number }
			local wall = { n = Vector3.new(-side, 0, 0), d = -9 }
			local w = world(Vector3.new(0, 0, 10), Vector3.zero, shapeProbe({}, { wall }))
			w.slick = function()
				return slick
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.speed = 10
			r.wind = -side * math.pi / 2
			local scores: { number } = {}
			CatchLogic.steer(r, "flyer", w, 0.1, Random.new(2), scores)
			return scores
		end
		for _, side in { -1, 1 } do
			local dry, slick = route(side, false), route(side, true)
			-- The 135 degree short turn fits on dry ground. On ice it would
			-- hit the wall, so steering actually turns 225 degrees the other way.
			local back = (side * 6) % CatchLogic.DIRS + 1
			local across = (side * 4) % CatchLogic.DIRS + 1
			t.expect(close(dry[back] - slick[back], CatchLogic.UNWIND)).toBe(true)
			t.expect(close(dry[across], slick[across])).toBe(true)
		end
	end)

	t.test("A tired Polar runner prefers a dry turn without changing fresh routes or a continuous sheet", function()
		local function route(age: number, sheet: string): (Vector3, number)
			local w = world(Vector3.new(0, 0, -10), Vector3.zero)
			local reads = 0
			w.slick = function(x: number, z: number): boolean
				reads += 1
				return z > 1 and (sheet == "wide" or (sheet == "strip" and math.abs(x) < 1))
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.age = age
			CatchLogic.steer(r, "runner", w, 0.1, Random.new(2))
			return r.line :: Vector3, reads
		end
		local early, earlyReads = route(1, "strip")
		local normal = route(1, "none")
		t.expect(early).toBe(normal)
		t.expect(earlyReads).toBe(1)
		local dry = route(CatchLogic.TIRE_AFTER, "none")
		local narrow = route(CatchLogic.TIRE_AFTER, "strip")
		t.expect(math.abs(narrow.X) > 0.2).toBe(true)
		local wide, reads = route(CatchLogic.TIRE_AFTER, "wide")
		t.expect(wide).toBe(dry)
		t.expect(reads <= 1 + CatchLogic.DRY_TRIES).toBe(true)
	end)

	t.test("A tired runner turns off a narrow slick strip but holds course at a wide shoreline", function()
		for _, wide in { false, true } do
			local w = world(Vector3.new(0, 0, -10), Vector3.zero)
			local reads = 0
			w.slick = function(x: number, z: number): boolean
				reads += 1
				return z > 2 and (wide or math.abs(x) < 1)
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.line, r.lineAge, r.age = r.heading, 1, 30
			local rng = Random.new(1)
			CatchLogic.steer(r, "runner", w, 0.1, rng)
			t.expect(reads <= CatchLogic.DRY_TRIES + 2).toBe(true)
			if wide then
				t.expect(r.lineWhy).toBe(nil)
				t.expect(r.lineAge > 1).toBe(true)
				reads = 0
				CatchLogic.steer(r, "runner", w, 0.1, rng)
				t.expect(reads).toBe(1)
				t.expect(r.lineAge > 1.1).toBe(true)
			else
				t.expect(r.lineWhy).toBe("ice")
				t.expect(math.abs((r.line :: Vector3).X) > 0.2).toBe(true)
			end
		end
	end)

	t.test("An unavoidable ice sheet never delays a turn away from the owner", function()
		local w = world(Vector3.new(10, 0, 0), Vector3.zero)
		w.space, w.speedMult = CatchLogic.chaseSpace(7), CatchLogic.zoneSpeed(7)
		w.slick = function(_x: number, z: number): boolean
			return z > 0.3
		end
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(1, 0, 1).Unit)
		r.line, r.lineAge, r.age, r.speed = r.heading, 1, 30, 30
		CatchLogic.steer(r, "runner", w, 0.1, Random.new(1))
		t.expect(r.lineWhy).toBe("owner")
		t.expect(r.pos.X < 1).toBe(true)
	end)

	t.test("CAT-03 skipping unused compass scores preserves every turn and trick", function()
		local home = Vector3.zero
		local probe = shapeProbe({ { 7, 9, 3 }, { -12, -3, 4 }, { -4, 18, 2 } })
		for i, style in Archetypes.list do
			local a = CatchLogic.newRunner(home, Vector3.new(0, 0, 1))
			local b = CatchLogic.newRunner(home, Vector3.new(0, 0, 1))
			local ra, rb, scores = Random.new(i), Random.new(i), {}
			local w = world(Vector3.new(0, 0, -12), home, probe)
			for tick = 1, 180 do
				w.owner = Vector3.new(18 * math.sin(tick / 27), 0, -15 * math.cos(tick / 34))
				CatchLogic.steer(a, style.id, w, 0.1, ra)
				CatchLogic.steer(b, style.id, w, 0.1, rb, scores)
				t.expect(a.pos).toBe(b.pos)
				t.expect(a.heading).toBe(b.heading)
				t.expect(a.started).toBe(b.started)
				t.expect(a.lineWhy).toBe(b.lineWhy)
			end
		end
	end)

	t.test("CAT-01-AC2 steering 10 runners costs well under 1 ms per tick (at most 10 probes each)", function()
		local b = Biomes.list[1]
		local half = Vector2.new(b.size.X / 2, b.size.Y / 2)
		local runners, worlds = {}, {}
		local calls = 0
		local probe = function(_o: Vector3, _d: Vector3, range: number): (number, Vector3?)
			calls += 1
			return range, nil
		end
		for i = 1, 10 do
			runners[i] = CatchLogic.newRunner(b.origin + Vector3.new(i * 4, 0, 0), Vector3.new(0, 0, 1))
			worlds[i] = world(b.origin + Vector3.new(i * 4 + 5, 0, 5), b.origin + Vector3.new(i * 4, 0, 0), probe)
			worlds[i].boundsCentre, worlds[i].boundsHalf = b.origin, half
		end
		local rng = Random.new(1)
		local ticks = 200
		-- the first tick casts the whole compass; count the steady state
		for i, r in runners do
			CatchLogic.steer(r, Archetypes.list[(i % 6) + 1].id, worlds[i], 0.1, rng)
		end
		calls = 0
		local t0 = os.clock()
		for _ = 1, ticks do
			for i, r in runners do
				CatchLogic.steer(r, Archetypes.list[(i % 6) + 1].id, worlds[i], 0.1, rng)
			end
		end
		local perTick = (os.clock() - t0) / ticks
		if perTick >= 0.001 then
			error(`{perTick * 1000} ms per tick`)
		end
		-- half the compass per tick plus the move: the server's raycasts per runner per tick
		t.expect(calls / (ticks * 10) <= 10).toBe(true)
	end)

	t.test("CAT-01 every archetype has tuning; in range is horizontal with a height limit", function()
		for _, a in Archetypes.list do
			t.expect(type(a.tuning.speed)).toBe("number")
			t.expect(type(a.tuning.resist)).toBe("number")
			t.expect(type(a.tuning.turn)).toBe("number")
		end
		t.expect(CatchLogic.inRange(Vector3.new(6, 5, 0), Vector3.new(0, 0, 0), 7)).toBe(true)
		t.expect(CatchLogic.inRange(Vector3.new(6, 7, 0), Vector3.new(0, 0, 0), 7)).toBe(false)
		t.expect(CatchLogic.inRange(Vector3.new(8, 0, 0), Vector3.new(0, 0, 0), 7)).toBe(false)
		t.expect(CatchLogic.netRadius(0)).toBe(7)
		t.expect(close(CatchLogic.netRadius(10), 10)).toBe(true)
	end)

	t.test("CAT-01 runner draw: frame-rate motion on the server's path between jittery 10 Hz stamps", function()
		local rng = Random.new(7)
		local SPEED = 11
		local T0 = 5000 -- server clock at the first tick (any epoch)
		local function serverPos(st: number): Vector3
			return Vector3.new(SPEED * (st - T0), 2, -3)
		end
		-- ticks 0.1 or 0.1167 s apart (task.wait on a 60 Hz server), each seen 80 ms later plus up to
		-- 40 ms of jitter, in order
		local arrivals = {}
		local st, seen = T0, 0
		for _ = 1, 70 do
			st += if rng:NextNumber() < 0.5 then 0.1 else 0.1167
			seen = math.max(seen, st - T0 + 0.08 + rng:NextNumber(0, 0.04))
			table.insert(arrivals, { t = st, at = seen })
		end
		local track = SnapshotLogic.new()
		local now, k = 0, 1
		local last: Vector3? = nil
		local minSpeed, maxSpeed, worstErr = math.huge, 0, 0
		for frame = 1, 360 do
			local dt = if frame % 7 == 0 then 1 / 30 else 1 / 60
			now += dt
			while arrivals[k] and arrivals[k].at <= now do
				local a = arrivals[k]
				local p = serverPos(a.t)
				SnapshotLogic.push(track, a.t, CFrame.lookAt(p, p + Vector3.xAxis), now)
				k += 1
			end
			local cf = SnapshotLogic.sample(track, now)
			if cf and last and now > 1 then
				local speed = (cf.Position - last).Magnitude / dt
				minSpeed = math.min(minSpeed, speed)
				maxSpeed = math.max(maxSpeed, speed)
				local rt = SnapshotLogic.renderTime(track, now)
				worstErr = math.max(worstErr, (cf.Position - serverPos(rt)).Magnitude)
			end
			last = if cf then cf.Position else nil
		end
		-- every frame moves at the runner's speed (a 10 Hz step would read 0 or ~6x), on the path
		if minSpeed < SPEED * 0.9 or maxSpeed > SPEED * 1.1 then
			error(`drawn speed {minSpeed}..{maxSpeed}, server speed {SPEED}`)
		end
		t.expect(worstErr < 0.02).toBe(true)
		-- the drawn pet trails the newest server position by a bounded delay (< 0.35 s)
		local rt = SnapshotLogic.renderTime(track, now) :: number
		t.expect(rt < track.snaps[#track.snaps].t and rt > track.snaps[#track.snaps].t - 0.35).toBe(true)
	end)

	t.test("CAT-01 runner draw: a blink jumps, stalls extrapolate briefly, bad stamps are ignored", function()
		local A, B = Vector3.new(0, 0, 0), Vector3.new(SnapshotLogic.CUT + 2, 0, 0)
		local blink = SnapshotLogic.new()
		t.expect(SnapshotLogic.sample(blink, 0)).toBe(nil)
		SnapshotLogic.push(blink, 10.0, CFrame.new(A), 0)
		SnapshotLogic.push(blink, 10.1, CFrame.new(A), 0.1)
		SnapshotLogic.push(blink, 10.2, CFrame.new(B), 0.2)
		-- drawn time halfway between the last two stamps: still at A (no glide through the gap)
		local mid = SnapshotLogic.sample(blink, 0.15 + SnapshotLogic.DELAY) :: CFrame
		t.expect((mid.Position - A).Magnitude < 1e-4).toBe(true)
		local after = SnapshotLogic.sample(blink, 0.25 + SnapshotLogic.DELAY) :: CFrame
		t.expect((after.Position - B).Magnitude < 1e-4).toBe(true)
		-- stamps stop (packet loss, the owner died): it runs on for MAX_EXTRAPOLATE, then holds
		local stall = SnapshotLogic.new()
		for i = 0, 5 do
			SnapshotLogic.push(stall, 20 + i * 0.1, CFrame.new(i * 1.1, 0, 0), i * 0.1)
		end
		local late = SnapshotLogic.sample(stall, 30) :: CFrame
		t.expect(math.abs(late.Position.X - (5.5 + 11 * SnapshotLogic.MAX_EXTRAPOLATE)) < 1e-3).toBe(true)
		-- old, repeated and non-finite stamps or positions are ignored
		t.expect(SnapshotLogic.push(stall, 20.3, CFrame.new(99, 0, 0), 1)).toBe(false)
		t.expect(SnapshotLogic.push(stall, 20.5, CFrame.new(99, 0, 0), 1)).toBe(false)
		t.expect(SnapshotLogic.push(stall, 0 / 0, CFrame.new(99, 0, 0), 1)).toBe(false)
		t.expect(SnapshotLogic.push(stall, 21, CFrame.new(0 / 0, 0, 0), 1)).toBe(false)
		t.expect(SnapshotLogic.push(stall, math.huge, CFrame.new(1, 0, 0), 1)).toBe(false)
		-- history stays short on a long chase
		local long = SnapshotLogic.new()
		for i = 1, 3000 do
			SnapshotLogic.push(long, i * 0.1, CFrame.new(i * 0.1, 0, 0), i * 0.1)
		end
		t.expect(#long.snaps <= SnapshotLogic.KEEP / 0.1 + 3).toBe(true)
		-- a stale first stamp (the runner had paused) re-syncs the clock on the next fresh one
		local stale = SnapshotLogic.new()
		SnapshotLogic.push(stale, 100, CFrame.new(0, 0, 0), 50)
		SnapshotLogic.push(stale, 200, CFrame.new(1, 0, 0), 50.1)
		t.expect(math.abs((stale.offset :: number) - 149.9) < 1e-6).toBe(true)
	end)
	-- Codex audit 2026-12-04 #1 (owner: "after I thawed the pet it flew off into the sky"): a stall used
	-- to extrapolate the last segment in Y too: two vault samples at Y 0 and 5, 0.1 s apart, then no
	-- update drew the pet at Y 17.5 against the server's 9-stud cap (CatchLogic.VAULT_DRAWN_MAX).
	t.test("audit 2026-12-04 #1: a stall never draws a vault above (or below) its last sample", function()
		local up = SnapshotLogic.new()
		SnapshotLogic.push(up, 10.0, CFrame.new(0, 0, 0), 0)
		SnapshotLogic.push(up, 10.1, CFrame.new(1.2, 5, 0), 0.1)
		for _, now in { 0.3, 0.4, 0.5, 1, 5 } do
			local cf = SnapshotLogic.sample(up, now) :: CFrame
			t.expect(math.abs(cf.Position.Y - 5) < 1e-6).toBe(true) -- held at the last sample (was 17.5)
		end
		-- it still runs on horizontally for MAX_EXTRAPOLATE, as before
		local ran = (SnapshotLogic.sample(up, 5) :: CFrame).Position.X
		t.expect(math.abs(ran - (1.2 + 12 * SnapshotLogic.MAX_EXTRAPOLATE)) < 1e-3).toBe(true)
		-- descending: held at the last sample, never sunk under it
		local down = SnapshotLogic.new()
		SnapshotLogic.push(down, 20.0, CFrame.new(0, 9, 0), 0)
		SnapshotLogic.push(down, 20.1, CFrame.new(1.2, 4, 0), 0.1)
		for _, now in { 0.3, 0.4, 0.5, 2 } do
			t.expect(math.abs((SnapshotLogic.sample(down, now) :: CFrame).Position.Y - 4) < 1e-6).toBe(true)
		end
	end)

	t.test("audit 2026-12-04 #1: buffered stalls and a delayed first pose keep a vault within its arc", function()
		local PEAK, T0, TA, DUR = CatchLogic.VAULT_DRAWN_MAX, 500, 500.3, 0.6
		local function serverPos(st: number): Vector3
			local k = math.clamp((st - TA) / DUR, 0, 1)
			return Vector3.new(12 * (st - T0), PEAK * 4 * k * (1 - k), 0)
		end
		-- arrivals { stamp, local time seen }; `hold` (lo, hi, untilT): stamps in (lo, hi] arrive together
		-- at untilT (a buffered stall); `first`: the runner streams in at that local time, so the
		-- client's first pose is the newest one then (mid-vault) and nothing older ever arrives
		local function run(hold: { number }?, first: number?): (number, number)
			local arrivals = {}
			local newestBefore: { t: number, at: number }? = nil
			for i = 0, 14 do
				local st = T0 + i * 0.1
				local seen = st - T0 + 0.08
				if hold and st > hold[1] and st <= hold[2] then
					seen = hold[3]
				end
				if first and seen < first then
					newestBefore = { t = st, at = first }
				else
					table.insert(arrivals, { t = st, at = seen })
				end
			end
			if newestBefore then
				table.insert(arrivals, newestBefore)
			end
			table.sort(arrivals, function(a, b)
				return a.at < b.at
			end)
			local track = SnapshotLogic.new()
			local k, now = 1, 0
			local hi, lo = -math.huge, math.huge
			for _ = 1, 150 do
				now += 1 / 60
				while arrivals[k] and arrivals[k].at <= now do
					local a = arrivals[k]
					SnapshotLogic.push(track, a.t, CFrame.new(serverPos(a.t)), now)
					k += 1
				end
				local cf = SnapshotLogic.sample(track, now)
				if cf then
					-- never above the highest pose the client has received, nor under the ground
					local seenMax = -math.huge
					for _, s in track.snaps do
						seenMax = math.max(seenMax, s.cf.Position.Y)
					end
					if cf.Position.Y > seenMax + 1e-6 then
						error(`drawn Y {cf.Position.Y} above every received pose ({seenMax})`)
					end
					hi, lo = math.max(hi, cf.Position.Y), math.min(lo, cf.Position.Y)
				end
			end
			return hi, lo
		end
		type Case = { hold: { number }?, first: number? }
		local cases: { Case } = {
			{ hold = nil, first = nil }, -- steady
			{ hold = { TA + 0.05, TA + 0.35, 0.75 }, first = nil }, -- stall while it rises
			{ hold = { TA + 0.35, TA + 0.55, 0.95 }, first = nil }, -- stall while it comes down
			{ hold = { TA - 0.1, TA + 0.25, 0.7 }, first = nil }, -- stall from take-off past the peak
			{ hold = nil, first = 0.62 }, -- first pose seen late (streamed in mid-vault)
			{ hold = { TA + 0.05, TA + 0.25, 0.8 }, first = 0.55 }, -- both
		}
		for _, case in cases do
			local hi, lo = run(case.hold, case.first)
			t.expect(hi <= PEAK + 1e-6).toBe(true)
			t.expect(lo >= -1e-6).toBe(true)
		end
	end)

	t.test("audit 2026-12-04 #11: a short blink (3-6 studs) jumps, it never glides", function()
		local A, B = Vector3.new(0, 0, 0), Vector3.new(4, 0, 0) -- under SnapshotLogic.CUT
		-- (rev 167: every blink is now at least BLINK_MIN, past CUT, so the distance alone would jump it; the
		-- count still has to make any shorter jump a jump)
		t.expect((B - A).Magnitude < SnapshotLogic.CUT).toBe(true)
		local track = SnapshotLogic.new()
		SnapshotLogic.push(track, 10.0, CFrame.new(A), 0, 0)
		SnapshotLogic.push(track, 10.1, CFrame.new(A), 0.1, 0)
		SnapshotLogic.push(track, 10.2, CFrame.new(B), 0.2, 1) -- the server's blink count went up
		local jumps = 0
		for i = 0, 30 do
			local now = 0.1 + i * 0.01 + SnapshotLogic.DELAY
			local cf, jumped = SnapshotLogic.sample(track, now)
			local p = (cf :: CFrame).Position
			-- only ever at A or at B: nothing in between
			if (p - A).Magnitude > 1e-4 and (p - B).Magnitude > 1e-4 then
				error(`drawn between the blink's ends at {p}`)
			end
			if jumped then
				jumps += 1
				t.expect((p - B).Magnitude < 1e-4).toBe(true)
			end
		end
		t.expect(jumps).toBe(1) -- the controller skips its own smoothing on exactly that frame
		-- without the count, the same 4-stud jump would have been a glide (the old behaviour)
		local old = SnapshotLogic.new()
		SnapshotLogic.push(old, 10.0, CFrame.new(A), 0)
		SnapshotLogic.push(old, 10.1, CFrame.new(A), 0.1)
		SnapshotLogic.push(old, 10.2, CFrame.new(B), 0.2)
		local mid = (SnapshotLogic.sample(old, 0.15 + SnapshotLogic.DELAY) :: CFrame).Position
		t.expect(mid.X > 0.5 and mid.X < 3.5).toBe(true)
	end)

	-- Spec rev 167: a dash runs up to TRICK_OVER over the zone's walk (57.6 studs/s in the Sanctuary): 5.8
	-- studs between two 10 Hz poses, 11.5 between the 5 Hz poses of another player's far runner. Without
	-- a cut count those read as jumps past CUT (6 studs); a gap is a jump only past CUT_SPEED over the
	-- poses' time apart, so a dash glides and a 10-stud blink in one tick still jumps.
	t.test("rev 167: a dash between poses glides; a blink-length jump in one tick still jumps", function()
		local sanctum = Biomes.list[#Biomes.list]
		local dash = CatchLogic.speedCap(sanctum.rules.gear) + CatchLogic.TRICK_OVER
		t.expect(SnapshotLogic.CUT_SPEED > dash).toBe(true)
		local function cutOf(dt: number, studs: number): boolean
			local track = SnapshotLogic.new()
			SnapshotLogic.push(track, 10.0, CFrame.new(Vector3.zero), 0)
			SnapshotLogic.push(track, 10.0 + dt, CFrame.new(Vector3.new(studs, 0, 0)), dt)
			return track.snaps[2].cut
		end
		t.expect(cutOf(0.1, dash * 0.1)).toBe(false)
		t.expect(cutOf(0.11, dash * 0.11)).toBe(false) -- a long server step
		t.expect(cutOf(0.2, dash * 0.2)).toBe(false) -- a far runner's 5 Hz pose
		t.expect(cutOf(0.1, CatchLogic.BLINK_MIN)).toBe(true)
		t.expect(cutOf(0.1, SnapshotLogic.CUT + 2)).toBe(true)
		t.expect(cutOf(0.2, SnapshotLogic.CUT_SPEED * 0.2 + 1)).toBe(true)
	end)

	t.test("audit 2026-12-04 #1: the pose travels with its stamp in one attribute (encode / decode)", function()
		local heading = Vector3.new(0.6, 0, -0.8)
		local raw = SnapshotLogic.encode(1733350000.1234, Vector3.new(12.5, -3.25, 400.125), heading, 7)
		t.expect(#raw <= SnapshotLogic.POSE_MAX).toBe(true)
		local st, cf, cuts = SnapshotLogic.decode(raw)
		t.expect(math.abs((st :: number) - 1733350000.1234) < 1e-3).toBe(true)
		t.expect(((cf :: CFrame).Position - Vector3.new(12.5, -3.25, 400.125)).Magnitude < 2e-3).toBe(true)
		t.expect((cf :: CFrame).LookVector:Dot(heading) > 0.9999).toBe(true)
		t.expect(cuts).toBe(7)
		for _, bad in
			{
				"",
				"1;2;3",
				"1;2;3;4;5;6;7",
				"nan;1;2;3;0;0",
				"1;inf;2;3;0;0",
				"1;2;3;4;0;-1",
				"1;2;3;4;0;1.5",
				"a;b;c;d;e;f",
				string.rep("1", 200),
				42,
				nil,
			} :: { any }
		do
			t.expect(SnapshotLogic.decode(bad)).toBe(nil)
		end
	end)

	t.test("audit 2026-12-04 P3: other players' runners are drawn less often further away", function()
		t.expect(SnapshotLogic.drawEvery(0)).toBe(0)
		t.expect(SnapshotLogic.drawEvery(30)).toBe(0)
		local last = 0
		for d = 0, 600, 5 do
			local every = SnapshotLogic.drawEvery(d)
			t.expect(every >= last and every <= 0.2 + 1e-9).toBe(true)
			last = every
		end
		t.expect(SnapshotLogic.drawEvery(500) > 0).toBe(true)
	end)

	-- Codex audit 2026-12-05 N4: another player's Blinker far off (the 5 Hz draw tier) blinks 12 studs:
	-- the server sends State "vanished" for 0.25 s from the tick of the jump. Stepping the state only on
	-- draw frames (the old controller) lost the vanish whenever the next draw fell after it ended, and the
	-- pet jumped in full view; stepped every frame with forced draws while hidden it is out of sight when
	-- it lands on the mark, at every phase of the draw throttle.
	t.test("audit 2026-12-05 N4: a far Blinker hides for its jump at every 5 Hz draw phase", function()
		local A, B = Vector3.new(0, 0, 0), Vector3.new(12, 0, 0)
		local every = SnapshotLogic.drawEvery(500)
		t.expect(every >= 0.15).toBe(true) -- the slow tier this case is about
		local FRAME = 1 / 60
		-- one run; `perFrame` = the fixed controller; returns frames drawn at B in view before it ever hid
		local function run(phase: number, perFrame: boolean): number
			local track = SnapshotLogic.new()
			local look = { vanished = false, pendingVanish = false, pendingAt = 0 }
			local acc = phase
			local nextTick = 9.0
			local state = "running"
			local hid = false
			local bad = 0
			for f = 0, 150 do
				local now = 9.0 + f * FRAME
				-- server ticks (10 Hz) seen on the first frame after them: the cut at 10.0, hidden 10.0-10.25
				while nextTick <= now + 1e-9 do
					local at = if nextTick >= 10 - 1e-9 then B else A
					SnapshotLogic.push(track, nextTick, CFrame.new(at), now, if nextTick >= 10 - 1e-9 then 1 else 0)
					state = if nextTick >= 10 - 1e-9 and nextTick < 10.25 then "vanished" else "running"
					nextTick += 0.1
				end
				local changed = false
				if perFrame then
					changed = SnapshotLogic.vanishStep(look, state == "vanished", now)
				end
				acc += FRAME
				if SnapshotLogic.drawDue(acc, every, perFrame and (look.vanished or changed)) then
					acc = 0
					if not perFrame then
						SnapshotLogic.vanishStep(look, state == "vanished", now)
					end
					local cf = SnapshotLogic.sample(track, now)
					local drawnAtB = cf ~= nil and ((cf :: CFrame).Position - B).Magnitude < 1e-3
					if look.vanished then
						hid = true
					end
					if drawnAtB and not look.vanished and not hid then
						bad += 1
					end
				end
			end
			return bad
		end
		local oldShown = 0
		for k = 0, 11 do
			local phase = k * every / 12
			local bad = run(phase, true)
			if bad > 1 then -- one frame of the drawn clock's rounding at most
				error(`phase {phase}: drawn at its mark in view for {bad} draws before it hid`)
			end
			if run(phase, false) > 1 then
				oldShown += 1
			end
		end
		t.expect(oldShown > 0).toBe(true) -- the old draw-frame stepping fails this case
	end)

	t.test("CAT-03 it never picks a line into a wall when an open one exists", function()
		-- a wall 5 studs ahead across its path, the owner right behind: fleeing says "straight on"
		local wall = { n = Vector3.new(0, 0, -1), d = -5 } -- free while z < 5
		local probe = shapeProbe({}, { wall })
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local w = world(Vector3.new(0, 0, -6), Vector3.zero, probe)
		local scores: { number } = {}
		local rng = Random.new(4)
		local maxZ = -math.huge
		local travelled, last = 0, r.pos
		for _ = 1, 40 do
			CatchLogic.steer(r, "runner", w, 0.1, rng, scores)
			-- the best compass line has room ahead
			local best, bestS = 1, -math.huge
			for k, sc in scores do
				if sc > bestS then
					best, bestS = k, sc
				end
			end
			local free = probe(r.pos, CatchLogic.COMPASS[best], CatchLogic.SENSE)
			if free <= CatchLogic.BODY + 1 then
				error(`picked compass line {best} with {free} studs free`)
			end
			maxZ = math.max(maxZ, r.pos.Z)
			travelled += hdist(r.pos, last)
			last = r.pos
			w.owner += Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z).Unit * 1.4
		end
		-- it never touched the wall and kept running (along it or round the owner) instead of stopping
		-- at it: 4 s at a 15 top speed cover 60 studs; the route itself depends on the RNG stream, which
		-- differs between Roblox and Lune (along the wall offline, round the owner in Studio)
		t.expect(maxZ <= 5 - CatchLogic.BODY + 1e-6).toBe(true)
		t.expect(travelled > 40).toBe(true)
		-- a block straight ahead in the open: it curves round, never into it
		local rock = { 0, 6, 2.5 }
		local r2 = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local w2 = world(Vector3.new(0, 0, -8), Vector3.zero, shapeProbe({ rock }))
		local minGap = math.huge
		for _ = 1, 30 do
			CatchLogic.steer(r2, "heavy", w2, 0.1, rng)
			minGap = math.min(minGap, hdist(r2.pos, Vector3.new(rock[1], 0, rock[2])) - rock[3])
		end
		t.expect(minGap > 0.5).toBe(true)
		t.expect(r2.pos.Z > 10).toBe(true) -- got past it
	end)

	t.test("CAT-03 it stays inside the leash and the zone and turns along their edge", function()
		-- the owner pushes it straight at the zone edge 20 studs away (the leash allows 45)
		local home = Vector3.zero
		local r = CatchLogic.newRunner(home, Vector3.new(1, 0, 0))
		local w = world(Vector3.new(-6, 0, 0), home, nil, Vector2.new(20, 200))
		local rng = Random.new(9)
		local slow = 0
		for i = 1, 60 do
			local before = r.pos
			CatchLogic.steer(r, "runner", w, 0.1, rng)
			t.expect(math.abs(r.pos.X) <= 20 + 1e-6).toBe(true)
			t.expect(hdist(r.pos, home) <= CatchLogic.LEASH + 1e-6).toBe(true)
			if i > 5 and hdist(r.pos, before) / 0.1 < 0.5 * CatchLogic.TUNING.runner.speed then
				slow += 1
			end
			w.owner += Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z).Unit * 1.6
		end
		t.expect(slow).toBe(0) -- it ran along the edge, it did not press into it
		t.expect(CatchLogic.room(Vector3.new(0, 0, 0), w)).toBe(20)
		t.expect(CatchLogic.room(Vector3.new(30, 0, 0), w) < 0).toBe(true)
	end)

	t.test("CAT-03 no stop-go: every archetype keeps running while chased", function()
		local circles = {}
		local rngC = Random.new(23)
		for _ = 1, 30 do
			local x, z = rngC:NextNumber(-45, 45), rngC:NextNumber(-45, 45)
			if math.sqrt(x * x + z * z) > 10 then
				table.insert(circles, { x, z, rngC:NextNumber(1, 3.5) })
			end
		end
		for _, a in Archetypes.list do
			local frames = chase(a.id, 20, shapeProbe(circles), 16, 11)
			local top = a.tuning.speed
			local fleeing, worst, sum = 0, math.huge, 0
			for _, f in frames do
				local d = hdist(f.pos, f.owner)
				if f.t > 0.5 and d < 20 and not f.vanished and not f.blinked then
					fleeing += 1
					worst = math.min(worst, f.moved / top)
					sum += f.moved / top
				end
			end
			t.expect(fleeing > 50).toBe(true)
			-- the old jumper paused 0.45 s of every 1.05 s and walls froze every runner: never again
			if worst < 0.4 or sum / fleeing < 0.8 then
				error(`{a.id}: slowest tick {worst} x top speed, mean {sum / fleeing}`)
			end
		end
	end)

	t.test("CAT-03 an owner right behind is fled from, not circled (lead never passes the gap)", function()
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		r.speed = 15
		local w = world(Vector3.new(0, 0, -3), Vector3.zero)
		local rng = Random.new(1)
		-- the owner runs at it at 16 studs/s: last tick it was 1.6 studs further back
		r.ownerLast = Vector3.new(0, 0, -4.6)
		CatchLogic.steer(r, "runner", w, 0.1, rng)
		t.expect(r.heading:Dot(Vector3.new(0, 0, 1)) > 0.9).toBe(true)
	end)

	t.test("CAT-03 tricks: sprinter bursts, zigzagger cuts, blinker never blinks into a wall (rev 73)", function()
		-- sprinter: the owner within burstNear starts a burst; its speed rises above the top speed
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local w = world(Vector3.new(0, 0, -6), Vector3.zero)
		local rng = Random.new(2)
		local fastest = 0
		for _ = 1, 10 do
			CatchLogic.steer(r, "runner", w, 0.1, rng)
			fastest = math.max(fastest, r.speed)
		end
		t.expect(fastest > CatchLogic.TUNING.runner.speed * 1.15).toBe(true)
		-- zigzagger (rev 73, was the Trickster's juke): an owner closing in starts the tell, then a cut
		-- more than 30 degrees off its line
		local d = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		d.speed = 14
		local wd = world(Vector3.new(0, 0, -7), Vector3.zero)
		d.ownerLast = Vector3.new(0, 0, -8.6)
		local h0 = d.heading
		CatchLogic.steer(d, "trickster", wd, 0.1, rng)
		t.expect(d.cooldown > 0).toBe(true)
		t.expect((CatchLogic.state(d))).toBe("cutTell")
		local cut = false
		for _ = 1, 4 do
			wd.owner += Vector3.new(0, 0, 1.6)
			CatchLogic.steer(d, "trickster", wd, 0.1, rng)
			cut = cut or ((CatchLogic.state(d)) == "cut" and d.heading:Dot(h0) < math.cos(math.rad(30)))
		end
		t.expect(cut).toBe(true)
		-- blinker (rev 73, was the Phantom's vanish): with a wall ahead it never blinks past it (rev 167: 22
		-- studs ahead, was 9; a blink is 18-24 studs or none, so it blinks 35 degrees off the wall's normal)
		local WALL = 22
		local wall = { n = Vector3.new(0, 0, -1), d = -WALL }
		local ph = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local wp = world(Vector3.new(0, 0, -6), Vector3.zero, shapeProbe({}, { wall }))
		ph.speed = 13
		-- (the body clearance is kept along the line it looks down, as when it runs: on a slant line
		-- the wall is nearer than BODY square to it, never closer than half of it)
		local blinked = false
		for _ = 1, 30 do
			CatchLogic.steer(ph, "phantom", wp, 0.1, rng)
			blinked = blinked or ph.blinked
			t.expect(ph.pos.Z <= WALL - CatchLogic.BODY / 2).toBe(true)
			local a = ph.act
			if a and a.to then
				t.expect(a.to.Z <= WALL - CatchLogic.BODY / 2).toBe(true)
			end
		end
		t.expect(blinked).toBe(true)
		-- vaulter (was the Jumper): hops (height above the ground) and never a pause
		local j = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local wj = world(Vector3.new(0, 0, -6), Vector3.zero)
		local highest, slowest = 0, math.huge
		for i = 1, 20 do
			local before = j.pos
			CatchLogic.steer(j, "jumper", wj, 0.1, rng)
			wj.owner += Vector3.new(j.pos.X - wj.owner.X, 0, j.pos.Z - wj.owner.Z).Unit * 1.6
			highest = math.max(highest, j.hop)
			if i > 3 then
				slowest = math.min(slowest, hdist(j.pos, before) / 0.1)
			end
		end
		t.expect(highest > 1).toBe(true)
		t.expect(slowest > 0.5 * CatchLogic.TUNING.jumper.speed).toBe(true)
	end)

	t.test("CAT-03 in range counts where the owner's screen shows the runner (REWIND)", function()
		local trail = {}
		CatchLogic.record(trail, 10.0, Vector3.new(0, 0, 0))
		CatchLogic.record(trail, 10.1, Vector3.new(1.5, 0, 0))
		CatchLogic.record(trail, 10.2, Vector3.new(3, 0, 0))
		CatchLogic.record(trail, 10.3, Vector3.new(4.5, 0, 0))
		local at = CatchLogic.posAt(trail, 10.15) :: Vector3
		t.expect(close(at.X, 2.25, 1e-6)).toBe(true)
		t.expect((CatchLogic.posAt(trail, 99) :: Vector3).X).toBe(4.5)
		t.expect((CatchLogic.posAt(trail, 0) :: Vector3).X).toBe(0)
		local owner = Vector3.new(-6, 0, 0)
		-- now 10.5 studs away (out of a 7-stud net); 0.25 s ago it was 6.75 away: in range
		t.expect(CatchLogic.inRange(Vector3.new(4.5, 0, 0), owner, 7)).toBe(false)
		t.expect(CatchLogic.nearOwner(Vector3.new(4.5, 0, 0), trail, 10.3, owner, 7)).toBe(true)
		-- neither now nor then: out
		t.expect(CatchLogic.nearOwner(Vector3.new(4.5, 0, 0), trail, 10.3, Vector3.new(-9, 0, 0), 7)).toBe(false)
		-- the trail keeps about a second
		local long = {}
		for i = 1, 100 do
			CatchLogic.record(long, i * 0.1, Vector3.new(i, 0, 0))
		end
		t.expect(#long <= 12).toBe(true)
	end)

	t.test("CAT-03 rev 41 a jump counts from the ground below; the look-back follows the ping", function()
		local ground = 10
		-- standing (root 3 above the feet) and at a default jump's top (7.2 higher): the same height
		local stand = CatchLogic.standing(Vector3.new(4, ground + 3, 5), ground)
		local top = CatchLogic.standing(Vector3.new(4, ground + 10.2, 5), ground)
		t.expect(stand).toEqual(Vector3.new(4, ground + 3, 5))
		t.expect(top).toEqual(Vector3.new(4, ground + 3, 5))
		-- a pet on that ground is in range at the jump's top; from the raw root it was not
		local pet = Vector3.new(6, ground, 5)
		t.expect(CatchLogic.inRange(pet, Vector3.new(4, ground + 10.2, 5), 7)).toBe(false)
		t.expect(CatchLogic.inRange(pet, top, 7)).toBe(true)
		-- higher than a jump above any ground, or no ground below: the root itself counts
		local high = Vector3.new(4, ground + 3 + CatchLogic.JUMP_REACH + 1, 5)
		t.expect(CatchLogic.standing(high, ground)).toEqual(high)
		t.expect(CatchLogic.standing(high, nil)).toEqual(high)
		-- the look-back: draw delay + round trip + jitter margin, within [REWIND, REWIND_MAX]
		t.expect(close(CatchLogic.rewind(0), CatchLogic.VIEW_DELAY + CatchLogic.REWIND_JITTER)).toBe(true)
		t.expect(close(CatchLogic.rewind(0.2), CatchLogic.VIEW_DELAY + 0.2 + CatchLogic.REWIND_JITTER)).toBe(true)
		t.expect(CatchLogic.rewind(5)).toBe(CatchLogic.REWIND_MAX)
		t.expect(CatchLogic.rewind(0 / 0)).toBe(CatchLogic.rewind(0))
		t.expect(CatchLogic.rewind(-1)).toBe(CatchLogic.rewind(0))
		t.expect(CatchLogic.rewind(nil)).toBe(CatchLogic.rewind(0))
		-- anywhere along the look-back counts, not only its two ends
		local trail = {}
		for i = 0, 6 do
			CatchLogic.record(trail, 10 + i * 0.1, Vector3.new(if i == 3 then 0 else 20, 0, 0))
		end
		local owner = Vector3.new(-5, 3, 0)
		t.expect(CatchLogic.nearOwner(Vector3.new(20, 0, 0), trail, 10.6, owner, 7, 0.4)).toBe(true)
		t.expect(CatchLogic.nearOwner(Vector3.new(20, 0, 0), trail, 10.6, owner, 7, 0.25)).toBe(false)
	end)

	-- Owner bug 2026-12-04: "small wild pets get inside my net circle but still don't get caught".
	-- The range check took the owner's raw root height (a 7.2-stud jump put them 10 above a pet on
	-- the ground: out, HEIGHT_TOL 6) and looked back a fixed 0.25 s, shorter than the screen's delay
	-- on a real connection. Every chase here is honest: Boots 0 or the zone's gear, walking after
	-- what its screen shows, jumping or bunny-hopping, on a jittery 50-350 ms round trip.
	t.test("CAT-01 rev 41 an honest chaser is in range whenever the visible net covers the pet", function()
		local PetsConfig = require(Shared.Config.Pets) :: any
		local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
		local MoveLogic = require(Shared.Logic.MoveLogic) :: any
		local JUMP, AIR = 7.2, 0.54 -- default jump height and its time in the air
		-- `gear`: the owner's Net level; Speed is gear x boots.perGear (rev 100: 1.6 Speed levels a gear step)
		local function chaseHonest(arch: string, zone: number, gear: number, s: any, seed: number): string?
			local boots = gear * (EconomyData.boots.perGear or 1)
			local walk = EconomyLogic.walkSpeed(boots)
			local R = CatchLogic.netRadius(gear)
			local rate = CatchLogic.fillRate("common", arch, Biomes.list[zone].rules.gear, boots, gear, zone)
			local rng, lagRng = Random.new(seed), Random.new(seed + 7)
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local w = world(Vector3.new(0, 3, -5), Vector3.zero)
			w.speedMult = CatchLogic.zoneSpeed(zone)
			w.maxSpeed = CatchLogic.speedCap(Biomes.list[zone].rules.gear)
			local trail = {}
			CatchLogic.record(trail, 0, Vector3.zero)
			local hist = { { t = 0, pos = Vector3.new(0, 3, -5) } }
			local feet = Vector3.new(0, 0, -5)
			local left = MoveLogic.cap(walk)
			local lastPos, lastT = hist[1].pos, 0
			local ping = if s.rtt then (s.rtt[1] + s.rtt[2]) / 2 else 0
			local down = ping / 2
			local up = 0
			local ring, outFor = 0, 0
			local visFor, realFor = 0, 0
			local clock = 0
			for tick = 1, 120 do
				for _ = 1, 10 do -- the owner's client, 100 Hz
					clock += 0.01
					local shown = CatchLogic.posAt(trail, clock - CatchLogic.VIEW_DELAY - down) :: Vector3
					local to = Vector3.new(shown.X - feet.X, 0, shown.Z - feet.Z)
					local want = to.Magnitude - 0.35 * R
					if want > 0 then
						feet += to.Unit * math.min(want, walk * 0.01)
					end
					local lift = 0
					if s.hopEvery then
						local k = (clock % s.hopEvery) / AIR
						lift = if k < 1 then 4 * JUMP * k * (1 - k) else 0
					end
					table.insert(hist, { t = clock, pos = feet + Vector3.new(0, 3 + lift, 0) })
				end
				local now = tick * 0.1
				if s.rtt then -- one way up, jittered; packets arrive in order
					local rtt = s.rtt[1] + (s.rtt[2] - s.rtt[1]) * lagRng:NextNumber()
					up = math.min(rtt / 2, up + 0.1)
				end
				local seen = hist[1].pos
				for i = #hist, 1, -1 do
					if hist[i].t <= now - up then
						seen = hist[i].pos
						break
					end
				end
				w.owner = seen
				CatchLogic.steer(r, arch, w, 0.1, rng)
				CatchLogic.record(trail, now, r.pos)
				-- R21 on what the server sees: an honest chaser never runs the budget dry
				local move = Vector3.new(seen.X - lastPos.X, 0, seen.Z - lastPos.Z).Magnitude
				left = MoveLogic.spend(left, walk, now - lastT, move)
				lastPos, lastT = seen, now
				if not MoveLogic.ok(left) then
					return `{arch} z{zone} B{boots} {s.name}: movement check failed at {now} s`
				end
				-- Systems/Catch: the ground below the owner is Y 0 here
				local at = CatchLogic.standing(seen, 0)
				local near = CatchLogic.nearOwner(r.pos, trail, now, at, R, CatchLogic.rewind(ping))
				-- the visible net (around the true character) covers the pet as drawn, or the real pet
				local trueRoot = hist[#hist].pos
				local shown = CatchLogic.posAt(trail, now - CatchLogic.VIEW_DELAY - down) :: Vector3
				visFor = if hdist(shown, trueRoot) <= 0.8 * R then visFor + 0.1 else 0
				realFor = if hdist(r.pos, trueRoot) <= 0.8 * R then realFor + 0.1 else 0
				if (visFor > 0.2 + 1e-6 or realFor > 0.2 + 1e-6) and not near then
					return `{arch} z{zone} B{boots} {s.name}: covered but out of range at {now} s`
				end
				-- the ring fills at the rarity's normal rate while in range
				local before = ring
				ring = CatchLogic.stepRing(ring, near, outFor, 0.1, rate, r.vanished)
				outFor = if near then 0 else outFor + 0.1
				if near and not r.vanished and not close(ring, math.min(1, before + rate * 0.1), 1e-9) then
					return `{arch} z{zone} B{boots} {s.name}: ring {before} -> {ring}, rate {rate}`
				end
				if ring >= 1 then
					ring = 0
				end
			end
			return nil
		end
		local scenarios = {
			{ name = "walk" },
			{ name = "jumps", hopEvery = 1.1 },
			{ name = "bunny-hop", hopEvery = AIR + 0.02 },
			{ name = "lag+jumps", hopEvery = 1.1, rtt = { 0.05, 0.35 } },
		}
		local checked: { [string]: boolean } = {}
		for _, class in { "tiny", "small", "medium" } do
			local archetypes = 0
			for _, sp in PetsConfig.list do
				local arch = Archetypes.forSpecies(sp) or "runner"
				if sp.sizeClass == class and not checked[class .. arch] then
					checked[class .. arch] = true
					archetypes += 1
					for _, zone in { 1, 8 } do
						for _, boots in { 0, Biomes.list[zone].rules.gear } do
							for i, s in scenarios do
								t.expect(chaseHonest(arch, zone, boots, s, zone * 100 + i) or "ok").toBe("ok")
							end
						end
					end
				end
			end
			t.expect(archetypes > 0).toBe(true)
		end
	end)

	t.test("CAT-03 runners are faster further out, catchable with the zone's expected gear", function()
		t.expect(CatchLogic.zoneSpeed(1)).toBe(1)
		t.expect(close(CatchLogic.zoneSpeed(2), 1.08)).toBe(true)
		-- rev 116: Polar and the Sanctuary x their chase speed (EconomyData catch.zoneChase)
		t.expect(close(CatchLogic.zoneSpeed(8), 1.56 * CatchLogic.zoneChase(8).speed)).toBe(true)
		for zi = 2, #Biomes.list do
			t.expect(CatchLogic.zoneSpeed(zi) > CatchLogic.zoneSpeed(zi - 1)).toBe(true)
		end
		local boots = EconomyData.boots
		local c = EconomyData.catch
		local pg = boots.perGear or 1
		local lastRing = 0
		for zi, b in Biomes.list do
			-- Speed at the zone's gear (rev 100: gear x perGear levels, 16 + 1 x 1.6 x gear)
			local walk = boots.walkSpeed + boots.speedStep * pg * b.rules.gear
			t.expect(close(CatchLogic.speedCap(b.rules.gear), walk)).toBe(true)
			local fastest = 0
			for _, a in Archetypes.list do
				local top = a.tuning.speed * CatchLogic.zoneSpeed(zi, a.id)
				fastest = math.max(fastest, top)
				-- never faster than the owner the zone expects (tricks are capped too: next test)
				if top > walk then
					error(`{a.id} in zone {zi}: {top} > walk {walk}`)
				end
			end
			-- From Forge onward the player can still catch up, but cutting a turn saves ground.
			if zi >= 5 then
				local runner = Archetypes.byId.runner.tuning.speed * CatchLogic.zoneSpeed(zi, "runner")
				t.expect(runner / walk >= 0.90 and runner / walk <= 0.94).toBe(true)
				t.expect(CatchLogic.zoneSpeed(zi, "jumper") < CatchLogic.zoneSpeed(zi, "runner")).toBe(true)
			end
			if walk > 2.2 * fastest then
				error(`zone {zi}: walk {walk} > 2.2 x fastest pet {fastest}`)
			end
			local gear = b.rules.gear
			local ring = 1 / CatchLogic.fillRate("common", "runner", gear, gear * pg, gear, zi)
			if zi > 1 and ring - lastRing < c.zoneRunUp then
				error(`zone {zi}: matched ring {ring} s grows less than the run-up {c.zoneRunUp} s`)
			end
			lastRing = ring
		end
		t.expect(c.zoneRunUp).toBe(1.1)
		-- one step in zone 8 covers 1.56 x the distance of the same step in zone 1
		local function stepped(mult: number): number
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.speed = CatchLogic.TUNING.heavy.speed * mult
			-- (beyond its charge's burstNear: a step of its run, not of a rev 167 dash over the walk)
			local w = world(Vector3.new(0, 0, -(CatchLogic.TUNING.heavy.burstNear + 1)), Vector3.zero)
			w.speedMult = mult
			CatchLogic.steer(r, "heavy", w, 0.1, Random.new(1))
			return hdist(r.pos, Vector3.zero)
		end
		t.expect(close(stepped(1.56) / stepped(1), 1.56, 0.02)).toBe(true)
	end)

	-- rev 116 (owner 2026-12-06 for Polar and the Sanctuary: "Швидші пети в удвічі більшому колі погоні",
	-- faster pets in a chase circle twice as big; docs/notes/RUNNER-LOOPS.md)
	t.test("CAT-03 flight and stun species keep their movement when the action is disabled", function()
		for zi in Biomes.list do
			local step = 1 + EconomyData.catch.zoneSpeedStep * (zi - 1)
			local expected = step * (if zi >= 7 then 1.2 else 1)
			t.expect(close(CatchLogic.zoneSpeed(zi, "runner", "stun"), expected)).toBe(true)
			t.expect(close(CatchLogic.zoneSpeed(zi, "flyer", "flight"), expected)).toBe(true)
			t.expect(CatchLogic.zoneSpeed(zi, "runner", "slide")).toBe(CatchLogic.zoneSpeed(zi, "runner"))
		end
		local function first(arch: string, speciesTwist: string?, active: string?): any
			local w = world(-Vector3.zAxis * 7, Vector3.zero)
			w.speciesTwist, w.twist = speciesTwist, active
			w.speedMult = CatchLogic.zoneSpeed(8, arch, speciesTwist)
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.cooldown, r.twistCd, r.age, r.speed = 0, 100, 3, 14
			CatchLogic.steer(r, arch, w, 0.1, Random.new(42))
			return r
		end
		for _, arch in { "runner", "heavy", "flyer" } do
			local action = if arch == "flyer" then "flight" else "stun"
			local on = first(arch, action, action)
			local off = first(arch, action, nil)
			local ordinary = first(arch, nil, nil)
			t.expect(off.speed).toBe(on.speed)
			t.expect(off.started).toBe(on.started)
			if arch == "flyer" then
				t.expect(off.act == nil).toBe(true)
				t.expect(ordinary.started).toBe("zig")
			else
				t.expect(off.trick).toBe(on.trick)
				t.expect(off.trick).toBe(if arch == "runner" then 0.8 else 1.2)
				t.expect(ordinary.trick).toBe(Archetypes.byId[arch].tuning.burstFor)
			end
		end
	end)

	t.test("CAT-03 gradual chase speed ramp, larger chase space only in zones 7-8", function()
		for zi, b in Biomes.list do
			local zc = CatchLogic.zoneChase(zi)
			local step = 1 + EconomyData.catch.zoneSpeedStep * (zi - 1)
			if zi <= 2 then
				t.expect(zc.speed).toBe(1)
			else
				t.expect(zc.speed > CatchLogic.zoneChase(zi - 1).speed).toBe(true)
			end
			t.expect(zc.space).toBe(if zi <= 6 then 1 else 2.4)
			t.expect(close(CatchLogic.zoneSpeed(zi), step * zc.speed)).toBe(true)
			t.expect(CatchLogic.chaseSpace(zi)).toBe(zc.space)
			-- the leash in the zone's real walkable rectangle: a block on its middle line keeps the whole
			-- circle (Polar and the Sanctuary: 240 x 440, 228 x 428 inside ZONE_MARGIN, leash 108)
			local centre, half = CatchLogic.bounds(b.origin, b.origin, b.size)
			local w = world(b.origin, b.origin, nil, half)
			w.boundsCentre = centre
			w.space = zc.space
			local leash = CatchLogic.leash(w)
			t.expect(close(leash, CatchLogic.LEASH * zc.space)).toBe(true)
			t.expect(leash <= math.min(half.X, half.Y) + 1e-6).toBe(true)
		end
		-- a zone narrower than the scaled leash clamps it to its half width; never under LEASH
		local narrow = world(Vector3.zero, Vector3.zero, nil, Vector2.new(60, 200))
		narrow.space = 2.4
		t.expect(CatchLogic.leash(narrow)).toBe(60)
		narrow.boundsHalf = Vector2.new(30, 200)
		t.expect(CatchLogic.leash(narrow)).toBe(CatchLogic.LEASH)
		narrow.space = nil
		t.expect(CatchLogic.leash(narrow)).toBe(CatchLogic.LEASH)
		-- the alarm distances scale too: full speed within NEAR x space, cruising past FAR x space
		t.expect(CatchLogic.urgency(CatchLogic.NEAR * 2.4, 2.4)).toBe(1)
		t.expect(CatchLogic.urgency(CatchLogic.FAR * 2.4, 2.4)).toBe(0)
		t.expect(CatchLogic.urgency(CatchLogic.FAR * 2.4, nil)).toBe(0)
		-- a runner pushed by its owner in Polar's space runs past the old 45 studs, never past its leash
		-- or out of the zone
		local polar = Biomes.byId.polar
		local centre, half = CatchLogic.bounds(polar.origin, polar.origin, polar.size)
		local home = polar.origin
		local r = CatchLogic.newRunner(home, Vector3.new(1, 0, 0))
		local w = world(home - Vector3.new(6, 0, 0), home, nil, half)
		w.boundsCentre = centre
		w.space = CatchLogic.chaseSpace(polar.index)
		w.speedMult = CatchLogic.zoneSpeed(polar.index)
		w.maxSpeed = CatchLogic.speedCap(polar.rules.gear)
		local rng = Random.new(116)
		local farthest = 0
		for _ = 1, 150 do
			CatchLogic.steer(r, "runner", w, 0.1, rng)
			local d = hdist(r.pos, home)
			farthest = math.max(farthest, d)
			t.expect(d <= CatchLogic.leash(w) + 1e-3).toBe(true)
			t.expect(math.abs(r.pos.X - centre.X) <= half.X + 1e-3).toBe(true)
			t.expect(math.abs(r.pos.Z - centre.Z) <= half.Y + 1e-3).toBe(true)
			local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
			if to.Magnitude > 1e-3 then
				w.owner += to.Unit * math.min(2.5, to.Magnitude)
			end
		end
		t.expect(farthest > CatchLogic.LEASH + 10).toBe(true)
		-- re-freeze distances x the space: an owner 100 studs off for 5 s keeps a Polar pet (far is 144)
		-- and loses a zone 1-6 pet (far is 60)
		t.expect(CatchLogic.refreezeDist(2.4)).toBe(CatchLogic.REFREEZE_DIST * 2.4)
		t.expect(CatchLogic.chaseDist(2.4)).toBe(CatchLogic.CHASE_DIST * 2.4)
		t.expect(CatchLogic.refreezeDist(nil)).toBe(CatchLogic.REFREEZE_DIST)
		t.expect(CatchLogic.chaseDist(nil)).toBe(CatchLogic.CHASE_DIST)
		local big = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local small = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local bigWhy, smallWhy = nil, nil
		for _ = 1, 50 do
			bigWhy = bigWhy or CatchLogic.refreezeStep(big, true, false, false, 100, 0.1, 2.4)
			smallWhy = smallWhy or CatchLogic.refreezeStep(small, true, false, false, 100, 0.1)
		end
		t.expect(bigWhy).toBe(nil)
		t.expect(smallWhy).toBe("far")
		-- and an owner within 60 studs of a Polar pet is still chasing: the 20 s give-up clock waits
		local chasing = { outFor = 0, giveUpFor = 0, farFor = 0 }
		local why = nil
		for _ = 1, 300 do
			why = why or CatchLogic.refreezeStep(chasing, true, false, false, 55, 0.1, 2.4)
		end
		t.expect(why).toBe(nil)
		t.expect(chasing.giveUpFor).toBe(0)
	end)

	-- rev 40 (Codex audit 2.4): Birch's Runner sprinted at 15 x 1.35 = 20.25 studs/s against the 16 the zone
	-- expects, so bursts, jukes and bounds stopped at the zone's walk. Rev 167 (owner 2026-12-10: the
	-- escapes are not felt in a chase): a dash (a sprint, a charge, a cut, a vault) runs over the walk by
	-- at most TRICK_OVER while it lasts; everything else still stops at the walk.
	t.test("CAT-03 rev 167 dashes run at most TRICK_OVER over the zone's walk; nothing else beats the walk", function()
		local boots = EconomyData.boots
		local dashing = { burst = true, cut = true, vault = true }
		t.expect(CatchLogic.TRICK_OVER).toBe(8)
		for zi, b in Biomes.list do
			local cap = CatchLogic.speedCap(b.rules.gear)
			for _, a in Archetypes.list do
				-- an owner closing in at the zone's walk speed, right behind it (sprints, jukes, hops)
				local home = Vector3.zero
				local r = CatchLogic.newRunner(home, Vector3.new(0, 0, 1))
				local w = world(Vector3.new(0, 0, -6), home)
				w.speedMult = CatchLogic.zoneSpeed(zi)
				w.maxSpeed = cap
				local rng = Random.new(zi * 10 + #a.id)
				local fastest, fastestMove, fastestWalk = 0, 0, 0
				for _ = 1, 120 do
					local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
					if to.Magnitude > 1e-3 then
						w.owner += to.Unit * math.min(cap * 0.1, to.Magnitude)
					end
					local before = r.pos
					CatchLogic.steer(r, a.id, w, 0.1, rng)
					fastest = math.max(fastest, r.speed)
					if not r.blinked then
						fastestMove = math.max(fastestMove, hdist(r.pos, before) / 0.1)
					end
					if not dashing[(CatchLogic.state(r))] then
						fastestWalk = math.max(fastestWalk, r.speed)
					end
				end
				-- (positions are float32 Vector3s: a step can read a few millionths of a stud long)
				local over = cap + CatchLogic.TRICK_OVER
				if fastest > over + 1e-6 or fastestMove > over + 1e-3 or fastestWalk > cap + 1e-6 then
					error(`{a.id} in zone {zi}: {fastest} / moved {fastestMove} / walk {fastestWalk}, cap {cap}`)
				end
				-- the Runner's sprint and the Heavy's charge run their burstOver over the walk (no ownerWalk:
				-- the zone's walk; EscapeFelt.spec checks an owner behind on gear)
				local tune = CatchLogic.TUNING[a.id]
				if tune.burstOver and fastest < cap + tune.burstOver - 0.5 then
					error(`{a.id} in zone {zi}: its dash reached only {fastest} (cap {cap})`)
				end
			end
		end
		-- without a ceiling (World.maxSpeed nil) nothing is clamped: the cap comes from Systems/Catch
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local w = world(Vector3.new(0, 0, -6), Vector3.zero)
		local fastest = 0
		for _ = 1, 10 do
			CatchLogic.steer(r, "runner", w, 0.1, Random.new(2))
			fastest = math.max(fastest, r.speed)
		end
		t.expect(fastest > boots.walkSpeed).toBe(true)
	end)
	-- A floor of flat rectangles { x0, x1, z0, z1, h } over a zone floor at 0 (CatchLogic.Floor):
	-- the highest surface at or below fromY.
	local function rectFloor(rects: { { number } })
		return function(x: number, z: number, fromY: number): number?
			local best: number? = if fromY >= 0 then 0 else nil
			for _, q in rects do
				if x >= q[1] and x <= q[2] and z >= q[3] and z <= q[4] and q[5] <= fromY then
					best = math.max(best or -math.huge, q[5])
				end
			end
			return best
		end
	end

	t.test("CAT-03 rev 27: it stands only on ground a player can walk, never on ledges or prop tops", function()
		local rects = {
			{ -15, 15, 8, 14, 4 }, -- a rock / prop top 4 studs up across its line
			{ 12, 40, -30, 40, 1.5 }, -- a low step it may walk onto (1.5 <= CLIMB)
			{ 20, 30, 0, 20, 3.2 }, -- on the step, a block 1.7 higher: 3.2 above the zone floor
			{ -40, -20, -30, 40, 2.6 }, -- a terrace too high to step onto
		}
		local floor = rectFloor(rects)
		local worst, slow, ticks = -math.huge, 0, 0
		for _, a in Archetypes.list do
			for seed = 1, 3 do
				local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
				local w = world(Vector3.new(0, 0, -8), Vector3.zero, nil, Vector2.new(40, 40))
				w.floor, w.floorY = floor, 0
				local rng = Random.new(seed)
				for i = 1, 200 do
					local before = r.pos
					CatchLogic.steer(r, a.id, w, 0.1, rng)
					worst = math.max(worst, r.pos.Y)
					local drawn = CatchLogic.drawnHeight(a.id, r)
					if drawn > CatchLogic.DRAWN_MAX + 1e-6 then
						error(`{a.id} drawn {drawn} studs up`)
					end
					-- standing height is a real floor surface under it
					local under = floor(r.pos.X, r.pos.Z, r.pos.Y + 1e-6)
					if under == nil or math.abs(under - r.pos.Y) > 1e-6 then
						error(`{a.id} at height {r.pos.Y} over floor {under}`)
					end
					if i > 5 and not r.vanished and not r.blinked then
						ticks += 1
						if hdist(r.pos, before) / 0.1 < 0.3 * a.tuning.speed then
							slow += 1
						end
					end
					local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
					if to.Magnitude > 1 then
						w.owner += to.Unit * math.min(1.6, to.Magnitude - 1)
					end
				end
			end
		end
		if worst > CatchLogic.CLIMB + 1e-6 then
			error(`stood {worst} studs above the zone floor`)
		end
		-- it goes round the ledges, it does not stall against them
		if slow / ticks > 0.03 then
			error(`{slow} of {ticks} ticks under 30 % speed`)
		end
		-- a ledge right across its line with the owner pushing from behind: it runs along the ledge
		local wall = rectFloor({ { -60, 60, 6, 12, 4 } })
		for _, a in Archetypes.list do
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.speed = a.tuning.speed
			local w = world(Vector3.new(0, 0, -6), Vector3.zero)
			w.floor, w.floorY = wall, 0
			local rng = Random.new(2)
			local stalled = 0
			for _ = 1, 40 do
				local before = r.pos
				CatchLogic.steer(r, a.id, w, 0.1, rng)
				if not r.vanished and not r.blinked and hdist(r.pos, before) / 0.1 < 0.3 * a.tuning.speed then
					stalled += 1
				end
				t.expect(r.pos.Y).toBe(0)
				w.owner += Vector3.new(0, 0, math.min(1.6, math.max(0, r.pos.Z - 2 - w.owner.Z)))
			end
			if stalled > 2 then
				error(`{a.id}: {stalled} of 40 ticks stalled at the ledge`)
			end
		end
	end)

	t.test("CAT-03 rev 27: the Flyer flutters low; ground birds are not Flyers", function()
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		local w = world(Vector3.new(0, 0, -8), Vector3.zero)
		local rng = Random.new(6)
		local lo, hi = math.huge, -math.huge
		for _ = 1, 60 do
			CatchLogic.steer(r, "flyer", w, 0.1, rng)
			local h = CatchLogic.drawnHeight("flyer", r)
			lo, hi = math.min(lo, h), math.max(hi, h)
			t.expect(r.pos.Y).toBe(0) -- it stands on the ground; the flutter is drawn
		end
		t.expect(lo >= 1).toBe(true)
		t.expect(hi <= 1.6).toBe(true)
		t.expect(hi - lo > 0.2).toBe(true) -- a visible bob
		local Pets = require(Shared.Config.Pets) :: any
		t.expect(Archetypes.forSpecies(Pets.byId.reedling)).toBe("runner")
		t.expect(Archetypes.forSpecies(Pets.byId.cinder_chick)).toBe("jumper")
		for _, id in { "hootlet", "pine_bat", "moon_owl", "solar_phoenix", "ice_wyvern", "cloud_crane", "seraph_owl" } do
			t.expect(Archetypes.forSpecies(Pets.byId[id])).toBe("flyer")
		end
	end)
	t.test("CAT-01 rev 27: a pet that gets away re-freezes on the walkable floor where it stands", function()
		-- walkable floor: zone floor 0, a terrace 3 studs up to the east (higher than CLIMB)
		local floor = rectFloor({ { 6, 60, -60, 60, 3 } })
		local everywhere = function(_p: Vector3): boolean
			return true
		end
		-- free: on the floor under it, even when drawn in a hop or reported up on a prop (Y 4)
		for _, y in { 0, 0.8, 4 } do
			local at = Vector3.new(-3, y, 2)
			local spot = CatchLogic.refreezeSpot(at, floor, everywhere)
			t.expect(spot.X).toBe(-3)
			t.expect(spot.Z).toBe(2)
			t.expect(spot.Y).toBe(0)
		end
		-- taken (another block or a prop within 5 studs): moved aside onto free floor within CLIMB
		local takenNear = function(p: Vector3): boolean
			return hdist(p, Vector3.new(-3, 0, 2)) > 5
		end
		local aside = CatchLogic.refreezeSpot(Vector3.new(-3, 0, 2), floor, takenNear)
		t.expect(hdist(aside, Vector3.new(-3, 0, 2)) >= 6).toBe(true)
		t.expect(aside.Y).toBe(0) -- never up on the terrace
		t.expect(aside.X < 6).toBe(true)
		-- nothing free nearby (Codex audit 2026-12-04 #3): never the unchecked spot it stood on; the
		-- same search round a fallback (its last supported spot, the release spot), else nil (the
		-- server keeps the prize and searches again later)
		local none = function(_p: Vector3): boolean
			return false
		end
		t.expect(CatchLogic.refreezeSpot(Vector3.new(-3, 1, 2), floor, none)).toBe(nil)
		local home = Vector3.new(-40, 0, -40)
		local onlyHome = function(p: Vector3): boolean
			return hdist(p, home) < 14
		end
		local back = CatchLogic.refreezeSpot(Vector3.new(-3, 1, 2), floor, onlyHome, { Vector3.new(-3, 0, 2), home })
		t.expect(back ~= nil and hdist(back, home) < 14 and back.Y == 0).toBe(true)
		t.expect(CatchLogic.FREEZE > 0.2 and CatchLogic.FREEZE < 0.8).toBe(true)
	end)

	t.test("audit 2026-12-04 #4: no floor is blocked: it never runs or re-freezes over nothing", function()
		-- walkable floor only on a 40 x 40 square round home (a ledge's edge all round); the owner
		-- pushes the runner towards the east edge
		local function islandFloor(x: number, z: number, fromY: number): number?
			if math.abs(x) <= 20 and math.abs(z) <= 20 and fromY >= 0 then
				return 0
			end
			return nil
		end
		for _, a in Archetypes.list do
			for seed = 1, 2 do
				local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(1, 0, 0))
				local w = world(Vector3.new(-6, 0, 0), Vector3.zero, nil, Vector2.new(80, 80))
				w.floor, w.floorY = islandFloor, 0
				local rng = Random.new(seed)
				for _ = 1, 150 do
					CatchLogic.steer(r, a.id, w, 0.1, rng)
					local mid = r.act ~= nil and (r.act.kind == "vault" or r.act.kind == "dig")
					if not mid and islandFloor(r.pos.X, r.pos.Z, r.pos.Y + 1) == nil then
						error(`{a.id} stands at {r.pos} with no floor under it`)
					end
					if islandFloor(r.supported.X, r.supported.Z, r.supported.Y + 1) == nil then
						error(`{a.id} last supported spot {r.supported} has no floor`)
					end
					local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
					if to.Magnitude > 1 then
						w.owner += to.Unit * math.min(1.6, to.Magnitude - 1)
					end
				end
			end
		end
		-- a re-freeze from over the edge stands on floor (the ring round it), never at the edge's Y
		local spot = CatchLogic.refreezeSpot(Vector3.new(24, 0, 0), islandFloor, function(_p: Vector3): boolean
			return true
		end)
		t.expect(spot ~= nil and islandFloor(spot.X, spot.Z, 1) == 0).toBe(true)
		-- no floor anywhere near and no fallback: no spot at all
		local nowhere = function(_x: number, _z: number, _fromY: number): number?
			return nil
		end
		t.expect(CatchLogic.refreezeSpot(Vector3.new(0, 0, 0), nowhere, function(_p: Vector3): boolean
			return true
		end)).toBe(nil)
	end)

	t.test("audit 2026-12-04 #3: the re-frozen block faces its owner; its thaw stands sit off each face", function()
		local pos, owner = Vector3.new(10, 0, 4), Vector3.new(10, 3, 30)
		local cf = CatchLogic.refreezeFrame(pos, owner)
		t.expect((cf.Position - pos).Magnitude < 1e-6).toBe(true)
		t.expect(cf.LookVector:Dot(Vector3.new(0, 0, 1)) > 0.999).toBe(true) -- level, towards the owner
		local size = Vector3.new(7, 5, 4) -- X across the front face, Z its depth
		local stands = CatchLogic.thawStands(cf, size)
		t.expect(#stands).toBe(4)
		-- front (towards the owner), right, back, left: half the block plus THAW_STAND off its centre
		local want = {
			pos + cf.LookVector * (size.Z / 2 + CatchLogic.THAW_STAND),
			pos + cf.RightVector * (size.X / 2 + CatchLogic.THAW_STAND),
			pos - cf.LookVector * (size.Z / 2 + CatchLogic.THAW_STAND),
			pos - cf.RightVector * (size.X / 2 + CatchLogic.THAW_STAND),
		}
		for i = 1, 4 do
			t.expect((stands[i] - want[i]).Magnitude < 1e-5).toBe(true)
			t.expect(math.abs(stands[i].Y - pos.Y) < 1e-6).toBe(true)
		end
		-- straight above the spot: no facing, still a level frame
		local up = CatchLogic.refreezeFrame(pos, pos + Vector3.new(0, 5, 0))
		t.expect(math.abs(up.LookVector.Y) < 1e-6).toBe(true)
	end)
	-- Codex audit 2026-12-05 C3: Systems/Catch sends the search miss and the late recheck miss (the spot
	-- taken while the ice grew) through CatchLogic.refreezeMissed. A spot found every time and taken at
	-- every recheck parks on the REFREEZE_PARK_AFTER-th recheck, exactly as REFREEZE_PARK_AFTER search
	-- misses do and as any mix of the two; before, the recheck miss never parked and the runner ran on.
	t.test("audit C3 a late recheck miss counts like a search miss: the fourth parks the prize", function()
		local limit = CatchLogic.REFREEZE_PARK_AFTER
		t.expect(limit).toBe(4)
		-- the lifecycle Systems/Catch runs: wait for retryAt, search (found here), the ice grows FREEZE s,
		-- the recheck misses
		local function lateMisses(searchMisses: { [number]: boolean }): (number, number)
			local c = { fails = 0, retryAt = 0 }
			local now = 0
			for attempt = 1, 20 do
				now = math.max(now + CatchLogic.TICK, c.retryAt)
				if not searchMisses[attempt] then
					now += CatchLogic.FREEZE -- the search found a spot; the recheck comes FREEZE s later
				end
				local park = CatchLogic.refreezeMissed(c, now)
				t.expect(c.retryAt).toBe(now + CatchLogic.REFREEZE_RETRY)
				if park then
					return attempt, c.fails
				end
			end
			return -1, c.fails
		end
		local attempt, fails = lateMisses({})
		t.expect(`late: parked at attempt {attempt}, fails {fails}`)
			.toBe(`late: parked at attempt {limit}, fails {limit}`)
		attempt, fails = lateMisses({ true, true, true, true })
		t.expect(`search: parked at attempt {attempt}, fails {fails}`)
			.toBe(`search: parked at attempt {limit}, fails {limit}`)
		attempt, fails = lateMisses({ [2] = true, [3] = true })
		t.expect(`mixed: parked at attempt {attempt}, fails {fails}`)
			.toBe(`mixed: parked at attempt {limit}, fails {limit}`)
		-- below the limit a miss never parks
		local c = { fails = 0, retryAt = 0 }
		for k = 1, limit - 1 do
			t.expect(`miss {k} parks {CatchLogic.refreezeMissed(c, 0)}`).toBe(`miss {k} parks false`)
		end
	end)

	-- Codex audit 2026-12-05 C7: parked prizes search inside the chase tick. However many come due in the
	-- same tick, at most PARKED_BUDGET search per tick, the longest-waiting first; every prize is searched
	-- again and again (none starves) and every one stands once its search finds a spot (none is lost).
	t.test("audit C7 parked retries: at most the budget searches per tick, every prize retried", function()
		local budget = CatchLogic.PARKED_BUDGET
		t.expect(budget).toBe(2)
		local function simulate(n: number, seconds: number, standsAfter: number?)
			local list: { any } = {}
			for i = 1, n do
				-- all parked in the same tick: all due together
				table.insert(list, { id = i, retryAt = CatchLogic.PARK_RETRY, tries = 0 })
			end
			local searches: { [number]: { number } } = {}
			local most, stood = 0, 0
			for k = 1, math.floor(seconds / CatchLogic.TICK + 0.5) do
				local now = k * CatchLogic.TICK
				local picked = {}
				for _, i in CatchLogic.parkedDue(list, now, budget) do
					table.insert(picked, list[i])
				end
				most = math.max(most, #picked)
				for _, p in picked do
					CatchLogic.parkedNext(p, now)
					searches[p.id] = searches[p.id] or {}
					table.insert(searches[p.id], now)
					if standsAfter and now >= standsAfter then
						table.remove(list, table.find(list, p) :: number)
						stood += 1
					end
				end
			end
			return searches, most, stood, #list
		end
		-- 7 due in one tick: 2, 2, 2, 1 over the next four ticks, all of them
		local searches, most = simulate(7, 2.4, nil)
		t.expect(`most {most}`).toBe(`most {budget}`)
		for i = 1, 7 do
			local first = searches[i] and searches[i][1]
			local tick = first and math.floor((first - CatchLogic.PARK_RETRY) / CatchLogic.TICK + 0.5)
			t.expect(`prize {i} first search tick {tick}`).toBe(`prize {i} first search tick {(i - 1) // budget}`)
		end
		-- a crowd larger than the budget can serve at once, for a minute: never more than the budget in a tick,
		-- every prize searched again within its backoff plus the queue ahead of it
		local n = 60
		searches, most = simulate(n, 60, nil)
		t.expect(`most {most}`).toBe(`most {budget}`)
		local queue = math.ceil(n / budget) * CatchLogic.TICK
		local worst = 0
		for i = 1, n do
			local s = searches[i]
			t.expect(`prize {i} searched {s ~= nil and #s >= 5}`).toBe(`prize {i} searched true`)
			for j = 2, #s do
				worst = math.max(worst, s[j] - s[j - 1])
			end
		end
		t.expect(`worst wait {worst <= CatchLogic.PARK_RETRY_MAX + queue + 1e-6}`).toBe("worst wait true")
		-- a spot frees up: every parked prize stands, none left behind
		local _, _, stood, left = simulate(n, 60, 20)
		t.expect(`stood {stood} left {left}`).toBe(`stood {n} left 0`)
		-- one prize alone backs off 2, 4, 8, then stays at PARK_RETRY_MAX
		local alone = simulate(1, 40, nil)[1]
		local gaps = {}
		for j = 2, math.min(#alone, 5) do
			table.insert(gaps, string.format("%.1f", alone[j] - alone[j - 1]))
		end
		t.expect(table.concat(gaps, " ")).toBe("2.0 4.0 8.0 8.0")
	end)

	t.test("CAT-01 rev 27: the re-frozen block's countdown (rev 45: no off-screen arrow)", function()
		local MarkerLogic = require(Shared.Logic.MarkerLogic) :: any
		t.expect(MarkerLogic.countdown(90)).toBe("1:30")
		t.expect(MarkerLogic.countdown(83.4)).toBe("1:24")
		t.expect(MarkerLogic.countdown(0.2)).toBe("0:01")
		t.expect(MarkerLogic.countdown(-5)).toBe("0:00")
		-- no arrow to a block (nor to the live runner: Escape.spec reads the live controller)
		t.expect(MarkerLogic.blockArrow).toBe(nil)
	end)
end
