--!strict
-- The trade window's layout (GAME_SPEC §8 Trade window, spec rev 53 window rules; TRD-01). Pure and
-- in logical px on the HUD panel card (HudLayout.card), so tests/TradeLayout.spec checks every HUD
-- device frame offline. The window: the title row with the close button (cancels the trade); two
-- offer sections (yours, theirs), each a header line and a grid of 6 square cells (the pet model,
-- its stars, its Spark grade and, when a cell is large enough, its name); an actions area with a
-- status line (the tapped pet, Ready states, the countdown) and the Ready and Confirm buttons. The
-- picker (adding your pets) reuses the sections' area as a scrolling grid and the actions area for
-- the count and Done.
--
-- The arrangement is chosen per frame for the largest cells: sections side by side or stacked,
-- actions in a bottom bar or a right column, a 3 x 2, 2 x 3 or 6 x 1 grid. Every cell and button is at
-- least 48 px (touch floor) with 12 px gaps (§8), and text is at least 18 px on phones.

local UiSizes = require(script.Parent.UiSizes)

local TradeLayout = {}

type Rect = UiSizes.Rect

TradeLayout.CELLS = 6
TradeLayout.MIN_CELL = 48 -- touch floor
TradeLayout.NAME_CELL = 84 -- cells this large show the pet's name under the model
TradeLayout.HEADER_LINE = 24 -- a section's header text line
TradeLayout.HEADER_GAP = 6
TradeLayout.BUTTON_W = 132 -- Ready / Confirm / Done ("Not ready" at 20 px fits with padding)
TradeLayout.COLUMN_W = 150 -- the actions column when it stands at the right
TradeLayout.PICK_CELL_MAX = 96
TradeLayout.STATUS_MIN = 120 -- the status line beside the buttons; narrower bars put it above them
TradeLayout.STATUS_ROW = 28 -- the status line's height when it has its own row

export type Section = {
	header: Rect,
	cells: { Rect }, -- 6, in offer order
	area: Rect, -- the section's whole box
}

export type Layout = {
	w: number,
	h: number,
	compact: boolean,
	textSize: number, -- section headers, status line, names
	buttonText: number,
	title: Rect,
	titleSize: number,
	close: Rect,
	mine: Section,
	theirs: Section,
	sections: Rect, -- both sections' box (the picker draws its grid here)
	status: Rect, -- the status line
	ready: Rect,
	confirm: Rect,
	done: Rect, -- the picker's Done (in Ready's place)
	count: Rect, -- the picker's "n / 6" (in the status line's place)
	cell: number,
	names: boolean,
	arrangement: string, -- "side" | "stack"
	actions: string, -- "bottom" | "right"
	cols: number,
	rows: number,
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- The largest square cell for `cols` x `rows` cells in a w x h box (12 px gaps).
local function cellFor(w: number, h: number, cols: number, rows: number): number
	local cw = (w - (cols - 1) * UiSizes.GAP) / cols
	local ch = (h - (rows - 1) * UiSizes.GAP) / rows
	return math.floor(math.min(cw, ch))
end

local function section(box: Rect, cell: number, cols: number): Section
	local header = rect(box.x, box.y, box.w, TradeLayout.HEADER_LINE)
	local gridW = cols * cell + (cols - 1) * UiSizes.GAP
	local gx = box.x + math.floor((box.w - gridW) / 2)
	local gy = box.y + TradeLayout.HEADER_LINE + TradeLayout.HEADER_GAP
	local cells: { Rect } = {}
	for i = 0, TradeLayout.CELLS - 1 do
		local c, r = i % cols, i // cols
		table.insert(cells, rect(gx + c * (cell + UiSizes.GAP), gy + r * (cell + UiSizes.GAP), cell, cell))
	end
	return { header = header, cells = cells, area = box }
end

type Candidate = {
	arrangement: string,
	actions: string,
	cols: number,
	rows: number,
	cell: number,
	order: number,
}

local GRIDS = { { 3, 2 }, { 2, 3 }, { 6, 1 } }

-- The window layout on a card `w` x `h` (HudLayout.card). `compact`: a phone-sized frame.
function TradeLayout.compute(w: number, h: number, compact: boolean): Layout
	local text = UiSizes.text(compact)
	local pad, gap = UiSizes.PAD, UiSizes.GAP
	local bodyX, bodyY = pad, UiSizes.HEADER
	local bodyW, bodyH = w - 2 * pad, h - UiSizes.HEADER - pad
	local headerH = TradeLayout.HEADER_LINE + TradeLayout.HEADER_GAP
	-- the bottom bar: buttons with the status line beside them, or (narrow) the status row above them
	local narrow = bodyW < 2 * TradeLayout.BUTTON_W + 2 * gap + TradeLayout.STATUS_MIN
	local barH = if narrow then UiSizes.BUTTON + 8 + TradeLayout.STATUS_ROW else UiSizes.BUTTON
	local best: Candidate? = nil
	local order = 0
	for _, actions in { "bottom", "right" } do
		local sw = if actions == "right" then bodyW - TradeLayout.COLUMN_W - gap else bodyW
		local sh = if actions == "bottom" then bodyH - barH - gap else bodyH
		for _, arrangement in { "side", "stack" } do
			for _, g in GRIDS do
				order += 1
				local cols, rows = g[1], g[2]
				local secW = if arrangement == "side" then (sw - gap) / 2 else sw
				local secH = if arrangement == "stack" then (sh - gap) / 2 else sh
				local cell = cellFor(secW, secH - headerH, cols, rows)
				if not best or cell > best.cell then
					best = {
						arrangement = arrangement,
						actions = actions,
						cols = cols,
						rows = rows,
						cell = cell,
						order = order,
					}
				end
			end
		end
	end
	local b = best :: Candidate
	local sw = if b.actions == "right" then bodyW - TradeLayout.COLUMN_W - gap else bodyW
	local sh = if b.actions == "bottom" then bodyH - barH - gap else bodyH
	local boxA: Rect, boxB: Rect
	if b.arrangement == "side" then
		local secW = math.floor((sw - gap) / 2)
		boxA = rect(bodyX, bodyY, secW, sh)
		boxB = rect(bodyX + sw - secW, bodyY, secW, sh)
	else
		local secH = math.floor((sh - gap) / 2)
		boxA = rect(bodyX, bodyY, sw, secH)
		boxB = rect(bodyX, bodyY + sh - secH, sw, secH)
	end
	local cell = math.min(b.cell, TradeLayout.PICK_CELL_MAX * 2)
	local status: Rect, ready: Rect, confirm: Rect
	if b.actions == "bottom" and narrow then
		local y = bodyY + bodyH - UiSizes.BUTTON
		local bw = math.floor((bodyW - gap) / 2)
		ready = rect(bodyX, y, bw, UiSizes.BUTTON)
		confirm = rect(bodyX + bodyW - bw, y, bw, UiSizes.BUTTON)
		status = rect(bodyX, y - 8 - TradeLayout.STATUS_ROW, bodyW, TradeLayout.STATUS_ROW)
	elseif b.actions == "bottom" then
		local y = bodyY + bodyH - UiSizes.BUTTON
		confirm = rect(bodyX + bodyW - TradeLayout.BUTTON_W, y, TradeLayout.BUTTON_W, UiSizes.BUTTON)
		ready = rect(confirm.x - gap - TradeLayout.BUTTON_W, y, TradeLayout.BUTTON_W, UiSizes.BUTTON)
		status = rect(bodyX, y, math.max(0, ready.x - gap - bodyX), UiSizes.BUTTON)
	else
		local x = bodyX + bodyW - TradeLayout.COLUMN_W
		confirm = rect(x, bodyY + bodyH - UiSizes.BUTTON, TradeLayout.COLUMN_W, UiSizes.BUTTON)
		ready = rect(x, confirm.y - gap - UiSizes.BUTTON, TradeLayout.COLUMN_W, UiSizes.BUTTON)
		status = rect(x, bodyY, TradeLayout.COLUMN_W, math.max(0, ready.y - gap - bodyY))
	end
	local titleRect = UiSizes.titleRect(w)
	return {
		w = w,
		h = h,
		compact = compact,
		textSize = text.caption,
		buttonText = text.button,
		title = titleRect,
		titleSize = text.title,
		close = UiSizes.closeRect(w),
		mine = section(boxA, cell, b.cols),
		theirs = section(boxB, cell, b.cols),
		sections = rect(bodyX, bodyY, sw, sh),
		status = status,
		ready = ready,
		confirm = confirm,
		done = ready,
		count = status,
		cell = cell,
		names = cell >= TradeLayout.NAME_CELL,
		arrangement = b.arrangement,
		actions = b.actions,
		cols = b.cols,
		rows = b.rows,
	}
end

-- The picker grid inside `area` (the sections' box): square cells of at most PICK_CELL_MAX px, at
-- least the touch floor, 12 px gaps, as many columns as fit. Returns (cell, cols).
function TradeLayout.pickGrid(area: Rect): (number, number)
	local gap = UiSizes.GAP
	local cols = math.max(1, math.floor((area.w + gap) / (TradeLayout.PICK_CELL_MAX + gap)))
	local cell = math.floor((area.w - (cols - 1) * gap) / cols)
	while cell > TradeLayout.PICK_CELL_MAX do
		cols += 1
		cell = math.floor((area.w - (cols - 1) * gap) / cols)
	end
	return math.max(TradeLayout.MIN_CELL, cell), cols
end

export type Picker = {
	cell: number,
	cols: number,
	pets: { Rect },
	none: Rect?,
	h: number,
}

function TradeLayout.picker(area: Rect, pets: number): Picker
	local cell, cols = TradeLayout.pickGrid(area)
	local gap = UiSizes.GAP
	local petRects: { Rect } = {}
	for i = 1, pets do
		local c, r = (i - 1) % cols, (i - 1) // cols
		table.insert(petRects, rect(c * (cell + gap), r * (cell + gap), cell, cell))
	end
	local rows = math.max(1, math.ceil(pets / cols))
	local none = if pets == 0 then rect(0, 0, area.w, cell) else nil
	return { cell = cell, cols = cols, pets = petRects, none = none, h = rows * (cell + gap) - gap }
end

export type PickerTabs = { pets: Rect, vouchers: Rect, body: Rect }

function TradeLayout.pickerTabs(area: Rect): PickerTabs
	local gap, button = UiSizes.GAP, UiSizes.BUTTON
	local half = (area.w - gap) / 2
	local y = math.max(area.y, UiSizes.CLOSE_INSET + UiSizes.CLOSE + gap)
	local bodyY = y + button + gap
	return {
		pets = rect(area.x, y, half, button),
		vouchers = rect(area.x + half + gap, y, half, button),
		body = rect(area.x, bodyY, area.w, area.y + area.h - bodyY),
	}
end

export type VoucherRow = { box: Rect, minus: Rect, plus: Rect, title: Rect, available: Rect, offered: Rect }

function TradeLayout.voucherRows(width: number, count: number): ({ VoucherRow }, number)
	local button, gap = UiSizes.BUTTON, UiSizes.GAP
	-- The landscape picker is only 61 px high on a short phone. Keep both
	-- counters and the complete touch targets on its first visible row.
	local inline = width >= 480
	local inset = 8
	local rowH = if inline then button + 12 else 120
	local left = width - inset - 2 * button - gap
	local top = if inline then (rowH - button) / 2 else rowH - inset - button
	local info = if inline then left - gap - 116 - gap - 56 else width - 64
	local rows = {}
	for i = 1, count do
		table.insert(rows, {
			box = rect(0, (i - 1) * (rowH + gap), width, rowH),
			minus = rect(left, top, button, button),
			plus = rect(width - inset - button, top, button, button),
			title = rect(56, if inline then 4 else 8, info, 26),
			available = rect(56, if inline then 30 else 36, info, 24),
			offered = if inline then rect(left - gap - 116, top, 116, button) else rect(8, top, left - 16, button),
		})
	end
	return rows, math.max(button, count * (rowH + gap) - gap)
end

-- A one-way offer has no incoming cards. Use the room above Ready for its warning.
function TradeLayout.giftWarning(layout: Layout): Rect
	local h = 24
	local w = if layout.actions == "right" then layout.ready.w else math.max(layout.ready.w, 192)
	if layout.actions == "right" then
		h = 44 -- the warning may use two lines in the 150 px action column
	end
	local y = layout.ready.y - UiSizes.GAP - h
	local left = UiSizes.PAD
	local lastMine = layout.mine.cells[TradeLayout.CELLS]
	if layout.actions == "bottom" and layout.arrangement == "side" and y < lastMine.y + lastMine.h then
		left = math.min(layout.theirs.area.x, layout.w - UiSizes.PAD - w)
	end
	local x = math.clamp(layout.ready.x + (layout.ready.w - w) / 2, left, layout.w - UiSizes.PAD - w)
	return rect(x, y, w, h)
end

function TradeLayout.incomingNoteTop(offer: Section, slots: number): number
	local first = offer.cells[1]
	local last = offer.cells[math.clamp(slots, 1, #offer.cells)]
	return last.y - first.y + last.h + UiSizes.GAP
end

-- The marks on a pet cell `cell` px square (Studio 2026-12-05: on phone cells the Spark plate covered
-- the star badge's count): the Spark plate at the top right; the star badge (`starW` px, PetDisplay
-- `dress`) at the top left when both fit one row MARK_INSET apart, else under the plate's row at the
-- left. Two rows take 4 + 22 + 4 + 24 = 54 px; window and picker cells are 57 px or more on every
-- frame (tests/TradeLayout.spec).
TradeLayout.MARK_INSET = 4
TradeLayout.STAR_H = 24 -- the star badge in a cell (PetDisplay.dress)
TradeLayout.SPARK_H = 22 -- the Spark plate in a cell (TradeController)

function TradeLayout.marks(cell: number, starW: number, sparkW: number): { star: Rect, spark: Rect }
	local m = TradeLayout.MARK_INSET
	local spark = rect(cell - sparkW - m, m, sparkW, TradeLayout.SPARK_H)
	local star = rect(m, m, starW, TradeLayout.STAR_H)
	if star.x + star.w + m > spark.x then
		star = rect(m, spark.y + spark.h + m, starW, TradeLayout.STAR_H)
	end
	return { star = star, spark = spark }
end

-- The request card (popup tier): title line, the expiry bar, Accept and Decline side by side.
export type RequestLayout = {
	w: number,
	h: number,
	title: Rect,
	bar: Rect,
	accept: Rect,
	decline: Rect,
	textSize: number,
}

function TradeLayout.request(frameW: number, compact: boolean): RequestLayout
	local w = UiSizes.width("popup", frameW, compact)
	local pad, gap = UiSizes.PAD, UiSizes.GAP
	local text = UiSizes.text(compact)
	local titleH = math.max(UiSizes.BUTTON, text.body + 2 * UiSizes.LINE_PAD)
	local title = rect(pad, pad, w - 2 * pad, titleH)
	local bar = rect(pad, title.y + titleH + 8, w - 2 * pad, 6)
	local bw = math.floor((w - 2 * pad - gap) / 2)
	local y = bar.y + bar.h + gap
	local accept = rect(pad, y, bw, UiSizes.BUTTON)
	local decline = rect(w - pad - bw, y, bw, UiSizes.BUTTON)
	return {
		w = w,
		h = y + UiSizes.BUTTON + pad,
		title = title,
		bar = bar,
		accept = accept,
		decline = decline,
		textSize = text.body,
	}
end

return TradeLayout
