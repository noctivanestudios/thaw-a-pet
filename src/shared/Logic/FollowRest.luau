--!strict
-- FOL-07. Driven by the owner clock, even while the animator skips an off-camera
-- pet. The follower solver remains free to move the slot and catch up at any time.
local FollowRest = {}
local WAKE_TIME = 0.85
local RELEASE_TIME = 0.4

export type State = {
	phase: "alert" | "sit" | "sleep" | "wake",
	idle: number,
	sitAt: number,
	sleepAt: number,
	side: number,
	sit: number,
	sleep: number,
	look: number,
	stretch: number,
	yawn: number,
	wake: number,
}

function FollowRest.new(seed: number): State
	return {
		phase = "alert",
		idle = 0,
		-- Leave time for the entire transition inside each window.
		sitAt = 10 + 4 * seed,
		sleepAt = 40 + 13 * ((seed * 3.73) % 1),
		side = if seed < 0.5 then -1 else 1,
		sit = 0,
		sleep = 0,
		look = 0,
		stretch = 0,
		yawn = 0,
		wake = 0,
	}
end

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function pulse(t: number, length: number): number
	return ease(t / (length * 0.4)) * ease((length - t) / (length * 0.4))
end

-- Return only edges, so the local owner's pack can share one quiet sound per cue.
function FollowRest.step(s: State, dt: number, active: boolean): string?
	local before = s.phase
	s.idle = if active then 0 else s.idle + dt
	local t = s.idle
	if active and (before == "sit" or before == "sleep") then
		s.wake = WAKE_TIME
	end
	local cue = nil
	if s.wake > 0 then
		s.wake = math.max(0, s.wake - dt)
		s.phase = if s.wake > 0 then "wake" else "alert"
		if before ~= "wake" then
			cue = "wake"
		elseif s.wake <= 0.3 and s.wake + dt > 0.3 then
			cue = "happy"
		end
	elseif t >= s.sleepAt then
		s.phase = "sleep"
		if before ~= "sleep" then
			cue = "sleep"
		end
	elseif t >= s.sitAt then
		s.phase = "sit"
	else
		s.phase = "alert"
	end
	-- Never snap back when interrupted halfway through a gesture.
	if active or s.wake > 0 then
		-- Ease the seat into the first stride. A linear release stopped abruptly
		-- as the hind leg swung through. Taking the ratio of consecutive weights
		-- preserves a partly seated pose and works at any owner update rate.
		local d = dt / RELEASE_TIME
		local remaining = 1 - (WAKE_TIME - s.wake) / RELEASE_TIME
		local keep = if remaining > 1e-8 then ease(remaining) / ease(remaining + d) else 0
		s.sit *= keep
		s.sleep *= keep
		s.look *= math.max(0, 1 - d)
		s.stretch = math.max(0, s.stretch - d)
		s.yawn = math.max(0, s.yawn - d)
	else
		s.sit = ease((t - s.sitAt) / 0.95)
		s.sleep = ease((t - s.sleepAt) / 1.8)
		s.look = s.side * (pulse(t - s.sitAt * 0.31, 2.5) - pulse(t - s.sitAt - 3, 2.8))
		s.stretch = pulse(t - s.sitAt - 8, 2.8)
		s.yawn = pulse(t - s.sleepAt + 3.2, 2.75)
	end
	return cue
end

-- Keep one continuous reservation above the tag through the short pause
-- between the yawn and sleep. The wake edge wins over residual pose weights.
function FollowRest.drowsy(s: State): boolean
	return s.phase == "sleep" or (s.phase == "sit" and s.idle >= s.sleepAt - 3.2)
end

return FollowRest
