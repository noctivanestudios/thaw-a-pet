--!strict
-- Spec rev 167 (owner 2026-12-10: "wild pets' dodges are still too weak and the teleports too short;
-- these mechanics are not even felt in a chase - this must be checked", and "strengthen the other
-- escape mechanics too"): every escape trick, when it fires, must be felt in a chase - a visible change
-- of line or place and a gap the owner sees open - and the catch must stay fair.
--
-- A pursuit harness, no net and no ring: the owner runs at the zone's expected walk (speedCap) straight
-- at where it saw the runner SEE s ago (the catch sim's `direct` bot; HUMAN is the slower look the G4
-- Studio bot measured). Each trick's gain is the gap when it ends less the gap when it began. The
-- leash follows the runner (the leash and the zone edge are the catch sim's job, catch_sim --felt).
-- Offline: lune run tools/sim/run_specs.luau --dom EscapeFelt.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local DT = 0.1
local SEE = 0.25 -- s: the direct bot's look (catch_sim SEE)
local HUMAN = 0.45 -- s: a player's look (G4 human bot, catch_sim --see 0.45)
local FELT = 5 -- studs: the gap a trick must open to be felt (owner target 5-8)
-- s: one pursuit, a fresh runner (under TIRE_AFTER: a tired runner's dash is TIRE_SLOW of it, as its run)
local CHASE = 24

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function median(list: { number }): number
	if #list == 0 then
		return -math.huge
	end
	local s = table.clone(list)
	table.sort(s)
	local m = (#s + 1) / 2
	return (s[math.floor(m)] + s[math.ceil(m)]) / 2
end

-- Fences { z0, z1, h } right across the flee line (a Vaulter's hurdles); the owner hops them at its
-- walk, as a player jumps a fence this low.
type Fence = { z0: number, z1: number, h: number }

local function fenceProbe(fences: { Fence })
	return function(o: Vector3, dir: Vector3, range: number): (number, Vector3?)
		local best, normal = range, nil
		for _, f in fences do
			if math.abs(dir.Z) > 1e-9 then
				for _, z in { f.z0, f.z1 } do
					local d = (z - o.Z) / dir.Z
					if d >= 0 and d < best then
						best, normal = d, Vector3.new(0, 0, -math.sign(dir.Z))
					end
				end
			end
			if o.Z > f.z0 and o.Z < f.z1 then
				return 0, -dir
			end
		end
		return best, normal
	end
end

local function fenceHurdle(fences: { Fence })
	return function(
		from: Vector3,
		dir: Vector3,
		front: number,
		span: number,
		maxTop: number,
		minLand: number?
	): (number?, number?, number?)
		if math.abs(dir.Z) < 1e-6 then
			return nil, nil, nil
		end
		local back, top = -1, 0
		for _, f in fences do
			local a, b = (f.z0 - from.Z) / dir.Z, (f.z1 - from.Z) / dir.Z
			local tin, tout = math.min(a, b), math.max(a, b)
			if tout > 0 and tin <= span then
				if f.h > maxTop + 0.5 then
					return nil, nil, nil
				end
				if tout <= span and tin >= front - 0.05 then
					back = math.max(back, tout)
					top = math.max(top, f.h)
				end
			end
		end
		if back <= front then
			return nil, nil, nil
		end
		local land = math.max(back + CatchLogic.BODY + CatchLogic.VAULT_LAND_GAP, minLand or 0)
		while land <= span do
			local p = from + dir * land
			local clear = true
			for _, f in fences do
				if p.Z > f.z0 - CatchLogic.BODY and p.Z < f.z1 + CatchLogic.BODY then
					clear = false
				end
			end
			if clear then
				return land, back, top
			end
			land += 1.5
		end
		return nil, nil, nil
	end
end

type Trick = { kind: string, gain: number, moved: number, dur: number }
type Opts = { see: number?, twist: string?, fences: boolean?, seconds: number? }

-- One pursuit; every trick that ends in it, in order.
local function pursue(arch: string, zoneIndex: number, seed: number, opts: Opts?): { Trick }
	local o: Opts = opts or {} :: Opts
	local b = Biomes.list[zoneIndex]
	local cap = CatchLogic.speedCap(b.rules.gear)
	local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
	local owner = Vector3.new(0, 0, -6)
	local w: any = {
		owner = owner,
		others = {},
		home = Vector3.zero,
		boundsCentre = Vector3.zero,
		boundsHalf = Vector2.new(5000, 5000),
		speedMult = CatchLogic.zoneSpeed(zoneIndex, arch),
		space = CatchLogic.chaseSpace(zoneIndex), -- Polar and the Sanctuary chase in 2.4 x the room
		maxSpeed = cap,
		trickRate = b.rules.trickRate,
		twist = o.twist,
	}
	local fences: { Fence } = {}
	if o.fences then
		-- low fences across the flee line every 18-30 studs (uneven), 2-3 high
		local rf = Random.new(seed + 500)
		local z = 8
		for _ = 1, 200 do
			z += rf:NextNumber(18, 30)
			table.insert(fences, { z0 = z, z1 = z + 0.6, h = rf:NextNumber(2, 3) })
		end
		w.probe, w.hurdle = fenceProbe(fences), fenceHurdle(fences)
	end
	local see = math.max(1, math.round((o.see or SEE) / DT))
	local seen: { Vector3 } = { r.pos }
	local rng = Random.new(seed)
	local out: { Trick } = {}
	local open: { kind: string, gap0: number, p0: Vector3, t0: number, act: any }? = nil
	local now = 0
	while now < (o.seconds or CHASE) - 1e-9 do
		now += DT
		-- the owner: at its walk, straight at the runner it saw `see` ticks ago (a player jumps a low fence)
		local target = seen[math.max(1, #seen - see)]
		local to = Vector3.new(target.X - owner.X, 0, target.Z - owner.Z)
		if to.Magnitude > 1e-3 then
			owner += to.Unit * math.min(cap * DT, to.Magnitude)
		end
		w.owner = owner
		w.home, w.boundsCentre = r.pos, r.pos
		local gap0 = hdist(r.pos, owner)
		local p0 = r.pos
		CatchLogic.steer(r, arch, w, DT, rng)
		table.insert(seen, r.pos)
		local gap = hdist(r.pos, owner)
		local cur = open
		if cur then
			local ended = if cur.kind == "burst" then r.trick <= 1e-9 else r.act ~= cur.act
			if ended then
				table.insert(out, {
					kind = cur.kind,
					gain = gap - cur.gap0,
					moved = hdist(r.pos, cur.p0),
					dur = now - cur.t0,
				})
				open = nil
			end
		end
		if r.started and not open then
			open = { kind = r.started, gap0 = gap0, p0 = p0, t0 = now - DT, act = r.act }
		end
	end
	return out
end

-- Every trick of `kind` over `seeds` fresh pursuits.
local function collect(arch: string, zoneIndex: number, kind: string, seeds: number, opts: Opts?): { Trick }
	local all: { Trick } = {}
	for s = 1, seeds do
		for _, tr in pursue(arch, zoneIndex, 1000 * zoneIndex + s, opts) do
			if tr.kind == kind then
				table.insert(all, tr)
			end
		end
	end
	return all
end

local function gains(list: { Trick }): { number }
	local g = {}
	for _, tr in list do
		table.insert(g, tr.gain)
	end
	return g
end

local REPORT = false -- true: print the medians (to re-measure after a tuning change)

return function(t: any)
	-- The felt minimums, per trick and zone (1 Birch, 4 and 8 the far ones), against the direct bot.
	-- (In a straight pursuit that bot trails a Sanctuary runner by its look, about 10 studs, beyond the
	-- Flyer's zigNear: there the Flyer swoops about once per pursuit; catch_sim --felt counts the swoops
	-- of a real chase, round the leash.)
	-- Zone 1's Zigzagger is the exception the physics sets: a sideways cut against a pursuer who sees it
	-- 0.25 s late and runs straight at it gains at most its dash x that look less the gap it starts at
	-- (about 2.5 studs in Birch, where the owner is barely faster than the runner); against a player's
	-- look (HUMAN) its zigzag is felt there too (next test).
	-- The dig is not here (owner decision 2026-12-10: "short but unpredictable", the player's skill is to
	-- follow the mound): this bot follows its position underground as a player follows the mound, so a
	-- 12-stud dig gains it little on open ground; its turn, random side and cover are the last test.
	-- A blink (owner: far, 18-24 studs) opens at least 15 on a chaser who runs at the pet, not its mark.
	local FLOORS: { { arch: string, kind: string, zones: { number }, opts: Opts?, floor: number } } = {
		{ arch = "runner", kind = "burst", zones = { 1, 4, 8 }, floor = FELT },
		{ arch = "heavy", kind = "burst", zones = { 1, 4, 8 }, floor = FELT },
		{ arch = "trickster", kind = "zig", zones = { 4, 8 }, floor = FELT },
		{ arch = "flyer", kind = "zig", zones = { 1, 4, 8 }, floor = FELT },
		{ arch = "phantom", kind = "blink", zones = { 3, 4, 8 }, floor = 3 * FELT },
		{ arch = "jumper", kind = "vault", zones = { 1, 4, 8 }, opts = { fences = true }, floor = FELT },
	}

	t.test("rev 167 felt: each trick's median gap gain is at least 5 studs against the direct bot", function()
		local failures = {}
		for _, f in FLOORS do
			for _, zi in f.zones do
				local list = collect(f.arch, zi, f.kind, 16, f.opts)
				local m = median(gains(list))
				if REPORT then
					print(
						string.format("felt %s %s zone %d: %d tricks, median gain %.2f", f.arch, f.kind, zi, #list, m)
					)
				end
				if #list < 12 then
					table.insert(failures, `{f.arch} {f.kind} zone {zi}: only {#list} tricks in 16 pursuits`)
				elseif m < f.floor then
					table.insert(failures, `{f.arch} {f.kind} zone {zi}: median gain {m} < {f.floor}`)
				end
			end
		end
		if #failures > 0 then
			error(table.concat(failures, "\n"), 0)
		end
	end)

	t.test("rev 167 felt: against a player's look the Zigzagger's zigzag is felt in Birch and Amber", function()
		for _, zi in { 1, 2 } do
			local list = collect("trickster", zi, "zig", 12, { see = HUMAN })
			local m = median(gains(list))
			if REPORT then
				print(string.format("felt trickster zig zone %d human: %d, median %.2f", zi, #list, m))
			end
			t.expect(#list >= 12).toBe(true)
			if m < FELT then
				error(`trickster zig zone {zi} (look {HUMAN} s): median gain {m} < {FELT}`, 0)
			end
		end
	end)

	t.test("rev 167 felt: tricks move it visibly (blink 18-24 studs, a dig with a turn, cuts and leaps)", function()
		-- blink (owner decision 2026-12-10: far, 18-24 studs): every jump at least BLINK_MIN, half of them at
		-- least 20 (the mark is `blink` = 24 studs on when its line is clear); the jump is from where it
		-- stood at the end of its shimmer
		local tune = Archetypes.byId.phantom.tuning
		t.expect(tune.blink).toBe(24)
		t.expect(CatchLogic.BLINK_MIN).toBe(18)
		local jumps = {}
		for s = 1, 4 do
			local b = Biomes.list[4]
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local w: any = {
				owner = Vector3.new(0, 0, -6),
				others = {},
				home = Vector3.zero,
				boundsCentre = Vector3.zero,
				boundsHalf = Vector2.new(5000, 5000),
				speedMult = CatchLogic.zoneSpeed(4),
				space = CatchLogic.chaseSpace(4),
				maxSpeed = CatchLogic.speedCap(b.rules.gear),
				trickRate = b.rules.trickRate,
			}
			local rng = Random.new(40 + s)
			for _ = 1, 600 do
				w.owner = r.pos - r.heading * 6
				w.home, w.boundsCentre = r.pos, r.pos
				local before = r.pos
				CatchLogic.steer(r, "phantom", w, DT, rng)
				if r.blinked then
					table.insert(jumps, hdist(before, r.pos))
				end
			end
		end
		t.expect(#jumps >= 30).toBe(true)
		for _, d in jumps do
			t.expect(d >= CatchLogic.BLINK_MIN - 1).toBe(true)
			t.expect(d <= tune.blink + 1).toBe(true)
		end
		t.expect(median(jumps) >= 20).toBe(true)
		-- dig (owner decision 2026-12-10: short but unpredictable): two legs of dist / 2 with a turn of
		-- turnMin-turnMax degrees, so it comes up 2 x leg x cos(turn / 2) from where it went down (ZON-02-AC4
		-- checks the legs); a cut runs zigFor at its dash, so it lands well off its line; a Vaulter's leap
		-- carries past its first clear landing
		local tw = Archetypes.TWISTS.dig
		local leg = tw.dist / 2
		local near = 2 * leg * math.cos(math.rad(tw.turnMax) / 2)
		local far = 2 * leg * math.cos(math.rad(tw.turnMin) / 2)
		local digs = collect("runner", 2, "dig", 6, { twist = "dig" })
		t.expect(#digs >= 10).toBe(true)
		for _, d in digs do
			if d.moved < near - 0.5 or d.moved > far + 0.5 then
				error(`a dig came up {d.moved} studs on, want {near}-{far}`)
			end
		end
		for _, zi in { 1, 4, 8 } do
			local zigs = collect("trickster", zi, "zig", 6)
			local moved = {}
			for _, z in zigs do
				table.insert(moved, z.moved)
			end
			assert(#zigs >= 8, `zone {zi}: only {#zigs} zigzags in six pursuits`)
			if REPORT then
				print(string.format("zig zone %d: median moved %.1f", zi, median(moved)))
			end
			t.expect(median(moved) >= 12).toBe(true)
			local leaps = collect("jumper", zi, "vault", 6, { fences = true })
			local long = {}
			for _, l in leaps do
				table.insert(long, l.moved)
			end
			if REPORT then
				print(string.format("vault zone %d: %d, median leap %.1f", zi, #leaps, median(long)))
			end
			t.expect(#leaps >= 8).toBe(true)
			t.expect(median(long) >= 10).toBe(true)
		end
	end)

	t.test("rev 167 fair: a dash is given back - no style outruns the owner's walk over its trick cycle", function()
		-- held right behind it, so it tricks as often as it may: over every window of its trick interval
		-- (at the zone's trick rate) it covers no more than the owner's walk would. The Blinker's and the
		-- Digger's hidden jumps are bounded by their own tests and the ring waits while they are hidden.
		local cases = {
			{ arch = "runner", every = Archetypes.byId.runner.tuning.burstEvery },
			{ arch = "heavy", every = Archetypes.byId.heavy.tuning.burstEvery },
			{ arch = "trickster", every = Archetypes.byId.trickster.tuning.zigEvery },
			{ arch = "flyer", every = Archetypes.byId.flyer.tuning.zigEvery },
		}
		for _, zi in { 1, 2, 4, 6, 8 } do
			local b = Biomes.list[zi]
			local cap = CatchLogic.speedCap(b.rules.gear)
			for _, case in cases do
				local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
				local w: any = {
					owner = Vector3.new(0, 0, -5),
					others = {},
					home = Vector3.zero,
					boundsCentre = Vector3.zero,
					boundsHalf = Vector2.new(5000, 5000),
					speedMult = CatchLogic.zoneSpeed(zi, case.arch),
					space = CatchLogic.chaseSpace(zi),
					maxSpeed = cap,
					trickRate = b.rules.trickRate,
				}
				local rng = Random.new(70 + zi)
				local pos: { Vector3 } = {}
				local tricks = 0
				for _ = 1, 600 do
					w.owner = r.pos - (if r.speed > 0.5 then r.heading else Vector3.new(0, 0, 1)) * 5
					w.home, w.boundsCentre = r.pos, r.pos
					CatchLogic.steer(r, case.arch, w, DT, rng)
					if r.started then
						tricks += 1
					end
					table.insert(pos, r.pos)
				end
				t.expect(tricks >= 10).toBe(true)
				local win = math.round(case.every / b.rules.trickRate / DT)
				local worst = 0
				for i = win + 1, #pos do
					worst = math.max(worst, hdist(pos[i], pos[i - win]) / (win * DT))
				end
				if REPORT then
					print(
						string.format(
							"fair %s zone %d: worst %.2f st/s over %d ticks, walk %.1f",
							case.arch,
							zi,
							worst,
							win,
							cap
						)
					)
				end
				if worst > cap + 1e-3 then
					error(`{case.arch} zone {zi}: {worst} studs/s over {win * DT} s, walk {cap}`, 0)
				end
			end
		end
	end)

	-- Rev 167 fairness for an owner behind on gear (CAT-03-AC9: a 3-levels-behind owner, about as fast as
	-- the pet, never won back a dash over the zone's walk, and the pet ran round its block): a dash runs over
	-- the zone's walk for a geared owner and over the pet's own top speed for one DASH_BEHIND levels behind
	-- (World.ownerWalk, their Speed level), in thirds between; without ownerWalk, over the zone's walk.
	t.test("rev 167 fair: a dash runs over the zone's walk, less for an owner behind on Speed", function()
		local b = Biomes.list[4]
		local cap = CatchLogic.speedCap(b.rules.gear)
		local behind = CatchLogic.speedCap(b.rules.gear - 3) -- an owner 3 levels behind
		local top = Archetypes.byId.runner.tuning.speed * CatchLogic.zoneSpeed(4)
		t.expect(top < behind and behind < cap).toBe(true)
		local w: any = { maxSpeed = cap, speedMult = CatchLogic.zoneSpeed(4) }
		t.expect(CatchLogic.walkOf(w, "runner")).toBe(cap) -- no ownerWalk: the zone's walk
		local step = CatchLogic.speedCap(1) - CatchLogic.speedCap(0)
		local oneBehind = cap - (cap - top) / CatchLogic.DASH_BEHIND
		t.expect(CatchLogic.DASH_BEHIND).toBe(3)
		for _, case in
			{
				{ own = 0, want = top },
				{ own = behind, want = top },
				{ own = cap - step, want = oneBehind },
				{ own = cap, want = cap },
				{ own = cap + 10, want = cap },
			}
		do
			w.ownerWalk = case.own
			t.expect(math.abs(CatchLogic.walkOf(w, "runner") - case.want) < 1e-9).toBe(true)
		end
		-- the sprint reaches walkOf + burstOver: the zone's walk for a geared owner, a third of the way down
		-- to the pet's top speed per Speed level behind, its top speed for one 3 levels behind
		local function fastest(ownerWalk: number?): number
			local rr = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local ww: any = {
				owner = Vector3.new(0, 0, -8), -- within burstNear
				others = {},
				home = Vector3.zero,
				boundsCentre = Vector3.zero,
				boundsHalf = Vector2.new(5000, 5000),
				speedMult = CatchLogic.zoneSpeed(4),
				maxSpeed = cap,
				ownerWalk = ownerWalk,
				trickRate = b.rules.trickRate,
			}
			local rng = Random.new(4)
			local best = 0
			for _ = 1, 60 do
				ww.home, ww.boundsCentre = rr.pos, rr.pos
				CatchLogic.steer(rr, "runner", ww, DT, rng)
				if CatchLogic.state(rr) == "burst" then
					best = math.max(best, rr.speed)
				end
			end
			return best
		end
		local over = Archetypes.byId.runner.tuning.burstOver
		for _, case in
			{
				{ own = nil, want = cap },
				{ own = cap, want = cap },
				{ own = behind, want = top },
				{ own = cap - step, want = oneBehind },
			}
		do
			local got = fastest(case.own)
			if math.abs(got - (case.want + over)) > 0.6 then
				error(`ownerWalk {case.own}: the sprint reached {got}, want {case.want + over}`)
			end
		end
	end)

	-- Rev 167 dig (owner decision 2026-12-10: "short but unpredictable: underground the pet changes direction
	-- and surfaces behind an obstacle when possible"): it turns to a side it picks at random, and where a
	-- pop-up out of the owner's sight fits it takes that one.
	t.test("rev 167 dig: two legs with a turn to a random side; up behind cover where it can", function()
		local tw = Archetypes.TWISTS.dig
		local leg = tw.dist / 2
		local function boxProbe(boxes: { { number } }): any
			return function(o: Vector3, d: Vector3, range: number): number
				local best = range
				for _, bx in boxes do -- x0, x1, z0, z1
					-- the slab method on X then Z
					local tmin, tmax = 0, range
					local ok = true
					for _, ax in { { o.X, d.X, bx[1], bx[2] }, { o.Z, d.Z, bx[3], bx[4] } } do
						local p, v, lo, hi = ax[1], ax[2], ax[3], ax[4]
						if math.abs(v) < 1e-9 then
							if p < lo or p > hi then
								ok = false
							end
						else
							local t1, t2 = (lo - p) / v, (hi - p) / v
							tmin, tmax = math.max(tmin, math.min(t1, t2)), math.min(tmax, math.max(t1, t2))
						end
					end
					if ok and tmin <= tmax then
						best = math.min(best, tmin)
					end
				end
				return best
			end
		end
		local function dig(boxes: { { number } }, seed: number): (any, any)
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local w: any = {
				owner = Vector3.new(0, 0, -8),
				others = {},
				home = Vector3.zero,
				boundsCentre = Vector3.zero,
				boundsHalf = Vector2.new(500, 500),
				probe = boxProbe(boxes),
			}
			local rng = Random.new(1000 * seed + 7)
			rng:NextNumber() -- (the offline Random's first draw from a small seed is near 0)
			return CatchLogic.tryDig(r, tw, w, Vector3.new(0, 0, 1), rng), w
		end
		-- open ground: both sides over the seeds, each leg `leg` long, the turn within turnMin-turnMax
		local sides = { [1] = 0, [-1] = 0 }
		for seed = 1, 40 do
			local a = dig({}, seed)
			t.expect(a ~= nil).toBe(true)
			t.expect(math.abs(hdist(a.from, a.mid) - leg) < 1e-3).toBe(true) -- (Vector3 is float32)
			t.expect(math.abs(hdist(a.mid, a.to) - leg) < 1e-3).toBe(true)
			local d1 = (a.mid - a.from) * Vector3.new(1, 0, 1)
			local d2 = (a.to - a.mid) * Vector3.new(1, 0, 1)
			local turn = math.deg(math.acos(math.clamp(d1.Unit:Dot(d2.Unit), -1, 1)))
			t.expect(turn >= tw.turnMin - 0.5 and turn <= tw.turnMax + 0.5).toBe(true)
			sides[if a.to.X > 0 then 1 else -1] += 1
			-- never nearer the owner than where it went down
			t.expect(hdist(a.to, Vector3.new(0, 0, -8)) >= 8 - 1e-6).toBe(true)
		end
		t.expect(sides[1] >= 10 and sides[-1] >= 10).toBe(true)
		-- a post between the owner and the pop-up 50 degrees to the +X side: every seed comes up behind it
		local post = { 1.8, 2.8, 0.4, 1.6 }
		for seed = 1, 40 do
			local a, w = dig({ post }, seed)
			t.expect(a ~= nil).toBe(true)
			local away = (a.to - w.owner) * Vector3.new(1, 0, 1)
			local free = w.probe(a.to, -away.Unit, away.Magnitude)
			if free >= away.Magnitude - CatchLogic.BODY then
				error(`seed {seed}: it came up in the owner's sight at {a.to}`)
			end
		end
	end)
end
