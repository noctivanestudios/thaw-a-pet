--!strict
-- Join loading cover rules (GAME_SPEC §8 Join cover, spec rev 131, JOIN-01). Pure: no services and no
-- Instances, so the cover (ReplicatedFirst/JoinCover, which runs before anything else has replicated),
-- the client bootstrap, the HUD and tests/JoinCover.spec share one copy. It lives in ReplicatedFirst so
-- the cover has it on its first frame.
--
-- The readiness signal: the client bootstrap (src/client/init.client.luau) sets the LocalPlayer's
-- attribute ATTRIBUTE ("JoinReady") to true once, when every CONDITIONS entry holds: the first profile
-- snapshot arrived and every controller started, the character spawned, the world around the spawn has
-- streamed in (game:IsLoaded(), and with StreamingEnabled Player:RequestStreamAroundAsync returned or
-- timed out) and the HUD is laid out for the real frame and has held still SETTLE seconds. The cover
-- fades out over FADE when the attribute is set, or after TIMEOUT whatever happens, so a player is never
-- stuck behind it. When it lifts, the cover sets the LocalPlayer's LIFTED_ATTRIBUTE to "ready" or
-- "timeout" (QA and later views that should wait for the first visible frame).

local JoinRules = {}

JoinRules.ATTRIBUTE = "JoinReady" -- LocalPlayer, boolean: the client is ready to be seen
JoinRules.LIFTED_ATTRIBUTE = "JoinCover" -- LocalPlayer, "ready" | "timeout": the cover has lifted
JoinRules.TIMEOUT = 15 -- s from the cover's first frame: it lifts even if the signal never comes
JoinRules.FADE = 0.4 -- s, the fade-out
JoinRules.MIN_SHOW = 1 -- s from the first frame before a ready signal may lift it (owner 2026-12-06: no flash)
JoinRules.SETTLE = 0.2 -- s the HUD's frame must hold still before the HUD counts as laid out
JoinRules.STREAM_TIMEOUT = 8 -- s, RequestStreamAroundAsync's own cap (inside TIMEOUT)
JoinRules.PRELOAD_CAP = 3 -- s at most spent waiting for the HUD's images (ContentProvider)
JoinRules.POLL = 0.05 -- s between the bootstrap's readiness checks (only while joining)
JoinRules.DISPLAY_ORDER = 100 -- over every HUD ScreenGui (5 .. 30)
JoinRules.SPIN_PERIOD = 4 -- s per full turn of the snowflake (90 degrees a second)

-- The only text on the cover (owner rule: minimal player text, no tips).
JoinRules.TITLE = "Thaw a Pet!"
-- Theme.font.display (FredokaOne); tests/JoinCover.spec keeps the two equal.
JoinRules.FONT = "rbxasset://fonts/families/FredokaOne.json"

-- The frost palette as hex (Theme.palette / Theme.ICE_WHITE; tests/JoinCover.spec keeps them equal):
-- a glacier-blue sky that deepens downwards, ice-white title with the HUD's dark outline, a frost flake.
JoinRules.colors = {
	top = "#4A7FA8", -- Theme.palette.panelLight
	bottom = "#223F58", -- Theme.palette.panel
	title = "#F2F7FF", -- Theme.ICE_WHITE
	outline = "#0E121B", -- Theme.palette.stroke
	flake = "#9FD4F5", -- Theme.palette.frost
	core = "#F2F7FF", -- Theme.ICE_WHITE
}

export type Conditions = {
	snapshot: boolean, -- the first profile snapshot arrived and every controller started
	character: boolean, -- the character spawned (its HumanoidRootPart exists)
	streamed: boolean, -- game:IsLoaded() and, with StreamingEnabled, the spawn area requested
	hud: boolean, -- the HUD laid out for the real frame, held still SETTLE s, its images preloaded
}

JoinRules.CONDITIONS = { "snapshot", "character", "streamed", "hud" }

function JoinRules.newConditions(): Conditions
	return { snapshot = false, character = false, streamed = false, hud = false }
end

-- Every condition holds.
function JoinRules.ready(c: Conditions): boolean
	return c.snapshot == true and c.character == true and c.streamed == true and c.hud == true
end

-- The conditions still missing, in CONDITIONS order (the bootstrap's log when the cover times out).
function JoinRules.missing(c: Conditions): { string }
	local out: { string } = {}
	local t = c :: any
	for _, name in JoinRules.CONDITIONS do
		if t[name] ~= true then
			table.insert(out, name)
		end
	end
	return out
end

export type Step = "wait" | "ready" | "timeout"

-- The cover's decision on a frame `elapsed` seconds after its first: lift on the signal once MIN_SHOW
-- has passed, else after TIMEOUT (a broken clock reading lifts too: the cover never stays up on bad input).
function JoinRules.step(signal: boolean, elapsed: number): Step
	if elapsed ~= elapsed or elapsed >= JoinRules.TIMEOUT then
		return if signal then "ready" else "timeout"
	end
	if signal and elapsed >= JoinRules.MIN_SHOW then
		return "ready"
	end
	if elapsed < 0 then
		return "timeout"
	end
	return "wait"
end

-- The cover's transparency `t` seconds into the fade (0 opaque .. 1 gone; quadratic ease-out).
function JoinRules.fade(t: number): number
	if t ~= t or t >= JoinRules.FADE then
		return 1
	end
	if t <= 0 then
		return 0
	end
	local u = t / JoinRules.FADE
	return 1 - (1 - u) * (1 - u)
end

-- The snowflake's angle in degrees `t` seconds after the cover's first frame: one turn per SPIN_PERIOD,
-- and none with Reduced Motion (GuiService.ReducedMotionEnabled).
function JoinRules.spin(t: number, reducedMotion: boolean): number
	if reducedMotion or t ~= t or t <= 0 then
		return 0
	end
	return (t / JoinRules.SPIN_PERIOD * 360) % 360
end

export type Layout = {
	titleSize: number, -- TextSize of the title (px)
	titleHeight: number, -- the title label's height
	flake: number, -- the snowflake's box (px, square)
	gap: number, -- between the title and the flake
	top: number, -- the title label's top edge (px from the screen's top)
	flakeY: number, -- the flake's centre (px from the screen's top)
}

-- Where the title and the flake go on a `w` x `h` screen (px, the whole screen: the cover ignores the
-- GUI inset). Phone 667 x 375 first: a 40 px title and a 52 px flake, centred a little above the
-- middle; larger screens grow with their short side (up to x 1.8 on a 1080p TV); the title never gets
-- wider than about 85 % of a narrow (portrait) screen.
JoinRules.TITLE_PX = 40
JoinRules.FLAKE_PX = 52
JoinRules.GAP_PX = 22
JoinRules.CHAR_EM = 0.62 -- FredokaOne's average glyph width per px of text size (estimate, wide side)

function JoinRules.layout(w: number, h: number): Layout
	local short = math.max(1, math.min(w, h))
	local s = math.clamp(short / 375, 1, 1.8)
	local titleSize = JoinRules.TITLE_PX * s
	-- the widest the title may be: 85 % of the screen width
	local maxSize = 0.85 * w / (#JoinRules.TITLE * JoinRules.CHAR_EM)
	titleSize = math.floor(math.min(titleSize, maxSize))
	local titleHeight = math.ceil(titleSize * 1.25)
	local flake = math.floor(JoinRules.FLAKE_PX * s)
	local gap = math.floor(JoinRules.GAP_PX * s)
	local block = titleHeight + gap + flake
	local top = math.floor(math.max(0, h * 0.46 - block / 2))
	return {
		titleSize = titleSize,
		titleHeight = titleHeight,
		flake = flake,
		gap = gap,
		top = top,
		flakeY = top + titleHeight + gap + flake / 2,
	}
end

export type Bar = { x: number, y: number, w: number, h: number, rot: number }

-- The snowflake at angle `angle` (degrees) in a `size` px box, as bars centred on (x, y) px from the
-- box's centre, each turned `rot` degrees (GuiObject.Rotation: clockwise, about the bar's centre, so
-- every bar is placed by its own centre and no parent rotation is needed). Three crossing bars make six
-- arms; each arm carries a V of two short branches; a small diamond sits at the core. Index 1-3 are the
-- arms, 4-15 the branches, 16 the core.
function JoinRules.flake(angle: number, size: number): { Bar }
	local bars: { Bar } = {}
	local arm = size * 0.9
	local thick = size * 0.11
	for i = 0, 2 do
		table.insert(bars, { x = 0, y = 0, w = arm, h = thick, rot = angle + i * 60 })
	end
	local along = size * 0.27 -- where the V meets the arm
	local branch = size * 0.2
	local bthick = size * 0.085
	for k = 0, 5 do
		local a = math.rad(angle + k * 60)
		local px, py = along * math.cos(a), along * math.sin(a)
		for _, side in { -45, 45 } do
			local b = angle + k * 60 + side
			local r = math.rad(b)
			table.insert(bars, {
				x = px + branch / 2 * math.cos(r),
				y = py + branch / 2 * math.sin(r),
				w = branch,
				h = bthick,
				rot = b,
			})
		end
	end
	local core = size * 0.2
	table.insert(bars, { x = 0, y = 0, w = core, h = core, rot = angle + 45 })
	return bars
end

-- The Coins pill shows only once a real number is known (the first profile snapshot): before it there
-- is no "0" (owner screenshot 2026-12-06).
function JoinRules.coinsKnown(coins: any): boolean
	return type(coins) == "number" and coins == coins and coins >= 0 and coins < math.huge
end

-- Whether the top-bar strip (the HUD's TopbarSafeInsets ScreenGui, `stripH` px tall) is Roblox's real
-- top bar. Until Roblox's top bar has measured itself, that ScreenGui spans the whole screen: the
-- owner's screenshot (2026-12-06) shows Home, Settings and Daily at y = (h - 48) / 2 of a ~1100 px
-- window, over the rail's second button. The real strip sits above the HUD's safe frame: its bottom
-- edge is at or above the frame's top (`frameOffsetY` = Hud.AbsolutePosition.Y - HudTop.AbsolutePosition.Y),
-- and it is never half as tall as the frame (`frameH`), which still admits a strip over a frame whose
-- top inset Roblox has dropped. Either holds for a real strip; neither for the full-screen one.
function JoinRules.stripReal(stripH: number, frameOffsetY: number, frameH: number): boolean
	if not (stripH >= 2) or not (frameH >= 2) then
		return false
	end
	return stripH <= frameOffsetY + 2 or stripH <= 0.5 * frameH
end

-- Whether the top-bar strip is laid out and shown: once real, or, so Home and Settings (spec rev 168: no
-- Daily) never stay hidden for good if Roblox's top bar never reports a real size, after TIMEOUT
-- seconds of waiting (the cover has lifted by then).
function JoinRules.stripShown(real: boolean, waited: number): boolean
	return real or waited >= JoinRules.TIMEOUT
end

-- The HUD counts as laid out once its frame is real and has not changed size for SETTLE seconds.
function JoinRules.hudSettled(real: boolean, sinceResize: number): boolean
	return real and sinceResize >= JoinRules.SETTLE
end

return JoinRules
