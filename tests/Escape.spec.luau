--!strict
-- Escape styles (spec rev 73; owner 2026-12-04: "some wild pets should vault over objects, some make
-- sharp zigzags, someone teleports") and the runner part of the zone levers (ZON-02-AC3, AC4) and of
-- Polar (ZON-08-AC2). Unit: Vaulters jump fences and blocks on an arc that clears them and land on
-- clear floor, never a tall wall; Zigzaggers tell every cut and alternate sides; Blinkers show the
-- mark first, never blink through a wall, pause the clocks while gone and cut the look-back trail;
-- rev 167: no trick runs more than TRICK_OVER over the zone's walk in any second (blinks and digs are
-- hidden jumps of BLINK_MIN-blink and `dist` studs); trick intervals divide by the zone's
-- trick rate; Diggers and Sliders; no edge arrow in the live controller. Obstacles are boxes with their own probe and
-- hurdle (the server raycasts the same contract, Systems/Catch).
-- Offline: lune run tools/sim/run_specs.luau Escape.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local MarkerLogic = require(Shared.Logic.MarkerLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Pets = require(Shared.Config.Pets) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any

local BODY = CatchLogic.BODY
local DT = 0.1

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Boxes { x0, x1, z0, z1, h } standing on y = 0 ------------------------------------------------------

type Box = { x0: number, x1: number, z0: number, z1: number, h: number }
type ChaseOpts = { gap: number?, twist: string?, slick: any?, keepHome: boolean? }

local function box(x0: number, x1: number, z0: number, z1: number, h: number): Box
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1, h = h }
end

-- One slab of the ray o + dir * t (lo..hi on one axis): the t range inside it, nil when it misses.
local function slab(p: number, d: number, lo: number, hi: number): (number?, number?)
	if math.abs(d) < 1e-9 then
		if p < lo or p > hi then
			return nil, nil
		end
		return -math.huge, math.huge
	end
	local t1, t2 = (lo - p) / d, (hi - p) / d
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	return t1, t2
end

-- Where the horizontal ray from `o` along `dir` enters and leaves a box's footprint, and the normal
-- of the face it enters through; nil when it misses (or the box lies behind).
local function through(o: Vector3, dir: Vector3, b: Box): (number?, number?, Vector3?)
	local ax, bx = slab(o.X, dir.X, b.x0, b.x1)
	local az, bz = slab(o.Z, dir.Z, b.z0, b.z1)
	if not ax or not bx or not az or not bz then
		return nil, nil, nil
	end
	local tin, tout = math.max(ax, az), math.min(bx, bz)
	if tout < math.max(tin, 0) then
		return nil, nil, nil
	end
	local n = if ax >= az then Vector3.new(-math.sign(dir.X), 0, 0) else Vector3.new(0, 0, -math.sign(dir.Z))
	return tin, tout, n
end

local function boxDist(p: Vector3, b: Box): number
	local dx = math.max(b.x0 - p.X, 0, p.X - b.x1)
	local dz = math.max(b.z0 - p.Z, 0, p.Z - b.z1)
	return math.sqrt(dx * dx + dz * dz)
end

local function inside(p: Vector3, boxes: { Box }): boolean
	for _, b in boxes do
		if p.X > b.x0 + 1e-6 and p.X < b.x1 - 1e-6 and p.Z > b.z0 + 1e-6 and p.Z < b.z1 - 1e-6 then
			return true
		end
	end
	return false
end

-- CatchLogic.Probe over the boxes (knee high: every box here is taller than a knee).
local function boxProbe(boxes: { Box })
	return function(o: Vector3, dir: Vector3, range: number): (number, Vector3?)
		local best, normal = range, nil
		for _, b in boxes do
			local tin, _, n = through(o, dir, b)
			if tin then
				local d = math.max(tin, 0)
				if d < best then
					best, normal = d, if tin < 0 then -dir else n
				end
			end
		end
		return best, normal
	end
end

-- CatchLogic.Hurdle over the boxes, as Systems/Catch casts it: anything taller than maxTop + 0.5 on
-- the line refuses; the far side is the last box face before `span`; the top the tallest box over
-- the hurdle; the landing the first spot past it with a body's room clear of every box.
local LAND_STEP = 1.5
local function boxHurdle(boxes: { Box })
	return function(
		from: Vector3,
		dir: Vector3,
		front: number,
		span: number,
		maxTop: number,
		minLand: number?
	): (number?, number?, number?)
		local back = -1
		for _, b in boxes do
			local tin, tout = through(from, dir, b)
			if tin and tout and tin <= span then
				if b.h > maxTop + 0.5 then
					return nil, nil, nil
				end
				if tout <= span and tin >= front - 0.05 then
					back = math.max(back, tout)
				end
			end
		end
		if back <= front then
			return nil, nil, nil
		end
		local top = 0
		for _, b in boxes do
			local tin, tout = through(from, dir, b)
			if tin and tout and tin < back and tout > front then
				top = math.max(top, b.h)
			end
		end
		if top > maxTop then
			return nil, nil, nil
		end
		local land = math.max(back + BODY + CatchLogic.VAULT_LAND_GAP, minLand or 0) -- rev 167: a long leap
		while land <= span do
			local p = from + dir * land
			local clear = true
			for _, b in boxes do
				if boxDist(p, b) < BODY then
					clear = false
					break
				end
			end
			if clear then
				return land, back, top
			end
			land += LAND_STEP
		end
		return nil, nil, nil
	end
end

local function world(owner: Vector3, home: Vector3, probe: any?, maxSpeed: number?): any
	return {
		owner = owner,
		others = {},
		home = home,
		boundsCentre = home,
		boundsHalf = Vector2.new(500, 500),
		speedMult = 1,
		maxSpeed = maxSpeed,
		probe = probe,
	}
end

-- The zone's walk-speed ceiling and speed factor (index 1-8).
local function zoneOf(index: number): (any, number, number)
	local b = Biomes.list[index]
	return b, CatchLogic.speedCap(b.rules.gear), CatchLogic.zoneSpeed(index)
end

-- A chase with the owner held `gap` studs behind the runner (along where it came from): close
-- enough for every trick, the whole time. `keepHome`: the leash stays round the start (else it
-- follows the runner, so the leash never gets in the way of a trick).
local function heldChase(
	arch: string,
	zoneIndex: number,
	seconds: number,
	seed: number,
	opts: ChaseOpts?,
	each: ((any, any, number) -> ())?
)
	local o: ChaseOpts = opts or {} :: ChaseOpts
	local b, cap, zone = zoneOf(zoneIndex)
	local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
	local w = world(Vector3.new(0, 0, -(o.gap or 6)), Vector3.zero, nil, cap)
	w.speedMult = zone
	w.trickRate = b.rules.trickRate
	w.twist = o.twist
	w.slick = o.slick
	local rng = Random.new(seed)
	local now = 0
	while now < seconds - 1e-9 do
		now += DT
		local away = if r.speed > 0.5 then r.heading else Vector3.new(0, 0, 1)
		w.owner = r.pos - away * (o.gap or 6)
		if not o.keepHome then
			w.home, w.boundsCentre = r.pos, r.pos
		end
		CatchLogic.steer(r, arch, w, DT, rng)
		if each then
			each(r, w, now)
		end
	end
	return r, w
end

return function(t: any)
	t.test("rev 73 styles: ids kept, Jumper/Trickster/Phantom fold into Vaulter/Zigzagger/Blinker", function()
		local want = {
			runner = "run",
			jumper = "vault",
			heavy = "heavy",
			trickster = "zigzag",
			flyer = "flutter",
			phantom = "blink",
		}
		for id, style in want do
			t.expect(Archetypes.byId[id].style).toBe(style)
		end
		t.expect(Archetypes.byId.jumper.name).toBe("Vaulter")
		t.expect(Archetypes.byId.trickster.name).toBe("Zigzagger")
		t.expect(Archetypes.byId.phantom.name).toBe("Blinker")
		-- every species resolves; overrides name real species and real archetypes; each style has pets
		local styles: { [string]: number } = {}
		for _, sp in Pets.list do
			local id = Archetypes.forSpecies(sp)
			t.expect(id ~= nil).toBe(true)
			local style = Archetypes.byId[id].style
			styles[style] = (styles[style] or 0) + 1
		end
		for id, arch in Archetypes.BY_SPECIES do
			t.expect(Pets.byId[id] ~= nil).toBe(true)
			t.expect(Archetypes.byId[arch] ~= nil).toBe(true)
		end
		for _, style in { "vault", "zigzag", "blink" } do
			t.expect((styles[style] or 0) >= 6).toBe(true)
		end
	end)

	t.test("rev 73 Vaulter jumps a fence and a block on an arc that clears it and lands clear", function()
		local cases = {
			{ name = "fence", boxes = { box(-30, 30, 5, 5.6, 3) } },
			{ name = "block", boxes = { box(-2.5, 2.5, 4, 8, 4) } },
			-- a rock just past the block, beside the line: the landing moves on past it
			{ name = "block and rock", boxes = { box(-2.5, 2.5, 4, 7, 4), box(0.6, 2, 8.5, 9.5, 1.5) } },
		}
		for _, case in cases do
			local boxes = case.boxes
			local probe = boxProbe(boxes)
			local cap = CatchLogic.speedCap(0)
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.speed = 14
			local w = world(Vector3.new(0, 0, -6), Vector3.zero, probe, cap)
			w.hurdle = boxHurdle(boxes)
			local rng = Random.new(5)
			local vault: any = nil
			for _ = 1, 40 do
				w.owner = Vector3.new(r.pos.X, 0, r.pos.Z - 6)
				CatchLogic.steer(r, "jumper", w, DT, rng)
				if r.started == "vault" then
					vault = r.act
					break
				end
				t.expect(inside(r.pos, boxes)).toBe(false)
			end
			if not vault then
				error(`{case.name}: the Vaulter never vaulted`, 0)
			end
			local a = vault
			local land = hdist(a.from, a.to)
			-- the arc: readable (at least VAULT_MIN_TIME), never higher than VAULT_DRAWN_MAX, a dash at most
			-- TRICK_OVER over the zone's walk (rev 167), no longer than VAULT_LEAP_MAX, and VAULT_CLEAR over
			-- every box it passes
			t.expect(a.dur >= CatchLogic.VAULT_MIN_TIME - 1e-9).toBe(true)
			t.expect(a.height <= CatchLogic.VAULT_DRAWN_MAX + 1e-9).toBe(true)
			t.expect(land / a.dur <= cap + CatchLogic.TRICK_OVER + 1e-6).toBe(true)
			t.expect(land <= CatchLogic.VAULT_LEAP_MAX + 1e-6).toBe(true)
			for _, b in boxes do
				local tin, tout = through(a.from, a.dir, b)
				if tin and tout then
					for i = 0, 20 do
						local d = tin + (tout - tin) * i / 20
						local k = d / land
						t.expect(a.height * 4 * k * (1 - k) >= b.h + CatchLogic.VAULT_CLEAR - 1e-6).toBe(true)
					end
				end
				-- it lands with a body's room clear of everything
				t.expect(boxDist(a.to, b) >= BODY - 1e-6).toBe(true)
			end
			-- it follows the arc to the landing, then runs on from there
			local ticks = 0
			while r.act == a and ticks < 30 do
				w.owner = Vector3.new(r.pos.X, 0, r.pos.Z - 6)
				CatchLogic.steer(r, "jumper", w, DT, rng)
				ticks += 1
				t.expect(CatchLogic.drawnHeight("jumper", r) <= CatchLogic.VAULT_DRAWN_MAX + 1e-9).toBe(true)
			end
			t.expect(r.act ~= a).toBe(true)
			t.expect(r.pos.Z > 5).toBe(true)
			for _ = 1, 20 do
				w.owner = Vector3.new(r.pos.X, 0, r.pos.Z - 6)
				CatchLogic.steer(r, "jumper", w, DT, rng)
				if not (r.act and r.act.kind == "vault") then
					t.expect(inside(r.pos, boxes)).toBe(false)
				end
			end
		end
	end)

	t.test("rev 73 Vaulter never vaults a tall wall; nothing else vaults", function()
		local boxes = { box(-600, 600, 5, 5.6, 10) }
		for _, arch in { "jumper", "runner", "heavy", "trickster", "flyer", "phantom" } do
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local w = world(Vector3.new(0, 0, -6), Vector3.zero, boxProbe(boxes), CatchLogic.speedCap(0))
			w.hurdle = boxHurdle({ box(-600, 600, 5, 5.6, 3) }) -- a lying hurdle: only the Vaulter asks
			if arch == "jumper" then
				w.hurdle = boxHurdle(boxes)
			end
			local rng = Random.new(9)
			for _ = 1, 80 do
				w.owner = Vector3.new(r.pos.X, 0, r.pos.Z - 6)
				CatchLogic.steer(r, arch, w, DT, rng)
				t.expect(r.started ~= "vault").toBe(true)
				if r.pos.Z >= 5 then
					error(`{arch} crossed the wall: {r.pos} state {CatchLogic.state(r)} started {r.started}`, 0)
				end
				t.expect(inside(r.pos, boxes)).toBe(false)
			end
		end
	end)

	t.test("rev 73 Zigzagger: every cut is told first, sides alternate, cuts are sharp", function()
		local tune = Archetypes.byId.trickster.tuning
		local tellTicks = math.round(tune.zigTell / DT)
		local cuts, told = 0, 0
		local lastAct: any, lastSide: number? = nil, nil
		local prevState = "running"
		local tellRun = 0
		heldChase("trickster", 1, 60, 4, nil, function(r)
			local state = CatchLogic.state(r)
			if state == "cutTell" then
				tellRun += 1
			end
			if state == "cut" and prevState ~= "cut" then
				cuts += 1
				-- the tell showed for the whole zigTell before this cut
				t.expect(tellRun >= tellTicks).toBe(true)
				told += 1
				local a = r.act
				-- the cut is zigAngle off the line it fled along, alternating within one zigzag
				if a == lastAct and lastSide then
					t.expect(a.side).toBe(-lastSide)
				end
				lastAct, lastSide = a, a.side
			end
			if state ~= "cutTell" then
				tellRun = 0
			end
			prevState = state
		end)
		t.expect(cuts >= 20).toBe(true)
		t.expect(told).toBe(cuts)
	end)

	t.test("rev 73 Blinker: mark first, gone to the mark, back; clocks paused; trail cut", function()
		local tune = Archetypes.byId.phantom.tuning
		local cap = CatchLogic.speedCap(Biomes.list[1].rules.gear)
		local blinks = 0
		local mark: Vector3? = nil
		local tellTicks, hiddenTicks = 0, 0
		local from: Vector3? = nil -- where the tell began
		local jumped = 0
		local prevPos = Vector3.zero
		local prev = "running"
		local trail = {}
		local ring = 0.4
		heldChase("phantom", 1, 60, 6, nil, function(r, _, now)
			CatchLogic.record(trail, now, r.pos, r.blinked)
			local state, to = CatchLogic.state(r)
			if state == "blinkTell" then
				if prev ~= "blinkTell" then
					from = prevPos
				end
				tellTicks += 1
				if mark and prev == "blinkTell" then
					-- the mark holds still while it shimmers
					t.expect(hdist(mark, to :: Vector3) < 1e-6).toBe(true)
				end
				mark = to
			elseif state == "vanished" then
				hiddenTicks += 1
				if r.blinked then
					blinks += 1
					jumped = hdist(prevPos, r.pos)
					-- the whole tell showed, then it went straight to its mark
					t.expect(tellTicks >= math.round(tune.blinkTell / DT)).toBe(true)
					t.expect(hdist(r.pos, mark :: Vector3) < 1e-6).toBe(true)
					-- the trail is cut at the blink: nothing between the two spots counts as where it was
					local before = trail[#trail - 1].pos
					local seen = CatchLogic.posAt(trail, now - DT / 2) :: Vector3
					t.expect(hdist(seen, before) < 1e-6).toBe(true)
					-- rev 41: a chaser who had it in the net keeps it in range through the look-back
					t.expect(CatchLogic.nearOwner(r.pos, trail, now, before, 3, CatchLogic.rewind(0))).toBe(true)
					-- one standing halfway along the jump never had it there
					local mid = (before + r.pos) / 2
					if hdist(before, r.pos) > 5 then
						t.expect(CatchLogic.nearOwner(r.pos, trail, now, mid, 2, CatchLogic.rewind(0))).toBe(false)
					end
				end
				t.expect(hdist(r.pos, mark :: Vector3) < 1e-6).toBe(true)
				-- out of sight: the ring and the range clocks wait
				t.expect(r.vanished).toBe(true)
				t.expect(CatchLogic.stepRing(ring, true, 0, DT, 1, r.vanished)).toBe(ring)
				local clocks = { outFor = 3, giveUpFor = 2, farFor = 0 }
				CatchLogic.refreezeStep(clocks, true, false, r.vanished, 30, DT)
				t.expect(clocks.outFor).toBe(3)
				t.expect(clocks.giveUpFor).toBe(2)
			elseif prev == "vanished" and from then
				-- shown again: hidden about blinkHide; rev 167 (owner: "the teleports are too short"): the mark
				-- lies no further than `blink` past what it ran while it shimmered (no longer held to the walk's
				-- average, rev 40), and the jump itself is a felt one, BLINK_MIN to `blink` studs
				t.expect(math.abs(hiddenTicks * DT - tune.blinkHide) <= DT + 1e-6).toBe(true)
				local shimmer = tune.blinkTell * cap * CatchLogic.BLINK_TELL_SPEED
				t.expect(hdist(mark :: Vector3, from :: Vector3) <= tune.blink + shimmer + DT * cap + 1e-6).toBe(true)
				t.expect(jumped >= CatchLogic.BLINK_MIN - 1).toBe(true)
				t.expect(jumped <= tune.blink + 1).toBe(true)
				from, mark = nil, nil
			end
			if state ~= "blinkTell" then
				tellTicks = 0
			end
			if state ~= "vanished" then
				hiddenTicks = 0
			end
			prev = state
			prevPos = r.pos
		end)
		t.expect(blinks >= 8).toBe(true)
	end)

	t.test("rev 167: no style or twist covers more than TRICK_OVER over the zone's walk in any second", function()
		-- rev 40 held every second to the walk; rev 167 (owner 2026-12-10: the escapes are not felt in a
		-- chase) lets a dash run up to TRICK_OVER over it. A blink's jump and a dig's line are hidden
		-- jumps (their own tests bound them); every other second, any style, twist and zone, is no
		-- faster than the walk + TRICK_OVER, and never faster than the walk outside a dash
		-- (a dig begun in a sprint carries the sprint's speed underground)
		local dashing = { burst = true, cut = true, vault = true, dig = true }
		local twists = { { arch = "runner" }, { arch = "runner", twist = "dig" }, { arch = "heavy", twist = "slide" } }
		for _, id in { "jumper", "heavy", "trickster", "flyer", "phantom" } do
			table.insert(twists, { arch = id })
		end
		for zi = 1, #Biomes.list do
			local _, cap = zoneOf(zi)
			local over = cap + CatchLogic.TRICK_OVER
			for _, case in twists do
				local positions: { Vector3 } = {}
				local jumps: { boolean } = {}
				heldChase(case.arch, zi, 40, 10 + zi, { twist = case.twist, gap = 5 }, function(r)
					local state = CatchLogic.state(r)
					if r.speed > (if dashing[state] then over else cap) + 1e-6 then
						local where = `zone {zi} {case.arch}+{case.twist or "-"}`
						error(`{where}: speed {r.speed} in {state} (walk {cap}, dash cap {over})`, 0)
					end
					table.insert(positions, r.pos)
					table.insert(jumps, r.blinked or state == "dig")
				end)
				local win = math.round(1 / DT)
				local lastJump = -math.huge
				for i = 1, #positions do
					if jumps[i] then
						lastJump = i
					end
					if i > win and i - lastJump >= win then
						local moved = hdist(positions[i], positions[i - win])
						if moved > over + 1e-3 then
							error(`zone {zi} {case.arch}+{case.twist or "-"}: {moved} studs in 1 s, cap {over}`, 0)
						end
					end
				end
			end
		end
	end)

	t.test("ZON-02-AC3 trick intervals = the archetype's interval / zone trick rate (within 5 %)", function()
		-- per zone 10000 simulated seconds over the fixtures: the sprinter's burst, the zigzag, the
		-- blink, the vault (fences every 14 studs across its line), Dig and Slide
		local rates = { 1.0, 1.0, 1.0, 1.1, 1.1, 1.2, 1.2, 1.3 }
		local fixtures = {
			{ arch = "runner", kind = "burst", every = Archetypes.byId.runner.tuning.burstEvery },
			{ arch = "trickster", kind = "zig", every = Archetypes.byId.trickster.tuning.zigEvery },
			{ arch = "phantom", kind = "blink", every = Archetypes.byId.phantom.tuning.blinkEvery },
			{ arch = "jumper", kind = "vault", every = Archetypes.byId.jumper.tuning.vaultEvery },
			{ arch = "heavy", kind = "dig", every = Archetypes.TWISTS.dig.every, twist = "dig" },
			{ arch = "heavy", kind = "slide", every = Archetypes.TWISTS.slide.every, twist = "slide" },
		}
		local per = 10000 / #fixtures
		for zi, b in Biomes.list do
			t.expect(b.rules.trickRate).toBe(rates[zi])
			for _, fx in fixtures do
				local starts: { number } = {}
				local opts: any = { twist = fx.twist, gap = 5 }
				local each = function(r, _, now)
					if r.started == fx.kind then
						table.insert(starts, now)
					end
				end
				if fx.kind == "vault" then
					-- an endless run of low fences across +Z, the owner behind: it must vault each one
					local _, cap, zone = zoneOf(zi)
					local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
					local w = world(Vector3.zero, Vector3.zero, nil, cap)
					w.speedMult, w.trickRate = zone, b.rules.trickRate
					local function fences(z: number): { Box }
						local k = math.floor(z / 14)
						local list = {}
						for i = k, k + 2 do
							table.insert(list, box(-1e4, 1e4, i * 14 + 7, i * 14 + 7.6, 2.5))
						end
						return list
					end
					local rng = Random.new(zi)
					local now = 0
					while now < per do
						now += DT
						local boxes = fences(r.pos.Z)
						w.probe, w.hurdle = boxProbe(boxes), boxHurdle(boxes)
						w.owner = Vector3.new(r.pos.X, 0, r.pos.Z - 5)
						w.home, w.boundsCentre = r.pos, r.pos
						CatchLogic.steer(r, "jumper", w, DT, rng)
						each(r, w, now)
					end
				else
					heldChase(fx.arch, zi, per, zi * 10 + #starts, opts, each)
				end
				t.expect(#starts >= 50).toBe(true)
				local gaps = 0
				for i = 2, #starts do
					gaps += starts[i] - starts[i - 1]
				end
				local mean = gaps / (#starts - 1)
				local want = fx.every / b.rules.trickRate
				if math.abs(mean - want) > want * 0.05 then
					error(`zone {b.id} {fx.kind}: mean interval {mean} s, want {want} s`, 0)
				end
			end
		end
	end)

	t.test("ZON-02-AC4 Diggers burrow within 10 studs: hidden 0.8 s, 12 studs in two clear legs with a turn", function()
		local diggers = { dusty_mole = true, cheeky_gopher = true, tunnel_ferret = true, drillhorn = true }
		for _, sp in Pets.list do
			t.expect(Archetypes.twistOf(sp.id) == "dig").toBe(diggers[sp.id] == true)
		end
		for id in diggers do
			t.expect(Pets.byId[id].biome).toBe("amber")
		end
		local amber = Biomes.byId.amber
		local tw = Archetypes.TWISTS.dig
		-- the owner at 8 studs: it digs, hidden for 0.8 s, `dist` studs in two equal legs, each a clear line,
		-- the second turned turnMin-turnMax degrees (rev 167, owner decision 2026-12-10: short but
		-- unpredictable; was a straight 6, then 22)
		t.expect(tw.dist).toBe(12)
		t.expect(tw.turnMin).toBe(50)
		t.expect(tw.turnMax).toBe(100)
		local leg = tw.dist / 2
		local wall = box(-30, 30, 4, 4.6, 10) -- right across its line: it digs aside, never through
		for _, boxes in { {}, { wall } } do
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			local w = world(Vector3.new(0, 0, -8), Vector3.zero, boxProbe(boxes), CatchLogic.speedCap(3))
			w.trickRate, w.twist = amber.rules.trickRate, "dig"
			local rng = Random.new(2)
			local digs: { number } = {}
			local hidden = 0
			local from: Vector3? = nil
			for i = 1, 300 do
				w.owner = r.pos - r.heading * 8
				local before = r.pos
				CatchLogic.steer(r, "heavy", w, DT, rng)
				if r.started == "dig" then
					table.insert(digs, i * DT)
					from = before
					local a = r.act
					t.expect(math.abs(hdist(a.from, a.mid) - leg) < 1e-3).toBe(true) -- (Vector3 is float32)
					t.expect(math.abs(hdist(a.mid, a.to) - leg) < 1e-3).toBe(true)
					-- both lines under the ground are clear (the probe sees no wall on them), and it turns
					local l1 = ((a.mid - a.from) * Vector3.new(1, 0, 1)).Unit
					local l2 = ((a.to - a.mid) * Vector3.new(1, 0, 1)).Unit
					t.expect((w.probe(a.from, l1, leg + BODY)) >= leg + BODY - 1e-6).toBe(true)
					t.expect((w.probe(a.mid, l2, leg + BODY)) >= leg + BODY - 1e-6).toBe(true)
					local turn = math.deg(math.acos(math.clamp(l1:Dot(l2), -1, 1)))
					t.expect(turn >= tw.turnMin - 0.5 and turn <= tw.turnMax + 0.5).toBe(true)
					-- its pop-up is not shown ahead (the chaser follows the mound)
					local _, mark = CatchLogic.state(r)
					t.expect(mark).toBe(nil)
				end
				if r.vanished then
					hidden += 1
				elseif from and hidden > 0 then
					t.expect(math.abs(hidden * DT - tw.hide) <= DT + 1e-6).toBe(true)
					-- up 2 x leg x cos(turn / 2) from where it went down, plus the rest of its tick
					local moved = hdist(from, r.pos)
					local near = 2 * leg * math.cos(math.rad(tw.turnMax) / 2)
					t.expect(moved >= near - 0.5 and moved <= 2 * leg + 16 * DT).toBe(true)
					hidden, from = 0, nil
				end
				t.expect(inside(r.pos, boxes)).toBe(false)
			end
			t.expect(#digs >= 3).toBe(true)
			for i = 2, #digs do
				t.expect(digs[i] - digs[i - 1] >= tw.every / amber.rules.trickRate - DT - 1e-6).toBe(true)
			end
		end
		-- beyond 10 studs it never burrows
		heldChase("heavy", 2, 60, 3, { twist = "dig", gap = 10.5 }, function(r)
			t.expect(r.started ~= "dig").toBe(true)
		end)
	end)

	-- Studio gate 2026-12-05 (CAT-03, owner: no run-stop-run): while their State read "running",
	-- dusty_mole dropped to 6 % of its top speed for 2 ticks and cheeky_gopher to 0 % for 3 ticks.
	-- The tick a dig ended held only the rest of its underground line (a sliver when the server's
	-- step is not exactly 0.1 s), and a dig started at the release came up at speed 0. Server steps
	-- jitter here as Heartbeat does; the chase starts at the release with the owner 6 studs away.
	t.test("gate 2026-12-05: across a dig or a vault a runner in State running keeps 40 % of its top speed", function()
		local amberIndex = 0
		for i, b in Biomes.list do
			if b.id == "amber" then
				amberIndex = i
			end
		end
		local amber, cap, zone = zoneOf(amberIndex)
		-- low fences across the flee line every 14 studs (a Vaulter jumps them, the others go round)
		local fences: { Box } = {}
		for k = 1, 12 do
			local z = 10 + 14 * k
			table.insert(fences, box(-40 + 3 * (k % 3), 40 - 2 * (k % 2), z, z + 0.6, 2.5))
		end
		local diggers = 0
		for sp, twist in Archetypes.TWIST_BY_SPECIES do
			if twist ~= "dig" then
				continue
			end
			diggers += 1
			local arch = Archetypes.forSpecies(Pets.byId[sp]) :: string
			local top = math.min(CatchLogic.TUNING[arch].speed * zone, cap)
			local vaulter = CatchLogic.TUNING[arch].vaultEvery ~= nil
			for _, field in { {}, fences } do
				if #field > 0 and not vaulter then
					continue -- a runner sliding along a fence is CAT-03-AC1's case, not this one
				end
				for seed = 1, 6 do
					local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
					local w = world(Vector3.new(0, 0, -6), Vector3.zero, boxProbe(field), cap)
					w.speedMult, w.trickRate, w.twist = zone, amber.rules.trickRate, "dig"
					w.boundsHalf = Vector2.new(500, 500)
					if #field > 0 then
						w.hurdle = boxHurdle(field)
					end
					local rng = Random.new(seed)
					local jitter = Random.new(100 + seed)
					local digs, ends, worst, at = 0, 0, math.huge, ""
					local now = 0
					while now < 20 do
						local dt = math.clamp(0.1 + jitter:NextNumber(-0.025, 0.025), 0.05, CatchLogic.MAX_STEP)
						now += dt
						local away = if r.speed > 0.5 then r.heading else Vector3.new(0, 0, 1)
						if now > dt then
							w.owner = r.pos - away * 6
						end
						w.home, w.boundsCentre = r.pos, r.pos
						local before, act = r.pos, r.act
						CatchLogic.steer(r, arch, w, dt, rng)
						if r.started == "dig" then
							digs += 1
						end
						if act and r.act ~= act and (act.kind == "dig" or act.kind == "vault") then
							ends += 1
						end
						if CatchLogic.state(r) == "running" then
							local share = hdist(r.pos, before) / dt / top
							if share < worst then
								worst, at =
									share, string.format("%.2f s after %s", now, if act then act.kind else "a run")
							end
						end
					end
					t.expect(digs >= 3).toBe(true)
					t.expect(ends >= 3).toBe(true)
					if worst < 0.4 then
						error(
							`{sp} ({arch}) seed {seed}: {math.floor(worst * 100)} % of top speed in running at {at}`,
							0
						)
					end
				end
			end
		end
		t.expect(diggers >= 4).toBe(true)
	end)

	t.test("ZON-08-AC2 slick ice halves accel and turning; Sliders slide 1 s (2 s on ice), then rise", function()
		local sliders = { snow_penguin = true, walrus_pup = true, comet_seal = true, frost_slime = true } -- rev 148: + Frost Slime
		for _, sp in Pets.list do
			t.expect(Archetypes.twistOf(sp.id) == "slide").toBe(sliders[sp.id] == true)
		end
		for id in sliders do
			t.expect(Pets.byId[id].biome).toBe("polar")
		end
		local polar = Biomes.byId.polar
		local zone = CatchLogic.zoneSpeed(polar.index)
		-- acceleration from a standstill and the turn rate, off and on the ice
		local function measure(slick: boolean): (number, number)
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.new(0, 0, 1))
			r.age, r.speed = 1, 0
			-- (beyond the sprint's burstNear: its own run, not a rev 167 dash)
			local away = Archetypes.byId.runner.tuning.burstNear + 1
			local w = world(Vector3.new(0, 0, -away), Vector3.zero, nil, nil)
			w.speedMult = zone
			w.slick = function()
				return slick
			end
			local rng = Random.new(1)
			CatchLogic.steer(r, "runner", w, DT, rng)
			local accel = r.speed / DT
			-- the owner jumps to its side: the most it can turn in one tick
			local h0 = r.heading
			w.owner = r.pos + Vector3.new(0, 0, 10)
			r.ownerLast = w.owner
			CatchLogic.steer(r, "runner", w, DT, rng)
			local turned = math.acos(math.clamp(h0:Dot(r.heading), -1, 1))
			return accel, turned
		end
		local a0, t0 = measure(false)
		local a1, t1 = measure(true)
		t.expect(math.abs(a1 - a0 * CatchLogic.SLICK) < 1e-6).toBe(true)
		t.expect(math.abs(t1 - t0 * CatchLogic.SLICK) < 1e-6).toBe(true)
		-- the slide: x1.3 for slideFor (slick on a sheet), a third of the turn, then rise at x0.6
		local tw = Archetypes.TWISTS.slide
		for _, onIce in { false, true } do
			local slides: { number } = {}
			local slideTicks, riseTicks = 0, 0
			local runs: { { slide: number, rise: number } } = {}
			heldChase("heavy", polar.index, 200, 8, {
				twist = "slide",
				gap = 8,
				slick = function()
					return onIce
				end,
			}, function(r, _, now)
				if r.started == "slide" then
					table.insert(slides, now)
				end
				local state = CatchLogic.state(r)
				if state == "slide" then
					slideTicks += 1
				elseif state == "rise" then
					riseTicks += 1
				elseif slideTicks > 0 then
					table.insert(runs, { slide = slideTicks, rise = riseTicks })
					slideTicks, riseTicks = 0, 0
				end
			end)
			t.expect(#runs >= 10).toBe(true)
			local want = if onIce then tw.slick else tw.slideFor
			for _, run in runs do
				t.expect(math.abs(run.slide * DT - want) <= DT + 1e-6).toBe(true)
				t.expect(math.abs(run.rise * DT - tw.rise) <= DT + 1e-6).toBe(true)
			end
			for i = 2, #slides do
				-- at most once per interval (less the one step a start may carry, ZON-02-AC3)
				t.expect(slides[i] - slides[i - 1] >= tw.every / polar.rules.trickRate - DT - 1e-6).toBe(true)
			end
		end
		-- no slide without the twist
		heldChase("runner", polar.index, 60, 2, { gap = 8 }, function(r)
			t.expect(r.started ~= "slide").toBe(true)
		end)
	end)

	-- Owner, rev 45 and again 2026-12-04 ("я просив прибрати стрілочку"): no off-screen arrow to the
	-- runner. Codex audit 2026-12-04: the old check exercised a pure helper, not the controller the
	-- player runs; this one reads the live CatchController (Studio: its ModuleScript's Source, which
	-- needs plugin context; offline: the file) and fails on any screen-edge arrow code in it.
	t.test("rev 45 + 2026-12-04: the live CatchController draws no edge arrow to the runner", function()
		local source: string? = nil
		local okStudio, fromStudio = pcall(function()
			local sp = game:GetService("StarterPlayer")
			local client = sp:FindFirstChild("StarterPlayerScripts")
				and sp.StarterPlayerScripts:FindFirstChild("Client")
			local controllers = client and client:FindFirstChild("Controllers")
			local module = controllers and controllers:FindFirstChild("CatchController")
			return if module then (module :: any).Source else nil
		end)
		if okStudio and type(fromStudio) == "string" then
			source = fromStudio
		else
			local okFile, fromFile = pcall(function()
				local fs = (require :: any)("@lune/fs")
				return fs.readFile("src/client/Controllers/CatchController.luau")
			end)
			if okFile and type(fromFile) == "string" then
				source = fromFile
			end
		end
		if not source then
			t.skip("needs the controller source (Studio plugin context or the offline runner)")
		end
		-- code only: comments may tell the arrow's history
		local code = string.gsub(string.gsub(source :: string, "%-%-%[(=*)%[.-%]%1%]", ""), "%-%-[^\n]*", "")
		t.expect(#code > 1000).toBe(true)
		for _, needle in { "MarkerLogic.edge", "ARROW_MARGIN", "WorldToViewportPoint", "WorldToScreenPoint", "Arrow" } do
			t.expect(`{needle}: {string.find(code, needle, 1, true) ~= nil}`).toBe(`{needle}: false`)
		end
		-- and the helper it drew with is gone, so nothing draws one by accident
		t.expect(MarkerLogic.edge).toBe(nil)
		t.expect(MarkerLogic.ARROW_MARGIN).toBe(nil)
		t.expect(EconomyData ~= nil).toBe(true)
	end)
end
