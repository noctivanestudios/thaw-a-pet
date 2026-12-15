--!strict
-- CAT-07. Use the same unclipped dimensions as wild rendering. The caller supplies
-- the escape style of the species. Rarity, skin, ice class and owner stats have no vote.
local CatchLogic = require(script.Parent.CatchLogic)
local PetLogic = require(script.Parent.PetLogic)
local Pets = require(script.Parent.Parent.Config.Pets)
local Encounter = {}
Encounter.TELL = 0.6
Encounter.REST = 1.15
Encounter.RADIUS = 2
Encounter.IMMUNITY = 6
Encounter.MAX_ACTIONS = 3

export type Move = {
	kind: string,
	reach: number,
	impulse: number,
	lift: number,
	fall: number,
	delay: number,
}

export type Lane = {
	from: Vector3,
	direction: Vector3,
	length: number,
	speed: number,
	travelled: number,
	untilTime: number,
	phase: string,
	hit: boolean,
}

function Encounter.move(species: string, size: number, style: string): Move?
	local studs = (PetLogic.classTarget(species) or 0) * PetLogic.displayScale(size, nil, nil)
	-- Midpoints between the normalised size classes. Small runners keep all their evasive tricks.
	if studs < 2.9 then
		return nil
	end
	local heavy = style == "heavy"
	local delay = if heavy then 0.6 elseif style == "trickster" then 1.3 else 1
	if studs < 4 then
		return { kind = "shove", reach = if heavy then 8 else 7, impulse = 14, lift = 6, fall = 0, delay = delay }
	end
	-- A standard Large knocks down for three seconds. Diminishing returns
	-- cap even the largest specimen at five seconds.
	local ratio = studs / Pets.sizeClassById.large.target
	local fall = math.min(5, math.round(30 + 15 * math.log(ratio)) / 10)
	if studs < 5.3 then
		return { kind = "tumble", reach = if heavy then 11 else 9, impulse = 21, lift = 10, fall = fall, delay = delay }
	end
	return { kind = "charge", reach = if heavy then 15 else 13, impulse = 32, lift = 15, fall = fall, delay = delay }
end

-- The entire footprint stays in the announced strip. A jump or a sidestep clears it.
function Encounter.contact(lane: Lane, start: number, feet: Vector3, groundY: number): boolean
	local d = feet - lane.from
	local along = d:Dot(lane.direction)
	local side = d.X * lane.direction.Z - d.Z * lane.direction.X
	return math.abs(feet.Y - groundY) <= 2.5
		and math.abs(side) <= Encounter.RADIUS
		and along >= math.max(0, start - 1)
		and along <= math.min(lane.length, lane.travelled + 1)
end

function Encounter.lane(move: Move, pos: Vector3, feet: Vector3, facing: Vector3, speed: number, now: number): Lane?
	local d = Vector3.new(feet.X - pos.X, 0, feet.Z - pos.Z)
	local gap = d.Magnitude
	if gap > move.reach or math.abs(feet.Y - pos.Y) > 3 then
		return nil
	end
	local heading = if gap > 0.05 then d.Unit else facing
	-- Keep the original trigger distance. Commit farther past the marked
	-- position, so a point-blank rush also has a visible follow-through.
	-- The longest lane fits the client's 12 two-stud warning tiles.
	local extra = if move.kind == "charge" then 9 elseif move.kind == "tumble" then 6 else 4
	return {
		from = pos,
		direction = heading,
		length = math.min(move.reach, gap + 4) + extra,
		travelled = 0,
		speed = speed,
		phase = "rushTell",
		untilTime = now + Encounter.TELL,
		hit = false,
	}
end

-- These rules are also used by the offline chase bots. Live character checks,
-- world safety and network ownership stay in the server adapter.
function Encounter.ready(
	move: Move,
	count: number,
	nextAt: number,
	r: CatchLogic.Runner,
	w: CatchLogic.World,
	now: number,
	dt: number
): boolean
	if
		count >= Encounter.MAX_ACTIONS
		or now < nextAt
		or r.age < move.delay
		or r.age >= CatchLogic.TIRE_AFTER
		or r.act
		or r.trick > 0
		or r.blinked
		-- Give a ready Flyer its route decision before committing to a charge.
		-- A failed search opens the normal retry window for contact instead.
		or (CatchLogic.flightReady(r, w) and r.flyLook <= dt + 1e-6)
	then
		return false
	end
	return true
end

function Encounter.plan(
	move: Move,
	r: CatchLogic.Runner,
	w: CatchLogic.World,
	style: string,
	feet: Vector3,
	now: number
): (Lane?, number)
	local speed = CatchLogic.walkOf(w, style)
	if move.kind == "charge" then
		speed = CatchLogic.dashSpeed(speed, CatchLogic.TRICK_OVER, r.age)
	end
	local lane = Encounter.lane(move, r.pos, feet, r.heading, speed, now)
	if not lane then
		return nil, now
	end
	local probe = w.probe
	if probe then
		lane.length =
			math.min(lane.length, probe(r.pos, lane.direction, lane.length + CatchLogic.BODY) - CatchLogic.BODY)
	end
	if CatchLogic.room(r.pos + lane.direction * lane.length, w) < 0 then
		lane.length = math.min(lane.length, CatchLogic.run(r.pos, lane.direction, w))
	end
	if lane.length < 1 or CatchLogic.room(r.pos + lane.direction * lane.length, w) < 0 then
		return nil, now + 0.35
	end
	return lane, now + 7 + move.delay
end

-- Return the swept segment's start also on the final rush tick. The runner can
-- enter recovery on that tick while still crossing the owner's feet.
function Encounter.advance(lane: Lane, r: CatchLogic.Runner, w: CatchLogic.World, dt: number, now: number): number?
	dt = math.min(dt, CatchLogic.MAX_STEP)
	if lane.phase == "rushRest" then
		-- Slow enough to catch, then pick up speed again. No contact sweep
		-- beyond the marked lane, even when the runner brushes past a player.
		local remaining = math.clamp((lane.untilTime - now) / Encounter.REST, 0, 1)
		local pace = 0.22 + 0.34 * (2 * remaining - 1) ^ 2
		CatchLogic.rushRecoveryStep(r, w, dt, lane.speed * pace)
		return nil
	end
	if lane.phase == "rushTell" and now >= lane.untilTime then
		lane.phase = "rush"
	end
	local start = lane.travelled
	local distance = if lane.phase == "rush" then math.min(dt * lane.speed, lane.length - start) else 0
	local advanced = CatchLogic.rushStep(r, w, dt, lane.direction, distance)
	if lane.phase ~= "rush" then
		return nil
	end
	if advanced then
		lane.travelled += distance
	end
	if not advanced or lane.travelled >= lane.length - 0.001 then
		lane.phase, lane.untilTime = "rushRest", now + Encounter.REST
	end
	return if advanced then start else nil
end

return Encounter
