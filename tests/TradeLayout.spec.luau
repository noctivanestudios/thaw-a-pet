--!strict
-- TRD-01 UI (GAME_SPEC §8 Trade window, spec rev 53 window rules, owner UI rules): the trade window and
-- the request card on every HUD device frame (the frames of tests/UiSizes.spec, phones to TV). Pure,
-- runs offline: lune run tools/sim/run_specs.luau TradeLayout.spec
-- Checks: everything inside the card; cells and buttons at least 48 px; 12 px or more between any two
-- tappable rects (cells, Ready, Confirm, close); no overlaps; text at least 18 px on phones; the
-- picker grid fits; the request card's buttons follow the same rules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiSizes = require(Shared.Logic.UiSizes) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local TradeLayout = require(Shared.Logic.TradeLayout) :: any

local EPS = 1e-6

local DEVICES: { any } = {
	{ name = "320 px portrait phone", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

local function layoutOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS
end

local function apart(a: any, b: any): number
	local dx = math.max(0, math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w))
	local dy = math.max(0, math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h))
	return math.max(dx, dy)
end

return function(t: any)
	t.test("trade window: cells and buttons >= 48 px, 12 px apart, inside the card, readable on phones", function()
		for _, dev in DEVICES do
			local hud = layoutOf(dev)
			local w, h = HudLayout.card(hud)
			local L = TradeLayout.compute(w, h, hud.compact)
			local function check(what: string, ok: boolean)
				t.expect(`{dev.name} {what}:{ok}`).toBe(`{dev.name} {what}:true`)
			end
			local taps: { { name: string, r: any } } = {
				{ name = "ready", r = L.ready },
				{ name = "confirm", r = L.confirm },
				{ name = "close", r = L.close },
			}
			for i, c in L.mine.cells do
				table.insert(taps, { name = `mine{i}`, r = c })
			end
			for i, c in L.theirs.cells do
				table.insert(taps, { name = `theirs{i}`, r = c })
			end
			for _, tap in taps do
				check(`{tap.name} >= 48`, tap.r.w >= UiSizes.BUTTON - EPS and tap.r.h >= UiSizes.BUTTON - EPS)
				check(`{tap.name} inside`, inside(tap.r, w, h))
			end
			for i = 1, #taps do
				for j = i + 1, #taps do
					local gap = apart(taps[i].r, taps[j].r)
					check(`{taps[i].name}-{taps[j].name} gap {gap}`, gap >= UiSizes.GAP - EPS)
				end
			end
			-- headers and the status line stay clear of every cell and button
			for _, r in { L.mine.header, L.theirs.header, L.status } do
				check("text inside", inside(r, w, h))
				for _, tap in taps do
					check(`text clear of {tap.name}`, apart(r, tap.r) > 0 or r.w == 0 or r.h == 0)
				end
			end
			check("status has room", L.status.w >= 100 and L.status.h >= 24)
			if hud.compact then
				check("phone text >= 18", L.textSize >= 18 and L.buttonText >= 18 and L.titleSize >= 18)
			end
			-- the picker grid in the sections' box
			local cell, cols = TradeLayout.pickGrid(L.sections)
			check("pick cell >= 48", cell >= 48)
			check("pick row fits", cols * cell + (cols - 1) * UiSizes.GAP <= L.sections.w + EPS)
			check("cells are square", L.mine.cells[1].w == L.mine.cells[1].h)
		end
	end)

	t.test("trade window uses room: phones get >= 56 px cells, desktop >= 80 px with names", function()
		for _, dev in DEVICES do
			local hud = layoutOf(dev)
			local w, h = HudLayout.card(hud)
			local L = TradeLayout.compute(w, h, hud.compact)
			local floor = if hud.compact then 56 else 80
			t.expect(`{dev.name} cell {L.cell} >= {floor}:{L.cell >= floor}`)
				.toBe(`{dev.name} cell {L.cell} >= {floor}:true`)
			if not hud.compact then
				t.expect(`{dev.name} names:{L.names}`).toBe(`{dev.name} names:true`)
			end
		end
	end)

	t.test("voucher picker and gift warning fit every trade window", function()
		for _, dev in DEVICES do
			local hud = layoutOf(dev)
			local w, h = HudLayout.card(hud)
			local l = TradeLayout.compute(w, h, hud.compact)
			local tabs = TradeLayout.pickerTabs(l.sections)
			for _, tab in { tabs.pets, tabs.vouchers } do
				assert(tab.w >= UiSizes.BUTTON and tab.h >= UiSizes.BUTTON, dev.name)
				assert(inside(tab, w, h), dev.name)
				assert(apart(tab, l.close) >= UiSizes.GAP - EPS, dev.name)
				assert(apart(tab, tabs.body) >= UiSizes.GAP - EPS, dev.name)
			end
			assert(apart(tabs.pets, tabs.vouchers) >= UiSizes.GAP - EPS, dev.name)
			assert(tabs.body.h >= UiSizes.BUTTON, dev.name)
			local rows, height = TradeLayout.voucherRows(tabs.body.w - 8, 12)
			t.expect(#rows).toBe(12)
			assert(height >= rows[12].box.y + rows[12].box.h, dev.name)
			assert(rows[1].box.h <= tabs.body.h, `{dev.name} clips the initial voucher row at {tabs.body.h}`)
			for _, row in rows do
				assert(inside(row.box, tabs.body.w, height), dev.name)
				for _, label in { row.title, row.available, row.offered } do
					assert(inside(label, row.box.w, row.box.h), dev.name)
					assert(
						not HudLayout.overlaps(label, row.minus) and not HudLayout.overlaps(label, row.plus),
						dev.name
					)
				end
				assert(
					not HudLayout.overlaps(row.title, row.offered)
						and not HudLayout.overlaps(row.available, row.offered),
					dev.name
				)
				assert(apart(row.minus, row.plus) >= UiSizes.GAP - EPS, dev.name)
				for _, b in { row.minus, row.plus } do
					assert(b.w >= UiSizes.BUTTON and b.h >= UiSizes.BUTTON, dev.name)
					assert(inside(b, row.box.w, row.box.h), dev.name)
				end
			end
			local warning = TradeLayout.giftWarning(l)
			assert(inside(warning, w, h), dev.name)
			assert(math.abs(l.ready.y - warning.y - warning.h - UiSizes.GAP) < EPS, dev.name)
			for _, cell in l.mine.cells do
				assert(not HudLayout.overlaps(warning, cell), dev.name)
			end
			local first, last = l.theirs.cells[1], l.theirs.cells[6]
			t.expect(TradeLayout.incomingNoteTop(l.theirs, 1)).toBe(first.h + UiSizes.GAP)
			t.expect(TradeLayout.incomingNoteTop(l.theirs, 6)).toBe(last.y - first.y + last.h + UiSizes.GAP)
		end
	end)

	-- Studio 2026-12-05 (main 14678a3): the star badge read as an empty gold plate. On phone cells the
	-- Spark plate also covered the badge's count; TradeLayout.marks keeps them apart in every cell.
	t.test("cell marks: the star badge and the Spark plate never overlap, inside every cell", function()
		local STAR_W = 36 -- PetDisplay.starBadge at 24 px with one digit (Cnt02.spec)
		for _, dev in DEVICES do
			local hud = layoutOf(dev)
			local w, h = HudLayout.card(hud)
			local L = TradeLayout.compute(w, h, hud.compact)
			local pick = TradeLayout.pickGrid(L.sections)
			for _, cell in { L.cell, pick } do
				local nameH = if cell >= TradeLayout.NAME_CELL then L.textSize + 4 else 0
				-- Spark plates: "F" 22 px up to "S+" 52 (2 x 6 pad, an 11 px mark and its 4 px gap, ~24 text)
				for _, sparkW in { 22, 34, 46, 52 } do
					local M = TradeLayout.marks(cell, STAR_W, sparkW)
					local where = `{dev.name} cell {cell} spark {sparkW}`
					t.expect(`{where} star inside {inside(M.star, cell, cell - nameH)}`)
						.toBe(`{where} star inside true`)
					t.expect(`{where} spark inside {inside(M.spark, cell, cell - nameH)}`)
						.toBe(`{where} spark inside true`)
					local gap = apart(M.star, M.spark)
					t.expect(`{where} apart {gap >= TradeLayout.MARK_INSET - EPS}`).toBe(`{where} apart true`)
				end
			end
		end
		-- the check bites: a 40 px cell cannot hold both, and one row is used where both fit
		local tight = TradeLayout.marks(40, STAR_W, 46)
		t.expect(inside(tight.star, 40, 40) and apart(tight.star, tight.spark) >= 4).toBe(false)
		local roomy = TradeLayout.marks(132, STAR_W, 46)
		t.expect(roomy.star.y).toBe(roomy.spark.y)
	end)

	t.test("request card: popup tier, Accept and Decline 48 px and 12 px apart", function()
		for _, dev in DEVICES do
			local hud = layoutOf(dev)
			local R = TradeLayout.request(hud.w, hud.compact)
			local function check(what: string, ok: boolean)
				t.expect(`{dev.name} {what}:{ok}`).toBe(`{dev.name} {what}:true`)
			end
			check("width popup tier", math.abs(R.w - UiSizes.width("popup", hud.w, hud.compact)) < EPS)
			check("fits the frame", R.w <= hud.w - 2 * UiSizes.MARGIN + EPS and R.h <= hud.h)
			for _, b in { R.accept, R.decline } do
				check("button 48", b.h >= 48 and b.w >= 48)
				check("inside", inside(b, R.w, R.h))
			end
			check("gap", apart(R.accept, R.decline) >= UiSizes.GAP - EPS)
			check("text", R.textSize >= 18)
		end
	end)
end
