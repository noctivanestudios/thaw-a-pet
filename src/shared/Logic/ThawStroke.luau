--!strict
-- Presentation only. Collect one contact per paint from local samples that actually
-- removed ice. A layer can close on lift, after TraceLogic has cleared its hit.
local ThawStroke = {}

export type Contact = {
	hand: Vector3?,
	travel: Vector3,
	direction: Vector3,
	at: Vector3?,
	tangent: Vector3,
	distance: number,
}

function ThawStroke.new(): Contact
	return {
		hand = nil,
		travel = Vector3.zero,
		direction = Vector3.zero,
		at = nil,
		tangent = Vector3.zero,
		distance = math.huge,
	}
end

function ThawStroke.begin(c: Contact)
	c.hand, c.at, c.distance = nil, nil, math.huge
end

function ThawStroke.move(c: Contact, previous: Vector3?, current: Vector3?, gained: boolean)
	if previous and current then
		local delta = current - previous
		if delta.Magnitude > 0.001 then
			c.travel = delta
		end
	elseif current then
		c.travel = Vector3.zero
	end
	if gained then
		c.hand = current or previous
		c.direction = c.travel
	end
end

-- Pick a point on the nearest newly completed segment, even when a quick sweep
-- ended off the seam, a branch closed or the layer advanced during this input.
function ThawStroke.consider(c: Contact, centre: Vector3, along: Vector3, length: number)
	local hand = c.hand
	if not hand then
		return
	end
	local offset = math.clamp((hand - centre):Dot(along), -0.5 * length, 0.5 * length)
	local at = centre + along * offset
	local distance = (hand - at).Magnitude
	if distance < c.distance then
		c.at, c.distance = at, distance
		c.tangent = if along:Dot(c.direction) < 0 then -along else along
	end
end

-- Keep real closure separate from the entry animation. During a resize the
-- parts are new but this array still belongs to the same line. A nil entry
-- means pre-existing progress, never a new cut.
export type Seals = { number }
local OPEN, OLD, LOCAL = 0, 1, 2
function ThawStroke.seal(seals: Seals, j: number, closed: boolean, touched: boolean): (boolean, boolean)
	local before = seals[j]
	local fresh = closed and before == OPEN and touched
	local pinned = closed and (fresh or before == LOCAL)
	seals[j] = if not closed then OPEN elseif pinned then LOCAL else OLD
	return fresh, pinned
end

-- A milky lip gives way to a continuous blue guide until the line releases. Fractions
-- of the original stroke width. The highlight never has its own light.
ThawStroke.LIFE = 0.46
ThawStroke.LIMIT = 24

function ThawStroke.look(age: number): (number, number, number, number)
	local t = math.clamp(age / ThawStroke.LIFE, 0, 1)
	local wet = 1 - t * t * (3 - 2 * t)
	local lip = math.max(0, 1 - t * 2.6)
	-- An opaque bed keeps the intersections from stacking dark patches.
	return 0.57 + 0.18 * wet, 0, 0.17 + 0.06 * wet + 0.13 * lip, 0.19 - 0.08 * wet - 0.11 * lip
end

return ThawStroke
