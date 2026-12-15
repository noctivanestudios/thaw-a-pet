--!strict
-- FOL-04 (GAME_SPEC §3 Size classes, Follower size; spec rev 67, owner: "a huge pet should shrink only
-- while moving. When stopped, it should quickly animate back to its original size"; spec rev 71, owner:
-- the shrink "works with a delay. It must be almost instant"): the own owner's motion state from intent
-- (Logic/FollowSize.stepIntent), a replicated owner's from its smoothed speed (stepMotion: hysteresis
-- between MOVE_SPEED and STOP_SPEED, MOVE_DELAY and STOP_DELAY bridging replication gaps), the Thaw
-- focus forcing a stop, and the size tween (shrink and grow without overshoot, a turn mid-way continuing
-- from where it is, settled exactly, no frame over 15 % of a change).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowSize = require(Shared.Logic.FollowSize) :: any

local DT = 1 / 60

-- runs `secs` of frames at `speed` (replicated owner); returns how often the state changed
local function run(m: any, speed: number, secs: number, force: boolean?): number
	local changes = 0
	local n = math.floor(secs / DT + 0.5)
	for _ = 1, n do
		if FollowSize.stepMotion(m, speed, DT, force) then
			changes += 1
		end
	end
	return changes
end

-- runs `frames` frames of intent `on` (own owner); returns the frame of the last change (or nil)
local function runIntent(m: any, on: number, frames: number, force: boolean?): number?
	local at = nil
	for i = 1, frames do
		if FollowSize.stepIntent(m, on, DT, force) then
			at = i
		end
	end
	return at
end

-- a replicated owner's smoothed speed (FollowSize.smooth) for raw speeds per frame
local function smoothed(raw: { number }): { number }
	local out, v = {}, 0
	for _, r in raw do
		v = FollowSize.smooth(v, r, DT)
		table.insert(out, v)
	end
	return out
end

return function(t: any)
	t.test("FOL-04 motion (replicated owner): hysteresis between the moving and stopped speeds", function()
		t.expect(FollowSize.STOP_SPEED < FollowSize.MOVE_SPEED).toBe(true)
		local m = FollowSize.motion(false)
		-- between the two speeds nothing changes, however long
		t.expect(run(m, (FollowSize.MOVE_SPEED + FollowSize.STOP_SPEED) / 2, 5)).toBe(0)
		t.expect(m.moving).toBe(false)
		-- above MOVE_SPEED for MOVE_DELAY: moving
		t.expect(run(m, FollowSize.MOVE_SPEED + 0.5, FollowSize.MOVE_DELAY + 2 * DT)).toBe(1)
		t.expect(m.moving).toBe(true)
		-- back between the speeds: still moving
		t.expect(run(m, (FollowSize.MOVE_SPEED + FollowSize.STOP_SPEED) / 2, 5)).toBe(0)
		t.expect(m.moving).toBe(true)
		-- below STOP_SPEED for STOP_DELAY: stopped
		t.expect(run(m, FollowSize.STOP_SPEED - 0.5, FollowSize.STOP_DELAY + 2 * DT)).toBe(1)
		t.expect(m.moving).toBe(false)
		-- forceStop stops at once
		t.expect(run(m, 16, 1)).toBe(1)
		t.expect(FollowSize.stepMotion(m, 16, DT, true)).toBe(true)
		t.expect(m.moving).toBe(false)
	end)

	t.test("FOL-04 rev 71 motion (replicated owner): quick, and a replication gap does not flicker", function()
		local m = FollowSize.motion(false)
		-- walking at 16 from standing: moving within MOVE_DELAY + 2 frames of the first moving frame
		local at = nil
		for i, v in smoothed(table.create(60, 16)) do
			if FollowSize.stepMotion(m, v, DT) then
				at = i
			end
		end
		t.expect(m.moving).toBe(true)
		t.expect(at ~= nil and (at :: number) * DT <= FollowSize.MOVE_DELAY + 2 * DT + 1e-9).toBe(true)
		-- walking with replication gaps: the root stands still for up to 12 frames (0.2 s), then catches
		-- up at double speed; never stopped
		local v, changes = 16, 0
		for _, gap in { 2, 4, 6, 8, 10, 12 } do
			local seq = {}
			for _ = 1, gap do
				table.insert(seq, 0)
			end
			for _ = 1, gap do
				table.insert(seq, 32)
			end
			for _ = 1, 20 do
				table.insert(seq, 16)
			end
			for _, r in seq do
				v = FollowSize.smooth(v, r, DT)
				if FollowSize.stepMotion(m, v, DT) then
					changes += 1
				end
			end
		end
		t.expect(changes).toBe(0)
		t.expect(m.moving).toBe(true)
		-- a real stop: stopped within STOP_DELAY + 0.1 s (the smoothed speed's fall below STOP_SPEED)
		local stopAt = nil
		for i = 1, 60 do
			v = FollowSize.smooth(v, 0, DT)
			if FollowSize.stepMotion(m, v, DT) then
				stopAt = i * DT
			end
		end
		t.expect(m.moving).toBe(false)
		t.expect(stopAt ~= nil and (stopAt :: number) <= FollowSize.STOP_DELAY + 0.1).toBe(true)
		-- a hop in place: no horizontal speed at all; bad input reads as standing
		t.expect(run(m, 0, 1)).toBe(0)
		t.expect(FollowSize.stepMotion(m, 0 / 0, DT)).toBe(false)
		t.expect(FollowSize.smooth(0 / 0, 0 / 0, 0 / 0)).toBe(0)
	end)

	t.test("FOL-04 rev 71 motion (own owner): intent switches within a few frames, the focus stops", function()
		local m = FollowSize.motion(false)
		-- a key held: moving after INTENT_MOVE_DELAY (3 frames at 60 FPS), well within 0.1 s
		local moveAt = runIntent(m, 1, 30)
		t.expect(m.moving).toBe(true)
		t.expect(moveAt ~= nil and (moveAt :: number) * DT <= FollowSize.INTENT_MOVE_DELAY + 1e-9).toBe(true)
		t.expect((moveAt :: number) * DT <= 0.1).toBe(true)
		-- let go: stopped after INTENT_STOP_DELAY, within 0.15 s
		local stopAt = runIntent(m, 0, 30)
		t.expect(m.moving).toBe(false)
		t.expect(stopAt ~= nil and (stopAt :: number) * DT <= FollowSize.INTENT_STOP_DELAY + 1e-9).toBe(true)
		t.expect((stopAt :: number) * DT <= 0.15).toBe(true)
		-- a one-frame or two-frame blip of intent does not switch
		t.expect(runIntent(m, 1, 2)).toBe(nil)
		t.expect(runIntent(m, 0, 10)).toBe(nil)
		t.expect(m.moving).toBe(false)
		-- walking with a gap of up to 5 frames between two keys (W let go, D pressed): still moving
		runIntent(m, 1, 30)
		t.expect(m.moving).toBe(true)
		for gap = 1, 5 do
			t.expect(runIntent(m, 0, gap)).toBe(nil)
			t.expect(runIntent(m, 1, 10)).toBe(nil)
		end
		t.expect(m.moving).toBe(true)
		-- a thumbstick barely pushed (under INTENT_MIN) is no intent; a slow push is
		t.expect(runIntent(m, FollowSize.INTENT_MIN / 2, 30) ~= nil).toBe(true)
		t.expect(m.moving).toBe(false)
		t.expect(runIntent(m, 0.4, 30) ~= nil).toBe(true)
		t.expect(m.moving).toBe(true)
		-- intentOf: MoveDirection, or a scripted walk (MoveTo leaves MoveDirection at zero) seen as the
		-- root's unsmoothed speed above MOVE_SPEED; a hop in place or a standing root is no intent
		t.expect(FollowSize.intentOf(0.7, 0)).toBe(0.7)
		t.expect(FollowSize.intentOf(0, 16)).toBe(1)
		t.expect(FollowSize.intentOf(0, FollowSize.MOVE_SPEED - 0.1)).toBe(0)
		t.expect(FollowSize.intentOf(0 / 0, 0 / 0)).toBe(0)
		-- a teleport is one frame of huge speed: no switch
		local tp = FollowSize.motion(false)
		t.expect(FollowSize.stepIntent(tp, FollowSize.intentOf(0, 5000), DT)).toBe(false)
		t.expect(runIntent(tp, FollowSize.intentOf(0, 0), 30)).toBe(nil)
		t.expect(tp.moving).toBe(false)
		-- the Thaw focus stops at once and holds; bad input reads as no intent
		t.expect(FollowSize.stepIntent(m, 1, DT, true)).toBe(true)
		t.expect(m.moving).toBe(false)
		t.expect(runIntent(m, 1, 60, true)).toBe(nil)
		t.expect(runIntent(m, 0 / 0, 30)).toBe(nil)
		t.expect(m.moving).toBe(false)
	end)

	t.test("FOL-04 rev 71 size: quick grow and shrink, no overshoot, no frame over 15 %, settled exactly", function()
		t.expect(FollowSize.GROW_TIME <= 0.2 and FollowSize.SHRINK_TIME <= 0.2).toBe(true)
		local function measure(tw: any): (number, number, number, number, boolean)
			local frames, prev, jump, hi, lo, back = 0, tw.x, 0, tw.x, tw.x, false
			local up = tw.to > tw.x
			while FollowSize.stepTween(tw, DT) do
				frames += 1
				jump = math.max(jump, math.abs(tw.x - prev))
				hi, lo = math.max(hi, tw.x), math.min(lo, tw.x)
				if (up and tw.x < prev - 1e-12) or (not up and tw.x > prev + 1e-12) then
					back = true
				end
				prev = tw.x
				t.expect(frames < 100).toBe(true)
			end
			return frames, jump, hi, lo, back
		end
		local tw = FollowSize.tween(0)
		t.expect(FollowSize.active(tw)).toBe(false)
		FollowSize.retarget(tw, 1)
		t.expect(math.abs(tw.dur - FollowSize.GROW_TIME) < 1e-9).toBe(true)
		local frames, jump, hi, lo, back = measure(tw)
		t.expect(tw.x).toBe(1)
		t.expect(math.abs(frames - FollowSize.GROW_TIME / DT) <= 1.01).toBe(true)
		t.expect(hi <= 1 and lo >= 0 and not back).toBe(true)
		t.expect(jump < 0.15).toBe(true)
		t.expect(FollowSize.stepTween(tw, DT)).toBe(false) -- settled: nothing to scale
		FollowSize.retarget(tw, 0)
		t.expect(math.abs(tw.dur - FollowSize.SHRINK_TIME) < 1e-9).toBe(true)
		frames, jump, hi, lo, back = measure(tw)
		t.expect(tw.x).toBe(0)
		t.expect(math.abs(frames - FollowSize.SHRINK_TIME / DT) <= 1.01).toBe(true)
		t.expect(hi <= 1 and lo >= 0 and not back).toBe(true)
		t.expect(jump < 0.15).toBe(true)
		-- the ease: 0 and 1 at the ends, monotonic, steepest slope MAX_SLOPE
		t.expect(FollowSize.ease(0)).toBe(0)
		t.expect(math.abs(FollowSize.ease(1) - 1) < 1e-12).toBe(true)
		local slope, last = 0, 0
		for i = 1, 1000 do
			local e = FollowSize.ease(i / 1000)
			slope = math.max(slope, (e - last) * 1000)
			t.expect(e >= last).toBe(true)
			last = e
		end
		t.expect(slope <= FollowSize.MAX_SLOPE + 1e-3).toBe(true)
		-- the scale factor: 1 at the moving size, the ratio at full size
		t.expect(FollowSize.scale(1.304, 0)).toBe(1)
		t.expect(math.abs(FollowSize.scale(1.304, 1) - 1.304) < 1e-12).toBe(true)
		t.expect(FollowSize.scale(1, 0.5)).toBe(1)
		t.expect(FollowSize.scale(0 / 0, 0 / 0)).toBe(1)
	end)

	t.test("FOL-04 size: a change interrupted mid-way turns round from where it is, no pop", function()
		local tw = FollowSize.tween(0)
		FollowSize.retarget(tw, 1)
		for _ = 1, 5 do
			FollowSize.stepTween(tw, DT)
		end
		local mid = tw.x
		t.expect(mid > 0.3 and mid < 1).toBe(true)
		-- moving again: the shrink starts at the same x and only goes down
		FollowSize.retarget(tw, 0)
		t.expect(tw.x).toBe(mid)
		t.expect(math.abs(tw.dur - math.max(FollowSize.MIN_TIME, FollowSize.SHRINK_TIME * mid)) < 1e-9).toBe(true)
		FollowSize.stepTween(tw, DT)
		t.expect(tw.x < mid and mid - tw.x < 0.15).toBe(true)
		-- stopped again before it settles: the grow starts from there
		for _ = 1, 2 do
			FollowSize.stepTween(tw, DT)
		end
		local back = tw.x
		FollowSize.retarget(tw, 1)
		t.expect(tw.x).toBe(back)
		FollowSize.stepTween(tw, DT)
		t.expect(tw.x > back and tw.x - back < 0.15).toBe(true)
		-- the same target again keeps the running tween
		local t0, d0 = tw.t, tw.dur
		FollowSize.retarget(tw, 1)
		t.expect(tw.t == t0 and tw.dur == d0).toBe(true)
		local settle = 0
		while FollowSize.stepTween(tw, DT) do
			settle += 1
		end
		t.expect(tw.x).toBe(1)
		t.expect(settle <= math.ceil(FollowSize.GROW_TIME / DT) + 1).toBe(true)
		-- flicker test: 200 random retargets every 1-6 frames never jump more than 15 % of a change
		local rng = Random.new(67)
		local worst, prev = 0, tw.x
		for _ = 1, 200 do
			FollowSize.retarget(tw, if rng:NextNumber() < 0.5 then 0 else 1)
			for _ = 1, rng:NextInteger(1, 6) do
				FollowSize.stepTween(tw, DT)
				worst = math.max(worst, math.abs(tw.x - prev))
				prev = tw.x
				t.expect(tw.x >= -1e-9 and tw.x <= 1 + 1e-9).toBe(true)
			end
		end
		t.expect(worst < 0.15).toBe(true)
		-- positions blend by the progress: 0 .. 1, monotonic
		local b = FollowSize.tween(0)
		FollowSize.retarget(b, 1)
		local last = FollowSize.progress(b)
		t.expect(last).toBe(0)
		while FollowSize.stepTween(b, DT) do
			local p = FollowSize.progress(b)
			t.expect(p >= last and p <= 1).toBe(true)
			last = p
		end
		t.expect(FollowSize.progress(b)).toBe(1)
	end)

	t.test("FOL-04 rev 71 stop and start: the timelines a player sees, as the controller runs them", function()
		-- walk 2 s, stand 2 s, walk 2 s. Own owner: intent (a key held) for the motion state; another
		-- owner: its replicated speed (16 studs/s) smoothed at SPEED_RATE. One state, one tween each.
		local function timeline(own: boolean): { [string]: number }
			local m = FollowSize.motion(false)
			local tw = FollowSize.tween(1)
			local v = 0
			local ev: { [string]: number } = { scaled = 0 }
			for i = 1, 360 do
				local walking = i <= 120 or i > 240
				local changed
				if own then
					changed = FollowSize.stepIntent(m, if walking then 1 else 0, DT)
				else
					v = FollowSize.smooth(v, if walking then 16 else 0, DT)
					changed = FollowSize.stepMotion(m, v, DT)
				end
				local phase = if i > 240 then 2 elseif i > 120 then 1 else 0
				if changed then
					FollowSize.retarget(tw, FollowSize.target(m.moving))
					ev[(if m.moving then "move" else "stop") .. phase] = i * DT - phase * 2 -- the first frame drawn at the new target
				end
				if FollowSize.stepTween(tw, DT) then
					ev.scaled += 1
					if not FollowSize.active(tw) then
						ev[`settle{phase}`] = i * DT - phase * 2
					end
				end
			end
			return ev
		end
		for _, own in { true, false } do
			local ev = timeline(own)
			local shrinkAt, shrinkDone = ev.move0, ev.settle0
			local growAt, growDone = ev.stop1, ev.settle1
			local againAt = ev.move2
			t.expect(shrinkAt ~= nil and growAt ~= nil and againAt ~= nil).toBe(true)
			t.expect(shrinkDone ~= nil and growDone ~= nil).toBe(true)
			if own then
				-- owner targets (rev 71): shrink starts within about 0.1 s and is done within about 0.2 s;
				-- the grow starts within about 0.15 s and is done within 0.3 s
				t.expect(shrinkAt <= 0.1 and shrinkDone <= 0.22).toBe(true)
				t.expect(growAt <= 0.15 and growDone <= 0.3).toBe(true)
				t.expect(againAt <= 0.1).toBe(true)
			else
				-- another player's followers: the replicated speed's short window, still well under rev 67
				t.expect(shrinkAt <= FollowSize.MOVE_DELAY + 0.05 and shrinkDone <= 0.3).toBe(true)
				t.expect(growAt <= FollowSize.STOP_DELAY + 0.12 and growDone <= 0.45).toBe(true)
			end
			-- ScaleTo-worthy frames only in tweens: three changes
			t.expect(ev.scaled <= 3 * math.ceil(FollowSize.GROW_TIME / DT + 1)).toBe(true)
			print(
				`[FOL-04 timeline {if own then "own, intent" else "other owner, replicated"}] shrink starts {string.format(
					"%.3f",
					shrinkAt
				)} s after walking, done {string.format("%.3f", shrinkDone)} s; grow starts {string.format(
					"%.3f",
					growAt
				)} s after letting go, done {string.format("%.3f", growDone)} s; {ev.scaled} of 360 frames change size`
			)
		end
	end)
end
