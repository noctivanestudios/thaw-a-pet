--!strict
-- 2026-12-04 owner: the camera shakes smoothly while thawing, with a little inertia when you stop.
-- Unit tests of Logic/ShakeLogic: the intensity rises in ~0.15 s, eases out over ~0.5 s starting
-- slowly, stays in 0..1 through long frames; the offset is zero at rest, small, smooth, centred
-- (no drift of the framing) and a little stronger on higher heater tiers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShakeLogic = require(Shared.Logic.ShakeLogic) :: any

return function(t: any)
	t.test("THAW | seam kick settles and release eases out within the breakout hold", function()
		t.expect(ShakeLogic.impact(math.huge)).toBe(0)
		t.expect(ShakeLogic.impact(0)).toBe(0)
		t.expect(ShakeLogic.impact(0.04) > 0.008).toBe(true)
		t.expect(ShakeLogic.impact(0.15) < 0).toBe(true)
		t.expect(ShakeLogic.impact(0.22)).toBe(0)
		for i = 0, 120 do
			local t0 = i / 120
			t.expect(math.abs(ShakeLogic.impact(t0)) < 0.014).toBe(true)
			t.expect(math.abs(ShakeLogic.impact(t0, true)) < 0.019).toBe(true)
			t.expect(math.abs(ShakeLogic.release(t0)) <= 0.062).toBe(true)
		end
		local seam, chip = ShakeLogic.impact(0.04), ShakeLogic.impact(0.04, true)
		t.expect(seam > 0.012 and chip > seam).toBe(true)
		t.expect(-ShakeLogic.release(0.15) > chip).toBe(true)
		t.expect(ShakeLogic.impact(0.22, true)).toBe(0)
		t.expect(ShakeLogic.release(0)).toBe(0)
		t.expect(ShakeLogic.release(0.1) < 0).toBe(true)
		t.expect(ShakeLogic.release(1.2)).toBe(0.062)
	end)

	t.test("THAW shake: ramps in ~0.15 s, eases out with inertia over ~0.5 s, never leaves 0..1", function()
		local dt = 1 / 60
		local x, v = 0, 0
		local top = 0
		for frame = 1, 30 do
			x, v = ShakeLogic.step(x, v, true, dt)
			top = math.max(top, x)
			if frame == 9 then
				t.expect(x >= 0.9).toBe(true) -- 0.15 s
			end
		end
		t.expect(top <= 1).toBe(true)
		-- release: a slow start (inertia), then gone by ~0.6 s, never below 0, never back up
		local last = x
		for frame = 1, 60 do
			x, v = ShakeLogic.step(x, v, false, dt)
			t.expect(x <= last + 1e-4).toBe(true)
			t.expect(x >= 0).toBe(true)
			last = x
			if frame == 6 then
				t.expect(x >= 0.6).toBe(true) -- 0.1 s after release: still most of it
			elseif frame == 36 then
				t.expect(x <= 0.05).toBe(true) -- 0.6 s
			end
		end
		t.expect(x).toBe(0)
		t.expect(v).toBe(0)
		-- a long hitch (0.5 s frame) or a release mid-ramp stays in range
		local hx, hv = ShakeLogic.step(0, 0, true, 0.5)
		t.expect(hx >= 0 and hx <= 1).toBe(true)
		hx, hv = ShakeLogic.step(hx, hv, false, 0.5)
		t.expect(hx >= 0 and hx <= 1).toBe(true)
		local mx, mv = 0, 0
		for _ = 1, 4 do
			mx, mv = ShakeLogic.step(mx, mv, true, dt)
		end
		for _ = 1, 60 do
			mx, mv = ShakeLogic.step(mx, mv, false, dt)
			t.expect(mx >= 0 and mx <= 1).toBe(true)
		end
	end)

	t.test("THAW shake: zero at rest, small, smooth, centred, a little stronger per heater tier", function()
		local dx, dy, roll = ShakeLogic.offset(3.2, 0, 12, 10)
		t.expect(dx == 0 and dy == 0 and roll == 0).toBe(true)
		local dist = 10
		local function sample(tier: number): (number, number, number, number, number)
			local maxP, maxR, maxStep, sumX, sumY = 0, 0, 0, 0, 0
			local px, py = ShakeLogic.offset(0, 1, tier, dist)
			local n = 0
			for i = 1, 60 * 20 do
				local x, y, r = ShakeLogic.offset(i / 60, 1, tier, dist)
				maxP = math.max(maxP, math.abs(x), math.abs(y))
				maxR = math.max(maxR, math.abs(r))
				maxStep = math.max(maxStep, math.abs(x - px), math.abs(y - py))
				sumX += x
				sumY += y
				px, py = x, y
				n += 1
			end
			return maxP, maxR, maxStep, sumX / n, sumY / n
		end
		local p1, r1, step1, mx1, my1 = sample(1)
		local amp = ShakeLogic.POS * dist
		-- noise peaks reach ~1.3x the nominal amplitude
		t.expect(p1 > amp * 0.3 and p1 <= amp * 1.35).toBe(true) -- a few hundredths of a stud
		t.expect(r1 > 0 and r1 <= ShakeLogic.ROLL * 1.35).toBe(true) -- about half a degree at most
		t.expect(step1 <= amp * 0.4).toBe(true) -- smooth at 60 fps: no jumps
		t.expect(math.abs(mx1) <= amp * 0.15 and math.abs(my1) <= amp * 0.15).toBe(true) -- centred
		local p12 = sample(12)
		local ratio = p12 / p1
		t.expect(ratio > 1.3 and ratio < 1.6).toBe(true) -- tier 12: +44 %
	end)

	t.test("THAW rev 161e shake: only while the beam heats, off by the setting or Reduced Motion, eases out", function()
		-- on while the beam is drawn on the block, the setting on (true) or not loaded yet (nil: the default)
		t.expect(ShakeLogic.wanted(true, true, false)).toBe(true)
		t.expect(ShakeLogic.wanted(true, nil, false)).toBe(true)
		-- never while the beam is off the block, the setting is off, or Reduced Motion is on
		t.expect(ShakeLogic.wanted(false, true, false)).toBe(false)
		t.expect(ShakeLogic.wanted(true, false, false)).toBe(false)
		t.expect(ShakeLogic.wanted(true, true, true)).toBe(false)
		t.expect(ShakeLogic.wanted(true, nil, true)).toBe(false)
		-- off paths: at rest it never starts (the camera stays exactly the focus framing) ...
		local dt = 1 / 60
		for _, case in { { true, false, false }, { true, true, true }, { false, true, false } } do
			local x, v = 0, 0
			for _ = 1, 120 do
				x, v = ShakeLogic.step(x, v, ShakeLogic.wanted(case[1], case[2], case[3]), dt)
				local dx, dy, roll = ShakeLogic.offset(1, x, 1, 10)
				t.expect(x == 0 and v == 0 and dx == 0 and dy == 0 and roll == 0).toBe(true)
			end
		end
		-- ... and turning it off mid-shake eases out to exactly 0 within ~0.6 s (no snap, no stuck offset)
		local x, v = 0, 0
		for _ = 1, 30 do
			x, v = ShakeLogic.step(x, v, ShakeLogic.wanted(true, true, false), dt)
		end
		t.expect(x > 0.9).toBe(true)
		local last = x
		for frame = 1, 60 do
			x, v = ShakeLogic.step(x, v, ShakeLogic.wanted(true, false, false), dt)
			t.expect(x <= last + 1e-4).toBe(true)
			last = x
			if frame == 1 then
				t.expect(x > 0.5).toBe(true) -- no snap
			end
		end
		t.expect(x == 0 and v == 0).toBe(true)
		local dx, dy, roll = ShakeLogic.offset(2, x, 1, 10)
		t.expect(dx == 0 and dy == 0 and roll == 0).toBe(true)
	end)
end
