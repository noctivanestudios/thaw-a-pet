--!strict
-- The HUD Heat counter (GAME_SPEC §8 and §3 Heat, spec rev 91; owner 2026-12-05: the HUD shows the
-- player's own Heat so it can be compared with a block's "Needs 15 Heat"). Pure parts only:
--   * HudLayout.stats: beside the Coins pill where both fit at their widest, else under it in the boost
--     row's line, else hidden; on the 13 HUD device frames and the short and no-fit top-strip frames
--     (Ui.spec item 4 and audit 05c #7): inside the frame, 12 px from the Coins pill, the rail, the
--     touch keep boxes, the chat, the player list, the bottom toast and the top strip's overflow, inside
--     the top band that the reveal, huddle and shop layouts avoid.
--   * HeatLogic.hudText: the block badge's number format, wide enough room for any reachable Heat.
--   * HeatLogic.hudStep: the counter follows the snapshot's `heat`; a rise pops, nothing else does.
--   * Spec rev 107 (owner 2026-12-05: the flames' number and the field as big as the Coins'): the counter
--     has the Coins pill's height, number size and icon size on every frame; the placement rules stay,
--     so the Fire HD 10 (a row of five rail buttons leaves a 299 px column) now puts it under Coins.
-- HudController draws it (Studio: the HudQA "heat" command). Runs offline:
-- lune run tools/sim/run_specs.luau HeatHud.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local Format = require(Shared.Format)
local HeatLogic = require(Shared.Logic.HeatLogic)
local HudLayout = require(Shared.Logic.HudLayout)
local IceLogic = require(Shared.Logic.IceLogic) :: any
local UiSizes = require(Shared.Logic.UiSizes)

type Rect = HudLayout.Rect

local EPS = 1e-6
local GAP = UiSizes.GAP -- owner rule: 12 px or more between elements

-- The 13 HUD device frames (CoreUISafeInsets safe frames, as Shop.spec and Huddles.spec).
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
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

-- Top-strip frames (Ui.spec item 4 and audit 05c #7): screen width `sw`, frame height `fh` under a
-- `bar` px top bar whose strip starts `left` px in (strip px = frame px - left, + bar).
local STRIPS: { any } = {
	{ name = "320x568 portrait", sw = 320, fh = 490, bar = 58, left = 208 },
	{ name = "375x667 portrait", sw = 375, fh = 589, bar = 58, left = 208 },
	{ name = "414x896 portrait", sw = 414, fh = 760, bar = 58, left = 208 },
	{ name = "540x245 short, 150 px strip", sw = 540, fh = 245, bar = 58, left = 390 },
	{ name = "540x245 short, 100 px strip", sw = 540, fh = 245, bar = 58, left = 440 },
	{ name = "667x317 short, 150 px strip", sw = 667, fh = 317, bar = 58, left = 517 },
	{ name = "540x210, 100 px strip (no fit)", sw = 540, fh = 210, bar = 58, left = 440 },
	{ name = "540x210, 150 px strip (no fit)", sw = 540, fh = 210, bar = 58, left = 390 },
	{ name = "480x200, 100 px strip (no fit)", sw = 480, fh = 200, bar = 58, left = 380 },
	{ name = "568x220, 120 px strip (no fit)", sw = 568, fh = 220, bar = 58, left = 448 },
}

local function layoutFor(d: any): HudLayout.Layout
	local scale = HudLayout.scaleFor(d.w, d.h, d.touch, d.large == true)
	local chat = HudLayout.chatWidthScaleFor(d.w, d.h, d.touch)
	return HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch, chatWidthScale = chat })
end

local function inside(r: Rect, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS
end

-- The boost row's line: the whole centre column (the row is centred and clamped into it).
local function boostLine(l: HudLayout.Layout, top: number): Rect
	return { x = l.centreMinLeft, y = top, w = l.centreMaxRight - l.centreMinLeft, h = l.chipHeight }
end

-- Widths to place: the widest texts, and small early-game ones ("0" Coins, "10" Heat).
local function widthSets(l: HudLayout.Layout): { { coins: number, heat: number, tag: string } }
	local cs, hs = HudLayout.statSize("coins", l), HudLayout.statSize("heat", l)
	return {
		{ coins = HudLayout.statWidest("coins", l), heat = HudLayout.statWidest("heat", l), tag = "widest" },
		{
			coins = HudLayout.statWidth(cs, 1 * HudLayout.STAT_EM * cs.text),
			heat = HudLayout.statWidth(hs, 2 * HudLayout.STAT_EM * hs.text),
			tag = "early",
		},
	}
end

-- Every Heat a player can reach: each heater with every bonus in 1 % steps up to the cap.
local function reachableHeat(): { number }
	local out = {}
	for tier = 1, #EconomyData.heaters do
		for pct = 0, math.floor(HeatLogic.CAP * 100 + 0.5) do
			table.insert(out, HeatLogic.effective(tier, pct / 100))
		end
	end
	return out
end

return function(t: any)
	t.test("rev 91 Heat counter on the 13 HUD frames: beside or under Coins, 12 px gaps, no overlap", function()
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		local lines: { string } = {}
		for _, d in DEVICES do
			local l = layoutFor(d)
			local column = l.centreMaxRight - l.centreMinLeft
			local line = HudLayout.heatLine(l)
			table.insert(lines, `{d.name}: {line}`)
			-- the counter's own sizes (rev 107): the Coins pill's height, number and icon; text at the
			-- phone floor or above
			local hs, cs = HudLayout.statSize("heat", l), HudLayout.statSize("coins", l)
			need(not l.compact or hs.text >= 18, `{d.name}: Heat text {hs.text} px on a phone`)
			need(
				hs.h == cs.h and hs.text == cs.text and hs.icon == cs.icon and cs.h == l.coinsHeight,
				`{d.name}: the counter {hs.h}/{hs.text}/{hs.icon} differs from Coins {cs.h}/{cs.text}/{cs.icon}`
			)
			need(
				line ~= "none" or HudLayout.statWidest("heat", l) > column,
				`{d.name}: hidden though the column holds it`
			)
			-- where the Coins pill alone fits the column (all but the 560 px desktop window: 94 px between
			-- the chat and the player list, narrower than the Coins pill, unchanged by rev 91)
			local coinsFit = HudLayout.statWidest("coins", l) <= column + EPS
			for _, ws in widthSets(l) do
				for _, boosts in { false, true } do
					local tag = `{d.name} ({ws.tag}, boosts {boosts})`
					local st = HudLayout.stats(l, ws.coins, ws.heat, boosts)
					need(st.heatLine == line, `{tag}: the line changes with the widths`)
					local heat = st.heat
					local shown = heat ~= nil
					local yields = line == "boost" and boosts and not HudLayout.boostLineBelowFits(l)
					need(shown == (line ~= "none" and not yields), `{tag}: shown {shown} on line {line}`)
					local items: { [string]: Rect } = {}
					if coinsFit then
						items.coins = st.coins
					end
					if heat then
						items.heat = heat
						need(HudLayout.distance(heat, st.coins) >= HudLayout.STAT_GAP - EPS, `{tag}: Heat-Coins gap`)
						need(not HudLayout.overlaps(heat, st.coins), `{tag}: Heat overlaps Coins`)
						-- inside the top band the reveal, huddle and shop layouts keep clear of
						local band = HudLayout.topBand(l, st.bottom)
						need(
							heat.x >= band.x - EPS
								and heat.x + heat.w <= band.x + band.w + EPS
								and heat.y >= band.y - EPS
								and heat.y + heat.h <= band.y + band.h + EPS,
							`{tag}: Heat outside the top band`
						)
						if line == "coins" then
							-- one row: centred on the Coins line, the group centred on the screen where it can be
							need(
								math.abs((heat.y + heat.h / 2) - (st.coins.y + st.coins.h / 2)) < EPS,
								`{tag}: Heat off the Coins line`
							)
							if l.infoRight then
								-- B68 phones: the row ends at the centre column's right end (the frame's margin)
								need(
									math.abs(heat.x + heat.w - l.centreMaxRight) <= EPS
										or st.coins.x <= l.centreMinLeft + EPS,
									`{tag}: the stats row ends {heat.x + heat.w - l.centreMaxRight} px off the right`
								)
							else
								local mid = (st.coins.x + heat.x + heat.w) / 2
								need(
									math.abs(mid - l.w / 2) <= 1 or st.coins.x <= l.centreMinLeft + EPS,
									`{tag}: the stats row {mid - l.w / 2} px off centre`
								)
							end
						end
					end
					if boosts then
						local row = boostLine(l, st.boostTop)
						need(inside(row, l.w, l.h), `{tag}: the boost line outside the frame`)
						for name, r in items do
							need(HudLayout.distance(row, r) >= GAP - EPS, `{tag}: the boost line near {name}`)
						end
						need(st.bottom >= row.y + row.h - EPS, `{tag}: the band ends above the boost row`)
					end
					for name, r in items do
						need(inside(r, l.w, l.h), `{tag}: {name} outside the frame`)
						for rail, b in l.rail do
							need(HudLayout.distance(r, b) >= GAP - EPS, `{tag}: {name} near rail {rail}`)
						end
						for zone, z in l.reserved do
							need(HudLayout.distance(r, z) >= GAP - EPS, `{tag}: {name} near {zone}`)
						end
						if l.toastBottom then
							local toast = HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE)
							need(HudLayout.distance(r, toast) >= GAP - EPS, `{tag}: {name} near the bottom toast`)
						end
						need(HudLayout.distance(r, l.exit) >= GAP - EPS, `{tag}: {name} near Thaw focus EXIT`)
					end
				end
			end
		end
		print(`[rev 107] Heat counter line: {table.concat(lines, "; ")}`)
		-- rev 107, at the Coins pill's size: beside it on the 667 x 375 phone, every landscape phone, the
		-- iPad, desktop, TV and the 390 px portrait phone (306 px column, 304 px pair); under it on the
		-- 320 px portrait phone and the Fire HD 10 (299 px column right of its row of five rail buttons;
		-- beside it under rev 91's smaller counter); hidden in the 560 px desktop window
		-- B68 (owner 2026-12-10): phones draw compact pills (HudLayout.statSize 28 px), so the 320 px
		-- portrait phone's 236 px column now holds the 224 px pair beside each other
		local want = {
			["Fire HD 10"] = "boost",
			["narrow desktop window 560x800"] = "none",
		}
		for _, d in DEVICES do
			local expect = want[d.name] or "coins"
			local got = HudLayout.heatLine(layoutFor(d))
			need(got == expect, `{d.name}: line {got}, want {expect}`)
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- The top strip's overflow (portrait and short phones, Ui.spec item 4) and its More fallback (no-fit
	-- frames, audit 05c #7) with the counter: nothing at rest comes within 12 px of it or the Coins pill,
	-- and without a boost row the strip keeps exactly the places it had before rev 91.
	t.test("rev 91 top strip overflow and More fallback keep clear of the Heat counter", function()
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		local folds = 0
		for _, d in STRIPS do
			local w = d.sw - d.left
			local l = HudLayout.compute({ w = d.sw, h = d.fh, scale = 1, touch = true })
			local cw, hw = HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l)
			for _, boosts in { false, true } do
				local tag = `{d.name} (boosts {boosts})`
				local st = HudLayout.stats(l, cw, hw, boosts)
				-- the band the controller hands the strip: only when it reaches below the boost line
				local band = if st.bottom > l.chipsTop + l.chipHeight + EPS then st.bottom else nil
				local room = HudLayout.stripRoom(l, -d.left, d.bar, band)
				local s = HudLayout.topStrip(w, d.bar, room)
				if not boosts then
					-- the same arrangement as without the counter; rev 107: a counter under the Coins pill is
					-- the Coins pill's height, taller than the boost line it sits in, so the overflow may move
					-- down by the difference, never sideways
					local before = HudLayout.topStrip(w, d.bar, HudLayout.stripRoom(l, -d.left, d.bar))
					local drop = math.max(0, HudLayout.statSize("heat", l).h - l.chipHeight)
					for _, name in HudLayout.TOP_ORDER do
						local a, b = s.buttons[name], before.buttons[name]
						local dy = a.y - b.y
						need(a.x == b.x and dy >= -EPS and dy <= drop + EPS, `{tag}: {name} moved`)
					end
					need(s.fits == before.fits and s.chipsShown == before.chipsShown, `{tag}: the strip changed`)
					need(#((s :: any).folded or {}) == #((before :: any).folded or {}), `{tag}: the fold changed`)
				end
				if (s :: any).folded then
					folds += 1
				end
				local folded: { [string]: boolean } = {}
				for _, name in (s :: any).folded or {} do
					folded[name] = true
				end
				local rest: { [string]: Rect } = {}
				for _, name in HudLayout.TOP_ORDER do
					if not folded[name] then
						rest[name] = s.buttons[name]
					end
				end
				local more = (s :: any).more :: Rect?
				if more then
					rest.More = more
				end
				if s.chipsShown then
					rest.chips = {
						x = s.chipsLeft,
						y = s.chipsY - s.chipHeight / 2,
						w = s.chipsRight - s.chipsLeft,
						h = s.chipHeight,
					}
				end
				local avoid: { [string]: Rect } = { coins = st.coins }
				if st.heat then
					avoid.heat = st.heat :: Rect
				end
				if boosts then
					avoid.boosts = boostLine(l, st.boostTop)
				end
				for name, r in rest do
					local inBar = r.y + r.h <= d.bar + EPS
					if not inBar then
						local f: Rect = { x = r.x + d.left, y = r.y - d.bar, w = r.w, h = r.h }
						for what, a in avoid do
							need(HudLayout.distance(f, a) >= l.gap - EPS, `{tag}: {name} near {what}`)
						end
					end
				end
			end
		end
		print(`[rev 91] {folds} strip arrangements fold into More`)
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("rev 91 Heat counter number: the block badge's format, room for any reachable Heat", function()
		-- the badge's number (Format.short), not the Coins' separator form
		t.expect(HeatLogic.hudText(10)).toBe("10")
		t.expect(HeatLogic.hudText(15)).toBe("15")
		t.expect(HeatLogic.hudText(999)).toBe("999")
		t.expect(HeatLogic.hudText(1500)).toBe("1.5K")
		t.expect(Format.coins(1500)).toBe("1,500")
		t.expect(HeatLogic.hudText(59970)).toBe("59.9K")
		t.expect(HeatLogic.hudText(450000)).toBe("450K")
		t.expect(HeatLogic.hudText(6000000)).toBe("6M")
		t.expect(HeatLogic.hudText(0 / 0)).toBe("0")
		t.expect(HeatLogic.hudText(math.huge)).toBe("0")
		-- one number everywhere: the badge a player compares with names the same text
		local widest = 0
		for _, heat in reachableHeat() do
			local text = HeatLogic.hudText(heat)
			t.expect(text).toBe(Format.short(heat))
			local badge = HeatLogic.badge("Medium", heat + 1, heat)
			t.expect(string.find(badge, HeatLogic.hudText(heat + 1), 1, true) ~= nil).toBe(true)
			widest = math.max(widest, utf8.len(text) or #text)
		end
		t.expect(widest <= HudLayout.STAT_CHARS.heat).toBe(true)
		-- the top heater with the bonus at its cap
		local top = HeatLogic.effective(#EconomyData.heaters, HeatLogic.CAP)
		t.expect(top).toBe(IceLogic.heaterHeat(#EconomyData.heaters) * 2)
		t.expect(HeatLogic.hudText(top)).toBe("6M")
		-- the Coins pill's widest text (Format.coins up to Economy.MAX_COINS, four significant digits)
		local coinsWidest = 0
		local scale = 1
		while scale <= Economy.MAX_COINS do
			for k = 1000, 9999 do
				local n = math.min(k * scale / 1000, Economy.MAX_COINS)
				local text = Format.coins(n)
				coinsWidest = math.max(coinsWidest, utf8.len(text) or #text)
			end
			scale *= 10
		end
		t.expect(coinsWidest <= HudLayout.STAT_CHARS.coins).toBe(true)
	end)

	t.test("rev 91 Heat counter follows the snapshot's heat; a rise pops, the first value and a fall do not", function()
		local steps: { { state: { [string]: any }?, text: string, pop: boolean } } = {
			{ state = nil, text = "10", pop = false }, -- before any snapshot: heater 1
			{ state = { heater = 2 }, text = "30", pop = true }, -- a snapshot without `heat`: the heater's
			{ state = { heater = 2, heat = 30 }, text = "30", pop = false }, -- same value: no pop
			{ state = { heater = 2, heat = 34 }, text = "34", pop = true }, -- a Heat talent on show
			{ state = { heater = 2, heat = 31 }, text = "31", pop = false }, -- it left the exhibit
			{ state = { heater = 2, heat = 0 / 0 }, text = "30", pop = false }, -- junk: the heater's heat
			{ state = { heater = 5, heat = 1500 }, text = "1.5K", pop = true }, -- a new heater
			{ state = { heater = 5, heat = 1500, coins = 99 }, text = "1.5K", pop = false }, -- other fields
		}
		local shown: number? = nil
		for i, step in steps do
			local value, text, pop = HeatLogic.hudStep(shown, step.state)
			t.expect(`{i} {text} {pop}`).toBe(`{i} {step.text} {step.pop}`)
			t.expect(value).toBe(HeatLogic.fromState(step.state))
			shown = value
		end
		-- the first value never pops, whatever it is
		local _, _, first = HeatLogic.hudStep(nil, { heater = 12, heat = 6000000 })
		t.expect(first).toBe(false)
	end)
end
