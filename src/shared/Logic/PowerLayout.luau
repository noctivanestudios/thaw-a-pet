--!strict
-- The Thaw focus tool cluster (GAME_SPEC §8 Overheat and power, R43; OVH-02-AC5; replaces
-- Logic/OverdriveLayout). Pure placement in the HUD's logical safe frame (HudLayout.compute). Spec rev
-- 128 removed the Thaw Charge button and its confirm card (no offer sells a pet outcome):
--
-- * The cluster: the overheat bar (BAR_H, as wide as the mode control) on top and the mode control under
--   it, GAP apart; one BUTTON per open mode, GAP apart. Spec rev 157: laid out only on ice that can
--   overheat (PowerController passes PowerLogic.controlModes: 0, no cluster, in zone 1, on Core Ice and
--   on brittle and shatter blocks; rev 121-156 kept the slot there with the bar hidden). The focus
--   camera's keep (`keep`) is the same on every block, so the framing never moves with the ice.
-- * Spec rev 121 (owner 2026-12-05 night: "the power choice must be at the bottom centre of the screen,
--   bigger icons, without the 1 and 2"): the cluster is centred on the frame at its bottom margin, or
--   directly above the touch keep boxes where they leave no room there; the buttons are 56 px (48 px
--   before). On phones the bottom toast line stacks up from over it instead (`toastFloor`,
--   HudController.setToastFloor). The touch jump button stays shown. Only where neither centred spot is
--   clear (portrait phones: EXIT and both keep boxes fill the bottom centre) the cluster keeps the rev
--   106 bottom-right corner with its 48 px buttons (CORNER_BUTTON), taking the jump button's corner (the
--   jump button is hidden in focus then, `jumpHidden`).
-- * Everything keeps at least GAP from EXIT, the touch keep boxes in use, the chat window, the player
--   list, the top band with the boost chips, a bottom toast line (lifted over a centred cluster) and each
--   other (tests/Power.spec).
-- * `keep`: how far from the frame's right and bottom edges the cluster reaches, so the focus camera
--   (Logic/FocusFrame.margin `right` or `bottom`) keeps the trace face and the character out of it.
-- * Corner glyphs (24 px, 18 px text) sit inside the buttons, never in the gaps: L1 / R1 on the first and
--   last button while the gamepad was the last input. Rev 121: no `1` `2` `3` glyphs for the keyboard
--   (the keys still work).

local UiSizes = require(script.Parent.UiSizes)
local HudLayout = require(script.Parent.HudLayout)

local PowerLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }

PowerLayout.BUTTON = 56 -- a mode button (spec rev 121: 48 px before; at least UiSizes.BUTTON)
PowerLayout.CORNER_BUTTON = UiSizes.BUTTON -- the rev 106 corner fallback keeps its 48 px buttons
PowerLayout.GAP = UiSizes.GAP -- 12 px between controls
PowerLayout.BAR_H = 16 -- the overheat bar
PowerLayout.TOAST_LINE = 40 -- a one-line HUD toast (text 20 + badge padding + 2 x 6)
PowerLayout.GLYPH = 24 -- a corner glyph box (text GLYPH_TEXT)
PowerLayout.GLYPH_WIDE = 30 -- the L1 / R1 glyph box
PowerLayout.GLYPH_TEXT = 18
PowerLayout.GLYPH_INSET = 2 -- from the button's edges

export type Opts = {
	modes: number, -- open modes (the control shows from 2)
}

export type Placed = {
	cluster: Rect?, -- the bar and the mode control together
	bar: Rect?,
	modes: { Rect }, -- one per open mode, lowest first
	jumpHidden: boolean, -- the cluster takes the jump corner (touch; only the corner fallback)
	centred: boolean?, -- spec rev 121: the cluster sits centred at the bottom (not the corner fallback)
}

-- The mode control's width for `n` buttons of `size` px (default BUTTON).
function PowerLayout.width(n: number, size: number?): number
	return n * (size or PowerLayout.BUTTON) + math.max(0, n - 1) * PowerLayout.GAP
end

-- The cluster's height: the bar, a gap and the buttons (`size` px, default BUTTON).
function PowerLayout.height(size: number?): number
	return PowerLayout.BAR_H + PowerLayout.GAP + (size or PowerLayout.BUTTON)
end

-- What the focus controls keep GAP from on this frame: EXIT, the touch keep boxes (not the jump box
-- while `jumpHidden`), the chat window, the player list, the top band down to `bandBottom` (default:
-- under the boost chips row) and, unless `noToast` (a window that holds the toasts while open,
-- HudController.holdToasts), a one-line bottom toast on phone-sized frames.
function PowerLayout.avoid(
	layout: HudLayout.Layout,
	bandBottom: number?,
	noToast: boolean?,
	jumpHidden: boolean?
): { Rect }
	local out: { Rect } = {
		layout.exit,
		HudLayout.topBand(layout, bandBottom or (layout.chipsTop + layout.chipHeight)),
	}
	local r = layout.reserved
	local boxes: { Rect? } = { r.thumbstick, if jumpHidden then nil else r.jump, r.chat, r.playerList }
	for i = 1, 4 do
		local box = boxes[i]
		if box then
			table.insert(out, box)
		end
	end
	if layout.toastBottom and not noToast then
		table.insert(out, HudLayout.toastRect(layout, layout.toastMaxWidth, PowerLayout.TOAST_LINE))
	end
	return out
end

local function rects(p: Placed): { Rect }
	local out: { Rect } = {}
	if p.bar then
		table.insert(out, p.bar)
	end
	for _, b in p.modes do
		table.insert(out, b)
	end
	return out
end

local function clear(layout: HudLayout.Layout, p: Placed, avoid: { Rect }): boolean
	for _, b in rects(p) do
		if b.x < layout.margin - 1e-6 or b.y < UiSizes.EDGE - 1e-6 then
			return false
		end
		if b.x + b.w > layout.w - layout.margin + 1e-6 or b.y + b.h > layout.h - UiSizes.EDGE + 1e-6 then
			return false
		end
		for _, a in avoid do
			if HudLayout.distance(b, a) < PowerLayout.GAP - 1e-6 then
				return false
			end
		end
	end
	return true
end

-- The cluster with its bottom-right corner at (right, bottom).
local function cluster(right: number, bottom: number, n: number): Placed
	local gap, s = PowerLayout.GAP, PowerLayout.CORNER_BUTTON
	local w, h = PowerLayout.width(n, s), PowerLayout.height(s)
	local x0, y0 = right - w, bottom - h
	local out: Placed = { modes = {}, jumpHidden = false }
	out.cluster = { x = x0, y = y0, w = w, h = h }
	out.bar = { x = x0, y = y0, w = w, h = PowerLayout.BAR_H }
	for i = 1, n do
		table.insert(out.modes, { x = x0 + (i - 1) * (s + gap), y = bottom - s, w = s, h = s })
	end
	return out
end

-- Spec rev 121: the cluster centred on the frame with its bottom edge at `bottom`.
local function centred(layout: HudLayout.Layout, n: number, bottom: number): Placed
	local gap, s = PowerLayout.GAP, PowerLayout.BUTTON
	local w, h = PowerLayout.width(n), PowerLayout.height()
	local x0, y0 = math.floor((layout.w - w) / 2 + 0.5), bottom - h
	local out: Placed = { modes = {}, jumpHidden = false, centred = true }
	out.cluster = { x = x0, y = y0, w = w, h = h }
	out.bar = { x = x0, y = y0, w = w, h = PowerLayout.BAR_H }
	for i = 1, n do
		table.insert(out.modes, { x = x0 + (i - 1) * (s + gap), y = bottom - s, w = s, h = s })
	end
	return out
end

-- Where the phone toasts stack up from while the centred cluster `p` shows (logical y: GAP over the
-- cluster), or nil: no bottom toast line on this frame, or it is clear of the cluster.
function PowerLayout.toastFloor(layout: HudLayout.Layout, p: Placed): number?
	local c = p.cluster
	if not layout.toastBottom or not c or not p.centred then
		return nil
	end
	local line = HudLayout.toastRect(layout, layout.toastMaxWidth, PowerLayout.TOAST_LINE)
	if HudLayout.distance(line, c) >= PowerLayout.GAP - 1e-6 then
		return nil
	end
	return c.y - PowerLayout.GAP
end

-- The bottom toast line lifted over the centred cluster (PowerLayout.toastFloor), or nil.
function PowerLayout.liftedToast(layout: HudLayout.Layout, p: Placed): Rect?
	local floor = PowerLayout.toastFloor(layout, p)
	if not floor then
		return nil
	end
	local h = PowerLayout.TOAST_LINE
	return { x = HudLayout.toastLeft(layout, layout.toastMaxWidth), y = floor - h, w = layout.toastMaxWidth, h = h }
end

-- Spec rev 121: the cluster centred at the bottom, else directly above the touch keep boxes; nil where
-- no such spot is clear.
local function placeCentred(layout: HudLayout.Layout, n: number): Placed?
	local gap = PowerLayout.GAP
	local r = layout.reserved
	local floors: { number } = { layout.h - layout.margin }
	local top = math.huge
	for _, box in { r.thumbstick, r.jump } do
		if box then
			top = math.min(top, box.y)
		end
	end
	if top < math.huge then
		table.insert(floors, top - gap)
	end
	-- the jump button shows: its keep box stays clear; the toasts lift over the cluster (no toast line)
	local avoid = PowerLayout.avoid(layout, nil, true, false)
	for _, bottom in floors do
		local p = centred(layout, n, bottom)
		if clear(layout, p, avoid) then
			return p
		end
	end
	return nil
end

function PowerLayout.place(layout: HudLayout.Layout, opts: Opts): Placed
	local gap = PowerLayout.GAP
	local right = layout.w - layout.margin
	local bottom = layout.h - layout.margin
	local jump = layout.reserved.jump
	local n = if opts.modes >= 2 then math.floor(opts.modes) else 0
	if n == 0 then
		return { modes = {}, jumpHidden = false }
	end
	local line = if layout.toastBottom
		then HudLayout.toastRect(layout, layout.toastMaxWidth, PowerLayout.TOAST_LINE)
		else nil
	local mid = placeCentred(layout, n)
	if mid then
		return mid
	end
	-- the rev 106 corner (portrait phones): the jump corner (touch: the jump button is hidden in focus),
	-- then above a bottom toast line
	local avoid = PowerLayout.avoid(layout, nil, nil, true)
	local spots: { { number } } = { { right, bottom } }
	if line then
		table.insert(spots, { right, line.y - gap })
	end
	local first: Placed? = nil
	for _, s in spots do
		local p = cluster(s[1], s[2], n)
		p.jumpHidden = jump ~= nil
		first = first or p
		if clear(layout, p, avoid) then
			return p
		end
	end
	return first :: Placed
end

-- How far (logical px) from the frame's right and bottom edges the placed controls reach, plus GAP: the
-- focus camera keeps the face and the character left of or above it (Logic/FocusFrame.margin `right`
-- or `bottom`, whichever costs the view less: `bottom` for the centred cluster). 0, 0 without a cluster.
function PowerLayout.keep(layout: HudLayout.Layout, p: Placed): (number, number)
	if not p.cluster then
		return 0, 0
	end
	local left, top = p.cluster.x, p.cluster.y
	return math.max(0, layout.w - left + PowerLayout.GAP), math.max(0, layout.h - top + PowerLayout.GAP)
end

-- Corner glyphs for the last input: "gamepad" -> L1 in the first button's top-left and R1 in the last
-- button's top-right corner; anything else -> none (spec rev 121, owner: "without the 1 and 2, it looks
-- odd": no keyboard numbers; the keys 1 / 2 / 3 still choose the modes). `ids` are the open modes' wire
-- numbers, lowest first.
export type Glyph = { text: string, rect: Rect }

function PowerLayout.glyphs(p: Placed, _ids: { number }, input: string): { Glyph }
	local out: { Glyph } = {}
	local n = #p.modes
	if n < 2 then
		return out
	end
	local g, gw, inset = PowerLayout.GLYPH, PowerLayout.GLYPH_WIDE, PowerLayout.GLYPH_INSET
	if input == "gamepad" then
		local a, z = p.modes[1], p.modes[n]
		table.insert(out, { text = "L1", rect = { x = a.x + inset, y = a.y + inset, w = gw, h = g } })
		table.insert(out, { text = "R1", rect = { x = z.x + z.w - inset - gw, y = z.y + inset, w = gw, h = g } })
	end
	return out
end

return PowerLayout
