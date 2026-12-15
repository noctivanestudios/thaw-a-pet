--!strict
-- Quick follow in the Pets panel (GAME_SPEC rev 126, §8 Quick follow; FOL-05; owner 2026-12-06: "I need
-- to follow and unfollow pets quickly. Now I have to scroll a long time to find the pets to unfollow,
-- to follow new ones"). Unit (also offline under Lune):
-- * AC1 Following strip on the 13 HUD frames with 1-5 follow slots, single / trades / release modes:
--   one tile per owned slot, every tile at least 48 px square, one 12 px gap between tiles and rows,
--   inside the body, the top row of the panel (spec rev 152: the actions beside its single row of
--   tiles where they fit, 12 px or more from them; every other part one gap or more under it: the
--   toolbar with Filter and the count, the actions where the row has no room, cards, pane, status),
--   the toolbar and grid one gap apart, the pane's top at the grid's, and the pane / page form.
-- * AC2 card follow toggle (spec rev 152): a 48 px touch area at the card's top right with a 32 px
--   plate, 12 px or more from the stars badge (the only badge the normal mode draws) on every card width.
-- * AC3 the decisions (Logic/QuickFollow): tile tap = unfollow, toggle = follow / unfollow, full slots:
--   swap at once with one slot, swap mode with more, a pet or follower in a trade refused, cancel; the
--   followers sort first under every sort (Logic/PetSort).
-- * AC4 the server swap (Logic/PlaceLogic.swap behind PetFollow(uid, true, out)): the new pet takes the
--   follower's place, a pet on show leaves its slot, refusals change nothing; 400 random taps through
--   the decisions and the server model keep one place per pet and never more followers than slots.
-- The engine half of AC4 (the remote's pipeline) is in tests/PetFollow.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local PetSort = require(Shared.Logic.PetSort) :: any
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local QuickFollow = require(Shared.Logic.QuickFollow) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any
local Economy = require(Shared.Config.Economy) :: any

local EPS = 1e-6
local RULE_GAP = 12 -- the owner's gap rule, as a literal
local TOUCH = 48 -- the touch floor, as a literal
local ART_H = CollectionLayout.CARD_ART

-- HUD device frames (tests/PetsPanel.spec): `page` = the detail is a page with Back.
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true, page = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true, page = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true, page = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true, page = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true, page = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true, page = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true, page = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true, page = true },
	-- rev 126: the 1366 x 768 laptop body (582 x 431) has no room for three stat lines in the pane under
	-- the strip: the measured rule gives it the page (HD 1080 keeps the pane)
	{ name = "Average Windows", w = 1365, h = 710, touch = false, page = true },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true, page = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true, page = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false, page = true },
}

-- tests/PetsPanel.spec's stand-in for TextService:GetTextSize (0.45 em a character, greedy wrap).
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

-- The panel body in logical px (tests/PetsPanel.spec).
local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	return cw - 32, ch - 80
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

local function rect(x: number, y: number, w: number, h: number): any
	return { x = x, y = y, w = w, h = h }
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function rec(id: string, extra: { [string]: any }?): any
	local r = { id = id, sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, lk = false, bd = false }
	for k, v in (extra or {}) :: { [string]: any } do
		r[k] = v
	end
	return r
end

-- A QuickFollow context over a profile-shaped table and a trade set.
local function ctxOf(profile: any, trade: { [string]: boolean }?): any
	return {
		followers = profile.followers,
		slots = PlaceLogic.slots(profile.followSlots),
		trade = trade or {},
		owned = function(id: string): boolean
			return type(profile.pets[id]) == "table"
		end,
	}
end

local function d(x: any): string
	return `{x.action}|{x.id}|{x.replace}|{x.reason}`
end

return function(t: any)
	t.test("FOL-05-AC1 Following strip on every frame: tiles, gaps, first row, the list under it", function()
		local G = CollectionLayout.GAP
		-- the widest pet count at the toolbar's right end (as the client measures it)
		local cap = Economy.COLLECTION_CAP
		local countW = (measureReal(string.format(UiText.collection.count, cap, cap), 1e5)) + 4
		t.expect(G).toBe(RULE_GAP)
		t.expect(CollectionLayout.STRIP_TILE >= TOUCH).toBe(true)
		local ref = PetInfo.reference()
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			for slots = 1, PlaceLogic.MAX_SLOTS do
				local S = CollectionLayout.strip(w, h, slots)
				local check = checker(t, `{dev.name} slots {slots}`)
				-- tiles: one per owned slot, square, >= 48, one gap apart, left and top edges
				check("one tile per slot", #S.tiles == slots)
				-- B68 D4 (the phone audit: the tiles sat 8 px under the tabs and Close): the strip starts
				-- CollectionLayout.TOP into the body, one gap under the header's 48 px row (§8: the body
				-- 64 px down, Close 8 px in)
				check("strip at the left, TOP down", near(S.rect.x, 0) and near(S.rect.y, CollectionLayout.TOP))
				local headerRow = UiSizes.CLOSE_INSET + UiSizes.CLOSE
				check("strip one gap under the header row", UiSizes.HEADER + S.rect.y >= headerRow + RULE_GAP - EPS)
				check("strip inside the body", inside(S.rect, w, h))
				check("band = TOP + strip + one gap", near(S.band, S.rect.y + S.rect.h + G))
				for i, r in S.tiles do
					check(`tile {i} square >= 48`, near(r.w, r.h) and r.w >= TOUCH - EPS)
					check(`tile {i} inside the strip`, inside(r, S.rect.w, S.rect.h))
					if i > 1 then
						local p = S.tiles[i - 1]
						if near(p.y, r.y) then
							check(`tiles {i - 1}/{i} one gap`, near(r.x - (p.x + p.w), RULE_GAP))
						else
							check(`row {i} starts at the left edge`, near(r.x, 0))
							check(`row {i} one gap under`, near(r.y - (p.y + p.h), RULE_GAP))
						end
					end
				end
				if slots == PlaceLogic.MAX_SLOTS and w >= 5 * TOUCH + 4 * RULE_GAP then
					check("five tiles on one row where they fit", S.rows == 1)
				end
				-- the panel under the strip, as the client lays it out (spec rev 152: CollectionLayout.panel,
				-- the pane / page form measured with the strip for this slot count)
				local form = CollectionLayout.choose(w, h, ref, measureReal, slots)
				check("pane / page with the strip", form.page == (dev.page == true))
				for _, variant in { "single", "trades", "release" } do
					local multi, trades = variant == "release", variant == "trades"
					local L = CollectionLayout.panel(
						w,
						h,
						{ multi = multi, trades = trades, slots = slots, form = form, countW = countW }
					)
					local vcheck = checker(t, `{dev.name} slots {slots} {variant}`)
					vcheck("the same strip", near(L.strip.rect.h, S.rect.h) and near(L.strip.band, S.band))
					-- the toolbar in body px (narrow: it scrolls inside the list)
					local origin = if L.pinned then rect(0, 0, w, h) else L.list
					local tb = rect(L.tools.x + origin.x, L.tools.y + origin.y, L.tools.w, L.tools.h)
					local parts: { [string]: any } = { toolbar = tb, list = L.list, status = L.status }
					-- PET-03 (spec rev 171): on the landscape phones the Filter is a square on the strip's
					-- row (body px, checked with the actions there) and the toolbar may be empty (0 px)
					if not L.filterBeside then
						parts.filter = rect(tb.x + L.filter.x, tb.y + L.filter.y, L.filter.w, L.filter.h)
					end
					if tb.h <= 0 then
						parts.toolbar = nil
					end
					if L.count then
						parts.count = rect(tb.x + L.count.x, tb.y + L.count.y, L.count.w, L.count.h)
					end
					if L.pane then
						parts.pane = L.pane
					end
					if L.actionsBeside then
						-- the actions share the strip's single row: right of the tiles, one gap or more away
						vcheck("strip one row", S.rows == 1)
						local besides = table.clone(L.actions)
						if L.filterBeside then
							table.insert(besides, 1, L.filter)
						end
						for i, a in besides do
							vcheck(`action {i} inside the body`, inside(a, w, h))
							vcheck(
								`action {i} within the strip's row`,
								a.y >= S.rect.y - EPS and a.y + a.h <= S.rect.y + S.rect.h + EPS
							)
							vcheck(
								`action {i} one gap under the header row`,
								UiSizes.HEADER + a.y >= headerRow + RULE_GAP - EPS
							)
							for j, r in S.tiles do
								vcheck(`action {i} 12 px from tile {j}`, HudLayout.distance(a, r) >= RULE_GAP - EPS)
							end
						end
					else
						for i, a in L.actions do
							parts[`action {i}`] = rect(tb.x + a.x, tb.y + a.y, a.w, a.h)
						end
					end
					local stripBottom = S.rect.y + S.rect.h
					for name, r in parts do
						-- narrow: the toolbar scrolls in the list (clipped by it), so it starts inside the
						-- list rather than inside the body's view
						local scrolls = not L.pinned and r ~= L.list and r ~= L.status
						vcheck(`{name} inside the body`, scrolls or inside(r, w, h))
						vcheck(`{name} one gap under the strip`, r.y >= stripBottom + RULE_GAP - EPS)
						vcheck(`{name} clear of the strip`, not HudLayout.overlaps(r, S.rect))
						if L.actionsBeside then
							for i, a in L.actions do
								vcheck(`{name} clear of action {i}`, not HudLayout.overlaps(r, a))
							end
						end
						if L.filterBeside then
							vcheck(`{name} clear of the Filter`, not HudLayout.overlaps(r, L.filter))
						end
					end
					vcheck("toolbar one gap under the strip", near(tb.y, S.band))
					vcheck(
						"grid one gap under the toolbar",
						near(L.list.y + L.grid.y, tb.y + (if tb.h > 0 then tb.h + G else 0))
					)
					vcheck("status on the bottom edge", near(L.status.y + L.status.h, h))
					vcheck("pinned when wide", L.pinned or not L.wide)
					if L.wide then
						vcheck("pane top one gap under the toolbar", near(L.pane.y, tb.y + tb.h + G))
						vcheck("pane reaches the bottom", near(L.pane.y + L.pane.h, h))
					end
					if L.pinned then
						-- visual review 2026-12-08: the toolbar stays put while PIN_ROWS card rows show
						-- under a one-row toolbar
						local rowsH = CollectionLayout.PIN_ROWS * (CollectionLayout.CELL_H + G) - G
						vcheck("list top one gap under the toolbar", near(L.list.y, tb.y + tb.h + G))
						vcheck("pinned only with the rows", L.wide or h - S.band - 48 - G >= rowsH - EPS)
					else
						vcheck("list starts under the strip", near(L.list.y, S.band))
					end
				end
			end
		end
		-- the phone the owner plays on (667 x 375, a 568 x 220 body): 48 px tiles on one row for every slot
		-- count. Moving Builds into the header leaves room for Filter even at five slots.
		local pw, ph = bodyOf(DEVICES[2])
		t.expect(math.floor(ph)).toBe(220)
		local pref = PetInfo.reference()
		for slots = 1, PlaceLogic.MAX_SLOTS do
			local P = CollectionLayout.strip(pw, ph, slots)
			local L = CollectionLayout.panel(
				pw,
				ph,
				{ slots = slots, form = CollectionLayout.choose(pw, ph, pref, measureReal, slots), countW = countW }
			)
			local toolRows = 0
			t.expect(`{slots}:{P.tile}|{P.rows}|{L.actionsBeside}|{L.toolRows}`).toBe(`{slots}:48|1|true|{toolRows}`)
			t.expect(L.filterBeside).toBe(true)
			t.expect(near(L.list.h - L.grid.y, ph - P.band - toolRows * (48 + G))).toBe(true)
		end
		-- the 320 px portrait phone wraps five tiles onto two rows (the actions go to the toolbar); a
		-- desktop gets 64 px tiles
		local nw, nh = bodyOf(DEVICES[1])
		local N5 = CollectionLayout.strip(nw, nh, 5)
		t.expect(N5.rows).toBe(2)
		t.expect(CollectionLayout.panel(nw, nh, { slots = 5 }).actionsBeside).toBe(false)
		t.expect(CollectionLayout.strip(nw, nh, 4).rows).toBe(1)
		local dw, dh = bodyOf(DEVICES[10])
		t.expect(CollectionLayout.strip(dw, dh, 5).tile).toBe(CollectionLayout.STRIP_TILE_LARGE)
	end)

	t.test("FOL-05-AC2 card follow toggle: 48 px touch area at the card's top right, 12 px from the badges", function()
		-- spec rev 152: the toggle holds the card's top right corner in the normal mode, where the cards
		-- show no grade and no lock (release mode only) and no on-show badge (the toggle's pedestal): the
		-- stars plate, including the wider count with a ready-evolution plus
		for _, cellW in { CollectionLayout.CELL_MIN, CollectionLayout.CELL_W, 180, CollectionLayout.CELL_MAX } do
			for _, widths in { {}, { 36 }, { 47 } } do
				local check = checker(t, `cell {cellW} badges {#widths}`)
				local K = CollectionLayout.cardCorners(cellW, ART_H, 0, widths, false)
				local hit, icon = K.toggle, K.toggleIcon
				check("touch area 48 px", near(hit.w, TOUCH) and near(hit.h, TOUCH))
				check("touch area inside the card", inside(hit, cellW, CollectionLayout.CELL_H))
				check("touch area at the card's top right", near(hit.x + hit.w, cellW) and near(hit.y, 0))
				check(
					"plate inside the touch area",
					inside(rect(icon.x - hit.x, icon.y - hit.y, icon.w, icon.h), hit.w, hit.h)
				)
				check("plate 32 px", near(icon.w, CollectionLayout.TOGGLE) and near(icon.h, CollectionLayout.TOGGLE))
				check(
					"plate CARD_INSET in from the corner",
					near(icon.x + icon.w, cellW - CollectionLayout.CARD_INSET)
						and near(icon.y, CollectionLayout.CARD_INSET)
				)
				for i, b in K.badges do
					check(`12 px from badge {i}`, HudLayout.distance(icon, b) >= RULE_GAP - EPS)
					check(`touch area clear of badge {i}`, not HudLayout.overlaps(hit, b))
				end
				check("clear of the release tick", not HudLayout.overlaps(hit, K.check))
			end
		end
	end)

	t.test(
		"FOL-05-AC3 decisions: tile tap unfollows, toggle follows, full slots swap or pick, trades refuse",
		function()
			local profile: any = {
				pets = { a = rec("a"), b = rec("b"), c = rec("c"), d = rec("d") },
				exhibit = { ["1"] = "c" },
				followers = { "a" },
				followSlots = 1,
			}
			local ctx = ctxOf(profile)
			-- the strip: one tile per owned slot, followers first
			local tiles = QuickFollow.tiles(ctx)
			t.expect(#tiles).toBe(1)
			t.expect(tiles[1].id).toBe("a")
			-- a follower tile unfollows; the follower's own toggle too
			t.expect(d(QuickFollow.tapTile(ctx, 1, nil))).toBe("unfollow|a|nil|nil")
			t.expect(d(QuickFollow.toggle(ctx, "a", nil))).toBe("unfollow|a|nil|nil")
			-- The pedestal stores without displacing a follower, even with full slots.
			t.expect(d(QuickFollow.toggle(ctx, "c", nil, true))).toBe("store|c|nil|nil")
			t.expect(d(QuickFollow.toggle(ctx, "c", "b", true))).toBe("cancel|nil|nil|nil")
			local offered = ctxOf(profile, { c = true })
			t.expect(d(QuickFollow.toggle(offered, "c", nil, true))).toBe("blocked|c|nil|trade")
			-- A paw still swaps with the only follower.
			t.expect(d(QuickFollow.toggle(ctx, "b", nil))).toBe("swap|b|a|nil")
			t.expect(d(QuickFollow.toggle(ctx, "c", nil))).toBe("swap|c|a|nil")
			-- a free slot: follow
			profile.followSlots = 3
			ctx = ctxOf(profile)
			tiles = QuickFollow.tiles(ctx)
			t.expect(#tiles).toBe(3)
			t.expect(`{tiles[1].id}|{tiles[2].id}|{tiles[3].id}`).toBe("a|nil|nil")
			t.expect(d(QuickFollow.tapTile(ctx, 2, nil))).toBe("none|nil|nil|nil") -- an empty "+" tile
			t.expect(d(QuickFollow.tapTile(ctx, 4, nil))).toBe("none|nil|nil|nil") -- no such tile
			t.expect(d(QuickFollow.toggle(ctx, "b", nil))).toBe("follow|b|nil|nil")
			t.expect(d(QuickFollow.toggle(ctx, "c", nil, true))).toBe("store|c|nil|nil")
			-- every slot taken with 3 slots: pick (swap mode); the same toggle again cancels
			profile.followers = { "a", "b", "d" }
			ctx = ctxOf(profile)
			t.expect(d(QuickFollow.toggle(ctx, "c", nil))).toBe("pick|c|nil|nil")
			t.expect(QuickFollow.swapValid(ctx, "c")).toBe(true)
			t.expect(d(QuickFollow.toggle(ctx, "c", "c"))).toBe("cancel|nil|nil|nil")
			-- in swap mode a tile swaps the waiting pet in for that follower
			t.expect(d(QuickFollow.tapTile(ctx, 2, "c"))).toBe("swap|c|b|nil")
			-- trades: the waiting pet or the tile's follower offered in a trade
			local traded = ctxOf(profile, { b = true })
			t.expect(QuickFollow.tiles(traded)[2].offered).toBe(true)
			t.expect(d(QuickFollow.tapTile(traded, 2, "c"))).toBe("blocked|b|nil|trade")
			t.expect(d(QuickFollow.tapTile(traded, 2, nil))).toBe("blocked|b|nil|trade")
			t.expect(d(QuickFollow.tapTile(traded, 1, "c"))).toBe("swap|c|a|nil")
			t.expect(d(QuickFollow.toggle(ctxOf(profile, { c = true }), "c", nil))).toBe("blocked|c|nil|trade")
			t.expect(QuickFollow.swapValid(ctxOf(profile, { c = true }), "c")).toBe(false)
			-- every follower offered: nothing can make room
			local allOffered = ctxOf(profile, { a = true, b = true, d = true })
			t.expect(d(QuickFollow.toggle(allOffered, "c", nil))).toBe("blocked|c|nil|slots")
			t.expect(QuickFollow.swapValid(allOffered, "c")).toBe(false)
			-- swap mode after a sync: the waiting pet now follows or is gone -> cancel; a slot opened -> follow
			profile.followers = { "a", "c", "d" }
			ctx = ctxOf(profile)
			t.expect(QuickFollow.swapValid(ctx, "c")).toBe(false)
			t.expect(d(QuickFollow.tapTile(ctx, 1, "c"))).toBe("cancel|nil|nil|nil")
			t.expect(d(QuickFollow.tapTile(ctx, 1, "ghost"))).toBe("cancel|nil|nil|nil")
			profile.followers = { "a", "d" }
			ctx = ctxOf(profile)
			t.expect(QuickFollow.swapValid(ctx, "c")).toBe(false) -- a free slot: no swap mode needed
			t.expect(d(QuickFollow.tapTile(ctx, 3, "c"))).toBe("follow|c|nil|nil")
			t.expect(d(QuickFollow.toggle(ctx, "ghost", nil))).toBe("none|nil|nil|nil")
			-- the refusal reasons have texts (minimal: one short line each)
			for _, reason in { "trade", "slots", "swap" } do
				local text = UiText.followReason[reason]
				t.expect(type(text) == "string" and #text > 0 and #text <= 40).toBe(true)
			end
		end
	)

	-- G2 judge 2026-12-10 (image 04): swap mode looked like normal mode in a still (the pulse's low point drew
	-- a 2 px gold rim, thinner than the 3 px rarity rim, over an almost clear glow).
	t.test("FOL-05-AC5 swap mode is a visible cue at every point of the pulse", function()
		local lowRim, lowGlow = QuickFollow.swapCue(0)
		local highRim, highGlow = QuickFollow.swapCue(1)
		t.expect(lowRim >= QuickFollow.RARITY_RIM + 2).toBe(true) -- thicker than the tile at rest
		t.expect(lowGlow <= 0.6).toBe(true) -- the gold glow reads at the low point too
		t.expect(highRim >= lowRim and highGlow <= lowGlow).toBe(true) -- it swells towards the peak
		for _, s in { 0, 0.25, 0.5, 0.75, 1 } do
			local rim, glow = QuickFollow.swapCue(s)
			t.expect(rim >= lowRim and rim <= highRim and glow <= lowGlow and glow >= highGlow).toBe(true)
		end
		-- out-of-range phases clamp (Reduced Motion passes 1: the steady strongest cue)
		t.expect(QuickFollow.swapCue(2)).toBe(highRim)
		t.expect(QuickFollow.swapCue(-1)).toBe(lowRim)
		t.expect(QuickFollow.swapCue(0 / 0)).toBe(highRim)
		-- the rim covers at most an eighth of a 48 px tile's side (the art stays in view)
		t.expect(highRim <= 48 / 8).toBe(true)
	end)

	t.test("FOL-05-AC3 followers sort first under every sort, in that sort's order", function()
		local list = PetsConfig.list
		local pets: { [string]: any } = {}
		local ids = {}
		for i = 1, 12 do
			local sp = list[(i * 7) % #list + 1]
			local id = `p{i}`
			pets[id] = { id = id, sp = sp.id, sz = 1, va = "normal", stars = 1 + i % 3, at = 1000 + i }
			table.insert(ids, id)
		end
		local followers = { p3 = true, p7 = true, p11 = true }
		local function incomeOf(r: any): number
			local sp = PetsConfig.byId[r.sp]
			return if sp then EconomyLogic.petIncome(r, sp) else 0
		end
		for _, mode in PetSort.MODES do
			local plain = table.clone(ids)
			PetSort.sort(pets, plain, mode, incomeOf)
			local quick = table.clone(ids)
			PetSort.sort(pets, quick, mode, incomeOf)
			PetSort.followersFirst(quick, followers)
			t.expect(#quick).toBe(#ids)
			-- the first three are the followers, then the rest, each part in the sort's own order
			local expectFirst, expectRest = {}, {}
			for _, id in plain do
				table.insert(if followers[id] then expectFirst else expectRest, id)
			end
			t.expect(table.concat(quick, ","))
				.toBe(table.concat(expectFirst, ",") .. "," .. table.concat(expectRest, ","))
			t.expect(followers[quick[1]] and followers[quick[2]] and followers[quick[3]]).toBe(true)
		end
		-- no followers: the order is unchanged
		local same = table.clone(ids)
		PetSort.followersFirst(same, {})
		t.expect(table.concat(same, ",")).toBe(table.concat(ids, ","))
	end)

	t.test("FOL-05-AC4 server swap: the new pet takes the follower's place; refusals change nothing", function()
		local profile: any = {
			pets = { a = rec("a"), b = rec("b"), c = rec("c"), d = rec("d") },
			exhibit = { ["1"] = "c", ["2"] = "d" },
			followers = { "a", "b" },
			followSlots = 2,
		}
		local function state(): string
			return `{table.concat(profile.followers, ",")}|{profile.exhibit["1"]}|{profile.exhibit["2"]}`
		end
		-- c (on show) swaps in for a: c takes a's place in the follow order, slot 1 stays empty, a is stored
		local ok, why, moved = PlaceLogic.swap(profile, "c", "a")
		t.expect(`{ok}|{why}|{moved.changed}|{moved.stored}|{moved.freedSlot}`).toBe("true|nil|true|a|1")
		t.expect(state()).toBe("c,b|nil|d")
		-- refusals, nothing changes: the follower to swap out no longer follows, a trade, not owned
		local before = state()
		t.expect(select(2, PlaceLogic.swap(profile, "d", "a"))).toBe("swap")
		t.expect(select(2, PlaceLogic.swap(profile, "d", "b", { b = true }))).toBe("trade")
		t.expect(select(2, PlaceLogic.swap(profile, "d", "b", { d = true }))).toBe("trade")
		t.expect(select(2, PlaceLogic.swap(profile, "ghost", "b"))).toBe("owned")
		t.expect(state()).toBe(before)
		-- the pet already follows: a no-op
		ok, why, moved = PlaceLogic.swap(profile, "b", "c")
		t.expect(`{ok}|{moved.changed}`).toBe("true|false")
		t.expect(state()).toBe(before)

		-- 400 random taps: the client decisions with the server's moves keep one place per pet
		local rng = Random.new(126)
		local ids = {}
		local world: any = { pets = {}, exhibit = {}, followers = {}, followSlots = 1 }
		for i = 1, 9 do
			local id = `q{i}`
			world.pets[id] = rec(id)
			table.insert(ids, id)
		end
		world.exhibit["1"], world.exhibit["2"] = "q1", "q2"
		local swapId: string? = nil
		local sent = { follow = 0, unfollow = 0, swap = 0, pick = 0 }
		for step = 1, 400 do
			local trade: { [string]: boolean } = {}
			if rng:NextNumber() < 0.15 then
				trade[ids[rng:NextInteger(1, #ids)]] = true
			end
			if step % 50 == 0 then
				PlaceLogic.setSlots(world, rng:NextInteger(1, PlaceLogic.MAX_SLOTS))
			end
			local ctx = ctxOf(world, trade)
			if swapId and not QuickFollow.swapValid(ctx, swapId) then
				swapId = nil -- the panel's refresh cancels a stale swap mode
			end
			local dec = if rng:NextNumber() < 0.5
				then QuickFollow.toggle(ctx, ids[rng:NextInteger(1, #ids)], swapId)
				else QuickFollow.tapTile(ctx, rng:NextInteger(1, PlaceLogic.MAX_SLOTS), swapId)
			if dec.action == "pick" then
				swapId = dec.id
				sent.pick += 1
			elseif dec.action == "cancel" then
				swapId = nil
			elseif dec.action == "follow" then
				local ok2 = PlaceLogic.follow(world, dec.id, trade)
				t.expect(ok2).toBe(true)
				swapId = nil
				sent.follow += 1
			elseif dec.action == "unfollow" then
				t.expect(PlaceLogic.unfollow(world, dec.id)).toBe(true)
				sent.unfollow += 1
			elseif dec.action == "swap" then
				local ok2, why2 = PlaceLogic.swap(world, dec.id, dec.replace, trade)
				t.expect(`{ok2}|{why2}`).toBe("true|nil")
				swapId = nil
				sent.swap += 1
			end
			-- one place per pet, never more followers than slots, no duplicates
			local seen: { [string]: boolean } = {}
			for _, id in world.followers do
				t.expect(seen[id] == nil).toBe(true)
				seen[id] = true
			end
			t.expect(#world.followers <= PlaceLogic.slots(world.followSlots)).toBe(true)
			for _, id in world.exhibit do
				t.expect(seen[id] == nil).toBe(true)
			end
		end
		-- every kind of request happened
		t.expect(sent.follow > 0 and sent.unfollow > 0 and sent.swap > 0 and sent.pick > 0).toBe(true)
	end)
end
