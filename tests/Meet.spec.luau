--!strict
-- EXP-01 Living Field S4 P3 Calm meeting (Logic/MeetLogic, Systems/ExpMeet; Sandbox exp-living-field PLAN.md
-- S4). Pure: an open field (no probe, flat floor) and scripted owners, the server's order of a tick (the pet
-- steps from the owner read last tick, then the ring tick reads the owner and fills). Runs offline
-- (`lune run tools/sim/run_specs.luau Meet.spec`) and in Studio. The chase on obstacle fields and every zone is
-- tools/sim/catch_sim.luau --meet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local MeetLogic = require(Shared.Logic.MeetLogic) :: any
local LivingField = require(Shared.Config.LivingField) :: any
local Experiments = require(Server:WaitForChild("Systems"):WaitForChild("Experiments")) :: any
local ExpMeet = require(Server:WaitForChild("Systems"):WaitForChild("ExpMeet")) :: any

local FLAG = LivingField.FLAG
local DT = CatchLogic.TICK
local WALK = CatchLogic.speedCap(0) -- 16: an owner geared for Birch
local ARCHS = { "runner", "heavy", "flyer", "jumper", "phantom", "trickster" }
-- s: a calm owner (standing where they thawed it, or walking up and stopping outside its startle range) meets a
-- Common pet of every temperament in Birch with Net 0 and no help within this
local BOUND = 30

local function check(ok: boolean, msg: string)
	if not ok then
		error(msg, 2)
	end
end

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function median(list: { number }): number
	local s = table.clone(list)
	table.sort(s)
	local m = (#s + 1) / 2
	return (s[math.floor(m)] + s[math.ceil(m)]) / 2
end

-- One meeting in Birch (zone 1, Net 0, Common unless given): `bot(o)` moves the owner each tick (o.pos, o.up,
-- o.t, o.pet). Returns what happened.
local function meeting(arch: string, bot: (any) -> (), opts: any?): any
	local o = opts or {}
	local seed = o.seed or 1
	local home = Vector3.zero
	local owner = o.from or Vector3.new(6, 0, 0)
	local radius = CatchLogic.netRadius(0)
	local rate = CatchLogic.fillRate(o.rarity or "common", arch, 0, 0, 0, 1)
	local w: any = {
		owner = owner,
		others = {},
		home = home,
		boundsCentre = home,
		boundsHalf = Vector2.new(114, 214),
		speedMult = CatchLogic.zoneSpeed(1, arch),
		maxSpeed = WALK,
		ownerWalk = WALK,
		space = 1,
		reach = radius,
	}
	local r = CatchLogic.newRunner(home, home - owner)
	local m = MeetLogic.new(arch, o.body or 0)
	local help = MeetLogic.help(o.followers or 0, o.steady or 0)
	local rng = Random.new(seed)
	local trail = {}
	CatchLogic.record(trail, 0, home)
	local ring, t = 0, 0
	local res: any = {
		met = false,
		t = math.huge,
		rings = {},
		states = {},
		far = 0,
		maxDist = 0,
		hopMax = 0,
		bearing = 0,
		playing = false,
	}
	local state = { pos = owner, up = false, t = 0, pet = home }
	local lastBearing: number? = nil
	while t < (o.limit or 60) do
		t += DT
		state.t, state.pet = t, r.pos
		bot(state)
		w.owner = state.pos
		m.help = help
		MeetLogic.step(m, r, w, DT, rng)
		CatchLogic.record(trail, t, r.pos, r.blinked)
		-- the ring tick: the owner's validated position, then the fill
		MeetLogic.sense(m, state.pos, r.pos, state.up, t)
		local near = CatchLogic.nearOwner(r.pos, trail, t, state.pos, radius, CatchLogic.REWIND)
		ring = MeetLogic.fill(ring, near and MeetLogic.accepts(m), DT, rate, r.vanished)
		table.insert(res.rings, ring)
		res.states[MeetLogic.state(m, r)] = true
		local d = hdist(r.pos, state.pos)
		res.maxDist = math.max(res.maxDist, d)
		res.far = math.max(res.far, hdist(r.pos, home))
		res.hopMax = math.max(res.hopMax, r.hop)
		res.playing = res.playing or m.playing
		local b = math.atan2(r.pos.X - state.pos.X, r.pos.Z - state.pos.Z)
		if lastBearing and d > 1 then
			local db = (b - lastBearing + math.pi) % (2 * math.pi) - math.pi
			res.bearing += db
		end
		lastBearing = b
		if ring >= 1 then
			res.met, res.t = true, t
			break
		end
	end
	res.m, res.r, res.ring, res.owner = m, r, ring, state.pos
	return res
end

-- Owners. still: stands where they thawed it. approach: walks up at the walk and stops outside its startle range
-- (STOP studs), walks again past RESUME. rush: always walks straight at it. jumpy: stands, jumps every 3 s.
local function still(_o: any) end
local function walkTo(o: any, target: Vector3, speed: number)
	local d = target - o.pos
	local m = Vector2.new(d.X, d.Z).Magnitude
	if m > 1e-3 then
		local step = math.min(m, speed * DT)
		o.pos += Vector3.new(d.X, 0, d.Z) / m * step
	end
end
local function approach(stopAt: number, resume: number): (any) -> ()
	return function(o: any)
		local d = hdist(o.pos, o.pet)
		if o.walking == nil then
			o.walking = d > stopAt
		end
		if o.walking and d <= stopAt then
			o.walking = false
		elseif not o.walking and d > resume then
			o.walking = true
		end
		if o.walking then
			walkTo(o, o.pet, WALK)
		end
	end
end
local function rush(o: any)
	if hdist(o.pos, o.pet) > 1.5 then
		walkTo(o, o.pet, WALK)
	end
end
local function jumpy(o: any)
	o.up = (o.t % 3) < 0.6
end

return function(t: any)
	t.test("EXP-01 S4 flag off: no meeting is wired, and the chase's steering is untouched", function()
		local s = Experiments.new(true)
		local holds, releases = 0, 0
		local function use(): () -> ()
			holds += 1
			return function()
				releases += 1
			end
		end
		local stop = ExpMeet.wire(use, s)
		t.expect(holds).toBe(0) -- flag off: every release chases as before
		Experiments.set(FLAG, true, s)
		t.expect(holds).toBe(1)
		Experiments.set(FLAG, false, s)
		t.expect(releases).toBe(1)
		stop()
		Experiments.set(FLAG, true, s)
		t.expect(holds).toBe(1)
		-- a live server never turns the flag on: never wired
		local live = Experiments.new(false)
		ExpMeet.wire(use, live)
		Experiments.set(FLAG, true, live)
		t.expect(holds).toBe(1)

		-- the same chase, seed for seed, before and after meetings ran (no shared state, tuning untouched)
		local function tuningCopy(): any
			local out = {}
			for id, tu in CatchLogic.TUNING do
				out[id] = table.clone(tu)
			end
			return out
		end
		local function chase(): { number }
			local w: any = {
				owner = Vector3.new(8, 0, 0),
				others = {},
				home = Vector3.zero,
				boundsCentre = Vector3.zero,
				boundsHalf = Vector2.new(114, 214),
				speedMult = 1,
				maxSpeed = WALK,
				ownerWalk = WALK,
			}
			local out = {}
			for _, arch in ARCHS do
				local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(-1, 0, 0))
				local rng = Random.new(5)
				for i = 1, 120 do
					w.owner = Vector3.new(8 - 0.1 * i, 0, 0.05 * i)
					CatchLogic.steer(r, arch, w, DT, rng)
				end
				table.insert(out, r.pos.X)
				table.insert(out, r.pos.Z)
			end
			return out
		end
		local before, tuning = chase(), tuningCopy()
		for _, arch in ARCHS do
			meeting(arch, rush, { limit = 6 })
			meeting(arch, still, { limit = 6 })
		end
		t.expect(chase()).toEqual(before)
		t.expect(tuningCopy()).toEqual(tuning)
	end)

	t.test("EXP-01 S4 the ring fills only for a calm owner in the net, and never drains", function()
		check(
			math.abs(MeetLogic.fill(0.5, true, 0.1, 1 / 3) - (0.5 + 0.1 / 3 * LivingField.Meet.FILL)) < 1e-9,
			"fill rate"
		)
		t.expect(MeetLogic.fill(0.5, false, 0.1, 1 / 3)).toBe(0.5)
		t.expect(MeetLogic.fill(0.5, true, 0.1, 1 / 3, true)).toBe(0.5) -- out of sight: paused
		t.expect(MeetLogic.fill(0.5, true, 0.1, 0 / 0)).toBe(0.5)
		t.expect(MeetLogic.fill(0.5, true, 0.1, math.huge)).toBe(0.5)
		t.expect(MeetLogic.fill(0.5, true, -1, 1)).toBe(0.5)
		t.expect(MeetLogic.fill(0.99, true, 1, 5)).toBe(1)
		-- any sequence: never down, never over 1
		local rng = Random.new(3)
		local ring = 0
		for _ = 1, 2000 do
			local nxt = MeetLogic.fill(
				ring,
				rng:NextNumber() < 0.5,
				rng:NextNumber(0, 0.2),
				rng:NextNumber(0, 2),
				rng:NextNumber() < 0.2
			)
			check(nxt >= ring and nxt <= 1, `ring went from {ring} to {nxt}`)
			ring = nxt
		end
		-- a still owner fills it to the meeting; a rushing one never gets it far
		for _, arch in ARCHS do
			local res = meeting(arch, still)
			check(res.met, `{arch}: a still owner never met it`)
			for i = 2, #res.rings do
				check(res.rings[i] >= res.rings[i - 1], `{arch}: the ring drained`)
			end
		end
		for _, arch in { "runner", "heavy", "flyer", "jumper", "phantom" } do
			local res = meeting(arch, rush, { limit = 15 })
			check(not res.met and res.ring < 0.2, `{arch}: a rushing owner filled the ring to {res.ring}`)
		end
		-- validation: no validated position, no fill
		local m = MeetLogic.new("runner")
		MeetLogic.sense(m, nil, Vector3.zero, false, 1)
		t.expect(MeetLogic.accepts(m)).toBe(false)
	end)

	t.test("EXP-01 S4 rushing or jumping close startles it; a still owner never does", function()
		-- the rule
		local m = MeetLogic.new("runner")
		MeetLogic.sense(m, Vector3.new(8, 0, 0), Vector3.zero, false, 0)
		t.expect(MeetLogic.startles(m, 8)).toBe(false) -- standing
		m.closing = 10
		t.expect(MeetLogic.startles(m, 8)).toBe(true)
		t.expect(MeetLogic.startles(m, m.want + m.t.startleMargin + 0.5)).toBe(false) -- beyond its range
		m.closing = 0
		m.airborne = true
		t.expect(MeetLogic.startles(m, 8)).toBe(true) -- a jump close by
		m.startleCd = 1
		t.expect(MeetLogic.startles(m, 8)).toBe(false) -- not again at once
		local play = MeetLogic.new("trickster")
		MeetLogic.sense(play, Vector3.new(8, 0, 0), Vector3.zero, true, 0)
		t.expect(MeetLogic.startles(play, 4)).toBe(false) -- it plays instead
		-- the closing speed is the owner's own: the pet coming closer is not a rush
		local c = MeetLogic.new("runner")
		for i = 0, 20 do
			MeetLogic.sense(c, Vector3.new(8, 0, 0), Vector3.new(i * 0.3, 0, 0), false, i * DT)
		end
		t.expect(c.closing).toBe(0)
		t.expect(MeetLogic.calm(c)).toBe(true)
		-- a teleport is not a run
		local tp = MeetLogic.new("runner")
		MeetLogic.sense(tp, Vector3.new(200, 0, 0), Vector3.zero, false, 0)
		MeetLogic.sense(tp, Vector3.new(8, 0, 0), Vector3.zero, false, DT)
		t.expect(tp.closing).toBe(0)

		for _, arch in { "runner", "heavy", "flyer", "jumper", "phantom" } do
			local res = meeting(arch, rush, { limit = 10 })
			check(
				res.m.startles >= (if arch == "runner" then 2 else 1),
				`{arch}: rushing startled it {res.m.startles} times`
			)
			check(res.states.burst == true, `{arch}: a startle never showed the burst (its puff)`)
			check(res.m.want > res.m.t.keep, `{arch}: a startle did not widen its distance`)
			local jumped = meeting(arch, jumpy, { limit = 8, from = Vector3.new(4, 0, 0) })
			check(jumped.m.startles >= 1, `{arch}: jumping close by never startled it`)
		end
		for _, arch in ARCHS do
			local res = meeting(arch, still, { limit = 30 })
			t.expect(res.m.startles).toBe(0)
		end
		-- a startle backs it off a bit: its dash, not a flight across the field
		local one = meeting("runner", rush, { limit = 1.2 })
		check(one.m.startles == 1, "one startle in the first second")
		check(one.maxDist < 25, `the startle ran it {one.maxDist} studs off`)
	end)

	t.test("EXP-01 S4 every temperament meets a calm owner within a bounded time", function()
		local report = {}
		local medians = {}
		for _, arch in ARCHS do
			local times = {}
			for seed = 1, 12 do
				local a = meeting(arch, still, { seed = seed })
				check(a.met and a.t <= BOUND, `{arch} seed {seed}: a still owner took {a.t} s`)
				table.insert(times, a.t)
				-- walking up from afar and stopping outside its startle range
				local b = meeting(arch, approach(24, 32), { seed = seed, from = Vector3.new(40, 0, 10) })
				check(b.met and b.t <= BOUND, `{arch} seed {seed}: an owner who walked up and stopped took {b.t} s`)
				-- a careless owner who stops too close: startled first, still met
				local c = meeting(arch, approach(8, 30), { seed = seed, from = Vector3.new(40, 0, 10) })
				check(c.met and c.t <= BOUND + 15, `{arch} seed {seed}: a careless owner took {c.t} s`)
			end
			medians[arch] = median(times)
			table.insert(report, `{arch} {string.format("%.1f", medians[arch])} s`)
		end
		print("[Meet.spec] median still-owner meeting, Common Birch Net 0: " .. table.concat(report, ", "))
		check(medians.heavy > medians.runner + 2, "the Heavy needs longer than the Runner")
		-- rarer pets take their ring's time (the chase's fill rate), still bounded by it
		local rare = meeting("runner", still, { rarity = "legendary" })
		check(rare.met and rare.t > medians.runner, "a Legendary takes longer than a Common")
		-- the pack and Steady calm it faster
		t.expect(MeetLogic.help(0, 0)).toBe(1)
		check(MeetLogic.help(2, 0) > 1 and MeetLogic.help(9, 0.5) <= LivingField.Meet.HELP_MAX, "help bounds")
		t.expect(MeetLogic.help(0 / 0, 0 / 0)).toBe(1)
		local alone = meeting("heavy", still, { seed = 2 })
		local helped = meeting("heavy", still, { seed = 2, followers = 3, steady = 0.5 })
		check(helped.t < alone.t - 1, `help: {helped.t} s against {alone.t} s alone`)
		-- a big pet keeps its body over its distances, but its spot stays inside the net
		local big = meeting("runner", still, { body = 4 })
		check(big.met and big.t <= BOUND, "a big pet still meets")
		check(
			MeetLogic.meetAt(big.m, CatchLogic.netRadius(0)) <= CatchLogic.netRadius(0) * LivingField.Meet.MEET_IN,
			"spot in the net"
		)
	end)

	t.test(
		"EXP-01 S4 temperaments: shy Heavy, circling Flyer, hopping Vaulter, blinking Blinker, playful Zigzagger",
		function()
			local runner = meeting("runner", still, { limit = 3 })
			local heavy = meeting("heavy", still, { limit = 3 })
			check(heavy.maxDist >= runner.maxDist + 3, `Heavy kept {heavy.maxDist}, Runner {runner.maxDist}`)
			local flyer = meeting("flyer", still, { limit = 10 })
			check(math.abs(flyer.bearing) >= math.pi, `the Flyer went round its owner only {flyer.bearing} rad`)
			local jumper = meeting("jumper", still, { limit = 10 })
			check(jumper.m.hops >= 4 and jumper.hopMax > 0.8, `the Vaulter hopped {jumper.m.hops} times`)
			local phantom = meeting("phantom", still, { limit = 15, from = Vector3.new(30, 0, 0) })
			check(phantom.m.blinks >= 1, "the Blinker never blinked closer")
			check(
				phantom.states.blinkTell == true and phantom.states.vanished == true,
				"the blink used the chase's tell and vanish"
			)
			-- the Zigzagger plays: an owner who comes for it gets the chase's dashes, and its ring fills in the net anyway
			local play = meeting("trickster", rush, { limit = 30 })
			check(play.playing, "the Zigzagger never played")
			check(play.met, "a playful chase never met it (its ring fills whenever the net covers it)")
			-- rushing costs a Runner time; standing still is the quick way
			local runnerRush = meeting("runner", rush, { limit = 30 })
			local runnerStill = meeting("runner", still)
			check(not runnerRush.met or runnerRush.t > runnerStill.t + 5, `a rushed Runner met in {runnerRush.t} s`)
		end
	)

	t.test("EXP-01 S4 it follows a calm owner; only the far safety re-freezes it", function()
		t.expect(MeetLogic.refreezeWhy("timeout")).toBe(nil)
		t.expect(MeetLogic.refreezeWhy("far")).toBe("far")
		t.expect(MeetLogic.refreezeWhy(nil)).toBe(nil)
		-- an owner who strolls away (a phone's slow walk, 3 studs/s) is followed past the block's leash
		local res = meeting("heavy", function(o: any)
			o.pos += Vector3.new(3 * DT, 0, 0)
		end, { limit = 25, rarity = "divine" })
		check(res.far > CatchLogic.LEASH, `it stayed within {res.far} of its block`)
		check(hdist(res.r.pos, res.owner) < CatchLogic.refreezeDist(1), "it kept up within the far distance")
	end)

	t.test("EXP-01 S4 walkStep keeps the chase's ground rules", function()
		local w: any = {
			owner = Vector3.new(50, 0, 0),
			home = Vector3.zero,
			boundsCentre = Vector3.zero,
			boundsHalf = Vector2.new(20, 20),
			probe = function(o: Vector3, d: Vector3, range: number): (number, Vector3?)
				-- a wall at x = 5
				if d.X > 1e-6 and o.X < 5 then
					local tHit = (5 - o.X) / d.X
					if tHit < range then
						return tHit, Vector3.new(-1, 0, 0)
					end
				end
				return range, nil
			end,
		}
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(1, 0, 0))
		for _ = 1, 30 do
			CatchLogic.walkStep(r, w, DT, Vector3.new(1, 0, 0), 8)
		end
		check(r.pos.X < 5 - 1, `walked into the wall: {r.pos.X}`)
		-- no floor past x = -3 (a ledge's edge): it never steps off
		local w2: any = {
			owner = Vector3.zero,
			home = Vector3.zero,
			boundsCentre = Vector3.zero,
			boundsHalf = Vector2.new(20, 20),
			floorY = 0,
			floor = function(x: number, _z: number, _y: number): number?
				return if x < -3 then nil else 0
			end,
		}
		local r2 = CatchLogic.newRunner(Vector3.zero, Vector3.new(-1, 0, 0))
		for _ = 1, 30 do
			CatchLogic.walkStep(r2, w2, DT, Vector3.new(-1, 0, 0), 8)
		end
		check(r2.pos.X >= -3 - 1e-6, `stepped off the floor: {r2.pos.X}`)
		-- the zone edge holds; standing, it faces where it is told
		local r3 = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
		for _ = 1, 60 do
			CatchLogic.walkStep(r3, w2, DT, Vector3.new(0, 0, 1), 8)
		end
		check(r3.pos.Z <= 20 + 1e-6, `left the zone: {r3.pos.Z}`)
		t.expect(CatchLogic.walkStep(r3, w2, DT, Vector3.new(1, 0, 0), 0, Vector3.new(1, 0, 0))).toBe(false)
		t.expect(r3.heading).toBe(Vector3.new(1, 0, 0))
		t.expect(r3.speed).toBe(0)
	end)
end
