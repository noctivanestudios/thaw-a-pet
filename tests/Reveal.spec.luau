--!strict
-- Reveal card layout (spec rev 45, owner: "this UI looks quite small, it needs to be bigger"; no Spark
-- explainer line). Pure: Logic/RevealLayout on the HUD device frames (as tests/Daily.spec), with and
-- without a Spark grade: the card fits the safe frame, is bigger than the old 260 px card, keeps text
-- at 18 px or more on phones, keeps rows apart and inside, and clears the corner badges.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RevealLayout = require(Shared.Logic.RevealLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiText = require(Shared.Config.UiText) :: any

-- Safe frames as in tests/Ui.spec and tests/Daily.spec.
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
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true, portrait = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false, portrait = true },
}

local OLD_W, OLD_MODEL = 260, 130 -- the card before rev 45 (screen px, no UIScale)

local function inside(r: any, L: any): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= L.w and r.y + r.h <= L.h
end

local GAP = 12

-- The card's own rules (rev 45): fits, bigger than the old card, 18 px floor, rows apart, badges clear.
local function checkCard(check: (string, boolean) -> (), L: any, l: any, scale: number, dev: any, graded: boolean)
	check("fits the width", L.w <= l.w - 2 * RevealLayout.MARGIN)
	check("fits the height", L.h <= l.h - 2 * RevealLayout.EDGE)
	-- bigger than before on screen: a wider card or a larger model, never both smaller
	if not dev.portrait then
		check("wider", L.w * scale >= 1.3 * OLD_W)
	end
	check("model at least the old one", math.min(L.model.w, L.model.h) * scale >= OLD_MODEL - 1)
	if l.compact then
		for _, size in { L.nameSize, L.raritySize, L.sparkTextSize, L.coinsSize, L.badgeTextSize } do
			check(`text {size} >= 18 on a phone`, size >= 18)
		end
	end
	local rank, swatch, look = RevealLayout.radiant(L)
	check("radiant swatch square", swatch.w == swatch.h and swatch.w >= 18)
	check("radiant swatch inside", swatch.y >= 0 and swatch.y + swatch.h <= L.rarity.h)
	check("radiant names clear", rank.w + 8 == swatch.x and swatch.x + swatch.w + 8 == look.x)
	check("radiant label fits", look.x + look.w == L.rarity.w and look.w >= 80 and rank.w >= 112)
	local rows = { L.model, L.name, L.rarity, L.coins }
	if graded then
		check("spark row", L.spark ~= nil)
		table.insert(rows, 4, L.spark)
	else
		check("no spark row", L.spark == nil)
	end
	for i, r in rows do
		check(`row {i} inside`, inside(r, L))
		for j, o in rows do
			if j > i then
				check(`rows {i}/{j} apart`, not HudLayout.overlaps(r, o))
			end
		end
	end
	-- the text rows clear the New! badge (top right) by the gap rule
	local badgeBottom = L.badgeInset + L.badgeHeight
	check("name clear of the New! badge", L.name.y >= badgeBottom + 4 or L.columns == 1)
	-- two columns only on landscape phones
	check("columns", L.columns == (if l.compact and l.w > l.h then 2 else 1))
end

return function(t: any)
	t.test("rev 45 reveal card: fits every frame, bigger, 18 px floor, rows apart, badges clear", function()
		for _, dev in DEVICES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			for _, graded in { true, false } do
				local L = RevealLayout.card(l.w, l.h, l.compact, graded)
				local tag = `{dev.name}{if graded then "" else " (no grade)"}`
				checkCard(function(what: string, ok: boolean)
					t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
				end, L, l, scale, dev, graded)
			end
		end
	end)

	-- Codex audit B7: the card was placed clear of the rail and the touch keep boxes only, so on phones
	-- it covered the Coins pill (a 260 px card on a 280-323 px frame). RevealLayout.place keeps one gap
	-- under the top band (the Coins pill, and the boost row while it shows) on every frame, re-laid
	-- for the height under the band where the full card has no clear spot.
	t.test("audit B7 reveal card: one gap under the Coins pill and the boost row on every frame", function()
		t.expect(type(RevealLayout.place)).toBe("function")
		for _, dev in DEVICES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			for _, boost in { false, true } do
				local bandBottom = if boost then l.chipsTop + l.chipHeight else nil
				for _, graded in { true, false } do
					local L, r, clear, coversBoost = RevealLayout.place(l, graded, bandBottom)
					-- the Coins pill always; the boost row unless the card reports it covers its band
					-- (RevealController then hides the row while the card shows)
					local band = HudLayout.topBand(l, if coversBoost then nil else bandBottom)
					local tag = `{dev.name}{if graded then "" else " (no grade)"}{if boost then " +boost" else ""}`
					local function check(what: string, ok: boolean)
						t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
					end
					check("rect is the card's size", r.w == L.w and r.h == L.h)
					check(
						"inside the safe frame",
						r.x >= RevealLayout.MARGIN - 1e-6
							and r.x + r.w <= l.w - RevealLayout.MARGIN + 1e-6
							and r.y >= RevealLayout.EDGE - 1e-6
							and r.y + r.h <= l.h - RevealLayout.EDGE + 1e-6
					)
					check(
						"band covers the Coins pill",
						band.y <= l.coinsTop and band.y + band.h >= l.coinsTop + l.coinsHeight
					)
					check("a gap under the top band", HudLayout.distance(r, band) >= GAP - 1e-6)
					check("under the band", r.y >= band.y + band.h + GAP - 1e-6)
					check(
						"covers the boost band only when it must",
						coversBoost == (r.y < l.chipsTop + l.chipHeight + GAP - 1e-6)
					)
					if boost and coversBoost then
						-- only where the card cannot keep its rules under the boost row
						check(
							"no room under the boost row",
							l.h - RevealLayout.EDGE - (bandBottom :: number) - GAP < 260
						)
					end
					if clear then
						for name, b in l.rail do
							check(`clear of rail {name}`, HudLayout.distance(r, b) >= GAP - 1e-6)
						end
						for zone, z in l.reserved do
							if zone == "thumbstick" or zone == "jump" then
								check(`clear of {zone}`, HudLayout.distance(r, z) >= GAP - 1e-6)
							end
						end
					end
					checkCard(check, L, l, scale, dev, graded)
				end
			end
		end
	end)

	t.test("rev 45 reveal card: no Spark explainer text", function()
		t.expect(UiText.spark.intro).toBe(nil)
	end)

	-- The reveal still shows rarity alone. The collection now labels the two sizes separately.
	t.test("rev 51 reveal card: no specimen size word", function()
		local PetInfo = require(Shared.Logic.PetInfo) :: any
		t.expect(UiText.collection.sizeWords).toBe(nil)
		t.expect(UiText.collection.sizeLine).toBe(nil)
		t.expect(UiText.collection.stat.size).toBe("This pet's size")
		t.expect(UiText.collection.stat.speciesSize).toBe("Species size")
		t.expect(PetInfo.sizeWord).toBe(nil)
		t.expect(PetInfo.sizeText).toBe(nil)
	end)
end
