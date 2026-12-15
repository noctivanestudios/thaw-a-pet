--!strict
-- Follower size while its owner moves or stands (GAME_SPEC §3 Size classes, Follower size; spec rev 67,
-- owner: "a huge pet should shrink only while moving. When stopped, it should quickly animate back to
-- its original size"; spec rev 71, owner: the shrink "works with a delay. It must be almost instant").
-- Pure: no instances, no services, the same result on every client. FollowerController runs one motion
-- state per owner and one size tween per pet that changes size. Tested in tests/FollowSize.spec.luau.
--
-- Motion (rev 71). The local player's own owner state comes from intent (`stepIntent`: the Humanoid's
-- MoveDirection, so a key press counts before the character has gathered speed): moving once intent has
-- held for INTENT_MOVE_DELAY, stopped once it has been gone for INTENT_STOP_DELAY. Every other owner
-- (other players, QA stand-ins) comes from its replicated root motion (`stepMotion`): the horizontal
-- speed smoothed at SPEED_RATE, moving once it has stayed above MOVE_SPEED for MOVE_DELAY, stopped once
-- it has stayed below STOP_SPEED (lower: the gap is the hysteresis) for STOP_DELAY; the waits bridge
-- replication gaps. A hop in place has no intent and no horizontal speed; the Thaw focus holds the owner
-- stopped (FOL-03).
--
-- Size: x = 0 is the moving size (PetLogic.followScale, at most the Large class size), x = 1 the full
-- world size. A new target starts a tween from wherever x is, so nothing pops and a change of mind
-- mid-way turns round from there. A whole shrink takes SHRINK_TIME and a whole grow GROW_TIME (a part of
-- one proportionally less). Both ease on one quartic with no overshoot (slope 1.2 at the start, never
-- more, 0 at the end), so no frame at 60 FPS moves more than about 13 % of a whole change. `progress` is
-- the tween's eased share, for the positions that blend with the size.

local FollowSize = {}

FollowSize.MOVE_SPEED = 2 -- studs/s: above this (for MOVE_DELAY) a replicated owner is moving
FollowSize.STOP_SPEED = 1.5 -- studs/s: below this (for STOP_DELAY) a replicated owner is stopped
FollowSize.MOVE_DELAY = 0.1 -- seconds (rev 71, was 0.3)
FollowSize.STOP_DELAY = 0.15 -- seconds (rev 71, was 0.35): bridges a replication gap of a few frames
FollowSize.SPEED_RATE = 30 -- 1/s: smoothing of a replicated owner's speed for the motion state only
FollowSize.INTENT_MIN = 0.1 -- MoveDirection length that counts as intent (a thumbstick barely pushed)
FollowSize.INTENT_MOVE_DELAY = 0.05 -- seconds of intent before the own owner is moving (3 frames at 60 FPS)
FollowSize.INTENT_STOP_DELAY = 0.1 -- seconds without intent before the own owner is stopped
FollowSize.SHRINK_TIME = 0.15 -- seconds for a whole shrink (rev 71, was 0.3)
FollowSize.GROW_TIME = 0.18 -- seconds for a whole grow (rev 71, was 0.3 with an overshoot)
FollowSize.MIN_TIME = 0.04 -- seconds: the shortest tween (a tiny remaining change)
FollowSize.MAX_SLOPE = 1.2 -- the ease's steepest slope (at the start and half-way): a frame's share of a change

export type Motion = {
	moving: boolean,
	held: number, -- seconds the other state's condition has held without a break
}

export type Tween = {
	x: number, -- 0 the moving size, 1 the full size
	from: number,
	to: number,
	t: number, -- seconds into the tween
	dur: number, -- seconds; 0 when settled
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function FollowSize.motion(moving: boolean): Motion
	return { moving = moving, held = 0 }
end

local function hold(m: Motion, other: boolean, d: number, delay: number): boolean
	if not other then
		m.held = 0
		return false
	end
	m.held += d
	if m.held >= delay - 1e-9 then
		m.moving = not m.moving
		m.held = 0
		return true
	end
	return false
end

local function stop(m: Motion): boolean
	m.held = 0
	if m.moving then
		m.moving = false
		return true
	end
	return false
end

-- One frame of a replicated owner's motion state: `speed` its horizontal speed smoothed at SPEED_RATE
-- (studs/s), `dt` the frame time, `forceStop` holds it stopped at once. Updates `m`; returns whether
-- the state changed.
function FollowSize.stepMotion(m: Motion, speed: number, dt: number, forceStop: boolean?): boolean
	local s = if finite(speed) then speed else 0
	local d = if finite(dt) then math.clamp(dt, 0, 0.5) else 0
	if forceStop then
		return stop(m)
	end
	local other = if m.moving then s < FollowSize.STOP_SPEED else s > FollowSize.MOVE_SPEED
	return hold(m, other, d, if m.moving then FollowSize.STOP_DELAY else FollowSize.MOVE_DELAY)
end

-- One frame of the local player's own motion state from intent (rev 71): `intent` the length of the
-- Humanoid's MoveDirection (0 when no movement input is held), `dt` the frame time, `forceStop` holds
-- it stopped at once (the Thaw focus). Updates `m`; returns whether the state changed.
function FollowSize.stepIntent(m: Motion, intent: number, dt: number, forceStop: boolean?): boolean
	local i = if finite(intent) then intent else 0
	local d = if finite(dt) then math.clamp(dt, 0, 0.5) else 0
	if forceStop then
		return stop(m)
	end
	local on = i >= FollowSize.INTENT_MIN
	return hold(m, on ~= m.moving, d, if m.moving then FollowSize.INTENT_STOP_DELAY else FollowSize.INTENT_MOVE_DELAY)
end

-- The own owner's intent for `stepIntent`: the length of the Humanoid's MoveDirection (keys and
-- thumbstick), or 1 while the root's unsmoothed horizontal speed this frame (`rawSpeed`, studs/s) is
-- above MOVE_SPEED: a scripted or click-to-move walk (`Humanoid:MoveTo`) leaves MoveDirection at zero
-- (Studio, 2026-12-04). A key let go drops the root under MOVE_SPEED within a frame, so the stop is not
-- delayed; a teleport is a single frame, under INTENT_MOVE_DELAY.
function FollowSize.intentOf(moveDirection: number, rawSpeed: number): number
	local i = if finite(moveDirection) then math.max(moveDirection, 0) else 0
	if finite(rawSpeed) and rawSpeed > FollowSize.MOVE_SPEED then
		return math.max(i, 1)
	end
	return i
end

-- The smoothed speed a replicated owner's motion state reads: `prev` moved toward the raw speed at
-- SPEED_RATE over `dt`.
function FollowSize.smooth(prev: number, raw: number, dt: number): number
	local p = if finite(prev) then prev else 0
	local r = if finite(raw) then math.max(raw, 0) else 0
	local d = if finite(dt) then math.clamp(dt, 0, 0.5) else 0
	return p + (r - p) * (1 - math.exp(-FollowSize.SPEED_RATE * d))
end

-- The size target of a motion state: 0 (the moving size) or 1 (the full size).
function FollowSize.target(moving: boolean): number
	return if moving then 0 else 1
end

-- A settled tween at `x`.
function FollowSize.tween(x: number): Tween
	local v = if finite(x) then x else 0
	return { x = v, from = v, to = v, t = 0, dur = 0 }
end

-- Eased share of a tween at plain progress `u` (0..1), the same for growing and shrinking (rev 71):
-- 1.2 u - 0.6 u^2 + 1.6 u^3 - 1.2 u^4 = 1 - (1 - u)(...), monotonic, no overshoot, slope 1.2 at the
-- start and half-way, 0 at the end.
function FollowSize.ease(u: number): number
	local v = math.clamp(if finite(u) then u else 1, 0, 1)
	return (((-1.2 * v + 1.6) * v - 0.6) * v + 1.2) * v
end

-- Points the tween at `to` (0 or 1). The same target keeps a running tween; a new one starts from the
-- current x, lasting GROW_TIME (growing) or SHRINK_TIME (shrinking) times the distance, at least
-- MIN_TIME.
function FollowSize.retarget(tw: Tween, to: number)
	if not finite(to) or to == tw.to then
		return
	end
	local dist = math.abs(to - tw.x)
	tw.from = tw.x
	tw.to = to
	tw.t = 0
	if dist < 1e-6 then
		tw.x = to
		tw.dur = 0
	else
		local whole = if to > tw.x then FollowSize.GROW_TIME else FollowSize.SHRINK_TIME
		tw.dur = math.max(FollowSize.MIN_TIME, whole * dist)
	end
end

-- Whether the tween still changes x.
function FollowSize.active(tw: Tween): boolean
	return tw.dur > 0 and tw.t < tw.dur
end

-- Advances the tween by `dt`; returns whether x changed this step (false once settled).
function FollowSize.stepTween(tw: Tween, dt: number): boolean
	if not FollowSize.active(tw) then
		if tw.x ~= tw.to then
			tw.x = tw.to
			return true
		end
		return false
	end
	tw.t = math.min(tw.t + (if finite(dt) then math.max(dt, 0) else 0), tw.dur)
	local u = tw.t / tw.dur
	if u >= 1 then
		tw.x = tw.to
		tw.dur = 0
		tw.t = 0
	else
		tw.x = tw.from + (tw.to - tw.from) * FollowSize.ease(u)
	end
	return true
end

-- The tween's eased share (0 at its start, 1 when settled): positions blend by it.
function FollowSize.progress(tw: Tween): number
	if not FollowSize.active(tw) then
		return 1
	end
	return FollowSize.ease(tw.t / tw.dur)
end

-- The model scale factor at `x` for a pet whose full size is `ratio` times its moving size.
function FollowSize.scale(ratio: number, x: number): number
	local r = if finite(ratio) and ratio > 0 then ratio else 1
	local v = math.clamp(if finite(x) then x else 0, 0, 1)
	return math.max(1 + (r - 1) * v, 0.05)
end

return FollowSize
