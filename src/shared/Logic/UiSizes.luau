--!strict
-- One size system for every player-facing window (GAME_SPEC §8, spec rev 53; owner 2026-12-04: "this
-- little window is quite small. Try to unify the size of windows, fonts and so on across the game").
-- Pure tokens and window layouts in logical px. Every window sits on a ScreenGui with the HUD's safe
-- frame (CoreUISafeInsets) under a root scaled by the HUD UIScale (HudLayout.scaleFor), so one
-- logical px is the same size on screen in every window and on every device.
--
-- The numbers are the ones the approved windows already used, not a new look: the HUD panel card
-- (Pets, Bestiary, Upgrades, Settings: corner 16, a 48 px close 8 px from the corner, the body 16 px
-- in and 64 px down), the Daily card (rev 34-167: title 32 / 26, a 60 / 52 px Claim button) and the
-- reveal card (rev 45: 420 px wide, 24 / 20 px lines). One title size (32 desktop, 28 phone) replaces
-- the 22-34 px spread; secondary lines use the caption size, never under the 18 px phone floor.
-- tests/UiSizes.spec checks every window on the HUD device frames.
--
-- Leaf module: requires nothing (HudLayout requires it for the panel tier).

local UiSizes = {}

export type Rect = { x: number, y: number, w: number, h: number }

UiSizes.MARGIN = 12 -- a window keeps this far from the safe frame's sides
UiSizes.EDGE = 8 -- and from its top and bottom
UiSizes.GAP = 12 -- between buttons and between blocks (§8 gap rule at 48 px)
UiSizes.PAD = 16 -- a window's inner padding (the panel body's inset)
UiSizes.CORNER = 16 -- a window's corner radius
UiSizes.CORNER_SMALL = 12 -- buttons, tiles, toasts (Theme.size.corner)
UiSizes.BUTTON = 48 -- every button is at least this tall (touch floor)
UiSizes.CLOSE = 48 -- the close button (square)
UiSizes.CLOSE_INSET = 8 -- the close button's distance from the window's top and right edges
UiSizes.HEADER = 64 -- the body starts this far down: the title row (8 + 48) and 8 px
UiSizes.LINE_PAD = 4 -- a text line is its measured height plus this
UiSizes.LINE_GAP = 4 -- between two lines of one block
UiSizes.WRAP_SLACK = 4 -- measure this much narrower than drawn (UIScale rounding)

export type Text = {
	title: number, -- a window's title and the reveal card's pet name (display font)
	body: number, -- a window's lead lines (reveal rarity and Coins, the Away amount)
	caption: number, -- secondary lines (the Away cap line)
	button: number, -- text buttons (Kit.textButton)
	hud: number, -- HUD chips, toasts, the FTUE prompt
}

-- Text sizes (logical px). `compact`: HudLayout's phone-sized frame (logical height under 500 or
-- width under 600), where 18 px is the floor (§8); phones run at UIScale 1.
UiSizes.TEXT = {
	regular = { title = 32, body = 24, caption = 20, button = 20, hud = 20 } :: Text,
	compact = { title = 28, body = 20, caption = 18, button = 20, hud = 20 } :: Text,
}

-- A window's main action (the Daily card's Claim until spec rev 168): taller than the floor, with
-- larger text.
UiSizes.PRIMARY = {
	regular = { h = 60, text = 26 },
	compact = { h = 52, text = 22 },
}

export type Tier = {
	min: number, -- logical px
	max: number,
	share: number, -- of the safe frame's width
	compactMax: number?, -- on phone-sized frames: as wide as the frame allows up to this (no share)
}

-- Window tiers. Width = clamp(share x frame width, min, max), never wider than the frame minus the
-- side margins. They reproduce the approved windows exactly (tests/UiSizes.spec).
UiSizes.TIERS = {
	-- a title and a few lines: the Away card, the reveal card (one column)
	popup = { min = 280, max = 420, share = 1 } :: Tier,
	-- a wide card: the huddle card's widest step (the Daily card's tier until spec rev 168)
	wide = { min = 280, max = 720, share = 1 } :: Tier,
	-- the HUD panel card (HudLayout.card): about 0.45 of the frame; phones up to 600
	panel = { min = 520, max = 760, share = 0.45, compactMax = 600 } :: Tier,
} :: { [string]: Tier }

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

function UiSizes.text(compact: boolean): Text
	return if compact then UiSizes.TEXT.compact else UiSizes.TEXT.regular
end

function UiSizes.primary(compact: boolean): { h: number, text: number }
	return if compact then UiSizes.PRIMARY.compact else UiSizes.PRIMARY.regular
end

-- A tier's width on a logical safe frame `frameW` wide.
function UiSizes.width(tier: string, frameW: number, compact: boolean): number
	local t = UiSizes.TIERS[tier]
	assert(t, `unknown window tier {tier}`)
	local fit = math.max(0, frameW - 2 * UiSizes.MARGIN)
	if compact and t.compactMax then
		return math.min(fit, t.compactMax)
	end
	return math.min(fit, math.clamp(frameW * t.share, t.min, t.max))
end

-- The close button's rect in a window `w` wide (top right, CLOSE_INSET from both edges).
function UiSizes.closeRect(w: number): Rect
	return rect(w - UiSizes.CLOSE_INSET - UiSizes.CLOSE, UiSizes.CLOSE_INSET, UiSizes.CLOSE, UiSizes.CLOSE)
end

-- The title row left of the close button: PAD in, one GAP short of the close, as tall as the close
-- (the text is centred on it). `height` > CLOSE when the title wraps.
function UiSizes.titleRect(w: number, height: number?): Rect
	local close = UiSizes.closeRect(w)
	return rect(
		UiSizes.PAD,
		UiSizes.CLOSE_INSET,
		math.max(0, close.x - UiSizes.GAP - UiSizes.PAD),
		math.max(UiSizes.CLOSE, height or 0)
	)
end

-- measure(text, size, width, display) -> the height of `text` wrapped at `width` at `size` px in the
-- display font (titles) or the body font. The client passes TextService; tests use `estimate`.
export type Measure = (text: string, size: number, width: number, display: boolean) -> number

-- A conservative stand-in for TextService (offline specs): greedy word wrap at 0.6 em a character
-- in the display font and 0.55 em in the body font, lines as tall as the text size. Studio measured
-- 0.38-0.45 em (tests/PetsPanel.spec), so the estimate wraps earlier than the real text.
function UiSizes.estimate(text: string, size: number, width: number, display: boolean): number
	local cw = (if display then 0.6 else 0.55) * size
	local lines = 0
	for _, para in string.split(text, "\n") do
		local x = 0
		lines += 1
		for _, word in string.split(para, " ") do
			local ww = (utf8.len(word) or #word) * cw
			if x > 0 and x + cw + ww > width then
				lines += 1
				x = ww
			else
				x += (if x > 0 then cw else 0) + ww
			end
		end
	end
	return lines * size
end

export type Line = { text: string, role: "body" | "caption" }

export type Message = {
	w: number,
	h: number,
	title: Rect,
	titleSize: number,
	close: Rect,
	lines: { Rect }, -- one per line, in card px
	sizes: { number }, -- each line's text size
	fits: boolean, -- false: the content is taller than the frame allows (the card is capped)
}

-- A message popup (the Away card): a title beside the close button and a column of lines under it,
-- every size from the tokens, the width from `tier`, the height from the measured text.
function UiSizes.message(
	frameW: number,
	frameH: number,
	compact: boolean,
	tier: string,
	title: string,
	lines: { Line },
	measure: Measure?
): Message
	local m: Measure = measure or UiSizes.estimate
	local T = UiSizes.text(compact)
	local w = UiSizes.width(tier, frameW, compact)
	local slack = UiSizes.WRAP_SLACK
	local titleBox = UiSizes.titleRect(w)
	local titleH = m(title, T.title, titleBox.w - slack, true) + UiSizes.LINE_PAD
	titleBox = UiSizes.titleRect(w, titleH)
	local y = math.max(UiSizes.HEADER, titleBox.y + titleBox.h + UiSizes.CLOSE_INSET)
	local bodyW = w - 2 * UiSizes.PAD
	local rects: { Rect } = {}
	local sizes: { number } = {}
	for i, line in lines do
		local size = if line.role == "body" then T.body else T.caption
		if i > 1 then
			y += UiSizes.LINE_GAP
		end
		local h = m(line.text, size, bodyW - slack, false) + UiSizes.LINE_PAD
		rects[i] = rect(UiSizes.PAD, y, bodyW, h)
		sizes[i] = size
		y += h
	end
	local h = y + UiSizes.PAD
	local maxH = math.max(0, frameH - 2 * UiSizes.EDGE)
	return {
		w = w,
		h = math.min(h, maxH),
		title = titleBox,
		titleSize = T.title,
		close = UiSizes.closeRect(w),
		lines = rects,
		sizes = sizes,
		fits = h <= maxH,
	}
end

local function distance(a: Rect, b: Rect): number
	local dx = math.max(0, math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w))
	local dy = math.max(0, math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h))
	return math.sqrt(dx * dx + dy * dy)
end

-- A popup's rect in the logical safe frame: centred, then moved as little as needed (sideways, up and
-- down, or both, inside the frame) to keep one GAP from every rect in `avoid` (the HUD top band, the
-- rail, the touch keep boxes; HudLayout.popupRect). The candidates are the centre and the spots one
-- GAP beside each avoided rect on each axis, combined (audit B7: with the top band avoided, a tablet's
-- spot is right of the rail row and over the jump box at once). The second result is false when no
-- such spot exists (a 320 px portrait frame, whose rail column leaves no room beside the popup): the
-- popup then stays centred and is drawn over the rail, as the reveal card is.
function UiSizes.place(frameW: number, frameH: number, w: number, h: number, avoid: { Rect }): (Rect, boolean)
	local x0 = (frameW - w) / 2
	local y0 = math.max(UiSizes.EDGE, (frameH - h) / 2)
	local function clear(x: number, y: number): boolean
		local inFrame = x >= UiSizes.MARGIN - 1e-6
			and x + w <= frameW - UiSizes.MARGIN + 1e-6
			and y >= UiSizes.EDGE - 1e-6
			and y + h <= frameH - UiSizes.EDGE + 1e-6
		if not inFrame then
			return false
		end
		local r = rect(x, y, w, h)
		for _, a in avoid do
			if distance(r, a) < UiSizes.GAP - 1e-6 then
				return false
			end
		end
		return true
	end
	if clear(x0, y0) then
		return rect(x0, y0, w, h), true
	end
	local best: Rect? = nil
	local bestMove = math.huge
	local function try(x: number, y: number)
		local move = math.abs(x - x0) + math.abs(y - y0)
		if move < bestMove and clear(x, y) then
			best, bestMove = rect(x, y, w, h), move
		end
	end
	local xs, ys = { x0 }, { y0 }
	for _, a in avoid do
		table.insert(xs, a.x + a.w + UiSizes.GAP) -- right of it
		table.insert(xs, a.x - UiSizes.GAP - w) -- left of it
		table.insert(ys, a.y + a.h + UiSizes.GAP) -- under it
		table.insert(ys, a.y - UiSizes.GAP - h) -- over it
	end
	for _, x in xs do
		for _, y in ys do
			try(x, y)
		end
	end
	if best then
		return best, true
	end
	return rect(x0, y0, w, h), false
end

return UiSizes
