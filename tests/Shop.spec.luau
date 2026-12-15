--!strict
-- SHP-02 / SHP-03 unit tests (no Play needed): the shop cards (Logic/ShopLogic), the R16 restricted
-- view, the boost chips and festival banner, the VIP daily amount, exact coin pack amounts, and every
-- shop card on the 13 HUD device frames.
-- SHP-02-AC1 (restricted policy): Wide Beam, Double Heat, Twin Beam and Heat Rush read "Not available
-- for your account" with no button (no prompt can be asked for). Spec rev 128 removed the Starter
-- Pack (its card and the chip after the first zone unlock) and Thaw Charge: no offer sells a pet.
-- SHP-02-AC2 (unit half): every visible buy button belongs to its own offer, whose id is the one the
-- server prompts (ShopEngine.spec checks the server prompt; the real ids are the owner's, SHP-01-AC2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Products = require(Shared:WaitForChild("Products")) :: any
local Format = require(Shared:WaitForChild("Format")) :: any
local UiText = require(Shared.Config:WaitForChild("UiText")) :: any
local Biomes = require(Shared.Config:WaitForChild("Biomes")) :: any
local ShopLogic = require(Shared.Logic:WaitForChild("ShopLogic")) :: any
local PurchaseLogic = require(Shared.Logic:WaitForChild("PurchaseLogic")) :: any
local UpgradesLayout = require(Shared.Logic:WaitForChild("UpgradesLayout")) :: any
local UpgradeLogic = require(Shared.Logic:WaitForChild("UpgradeLogic")) :: any
local HudLayout = require(Shared.Logic:WaitForChild("HudLayout")) :: any
local UiSizes = require(Shared.Logic:WaitForChild("UiSizes")) :: any

local EPS = 1e-6
local NOW = 20833 * 86400 + 3600 * 5 -- 05:00 UTC on 2027-01-15
local R16_KEYS = { "wideBeam", "doubleHeat", "twinBeam", "heatRush" }
local S = UiText.shop

-- HUD device frames (safe frames in Play, as tests/UiSizes.spec, tests/Fol02.spec).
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

local function ctx(fields: { [string]: any }?): any
	local c: { [string]: any } = {
		now = NOW,
		restricted = false,
		perks = {},
		oneTime = {},
		boosts = { heatUntil = 0, incomeUntil = 0 },
		festivalUntil = 0,
		festivalBy = "",
		coinPacks = {},
		vipLast = 0,
		vipDaily = nil,
		prices = {},
		forSale = {},
		pending = {},
	}
	if fields then
		for k, v in fields do
			c[k] = v
		end
	end
	return c
end

-- Runs `fn` with every offer given a registered-looking id (the shipped config has placeholders only).
local function withIds(fn: (ids: { [string]: number }) -> ())
	local saved: { [string]: number } = {}
	local ids: { [string]: number } = {}
	for i, o in Products.list do
		saved[o.key] = o.id
		o.id = 1_000_000 + i
		ids[o.key] = o.id
	end
	local ok: boolean, err: any = pcall(fn :: any, ids)
	for _, o in Products.list do
		o.id = saved[o.key]
	end
	if not ok then
		error(err, 0)
	end
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w - EPS and b.x < a.x + a.w - EPS and a.y < b.y + b.h - EPS and b.y < a.y + a.h - EPS
end

local function wordsFit(text: string, size: number, width: number, display: boolean): boolean
	local cw = (if display then 0.6 else 0.55) * size
	for _, word in string.split(text, " ") do
		if (utf8.len(word) or #word) * cw > width + EPS then
			return false
		end
	end
	return true
end

-- The number a short Coins text stands for ("41K" -> 41000, "1,200" -> 1200).
local MULT = { K = 1e3, M = 1e6, B = 1e9, T = 1e12, Qa = 1e15, Qi = 1e18 }
local function parseCoins(text: string): number
	local digits, suffix = string.match(text, "^([%d%.,]+)(%a*)$")
	assert(digits, `unparsed {text}`)
	local n = tonumber((string.gsub(digits, ",", ""))) :: number
	return if suffix ~= "" then n * MULT[suffix] else n
end

-- The short text stands for exactly `n` (float noise of the parse aside: 4.1 x 1e9 is not 4.1e9).
local function shownExactly(n: number): boolean
	return math.abs(parseCoins(Format.coins(n)) - n) <= 1e-9 * math.max(1, n)
end

return function(t: any)
	-- SHP-02-AC1 ----------------------------------------------------------------------------------
	t.test(
		"SHP-02-AC1 restricted: the four rate-boost offers read 'Not available for your account', no button",
		function()
			t.expect(UiText.reason.restricted).toBe("Not available for your account")
			local function check(c: any, tag: string)
				for _, key in R16_KEYS do
					local card = ShopLogic.card(Products.byKey[key], c)
					t.expect(`{tag} {key} {card.note}`).toBe(`{tag} {key} Not available for your account`)
					t.expect(`{tag} {key} button {tostring(card.button)}`).toBe(`{tag} {key} button nil`)
					t.expect(`{tag} {key} {card.enabled} {tostring(card.action)}`).toBe(`{tag} {key} false nil`)
				end
				-- each of the four has a card in the shop (none hidden), the others keep their buttons
				local seen: { [string]: boolean } = {}
				for _, row in ShopLogic.rows(c) do
					if row.card then
						seen[row.card.key] = true
						if not table.find(R16_KEYS, row.card.key) then
							t.expect(`{tag} {row.card.key} has a button {row.card.button ~= nil}`)
								.toBe(`{tag} {row.card.key} has a button true`)
						end
					end
				end
				for _, key in R16_KEYS do
					t.expect(`{tag} {key} shown {seen[key] == true}`).toBe(`{tag} {key} shown true`)
				end
			end
			-- placeholders (today), registered ids with and without live prices
			check(ctx({ restricted = true }), "placeholder")
			withIds(function()
				check(ctx({ restricted = true, prices = { wideBeam = 79, heatRush = 39 } }), "registered")
				check(ctx({ restricted = true }), "no prices")
			end)
			-- the same offers are buyable when not restricted (registered ids)
			withIds(function()
				for _, key in R16_KEYS do
					local card = ShopLogic.card(Products.byKey[key], ctx())
					t.expect(`{key} {card.action}`).toBe(`{key} buy`)
				end
			end)
			-- the server refuses them too (Purchases.prompt -> PurchaseLogic.promptRefusal), placeholder or not
			withIds(function()
				for _, key in R16_KEYS do
					t.expect(PurchaseLogic.promptRefusal(Products.byKey[key], { restricted = true, now = NOW }))
						.toBe("restricted")
				end
			end)
		end
	)

	-- SHP-02-AC2 (unit half) -----------------------------------------------------------------------
	t.test("SHP-02-AC2 unit: every visible buy button is its own offer's, with its live price", function()
		withIds(function(ids)
			local prices: { [string]: number } = {}
			for i, o in Products.list do
				prices[o.key] = 10 * i + 9
			end
			local c = ctx({ prices = prices, coinPacks = { coinsS = 400 } })
			local buttons = 0
			for _, row in ShopLogic.rows(c) do
				local card = row.card
				if card and card.button then
					buttons += 1
					local offer = Products.byKey[card.key]
					t.expect(card.action).toBe("buy")
					t.expect(card.enabled).toBe(true)
					t.expect(card.button).toBe(string.format("R$ %d", prices[card.key]))
					t.expect(card.title).toBe(offer.name)
					t.expect(card.line).toBe(offer.effect)
					t.expect(offer.id).toBe(ids[card.key])
				end
			end
			t.expect(buttons).toBe(9)
		end)
	end)

	t.test("No coin section or packs, even with registered ids and server quotes", function()
		withIds(function()
			local c = ctx({ coinPacks = { coinsS = 400, coinsM = 2000, coinsL = 9000 } })
			for _, row in ShopLogic.rows(c) do
				t.expect(row.header == S.coins).toBe(false)
				if row.card then
					t.expect(Products.byKey[row.card.key].useKind == "coins").toBe(false)
				end
			end
			for _, key in { "coinsS", "coinsM", "coinsL" } do
				local offer = Products.byKey[key]
				t.expect(ShopLogic.visible(offer, c)).toBe(false)
				t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false, now = NOW })).toBe("unavailable")
			end
		end)
	end)

	-- Card states ------------------------------------------------------------------------------
	t.test("cards: placeholder Soon, owned, one-time hidden, pending, Max, Buy without a price", function()
		-- today every id is a placeholder: no card can be bought
		for _, row in ShopLogic.rows(ctx()) do
			if row.card then
				t.expect(`{row.card.key} {row.card.button} {row.card.enabled}`).toBe(`{row.card.key} Soon false`)
			end
		end
		withIds(function()
			local wide = Products.byKey.wideBeam
			t.expect(ShopLogic.card(wide, ctx({ perks = { wideBeam = true } })).note).toBe(S.owned)
			t.expect(ShopLogic.card(wide, ctx({ perks = { wideBeam = true } })).enabled).toBe(true)
			t.expect(ShopLogic.card(wide, ctx({ forSale = { wideBeam = false } })).button).toBe(S.soon)
			t.expect(ShopLogic.card(wide, ctx()).button).toBe(S.buy) -- no live price yet: the prompt shows it
			local heat = Products.byKey.heatRush
			t.expect(ShopLogic.card(heat, ctx({ pending = { heatRush = true } })).button).toBe(S.wait)
			-- Heat Rush with 3 h 50 min stored: 15 more would pass the 4 h cap (R14)
			local full = ctx({ boosts = { heatUntil = NOW + 230 * 60, incomeUntil = 0 } })
			t.expect(ShopLogic.card(heat, full).button).toBe(S.buy)
			t.expect(ShopLogic.card(heat, ctx({ vouchers = { heatRush = 999 } })).button).toBe(S.max)
			t.expect(ShopLogic.card(heat, full).note).toBe("Active: 3h 50m left")
			local some = ctx({ boosts = { heatUntil = NOW + 600, incomeUntil = 0 } })
			t.expect(ShopLogic.card(heat, some).note).toBe("Active: 10:00 left")
			t.expect(ShopLogic.card(heat, some).action).toBe("buy")
			-- a one-time offer is hidden once bought (no shipped offer is one-time since rev 128)
			local once = table.clone(Products.byKey.incomeRush)
			once.oneTime = true
			t.expect(ShopLogic.visible(once, ctx())).toBe(true)
			t.expect(ShopLogic.visible(once, ctx({ oneTime = { incomeRush = true } }))).toBe(false)
			-- festival: the buyer's name and the time left; at the 2 h cap no more
			local fest = Products.byKey.festival
			local on = ctx({ festivalUntil = NOW + 900, festivalBy = "Alex" })
			t.expect(ShopLogic.card(fest, on).note).toBe("Festival by Alex: 15:00 left")
			t.expect(ShopLogic.card(fest, on).action).toBe("buy")
			t.expect(ShopLogic.card(fest, ctx({ festivalUntil = NOW + 7200 - 60 })).button).toBe(S.buy)
			-- a coin pack shows the server's amount
			local pouch = Products.byKey.coinsS
			t.expect(ShopLogic.card(pouch, ctx({ coinPacks = { coinsS = 41000 } })).note).toBe("Gives 41K Coins")
		end)
	end)

	t.test("SHP-03 VIP card: claim the daily reward (free, green), then the time to the next one", function()
		withIds(function()
			local vip = Products.byKey.vip
			local ready = ShopLogic.card(vip, ctx({ perks = { vip = true }, vipDaily = 12000 }))
			t.expect(ready.button).toBe(S.claim)
			t.expect(ready.enabled).toBe(true)
			t.expect(ready.action).toBe("vipDaily")
			t.expect(ready.paid).toBe(false)
			t.expect(ready.note).toBe("Daily reward: 12K Coins")
			local claimed = ShopLogic.card(vip, ctx({ perks = { vip = true }, vipLast = NOW - 60 }))
			t.expect(claimed.button).toBe(S.claimed)
			t.expect(claimed.enabled).toBe(false)
			t.expect(claimed.note).toBe("Next reward in 19h 00m") -- 05:00 UTC now
			local waiting = ShopLogic.card(vip, ctx({ perks = { vip = true }, pending = { vip = true } }))
			t.expect(`{waiting.button} {waiting.enabled}`).toBe(`{S.wait} false`)
			-- yesterday's claim: claimable again
			local yesterday = ShopLogic.card(vip, ctx({ perks = { vip = true }, vipLast = NOW - 86400 }))
			t.expect(yesterday.enabled).toBe(true)
			-- not owned: the pass's buy button
			t.expect(ShopLogic.card(vip, ctx({ prices = { vip = 399 } })).button).toBe("R$ 399")
		end)
	end)

	t.test("SHP-03 VIP amount: 20 min of steady income, at least 500, rounded so it shows exactly", function()
		t.expect(ShopLogic.vipAmount(0)).toBe(500)
		t.expect(ShopLogic.vipAmount(0 / 0)).toBe(500)
		t.expect(ShopLogic.vipAmount(-5)).toBe(500)
		t.expect(ShopLogic.vipAmount(0.3)).toBe(500) -- 360 < 500
		t.expect(ShopLogic.vipAmount(1)).toBe(1200)
		t.expect(ShopLogic.vipAmount(12.34)).toBe(15000) -- 14,808 -> 15K
		t.expect(ShopLogic.vipAmount(math.huge) > 0).toBe(true)
		local rng = Random.new(7)
		for _ = 1, 300 do
			local ips = 10 ^ rng:NextNumber(-1, 12)
			local n = ShopLogic.vipAmount(ips)
			t.expect(`{ips} {Format.coins(n)} {shownExactly(n)}`).toBe(`{ips} {Format.coins(n)} true`)
		end
	end)

	t.test("coin packs: the amount the shop shows is the amount paid (2 significant digits)", function()
		local rng = Random.new(11)
		for _, key in { "coinsS", "coinsM", "coinsL" } do
			local offer = Products.byKey[key]
			for _, b in Biomes.list do
				for _ = 1, 40 do
					local ips = 10 ^ rng:NextNumber(-2, 12)
					local n = PurchaseLogic.coinPackAmount(offer, ips, b.rules.income)
					local shown = Format.coins(n)
					t.expect(n >= Products.COIN_PACK_MIN[key] * b.rules.income).toBe(true)
					t.expect(`{key} {b.id} {ips} {shown} {shownExactly(n)}`).toBe(`{key} {b.id} {ips} {shown} true`)
					-- never less than the spec's minutes of income, rounded half up (at most 5 % under)
					t.expect(n >= 0.95 * (offer.minutes * 60 * ips) - 1).toBe(true)
				end
			end
		end
	end)

	t.test("SHP-02 owner 2026-12-04: no shop offer inside the Upgrades panel; lock pedestals name a pass", function()
		-- "what are these wide beam and double heat, why the hell are they here": Upgrades shows only the
		-- Coin upgrade tracks; passes live in the Shop panel
		t.expect(ShopLogic.upgradeOffers).toBe(nil)
		t.expect((ShopLogic :: any).UPGRADE_GROUPS).toBe(nil)
		t.expect(UiText.shop.faster).toBe(nil)
		t.expect(UiText.shop.moreSlots).toBe(nil)
		-- the Upgrades cards are the Coin tracks, spaced and without ties
		local seen: { [number]: boolean } = {}
		for i, kind in UpgradeLogic.KINDS do
			t.expect(Products.byKey[kind]).toBe(nil)
			local o = UpgradesLayout.cardOrder(i)
			t.expect(seen[o]).toBe(nil)
			seen[o] = true
		end
		-- the contextual surfaces left: the locked pedestals' Shop prompts open real pass cards
		for state, key in ShopLogic.LOCK_OFFER do
			local o = Products.byKey[key]
			t.expect(`{state} {o and o.useKind}`).toBe(`{state} unlock`)
		end
		t.expect(ShopLogic.LOCK_OFFER.pass).toBe("exhibitPlus")
		t.expect(ShopLogic.LOCK_OFFER.vip).toBe("vip")
	end)

	-- Festival banner and boost chips ------------------------------------------------------------
	t.test("SHP-03 banner: the festival chip names the buyer with the real time left; ended chips go", function()
		t.expect(#ShopLogic.boostChips(ctx())).toBe(0)
		local c = ctx({
			boosts = { heatUntil = NOW + 600, incomeUntil = NOW - 1 },
			festivalUntil = NOW + 1800,
			festivalBy = "Alex",
		})
		local chips = ShopLogic.boostChips(c)
		t.expect(#chips).toBe(2)
		t.expect(chips[1].text).toBe("Heat Rush 10:00")
		t.expect(chips[2].text).toBe("Festival by Alex 30:00") -- a second purchase extends to 30 min
		local long = ShopLogic.boostChips(ctx({ festivalUntil = NOW + 900, festivalBy = "AVeryLongDisplayName" }))
		t.expect(long[1].text).toBe("Festival by AVeryLongD... 15:00")
		t.expect(ShopLogic.shortName("Alex")).toBe("Alex")
		t.expect(ShopLogic.shortName("")).toBe("")
		t.expect(ShopLogic.shortName(nil)).toBe("")
		t.expect(string.format(S.festivalStarted, "Alex")).toBe("Alex started a Festival: x2 Coins for everyone!")
	end)

	-- Texts and layout ---------------------------------------------------------------------------
	t.test("offer texts: plain glyphs only (no emoji, symbols above U+2000, middle dots)", function()
		for _, o in Products.list do
			for _, text in { o.name, o.effect } do
				for _, cp in utf8.codes(text) do
					t.expect(`{o.key} U+{string.format("%04X", cp)} ok {cp < 0x2000 and cp ~= 0xB7}`)
						.toBe(`{o.key} U+{string.format("%04X", cp)} ok true`)
				end
			end
		end
	end)

	t.test("layout: every shop card on the 13 HUD frames (48 px buttons, 12 px gaps, words fit)", function()
		local L = UpgradesLayout
		local T = L.TEXT
		for role, size in T do
			t.expect(`{role}:{size >= 18}`).toBe(`{role}:true`)
		end
		t.expect(L.BUTTON_H >= UiSizes.BUTTON and L.BUTTON_W >= UiSizes.BUTTON).toBe(true)
		-- every card in its longest states: live prices, timers, a long festival buyer, restricted, VIP
		local cards: { any } = {}
		withIds(function()
			local prices: { [string]: number } = {}
			for _, o in Products.list do
				prices[o.key] = 9999
			end
			local busy = ctx({
				prices = prices,
				boosts = { heatUntil = NOW + 14000, incomeUntil = NOW + 14000 },
				festivalUntil = NOW + 7000,
				festivalBy = "AVeryLongDisplayName",
				coinPacks = { coinsS = 1.2e15, coinsM = 9.9e17, coinsL = 4.4e17 },
			})
			for _, row in ShopLogic.rows(busy) do
				if row.card then
					table.insert(cards, row.card)
				end
			end
			for _, key in R16_KEYS do
				table.insert(cards, ShopLogic.card(Products.byKey[key], ctx({ restricted = true })))
			end
			table.insert(cards, ShopLogic.card(Products.byKey.vip, ctx({ perks = { vip = true }, vipDaily = 9.9e17 })))
			table.insert(cards, ShopLogic.card(Products.byKey.vip, ctx({ perks = { vip = true }, vipLast = NOW })))
		end)
		for _, dev in DEVICES do
			local check = checker(t, dev.name)
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			local cardW = HudLayout.card(l)
			local width = L.cardWidth(cardW - 2 * UiSizes.PAD)
			local inner = width - 2 * L.PAD
			for _, card in cards do
				local row = L.row(width, { title = card.title, line = card.line, note = card.note }, UiSizes.estimate)
				local tag = `{card.key} "{card.note}"`
				local rects: { [string]: any } =
					{ badge = row.badge, title = row.title, line = row.line, note = row.note }
				if card.button then
					rects.button = row.button
				end
				for name, r in rects do
					check(
						`{tag} {name} inside`,
						r.x >= -EPS and r.y >= -EPS and r.x + r.w <= inner + EPS and r.w > 0 and r.h > 0
					)
					for other, o in rects do
						if other > name then
							check(`{tag} {name} / {other} apart`, not overlaps(r, o))
						end
					end
				end
				check(`{tag} badge gap`, row.title.x - (row.badge.x + row.badge.w) >= L.GAP - EPS)
				if card.button then
					if row.stacked then
						check(`{tag} button under text`, row.button.y - (row.note.y + row.note.h) >= L.GAP - EPS)
					else
						check(`{tag} button gap`, row.button.x - (row.title.x + row.title.w) >= L.GAP - EPS)
					end
					-- the button's text fits on one line (20 px bold, 8 px each side)
					check(`{tag} button text fits`, UiSizes.estimate(card.button, 20, L.BUTTON_W - 16, false) <= 20)
				end
				check(`{tag} line words fit`, wordsFit(card.line, T.line, row.line.w, false))
				check(`{tag} note words fit`, wordsFit(card.note, T.note, row.note.w, false))
				check(`{tag} title words fit`, wordsFit(card.title, T.title, row.title.w, true))
			end
			if not (dev.w < dev.h) then
				check("side by side", not L.stacked(width))
			end
		end
	end)
end
