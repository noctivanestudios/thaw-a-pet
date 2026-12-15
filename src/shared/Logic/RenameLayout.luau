--!strict
-- The Pets panel's rename step (GAME_SPEC rev 50): a title, the name box, Cancel and Save, and a hint
-- line (the character count or why a name is refused), covering the panel body like the confirm step.
-- Pure: given the body's logical size and, while a phone's on-screen keyboard is up, the keyboard's top
-- edge in body px, returns every rect, so tests/Rename.spec pins it on the HUD device frames.
--
-- * One 12 px gap and 48 px controls (HudLayout gap rule, touch floor).
-- * Row form where the box keeps BOX_MIN beside two buttons of at least BUTTON_MIN: [box][Cancel][Save]
--   on one line (landscape phones, tablets, desktops). Else the stack: the box across the body and the
--   two buttons side by side under it (portrait phones).
-- * Without a keyboard the block is centred in the body. With one (roblox-ui-layout §6: keep a TextBox
--   in the upper part; the keyboard covers about half a landscape phone) it is centred in the part of
--   the body above the keyboard; the hint, then the title, are dropped while the block does not fit
--   there, and the box comes first, at the top, when even that is too short (`covered` says the box
--   still reaches under the keyboard).

local HudLayout = require(script.Parent.HudLayout)

local RenameLayout = {}

export type Rect = HudLayout.Rect

export type Step = {
	form: "row" | "stack",
	title: Rect?, -- nil: dropped for the keyboard
	box: Rect,
	cancel: Rect,
	save: Rect,
	hint: Rect?, -- nil: dropped for the keyboard
	covered: boolean, -- the box reaches below the keyboard's top (no room left above it)
}

RenameLayout.GAP = HudLayout.gapFor(48) -- 12
RenameLayout.BUTTON = 48
RenameLayout.BOX_MIN = 200 -- the box in a row: 20 wide characters at 18 px with its padding
RenameLayout.BUTTON_W = 140 -- Cancel / Save at their preferred width (the confirm step's) ...
RenameLayout.BUTTON_MIN = 96 -- ... and the narrowest
RenameLayout.TITLE_H = 32 -- the title at 24 px
RenameLayout.HINT_H = 24 -- one line at 18 px

local G, B = RenameLayout.GAP, RenameLayout.BUTTON

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = math.max(0, w), h = math.max(0, h) }
end

-- The step over a body of w x h logical px; `keyTop`: the on-screen keyboard's top edge in body px
-- (nil while there is no keyboard; 0 or less when it covers the whole body).
function RenameLayout.step(w: number, h: number, keyTop: number?): Step
	w, h = math.max(w, 0), math.max(h, 0)
	local iw = math.max(0, w - 2 * G)
	local row = iw >= RenameLayout.BOX_MIN + 2 * RenameLayout.BUTTON_MIN + 2 * G
	local bw: number
	local controlsH: number
	if row then
		bw = math.clamp((iw - RenameLayout.BOX_MIN - 2 * G) / 2, RenameLayout.BUTTON_MIN, RenameLayout.BUTTON_W)
		controlsH = B
	else
		bw = math.min(RenameLayout.BUTTON_W, (iw - G) / 2)
		controlsH = 2 * B + G
	end
	local area = if keyTop == nil then h else math.clamp(keyTop, 0, h)
	local withTitle, withHint = true, true
	local function total(): number
		return (if withTitle then RenameLayout.TITLE_H + G else 0)
			+ controlsH
			+ (if withHint then G + RenameLayout.HINT_H else 0)
	end
	if keyTop ~= nil and total() > area then
		withHint = false
	end
	if keyTop ~= nil and total() > area then
		withTitle = false
	end
	local y = math.max(0, (area - total()) / 2)
	local title: Rect? = nil
	if withTitle then
		title = rect(G, y, iw, RenameLayout.TITLE_H)
		y += RenameLayout.TITLE_H + G
	end
	local box, cancel, save
	if row then
		local boxW = iw - 2 * (bw + G)
		box = rect(G, y, boxW, B)
		cancel = rect(G + boxW + G, y, bw, B)
		save = rect(G + boxW + G + bw + G, y, bw, B)
		y += B
	else
		box = rect(G, y, iw, B)
		local left = G + (iw - (2 * bw + G)) / 2
		cancel = rect(left, y + B + G, bw, B)
		save = rect(left + bw + G, y + B + G, bw, B)
		y += 2 * B + G
	end
	local hint: Rect? = nil
	if withHint then
		hint = rect(G, y + G, iw, RenameLayout.HINT_H)
	end
	return {
		form = if row then "row" else "stack",
		title = title,
		box = box,
		cancel = cancel,
		save = save,
		hint = hint,
		covered = keyTop ~= nil and box.y + box.h > area,
	}
end

return RenameLayout
