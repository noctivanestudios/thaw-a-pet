--!strict
-- Bestiary panel layout (GAME_SPEC §4 Bestiary, §8; ALB-01, CNT-02): pure rects in the panel body's
-- logical px, so tests/Cnt02.spec can pin them on the HUD device frames. BestiaryController places its
-- frames from these numbers.
-- * Keep both panels visible. Short screens share the title line with progress.
--   Tall phones have a compact icon list, desktops have full named rows.
-- * The look swatches (CNT-02, owner 2026-12-04: "if you've caught a colour, you should be able to
--   switch the Bestiary preview to it"): one per variant, SWATCH px (the §8 touch floor, 48), GAP apart,
--   in one row when it fits the lines' width, else wrapped; RING px around each for the selected ring,
--   which stays inside the row and inside the gap. Rev 81: at research level 4 every swatch carries its
--   variant's chance under it; each swatch and its chance form a cell CELL_W px wide, cells GAP apart.
-- * The silhouette of an unfound species (rev 81, research level 1): its normal-look shape in one flat
--   dark colour, drawn unlit, so no colour, eye, pattern, glow or variant shows (`silhouetteLook`,
--   SILHOUETTE), on a light panel tinted by its zone (`silhouetteBackdrop`, at least MIN_CONTRAST).

local Theme = require(script.Parent.Parent.Theme)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Variants = require(script.Parent.Parent.Config.Variants)
local PetLook = require(script.Parent.PetLook)

local BestiaryLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Header = { h: number, count: Rect, bonus: Rect, bar: Rect, next: Rect }
export type Layout = {
	wide: boolean,
	header: number, -- header height
	head: Header, -- the header's parts (headerParts)
	list: Rect,
	detail: Rect,
	inline: boolean,
	headerScale: number,
	headerWidth: number,
}
export type Swatches = { rects: { Rect }, labels: { Rect }?, h: number }

BestiaryLayout.GAP = 12
BestiaryLayout.SCROLLBAR = 6
BestiaryLayout.RAIL = 60 + BestiaryLayout.SCROLLBAR + 4
BestiaryLayout.SWATCH = 48 -- the §8 touch target floor (48 px; was 44, Codex audit B15a)
BestiaryLayout.RING = 4 -- the selected ring's reach outside a swatch (< GAP / 2: neighbours stay apart)
-- rev 81: a swatch with its chance under it ("87.10%" in TEXT px fits CELL_W). Rev 147 (SCAR-06): 80, so
-- the Radiant swatch's source "Great Ice" fits too (76.9 px in Builder Sans Bold at 18 px, measured from
-- the font's advance widths; was 72)
BestiaryLayout.CELL_W = 80
BestiaryLayout.LABEL_H = 22
BestiaryLayout.LABEL_GAP = 4 -- between the ring's lower edge and the chance
BestiaryLayout.TEXT = 18 -- the §8 phone text floor

-- The silhouette (rev 81): parts in `color`, the ViewportFrame lit by `ambient` only (no directional
-- light), so every face renders exactly `color`; the panel behind it is `backdrop` moved `zoneTint`
-- toward the zone's ground colour.
BestiaryLayout.SILHOUETTE = {
	color = Theme.world.silhouette,
	ambient = Color3.new(1, 1, 1),
	light = Color3.new(0, 0, 0),
	backdrop = Theme.palette.frost,
	zoneTint = 0.25,
}
BestiaryLayout.MIN_CONTRAST = 4.5 -- silhouette against its panel (WCAG ratio)

-- The header's height: 40 (count and bar); 30 on narrow bodies (40 when the bar goes under the count,
-- `headerParts`). Rev 151 (owner: the Ember mechanic is removed): no Ember chip row under the bar.
function BestiaryLayout.header(wide: boolean): number
	return if wide then 40 else 30
end

-- The header's parts (Studio 2026-12-05: on the 667x375 phone the completion bar ran over the bonus
-- text "+2% income"). `bonusW` is the bonus text's measured width at TEXT px (0 or nil: none).
-- * Wide: the count and the bonus text on one ROW_H row, the bar under them.
-- * Narrow: the bar between the count and the bonus text, GAP clear of the text; where that leaves it
--   shorter than BAR_MIN it goes under the row instead (the header grows to 40).
BestiaryLayout.COUNT_W = 170 -- "151 / 151 found" in the 22 px display font (fits 3-digit counts)
BestiaryLayout.ROW_H = 26
BestiaryLayout.BAR_H = 6
BestiaryLayout.BAR_MIN = 48
-- The next milestone's line (§4 Bestiary header, ALB-01-AC8; G2 judge 2026-12-10): under the count, bar and
-- bonus, NEXT_GAP below them, NEXT_H per line at TEXT px; two lines where the measured text is wider than
-- the header (the 320 px phone), none without a next milestone (`nextW` 0 or nil).
BestiaryLayout.NEXT_H = 22
BestiaryLayout.NEXT_GAP = 4

local function measuredWidth(v: number?): number
	return math.ceil(math.max(0, if type(v) == "number" and v == v then v else 0))
end

local function withNext(H: Header, w: number, nextW: number?): Header
	local nw = measuredWidth(nextW)
	if nw <= 0 then
		H.next = { x = 0, y = H.h, w = w, h = 0 }
		return H
	end
	local lines = if nw <= w then 1 else 2
	local y = H.h + BestiaryLayout.NEXT_GAP
	H.next = { x = 0, y = y, w = w, h = lines * BestiaryLayout.NEXT_H }
	H.h = y + lines * BestiaryLayout.NEXT_H
	return H
end

function BestiaryLayout.headerParts(w: number, wide: boolean, bonusW: number?, nextW: number?): Header
	local G, CW, RH, BH = BestiaryLayout.GAP, BestiaryLayout.COUNT_W, BestiaryLayout.ROW_H, BestiaryLayout.BAR_H
	local count = { x = 0, y = 0, w = CW, h = RH }
	local none = { x = 0, y = 0, w = 0, h = 0 }
	if wide then
		local bonus = { x = CW + 6, y = 0, w = math.max(0, w - CW - 6), h = RH }
		local bar = { x = 0, y = 32, w = w, h = BH }
		return withNext(
			{ h = BestiaryLayout.header(true), count = count, bonus = bonus, bar = bar, next = none },
			w,
			nextW
		)
	end
	local bw = math.min(measuredWidth(bonusW), math.max(0, w - CW - G))
	local bonus = { x = w - bw, y = 0, w = bw, h = RH }
	local right = if bw > 0 then bonus.x - G else w
	if right - CW >= BestiaryLayout.BAR_MIN then
		return withNext({
			h = BestiaryLayout.header(false),
			count = count,
			bonus = bonus,
			bar = { x = CW, y = (RH - BH) / 2, w = right - CW, h = BH },
			next = none,
		}, w, nextW)
	end
	return withNext(
		{ h = 40, count = count, bonus = bonus, bar = { x = 0, y = 32, w = w, h = BH }, next = none },
		w,
		nextW
	)
end

-- The layout of a body `w` x `h`; `bonusW`, `nextW`: the header's bonus and next-milestone text widths
-- (`headerParts`).
function BestiaryLayout.compute(w: number, h: number, bonusW: number?, nextW: number?): Layout
	local G = BestiaryLayout.GAP
	local wide = w >= 804 and h >= 360
	local inline = not wide and w >= 446 and h < 410
	local space = if inline then math.floor((w - 66) * 0.55) else w
	local headerWidth = math.max(if inline then 440 else 382, space, math.min(measuredWidth(nextW), 470))
	local head = BestiaryLayout.headerParts(headerWidth, wide, bonusW, nextW)
	local scale = math.min(1, space / headerWidth, if inline then 48 / head.h else 1)
	local top = if inline then 0 else math.ceil(head.h * scale) + 8
	local listW = if wide then math.floor(math.clamp(w * 0.285, 252, 324)) else BestiaryLayout.RAIL
	local dx = listW + G
	return {
		wide = wide,
		inline = inline,
		headerScale = scale,
		headerWidth = headerWidth,
		header = head.h,
		head = head,
		list = { x = 0, y = top, w = listW, h = h - top },
		detail = { x = dx, y = top, w = w - dx, h = h - top },
	}
end

-- `n` swatches in a row `width` px wide: as many per row as fit (at least one), GAP apart, each RING
-- px clear of the row's edges for the selected ring; `h` is the row's height. `labelled` (rev 81, L4):
-- each swatch is centred at the top of a CELL_W cell with its chance (`labels`) under its ring, and the
-- cells are GAP apart.
function BestiaryLayout.swatches(width: number, n: number, labelled: boolean?): Swatches
	local S, G, R = BestiaryLayout.SWATCH, BestiaryLayout.GAP, BestiaryLayout.RING
	local cw = if labelled then BestiaryLayout.CELL_W else S
	local ch = if labelled then S + R + BestiaryLayout.LABEL_GAP + BestiaryLayout.LABEL_H else S
	local per = math.max(1, math.min(n, math.floor((width - 2 * R + G) / (cw + G))))
	local rects: { Rect } = {}
	local labels: { Rect } = {}
	for i = 1, n do
		local col, row = (i - 1) % per, (i - 1) // per
		local x, y = R + col * (cw + G), R + row * (ch + G)
		table.insert(rects, { x = x + (cw - S) / 2, y = y, w = S, h = S })
		if labelled then
			local ly = y + S + R + BestiaryLayout.LABEL_GAP
			table.insert(labels, { x = x, y = ly, w = cw, h = BestiaryLayout.LABEL_H })
		end
	end
	local rows = math.max(1, math.ceil(n / per))
	return { rects = rects, labels = if labelled then labels else nil, h = 2 * R + rows * ch + (rows - 1) * G }
end

-- Silhouette ---------------------------------------------------------------------------------------

-- The look of an unfound species' silhouette: the "bestiary" view of its normal look with one flat
-- dark tint (PetBuilder's tint path: every part SILHOUETTE.color, SmoothPlastic, opaque, no
-- reflectance, glow or sparkle) and no badge. It takes no variant, so it cannot show one.
function BestiaryLayout.silhouetteLook(speciesId: string): PetLook.Look?
	local look = PetLook.describe({ sp = speciesId, sz = 1, va = "normal", stars = 1 }, "bestiary")
	if not look then
		return nil
	end
	look.variant = "normal"
	look.palette = Variants.byId.normal
	look.tint = BestiaryLayout.SILHOUETTE.color
	look.sparkle = nil
	look.badge = 0
	return look
end

-- The panel behind a silhouette: light frost tinted toward its zone's ground (the zone is revealed
-- with the silhouette); plain frost for an unknown zone.
function BestiaryLayout.silhouetteBackdrop(biomeId: string?): Color3
	local SIL = BestiaryLayout.SILHOUETTE
	local b = if biomeId then Biomes.byId[biomeId] else nil
	return if b then SIL.backdrop:Lerp(b.palette.ground, SIL.zoneTint) else SIL.backdrop
end

-- WCAG contrast ratio of two colours (1..21).
function BestiaryLayout.contrast(a: Color3, b: Color3): number
	local function lum(c: Color3): number
		local function lin(v: number): number
			return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
	end
	local la, lb = lum(a), lum(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- A single page. The model and both sizes stay together. Favour a single
-- row of looks on landscape phones and put the looks under the model on desktop.
export type Page = {
	scale: number,
	w: number,
	h: number,
	preview: Rect,
	chip: Rect,
	sizes: Rect,
	looks: Rect,
	notes: Rect,
	records: Rect,
	habitat: Rect,
}

function BestiaryLayout.page(
	width: number,
	height: number,
	count: number,
	labelled: boolean,
	owned: boolean,
	measure: (string, number) -> number,
	trial: boolean?
): Page
	local portrait = width < height * 0.88
	local desktop = not portrait and height >= 410 and width >= 610
	local scale = 1
	local function compute(s: number): (Page, number)
		local w, h = math.floor(width / s), math.floor(height / s)
		local left = if portrait
			then math.floor(w * 0.38)
			elseif desktop then math.max(272, math.floor(w * 0.37))
			else math.floor(w * 0.245)
		local looksW = if desktop then math.min(left, if labelled then 272 else 176) else w
		local looksH = if count == 0
			then 0
			elseif desktop then BestiaryLayout.swatches(looksW, count, labelled).h
			else if portrait then math.ceil(116 / s) elseif w < 510 then 116 else 56
		local foot = if looksH > 0 then looksH + (if desktop then 8 else 4) else 0
		local chipH = if owned then 32 else 0
		local metaW = if portrait then w - left - 12 else left
		local metaX = if portrait then left + 12 else 0
		local sizesH = measure("Size", metaW)
		local metaH = chipH + (if sizesH > 0 then sizesH + 6 else 0)
		local minModel = if portrait then math.max(if height < 430 then 74 else 106, metaH) else 86 + metaH
		local tx = if portrait then 0 else left + 12
		local tw = w - tx
		local y = if portrait then minModel + 8 else 0
		local gap = if desktop then 12 else 3
		local function section(key: string): Rect
			local size = measure(key, tw)
			local r = { x = tx, y = y, w = tw, h = size }
			if size > 0 then
				y += size + gap
			end
			return r
		end
		local notes, records, habitat = section("Notes"), section("Collection"), section("Habitat")
		local textH = math.max(0, y - gap)
		local required = math.max(minModel + foot, textH + (if desktop then 0 else foot))
		local unknown = count == 0 and not owned and sizesH == 0 and notes.h + records.h + habitat.h == 0
		local ph = if unknown then h elseif portrait then minModel else h - foot - metaH
		local my = if portrait then 0 else ph + 4
		local shift = math.floor(math.max(0, h - (if desktop then 0 else foot) - textH) / 2)
		for _, r in { notes, records, habitat } do
			r.y += shift
		end
		return {
			w = w,
			h = h,
			scale = s,
			preview = { x = 0, y = 0, w = if unknown then w else left, h = ph },
			chip = { x = metaX, y = my, w = metaW, h = chipH },
			sizes = { x = metaX, y = my + chipH + 2, w = metaW, h = sizesH },
			looks = {
				x = if desktop then math.floor((left - looksW) / 2) else 0,
				y = h - looksH,
				w = looksW,
				h = looksH,
			},
			notes = notes,
			records = records,
			habitat = habitat,
		},
			required
	end
	local page, need = compute(scale)
	-- Probe each candidate font once. Only the smallest font needs the scale search.
	if trial and need > page.h then
		page.scale = 0
		return page
	end
	while need > page.h and scale > 0.2 do
		scale *= 0.96
		page, need = compute(scale)
	end
	return page
end

return BestiaryLayout
