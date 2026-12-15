--!strict
-- Catch cards share the HUD's real band, including a folded boost tooltip.
-- Portrait frames here include the space lost to the top and home bars.
local Shared = game:GetService("ReplicatedStorage").Shared
local Hud = require(Shared.Logic.HudLayout)
local Reveal = require(Shared.Logic.RevealLayout)
local Shop = require(Shared.Logic.ShopLogic)
local Tip = require(Shared.Logic.ChipTip)
local Sizes = require(Shared.Logic.UiSizes)
local Bestiary = require(Shared.Logic.BestiaryLayout)
local Variants = require(Shared.Config.Variants)

local NOW = 20833 * 86400
local FRAMES = {
	{ 320, 490 },
	{ 320, 489 },
	{ 320, 510 },
	{ 320, 548 },
	{ 375, 589 },
	{ 390, 677 },
	{ 390, 705 },
	{ 414, 760 },
	{ 666, 316 },
	{ 705, 280 },
	{ 685, 280 },
	{ 750, 323 },
	{ 832, 361 },
}
local BAR, LEFT = 58, 208
local GAP = 12

-- Same text estimate as ChipTip.spec. The folded list may use several lines.
local function tipBottom(l: Hud.Layout, row: Hud.BoostRow, text: string): number
	local box = row.box
	local chip = assert(row.more, "No folded chip to anchor the tip")
	local w = math.min(Tip.maxWidth(l), 20 + (utf8.len(text) or #text) * 0.55 * 18)
	local h = Sizes.estimate(text, 18, w - 20, false) + 16
	local _, y, room = Tip.placeIn(l, chip, box, w, h)
	if room and room < w then
		h = Sizes.estimate(text, 18, room - 20, false) + 16
		_, y = Tip.placeIn(l, chip, box, room, h)
	end
	return math.max(box.y + box.h, y + h)
end

local function statusBottom(l: Hud.Layout, bottom: number): number
	if not l.portrait then
		return bottom
	end
	local room = Hud.stripRoom(l, -LEFT, BAR, bottom)
	local strip = Hud.topStrip(l.w - LEFT, BAR, room)
	local count = strip.chipsFit or 0
	if not strip.chipsStack or not strip.chipsShown or count == 0 then
		return bottom
	end
	return strip.chipsY + strip.chipHeight / 2 + (count - 1) * (strip.chipHeight + strip.gap) - BAR
end

local function check(l: Hud.Layout, bottom: number, graded: boolean)
	local card, r, clear, held = Reveal.place(l, graded, bottom)
	local tag = `{l.w}x{l.h} grade={graded} band={bottom}`
	local rank, _, look = Reveal.radiant(card)
	assert(rank.w >= 112 and look.w >= 80, `{tag} rarity widths {rank.w}, {look.w} in {card.rarity.w}px`)
	assert(not l.portrait or card.columns == 1, tag)
	assert(r.y + r.h <= l.h - Reveal.EDGE + 1e-6, tag)
	assert(r.y >= l.coinsTop + l.coinsHeight + GAP - 1e-6, tag)
	assert(held or r.y >= bottom + GAP - 1e-6, `{tag} visible tip overlaps`)
	if held and l.portrait and bottom > l.coinsTop + l.coinsHeight then
		-- A boost hold lets both status chips move back under the coins.
		assert(r.y >= statusBottom(l, l.coinsTop + l.coinsHeight) + GAP - 1e-6, tag)
	end
	for _, button in l.lead do
		assert(Hud.distance(r, button) >= GAP - 1e-6, `{tag} top-strip button overlaps`)
	end
	if clear then
		for _, button in l.rail do
			assert(Hud.distance(r, button) >= GAP - 1e-6, tag)
		end
		for _, zone in l.reserved do
			assert(not Hud.overlaps(r, zone), tag)
		end
	end
end

return function(t: any)
	t.test("Bestiary detail boxes stay separate for a hidden card and six looks with all sections", function()
		-- Exercise the real page search with fixed section heights. Actual font wrapping
		-- still requires TextService in Play. The caller retries trial pages at size 13.
		local heights: { [string]: number } = { Size = 54, Notes = 78, Collection = 112, Habitat = 134 }
		local frames = table.clone(FRAMES)
		table.insert(frames, { 1365, 710 })
		table.insert(frames, { 1919, 1021 })
		t.expect(#Variants.ids).toBe(6)
		for _, dev in frames do
			local w, h = dev[1], dev[2]
			local touch = w < 1000
			local l = Hud.compute({ w = w, h = h, scale = Hud.scaleFor(w, h, touch, false), touch = touch })
			local panel = Hud.cardRect(l)
			local layout = Bestiary.compute(math.min(1160, l.w - 24) - 32, panel.h - 80)
			local detail = layout.detail
			assert(detail.x >= layout.list.x + layout.list.w + Bestiary.GAP, "Picker overlaps entry")
			for _, found in { false, true } do
				local page = Bestiary.page(
					detail.w,
					detail.h,
					if found then #Variants.ids else 0,
					found,
					found,
					function(key)
						return if found then heights[key] else 0
					end
				)
				local tag = `{w}x{h} found={found}`
				assert(page.scale > 0 and page.w * page.scale <= detail.w and page.h * page.scale <= detail.h, tag)
				if not found then
					assert(page.looks.h == 0 and page.preview.w == page.w and page.preview.h == page.h, tag)
					continue
				end
				local boxes =
					{ page.preview, page.looks, page.chip, page.sizes, page.notes, page.records, page.habitat }
				for i, a in boxes do
					assert(a.x >= 0 and a.y >= 0 and a.w > 0 and a.h > 0, tag)
					assert(a.x + a.w <= page.w and a.y + a.h <= page.h, tag)
					for j = 1, i - 1 do
						assert(not Hud.overlaps(a, boxes[j]), `{tag} boxes {i} and {j} overlap`)
					end
				end
			end
		end
	end)

	t.test("HUD-01 folded boost tips leave catch cards readable and clear of active controls", function()
		local chips = Shop.boostChips({
			now = NOW,
			restricted = true,
			boosts = { heatUntil = NOW + 900, incomeUntil = NOW + 1800 },
			festivalUntil = NOW + 900,
			festivalBy = "AVeryLongDisplayName",
			coreWarmthUntil = NOW + 222,
			activeUntil = NOW + 60,
		})
		t.expect(#chips).toBe(5)
		local folded = 0
		for _, dev in FRAMES do
			local w, h = dev[1], dev[2]
			local l = Hud.compute({ w = w, h = h, scale = 1, touch = true, lead = Hud.leadCount(w - LEFT) })
			local st = Hud.stats(l, Hud.statWidest("coins", l), Hud.statWidest("heat", l), true)
			local widths = {}
			for _, c in chips do
				table.insert(widths, 40 + (utf8.len(c.text) or #c.text) * 0.55 * Hud.COMPACT_TEXT)
				local row = Hud.boostRow(l, widths, st.boostTop)
				for _, graded in { false, true } do
					check(l, statusBottom(l, row.box.y + row.box.h), graded)
				end
				if row.more then
					local names = {}
					for i = row.shown + 1, #widths do
						table.insert(names, chips[i].text)
					end
					local bottom = statusBottom(l, tipBottom(l, row, table.concat(names, ", ")))
					for _, graded in { false, true } do
						check(l, bottom, graded)
					end
					folded += 1
				end
			end
		end
		t.expect(folded > 0).toBe(true)
	end)

	t.test("Keep a folded list visible when a one-column card fits below it", function()
		local l = Hud.compute({ w = 320, h = 490, scale = 1, touch = true, lead = Hud.leadCount(320 - LEFT) })
		local card, r, _, held = Reveal.place(l, false, 190)
		t.expect(held).toBe(false)
		t.expect(r.y >= 190 + GAP).toBe(true)
		t.expect(card.name.w).toBe(264)
		local _, _, _, covered = Reveal.place(l, false, 226)
		t.expect(covered).toBe(true)
	end)

	t.test("A portrait reveal clears Settings even when the rest of the rail hides", function()
		for _, h in { 489, 490, 510, 548 } do
			local l = Hud.compute({ w = 320, h = h, scale = 1, touch = true, lead = Hud.leadCount(320 - LEFT) })
			t.expect(#l.lead).toBe(1)
			for _, graded in { false, true } do
				check(l, l.coinsTop + l.coinsHeight, graded)
				check(l, statusBottom(l, l.coinsTop + l.coinsHeight), graded)
			end
		end
	end)
end
