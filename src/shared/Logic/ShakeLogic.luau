--!strict
-- Thaw focus camera shake (2026-12-04 owner: "shake smoothly while thawing, with a little inertia
-- when you stop"). Pure functions, so the feel is unit-tested (tests/Shake.spec.luau). BeamController
-- runs `step` every frame and applies `offset` on top of the fixed focus camera, so the framing never
-- drifts: at intensity 0 the camera is exactly the focus camera again.

local ShakeLogic = {}

ShakeLogic.RISE = 30 -- spring rate while heating: ~94 % of full in 0.15 s
ShakeLogic.FALL = 9 -- spring rate after release: eases out over ~0.5 s, starting slowly (inertia)
ShakeLogic.POS = 0.0045 -- position amplitude per stud of camera distance, at full intensity
ShakeLogic.ROLL = math.rad(0.35) -- roll amplitude at full intensity
ShakeLogic.TIER_STEP = 0.04 -- +4 % amplitude per heater tier above the first
ShakeLogic.TIER_MAX = 12
ShakeLogic.FREQ = 7 -- main noise frequency (per second); a slower octave adds sway

-- Critically damped spring towards `target`: the exact solution for a step of dt, so it never
-- overshoots from rest and stays stable through long frames.
function ShakeLogic.spring(x: number, v: number, target: number, rate: number, dt: number): (number, number)
	local y = x - target
	local e = math.exp(-rate * math.max(0, dt))
	local j = (v + rate * y) * math.max(0, dt)
	return target + (y + j) * e, (v - rate * j) * e
end

-- Spec rev 161e (owner 2026-12-09: "No, bring it back"; rev 125 had removed it): whether the focus
-- camera shakes this frame: while the beam is drawn on the block (`heating`, as rev 24-124), unless the
-- player turned Settings "Camera shake" off (`setting` false; nil before the profile loads: on, the
-- default) or the device asks for Reduced Motion. Off eases out through `step` like a release.
function ShakeLogic.wanted(heating: boolean, setting: any, reduced: boolean): boolean
	return heating and setting ~= false and not reduced
end

-- Shake intensity (0..1) and its velocity after dt: towards 1 while heating, back to 0 after it.
function ShakeLogic.step(x: number, v: number, heating: boolean, dt: number): (number, number)
	local nx, nv =
		ShakeLogic.spring(x, v, if heating then 1 else 0, if heating then ShakeLogic.RISE else ShakeLogic.FALL, dt)
	if not heating and nx < 5e-3 then
		return 0, 0 -- settled: the camera is the focus camera again
	end
	return math.clamp(nx, 0, 1), nv
end

-- Camera-space offset at time t: sideways and up (studs) and roll (radians). Smooth noise in two
-- octaves around zero; the amplitude follows the intensity, the heater tier (slightly) and the camera
-- distance (so it looks the same on every block size).
function ShakeLogic.offset(t: number, intensity: number, tier: number, distance: number): (number, number, number)
	if intensity <= 0 then
		return 0, 0, 0
	end
	local k = intensity * (1 + ShakeLogic.TIER_STEP * (math.clamp(tier, 1, ShakeLogic.TIER_MAX) - 1))
	local f = ShakeLogic.FREQ
	local function n(a: number, b: number): number
		return math.noise(t * f, a, b) * 1.4 + math.noise(t * f * 0.37, b, a) * 0.6
	end
	local pos = ShakeLogic.POS * distance * k
	return n(1.3, 7.1) * pos, n(5.2, 2.7) * pos, n(9.4, 4.4) * ShakeLogic.ROLL * k
end

-- Axial displacement as a fraction of focus distance. A quick compression,
-- then a smooth rebound. Sample by elapsed time, never integrate camera pose.
function ShakeLogic.impact(age: number, chip: boolean?): number
	if age <= 0 or age >= 0.22 then
		return 0
	end
	local t = age / 0.22
	return (if chip then 0.030 else 0.022) * math.sin(2 * math.pi * t) * (1 - t) ^ 2
end

function ShakeLogic.release(t: number): number
	t = math.clamp(t, 0, 1)
	local sweep = t * t * (3 - 2 * t)
	-- Strongest contact is the final break. Its recoil decays before camera hand-back.
	return 0.062 * sweep - 0.046 * math.sin(2 * math.pi * t) * (1 - t) ^ 2
end

return ShakeLogic
