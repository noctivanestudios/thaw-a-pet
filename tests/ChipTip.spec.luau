--!strict
-- Spec rev 158 (GAME_SPEC §8 HUD; owner 2026-12-09, on the "Core Warmth 3:42" chip: "I don't understand what
-- it gives. A description somewhere would be good, at least on hover"). Pure, runs offline:
-- `lune run tools/sim/run_specs.luau ChipTip.spec`.
-- AC1: every boost chip has a one-line tip whose number is the one the server applies (Config/Modifiers,
-- ActivityLogic; never typed twice), plain text, no explainer.
-- AC2: hover, tap (auto-hiding) and gamepad selection show it; leaving, a second tap, the selection moving
-- off or the chip going hide it.
-- AC3: on the 13 HUD frames the tip stays one line at 18 px (it wraps only in the 560 px desktop window's
-- 94 px column, where no chip fits either), inside the top-centre column (clear of the rail, the chat window,
-- the player list and the touch keep boxes), one gap under the boost row and clear of the phone toasts' line.
-- Rail names (owner 2026-12-09: "why is it not consistent??"): every rail caption fits its 72 px button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiText = require(Shared.Config:WaitForChild("UiText")) :: any
local Modifiers = require(Shared.Config:WaitForChild("Modifiers")) :: any
local Theme = require(Shared:WaitForChild("Theme")) :: any
local ShopLogic = require(Shared.Logic:WaitForChild("ShopLogic")) :: any
local ActivityLogic = require(Shared.Logic:WaitForChild("ActivityLogic")) :: any
local ChipTip = require(Shared.Logic:WaitForChild("ChipTip")) :: any
local HudLayout = require(Shared.Logic:WaitForChild("HudLayout")) :: any
local UiSizes = require(Shared.Logic:WaitForChild("UiSizes")) :: any

local EPS = 1e-6
local NOW = 20833 * 86400

-- The HUD device frames (safe frames in Play; as tests/Shop.spec).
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

-- Every chip on at once (the widest row: a long festival name).
local function allChips(): { any }
	return ShopLogic.boostChips({
		now = NOW,
		restricted = true,
		boosts = { heatUntil = NOW + 900, incomeUntil = NOW + 1800 },
		festivalUntil = NOW + 900,
		festivalBy = "AVeryLongDisplayName",
		coreWarmthUntil = NOW + 222,
		activeUntil = NOW + 60,
	})
end

local function mult(id: string): number
	for _, m in Modifiers.list do
		if m.id == id then
			return m.mult
		end
	end
	error(`no modifier {id}`)
end

-- A chip's width as HudController draws it (8 + 22 icon + 6 + text + 14), the text estimated at 0.55 em.
-- B68: the label keeps 2 px each side (the D9 overflow fix); phones draw compact chips (6 + 16 icon + 4,
-- 18 px text, 10 right; HudLayout.COMPACT_TEXT).
local function chipWidth(text: string, l: any?): number
	local n = utf8.len(text) or #text
	if l and l.infoRight then
		return 6 + 16 + 4 + 2 + n * 0.55 * HudLayout.COMPACT_TEXT + 2 + 10
	end
	return 8 + 22 + 6 + 2 + n * 0.55 * 20 + 2 + 14
end

-- The tip's width at 18 px (10 px padding each side), the text estimated at 0.55 em.
local function tipWidth(text: string): number
	return 20 + (utf8.len(text) or #text) * 0.55 * Theme.size.textMin
end

return function(t: any)
	t.test("RV158-AC1 every boost chip has a one-line tip with the applied number", function()
		local chips = allChips()
		t.expect(#chips).toBe(5)
		local byId: { [string]: string } = {}
		for _, c in chips do
			t.expect(`{c.id}: {type(c.tip)}`).toBe(`{c.id}: string`)
			byId[c.id] = c.tip
		end
		-- the owner's example: Core Warmth = thaw speed x1.2, the number the melt uses
		t.expect(byId.coreWarmth).toBe("Thaw speed x1.2")
		t.expect(byId.coreWarmth)
			.toBe(string.format(UiText.boostTip.coreWarmth, ShopLogic.multText(mult("coreWarmth"))))
		t.expect(byId.heatRush).toBe(string.format(UiText.boostTip.heatRush, ShopLogic.multText(mult("heatRush"))))
		t.expect(byId.heatRush).toBe("Thaw speed x2")
		t.expect(byId.incomeRush)
			.toBe(string.format(UiText.boostTip.incomeRush, ShopLogic.multText(mult("incomeRush"))))
		t.expect(byId.incomeRush).toBe("Income x2 | x24 cap")
		t.expect(byId.festival).toBe(string.format(UiText.boostTip.festival, ShopLogic.multText(mult("festival"))))
		t.expect(byId.festival).toBe("Coins x2 for everyone")
		t.expect(byId.active).toBe(string.format(UiText.boostTip.active, ShopLogic.multText(ActivityLogic.MULT)))
		t.expect(byId.active).toBe("Exhibit income x1.25")
		-- active play names the factor the server applies now (less near the x6 coin cap)
		t.expect(ShopLogic.boostTip("active", { now = NOW, restricted = true, activeMult = 1.2 }))
			.toBe("Exhibit income x1.2")
		for _, bad in { 1, 0, -2, 0 / 0, math.huge } :: { number } do
			t.expect(ShopLogic.boostTip("active", { now = NOW, restricted = true, activeMult = bad }))
				.toBe("Exhibit income x1.25")
		end
		t.expect(ShopLogic.boostTip("unknown")).toBe(nil)
		-- the number is a short multiplier: no trailing zeros, at most two decimals
		t.expect(ShopLogic.multText(2)).toBe("2")
		t.expect(ShopLogic.multText(1.2)).toBe("1.2")
		t.expect(ShopLogic.multText(1.25)).toBe("1.25")
		t.expect(ShopLogic.multText(1.0909)).toBe("1.09")
		-- the chip texts are unchanged (the tip is a separate line)
		t.expect(chips[1].text).toBe("Heat Rush 15:00")
		-- minimal text (owner rule): one short line, plain glyphs, no sentence
		for id, fmt in UiText.boostTip do
			local text = string.format(fmt, "1.25")
			t.expect(`{id}: {#text <= 24}`).toBe(`{id}: true`)
			t.expect(`{id}: {string.find(text, "[%.!?]$") == nil}`).toBe(`{id}: true`)
			for _, cp in utf8.codes(text) do
				t.expect(`{id} U+{string.format("%04X", cp)} {cp < 0x2000 and cp ~= 0xB7}`)
					.toBe(`{id} U+{string.format("%04X", cp)} true`)
			end
		end
		-- every chip id the HUD can show has a tip text (and nothing else does)
		for _, id in { "heatRush", "incomeRush", "festival", "coreWarmth", "active" } do
			t.expect(`{id}: {type(UiText.boostTip[id])}`).toBe(`{id}: string`)
		end
		for id in ShopLogic.TIP_MODIFIER do
			t.expect(`{id}: {mult(ShopLogic.TIP_MODIFIER[id]) > 1}`).toBe(`{id}: true`)
		end
	end)

	t.test(
		"RV158-AC2 hover, tap and selection show the tip; leave, a second tap, deselect or the chip going hide it",
		function()
			local s: any = nil
			-- the mouse
			s = ChipTip.step(s, "enter", "coreWarmth", 0)
			t.expect(s.id).toBe("coreWarmth")
			t.expect(s.via).toBe("hover")
			s = ChipTip.step(s, "tick", nil, 100) -- a hover never times out
			t.expect(s ~= nil).toBe(true)
			t.expect(ChipTip.step(s, "leave", "heatRush", 1) == s).toBe(true) -- another chip's leave
			s = ChipTip.step(s, "leave", "coreWarmth", 1)
			t.expect(s).toBe(nil)
			-- touch: a tap shows it, it hides by itself after TAP_SECONDS, a second tap hides it at once
			s = ChipTip.step(nil, "tap", "active", 10)
			t.expect(s.via).toBe("tap")
			t.expect(ChipTip.step(s, "tick", nil, 10 + ChipTip.TAP_SECONDS - 0.01) == s).toBe(true)
			t.expect(ChipTip.step(s, "tick", nil, 10 + ChipTip.TAP_SECONDS)).toBe(nil)
			t.expect(ChipTip.step(s, "tap", "active", 11)).toBe(nil)
			local other = ChipTip.step(s, "tap", "heatRush", 11)
			t.expect(other.id).toBe("heatRush")
			t.expect(other.untilAt).toBe(11 + ChipTip.TAP_SECONDS)
			t.expect(ChipTip.step(s, "leave", "active", 11) == s).toBe(true) -- a touch's mouse-leave keeps it
			t.expect(ChipTip.TAP_SECONDS >= 3 and ChipTip.TAP_SECONDS <= 6).toBe(true)
			-- the gamepad
			s = ChipTip.step(nil, "select", "festival", 0)
			t.expect(s.via).toBe("select")
			t.expect(ChipTip.step(s, "tick", nil, 1000) == s).toBe(true)
			t.expect(ChipTip.step(s, "deselect", "festival", 1)).toBe(nil)
			-- the chip goes (its boost ended): the tip goes with it, whatever showed it
			for _, via in { "enter", "tap", "select" } do
				local shown = ChipTip.step(nil, via, "incomeRush", 0)
				t.expect(ChipTip.step(shown, "gone", "incomeRush", 1)).toBe(nil)
				t.expect(ChipTip.step(shown, "gone", "heatRush", 1) == shown).toBe(true)
			end
			-- garbage ids change nothing
			t.expect(ChipTip.step(nil, "enter", "", 0)).toBe(nil)
			t.expect(ChipTip.step(nil, "tap", nil, 0)).toBe(nil)
		end
	)

	t.test(
		"RV158-AC3 on the 13 HUD frames the tip is one line, in the centre column, under the row, clear of the HUD",
		function()
			local problems: { string } = {}
			local function check(name: string, ok: boolean)
				if not ok then
					table.insert(problems, name)
				end
			end
			local chips = allChips()
			for _, dev in DEVICES do
				local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
				local input = { w = dev.w, h = dev.h, scale = scale, touch = dev.touch, tvSafe = dev.large == true }
				local l = HudLayout.compute(input)
				local maxW = ChipTip.maxWidth(l)
				local column = l.centreMaxRight - l.centreMinLeft
				check(`{dev.name}: max width {maxW} within the column {column}`, maxW <= column + EPS and maxW > 0)
				-- the row as the HUD places it (HudLayout.boostRow: centred on larger screens, B68: a stack at
				-- the top right on phones), one chip at a time and all of them
				local rows: { { any } } = { chips }
				for _, c in chips do
					table.insert(rows, { c })
				end
				local st = HudLayout.stats(l, HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l), true)
				for _, row in rows do
					local widths = {}
					for i, c in row do
						widths[i] = chipWidth(c.text, l)
					end
					local placed = HudLayout.boostRow(l, widths, st.boostTop)
					local rowBottom = placed.box.y + placed.box.h
					-- the chips that show, then (B68 phones) the "+N" chip whose tip lists the folded ones
					local items: { { id: string, text: string, tip: string, r: any } } = {}
					local folded: { string } = {}
					for i, c in row do
						if placed.rects[i] then
							table.insert(items, { id = c.id, text = c.text, tip = c.tip, r = placed.rects[i] })
						else
							table.insert(folded, c.text)
						end
					end
					check(
						`{dev.name} row of {#row}: {#folded} folded, "+N" placed`,
						(#folded > 0) == (placed.more ~= nil)
					)
					check(`{dev.name} row of {#row}: only phones fold`, #folded == 0 or l.infoRight)
					if placed.more then
						local text = `+{#folded}`
						table.insert(
							items,
							{ id = "more", text = text, tip = table.concat(folded, ", "), r = placed.more }
						)
					end
					for _, c in items do
						local r = c.r
						local w = math.min(tipWidth(c.tip), maxW)
						local tag = `{dev.name} {c.id} (row of {#row})`
						-- one line at 18 px inside the widest box (padding 10 + 10) wherever the column holds a chip;
						-- the 560 px desktop window's 94 px column (where the Heat counter hides too) wraps it
						local textH = UiSizes.estimate(c.tip, Theme.size.textMin, maxW - 20, false)
						if c.id == "more" then
							-- the "+N" tip lists whole chip texts; it may wrap, at most two lines a folded chip
							check(`{tag} at most two lines a chip`, textH <= 2 * #folded * Theme.size.textMin)
						elseif column >= chipWidth(c.text, l) then
							check(`{tag} one line`, textH <= Theme.size.textMin)
						else
							check(`{tag} at most three lines in a narrow column`, textH <= 3 * Theme.size.textMin)
						end
						local tx, ty, room = ChipTip.placeIn(l, r, placed.box, w, textH + 16)
						if room then
							-- B68 beside a phone's stack: the tip wraps to the room there, then is placed again
							if room < w then
								w = room
								textH = UiSizes.estimate(c.tip, Theme.size.textMin, w - 20, false)
							end
							local _, _, again = ChipTip.placeIn(l, r, placed.box, w, textH + 16)
							check(`{tag} stays beside once wrapped`, again ~= nil)
							tx, ty = ChipTip.placeIn(l, r, placed.box, w, textH + 16)
							check(`{tag} beside: at least {ChipTip.BESIDE_MIN} px`, w >= ChipTip.BESIDE_MIN - EPS)
							check(`{tag} beside: one line`, c.id == "more" or textH <= Theme.size.textMin)
						end
						local tip = { x = tx, y = ty, w = w, h = textH + 16 }
						-- under the row, or (a phone's stack near the jump button) beside it, a gap apart
						local under = ty - rowBottom >= ChipTip.GAP - EPS
						local beside = tx + w <= placed.box.x - ChipTip.GAP + EPS
						check(`{tag} gap under or beside the row`, (under or beside) and ChipTip.GAP >= 12)
						for j, other in placed.rects do
							check(`{tag} clear of chip {j}`, HudLayout.distance(tip, other) >= ChipTip.GAP - EPS)
						end
						check(
							`{tag} inside the centre column`,
							tx >= l.centreMinLeft - EPS and tx + w <= l.centreMaxRight + EPS
						)
						check(
							`{tag} inside the safe frame`,
							tx >= 0 and tx + w <= l.w + EPS and ty + tip.h <= l.h + EPS
						)
						for name, b in l.rail do
							check(`{tag} clear of the rail button {name}`, not HudLayout.overlaps(tip, b))
						end
						for name, z in l.reserved do
							check(`{tag} clear of {name}`, not HudLayout.overlaps(tip, z))
						end
						if l.toastBottom then
							local toast = HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE)
							check(`{tag} clear of the phone toasts`, HudLayout.distance(tip, toast) >= 12 - EPS)
						end
					end
				end
			end
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
		end
	)

	-- G2 judge 2026-12-10 (D2, image 27): a hover tip stayed on after the pointer had left the chip
	t.test("RV158 a hover tip follows the pointer; a tapped or selected tip stays", function()
		local hover = ChipTip.step(nil, "enter", "incomeRush", 0)
		t.expect(ChipTip.pointer(hover, "incomeRush")).toBe(hover) -- still over its chip
		t.expect(ChipTip.pointer(hover, nil)).toBe(nil) -- off the chips: gone (MouseLeave missed)
		t.expect(ChipTip.pointer(hover, "")).toBe(nil)
		local moved = ChipTip.pointer(hover, "coinsX2") -- onto another chip without an enter
		t.expect(moved ~= nil and moved.id == "coinsX2" and moved.via == "hover").toBe(true)
		local tapped = ChipTip.step(nil, "tap", "incomeRush", 0)
		t.expect(ChipTip.pointer(tapped, nil)).toBe(tapped)
		local selected = ChipTip.step(nil, "select", "incomeRush", 0)
		t.expect(ChipTip.pointer(selected, nil)).toBe(selected)
		t.expect(ChipTip.pointer(nil, "incomeRush")).toBe(nil) -- the pointer alone never opens a tip
		-- the box test: edges in, outside out, an empty box holds nothing
		t.expect(ChipTip.over(10, 10, 10, 10, 50, 20)).toBe(true)
		t.expect(ChipTip.over(60, 30, 10, 10, 50, 20)).toBe(true)
		t.expect(ChipTip.over(61, 30, 10, 10, 50, 20)).toBe(false)
		t.expect(ChipTip.over(30, 9, 10, 10, 50, 20)).toBe(false)
		t.expect(ChipTip.over(10, 10, 10, 10, 0, 20)).toBe(false)
	end)

	-- G2 D3: HudController.open("Bestiary") built an empty stub panel (the rail key is "Album")
	t.test("HUD panel names: a display name opens its rail key; an unknown name opens nothing", function()
		local known = {}
		for _, key in HudLayout.RAIL_ORDER do
			known[key] = true
		end
		known.Settings = true
		known.Style = true
		t.expect(HudLayout.panelKey("Bestiary", known, UiText.rail)).toBe("Album")
		t.expect(HudLayout.panelKey("Pets", known, UiText.rail)).toBe("Collection")
		t.expect(HudLayout.panelKey("Trophies", known, UiText.rail)).toBe("Achievements")
		for key in known do
			t.expect(HudLayout.panelKey(key, known, UiText.rail)).toBe(key)
		end
		t.expect(HudLayout.panelKey("Nope", known, UiText.rail)).toBe(nil)
		t.expect(HudLayout.panelKey("", known, UiText.rail)).toBe(nil)
		t.expect(HudLayout.panelKey(nil, known, UiText.rail)).toBe(nil)
		-- a display name whose panel is not registered yet opens nothing (no stub)
		t.expect(HudLayout.panelKey("Bestiary", { Collection = true }, UiText.rail)).toBe(nil)
	end)

	t.test("RV158 rail: one name per button, every caption fits its captioned button", function()
		for _, name in HudLayout.RAIL_ORDER do
			local text = UiText.railShort[name]
			t.expect(`{name}: {text}`).toBe(`{name}: {UiText.rail[name]}`)
			-- the caption spans the whole 72 px captioned button at CAPTION_SIZE (estimate: 0.55 em, one line)
			t.expect(`{name}: {UiSizes.estimate(text, HudLayout.CAPTION_SIZE, 72, false) <= HudLayout.CAPTION_SIZE}`)
				.toBe(`{name}: true`)
		end
		t.expect(UiText.rail.Achievements).toBe("Trophies")
		t.expect(UiText.rail.Upgrades).toBe("Upgrades")
		t.expect(UiText.achievements.title).toBe("Trophies")
		t.expect(UiText.panel.Upgrades).toBe("Upgrades")
	end)
end
