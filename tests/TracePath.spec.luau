--!strict
-- Rev 69 melt model (owner 2026-12-04, design/owner-input/2026-12-04-thaw-p0.md,
-- docs/notes/TRACE-REWORK.md). Pure: runs offline (lune run tools/sim/run_specs.luau TracePath.spec)
-- and in Studio. The beam melts only the samples under its own spot while its point lies on a drawn
-- line: a still beam closes its spot and stops there, a beam beside the line or a stroke that only
-- crosses it melts nothing, a gap left by a fast hand stays open, a wider line takes longer, the next
-- layer waits for the current one; the server's replay of the same samples gives the same melt, its
-- bank caps the time, its argument check refuses forged samples, and a re-sync restores the melt.
-- ThawAssist is the identity by default, its stats act through Modifiers, the power-ratio ease
-- simplifies only above EASE_FROM, and weak ice is off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

-- A melt state with the weak-ice tool (P = OverheatLogic.INSTANT_FROM: no meter, the fair band), so rev
-- 105's instant layers follow the dwell rule alone, as these tests were written for. Review 2026-12-08
-- (low 5): a state without a tool now has no instant layer (fail closed).
local function weakState(...: any): any
	local s = TraceLogic.state(...)
	TraceLogic.setTool(s, OverheatLogic.tool({ ratio = OverheatLogic.INSTANT_FROM }), 1)
	return s
end

local ONE = Vector2.new(1, 1)
local FRAME = 1 / 60
local CONTACT = 0.06

local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

-- a straight seam, an L (a right-angle corner) and a shallow arc
local STRAIGHT = seamOf({ Vector2.new(-1.5, 0), Vector2.new(1.5, 0) })
local CORNER = seamOf({ Vector2.new(-1.5, -1), Vector2.new(0.5, -1), Vector2.new(0.5, 1.2) })
local ARC = (function()
	local pts = {}
	for k = 0, 12 do
		local a = math.pi * (0.15 + 0.7 * k / 12)
		table.insert(pts, Vector2.new(math.cos(a) * 1.6, math.sin(a) * 1.6 - 0.6))
	end
	return seamOf(pts)
end)()
-- a vertical seam crossing STRAIGHT at (0, 0)
local CROSS = seamOf({ Vector2.new(0, -1.5), Vector2.new(0, 1.5) })
-- spec rev 161: a closed shape (a 40-gon circle of radius 1 round (0, 0.3), its last point its first)
local CIRCLE = (function()
	local pts = {}
	for k = 0, 39 do
		local a = 2 * math.pi * k / 40
		pts[k + 1] = Vector2.new(math.cos(a), 0.3 + math.sin(a))
	end
	pts[41] = pts[1]
	return seamOf(pts)
end)()

local function close(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- Melted arc length of a line.
local function meltedOf(l: any): number
	local sum = 0
	for _, m in l.melt do
		sum += m * l.h
	end
	return sum
end

-- Holds the beam at face point p for `seconds` (a landing first).
local function hold(s: any, p: Vector2, seconds: number)
	TraceLogic.sample(s, p.X, p.Y, Trace.START)
	local t = 0
	while t < seconds - 1e-9 do
		TraceLogic.sample(s, p.X, p.Y, FRAME)
		t += FRAME
	end
end

local trace = TraceHand.trace

-- Runs `fn` with instant layers off (rev 105, Config/Trace INSTANT_SECONDS), for the tests of the
-- warm-up on ice whose layers would otherwise be instant.
local function withoutInstant(fn: () -> ())
	local was = Trace.INSTANT_SECONDS
	Trace.INSTANT_SECONDS = 0
	local ok, err = pcall(fn :: any)
	Trace.INSTANT_SECONDS = was
	if not ok then
		error(err, 0)
	end
end

-- The dwell a line needs at `need` seconds per spot: its length / the spot's width x need.
local function dwell(seams: { any }, need: number): number
	local total = 0
	for _, seam in seams do
		total += seam.length
	end
	return total / (2 * Trace.SPOT) * need
end

local function sameMelt(a: any, b: any): boolean
	for i, lines in a.layers do
		for k, l in lines do
			local o = b.layers[i][k]
			for j, m in l.melt do
				if m ~= o.melt[j] then
					return false
				end
			end
		end
	end
	return a.layer == b.layer
end

return function(t: any)
	t.test("TRACE-69 a still beam on the line closes only its own spot, after max(WARMUP, need)", function()
		for _, need in { 0.2, 0.6 } do
			local s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
			local l = s.layers[1][1]
			hold(s, Vector2.new(0, 0), Trace.WARMUP - 2 * FRAME)
			t.expect(TraceLogic.progress(s)).toBe(0) -- nothing melts during the warm-up
			s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
			l = s.layers[1][1]
			hold(s, Vector2.new(0, 0), math.max(Trace.WARMUP, need) - 0.05)
			t.expect(l.open).toBe(#l.melt) -- not closed yet
			hold(s, Vector2.new(0, 0), 10)
			-- only the samples whose centre lies within SPOT of the beam's point melted
			local mid = STRAIGHT.length / 2
			for j, m in l.melt do
				local c = (j - 0.5) * l.h
				if math.abs(c - mid) > Trace.SPOT + 1e-9 then
					t.expect(m).toBe(0)
				else
					t.expect(m >= Trace.CLOSED).toBe(true)
				end
			end
			t.expect(meltedOf(l) <= 2 * Trace.SPOT + l.h + 1e-9).toBe(true)
			t.expect(TraceLogic.complete(s)).toBe(false)
		end
		-- the time to close a spot is its need (a wider line takes longer), never under WARMUP: the
		-- contact held during the warm-up counts once it is over (owner 2026-12-04)
		local function closeTime(need: number): number
			local s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
			local l = s.layers[1][1]
			TraceLogic.sample(s, 0, 0, Trace.START)
			local time = 0
			while l.open == #l.melt and time < 20 do
				TraceLogic.sample(s, 0, 0, FRAME)
				time += FRAME
			end
			return time
		end
		withoutInstant(function()
			t.expect(close(closeTime(0.05), Trace.WARMUP, 2 * FRAME)).toBe(true)
		end)
		t.expect(close(closeTime(0.2), math.max(Trace.WARMUP, 0.2), 2 * FRAME)).toBe(true)
		t.expect(close(closeTime(0.8), 0.8, 2 * FRAME)).toBe(true)
		-- rev 105: on an instant layer (its dwell 3 / 0.24 x 0.05 = 0.63 s, under INSTANT_SECONDS) the
		-- spot closes at once, still only the spot; rev 121: once the short instant warm-up is gathered
		-- (Config/Trace INSTANT_WARMUP), not on the first frame
		t.expect(close(closeTime(0.05), Trace.INSTANT_WARMUP, 2 * FRAME)).toBe(true)
		t.expect(closeTime(0.05) < Trace.WARMUP).toBe(true)
		local s = weakState({ { STRAIGHT } }, ONE, 0.05, CONTACT)
		local l = s.layers[1][1]
		hold(s, Vector2.new(0, 0), 10)
		t.expect(meltedOf(l) <= 2 * Trace.SPOT + l.h + 1e-9).toBe(true)
		t.expect(TraceLogic.complete(s)).toBe(false)
	end)

	t.test("TRACE-69 owner 2026-12-04: a stroke melts from where it started, every sample it held", function()
		-- Studio before the fix: a stroke along a line at 2 units/s left the first 5 of 13 samples open
		-- (its warm-up melted nothing), and coming back to them cost another warm-up each time
		for _, v in { 1, 2, 3, 4 } do
			for _, seam in { STRAIGHT, CORNER, ARC } do
				local s = weakState({ { seam } }, ONE, 0.01, CONTACT)
				local l = s.layers[1][1]
				local a = TraceLogic.pointAt(seam, 0)
				TraceLogic.sample(s, a.X, a.Y, Trace.START)
				local at = 0
				while at < seam.length do
					at = math.min(seam.length, at + v * FRAME)
					local p = TraceLogic.pointAt(seam, at)
					TraceLogic.sample(s, p.X, p.Y, FRAME)
				end
				-- one pass melts every sample it held (each needs only 0.01 s here)
				t.expect(l.open).toBe(0)
			end
		end
		-- a still beam on an open piece closes it once the warm-up is over, whatever was melted before
		local s = weakState({ { STRAIGHT } }, ONE, 0.05, CONTACT)
		local l = s.layers[1][1]
		for j = 1, #l.melt do
			if j ~= 3 then
				l.melt[j] = 1
			end
		end
		l.open = 1
		local p = TraceLogic.pointAt(STRAIGHT, 2.5 * l.h)
		hold(s, p, Trace.WARMUP + 2 * FRAME)
		t.expect(l.open).toBe(0)
	end)

	t.test("TRACE-69 a beam held beside the line (outside the contact) melts nothing", function()
		for _, seam in { STRAIGHT, CORNER, ARC } do
			local s = weakState({ { seam } }, ONE, 0.2, CONTACT)
			local mid = TraceLogic.pointAt(seam, seam.length / 2)
			-- a point off the line by more than the contact (perpendicular to the seam at its middle)
			local a = TraceLogic.pointAt(seam, seam.length / 2 - 0.01)
			local b = TraceLogic.pointAt(seam, seam.length / 2 + 0.01)
			local d = (b - a).Unit
			local n = Vector2.new(-d.Y, d.X)
			for _, off in { CONTACT + 0.01, CONTACT + 0.05, 0.3 } do
				local p = mid + n * off
				t.expect(TraceLogic.onLine(s, p.X, p.Y)).toBe(false)
				hold(s, p, 30)
				t.expect(TraceLogic.progress(s)).toBe(0)
			end
			-- just inside the contact it melts
			local p = mid + n * (CONTACT - 0.01)
			t.expect(TraceLogic.onLine(s, p.X, p.Y)).toBe(true)
			hold(s, p, 2)
			t.expect(TraceLogic.progress(s) > 0).toBe(true)
		end
	end)

	t.test("TRACE-69 an honest trace completes at 60 and 12 fps; the time follows the width", function()
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for _, need in { 0.1, 0.3 } do
				for _, fps in { 60, 12 } do
					local s = weakState({ { seam } }, ONE, need, CONTACT)
					local used = trace(s, { fps = fps })
					t.expect(TraceLogic.complete(s)).toBe(true)
					-- at least the dwell the line needs, at most twice it plus a second of overhead
					local d = dwell({ seam }, need)
					t.expect(used >= d * 0.95).toBe(true)
					t.expect(used <= 2 * d + 1).toBe(true)
				end
			end
		end
	end)

	t.test("TRACE-69 a fast single pass leaves the line open; the gaps stay open off the line", function()
		local s = weakState({ { STRAIGHT } }, ONE, 0.3, CONTACT)
		TraceLogic.sample(s, -1.5, 0, Trace.START)
		local x = -1.5
		while x < 1.5 do
			x = math.min(1.5, x + 6 * FRAME) -- 6 units/s: each spot under the beam for 0.04 s
			TraceLogic.sample(s, x, 0, FRAME)
		end
		local after = TraceLogic.progress(s)
		t.expect(after < 0.2).toBe(true)
		t.expect(TraceLogic.complete(s)).toBe(false)
		-- the beam off the line for 10 s: nothing changes
		hold(s, Vector2.new(0, 0.5), 10)
		t.expect(TraceLogic.progress(s)).toBe(after)
	end)

	t.test("TRC-05 lateral motion neither borrows nor loses contact at the edge of the spot", function()
		for _, seam in { STRAIGHT, CROSS } do
			for _, offset in { 0.005, -0.005 } do
				local s = weakState({ { seam } }, ONE, 0.5, CONTACT)
				local l = s.layers[1][1]
				local j = math.floor(#l.melt / 2)
				local at = (j - 0.5) * l.h - 1.5 + Trace.SPOT + offset
				local side = 0.018
				for i = 0, 30 do
					local x, y = at, side
					if seam == CROSS then
						x, y = y, x
					end
					TraceLogic.sample(s, x, y, if i == 0 then Trace.START else FRAME)
					side = -side
				end
				t.expect(l.melt[j]).toBe(if offset > 0 then 0 else 1)
				t.expect(l.melt[j + 1]).toBe(1)
			end
		end
	end)

	t.test("TRC-05 a steady sweep with lateral jitter keeps its real dwell, including fast passes", function()
		for _, pace in { 1, 1.1, 1.35 } do
			local s = weakState({ { STRAIGHT } }, ONE, 0.5, CONTACT)
			local l = s.layers[1][1]
			local v = 2 * Trace.SPOT * pace / s.need
			local x, y = -1.5, 0.018
			TraceLogic.sample(s, x, y, Trace.START)
			while x < 1.5 do
				local dx = math.min(1.5 - x, v * FRAME)
				x, y = x + dx, -y
				TraceLogic.sample(s, x, y, dx / v)
			end
			local before = TraceLogic.progress(s)
			TraceLogic.lift(s)
			t.expect(TraceLogic.progress(s)).toBe(before)
			for _, m in l.melt do
				t.expect(close(m, 1 / pace, 1e-5)).toBe(true)
			end
		end
	end)

	-- One pass along a whole seam at `pace` x the closing pace (2 SPOT / need: a middle spot under the
	-- beam for exactly its need) at `fps`, from either end, no wait at the ends.
	local function steadyPass(seam: any, need: number, pace: number, fps: number, reverse: boolean): any
		local s = weakState({ { seam } }, ONE, need, CONTACT)
		local v = pace * 2 * Trace.SPOT / need
		local at = if reverse then seam.length else 0
		local p = TraceLogic.pointAt(seam, at)
		TraceLogic.sample(s, p.X, p.Y, Trace.START)
		repeat
			-- the last frame reaches the end in its share of the frame (a steady hand, no wait there)
			local step = math.min(v / fps, if reverse then at else seam.length - at)
			at = if reverse then math.max(0, at - step) else math.min(seam.length, at + step)
			p = TraceLogic.pointAt(seam, at)
			TraceLogic.sample(s, p.X, p.Y, step / v)
		until at <= 0 or at >= seam.length
		TraceLogic.lift(s)
		return s
	end

	t.test("QA 2026-12-05 P1 one steady pass on slow-dwell ice opens the whole line, both ends, either way", function()
		-- Studio full-matrix QA: on Legendary and Divine ice one steady pass stopped at 0.96-0.99 and
		-- the line's ends stayed open until the player held the beam on them
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for _, need in { 0.3, 0.6, 1.2 } do
				for _, fps in { 60, 30 } do
					for _, reverse in { false, true } do
						local s = steadyPass(seam, need, 0.9, fps, reverse)
						local l = s.layers[1][1]
						t.expect(l.melt[1] >= Trace.CLOSED).toBe(true)
						t.expect(l.melt[#l.melt] >= Trace.CLOSED).toBe(true)
						t.expect(TraceLogic.complete(s)).toBe(true)
					end
				end
			end
		end
	end)

	t.test(
		"QA 2026-12-05 P1 a steady pass gives the end samples the middle's contact; the middle is not faster",
		function()
			for _, seam in { STRAIGHT, CORNER, ARC } do
				local l = weakState({ { seam } }, ONE, 0.5, CONTACT).layers[1][1]
				-- the middle as designed; the boost only where the spot's stretch is cut off by an end
				local n = #l.melt
				t.expect(TraceLogic.endBoost(l, math.floor(n / 2))).toBe(1)
				t.expect(TraceLogic.endBoost(l, 1) > 1 and TraceLogic.endBoost(l, 1) <= 2).toBe(true)
				t.expect(TraceLogic.endBoost(l, n) > 1 and TraceLogic.endBoost(l, n) <= 2).toBe(true)
				for _, fps in { 60, 30 } do
					-- too fast (1.35 x the closing pace): every sample, ends included, takes the same 1 / 1.35
					-- of its need. A uniform 9–17% left must also stay visible.
					local s = steadyPass(seam, 0.5, 1.35, fps, false)
					local m = s.layers[1][1].melt
					for j = 1, #m do
						t.expect(close(m[j], 1 / 1.35, 0.03)).toBe(true)
					end
					t.expect(TraceLogic.complete(s)).toBe(false)
					t.expect(TraceLogic.complete(steadyPass(seam, 0.5, 1.1, fps, false))).toBe(false)
					t.expect(TraceLogic.complete(steadyPass(seam, 0.5, 1.2, fps, false))).toBe(false)
				end
			end
		end
	)

	t.test("QA 2026-12-05 round 2: a pass at the closing pace itself finishes the line (SNAP)", function()
		-- Studio: one pass at exactly 1.0 x the closing pace left Celestial lines at 0.994-0.9999 by
		-- frame-step rounding, so the layer never finished; a sample at SNAP or more closes outright
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for _, need in { 0.3, 0.6, 1.2 } do
				for _, fps in { 60, 30, 24 } do
					for _, pace in { 1.0, 1.01 } do
						local s = steadyPass(seam, need, pace, fps, false)
						t.expect(TraceLogic.complete(s)).toBe(true)
					end
				end
			end
		end
		-- and a nearly closed sample is never left hanging: whatever crosses SNAP lands at exactly 1
		local s = weakState({ { STRAIGHT } }, ONE, 0.5, CONTACT)
		local l = s.layers[1][1]
		l.melt[3] = Trace.SNAP - 0.001
		hold(s, Vector2.new((3 - 0.5) * l.h - 1.5, 0), Trace.WARMUP + 0.05)
		t.expect(l.melt[3]).toBe(1)
	end)

	-- A real hand's pass along a seam at `pace` x the closing pace (tests/TraceHand.pass): speed swinging
	-- 10 %, frames 20 %, 20 ms of lag round the bends, `jitter` px of wander at 100 px per unit, whole px.
	local function realPass(seam: any, need: number, pace: number, seed: number, jitter: number): any
		local s = weakState({ { seam } }, ONE, need, CONTACT)
		TraceHand.pass(s, 1, {
			pace = pace,
			ppu = 100,
			jitter = jitter,
			dtVar = 0.2,
			speedVar = 0.1,
			lag = 0.02,
			pixel = true,
			seed = seed,
		})
		return s
	end

	t.test("TRC-02 real passes: careful coverage closes, visibly missed samples remain open", function()
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for _, need in { 0.3, 0.6, 1.2 } do
				for seed = 1, 4 do
					local careful = realPass(seam, need, 0.8, seed, 3)
					t.expect(TraceLogic.complete(careful)).toBe(true)
					local s = realPass(seam, need, 1, seed, 3)
					local remaining = 0
					for _, m in s.layers[1][1].melt do
						if m < Trace.CLOSED then
							remaining += 1
						end
					end
					t.expect(TraceLogic.complete(s)).toBe(remaining == 0)
				end
			end
		end
		-- clearly too fast (1.35 x; round 4, was 1.2 x): the line stays open, its gaps visible
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for seed = 1, 4 do
				t.expect(TraceLogic.complete(realPass(seam, 0.6, 1.35, seed, 3))).toBe(false)
			end
		end
	end)

	t.test("TRC-02 AC8 gate D7: the hit glow shows on open lines only (onClosed)", function()
		-- Studio: holding the beam on a closed line showed the white hit glow there
		local s = weakState({ { STRAIGHT, CROSS } }, ONE, 0.5, CONTACT)
		local l, cross = s.layers[1][1], s.layers[1][2]
		local left, right = Vector2.new(-1.2, 0), Vector2.new(1.2, 0)
		t.expect(TraceLogic.onClosed(s, left.X, left.Y)).toBe(false) -- open line
		t.expect(TraceLogic.onClosed(s, 0, 1)).toBe(false) -- open line
		t.expect(TraceLogic.onClosed(s, -1.2, 0.5)).toBe(false) -- off every line
		-- the left half of STRAIGHT closed: closed there, open on its right half
		for j = 1, #l.melt do
			if (j - 0.5) * l.h < 1.5 - 0.3 then
				l.melt[j] = 1
			end
		end
		t.expect(TraceLogic.onClosed(s, left.X, left.Y)).toBe(true)
		t.expect(TraceLogic.onClosed(s, right.X, right.Y)).toBe(false)
		-- where a closed line meets an open one the beam is on the open one: the glow stays
		for j = 1, #l.melt do
			l.melt[j] = 1
		end
		l.open = 0
		t.expect(TraceLogic.onClosed(s, right.X, right.Y)).toBe(true)
		t.expect(TraceLogic.onClosed(s, 0, 0)).toBe(false)
		for j = 1, #cross.melt do
			cross.melt[j] = 1
		end
		cross.open = 0
		t.expect(TraceLogic.onClosed(s, 0, 0)).toBe(true)
	end)

	t.test("TRC-02: 70% closed and 30% nearly melted stays open through hold, switch, lift and replay", function()
		for _, fill in { 0.94, 0.97 } do
			local s = weakState({ { STRAIGHT, CROSS } }, ONE, 0.5, CONTACT)
			local l = s.layers[1][1]
			local first = math.floor(#l.melt * 0.7) + 1
			for j = 1, #l.melt do
				l.melt[j] = if j < first then 1 else fill
			end
			l.open = #l.melt - first + 1
			hold(s, Vector2.new(-1, 0), Trace.WARMUP + 1)
			TraceLogic.sample(s, 0, 1, FRAME)
			TraceLogic.lift(s)
			t.expect(l.open).toBe(#l.melt - first + 1)
			t.expect(TraceLogic.lineClosed(l)).toBe(false)
			local copy = weakState({ { STRAIGHT, CROSS } }, ONE, 0.5, CONTACT)
			TraceLogic.restore(copy, TraceLogic.snapshot(s))
			TraceLogic.replay(copy, { -1, 0, Trace.START, -1, 0, 0.1, 0, 0, Trace.LIFT }, 1)
			t.expect(copy.layers[1][1].open).toBe(l.open)
			for j = first, #l.melt do
				hold(s, Vector2.new((j - 0.5) * l.h - 1.5, 0), Trace.WARMUP + 0.1)
			end
			t.expect(TraceLogic.lineClosed(l)).toBe(true)
			t.expect(TraceLogic.complete(s)).toBe(false)
		end
		-- the server's replay of a real pass finishes the same line at the same sample
		local client = weakState({ { CORNER } }, ONE, 0.6, CONTACT)
		local flat = TraceHand.pass(
			client,
			1,
			{ ppu = 100, jitter = 3, dtVar = 0.2, speedVar = 0.1, lag = 0.02, pixel = true, seed = 7 }
		)
		local server = weakState({ { CORNER } }, ONE, 0.6, CONTACT)
		TraceLogic.replay(server, flat, math.huge)
		t.expect(TraceLogic.complete(client)).toBe(TraceLogic.complete(server))
		t.expect(sameMelt(client, server)).toBe(true)
	end)

	-- Round 4 (Studio gate on 2df9746, docs/reviews/2026-12-05-thaw-round4.md) -------------------------

	t.test(
		"round 4 HIGH: a drag carried across a layer burst melts nothing on the next layer; a lift starts it",
		function()
			-- Studio: a drag that went on after a layer burst melted the next layer's line where it ran over
			-- it (Divine layer 2 line 1 appeared at 0.568; the owner's "some lines appear already half-thawed").
			-- Worst case here: the next layer's line lies right under the drag (the same STRAIGHT), or crosses
			-- it (CROSS), and the drag goes on along it, or the beam stays still where the burst left it.
			local need = 0.15
			-- just under the designed grace and a fresh warm-up (fixed: the run without the grace uses it too)
			local window = Trace.BURST_GRACE + Trace.WARMUP - 2 * FRAME
			local function run(second: any, carry: "drag" | "still"): (any, { number })
				local s = weakState({ { STRAIGHT }, { second } }, ONE, need, CONTACT)
				local flat: { number } = {}
				local function feed(u: number, v: number, dt: number)
					TraceLogic.sample(s, u, v, dt)
					table.insert(flat, u)
					table.insert(flat, v)
					table.insert(flat, dt)
				end
				-- along STRAIGHT and back at 0.6 units/s, the button held, until layer 1 bursts
				local x, dir = -1.5, 1
				feed(x, 0, Trace.START)
				for _ = 1, 100000 do
					if s.layer ~= 1 then
						break
					end
					x += dir * 0.6 * FRAME
					if x >= 1.5 or x <= -1.5 then
						x, dir = math.clamp(x, -1.5, 1.5), -dir
					end
					feed(x, 0, FRAME)
				end
				t.expect(s.layer).toBe(2)
				-- the drag goes on over the new layer for just under the grace and a fresh warm-up
				local carried = 0
				while carried < window do
					if carry == "drag" then
						x += dir * 0.6 * FRAME
						if x >= 1.5 or x <= -1.5 then
							x, dir = math.clamp(x, -1.5, 1.5), -dir
						end
					end
					feed(x, 0, FRAME)
					carried += FRAME
				end
				return s, flat
			end
			for _, second in { STRAIGHT, CROSS } do
				for _, carry in { "drag", "still" } do
					local s, flat = run(second, carry :: any)
					for _, m in s.layers[2][1].melt do
						t.expect(m).toBe(0)
					end
					-- the server's replay of the same samples agrees, the grace included
					local server = weakState({ { STRAIGHT }, { second } }, ONE, need, CONTACT)
					TraceLogic.replay(server, flat, math.huge)
					t.expect(sameMelt(s, server)).toBe(true)
					-- a lift, then a press on the new line: the usual warm-up, then it melts under the beam
					TraceLogic.sample(s, 0, 0, Trace.LIFT)
					hold(s, Vector2.new(0, if second == CROSS then 0.8 else 0), Trace.WARMUP + need + 0.1)
					t.expect(meltedOf(s.layers[2][1]) > 0).toBe(true)
				end
			end
			-- without the grace the same carried drag melts the next layer (the gate's defect)
			local saved = Trace.BURST_GRACE
			Trace.BURST_GRACE = 0
			local s = run(STRAIGHT, "drag")
			Trace.BURST_GRACE = saved
			t.expect(meltedOf(s.layers[2][1]) > 0).toBe(true)
			-- a carried drag that stays on the new line past the grace and a warm-up melts only under the beam
			s = run(STRAIGHT, "still")
			for _ = 1, 30 do
				TraceLogic.sample(s, s.lastX, s.lastY, FRAME)
			end
			local l = s.layers[2][1]
			local at = TraceLogic.project(STRAIGHT, Vector2.new(s.lastX, s.lastY), 0, STRAIGHT.length)
			for j, m in l.melt do
				if math.abs((j - 0.5) * l.h - at) > Trace.SPOT + 1e-9 then
					t.expect(m).toBe(0)
				end
			end
		end
	)

	t.test("round 4 HIGH D6: replay preserves unfinished tips when the hand lifts early", function()
		-- Studio: a 1.0 x pass on a Divine Core opened 2 of 6 lines; the rest stayed dashed at
		-- 0.909-0.939 with half-melted tails: the hand let go at the end, and the finish ran only while
		-- the beam was still on the line
		local need = 0.6
		local function pass(seam: any, pace: number, short: number): (any, { number })
			local s = weakState({ { seam } }, ONE, need, CONTACT)
			local flat: { number } = {}
			local function feed(u: number, v: number, dt: number)
				TraceLogic.sample(s, u, v, dt)
				table.insert(flat, u)
				table.insert(flat, v)
				table.insert(flat, dt)
			end
			local v = pace * 2 * Trace.SPOT / need
			local stop = seam.length - short
			local at = 0
			local p = TraceLogic.pointAt(seam, at)
			feed(p.X, p.Y, Trace.START)
			while at < stop do
				local step = math.min(v * FRAME, stop - at)
				at += step
				p = TraceLogic.pointAt(seam, at)
				feed(p.X, p.Y, step / v)
			end
			return s, flat
		end
		for _, seam in { STRAIGHT, CORNER, ARC } do
			for _, short in { 0, 0.04, 0.08 } do
				-- A lift must not erase an unfinished tip on either peer.
				local s, flat = pass(seam, 1.0, short)
				local l = s.layers[1][1]
				if short > 0 then
					t.expect(l.melt[#l.melt] < Trace.SNAP).toBe(true)
					t.expect(TraceLogic.complete(s)).toBe(false)
				end
				TraceLogic.sample(s, 0, 0, Trace.LIFT)
				table.insert(flat, 0)
				table.insert(flat, 0)
				table.insert(flat, Trace.LIFT)
				t.expect(TraceLogic.complete(s)).toBe(short == 0)
				local server = weakState({ { seam } }, ONE, need, CONTACT)
				TraceLogic.replay(server, flat, math.huge)
				t.expect(sameMelt(s, server)).toBe(true)
				-- Skipping the lift cannot complete an untouched tip either.
				local old = weakState({ { seam } }, ONE, need, CONTACT)
				TraceLogic.replay(old, table.move(flat, 1, #flat - 3, 1, {}), math.huge)
				t.expect(TraceLogic.complete(old)).toBe(short == 0)
			end
			-- clearly too fast (1.35 x): open after the lift too, its gaps visible
			local fast = pass(seam, 1.35, 0)
			TraceLogic.sample(fast, 0, 0, Trace.LIFT)
			t.expect(TraceLogic.complete(fast)).toBe(false)
		end
		-- A gap at either tip matters as much as an interior gap.
		local s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		local l = s.layers[1][1]
		for j = 1, #l.melt do
			l.melt[j] = 1
		end
		l.melt[1], l.melt[#l.melt] = 0.1, 0
		l.open = 2
		t.expect(TraceLogic.lineClosed(l)).toBe(false)
		l.melt[4] = 0.5
		l.open = 3
		t.expect(TraceLogic.lineClosed(l)).toBe(false)
		-- a lift off a line the beam never warmed finishes nothing
		l.melt[4] = 1
		l.open = 2
		TraceLogic.sample(s, -1.5 + (#l.melt / 2) * l.h, 0, Trace.START)
		TraceLogic.sample(s, -1.5 + (#l.melt / 2) * l.h, 0, FRAME)
		TraceLogic.sample(s, 0, 0, Trace.LIFT)
		t.expect(l.open).toBe(2)
	end)

	t.test("round 4: lifts are reported (Trace.LIFT): checked, replayed unscaled, carried by a re-sync", function()
		t.expect(TraceLogic.samplesOk({ 0, 0, Trace.START, 0.1, 0, 0.016, 0, 0, Trace.LIFT })).toBe(true)
		t.expect(TraceLogic.samplesOk({ 0, 0, -3 })).toBe(false)
		-- a report over the bank scales its times, never the lift marker
		local s = weakState({ { STRAIGHT } }, ONE, 0.5, CONTACT)
		local used, scaled = TraceLogic.replay(s, { -1, 0, Trace.START, -0.9, 0, 0.2, 0, 0, Trace.LIFT }, 0.1)
		t.expect(scaled).toBe(true)
		t.expect(close(used, 0.1, 1e-9)).toBe(true)
		t.expect(s.lastX).toBe(nil)
		-- a re-sync in the middle of a burst's grace carries it (and the line the beam is on); a lift ends it
		local function burst(): any
			local b = weakState({ { STRAIGHT }, { STRAIGHT } }, ONE, 0.15, CONTACT)
			hold(b, Vector2.new(0, 0), Trace.WARMUP + 0.05)
			local l = b.layers[1][1]
			for j = 1, #l.melt do
				l.melt[j] = 1
			end
			l.melt[math.ceil(#l.melt / 2)] = 0.97
			l.open = 1
			TraceLogic.sample(b, 0.01, 0, FRAME)
			return b
		end
		local lifted = burst()
		t.expect(lifted.layer).toBe(2)
		t.expect(lifted.grace > 0).toBe(true)
		TraceLogic.sample(lifted, 0, 0, Trace.LIFT)
		t.expect(lifted.grace).toBe(0)
		local carry = burst()
		local copy = weakState({ { STRAIGHT }, { STRAIGHT } }, ONE, 0.15, CONTACT)
		TraceLogic.restore(copy, TraceLogic.snapshot(carry))
		t.expect(copy.grace).toBe(carry.grace)
		t.expect(copy.hit).toBe(carry.hit)
		for _ = 1, 60 do
			TraceLogic.sample(carry, 0.02, 0, FRAME)
			TraceLogic.sample(copy, 0.02, 0, FRAME)
		end
		t.expect(sameMelt(carry, copy)).toBe(true)
	end)

	t.test("TRACE-69 strokes that only cross a line melt nothing (WARMUP)", function()
		-- rev 105: also with the slip grace (a crossing is on the line for a moment and off it for long,
		-- so the grace it earns is that moment), at 1 to 8 crossings a second
		for _, hz in { 0.5, 1, 2, 4 } do
			local s = weakState({ { STRAIGHT } }, ONE, 0.1, CONTACT)
			TraceLogic.sample(s, -1.2, -0.5, Trace.START)
			local time, x, dir = 0, -1.2, 1
			while time < 20 do
				-- across the line and back, drifting along it
				local y = 0.5 * math.sin(time * 2 * math.pi * hz)
				x += 0.05 * FRAME * dir
				if math.abs(x) > 1.2 then
					dir = -dir
				end
				TraceLogic.sample(s, x, y, FRAME)
				time += FRAME
			end
			t.expect(TraceLogic.progress(s)).toBe(0)
		end
	end)

	t.test("rev 105 a slip off the line keeps the warm-up; the grace is the warm-up gathered", function()
		-- owner 2026-12-05 "it sometimes does not register hits": before, 0.2 s on the line then a 0.2 s
		-- slip drained the warm-up to nothing and dropped the contact held (the hand had to start over)
		local need = 0.3 -- dwell 3 / 0.24 x 0.3 = 3.75 s: not instant
		local s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		local l = s.layers[1][1]
		-- rev 125: inside the (shorter) warm-up, three quarters of it gathered
		local g = 0.75 * Trace.WARMUP
		hold(s, Vector2.new(0, 0), g)
		t.expect(s.held).toBe(true)
		-- off the line, 0.5 above it (a hop of 0.1 ms, so the stroke's part on the line adds nothing to
		-- speak of), then a little under the warm-up gathered there: within the grace, nothing drains
		local function off(st: any, frames: number)
			TraceLogic.sample(st, 0, 0.5, 1e-4)
			for _ = 1, frames do
				TraceLogic.sample(st, 0, 0.5, FRAME)
			end
		end
		local onFor = s.onFor
		off(s, math.floor(g / FRAME) - 1)
		t.expect(close(s.onFor, onFor, 1e-3)).toBe(true)
		t.expect(s.held).toBe(true)
		-- back on the line: the warm-up goes on from where it was; the spot closes after max(WARMUP, need) of
		-- contact in all (the slip not counted)
		local time = onFor
		while l.open == #l.melt and time < 5 do
			TraceLogic.sample(s, 0, 0, FRAME)
			time += FRAME
		end
		t.expect(close(time, math.max(Trace.WARMUP, need), 2 * FRAME)).toBe(true)
		-- a slip longer than the grace drains at WARM_DRAIN once the grace is over
		local d = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(d, Vector2.new(0, 0), g)
		local before = d.onFor
		-- off past the grace (the warm-up gathered), not long enough to drain it all
		local frames = math.floor((before + 0.6 * before / Trace.WARM_DRAIN) / FRAME)
		off(d, frames)
		local grace = math.min(Trace.SLIP_GRACE, before)
		t.expect(frames * FRAME > grace).toBe(true)
		t.expect(close(d.onFor, before - Trace.WARM_DRAIN * (frames * FRAME - grace), 1e-3)).toBe(true)
		-- the grace is never more than SLIP_GRACE: a warm beam off the line for long breaks the contact
		local w = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(w, Vector2.new(0, 0), Trace.WARMUP + 0.05)
		off(w, math.ceil((Trace.SLIP_GRACE + (Trace.WARMUP + Trace.WARM_HOLD) / Trace.WARM_DRAIN) / FRAME) + 2)
		t.expect(w.onK).toBe(0)
		t.expect(w.held).toBe(false)
		-- the server replays the same samples (slips included) to the same melt
		local flat = {}
		local function send(st: any, x: number, y: number, dt: number)
			TraceLogic.sample(st, x, y, dt)
			table.insert(flat, x)
			table.insert(flat, y)
			table.insert(flat, dt)
		end
		local c = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		send(c, -1, 0, Trace.START)
		for f = 1, 90 do
			local y = if f % 20 >= 14 then 0.5 else 0
			send(c, -1 + f * 0.01, y, FRAME)
		end
		local server = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		TraceLogic.replay(server, flat, math.huge)
		t.expect(sameMelt(c, server)).toBe(true)
		t.expect(TraceLogic.progress(c) > 0).toBe(true)
		-- a re-sync mid-slip keeps the slip's state on both sides
		local mid = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(mid, Vector2.new(0, 0), 0.2)
		off(mid, 1)
		local copy = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		TraceLogic.restore(copy, TraceLogic.snapshot(mid))
		t.expect(copy.offFor).toBe(mid.offFor)
		t.expect(copy.slip).toBe(mid.slip)
		for _ = 1, 30 do
			TraceLogic.sample(mid, 0, 0.5, FRAME)
			TraceLogic.sample(copy, 0, 0.5, FRAME)
		end
		t.expect(copy.onFor).toBe(mid.onFor)
		t.expect(copy.onK).toBe(mid.onK)
	end)

	t.test("rev 105 an instant layer: no warm-up, no dwell bar, opens only under the beam", function()
		-- owner 2026-12-05: a segment under 1 s at that depth for this player's tool melts as the beam
		-- passes. STRAIGHT at need 0.05: its layer's dwell 3 / 0.24 x 0.05 = 0.63 s
		local need = 0.05
		local s = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		t.expect(TraceLogic.layerDwell(s) < Trace.INSTANT_SECONDS).toBe(true)
		t.expect(TraceLogic.instant(s)).toBe(true)
		-- one pass end to end at 3 units/s (a second for the line) opens all of it
		local l = s.layers[1][1]
		local flat = {}
		local function send(st: any, x: number, y: number, dt: number)
			TraceLogic.sample(st, x, y, dt)
			table.insert(flat, x)
			table.insert(flat, y)
			table.insert(flat, dt)
		end
		send(s, -1.5, 0, Trace.START)
		t.expect(TraceLogic.spotShare(s)).toBe(nil) -- no dwell bar
		local x = -1.5
		while x < 1.5 do
			x = math.min(1.5, x + 3 * FRAME)
			send(s, x, 0, FRAME)
		end
		t.expect(l.open).toBe(0)
		t.expect(TraceLogic.complete(s)).toBe(true)
		-- the server's replay of the same samples agrees
		local server = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		TraceLogic.replay(server, flat, math.huge)
		t.expect(sameMelt(s, server)).toBe(true)
		t.expect(TraceLogic.complete(server)).toBe(true)
		-- half a pass opens only the part the spot went over
		local h = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		TraceLogic.sample(h, -1.5, 0, Trace.START)
		x = -1.5
		while x < 0 do
			x = math.min(0, x + 3 * FRAME)
			TraceLogic.sample(h, x, 0, FRAME)
		end
		local hl = h.layers[1][1]
		for j, m in hl.melt do
			local c = (j - 0.5) * hl.h
			if c > 1.5 + Trace.SPOT + 1e-9 then
				t.expect(m).toBe(0)
			end
		end
		t.expect(hl.open > 0).toBe(true)
		-- beside the line (outside the contact) a still beam and a pass melt nothing
		local b = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(b, Vector2.new(0, CONTACT + 0.02), 10)
		TraceLogic.sample(b, -1.5, CONTACT + 0.02, Trace.START)
		x = -1.5
		while x < 1.5 do
			x = math.min(1.5, x + 3 * FRAME)
			TraceLogic.sample(b, x, CONTACT + 0.02, FRAME)
		end
		t.expect(TraceLogic.progress(b)).toBe(0)
		-- a jump along the line (a lift, a landing further on) leaves the part between open
		local j = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(j, Vector2.new(-1.2, 0), 0.1)
		TraceLogic.lift(j)
		hold(j, Vector2.new(1.2, 0), 0.1)
		local jl = j.layers[1][1]
		for k, m in jl.melt do
			local c = (k - 0.5) * jl.h
			if c > 0.3 + Trace.SPOT + 1e-9 and c < 2.7 - Trace.SPOT - 1e-9 then
				t.expect(m).toBe(0)
			end
		end
		-- a stroke faster than INSTANT_SPEED melts by its time, as before (a forged sweep opens nothing)
		local f = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		TraceLogic.sample(f, -1.5, 0, Trace.START)
		TraceLogic.sample(f, 1.5, 0, 3 / (2 * Trace.INSTANT_SPEED))
		t.expect(f.layers[1][1].open).toBe(#f.layers[1][1].melt)
		-- A warm beam moving sideways still uses its full speed for the instant limit.
		local lateral = weakState({ { STRAIGHT } }, ONE, need, CONTACT)
		hold(lateral, Vector2.new(-1, 0), Trace.INSTANT_WARMUP + FRAME)
		local duration = 0.036 / (2 * Trace.INSTANT_SPEED)
		TraceLogic.sample(lateral, 0, -0.018, Trace.START)
		TraceLogic.sample(lateral, 0, 0.018, duration)
		local melt = lateral.layers[1][1].melt
		t.expect(close(melt[math.floor(#melt / 2)], duration / lateral.need, 1e-6)).toBe(true)
		-- a deep layer of the same ice is not instant: its dwell is its own
		local deep = weakState({ { STRAIGHT }, { STRAIGHT, CROSS, ARC } }, ONE, 0.07, CONTACT)
		t.expect(TraceLogic.layerDwell(deep, 1) < Trace.INSTANT_SECONDS).toBe(true)
		t.expect(TraceLogic.layerDwell(deep, 2) >= Trace.INSTANT_SECONDS).toBe(true)
	end)

	t.test("rev 121 instant ice: a click, crossings and a carried drag open nothing; a trace still opens", function()
		-- owner 2026-12-05 night: "some cracks appear with gaps, as if the laser had already gone over
		-- them". Rev 105 opened every spot an instant layer's line was touched at, so the click that
		-- entered focus, the pointer moving to the next line with the button held and a drag carried on
		-- after the burst grace cut gaps into lines nobody traced. The desktop contact (0.16 units at
		-- 80 px per unit) and a 3-layer-free face: STRAIGHT and CROSS at need 0.03 (dwell 0.75 s).
		local need, contact = 0.03, 0.16
		local function fresh(): any
			local s = weakState({ { STRAIGHT, CROSS } }, ONE, need, contact)
			t.expect(TraceLogic.instant(s)).toBe(true)
			return s
		end
		-- the entry click: 0.1 s on a line (BeamLogic.BEGIN_GRACE never melts its first 0.05 s anyway)
		local c = fresh()
		hold(c, Vector2.new(-1, 0), 0.1)
		TraceLogic.lift(c)
		t.expect(TraceLogic.progress(c)).toBe(0)
		-- moving to another line with the button held, square across both lines at 300 and 600 px/s
		for _, pxs in { 300, 600 } do
			local m = fresh()
			local v = pxs / 80
			local path = {
				Vector2.new(-1, -1.2),
				Vector2.new(-1, 1.2),
				Vector2.new(1, 1.2),
				Vector2.new(1, -1.2),
				Vector2.new(-1, -1.2),
			}
			TraceLogic.sample(m, path[1].X, path[1].Y, Trace.START)
			for i = 2, #path do
				local a, b = path[i - 1], path[i]
				local frames = math.ceil((b - a).Magnitude / v / FRAME)
				for f = 1, frames do
					local p = a:Lerp(b, f / frames)
					TraceLogic.sample(m, p.X, p.Y, FRAME)
				end
			end
			t.expect(TraceLogic.progress(m)).toBe(0)
		end
		-- a trace along STRAIGHT at 3 units/s opens it end to end (the warm-up's contact opens when the line
		-- warms, so the first stretch is not left behind), and the server's replay agrees
		local tr = fresh()
		local flat = {}
		local function send(x: number, y: number, dt: number)
			TraceLogic.sample(tr, x, y, dt)
			table.insert(flat, x)
			table.insert(flat, y)
			table.insert(flat, dt)
		end
		send(-1.5, 0, Trace.START)
		local x = -1.5
		while x < 1.5 do
			x = math.min(1.5, x + 3 * FRAME)
			send(x, 0, FRAME)
		end
		t.expect(tr.layers[1][1].open).toBe(0)
		local server = weakState({ { STRAIGHT, CROSS } }, ONE, need, contact)
		TraceLogic.replay(server, flat, math.huge)
		t.expect(sameMelt(tr, server)).toBe(true)
		-- a drag carried on after the burst: STRAIGHT closes, CROSS (the next layer) appears; the drag goes
		-- back along y = 0 at 2.5 units/s and crosses CROSS after the burst grace: it stays whole
		local d = weakState({ { STRAIGHT }, { CROSS } }, ONE, need, 0.12)
		t.expect(TraceLogic.instant(d)).toBe(true)
		TraceLogic.sample(d, -1.5, 0, Trace.START)
		x = -1.5
		while d.layer == 1 and x < 1.5 do
			x = math.min(1.5, x + 3 * FRAME)
			TraceLogic.sample(d, x, 0, FRAME)
		end
		t.expect(d.layer).toBe(2)
		t.expect(TraceLogic.instant(d)).toBe(true)
		while x > -1.5 do
			x = math.max(-1.5, x - 2.5 * FRAME)
			TraceLogic.sample(d, x, 0, FRAME)
		end
		t.expect(meltedOf(d.layers[2][1])).toBe(0)
	end)

	t.test("rev 121 hit test: on every zone's Small blocks a beam held on a drawn line registers", function()
		-- owner 2026-12-06: "I aim clearly at the block but it does not register it". The pure path from the
		-- aim to the melt on Small blocks (the class the owner showed), every zone, power ratios from a fair
		-- fight to brittle-near, near and far views, Normal and the narrowest corridor (Overdrive x0.8): a
		-- beam held 0.6 s on the middle of each line of the first layer, or on its drawn edge, is on the
		-- line, melts it on the client and the server's replay melts the same samples.
		local Biomes = require(Shared.Config.Biomes) :: any
		local IceClasses = require(Shared.Config.IceClasses) :: any
		local small = IceClasses.list[1]
		local rng = Random.new(1216)
		local cases, misses = 0, {}
		local function holdOn(s: any, u: number, v: number, seconds: number): { number }
			local flat = { u, v, Trace.START }
			TraceLogic.sample(s, u, v, Trace.START)
			local at = 0
			while at < seconds - 1e-9 do
				TraceLogic.sample(s, u, v, FRAME)
				table.insert(flat, u)
				table.insert(flat, v)
				table.insert(flat, FRAME)
				at += FRAME
			end
			return flat
		end
		local function lineMelt(s: any, k: number): number
			local sum = 0
			for _, m in s.layers[1][k].melt do
				sum += m
			end
			return sum
		end
		for _, biome in Biomes.list do
			for _ = 1, 3 do
				local ok, roll = pcall(IceLogic.rollClass, biome.id, small.id, rng)
				if not ok then
					continue
				end
				local size = IceLogic.blockFor(biome.id, roll)
				local need = IceLogic.requiredHeat(biome.id, small.id)
				for _, p in { 1, 4, 30 } do
					local th = IceLogic.thaw({
						rarity = roll.rarity,
						seed = rng:NextInteger(1, 2 ^ 30),
						cls = small.id,
						biome = biome.id,
						need = need,
						heat = IceLogic.fullHeat(small.id, need) * p,
						speed = 1,
						width = 1,
						factor = 1,
						assist = ThawAssist.player(nil),
						face = Vector2.new(size.X, size.Y),
					})
					for _, ppu in { Trace.PX_MIN, 80, 200 } do
						for _, cmult in { 1, 0.8 } do
							local view = TraceLogic.contact(th.thick, ppu, th.zone)
							local c = TraceLogic.corridor(view, th.thick, ppu, cmult)
							local server = math.min(c, TraceLogic.serverCorridor(th.thick, th.zone, cmult))
							local edge = TraceLogic.drawnHalf(th.thick, ppu) * 0.98
							for k, seam in th.layers[1] do
								for _, across in { 0, edge } do
									local s = weakState(th.layers, th.scale, th.need, c, false, th.initial)
									local mid = seam.length / 2
									local a = TraceLogic.pointAt(seam, mid)
									local b = TraceLogic.pointAt(seam, math.min(seam.length, mid + 0.02))
									-- the normal across the line in screen-consistent units (the contact's units)
									local dir = Vector2.new((b.X - a.X) * s.sx, (b.Y - a.Y) * s.sy)
									local nrm = if dir.Magnitude > 1e-9
										then Vector2.new(-dir.Y, dir.X).Unit
										else Vector2.zero
									local u, v = a.X + nrm.X * across / s.sx, a.Y + nrm.Y * across / s.sy
									cases += 1
									local tag = string.format(
										"%s Small P%d ppu%d x%.1f line %d %s",
										biome.id,
										p,
										ppu,
										cmult,
										k,
										if across > 0 then "edge" else "middle"
									)
									if not TraceLogic.onLine(s, u, v) then
										table.insert(misses, tag .. ": not on the line")
										continue
									end
									local flat = holdOn(s, u, v, 0.6)
									local srv = weakState(th.layers, th.scale, th.need, server, false, th.initial)
									TraceLogic.replay(srv, flat, 10)
									if lineMelt(s, k) <= 0 then
										table.insert(misses, tag .. ": the client melted nothing")
									elseif math.abs(lineMelt(srv, k) - lineMelt(s, k)) > 1e-6 then
										table.insert(misses, tag .. ": the server's replay differs")
									end
								end
							end
						end
					end
				end
			end
		end
		print(string.format("[rev 121 hit test] %d aims on Small blocks, %d missed", cases, #misses))
		t.expect(cases > 300).toBe(true)
		if #misses > 0 then
			error(table.concat(misses, "\n", 1, math.min(#misses, 12)))
		end
	end)

	t.test("TRACE-69 a lift breaks the stroke: a jump along the line melts nothing between", function()
		local s = weakState({ { STRAIGHT } }, ONE, 0.2, CONTACT)
		hold(s, Vector2.new(-1.4, 0), Trace.WARMUP + 0.25)
		TraceLogic.lift(s)
		TraceLogic.sample(s, 1.4, 0, FRAME)
		local l = s.layers[1][1]
		for j, m in l.melt do
			local c = (j - 0.5) * l.h - 1.5
			-- nothing between the two spots; the spot it came back to melts at once, since a lift keeps
			-- the warm-up (Codex audit 2026-12-04 #1)
			if c > -1.4 + Trace.SPOT + 1e-9 and c < 1.4 - Trace.SPOT - 1e-9 then
				t.expect(m).toBe(0)
			end
		end
		t.expect(l.melt[#l.melt] > 0).toBe(true)
	end)

	t.test("TRACE-69 where lines meet, the beam melts the one still open; layers wait their turn", function()
		-- STRAIGHT closed, CROSS open: holding at their crossing melts CROSS
		local s = weakState({ { STRAIGHT, CROSS } }, ONE, 0.2, CONTACT)
		for j in s.layers[1][1].melt do
			s.layers[1][1].melt[j] = 1
		end
		s.layers[1][1].open = 0
		hold(s, Vector2.new(0, 0), 1)
		t.expect(meltedOf(s.layers[1][2]) > 0).toBe(true)
		-- turning from one line onto another where they meet keeps the warm-up; landing there does not
		local function turn(land: boolean): number
			local j = weakState({ { STRAIGHT, CROSS } }, ONE, 0.2, CONTACT)
			if land then
				TraceLogic.sample(j, 0, 0, Trace.START)
			else
				hold(j, Vector2.new(-0.3, 0), Trace.WARMUP + 0.05)
				for f = 1, 18 do -- along STRAIGHT to the crossing at 1 unit/s
					TraceLogic.sample(j, -0.3 + f / 60, 0, FRAME)
				end
			end
			for f = 1, 6 do -- 0.1 s up CROSS, less than WARMUP
				TraceLogic.sample(j, 0, f / 60, FRAME)
			end
			return meltedOf(j.layers[1][2])
		end
		t.expect(turn(false) > 0).toBe(true)
		t.expect(turn(true)).toBe(0)
		-- two layers: the second melts nothing until the first closes, then the layer bursts
		local two = weakState({ { STRAIGHT }, { CORNER } }, ONE, 0.1, CONTACT)
		local p = TraceLogic.pointAt(CORNER, 1)
		hold(two, p, 3)
		t.expect(meltedOf(two.layers[2][1])).toBe(0)
		trace(two, { seconds = 30 })
		t.expect(TraceLogic.complete(two)).toBe(true)
		t.expect(two.burst >= 1).toBe(true)
		t.expect(two.layer).toBe(2)
	end)

	t.test(
		"TRC-05 rev 161 a closed shape melts like a line, round its join: spot, finish, replay, twin, overheat",
		function()
			local s = weakState({ { CIRCLE } }, ONE, 0.2, CONTACT)
			local l = s.layers[1][1]
			t.expect(l.closed).toBe(true)
			t.expect(weakState({ { STRAIGHT } }, ONE, 0.2, CONTACT).layers[1][1].closed).toBe(false)
			-- no ends: no end boost anywhere, no tip exempt from the finish
			for j = 1, #l.melt do
				t.expect(TraceLogic.endBoost(l, j)).toBe(1)
			end
			-- a still beam on the join closes the samples within SPOT of it on both sides of the join
			hold(s, CIRCLE.points[1], 10)
			local n = #l.melt
			for j, m in l.melt do
				local c = (j - 0.5) * l.h
				local d = math.min(c, l.length - c) -- arc from the join, the short way round
				if d > Trace.SPOT + 1e-9 then
					t.expect(m).toBe(0)
				else
					t.expect(m >= Trace.CLOSED).toBe(true)
				end
			end
			t.expect(l.melt[1] >= Trace.CLOSED and l.melt[n] >= Trace.CLOSED).toBe(true)
			t.expect(meltedOf(l) <= 2 * Trace.SPOT + l.h + 1e-9).toBe(true)
			-- the finish takes no tip: a closed shape with its join open never finishes
			local f = weakState({ { CIRCLE } }, ONE, 0.2, CONTACT).layers[1][1]
			for j = 1, #f.melt do
				f.melt[j] = if j <= 2 or j >= #f.melt - 1 then 0 else 1
			end
			t.expect(TraceLogic.lineClosed(f)).toBe(false)
			local o = weakState({ { STRAIGHT } }, ONE, 0.2, CONTACT).layers[1][1]
			for j = 1, #o.melt do
				o.melt[j] = if j == 1 or j == #o.melt then 0 else 1
			end
			t.expect(TraceLogic.lineClosed(o)).toBe(false) -- open and closed paths both require tips
			-- an honest hand melts it out; the server's replay of its samples gives the same melt
			local layers = { { CIRCLE, STRAIGHT }, { CIRCLE } }
			local client = weakState(layers, ONE, 0.15, CONTACT)
			local used, flat = trace(client, {})
			t.expect(TraceLogic.complete(client)).toBe(true)
			local server = weakState(layers, ONE, 0.15, CONTACT)
			for _, part in TraceHand.reports(flat) do
				t.expect(TraceLogic.samplesOk(part)).toBe(true)
				TraceLogic.replay(server, part, Trace.BANK_MAX)
			end
			t.expect(sameMelt(client, server)).toBe(true)
			-- about the dwell of its length, as a line of that length takes (2 x SPOT per spot's need)
			t.expect(used <= 1.6 * dwell({ CIRCLE, STRAIGHT, CIRCLE }, 0.15) + 2).toBe(true)
			-- Twin Beam: the same share of the next open line (a closed one too)
			local tw = weakState({ { STRAIGHT, CIRCLE } }, ONE, 0.2, CONTACT, true)
			hold(tw, Vector2.new(0, 0), 2)
			t.expect(meltedOf(tw.layers[1][2]) > 0).toBe(true)
			-- overheat corridor: on the outline it is the corridor, inside the shape (off every line) not
			local c = weakState({ { CIRCLE } }, ONE, 0.2, CONTACT)
			t.expect(TraceLogic.inCorridor(c, 1, 0.3)).toBe(true)
			t.expect(TraceLogic.inCorridor(c, 0, 0.3)).toBe(false)
			t.expect(TraceLogic.inCorridor(c, 1 + 2 * CONTACT, 0.3)).toBe(false)
		end
	)

	t.test("TRACE-69 Twin Beam melts the same share of the next open line too", function()
		local s = weakState({ { STRAIGHT, CORNER } }, ONE, 0.2, CONTACT, true)
		hold(s, Vector2.new(0, 0), 2)
		t.expect(meltedOf(s.layers[1][1]) > 0).toBe(true)
		t.expect(meltedOf(s.layers[1][2]) > 0).toBe(true)
	end)

	t.test("TRACE-69 server replay of the client's samples gives the same melt; the bank caps time", function()
		local layers = { { STRAIGHT, CORNER }, { ARC } }
		local client = weakState(layers, ONE, 0.15, CONTACT)
		local _, flat = trace(client, {})
		t.expect(TraceLogic.complete(client)).toBe(true)
		-- the server takes the same samples in reports of at most MAX_REPORT, with enough bank
		local server = weakState(layers, ONE, 0.15, CONTACT)
		local i = 1
		while i <= #flat do
			local part = table.move(flat, i, math.min(#flat, i + 3 * Trace.MAX_REPORT - 1), 1, {})
			t.expect(TraceLogic.samplesOk(part)).toBe(true)
			local _, scaled = TraceLogic.replay(server, part, Trace.BANK_MAX)
			t.expect(scaled).toBe(false)
			i += 3 * Trace.MAX_REPORT
		end
		t.expect(sameMelt(client, server)).toBe(true)
		-- a report claiming more time than the bank melts only the bank's worth
		local capped = weakState({ { STRAIGHT } }, ONE, 0.5, CONTACT)
		local report = { 0, 0, Trace.START }
		for _ = 1, 20 do
			table.insert(report, 0)
			table.insert(report, 0)
			table.insert(report, 0.25)
		end
		local used, scaled = TraceLogic.replay(capped, report, 0.3)
		t.expect(scaled).toBe(true)
		t.expect(close(used, 0.3, 1e-9)).toBe(true)
		t.expect(capped.layers[1][1].open).toBe(#capped.layers[1][1].melt) -- 0.3 s < WARMUP + need
		-- no bank: nothing melts
		local none = weakState({ { STRAIGHT } }, ONE, 0.05, CONTACT)
		local used0 = TraceLogic.replay(none, report, 0)
		t.expect(used0).toBe(0)
		t.expect(TraceLogic.progress(none)).toBe(0)
	end)

	t.test("TRACE-69 the server's sample check refuses forged and malformed reports", function()
		t.expect(TraceLogic.samplesOk({ 0, 0, Trace.START, 0.1, 0, 0.016 })).toBe(true)
		t.expect(TraceLogic.samplesOk({})).toBe(true)
		local keyed: any = { 0, 0, 0.016 }
		keyed.n = 1 -- a non-array key
		local text: any = { 0, 0 }
		text[3] = "0.1"
		local bad: { any } = {
			"x",
			{ 0, 0 }, -- not triples
			{ 0 / 0, 0, 0.016 },
			{ math.huge, 0, 0.016 },
			{ 0, Trace.MAX_COORD + 0.1, 0.016 },
			{ 0, 0, -0.5 }, -- a negative time other than START
			{ 0, 0, Trace.MAX_DT + 0.01 },
			text,
			keyed,
		}
		local long = {}
		for _ = 1, Trace.MAX_REPORT + 1 do
			table.insert(long, 0)
			table.insert(long, 0)
			table.insert(long, 0.016)
		end
		table.insert(bad, long)
		for _, b in bad do
			t.expect(TraceLogic.samplesOk(b)).toBe(false)
		end
	end)

	t.test("TRACE-69 a re-sync restores the server's melt; later samples melt the same", function()
		local layers = { { STRAIGHT, CORNER } }
		local a = weakState(layers, ONE, 0.2, CONTACT)
		hold(a, Vector2.new(0, 0), 1)
		local snap = TraceLogic.snapshot(a)
		local b = weakState(layers, ONE, 0.2, CONTACT)
		TraceLogic.restore(b, snap)
		t.expect(sameMelt(a, b)).toBe(true)
		t.expect(b.lastX).toBe(a.lastX)
		t.expect(b.onFor).toBe(a.onFor)
		for _ = 1, 30 do
			TraceLogic.sample(a, 0.05, 0, FRAME)
			TraceLogic.sample(b, 0.05, 0, FRAME)
		end
		t.expect(sameMelt(a, b)).toBe(true)
		-- junk: wrong sample counts are ignored, NaN reads as 0, the layer stays in range
		local c = weakState(layers, ONE, 0.2, CONTACT)
		TraceLogic.restore(c, { layer = 99, melt = { { { 1, 1 }, { 0 / 0 } } }, lastX = 0 / 0 })
		t.expect(TraceLogic.progress(c)).toBe(0)
		t.expect(c.layer).toBe(1)
		t.expect(c.lastX).toBe(nil)
		TraceLogic.restore(c, "junk")
		t.expect(TraceLogic.progress(c)).toBe(0)
	end)

	t.test(
		"TRACE-69 contact: the drawn half-width plus TOL_PX, at least HIT_PX; the server bound covers every view",
		function()
			for _, width in { 0.01, 0.3, 1, 10 } do
				local thick = TraceLogic.thickness(width)
				-- rev 105: one drawn thickness for every line (the dwell is the bar's, not the width's)
				t.expect(thick).toBe(Trace.THICK)
				for _, zone in { 1, 1.25 } do
					for _, ppu in { 5, Trace.PX_MIN, 30, 80, 200, 400 } do
						local c = TraceLogic.contact(thick, ppu, zone)
						t.expect(c <= TraceLogic.serverContact(thick, zone)).toBe(true)
						local p = math.max(ppu, Trace.PX_MIN)
						-- in px: half the drawn line (at least MIN_PX, rev 125 at most DRAWN_MAX) plus TOL_PX x
						-- zone, and (rev 115) at least half of HIT_PX
						local drawn = math.min(math.max(thick * p, Trace.MIN_PX), math.max(Trace.DRAWN_MAX, thick) * p)
						t.expect(close(drawn, TraceLogic.drawn(thick, p) * p, 1e-9)).toBe(true)
						local px = c * p
						t.expect(close(px, math.max(drawn / 2 + Trace.TOL_PX * zone, Trace.HIT_PX / 2), 1e-9))
							.toBe(true)
						-- it never reaches more than (HIT_PX - drawn) / 2 or TOL_PX x zone past the drawn edge
						t.expect(px - drawn / 2 <= math.max((Trace.HIT_PX - drawn) / 2, Trace.TOL_PX * zone) + 1e-9)
							.toBe(true)
					end
				end
			end
			-- rev 115: thin lines (THICK in proportion to the face, at least MIN_PX), a hit corridor of at least
			-- HIT_PX: wider than rev 69's (8 px + 2 x 2 px TOL = 12 px at the phone's 30 px per unit); rev 125
			-- draws them a little thicker (0.09 / 5 px -> 0.12 / 7 px), the corridor unchanged
			t.expect(Trace.THICK <= 0.13 and Trace.MIN_PX <= 8).toBe(true)
			t.expect(2 * TraceLogic.contact(Trace.THICK, 30, 1) * 30 >= Trace.HIT_PX - 1e-9).toBe(true)
			t.expect(Trace.HIT_PX > 12).toBe(true)
		end
	)

	-- Codex audit 2026-12-04 (docs/reviews/2026-12-04-codex-thaw-audit.md) ------------------------------

	-- Passes over a straight seam of `len` units at `speed` units/s (one sample per frame), each from its
	-- first end to its last; `lift`: the finger lifts after each pass and lands on the first end again;
	-- else the button stays held and the beam turns `over` units past each end. Returns every sample.
	local function passes(s: any, len: number, speed: number, count: number, lift: boolean, over: number): { number }
		local flat = {}
		local function send(u: number, v: number, dt: number)
			TraceLogic.sample(s, u, v, dt)
			table.insert(flat, u)
			table.insert(flat, v)
			table.insert(flat, dt)
		end
		local a, b = -len / 2 - over, len / 2 + over
		local x, dir = a, 1
		send(x, 0, Trace.START)
		for _ = 1, count do
			local goal = if dir > 0 then b else a
			while math.abs(goal - x) > 1e-9 do
				x = if dir > 0 then math.min(goal, x + speed * FRAME) else math.max(goal, x - speed * FRAME)
				send(x, 0, FRAME)
			end
			if lift then
				TraceLogic.lift(s)
				x = a
				send(x, 0, Trace.START)
			else
				dir = -dir
			end
		end
		return flat
	end

	t.test("audit #1 fast honest passes over the shortest seam melt it; lifts and slips keep the warm-up", function()
		-- Studio QA: the shortest real seam spans 57 px on a 667 x 375 phone; at 30 px per unit that is
		-- 1.9 units, and the touch contact is about 0.2 units. Before the fix every pass shorter than
		-- 0.3 s started the warm-up from zero and a lift dropped it: a flick at 300 px/s (0.19 s on the
		-- line) melted nothing after any number of passes.
		local ppu = 30
		local len = 57 / ppu
		local contact = TraceLogic.contact(TraceLogic.thickness(0.08), ppu)
		local seam = seamOf({ Vector2.new(-len / 2, 0), Vector2.new(len / 2, 0) })
		for _, pxs in { 300, 400 } do
			local s = weakState({ { seam } }, ONE, 0.08, contact)
			local flat = passes(s, len, pxs / ppu, 40, true, 0)
			t.expect(TraceLogic.complete(s)).toBe(true)
			-- the server replays the same samples to the same melt
			local server = weakState({ { seam } }, ONE, 0.08, contact)
			TraceLogic.replay(server, flat, math.huge)
			t.expect(sameMelt(s, server)).toBe(true)
		end
		-- a mouse (80 px per unit) swiping a 1-unit seam back and forth at 400 px/s, the button held,
		-- turning 15 px past each end (off the line for a moment): melts out
		local mouse = weakState({ { seamOf({ Vector2.new(-0.5, 0), Vector2.new(0.5, 0) }) } }, ONE, 0.08, 0.075)
		passes(mouse, 1, 5, 40, false, 15 / 80)
		t.expect(TraceLogic.complete(mouse)).toBe(true)
		-- the protection stays where the layer is not instant: one pass shorter than WARMUP melts
		-- nothing, nor does a crossing. Rev 125 (WARMUP 0.4 -> 0.12): a pass and a crossing that spend
		-- three quarters of the warm-up on the line (rev 115's 300 px/s pass, 0.19 s, now melts: that is
		-- tracing; a crossing slower than about 130 px/s here opens the spot it sits on, under the ember)
		withoutInstant(function()
			local once = weakState({ { seam } }, ONE, 0.08, contact)
			passes(once, len, len / (0.75 * Trace.WARMUP), 1, true, 0)
			t.expect(TraceLogic.progress(once)).toBe(0)
			-- straight across the corridor (2 x contact) in three quarters of the warm-up (rev 105: the
			-- corridor was 0.87 units here, 26 px at 30 px per unit; at 2 units/s a crossing sat in it
			-- 0.43 s, past the warm-up, a hold on its spot)
			local speed = 2 * contact / (0.75 * Trace.WARMUP)
			local cross = weakState({ { seam } }, ONE, 0.08, contact)
			TraceLogic.sample(cross, 0, -1, Trace.START)
			for f = 1, math.ceil(2 / (speed * FRAME)) do
				TraceLogic.sample(cross, 0, -1 + f * speed * FRAME, FRAME)
			end
			t.expect(TraceLogic.progress(cross)).toBe(0)
		end)
		-- rev 105: this seam's layer is instant (dwell 1.9 / 0.24 x 0.08 = 0.63 s): the one flick opens
		-- it (0.19 s on the line, past rev 121's INSTANT_WARMUP), and a slow crossing that sits in the
		-- corridor longer than the instant warm-up opens only the spot it crossed. Rev 115: the
		-- crossing's pace follows the corridor (16 px here, rev 105's was 26 px), sitting in it twice
		-- the instant warm-up
		local once = weakState({ { seam } }, ONE, 0.08, contact)
		passes(once, len, 300 / ppu, 1, true, 0)
		t.expect(TraceLogic.complete(once)).toBe(true)
		local cross = weakState({ { seam } }, ONE, 0.08, contact)
		local slow = 2 * contact / (2 * Trace.INSTANT_WARMUP) -- units per second
		local steps = math.ceil(2 / (slow * FRAME))
		TraceLogic.sample(cross, 0, -1, Trace.START)
		for f = 1, steps do
			TraceLogic.sample(cross, 0, -1 + 2 * f / steps, FRAME)
		end
		local cl = cross.layers[1][1]
		t.expect(meltedOf(cl) > 0).toBe(true)
		t.expect(meltedOf(cl) <= 2 * Trace.SPOT + 2 * cl.h + 1e-9).toBe(true)
		-- rev 121: a crossing at 300 px/s (0.09 s in the 26 px corridor) opens nothing on instant ice
		local quick = weakState({ { seam } }, ONE, 0.08, contact)
		TraceLogic.sample(quick, 0, -1, Trace.START)
		for f = 1, 12 do
			TraceLogic.sample(quick, 0, -1 + f / 6, FRAME)
		end
		t.expect(TraceLogic.instant(quick)).toBe(true)
		t.expect(TraceLogic.progress(quick)).toBe(0)
	end)

	t.test("audit #1 a swipe over an open branch's root keeps its own line's warm-up", function()
		-- trace_sim flick: a line whose last sample stayed open for 120 s. Every pass crossed the root of
		-- an open branch; the open branch took the beam there, and stepping back onto the line broke
		-- the warm-up, so the rest of each pass melted nothing.
		local branch = seamOf({ Vector2.new(0, 0), Vector2.new(0, 1.2) })
		local s = weakState({ { STRAIGHT, branch } }, ONE, 0.08, CONTACT)
		local l = s.layers[1][1]
		for j = 1, #l.melt - 2 do
			l.melt[j] = 1
		end
		l.open = 2
		passes(s, STRAIGHT.length, 10, 30, true, 0)
		t.expect(l.open).toBe(0)
	end)

	t.test("audit #2 the client sends only points on the face: off it the beam lifts", function()
		-- a held sweep from u = 2.9 (beside the face) onto the line: the server refuses a report with any
		-- point past MAX_COORD ("args"), valid samples included
		local raw = {}
		for f = 0, 60 do
			table.insert(raw, Vector2.new(2.9 - f * 0.07, 0))
		end
		local naive = {}
		for i, p in raw do
			table.insert(naive, p.X)
			table.insert(naive, p.Y)
			table.insert(naive, if i == 1 then Trace.START else FRAME)
		end
		t.expect(TraceLogic.samplesOk(table.move(naive, 1, 3 * Trace.MAX_REPORT, 1, {}))).toBe(false)
		-- BeamController: a point off the face lifts the beam; back on it, the next sample is a landing
		local s = weakState({ { STRAIGHT } }, ONE, 0.1, CONTACT)
		local flat, landing = {}, true
		for _, p in raw do
			if TraceLogic.onFace(p.X, p.Y) then
				local dt = if landing then Trace.START else FRAME
				landing = false
				TraceLogic.sample(s, p.X, p.Y, dt)
				table.insert(flat, p.X)
				table.insert(flat, p.Y)
				table.insert(flat, dt)
			else
				TraceLogic.lift(s)
				landing = true
			end
		end
		t.expect(TraceLogic.progress(s) > 0).toBe(true)
		local server = weakState({ { STRAIGHT } }, ONE, 0.1, CONTACT)
		local i = 1
		while i <= #flat do
			local part = table.move(flat, i, math.min(#flat, i + 3 * Trace.MAX_REPORT - 1), 1, {})
			t.expect(TraceLogic.samplesOk(part)).toBe(true)
			TraceLogic.replay(server, part, math.huge)
			i += 3 * Trace.MAX_REPORT
		end
		t.expect(sameMelt(s, server)).toBe(true)
		t.expect(TraceLogic.onFace(Trace.MAX_COORD, -Trace.MAX_COORD)).toBe(true)
		t.expect(TraceLogic.onFace(Trace.MAX_COORD + 0.01, 0)).toBe(false)
		t.expect(TraceLogic.onFace(0, 0 / 0)).toBe(false)
	end)

	t.test("audit #3 the melted share is exactly 1 once every line is closed, below 1 before", function()
		-- 13 closed samples of a 1.01 line summed to 1.0000000000000002: the server refused the report
		-- and every keep-alive after it ("args"), so the block never cracked
		local function closedState(len: number): any
			local s = weakState({ { seamOf({ Vector2.new(0, 0), Vector2.new(len, 0) }) } }, ONE, 0.1, CONTACT)
			local l = s.layers[1][1]
			for j = 1, #l.melt do
				l.melt[j] = 1
			end
			l.open = 0
			return s
		end
		local s = closedState(1.01)
		t.expect(#s.layers[1][1].melt).toBe(13)
		t.expect(TraceLogic.progress(s)).toBe(1)
		for k = 0, 300 do
			local done = closedState(1 + k * 0.01)
			t.expect(TraceLogic.progress(done)).toBe(1)
			-- one sample short: below 1 (the server's completion re-sync needs a finished client at 1)
			local l = done.layers[1][1]
			l.melt[#l.melt] = 0.9999999
			l.open = 1
			local p = TraceLogic.progress(done)
			t.expect(p < 1 and p >= 0).toBe(true)
		end
	end)

	t.test("owner P0 2026-12-04: every line of every layer traced, the report passes and the block is done", function()
		-- "after tracing every line of layer 2 nothing happens, and about 5 s later I am thrown out of thaw
		-- mode": the finished share summed over the layers came out above 1, so the server refused the last
		-- report and every keep-alive ("args"), nothing renewed the reservation and it lapsed
		-- (Ice.RESERVE_TIMEOUT). Real multi-layer layouts, traced by an honest hand.
		local Validate = require(game:GetService("ServerScriptService").Server.Net.Validate) :: any
		local blocks = 0
		for _, rarity in { "rare", "legendary", "mythic", "celestial" } do
			for seed = 1, 12 do
				local cls = if rarity == "rare" then "medium" else "titan"
				local thaw = IceLogic.thaw({
					rarity = rarity,
					seed = seed,
					cls = cls,
					biome = "birch",
					need = 100,
					heat = 100,
					speed = 1,
					width = 1,
					assist = ThawAssist.player({}),
					face = Vector2.new(5, 4),
				})
				local client = weakState(thaw.layers, thaw.scale, thaw.need, CONTACT)
				local _, flat = trace(client, { seconds = 900 })
				t.expect(TraceLogic.complete(client)).toBe(true)
				t.expect(client.layer).toBe(#thaw.layers)
				local share = TraceLogic.progress(client)
				t.expect(share).toBe(1)
				t.expect(Validate.inRange(share, 0, 1)).toBe(true)
				-- the server replays the same reports to the same end
				local server = weakState(thaw.layers, thaw.scale, thaw.need, CONTACT)
				local i = 1
				while i <= #flat do
					local part = table.move(flat, i, math.min(#flat, i + 3 * Trace.MAX_REPORT - 1), 1, {})
					TraceLogic.replay(server, part, math.huge)
					i += 3 * Trace.MAX_REPORT
				end
				t.expect(TraceLogic.complete(server)).toBe(true)
				t.expect(TraceLogic.progress(server)).toBe(1)
				if #thaw.layers > 1 then
					blocks += 1
				end
			end
		end
		t.expect(blocks > 20).toBe(true)
	end)

	t.test("owner 2026-12-04: lines start whole on every layer, at every heater; the dwell cue fills", function()
		-- "some lines appear already half-thawed": the power-ratio ease melted up to half of every line
		-- of every layer before the beam touched it (Trace.EASE_INITIAL 0.5 at the full ease)
		for _, rarity in { "common", "rare", "legendary", "mythic" } do
			for seed = 1, 6 do
				for _, heat in { 100, 100 * Trace.EASE_FROM * 2, 100 * Trace.EASE_FULL } do
					local thaw = IceLogic.thaw({
						rarity = rarity,
						seed = seed,
						cls = if rarity == "common" then "small" else "titan",
						biome = "birch",
						need = 100,
						heat = heat,
						speed = 1,
						width = 1,
						assist = ThawAssist.player({}),
						face = Vector2.new(5, 4),
					})
					local s = weakState(thaw.layers, thaw.scale, thaw.need, CONTACT, false, thaw.initial)
					-- each layer as it appears: every sample unmelted
					local seen = 0
					local hand = TraceHand.new()
					for _ = 1, 200000 do
						if s.layer > seen then
							seen = s.layer
							for _, l in s.layers[s.layer] do
								for _, m in l.melt do
									t.expect(m).toBe(0)
								end
							end
						end
						if TraceLogic.complete(s) then
							break
						end
						local u, v, d = TraceHand.next(s, hand, 1 / 60)
						TraceLogic.sample(s, u, v, d)
					end
					t.expect(TraceLogic.complete(s)).toBe(true)
					t.expect(seen).toBe(#thaw.layers)
				end
			end
		end
		-- the dwell cue: nil off the lines; rises while the beam warms up and melts one spot, 1 once open
		local s = weakState({ { STRAIGHT } }, ONE, 0.4, CONTACT)
		t.expect(TraceLogic.spotShare(s)).toBe(nil)
		TraceLogic.sample(s, 0, 0, Trace.START)
		local last = TraceLogic.spotShare(s) :: number
		t.expect(last).toBe(0)
		local rose = 0
		for _ = 1, 60 do
			TraceLogic.sample(s, 0, 0, FRAME)
			local now = TraceLogic.spotShare(s) :: number
			t.expect(now >= last - 1e-9).toBe(true)
			if now > last then
				rose += 1
			end
			last = now
		end
		t.expect(rose > 20).toBe(true) -- it moves during the warm-up too, not only once melting
		t.expect(last).toBe(1)
		TraceLogic.lift(s)
		t.expect(TraceLogic.spotShare(s)).toBe(nil)
	end)

	t.test("the last warm sample cannot dismiss the dwell cue before its heat commits", function()
		local s = weakState({ { STRAIGHT } }, ONE, 0.4, CONTACT)
		TraceLogic.sample(s, 0, 0, Trace.START)
		local line = s.layers[1][1]
		local lo, hi = TraceLogic.range(line, s.hitS, s.hitS, Trace.SPOT)
		for j = lo, hi do
			line.melt[j] = 1
		end
		line.melt[hi] = 0.97
		line.pend[hi] = 0.04 * s.need
		t.expect((TraceLogic.spotShare(s) :: number) < 1).toBe(true)
		line.melt[hi] = 1
		t.expect(TraceLogic.spotShare(s)).toBe(1)
	end)

	t.test("audit #4 a re-sync during the warm-up keeps the warm-up contact on both sides", function()
		-- the server melts the contact a warm-up held once it is over; a traceSync without it made the
		-- client skip those spots
		local layers = { { STRAIGHT, CORNER } }
		local server = weakState(layers, ONE, 0.1, CONTACT)
		TraceLogic.sample(server, -1.4, 0, Trace.START)
		local x = -1.4
		for _ = 1, math.floor((Trace.WARMUP - 0.05) / FRAME) do
			x += FRAME -- 1 unit/s along STRAIGHT
			TraceLogic.sample(server, x, 0, FRAME)
		end
		t.expect(TraceLogic.progress(server)).toBe(0)
		-- what Systems/Ice sends (blockId, seq and the thaw numbers besides)
		local payload = TraceLogic.syncPayload(server, { blockId = "b", seq = 3 })
		t.expect(payload.blockId).toBe("b")
		local client = weakState(layers, ONE, 0.1, CONTACT)
		TraceLogic.restore(client, payload)
		for _ = 1, 30 do
			x += FRAME
			TraceLogic.sample(server, x, 0, FRAME)
			TraceLogic.sample(client, x, 0, FRAME)
		end
		t.expect(TraceLogic.progress(server) > 0).toBe(true)
		t.expect(sameMelt(client, server)).toBe(true)
		-- junk in the warm-up part is dropped
		local junk = weakState(layers, ONE, 0.1, CONTACT)
		TraceLogic.restore(junk, { layer = 1, melt = {}, onK = 1, onFor = 0.2, pend = { { 0, 1, 2.5, 1, 3, 0 / 0 } } })
		t.expect(junk.held).toBe(false)
		TraceLogic.restore(junk, { layer = 1, melt = {}, onK = 99, onFor = 0.2, pend = { { 1, 0.1 } } })
		t.expect(junk.onK).toBe(0)
	end)

	t.test("audit N5 a warm-up break clears only the active layer's held contact; the melt is unchanged", function()
		-- Codex verification audit 2026-12-05 N5: each break cleared every sample of every layer (client
		-- and server replay). Deep ice, two separate seams on layer 1: short contacts alternate between
		-- them, each shorter than the warm-up, with the beam off both lines long enough between them for
		-- the warm-up to drain (WARM_DRAIN), so every switch is a break with contact held.
		local PARALLEL = seamOf({ Vector2.new(-1.5, 1), Vector2.new(1.5, 1) })
		local layers = { { STRAIGHT, PARALLEL }, { CROSS }, { ARC } }
		local a, b, gap = Vector2.new(-0.5, 0), Vector2.new(0.5, 1), Vector2.new(0, 0.5)
		local short = Trace.WARMUP / 2
		-- rev 105: the drain starts after the slip grace (the warm-up gathered, at most SLIP_GRACE)
		local drain = math.min(Trace.SLIP_GRACE, short) + short / Trace.WARM_DRAIN + 0.1
		local s = weakState(layers, ONE, 0.3, CONTACT)
		-- held contact never sits on a later layer; a marker there shows whether a break sweeps it
		local deep = s.layers[2][1].pend
		local deeper = s.layers[3][1].pend
		deep[1], deeper[#deeper] = 0.25, 0.5
		local breaks = 0
		for i = 1, 4 do
			for _, p in { a, b } do
				hold(s, p, short)
				t.expect(s.held).toBe(true)
				if i < 4 or p == a then
					hold(s, gap, drain)
					breaks += if s.held then 0 else 1
					-- the break dropped what the active layer held, nothing elsewhere
					for _, l in s.layers[1] do
						for _, v in l.pend do
							t.expect(v).toBe(0)
						end
					end
					t.expect(deep[1]).toBe(0.25)
					t.expect(deeper[#deeper]).toBe(0.5)
				end
			end
		end
		t.expect(breaks).toBe(7)
		deep[1], deeper[#deeper] = 0, 0
		-- the same as a fresh trace that only saw the last contact: nothing melted, only B's spot held
		local fresh = weakState(layers, ONE, 0.3, CONTACT)
		hold(fresh, b, short)
		t.expect(s.held).toBe(true)
		for k, l in s.layers[1] do
			for j, v in l.pend do
				t.expect(v).toBe(fresh.layers[1][k].pend[j])
			end
		end
		t.expect(sameMelt(s, fresh)).toBe(true)
		t.expect(TraceLogic.progress(s)).toBe(0)
		-- warmed on B: both melt the same from there
		hold(s, b, 1)
		hold(fresh, b, 1)
		t.expect(sameMelt(s, fresh)).toBe(true)
		t.expect(TraceLogic.progress(s) > 0).toBe(true)
		for _, l in s.layers[1][1].melt do
			t.expect(l).toBe(0) -- A's short contacts melted nothing
		end
	end)

	t.test("TRACE-69 ThawAssist: identity by default; stats act through Modifiers; P ease; no line removed", function()
		local layout = IceLogic.layout("epic", 77, "large")
		local base = ThawAssist.player({})
		t.expect(ThawAssist.isDefault(base)).toBe(true)
		local same, initial = ThawAssist.apply(layout, base)
		t.expect(same).toBe(layout)
		t.expect(initial).toBe(0)
		-- future entries (an ability or pet bonus: StatLogic `extra`)
		local extra: { any } = {
			{ id = "t.paths", stat = "requiredPaths", source = "test", when = "always", add = -1 },
			{ id = "t.cx", stat = "pathComplexity", source = "test", when = "always", mult = 0.5 },
			{ id = "t.init", stat = "initialProgress", source = "test", when = "always", add = 0.3 },
		}
		local a = ThawAssist.player({}, extra)
		t.expect(a.paths).toBe(1)
		t.expect(a.complexity).toBe(0.5)
		t.expect(close(a.initial, 0.3, 1e-9)).toBe(true)
		local out, init = ThawAssist.apply(layout, a)
		t.expect(close(init, 0.3, 1e-9)).toBe(true)
		t.expect(#out).toBe(#layout)
		for li, seams in out do
			-- RequiredPaths removes no seam (owner rev 69 P0: no rule, assists included, undoes the doubling)
			t.expect(#seams).toBe(#layout[li])
			for i, s in seams do
				local src = layout[li][i]
				t.expect(#s.points <= #src.points).toBe(true)
				t.expect(s.points[1]).toBe(src.points[1])
				t.expect(s.points[#s.points]).toBe(src.points[#src.points])
			end
		end
		-- the server's counts rebuild the same layers on the client
		local again = ThawAssist.select(layout, ThawAssist.counts(out), a.complexity)
		for li, seams in out do
			t.expect(#again[li]).toBe(#seams)
			for i, s in seams do
				t.expect(#again[li][i].points).toBe(#s.points)
			end
		end
		-- caps and floors: complexity never under COMPLEXITY_MIN, initial never over INITIAL_CAP
		local big: { any } = {
			{ id = "t.cx2", stat = "pathComplexity", source = "test", when = "always", mult = 0.01 },
			{ id = "t.init2", stat = "initialProgress", source = "test", when = "always", add = 5 },
		}
		t.expect(StatLogic.compute("pathComplexity", 1, {}, big)).toBe(Trace.COMPLEXITY_MIN)
		t.expect(StatLogic.compute("initialProgress", 0, {}, big)).toBe(Trace.INITIAL_CAP)
		-- the power-ratio ease: none up to EASE_FROM (a fair fight), full from EASE_FULL
		t.expect(ThawAssist.ease(100, 100 * Trace.EASE_FROM)).toBe(0)
		t.expect(ThawAssist.ease(100, 100 * Trace.EASE_FULL)).toBe(1)
		local mid = ThawAssist.ease(100, 100 * math.sqrt(Trace.EASE_FROM * Trace.EASE_FULL))
		t.expect(close(mid, 0.5, 1e-9)).toBe(true)
		t.expect(ThawAssist.forBlock(base, 100, 300).ease).toBe(0)
		local strong = ThawAssist.forBlock(base, 1, 1e6)
		t.expect(strong.ease).toBe(1)
		-- no head start: the ease melts nothing before the beam (owner 2026-12-04: "some lines appear
		-- already half-thawed"; it melted EASE_LENGTH of every line until then)
		t.expect(strong.initial).toBe(0)
		-- the ease keeps every layer and seam (Studio QA 2026-12-04: a tier 12 heater turned an Uncommon
		-- Small block's 4 seams into 1); its speed-up is the dwell (IceLogic.thaw)
		local eased = ThawAssist.apply(layout, strong)
		t.expect(#eased).toBe(#layout)
		for li, seams in eased do
			t.expect(#seams).toBe(#layout[li])
		end
		local need = IceLogic.requiredHeat("birch", "small")
		for seed = 1, 40 do
			local function thawAt(heat: number): any
				return IceLogic.thaw({
					rarity = "uncommon",
					seed = seed,
					cls = "small",
					biome = "birch",
					need = need,
					heat = heat,
					speed = 1,
					width = 1,
					assist = base,
					face = Vector2.new(4, 4),
				})
			end
			local fair, top = thawAt(need), thawAt(IceLogic.heaterHeat(12))
			t.expect(ThawAssist.counts(top.layers)).toEqual(ThawAssist.counts(top.layout))
			t.expect(ThawAssist.counts(fair.layers)).toEqual(ThawAssist.counts(fair.layout))
			-- traceable work on every layer. Spec rev 161: a layer may be one big closed shape (Studio batch
			-- 2026-12-09 F-1: seeds 3, 7, 22, 23, 34, 35 on Roblox's Random), so no seam count for a block
			-- with shapes; a block of lines alone keeps rev 69's doubled count (Small: 2-4 seams in Birch)
			local seams = IceLogic.flat(top.layers)
			t.expect(#seams >= 1 and IceLogic.work(seams) > 0).toBe(true)
			local shaped = false
			for _, layer in top.layers do
				t.expect(#layer >= 1 and IceLogic.work(layer) > 0).toBe(true)
				for _, s in layer do
					shaped = shaped or s.shape ~= nil
				end
			end
			if not shaped then
				t.expect(#seams >= 2).toBe(true)
			end
			-- every line starts whole
			t.expect(top.initial).toBe(0)
			-- less dwell per spot than the plain heat ratio gives, down to the 0.6 s floor
			local e = ThawAssist.forBlock(base, need, IceLogic.heaterHeat(12)).ease
			t.expect(e > 0).toBe(true)
			local plain = top.width / top.melt
			local traced = TraceLogic.screenLength(IceLogic.flat(top.layers), top.scale) * (1 - top.initial)
			local floor = Trace.MIN_SECONDS * 2 * Trace.SPOT / traced
			local cut = (1 - Trace.EASE_DWELL * e) * (1 - Trace.EASE_LENGTH * e)
			t.expect(close(top.need, math.max(plain * cut, floor, 1e-6), 1e-9)).toBe(true)
			t.expect(top.need <= math.max(plain, floor) + 1e-12).toBe(true)
		end
		-- weak ice: off, whatever the heater
		t.expect(Trace.WEAK_ICE.enabled).toBe(false)
		t.expect(ThawAssist.forBlock(base, 1, 1e9).instant).toBe(false)
		-- a snapshot round trip keeps the stats and drops anything odd
		local back = ThawAssist.fromSnapshot(ThawAssist.snapshot(a))
		t.expect(back.paths).toBe(1)
		t.expect(back.complexity).toBe(0.5)
		local junk = ThawAssist.fromSnapshot({ paths = 0 / 0, complexity = math.huge, initial = -3 })
		t.expect(ThawAssist.isDefault(junk)).toBe(true)
	end)
end
