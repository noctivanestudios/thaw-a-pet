--!strict
-- The belly slide's trail and spray (Studio G4 D3, 2026-12-10, ZON-08-AC4 "the belly slide reads
-- clearly": a pet that slides 30-60 studs in 1-2 s was far and small at the chase camera, and only a puff
-- at its start marked the slide). While a runner's State is "slide" the client lays a streak of scuffed
-- frost on the ground behind it, piece by piece as it moves (a gameplay read like the dig mound: drawn
-- with Low effects too), and kicks a spray of ice chips out of both its flanks (cosmetic: not with Low
-- effects). Blocky like the world: flat bars and cubes, nothing round. No GUI. Pure: no Instances;
-- Controllers/CatchController draws it.

local SlideFx = {}

SlideFx.TRAIL_STEP = 1.5 -- studs the pet moves before the next streak piece
SlideFx.TRAIL_LIFE = 1.6 -- s a piece stays
SlideFx.TRAIL_FADE = 0.9 -- s over which it fades out at the end of its life
SlideFx.TRAIL_ALPHA = 0.12 -- its transparency while fresh
SlideFx.TRAIL_UP = 0.08 -- studs its underside clears the ground (over a slick sheet's frost rim, 0.07)
SlideFx.TRAIL_THICK = 0.04
SlideFx.TRAIL_WIDTH = { 0.6, 1.6 } -- studs: half the pet's length, within these
SlideFx.MAX_TRAIL = 80 -- pieces drawn at once (all runners; the longest slide lays 60); the oldest goes first

SlideFx.CHIP_EVERY = 0.06 -- s between bursts (one chip out of each flank)
SlideFx.CHIP_LIFE = 0.45 -- s
SlideFx.CHIP_SIZE = { 0.22, 0.45 } -- studs: a cube's side
SlideFx.CHIP_OUT = { 4, 7 } -- studs/s out of the flank
SlideFx.CHIP_UP = { 5, 8 } -- studs/s up
SlideFx.CHIP_CARRY = 0.25 -- share of the slide's speed a chip keeps along it
SlideFx.GRAVITY = 35 -- studs/s^2
SlideFx.MAX_CHIPS = 40 -- chips in the air at once (all runners); a burst over it is skipped

-- The streak's width for a pet `length` studs from nose to tail.
function SlideFx.width(length: number): number
	local l = if length == length and length > 0 then length else 0
	return math.clamp(l * 0.5, SlideFx.TRAIL_WIDTH[1], SlideFx.TRAIL_WIDTH[2])
end

-- One flat streak piece from `a` to `b` (drawn ground positions), `width` wide, lying TRAIL_UP over the
-- higher of the two: its frame and size, or nil when the two are too close to draw.
function SlideFx.segment(a: Vector3, b: Vector3, width: number): (CFrame?, Vector3?)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local len = flat.Magnitude
	if len < 0.05 then
		return nil, nil
	end
	local y = math.max(a.Y, b.Y) + SlideFx.TRAIL_UP + SlideFx.TRAIL_THICK / 2
	local mid = Vector3.new((a.X + b.X) / 2, y, (a.Z + b.Z) / 2)
	return CFrame.lookAt(mid, mid + flat), Vector3.new(width, SlideFx.TRAIL_THICK, len)
end

-- A streak piece's transparency `age` seconds after it was laid (1 when gone).
function SlideFx.trailAlpha(age: number): number
	if age >= SlideFx.TRAIL_LIFE then
		return 1
	end
	local from = SlideFx.TRAIL_LIFE - SlideFx.TRAIL_FADE
	if age <= from then
		return SlideFx.TRAIL_ALPHA
	end
	local k = (age - from) / SlideFx.TRAIL_FADE
	return SlideFx.TRAIL_ALPHA + (1 - SlideFx.TRAIL_ALPHA) * k
end

export type Chip = {
	pos: Vector3, -- where it leaves the pet
	vel: Vector3, -- studs/s
	size: number, -- a cube's side
	spin: Vector3, -- radians/s about x, y, z
	ground: number, -- the floor it never goes under
}

-- One burst at a pet sliding along `dir` (horizontal) at `speed` studs/s, its body `length` long, on
-- ground `at` (its drawn ground position): a chip out of each flank, thrown sideways and up.
function SlideFx.burst(at: Vector3, dir: Vector3, length: number, speed: number, rng: Random): { Chip }
	local d = Vector3.new(dir.X, 0, dir.Z)
	d = if d.Magnitude > 1e-3 then d.Unit else Vector3.new(0, 0, -1)
	local side = Vector3.new(-d.Z, 0, d.X)
	local half = math.max(0.3, (if length == length then length else 1) * 0.25)
	local carry = math.max(0, if speed == speed then speed else 0) * SlideFx.CHIP_CARRY
	local out: { Chip } = {}
	for _, s in { -1, 1 } do
		local size = rng:NextNumber(SlideFx.CHIP_SIZE[1], SlideFx.CHIP_SIZE[2])
		local pos = at + side * (half * s) + d * (half * 0.6) + Vector3.new(0, size / 2 + 0.05, 0)
		local vel = side * (s * rng:NextNumber(SlideFx.CHIP_OUT[1], SlideFx.CHIP_OUT[2]))
			+ Vector3.new(0, rng:NextNumber(SlideFx.CHIP_UP[1], SlideFx.CHIP_UP[2]), 0)
			+ d * carry
		local spin = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
		table.insert(out, { pos = pos, vel = vel, size = size, spin = spin, ground = at.Y })
	end
	return out
end

-- Where a chip is `age` seconds after its burst (a throw under GRAVITY that rests on its ground), its
-- turn and its transparency (1 when gone).
function SlideFx.chipAt(chip: Chip, age: number): (CFrame, number)
	local t = math.max(0, age)
	local p = chip.pos + chip.vel * t + Vector3.new(0, -0.5 * SlideFx.GRAVITY * t * t, 0)
	local floor = chip.ground + chip.size / 2
	if p.Y < floor then
		p = Vector3.new(p.X, floor, p.Z)
	end
	local r = chip.spin * t
	local alpha = if t >= SlideFx.CHIP_LIFE then 1 else 0.1 + 0.9 * (t / SlideFx.CHIP_LIFE) ^ 2
	return CFrame.new(p) * CFrame.Angles(r.X, r.Y, r.Z), alpha
end

return SlideFx
