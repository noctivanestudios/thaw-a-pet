--!strict
-- Spec rev 53, the UI size pass (owner 2026-12-04: "this little window is quite small. Try to unify
-- the size of windows, fonts and so on across the game"). Pure, runs offline (Lune): Logic/UiSizes
-- tokens; the window tiers reproduce the approved windows (panel card, Daily card until spec rev 168,
-- reveal card); the Away card on the HUD device frames fits the safe frame, takes the popup tier's
-- width and the token text sizes, keeps clear of the rail and the touch controls and is bigger than
-- the old 300 x 108 px card; every window title is the same size on one frame; buttons are 48 px or
-- more and 12 px apart.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiSizes = require(Shared.Logic.UiSizes) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local RevealLayout = require(Shared.Logic.RevealLayout) :: any
local TitlesLayout = require(Shared.Logic.TitlesLayout) :: any
local Theme = require(Shared.Theme) :: any
local Format = require(Shared.Format) :: any

local EPS = 1e-6

-- HUD device frames (safe frames in Play, as tests/Ui.spec and tests/PetsPanel.spec).
local DEVICES: { any } = {
	-- the one frame whose rail column leaves no room beside or above the popup: drawn over the rail
	{
		name = "320 px safe width (small portrait phone)",
		w = 320,
		h = 548,
		touch = true,
		portrait = true,
		overRail = true,
	},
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
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true, portrait = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false, portrait = true },
}

-- The Away card's texts (Controllers/AwayController) at their widest: a 7-character amount and cap.
local AWAY_TITLE = "While you were away"
local function awayLines(): { any }
	local big = Format.coins(987.6e15) -- "987.6Qa"
	return {
		{ text = `{big} Coins in your collector`, role = "body" },
		{ text = `Holds up to {big} (away 59 min)`, role = "caption" },
	}
end
local OLD_AWAY = { w = 300, h = 108, title = 22, body = 20, caption = 16 } -- screen px, no UIScale

local function layoutOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

-- Every pair of buttons: at least 48 px each way and one gap apart.
local function buttons(check: (string, boolean) -> (), list: { [string]: any })
	for name, r in list do
		check(`{name} >= 48 px`, r.w >= UiSizes.BUTTON - EPS and r.h >= UiSizes.BUTTON - EPS)
		for other, o in list do
			if other > name then
				check(`{name} / {other} >= 12 px apart`, HudLayout.distance(r, o) >= UiSizes.GAP - EPS)
			end
		end
	end
end

return function(t: any)
	t.test("rev 53 tokens: phone floor, 48 px buttons, 12 px gaps, the panel insets", function()
		local check = checker(t, "tokens")
		for _, kind in { "regular", "compact" } do
			local T = UiSizes.TEXT[kind]
			for _, role in { "title", "body", "caption", "button", "hud" } do
				check(`{kind} {role} >= 18`, T[role] >= 18)
			end
			check(`{kind} title > body > caption`, T.title > T.body and T.body > T.caption)
			check(`{kind} primary button >= 48`, UiSizes.PRIMARY[kind].h >= UiSizes.BUTTON)
		end
		for _, role in { "title", "body", "caption" } do
			check(`regular {role} >= compact`, UiSizes.TEXT.regular[role] >= UiSizes.TEXT.compact[role])
		end
		check("button 48", UiSizes.BUTTON == 48 and UiSizes.CLOSE == 48)
		check("gap rule", UiSizes.GAP == HudLayout.gapFor(48) and UiSizes.GAP >= Theme.minGap(UiSizes.BUTTON))
		check("Theme agrees", Theme.size.touchMin == UiSizes.BUTTON and Theme.size.corner == UiSizes.CORNER_SMALL)
		check("Theme title", Theme.size.textTitle == UiSizes.TEXT.compact.title)
		-- the panel body the other specs derive (card minus 16 / 64 / 16 / 16)
		check("body inset 2 x PAD = 32", 2 * UiSizes.PAD == 32)
		check("HEADER + PAD = 80", UiSizes.HEADER + UiSizes.PAD == 80)
		check("title row fits the header", UiSizes.CLOSE_INSET + UiSizes.CLOSE + UiSizes.CLOSE_INSET == UiSizes.HEADER)
		check(
			"Titles tabs use the chrome",
			TitlesLayout.CLOSE == UiSizes.CLOSE and TitlesLayout.CLOSE_INSET == UiSizes.CLOSE_INSET
		)
		check("Titles tabs inset", TitlesLayout.CARD_INSET == UiSizes.PAD)
	end)

	-- spec rev 168: the Daily card is removed; the wide tier keeps the old Daily card's width (the huddle
	-- card's widest step reads it)
	t.test("rev 53 tiers reproduce the approved panel, Daily and reveal widths", function()
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local check = checker(t, dev.name)
			-- the widths before rev 53 (HudLayout.card, the Daily card, RevealLayout one column)
			local oldPanel
			if l.compact then
				oldPanel = math.max(0, math.min(l.w - 24, 600))
			else
				local maxW = math.max(0, math.min(760, l.w - 24))
				oldPanel = math.clamp(l.w * 0.45, math.min(520, maxW), maxW)
			end
			local oldDaily = math.max(0, math.min(720, l.w - 24))
			local oldReveal = math.min(420, l.w - 24)
			local panelW = HudLayout.card(l)
			check("panel tier = old panel card", math.abs(UiSizes.width("panel", l.w, l.compact) - oldPanel) < EPS)
			check("HudLayout.card uses the panel tier", math.abs(panelW - oldPanel) < EPS)
			check("wide tier = old Daily card", math.abs(UiSizes.width("wide", l.w, l.compact) - oldDaily) < EPS)
			check("popup tier = old reveal card", math.abs(UiSizes.width("popup", l.w, l.compact) - oldReveal) < EPS)
			local R = RevealLayout.card(l.w, l.h, l.compact, false)
			if R.columns == 1 then
				check("reveal uses the popup tier", math.abs(R.w - oldReveal) < EPS)
			end
		end
	end)

	t.test("rev 53 Away card: popup tier, token text, fits, clear of the HUD, bigger than before", function()
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local check = checker(t, dev.name)
			local T = UiSizes.text(l.compact)
			local L = UiSizes.message(l.w, l.h, l.compact, "popup", AWAY_TITLE, awayLines(), UiSizes.estimate)
			check("popup width", math.abs(L.w - UiSizes.width("popup", l.w, l.compact)) < EPS)
			check("content fits", L.fits)
			check("height inside", L.h <= l.h - 2 * UiSizes.EDGE + EPS)
			-- token text sizes; the phone floor
			check("title size", L.titleSize == T.title)
			check("amount at body size", L.sizes[1] == T.body)
			check("cap at caption size", L.sizes[2] == T.caption)
			if l.compact then
				for _, s in { L.titleSize, L.sizes[1], L.sizes[2] } do
					check(`text {s} >= 18 on a phone`, s * l.scale >= 18)
				end
			end
			-- chrome: the close button in the corner, the title clear of it, the lines under both
			local close = UiSizes.closeRect(L.w)
			check("close at the inset", L.close.x == close.x and L.close.y == UiSizes.CLOSE_INSET)
			check("title clear of close", L.title.x + L.title.w + UiSizes.GAP <= L.close.x + EPS)
			check("title inside", inside(L.title, L.w, L.h))
			local lastBottom = math.max(L.title.y + L.title.h, L.close.y + L.close.h)
			for i, r in L.lines do
				check(`line {i} inside the padding`, r.x >= UiSizes.PAD - EPS and r.x + r.w <= L.w - UiSizes.PAD + EPS)
				check(`line {i} under the header`, r.y >= lastBottom - EPS)
				check(`line {i} above the bottom padding`, r.y + r.h <= L.h - UiSizes.PAD + EPS)
				lastBottom = r.y + r.h
			end
			buttons(check, { Close = L.close })
			-- placed in the safe frame, a gap clear of the rail and the touch keep boxes
			local r, clear = HudLayout.popupRect(l, L.w, L.h)
			check("a clear spot exists (else only the 320 px frame)", clear ~= (dev.overRail == true))
			check(
				"inside the safe frame",
				r.x >= UiSizes.MARGIN - EPS
					and r.x + r.w <= l.w - UiSizes.MARGIN + EPS
					and r.y >= UiSizes.EDGE - EPS
					and r.y + r.h <= l.h - UiSizes.EDGE + EPS
			)
			if clear then
				for name, b in l.rail do
					check(`clear of rail {name}`, HudLayout.distance(r, b) >= UiSizes.GAP - EPS)
				end
			end
			for zone, z in l.reserved do
				if zone == "thumbstick" or zone == "jump" then
					check(`clear of {zone}`, HudLayout.distance(r, z) >= UiSizes.GAP - EPS)
				end
			end
			-- audit B7: a gap under the Coins pill (Fire HD 10 put the card over it, at y 30)
			local pill = {
				x = l.centreMinLeft,
				y = l.coinsTop,
				w = l.centreMaxRight - l.centreMinLeft,
				h = l.coinsHeight,
			}
			check("clear of the Coins pill's band", HudLayout.distance(r, pill) >= UiSizes.GAP - EPS)
			-- bigger than the old card on screen (owner: "quite small")
			local s = l.scale
			if not dev.portrait then
				check("wider", L.w * s >= 1.3 * OLD_AWAY.w)
			end
			check("taller", L.h * s > OLD_AWAY.h)
			check("bigger title", L.titleSize * s > OLD_AWAY.title)
			check("bigger amount", L.sizes[1] * s >= OLD_AWAY.body)
			check("bigger cap", L.sizes[2] * s > OLD_AWAY.caption)
		end
	end)

	-- spec rev 168: the Daily card's checks went with it; the reveal and Away cards keep the tokens
	t.test("rev 53 reveal and Away cards take the tokens; one title size per frame", function()
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local check = checker(t, dev.name)
			local T = UiSizes.text(l.compact)
			local R = RevealLayout.card(l.w, l.h, l.compact, false)
			check("reveal pad", R.pad == UiSizes.PAD and R.gap == UiSizes.GAP)
			check("reveal name at title size", R.nameSize == T.title)
			check("reveal lines at body size", R.raritySize == T.body and R.coinsSize == T.body)
			check("reveal corner", RevealLayout.CORNER == UiSizes.CORNER)
			-- one title size on this frame: Away, reveal (and the panel card, HudController)
			local A = UiSizes.message(l.w, l.h, l.compact, "popup", AWAY_TITLE, awayLines(), UiSizes.estimate)
			check("one title size", A.titleSize == T.title and T.title == R.nameSize)
			check("one body size", A.sizes[1] == R.raritySize)
			check("one caption size", A.sizes[2] == T.caption)
		end
	end)

	t.test("rev 53 popup placement: centred when clear, moved the least to clear the rail", function()
		-- nothing to avoid: centred
		local r = UiSizes.place(800, 400, 400, 200, {})
		t.expect(r.x).toBe(200)
		t.expect(r.y).toBe(100)
		-- a rail button 2 px from the centred card: moved right by the shortfall, not further
		local rail = { x = 12, y = 100, w = 186, h = 48 }
		local moved = UiSizes.place(800, 400, 400, 200, { rail })
		t.expect(math.abs(moved.x - (rail.x + rail.w + UiSizes.GAP)) < EPS).toBe(true)
		-- a rail column with no room beside it: moved over or under it, still centred across
		local column = { x = 12, y = 260, w = 48, h = 228 }
		local moved2, ok = UiSizes.place(390, 750, 366, 160, { column })
		t.expect(ok).toBe(true)
		t.expect(moved2.x).toBe(12)
		t.expect(HudLayout.distance(moved2, column) >= UiSizes.GAP - EPS).toBe(true)
		-- no room anywhere: stays centred and says so
		local wall = { x = 0, y = 0, w = 800, h = 400 }
		local centred, found = UiSizes.place(800, 400, 400, 200, { wall })
		t.expect(centred.x).toBe(200)
		t.expect(found).toBe(false)
	end)
end
