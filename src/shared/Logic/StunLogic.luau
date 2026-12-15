--!strict
-- CAT-06 lane geometry and timing. Catch decides eligibility and reads validated movement.
local Tune = require(script.Parent.Parent.Config.Archetypes).TWISTS.stun
local StunLogic = {}

StunLogic.CATCHES = 25
StunLogic.TELL = Tune.tell
StunLogic.TELL_MULT = Tune.tellMult
StunLogic.INTERVAL = Tune.every
StunLogic.TELLS_MAX = 5
StunLogic.HITS_MAX = 3
StunLogic.IMMUNITY = 6
StunLogic.BURST_REST = 1
StunLogic.HALF_WIDTH = 2
StunLogic.EDGE = 0.5
StunLogic.HEIGHT = 8
StunLogic.HAZARD_KEEP = 8
StunLogic.APPROACH_TIME = 0.5
StunLogic.APPROACH_DIST = 1.5

export type Lane = {
	from: Vector3,
	direction: Vector3,
	length: number,
	tellEnd: number,
	drawAt: number,
	strikeAt: number,
}

function StunLogic.allowed(zoneIndex: number, inZone: boolean, catches: number): boolean
	return zoneIndex >= 3 and zoneIndex <= 8 and inZone and catches >= StunLogic.CATCHES
end

function StunLogic.distance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

function StunLogic.ready(from: Vector3, owner: Vector3, oldGap: number, net: number): boolean
	local gap = StunLogic.distance(from, owner)
	return gap > 1e-3 and gap <= net + 1 and oldGap - gap >= StunLogic.APPROACH_DIST
end

-- Schedule the visible fill against the adjudication clock. The owner's input
-- takes about half the RTT back to the server plus a frame of movement smoothing.
function StunLogic.lane(
	from: Vector3,
	direction: Vector3,
	length: number,
	now: number,
	rewind: number,
	ping: number?
): Lane
	local tellEnd = now + StunLogic.TELL
	return {
		from = from,
		direction = direction,
		length = length,
		tellEnd = tellEnd,
		drawAt = now + math.max(0, rewind - math.clamp(ping or 0, 0, 0.6) * 0.5 - 0.025),
		strikeAt = tellEnd + rewind,
	}
end

function StunLogic.contains(lane: Lane, feet: Vector3): boolean
	local d = feet - lane.from
	local along = d:Dot(lane.direction)
	local across = d.X * lane.direction.Z - d.Z * lane.direction.X
	return along >= StunLogic.EDGE
		and along <= lane.length - StunLogic.EDGE
		and math.abs(across) <= StunLogic.HALF_WIDTH - StunLogic.EDGE
		and d.Y >= -StunLogic.EDGE
		and d.Y <= StunLogic.HEIGHT
end

function StunLogic.duration(zoneGear: number, boots: number): number
	return math.clamp(0.8 - 0.1 * math.max(0, zoneGear - boots), 0.5, 1)
end

return StunLogic
