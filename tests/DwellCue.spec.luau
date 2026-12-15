--!strict
-- The thaw dwell cue on screen (Logic/DwellCue; Studio full-matrix QA 2026-12-05 P1: the AlwaysOnTop
-- BillboardGui bar never showed in a capture, so the bar is a ScreenGui frame placed from the
-- contact's viewport point). Pure: runs offline (lune run tools/sim/run_specs.luau DwellCue.spec) and in
-- Studio. Desktop 1920 x 1080 and the 667 x 375 phone (landscape: notch insets left and right, the top
-- bar's core UI inset, a home indicator at the bottom).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DwellCue = require(Shared.Logic.DwellCue) :: any

-- viewport px: the CoreUISafeInsets area and the HUD band's bottom
local SCREENS = {
	{ name = "desktop", w = 1920, h = 1080, safe = { x0 = 0, y0 = 58, x1 = 1920, y1 = 1080 }, band = 130 },
	{ name = "phone", w = 667, h = 375, safe = { x0 = 48, y0 = 58, x1 = 619, y1 = 354 }, band = 96 },
}

return function(t: any)
	t.test("DWELL 2026-12-05 the bar is 44 x 7 px, 12 px above the ember, centred over the contact", function()
		t.expect(DwellCue.SIZE.X).toBe(44)
		t.expect(DwellCue.SIZE.Y).toBe(7)
		for _, sc in SCREENS do
			local x, y, r = sc.w * 0.45, sc.h * 0.6, 9
			local c = DwellCue.place(Vector3.new(x, y, 20), r, sc.safe, sc.band)
			t.expect(c ~= nil).toBe(true)
			t.expect(math.abs(c.X - x) < 1e-3).toBe(true) -- Vector2 holds float32
			-- the bar's bottom edge GAP px above the ember's top
			t.expect(math.abs((y - r) - (c.Y + DwellCue.SIZE.Y / 2) - DwellCue.GAP) < 1e-3).toBe(true)
		end
	end)

	t.test("DWELL 2026-12-05 hidden while the contact is behind the camera", function()
		for _, sc in SCREENS do
			t.expect(DwellCue.place(Vector3.new(sc.w / 2, sc.h / 2, 0), 8, sc.safe, sc.band)).toBe(nil)
			t.expect(DwellCue.place(Vector3.new(sc.w / 2, sc.h / 2, -5), 8, sc.safe, sc.band)).toBe(nil)
			t.expect(DwellCue.place(Vector3.new(0 / 0, sc.h / 2, 5), 8, sc.safe, sc.band)).toBe(nil)
		end
	end)

	t.test(
		"DWELL 2026-12-05 anywhere on screen: inside the safe area, under the HUD band, clear of the ember",
		function()
			for _, sc in SCREENS do
				local w, h = DwellCue.SIZE.X, DwellCue.SIZE.Y
				local n, flipped = 0, 0
				for px = -40, sc.w + 40, 7 do
					for py = -40, sc.h + 40, 7 do
						for _, r in { 0, 6, 14 } do
							local c = DwellCue.place(Vector3.new(px, py, 12), r, sc.safe, sc.band)
							n += 1
							local x0, x1, y0, y1 = c.X - w / 2, c.X + w / 2, c.Y - h / 2, c.Y + h / 2
							t.expect(
								x0 >= sc.safe.x0 + DwellCue.EDGE - 1e-3 and x1 <= sc.safe.x1 - DwellCue.EDGE + 1e-3
							)
								.toBe(true)
							t.expect(y0 >= math.max(sc.safe.y0, sc.band) + DwellCue.EDGE - 1e-3).toBe(true)
							t.expect(y1 <= sc.safe.y1 - DwellCue.EDGE + 1e-3).toBe(true)
							-- on screen, inside the safe area: the bar never covers the ember (GAP from its edge)
							local inside = px >= sc.safe.x0 + 60
								and px <= sc.safe.x1 - 60
								and py >= sc.band + 60
								and py <= sc.safe.y1 - 60
							if inside then
								local gap = if c.Y < py then (py - r) - y1 else y0 - (py + r)
								t.expect(gap >= DwellCue.GAP - 1e-3).toBe(true)
								if c.Y > py then
									flipped += 1
								end
							end
						end
					end
				end
				t.expect(n > 1000).toBe(true)
				t.expect(flipped).toBe(0) -- with room above, the bar always sits above the ember
			end
		end
	)

	t.test("DWELL 2026-12-05 near the HUD band the bar flips below the ember, the same gap away", function()
		for _, sc in SCREENS do
			local r = 8
			local y = sc.band + 10
			local c = DwellCue.place(Vector3.new(sc.w / 2, y, 15), r, sc.safe, sc.band)
			t.expect(c.Y > y).toBe(true)
			t.expect(math.abs((c.Y - DwellCue.SIZE.Y / 2) - (y + r) - DwellCue.GAP) < 1e-3).toBe(true)
		end
	end)

	t.test("DWELL 2026-12-05 ember radius on screen: size over depth at the view's px per stud", function()
		-- 1080 px tall at 70 degrees: a 0.5 stud ball at 20 studs is about 19.3 px across
		local r = DwellCue.radiusPx(0.25, 20, 1080, 70)
		t.expect(math.abs(r - 0.25 * 1080 / (2 * math.tan(math.rad(35)) * 20)) < 1e-3).toBe(true)
		t.expect(DwellCue.radiusPx(0.25, 0, 1080, 70)).toBe(0)
	end)

	t.test("round 5 C5: a phone with a side cutout: the bar stays over the ember in both landscapes", function()
		-- An 812 x 375 phone in landscape with a 44 px cutout on one side. Camera.ViewportSize (and
		-- WorldToViewportPoint) covers the device safe area: 768 px wide, starting 44 px in when the
		-- cutout is on the left. GUI px (AbsolutePosition) start under the top bar's 58 px on the core
		-- safe area; a 21 px home indicator at the bottom.
		local W, H, CUT, TOP, HOME = 812, 375, 44, 58, 21
		for _, left in { true, false } do
			local devX = if left then CUT else 0 -- the device safe area's left edge, full-screen px
			local coreX = devX -- GUI px origin: the core safe area's top-left (full-screen x = devX)
			local fr = {
				full = Vector2.new(-coreX, -TOP),
				view = Vector2.new(devX - coreX, -TOP),
				safePos = Vector2.new(0, 0),
				safeSize = Vector2.new(W - CUT, H - TOP - HOME),
				band = 96 - TOP, -- the HUD band's bottom, GUI px
			}
			for _, vx in { 120, 384, 650 } do
				local vy, r = 240, 9
				-- the ember's own place in the full-screen host: the viewport point moved by the viewport's origin
				local emberX = vx + devX
				local c = DwellCue.placeIn(Vector3.new(vx, vy, 20), r, fr)
				t.expect(c ~= nil).toBe(true)
				t.expect(math.abs(c.X - emberX) < 1e-3).toBe(true) -- over the ember, not CUT px aside
				t.expect(math.abs((vy - r) - (c.Y + DwellCue.SIZE.Y / 2) - DwellCue.GAP) < 1e-3).toBe(true)
				-- inside the core safe area (full-screen px) and under the band
				local x0, x1 = coreX, coreX + W - CUT
				t.expect(c.X - DwellCue.SIZE.X / 2 >= x0 + DwellCue.EDGE - 1e-3).toBe(true)
				t.expect(c.X + DwellCue.SIZE.X / 2 <= x1 - DwellCue.EDGE + 1e-3).toBe(true)
				t.expect(c.Y - DwellCue.SIZE.Y / 2 >= 96 + DwellCue.EDGE - 1e-3).toBe(true)
				-- the mixed spaces of round 4 (a viewport point against full-screen bounds) put it CUT px off
				-- with the cutout on the left
				local mixed = DwellCue.place(
					Vector3.new(vx, vy, 20),
					r,
					{ x0 = coreX, y0 = TOP, x1 = coreX + W - CUT, y1 = H - HOME },
					96
				)
				t.expect(math.abs(mixed.X - emberX) > 1).toBe(left)
			end
			-- near the cutout's edge the bar is pushed inside the safe area, never under the cutout
			local edge = DwellCue.placeIn(Vector3.new(2, 200, 15), 6, fr)
			t.expect(edge.X - DwellCue.SIZE.X / 2 >= coreX + DwellCue.EDGE - 1e-3).toBe(true)
		end
	end)
end
