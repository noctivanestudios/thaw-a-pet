--!strict
-- Collection -> Style wardrobe layout (STY-01-AC4; GAME_SPEC §8 "Style wardrobe", spec rev 111). Pure:
-- logical px under the HUD UIScale, text measured by the caller (TextService on the client, the
-- estimate in tests/Style.spec, which pins it on the 13 HUD device frames).
--
-- * Tabs Pets | Style | Huddles in the card header (HuddlesLayout.tabNames; Style was Titles).
-- * Inside Style: three 48 px segments, 12 px apart, from the body's top left: Titles | Beams | Decor
--   (`segments`). The part's content starts one gap under them (`TOP`).
-- * Titles: Logic/TitlesLayout's grid in the body height left under the segments (earned titles only,
--   TTL-01-AC4 rev 111).
-- * Beams and Decor (`tiles`): a grid of equal cards, 12 px apart. A card is one button: the 72 px tile
--   (a beam look's two-colour swatch, or the decor item's icon), the name (display font, at most two
--   lines) and the state line under it ("Wearing" / "In your pen"). Every card is as tall as the tile
--   plus its padding; names and states are measured so no text is cut.

local HudLayout = require(script.Parent.HudLayout)
local UiSizes = require(script.Parent.UiSizes)
local Style = require(script.Parent.Parent.Config.Style)
local UiText = require(script.Parent.Parent.Config.UiText)

local StyleLayout = {}

export type Rect = HudLayout.Rect
export type Measure = (text: string, width: number, size: number, display: boolean) -> (number, number)

StyleLayout.GAP = 12
StyleLayout.BUTTON = 48
StyleLayout.SEGMENT_W = 140 -- at most; narrower bodies share the row equally
StyleLayout.SEGMENT_TEXT = 20
StyleLayout.TOP = StyleLayout.BUTTON + StyleLayout.GAP -- the part's content starts here
StyleLayout.TILE = 72
StyleLayout.PAD = 12 -- inside a card
StyleLayout.CARD_MIN = 252 -- leave 144 px for a two-line name beside the swatch
StyleLayout.CARD_MAX = 360
StyleLayout.NAME_TEXT = 20
StyleLayout.TEXT = 18 -- the state line (the phone floor)
StyleLayout.NAME_LINES = 2
StyleLayout.LINE_PAD = UiSizes.LINE_PAD
StyleLayout.LINE_GAP = 2
StyleLayout.WRAP_SLACK = UiSizes.WRAP_SLACK
StyleLayout.PARTS = { "titles", "beams", "decor" }

local G = StyleLayout.GAP

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The three segment buttons in a body `w` wide (body px).
function StyleLayout.segments(w: number): { Rect }
	local avail = math.max(0, w - G) -- the right gap holds the scroll bar
	local sw = math.max(StyleLayout.BUTTON, math.min(StyleLayout.SEGMENT_W, (avail - 2 * G) / 3))
	local out: { Rect } = {}
	for i = 1, 3 do
		out[i] = rect((i - 1) * (sw + G), 0, sw, StyleLayout.BUTTON)
	end
	return out
end

export type Tiles = {
	cols: number,
	cardW: number,
	cardH: number,
	gridW: number,
	-- inside a card (card px)
	tile: Rect,
	name: Rect,
	state: Rect,
}

-- Every text a Beams or Decor card may show (the worst case sets the layout): the names of every look
-- and item and the heater's own look, and the two state lines.
function StyleLayout.reference(): { names: { string }, states: { string } }
	local names = { UiText.style.heater }
	for _, l in Style.looks do
		table.insert(names, l.name)
	end
	for _, item in Style.items do
		table.insert(names, item.name)
	end
	return { names = names, states = { UiText.style.wearing, UiText.style.shown } }
end

-- The Beams / Decor grid for a body w px wide (content from StyleLayout.TOP).
function StyleLayout.tiles(w: number, measure: Measure): Tiles
	local ref = StyleLayout.reference()
	local avail = math.max(0, w - G)
	local cols = math.max(1, math.floor((avail + G) / (StyleLayout.CARD_MIN + G)))
	local cardW = math.min(StyleLayout.CARD_MAX, math.floor((avail - (cols - 1) * G) / cols))
	local P, T = StyleLayout.PAD, StyleLayout.TILE
	local textX = P + T + G
	local textW = math.max(0, cardW - textX - P)
	local wrapAt = math.max(1, textW - StyleLayout.WRAP_SLACK)
	local nameH = 0
	for _, s in ref.names do
		local _, th = measure(s, wrapAt, StyleLayout.NAME_TEXT, true)
		nameH = math.max(nameH, th)
	end
	nameH += StyleLayout.LINE_PAD
	local stateH = StyleLayout.TEXT + StyleLayout.LINE_PAD
	local textH = nameH + StyleLayout.LINE_GAP + stateH
	local cardH = math.max(T, textH) + 2 * P
	local ty = (cardH - textH) / 2
	return {
		cols = cols,
		cardW = cardW,
		cardH = cardH,
		gridW = cols * cardW + (cols - 1) * G,
		tile = rect(P, (cardH - T) / 2, T, T),
		name = rect(textX, ty, textW, nameH),
		state = rect(textX, ty + nameH + StyleLayout.LINE_GAP, textW, stateH),
	}
end

-- Card `i` (1-based) in body px (under the segments).
function StyleLayout.card(g: Tiles, i: number): Rect
	local col, row = (i - 1) % g.cols, (i - 1) // g.cols
	return rect(col * (g.cardW + G), StyleLayout.TOP + row * (g.cardH + G), g.cardW, g.cardH)
end

-- The scrolling content height for `n` cards.
function StyleLayout.height(g: Tiles, n: number): number
	local rows = math.ceil(math.max(n, 0) / g.cols)
	return StyleLayout.TOP + rows * g.cardH + math.max(0, rows - 1) * G
end

return StyleLayout
