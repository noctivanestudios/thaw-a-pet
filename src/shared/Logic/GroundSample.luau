--!strict
-- When a follower pet reads the ground under it again (Codex audit 3.3, GAME_SPEC §13: 10
-- followers on a low-end phone). FollowerController used to raycast for every follower every render
-- frame (600 rays/s at 60 FPS with 10 followers, more at higher frame rates). The ground under a pet
-- only changes when the pet moves, so a pet that moved reads it at most RATE times a second and a pet
-- that stands still once every IDLE seconds (parts streaming in under it). Between samples the
-- controller eases its height towards the last reading, as it already did between frames.
-- Pure: no Instances and no services.

local GroundSample = {}

GroundSample.RATE = 10 -- samples per second at most while the pet moves
GroundSample.MOVE = 0.25 -- studs of horizontal travel since the last sample that make a new one worth it
GroundSample.IDLE = 1 -- seconds: a pet that has not moved still reads the ground this often

-- Whether to sample now: `sampled` false = never read (always due), `elapsed` seconds and `moved`
-- horizontal studs since the last sample.
function GroundSample.due(sampled: boolean, elapsed: number, moved: number): boolean
	if not sampled then
		return true
	end
	if elapsed >= GroundSample.IDLE then
		return true
	end
	return elapsed >= 1 / GroundSample.RATE and moved >= GroundSample.MOVE
end

-- Followers stand on the owner's GROUND, not at the owner's feet (Codex audit 2026-12-04 #12: a jump
-- lifted every follower with its owner, because a ray from the jumping root missed and fell back to
-- the feet, and a lower hit was clamped to two studs below those feet). The controller reads the
-- ground under the owner's root within a jump's reach (JUMP_REACH below the feet, as the server's
-- CatchLogic.standing) and keeps the last reading through an airborne frame or a ray miss.
GroundSample.STEP = 2 -- studs a follower stands above or below its owner's ground at most
GroundSample.JUMP_REACH = 8 -- studs under the owner's feet its ground is looked for (CatchLogic.JUMP_REACH)
GroundSample.SNAP = 6 -- studs: a follower this far from its new height is put there at once
GroundSample.FAR_MOVE = 8 -- studs the owner moved since the last reading that make a new one due now

-- The owner's ground: the surface found under the root (`hit`), else the last one (`last`: through a
-- jump or a miss), else the feet (before any reading).
function GroundSample.support(hit: number?, last: number?, feet: number): number
	if hit ~= nil then
		return hit
	end
	return if last ~= nil then last else feet
end

-- The height a follower stands at: the ground under it (`under`; nil: the ray missed), at most STEP
-- above or below its owner's ground `support`; a miss stands on the owner's ground.
function GroundSample.followY(under: number?, support: number): number
	return math.clamp(if under ~= nil then under else support, support - GroundSample.STEP, support + GroundSample.STEP)
end

-- The drawn height eased towards `target` at `rate` per second; a gap of more than SNAP (the owner
-- landed on another level, a validated landing) is closed at once instead of a glide through the air.
function GroundSample.ease(y: number?, target: number, dt: number, rate: number): number
	if y == nil or math.abs(target - y) > GroundSample.SNAP then
		return target
	end
	return y + (target - y) * (1 - math.exp(-rate * dt))
end

return GroundSample
