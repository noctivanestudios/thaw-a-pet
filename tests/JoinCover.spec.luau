--!strict
-- Spec rev 131 (JOIN-01; owner 2026-12-06, design/owner-input/2026-12-06-join-loading.md): the join
-- loading cover's rules (ReplicatedFirst/JoinRules). The cover lifts only on the client's readiness
-- signal or after the 15 s safety timeout, fades in 0.4 s, keeps the snowflake still with Reduced
-- Motion, follows the Theme's frost palette and display font with one text (the title) and fits phone
-- 667 x 375 first; the Coins pill has no number before the first snapshot; the top strip is never laid
-- out on the full-screen frame that put Home / Settings / Daily over the rail in the owner's screenshot.

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JoinRules = require(ReplicatedFirst:WaitForChild("JoinRules"))
local HudLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("HudLayout"))
local Theme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Theme"))

type Rect = HudLayout.Rect

local function all(c: JoinRules.Conditions, v: boolean): JoinRules.Conditions
	c.snapshot, c.character, c.streamed, c.hud = v, v, v, v
	return c
end

-- The first frame (60 Hz) on which the cover lifts, for conditions that come true at the given times
-- (nil: never) and a HUD that has held still since `hudAt`.
local function liftTime(at: { [string]: number? }): (number, string)
	local dt = 1 / 60
	local t = 0
	while t < 60 do
		local c = JoinRules.newConditions()
		local snap, char, stream, hudAt = at.snapshot, at.character, at.streamed, at.hud
		c.snapshot = snap ~= nil and t >= snap
		c.character = char ~= nil and t >= char
		c.streamed = stream ~= nil and t >= stream
		c.hud = hudAt ~= nil and JoinRules.hudSettled(t >= hudAt, t - hudAt)
		local s = JoinRules.step(JoinRules.ready(c), t)
		if s ~= "wait" then
			return t, s
		end
		t += dt
	end
	return math.huge, "never"
end

-- The four corners of a bar (JoinRules.Bar: centre, size, clockwise rotation in degrees, y down).
local function corners(b: JoinRules.Bar): { { number } }
	local r = math.rad(b.rot)
	local ux, uy = math.cos(r), math.sin(r)
	local vx, vy = -math.sin(r), math.cos(r)
	local out = {}
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			table.insert(
				out,
				{ b.x + sx * b.w / 2 * ux + sy * b.h / 2 * vx, b.y + sx * b.w / 2 * uy + sy * b.h / 2 * vy }
			)
		end
	end
	return out
end

local function overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return function(t: any)
	t.test("rev 131 join cover: lifts on the readiness signal only when every condition holds, else at 15 s", function()
		t.expect(JoinRules.TIMEOUT).toBe(15)
		t.expect(JoinRules.FADE).toBe(0.4)
		t.expect(JoinRules.ATTRIBUTE).toBe("JoinReady")
		-- every one of the 16 combinations: ready only with all four
		local names = JoinRules.CONDITIONS
		t.expect(table.concat(names, ",")).toBe("snapshot,character,streamed,hud")
		local readyCount = 0
		for mask = 0, 15 do
			local c = JoinRules.newConditions() :: any
			for i, name in names do
				c[name] = bit32.extract(mask, i - 1) == 1
			end
			if JoinRules.ready(c) then
				readyCount += 1
				t.expect(mask).toBe(15)
			end
			local held = 0
			for i = 0, 3 do
				held += bit32.extract(mask, i)
			end
			t.expect(#JoinRules.missing(c)).toBe(4 - held)
		end
		t.expect(readyCount).toBe(1)
		local c = all(JoinRules.newConditions(), false)
		c.character = true
		t.expect(table.concat(JoinRules.missing(c), ",")).toBe("snapshot,streamed,hud")
		-- the cover's per-frame decision
		t.expect(JoinRules.step(false, 0)).toBe("wait")
		t.expect(JoinRules.step(false, 14.99)).toBe("wait")
		t.expect(JoinRules.step(false, 15)).toBe("timeout")
		t.expect(JoinRules.step(false, 0 / 0)).toBe("timeout")
		-- owner 2026-12-06: the cover stays at least MIN_SHOW (1 s), so a fast join never flashes it
		t.expect(JoinRules.MIN_SHOW).toBe(1)
		t.expect(JoinRules.step(true, 0)).toBe("wait")
		t.expect(JoinRules.step(true, 0.99)).toBe("wait")
		t.expect(JoinRules.step(true, 1)).toBe("ready")
		t.expect(JoinRules.step(true, 99)).toBe("ready")
		-- a normal join: the cover lifts on the first frame after the last condition (streaming at 2.5 s)
		local at, why = liftTime({ character = 1.2, snapshot = 1.8, streamed = 2.5, hud = 1.0 })
		t.expect(why).toBe("ready")
		t.expect(at >= 2.5 and at < 2.5 + 2 / 60).toBe(true)
		-- the HUD must hold still SETTLE s after its last resize: a resize at 2.4 s holds it to 2.6 s
		at, why = liftTime({ character = 1.2, snapshot = 1.8, streamed = 2.0, hud = 2.4 })
		t.expect(why).toBe("ready")
		t.expect(at >= 2.4 + JoinRules.SETTLE - 1e-9 and at < 2.4 + JoinRules.SETTLE + 2 / 60).toBe(true)
		-- no snapshot (the GetProfile retry loop), or no character: the timeout lifts it at 15 s
		at, why = liftTime({ character = 1, streamed = 2, hud = 1 })
		t.expect(why).toBe("timeout")
		t.expect(at >= 15 and at < 15 + 2 / 60).toBe(true)
		at, why = liftTime({ snapshot = 1, hud = 1 })
		t.expect(why).toBe("timeout")
		-- A delayed bootstrap can be ready within 15 s of its own start and
		-- still miss the visible cover deadline. Only the cover decides.
		local late, reason = liftTime({ character = 0.5, streamed = 2, snapshot = 15.1, hud = 14 })
		t.expect(reason).toBe("timeout")
		t.expect(late >= 15 and late < 15 + 1 / 60).toBe(true)
		t.expect(JoinRules.step(true, late - 0.5)).toBe("ready")
		-- the bootstrap's own waits end before the safety timeout
		t.expect(JoinRules.STREAM_TIMEOUT < JoinRules.TIMEOUT).toBe(true)
		t.expect(JoinRules.PRELOAD_CAP < JoinRules.TIMEOUT).toBe(true)
		t.expect(JoinRules.SETTLE > 0 and JoinRules.SETTLE <= 0.5).toBe(true)
		-- the fade: opaque at 0, gone at FADE, never going back
		t.expect(JoinRules.fade(0)).toBe(0)
		t.expect(JoinRules.fade(-1)).toBe(0)
		-- The observed tablet hitch ended 7 ms before the next render.
		t.expect(JoinRules.fade(15.224 - 15.217) < 0.04).toBe(true)
		t.expect(JoinRules.fade(0.2)).toBe(0.75)
		t.expect(JoinRules.fade(JoinRules.FADE)).toBe(1)
		t.expect(JoinRules.fade(0 / 0)).toBe(1)
		local last = 0
		for i = 1, 40 do
			local v = JoinRules.fade(i / 40 * JoinRules.FADE)
			t.expect(v >= last - 1e-12 and v <= 1).toBe(true)
			last = v
		end
	end)

	t.test("rev 131 join cover: the snowflake turns, stands still with Reduced Motion, fits its box", function()
		for _, s in { 0, 0.3, 1, 2.7, 9.9, 14 } do
			t.expect(JoinRules.spin(s, true)).toBe(0)
		end
		t.expect(math.abs(JoinRules.spin(JoinRules.SPIN_PERIOD / 4, false) - 90) < 1e-9).toBe(true)
		t.expect(math.abs(JoinRules.spin(JoinRules.SPIN_PERIOD * 1.5, false) - 180) < 1e-9).toBe(true)
		t.expect(JoinRules.spin(0, false)).toBe(0)
		-- a slow turn: at most 120 degrees a second
		t.expect(360 / JoinRules.SPIN_PERIOD <= 120).toBe(true)
		-- 16 bars, all inside the flake's box at every angle
		for _, size in { 52, 93 } do
			for a = 0, 59, 7 do
				local bars = JoinRules.flake(a, size)
				t.expect(#bars).toBe(16)
				for _, b in bars do
					for _, p in corners(b) do
						t.expect(math.sqrt(p[1] ^ 2 + p[2] ^ 2) <= size / 2 + 1e-6).toBe(true)
					end
				end
			end
		end
		-- six-fold: the flake turned 60 degrees is the same flake (every bar centre has a twin)
		local a0, a60 = JoinRules.flake(0, 100), JoinRules.flake(60, 100)
		for _, b in a60 do
			local twin = false
			for _, c in a0 do
				if math.abs(b.x - c.x) < 1e-6 and math.abs(b.y - c.y) < 1e-6 and math.abs(b.w - c.w) < 1e-9 then
					twin = true
					break
				end
			end
			t.expect(twin).toBe(true)
		end
	end)

	t.test("rev 131 join cover: frost palette and display font from the Theme; the title is its only text", function()
		local function hex(c: Color3): string
			return "#" .. string.upper(c:ToHex())
		end
		local C = JoinRules.colors
		t.expect(string.upper(C.top)).toBe(hex(Theme.palette.panelLight))
		t.expect(string.upper(C.bottom)).toBe(hex(Theme.palette.panel))
		t.expect(string.upper(C.title)).toBe(hex(Theme.ICE_WHITE))
		t.expect(string.upper(C.outline)).toBe(hex(Theme.palette.stroke))
		t.expect(string.upper(C.flake)).toBe(hex(Theme.palette.frost))
		t.expect(string.upper(C.core)).toBe(hex(Theme.ICE_WHITE))
		t.expect(JoinRules.FONT).toBe(Theme.font.display.Family)
		-- large display text (>= 24 px): at least 3:1 on the lightest sky, 4.5:1 on the deepest
		local title = Color3.fromHex(C.title)
		t.expect(Theme.contrast(title, Color3.fromHex(C.top)) >= 3).toBe(true)
		t.expect(Theme.contrast(title, Color3.fromHex(C.bottom)) >= 4.5).toBe(true)
		-- the game's name (GAME_SPEC title), short; no tips line or loading text anywhere in the rules
		t.expect(JoinRules.TITLE).toBe("Thaw a Pet!")
		for k, v in JoinRules :: any do
			if
				type(v) == "string"
				and k ~= "TITLE"
				and k ~= "FONT"
				and k ~= "ATTRIBUTE"
				and k ~= "LIFTED_ATTRIBUTE"
			then
				error(`unexpected text in JoinRules.{k}: {v}`)
			end
		end
		-- over every HUD ScreenGui (Hud 5 .. FeedbackFx 30)
		for _, order in { 5, 6, 7, 8, 9, 10, 11, 12, 13, 20, 30 } do
			t.expect(JoinRules.DISPLAY_ORDER > order).toBe(true)
		end
	end)

	t.test("rev 131 join cover: phone 667 x 375 first, then portrait, tablet, desktop and TV", function()
		local screens = {
			{ 667, 375 },
			{ 375, 667 },
			{ 568, 320 },
			{ 320, 568 },
			{ 800, 360 },
			{ 932, 430 },
			{ 1024, 768 },
			{ 1180, 820 },
			{ 1366, 768 },
			{ 1920, 1080 },
		}
		for _, sc in screens do
			local w, h = sc[1], sc[2]
			local l = JoinRules.layout(w, h)
			local name = `{w} x {h}`
			local function need(ok: boolean, what: string)
				if not ok then
					error(`{name}: {what}`)
				end
			end
			need(l.titleSize >= 36, `title {l.titleSize} px is too small`)
			need(#JoinRules.TITLE * JoinRules.CHAR_EM * l.titleSize <= 0.85 * w + 1e-6, "title wider than 85 %")
			need(l.flake >= 48, `flake {l.flake} px is too small`)
			need(l.top >= 58, "title under Roblox's 58 px top bar")
			need(l.top + l.titleHeight + l.gap <= l.flakeY - l.flake / 2 + 1e-6, "title and flake overlap")
			need(l.flakeY + l.flake / 2 <= h - 24, "flake off the bottom")
			-- centred a little above the middle
			local mid = (l.top + l.flakeY + l.flake / 2) / 2
			need(mid <= h * 0.5 and mid >= h * 0.4, `block centre at {mid}`)
		end
		-- phone first: the reference sizes at 667 x 375
		local p = JoinRules.layout(667, 375)
		t.expect(p.titleSize).toBe(JoinRules.TITLE_PX)
		t.expect(p.flake).toBe(JoinRules.FLAKE_PX)
		-- a TV grows the block (x 1.8)
		t.expect(JoinRules.layout(1920, 1080).titleSize).toBe(math.floor(JoinRules.TITLE_PX * 1.8))
	end)

	t.test("rev 131: the Coins pill shows no number before the first snapshot", function()
		-- before the snapshot ProfileController.state is empty: no coins key
		t.expect(JoinRules.coinsKnown(nil)).toBe(false)
		t.expect(JoinRules.coinsKnown("120")).toBe(false)
		t.expect(JoinRules.coinsKnown(0 / 0)).toBe(false)
		t.expect(JoinRules.coinsKnown(math.huge)).toBe(false)
		t.expect(JoinRules.coinsKnown(-1)).toBe(false)
		-- a real zero from the snapshot shows (a new player has 0 Coins)
		t.expect(JoinRules.coinsKnown(0)).toBe(true)
		t.expect(JoinRules.coinsKnown(12345)).toBe(true)
	end)

	t.test("COR-02: fallback strip leaves the reactor, seams and stats clear after the join timeout", function()
		for _, frame in { { 687, 660 }, { 666, 374 }, { 1970, 1100 } } do
			local w, h = frame[1], frame[2]
			local touch = h == 374
			local scale = HudLayout.scaleFor(w, h, touch, false)
			local bar, overlap = HudLayout.stripHeight(JoinRules.stripReal(h, 0, h), h, 0)
			local l = HudLayout.compute({
				w = w,
				h = h,
				scale = scale,
				touch = touch,
				touchCapable = touch,
				stripOverlap = overlap,
			})
			local s = HudLayout.topStrip(w, bar, HudLayout.stripRoom(l, 0, 0))
			t.expect(s.chipsShown).toBe(true)
			local bottom = s.chipsY + s.chipHeight / 2
			t.expect(bottom <= 58 and bottom < l.coinsTop * scale).toBe(true)
			for _, button in s.buttons do
				t.expect(button.y + button.h <= 58).toBe(true)
			end
			for _, button in l.rail do
				t.expect(button.y * scale >= bottom).toBe(true)
			end
		end
		local bar, overlap = HudLayout.stripHeight(true, 64, 64)
		t.expect(bar).toBe(64)
		t.expect(overlap).toBe(0)
		local _, partial = HudLayout.stripHeight(false, 660, 30)
		t.expect(partial).toBe(28)
	end)

	t.test("rev 131: the top strip is laid out only on Roblox's real top bar (owner screenshot)", function()
		-- The owner's Studio window: about 1970 x 1100 px with a 58 px top bar. While joining, the
		-- TopbarSafeInsets strip spanned the whole window, so topStrip centred its buttons at
		-- y = (1100 - 48) / 2 = 526 (the screenshot's Home / Settings / Daily at 526-572 px).
		local W, H, BAR = 1970, 1100, 58
		local frameH = H - BAR
		local s = HudLayout.scaleFor(W, frameH, false, false)
		local l = HudLayout.compute({ w = W, h = frameH, scale = s, touch = false, touchCapable = false })
		local function railHit(strip: HudLayout.TopStrip, oy: number): boolean
			-- strip px -> the frame's logical px (frame origin `oy` px below the strip's top)
			for _, r in strip.buttons do
				local fr: Rect = { x = r.x / s, y = (r.y - oy) / s, w = r.w / s, h = r.h / s }
				for _, rr in l.rail do
					if overlaps(fr, rr) then
						return true
					end
				end
			end
			return false
		end
		local old = HudLayout.topStrip(W, H, nil)
		t.expect(old.buttons.Home.y).toBe((H - 48) / 2)
		t.expect(railHit(old, 0)).toBe(true) -- the bug: the strip's buttons land on the rail
		t.expect(JoinRules.stripReal(H, 0, H)).toBe(false)
		t.expect(JoinRules.stripReal(H, BAR, frameH)).toBe(false)
		-- the real strip: 58 px, the frame starts under it; no button touches the rail
		local real = HudLayout.topStrip(W, BAR, HudLayout.stripRoom(l, 0, BAR))
		t.expect(railHit(real, BAR)).toBe(false)
		t.expect(JoinRules.stripReal(BAR, BAR, frameH)).toBe(true)
		-- every device frame (screen minus the 58 px bar): real strips pass, full-screen ones do not
		local devices = {
			{ 667, 375 },
			{ 800, 360 },
			{ 932, 430 },
			{ 320, 568 },
			{ 1024, 768 },
			{ 1366, 768 },
			{ 1920, 1080 },
		}
		for _, d in devices do
			local fh = d[2] - BAR
			t.expect(JoinRules.stripReal(BAR, BAR, fh)).toBe(true)
			t.expect(JoinRules.stripReal(d[2], 0, d[2])).toBe(false)
			t.expect(JoinRules.stripReal(d[2], BAR, fh)).toBe(false)
		end
		-- Codex audit 2026-12-05 C4's tall strip (150 px over a short frame) still counts as real
		t.expect(JoinRules.stripReal(150, 150, 225)).toBe(true)
		-- a frame not measured yet is never real
		t.expect(JoinRules.stripReal(0, 0, 0)).toBe(false)
		t.expect(JoinRules.stripReal(BAR, BAR, 0)).toBe(false)
		-- the fallback: the buttons show after the safety timeout even on a strip that never looks real
		t.expect(JoinRules.stripShown(false, 0)).toBe(false)
		t.expect(JoinRules.stripShown(false, JoinRules.TIMEOUT - 0.01)).toBe(false)
		t.expect(JoinRules.stripShown(false, JoinRules.TIMEOUT)).toBe(true)
		t.expect(JoinRules.stripShown(true, 0)).toBe(true)
		-- the HUD counts as laid out once real and still for SETTLE s
		t.expect(JoinRules.hudSettled(false, 99)).toBe(false)
		t.expect(JoinRules.hudSettled(true, JoinRules.SETTLE / 2)).toBe(false)
		t.expect(JoinRules.hudSettled(true, JoinRules.SETTLE)).toBe(true)
	end)
end
