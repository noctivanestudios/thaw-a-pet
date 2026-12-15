--!strict
-- A startled local animal crosses the chase, independent of the catch prize and its RNG.
local Catch = require(script.Parent.CatchLogic)
local Encounter = require(script.Parent.EncounterLogic)
local Crossing = {}
Crossing.TELL = 1.05
Crossing.WINDOW = 600
Crossing.DEADLINE = 2.5
Crossing.TURN_RATE = math.rad(80)

function Crossing.tracks(species: string): boolean
	return species == "fernfox" or species == "rollshell"
end

function Crossing.species(zone: string, source: string, caught: number, played: number): string?
	if source ~= "thaw" or caught < 2 or played >= Crossing.WINDOW then
		return nil
	end
	if zone == "birch" then
		return "fernfox"
	end
	if zone == "amber" then
		return "rollshell"
	end
	return nil
end

-- Keep the whole strip traversable, both on first placement and after a turn.
local function clear(origin: Vector3, dir: Vector3, length: number, world: Catch.World): boolean
	if Catch.room(origin + dir * length, world) < 0 then
		return false
	end
	local probe = world.probe
	if probe and probe(origin, dir, length + Catch.BODY, true) < length + Catch.BODY then
		return false
	end
	local floor = world.floor
	if floor then
		for k = 1, math.ceil(length / 2) do
			local p = origin + dir * math.min(k * 2, length)
			local h = floor(p.X, p.Z, origin.Y + Catch.CLIMB + 1)
			if not h or math.abs(h - origin.Y) > 1 then
				return false
			end
		end
	end
	return true
end

-- Only turn during the warning. The launch tick uses the last announced heading.
function Crossing.aim(lane: Encounter.Lane, at: Vector3, world: Catch.World, dt: number, now: number): Vector3?
	if lane.phase ~= "rushTell" or now >= lane.untilTime or dt <= 0 then
		return nil
	end
	local toward = Vector3.new(at.X - lane.from.X, 0, at.Z - lane.from.Z)
	if toward.Magnitude < 0.25 then
		return nil
	end
	local d = lane.direction
	local side = Vector3.new(-d.Z, 0, d.X)
	local limit = Crossing.TURN_RATE * math.min(dt, Catch.MAX_STEP)
	local turn = math.clamp(math.atan2(side:Dot(toward), d:Dot(toward)), -limit, limit)
	if math.abs(turn) < 0.001 then
		return nil
	end
	local dir = (d * math.cos(turn) + side * math.sin(turn)).Unit
	return if clear(lane.from, dir, lane.length, world) then dir else nil
end

-- A diagonal approach in the direction the player is chasing. Keep the entire
-- warning strip on walkable ground, with space to run past the marked spot.
function Crossing.plan(
	move: Encounter.Move,
	feet: Vector3,
	prey: Vector3,
	world: Catch.World,
	now: number,
	velocity: Vector3?
): Encounter.Lane?
	local delta = Vector3.new(prey.X - feet.X, 0, prey.Z - feet.Z)
	if delta.Magnitude < 1 or delta.Magnitude > 34 then
		return nil
	end
	local forward = delta.Unit
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local floor = world.floor
	local probe = world.probe
	-- Predict the initial crossing point. Steering stops at launch.
	local speed = if velocity then math.clamp(velocity:Dot(forward), 0, 16) else 0
	local lead = speed * (Crossing.TELL + 8 / 26)
	local target = feet + forward * lead
	if probe and lead > 0 and probe(feet, forward, lead) < lead then
		return nil
	end
	for _, side in { 1, -1 } do
		local dir = -(forward * 0.8 + right * (0.6 * side))
		local origin = target - dir * 8
		local height = if floor then floor(origin.X, origin.Z, feet.Y + Catch.CLIMB + 1) else feet.Y
		if not height or math.abs(height - feet.Y) > 1 then
			continue
		end
		origin = Vector3.new(origin.X, height, origin.Z)
		if Catch.room(origin, world) < 0 or Catch.room(origin + dir * 8, world) < 0 then
			continue
		end
		local lane = Encounter.lane(move, origin, target, dir, 26, now)
		if not lane then
			continue
		end
		lane.length = 16
		lane.untilTime = now + Crossing.TELL
		if clear(origin, dir, lane.length, world) then
			return lane
		end
	end
	return nil
end
return Crossing
