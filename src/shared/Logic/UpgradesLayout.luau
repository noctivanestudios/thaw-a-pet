--!strict
-- The Upgrades panel's rows (GAME_SPEC §8 Upgrades screen; UPG-01, FOL-02-AC3) in logical px under the
-- HUD UIScale. One card per track in the panel's scrolling body: a 64 px level badge (the heater's
-- model on its row), a text column (title, "before -> after", what it does) and a 132 x 56 buy button
-- with the shortfall under it. Where the text column would be narrower than MIN_TEXT (the portrait
-- frames: 12 px on a 320 px phone) the button moves under the text, right-aligned, and the title may
-- wrap. Controllers/UpgradesController draws it; tests/Upgrades.spec checks every row on the HUD
-- device frames with UiSizes.estimate.

local UiSizes = require(script.Parent.UiSizes)

local UpgradesLayout = {}

UpgradesLayout.GAP = UiSizes.GAP -- between cards, between a card's columns and above a stacked button
UpgradesLayout.PAD = 10 -- a card's inner padding
UpgradesLayout.BADGE = 64
UpgradesLayout.BUTTON_W = 132
UpgradesLayout.BUTTON_H = 56
UpgradesLayout.NEED_GAP = 4 -- between the button and the shortfall under it
UpgradesLayout.NEED_H = 22
UpgradesLayout.LINE_GAP = 2 -- between the text column's lines
UpgradesLayout.MIN_TEXT = 160 -- a narrower text column puts the button under the text
-- text sizes (never under the 18 px phone floor, §8)
UpgradesLayout.TEXT = { title = 22, line = 20, note = 18, price = 20, need = 18, level = 20 }

-- Card LayoutOrder: track i (UpgradeLogic.KINDS order) at i x ORDER_STEP (spaced, no ties). The panel
-- holds only the Coin upgrade cards: no shop offer goes here (owner, 2026-12-04).
UpgradesLayout.ORDER_STEP = 10

function UpgradesLayout.cardOrder(i: number): number
	return i * UpgradesLayout.ORDER_STEP
end

export type Rect = UiSizes.Rect

export type Row = {
	stacked: boolean,
	width: number, -- the card
	height: number, -- the card, padding included
	badge: Rect, -- these rects are inside the card's padding
	title: Rect,
	line: Rect,
	note: Rect,
	button: Rect,
	need: Rect?,
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- A card's width in a panel body `bodyWidth` wide (the card is the body's width minus GAP, which keeps
-- it clear of the 6 px scroll bar).
function UpgradesLayout.cardWidth(bodyWidth: number): number
	return bodyWidth - UpgradesLayout.GAP
end

local function inner(cardWidth: number): number
	return cardWidth - 2 * UpgradesLayout.PAD
end

-- The text column beside the badge and the button (side by side).
local function sideText(cardWidth: number): number
	local L = UpgradesLayout
	return inner(cardWidth) - L.BADGE - L.GAP - L.BUTTON_W - L.GAP
end

-- Whether a card `cardWidth` wide puts its button under the text.
function UpgradesLayout.stacked(cardWidth: number): boolean
	return sideText(cardWidth) < UpgradesLayout.MIN_TEXT
end

-- The text column's width (beside the badge; beside the button too unless stacked).
function UpgradesLayout.textWidth(cardWidth: number): number
	local L = UpgradesLayout
	if UpgradesLayout.stacked(cardWidth) then
		return inner(cardWidth) - L.BADGE - L.GAP
	end
	return sideText(cardWidth)
end

-- One row: `texts` are the card's title, line, note and the shortfall (nil when hidden); `measure` gives
-- a text's wrapped height (TextService on the client, UiSizes.estimate offline). A side-by-side title is
-- one truncated line; a stacked title wraps.
function UpgradesLayout.row(
	cardWidth: number,
	texts: { title: string, line: string, note: string, need: string? },
	measure: UiSizes.Measure
): Row
	local L = UpgradesLayout
	local S = L.TEXT
	local stacked = UpgradesLayout.stacked(cardWidth)
	local w = UpgradesLayout.textWidth(cardWidth)
	local x = L.BADGE + L.GAP
	local titleH = if stacked then measure(texts.title, S.title, w, true) else S.title
	local lineH = measure(texts.line, S.line, w, false)
	local noteH = measure(texts.note, S.note, w, false)
	local title = rect(x, 0, w, titleH)
	local line = rect(x, title.y + titleH + L.LINE_GAP, w, lineH)
	local note = rect(x, line.y + lineH + L.LINE_GAP, w, noteH)
	local textBottom = note.y + noteH
	local bx = inner(cardWidth) - L.BUTTON_W
	local by = if stacked then math.max(L.BADGE, textBottom) + L.GAP else 0
	local button = rect(bx, by, L.BUTTON_W, L.BUTTON_H)
	local need = if texts.need then rect(bx, by + L.BUTTON_H + L.NEED_GAP, L.BUTTON_W, L.NEED_H) else nil
	local bottom = math.max(L.BADGE, textBottom, button.y + button.h, if need then need.y + need.h else 0)
	return {
		stacked = stacked,
		width = cardWidth,
		height = bottom + 2 * L.PAD,
		badge = rect(0, 0, L.BADGE, L.BADGE),
		title = title,
		line = line,
		note = note,
		button = button,
		need = need,
	}
end

return UpgradesLayout
