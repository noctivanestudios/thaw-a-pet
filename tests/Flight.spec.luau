--!strict
-- CAT-05-AC1 (spec rev 173, R27 Flight): the flight decision and every flight, stepped over synthetic box
-- geometry (tests/FlightWorld.luau answers the same queries Systems/Catch answers on the live world): ridges
-- 6, 8, 10, 12 and 16 studs tall and 6-30 long, a HazardPool box, a 6-stud no-floor gap, a roof slab over
-- open floor, a secret spot, a U-shaped wall with no way round, the leash and zone edges, a slick sheet, and
-- an owner held at the pet's back. Each rule has its own test, with its boundaries; `checkFlight` holds every
-- landing and arc rule for every flight any test makes. The Systems/Catch wiring (eligibility, the `flight`
-- kill switch, no re-freeze in the air, TrickTop) is a source scan that runs offline only.
-- Offline: lune run tools/sim/run_specs.luau --dom Flight.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local PetLogic = require(Shared.Logic.PetLogic)
local SnapshotLogic = require(Shared.Logic.SnapshotLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Pets = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local FW = require(ServerStorage:WaitForChild("Tests"):WaitForChild("FlightWorld")) :: any

local TW = Archetypes.TWISTS.flight
local X = Vector3.new(1, 0, 0)
local DT = CatchLogic.TICK
local GEAR = 6 -- Coral's expected gear (zone 3): walk speedCap(6) = 25.6

local FLIGHT_SPECIES = {
	"manta_glider",
	"moon_owl",
	"solar_phoenix",
	"ice_wyvern",
	"cloud_crane",
	"seraph_owl",
	"moon_maid",
	"cloud_courier",
	"aurora_princess",
	"sir_briar",
	"moonveil_ray",
	"sundial_mantis",
	"auric_scarab",
	"astrolabe_crane",
	"kilncoil",
	"veiled_eye",
}
local PLAIN = { "hootlet", "honey_queen", "pine_bat", "shrine_sparrow", "glimmeye" }

local function hdist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function close(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- A ridge across +X: its near face `front` studs ahead, `thick` thick, `len` long (centred on z = `z`).
local function ridge(front: number, thick: number, len: number, h: number, z: number?): any
	local c = z or 0
	return FW.box(front, front + thick, c - len / 2, c + len / 2, h)
end

-- One decision from a runner at `at` (default the origin) fleeing along `flee` (default +X), the owner at
-- `owner` (default 8 studs behind it). Returns the act, its log, the world, its queries and the queries made.
local function decide(spec: any, o: { [string]: any }?): (any, any, any, any, number, any)
	local opts: { [string]: any } = o or {}
	local at: Vector3 = opts.at or Vector3.zero
	local w, count, q = FW.world(spec, opts.zone or 3, opts.owner or (at - X * 8), {
		gear = opts.gear or GEAR,
		ownerWalk = opts.ownerWalk,
		home = opts.home,
		boundsCentre = opts.boundsCentre,
		boundsHalf = opts.boundsHalf,
		reach = opts.reach,
	})
	local r = CatchLogic.newRunner(at, opts.flee or X)
	r.speed = opts.speed or 14
	if opts.prep then
		opts.prep(r)
	end
	local n0 = count.n
	local a = CatchLogic.tryFlight(r, TW, w, opts.flee or X, "flyer")
	return a, r.flyLog, w, q, count.n - n0, r
end

-- The XZ distance from (x, z) to a hazard box's footprint.
local function footGap(h: any, pt: Vector3): number
	local l = h.cframe:PointToObjectSpace(Vector3.new(pt.X, h.cframe.Position.Y, pt.Z))
	local dx = math.max(math.abs(l.X) - h.size.X / 2, 0)
	local dz = math.max(math.abs(l.Z) - h.size.Z / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- A leg a player walks from p0 to p1 at floor height y0, judged on the boxes themselves (not the runner's
-- queries): nothing players collide with at knee (1) or head (4.5) height, a body off every hazard box and
-- floor every 0.25 studs.
local function legClear(q: any, p0: Vector3, p1: Vector3, y0: number): boolean
	local d = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z)
	for _, up in { 1, CatchLogic.FLY_HEAD } do
		local o = Vector3.new(p0.X, y0 + up, p0.Z)
		for _, b in q.collide do
			if FW.segBox(o, d, b) then
				return false
			end
		end
	end
	local n = math.max(1, math.ceil(d.Magnitude / 0.25))
	for i = 0, n do
		local pt = p0 + d * (i / n)
		for _, h in q.hazards do
			if footGap(h, pt) < CatchLogic.BODY - 1e-3 then
				return false
			end
		end
		-- floor all along it (a gap is no walk)
		if q.floor(pt.X, pt.Z, y0 + 2) == nil then
			return false
		end
	end
	return true
end

-- The side route from the rule's own words (GAME_SPEC R27): round one end of the span 6, 10, 14 or 18 studs
-- off the flight line (nearest first, either side), from the owner to beside the span's near side, along it
-- to beside its far side, then on to the landing; every leg clear, floor at both turns, at most 2.0 s at
-- walkOf. The length of the first such way (nil: none).
local function sideRoute(a: any, w: any, q: any): number?
	local dir: Vector3 = a.dir
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local y0 = a.from.Y
	local owner = Vector3.new(w.owner.X, y0, w.owner.Z)
	local start = Vector3.new(a.start.X, y0, a.start.Z)
	local most = CatchLogic.FLY_ROUTE_TIME * CatchLogic.walkOf(w, "flyer")
	for _, off in { 6, 10, 14, 18 } do
		for _, sgn in { 1, -1 } do
			local pa = start + dir * a.span.front + side * (sgn * off)
			local pb = start + dir * a.span.back + side * (sgn * off)
			local len = hdist(owner, pa) + hdist(pa, pb) + hdist(pb, a.to)
			if
				len <= most + 1e-6
				and q.floor(pa.X, pa.Z, y0 + 2) ~= nil
				and q.floor(pb.X, pb.Z, y0 + 2) ~= nil
				and legClear(q, owner, pa, y0)
				and legClear(q, pa, pb, y0)
				and legClear(q, pb, a.to, y0)
			then
				return len
			end
		end
	end
	return nil
end

-- Every landing and arc rule of CAT-05-AC1 for one flight `a` planned in world `w` (queries `q`; `w.owner`
-- where the owner stood when it was planned): a list of the rules it breaks (empty: none).
local function checkFlight(a: any, w: any, q: any): { string }
	local bad: { string } = {}
	local from, to = a.from :: Vector3, a.to :: Vector3
	local L = hdist(from, to)
	if L < CatchLogic.FLY_LAND_MIN - 1e-6 or L > CatchLogic.FLY_LAND_MAX + 1e-6 then
		table.insert(bad, `length {L}`)
	end
	-- walkable floor at the landing, never more than CLIMB over the zone floor
	local g = q.ground(to.X, to.Z, to.Y + 20)
	if g == nil or math.abs(g - to.Y) > 1e-6 or to.Y > (w.floorY or 0) + CatchLogic.CLIMB + 1e-6 then
		table.insert(bad, `floor {g} at {to}`)
	end
	for _, b in w.noLand do
		if CatchLogic.boxGap(b, to) < CatchLogic.BODY - 1e-6 then
			table.insert(bad, "on a drift")
		end
	end
	-- a body's room, open above to the peak + 4
	local top = a.top + CatchLogic.FLY_OPEN
	local column = Vector3.new(2 * CatchLogic.BODY, top - to.Y - 0.3, 2 * CatchLogic.BODY)
	local centre = Vector3.new(to.X, (to.Y + 0.3 + top) / 2, to.Z)
	for _, b in q.collide do
		if
			centre.X + column.X / 2 > b.lo.X
			and centre.X - column.X / 2 < b.hi.X
			and centre.Y + column.Y / 2 > b.lo.Y
			and centre.Y - column.Y / 2 < b.hi.Y
			and centre.Z + column.Z / 2 > b.lo.Z
			and centre.Z - column.Z / 2 < b.hi.Z
		then
			table.insert(bad, "no room or covered above the landing")
		end
	end
	-- inside the leash and the zone, EDGE_KEEP (x the chase space) inside their edges
	if CatchLogic.room(to, w) < CatchLogic.EDGE_KEEP * (w.space or 1) - 1e-6 then
		table.insert(bad, `edge {CatchLogic.room(to, w)}`)
	end
	for _, h in w.hazards do
		if CatchLogic.boxGap(h, to) < CatchLogic.FLY_HAZARD - 1e-6 then
			table.insert(bad, "near the hazard")
		end
	end
	-- the arc: peak at most 14 over the take-off floor, FLY_SECRET from every secret along all of it, and
	-- FLY_CLEAR over everything under it where it is FLY_CLEAR + KNEE_RAY up (it starts and ends on the ground)
	if a.top - from.Y > CatchLogic.FLY_PEAK + 1e-6 then
		table.insert(bad, `peak {a.top - from.Y}`)
	end
	for i = 0, 100 do
		local k = i / 100
		local p = CatchLogic.flyAt(from, to, a.height, k)
		for _, s in w.secrets do
			if hdist(p, s) < CatchLogic.FLY_SECRET - 1e-6 then
				table.insert(bad, `secret at k {k}`)
			end
		end
		local over = p.Y - from:Lerp(to, k).Y
		if k >= 0.1 and k <= 0.9 and over >= CatchLogic.FLY_CLEAR + CatchLogic.KNEE_RAY then
			for _, b in q.collide do
				if p.X >= b.lo.X and p.X <= b.hi.X and p.Z >= b.lo.Z and p.Z <= b.hi.Z then
					local under = b.hi.Y <= p.Y
					if under and p.Y - b.hi.Y < CatchLogic.FLY_CLEAR - 1e-6 then
						table.insert(bad, `arc {p.Y - b.hi.Y} over a box at k {k}`)
					elseif not under and b.lo.Y < p.Y + CatchLogic.FLY_BODY_RAY then
						table.insert(bad, `arc through a box at k {k}`)
					end
				end
			end
		end
	end
	-- air time, and no second covers more than walkOf + TRICK_OVER
	local walk = CatchLogic.walkOf(w, "flyer")
	local air = math.max(CatchLogic.FLY_AIR_MIN + CatchLogic.FLY_AIR_PER * L, L / (walk + CatchLogic.TRICK_OVER))
	if not close(a.air, air, 1e-6) or a.air > CatchLogic.FLY_AIR_MAX + 1e-6 then
		table.insert(bad, `air {a.air} (want {air})`)
	end
	if L / a.air > walk + CatchLogic.TRICK_OVER + 1e-6 then
		table.insert(bad, `speed {L / a.air}`)
	end
	-- the side route: worth it and fair, recomputed from the rule over the boxes (gap spans: by the runner's
	-- own figure); the straight line from the owner blocked
	if not close(a.straight, hdist(w.owner, to), 1e-3) then
		table.insert(bad, `straight {a.straight}, the owner stands {hdist(w.owner, to)} away`)
	end
	if legClear(q, Vector3.new(w.owner.X, from.Y, w.owner.Z), to, from.Y) then
		table.insert(bad, "the straight line is open")
	end
	if a.span and a.span.kind ~= "gap" then
		local want = sideRoute(a, w, q)
		if want == nil then
			table.insert(bad, "no clear side route")
		elseif not close(want, a.route, 1e-3) then
			table.insert(bad, `route {a.route}, the rule gives {want}`)
		end
	end
	if a.route < a.straight + CatchLogic.FLY_ROUTE_EXTRA - 1e-6 then
		table.insert(bad, `route {a.route} not 8 over {a.straight}`)
	end
	if a.route > CatchLogic.FLY_ROUTE_TIME * walk + 1e-6 then
		table.insert(bad, `route {a.route} over {CatchLogic.FLY_ROUTE_TIME * walk}`)
	end
	return bad
end

local function ok(a: any, w: any, q: any): string
	local bad = checkFlight(a, w, q)
	return if #bad == 0 then "ok" else table.concat(bad, "; ")
end

-- A steered chase: the runner from `start` fleeing +X, the owner held `gap` studs at its back (where it last
-- stood on the ground while it flies), home following the runner (no leash) unless `home` is given. Calls
-- `each(r, w, q)` after every tick; returns the runner, the world and its queries.
local function chase(spec: any, o: { [string]: any }?): (any, any, any)
	local opts: { [string]: any } = o or {}
	local start: Vector3 = opts.start or Vector3.zero
	local gap = opts.gap or 8
	local w, _, q = FW.world(spec, opts.zone or 3, start - X * gap, {
		gear = opts.gear or GEAR,
		trickRate = opts.trickRate,
		twist = opts.twist,
		decide = opts.decide,
		reach = opts.reach,
	})
	local r = CatchLogic.newRunner(start, X)
	local rng = Random.new(opts.seed or 1)
	for _ = 1, opts.ticks or 300 do
		if opts.before then
			opts.before(r, w)
		end
		if not (r.act and r.act.kind == "fly" and r.act.stage ~= "land") then
			local h = Vector3.new(r.heading.X, 0, r.heading.Z)
			h = if h.Magnitude > 1e-6 then h.Unit else X
			w.owner = Vector3.new(r.pos.X, 0, r.pos.Z) - h * gap
		end
		if not opts.home then
			w.home = Vector3.new(r.pos.X, 0, r.pos.Z)
		end
		CatchLogic.steer(r, "flyer", w, DT, rng)
		if opts.each and opts.each(r, w, q) == false then
			break
		end
	end
	return r, w, q
end

-- A corridor 40 studs wide (walls 16 tall) with 9-stud ridges 24 long across it every `every` studs: an
-- 8-stud way round each end, so a ridge met square on is worth flying and fair to go round.
local function corridor(every: number?): any
	local solids = {}
	for k = 1, 40 do
		table.insert(solids, ridge((every or 30) * k, 4, 24, 9))
	end
	table.insert(solids, FW.box(-1200, 1200, 20, 22, 16))
	table.insert(solids, FW.box(-1200, 1200, -22, -20, 16))
	return { solids = solids }
end

return function(t: any)
	t.test("Kilncoil banks into a ridge crossing, holds its tail clear through landing and levels out", function()
		-- Forge gear 20 seed 1, x=18..22, y=9. Vertical probes at the lower Firebox and
		-- Pilot edges of a 15.6-stud Core specimen, relative to the bottom-centre pivot.
		for _, hz in { 10, 30, 60 } do
			local dt, pitch, lift = 1 / hz, 0, 0
			local previous, frames = "", 0
			local function step(state: string, seconds: number, vy: number)
				if state ~= previous then
					previous, frames = state, 0
				end
				for _ = 1, math.round(seconds * hz) do
					pitch, lift = PetLogic.coilBank(pitch, state, frames / hz, vy * dt, dt, 15.6)
					frames += 1
				end
			end
			local function at(y: number, z: number): number
				return lift + y * math.cos(pitch) - z * math.sin(pitch)
			end
			step("flyTell", 0.4, 0)
			step("fly", 0.2, 0) -- sampled rise trails the replicated tell
			t.expect(3.15 + at(1.5, -7.6) > 9).toBe(true)
			step("fly", 0.6, 20)
			step("fly", 0.1, 0)
			t.expect(pitch > 0 and pitch < math.rad(12)).toBe(true)
			step("fly", 0.3, -34)
			t.expect(3.85 + at(5.6, 7) > 9).toBe(true)
			step("land", 0.3, 0)
			t.expect(1.1 + at(5.6, 7) > 9).toBe(true)
			t.expect(1.1 + at(1.5, -7.6) > 0).toBe(true)
			step("running", 0.8, 0)
			t.expect(pitch).toBe(0)
			t.expect(lift).toBe(0)
		end
	end)

	-- species and the gate ---------------------------------------------------------------------------

	t.test("CAT-05-AC1 the flight species: Flyers, Rare and up, zones 3-8; plain Flyers never fly", function()
		local seen: { [string]: boolean } = {}
		for _, sp in Pets.list do
			if Archetypes.twistOf(sp.id) == "flight" then
				seen[sp.id] = true
				t.expect(`{sp.id} {Archetypes.forSpecies(sp)}`).toBe(`{sp.id} flyer`)
				t.expect(`{sp.id} rare+ {Rarities.byId[sp.rarity].tier >= Rarities.byId.rare.tier}`)
					.toBe(`{sp.id} rare+ true`)
				t.expect(`{sp.id} zone 3+ {Biomes.byId[sp.biome].index >= CatchLogic.FLY_ZONE_MIN}`)
					.toBe(`{sp.id} zone 3+ true`)
			end
		end
		for _, id in FLIGHT_SPECIES do
			t.expect(`{id} {seen[id] == true}`).toBe(`{id} true`)
			seen[id] = nil
		end
		t.expect(next(seen)).toBe(nil) -- no unlisted species
		for _, id in PLAIN do
			t.expect(Pets.byId[id] ~= nil).toBe(true)
			t.expect(`{id} {Archetypes.twistOf(id) == "flight"}`).toBe(`{id} false`)
		end
		-- the numbers the spec fixes
		t.expect(`{TW.every} {TW.near} {TW.cap} {TW.retry} {TW.tell} {TW.tellMult} {TW.landFor} {TW.landMult}`)
			.toBe("7 3 3 0.5 0.4 0.3 0.4 0.5")
	end)

	t.test(
		"CAT-05-AC1 flightAllowed: zones 3-8 (the Heartwood is zone 8's), blocks in their zone, 25+ catches",
		function()
			for zi = 1, 8 do
				t.expect(`{zi} {CatchLogic.flightAllowed(zi, true, 25)}`).toBe(`{zi} {zi >= 3}`)
				t.expect(`{zi} {CatchLogic.flightAllowed(zi, true, 24)}`).toBe(`{zi} false`)
				t.expect(`{zi} {CatchLogic.flightAllowed(zi, false, 100)}`).toBe(`{zi} false`)
			end
			t.expect(CatchLogic.flightAllowed(8, true, 1000)).toBe(true)
			t.expect(CatchLogic.flightAllowed(0, true, 1000)).toBe(false)
			-- a plain world (no twist) never flies, even with a flight in reach
			local r = chase(corridor(), { twist = false, ticks = 200 })
			t.expect(r.flights).toBe(0)
			t.expect(r.flyLog).toBe(nil)
		end
	)

	-- the span ------------------------------------------------------------------------------------

	t.test("CAT-05-AC1 spans: taller than 7.5 and at most 12; never over the 6-stud or the 16-stud ridge", function()
		local function lines(h: number): string
			local _, log = decide({ solids = { ridge(8, 4, 20, h) } })
			return log.lines[1]
		end
		t.expect(lines(6)).toBe("low")
		t.expect(lines(7.4)).toBe("low")
		t.expect(lines(7.5)).toBe("low")
		t.expect(lines(12.05)).toBe("too tall")
		t.expect(lines(16)).toBe("too tall")
		t.expect(lines(12.2)).toBe("too tall")
		for _, h in { 7.55, 7.6, 8, 10, 12 } do
			local _, log = decide({ solids = { ridge(8, 4, 20, h) } })
			t.expect(`{h} {log.span ~= nil and log.span.kind}`).toBe(`{h} wall`)
			t.expect(`{h} top {log.span and close(log.span.top, h, 1e-6)}`).toBe(`{h} top true`)
		end
		-- flights over 8 and 10, every rule held; none over 6 or 16, nor over 12 (its arc would need 14.25)
		for _, h in { 7.55, 8, 10 } do
			local a, _, w, q = decide({ solids = { ridge(8, 4, 20, h) } })
			t.expect(`{h} {a ~= nil}`).toBe(`{h} true`)
			if a then
				t.expect(`{h} {ok(a, w, q)}`).toBe(`{h} ok`)
				t.expect(a.span.kind).toBe("wall")
			end
		end
		for _, h in { 6, 12, 16 } do
			for _, len in { 6, 12, 20, 30 } do
				local a = decide({ solids = { ridge(8, 4, len, h) } })
				t.expect(`{h}/{len} {a == nil}`).toBe(`{h}/{len} true`)
			end
		end
	end)

	t.test("CAT-05-AC1 the stored landing stays within 28 studs after Vector3 rounding", function()
		local x = 2.331
		local a, log, w, q, queries = decide({ solids = { ridge(x + 11.8, 4, 22, 8.5) } }, {
			at = X * x,
			ownerWalk = 32,
		})
		t.expect(if a then ok(a, w, q) else table.concat(log.tried, ",")).toBe("ok")
		if a then
			local distance = math.abs(a.to.X - a.from.X)
			t.expect(distance > 27.999 and distance <= 28).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 the eased climb clears a high ridge and reaches the farther landing", function()
		-- At speed 14 the tell covers 1.68 studs. The ridge lies 5..9 studs past take-off.
		local a, log, w, q, queries = decide({ solids = { ridge(6.68, 4, 20, 10.9) } })
		t.expect(CatchLogic.flyPeak(5, 9, 16, 10.9, 0) <= CatchLogic.FLY_PEAK).toBe(true)
		t.expect(CatchLogic.flyPeak(5, 9, 12, 10.9, 0) > CatchLogic.FLY_PEAK).toBe(true)
		t.expect(if a then ok(a, w, q) else table.concat(log.tried, ",")).toBe("ok")
		if a then
			t.expect(close(hdist(a.from, a.to), 16, 0.01)).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a narrow landing window between two four-stud samples", function()
		local a, log, w, q, queries = decide({ solids = { ridge(5.93, 5.5, 20, 10.9) } })
		t.expect(CatchLogic.flyPeak(4.25, 9.75, 16, 10.9, 0) > CatchLogic.FLY_PEAK).toBe(true)
		t.expect(CatchLogic.flyPeak(4.25, 9.75, 12, 10.9, 0) > CatchLogic.FLY_PEAK).toBe(true)
		t.expect(CatchLogic.flyPeak(4.25, 9.75, 14, 10.9, 0) <= CatchLogic.FLY_PEAK).toBe(true)
		t.expect(if a then ok(a, w, q) else table.concat(log.tried, ",")).toBe("ok")
		if a then
			t.expect(close(hdist(a.from, a.to), 14, 0.01)).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a second ridge beyond landing range cannot hide a crossing", function()
		local first = ridge(8, 4, 20, 9)
		local solo = decide({ solids = { first } })
		t.expect(solo ~= nil).toBe(true)
		local a, log, w, q, queries = decide({ solids = { first, ridge(34, 4, 60, 9) } })
		t.expect(if a then ok(a, w, q) else `missed {log.why}`).toBe("ok")
		if a and solo then
			t.expect(hdist(a.to, solo.to) < 0.01).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a runner can land before a second ridge within range", function()
		local a, log, w, q = decide({ solids = { ridge(8, 4, 20, 8), ridge(27, 4, 60, 9) } })
		t.expect(if a then ok(a, w, q) else `missed {log.why}`).toBe("ok")
		if a then
			t.expect(a.to.X > 12 and a.to.X < 27).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a tall second wall leaves one body of clearance at the landing", function()
		local spec = { solids = { ridge(10, 4, 24, 9), ridge(20.5, 2, 120, 17) } }
		local a, log, w, q, queries = decide(spec, { zone = 8, gear = 21, speed = 24 })
		t.expect(if a then ok(a, w, q) else table.concat(log.tried, ",")).toBe("ok")
		if a then
			t.expect(close(20.5 - a.to.X, CatchLogic.BODY, 0.01)).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 shorter landing can earn the detour inside the same three attempts", function()
		local a, log, w, q, queries = decide({ solids = { ridge(10, 4, 16, 8) } }, { zone = 8, gear = 21, speed = 24 })
		t.expect(if a then ok(a, w, q) else table.concat(log.tried, ",")).toBe("ok")
		if a then
			t.expect(close(hdist(a.from, a.to), 16, 0.01)).toBe(true)
			t.expect(queries <= 64).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 spans start within 12 studs on the flee line or 25 degrees either side", function()
		-- its front at 12 (minus the knee probe's own reach): a span; at 12.5: none on that line
		local _, log12 = decide({ solids = { ridge(12, 4, 24, 9) } })
		t.expect(log12.lines[1] ~= "no span").toBe(true)
		local _, log13 = decide({ solids = { ridge(12.5, 4, 24, 9) } })
		t.expect(log13.lines[1]).toBe("no span")
		-- a ridge only on the +25 degree line: a flight along it; at 40 degrees: none
		-- the ridge square to +X, 11.2 studs out; the runner flees 25 degrees off +X, so its flee line meets the
		-- ridge 12.36 out (no span within 12) and only its +25 degree line meets it within 12
		local function off(deg: number): Vector3
			return Vector3.new(math.cos(math.rad(deg)), 0, math.sin(math.rad(deg)))
		end
		local wall = { solids = { ridge(11.2, 4, 22, 9) } }
		local a25, log25, w25, q25 = decide(wall, { flee = off(-25) })
		t.expect(log25.lines[1]).toBe("no span")
		t.expect(a25 ~= nil).toBe(true)
		if a25 then
			t.expect(close(a25.dir.X, 1, 1e-6)).toBe(true) -- along the line 25 degrees off its flee line
			t.expect(ok(a25, w25, q25)).toBe("ok")
		end
		-- fleeing 40 degrees off: its 25-degree line meets the ridge (front 12) 12.42 out: no span on any line
		local a40, log40 = decide({ solids = { ridge(12, 4, 22, 9) } }, { flee = off(-40) })
		t.expect(a40).toBe(nil)
		t.expect(`{log40.lines[1]} {log40.lines[2]} {log40.lines[3]}`).toBe("no span no span no span")
	end)

	t.test("CAT-05-AC1 a HazardPool box and a 6-stud no-floor gap are spans; a 3-stud gap is not", function()
		-- the molten pool: a 12-stud box in a pit (no floor over its footprint)
		-- 12 along the line, 20 across: the way round at 14 off is worth it (offset 10 brushes the pool)
		local pool = { cframe = CFrame.new(14, -1, 0), size = Vector3.new(12, 2, 20) }
		local a, log, w, q = decide({ hazards = { pool } })
		t.expect(log.span and log.span.kind).toBe("hazard")
		t.expect(a ~= nil).toBe(true)
		if a then
			t.expect(ok(a, w, q)).toBe("ok")
			t.expect(CatchLogic.boxGap(pool, a.to) >= CatchLogic.FLY_HAZARD).toBe(true)
		end
		-- a 6-stud trench with no floor (long: no way round close by)
		local g6, logG6, wG6, qG6 = decide({ holes = { FW.rect(8, 14, -14, 14) } })
		t.expect(logG6.span and logG6.span.kind).toBe("gap")
		t.expect(g6 ~= nil).toBe(true)
		if g6 then
			t.expect(ok(g6, wG6, qG6)).toBe("ok")
			-- each edge to within 3/4 of a 3-stud sample step (the trench runs 8 to 14 from the runner)
			t.expect(close(g6.span.front, 8, 0.75 + 1e-6)).toBe(true)
			t.expect(close(g6.span.back, 14, 0.75 + 1e-6)).toBe(true)
		end
		local _, logG3 = decide({ holes = { FW.rect(8, 11, -14, 14) } })
		t.expect(logG3.lines[1] == "short gap" or logG3.lines[1] == "no span").toBe(true)
		-- whatever its place between the 3-stud samples: a 3.9-stud gap square to the flee line is never a
		-- span on it, a 6-stud one always is
		for k = 0, 11 do
			local x0 = 6 + k * 0.25
			local _, l39 = decide({ holes = { FW.rect(x0, x0 + 3.9, -14, 14) } })
			local why39 = l39.lines[1]
			t.expect(`{x0} {why39 == "short gap" or why39 == "no span"}`).toBe(`{x0} true`)
			local _, l6 = decide({ holes = { FW.rect(x0, x0 + 6, -14, 14) } })
			local why6 = l6.lines[1]
			t.expect(`{x0} {why6 ~= "short gap" and why6 ~= "no span" and why6 ~= "no far side"}`).toBe(`{x0} true`)
		end
		-- floor a little lower (within FLY_DROP) is floor: no span
		local _, logStep = decide({ holes = {} })
		t.expect(logStep.lines[1]).toBe("no span")
	end)

	t.test("CAT-05-AC1 the first missing floor must be within 12 studs, even between sample points", function()
		local limit = CatchLogic.FLY_AHEAD
		local outside, log = decide({ holes = { FW.rect(limit + 0.1, limit + 6.1, -10, 10) } }, { ownerWalk = 36 })
		t.expect(log.lines[1]).toBe("no span")
		t.expect(outside == nil).toBe(true)
		local inside, before = decide({ holes = { FW.rect(limit - 0.1, limit + 5.9, -10, 10) } }, { ownerWalk = 36 })
		t.expect(before.span and before.span.kind).toBe("gap")
		t.expect(inside ~= nil).toBe(true)
	end)

	-- fairness ------------------------------------------------------------------------------------

	t.test("CAT-05-AC1 a separate floor gap or an off-grid secret rules out a ridge route", function()
		local base = ridge(8, 4, 20, 9)
		local holes = { FW.rect(13, 19, -100, 100) }
		local a = decide({ solids = { base }, holes = holes })
		t.expect(a).toBe(nil)
		local thin = decide({ solids = { base }, holes = { FW.rect(2.8, 5.2, -100, 100) } })
		t.expect(thin).toBe(nil)
		local b = decide({ solids = { base }, secrets = { Vector3.new(12.68, 0, 9.99) } })
		t.expect(b).toBe(nil)
	end)

	t.test("CAT-05-AC1 side route: 8+ longer than straight, at most 2.0 s at walkOf; no way round, none", function()
		-- a 20-long ridge: the way round is worth it and fair
		local a, _, w, q = decide({ solids = { ridge(8, 4, 20, 9) } })
		t.expect(a ~= nil).toBe(true)
		if a then
			t.expect(ok(a, w, q)).toBe("ok")
		end
		-- a short ridge: going round is easy (not 8 longer): no flight; a 12-long one round its 10-off way is
		-- (only just) worth it: any flight keeps every rule
		local short = decide({ solids = { ridge(8, 4, 6, 9) } })
		t.expect(short).toBe(nil)
		local mid, _, wm, qm = decide({ solids = { ridge(8, 4, 12, 9) } })
		if mid then
			t.expect(ok(mid, wm, qm)).toBe("ok")
		end
		-- the U: the front wall and its arms reach back past the owner, so no side route clears it
		local u = {
			solids = {
				ridge(8, 4, 26, 9),
				FW.box(-20, 12, 13, 15, 9),
				FW.box(-20, 12, -15, -13, 9),
			},
		}
		local au, logU = decide(u)
		t.expect(au).toBe(nil)
		t.expect(logU.span ~= nil).toBe(true) -- it saw the span and found no way round
		-- a 3-levels-behind owner (walk speedCap(3)) gets the nearer landing or none
		for _, len in { 18, 20, 22, 24 } do
			for _, ow in { 6, 8, 10 } do
				local spec = { solids = { ridge(8, 4, len, 9) } }
				local geared = decide(spec, { owner = -X * ow })
				local behind, _, wb, qb = decide(spec, { owner = -X * ow, ownerWalk = CatchLogic.speedCap(GEAR - 3) })
				if behind then
					t.expect(`{len}/{ow} {ok(behind, wb, qb)}`).toBe(`{len}/{ow} ok`)
					t.expect(geared ~= nil).toBe(true)
					if geared then
						t.expect(hdist(behind.from, behind.to) <= hdist(geared.from, geared.to) + 1e-6).toBe(true)
					end
				end
			end
		end
	end)

	-- the landing ---------------------------------------------------------------------------------

	t.test(
		"CAT-05-AC1 landing: walkable, never a drift, prop, roof or ledge over 2; room, edges, open above",
		function()
			local base = ridge(8, 4, 20, 9)
			local free = decide({ solids = { base } })
			t.expect(free ~= nil).toBe(true)
			local far = free.to
			-- each in turn where the free flight landed: the flight lands elsewhere (every rule held) or not at all
			local cases = {
				drift = { solids = { base }, drifts = { FW.box(far.X - 3, far.X + 3, far.Z - 3, far.Z + 3, 0.8) } },
				prop = { solids = { base, FW.box(far.X - 1, far.X + 1, far.Z - 1, far.Z + 1, 3) } },
				roof = { solids = { base, FW.box(far.X - 6, far.X + 30, -30, 30, 7, 6) } },
				ledge = { solids = { base }, ledges = { FW.box(far.X - 4, far.X + 30, -30, 30, 3) } },
				beam = { solids = { base, FW.box(far.X - 2, far.X + 2, -30, 30, 16, 15.5) } },
				slick = { solids = { base }, slick = { FW.rect(far.X - 6, far.X + 6, -10, 10) } },
			}
			for name, spec in cases do
				local a, _, w, q = decide(spec)
				if a then
					t.expect(`{name} {ok(a, w, q)}`).toBe(`{name} ok`)
				end
				if name == "drift" or name == "prop" or name == "roof" or name == "ledge" then
					t.expect(`{name} moved {a == nil or hdist(a.to, far) > 1}`).toBe(`{name} moved true`)
				end
				if name == "slick" then
					-- a slick sheet is walkable: the same landing
					t.expect(`slick {a ~= nil and hdist(a.to, far) < 1e-6}`).toBe("slick true")
				end
			end
			-- a ledge up to 2 studs over the zone floor is floor; 2.5 is not
			local low = decide({ solids = { base }, ledges = { FW.box(far.X - 4, far.X + 30, -30, 30, 1.5) } })
			t.expect(low ~= nil and close(low.to.Y, 1.5, 1e-6)).toBe(true)
			-- the leash: home 30 studs behind, so the far landings fall outside 45 - 5
			local leashed, _, wl, ql = decide({ solids = { base } }, { home = Vector3.new(-12, 0, 0) })
			if leashed then
				t.expect(ok(leashed, wl, ql)).toBe("ok")
				t.expect(CatchLogic.room(leashed.to, wl) >= CatchLogic.EDGE_KEEP).toBe(true)
			end
			t.expect(
				leashed == nil or hdist(leashed.to, Vector3.new(-12, 0, 0)) <= CatchLogic.LEASH - CatchLogic.EDGE_KEEP
			)
				.toBe(true)
			-- the zone: its edge 30 studs ahead
			local zoned, _, wz, qz = decide(
				{ solids = { base } },
				{ boundsCentre = Vector3.zero, boundsHalf = Vector2.new(30, 300) }
			)
			t.expect(zoned == nil or zoned.to.X <= 30 - CatchLogic.EDGE_KEEP + 1e-6).toBe(true)
			if zoned then
				t.expect(ok(zoned, wz, qz)).toBe("ok")
			end
		end
	)

	t.test("CAT-05-AC1 never within 10 studs of a secret along the whole arc, 6 of the hazard box", function()
		local base = ridge(8, 4, 20, 9)
		local free = decide({ solids = { base } })
		t.expect(free ~= nil).toBe(true)
		for _, off in { Vector3.zero, Vector3.new(0, 0, 6), Vector3.new(-8, 0, 0), Vector3.new(6, 0, 0) } do
			local spot = free.to + off
			local a, _, w, q = decide({ solids = { base }, secrets = { spot } })
			if a then
				t.expect(ok(a, w, q)).toBe("ok")
			end
		end
		-- a secret beside the arc's middle: no flight along that line passes within 10
		local mid = (free.from + free.to) / 2
		local a, _, w, q = decide({ solids = { base }, secrets = { mid + Vector3.new(0, 0, 9) } })
		if a then
			t.expect(ok(a, w, q)).toBe("ok")
		end
		-- a hazard box beside the landing
		local pool = { cframe = CFrame.new(free.to.X + 6, -1, free.to.Z), size = Vector3.new(6, 2, 6) }
		local h, _, wh, qh = decide({ solids = { base }, hazards = { pool } })
		if h then
			t.expect(ok(h, wh, qh)).toBe("ok")
		end
	end)

	t.test(
		"CAT-05-AC1 arcs: clear everything by 2, peak at most 14, air max(0.9 + 0.02 L, L / (walkOf + 8))",
		function()
			local n, bad = 0, {}
			for _, h in { 7.6, 8, 9, 10, 11, 11.5 } do
				for _, thick in { 3, 4.5, 6 } do
					for _, front in { 4, 6, 9, 12 } do
						for _, len in { 16, 20, 24 } do
							for _, ow in { 5, 9, 12 } do
								local a, _, w, q = decide(
									{ solids = { ridge(front, thick, len, h) } },
									{ owner = -X * ow }
								)
								if a then
									n += 1
									local why = ok(a, w, q)
									if why ~= "ok" then
										table.insert(bad, `{h}/{thick}/{front}/{len}/{ow}: {why}`)
									end
								end
							end
						end
					end
				end
			end
			t.expect(n >= 40).toBe(true) -- enough flights to mean something
			t.expect(#bad == 0 and "ok" or table.concat(bad, "\n")).toBe("ok")
			-- the air formula at its ends
			t.expect(close(CatchLogic.flyAir(10, 25.6), 1.1, 1e-9)).toBe(true)
			t.expect(close(CatchLogic.flyAir(28, 25.6), 1.46, 1e-9)).toBe(true)
			t.expect(close(CatchLogic.flyAir(28, 8), 28 / 16, 1e-9)).toBe(true) -- slower than 1.6: a nearer landing
			-- a slow owner: L / (walkOf + 8) over 1.6 s is never chosen
			local slow, _, ws, qs = decide({ solids = { ridge(8, 4, 20, 9) } }, { gear = 0, ownerWalk = 16 })
			if slow then
				t.expect(ok(slow, ws, qs)).toBe("ok")
			end
		end
	)

	t.test(
		"CAT-05-AC1 a rising flyer glides over cover without speeding up the descent or exceeding walk + 8",
		function()
			local worstStep, worstSpeed = 0, 0
			for _, walk in { 8, 16, 25.6, 35.2, 49.6, 64 } do
				for length = 10, 28 do
					local air = CatchLogic.flyAir(length, walk)
					if air > CatchLogic.FLY_AIR_MAX then
						continue
					end
					local delay = CatchLogic.flyDelay(length, walk, air)
					local prev = 0
					local endRise = CatchLogic.FLY_RISE + delay
					t.expect(close(CatchLogic.flyProgress(endRise, delay), CatchLogic.FLY_RISE, 1e-8)).toBe(true)
					for i = 1, 500 do
						local k = i / 500
						local along, rate = CatchLogic.flyProgress(k, delay)
						if along <= prev or along > k + 1e-8 or rate <= 0 then
							error(`invalid flight progress {along} at {k}, walk {walk}, length {length}`)
						end
						if k >= 1 - CatchLogic.FLY_RISE and (along ~= k or rate ~= 1) then
							error("descent timing changed")
						end
						local limit = walk + CatchLogic.TRICK_OVER
						worstSpeed = math.max(worstSpeed, rate * length / air - limit)
						worstStep = math.max(worstStep, (along - prev) * 500 * length / air - limit)
						prev = along
					end
				end
			end
			t.expect(worstStep < 1e-6 and worstSpeed < 1e-6).toBe(true)
			t.expect(CatchLogic.flyProgress(0.4, CatchLogic.flyDelay(22, 35.2, 1.34)) < 0.32).toBe(true)
			t.expect(CatchLogic.flyDelay(26, 9, 26 / 17)).toBe(0)
		end
	)

	t.test("CAT-05-AC2 a flight's poses: no two ticks apart more than SnapshotLogic.CUT (no false teleport)", function()
		local worst = 0
		for _, L in { 10, 16, 22, 28 } do
			for _, peak in { 5, 9, 14 } do
				for _, walk in { 16, 25.6, 49.6 } do
					local air = CatchLogic.flyAir(L, walk)
					if air <= CatchLogic.FLY_AIR_MAX then
						local from, to = Vector3.zero, Vector3.new(L, 0, 0)
						local delay = CatchLogic.flyDelay(L, walk, air)
						local steps = math.ceil(air / DT)
						for i = 1, steps do
							local k0 = CatchLogic.flyProgress((i - 1) * DT / air, delay)
							local k1 = CatchLogic.flyProgress(math.min(i * DT / air, 1), delay)
							local a = CatchLogic.flyAt(from, to, peak, k0)
							local b = CatchLogic.flyAt(from, to, peak, k1)
							worst = math.max(worst, (b - a).Magnitude)
						end
					end
				end
			end
		end
		t.expect(worst < SnapshotLogic.CUT - 0.5).toBe(true)
		-- the shape: 0 at both ends, 1 over the middle, eased
		t.expect(CatchLogic.flyShape(0)).toBe(0)
		t.expect(CatchLogic.flyShape(1)).toBe(0)
		t.expect(CatchLogic.flyShape(0.5)).toBe(1)
		t.expect(close(CatchLogic.flyShape(CatchLogic.FLY_RISE / 2), 0.5, 1e-9)).toBe(true)
	end)

	t.test("CAT-05-AC2 the arc probes stay within the clearance margin and lift speed budget", function()
		local peak = CatchLogic.FLY_PEAK
		local ks = CatchLogic.ARC_KS
		for i = 2, #ks do
			local a, b = ks[i - 1], ks[i]
			local x, y = CatchLogic.flyShape(a), CatchLogic.flyShape(b)
			for step = 0, 100 do
				local f = step / 100
				local k = a + f * (b - a)
				local sag = peak * (CatchLogic.flyShape(k) - (x + f * (y - x)))
				t.expect(sag >= -1e-6 and sag < 0.082).toBe(true)
			end
		end
		for i = 0, 1000 do
			local k = i / 1000
			local v = peak * math.abs(CatchLogic.flyShape(k) - CatchLogic.flyShape(k + 0.1 / 1.1))
			t.expect(v < 4.8).toBe(true)
		end
	end)

	-- the CPU caps --------------------------------------------------------------------------------

	t.test("CAT-05-AC1 a decision counts every query, at most 64; at the cap it gives up", function()
		local configs: { any } = {
			{},
			{ solids = { ridge(8, 4, 20, 9) } },
			{ solids = { ridge(8, 4, 30, 9) } },
			{ solids = { ridge(8, 4, 12, 10) } },
			{ holes = { FW.rect(8, 14, -14, 14) } },
			{ hazards = { { cframe = CFrame.new(14, -1, 0), size = Vector3.new(12, 2, 40) } } },
		}
		-- a clutter of posts beside a long ridge: many lines, many checks
		local clutter = { ridge(8, 4, 30, 9) }
		for i = 0, 11 do
			table.insert(clutter, FW.box(20 + i * 2, 21 + i * 2, -20 + i * 3, -19 + i * 3, 3))
		end
		table.insert(configs, { solids = clutter })
		local capped = 0
		for i, spec in configs do
			for _, ow in { 5, 8, 12 } do
				local a, log, w, q, made = decide(spec, { owner = -X * ow })
				t.expect(`{i}/{ow} counted {made == log.queries}`).toBe(`{i}/{ow} counted true`)
				t.expect(`{i}/{ow} at most 64 {log.queries <= CatchLogic.FLY_QUERIES}`).toBe(`{i}/{ow} at most 64 true`)
				if log.capped then
					capped += 1
					t.expect(`{i}/{ow} capped {a}`).toBe(`{i}/{ow} capped nil`)
				end
				if a then
					t.expect(`{i}/{ow} {ok(a, w, q)}`).toBe(`{i}/{ow} ok`)
				end
			end
		end
		t.expect(capped > 0).toBe(true) -- the cap is reached (and holds) somewhere here
		-- no queries without the providers
		local w = FW.world({}, 3, -X * 8, { gear = GEAR })
		w.ray = nil
		local r = CatchLogic.newRunner(Vector3.zero, X)
		t.expect(CatchLogic.tryFlight(r, TW, w, X, "flyer")).toBe(nil)
		t.expect(r.flyLog.queries).toBe(0)
	end)

	t.test("CAT-05-AC1 at most FLY_PER_TICK decisions a tick (World.decide); none while it says no", function()
		local spent = 0
		local r = chase(corridor(), {
			ticks = 200,
			decide = function(): boolean
				spent += 1
				return false
			end,
		})
		t.expect(spent > 0).toBe(true)
		t.expect(r.flyLog).toBe(nil)
		t.expect(r.flights).toBe(0)
		t.expect(CatchLogic.FLY_PER_TICK).toBe(2)
	end)

	t.test("CAT-05-AC1 all 16 ready flyers share the two slots even in fixed player order", function()
		local budget = CatchLogic.newFlightBudget()
		local worlds, last = {}, {}
		for i = 1, 16 do
			worlds[i] = {}
			last[i] = 0
		end
		for step = 1, 40 do
			budget.beginTick()
			local grants = 0
			for i, w in worlds do
				-- Five ticks between decisions. In fixed order the first ten used to take every slot.
				if (last[i] == 0 or step - last[i] >= 5) and budget.request(w) then
					last[i] = step
					grants += 1
				end
				t.expect(step - last[i] < 8).toBe(true)
			end
			t.expect(grants).toBe(2)
		end
	end)

	t.test("CAT-05-AC1 abandoned flight requests expire and duplicate requests spend only one slot", function()
		local budget = CatchLogic.newFlightBudget()
		local a, b = {}, {}
		budget.beginTick()
		t.expect(budget.request(a)).toBe(true)
		t.expect(budget.request(a)).toBe(false)
		t.expect(budget.request(b)).toBe(true)
		for _ = 1, 14 do
			t.expect(budget.request({})).toBe(false)
		end
		budget.beginTick()
		budget.beginTick()
		t.expect(budget.request(b)).toBe(true)
		t.expect(budget.request(a)).toBe(true)
	end)

	-- steered: the tell, the air, the landing, the clocks -------------------------------------------

	t.test(
		"CAT-05-AC1 tell 0.4 s at 0.3 x, state() sends landing, TrickDur, TrickTop; air; landing 0.4 s at 0.5 x",
		function()
			local events: { any } = {}
			local last = "running"
			local sawClimb = false
			local speedAt: { [any]: number } = {} -- its speed as each tell began (the tell runs at tellMult of it)
			chase({ solids = { ridge(8, 4, 20, 9) } }, {
				ticks = 250,
				each = function(r: any): boolean?
					local st, to, top = CatchLogic.state(r)
					if st == "fly" then
						local a = r.act
						local k = 1 - a.left / a.dur
						if math.abs(k - 0.4) < 0.05 then
							local along = hdist(a.from, r.pos) / hdist(a.from, a.to)
							t.expect(along < k - 0.01).toBe(true)
							t.expect(close(along, CatchLogic.flyProgress(k, a.glideDelay), 1e-4)).toBe(true)
							sawClimb = true
						end
					end
					if st ~= last then
						table.insert(events, { st = st, age = r.age, to = to, top = top, act = r.act, pos = r.pos })
						if st == "flyTell" then
							speedAt[r.act] = r.speed
						end
						last = st
					end
					return nil
				end,
			})
			local flew = false
			for i, e in events do
				if e.st == "flyTell" then
					flew = true
					local a = e.act
					-- the landing and the peak go out with the tell (planned as it starts), with its duration
					t.expect(e.to == a.to).toBe(true)
					t.expect(e.top == a.top).toBe(true)
					t.expect(a.dur).toBe(TW.tell)
					-- 0.3 x its speed for 0.4 s
					local run = TW.tell * TW.tellMult * speedAt[a]
					t.expect(close(hdist(a.from, a.start), run, 1e-4)).toBe(true) -- (Vector3 is single precision)
					local nx, nn = events[i + 1], events[i + 2]
					t.expect(nx and nx.st).toBe("fly")
					t.expect(nx and close(nx.age - e.age, TW.tell, DT + 1e-6)).toBe(true)
					t.expect(nx and nx.to == a.to).toBe(true)
					t.expect(nn and nn.st).toBe("land")
					t.expect(nn and close(nn.age - nx.age, a.air, DT + 1e-6)).toBe(true)
					t.expect(nn and nn.to).toBe(nil)
					-- it touched down on its landing
					t.expect(nn and hdist(nn.pos, a.to) < 0.5 * DT * 30).toBe(true)
				end
			end
			t.expect(flew).toBe(true)
			t.expect(sawClimb).toBe(true)
			-- the landing stage: 0.4 s at 0.5 x its run (a runner that just touched down)
			local saw = false
			chase({ solids = { ridge(8, 4, 20, 9) } }, {
				ticks = 250,
				each = function(r: any, w: any): boolean?
					if r.act and r.act.kind == "fly" and r.act.stage == "land" then
						saw = true
						local full = CatchLogic.speed("flyer", r.age, hdist(r.pos, w.owner), w.speedMult, 1)
						t.expect(r.speed <= full * TW.landMult + 1e-6).toBe(true)
					end
					return nil
				end,
			})
			t.expect(saw).toBe(true)
		end
	)

	t.test("The third flight must cross different cover even when landing far from take-off", function()
		local denied = false
		local r = chase({ solids = { ridge(8, 4, 20, 9), ridge(68, 4, 20, 9) } }, {
			ticks = 240,
			before = function(rr: any)
				if rr.act == nil then
					rr.pos = if denied then X * 60 else Vector3.zero
					rr.heading = X
					rr.speed = 14
				end
			end,
			each = function(rr: any): boolean?
				if rr.flyLog and table.find(rr.flyLog.lines, "repeat crossing") then
					denied = true
				end
				if rr.flights == 3 then
					t.expect(denied).toBe(true)
					t.expect(rr.act.from.X > 60).toBe(true)
					return false
				end
				return nil
			end,
		})
		t.expect(r.flights).toBe(3)
	end)

	t.test("CAT-05-AC1 every 7 s / trick rate (within 5 %), at most 3 a chase, none after 25 s", function()
		local solids = {}
		local spacing = 60
		for i = 0, TW.cap do
			table.insert(solids, ridge(i * spacing + 8, 4, 20, 9))
		end
		for _, rate in { 1, 1.5, 3 } do
			local takeoffs: { number } = {}
			local rearmed: { number } = {}
			local r = chase({ solids = solids }, {
				trickRate = rate,
				ticks = 340,
				before = function(rr: any)
					-- Offer the next ridge every ground tick. The timing test keeps
					-- the same runner, clocks and flights across all opportunities.
					if rr.act == nil then
						rr.pos = X * (rr.flights * spacing)
						rr.heading = X
						rr.speed = 14
					end
				end,
				each = function(rr: any): boolean?
					if rr.started == "flight" then
						table.insert(takeoffs, rr.age)
						table.insert(rearmed, rr.twistCd)
					end
					return nil
				end,
			})
			local where = `rate {rate}`
			t.expect(`{where} cap {r.flights}`).toBe(`{where} cap {TW.cap}`)
			t.expect(#takeoffs).toBe(r.flights)
			for i, cd in rearmed do
				-- The clock carries a late tick's overrun, at most one tick.
				t.expect(`{where} rearm {cd <= TW.every / rate + 1e-6 and cd >= TW.every / rate - DT - 1e-6}`)
					.toBe(`{where} rearm true`)
				if i > 1 then
					local gap = takeoffs[i] - takeoffs[i - 1]
					t.expect(`{where} gap {gap >= TW.every / rate * 0.95}`).toBe(`{where} gap true`)
				end
			end
			for _, at in takeoffs do
				t.expect(at < CatchLogic.TIRE_AFTER).toBe(true)
			end
		end
		-- ready: its twist on, the queries there, no act, its clock run down, under the cap, not tired
		local w = FW.world({}, 3, -X * 8, { gear = GEAR })
		local r = CatchLogic.newRunner(Vector3.zero, X)
		t.expect(CatchLogic.flightReady(r, w)).toBe(true)
		r.flights = TW.cap
		t.expect(CatchLogic.flightReady(r, w)).toBe(false)
		r.flights = TW.cap - 1
		r.age = CatchLogic.TIRE_AFTER
		t.expect(CatchLogic.flightReady(r, w)).toBe(false)
		r.age = CatchLogic.TIRE_AFTER - 0.1
		r.twistCd = 0.05
		t.expect(CatchLogic.flightReady(r, w)).toBe(false)
		r.twistCd = 0
		t.expect(CatchLogic.flightReady(r, w)).toBe(true)
		w.twist = nil
		t.expect(CatchLogic.flightReady(r, w)).toBe(false)
		-- tired in a chase: no decision at all
		local tired = chase(corridor(), {
			ticks = 60,
			before = function(rr: any)
				rr.age = math.max(rr.age, CatchLogic.TIRE_AFTER)
			end,
		})
		t.expect(tired.flyLog).toBe(nil)
	end)

	t.test("CAT-05-AC1 never landing within 10 studs of the last take-off within 12 s", function()
		local base = ridge(8, 4, 20, 9)
		local free = decide({ solids = { base } })
		t.expect(free ~= nil).toBe(true)
		-- its last take-off where this landing would be, 11 s ago: that landing is refused
		local a = decide({ solids = { base } }, {
			prep = function(r: any)
				r.age = 20
				r.flyFrom = free.to
				r.flyAt = 9.5
			end,
		})
		t.expect(a == nil or hdist(a.to, free.to) >= CatchLogic.FLY_PING).toBe(true)
		-- 12 s ago: allowed again
		local b = decide({ solids = { base } }, {
			prep = function(r: any)
				r.age = 21.5
				r.flyFrom = free.to
				r.flyAt = 9.5
			end,
		})
		t.expect(b ~= nil and hdist(b.to, free.to) < 1e-6).toBe(true)
	end)

	t.test("CAT-05-AC1 no passing landing: no flight, it runs on and looks again 0.5 s later", function()
		-- the U (no way round) right ahead: every decision finds the span and no landing
		local u = {
			solids = {
				ridge(10, 4, 26, 9),
				FW.box(-200, 14, 13, 15, 9),
				FW.box(-200, 14, -15, -13, 9),
			},
		}
		local ages: { number } = {}
		local lastLog: any = nil
		local r = chase(u, {
			ticks = 40,
			gap = 6,
			home = true,
			each = function(rr: any): boolean?
				if rr.flyLog ~= lastLog then
					lastLog = rr.flyLog
					table.insert(ages, rr.age)
					t.expect(rr.flyLog.why ~= "flight").toBe(true)
				end
				return nil
			end,
		})
		t.expect(r.flights).toBe(0)
		t.expect(#ages >= 4).toBe(true)
		for i = 2, #ages do
			-- every TW.retry s while the owner presses it (a decision on the tick its look-again is up)
			t.expect(ages[i] - ages[i - 1] >= TW.retry - 1e-6).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a carried tell reports only this tick's cover probes", function()
		local a, _, w, _, _, r = decide({ solids = { ridge(8, 4, 20, 9) } })
		t.expect(a ~= nil).toBe(true)
		r.act = a
		r.pullRays = CatchLogic.FLY_PULL_LINES
		local calls = 0
		local ray = w.ray
		w.ray = function(from: Vector3, to: Vector3)
			calls += 1
			return ray(from, to)
		end
		CatchLogic.steer(r, "flyer", w, DT, Random.new(1))
		t.expect(r.act.stage).toBe("tell")
		t.expect(calls).toBe(0)
		t.expect(r.pullRays).toBe(0)
	end)

	t.test("CAT-05-AC1 a previously clear ray does not use a cover probe after the runner moves", function()
		local open, low, tall = table.unpack(CatchLogic.COMPASS, 1, 3)
		local away = (0.9 * low + 0.1 * open).Unit
		local w = FW.world({}, 3, -away * 8, { gear = GEAR })
		local r = CatchLogic.newRunner(Vector3.zero, away)
		r.age, r.speed = 1, 14
		w.decide = function()
			return false
		end
		w.probe = function(_from: Vector3, direction: Vector3, reach: number)
			if direction:Dot(low) > 0.999 and reach >= 12 then
				return 10
			end
			return reach
		end
		w.ray = function(from: Vector3, to: Vector3)
			return if (to - from).Unit:Dot(tall) > 0.999 then 9 else nil
		end
		-- The next tick refreshes the even compass lines. Both odd lines were
		-- sampled one stud earlier. Only line three actually saw an obstacle.
		for k, direction in CatchLogic.COMPASS do
			r.clear[k] = if k == 3 then 10 else r.sense
			r.clearX[k], r.clearZ[k] = -direction.X, -direction.Z
		end
		CatchLogic.steer(r, "flyer", w, DT, Random.new(22))
		t.expect(r.pullRays).toBe(2)
		t.expect(r.pull[3]).toBe(r.sense)
	end)

	t.test("CAT-05-AC1 skip cover the flyer will reach before its next take-off", function()
		local function probes(front: number, delay: number): number
			local w = FW.world({ solids = { ridge(front, 4, 20, 9) } }, 3, -X * 8, { gear = GEAR })
			w.decide = function()
				return false
			end
			local r = CatchLogic.newRunner(Vector3.zero, X)
			r.age, r.speed, r.flyLook = 1, 14, delay
			CatchLogic.steer(r, "flyer", w, DT, Random.new(26))
			return r.pullRays
		end
		-- At 14 studs/s the remaining 0.4 s retry and the tell need 7.28 studs
		-- of travel plus body clearance. A six-stud ridge is already too close.
		t.expect(probes(6, 0.5)).toBe(0)
		t.expect(probes(6, 0) > 0).toBe(true)
		t.expect(probes(12, 0.5) > 0).toBe(true)
	end)

	t.test("CAT-05-AC1 tired flyers keep a dry heading when smoothing would cross the shoreline", function()
		local function turn(flight: boolean, shoreline: boolean): Vector3
			local w = FW.world({}, 7, Vector3.new(-1.4, 0, -10), { gear = GEAR })
			if not flight then
				w.twist = nil
			end
			local samples = 0
			w.slick = function(x: number, z: number)
				samples += 1
				return shoreline and z > 3 and x > 0.1
			end
			local r = CatchLogic.newRunner(Vector3.zero, Vector3.zAxis)
			r.age, r.speed = CatchLogic.TIRE_AFTER, 14
			CatchLogic.steer(r, "flyer", w, DT, Random.new(26))
			t.expect(samples <= 1 + CatchLogic.DRY_TRIES).toBe(true)
			t.expect(r.pullRays).toBe(0)
			return r.line :: Vector3
		end
		local normal = turn(true, false)
		t.expect(normal.X > 0.02).toBe(true)
		t.expect(turn(false, true)).toBe(normal)
		t.expect(turn(true, true)).toBe(Vector3.zAxis)
	end)

	t.test("CAT-05-AC1 a far wall beyond the next retry cannot cancel a close swoop", function()
		local w = FW.world({ solids = { FW.box(36, 40, -18, 18, 18) } }, 7, -X * 4, { gear = 6, space = 2.4 })
		local r = CatchLogic.newRunner(Vector3.zero, X)
		r.age, r.speed = 1, 14
		CatchLogic.steer(r, "flyer", w, DT, Random.new(27))
		t.expect(r.flyLog and r.flyLog.emptyLines).toBe(3)
		t.expect(next(r.pull) ~= nil).toBe(true)
		t.expect(r.started).toBe("zig")
	end)

	t.test("CAT-05-AC1 a rejected crossing leaves the immediate fallback swoop available", function()
		for _, height in { 18, 9 } do
			local w = FW.world({ solids = { FW.box(12, 16, -18, 18, height) } }, 3, -X * 4, { gear = 6 })
			local r = CatchLogic.newRunner(Vector3.zero, X)
			r.age, r.speed = 1, 14
			CatchLogic.steer(r, "flyer", w, DT, Random.new(27))
			t.expect(r.flights).toBe(0)
			t.expect(r.flyLog and r.flyLog.lines[1]).toBe(if height == 18 then "too tall" else "no way round")
			t.expect(r.started).toBe("zig")
		end
	end)

	t.test("CAT-05-AC1 the first approach leaves room to lift without buying a decision", function()
		local function approach(front: number, height: number, flights: number)
			local w = FW.world({ solids = { ridge(front, 4, 22, height) } }, 3, -X * 8, { gear = GEAR })
			w.decide = function()
				error("decision before retry expired")
			end
			local r = CatchLogic.newRunner(Vector3.zero, X)
			r.age, r.speed, r.flyLook, r.flights = 1, 14, TW.retry, flights
			r.line, r.lineAge = X, 0
			CatchLogic.steer(r, "flyer", w, DT, Random.new(26))
			return r
		end
		local high = approach(12, 9, 0)
		t.expect(high.speed < 14).toBe(true)
		t.expect(high.speed < approach(12, 4, 0).speed).toBe(true)
		t.expect(high.speed < approach(12, 9, 1).speed).toBe(true)
		t.expect(high.pullRays <= CatchLogic.FLY_PULL_LINES).toBe(true)
		t.expect(high.flights).toBe(0)
		t.expect(high.flyLook).toBe(TW.retry - DT)
	end)

	t.test("CAT-05-AC1 see a distant flank on the ground but keep the take-off cone", function()
		local forward, flank = CatchLogic.COMPASS[1], CatchLogic.COMPASS[4]
		local w = FW.world({}, 7, -forward * 6, { gear = GEAR, space = 2 })
		local r = CatchLogic.newRunner(Vector3.zero, forward)
		r.age, r.speed = 1, 14
		w.probe = function(_from: Vector3, direction: Vector3, reach: number)
			return if direction:Dot(flank) > 0.999 then math.min(28, reach) else reach
		end
		w.ray = function(from: Vector3, to: Vector3)
			return if (to - from).Unit:Dot(flank) > 0.999 then 28 else nil
		end
		CatchLogic.steer(r, "flyer", w, DT, Random.new(28))
		t.expect(r.pullRays).toBe(1)
		t.expect(r.pull[4]).toBe(r.sense)
		t.expect(r.flights).toBe(0)
		t.expect(r.flyLook).toBe(TW.retry)
	end)

	t.test("CAT-05-AC1 keep the first decision for approaching cover without spending another slot", function()
		local calls = 0
		local function allow()
			calls += 1
			return true
		end
		local w = FW.world({ solids = { ridge(13, 4, 24, 9) } }, 3, -X * 8, { gear = GEAR, decide = allow })
		local r = CatchLogic.newRunner(Vector3.zero, X)
		r.age, r.speed = 1, 14
		local rng = Random.new(27)
		CatchLogic.steer(r, "flyer", w, DT, rng)
		t.expect(calls).toBe(0)
		t.expect(r.flyLook).toBe(0)
		t.expect(r.flyHold).toBe(1 + TW.retry)
		w.owner = r.pos - X * 8
		CatchLogic.steer(r, "flyer", w, DT, rng)
		t.expect(calls).toBe(1)
		t.expect(r.flyHold == nil).toBe(true)
		t.expect(r.flights).toBe(1)
	end)

	t.test("CAT-05-AC1 a close owner cannot bait a swoop during the held run-up", function()
		local w = FW.world({ solids = { ridge(13, 4, 24, 9) } }, 3, -X * 4, { gear = GEAR })
		local r = CatchLogic.newRunner(Vector3.zero, X)
		r.age, r.speed = 1, 14
		local rng = Random.new(27)
		CatchLogic.steer(r, "flyer", w, DT, rng)
		t.expect(r.flyHold).toBe(1 + TW.retry)
		t.expect((CatchLogic.state(r))).toBe("running")
		w.owner = r.pos - X * 4
		CatchLogic.steer(r, "flyer", w, DT, rng)
		t.expect(r.flights).toBe(1)
	end)

	t.test("CAT-05-AC1 a nearby hazard or expired hold gets a decision immediately", function()
		for _, expired in { false, true } do
			local w = FW.world({ solids = { ridge(13, 4, 20, 9) } }, 3, -X * 8, { gear = GEAR })
			local r = CatchLogic.newRunner(Vector3.zero, X)
			r.age, r.speed = 1, 14
			if expired then
				r.flyHold = r.age
			else
				w.hazards = { { cframe = CFrame.new(10, -1, 0), size = Vector3.new(4, 2, 20) } }
			end
			CatchLogic.steer(r, "flyer", w, DT, Random.new(28))
			t.expect(r.flyLog ~= nil).toBe(true)
			t.expect(r.flyHold == nil).toBe(true)
		end
	end)

	t.test("CAT-05-AC1 a ready flyer can leave a settled ground line for cover", function()
		local held, covered = table.unpack(CatchLogic.COMPASS, 1, 2)
		local w = FW.world({}, 3, -covered * 8, { gear = GEAR })
		local r = CatchLogic.newRunner(Vector3.zero, held)
		r.line, r.lineAge, r.age, r.speed = held, CatchLogic.LINE_MIN, 1, 14
		w.decide = function()
			return false
		end
		w.probe = function(_from: Vector3, direction: Vector3, reach: number)
			return math.min(reach, if direction:Dot(held) > 0.999 then 13 else 8)
		end
		w.ray = function(from: Vector3, to: Vector3)
			return if (to - from).Unit:Dot(covered) > 0.999 then 8 else nil
		end
		for k, direction in CatchLogic.COMPASS do
			r.clear[k] = if direction:Dot(held) > 0.999 then 13 else 8
			r.clearX[k], r.clearZ[k] = 0, 0
		end
		CatchLogic.steer(r, "flyer", w, DT, Random.new(23))
		t.expect(r.lineWhy).toBe("cover")
		t.expect(r.line:Dot(covered) > 0.98).toBe(true)
	end)

	t.test("CAT-05-AC1 the pull: while ready at most 2 head-height rays a tick, none when not ready", function()
		local maxRays, readyTicks, pulled = 0, 0, 0
		local calls, boundaryCalls = 0, 0
		local ray: any
		chase(corridor(18), {
			ticks = 300,
			before = function(r: any, w: any)
				-- A cooldown may expire INSIDE steer. Force this boundary even on the offline seed,
				-- then check readiness at the actual ray, before a new flight can consume it.
				local boundary = r.act == nil and r.twistCd <= 0 and r.age < 1
				if boundary then
					r.twistCd = DT / 2
				end
				calls = 0
				ray = ray or w.ray
				w.ray = function(from: Vector3, to: Vector3)
					if r.pullRays > calls then
						calls += 1
						t.expect(CatchLogic.flightReady(r, w)).toBe(true)
						t.expect(close(from.Y - r.pos.Y, CatchLogic.FLY_PULL_UP, 1e-3)).toBe(true)
						t.expect(close(to.Y, from.Y, 1e-3)).toBe(true)
						if boundary then
							boundaryCalls += 1
						end
					end
					return ray(from, to)
				end
			end,
			each = function(r: any, w: any): boolean?
				maxRays = math.max(maxRays, r.pullRays)
				t.expect(r.pullRays).toBe(calls)
				if CatchLogic.flightReady(r, w) then
					readyTicks += 1
					if next(r.pull) ~= nil then
						pulled += 1
						for k, v in r.pull do
							t.expect(v).toBe(r.sense) -- the flyable blocked line counts as open
							t.expect(k >= 1 and k <= CatchLogic.DIRS).toBe(true)
						end
					end
				end
				return nil
			end,
		})
		t.expect(maxRays <= CatchLogic.FLY_PULL_LINES).toBe(true)
		t.expect(boundaryCalls > 0).toBe(true)
		t.expect(readyTicks > 0).toBe(true)
		t.expect(pulled > 0).toBe(true)
	end)

	t.test(
		"CAT-05-AC1 the `flight` switch: no take-off starts, a tell ends, a flight in the air lands as planned",
		function()
			-- paused mid-tell: no take-off, it runs on
			local paused = false
			local after: string? = nil
			chase({ solids = { ridge(8, 4, 20, 9) } }, {
				ticks = 250,
				before = function(_r: any, w: any)
					if paused then
						w.twist = nil
					end
				end,
				each = function(r: any): boolean?
					local st = CatchLogic.state(r)
					if paused then
						after = st
						return false
					end
					if st == "flyTell" then
						paused = true
					end
					return nil
				end,
			})
			t.expect(paused).toBe(true)
			t.expect(after).toBe("running")
			-- paused in the air: it lands where it planned
			local planned: Vector3? = nil
			local landed: Vector3? = nil
			local inAir = false
			chase({ solids = { ridge(8, 4, 20, 9) } }, {
				ticks = 250,
				before = function(_r: any, w: any)
					if inAir then
						w.twist = nil
					end
				end,
				each = function(r: any): boolean?
					if not inAir and CatchLogic.airborne(r) then
						inAir = true
						planned = r.act.to
					elseif inAir and r.act and r.act.kind == "fly" and r.act.stage == "land" then
						landed = r.pos
						return false
					end
					return nil
				end,
			})
			t.expect(inAir).toBe(true)
			t.expect(landed ~= nil and planned ~= nil and hdist(landed :: Vector3, planned :: Vector3) < 3).toBe(true)
			-- paused from the start: never a decision
			local r = chase(corridor(), { ticks = 200, twist = false })
			t.expect(r.flyLog).toBe(nil)
		end
	)

	t.test("CAT-05-AC1 outside a flight every CAT-03-AC1 bound holds; never inside a box", function()
		local problems: { string } = {}
		local flew = 0
		for seed = 1, 4 do
			local runner = chase(corridor(30), {
				seed = seed,
				ticks = 300,
				each = function(r: any, w: any, q: any): boolean?
					local flying = r.act and r.act.kind == "fly" and r.act.stage ~= "land"
					if q.insideAny(r.pos + Vector3.new(0, 0.5, 0)) then
						table.insert(problems, `inside at {r.age}`)
					end
					if not flying then
						local walk = CatchLogic.walkOf(w, "flyer")
						if r.speed > math.max(w.maxSpeed, walk + CatchLogic.TRICK_OVER) + 1e-6 then
							table.insert(problems, `speed {r.speed} at {r.age}`)
						end
						if math.abs(r.pos.Y) > CatchLogic.CLIMB + 1e-6 then
							table.insert(problems, `height {r.pos.Y} at {r.age}`)
						end
					end
					return nil
				end,
			})
			flew += runner.flights
		end
		t.expect(flew > 0).toBe(true)
		t.expect(#problems == 0 and "ok" or table.concat(problems, "; ")).toBe("ok")
	end)

	t.test("CAT-05 the square shadow: footprint-sized on the ground, smaller and fainter higher", function()
		local s0, a0 = CatchLogic.flyShadow(3, 0)
		local s7, a7 = CatchLogic.flyShadow(3, 7)
		local s14, a14 = CatchLogic.flyShadow(3, 14)
		local s30, a30 = CatchLogic.flyShadow(3, 30)
		t.expect(s0).toBe(3)
		t.expect(s7 < s0 and s14 < s7).toBe(true)
		t.expect(a7 > a0 and a14 > a7 and a14 < 1).toBe(true)
		t.expect(s30 == s14 and a30 == a14).toBe(true)
		t.expect(close(s14, 3 * CatchLogic.FLY_SHADOW_SHRINK, 1e-9)).toBe(true)
	end)

	-- the server and the client (source scan, offline only) -----------------------------------------

	t.test("CAT-05 Systems/Catch and CatchController: eligibility, the silent switch, no early landing", function()
		local fsOk, fs = pcall(function(): any
			return (require :: any)("@lune/fs")
		end)
		if not fsOk then
			t.skip("source scan runs offline (Lune)")
		end
		local function read(path: string): string
			local okRead, src = pcall(fs.readFile, path)
			assert(okRead, `cannot read {path} (run from the repository root)`)
			return src
		end
		local function has(src: string, needle: string): boolean
			return string.find(src, needle, 1, true) ~= nil
		end
		local catch = read("src/server/Systems/Catch.luau")
		-- the gate at the release: zone index, the block inside its zone, the profile's catches
		t.expect(has(catch, "CatchLogic.flightAllowed(")).toBe(true)
		t.expect(has(catch, "ZoneLogic.areaAt(at) == biomeId")).toBe(true)
		t.expect(has(catch, "profile.stats.freed")).toBe(true)
		-- the switch: read with isOn (silent, fail-open), never refusal; no toast for a paused act
		t.expect(has(catch, 'KillSwitch.isOn("flight")')).toBe(true)
		t.expect(has(catch, "KillSwitch.refusal")).toBe(false)
		t.expect(has(catch, "tellWithheld")).toBe(false)
		-- the landing goes out with the tell (TrickTo) and the peak (TrickTop); no re-freeze in the air
		t.expect(has(catch, 'SetAttribute("TrickTop", top)')).toBe(true)
		t.expect(has(catch, "not CatchLogic.airborne(r)")).toBe(true)
		-- the decision budget: reset every loop, FLY_PER_TICK
		t.expect(has(catch, "flightBudget.beginTick()")).toBe(true)
		t.expect(has(catch, "flightBudget.request(world)")).toBe(true)
		-- the client: one square Block shadow, no landing mark, no text, no round shapes
		local client = read("src/client/Controllers/CatchController.luau")
		t.expect(has(client, 'fxPart("FlightShadow", Enum.PartType.Block')).toBe(true)
		t.expect(has(client, "Enum.PartType.Ball")).toBe(false)
		t.expect(has(client, 'new == "flyTell" and to')).toBe(false) -- no mark at the landing
	end)
end
