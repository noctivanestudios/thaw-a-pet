--!strict
-- CORE-08: HUD placement on phone, tablet and desktop safe frames (gap rule, reserved zones, inside
-- the frame) and the glyph lint over every UI string (no emoji or symbols above U+2000 outside the
-- allowlist, and no middle dot or bullet: owner 2026-12-04, "let's not use the middle dot anywhere"). The live check in the Device Simulator reads the real PlayerGui (HANDOFF / evidence).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("HudLayout"))
local TouchHold = require(ReplicatedStorage.Shared.Logic.TouchHold)
local FocusGate = require(ReplicatedStorage.Shared.Logic.FocusGate)
local TradeLayout = require(ReplicatedStorage.Shared.Logic.TradeLayout)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local VouchersLayout = require(ReplicatedStorage.Shared.Logic.VouchersLayout)
local ChipTipLogic = require(ReplicatedStorage.Shared.Logic.ChipTip)

-- Safe frames in Play (roblox-ui-layout §6, Studio 0.747) plus the 667 x 375 phone class.
local DEVICES = {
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
}

-- Short phones (Codex audit 2026-12-04 #7) as GuiService CoreUISafeInsets frames: the screen minus the
-- 58 px top bar (667 x 375 measured in Studio 0.747 Play), and with Android-style insets also 47 px
-- each side and 21 px at the bottom (roblox-ui-layout §0, Galaxy A06 preset).
local SHORT_PHONES = {
	{ name = "667x375 landscape", w = 666, h = 316 },
	{ name = "640x360 landscape", w = 640, h = 302 },
	{ name = "640x360 landscape, Android insets", w = 546, h = 281 },
	{ name = "320x568 portrait", w = 320, h = 510 },
	{ name = "320x568 portrait, home bar", w = 320, h = 489 },
}

-- The Coins pill at its widest as HudLayout.stats places it (B68: at the top right on phones).
local function coinsRect(l: HudLayout.Layout): HudLayout.Rect
	local st = HudLayout.stats(l, HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l), false)
	return st.coins
end

-- Glyphs above U+2000 that UI text may use (punctuation only).
local ALLOW: { [number]: boolean } = {
	[0x2013] = true, -- en dash
	[0x2014] = true, -- em dash
	[0x2019] = true, -- right single quote
	[0x201C] = true,
	[0x201D] = true,
	[0x2026] = true, -- ellipsis
}

-- Refused whatever their code point: the middle dot U+00B7 (owner rule; the bullet U+2022 is refused
-- as a symbol above U+2000 that is not in ALLOW).
local REFUSE: { [number]: boolean } = {
	[0x00B7] = true,
}

local function refused(cp: number): boolean
	return REFUSE[cp] == true or (cp > 0x2000 and not ALLOW[cp])
end

type Rect = HudLayout.Rect

local function inside(r: Rect, w: number, h: number): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 1e-6 and r.y + r.h <= h + 1e-6
end

local function collectStrings(value: any, path: string, out: { { path: string, text: string } })
	if type(value) == "string" then
		table.insert(out, { path = path, text = value })
	elseif type(value) == "table" then
		for k, v in value do
			collectStrings(v, `{path}.{tostring(k)}`, out)
		end
	end
end

return function(t: any)
	t.test("A storm keeps both lines at full height even when the ordinary strip folds", function()
		for _, w in { 88, 160, 266, 480, 1200 } do
			local room = { left = -100, top = 125, bottom = 148 }
			local strip = HudLayout.topStrip(w, 36, room)
			HudLayout.stormStrip(strip, room)
			assert(
				strip.chipsShown and strip.chipLines and strip.chipHeight >= 48,
				"storm needs both lines at normal height"
			)
			if strip.chipsStack then
				assert(strip.chipsFit == 1 and strip.chipsY - 24 >= room.top, "storm must clear the HUD band")
			end
		end
	end)

	t.test("Desktop rail rises a quarter chat list while keeping full captions and breathing room", function()
		for _, h in { 975, 1032, 1080 } do
			local scale = HudLayout.scaleFor(1782, h, false, false)
			local l = HudLayout.compute({ w = 1782, h = h, scale = scale, touch = false })
			local first, last = l.rail.Collection, l.rail.Achievements
			local formerTop = 57 + 0.25 * h + l.gap * scale
			t.expect(formerTop - first.y * scale >= 50).toBe(true)
			t.expect(l.captions and l.railCols == 1).toBe(true)
			t.expect((l.h - last.y - last.h) * scale >= 60).toBe(true)
			t.expect(HudLayout.distance(first, l.reserved.chat) >= l.gap - 1e-6).toBe(true)
		end
		t.expect(HudLayout.chatHeightScaleFor(975, true)).toBe(1)
		t.expect(HudLayout.chatHeightScaleFor(975, false, true)).toBe(1)
	end)

	t.test("HUD layout: buttons inside the safe frame, gap rule, clear of reserved zones", function()
		local problems = {}
		for _, d in DEVICES do
			local scale = HudLayout.scaleFor(d.w, d.h, d.touch, (d :: any).large == true)
			local chat = HudLayout.chatWidthScaleFor(d.w, d.h, d.touch)
			local l = HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch, chatWidthScale = chat })
			local rects: { [string]: Rect } = table.clone(l.rail)
			local minGap = math.max(12, 0.2 * l.button)
			for name, r in rects do
				if not inside(r, l.w, l.h) then
					table.insert(problems, `{d.name}: {name} outside the safe frame`)
				end
				for zone, z in l.reserved do
					if HudLayout.overlaps(r, z) then
						table.insert(problems, `{d.name}: {name} overlaps {zone}`)
					end
				end
				for other, o in rects do
					if other > name and HudLayout.distance(r, o) < minGap - 1e-6 then
						table.insert(problems, `{d.name}: {name}-{other} gap {HudLayout.distance(r, o)}`)
					end
				end
				if r.w < 48 or r.h < 48 then
					table.insert(problems, `{d.name}: {name} under 48 px`)
				end
			end
			-- evenly laid out: a grid fills row by row, only its last row short (rev 85: five buttons,
			-- 2 + 2 + 1 or 3 + 2), and every pair of neighbours, across a row or down a column, is exactly
			-- one gap apart
			local order = HudLayout.RAIL_ORDER
			if l.railRows ~= math.ceil(#order / l.railCols) then
				table.insert(problems, `{d.name}: rail {l.railCols} x {l.railRows} leaves an empty row`)
			end
			for i, name in order do
				local neighbours: { string } = {}
				if (i - 1) % l.railCols > 0 then
					table.insert(neighbours, order[i - 1]) -- left, same row
				end
				if i > l.railCols then
					table.insert(neighbours, order[i - l.railCols]) -- above, same column
				end
				for _, other in neighbours do
					local gap = HudLayout.distance(rects[name], rects[other])
					if math.abs(gap - l.gap) > 1e-6 then
						table.insert(problems, `{d.name}: {other}-{name} gap {gap}, want {l.gap}`)
					end
				end
			end
			-- Thaw focus: EXIT alone (the rail is hidden)
			if not inside(l.exit, l.w, l.h) then
				table.insert(problems, `{d.name}: EXIT outside`)
			end
			for zone, z in l.reserved do
				if HudLayout.overlaps(l.exit, z) then
					table.insert(problems, `{d.name}: EXIT overlaps {zone}`)
				end
			end
			-- Coins pill at its widest (HudLayout.stats; B68: at the top right on phones) and the toast column
			local coins: Rect = coinsRect(l)
			local toast: Rect = HudLayout.toastRect(l, l.toastMaxWidth, 60)
			local extra: { [string]: Rect } = { coins = coins, toast = toast }
			-- phones: the toast sits in the lower half (under the avatar, not over its head) and clear of
			-- the Thaw focus EXIT; larger screens: the Coins pill and toasts stay centred on the screen
			if l.compact then
				if toast.y < l.h / 2 then
					table.insert(problems, `{d.name}: toast in the upper half on a phone`)
				end
				if HudLayout.overlaps(toast, l.exit) then
					table.insert(problems, `{d.name}: toast overlaps EXIT`)
				end
			else
				-- the stats row (the Coins pill and the Heat counter beside it) centred on the screen
				local st = HudLayout.stats(l, HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l), false)
				local heat = st.heat
				local right = if heat and st.heatLine == "coins" then heat.x + heat.w else coins.x + coins.w
				local off = math.abs((coins.x + right) / 2 - l.w / 2)
				if off > 1 then
					table.insert(problems, `{d.name}: the Coins row {off} px off centre`)
				end
				local toastOff = math.abs(toast.x + toast.w / 2 - l.w / 2)
				if toastOff > 1 then
					table.insert(problems, `{d.name}: toast column {toastOff} px off centre`)
				end
			end
			for label, r in extra do
				if not inside(r, l.w, l.h) then
					table.insert(problems, `{d.name}: {label} outside`)
				end
				for zone, z in l.reserved do
					if HudLayout.overlaps(r, z) then
						table.insert(problems, `{d.name}: {label} overlaps {zone}`)
					end
				end
				for name, b in rects do
					if HudLayout.overlaps(r, b) then
						table.insert(problems, `{d.name}: {label} overlaps {name}`)
					end
				end
			end
			if l.toastMaxWidth < 240 then
				table.insert(problems, `{d.name}: toast column only {l.toastMaxWidth}`)
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- Owner rule (2026-12-04: gaps between buttons are often forgotten, check them on every UI change):
	-- the Achievements button (rev 111, in rev 85's Notes place) sits with the rail buttons at their own
	-- gap, overlaps no HUD element and keeps one gap from the touch keep boxes and the centre column, on
	-- every frame including portrait phones and short or narrow desktop windows
	t.test(
		"ACH-02-AC1 Achievements button (rev 111, was Notes): no overlap, the neighbours' gap, clear of the touch controls",
		function()
			local frames = table.clone(DEVICES) :: { any }
			table.insert(frames, { name = "portrait phone 390x750", w = 390, h = 750, touch = true })
			table.insert(frames, { name = "320 px portrait phone", w = 320, h = 548, touch = true })
			table.insert(frames, { name = "narrow desktop window 560x800", w = 560, h = 800, touch = false })
			table.insert(frames, { name = "short desktop window 1309x649", w = 1309, h = 649, touch = false })
			local problems = {}
			local function problem(text: string)
				table.insert(problems, text)
			end
			for _, d in frames do
				local scale = HudLayout.scaleFor(d.w, d.h, d.touch, d.large == true)
				local chat = HudLayout.chatWidthScaleFor(d.w, d.h, d.touch)
				local l = HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch, chatWidthScale = chat })
				local n = l.rail.Achievements
				if not n then
					problem(`{d.name}: no Achievements button`)
					continue
				end
				if l.gap < math.max(12, 0.2 * l.button) - 1e-6 then
					problem(`{d.name}: rail gap {l.gap} under the gap rule`)
				end
				-- the same gap as the neighbouring buttons: never closer to any of them, exactly one gap
				-- from the nearest
				local nearest = math.huge
				for name, r in l.rail do
					if name ~= "Achievements" then
						if HudLayout.overlaps(n, r) then
							problem(`{d.name}: Achievements overlaps {name}`)
						end
						local dist = HudLayout.distance(n, r)
						nearest = math.min(nearest, dist)
						if dist < l.gap - 1e-6 then
							problem(`{d.name}: Achievements {dist} px from {name}, under the rail gap {l.gap}`)
						end
					end
				end
				if math.abs(nearest - l.gap) > 1e-6 then
					problem(`{d.name}: Achievements {nearest} px from its nearest neighbour, want the rail gap {l.gap}`)
				end
				for zone, z in l.reserved do
					if HudLayout.overlaps(n, z) then
						problem(`{d.name}: Achievements overlaps {zone}`)
					end
				end
				for _, zone in { "thumbstick", "jump" } do
					local z = l.reserved[zone]
					if z and HudLayout.distance(n, z) < l.gap - 1e-6 then
						problem(`{d.name}: Achievements closer than the gap to the {zone} keep box`)
					end
				end
				-- the centre column (Coins pill, boost chips, toasts on large screens) starts a gap right of it
				if n.x + n.w + l.gap > l.centreMinLeft + 1e-6 then
					problem(`{d.name}: Achievements reaches into the centre column`)
				end
				local coins: Rect = coinsRect(l)
				local toast: Rect = HudLayout.toastRect(l, l.toastMaxWidth, 60)
				if HudLayout.overlaps(n, coins) or HudLayout.overlaps(n, toast) then
					problem(`{d.name}: Achievements overlaps the Coins pill or a toast`)
				end
				if not inside(n, l.w, l.h) then
					problem(`{d.name}: Achievements outside the safe frame`)
				end
				if n.w < 48 or n.h < 48 then
					problem(`{d.name}: Achievements under 48 px`)
				end
				-- rev 107: no count badge, so the trophy keeps the rail's normal icon box, inside the button
				-- and clear of the caption
				local icon = HudLayout.iconBox(n.w, l.captions)
				if not inside(icon, n.w, n.h) then
					problem(`{d.name}: the Achievements icon leaves the button`)
				end
				if l.captions and icon.y + icon.h > n.h - 22 then
					problem(`{d.name}: the Achievements icon runs into the caption`)
				end
			end
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
		end
	)

	t.test("panel card fits every frame, including narrow windows and portrait", function()
		local frames = table.clone(DEVICES) :: { any }
		table.insert(frames, { name = "portrait phone 390x750", w = 390, h = 750, touch = true })
		table.insert(frames, { name = "narrow desktop window 560x800", w = 560, h = 800, touch = false })
		local problems = {}
		for _, d in frames do
			local scale = HudLayout.scaleFor(d.w, d.h, d.touch, d.large == true)
			local l = HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch })
			local ok, w, h = pcall(HudLayout.card, l)
			if not ok then
				table.insert(problems, `{d.name}: card error {w}`)
			elseif w > l.w or h > l.h or w < 240 or h < 200 then
				table.insert(problems, `{d.name}: card {w}x{h} in {l.w}x{l.h}`)
			end
			-- rail captions never drop under 18 px on touch screens
			if l.captions and d.touch and HudLayout.CAPTION_SIZE * scale < 18 then
				table.insert(problems, `{d.name}: captions under 18 px`)
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("rail has the six spec buttons, with Items after Shop, no Trade and no Zones", function()
		t.expect(table.concat(HudLayout.RAIL_ORDER, ",")).toBe("Collection,Album,Upgrades,Shop,Items,Achievements")
		t.expect(VouchersLayout.NAME).toBe("Items")
		for _, name in UiText.RAIL_ORDER do
			t.expect(type(UiText.rail[name])).toBe("string")
			t.expect(type(UiText.railShort[name])).toBe("string")
		end
		t.expect(UiText.rail.Trade).toBe(nil)
		-- spec rev 158 (owner 2026-12-09): one name per rail button: caption = tooltip = panel title
		-- (the Achievements panel's title is its segment tabs; its title string is the rail's name)
		for _, name in UiText.RAIL_ORDER do
			local title = if name == "Achievements" then UiText.achievements.title else UiText.panel[name]
			t.expect(`{name}: {UiText.railShort[name]} / {title}`)
				.toBe(`{name}: {UiText.rail[name]} / {UiText.rail[name]}`)
		end
		t.expect(UiText.rail.Upgrades).toBe("Upgrades")
		t.expect(UiText.rail.Achievements).toBe("Trophies")
		-- zones unlock at their frost barrier: no Zones button, caption or panel title anywhere
		t.expect(table.find(HudLayout.RAIL_ORDER, "Zones")).toBe(nil)
		t.expect(table.find(UiText.RAIL_ORDER, "Zones")).toBe(nil)
		t.expect(UiText.rail.Zones).toBe(nil)
		t.expect(UiText.railShort.Zones).toBe(nil)
		t.expect(UiText.panel.Zones).toBe(nil)
		-- the barrier prompt still names the zone and its price
		t.expect(type(UiText.zones.promptAction)).toBe("string")
		t.expect(string.format(UiText.zones.promptObject, "Amber Quarry", "1,500")).toBe("Amber Quarry: 1,500 Coins")
	end)

	-- spec rev 168 (owner 2026-12-10): the Daily button (rev 22-167) is removed with the daily reward
	t.test("top strip: Home and Settings at 48 px with the gap rule, room for the chips", function()
		t.expect(table.concat(HudLayout.TOP_ORDER, ",")).toBe("Home,Settings")
		for _, name in HudLayout.TOP_ORDER do
			t.expect(type(UiText.top[name])).toBe("string")
		end
		-- TopbarSafeInsets strips: the 667 px phone leaves about 474 px right of Roblox's buttons (the
		-- CORE-08 check measured ~330 px after Settings); a desktop strip is far wider
		local strips = {
			{ name = "667x375 phone", w = 474, h = 36 },
			{ name = "phone, tall bar", w = 474, h = 58 },
			{ name = "HD 1080", w = 1800, h = 58 },
		}
		local problems = {}
		for _, d in strips do
			local s = HudLayout.topStrip(d.w, d.h)
			local prev: HudLayout.Rect? = nil
			for _, name in HudLayout.TOP_ORDER do
				local r = s.buttons[name]
				if r.w < 48 or r.h < 48 then
					table.insert(problems, `{d.name}: {name} under 48 px`)
				end
				if r.x < 0 or r.x + r.w > d.w then
					table.insert(problems, `{d.name}: {name} outside the strip`)
				end
				if prev and math.abs(HudLayout.distance(prev, r) - HudLayout.gapFor(r.w)) > 1e-6 then
					table.insert(problems, `{d.name}: {name} gap {HudLayout.distance(prev, r)}`)
				end
				if s.chipsLeft < r.x + r.w + HudLayout.gapFor(r.w) - 1e-6 then
					table.insert(problems, `{d.name}: chips start over {name}`)
				end
				prev = r
			end
			-- the weather chip without its second line ("Aurora Night", about 182 px) fits
			if s.chipsRight - s.chipsLeft < 200 then
				table.insert(problems, `{d.name}: only {s.chipsRight - s.chipsLeft} px for the chips`)
			end
			if s.overflow then
				table.insert(problems, `{d.name}: a wide strip overflowed`)
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- Studio QA 2026-12-05 item 4: on a 320 x 568 portrait phone Roblox's buttons leave the strip 112 px
	-- (measured: TopbarSafeInsets 208..320 x 58, the CoreUISafeInsets frame 320 x 490 under it); the
	-- chips sat over Home and Settings and Daily fell off the screen. Every button and the chip row stay
	-- on the screen, inside the strip or the room below it, with the gap rule between them and clear of
	-- the rail, the Coins pill and the boost row.
	-- Codex audit 2026-12-05 C4: a short touch frame (540 x 245 under a right-aligned 150 x 58 strip) put
	-- Daily at 170-218 in strip px with the room's bottom at 201, inside the jump button's gap, and the
	-- chips down to 278. On short frames the overflow now fits the room: compact one-line chips, or a
	-- row, or beside the jump button over the bottom toast, chips hidden when there is no room for them.
	-- B68 (owner 2026-12-10, image 49, "broken"): the portrait phones' overflow column (Settings mid-right,
	-- the status chips over the character) is replaced by the portrait layout below ("B68 portrait
	-- phones"); this test keeps the short landscape frames, where the overflow column stays.
	t.test("item 4 short strips: buttons and chips on screen, gaps kept, clear of the main HUD", function()
		local phones: { { name: string, sw: number, sh: number, bar: number, left: number, want: string? } } = {
			-- short frames (audit C4)
			{ name = "540x245 short, 150 px strip (Codex)", sw = 540, sh = 303, bar = 58, left = 390 },
			{ name = "540x245 short, 100 px strip", sw = 540, sh = 303, bar = 58, left = 440 },
			{ name = "667x317 short, 150 px strip", sw = 667, sh = 375, bar = 58, left = 517 },
		}
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		for _, d in phones do
			local w = d.sw - d.left
			local fh = d.sh - d.bar
			local l = HudLayout.compute({ w = d.sw, h = fh, scale = 1, touch = true, lead = HudLayout.leadCount(w) })
			-- strip px: the Hud frame's origin is (-left, bar)
			local room = HudLayout.stripRoom(l, -d.left, d.bar)
			local s = HudLayout.topStrip(w, d.bar, room)
			need(s.overflow, `{d.name}: expected the overflow column`)
			need(s.fits, `{d.name}: no arrangement fits the room`)
			local function toFrame(r: Rect): Rect
				return { x = r.x + d.left, y = r.y - d.bar, w = r.w, h = r.h }
			end
			local chips: Rect = {
				x = s.chipsLeft,
				y = s.chipsY - s.chipHeight / 2,
				w = s.chipsRight - s.chipsLeft,
				h = s.chipHeight,
			}
			if d.want then
				-- unchanged by the C4 fix: the same places as before it, full-height chips
				local got = {}
				for _, name in HudLayout.TOP_ORDER do
					local r = s.buttons[name]
					if r.y + r.h > d.bar + 1e-6 then
						table.insert(got, `{name} {r.x + d.left},{r.y - d.bar}`)
					end
				end
				table.insert(got, `chips {s.chipsY - d.bar} {s.chipHeight}`)
				need(table.concat(got, " ") == d.want, `{d.name}: moved to {table.concat(got, " ")}`)
				need(s.chipsShown and s.chipLines, `{d.name}: chips hidden or one line`)
			end
			if s.chipsShown then
				need(chips.w >= 200, `{d.name}: only {chips.w} px for the chips`)
				need(chips.x + d.left >= 0 and chips.x + chips.w <= w + 1e-6, `{d.name}: chips off the screen`)
				need(chips.h >= 36, `{d.name}: chips {chips.h} px tall`)
				need(s.chipLines == (chips.h >= 48), `{d.name}: a second line on a {chips.h} px chip`)
			end
			local toast = if l.toastBottom then HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE) else nil
			local placed: { [string]: Rect } = {}
			for _, name in HudLayout.TOP_ORDER do
				local r = s.buttons[name]
				placed[name] = r
				need(r.w >= 48 and r.h >= 48, `{d.name}: {name} under 48 px`)
				local inBar = r.y + r.h <= d.bar + 1e-6
				if inBar then
					need(r.x >= 0 and r.x + r.w <= w + 1e-6, `{d.name}: {name} off the strip's width`)
				else
					need(r.x + d.left >= 0 and r.x + d.left + r.w <= d.sw + 1e-6, `{d.name}: {name} off the screen`)
				end
				local overJump = inBar or (r.y >= room.top - 1e-6 and r.y + r.h <= room.bottom + 1e-6)
				local besideJump = room.sideRight ~= nil
					and r.x >= (room.sideLeft :: number) - 1e-6
					and r.x + r.w <= (room.sideRight :: number) + 1e-6
					and r.y >= room.top - 1e-6
					and r.y + r.h <= (room.floor :: number) + 1e-6
				need(overJump or besideJump, `{d.name}: {name} outside the room`)
				need(
					not s.chipsShown or HudLayout.distance(r, chips) >= HudLayout.gapFor(r.w) - 1e-6,
					`{d.name}: {name} within the gap of the chips`
				)
				if not inBar then
					-- clear of the main HUD: the rail, the Coins pill, the boost row
					local f = toFrame(r)
					for rail, rr in l.rail do
						need(HudLayout.distance(f, rr) >= l.gap - 1e-6, `{d.name}: {name} near rail {rail}`)
					end
					local coins: Rect = coinsRect(l)
					local boost: Rect = {
						x = l.centreMinLeft,
						y = l.chipsTop,
						w = l.centreMaxRight - l.centreMinLeft,
						h = l.chipHeight,
					}
					need(HudLayout.distance(f, coins) >= l.gap - 1e-6, `{d.name}: {name} near the Coins pill`)
					need(HudLayout.distance(f, boost) >= l.gap - 1e-6, `{d.name}: {name} near the boost row`)
					local jump = l.reserved.jump
					need(
						jump == nil or HudLayout.distance(f, jump) >= l.gap - 1e-6,
						`{d.name}: {name} near the jump button`
					)
					local stick = l.reserved.thumbstick
					need(
						stick == nil or HudLayout.distance(f, stick) >= l.gap - 1e-6,
						`{d.name}: {name} near the thumbstick`
					)
					need(
						toast == nil or HudLayout.distance(f, toast) >= l.gap - 1e-6,
						`{d.name}: {name} near the bottom toast`
					)
				end
			end
			if s.chipsShown then
				local cf = toFrame(chips)
				need(cf.y + cf.h <= room.bottom - d.bar + 1e-6, `{d.name}: chips below the room`)
				for rail, rr in l.rail do
					need(HudLayout.distance(cf, rr) >= l.gap - 1e-6, `{d.name}: chips near rail {rail}`)
				end
				local jump = l.reserved.jump
				need(
					jump == nil or HudLayout.distance(cf, jump) >= l.gap - 1e-6,
					`{d.name}: chips near the jump button`
				)
			end
			for i, a in HudLayout.TOP_ORDER do
				for j, b in HudLayout.TOP_ORDER do
					if i < j then
						local dist = HudLayout.distance(placed[a], placed[b])
						need(dist >= HudLayout.gapFor(48) - 1e-6, `{d.name}: {a} and {b} {dist} px apart`)
					end
				end
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- B68 (owner 2026-12-10). Image 48, a landscape phone: the Coins, Heat and "Income Rush 14:36" chips were
	-- button-sized pills over the centre and the player's name: "make them smaller, they are not buttons;
	-- or to the side, right". Image 49, a portrait phone ("broken"): Coins, Heat and the boost chip stacked
	-- down the centre over the name, the weather and Core Ice chips sat over the character, Settings
	-- floated mid-right and the rail sat close to the thumbstick. On phones the info chips are compact
	-- (Coins and Heat 28 px, was 44; boost chips 24 px, was 36; text 20 / 18 px, the phone floor; a 1 px
	-- rim) at the top right under the top bar; portrait puts Settings atop the rail and stacks small status
	-- chips under the info. Nothing enters the play area (HudLayout.playArea: the character and its name
	-- tag), the touch keep boxes or the toast line; 12 px between everything; tablets and desktops keep
	-- the top centre.
	local function compactChipW(text: string): number
		return 6 + 16 + 4 + 2 + (utf8.len(text) or #text) * 0.55 * HudLayout.COMPACT_TEXT + 2 + 10
	end
	local BOOST_TEXTS = { "Income Rush 14:36", "Heat Rush 9:05", "Core Warmth 3:42" }
	local STATUS_TEXTS = { "Core Ice", "Aurora Night" } -- Core Ice first (the stack's priority); the widest weather
	local function boostWidths(n: number): { number }
		local out = {}
		for i = 1, n do
			out[i] = compactChipW(BOOST_TEXTS[i])
		end
		return out
	end
	local function frameRect(r: Rect): string
		return `{math.floor(r.x + 0.5)},{math.floor(r.y + 0.5)} {math.floor(r.w + 0.5)}x{math.floor(r.h + 0.5)}`
	end

	t.test(
		"B68 portrait phones: Settings atop the rail, info and status chips top right, clear of the character",
		function()
			local problems = {}
			local function need(ok: boolean, what: string)
				if not ok then
					table.insert(problems, what)
				end
			end
			-- screen, CoreUISafeInsets frame (screen minus the status bar, the 58 px top bar and a home bar) and
			-- the TopbarSafeInsets strip right of Roblox's buttons (208 px in, measured on the 320 px phone)
			local phones = {
				{ name = "320x568 portrait", sw = 320, sh = 548, bar = 58, left = 208 },
				{ name = "375x667 portrait", sw = 375, sh = 647, bar = 58, left = 208 },
				{ name = "390x844 portrait (iPhone 13)", sw = 390, sh = 763, bar = 58, left = 208 },
				{ name = "414x896 portrait", sw = 414, sh = 818, bar = 58, left = 208 },
			}
			for _, d in phones do
				local w = d.sw - d.left
				local fh = d.sh - d.bar
				local l =
					HudLayout.compute({ w = d.sw, h = fh, scale = 1, touch = true, lead = HudLayout.leadCount(w) })
				need(l.portrait and l.infoRight, `{d.name}: not laid out as a portrait phone`)
				need(
					#l.lead == HudLayout.leadCount(w),
					`{d.name}: {#l.lead} of {HudLayout.leadCount(w)} buttons atop the rail`
				)
				local cols = if d.sw == 320 then 2 else 1
				need(l.railCols == cols, `{d.name}: the rail has {l.railCols} columns; expected {cols}`)
				-- the rail column (and Settings atop it) keeps two gaps from the thumbstick's keep box
				local stick = l.reserved.thumbstick
				local colBottom = 0
				for _, r in l.rail do
					colBottom = math.max(colBottom, r.y + r.h)
				end
				need(
					stick.y - colBottom >= 2 * l.gap - 1e-6,
					`{d.name}: the rail ends {stick.y - colBottom} px over the thumbstick`
				)
				local zone = HudLayout.playArea(l)
				local toast = HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE)
				for boosts = 0, 2 do
					local tag = `{d.name}, {boosts} boost(s)`
					local st = HudLayout.stats(
						l,
						HudLayout.statWidest("coins", l),
						HudLayout.statWidest("heat", l),
						boosts > 0
					)
					need(st.heatLine == "coins", `{tag}: Heat not beside Coins`)
					local row = HudLayout.boostRow(l, boostWidths(boosts), st.boostTop)
					need(row.shown == boosts and row.more == nil, `{tag}: {boosts - row.shown} boost chip(s) folded`)
					-- the band as HudController hands it to the strip (the stack only while a chip shows)
					local band = if boosts > 0 then math.max(st.bottom, row.box.y + row.box.h) else st.bottom
					local room = HudLayout.stripRoom(l, -d.left, d.bar, band)
					local s = HudLayout.topStrip(w, d.bar, room)
					need(s.fits and s.chipsStack == true, `{tag}: no portrait strip`)
					local placed: { [string]: Rect } = { coins = st.coins }
					local info: { [string]: boolean } = { coins = true }
					if st.heat then
						placed.heat = st.heat :: Rect
						info.heat = true
					end
					for i, r in row.rects do
						placed[`boost {i}`] = r
						info[`boost {i}`] = true
						need(r.h == HudLayout.COMPACT_BOOST, `{tag}: boost chip {r.h} px`)
					end
					-- the status chips (strip px to frame px), Core Ice first
					local shownStatus = if s.chipsShown then math.min(#STATUS_TEXTS, s.chipsFit or 0) else 0
					for i = 1, shownStatus do
						local cw = compactChipW(STATUS_TEXTS[i]) + (if i == 1 then 10 else 0) -- Core Ice's fill bar
						local y = s.chipsY - s.chipHeight / 2 + (i - 1) * (s.chipHeight + l.gap)
						local r: Rect = { x = s.chipsRight - cw + d.left, y = y - d.bar, w = cw, h = s.chipHeight }
						placed[`status {i}`] = r
						info[`status {i}`] = true
						need(r.h == HudLayout.PORTRAIT_CHIP, `{tag}: status chip {r.h} px`)
					end
					-- what shows: both status chips without a boost, Core Ice with one on every frame
					need(
						shownStatus >= (if boosts == 0 then 2 elseif boosts == 1 then 1 else 0),
						`{tag}: {shownStatus} status chip(s)`
					)
					for name, r in s.buttons do
						if r.y + r.h > d.bar + 1e-6 then
							-- below the bar: only atop the rail (B68), as the main layout placed it
							local f: Rect = { x = r.x + d.left, y = r.y - d.bar, w = r.w, h = r.h }
							local lead = l.lead[1]
							need(
								lead ~= nil and math.abs(f.x - lead.x) < 1e-6 and math.abs(f.y - lead.y) < 1e-6,
								`{tag}: {name} below the bar at {frameRect(f)}, not atop the rail`
							)
							placed[name] = f
						else
							need(r.x >= 0 and r.x + r.w <= w + 1e-6, `{tag}: {name} off the strip`)
						end
					end
					for name, r in l.rail do
						placed[`rail {name}`] = r
					end
					-- inside the frame, the gap rule between everything, clear of the touch keep boxes and the toasts
					for name, r in placed do
						need(
							r.x >= -1e-6 and r.y >= -1e-6 and r.x + r.w <= l.w + 1e-6 and r.y + r.h <= l.h + 1e-6,
							`{tag}: {name} {frameRect(r)} off the frame`
						)
						for zoneName, z in l.reserved do
							need(HudLayout.distance(r, z) >= l.gap - 1e-6, `{tag}: {name} near the {zoneName} keep box`)
						end
						need(HudLayout.distance(r, toast) >= l.gap - 1e-6, `{tag}: {name} near the toast line`)
						if info[name] then
							need(
								not HudLayout.overlaps(r, zone),
								`{tag}: {name} {frameRect(r)} in the play area {frameRect(zone)}`
							)
							need(r.x + r.w > l.w / 2, `{tag}: {name} not on the right`)
						end
						for other, o in placed do
							if name < other then
								need(
									HudLayout.distance(r, o) >= l.gap - 1e-6,
									`{tag}: {name} and {other} closer than the gap`
								)
							end
						end
					end
					-- the Coins row at the top right, its right end on the margin
					local rowRight = if st.heat then st.heat.x + st.heat.w else st.coins.x + st.coins.w
					need(
						math.abs(rowRight - (l.w - l.margin)) < 1e-6 and st.coins.y == l.margin - 4,
						`{tag}: the info row is not top right`
					)
				end
			end
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
		end
	)

	t.test("B68 phones: compact info chips at the top right; tablets and desktops keep the top centre", function()
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		local frames: { { name: string, w: number, h: number, touch: boolean, phone: boolean? } } = {
			{ name = "667x375 phone", w = 666, h = 316, touch = true, phone = true },
			{ name = "844x390 (iPhone 13)", w = 750, h = 311, touch = true, phone = true },
			{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true, phone = true },
			{ name = "Galaxy A16", w = 685, h = 280, touch = true, phone = true },
			{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true, phone = true },
			{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true, phone = true },
			{ name = "Fire HD 10", w = 959, h = 541, touch = true },
			{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
			{ name = "Average Windows", w = 1365, h = 710, touch = false },
			{ name = "HD 1080", w = 1919, h = 1021, touch = false },
		}
		for _, d in frames do
			local scale = HudLayout.scaleFor(d.w, d.h, d.touch, false)
			local chat = HudLayout.chatWidthScaleFor(d.w, d.h, d.touch)
			local l = HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch, chatWidthScale = chat })
			local size = HudLayout.statSize("coins", l)
			if not d.phone then
				-- unchanged: the top-centre pills (44 px on the Fire HD 10's compact frame, 52 elsewhere)
				need(not l.infoRight, `{d.name}: compact info chips off a phone`)
				need(l.coinsHeight == (if l.compact then 44 else 52), `{d.name}: Coins pill {l.coinsHeight} px`)
				local st = HudLayout.stats(l, HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l), true)
				local right = if st.heat and st.heatLine == "coins"
					then st.heat.x + st.heat.w
					else st.coins.x + st.coins.w
				need(
					math.abs((st.coins.x + right) / 2 - l.w / 2) <= 1 or st.coins.x <= l.centreMinLeft + 1e-6,
					`{d.name}: the stats row off centre`
				)
				continue
			end
			need(l.infoRight, `{d.name}: not compact`)
			-- about 35-40 % less height, text at the phone floor or above, a thinner rim
			need(
				l.coinsHeight <= 0.65 * 44 and l.chipHeight <= 0.67 * 36,
				`{d.name}: chips {l.coinsHeight}/{l.chipHeight} px`
			)
			need(
				size.text >= 18 and HudLayout.COMPACT_TEXT >= 18 and size.icon <= l.coinsHeight,
				`{d.name}: text under 18 px`
			)
			need(HudLayout.COMPACT_RIM < 2, `{d.name}: the rim is not thinner`)
			local zone = HudLayout.playArea(l)
			local toast = HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE)
			for boosts = 0, 3 do
				local tag = `{d.name}, {boosts} boost(s)`
				local st =
					HudLayout.stats(l, HudLayout.statWidest("coins", l), HudLayout.statWidest("heat", l), boosts > 0)
				need(st.heatLine == "coins", `{tag}: Heat not beside Coins`)
				local row = HudLayout.boostRow(l, boostWidths(boosts), st.boostTop)
				-- two boosts always show; a third folds into "+1" where it fits nowhere
				need(row.shown >= math.min(boosts, 2), `{tag}: {row.shown} shown`)
				local placed: { [string]: Rect } = { coins = st.coins, heat = st.heat :: Rect }
				for i, r in row.rects do
					placed[`boost {i}`] = r
				end
				if row.more then
					placed.more = row.more
				end
				local rowRight = (st.heat :: Rect).x + (st.heat :: Rect).w
				need(
					math.abs(rowRight - (l.w - l.margin)) < 1e-6 and st.coins.y < 12,
					`{tag}: the info row is not top right`
				)
				for name, r in placed do
					need(
						r.x >= -1e-6 and r.x + r.w <= l.w + 1e-6 and r.y + r.h <= l.h + 1e-6,
						`{tag}: {name} off the frame`
					)
					need(
						not HudLayout.overlaps(r, zone),
						`{tag}: {name} {frameRect(r)} in the play area {frameRect(zone)}`
					)
					for zoneName, z in l.reserved do
						need(HudLayout.distance(r, z) >= l.gap - 1e-6, `{tag}: {name} near the {zoneName} keep box`)
					end
					need(HudLayout.distance(r, toast) >= l.gap - 1e-6, `{tag}: {name} near the toast line`)
					for rail, b in l.rail do
						need(HudLayout.distance(r, b) >= l.gap - 1e-6, `{tag}: {name} near rail {rail}`)
					end
					for other, o in placed do
						if name < other then
							need(
								HudLayout.distance(r, o) >= l.gap - 1e-6,
								`{tag}: {name} and {other} closer than the gap`
							)
						end
					end
				end
				-- a one-line tip under (or beside) any chip keeps clear of the touch controls
				for i, r in row.rects do
					local tipW, tipH = 200, 34
					local tx, ty = ChipTipLogic.placeIn(l, r, row.box, tipW, tipH)
					local tip: Rect = { x = tx, y = ty, w = tipW, h = tipH }
					for zoneName, z in l.reserved do
						need(
							HudLayout.distance(tip, z) >= l.gap - 1e-6,
							`{tag}: boost {i}'s tip near the {zoneName} keep box`
						)
					end
				end
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- Codex audit 2026-12-05c #7 (P3): when no overflow arrangement fits (a 540 x 210 touch frame under a
	-- 100 or 150 px strip), topStrip still returned its last arrangement and HudController placed it:
	-- Daily at frame (385, 112) 48 x 48, over the bottom toast (y 156). The last resort now folds the
	-- buttons that do not fit into one More button in the bar (an icon, no text); they show only while
	-- its menu is open, in a row under the bar. Nothing the HUD shows at rest overlaps.
	t.test("audit 05c #7 no-fit strips: the buttons fold into More; nothing overlaps at rest", function()
		local frames = {
			{ name = "540x210, 100 px strip (Codex)", sw = 540, fh = 210, bar = 58, left = 440 },
			{ name = "540x245, 100 px strip", sw = 540, fh = 245, bar = 58, left = 440 },
			{ name = "540x210, 150 px strip", sw = 540, fh = 210, bar = 58, left = 390 },
			{ name = "480x200, 100 px strip", sw = 480, fh = 200, bar = 58, left = 380 },
			{ name = "568x220, 120 px strip", sw = 568, fh = 220, bar = 58, left = 448 },
		}
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		local folds = 0
		for _, d in frames do
			local w = d.sw - d.left
			local l = HudLayout.compute({ w = d.sw, h = d.fh, scale = 1, touch = true })
			local room = HudLayout.stripRoom(l, -d.left, d.bar)
			local s = HudLayout.topStrip(w, d.bar, room)
			local storm = table.clone(s)
			HudLayout.stormStrip(storm, room)
			local pill = { x = storm.chipsRight + d.left - 190, y = storm.chipsY - d.bar - 24, w = 190, h = 48 }
			for _, controls in { l.reserved, l.rail } do
				for name, r in controls do
					need(HudLayout.distance(pill, r) >= l.gap - 1e-6, `{d.name}: storm near {name}`)
				end
			end
			need(pill.y + pill.h <= (l.toastBottom or l.h) - HudLayout.TOAST_LINE - l.gap, `{d.name}: storm near toast`)
			local folded: { [string]: boolean } = {}
			for _, name in (s :: any).folded or {} do
				folded[name] = true
			end
			if (s :: any).folded then
				folds += 1
			end
			local function toFrame(r: Rect): Rect
				return { x = r.x + d.left, y = r.y - d.bar, w = r.w, h = r.h }
			end
			local toast = if l.toastBottom then HudLayout.toastRect(l, l.toastMaxWidth, HudLayout.TOAST_LINE) else nil
			-- at rest: the buttons not folded and the More button
			local rest: { [string]: Rect } = {}
			for _, name in HudLayout.TOP_ORDER do
				if not folded[name] then
					rest[name] = s.buttons[name]
				end
			end
			local more = (s :: any).more :: Rect?
			if more then
				rest.More = more
				need(more.w >= 48 and more.h >= 48, `{d.name}: More under 48 px`)
			end
			for name, r in rest do
				need(HudLayout.distance(pill, toFrame(r)) >= l.gap - 1e-6, `{d.name}: storm near {name}`)
				local inBar = r.y >= -1e-6 and r.y + r.h <= d.bar + 1e-6 and r.x >= -1e-6 and r.x + r.w <= w + 1e-6
				local f = toFrame(r)
				need(inBar or f.y >= 0, `{d.name}: {name} outside the bar and the frame`)
				if not inBar then
					need(
						toast == nil or HudLayout.distance(f, toast) >= l.gap - 1e-6,
						`{d.name}: {name} at {f.x},{f.y} overlaps the bottom toast`
					)
					local jump = l.reserved.jump
					need(
						jump == nil or HudLayout.distance(f, jump) >= l.gap - 1e-6,
						`{d.name}: {name} near the jump button`
					)
					need(
						f.y + f.h <= room.bottom - d.bar + 1e-6
							or (room.floor ~= nil and f.y + f.h <= (room.floor :: number) - d.bar + 1e-6),
						`{d.name}: {name} below the room`
					)
				end
				for other, o in rest do
					if other < name then
						need(
							HudLayout.distance(r, o) >= HudLayout.gapFor(48) - 1e-6,
							`{d.name}: {name} and {other} too close`
						)
					end
				end
			end
			-- the open menu: every folded button on the screen, 48 px, gaps kept, clear of the jump button and More
			for name in folded do
				local r = s.buttons[name]
				local f = toFrame(r)
				need(r.w >= 48 and r.h >= 48, `{d.name}: menu {name} under 48 px`)
				need(
					f.x >= 0 and f.x + f.w <= d.sw and f.y >= 0 and f.y + f.h <= d.fh,
					`{d.name}: menu {name} off the screen`
				)
				local jump = l.reserved.jump
				need(
					jump == nil or HudLayout.distance(f, jump) >= l.gap - 1e-6,
					`{d.name}: menu {name} near the jump button`
				)
				need(
					more ~= nil and HudLayout.distance(r, more :: Rect) >= HudLayout.gapFor(48) - 1e-6,
					`{d.name}: menu {name} on More`
				)
				for other in folded do
					if other < name then
						need(
							HudLayout.distance(r, s.buttons[other]) >= HudLayout.gapFor(48) - 1e-6,
							`{d.name}: menu {name} and {other} too close`
						)
					end
				end
			end
			need(not s.chipsShown, `{d.name}: chips shown with no room`)
		end
		print(`[05c #7] {folds} of {#frames} no-fit frames fold into More`)
		-- the frames that fit keep their places and fold nothing (item 4 test above); a wide strip never folds
		local wide = HudLayout.topStrip(474, 36)
		t.expect((wide :: any).folded == nil and (wide :: any).more == nil).toBe(true)
		-- Thaw focus shows only Home (FocusGate): it takes the bar's slot itself, no More
		local l = HudLayout.compute({ w = 540, h = 210, scale = 1, touch = true })
		local focus = HudLayout.topStrip(100, 58, HudLayout.stripRoom(l, -440, 58), { Home = true }) :: any
		t.expect(focus.more == nil and focus.folded == nil).toBe(true)
		t.expect(`{focus.buttons.Home.x},{focus.buttons.Home.y}`).toBe("12,5")
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	-- Codex audit 2026-12-04 #6: Settings opened over a live trace and Exit closed the panel first.
	t.test("audit #6 Thaw focus: only Home in the top strip, no panel opens, Exit leaves the thaw", function()
		for _, name in HudLayout.TOP_ORDER do
			t.expect(`{name} idle {FocusGate.topVisible(name, "idle")}`).toBe(`{name} idle true`)
			t.expect(`{name} focus {FocusGate.topVisible(name, "focus")}`).toBe(`{name} focus {name == "Home"}`)
		end
		t.expect(FocusGate.canOpen("idle")).toBe(true)
		t.expect(FocusGate.canOpen("focus")).toBe(false)
		t.expect(FocusGate.exit("idle")).toBe("close")
		t.expect(FocusGate.exit("focus")).toBe("leave")
	end)

	t.test("QA 2026-12-05 P3 notice cards never eat a tap on a block and hide over a live trace", function()
		-- the Away and huddle cards (UI/Dialog.card notice): the card frame takes no world input, so a tap
		-- on the ice behind it starts the thaw; in Thaw focus they do not cover the trace
		t.expect(FocusGate.NOTICE_TAKES_WORLD_INPUT).toBe(false)
		t.expect(FocusGate.noticeShown("idle")).toBe(true)
		t.expect(FocusGate.noticeShown("focus")).toBe(false)
	end)

	-- Codex audit 2026-12-04 #7 (owner: buttons often end up without gaps between them): the trade
	-- request card on the short phones, placed as the client places it in the CoreUISafeInsets frame:
	-- every button inside it, at least 48 px, and the gap rule between buttons. Spec rev 168: the Daily
	-- card that this test also checked is removed with the daily reward.
	t.test("audit #7 trade request card: buttons inside the safe frame with gaps on short phones", function()
		local problems = {}
		local function need(ok: boolean, what: string)
			if not ok then
				table.insert(problems, what)
			end
		end
		local function offset(r: Rect, dx: number, dy: number): Rect
			return { x = r.x + dx, y = r.y + dy, w = r.w, h = r.h }
		end
		for _, dev in SHORT_PHONES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, true, false)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = true })
			-- the trade request card: Accept and Decline side by side
			local R = TradeLayout.request(l.w, l.compact)
			local rx, ry = (l.w - R.w) / 2, (l.h - R.h) / 2
			local accept, decline = offset(R.accept, rx, ry), offset(R.decline, rx, ry)
			need(inside(accept, l.w, l.h) and inside(decline, l.w, l.h), `{dev.name}: a request button outside`)
			need(accept.h >= 48 and decline.h >= 48, `{dev.name}: a request button under 48 px`)
			need(HudLayout.distance(accept, decline) >= UiSizes.GAP, `{dev.name}: Accept and Decline without a gap`)
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("glyph lint: no emoji, symbols above U+2000, middle dots or bullets in UI strings", function()
		local strings = {}
		collectStrings(UiText, "UiText", strings)
		t.expect(#strings > 20).toBe(true)
		local bad = {}
		for _, s in strings do
			if not utf8.len(s.text) then
				table.insert(bad, `{s.path}: invalid UTF-8`)
				continue
			end
			for _, cp in utf8.codes(s.text) do
				if refused(cp) then
					table.insert(bad, string.format("%s: U+%04X", s.path, cp))
				end
			end
		end
		-- the lint itself catches an emoji, a symbol, a middle dot and a bullet, and lets a dash through
		local probe = 0
		for _, cp in utf8.codes("ok \u{1F525} \u{2192} a \u{B7} b \u{2022} c \u{2014}") do
			if refused(cp) then
				probe += 1
			end
		end
		t.expect(probe).toBe(4)
		t.expect(refused(0x00B7) and refused(0x2022) and not refused(0x2014)).toBe(true)
		if #bad > 0 then
			error(table.concat(bad, "\n"))
		end
	end)

	-- Owner 2026-12-04: on the phone the HUD jumped about 130 px whenever WASD and touch alternated.
	-- Placement follows the screen (TouchEnabled), PreferredInput only says which input is active.
	t.test("HUD placement on a touch screen is the same for Touch and KeyboardAndMouse input", function()
		local function layoutFor(d: any, touch: boolean, capable: boolean?): HudLayout.Layout
			local placeTouch = touch or capable == true
			local scale = HudLayout.scaleFor(d.w, d.h, placeTouch, d.large == true)
			local chat = HudLayout.chatWidthScaleFor(d.w, d.h, placeTouch)
			return HudLayout.compute({
				w = d.w,
				h = d.h,
				scale = scale,
				touch = touch,
				touchCapable = capable,
				chatWidthScale = chat,
			})
		end
		-- everything placed from the layout: rects, numbers and the card; not the active-input flag
		local function placement(l: HudLayout.Layout): string
			local parts: { string } = {}
			local function add(key: string, v: any)
				if type(v) == "table" and v.x ~= nil then
					table.insert(parts, string.format("%s=%.3f,%.3f,%.3f,%.3f", key, v.x, v.y, v.w, v.h))
				elseif type(v) == "table" then
					local names = {}
					for k in v do
						table.insert(names, k)
					end
					table.sort(names)
					for _, k in names do
						add(`{key}.{k}`, v[k])
					end
				elseif type(v) == "number" then
					table.insert(parts, string.format("%s=%.3f", key, v))
				else
					table.insert(parts, `{key}={tostring(v)}`)
				end
			end
			for _, key in
				{
					"w",
					"h",
					"scale",
					"compact",
					"captions",
					"button",
					"gap",
					"rail",
					"railRows",
					"railCols",
					"exit",
					"coinsTop",
					"coinsHeight",
					"centreMinLeft",
					"centreMaxRight",
					"chipsTop",
					"chipHeight",
					"toastTop",
					"toastBottom",
					"toastMinLeft",
					"toastMaxRight",
					"toastMaxWidth",
					"reserved",
				}
			do
				add(key, (l :: any)[key])
			end
			add("card", HudLayout.cardRect(l))
			return table.concat(parts, " ")
		end
		local problems = {}
		local touchFrames = 0
		for _, d in DEVICES do
			if d.touch then
				touchFrames += 1
				local tapped = layoutFor(d, true, true)
				local typed = layoutFor(d, false, true)
				t.expect(tapped.touch).toBe(true)
				t.expect(typed.touch).toBe(false)
				t.expect(typed.touchCapable).toBe(true)
				t.expect(typed.reserved.thumbstick ~= nil and typed.reserved.jump ~= nil).toBe(true)
				if placement(tapped) ~= placement(typed) then
					table.insert(problems, `{d.name}: placement moves when the input switches`)
				end
			else
				-- desktop without touch: unchanged (no keep boxes, same as before the split)
				local before = layoutFor(d, false, nil)
				local now = layoutFor(d, false, false)
				t.expect(now.reserved.thumbstick).toBe(nil)
				if placement(before) ~= placement(now) then
					table.insert(problems, `{d.name}: desktop placement changed`)
				end
			end
		end
		t.expect(touchFrames >= 5).toBe(true)
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("an open panel card hides the touch controls and the rail where it covers them", function()
		for _, d in DEVICES do
			local scale = HudLayout.scaleFor(d.w, d.h, d.touch, (d :: any).large == true)
			local l = HudLayout.compute({ w = d.w, h = d.h, scale = scale, touch = d.touch, touchCapable = d.touch })
			local c = HudLayout.cardRect(l)
			local cover = HudLayout.panelCover(l)
			-- the card is centred in the frame
			t.expect(math.abs(c.x - (l.w - c.x - c.w)) < 1e-6).toBe(true)
			if not d.touch then
				t.expect(cover.touch).toBe(false)
			end
			-- the flags match the geometry: keep boxes overlapped, rail buttons within the gap
			local r = l.reserved
			local overKeep = (r.thumbstick ~= nil and HudLayout.overlaps(c, r.thumbstick))
				or (r.jump ~= nil and HudLayout.overlaps(c, r.jump))
			t.expect(cover.touch).toBe(overKeep)
			local nearRail = false
			for _, b in l.rail do
				if HudLayout.distance(c, b) < l.gap then
					nearRail = true
				end
			end
			t.expect(cover.rail).toBe(nearRail)
		end
		-- the phone frames the owner reviewed: the card covers both keep boxes and the rail
		for _, d in DEVICES do
			if d.name == "Galaxy A06 800x360" or d.name == "iPhone 17 Pro" then
				local l = HudLayout.compute({ w = d.w, h = d.h, scale = 1, touch = true, touchCapable = true })
				local cover = HudLayout.panelCover(l)
				t.expect(cover.touch).toBe(true)
				t.expect(cover.rail).toBe(true)
			end
		end
		-- desktop 1080p keeps its rail beside the card
		local desk = DEVICES[1]
		for _, d in DEVICES do
			if d.name == "HD 1080" then
				desk = d
			end
		end
		t.expect(desk.name).toBe("HD 1080")
		local dl = HudLayout.compute({
			w = desk.w,
			h = desk.h,
			scale = HudLayout.scaleFor(desk.w, desk.h, false, false),
			touch = false,
			touchCapable = false,
		})
		t.expect(HudLayout.panelCover(dl).rail).toBe(false)
	end)

	t.test("touch controls are never left off with no window open (TouchHold)", function()
		local enabled = true
		local writes = 0
		local hold = TouchHold.new(function(): boolean
			return enabled
		end, function(on: boolean)
			enabled = on
			writes += 1
		end)
		-- one panel: open hides, close restores
		hold.set("panel", true)
		t.expect(enabled).toBe(false)
		hold.set("panel", false)
		t.expect(enabled).toBe(true)
		-- a panel switch (close then open in one go) ends hidden; the close after it restores
		hold.set("panel", true)
		hold.set("panel", false)
		hold.set("panel", true)
		t.expect(enabled).toBe(false)
		hold.set("panel", false)
		t.expect(enabled).toBe(true)
		-- stacked windows: the controls come back only with the last one
		hold.set("panel", true)
		hold.set("daily", true)
		hold.set("panel", false)
		t.expect(enabled).toBe(false)
		hold.set("daily", false)
		t.expect(enabled).toBe(true)
		-- a double close and a close of a window never opened change nothing
		local before = writes
		hold.set("daily", false)
		hold.set("panel", false)
		hold.set("never", false)
		t.expect(writes).toBe(before)
		t.expect(enabled).toBe(true)
		-- a respawn (or anything else) that left the controls off with nothing open is repaired by sync
		enabled = false
		hold.sync()
		t.expect(enabled).toBe(true)
		-- and one that switched them on under an open window is hidden again
		hold.set("panel", true)
		enabled = true
		hold.sync()
		t.expect(enabled).toBe(false)
		hold.clear()
		t.expect(enabled).toBe(true)
		t.expect(#hold.keys()).toBe(0)

		-- random open/close/switch/respawn sequences: after every step the controls are on exactly
		-- when no window holds them, and closing everything always brings them back
		local rng = Random.new(20261204)
		local names = { "panel", "daily" }
		for _ = 1, 200 do
			local open: { [string]: boolean } = {}
			for _ = 1, 30 do
				local op = rng:NextInteger(1, 4)
				local key = names[rng:NextInteger(1, #names)]
				if op == 1 then
					open[key] = true
					hold.set(key, true)
				elseif op == 2 then
					open[key] = nil
					hold.set(key, false)
				elseif op == 3 then
					-- switch: release and take the same key in one go
					hold.set(key, false)
					hold.set(key, true)
					open[key] = true
				else
					enabled = rng:NextNumber() < 0.5 -- the engine or a respawn flips it
					hold.sync()
				end
				t.expect(enabled).toBe(next(open) == nil)
				t.expect(hold.held()).toBe(next(open) ~= nil)
			end
			for key in open do
				hold.set(key, false)
			end
			t.expect(enabled).toBe(true)
		end
	end)

	-- G2 judge 2026-12-10 (HUD-01-AC4, FOL-05-AC5): on a 1365 x 710 laptop screen (a 652 px safe frame under
	-- the top bar) the open Pets panel hid half of the "Income Rush" chip and the rail wrapped to 2 + 2 + 1 with
	-- Trophies alone in a third row. Phones (owner 2026-12-10: phone checks on again) keep the spec's grid.
	t.test("HUD-01-AC4 the panel card clears the boost row; the desktop rail stays one column", function()
		local frames = {
			{ name = "1365x710 screen (652 safe)", w = 1365, h = 652, touch = false },
			{ name = "Average Windows 1365x710 safe", w = 1365, h = 710, touch = false },
			{ name = "1920x747 viewport", w = 1920, h = 747, touch = false },
			{ name = "short desktop window 1309x649", w = 1309, h = 649, touch = false },
			{ name = "HD 1080", w = 1919, h = 1021, touch = false },
			{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
			{ name = "667x375 phone", w = 666, h = 316, touch = true },
			{ name = "844x390 phone (top bar)", w = 844, h = 332, touch = true },
			{ name = "844x390 phone (notch insets)", w = 750, h = 311, touch = true },
			{ name = "Fire HD 10", w = 959, h = 541, touch = true },
			{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
		}
		local problems = {}
		local function problem(text: string)
			table.insert(problems, text)
		end
		for _, d in frames do
			local scale = HudLayout.scaleFor(d.w, d.h, d.touch, (d :: any).large == true)
			local l = HudLayout.compute({
				w = d.w,
				h = d.h,
				scale = scale,
				touch = d.touch,
				touchCapable = d.touch,
				chatWidthScale = HudLayout.chatWidthScaleFor(d.w, d.h, d.touch),
				tvSafe = (d :: any).large == true,
			})
			local c = HudLayout.cardRect(l)
			local cw, ch = HudLayout.card(l)
			if math.abs(c.w - cw) > 1e-6 or math.abs(c.h - ch) > 1e-6 then
				problem(`{d.name}: cardRect and card disagree`)
			end
			if math.abs(c.x - (l.w - c.x - c.w)) > 1e-6 then
				problem(`{d.name}: card not centred across`)
			end
			if not inside(c, l.w, l.h) then
				problem(`{d.name}: card outside the frame`)
			end
			-- the boost row's line: two chips under the Coins pill, centred
			local row: Rect = { x = HudLayout.centredLeft(l, 300), y = l.chipsTop, w = 300, h = l.chipHeight }
			if l.compact then
				-- a phone's card covers the whole top band from above (never cuts a chip in half)
				if c.y > l.coinsTop + 1e-6 then
					problem(`{d.name}: phone card starts below the Coins pill ({c.y})`)
				end
			else
				if c.y < row.y + row.h + 12 - 1e-6 then
					problem(`{d.name}: card top {c.y} within a gap of the boost row (bottom {row.y + row.h})`)
				end
				if c.y + c.h > l.h - 8 + 1e-6 then
					problem(`{d.name}: card foot under the 8 px margin`)
				end
				if ch < 360 then
					problem(`{d.name}: card {ch} px tall`)
				end
				-- A desktop keeps the column whenever six buttons fit below chat.
				local chat = l.reserved.chat
				local first = l.rail.Collection
				local top = if chat then math.max(l.margin, chat.y + chat.h + l.gap) else l.margin
				if top + #HudLayout.RAIL_ORDER * (first.h + l.gap) - l.gap <= l.h - l.margin and l.railCols ~= 1 then
					problem(`{d.name}: rail {l.railCols} x {l.railRows} wraps despite room for a column`)
				end
				if l.captions ~= (l.button == 72) then
					problem(`{d.name}: captions {l.captions} with {l.button} px buttons`)
				end
			end
			-- every frame: rail buttons inside, apart by the gap, clear of the reserved zones
			local names = HudLayout.RAIL_ORDER
			for i, a in names do
				local r = l.rail[a]
				if not inside(r, l.w, l.h) then
					problem(`{d.name}: {a} outside`)
				end
				for j = i + 1, #names do
					if HudLayout.distance(r, l.rail[names[j]]) < l.gap - 1e-6 then
						problem(`{d.name}: {a} and {names[j]} under the gap`)
					end
				end
				for zone, z in l.reserved do
					if HudLayout.overlaps(r, z) then
						problem(`{d.name}: {a} over {zone}`)
					end
				end
			end
		end
		-- Six buttons wrap into a grid on short laptop frames when even 64 px buttons cannot fit in a column.
		local laptop = HudLayout.compute({ w = 1365, h = 652, scale = 1, touch = false, touchCapable = false })
		t.expect(`{laptop.captions} {laptop.button} {laptop.railCols}`).toBe("true 72 2")
		local tall = HudLayout.compute({ w = 1600, h = 900, scale = 1, touch = false, touchCapable = false })
		t.expect(`{tall.captions} {tall.button} {tall.railCols}`).toBe("true 72 1")
		-- The 667 x 375 phone has three complete rows of two.
		local phone = HudLayout.compute({ w = 666, h = 316, scale = 1, touch = true, touchCapable = true })
		t.expect(`{phone.button} {phone.railCols} {phone.railRows}`).toBe("48 2 3")
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)
end
