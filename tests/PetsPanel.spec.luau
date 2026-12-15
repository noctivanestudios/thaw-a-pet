--!strict
-- Pets panel (owner review 2026-12-04: "the button layout here is skewed", "I can't see the stats of
-- caught pets"). Unit (also offline under Lune):
-- * Logic/CollectionLayout on the HUD device frames, both modes: one 48 px button height, equal widths
--   per group, exactly one 12 px gap inside a group, shared left and right edges (spec rev 152: the
--   strip with the actions beside it where they fit, the toolbar with Filter, its chips and the count,
--   card grid, pane), nothing overlaps, a pane where it has room and a page elsewhere, the
--   detail actions an even grid along the bottom, and the confirm step's Keep / Release (Evolve)
--   inside the body on every frame (Codex audit 3.4: 292 px of buttons in a 264 px body at a 320 px
--   safe width).
-- * Logic/PetInfo: every stat line (own income, income on show with the server's multiplier, zone and
--   date caught, evolve progress, state), "—" for a missing zone or date. Rev 51 (owner): no size line
--   and no specimen size words; the rolled size is visual only and changes no income.
-- * CollectionLayout.choose: the side pane only where it shows the longest chips and three stat lines
--   unscrolled, with the most card columns that allow it; else the page (tablets; desktops and the
--   console keep the pane).
-- * CollectionLayout.stats (owner playtest: "the size text overlaps the other fields"): on all 13
--   frames, with the longest species name at size 2.6 and a conservative text measure, no two stat
--   lines overlap, every value is as tall as its wrapped text, no word is wider than its column, and
--   the chips sit beside the model or atop the lines without touching anything. QLT-02: with the
--   "Spark S+" chip (its plate's mark measured) and the "S+, +25% income" line; release mode has four
--   list actions (Keep best added).
-- Engine (Play with a player, t.skip otherwise): a caught pet saves the zone it came from; a forged
-- zone is not saved.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Engine services, read only when a test needs them (the offline Lune runner has none).
local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local SpecimenSize = require(Shared.Logic.SpecimenSize)
local PetInfo = require(Shared.Logic.PetInfo) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local SparkView = require(Shared.Logic.SparkView) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local UiText = require(Shared.Config.UiText) :: any
local Rarities = require(Shared.Config.Rarities) :: any

local T = UiText.collection
local EPS = 1e-6
-- The owner's gap rule (AGENT-RULES: 12 px gaps between buttons and chips), as a literal so a layout
-- constant set lower (the detail chips' old 6 px) fails here.
local RULE_GAP = 12

-- HUD device frames (as tests/Daily.spec); `page` = the detail is a page with Back: phones, narrow
-- windows and, by the measured pane rule, tablets (their pane showed only the chips). PET-03 (spec rev
-- 171): `rows` = row cards (every landscape phone and the 320 px portrait phone), `open` = the full
-- card rows the list shows on opening (1-4 follow slots, single mode, no Trades, filter or status line).
local DEVICES: { any } = {
	{
		name = "320 px safe width (small portrait phone)",
		w = 320,
		h = 548,
		touch = true,
		page = true,
		rows = true,
		open = 3,
	},
	{ name = "667x375 phone", w = 666, h = 316, touch = true, page = true, rows = true, open = 2 },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true, page = true, rows = true, open = 2 },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true, page = true, rows = true, open = 2 },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true, page = true, rows = true, open = 2 },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true, page = true, rows = true, open = 3 },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true, page = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true, page = true },
	-- spec rev 133: Builds makes three single-mode list actions; they wrap the laptop's 582 px header onto two
	-- rows, so even the full body (no Following strip) has no room for the pane. The panel itself, under
	-- the strip, has shown the page here since rev 126 (tests/QuickFollow.spec).
	{ name = "Average Windows", w = 1365, h = 710, touch = false, page = true },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	-- CNT-02 merge (2026-12-04): the drawn star in the Stars chip (16 px icon + 4 px gap) wraps the
	-- chips onto one more row in the 250 px header beside the model, so the pane shows two lines: the
	-- console gets the page (full detail) until the UI size pass revisits the pane rule.
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true, page = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true, page = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false, page = true },
	-- PET-03: the B68-1 D1 phone (844 x 390 landscape; safe frame as tests/Ui.spec)
	{ name = "iPhone 13 844x390", w = 750, h = 311, touch = true, page = true, rows = true, open = 2 },
}

-- A stand-in for TextService:GetTextSize close to the real fonts, for the pane / page decision:
-- 0.45 em a character (Studio, 2026-12-04: "Starlight Axolotl King" is 151 px in Builder Sans Bold
-- 18 and 199 px in Fredoka One 22, "Unfollow" 63 px: 0.38-0.44 em), lines as tall as the text size,
-- greedy word wrap. The overlap test uses a wider, more conservative one.
local function measureReal(text: string, width: number, titleSize: number?): (number, number)
	local size = titleSize or 18
	local cw = 0.45 * size
	local lines, widest = 0, 0
	for _, para in string.split(text, "\n") do
		local x = 0
		lines += 1
		for _, word in string.split(para, " ") do
			local ww = (utf8.len(word) or #word) * cw
			if x > 0 and x + cw + ww > width then
				lines += 1
				widest = math.max(widest, x)
				x = ww
			else
				x += (if x > 0 then cw else 0) + ww
			end
		end
		widest = math.max(widest, x)
	end
	return widest, lines * size
end

-- The list form for a body, as the client decides it (CollectionLayout.choose).
local function formOf(w: number, h: number): any
	return CollectionLayout.choose(w, h, PetInfo.reference(), measureReal)
end

-- The panel body in logical px: HudLayout.card minus HudController's card insets (16 / 64 / 16 / 16).
local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	return cw - 32, ch - 80
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

local function rect(x: number, y: number, w: number, h: number): any
	return { x = x, y = y, w = w, h = h }
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

local function apart(a: any, b: any): boolean
	return not HudLayout.overlaps(a, b)
end

-- Records the subject of every failed check: one readable failure list per run.
local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

-- A button group in one row: same height and width, exactly one gap between neighbours.
local function rowGroup(check: (string, boolean) -> (), name: string, rects: { any }, gap: number)
	for i, r in rects do
		check(`{name} {i} is 48 tall`, near(r.h, 48))
		check(`{name} {i} same width`, near(r.w, rects[1].w))
		if i > 1 then
			local prev = rects[i - 1]
			if near(prev.y, r.y) then
				check(`{name} {i - 1}/{i} one gap`, near(r.x - (prev.x + prev.w), gap))
			end
		end
	end
end

return function(t: any)
	t.test("PET-03 portrait uses the free width on the wrapped Common filter row", function()
		local layout = CollectionLayout.panel(262, 470, {
			form = formOf(262, 470),
			countW = 124,
			chips = { 124 },
			slots = 2,
		})
		t.expect(layout.chips[1].y > layout.filter.y).toBe(true)
		t.expect(layout.chips[1].w).toBe(124)
	end)

	t.test("Pets panel layout: one grid, one gap, shared edges, a pane only with room, else a page", function()
		local G = CollectionLayout.GAP
		t.expect(G).toBe(12)
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			-- TRD-01 hooks (rev 96): "trades" is single mode with the Trades button (a saved trade); spec
			-- rev 152: each with no filter chip and with two long ones
			for _, variant in { "single", "trades", "release" } do
				local multi = variant == "release"
				local trades = variant == "trades"
				local L: any = nil
				for _, chipWs in { {}, { 160, 200 }, { 152, 160, 200, 132, 146 } } :: { { number } } do
					L = CollectionLayout.panel(w, h, {
						multi = multi,
						trades = trades,
						form = formOf(w, h),
						countW = 124,
						chips = chipWs,
					})
					local check = checker(t, `{dev.name} {variant} {#chipWs} chips`)
					check("page where the pane has no room", L.wide == not dev.page)
					local S, tb = L.strip, L.tools
					-- the top row's actions: release mode's four (Keep best, Select all, Cancel, Release N),
					-- else Show best, after Trades once a trade is saved (Sort is in the popover)
					check(
						"actions count",
						#L.actions
							== (
								if multi
									then CollectionLayout.RELEASE_ACTIONS
									elseif trades then CollectionLayout.SINGLE_ACTIONS + 1
									else CollectionLayout.SINGLE_ACTIONS
							)
					)
					check("release actions are four", CollectionLayout.RELEASE_ACTIONS == 4)
					rowGroup(check, "action", L.actions, G)
					for i, a in L.actions do
						check(`action {i} >= 100 wide`, a.w >= CollectionLayout.RIGHT_MIN - EPS)
					end
					local last = L.actions[#L.actions]
					if L.actionsBeside then
						-- beside the strip's one row of tiles: right-aligned, centred on the row
						check("strip one row", S.rows == 1)
						check("actions end at the body's right edge", near(last.x + last.w, w))
						check("actions right of the tiles", L.actions[1].x >= S.rect.x + S.rect.w + G - EPS)
						for i, a in L.actions do
							check(`action {i} in the strip's row`, near(a.y, S.rect.y + (S.rect.h - 48) / 2))
							for j, r in S.tiles do
								check(`action {i} apart from tile {j}`, apart(a, r))
							end
						end
					else
						check("actions end at the toolbar's right edge", near(last.x + last.w, tb.w))
					end
					-- the toolbar: Filter at its top left, the chips after it, the count at the right end;
					-- PET-03: where the Filter is a square on the strip's row (body px) the toolbar holds only
					-- the chips (none: 0 rows, 0 px) and the count is the popover's first line
					check("toolbar width", near(tb.w, if L.wide then w else L.grid.w))
					check(
						"toolbar height",
						near(tb.h, if L.toolRows == 0 then 0 else L.toolRows * 48 + (L.toolRows - 1) * G)
					)
					local items = {}
					if L.filterBeside then
						check("Filter beside only with row cards and the actions", L.rowCards and L.actionsBeside)
						check("Filter a 48 px square", near(L.filter.w, 48) and near(L.filter.h, 48))
						check("Filter one gap before the actions", near(L.actions[1].x - (L.filter.x + 48), G))
						check("Filter in the strip's row", near(L.filter.y, S.rect.y + (S.rect.h - 48) / 2))
						check(
							"empty toolbar takes no row",
							not L.sortBeside or #chipWs > 0 or (L.toolRows == 0 and near(tb.h, 0))
						)
					else
						check(
							"Filter at the top left",
							near(L.filter.x, 0) and near(L.filter.y, 0) and near(L.filter.h, 48)
						)
						check("Filter width", near(L.filter.w, math.min(CollectionLayout.FILTER_W, tb.w)))
						table.insert(items, L.filter)
					end
					if not L.sortBeside then
						table.insert(items, L.sort)
					end
					check("chips count", #L.chips == #chipWs)
					for i, c in L.chips do
						check(`chip {i} 48 tall`, near(c.h, 48))
						check(`chip {i} >= min`, c.w >= math.min(CollectionLayout.CHIP_MIN, tb.w) - EPS)
						check(`chip {i} <= max`, c.w <= CollectionLayout.CHIP_MAX + EPS)
						table.insert(items, c)
					end
					if multi then
						check("no count in release mode", L.count == nil and not L.popCount)
					elseif L.filterBeside then
						check("the count in the popover", L.count == nil and L.popCount)
					else
						local c = L.count :: any
						check("count at the right end", c ~= nil and near(c.h, 48) and near(c.x + c.w, tb.w))
						table.insert(items, c)
					end
					if not L.actionsBeside then
						for _, a in L.actions do
							table.insert(items, a)
						end
					end
					for i, a in items do
						check(`toolbar item {i} inside`, inside(a, tb.w, tb.h))
						for j, b in items do
							if j > i then
								check(
									`toolbar {i}/{j} apart by a gap`,
									apart(a, b) and HudLayout.distance(a, b) >= G - EPS
								)
							end
						end
					end
					-- strip, toolbar and grid one gap apart, on one left edge
					check("strip inside", inside(S.rect, w, h))
					local toolTop = if L.pinned then tb.y else L.list.y + tb.y
					check("toolbar one gap under the strip", near(toolTop, S.rect.y + S.rect.h + G) and near(tb.x, 0))
					check(
						"grid one gap under the toolbar",
						near(L.list.y + L.grid.y, toolTop + (if tb.h > 0 then tb.h + G else 0))
					)
					check("grid width = cards", near(L.grid.w, L.cols * L.cellW + (L.cols - 1) * G))
					if L.rowCards then
						check("row cards >= 248 x 52", L.cellW >= CollectionLayout.ROW_MIN and near(L.cellH, 52))
					else
						check("cards >= 112 x 136", L.cellW >= CollectionLayout.CELL_MIN and L.cellH >= 136)
					end
					check("list inside the body", inside(L.list, w, h))
					-- the scroll bar lives in the gap right of the cards
					check(
						"scroll bar right of the cards",
						L.list.x + L.list.w - CollectionLayout.SCROLLBAR >= L.grid.w - EPS
					)
					check("status inside", inside(L.status, w, h) and near(L.status.h, 48))
					if L.wide then
						local pane = L.pane
						check("pane exists", pane ~= nil)
						check("pane one gap right of the cards", near(pane.x, L.grid.w + G))
						check("pane top = list top", near(pane.y, L.list.y))
						check(
							"pane reaches the right and bottom edges",
							near(pane.x + pane.w, w) and near(pane.y + pane.h, h)
						)
						check("pane >= 252 wide", pane.w >= CollectionLayout.PANE_MIN - EPS)
						check("list stops before the pane", L.list.x + L.list.w <= pane.x + EPS)
						check("one card column at least", L.cols >= 1)
					else
						check("no pane", L.pane == nil)
						check("cards fill the row", w - G - L.grid.w < L.cols + CollectionLayout.CELL_MIN + G)
					end
				end
				local check = checker(t, `{dev.name} {variant}`)

				-- detail (single mode; in release mode the pane shows a hint): the pane or the body as a page
				if multi then
					continue
				end
				local boxW, boxH = if L.wide then L.pane.w else w, if L.wide then L.pane.h else h
				local D = CollectionLayout.detail(boxW, boxH, not L.wide)
				check("page has Back", (D.back ~= nil) == not L.wide)
				-- audit B14: a short page is laid out one action row taller and one gap narrower, and
				-- scrolls; the place row stays in view (where the one-row layout had all six)
				local scrolls = not L.wide and boxH < CollectionLayout.SHORT_H
				check("canvas", near(D.canvas, if scrolls then boxH + 48 + G else boxH))
				check("content width", near(D.width, if scrolls then boxW - G else boxW))
				local bw, bh = D.width, D.canvas
				local parts = { D.preview, D.title, D.info }
				if D.back then
					check("Back is a 48 px button", D.back.w >= 48 and near(D.back.h, 48))
					table.insert(parts, D.back)
				end
				if D.chips then
					table.insert(parts, D.chips)
				end
				for i, r in D.actions do
					check(`action {i} >= 76 wide`, r.w >= CollectionLayout.ACTION_MIN - EPS)
					table.insert(parts, r)
				end
				for i, a in parts do
					check(`detail part {i} inside`, inside(a, bw, bh))
					for j, b in parts do
						if j > i then
							check(`detail parts {i}/{j} apart`, apart(a, b))
						end
					end
				end
				rowGroup(check, "detail action", D.actions, G)
				local cols = D.actionCols
				-- the place row (Follow, Base, Store) over Lock / Evolve / Release on every frame (§8 Place
				-- control; audit B14: a short page had put all six in one row)
				check("actions 3 per row", cols == 3)
				check("two action rows", #D.actions == 6 and near(D.actions[4].y, D.actions[1].y + 48 + G))
				check("the place row in view", D.actions[1].y + 48 <= boxH + EPS)
				check("actions start at the left edge", near(D.actions[1].x, 0))
				check("first action row ends at the right edge", near(D.actions[cols].x + D.actions[cols].w, bw))
				check("last action on the bottom edge", near(D.actions[#D.actions].y + 48, bh))
				if #D.actions > cols then
					check("action rows one gap apart", near(D.actions[cols + 1].y - (D.actions[1].y + 48), G))
				end
				check("lines above the actions", D.info.y + D.info.h <= D.actions[1].y - G + EPS)
				check("lines visible", D.info.h >= 48)
				check("model >= 88", D.preview.w >= 88 - EPS and D.preview.h >= 88 - EPS)
			end
		end
		-- the confirm step (release / evolve) on every frame: inside the body, the two buttons apart
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local C = CollectionLayout.confirm(w, h)
			local check = checker(t, `{dev.name} confirm`)
			for name, r in { title = C.title, body = C.body, note = C.note, keep = C.keep, yes = C.yes } do
				check(`{name} inside the body`, inside(r, w, h))
			end
			check("buttons 48 tall", near(C.keep.h, 48) and near(C.yes.h, 48))
			check("buttons same width", near(C.keep.w, C.yes.w))
			check("buttons >= 96", C.keep.w >= CollectionLayout.CONFIRM_MIN - EPS)
			check("buttons one gap apart", near(HudLayout.distance(C.keep, C.yes), G) and apart(C.keep, C.yes))
			check("buttons under the text", C.keep.y >= C.note.y + C.note.h + G - EPS)
			check("buttons centred", near(C.keep.x + (C.yes.x + C.yes.w - C.keep.x) / 2, w / 2) or C.stacked)
		end
		-- audit 3.4 at a 320 px safe width: the body is 264 px, the old pair (2 x 140 + 12 = 292) did not
		-- fit; the buttons now share 240 px side by side
		local w320, h320 = bodyOf(DEVICES[1])
		t.expect(w320).toBe(264)
		t.expect(2 * CollectionLayout.CONFIRM_W + G > w320).toBe(true)
		local C320 = CollectionLayout.confirm(w320, h320)
		t.expect(C320.stacked).toBe(false)
		t.expect(C320.keep.x).toBe(G)
		t.expect(C320.yes.x + C320.yes.w).toBe(w320 - G)
		t.expect(C320.keep.w).toBe(114)
		-- narrower still: stacked, Keep on top
		local Cs = CollectionLayout.confirm(200, 400)
		t.expect(Cs.stacked).toBe(true)
		t.expect(Cs.yes.y).toBe(Cs.keep.y + 48 + G)
		t.expect(inside(Cs.yes, 200, 400) and inside(Cs.keep, 200, 400)).toBe(true)

		-- audit B14: a landscape phone keeps the place row over Lock / Evolve / Release (§8), the lines
		-- beside the model, on a page laid out SHORT_H tall that scrolls; a taller page (a tablet) as before
		local D = CollectionLayout.detail(568, 184, true)
		t.expect(D.form).toBe("row")
		t.expect(D.actionCols).toBe(3)
		t.expect(D.actions[4].y).toBe(D.actions[1].y + 48 + G)
		t.expect(D.canvas).toBe(184 + 48 + G)
		t.expect(D.actions[1].y + 48).toBe(184) -- the place row in view, Lock / Evolve / Release one scroll down
		t.expect(D.width).toBe(568 - G)
		t.expect(D.info.h >= CollectionLayout.INFO_MIN_H).toBe(true)
		t.expect(D.preview.w >= 88).toBe(true)
		local T2 = CollectionLayout.detail(568, 354, true)
		t.expect(T2.canvas).toBe(354)
		t.expect(T2.actionCols).toBe(3)
		t.expect(T2.actions[4].y).toBe(T2.actions[1].y + 48 + G)
		-- spec rev 152: the phone list (568 x 184) had four 136 px cards a row and a one-row toolbar; PET-03
		-- (spec rev 171): two columns of 272 px row cards, the Filter and the actions beside the strip's
		-- tile in both modes (one follow slot). Multi-select puts Sort below the actions.
		for _, multi in { false, true } do
			local L = CollectionLayout.panel(568, 184, { multi = multi, form = formOf(568, 184) })
			t.expect(L.rowCards).toBe(true)
			t.expect(L.cols).toBe(2)
			t.expect(L.cellW).toBe(272)
			t.expect(L.wide).toBe(false)
			t.expect(L.actionsBeside).toBe(true)
			t.expect(L.filterBeside).toBe(true)
			t.expect(L.toolRows).toBe(if multi then 1 else 0)
		end
		-- the HD 1080 body: the pane, the actions beside the strip, Filter and the count on one row
		local hw, hh = bodyOf(DEVICES[10])
		local HD = CollectionLayout.panel(hw, hh, { form = formOf(hw, hh), countW = 124 })
		t.expect(HD.wide and HD.actionsBeside and HD.toolRows == 1).toBe(true)
		-- visual review 2026-12-08: the laptop's page form keeps the toolbar pinned (two card rows still
		-- show under it); the 667x375 phone scrolls it with the cards
		local lw, lh = bodyOf(DEVICES[9])
		t.expect(CollectionLayout.panel(lw, lh, { form = formOf(lw, lh), countW = 124 }).pinned).toBe(true)
		local qw2, qh2 = bodyOf(DEVICES[2])
		t.expect(CollectionLayout.panel(qw2, qh2, { form = formOf(qw2, qh2), countW = 124 }).pinned).toBe(false)
		-- the Filter popover on every frame: inside the body, three 48 px buttons one gap apart, one gap
		-- under the Filter button where the body has room
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local top = if L.pinned then L.tools.y else L.list.y
			local anchor = if L.filterBeside
				then L.filter
				else { x = L.filter.x, y = top + L.filter.y, w = L.filter.w, h = L.filter.h }
			local Pp = CollectionLayout.popover(anchor, w, h, L.popCount)
			local check = checker(t, `{dev.name} popover`)
			check("inside the body", inside(Pp.box, w, h))
			-- PET-03: it never covers its own Filter button (it did on the 667x375 and iPhone 17 Pro frames)
			check("clear of the Filter button", apart(Pp.box, anchor))
			check("count line only where the Filter is on the strip row", (Pp.count ~= nil) == L.popCount)
			check("four filters", #Pp.rows == 4)
			for i, r in Pp.rows do
				check(`button {i} 48 tall`, near(r.h, 48))
				check(`button {i} inside`, inside(r, Pp.box.w, Pp.box.h))
				check(`button {i} one gap in`, r.x >= G - EPS and r.y >= G - EPS)
				for j, o in Pp.rows do
					if j > i then
						check(`buttons {i}/{j} apart`, apart(r, o) and HudLayout.distance(r, o) >= G - EPS)
						if j == i + 1 and (r.x == o.x or r.y == o.y) then
							check(`buttons {i}/{j} one gap apart`, near(HudLayout.distance(r, o), G))
						end
					end
				end
			end
			if anchor.y + 48 + G + Pp.box.h <= h then
				check("one gap under the Filter button", near(Pp.box.y, anchor.y + 48 + G))
			end
		end
		local down = CollectionLayout.popover({ x = 0, y = 0, w = 120, h = 48 }, 600, 400)
		t.expect(down.box.y).toBe(60)
		t.expect(down.box.h).toBe(4 * 48 + 5 * G)
		local up = CollectionLayout.popover({ x = 0, y = 300, w = 120, h = 48 }, 600, 400)
		t.expect(up.box.y + up.box.h).toBe(300 - G)
		local across = CollectionLayout.popover({ x = 0, y = 60, w = 120, h = 48 }, 568, 184)
		t.expect(across.box.h).toBe(48 + 2 * G)
		t.expect(across.rows[2].y).toBe(across.rows[1].y)
	end)

	-- B68 D11 (the phone audit: the release status plate lay over the cards)
	t.test("Pets panel status line: the card scroller ends one gap above it; the form never changes", function()
		local G, B = CollectionLayout.GAP, CollectionLayout.BUTTON
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			for _, multi in { false, true } do
				for slots = 1, 3 do
					local base = { form = formOf(w, h), multi = multi, slots = slots }
					local L0 = CollectionLayout.panel(w, h, base)
					local on = table.clone(base)
					on.status = true
					local L = CollectionLayout.panel(w, h, on)
					local check = checker(t, `{dev.name} {if multi then "release" else "single"} slots {slots}`)
					check("same form and pinning", L.wide == L0.wide and L.pinned == L0.pinned)
					check("same columns", L.cols == L0.cols and near(L.cellW, L0.cellW))
					check("status inside the body", inside(L.status, w, h) and near(L.status.h, B))
					check("list ends one gap over the status", L.list.y + L.list.h <= L.status.y - G + EPS)
					check("list as tall as before less the status row", near(L.list.h, math.max(0, L0.list.h - B - G)))
					check("list keeps its top", near(L.list.y, L0.list.y))
					if L.pane then
						check("pane keeps its height", near(L.pane.h, (L0.pane :: any).h))
					end
				end
			end
		end
	end)

	-- PET-03 (spec rev 171; Studio B68-1 D1: the grid was about one row tall on the Galaxy A06 and the
	-- iPhone 13): row cards exactly where 136 px cards show fewer than two full rows (the landscape
	-- phones, the 320 px portrait phone), the Filter as a square on the landscape phones' strip row with
	-- the pet count in its popover, two or three full card rows on opening; tablets, desktops and the
	-- 390 px portrait phone keep the 136 px cards. Fails on the rev 152 layout (four 136 px cards a row on
	-- the A06's 120 px list under a 60 px toolbar row: no full row on opening).
	t.test("PET-03-AC1 phone Pets grid: row cards, full rows on opening, the Filter on the strip row", function()
		local G = CollectionLayout.GAP
		local TOUCH = 48
		t.expect(G).toBe(RULE_GAP)
		local twoTall = 2 * 136 + RULE_GAP -- two rev 152 cards and one gap
		-- full card rows in a list `listH` tall whose first row starts `top` down
		local function shown(listH: number, top: number, cellH: number): number
			return math.max(0, math.floor((listH - top + RULE_GAP + EPS) / (cellH + RULE_GAP)))
		end
		local kinds = { rows = 0, column = 0 }
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local form = formOf(w, h)
			local base = CollectionLayout.panel(w, h, { form = form, countW = 124 })
			local check = checker(t, `PET-03 {dev.name}`)
			-- the card kind: from the device table, and from the rule (two 136 px rows in the list as rev
			-- 152 lays it out: under the pinned toolbar, else the list once the toolbar has scrolled away)
			local room136 = if base.pinned then base.list.h else h - base.strip.band
			check("row cards on the frames that need them", base.rowCards == (dev.rows == true))
			-- The compact strip can now absorb Filter and reclaim a toolbar row in portrait too.
			check("short grids always use row cards", room136 >= twoTall - EPS or base.rowCards)
			kinds[if base.rowCards then "rows" else "column"] += 1
			local landscape = base.rowCards and w > h
			if base.rowCards then
				check("52 px row cards", near(base.cellH, CollectionLayout.ROW_H) and near(CollectionLayout.ROW_H, 52))
				check("row cards >= 248 wide", base.cellW >= 248 - EPS)
				check(
					"two columns on landscape phones, one on the 320 px portrait",
					base.cols == (if landscape then 2 else 1)
				)
			else
				check("136 px cards", near(base.cellH, 136))
				check("two full 136 px rows", shown(room136, 0, 136) >= 2)
			end
			for slots = 1, PlaceLogic.MAX_SLOTS do
				for _, variant in { "single", "trades", "release" } do
					local multi, trades = variant == "release", variant == "trades"
					for _, chipWs in { {}, { 120 }, { 160, 200 }, { 152, 160, 200, 132, 146 } } :: { { number } } do
						for _, status in { false, true } do
							local L = CollectionLayout.panel(w, h, {
								form = form,
								countW = 124,
								slots = slots,
								multi = multi,
								trades = trades,
								chips = chipWs,
								status = status,
							})
							local c = checker(
								t,
								`PET-03 {dev.name} slots {slots} {variant} {#chipWs} chips{if status
									then " status"
									else ""}`
							)
							local S = L.strip
							c("the card kind belongs to the body", L.rowCards == base.rowCards)
							c(
								"same columns",
								L.cols == base.cols and near(L.cellW, base.cellW) and near(L.cellH, base.cellH)
							)
							c("cards one 12 px gap apart", near(L.grid.w, L.cols * L.cellW + (L.cols - 1) * RULE_GAP))
							-- Count the actual strip, square Filter and minimum width of each action.
							local fits = S.rows == 1
								and w - S.rect.w
									>= TOUCH + RULE_GAP + #L.actions * (CollectionLayout.RIGHT_MIN + RULE_GAP)
							c(
								"the Filter on the strip row exactly where it fits",
								L.filterBeside == (base.rowCards and fits)
							)
							c("the count in the popover", L.popCount == (L.filterBeside and not multi))
							c("no toolbar count with the popover's", not L.popCount or L.count == nil)
							-- the strip's row: tiles, the Filter square and the actions, >= 48 px, 12 px apart
							local row: { any } = {}
							for _, r in S.tiles do
								table.insert(row, { x = S.rect.x + r.x, y = S.rect.y + r.y, w = r.w, h = r.h })
							end
							c("Sort fits its two lines", L.sort.w >= 88 and L.sort.h == 48)
							if L.sortBeside then
								table.insert(row, L.sort)
							end
							if L.filterBeside then
								table.insert(row, L.filter)
							end
							if L.actionsBeside then
								for _, a in L.actions do
									table.insert(row, a)
								end
							end
							for i, a in row do
								c(`strip row item {i} >= 48`, a.w >= TOUCH - EPS and a.h >= TOUCH - EPS)
								c(`strip row item {i} inside the body`, inside(a, w, h))
								c(`strip row item {i} above the list`, a.y + a.h <= L.list.y - RULE_GAP + EPS)
								for j, b in row do
									if j > i then
										c(`strip row {i}/{j} 12 px apart`, HudLayout.distance(a, b) >= RULE_GAP - EPS)
									end
								end
							end
							-- toolbar targets (the Filter button, the chips, actions there) >= 48 px tall
							if not L.filterBeside then
								c("Filter >= 48", L.filter.w >= TOUCH - EPS and near(L.filter.h, TOUCH))
							end
							for i, ch in L.chips do
								c(`chip {i} >= 48`, ch.w >= TOUCH - EPS and near(ch.h, TOUCH))
							end
							c("list inside the body", inside(L.list, w, h))
							c("status inside the body", inside(L.status, w, h))
							if status then
								c("list one gap over the status", L.list.y + L.list.h <= L.status.y - RULE_GAP + EPS)
							end
							-- full card rows: on opening in the plain case, else once the toolbar row has
							-- scrolled away (a pinned toolbar never does), at least one above a status line
							local plain = not trades and not multi and #chipWs == 0 and not status and slots <= 4
							if plain and dev.open then
								c(`{dev.open} full rows on opening`, shown(L.list.h, L.grid.y, L.cellH) >= dev.open)
								if not landscape then
									c("the 320 px portrait toolbar is pinned", L.pinned)
								end
							end
							local after = shown(L.list.h, 0, L.cellH)
							if status then
								c("one full row above the status line", after >= 1)
							elseif L.rowCards or not L.pinned or L.toolRows <= 1 then
								-- (rev 152: a desktop's pinned toolbar does not unpin for a second filter
								-- chip; desktops keep their 136 px cards, PET-03 leaves them as they were)
								c("two full rows once the toolbar has scrolled", after >= 2)
							end
							-- the Filter popover: inside the body, never over its button, the count first
							local top = if L.pinned then L.tools.y else L.list.y
							local anchor = if L.filterBeside
								then L.filter
								else { x = L.filter.x, y = top + L.filter.y, w = L.filter.w, h = L.filter.h }
							local Pp = CollectionLayout.popover(anchor, w, h, L.popCount)
							c("popover inside the body", inside(Pp.box, w, h))
							c("popover clear of the Filter", apart(Pp.box, anchor))
							if L.popCount then
								local line = Pp.count :: any
								c("count line first", line ~= nil and near(line.y, RULE_GAP) and near(line.x, RULE_GAP))
								c("count line one 18 px line", line ~= nil and line.h >= 18 - EPS)
								c("count line inside the popover", line ~= nil and inside(line, Pp.box.w, Pp.box.h))
								for i, r in Pp.rows do
									c(
										`popover button {i} one gap under the count`,
										line ~= nil and r.y >= line.y + line.h + RULE_GAP - EPS
									)
								end
							else
								c("no count line", Pp.count == nil)
							end
						end
					end
				end
			end
		end
		-- 7 frames with row cards (the six landscape phones, the 320 px portrait phone) and 7 with 136 px cards
		t.expect(`{kinds.rows}/{kinds.column}`).toBe("7/7")
		-- the row card itself on the widths the phones use (the 320 px portrait's 252, the landscape
		-- phones' 272) and the narrowest (248): normal mode with and without the stars badge, release
		-- mode with every plate, the lock and the tick
		local Theme = require(Shared.Theme) :: any
		t.expect(Theme.size.textMin).toBe(18)
		t.expect(CollectionLayout.ROW_LINE >= 18).toBe(true)
		for _, cellW in { CollectionLayout.ROW_MIN, 252, 272 } do
			for _, starsW in { 0, 36 } do
				local c = checker(t, `PET-03 row card {cellW} stars {starsW}`)
				local R = CollectionLayout.rowCard(cellW, 0, starsW, false, false)
				local H = CollectionLayout.ROW_H
				c("icon 44 px, 4 px in", near(R.art.w, 44) and near(R.art.h, 44) and near(R.art.x, 4))
				c("icon inside", inside(R.art, cellW, H))
				c("name line >= 140", R.name.w >= CollectionLayout.NAME_MIN - EPS and CollectionLayout.NAME_MIN >= 140)
				c("name over income", near(R.income.y, R.name.y + R.name.h) and near(R.income.x, R.name.x))
				c("lines inside", inside(R.name, cellW, H) and inside(R.income, cellW, H))
				c("text one gap after the icon", R.name.x >= R.art.x + R.art.w + RULE_GAP - EPS)
				local hit = R.toggle
				c("toggle tap area 48 px", near(hit.w, TOUCH) and near(hit.h, TOUCH))
				c("toggle tap area inside the card", inside(hit, cellW, H))
				c("toggle at the right end", near(hit.x + hit.w, cellW) and near(hit.y, (H - TOUCH) / 2))
				c(
					"toggle plate 32 px in the tap area",
					near(R.toggleIcon.w, 32)
						and inside(rect(R.toggleIcon.x - hit.x, R.toggleIcon.y - hit.y, 32, 32), TOUCH, TOUCH)
				)
				c("toggle clear of the text", apart(hit, R.name) and apart(hit, R.income))
				if starsW > 0 then
					local s = R.stars :: any
					c("stars on the icon's corner", s ~= nil and HudLayout.overlaps(s, R.art) and inside(s, cellW, H))
					c(
						"stars clear of the text",
						HudLayout.distance(s, R.name) >= RULE_GAP - EPS
							and HudLayout.distance(s, R.income) >= RULE_GAP - EPS
					)
					c("stars clear of the toggle", apart(s, hit))
				else
					c("no stars badge", R.stars == nil)
				end
			end
			for _, plateW in { 0, 22, 50 } do
				for _, starsW in { 0, 36 } do
					for _, lock in { false, true } do
						local c =
							checker(t, `PET-03 release row card {cellW} plate {plateW} stars {starsW} lock {lock}`)
						local R = CollectionLayout.rowCard(cellW, plateW, starsW, lock, true)
						local H = CollectionLayout.ROW_H
						local marks = { R.check }
						if plateW > 0 then
							c(
								"plate at the right end",
								near(R.plate.x + R.plate.w, cellW - CollectionLayout.CARD_INSET)
							)
							c("plate inside", inside(R.plate, cellW, H))
							c(
								"tick beside the plate",
								apart(R.check, R.plate)
									and HudLayout.distance(R.check, R.plate) >= CollectionLayout.BADGE_GAP - EPS
							)
							table.insert(marks, R.plate)
						end
						c("tick inside", inside(R.check, cellW, H))
						c("name line left", R.name.w > 0)
						for i, m in marks do
							c(
								`text clear of mark {i}`,
								HudLayout.distance(m, R.name) >= RULE_GAP - EPS
									and HudLayout.distance(m, R.income) >= RULE_GAP - EPS
							)
						end
						local badges = {}
						if R.stars then
							table.insert(badges, R.stars)
						end
						if lock then
							local l = R.lock :: any
							c("lock on the icon's corner", l ~= nil and HudLayout.overlaps(l, R.art))
							table.insert(badges, l)
						end
						for i, b in badges do
							c(`badge {i} inside`, inside(b, cellW, H))
							c(
								`badge {i} clear of the text`,
								HudLayout.distance(b, R.name) >= RULE_GAP - EPS
									and HudLayout.distance(b, R.income) >= RULE_GAP - EPS
							)
							for _, m in marks do
								c(`badge {i} clear of the marks`, apart(b, m))
							end
						end
						if #badges == 2 then
							c(
								"stars and lock apart",
								HudLayout.distance(badges[1], badges[2]) >= CollectionLayout.BADGE_GAP - EPS
							)
						end
					end
				end
			end
		end
	end)

	-- B68 D1 (the phone audit, Galaxy A06: the detail page's Spark, Income and Zone lines hid in a short
	-- box scrolling inside the scrolling page, under the action rows)
	t.test("Pets panel landscape phone page: every stat line shows, the actions under them", function()
		local ref = PetInfo.reference()
		local G = CollectionLayout.GAP
		local rowForms = 0
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local box = L.pane or { x = 0, y = 0, w = w, h = h }
			local D = CollectionLayout.detail(box.w, box.h, not L.wide)
			local S = CollectionLayout.stats(D, ref.title, ref.chips, ref.values, measureReal, ref.chipExtra)
			local U, info = CollectionLayout.unfold(D, S)
			local check = checker(t, dev.name)
			if D.form ~= "row" or not D.back then
				check("unchanged off the row form", U == D and info == S.info)
				continue
			end
			rowForms += 1
			check("the lines box holds every line", info.h >= S.canvas - EPS)
			check("lines keep their top and width", near(info.y, S.info.y) and near(info.w, S.info.w))
			local bottom = 0
			for i, a in U.actions do
				local was = D.actions[i]
				check(
					`action {i} keeps its size and column`,
					near(a.x, was.x) and near(a.w, was.w) and near(a.h, was.h)
				)
				check(`action {i} one gap under the lines`, a.y >= info.y + info.h + G - EPS)
				check(`action {i} clear of the model`, apart(a, D.preview))
				bottom = math.max(bottom, a.y + a.h)
			end
			check("the page scrolls to the last action", U.canvas >= bottom - EPS)
			check("the page grew by what the lines did", near(U.canvas - D.canvas, info.h - S.info.h))
			print(
				`[B68 D1] {dev.name}: lines box {math.floor(S.info.h)} -> {math.floor(info.h)} px, page {math.floor(
					D.canvas
				)} -> {math.floor(U.canvas)} px`
			)
		end
		-- the landscape phones (667 x 375, A06, A16, iPhone 17 Pro, 16 Pro Max) use the row form
		t.expect(rowForms >= 4).toBe(true)
	end)

	t.test("Pets panel stat lines: income, on show, zone, date, evolve and state (no size, rev 51)", function()
		local sp = PetsConfig.list[1]
		local other = PetsConfig.list[2]
		-- a catch zone that is not the species' home zone (an event or QA pet)
		local zone = Biomes.list[1]
		for _, b in Biomes.list do
			if b.id ~= sp.biome then
				zone = b
				break
			end
		end
		local home = Biomes.byId[sp.biome]
		local otherHome = Biomes.byId[other.biome]
		local function rec(id: string, extra: { [string]: any }?): any
			local r = {
				id = id,
				sp = sp.id,
				sz = 1.3,
				va = "normal",
				stars = 1,
				lk = false,
				bd = false,
				src = "thaw",
				at = 1764806400,
			}
			for k, v in (extra or {}) :: { [string]: any } do
				r[k] = v
			end
			return r
		end
		local pets = {
			a = rec("a", { zn = zone.id }),
			b = rec("b", { lk = true, zn = "atlantis" }), -- a locked match; a forged zone is ignored
			c = { id = "c", sp = other.id, sz = 0.85, va = "golden", stars = 1, lk = false, bd = false, src = "evolve" },
		}
		local ctx = {
			pets = pets,
			exhibit = { ["2"] = "a" },
			slots = 4,
			followers = { b = true }, -- R40: a pet on show never follows
			incomeMult = 1.5,
			date = function(at: number): string
				return `D{at}`
			end,
		}
		local function rows(info: any): { [string]: any }
			local out = {}
			for i, r in info.rows do
				t.expect(type(r.label) == "string" and #r.label > 0).toBe(true)
				out[r.key] = { i = i, label = r.label, value = r.value }
			end
			return out
		end
		local a = PetInfo.describe("a", ctx)
		local ra = rows(a)
		t.expect(a.name).toBe(sp.name)
		t.expect(a.variant).toBe("Normal")
		-- rev 51 (owner): the rolled size is visual only, so the panel has no size line; income comes first
		t.expect(ra.size).toBe(nil)
		t.expect(ra.income.i).toBe(1)
		local base = EconomyLogic.petIncome(pets.a, sp)
		-- a size 1.3 pet earns what a size 0.85 pet of the species earns
		t.expect(base).toBe(EconomyLogic.petIncome(rec("small", { sz = 0.85 }), sp))
		t.expect(ra.income.value).toBe(`{ExhibitLogic.incomeText(base)}/s`)
		t.expect(ra.onShow.value).toBe(`{ExhibitLogic.incomeText(base * 1.5)}/s with bonuses (x1.5)`)
		t.expect(ra.zone.label).toBe("Zone")
		t.expect(ra.zone.value).toBe(zone.name) -- the saved zone wins over the home zone
		t.expect(ra.caught.label).toBe(T.stat.caught)
		t.expect(ra.caught.value).toBe("D1764806400")
		-- no usable match besides itself (b is locked): 1/3, two more, the locked one counted. QA
		-- 2026-12-04: no species, variant or stars in the line (the title and chips name them), so it
		-- stays one line instead of wrapping past the lines' bottom
		t.expect(ra.evolve.value).toBe("1/3: 2 more like this (1 locked)")
		t.expect(a.evolveReady).toBe(false)
		t.expect(ra.status.value).toBe("On show (slot 2)")
		t.expect(a.onShow and not a.following and not a.locked).toBe(true)

		-- locked, not on show, forged zone: no on-show line, the home zone, the lock in its state
		local rb = rows(PetInfo.describe("b", ctx))
		t.expect(rb.onShow).toBe(nil)
		t.expect(rb.zone.value).toBe(home.name) -- a forged zone falls back to the home zone
		t.expect(rb.status.value).toBe("Locked, Following")
		t.expect(rb.evolve.value).toBe(T.evolveBlocked.locked)

		-- an evolved golden pet with no date or saved zone: "Evolved —", its home zone, "In storage"
		local c = PetInfo.describe("c", ctx)
		local rc = rows(c)
		t.expect(c.variant).toBe("Golden")
		t.expect(rc.caught.label).toBe(T.stat.evolved)
		t.expect(rc.caught.value).toBe(T.none)
		t.expect(rc.zone.value).toBe(otherHome.name) -- no saved zone (caught before rev 37): home zone
		t.expect(rc.size).toBe(nil)
		t.expect(rc.status.value).toBe(T.statusStored)
		t.expect(rc.evolve.value).toBe("1/3: 2 more like this")
		-- offered in an open trade: the status says why the place row is off (rev 60, R40)
		local offered = table.clone(ctx) :: any
		offered.trade = { c = true }
		t.expect(rows(PetInfo.describe("c", offered)).status.value).toBe(T.statusTrade)

		-- two usable: one more
		pets.b.lk = false
		t.expect(rows(PetInfo.describe("a", ctx)).evolve.value).toBe("2/3: 1 more like this")
		local all = pets :: any
		all.g = { id = "g", sp = other.id, sz = 1, va = "golden", stars = 1, lk = false, bd = false }
		t.expect(rows(PetInfo.describe("c", ctx)).evolve.value).toBe("2/3: 1 more like this")
		all.g = nil
		-- three usable matches: ready; a slot beyond the active ones does not earn
		pets.d = rec("d")
		local ready = PetInfo.describe("a", ctx)
		t.expect(rows(ready).evolve.value).toBe("3/3: ready")
		t.expect(ready.evolveReady).toBe(true)
		offered.trade = { b = true }
		t.expect(PetInfo.describe("a", offered).evolveReady).toBe(false)
		t.expect(rows(PetInfo.describe("a", offered)).evolve.value).toBe("2/3: 1 more like this")
		t.expect(rows(PetInfo.describe("b", offered)).evolve.value).toBe(T.evolveBlocked["in trade"])
		all.f = rec("f", { sk = 9 })
		t.expect(PetInfo.describe("a", offered).evolveReady).toBe(true)
		local ids = PetLogic.evolvePicks(pets, "a", offered.trade).ids
		t.expect(table.find(ids, "b")).toBe(nil)
		local profile =
			{ pets = pets, followers = { "f" }, exhibit = { ["1"] = "a", ["2"] = "d" } :: { [string]: string } }
		local function note(): (string, boolean)
			local plan = PetLogic.planEvolve(profile, ids, offered.trade)
			return PetInfo.evolveNote(pets, plan, 3)
		end
		t.expect((note())).toBe(T.evolveTakesFollow)
		profile.followers = {}
		t.expect((note())).toBe(T.evolveTakesSlot)
		profile.exhibit["3"] = "f"
		t.expect((note())).toBe(T.evolveBaseRisk)
		profile.exhibit["3"] = nil
		profile.exhibit["4"] = "f"
		t.expect((note())).toBe(T.evolveTakesSlot)
		profile.exhibit = {}
		t.expect((note())).toBe("")
		profile.followers = { "f" }
		pets.d.sk = 8
		local warningText, warning = note()
		t.expect(warning).toBe(true)
		t.expect(warningText == T.evolveTakesFollow).toBe(false)
		offered.trade.d = true
		local stale, reason = PetLogic.planEvolve(profile, ids, offered.trade)
		t.expect(stale).toBe(nil)
		t.expect(reason).toBe("in trade")
		all.f = nil
		pets.d.sk = nil
		ctx.slots = 1
		t.expect(rows(PetInfo.describe("a", ctx)).onShow.value).toBe(T.notEarning)
		-- top stars; unknown pet
		pets.e = rec("e", { stars = 5 })
		t.expect(rows(PetInfo.describe("e", ctx)).evolve.value).toBe(T.evolveMax)
		t.expect(PetInfo.describe("nope", ctx)).toBe(nil)

		-- no size words or size line any more (rev 51); the PetInfo helpers are gone
		t.expect((PetInfo :: any).sizeWord).toBe(nil)
		t.expect((PetInfo :: any).sizeText).toBe(nil)
		t.expect((PetInfo :: any).SIZE_WORDS).toBe(nil)
		-- no animal chip without a sizeClass; "Medium species" with one
		local hadClass = sp.sizeClass
		sp.sizeClass = nil
		t.expect(PetInfo.describe("a", ctx).animal).toBe(nil)
		sp.sizeClass = "medium"
		t.expect(PetInfo.describe("a", ctx).animal).toBe("Medium")
		sp.sizeClass = hadClass

		-- The same size label serves the Bestiary and Pets. A small individual
		-- of a giant species still has its own independent specimen label.
		for _, species in
			{ "wandering_bellshrine", "seraph_owl", "lanternwhale", "solar_phoenix", "star_mammoth", "star_koi_dragon" }
		do
			pets.g = rec("g", { sp = species, sz = 0.85 })
			local giant = PetInfo.describe("g", ctx)
			t.expect(PetInfo.speciesSize(species)).toBe("Giant")
			t.expect(giant.animal).toBe("Giant")
			t.expect(giant.size).toBe("Small")
		end
		pets.g = nil
		t.expect(PetInfo.speciesSize("obsidian_drake")).toBe("Huge")
		t.expect(PetInfo.speciesSize("missing")).toBe(nil)

		-- numbers (the evolve line names no species since QA 2026-12-04, so no plurals)
		t.expect((PetInfo :: any).plural).toBe(nil)
		t.expect(PetInfo.number(1)).toBe("1")
		t.expect(PetInfo.number(1.3)).toBe("1.3")
		t.expect(PetInfo.number(2.555)).toBe("2.56")
		t.expect(PetInfo.number(0 / 0)).toBe("0")
	end)

	t.test("Pets panel stat lines never overlap: measured heights on every frame (owner playtest)", function()
		-- owner 2026-12-04: "the size text overlaps the other fields". The worst case: the longest
		-- species name (the title, the evolve line) at size 2.6, the longest zone, rarity and variant
		-- chip, on show + following, and a locked match. Rev 51: no size line any more.
		local longest = PetsConfig.list[1]
		for _, s in PetsConfig.list do
			if utf8.len(s.name) > utf8.len(longest.name) then
				longest = s
			end
		end
		local zone = Biomes.list[1]
		for _, b in Biomes.list do
			if utf8.len(b.name) > utf8.len(zone.name) then
				zone = b
			end
		end
		local function base(id: string, lk: boolean): any
			-- Spark S+ (QLT-02): the longest Spark line and chip, the largest mark
			local r = { id = id, sp = longest.id, sz = 2.6, va = "golden", stars = 2, lk = lk, bd = false, sk = 9 }
			r.src, r.at, r.zn = "thaw", 1764806400, zone.id
			return r
		end
		local pets = { a = base("a", false), b = base("b", true) }
		local ctx = {
			pets = pets,
			exhibit = { ["2"] = "a", ["3"] = "b" },
			slots = 4,
			followers = {}, -- both on show: neither follows (R40)
			incomeMult = 12.75,
			date = function(_at: number): string
				return "Dec 24, 2026"
			end,
		}
		local views = { PetInfo.describe("a", ctx), PetInfo.describe("b", ctx) }
		-- rev 51: Spark is the first line (no size line), its own modifier only
		local spark = views[1].rows[1]
		t.expect(spark.key).toBe("spark")
		t.expect(spark.value).toBe("S+, +25% income")
		local function longestOf(list: { string }): string
			local best = ""
			for _, s in list do
				if utf8.len(s) > utf8.len(best) then
					best = s
				end
			end
			return best
		end
		local function valuesOf(map: { [string]: string }): { string }
			local out = {}
			for _, v in map do
				table.insert(out, v)
			end
			return out
		end
		local rarityNames = {}
		for _, r in Rarities.list do
			table.insert(rarityNames, r.name)
		end
		-- the detail's chips in order: rarity, Spark (its plate's mark adds width), variant, stars (spec
		-- rev 152: no animal-size chip)
		local chipTexts = {
			longestOf(rarityNames),
			SparkView.chip(9),
			longestOf(valuesOf(T.variants)),
			"★5",
		}
		local chipExtra = { 0, PetInfo.sparkChipExtra(9), 0, 0 }
		t.expect(chipTexts[2]).toBe("Spark S+")
		t.expect(chipExtra[2] > 0).toBe(true)

		-- A conservative stand-in for TextService:GetTextSize (18 px Builder Sans Bold, or the 22 px
		-- display font for the name): every character 0.62 em, lines 20 (26) px, greedy word wrap, "\n"
		-- starts a line; a word wider than the width counts as an overflow (TextWrapped would break it).
		local CHAR, LINE = 0.62 * 18, 20
		local overflow = 0
		local function measure(text: string, width: number, titleSize: number?): (number, number)
			local cw, lh = CHAR, LINE
			if titleSize then
				cw, lh = 0.62 * titleSize, math.ceil(titleSize * 1.18)
			end
			local lines, widest = 0, 0
			for _, para in string.split(text, "\n") do
				local x = 0
				lines += 1
				for _, word in string.split(para, " ") do
					local ww = (utf8.len(word) or #word) * cw
					if ww > width then
						overflow += 1
					end
					if x > 0 and x + cw + ww > width then
						lines += 1
						widest = math.max(widest, x)
						x = ww
					else
						x += (if x > 0 then cw else 0) + ww
					end
				end
				widest = math.max(widest, x)
			end
			return widest, lines * lh
		end

		-- every label fits its column on one line
		for key, label in T.stat do
			local lw = measureReal(label, 1e5, 18)
			t.expect(`{key} label {lw <= CollectionLayout.SUMMARY_LABEL_W}`).toBe(`{key} label true`)
		end

		local G = CollectionLayout.GAP
		local seen = { beside = false, inInfo = false, smallTitle = false, chipRow = false, chipWrap = false }
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local box = L.pane or { x = 0, y = 0, w = w, h = h }
			local D = CollectionLayout.detail(box.w, box.h, not L.wide)
			for v, view in views do
				local check = checker(t, `{dev.name} view {v}`)
				local values = {}
				for i, r in view.rows do
					values[i] = r.value
				end
				overflow = 0
				local S = CollectionLayout.stats(D, longest.name, chipTexts, values, measure, chipExtra)
				check("one line per value", #S.values == #values and #S.labels == #values)
				check("content is the info width less the scroll bar", near(S.content, S.info.w - 6))
				-- the header block (name and chips) and the model both end at or above the lines' top
				local top = S.info.y
				check("header block ends above the lines", S.header.y + S.header.h <= top - G + EPS)
				if D.form == "column" then -- (row form: the lines sit beside the model)
					check("model ends above the lines", D.preview.y + D.preview.h <= top - G + EPS)
				end
				check("name ends above the lines", S.title.y + S.title.h <= top - G + EPS)
				check("lines keep their bottom", near(S.info.y + S.info.h, D.info.y + D.info.h))
				check("lines keep their width", near(S.info.x, D.info.x) and near(S.info.w, D.info.w))
				check("lines at least two lines tall", S.info.h >= CollectionLayout.INFO_MIN_H - EPS)
				check("name clear of the model", apart(S.title, D.preview))
				check("name inside the detail", inside(S.title, box.w, box.h))
				if not D.back then
					-- the pane's name: as tall as it wraps
					local _, th = measure(longest.name, S.title.w - CollectionLayout.WRAP_SLACK, S.titleSize)
					check("name as tall as it wraps", S.title.h >= th + 6 - EPS)
					check("pane name wrapped, every word whole", S.titleWrapped and S.titleWhole)
					check("pane name 18-22 px", S.titleSize >= CollectionLayout.TITLE_SMALL and S.titleSize <= 22)
				else
					-- a page's name on the Back row: one line at 22 px, else up to two lines at 18 px
					local tw, th = measure(longest.name, S.title.w - CollectionLayout.WRAP_SLACK, S.titleSize)
					if S.titleSize == CollectionLayout.TITLE_TEXT then
						check("page name on one line", not S.titleWrapped and tw <= S.title.w - EPS)
					else
						seen.smallTitle = true
						check(
							"long page name small and wrapped",
							S.titleSize == CollectionLayout.TITLE_SMALL and S.titleWrapped
						)
						check("long page name fits two lines in the row", th <= S.title.h + EPS and th <= 2 * 22 + EPS)
					end
				end
				-- chips: flow left to right, wrap only when the next one does not fit, never overlap
				local cb = S.chipsBox
				check("chips count", #S.chips == #chipTexts)
				for i, c in S.chips do
					check(`chip {i} inside its frame`, inside(c, cb.w, cb.h) and near(c.h, CollectionLayout.CHIP_H))
					local tw = measure(chipTexts[i], 1e5)
					check(`chip {i} fits its text`, c.w >= math.min(cb.w, tw + 16 + chipExtra[i]) - EPS)
					if i == 1 then
						check("first chip at the frame's top-left", near(c.x, 0) and near(c.y, 0))
					else
						local prev = S.chips[i - 1]
						if near(prev.y, c.y) then
							-- Studio round 4 (2026-12-05): 6-7 px between Common / Spark S+ / Normal / Small animal
							-- on the 667x375 phone and at 1080p; the rule is the literal 12 px, not the constant
							local across = c.x - (prev.x + prev.w)
							seen.chipRow = true
							check(`chips {i - 1}/{i} one gap`, near(across, CollectionLayout.CHIP_GAP))
							check(`chips {i - 1}/{i} at least {RULE_GAP} px apart ({across})`, across >= RULE_GAP - EPS)
						else
							local down = c.y - (prev.y + prev.h)
							seen.chipWrap = true
							check(
								`chip {i} wraps only when needed`,
								near(c.x, 0)
									and near(c.y, prev.y + CollectionLayout.CHIP_H + CollectionLayout.CHIP_GAP)
									and prev.x + prev.w + CollectionLayout.CHIP_GAP + c.w > cb.w - EPS
							)
							check(`chip rows {i - 1}/{i} at least {RULE_GAP} px apart ({down})`, down >= RULE_GAP - EPS)
						end
					end
					for j, d in S.chips do
						if j > i then
							check(`chips {i}/{j} apart`, apart(c, d))
						end
					end
				end
				local firstY = 0
				if S.chipsInInfo then
					seen.inInfo = true
					check("chips atop the lines", near(cb.x, 0) and near(cb.y, 0) and cb.w <= S.content + EPS)
					firstY = cb.h + CollectionLayout.LINE_GAP
				else
					seen.beside = true
					local dc = D.chips
					check("chips beside the model", dc ~= nil and near(cb.x, dc.x) and near(cb.w, dc.w))
					check("chips inside the detail", inside(cb, box.w, box.h))
					check("chips clear of the model and the name", apart(cb, D.preview) and apart(cb, S.title))
					check("chips clear of the lines", apart(cb, S.info))
					check("chips under the name", cb.y >= S.title.y + S.title.h - EPS or cb.x >= S.title.x + S.title.w)
				end
				-- lines: stacked with one 4 px gap, each value as tall as its measured text
				for i, val in S.values do
					local lab = S.labels[i]
					local text = values[i]
					check(`line {i} label column`, near(lab.x, 0) and near(lab.w, CollectionLayout.LABEL_W))
					check(`line {i} label on the value's first line`, near(lab.y, val.y) and lab.h <= val.h + EPS)
					check(`line {i} value beside the label`, near(val.x, lab.x + lab.w))
					check(`line {i} value inside the canvas`, val.x + val.w <= S.content + EPS and val.w > 0)
					local _, th = measure(text, val.w - CollectionLayout.WRAP_SLACK)
					check(`line {i} value fits its height`, val.h >= th + CollectionLayout.LINE_PAD - EPS)
					check(`line {i} at least one line tall`, val.h >= CollectionLayout.LINE_H - EPS)
					if i == 1 then
						check("first line under the chips", val.y >= firstY - EPS)
					else
						local prev = S.values[i - 1]
						check(`lines {i - 1}/{i} one gap`, near(val.y - (prev.y + prev.h), CollectionLayout.LINE_GAP))
					end
					for j, other in S.values do
						if j > i then
							local a = { x = 0, y = val.y, w = S.content, h = val.h }
							local b = { x = 0, y = other.y, w = S.content, h = other.h }
							check(`lines {i}/{j} apart`, apart(a, b))
						end
					end
				end
				check("no word wider than its column", overflow == 0)
				local last = S.values[#S.values]
				check("canvas ends at the last line", near(S.canvas, last.y + last.h))
				-- the lines box stays clear of the actions and the model (it scrolls its canvas)
				for k, a in D.actions do
					check(`info clear of action {k}`, apart(S.info, a) and S.info.y + S.info.h <= a.y - G + EPS)
				end
				check("info clear of the model", apart(S.info, D.preview))
			end
		end
		-- both chip placements are exercised by the frames (beside: panes, portrait pages; atop the
		-- lines: landscape phone pages)
		t.expect(seen.beside and seen.inInfo).toBe(true)
		t.expect(seen.smallTitle).toBe(true) -- the 320 px frame's page: "Starlight Axolotl King" in two lines
		t.expect(seen.chipRow and seen.chipWrap).toBe(true) -- both gap checks ran (chips side by side and wrapped)

		-- a pane too short for the chips beside the model: they move atop the lines, which start
		-- under the model and the name
		local D = CollectionLayout.detail(252, 230, false)
		local S = CollectionLayout.stats(D, longest.name, chipTexts, { "a", "b" }, measure, chipExtra)
		t.expect(S.chipsInInfo).toBe(true)
		t.expect(S.values[1].y >= S.chipsBox.h + CollectionLayout.LINE_GAP - EPS).toBe(true)
		t.expect(S.info.y >= math.max(D.preview.y + D.preview.h, S.title.y + S.title.h) + G - EPS).toBe(true)
	end)

	t.test("Pets panel name wraps only at spaces: 22-18 px, else one line with an ellipsis (QA 2026-12-04)", function()
		-- QA 2026-12-04 (03-pets-*.jpg): "Elderbar / k Bear" and "Silverbirch / ch Stag" in the pane's
		-- 76 px name; TextWrapped breaks a word wider than the label. The stand-in for TextService below
		-- refuses to wrap a name at a width narrower than one of its words (the label would break
		-- inside it); one line (width 1e5) is always allowed.
		local refused: { string } = {}
		local function stub(em: number): (string, number, number?) -> (number, number)
			return function(text: string, width: number, titleSize: number?): (number, number)
				local size = titleSize or 18
				local cw = em * size
				local lines, widest, x = 1, 0, 0
				for _, word in string.split(text, " ") do
					local ww = (utf8.len(word) or #word) * cw
					if titleSize and width < 1e5 and ww > width + EPS then
						table.insert(refused, `"{text}" at {size} px in {math.floor(width)} px`)
					end
					if x > 0 and x + cw + ww > width then
						lines += 1
						widest = math.max(widest, x)
						x = ww
					else
						x += (if x > 0 then cw else 0) + ww
					end
				end
				return math.max(widest, x), lines * math.ceil(size * 1.18)
			end
		end
		-- the stub bites: the old rule wrapped "Elderbark Bear" at 22 px in the 72 px measure width
		stub(0.45)("Elderbark Bear", 72, 22)
		t.expect(#refused).toBe(1)
		table.clear(refused)

		local titles = { "Elderbark Bear", "Silverbirch Stag", "Bo", "Sir Fluffington" }
		for _, sp in PetsConfig.list do
			table.insert(titles, sp.name)
		end
		-- nicknames (rev 50, at most 20 characters): one long word, a long word after a short one
		table.insert(titles, "Snowflakeforeverrrrr")
		table.insert(titles, "Mister Snowflakeeeee")
		local nick = { ["Bo"] = true, ["Sir Fluffington"] = true }
		nick["Snowflakeforeverrrrr"], nick["Mister Snowflakeeeee"] = true, true
		local chipTexts, values = { "Legendary", "Normal" }, { "C+, +3% income", "41.2/s" }
		local small, slack = CollectionLayout.TITLE_SMALL, CollectionLayout.WRAP_SLACK
		local frames: { any } = {}
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local box = L.pane or { x = 0, y = 0, w = w, h = h }
			table.insert(frames, { name = dev.name, D = CollectionLayout.detail(box.w, box.h, not L.wide) })
		end
		-- the QA's pane: 1080p with three card columns (before `choose` kept every species word whole)
		table.insert(frames, { name = "QA 246 px pane", D = CollectionLayout.detail(246, 450, false), qa = true })
		local seen = { shrunk = false, ellipsis = false }
		for _, f in frames do
			for _, em in { 0.45, 0.62 } do
				local measure = stub(em)
				local function widestWord(title: string, size: number): number
					local best = 0
					for _, word in string.split(title, " ") do
						best = math.max(best, (utf8.len(word) or #word) * em * size)
					end
					return best
				end
				for _, title in titles do
					local check = checker(t, `{f.name} {em} em "{title}"`)
					table.clear(refused)
					local S = CollectionLayout.stats(f.D, title, chipTexts, values, measure)
					local aw = S.title.w - slack
					local ww = widestWord(title, S.titleSize)
					check("never asked to wrap inside a word", #refused == 0)
					check("18-22 px", S.titleSize >= small and S.titleSize <= CollectionLayout.TITLE_TEXT)
					check("whole means every word fits", S.titleWhole == (ww <= aw + EPS))
					check("wrapped only when whole", not S.titleWrapped or S.titleWhole)
					if not S.titleWhole then
						seen.ellipsis = true
						check("cut only at the floor", S.titleSize == small and not S.titleWrapped)
					end
					if f.D.back == nil then
						check("pane name wraps when whole", S.titleWrapped == S.titleWhole)
						if S.titleSize < CollectionLayout.TITLE_TEXT then
							seen.shrunk = true
							check(
								"shrinks only as far as needed",
								widestWord(title, S.titleSize + CollectionLayout.TITLE_STEP) > aw
							)
						end
						-- species names in a pane `choose` keeps: whole, never an ellipsis
						if em == 0.45 and not f.qa and not nick[title] then
							check("species name whole in the pane", S.titleWhole)
						end
					elseif S.titleSize == CollectionLayout.TITLE_TEXT then
						check("page name on one line", not S.titleWrapped and measure(title, 1e5, 22) <= aw + EPS)
					end
				end
			end
		end
		t.expect(seen.shrunk and seen.ellipsis).toBe(true)

		-- `choose` with the Studio widths (2026-12-04: "Starlight Axolotl King" is 151 px in Builder Sans
		-- Bold 18, 0.38 em, and 199 px in Fredoka One 22, 0.41 em) on the QA's 1080p case (690 px, three
		-- card columns, a 258 px pane, "Elderbar / k Bear"; spec rev 152: with 120 px cards under the
		-- strip and the toolbar the same case is a 650 x 560 body with a 254 px pane): the lines alone
		-- allow three columns, the widest species word ("Lanternwhale") at 18 px does not, so the pane
		-- gets two
		local function studio(text: string, width: number, titleSize: number?): (number, number)
			local size = titleSize or 18
			local cw = (if titleSize then 0.41 else 0.38) * size
			local lines, widest, x = 1, 0, 0
			for _, word in string.split(text, " ") do
				local ww = (utf8.len(word) or #word) * cw
				if x > 0 and x + cw + ww > width then
					lines += 1
					widest = math.max(widest, x)
					x = ww
				else
					x += (if x > 0 then cw else 0) + ww
				end
			end
			return math.max(widest, x), lines * size
		end
		local ref = PetInfo.reference()
		local qw, qh = 650, 560
		local P3 = CollectionLayout.panel(qw, qh, { form = { page = false, cols = 3 } })
		t.expect(P3.cols).toBe(3)
		local D3 = CollectionLayout.detail((P3.pane :: any).w, (P3.pane :: any).h, false)
		local S3 = CollectionLayout.stats(D3, ref.title, ref.chips, ref.values, studio, ref.chipExtra)
		t.expect(CollectionLayout.linesShown(S3) >= CollectionLayout.PANE_LINES).toBe(true)
		t.expect(studio("Elderbark", 1e5, 22) > D3.title.w - slack).toBe(true) -- the QA's break
		t.expect(CollectionLayout.paneShows(qw, qh, 3, ref, studio)).toBe(false)
		local f = CollectionLayout.choose(qw, qh, ref, studio)
		t.expect(f.page == false and f.cols == 2).toBe(true)
		local P2 = CollectionLayout.panel(qw, qh, { form = f })
		local D2 = CollectionLayout.detail((P2.pane :: any).w, (P2.pane :: any).h, false)
		local S2 = CollectionLayout.stats(D2, "Elderbark Bear", chipTexts, values, studio)
		t.expect(S2.titleWhole and S2.titleWrapped and S2.titleSize == CollectionLayout.TITLE_TEXT).toBe(true)

		-- the evolve line stays one line in the panes (the QA saw its second line cut at the lines' bottom)
		local evolve = string.format(T.evolveMore, 1, 3, 2)
		t.expect(evolve).toBe("1/3: 2 more like this")
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			if L.pane then
				local D = CollectionLayout.detail(L.pane.w, L.pane.h, false)
				local S = CollectionLayout.stats(D, "Silverbirch Stag", chipTexts, { "41.2/s", evolve }, measureReal)
				t.expect(`{dev.name} evolve {S.values[2].h}`).toBe(`{dev.name} evolve {CollectionLayout.LINE_H}`)
			end
		end
	end)

	t.test("Pets panel pane only where it shows the chips and three lines unscrolled (else the page)", function()
		local ref = PetInfo.reference()
		-- the reference: the longest name, the longest chips, the Spark S+ line and long incomes (rev 51: no size line)
		local longestName = ""
		for _, sp in PetsConfig.list do
			if utf8.len(sp.name) > utf8.len(longestName) then
				longestName = sp.name
			end
		end
		t.expect(ref.title).toBe(longestName)
		-- four chips with Spark (QLT-02): its "Spark S+" plate and mark measured like the others; spec rev
		-- 152: no animal-size chip
		t.expect(#ref.chips).toBe(4)
		t.expect(ref.chips[2]).toBe("Spark S+")
		t.expect(ref.chipExtra ~= nil and ref.chipExtra[2] == PetInfo.sparkChipExtra(9)).toBe(true)
		t.expect(ref.values[1]).toBe("S+, +25% income")
		t.expect(#ref.values >= CollectionLayout.PANE_LINES).toBe(true)
		t.expect(CollectionLayout.PANE_LINES).toBe(3)
		-- every word of every species name, once (the pane's name must fit the widest whole)
		local words: { [string]: boolean } = {}
		for _, word in ref.words do
			t.expect(words[word]).toBe(nil)
			words[word] = true
		end
		local widest = 0
		for _, sp in PetsConfig.list do
			for _, word in string.split(sp.name, " ") do
				t.expect(words[word]).toBe(true)
				widest = math.max(widest, (measureReal(word, 1e5, CollectionLayout.TITLE_SMALL)))
			end
		end
		local function shown(w: number, h: number, cols: number): number
			local L = CollectionLayout.panel(w, h, { form = { page = false, cols = cols } })
			local D = CollectionLayout.detail(L.pane.w, L.pane.h, false)
			local S = CollectionLayout.stats(D, ref.title, ref.chips, ref.values, measureReal, ref.chipExtra)
			return CollectionLayout.linesShown(S)
		end
		local want = {
			["Fire HD 10"] = true,
			["iPad 10th gen"] = true,
			["HD 1080"] = false,
			["Console 1080 (Large)"] = true,
		}
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local f = formOf(w, h)
			local check = checker(t, dev.name)
			check("page per the measured rule", f.page == (dev.page == true))
			if want[dev.name] ~= nil then
				check(if want[dev.name] then "gets the page" else "keeps the pane", f.page == want[dev.name])
			end
			local L0 = CollectionLayout.panel(w, h)
			if not f.page then
				-- the pane shows the chips and three lines and fits every species word in the name at
				-- 18 px (QA 2026-12-04), with the most card columns that allow it
				check("three lines unscrolled", shown(w, h, f.cols) >= 3)
				check("pane shows", CollectionLayout.paneShows(w, h, f.cols, ref, measureReal))
				local pane = CollectionLayout.panel(w, h, { form = f }).pane
				local D = CollectionLayout.detail(pane.w, pane.h, false)
				check("every species word fits the name at 18 px", widest <= D.title.w - CollectionLayout.WRAP_SLACK)
				if f.cols < L0.cols then
					check(
						"one more card column would hide a line or cut a name",
						not CollectionLayout.paneShows(w, h, f.cols + 1, ref, measureReal)
					)
				end
			elseif L0.wide then
				-- a wide body that gets the page: no column count gives a pane that shows
				for cols = L0.cols, 1, -1 do
					check(`{cols} columns: no pane`, not CollectionLayout.paneShows(w, h, cols, ref, measureReal))
				end
			end
		end
	end)

	t.test("TAL-01-AC5 the bonus line leads the detail and shows unscrolled on every frame (QA 2026-12-05)", function()
		-- Studio QA 2026-12-05 (petmeta-qa, 04-pets-detail-bonus-on-show-667.jpg): the Bonus line was the
		-- last of nine rows in an 81 px scroll on the 667 x 375 phone. It is now the first line, before
		-- the chips where those scroll with the lines (landscape phones), so the detail shows it at once.
		-- The longest line any pet shows (40 characters at most) on the worst-case detail: the longest
		-- name, all five chips, Spark S+, on show.
		local BonusText = require(Shared.Logic.BonusText) :: any
		local BonusLogic = require(Shared.Logic.BonusLogic) :: any
		local Abilities = require(Shared.Config.Abilities) :: any
		local longestLine = ""
		for _, sp in PetsConfig.list do
			local text = BonusText.talentLine(sp.id, 5)
			if text then
				-- "(max)" only where the line can reach its limit: every talent can (the per-kind cap),
				-- a follower skill only when skillLine says so (rev 106 Frost aura: +16 % at star 5 of
				-- the +20 % cap, never "(max)"; OVH-03, as BonusLogic.compute and PetMeta.spec)
				local skill = Abilities.pet[sp.id]
				local atMax = true
				if skill then
					atMax = select(2, BonusLogic.skillLine(skill.id, BonusLogic.units(sp.rarity)))
				end
				if atMax then
					text ..= UiText.petMeta.max
				end
				if utf8.len(text) > utf8.len(longestLine) then
					longestLine = text
				end
			end
		end
		t.expect(#longestLine > 0 and utf8.len(longestLine) <= BonusText.MAX_LENGTH).toBe(true)
		local longest = PetsConfig.list[1]
		for _, sp in PetsConfig.list do
			if utf8.len(sp.name) > utf8.len(longest.name) then
				longest = sp
			end
		end
		local rec = { id = "a", sp = longest.id, sz = 1, va = "golden", stars = 2, sk = 9, src = "thaw", at = 1 }
		local ctx: any = {
			pets = { a = rec },
			exhibit = { ["1"] = "a" },
			slots = 4,
			followers = {},
			incomeMult = 12.75,
			date = function(_at: number): string
				return "Dec 24, 2026"
			end,
			bonus = { a = { k = "thaw", v = 0.6, st = "max" } },
		}
		local view = PetInfo.describe("a", ctx)
		t.expect(view.rows[1].key).toBe("bonus")
		t.expect(PetInfo.leadCount(view.rows)).toBe(1)
		ctx.bonus = nil
		t.expect(PetInfo.leadCount(PetInfo.describe("a", ctx).rows)).toBe(0) -- no line: Spark leads
		local values = { longestLine }
		for i = 2, #view.rows do
			values[i] = view.rows[i].value
		end
		local ref = PetInfo.reference()
		local G = CollectionLayout.GAP
		local seen = { inInfo = false, beside = false }
		for _, dev in DEVICES do
			local check = checker(t, dev.name)
			local w, h = bodyOf(dev)
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local box = L.pane or { x = 0, y = 0, w = w, h = h }
			local D = CollectionLayout.detail(box.w, box.h, not L.wide)
			local S = CollectionLayout.stats(D, ref.title, ref.chips, values, measureReal, ref.chipExtra, 1)
			local first = S.values[1]
			check("bonus line at the lines' top", first.y < 1e-6)
			check("bonus line whole in the lines box, unscrolled", first.y + first.h <= S.info.h + 1e-6)
			check("lines box inside the visible detail", S.info.y + S.info.h <= box.h + 1e-6)
			check("lines box above the actions", S.info.y + S.info.h <= D.actions[1].y - G + 1e-6)
			local _, th = measureReal(longestLine, first.w - CollectionLayout.WRAP_SLACK)
			check("bonus line as tall as its text", first.h >= th + CollectionLayout.LINE_PAD - 1e-6)
			if S.chipsInInfo then
				seen.inInfo = true
				-- the chips follow the bonus line, then the other lines, one gap apart, nothing overlaps
				local cb = S.chipsBox
				check(
					"chips one gap under the bonus line",
					math.abs(cb.y - (first.y + first.h + CollectionLayout.LINE_GAP)) < 1e-6
				)
				check(
					"second line one gap under the chips",
					S.values[2].y >= cb.y + cb.h + CollectionLayout.LINE_GAP - 1e-6
				)
			else
				seen.beside = true
				check(
					"second line one gap under the bonus line",
					math.abs(S.values[2].y - (first.y + first.h + CollectionLayout.LINE_GAP)) < 1e-6
				)
			end
			for i = 2, #S.values do
				check(`line {i} under the line before`, S.values[i].y >= S.values[i - 1].y + S.values[i - 1].h - 1e-6)
			end
			if dev.name == "667x375 phone" or dev.name == "320 px safe width (small portrait phone)" then
				print(`[TAL-01-AC5] {dev.name}: {D.form}, lines box {S.info.h} px, bonus line {first.h} px`)
			end
			-- without a lead the chips stay first (the old order, every other caller)
			local S0 = CollectionLayout.stats(D, ref.title, ref.chips, values, measureReal, ref.chipExtra)
			if S0.chipsInInfo then
				check("no lead: chips first", S0.chipsBox.y < 1e-6)
			end
		end
		t.expect(seen.inInfo and seen.beside).toBe(true) -- landscape pages and portrait pages / panes
	end)

	t.test("Specimen labels are independent of the species and preserve exact record boundaries", function()
		local cases: { { any } } = {
			{ 0.8, "Small" },
			{ 0.99, "Small" },
			{ 1, "Regular" },
			{ 1.25, "Large" },
			{ 1.6, "Huge" },
			{ 2.1, "Giant" },
			{ 2.6, "Giant" },
			{ 0 / 0, "Regular" },
			{ math.huge, "Regular" },
		}
		for _, pair in cases do
			t.expect(SpecimenSize.label(pair[1])).toBe(pair[2])
		end
		t.expect(SpecimenSize.range(1, 1.23)).toBe("Regular")
		t.expect(SpecimenSize.range(0.8, 2.6)).toBe("Small – Giant")
	end)
	t.test("Pets window centres on the display and shows three columns alongside desktop details", function()
		for _, dev in DEVICES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			local r = CollectionLayout.panelRect(l)
			local check = checker(t, dev.name)
			check("on screen", r.x >= 0 and r.y >= 0 and r.x + r.w <= l.w + EPS and r.y + r.h <= l.h + EPS)
			if l.compact then
				local standard = HudLayout.cardRect(l)
				check("compact unchanged", standard.w == r.w and standard.h == r.h)
			else
				check("centred", math.abs(r.y * 2 + r.h - l.h) < EPS)
				local centred = CollectionLayout.panelRect(l, -29 / scale)
				check("top bar compensated", math.abs((centred.y * 2 + centred.h - l.h) * scale + 58) < EPS)
				check("safe", centred.y >= 8 - EPS and centred.y + centred.h <= l.h - 8 + EPS)
			end
			local w, h = r.w - 32, r.h - 80
			for slots = 1, 5 do
				local form = CollectionLayout.choose(w, h, PetInfo.reference(), measureReal, slots)
				local L = CollectionLayout.panel(w, h, { form = form, slots = slots })
				if dev.name == "HD 1080" or dev.name == "Average Windows" then
					check("3 columns with pane", L.cols == 3 and L.pane and L.pane.w >= 350)
				end
				if L.pane then
					check("list separate", L.list.x + L.list.w <= L.pane.x + EPS and L.pane.x + L.pane.w <= w + EPS)
				end
			end
		end
	end)

	t.test("Pets labels the species class and individual roll independently for mixed types", function()
		for _, example in
			{
				{ sp = "ripple_otter", roll = 1.4, species = "Small", pet = "Large" },
				{ sp = "geode_tortoise", roll = 1.8, species = "Medium", pet = "Huge" },
				{ sp = "tidepool_slime", roll = 0.9, species = "Small", pet = "Small" },
				{ sp = "ember_salamander", roll = 1.1, species = "Tiny", pet = "Regular" },
			}
		do
			local ctx: any = {
				pets = {
					a = {
						id = "a",
						sp = example.sp,
						sz = example.roll,
						va = "normal",
						stars = 1,
						sk = 3,
						src = "thaw",
						at = 1,
					},
				},
				exhibit = {},
				slots = 4,
				followers = {},
				incomeMult = 1,
			}
			local rows = PetInfo.details(PetInfo.describe("a", ctx))
			t.expect(rows[3].value).toBe(example.species)
			t.expect(rows[4].value).toBe(example.pet)
			for _, row in rows do
				t.expect(row.label ~= "").toBe(true)
			end
		end
	end)

	t.test("Pets summary fits type, rolled size, income and ability before secondary details", function()
		local rec = { id = "a", sp = "snow_penguin", sz = 1.23, va = "normal", stars = 2, sk = 9, src = "thaw", at = 1 }
		local ctx: any = {
			pets = { a = rec },
			exhibit = {},
			slots = 4,
			followers = {},
			incomeMult = 1,
			bonus = { a = { k = "thaw", v = 0.6, st = "max" } },
		}
		local view = PetInfo.describe("a", ctx)
		local rows, lead = PetInfo.details(view)
		t.expect(rows[1].key).toBe("bonus")
		t.expect(rows[1].label).toBe("Ability")
		t.expect(rows[1].dim).toBe(false)
		t.expect(rows[2].value).toBe("Avian + Aquatic")
		t.expect(rows[3].key).toBe("income")
		t.expect(rows[2].label).toBe("Type")
		t.expect(rows[3].label).toBe("Income")
		t.expect(rows[4].label).toBe("Species size")
		t.expect(rows[4].value).toBe(view.animal)
		t.expect(rows[5].label).toBe("This pet's size")
		t.expect(rows[5].value).toBe("Regular")
		ctx.bonus.a.st = "off"
		local inactive = PetInfo.details(PetInfo.describe("a", ctx))
		t.expect(inactive[1].label).toBe("Ability")
		t.expect(inactive[1].dim).toBe(true)
		t.expect(lead).toBe(5)
		local values = {}
		for j, stat in rows do
			values[j] = stat.value
		end
		local ref = PetInfo.reference()
		for _, dev in DEVICES do
			local check = checker(t, dev.name)
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local panel = CollectionLayout.panelRect(
				HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			)
			local w, h = panel.w - 32, panel.h - 80
			local L = CollectionLayout.panel(w, h, { form = formOf(w, h) })
			local box = L.pane or { w = w, h = h }
			local D = CollectionLayout.detail(box.w, box.h, not L.wide)
			local S = CollectionLayout.stats(D, ref.title, ref.chips, values, measureReal, ref.chipExtra, lead, true)
			local U, info = CollectionLayout.unfold(D, S)
			for j = 1, lead do
				local r = S.values[j]
				check("summary stays inside canvas width", r.x >= 0 and r.x + r.w <= S.content + EPS)
				check(
					"summary visible without scrolling",
					r.y + r.h <= info.h + EPS and info.y + r.y + r.h <= box.h + EPS
				)
				if j > 1 then
					local prev = S.values[j - 1]
					check("summary lines apart", prev.y + prev.h <= r.y or prev.x + prev.w <= r.x)
				end
			end
			if D.form == "row" then
				if D.paired then
					check("chips use the space freed by Details", not S.more and S.chipsBox.w == S.content)
					check("summary clears title", S.title.y + S.title.h + 2 <= info.y)
					for _, chip in S.chips do
						local top = info.y + S.chipsBox.y + chip.y
						check("no half-visible badge", top + chip.h <= box.h - 3 or top >= box.h + 3)
					end
				else
					check("Details beside chips", S.more and S.more.x >= S.chipsBox.w and S.more.h >= 48)
				end
				local brief = CollectionLayout.stats(
					D,
					ref.title,
					ref.chips,
					{ unpack(values, 1, lead) },
					measureReal,
					ref.chipExtra,
					lead,
					true
				)
				local short = CollectionLayout.unfold(D, brief)
				local preview, jump, more = CollectionLayout.actionJump(short, box.h)
				if box.h < CollectionLayout.SHORT_H then
					check("Details visible on first frame", more and inside(more, box.w, box.h) and more.h >= 48)
					check(
						"Details clear of Actions",
						more and jump and more.x >= jump.x + jump.w + CollectionLayout.GAP
					)
					check("Details clear of stats and preview", more and apart(more, info) and apart(more, preview))
					check("both shortcut labels fit", more and jump and more.w >= 80 and jump.w >= 80)
					check("actions jump on short pages", jump and jump.y + jump.h <= box.h and jump.h >= 48)
					check("actions jump clears model", jump and preview.y + preview.h < jump.y)
					check("actions jump clears buttons", jump and jump.y + jump.h < short.actions[1].y)
					local frame = { x = 0, y = 0, w = box.w, h = box.h }
					local viewport, banner = CollectionLayout.pageViewport(short, frame, true)
					local four = CollectionLayout.stats(
						D,
						"Wolf",
						{ "Epic", "Spark C" },
						{ "Beast", "45K/s", "Medium", "Regular" },
						measureReal,
						nil,
						4,
						true,
						viewport.h
					)
					for _, badge in four.chips do
						local top = four.info.y + four.chipsBox.y + badge.y
						check("status leaves badges whole", top + badge.h <= viewport.h - 3 or top >= viewport.h + 3)
					end
					local model, actions, details = CollectionLayout.actionJump(short, viewport.h, viewport.y)
					check("status above viewport", banner and banner.y + banner.h + CollectionLayout.GAP <= viewport.y)
					check("model clear of shortcuts", model.h > 0 and actions and model.h < actions.y)
					check("Actions stays in place", actions and jump and actions.y + viewport.y == jump.y)
					check("Details stays in place", details and more and details.y + viewport.y == more.y)
					local restored, hidden = CollectionLayout.pageViewport(short, frame, false)
					check("status space returned", restored == frame and not hidden)
				end
				check("shorter route to actions", short.actions[1].y <= U.actions[1].y)
			end
		end
		rec.sp = "moon_maid"
		ctx.bonus = nil
		local fairy = PetInfo.details(PetInfo.describe("a", ctx))
		t.expect(fairy[2].value).toBe("No income")
	end)

	t.test("Pets panel engine: a caught pet saves its zone; a forged zone is dropped", function()
		local RunService = service("RunService")
		local ServerScriptService = service("ServerScriptService")
		local p = QaTarget.player()
		if not RunService or not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Pets = require(ServerScriptService.Server.Systems.Pets) :: any
		local PlayerData = require(ServerScriptService.Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			album = PlayerData.deepCopy(profile.album),
		}
		local ok, err = pcall(function()
			local sp = PetsConfig.list[1]
			local zone = Biomes.list[1].id
			local caught = Pets.grant(p, { sp = sp.id, sz = 1, va = "normal" }, "qa", zone)
			t.expect(caught ~= nil).toBe(true)
			t.expect(profile.pets[caught.id].zn).toBe(zone)
			t.expect(type(profile.pets[caught.id].at)).toBe("number")
			local forged = Pets.grant(p, { sp = sp.id, sz = 1, va = "normal" }, "qa", "atlantis")
			t.expect(forged ~= nil).toBe(true)
			t.expect(profile.pets[forged.id].zn).toBe(nil)
		end)
		profile.pets = saved.pets
		profile.album = saved.album
		local Sync = require(ServerScriptService.Server.Systems.Sync) :: any
		Sync.petsFull(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- FOL-01-AC4 (rev 60, R40): the place row's state for a stored, an on-show and a following pet, a
	-- pet offered in a trade and a profile with every follow slot taken; the count line; the refusal
	-- toast; no explainer text (the buttons are the place names)
	t.test("FOL-01-AC4 place row: the current place highlighted and inert, a trade disables the row", function()
		local TC = UiText.collection
		local profile = {
			pets = { s = {}, e = {}, f = {}, o = {} },
			exhibit = { ["1"] = "e" },
			followers = { "f" },
			followSlots = 1,
		}
		local g = PetLogic.guards(profile, { o = true })
		local function row(id: string, active: number?): string
			local c = PlaceLogic.control(g, id, profile.pets[id] ~= nil, active or 4)
			return `{c.current}|{c.offered}|{c.follow}|{c.base}|{c.store}`
		end
		t.expect(row("s")).toBe("stored|false|true|true|false")
		t.expect(row("e")).toBe("show|false|true|false|true")
		t.expect(row("f")).toBe("follow|false|false|true|true")
		t.expect(row("o")).toBe("stored|true|false|false|false") -- offered: the whole row off
		t.expect(row("s", 0)).toBe("stored|false|true|false|false") -- no active slot: no Base
		t.expect(row("ghost")).toBe("nil|false|false|false|false")
		-- every follow slot taken: Follow stays on (it replaces the longest-following pet, R40)
		t.expect(#profile.followers >= PlaceLogic.slots(profile.followSlots)).toBe(true)
		t.expect(PlaceLogic.control(g, "s", true, 4).follow).toBe(true)
		-- the buttons are the place names (action-named, no explainer text)
		t.expect(`{TC.follow}|{TC.base}|{TC.store}`).toBe("Follow|Base|Store")
		t.expect(UiText.followReason.slots).toBe("Follow slots full")
		t.expect(TC.unfollow).toBe(nil)
		-- spec rev 152 (owner: "overloaded"): the panel counts pets only, at the toolbar's right end; the
		-- follower and on-show counts left it (the strip's tiles show the follow slots, the base its own)
		t.expect(string.format(TC.count, 4, 500)).toBe("4 / 500 pets")
		t.expect(TC.countLine == nil and TC.countLine2 == nil and TC.following == nil).toBe(true)
		t.expect(TC.filter).toBe("Filter")
	end)
end
