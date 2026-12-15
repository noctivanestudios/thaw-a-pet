--!strict
-- A comet's fall and impact, the pure part (GAME_SPEC §11 comet blocks, rev 110; owner 2026-12-05: "the
-- comet has to be seen falling, with a characteristic BOOM and an effect as it falls"). Systems/Comets
-- picks the sky point (`skyPoint`) and the server time of the impact; every client draws the same path
-- from that time (`progress`, `position`), so everyone sees it land together. Effects/CometFall builds
-- and moves the instances from the numbers here; tests/Soc02.spec pins them.
--
-- Look: a bright head with a long glowing trail slanting down across the sky (seen from the whole zone
-- and from the hub: it starts Comets.SKY.height studs up), then at the impact a flash, a shockwave ring
-- on the ground, a burst of snow and ice chunks and a puff of snow smoke, and the BOOM (SoundBank role
-- `comet_impact`, heard across the zone). Closing fix 2026-12-10 (B1 F5, owner rule 2026-12-08: no balls,
-- circles or ovals): the head and the flash are cubes turned corner first, the shockwave a square frame of
-- four flat bars (`ringBars`); every part comes from shared/CometParts (tests/RoundShapes.spec).
-- A short, small camera shake only near the impact, none with Reduced Motion. Low effects: no head
-- sparks, fewer chunks and smoke, the same timing.

local CometsConfig = require(script.Parent.Parent.Config.Comets)

local CometFallLogic = {}

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

-- Effects budget (§13: one comet at a time; everything pooled and hidden again after CLEAR seconds).
CometFallLogic.FX = {
	head = 6, -- studs: the head cube's edge
	headColor = hex("#F4FBFF"),
	glow = hex("#8FDCFF"), -- the trail and light: comet blue (near RareWindows.COMET_COLOR, deeper)
	trailWidth = 7, -- studs at the head
	trailLife = 0.8, -- seconds a trail segment lasts (the streak's length on screen)
	light = { brightness = 4, range = 60 },
	sparks = { normal = 40, low = 0 }, -- head sparks per second
	flash = { size = 40, seconds = 0.45, brightness = 10, range = 110 },
	-- the shockwave: a square frame `from` to `to` studs across, its bars `wall` studs wide (from, to) and
	-- `thick` tall
	ring = { from = 8, to = 96, wall = { 1.6, 5 }, thick = 0.2, seconds = 0.75, color = hex("#E6F6FF") },
	debris = { normal = 36, low = 12 }, -- snow and ice chunks, one burst
	smoke = { normal = 12, low = 4 }, -- snow smoke puffs, one burst
	clear = 2.5, -- smoke lasts 2 s. Leave 0.5 s for scheduling before the 3 s limit.
	soundRange = 900, -- studs: the BOOM's roll-off (a zone is about 440 studs long)
	whooshLead = 1.6, -- seconds before the impact the fall's whoosh starts (`comet_whoosh`)
}

-- The head and the flash stand corner first (a cube turned 45 degrees about Y, then tipped by the
-- body diagonal's angle, about 35.26 degrees): the head leads with a corner along its fall, the flash
-- stands on a corner, so neither reads as a crate.
CometFallLogic.CORNER = CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.atan(1 / math.sqrt(2)), 0, 0)

-- The shockwave frame `side` studs across with bars `wall` wide and `thick` tall, centred on the origin
-- and flat on the ground plane: two bars the whole side long (front and back), two between them (left
-- and right), butting without overlap. Each entry is a bar's size and its offset from the frame's centre.
-- Size and offset are linear in `side` and `wall`, so tweening each bar's Size and CFrame with one
-- TweenInfo keeps the four butting the whole way.
function CometFallLogic.ringBars(side: number, wall: number, thick: number): { { size: Vector3, offset: CFrame } }
	local w = math.clamp(wall, 0.05, side / 2)
	local mid = (side - w) / 2
	return {
		{ size = Vector3.new(side, thick, w), offset = CFrame.new(0, 0, -mid) },
		{ size = Vector3.new(side, thick, w), offset = CFrame.new(0, 0, mid) },
		{ size = Vector3.new(w, thick, side - 2 * w), offset = CFrame.new(-mid, 0, 0) },
		{ size = Vector3.new(w, thick, side - 2 * w), offset = CFrame.new(mid, 0, 0) },
	}
end

-- The camera shake near the impact (none with Reduced Motion).
CometFallLogic.SHAKE = {
	radius = 110, -- studs from the impact: no shake beyond
	seconds = 0.5,
	amp = 0.35, -- studs of camera offset at the impact point, falling to 0 at `radius`
	roll = math.rad(0.7),
	freq = 16, -- noise frequency per second
}

-- The sky point a comet falls from (server; sent to every client): Comets.SKY.height studs above the
-- impact and a random reach sideways at a random azimuth.
function CometFallLogic.skyPoint(to: Vector3, rng: Random): Vector3
	local sky = CometsConfig.SKY
	local a = rng:NextNumber() * 2 * math.pi
	local r = sky.reach[1] + rng:NextNumber() * (sky.reach[2] - sky.reach[1])
	return to + Vector3.new(math.cos(a) * r, sky.height, math.sin(a) * r)
end

-- The fall's time fraction at server time `now` for an impact at server time `at` (0 when it starts,
-- 1 at the impact; clamped).
function CometFallLogic.progress(now: number, at: number): number
	return math.clamp(1 - (at - now) / CometsConfig.FALL, 0, 1)
end

-- Keep the same deadline on a late first impact frame.
function CometFallLogic.clearDelay(now: number, at: number): number
	return math.clamp(at - now + CometFallLogic.FX.clear, 0, CometFallLogic.FX.clear)
end

-- Where the head is at time fraction `t`: along the straight slant, faster towards the ground.
function CometFallLogic.position(from: Vector3, to: Vector3, t: number): Vector3
	local k = math.clamp(t, 0, 1) ^ CometsConfig.SKY.ease
	return from:Lerp(to, k)
end

-- Particle counts and head sparks for the effects setting.
function CometFallLogic.counts(low: boolean): { sparks: number, debris: number, smoke: number }
	local FX = CometFallLogic.FX
	return {
		sparks = if low then FX.sparks.low else FX.sparks.normal,
		debris = if low then FX.debris.low else FX.debris.normal,
		smoke = if low then FX.smoke.low else FX.smoke.normal,
	}
end

-- The shake's strength (0..1) for a camera `distance` studs from the impact, `since` seconds after it:
-- 0 with Reduced Motion, beyond SHAKE.radius or outside [0, SHAKE.seconds); else stronger nearer and
-- easing out over the seconds.
function CometFallLogic.shake(distance: number, since: number, reduced: boolean): number
	local S = CometFallLogic.SHAKE
	if reduced or distance ~= distance or distance >= S.radius or since < 0 or since >= S.seconds then
		return 0
	end
	local near = 1 - math.max(0, distance) / S.radius
	local fade = 1 - since / S.seconds
	return near * fade * fade
end

-- The camera offset at time `t` for a shake strength `k`: sideways and up (studs) and roll (radians),
-- smooth noise around zero (0, 0, 0 at k = 0).
function CometFallLogic.offset(t: number, k: number): (number, number, number)
	if k <= 0 then
		return 0, 0, 0
	end
	local S = CometFallLogic.SHAKE
	local f = S.freq * t
	return math.noise(f, 3.1, 0.7) * S.amp * k * 1.6,
		math.noise(f, 8.4, 2.2) * S.amp * k * 1.6,
		math.noise(f, 5.6, 9.3) * S.roll * k * 1.6
end

return CometFallLogic
