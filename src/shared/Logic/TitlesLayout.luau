--!strict
-- Collection -> Titles layout (TTL-01, GAME_SPEC §8 Collection "Titles tab", R23). Pure: given the
-- panel body's logical size (px under the HUD UIScale) and a text measure, returns every rect, so
-- tests/Titles.spec pins it on the HUD device frames (phone 667 x 375 and the 320 px safe width up to
-- HD 1080 and the console), as CollectionLayout does for the Pets tab.
--
-- * Tabs: "Pets" and "Titles" take the card title's place in the panel card's header (HudController
--   card: body inset 16, Close 48 px at 8 px from the top right): 48 px tall, equal widths, one 12 px
--   gap between them and at least one gap before Close.
-- * Titles tab: the count line ("12 / 40 titles earned"), then a grid of equal cards, one 12 px gap
--   apart. A card: the name (earned) or "Not earned yet", the how-to line under it, and a bottom row
--   with the state ("Earned", "Wearing" or "12 / 25") and, on earned cards, Wear / Take off (48 px).
--   Every card is as tall as the tallest name and how-to line of the catalogue at its width
--   (measured), so the grid is regular and no text is cut; a card is never taller than the body.

local HudLayout = require(script.Parent.HudLayout)
local UiSizes = require(script.Parent.UiSizes)
local Format = require(script.Parent.Parent.Format)
local Titles = require(script.Parent.Parent.Config.Titles)
local UiText = require(script.Parent.Parent.Config.UiText)

local TitlesLayout = {}

export type Rect = HudLayout.Rect

-- measure(text, width, size, display) -> the (width, height) of `text` wrapped at `width` at `size`
-- px: the display font (names, tabs) or the bold body font (how-to and state lines). The client
-- passes TextService:GetTextSize; tests pass a conservative estimate.
export type Measure = (text: string, width: number, size: number, display: boolean) -> (number, number)

export type Grid = {
	count: Rect, -- the count line, in body px
	gridTop: number,
	cols: number,
	cardW: number,
	cardH: number,
	gridW: number,
	-- inside a card (card px)
	name: Rect,
	how: Rect,
	status: Rect, -- earned: the state beside the action button
	statusWide: Rect, -- unearned: the progress across the row
	action: Rect,
}

TitlesLayout.GAP = HudLayout.gapFor(48) -- 12
TitlesLayout.BUTTON = 48 -- touch floor
TitlesLayout.PAD = 12 -- inside a card
TitlesLayout.CARD_MIN = 240 -- a card at least this wide (two columns from a 504 px body)
TitlesLayout.CARD_MAX = 360
TitlesLayout.COUNT_H = 24
TitlesLayout.SCROLLBAR = 6
TitlesLayout.NAME_TEXT = 20 -- the title name (display font)
TitlesLayout.TEXT = 18 -- how-to and state lines (the phone floor, Theme.size.textMin)
TitlesLayout.LINE_PAD = 4 -- a text block is its measured height plus this
TitlesLayout.LINE_GAP = 4 -- between the name and the how-to line
TitlesLayout.ROW_GAP = 8 -- between the how-to line and the bottom row
TitlesLayout.ACTION_W = 104 -- "Take off" at 18 px with padding
TitlesLayout.WRAP_SLACK = 4 -- measure this much narrower than drawn (UIScale rounding)
-- the panel card's header (HudController, Logic/UiSizes): body inset, Close size and inset
TitlesLayout.CARD_INSET = UiSizes.PAD
TitlesLayout.CLOSE = UiSizes.CLOSE
TitlesLayout.CLOSE_INSET = UiSizes.CLOSE_INSET
TitlesLayout.TAB_W = 128
TitlesLayout.TAB_TEXT = 22
TitlesLayout.TAB_PAD = 8 -- each side of a tab's text

local G = TitlesLayout.GAP
local B = TitlesLayout.BUTTON

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The tab buttons in a panel card `cardW` wide, relative to the card: `n` equal tabs from the body's
-- left edge, ending at least one gap before Close.
function TitlesLayout.tabs(cardW: number, n: number): { Rect }
	local left = TitlesLayout.CARD_INSET
	local right = cardW - TitlesLayout.CLOSE_INSET - TitlesLayout.CLOSE - G
	local w = math.max(0, math.min(TitlesLayout.TAB_W, (right - left - (n - 1) * G) / math.max(1, n)))
	local out = {}
	for i = 1, n do
		out[i] = rect(left + (i - 1) * (w + G), TitlesLayout.CLOSE_INSET, w, B)
	end
	return out
end

-- The texts a card may show (the worst case sets the card height): every name and the hidden label,
-- every how-to line, every state ("Earned", "Wearing", "need / need").
function TitlesLayout.reference(): { names: { string }, hows: { string }, states: { string } }
	local names, hows = { UiText.titles.notEarned }, {}
	local states = { UiText.titles.earned, UiText.titles.wearing }
	for _, t in Titles.list do
		table.insert(names, t.name)
		table.insert(hows, t.how)
		local need = Format.coins(t.rule.count)
		table.insert(states, string.format(UiText.titles.progress, need, need))
	end
	return { names = names, hows = hows, states = states }
end

local cachedRef: { names: { string }, hows: { string }, states: { string } }? = nil

-- The Titles tab for a body of w x h logical px. `wardrobe` (the Style wardrobe's Titles part, TTL-01-AC4
-- rev 111: earned titles only, "each with its name in its rarity colour and Wear / Take off"): no how-to
-- block (G2 judge 2026-12-10, owner rule minimal player text: the how-to line repeated the achievement
-- rows and "Earned" sat on every row of a list of earned titles); `how` is then an empty rect under the
-- name and the bottom row follows the name.
function TitlesLayout.grid(w: number, h: number, measure: Measure, wardrobe: boolean?): Grid
	w, h = math.max(w, 0), math.max(h, 0)
	local ref = cachedRef or TitlesLayout.reference()
	cachedRef = ref
	local avail = math.max(0, w - G) -- the right gap holds the scroll bar
	local cols = math.max(1, math.floor((avail + G) / (TitlesLayout.CARD_MIN + G)))
	local cardW = math.min(TitlesLayout.CARD_MAX, math.floor((avail - (cols - 1) * G) / cols))
	local P = TitlesLayout.PAD
	local inner = math.max(0, cardW - 2 * P)
	local wrapAt = math.max(1, inner - TitlesLayout.WRAP_SLACK)
	local nameH = 0
	for _, s in ref.names do
		local _, th = measure(s, wrapAt, TitlesLayout.NAME_TEXT, true)
		nameH = math.max(nameH, th)
	end
	local howH = 0
	if not wardrobe then
		for _, s in ref.hows do
			local _, th = measure(s, wrapAt, TitlesLayout.TEXT, false)
			howH = math.max(howH, th)
		end
		howH += TitlesLayout.LINE_PAD
	end
	nameH += TitlesLayout.LINE_PAD
	local nameY = P
	local howY = nameY + nameH + (if wardrobe then 0 else TitlesLayout.LINE_GAP)
	local rowY = howY + howH + TitlesLayout.ROW_GAP
	local cardH = rowY + B + P
	local gridTop = TitlesLayout.COUNT_H + G
	return {
		count = rect(0, 0, cols * cardW + (cols - 1) * G, TitlesLayout.COUNT_H),
		gridTop = gridTop,
		cols = cols,
		cardW = cardW,
		cardH = cardH,
		gridW = cols * cardW + (cols - 1) * G,
		name = rect(P, nameY, inner, nameH),
		how = rect(P, howY, inner, howH),
		status = rect(P, rowY, math.max(0, inner - TitlesLayout.ACTION_W - G), B),
		statusWide = rect(P, rowY, inner, B),
		action = rect(cardW - P - TitlesLayout.ACTION_W, rowY, TitlesLayout.ACTION_W, B),
	}
end

-- Card `i` (1-based) in body px.
function TitlesLayout.card(g: Grid, i: number): Rect
	local col, row = (i - 1) % g.cols, (i - 1) // g.cols
	return rect(col * (g.cardW + G), g.gridTop + row * (g.cardH + G), g.cardW, g.cardH)
end

-- The scrolling content height for `n` cards.
function TitlesLayout.height(g: Grid, n: number): number
	local rows = math.ceil(math.max(n, 0) / g.cols)
	return g.gridTop + rows * g.cardH + math.max(0, rows - 1) * G
end

return TitlesLayout
