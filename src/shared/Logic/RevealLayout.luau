--!strict
-- Reveal card layout (ICE-04 card, QLT-02 Spark line; spec rev 45, owner: "this UI looks quite small,
-- it needs to be bigger"). Pure: given the HUD's logical safe frame (screen px divided by the HUD
-- UIScale, Logic/HudLayout), whether it is phone-sized (HudLayout `compact`) and whether the pet has
-- a Spark grade, returns the card size and every part's rect in logical px, relative to the card.
--
-- * Tall frames (desktop, tablet, portrait phone): one column, the turning model on top, then name,
--   rarity, the Spark plate, Coins. About 1.6x the old 260 px card.
-- * Landscape phones: two columns, the model on the left and the text on the right, so the model is
--   not squeezed by the short frame (Galaxy A06: 280 logical px tall).
-- Text never goes under 18 px on phones (§8); gaps follow the 12 px rule. tests/Reveal.spec checks it
-- on the HUD device frames.
--
-- Spec rev 53 (UI size pass): the window tokens come from Logic/UiSizes: the `popup` tier's width,
-- 16 px padding (was 14), the shared title size for the pet name (32 / 28, was 34 / 28) and the body
-- size for the rarity, Spark and Coins lines (24 / 20, unchanged).

local HudLayout = require(script.Parent.HudLayout)
local UiSizes = require(script.Parent.UiSizes)

local RevealLayout = {}

export type Rect = HudLayout.Rect

export type Card = {
	w: number,
	h: number,
	pad: number,
	gap: number,
	columns: number, -- 1: model above the text; 2: model left, text right
	model: Rect,
	name: Rect,
	nameSize: number,
	rarity: Rect,
	raritySize: number,
	spark: Rect?, -- the plate's row (the plate is centred in it); nil without a grade
	sparkHeight: number,
	sparkTextSize: number,
	coins: Rect,
	coinsSize: number,
	badgeHeight: number, -- New! / Best yet! corner pills
	badgeTextSize: number,
	badgeInset: number,
}

RevealLayout.MARGIN = UiSizes.MARGIN -- from the safe frame's sides
RevealLayout.EDGE = UiSizes.EDGE -- from the safe frame's top and bottom
RevealLayout.PAD = UiSizes.PAD
RevealLayout.GAP = UiSizes.GAP
RevealLayout.CORNER = UiSizes.CORNER -- the card's (and its flash's) corner radius: 16 (was 18)
RevealLayout.MAX_W = UiSizes.TIERS.popup.max -- one column: 420 (the old card was 260)
RevealLayout.MAX_MODEL = 250
RevealLayout.MIN_MODEL = 120
RevealLayout.MIN_MODEL_SCREEN = 130 -- screen px: never a smaller model than the card before rev 45
RevealLayout.MODEL_INSET = 40 -- one column: the model keeps clear of the corner badges
RevealLayout.TEXT_W = 300 -- two columns: the text column
RevealLayout.MAX_H2 = 260 -- two columns: the card's height cap

-- Text sizes in logical px: the pet name at the window title size, the lines at the body size
-- (UiSizes.TEXT). Phones keep every line at 18 px or more (§8).
local function sizes(compact: boolean): { [string]: number }
	local T = UiSizes.text(compact)
	return {
		name = T.title,
		rarity = T.body,
		spark = T.body,
		sparkH = if compact then 32 else 38,
		coins = T.body,
		badge = if compact then 18 else 22,
		badgeH = if compact then 30 else 34,
	}
end
RevealLayout.SIZES = {
	regular = sizes(false),
	compact = sizes(true),
}

local LINE = 6 -- a text line's height is its size plus this

-- Heights of the text block's rows, top to bottom: name, rarity, (Spark,) Coins.
local function textBlock(s: any, graded: boolean): (number, { number })
	local rows = { s.name + LINE, s.rarity + LINE }
	if graded then
		table.insert(rows, s.sparkH)
	end
	table.insert(rows, s.coins + LINE)
	-- 4 px under the name, 10 px between the other rows
	local h = 0
	for i, r in rows do
		h += r + (if i == 1 then 0 elseif i == 2 then 4 else 10)
	end
	return h, rows
end

-- Places the rows in a column at (x, y) of width w.
local function placeRows(card: any, s: any, graded: boolean, x: number, y: number, w: number)
	local _, rows = textBlock(s, graded)
	local at = y
	local i = 0
	local function nextRow(): Rect
		i += 1
		at += if i == 1 then 0 elseif i == 2 then 4 else 10
		local r = { x = x, y = at, w = w, h = rows[i] }
		at += rows[i]
		return r
	end
	card.name = nextRow()
	card.rarity = nextRow()
	card.spark = if graded then nextRow() else nil
	card.coins = nextRow()
end

local function layoutCard(frameW: number, frameH: number, compact: boolean, graded: boolean, landscape: boolean): Card
	local s = if compact then RevealLayout.SIZES.compact else RevealLayout.SIZES.regular
	local pad, gap = RevealLayout.PAD, RevealLayout.GAP
	local maxW = frameW - 2 * RevealLayout.MARGIN
	local maxH = frameH - 2 * RevealLayout.EDGE
	local block = textBlock(s, graded)
	local card: any = {
		pad = pad,
		gap = gap,
		nameSize = s.name,
		raritySize = s.rarity,
		sparkHeight = s.sparkH,
		sparkTextSize = s.spark,
		coinsSize = s.coins,
		badgeHeight = s.badgeH,
		badgeTextSize = s.badge,
		badgeInset = 10,
	}
	if compact and landscape then
		-- landscape phone: model left, text right, the text block centred in the card's height
		local h = math.min(maxH, RevealLayout.MAX_H2)
		local side = h - 2 * pad
		local textW = math.min(RevealLayout.TEXT_W, maxW - 2 * pad - gap - side)
		card.columns = 2
		card.w = 2 * pad + side + gap + textW
		card.h = h
		card.model = { x = pad, y = pad, w = side, h = side }
		-- centred, but never up beside the New! badge (a short card under the top band, audit B7)
		local top = math.max(math.floor((h - block) / 2), card.badgeInset + s.badgeH + 4)
		placeRows(card, s, graded, pad + side + gap, top, textW)
	else
		local w = UiSizes.width("popup", frameW, compact)
		local model = math.clamp(maxH - 2 * pad - gap - block, RevealLayout.MIN_MODEL, RevealLayout.MAX_MODEL)
		card.columns = 1
		card.w = w
		card.h = 2 * pad + model + gap + block
		local inset = RevealLayout.MODEL_INSET
		card.model = { x = inset, y = pad, w = w - 2 * inset, h = model }
		placeRows(card, s, graded, pad, pad + model + gap, w - 2 * pad)
	end
	return card :: Card
end

function RevealLayout.card(frameW: number, frameH: number, compact: boolean, graded: boolean): Card
	return layoutCard(frameW, frameH, compact, graded, frameW > frameH)
end

-- Great Ice uses the existing rarity row. Local coordinates keep the three
-- pieces together through the reveal stamp in either card orientation.
function RevealLayout.radiant(card: Card): (Rect, Rect, Rect)
	local r = card.rarity
	local size = card.raritySize
	local gap = 8
	local left = math.floor((r.w - size - 2 * gap) * 0.58)
	local right = left + size + 2 * gap
	return { x = 0, y = 0, w = left, h = r.h }, { x = left + gap, y = math.floor((r.h - size) / 2), w = size, h = size }, {
		x = right,
		y = 0,
		w = r.w - right,
		h = r.h,
	}
end

-- Whether a card keeps its own rules in `avail` px of height: it fits, the model keeps MIN_MODEL (and
-- MIN_MODEL_SCREEN on screen at `scale`) and every row stays inside the padding.
local function keeps(L: Card, avail: number, scale: number): boolean
	local model = math.min(L.model.w, L.model.h)
	if L.h > avail + 1e-6 or model < RevealLayout.MIN_MODEL - 1e-6 then
		return false
	end
	if model * scale < RevealLayout.MIN_MODEL_SCREEN - 1 then
		return false
	end
	local rows: { Rect } = { L.name, L.rarity, L.coins }
	if L.spark then
		table.insert(rows, L.spark)
	end
	for _, r in rows do
		if r.y + r.h > L.h - L.pad + 1e-6 then
			return false
		end
	end
	return true
end

-- The card under one band: the full card where it has a clear spot, else laid out for the frame under
-- the band. nil when the card cannot keep its rules there.
local function under(hud: HudLayout.Layout, graded: boolean, bandBottom: number?): (Card?, Rect?, boolean)
	local L = RevealLayout.card(hud.w, hud.h, hud.compact, graded)
	local r, clear = HudLayout.popupRect(hud, L.w, L.h, bandBottom)
	if clear then
		return L, r, true
	end
	local band = HudLayout.topBand(hud, bandBottom)
	local top = band.y + band.h + UiSizes.GAP
	local avail = hud.h - RevealLayout.EDGE - top
	-- The band reduces the height budget, but the phone has not rotated. Switching a narrow
	-- portrait frame to two columns here can leave only 24 px for the entire text column.
	local fit = layoutCard(hud.w, avail + 2 * RevealLayout.EDGE, hud.compact, graded, hud.w > hud.h)
	if not keeps(fit, avail, hud.scale) then
		return nil, nil, false
	end
	local r2, clear2 = HudLayout.popupRect(hud, fit.w, fit.h, bandBottom)
	if clear2 then
		return fit, r2, true
	end
	-- no spot clears the rail too (a 320 px portrait frame): under the band, as close to centred
	local y = math.clamp(r2.y, top, math.max(top, hud.h - RevealLayout.EDGE - fit.h))
	return fit, { x = r2.x, y = y, w = fit.w, h = fit.h }, false
end

-- The card laid out and placed on the HUD's logical frame (Codex audit B7: the placement ignored the
-- top band, so on phones the card covered the Coins pill). HudLayout.popupRect keeps one 12 px gap
-- from the top band (`bandBottom`: HudLayout.topBand; the boost row's bottom while it shows), the
-- rail and the touch keep boxes. Where the full card has no such spot (landscape phones: a 260 px
-- card on a 280-323 px frame) it is laid out for the frame under the band, so it never covers the
-- Coins pill. If it still cannot fit, the caller hides the boost row. The card keeps clear
-- of the Coins pill and, on portrait phones, the top-strip controls and status chips.
-- Returns the card, its rect in the frame, whether the spot also clears the rail and the touch
-- controls (false: the caller hides them while the card shows) and whether the card reaches the boost
-- row's band (true: the caller hides the boost row while the card shows).
function RevealLayout.place(hud: HudLayout.Layout, graded: boolean, bandBottom: number?): (Card, Rect, boolean, boolean)
	-- On small portrait phones Settings moves above the rail in a separate ScreenGui.
	-- It remains interactive when the reveal hides the rail.
	local fixed = hud.coinsTop + hud.coinsHeight
	for _, button in hud.lead do
		fixed = math.max(fixed, button.y + button.h)
	end
	local L, r, clear = under(hud, graded, math.max(fixed, bandBottom or 0))
	if not (L and r) then
		-- Hiding a tall boost stack frees room for the status chips below the coins.
		if hud.portrait then
			local status = HudLayout.STATUS_CHIPS * (HudLayout.PORTRAIT_CHIP + UiSizes.GAP) / hud.scale
			fixed = math.max(fixed, hud.coinsTop + hud.coinsHeight + status)
		end
		L, r, clear = under(hud, graded, fixed)
	end
	if not (L and r) then
		-- nothing keeps the rules (no such frame among the HUD devices): the full card under the Coins
		local full = RevealLayout.card(hud.w, hud.h, hud.compact, graded)
		local top = hud.coinsTop + hud.coinsHeight + UiSizes.GAP
		local x = (hud.w - full.w) / 2
		L, r, clear = full, { x = x, y = top, w = full.w, h = full.h }, false
	end
	assert(L and r, "RevealLayout.place: no card")
	local boostBottom = math.max(hud.chipsTop + hud.chipHeight, bandBottom or 0)
	return L, r, clear, r.y < boostBottom + UiSizes.GAP - 1e-6
end

return RevealLayout
