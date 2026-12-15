--!strict
-- Pets panel layout (PET-01 / EXH-01; owner review 2026-12-04: "the button layout here is skewed" and
-- "I can't see the stats of caught pets"). Pure: given the panel body's logical size (px under the
-- HUD UIScale), returns the rect of every part, so tests/PetsPanel.spec can pin the grid on the HUD
-- device frames.
--
-- One grid, one 12 px gap (HudLayout gap rule) and 48 px buttons. Spec rev 152 (owner 2026-12-08, the
-- panel was "overloaded, everything in a heap"; design/owner-input/2026-12-08-pets-panel-clutter.md):
-- * `panel`: the Following strip's tiles on top with the panel's actions right-aligned on their row
--   (single mode: Show best, Trades first once a trade is saved; release mode: Keep best,
--   Select all, Cancel, Release N); where they do not fit there they join the toolbar's right group.
-- * The toolbar under it: one Filter button (rarity and zone sit in its popover, `popover`) and
--   one removable chip per active filter on the left, the pet count ("85 / 500 pets") at the right end
--   (single mode). A group that does not fit beside the other flows onto rows under it, right-aligned.
-- * Wide bodies: the toolbar spans the body; under it the scrolling cards and the pet detail pane,
--   whose top is the cards' top. Other bodies: the toolbar scrolls with the cards, and the detail is a
--   page with Back. `choose` measures whether the pane shows the chips and PANE_LINES stat lines
--   without scrolling, with as many card columns as allow it; if no column count does, the body gets
--   the page.
-- * PET-03 (spec rev 171, Studio B68-1 D1: the grid was about one row tall on the Galaxy A06): where
--   136 px cards would show fewer than two full rows in the list (every landscape phone, the 320 px
--   portrait phone), row cards 52 px tall (`rowCard`), as many columns as keep each one ROW_MIN wide;
--   on the landscape phones the Filter joins the strip's row as a 48 px square and the pet count moves
--   into its popover, so the list starts right under the strip.
-- * Detail (pane or page): the turning model, the name, chips and stat lines, and the pet actions
--   along the bottom edge: the place row (Follow, Base, Store; rev 60, R40) over Lock, Evolve and
--   Release, three equal buttons a row (§8); a page under SHORT_H (landscape phones) is laid out one
--   action row taller and scrolls, so the model and the stat lines keep their room (audit B14).
-- * Confirm step (release / evolve): title, two text lines, Keep and the "yes" button side by side,
--   narrower on small bodies and stacked when even that does not fit (Codex audit 3.4: at a 320 px
--   safe width the body is 264 px and two 140 px buttons clipped).
-- * Header block, chips and stat lines (owner playtest 2026-12-04, screenshot: "the size text overlaps
--   the other fields"; Common / Normal / Small animal stacked in a column beside the model and the
--   third chip covered the Size value, because the lines started at a fixed y under the model).
--   `stats` lays them out from measured text: the name's height, the chips flowing left to right and
--   wrapping beside the model, the lines starting under whichever is lower (the model or the header
--   block), every line as tall as its wrapped value with one 4 px gap. No AutomaticSize or list layout
--   decides a height, so nothing overlaps at any width; the caller re-runs it on every resize and text.
-- * The pet name wraps only at spaces (QA 2026-12-04: "Elderbar / k Bear" in a 76 px pane title;
--   TextWrapped breaks a word wider than the label). The pane's name takes the largest size from 22
--   down to 18 px whose widest word fits, and `choose` keeps the pane only where every species word
--   fits at 18 px. A word too wide even at 18 px (a long one-word nickname) is never wrapped: one line
--   with an ellipsis.

local HudLayout = require(script.Parent.HudLayout)
local LoadoutLogic = require(script.Parent.LoadoutLogic)
local UiSizes = require(script.Parent.UiSizes)

local CollectionLayout = {}

export type Rect = HudLayout.Rect

-- Spec rev 152: the whole panel body. The toolbar's parts are relative to `tools`, whose parent is the
-- body (`pinned`) or the card scroller's canvas (a short body: it scrolls with the cards).
export type Panel = {
	wide: boolean, -- detail pane beside the list; false: the detail is a page with Back
	pinned: boolean, -- the toolbar stays under the strip (wide, or PIN_ROWS card rows still show)
	gap: number,
	button: number,
	strip: Strip, -- the Following strip, in body px
	actionsBeside: boolean, -- the actions sit on the strip's row (body px), else in the toolbar
	actions: { Rect }, -- single mode: [Trades,] Show best; release mode: Keep best .. Release N
	-- PET-03: the Filter is a FILTER_SQ square on the strip's row before the actions (body px); the
	-- toolbar then holds only the filter chips (0 rows, 0 px tall without any)
	filterBeside: boolean,
	sortBeside: boolean,
	sort: Rect, -- in the strip when sortBeside, otherwise the toolbar
	popCount: boolean, -- PET-03: the pet count is the Filter popover's first line (`popover` `count`)
	tools: Rect, -- the toolbar (pinned: body px; else in the scroller's canvas)
	toolRows: number,
	filter: Rect, -- relative to `tools`; body px where `filterBeside`
	chips: { Rect }, -- relative to `tools`: one per active filter
	count: Rect?, -- relative to `tools`: the pet count, single mode only (nil where `popCount`)
	list: Rect, -- the card scroller, in body px
	grid: Rect, -- the card grid inside the scroller (its height grows with the cards)
	rowCards: boolean, -- PET-03: ROW_H row cards (`rowCard`), else CELL_H cards (`cardCorners`)
	cols: number,
	cellW: number,
	cellH: number,
	pane: Rect?, -- wide only, in body px
	status: Rect, -- the status line, in body px
}

-- `panel`'s inputs: release mode, the Trades button, the owned follow slots (the strip's tiles), the
-- pane / page form (`choose`), the measured pet count text and the active filter chips' widths (text,
-- padding and the clear mark; CHIP_MIN .. CHIP_MAX).
export type PanelOpts = {
	-- B68 D11 (the phone audit: the release status plate lay over the cards): while the status line
	-- shows, the card scroller ends one gap above it
	status: boolean?,
	multi: boolean?,
	trades: boolean?,
	slots: number?,
	form: Form?,
	countW: number?,
	chips: { number }?,
}

-- The Filter popover (spec rev 152): its box in body px and its rows (rarity and zone) in the box;
-- PET-03: `count`, the pet count's line atop the rows, in the box (nil unless asked for).
export type Popover = { box: Rect, rows: { Rect }, count: Rect? }

export type Confirm = {
	title: Rect, -- all in body px (the confirm step covers the body)
	body: Rect,
	note: Rect,
	keep: Rect,
	yes: Rect,
	stacked: boolean,
}

export type Detail = {
	paired: boolean?, -- Details and Actions share the row under the preview
	form: "row" | "column", -- row: the lines beside the model (short, wide pages); column: under it
	preview: Rect,
	back: Rect?, -- the page's Back button (nil in the pane)
	title: Rect,
	chips: Rect?, -- the chips' top-left and wrap width beside the model (they wrap downward: `stats`);
	-- nil: the chips are the first line of the scrolling lines (row form)
	info: Rect, -- the scrolling stat lines before `stats` moves their top under the header block
	actions: { Rect }, -- Follow, Base, Store (the place row), Lock, Evolve, Release
	actionCols: number,
	rename: Rect, -- rev 50: the 48 px Rename (pencil) button at the end of the name's row
	width: number, -- the content's width (the box's, less one gap for the scroll bar when it scrolls)
	canvas: number, -- the content's height: taller than the box on a short page, which then scrolls
}

-- The list's form for a body: the page with Back, or the side pane with `cols` card columns.
export type Form = { page: boolean, cols: number?, cellW: number? } -- cellW: the wide list's card width (spec rev 152)

-- The longest texts the detail view shows (PetInfo.reference), measured by `choose`; `chipExtra`:
-- px a chip needs besides its text and padding (the Spark chip's mark, QLT-02); `words`: every word of
-- every species name (the pane's name must fit the widest at TITLE_SMALL).
export type Reference = {
	title: string,
	chips: { string },
	values: { string },
	chipExtra: { number }?,
	words: { string }?,
}

-- measure(text, width, titleSize) -> the (width, height) of `text` wrapped at `width`: the chips and
-- stat lines' 18 px body font, or the pet name's display font at `titleSize` px (the client:
-- TextService:GetTextSize; tests: a conservative estimate).
export type Measure = (text: string, width: number, titleSize: number?) -> (number, number)

export type Stats = {
	title: Rect, -- the pet name, in detail px (in the pane its height is the measured name)
	titleSize: number, -- TITLE_TEXT; a page's long name or the pane's wide word: down to TITLE_SMALL
	titleWrapped: boolean, -- only when every word fits the width (wraps at spaces, never in a word)
	titleWhole: boolean, -- every word fits at titleSize; false: one line with an ellipsis
	rename: Rect, -- the Rename button: in the pane and on the row page one gap after the name's
	-- measured text (visual review 2026-12-08: the plate-less pencil floated at the row's end)
	more: Rect?,
	chipsInInfo: boolean, -- the chips scroll with the lines (after the `lead` lines, else first)
	chipsBox: Rect, -- the chips frame: in detail px, or in the info canvas when chipsInInfo
	chips: { Rect }, -- each chip, relative to the chips frame
	header: Rect, -- the header block (name and, beside the model, the chips), in detail px
	info: Rect, -- the scrolling lines, in detail px: under the model and the header block
	labels: { Rect }, -- the stat lines, in the info canvas
	values: { Rect },
	content: number, -- the info canvas width (the info width minus the scroll bar)
	canvas: number, -- the info canvas height
}

CollectionLayout.GAP = HudLayout.gapFor(48) -- 12
CollectionLayout.BUTTON = 48 -- touch floor
CollectionLayout.FILTER_W = 120 -- the Filter button: the drawn filter mark and "Filter" at 18 px
CollectionLayout.CHIP_MIN = 88 -- an active filter's chip (its name and the clear mark) at its narrowest ...
CollectionLayout.CHIP_MAX = 200 -- ... and widest (a longer zone name ends in an ellipsis)
CollectionLayout.COUNT_W = 120 -- the pet count's width when the caller does not measure it
CollectionLayout.RIGHT_W = 128 -- an action at its preferred width ...
CollectionLayout.RIGHT_MIN = 100 -- ... and the narrowest before the group wraps ("Release 100")
CollectionLayout.POP_W = 240 -- the Filter popover (a zone name on one line at 18 px)
CollectionLayout.POP_ROWS = 4 -- rarity, zone, variant and type
CollectionLayout.SORT_W = 88 -- two lines, current mode below Sort
CollectionLayout.POP_ACROSS_W = 160 -- each of them side by side on a body too short for the column
-- spec rev 152: smaller cards without the rarity line (the rim is the rarity colour), 3 columns at 1080p
CollectionLayout.CELL_W = 120 -- cards in the wide list
CollectionLayout.CELL_MIN = 112 -- narrow list: cards stretch to fill the row ...
CollectionLayout.CELL_MAX = 200 -- ... up to this
-- spec rev 152: the wide list's cards widen up to this while the pane still shows (`choose`): a
-- 140 px name line holds 97% of the species names whole at 18 px (Studio, 2026-12-08)
CollectionLayout.CELL_WIDE_MAX = 156
CollectionLayout.CELL_STEP = 4
CollectionLayout.CELL_H = 136
CollectionLayout.CARD_LINE = 18
CollectionLayout.CARD_ART = CollectionLayout.CELL_H - 8 - 3 * CollectionLayout.CARD_LINE -- name, variant, income
-- PET-03 (spec rev 171): row cards where two CELL_H rows do not fit the list (`panel`, `rowCard`): the
-- 44 px icon and two 18 px lines in 52 px, the follow toggle's 48 px tap area at the right end; a
-- card ROW_MIN wide keeps a NAME_MIN line (4 + 44 + 12 + 140 + 48 = 248)
CollectionLayout.ROW_H = 52
CollectionLayout.ROW_MIN = 248
CollectionLayout.ROW_ICON = 44
CollectionLayout.ROW_PAD = 4 -- the icon's inset from the card's left and top
CollectionLayout.ROW_LINE = 24 -- the name line and the income line (18 px text)
CollectionLayout.ROW_LOCK = 20 -- release mode's lock on a row card's icon (with the 24 px stars badge
-- and one BADGE_GAP it spans the 48 px between the card's 2 px insets)
CollectionLayout.NAME_MIN = 140 -- the rev 152 width that holds 97 % of the species names whole at 18 px
CollectionLayout.FILTER_SQ = 48 -- the Filter on the strip's row: its drawn mark, no word
CollectionLayout.POP_LINE = 24 -- the pet count's line atop the Filter popover (18 px text)
CollectionLayout.SCROLLBAR = 6
CollectionLayout.PANE_MIN = 252
CollectionLayout.WIDE_MIN_W = 540 -- as the Bestiary: a 1366 x 768 laptop body is ~582 wide
CollectionLayout.WIDE_MIN_H = 320 -- phones (184-265 px tall bodies) get the page
-- visual review 2026-12-08: the toolbar stays pinned under the strip where this many card rows still
-- show under it (the 1366 x 768 laptop); shorter bodies (phones) scroll it with the cards
CollectionLayout.PIN_ROWS = 2
CollectionLayout.ACTIONS = 6 -- Follow, Base, Store (the place row, R40), then Lock, Evolve, Release
CollectionLayout.ACTION_COLS = 3
CollectionLayout.SHORT_H = 300 -- a detail page under this tall (landscape phones: 184-265) is laid out
-- one action row (B + G) taller and scrolls (audit B14): the place row over Lock / Evolve / Release
-- (§8 Place control), with the model, the lines and the place row where the one-row layout had them
-- (LESSONS: the owner could not see the stats at 4-40 px) and Lock / Evolve / Release one scroll down
CollectionLayout.RELEASE_ACTIONS = 4 -- release mode's list actions: Keep best, Select all, Cancel, Release N
-- single mode: Builds (spec rev 133) and Show best. Sort has its own position.
CollectionLayout.SINGLE_ACTIONS = 1
CollectionLayout.ACTION_MIN = 76 -- "Release" / "Follow" / "Unlock" at 18 px with padding
CollectionLayout.BACK_W = 96
CollectionLayout.PREVIEW_MIN = 88
CollectionLayout.PREVIEW_MAX = 150
CollectionLayout.INFO_MIN_W = 240 -- the lines beside the model need this much width ...
CollectionLayout.INFO_MIN_H = 48 -- ... and under it at least this much height
CollectionLayout.CONFIRM_W = 140 -- Keep / Release / Evolve at their preferred width ...
CollectionLayout.CONFIRM_MIN = 96 -- ... and the narrowest before they stack
CollectionLayout.SUMMARY_LABEL_W = 132
CollectionLayout.LABEL_W = 84 -- stat line labels ("On show", "Evolved" at 18 px)
CollectionLayout.LINE_H = 24 -- one stat line; the label is centred in the first 24 px
CollectionLayout.LINE_PAD = 6 -- a value's height is its measured text height plus this
CollectionLayout.LINE_GAP = 4
CollectionLayout.WRAP_SLACK = 4 -- measure a value this much narrower than it is drawn (UIScale rounding)
CollectionLayout.CHIP_H = 26
-- between chips, across and down: the one 12 px gap (Studio round 4, 2026-12-05: 6 px read as 6-7 px
-- gaps on the 667x375 phone and at 1080p; the owner checks gaps between buttons every time)
CollectionLayout.CHIP_GAP = CollectionLayout.GAP
CollectionLayout.CHIP_PAD = 9 -- each side of a chip's text (8 px padding plus 1 px for rounding)
CollectionLayout.TITLE_TEXT = 22 -- the pet name (display font) ...
CollectionLayout.TITLE_SMALL = 18 -- ... in a page's top bar when one line at 22 px is too short; the floor
CollectionLayout.TITLE_STEP = 2 -- the pane's name: 22, 20, 18 px until its widest word fits
CollectionLayout.TITLE_MIN = 30 -- the name's height in the pane: one line, more as it wraps
CollectionLayout.HEADER_GAP = 4 -- between the name and the chips
CollectionLayout.PANE_LINES = 3 -- the side pane must show the chips and this many stat lines unscrolled

local G = CollectionLayout.GAP
local B = CollectionLayout.BUTTON

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The confirm step over a body of w x h logical px: the text lines, then Keep and the "yes" button
-- side by side (each at most CONFIRM_W, sized to the width) or, below CONFIRM_MIN each, stacked
-- (Keep on top), the whole block centred vertically.
function CollectionLayout.confirm(w: number, h: number): Confirm
	w, h = math.max(w, 0), math.max(h, 0)
	local iw = math.max(0, w - 2 * G)
	local bw = math.min(CollectionLayout.CONFIRM_W, (iw - G) / 2)
	local stacked = bw < CollectionLayout.CONFIRM_MIN
	local textH = 32 + 2 + 46 + 24 -- title, two body lines, the warning line
	local buttonsH = if stacked then 2 * B + G else B
	local y0 = math.max(0, (h - (textH + G + buttonsH)) / 2)
	local by = y0 + textH + G
	local keep, yes
	if stacked then
		local sw = math.min(iw, 2 * CollectionLayout.CONFIRM_W + G)
		local sx = G + (iw - sw) / 2
		keep = rect(sx, by, sw, B)
		yes = rect(sx, by + B + G, sw, B)
	else
		local left = G + (iw - (2 * bw + G)) / 2
		keep = rect(left, by, bw, B)
		yes = rect(left + bw + G, by, bw, B)
	end
	return {
		title = rect(G, y0, iw, 32),
		body = rect(G, y0 + 34, iw, 46),
		note = rect(G, y0 + 80, iw, 24),
		keep = keep,
		yes = yes,
		stacked = stacked,
	}
end

-- The pet actions along the bottom of a detail view w x h (rev 60, R40, §8 Place control): the place
-- row (Follow, Base, Store) and under it Lock, Evolve and Release, three equal buttons a row on every
-- frame (audit B14: short pages had put all six in one row); one a row only where three would be
-- narrower than ACTION_MIN (no HUD frame: the narrowest pane is PANE_MIN).
local function actionGrid(w: number, h: number): ({ Rect }, number, number)
	local n = CollectionLayout.ACTIONS
	local cols = 1
	local function fits(c: number): boolean
		return (w - (c - 1) * G) / c >= CollectionLayout.ACTION_MIN
	end
	if fits(CollectionLayout.ACTION_COLS) then
		cols = CollectionLayout.ACTION_COLS
	end
	local bw = (w - (cols - 1) * G) / cols
	local rows = math.ceil(n / cols)
	local top = h - (rows * B + (rows - 1) * G)
	local out = {}
	for i = 1, n do
		local col, row = (i - 1) % cols, (i - 1) // cols
		out[i] = rect(col * (bw + G), top + row * (B + G), bw, B)
	end
	return out, cols, top
end

-- The detail view of one pet in a box of w x h logical px: the wide pane (`page` false) or the
-- narrow page with Back (`page` true). Rev 50: the Rename button (B x B) ends the name's row, one gap
-- after the name (the pane; the row form, before Back), or on a narrow page tops the column beside the
-- model, above the chips. A page under SHORT_H is laid out one action row (B + G) taller and one gap
-- narrower (the scroll bar's room) and scrolls (`canvas`, `width`; audit B14).
function CollectionLayout.detail(w: number, h: number, page: boolean): Detail
	w, h = math.max(w, 0), math.max(h, 0)
	local short = page and h < CollectionLayout.SHORT_H
	if short then
		w, h = math.max(0, w - G), h + B + G
	end
	local actions, cols, actionsTop = actionGrid(w, h)
	local t = math.max(0, actionsTop - G) -- the area above the actions
	local back = CollectionLayout.BACK_W
	-- a short, wide page (a landscape phone): the model on the left, the title and lines beside it
	local side = math.min(t, math.floor(w * 0.3))
	-- A fifth stat (the follower bonus) pushes Details below the fold.
	-- On short landscape pages keep both shortcuts under the preview.
	local shortcuts = 2 * 80 + G
	local paired = short and w >= shortcuts + G + 350 and side >= 92
	local column = if paired then math.max(side, shortcuts) else side
	if page and w - side - G >= CollectionLayout.INFO_MIN_W then
		return {
			form = "row",
			paired = paired,
			preview = rect((column - side) / 2, 0, side, side),
			back = rect(w - back, 0, back, B),
			title = rect(column + G, 0, w - column - G - back - G - B - G, B),
			chips = nil,
			info = rect(column + G, B + G, w - column - G, math.max(0, t - B - G)),
			actions = actions,
			actionCols = cols,
			rename = rect(w - back - G - B, 0, B, B),
			width = w,
			canvas = h,
		}
	end
	-- column: (page: Back and the title on top,) the model with the title / chips beside it, the
	-- lines under them
	local top = if page then B + G else 0
	local s = math.clamp(
		math.floor(w * (if page and w < 300 then 0.35 else 0.4)),
		CollectionLayout.PREVIEW_MIN,
		CollectionLayout.PREVIEW_MAX
	)
	if not page then
		-- the pane keeps PANE_LINES stat lines under the model (down to the smallest model)
		local n = if w >= 360 then (if h >= 400 then 9 else 6) else CollectionLayout.PANE_LINES
		local lines = n * CollectionLayout.LINE_H + (n - 1) * CollectionLayout.LINE_GAP
		s = math.min(s, math.max(CollectionLayout.PREVIEW_MIN, t - G - lines))
	end
	s = math.max(0, math.min(s, t - top - G - CollectionLayout.INFO_MIN_H))
	local beside = w - s - G
	local d: Detail = {
		form = "column",
		preview = rect(0, top, s, s),
		back = nil,
		title = rect(s + G, 0, beside - B - G, 52),
		chips = rect(s + G, 52 + 4, beside, math.max(0, s - 56)),
		info = rect(0, top + s + G, w, math.max(0, t - (top + s + G))),
		actions = actions,
		actionCols = cols,
		rename = rect(w - B, 0, B, B),
		width = w,
		canvas = h,
	}
	if page then
		-- a narrow page keeps the whole top bar for the name (two lines at 18 px on a 320 px phone);
		-- Rename starts the column beside the model and the chips wrap under it
		d.back = rect(0, 0, back, B)
		d.title = rect(back + G, 0, w - back - G, B)
		d.rename = rect(s + G, top, B, B)
		d.chips =
			rect(s + G, top + B + CollectionLayout.HEADER_GAP, beside, math.max(0, s - B - CollectionLayout.HEADER_GAP))
	end
	return d
end

-- The chips wrapped onto rows of width `w` from their measured text widths (plus `extra[i]` px, the
-- Spark chip's mark): (rects, height).
local function chipRows(w: number, texts: { string }, measure: Measure, extra: { number }?): ({ Rect }, number)
	local H, gap = CollectionLayout.CHIP_H, CollectionLayout.CHIP_GAP
	local out = {}
	local x, y = 0, 0
	for i, text in texts do
		local tw = measure(text, 1e5)
		local more = if extra then extra[i] or 0 else 0
		local cw = math.min(w, math.ceil(tw) + 2 * CollectionLayout.CHIP_PAD + more)
		if x > 0 and x + cw > w then
			x, y = 0, y + H + gap
		end
		out[i] = rect(x, y, cw, H)
		x += cw + gap
	end
	return out, if #texts > 0 then y + H else 0
end

local function bottom(r: Rect): number
	return r.y + r.h
end

-- The widest word of `text` at `size` px in the display font: TextWrapped breaks only at spaces when
-- every word fits the label's width.
local function widestWord(text: string, size: number, measure: Measure): number
	local best = 0
	for _, word in string.split(text, " ") do
		if word ~= "" then
			best = math.max(best, (measure(word, 1e5, size)))
		end
	end
	return best
end

local function union(a: Rect, b: Rect): Rect
	local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
	return rect(x, y, math.max(a.x + a.w, b.x + b.w) - x, math.max(bottom(a), bottom(b)) - y)
end

-- The header block, chips and stat lines of a detail view `d` from measured text:
-- * column form: the name (in the pane as tall as its wrapped text), the chips flowing left to
--   right under it beside the model and wrapping, and the lines starting one gap under whichever is
--   lower, the model or the header block. Only if that would leave the lines less than INFO_MIN_H do
--   the chips move to the top of the scrolling lines instead.
-- * row form (a landscape phone): the chips are the first line of the scrolling lines.
-- Each line: the label in a LABEL_W column, the value beside it as tall as its text measured at the
-- value column's width, one LINE_GAP between lines. `chipExtra[i]`: px chip i needs besides its text
-- (the Spark chip's mark). `lead` (Studio QA 2026-12-05, petmeta-qa: the Bonus line was the 9th row of
-- an 81 px scroll on the 667 x 375 phone): the first `lead` values come before the chips when the chips
-- are the first scrolling line, so they show unscrolled (PetInfo.leadCount: the bonus line).
function CollectionLayout.stats(
	d: Detail,
	title: string,
	chipTexts: { string },
	values: { string },
	measure: Measure,
	chipExtra: { number }?,
	lead: number?,
	summary: boolean?,
	viewportHeight: number?
): Stats
	local LW, LH, gap = CollectionLayout.LABEL_W, CollectionLayout.LINE_H, CollectionLayout.LINE_GAP
	local slack = CollectionLayout.WRAP_SLACK
	local titleRect = d.title
	local info = d.info
	local content = math.max(0, info.w - CollectionLayout.SCROLLBAR) -- the bar's inset is always kept
	local chips: { Rect }, chipsH = {}, 0
	local box: Rect? = nil
	local block = titleRect -- the header block: the name and the chips beside the model
	local aw = math.max(1, titleRect.w - slack)
	local small = CollectionLayout.TITLE_SMALL
	local titleSize, titleWrapped, titleWhole = CollectionLayout.TITLE_TEXT, false, true
	if d.back then
		-- a page: the name sits on the Back button's row, one line at 22 px; a longer name takes up to
		-- two lines at 18 px (both fit the 48 px row), then an ellipsis (320 px frame: "Starlight...")
		local tw = measure(title, 1e5, titleSize)
		if tw > aw then
			titleSize = small
			titleWhole = widestWord(title, small, measure) <= aw
			titleWrapped = titleWhole -- a word wider than the row: one line with an ellipsis
		end
	else
		-- the pane: wrapped at the largest size from 22 px down whose widest word fits
		while titleSize > small and widestWord(title, titleSize, measure) > aw do
			titleSize = math.max(small, titleSize - CollectionLayout.TITLE_STEP)
		end
		titleWhole = widestWord(title, titleSize, measure) <= aw
		titleWrapped = titleWhole
	end
	local renameRect = d.rename
	if d.form == "row" then
		-- the row page (laptops, landscape phones): the pencil one gap after the name's text on its row
		-- rather than before Back (visual review 2026-12-08: 77 px from a short name)
		local tw = measure(title, if titleWrapped then aw else 1e5, titleSize)
		local lw = math.min(titleRect.w, math.ceil(tw) + slack)
		titleRect = rect(titleRect.x, titleRect.y, lw, titleRect.h)
		renameRect = rect(titleRect.x + lw + G, d.rename.y, d.rename.w, d.rename.h)
	end
	local dc = d.chips
	if dc then
		local cx, cy = dc.x, dc.y
		if d.back == nil then
			-- the pane: the name beside the model, as tall as it wraps, the chips under it and under
			-- the Rename button (rev 50) one gap after the name's text (its widest line); the label
			-- keeps that width (plus the wrap slack), so it breaks at the same spaces
			local tw, th = measure(title, if titleWrapped then aw else 1e5, titleSize)
			local h = math.max(CollectionLayout.TITLE_MIN, math.ceil(th) + 6, bottom(d.rename) - titleRect.y)
			local lw = math.min(titleRect.w, math.ceil(tw) + slack)
			titleRect = rect(titleRect.x, titleRect.y, lw, h)
			renameRect = rect(titleRect.x + lw + G, d.rename.y, d.rename.w, d.rename.h)
			cy = bottom(titleRect) + CollectionLayout.HEADER_GAP
		end
		chips, chipsH = chipRows(dc.w, chipTexts, measure, chipExtra)
		local top = math.max(bottom(d.preview), bottom(titleRect), cy + chipsH) + G
		local infoBottom = bottom(info)
		local minInfo = if summary and d.form == "column" then 160 else CollectionLayout.INFO_MIN_H
		if infoBottom - top >= minInfo then
			box = rect(cx, cy, dc.w, chipsH)
			block = union(titleRect, box :: Rect)
			info = rect(info.x, top, info.w, infoBottom - top)
		end
	end
	local y = 0
	local inInfo = box == nil
	if summary then
		LW = CollectionLayout.SUMMARY_LABEL_W
		if d.paired then
			-- The 48 px title already pads the text. Reclaim 10 px for
			-- badges on five-line summaries, leaving the bottom unchanged.
			local reclaim = G - 2
			info = rect(info.x, info.y - reclaim, info.w, info.h + reclaim)
		end
		gap = if d.back or info.h <= 160 then 1 else 2
		-- Leave room for a two-line bonus in the shortest landscape view.
		-- Preserve the 18 px font and grow wrapped rows to measured height.
		if d.paired and d.preview.h < 150 then
			LH = 20
		end
	end
	local vw = math.max(0, content - LW)
	local mw = math.max(1, vw - slack)
	local labels, rows = {}, {}
	local function line(i: number)
		local _, th = measure(values[i], mw)
		local h = math.max(LH, math.ceil(th) + (if summary then 2 else CollectionLayout.LINE_PAD))
		labels[i] = rect(0, y, LW, LH)
		rows[i] = rect(LW, y, vw, h)
		y += h + gap
	end
	local nLead = if inInfo or summary then math.clamp(math.floor(lead or 0), 0, #values) else 0
	local more: Rect? = nil
	for i = 1, nLead do
		line(i)
	end
	if inInfo then
		local chipWidth = content
		if summary and d.form == "row" and not d.paired then
			more = rect(content - 92, y, 92, B)
			chipWidth = content - 92 - G
		end
		chips, chipsH = chipRows(chipWidth, chipTexts, measure, chipExtra)
		if summary and d.paired then
			-- Wrapped bonuses or several variants can force a badge row past
			-- the fold. Start that row below it, never show half a badge.
			local fold = (viewportHeight or (d.canvas - B - G)) - info.y
			local padding = 3
			for _, chip in chips do
				local top = y + chip.y
				if top < fold + padding and top + chip.h > fold - padding then
					local shift = fold + padding - top
					for _, other in chips do
						if other.y >= top - y then
							other.y += shift
						end
					end
					chipsH += shift
					break
				end
			end
		end
		box = rect(0, y, chipWidth, chipsH)
		if chipsH > 0 or more then
			y += math.max(chipsH, if more then B else 0) + gap
		end
		if dc and d.back == nil then
			-- the chips left the pane's header: the lines start under the model and the name
			local top = math.max(bottom(d.preview), bottom(titleRect)) + G
			info = rect(info.x, top, info.w, math.max(0, bottom(d.info) - top))
			block = titleRect
		end
	end
	for i = nLead + 1, #values do
		line(i)
	end
	return {
		title = titleRect,
		titleSize = titleSize,
		titleWrapped = titleWrapped,
		titleWhole = titleWhole,
		rename = renameRect,
		more = more,
		chipsInInfo = inInfo,
		chipsBox = box :: Rect,
		chips = chips,
		header = block,
		info = info,
		labels = labels,
		values = rows,
		content = content,
		canvas = math.max(0, y - gap),
	}
end

-- B68 D1 (the phone audit, Galaxy A06: the detail page's Spark, Income and Zone lines hid in a 64 px
-- box scrolling inside the scrolling page, under the action rows): on a row-form page (landscape
-- phones) the lines box takes every line (`S.canvas`) and the actions move down by what it grew, so
-- the page scrolls as one and no line hides. Other forms are returned unchanged.
function CollectionLayout.unfold(d: Detail, S: Stats): (Detail, Rect)
	local grow = S.canvas - S.info.h
	if d.form ~= "row" or d.back == nil or grow <= 1e-6 then
		return d, S.info
	end
	local actions: { Rect } = {}
	for i, a in d.actions do
		actions[i] = rect(a.x, a.y + grow, a.w, a.h)
	end
	local out = table.clone(d)
	out.actions = actions
	out.info = rect(d.info.x, d.info.y, d.info.w, d.info.h + grow)
	out.canvas = d.canvas + grow
	return out, rect(S.info.x, S.info.y, S.info.w, S.info.h + grow)
end

-- Short landscape pages need a separate status row. Taking space at the
-- top keeps the bottom edge (and the two shortcuts) in the same place.
function CollectionLayout.pageViewport(d: Detail, box: Rect, status: boolean): (Rect, Rect?)
	if not d.paired or not status then
		return box, nil
	end
	return rect(box.x, box.y + B + G, box.w, box.h - B - G), rect(box.x, box.y, d.width, B)
end

-- A shortcut under the preview makes the clipped action rows reachable with a tap.
function CollectionLayout.actionJump(d: Detail, height: number, topInset: number?): (Rect, Rect?, Rect?)
	local p = d.preview
	if d.form ~= "row" or d.canvas <= height or p.w < 92 then
		return p, nil, nil
	end
	local y = math.min(height, d.actions[1].y - G - (topInset or 0)) - B
	local side = math.min(p.w, y - G)
	if side < 80 and not d.paired then
		return p, nil, nil
	end
	local column = d.info.x - G
	local preview = rect((column - side) / 2, 0, side, side)
	if d.paired then
		local w = (column - G) / 2
		return preview, rect(0, y, w, B), rect(w + G, y, w, B)
	end
	return preview, rect(0, y, column, B), nil
end

-- How many stat lines the lines box shows from its top without scrolling (the chips, when they are
-- the first scrolling line, come before them).
function CollectionLayout.linesShown(S: Stats): number
	local n = 0
	for _, v in S.values do
		if v.y + v.h > S.info.h + 1e-6 then
			break
		end
		n += 1
	end
	return n
end

-- Following strip (rev 126, quick follow; §8): one tile per owned follow slot, pinned at the top of the
-- body above everything else (the toolbar and grid, or the pane, start one gap under it; spec rev 152:
-- the panel's actions share its row where they fit), left-aligned, 12 px apart. Tiles are STRIP_TILE
-- (the 48 px touch floor) on short bodies (phones) and STRIP_TILE_LARGE from STRIP_LARGE_H where all of
-- them fit one row; where a row cannot hold every tile (the 320 px portrait phone with 5 slots) they
-- wrap onto rows of equal tiles. `panel` lays the rest out in the body under it (`band` less tall).
-- While a phone's detail page is open it covers the whole body and the strip hides with the grid.
CollectionLayout.STRIP_TILE = 48
CollectionLayout.STRIP_TILE_LARGE = 64
CollectionLayout.STRIP_LARGE_H = 480
-- B68 D4 (the phone audit: the strip's tiles, Show best sat 8 px under the tabs and Close):
-- the card's body starts UiSizes.HEADER (64, §8) down and Close ends at 8 + 48, so the strip's row
-- starts TOP into the body, one gap (12) under the title row, as the Bestiary's Back (BACK_DROP)
CollectionLayout.TOP = math.max(0, G - (UiSizes.HEADER - (UiSizes.CLOSE_INSET + UiSizes.CLOSE)))

export type Strip = {
	rect: Rect, -- in body px: the tiles' bounding box at the top left
	tiles: { Rect }, -- relative to `rect`, one per owned slot
	tile: number,
	rows: number,
	band: number, -- the strip's height plus one gap: where the list starts
}

function CollectionLayout.strip(w: number, h: number, slots: number): Strip
	w, h = math.max(w, 0), math.max(h, 0)
	local n = math.max(1, math.floor(slots))
	local large = CollectionLayout.STRIP_TILE_LARGE
	local tile = if h >= CollectionLayout.STRIP_LARGE_H and n * large + (n - 1) * G <= w
		then large
		else CollectionLayout.STRIP_TILE
	local perRow = math.max(1, math.floor((w + G) / (tile + G)))
	local cols = math.min(n, perRow)
	local rows = math.ceil(n / cols)
	local tiles = {}
	for i = 1, n do
		local col, row = (i - 1) % cols, (i - 1) // cols
		tiles[i] = rect(col * (tile + G), row * (tile + G), tile, tile)
	end
	local height = rows * tile + (rows - 1) * G
	local top = CollectionLayout.TOP
	return {
		rect = rect(0, top, cols * tile + (cols - 1) * G, height),
		tiles = tiles,
		tile = tile,
		rows = rows,
		band = top + height + G,
	}
end

-- The toolbar (spec rev 152) for width `W`: the Filter button and the active filter chips on the left
-- (each chip at most CHIP_MAX, shrunk toward CHIP_MIN to fit, flowing onto a new row when even that
-- does not fit), then the right group: `nButtons` actions and, when `countW` > 0, the pet count at its
-- end. The right group sits on the left group's last row where it fits (the actions at RIGHT_W, else
-- down to RIGHT_MIN), right-aligned; otherwise it starts a new row: the actions on one row where they
-- fit at RIGHT_MIN or more (the count beside them where it fits, else on a row of its own), else a
-- column grid (every button the same width, at least RIGHT_MIN, the last one in the bottom-right
-- cell), all right-aligned. Every row is B tall, one gap apart. PET-03: without `withFilter` (the
-- Filter sits on the strip's row) the chips start at the left edge, and a toolbar with nothing in it is
-- 0 rows and 0 px tall.
local function toolbar(
	W: number,
	chipWs: { number },
	nButtons: number,
	countW: number,
	withFilter: boolean
): (Rect, { Rect }, { Rect }, Rect?, number, number)
	local FW = if withFilter then math.min(CollectionLayout.FILTER_W, W) else 0
	local filter = rect(0, 0, FW, if withFilter then B else 0)
	local n = #chipWs
	if not withFilter and n == 0 and nButtons == 0 and countW <= 0 then
		return filter, {}, {}, nil, 0, 0
	end
	-- the left group: the chips shrink together toward CHIP_MIN before any of them wraps
	local widths: { number } = {}
	local total = if withFilter then FW else -G
	for i, cw in chipWs do
		widths[i] = math.clamp(cw, CollectionLayout.CHIP_MIN, CollectionLayout.CHIP_MAX)
		total += G + widths[i]
	end
	if n > 0 and total > W then
		local over = total - W
		for i = 1, n do
			local cut = math.min(over / (n - i + 1), widths[i] - CollectionLayout.CHIP_MIN)
			widths[i] -= cut
			over -= cut
		end
	end
	local chips: { Rect } = {}
	local x, y = if withFilter then FW + G else 0, 0
	for i = 1, n do
		local cw = math.min(widths[i], W)
		if x > 0 and x + cw > W then
			x, y = 0, y + B + G
		end
		chips[i] = rect(x, y, cw, B)
		x += cw + G
	end
	-- Wrapping leaves room again. Give it back to truncated labels on each
	-- actual row, without pushing another chip onto a new row.
	if y > 0 then
		local first = 1
		for i, last in chips do
			if i < n and chips[i + 1].y == last.y then
				continue
			end
			local spare = W - last.x - last.w
			local offset = 0
			for j = first, i do
				local c = chips[j]
				local grow = math.min(spare, math.max(0, math.min(chipWs[j], CollectionLayout.CHIP_MAX) - c.w))
				c.x += offset
				c.w += grow
				offset += grow
				spare -= grow
			end
			first = i + 1
		end
		x = chips[n].x + chips[n].w + G
	end
	local leftEnd = x - G -- the right edge of the left group's last row
	local hasCount = countW > 0
	local countPart = if hasCount then countW + (if nButtons > 0 then G else 0) else 0
	local buttons: { Rect } = {}
	local count: Rect? = nil
	-- right-aligns `nb` buttons of width `bw` (and the count after them) on the row at `ry`
	local function rowOf(ry: number, bw: number, withCount: boolean)
		local cx = W
		if withCount then
			cx -= countW
			count = rect(cx, ry, countW, B)
			cx -= G
		end
		for j = nButtons, 1, -1 do
			buttons[j] = rect(cx - bw, ry, bw, B)
			cx -= bw + G
		end
	end
	-- beside the left group on its last row
	local avail = W - leftEnd - G
	local bw = CollectionLayout.RIGHT_W
	if nButtons > 0 then
		bw = math.min(CollectionLayout.RIGHT_W, (avail - countPart - (nButtons - 1) * G) / nButtons)
	end
	if (nButtons == 0 or bw >= CollectionLayout.RIGHT_MIN) and (nButtons > 0 or hasCount) then
		local need = nButtons * bw + math.max(0, nButtons - 1) * G + countPart
		if need <= avail + 1e-6 then
			rowOf(y, bw, hasCount)
			return filter, chips, buttons, count, y // (B + G) + 1, y + B
		end
	end
	if nButtons == 0 and not hasCount then
		return filter, chips, buttons, count, y // (B + G) + 1, y + B
	end
	-- under the left group: the actions on one row (with the count where it fits), else a grid
	y += B + G
	if nButtons == 0 then
		rowOf(y, 0, true)
		return filter, chips, buttons, count, y // (B + G) + 1, y + B
	end
	local one = math.min(CollectionLayout.RIGHT_W, (W - countPart - (nButtons - 1) * G) / nButtons)
	if one >= CollectionLayout.RIGHT_MIN then
		rowOf(y, one, hasCount)
		return filter, chips, buttons, count, y // (B + G) + 1, y + B
	end
	local solo = math.min(CollectionLayout.RIGHT_W, (W - (nButtons - 1) * G) / nButtons)
	if solo >= CollectionLayout.RIGHT_MIN then
		rowOf(y, solo, false)
	else
		local k = nButtons
		while k > 1 and (W - (k - 1) * G) / k < CollectionLayout.RIGHT_MIN do
			k -= 1
		end
		local cw = (W - (k - 1) * G) / k
		local rows = math.ceil(nButtons / k)
		for j = 1, nButtons do
			local fromEnd = nButtons - j -- the last action sits in the bottom-right cell
			local row = rows - 1 - fromEnd // k
			local col = k - 1 - fromEnd % k
			buttons[j] = rect(col * (cw + G), y + row * (B + G), cw, B)
		end
		y += (rows - 1) * (B + G)
	end
	if hasCount then
		y += B + G
		count = rect(W - countW, y, countW, B)
	end
	return filter, chips, buttons, count, y // (B + G) + 1, y + B
end

-- The panel body of w x h logical px (spec rev 152, `PanelOpts`): the Following strip at the top left
-- with the actions right-aligned on its row where they fit at RIGHT_MIN or more, the toolbar one gap
-- under the strip, then the cards (and, wide, the pane). Release mode has no count; its four actions
-- go beside the tiles like single mode's. Without `form` a body at least WIDE_MIN_W x WIDE_MIN_H
-- (under the strip) gets the pane with as many columns as leave PANE_MIN for it.
-- PET-03 (spec rev 171): a page-form body where 136 px cards would show fewer than two full rows in
-- the list (`rowCardsFor`) gets ROW_H row cards, as many columns as keep each ROW_MIN wide; there the
-- Filter joins the strip's row as a FILTER_SQ square before the actions where the group keeps each
-- action RIGHT_MIN or more (the landscape phones: single mode with 1-4 slots, 1-3 with Trades,
-- release mode with one), the pet count moves into its popover (`popCount`) and the toolbar holds
-- only the filter chips, scrolling with the cards.

-- The width of each of `nAct` actions right-aligned beside the strip's single row of tiles with `lead`
-- px (the Filter square and its gap) before them, or nil where they would be under RIGHT_MIN.
local function besideWidth(w: number, S: Strip, nAct: number, lead: number): number?
	if S.rows ~= 1 then
		return nil
	end
	local room = w - S.rect.w - G - lead
	local aw = math.min(CollectionLayout.RIGHT_W, (room - (nAct - 1) * G) / nAct)
	return if aw >= CollectionLayout.RIGHT_MIN then aw else nil
end

-- The 136 px cards' columns and width in a page-form list `w` wide (the right gap holds the scroll bar).
local function columnCells(w: number): (number, number)
	local avail = w - G
	local cols = math.max(1, math.floor((avail + G) / (CollectionLayout.CELL_MIN + G)))
	return cols, math.min(CollectionLayout.CELL_MAX, math.floor((avail - (cols - 1) * G) / cols))
end

-- PET-03: whether a page-form body w x h gets row cards: 136 px cards would show fewer than two full
-- rows in the list, as single mode lays it out with one follow slot and without Trades, filter chips or
-- a status line, so the card kind belongs to the body (the device) and none of them, nor release mode
-- or another follow slot, ever flips it: under the pinned toolbar, or the whole list where the toolbar
-- scrolls away with the cards. `countW`: the pet count.
function CollectionLayout.rowCardsFor(w: number, h: number, countW: number?): boolean
	w, h = math.max(w, 0), math.max(h, 0)
	local S = CollectionLayout.strip(w, h, 1)
	local fullH = math.max(0, h - S.band)
	local twoRows = CollectionLayout.PIN_ROWS * (CollectionLayout.CELL_H + G) - G
	local room = fullH
	if fullH - B - G >= twoRows then -- the toolbar is pinned (rev 152's rule, `panel`)
		local cols, cellW = columnCells(w)
		local nAct = CollectionLayout.SINGLE_ACTIONS
		local beside = besideWidth(w, S, nAct, 0) ~= nil
		local tw = cols * cellW + (cols - 1) * G
		local _, _, _, _, _, toolH =
			toolbar(tw, {}, if beside then 0 else nAct, countW or CollectionLayout.COUNT_W, true)
		room = fullH - toolH - G
	end
	return room < twoRows
end

-- Keep the standard compact HUD, but give a desktop collection enough room
-- for three full cards and the selected pet without resizing unrelated panels.
function CollectionLayout.panelRect(layout: HudLayout.Layout, centreOffset: number?): Rect
	local r = HudLayout.cardRect(layout)
	if layout.compact then
		return r
	end
	r.w = math.max(r.w, math.min(960, layout.w - 24))
	-- The safe frame already excludes Roblox's bar. Centre on the actual
	-- display and leave the same margin at the opposite edge.
	local offset = math.clamp(centreOffset or 0, -layout.h / 4, layout.h / 4)
	local room = math.max(0, layout.h - 16 - 2 * math.abs(offset))
	r.h = math.min(744, room)
	r.x = (layout.w - r.w) / 2
	r.y = (layout.h - r.h) / 2 + offset
	return r
end

function CollectionLayout.panel(w: number, h: number, opts: PanelOpts?): Panel
	w, h = math.max(w, 0), math.max(h, 0)
	local o: PanelOpts = opts or {}
	local multi = o.multi == true
	local form = o.form
	local S = CollectionLayout.strip(w, h, o.slots or 1)
	local nAct = if multi
		then CollectionLayout.RELEASE_ACTIONS
		elseif o.trades then CollectionLayout.SINGLE_ACTIONS + 1
		else CollectionLayout.SINGLE_ACTIONS
	local band = S.band
	-- B68 D11: the status line takes its row under the list; the form (pane or page) and the pinning
	-- come from the full height, so a status line showing never changes them
	local statusH = if o.status then B + G else 0
	local fullH = math.max(0, h - band)
	local listH = math.max(0, fullH - statusH)
	local wide = w >= CollectionLayout.WIDE_MIN_W and fullH >= CollectionLayout.WIDE_MIN_H
	if form and form.page then
		wide = false
	end
	local singleCountW = o.countW or CollectionLayout.COUNT_W
	local rowCards = not wide and CollectionLayout.rowCardsFor(w, h, singleCountW)
	-- the actions beside the tiles: right-aligned on the strip's (single) row, centred on its height;
	-- PET-03: with row cards the Filter square leads them where the group fits
	local ay = S.rect.y + (S.rect.h - B) / 2
	local sq = CollectionLayout.FILTER_SQ
	local aw = if rowCards then besideWidth(w, S, nAct, sq + G) else nil
	local filterBeside = aw ~= nil
	if not aw then
		aw = besideWidth(w, S, nAct, 0)
	end
	-- Keep Sort in the pinned strip when it fits. On a four-slot landscape
	-- phone, Show best can use two lines and still keep 48 px hit areas.
	local sw = CollectionLayout.SORT_W
	local sortBeside = false
	if aw then
		local room = w - S.rect.w - G - (if filterBeside then sq + G else 0) - sw - G
		local candidate = (room - (nAct - 1) * G) / nAct
		local minWidth = if filterBeside and nAct == 2 then 76 else CollectionLayout.RIGHT_MIN
		if candidate >= minWidth then
			sortBeside = true
			aw = math.min(candidate, CollectionLayout.RIGHT_W)
		end
	end
	local beside = aw ~= nil
	local actions: { Rect } = {}
	if aw then
		for j = 1, nAct do
			actions[j] = rect(w - (nAct - j + 1) * aw - (nAct - j) * G, ay, aw, B)
		end
	end
	local inset = (G - CollectionLayout.SCROLLBAR) / 2 -- the scroll bar sits in the middle of a gap
	local cols, cellW
	if wide then
		cellW = if form and form.cellW then form.cellW else CollectionLayout.CELL_W
		cols = math.max(1, math.floor((w - CollectionLayout.PANE_MIN) / (cellW + G)))
		if form and form.cols then
			cols = math.clamp(form.cols, 1, cols) -- fewer columns: a wider pane
		end
	elseif rowCards then
		local avail = w - G -- the right gap holds the scroll bar
		cols = math.max(1, math.floor((avail + G) / (CollectionLayout.ROW_MIN + G)))
		cellW = math.floor((avail - (cols - 1) * G) / cols)
	else
		cols, cellW = columnCells(w)
	end
	local listW = cols * cellW + (cols - 1) * G
	local toolW = if wide then w else listW
	local countW = if multi or filterBeside then 0 else singleCountW
	local widths = table.clone(o.chips or {})
	if not sortBeside then
		table.insert(widths, 1, sw)
	end
	local filter, chips, inTools, count, rows, toolH =
		toolbar(toolW, widths, if beside then 0 else nAct, countW, not filterBeside)
	if not beside then
		actions = inTools
	end
	if filterBeside then
		filter = rect(actions[1].x - G - sq, ay, sq, B)
	end
	local sort = if sortBeside
		then rect((if filterBeside then filter.x else actions[1].x) - G - sw, ay, sw, B)
		else table.remove(chips, 1) :: Rect
	-- pinned from a one-row toolbar's height, so applying a filter never flips it (desktops); PET-03:
	-- row cards keep it pinned only while two of their rows still show under it as laid out
	local rowsH = CollectionLayout.PIN_ROWS * (CollectionLayout.CELL_H + G) - G
	local pinned = wide or fullH - B - G >= rowsH
	local cellH = if rowCards then CollectionLayout.ROW_H else CollectionLayout.CELL_H
	if rowCards and pinned then
		pinned = fullH - toolH - G >= CollectionLayout.PIN_ROWS * (cellH + G) - G
	end
	local toolSpan = if toolH > 0 then toolH + G else 0 -- an empty toolbar takes no room
	-- Reserve one complete card even with a release message and all four filters plus Sort.
	if not wide and fullH - toolSpan - (B + G) < cellH then
		pinned = false
	end
	local out: Panel = {
		wide = wide,
		pinned = pinned,
		gap = G,
		button = B,
		strip = S,
		actionsBeside = beside,
		actions = actions,
		filterBeside = filterBeside,
		sortBeside = sortBeside,
		sort = sort,
		popCount = filterBeside and not multi,
		tools = rect(0, 0, toolW, toolH),
		toolRows = rows,
		filter = filter,
		chips = chips,
		count = count,
		list = rect(0, band, math.min(w, listW + G - inset), listH),
		grid = rect(0, toolSpan, listW, 0),
		rowCards = rowCards,
		cols = cols,
		cellW = cellW,
		cellH = cellH,
		pane = nil,
		status = rect(0, h - B, listW, B),
	}
	if pinned then
		local top = band + toolSpan
		out.tools = rect(0, band, toolW, toolH)
		out.list = rect(0, top, math.min(w, listW + G - inset), math.max(0, h - top - statusH))
		out.grid = rect(0, 0, listW, 0)
		if wide then
			out.pane = rect(listW + G, top, w - listW - G, math.max(0, h - top))
		end
	end
	return out
end

-- Stack the four filters in one, two or four columns, with the optional count above them.
function CollectionLayout.popover(anchor: Rect, w: number, h: number, count: boolean?): Popover
	w, h = math.max(w, 0), math.max(h, 0)
	local n = CollectionLayout.POP_ROWS
	local lead = if count then CollectionLayout.POP_LINE + G else 0
	local room = math.max(h - anchor.y - anchor.h - G, anchor.y - G)
	local cols = if lead + n * (B + G) + G <= room then 1 elseif lead + 2 * (B + G) + G <= room then 2 else 4
	local pw = math.min(w, if cols == 1 then CollectionLayout.POP_W else cols * (CollectionLayout.POP_ACROSS_W + G) + G)
	local ph = lead + (n / cols) * (B + G) + G
	local x = math.clamp(anchor.x, 0, math.max(0, w - pw))
	local y = anchor.y + anchor.h + G
	if y + ph > h then
		local above = anchor.y - G - ph
		y = if above >= 0 then above else math.max(0, h - ph)
	end
	local rows = {}
	local rw = math.max(0, (pw - (cols + 1) * G) / cols)
	for i = 1, n do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		rows[i] = rect(G + col * (rw + G), G + lead + row * (B + G), rw, B)
	end
	local line = if count then rect(G, G, math.max(0, pw - 2 * G), CollectionLayout.POP_LINE) else nil
	return { box = rect(x, y, pw, ph), rows = rows, count = line }
end

-- Pets card corners (QLT-02; spec rev 152). One control holds the card's top right corner: in the
-- normal mode the follow toggle (rev 126: a TOGGLE plate in a TOGGLE_HIT touch area at the card's top
-- right; lit while the pet follows, the on-show mark while it stands on the base, the follow toggle
-- under the pointer), in release mode the Spark grade plate (spec rev 152: the grade shows on cards in
-- release mode only, where it helps pick; the detail shows it always). The badges (stars; in release
-- mode also the lock) flow from the top left and start a second row one GAP under that corner rather
-- than come within one GAP of it; the release tick sits at the art's bottom right, clear of them.
CollectionLayout.CARD_INSET = 8 -- visual review 2026-12-08: 6 px put the corner circle on the rim
CollectionLayout.BADGE_H = 24
CollectionLayout.BADGE_GAP = 4
CollectionLayout.PLATE_H = 24
CollectionLayout.CHECK = 28
CollectionLayout.TOGGLE_HIT = 48
CollectionLayout.TOGGLE = 32

export type CardCorners = { plate: Rect, badges: { Rect }, check: Rect, toggle: Rect, toggleIcon: Rect }

-- `cellW`: the card width; `artH`: the 3D icon's height (it starts 4 px from the top); `plateW`:
-- the grade plate's width (0: no plate); `widths`: the shown badges' widths in order; `release`: the
-- corner holds the grade plate (else the toggle).
function CollectionLayout.cardCorners(
	cellW: number,
	artH: number,
	plateW: number,
	widths: { number },
	release: boolean?
): CardCorners
	local inset = CollectionLayout.CARD_INSET
	local BH, bg = CollectionLayout.BADGE_H, CollectionLayout.BADGE_GAP
	local TH, TV = CollectionLayout.TOGGLE_HIT, CollectionLayout.TOGGLE
	local plate = rect(cellW - inset - plateW, inset, plateW, CollectionLayout.PLATE_H)
	local toggleIcon = rect(cellW - inset - TV, inset, TV, TV)
	local corner: Rect? = if release then (if plateW > 0 then plate else nil) else toggleIcon
	local firstEnd = if corner then corner.x - G else cellW - inset
	local badges = {}
	local x, y = inset, inset
	for i, bw in widths do
		local limit = if y == inset then firstEnd else cellW - inset
		if x + bw > limit and (x > inset or y == inset) then
			-- the next row spans the card, so it starts one GAP under the corner control
			local below = if corner and y == inset then corner.y + corner.h + G else 0
			x, y = inset, math.max(y + BH + bg, below)
		end
		badges[i] = rect(x, y, bw, BH)
		x += bw + bg
	end
	local C = CollectionLayout.CHECK
	return {
		plate = plate,
		badges = badges,
		check = rect(cellW - inset - C, 4 + artH - C - 2, C, C),
		toggle = rect(cellW - TH, 0, TH, TH),
		toggleIcon = toggleIcon,
	}
end

-- PET-03 (spec rev 171): a row card's parts, all in card px (ROW_H tall, `cellW` wide). The 3D icon
-- (ROW_ICON) ROW_PAD in at the left; the name over income/s, one ROW_LINE each, from one GAP after the
-- icon; the follow toggle's TOGGLE_HIT tap area at the right end, centred, its TOGGLE plate in the
-- middle of it (the text ends where the tap area starts). The stars badge (`starsW` wide, 0: none) on
-- the icon's bottom left corner, release mode's lock (`lock`, ROW_LOCK) on its top right, BADGE_GAP
-- apart, both 2 px in from the card's edges. Release mode (`release`): the Spark plate (`plateW`, 0:
-- none) where the toggle sits, CARD_INSET from the right edge, centred; the release tick BADGE_GAP left
-- of it, its slot kept whether ticked or not (a tap never moves the text), and the text one GAP before.
export type RowCard = {
	art: Rect,
	name: Rect,
	income: Rect,
	toggle: Rect,
	toggleIcon: Rect,
	plate: Rect,
	check: Rect,
	stars: Rect?,
	lock: Rect?,
}

function CollectionLayout.rowCard(
	cellW: number,
	plateW: number,
	starsW: number,
	lock: boolean,
	release: boolean?
): RowCard
	local H, I, pad = CollectionLayout.ROW_H, CollectionLayout.ROW_ICON, CollectionLayout.ROW_PAD
	local art = rect(pad, (H - I) / 2, I, I)
	local TH, TV = CollectionLayout.TOGGLE_HIT, CollectionLayout.TOGGLE
	local toggle = rect(cellW - TH, (H - TH) / 2, TH, TH)
	local toggleIcon = rect(toggle.x + (TH - TV) / 2, toggle.y + (TH - TV) / 2, TV, TV)
	local PH, C = CollectionLayout.PLATE_H, CollectionLayout.CHECK
	local plate = rect(cellW - CollectionLayout.CARD_INSET - plateW, (H - PH) / 2, plateW, PH)
	local checkEnd = if plateW > 0 then plate.x - CollectionLayout.BADGE_GAP else cellW - CollectionLayout.CARD_INSET
	local check = rect(checkEnd - C, (H - C) / 2, C, C)
	local textX = art.x + art.w + G
	local textW = math.max(0, (if release then check.x - G else toggle.x) - textX)
	local L = CollectionLayout.ROW_LINE
	local lineY = (H - 2 * L) / 2
	local edge = 2
	local BH, LK = CollectionLayout.BADGE_H, CollectionLayout.ROW_LOCK
	return {
		art = art,
		name = rect(textX, lineY, textW, L),
		income = rect(textX, lineY + L, textW, L),
		toggle = toggle,
		toggleIcon = toggleIcon,
		plate = plate,
		check = check,
		stars = if starsW > 0 then rect(edge, H - edge - BH, starsW, BH) else nil,
		lock = if lock then rect(art.x + art.w - LK, edge, LK, LK) else nil,
	}
end

-- Keep best step (QLT-02, R26, R7), over the body like the confirm step: the title, Keep 1 / 3 / 6,
-- "Up to <rarity>" and the S / S+ tick, the preview line, Cancel and Select. One centred column when
-- the body is tall enough, else two columns (landscape phones: the options left, the preview and the
-- buttons right); a body too short for the column and too narrow for two scrolls (`canvas`).
CollectionLayout.KEEP_W = 420 -- the widest column
CollectionLayout.KEEP_TITLE = 32
CollectionLayout.KEEP_TEXT = 48 -- the preview: two lines at 18 px
CollectionLayout.KEEP_MIN = 60 -- the narrowest Keep N button ("Keep 6" at 18 px)

export type Keep = {
	form: "column" | "row",
	title: Rect, -- all in body px
	keeps: { Rect }, -- Keep 1, 3, 6
	rarity: Rect,
	top: Rect, -- the S / S+ tick
	preview: Rect,
	cancel: Rect,
	select: Rect,
	canvas: number, -- the step's scroll height: `h`, or more on a body both too short and too narrow
}

local function across(x: number, y: number, w: number, n: number): { Rect }
	local bw = (w - (n - 1) * G) / n
	local out = {}
	for i = 1, n do
		out[i] = rect(x + (i - 1) * (bw + G), y, bw, B)
	end
	return out
end

function CollectionLayout.keep(w: number, h: number): Keep
	w, h = math.max(w, 0), math.max(h, 0)
	local TT, TX = CollectionLayout.KEEP_TITLE, CollectionLayout.KEEP_TEXT
	local columnH = TT + 3 * B + TX + 4 * G
	local tw = math.max(0, math.min(w - 2 * G, 2 * CollectionLayout.KEEP_W + G))
	local cw = (tw - G) / 2
	if columnH > h and (cw - G) / 2 >= CollectionLayout.CONFIRM_MIN then
		local rowH = TT + 2 * B + 2 * G
		local x0, y0 = (w - tw) / 2, math.max(0, (h - rowH) / 2)
		local y1 = y0 + TT + G
		local x1 = x0 + cw + G
		local opts = across(x0, y1 + B + G, cw, 2)
		local buttons = across(x1, y1 + B + G, cw, 2)
		return {
			form = "row",
			title = rect(x0, y0, tw, TT),
			keeps = across(x0, y1, cw, 3),
			rarity = opts[1],
			top = opts[2],
			preview = rect(x1, y1, cw, B),
			cancel = buttons[1],
			select = buttons[2],
			canvas = math.max(h, y0 + rowH),
		}
	end
	local iw = math.max(0, math.min(w - 2 * G, CollectionLayout.KEEP_W))
	local x0, y0 = (w - iw) / 2, math.max(0, (h - columnH) / 2)
	local y = y0 + TT + G
	local keeps = across(x0, y, iw, 3)
	y += B + G
	local opts = across(x0, y, iw, 2)
	y += B + G
	local preview = rect(x0, y, iw, TX)
	y += TX + G
	local buttons = across(x0, y, iw, 2)
	return {
		form = "column",
		title = rect(x0, y0, iw, TT),
		keeps = keeps,
		rarity = opts[1],
		top = opts[2],
		preview = preview,
		cancel = buttons[1],
		select = buttons[2],
		canvas = math.max(h, y0 + columnH), -- too short and too narrow for two columns: it scrolls
	}
end

-- Hold each end long enough to read the last word, then glide back without a jump.
function CollectionLayout.buildNameOffset(overflow: number, elapsed: number): number
	if overflow <= 0 then
		return 0
	end
	local pause, speed = 1.6, 24
	local half = pause + overflow / speed
	local t = elapsed % (2 * half)
	local distance = math.max(0, t % half - pause) * speed
	return if t < half then distance else overflow - distance
end

-- Build cards show the whole saved roster. On smaller screens the two sections stack.
export type BuildCard = { box: Rect, title: Rect, caption: Rect, effects: Rect, tiles: { Rect } }
export type Builds = {
	form: "column" | "row",
	labels: { Rect },
	cards: { { BuildCard } },
	sets: { { Rect } },
	saves: { { Rect } },
	clears: { { Rect } },
	canvas: number,
}

function CollectionLayout.builds(w: number, h: number): Builds
	local side = w >= 700
	local full = math.max(0, w - 2 * G)
	local width = if side then (full - G) / 2 else full
	local inner = width - 2 * G
	local labels, cards, sets, saves, clears = {}, {}, {}, {}, {}
	local bottomY = 0
	-- Reserve by capacity, never by contents. Desktop rows line up across both sections.
	local cols = math.max(1, math.floor((inner + G) / (B + G)))
	local header, captionHeight = 24, 22
	local stacked = inner < 60 + 3 * (80 + G)
	local extra = if stacked then header + G else 0
	for k, kind in LoadoutLogic.KINDS do
		local x = G + (if side then (k - 1) * (width + G) else 0)
		local y = if side then 0 else bottomY
		labels[k] = rect(x, y, width, header)
		y += header + G
		cards[k], sets[k], saves[k], clears[k] = {}, {}, {}, {}
		local capacity = LoadoutLogic.MAX[kind]
		local rows = math.ceil((if side then LoadoutLogic.MAX.base else capacity) / cols)
		local area = rows * (B + G) - G
		local height = 4 + extra + B + G + area + 4 + captionHeight + 6 + B + 8
		local columns = math.min(cols, capacity)
		local size = B
		local step = size + G
		local start = math.floor((inner - (columns * step - G)) / 2)
		for i = 1, LoadoutLogic.SETS do
			local left, top = x + G, y + 4
			local bw = if stacked
				then math.floor((inner - 2 * G) / 3)
				else math.min(100, math.floor((inner - 60 - 3 * G) / 3))
			local title =
				rect(left, top, if stacked then inner else inner - 3 * (bw + G), if stacked then header else B)
			top += extra
			sets[k][i] = rect(left + inner - 3 * bw - 2 * G, top, bw, B)
			saves[k][i] = rect(left + inner - 2 * bw - G, top, bw, B)
			clears[k][i] = rect(left + inner - bw, top, bw, B)
			local tiles = {}
			local ty = top + B + G
			local inset = math.floor((area + G - math.ceil(capacity / columns) * (size + G)) / 2)
			for j = 1, capacity do
				local col, row = (j - 1) % columns, math.floor((j - 1) / columns)
				tiles[j] = rect(left + start + col * step, ty + inset + row * step, size, size)
			end
			local caption = rect(left, ty + area + 4, inner, captionHeight)
			local effects = rect(left, caption.y + caption.h + 6, inner, B)
			cards[k][i] =
				{ box = rect(x, y, width, height), title = title, tiles = tiles, caption = caption, effects = effects }
			y += height + G
		end
		bottomY = math.max(bottomY, y)
	end
	return {
		form = if side then "row" else "column",
		labels = labels,
		cards = cards,
		sets = sets,
		saves = saves,
		clears = clears,
		canvas = math.max(h, bottomY - G + 4),
	}
end

-- The effects list docks in the free margin. With no margin it opens over the card.
function CollectionLayout.effectPanel(screenW: number, cardW: number, cardH: number)
	local room = math.floor((screenW - cardW) / 2) - 24
	local dock = room >= 178
	local width = if dock then math.min(room, 252) else math.min(336, cardW - 16)
	local height = math.min(336, cardH - 16)
	local header = cardW >= 612
	return {
		dock = dock,
		reserve = if dock or header then 0 else B + G,
		open = if header then rect(cardW - 172, 8, 104, B) else rect(16, 64, cardW - 32, B),
		list = rect(if dock then cardW + G else (cardW - width) / 2, (cardH - height) / 2, width, height),
	}
end

-- The widest species word at TITLE_SMALL (0 without `ref.words`).
local function widestRefWord(ref: Reference, measure: Measure): number
	local best = 0
	local words: { string } = ref.words or {}
	for _, word in words do
		best = math.max(best, (measure(word, 1e5, CollectionLayout.TITLE_SMALL)))
	end
	return best
end

local function paneShows(
	w: number,
	h: number,
	cols: number,
	ref: Reference,
	measure: Measure,
	widest: number,
	slots: number?,
	cellW: number?
): boolean
	local L = CollectionLayout.panel(w, h, { form = { page = false, cols = cols, cellW = cellW }, slots = slots })
	local pane = L.pane
	if not pane or L.cols < cols then
		return false
	end
	local D = CollectionLayout.detail(pane.w, pane.h, false)
	if widest > D.title.w - CollectionLayout.WRAP_SLACK then
		return false -- a species name would end in an ellipsis
	end
	local S = CollectionLayout.stats(D, ref.title, ref.chips, ref.values, measure, ref.chipExtra)
	return CollectionLayout.linesShown(S) >= CollectionLayout.PANE_LINES
end

-- Whether the side pane with `cols` card columns shows the reference pet's chips and PANE_LINES stat
-- lines without scrolling and fits every species word in the name at TITLE_SMALL (`slots`: the owned
-- follow slots, the strip's tiles; 1 when nil).
function CollectionLayout.paneShows(
	w: number,
	h: number,
	cols: number,
	ref: Reference,
	measure: Measure,
	slots: number?
): boolean
	return paneShows(w, h, cols, ref, measure, widestRefWord(ref, measure), slots)
end

-- The form for a body of w x h (single mode decides for both modes, so release mode does not move
-- the list; measured with a one-row toolbar and no filter chips): the side pane with the most card
-- columns that `paneShows` allows, measured with `measure`; else the page with Back. Spec rev 152:
-- then the widest cards (CELL_W up to CELL_WIDE_MAX, in CELL_STEP steps) that still leave the pane
-- showing, so the room the pane does not need goes to whole pet names.
function CollectionLayout.choose(w: number, h: number, ref: Reference, measure: Measure, slots: number?): Form
	local L = CollectionLayout.panel(w, h, { slots = slots })
	if not L.wide then
		return { page = true }
	end
	local widest = widestRefWord(ref, measure)
	for cols = math.min(3, L.cols), 1, -1 do
		if paneShows(w, h, cols, ref, measure, widest, slots) then
			local cw = CollectionLayout.CELL_WIDE_MAX
			while cw > CollectionLayout.CELL_W do
				if paneShows(w, h, cols, ref, measure, widest, slots, cw) then
					return { page = false, cols = cols, cellW = cw }
				end
				cw -= CollectionLayout.CELL_STEP
			end
			return { page = false, cols = cols, cellW = CollectionLayout.CELL_W }
		end
	end
	return { page = true }
end

return CollectionLayout
