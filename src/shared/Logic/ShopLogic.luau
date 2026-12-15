--!strict
-- Pure shop rules for the client (GAME_SPEC §8 Shop, §9, §10, R16; SHP-02, SHP-03). No Instances and
-- no services: Controllers/ShopController draws what these functions return, tests/Shop.spec checks
-- them offline. The server decides every purchase (Systems/Purchases.prompt, the receipts) and every
-- VIP reward (Systems/VipDaily); a card here is only what the player sees before asking.
--
-- * Cards: one per offer in SECTIONS order, with the exact effect text from shared/Products and a
--   state line. Restricted accounts (R16, `policy.restrictedRandom`, true while unknown) see every
--   rate-boost offer as "Not available for your account" with no button, so no prompt can be asked
--   for. Prices are the platform's live prices (R9: GetProductInfoAsync on the client), never typed.
-- * Contextual offers: no shop offer appears inside another panel or as a pop-up chip (spec rev 128
--   removed the Starter Pack chip after the first zone unlock with the Starter Pack itself); the locked
--   pedestals and the festival kiosk open the Shop at their card.
-- * Spec rev 128 (owner 2026-12-06: "we do not sell pets"): no card sells a pet or a pet outcome (the
--   Starter Pack and Thaw Charge are retired, shared/Products).
-- * Amounts shown exactly: VIP daily and coin packs are rounded to 2 significant digits by the server
--   (DailyLogic.nice), so the short number on the card is the amount paid.

local Products = require(script.Parent.Parent.Products)
local Format = require(script.Parent.Parent.Format)
local UiText = require(script.Parent.Parent.Config.UiText)
local Modifiers = require(script.Parent.Parent.Config.Modifiers)
local PurchaseLogic = require(script.Parent.PurchaseLogic)
local DailyLogic = require(script.Parent.DailyLogic)
local ActivityLogic = require(script.Parent.ActivityLogic)

local ShopLogic = {}

local S = UiText.shop

-- Shop order.
export type Section = { id: string, header: string?, keys: { string } }
ShopLogic.SECTIONS = {
	{
		id = "passes",
		header = S.passes,
		keys = { "wideBeam", "doubleHeat", "twinBeam", "doubleCoins", "exhibitPlus", "vip" },
	},
	{ id = "boosts", header = S.boosts, keys = { "heatRush", "incomeRush", "festival" } },
	{ id = "coins", header = S.coins, keys = { "coinsS", "coinsM", "coinsL" } },
} :: { Section }

-- The card badge's icon (UI/Kit icons).
ShopLogic.ICON = {
	wideBeam = "Heat",
	doubleHeat = "Heat",
	twinBeam = "Heat",
	doubleCoins = "Coin",
	exhibitPlus = "Collection",
	vip = "Daily",
	heatRush = "Heat",
	incomeRush = "Coin",
	festival = "Aurora",
	coinsS = "Coin",
	coinsM = "Coin",
	coinsL = "Coin",
} :: { [string]: string }

-- VIP daily (§10): 20 minutes of the steady income, at least 500 Coins, shown exactly.
ShopLogic.VIP_MINUTES = 20
ShopLogic.VIP_MIN_COINS = 500

-- What the client knows when it draws the shop (all from the synced state, except the live prices
-- and the pending flags, which the client keeps).
export type Context = {
	now: number, -- server time (s)
	restricted: boolean, -- state.policy.restrictedRandom
	perks: { [string]: any }?, -- state.perks (pass flags)
	oneTime: { [string]: any }?,
	boosts: { [string]: any }?, -- state.boosts (heatUntil, incomeUntil)
	festivalUntil: number?,
	festivalBy: string?,
	vouchers: { [string]: number }?,
	coinPacks: { [string]: number }?, -- the server's current coin pack amounts
	vipLast: number?, -- state.vip.lastDaily
	vipDaily: number?, -- the Coins the next VIP reward pays (server)
	prices: { [string]: number }?, -- live PriceInRobux by offer key
	forSale: { [string]: boolean }?, -- false: the platform says the offer is not for sale
	pending: { [string]: boolean }?, -- a buy or claim was sent and has no answer yet
	coreWarmthUntil: number?, -- COR-02: state.coreWarmthUntil (Core Warmth's end, 0: none; never sold)
	activeUntil: number?, -- spec rev 150 (R8): state.activeUntil (active play's end, 0: none; never sold)
	activeMult: number?, -- spec rev 158: state.activeMult (active play's factor now, under the coin cap)
	-- spec rev 164 (OPS-02): state.liveBoosts, the server-wide live-ops boosts running now
	liveBoosts: { { k: string, m: number, u: number, n: string? } }?,
}

-- A boost chip (spec rev 158: `tip`, the one line shown on hover, tap or gamepad selection).
export type Chip = { id: string, text: string, tip: string? }

export type Card = {
	key: string,
	title: string,
	line: string, -- the exact effect text (Products)
	note: string, -- the state line ("" when there is none)
	button: string?, -- nil: no button (restricted, R16)
	enabled: boolean,
	action: ("buy" | "vipDaily")?,
	paid: boolean, -- the button asks for Robux (vs. a free claim)
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- A name's first `max` characters, "..." added when it was longer (one-line banners and chips).
function ShopLogic.shortName(name: string?, max: number?): string
	local n = if type(name) == "string" then name else ""
	local limit = max or 10 -- fits a 320 px phone card line (tests/Shop.spec layout)
	local len = utf8.len(n)
	if not len or len <= limit then
		return n
	end
	local cut = utf8.offset(n, limit + 1) or (#n + 1)
	return string.sub(n, 1, cut - 1) .. "..."
end

-- Live announcements allow 140 Unicode characters. The same channel carries
-- staff notices, which may be longer. Never cut inside a UTF-8 character.
function ShopLogic.liveNotice(value: any): string?
	if type(value) ~= "string" or value == "" or not utf8.len(value) then
		return nil
	end
	return ShopLogic.shortName(value, 160)
end

-- Seconds until the next UTC day (the VIP reward resets then).
function ShopLogic.untilNextDay(now: number): number
	return (DailyLogic.utcDay(now) + 1) * 86400 - now
end

-- The VIP daily reward for a steady income (Coins per second), as the server pays it.
function ShopLogic.vipAmount(incomePerSecond: number): number
	local ips = if finite(incomePerSecond) and incomePerSecond > 0 then incomePerSecond else 0
	return math.max(ShopLogic.VIP_MIN_COINS, DailyLogic.nice(ShopLogic.VIP_MINUTES * 60 * ips))
end

local function owns(ctx: Context, key: string): boolean
	local perks = ctx.perks
	return perks ~= nil and perks[key] == true
end

-- Whether the offer has a card in the shop now.
function ShopLogic.visible(offer: Products.Offer, ctx: Context): boolean
	if offer.withdrawn then
		return false
	end
	if offer.oneTime then
		local done = ctx.oneTime
		return not (done ~= nil and done[offer.key] == true)
	end
	return true
end

-- Seconds left on the offer's timed effect (Heat Rush, Income Rush, festival), else 0.
function ShopLogic.timeLeft(offer: Products.Offer, ctx: Context): number
	local untilAt: any = nil
	if offer.useKind == "festival" then
		untilAt = ctx.festivalUntil
	elseif offer.useKind == "boost" then
		local field = PurchaseLogic.BOOST_FIELD[offer.key]
		local boosts = ctx.boosts
		untilAt = if field and boosts then boosts[field] else nil
	end
	if not finite(untilAt) then
		return 0
	end
	return math.max(0, math.floor(untilAt - ctx.now))
end

-- The state line under the effect text.
local function note(offer: Products.Offer, ctx: Context): string
	if offer.useKind == "coins" then
		local packs = ctx.coinPacks
		local n = if packs then packs[offer.key] else nil
		return if finite(n) then string.format(S.gives, Format.coins(n :: number)) else ""
	elseif offer.useKind == "boost" then
		local left = ShopLogic.timeLeft(offer, ctx)
		return if left > 0 then string.format(S.active, Format.duration(left)) else ""
	elseif offer.useKind == "festival" then
		local left = ShopLogic.timeLeft(offer, ctx)
		if left <= 0 then
			return ""
		end
		return string.format(S.festivalBy, ShopLogic.shortName(ctx.festivalBy), Format.duration(left))
	end
	return ""
end

-- One offer's card. The order of the checks is the player's view: restricted first (R16, even before
-- an id exists), then what they own, then what cannot be bought yet, then the buy button.
function ShopLogic.card(offer: Products.Offer, ctx: Context): Card
	local c: Card = {
		key = offer.key,
		title = offer.name,
		line = offer.effect,
		note = note(offer, ctx),
		button = nil,
		enabled = false,
		action = nil,
		paid = true,
	}
	if offer.rateBoost and ctx.restricted then
		c.note = UiText.reason.restricted -- "Not available for your account"; no button, no prompt
		return c
	end
	local pending = ctx.pending ~= nil and ctx.pending[offer.key] == true
	if offer.useKind == "unlock" and owns(ctx, offer.key) then
		if offer.key == "vip" then
			-- the VIP daily reward is claimed here (SHP-03); the server checks the pass and the day
			c.paid = false
			c.action = "vipDaily"
			local last = if finite(ctx.vipLast) then ctx.vipLast :: number else 0
			if DailyLogic.canClaim(last, ctx.now) then
				local n = if finite(ctx.vipDaily) then ctx.vipDaily :: number else ShopLogic.VIP_MIN_COINS
				c.note = string.format(S.vipReward, Format.coins(n))
				c.button = if pending then S.wait else S.claim
				c.enabled = not pending
			else
				c.note = string.format(S.vipNext, Format.duration(ShopLogic.untilNextDay(ctx.now)))
				c.button = S.claimed
			end
			return c
		end
		c.note = S.owned
	end
	local forSale = ctx.forSale
	if Products.isPlaceholder(offer) or (forSale ~= nil and forSale[offer.key] == false) then
		c.button = S.soon
		return c
	end
	if offer.oneTime and ctx.oneTime ~= nil and ctx.oneTime[offer.key] == true then
		c.note = S.owned
	end
	if pending then
		c.button = S.wait
		return c
	end
	if ctx.vouchers and (ctx.vouchers[offer.key] or 0) >= 999 then
		c.button = S.max
		return c
	end
	local prices = ctx.prices
	local price = if prices then prices[offer.key] else nil
	c.button = if finite(price) then string.format(S.price, math.floor(price :: number)) else S.buy
	c.enabled = true
	c.action = "buy"
	return c
end

-- Every visible card in shop order, with the section headers between them.
export type Row = { header: string?, card: Card? }
function ShopLogic.rows(ctx: Context): { Row }
	local out: { Row } = {}
	for _, section in ShopLogic.SECTIONS do
		local cards: { Card } = {}
		for _, key in section.keys do
			local offer = Products.byKey[key]
			if offer and ShopLogic.visible(offer, ctx) then
				table.insert(cards, ShopLogic.card(offer, ctx))
			end
		end
		if #cards > 0 then
			if section.header then
				table.insert(out, { header = section.header })
			end
			for _, card in cards do
				table.insert(out, { card = card })
			end
		end
	end
	return out
end

-- Contextual offers -------------------------------------------------------------------------------

-- No shop offer appears inside another panel (owner, 2026-12-04, on pass cards in Upgrades: "what are
-- these, why are they here"). Passes live in the Shop panel; the only contextual surfaces are the
-- locked pedestals' Shop prompts and the festival kiosk prompt (spec rev 128: the Starter Pack chip is
-- gone with the Starter Pack).

-- The pass a locked exhibit pedestal names (ExhibitLogic slot state -> offer key): its "Shop" prompt
-- opens the Shop at that card (offers next to the locked slots).
ShopLogic.LOCK_OFFER = { pass = "exhibitPlus", vip = "vip" } :: { [string]: string }

-- Boost chips under the Coins pill (Heat Rush, Income Rush, the festival banner naming the buyer),
-- each "Name m:ss"; empty when none runs.
-- Spec rev 158 (owner 2026-12-09: "I don't understand what it gives"): the Config/Modifiers entry whose
-- multiplier each boost chip's tip names (the number the server applies; never typed twice). Active play
-- reads ActivityLogic (its factor is not a modifier, R8).
ShopLogic.TIP_MODIFIER = {
	heatRush = "heatRush",
	incomeRush = "incomeRush",
	festival = "festival",
	coreWarmth = "coreWarmth",
} :: { [string]: string }

-- A multiplier as a tip writes it: at most two decimals, no trailing zeros ("2", "1.2", "1.25").
function ShopLogic.multText(m: number): string
	local text = string.format("%.2f", m)
	text = (string.gsub(text, "0+$", ""))
	text = (string.gsub(text, "%.$", ""))
	return text
end

local function modifierMult(id: string): number?
	for _, m in Modifiers.list do
		if m.id == id then
			return m.mult
		end
	end
	return nil
end

-- The one-line tip of the boost chip `id` (UiText.boostTip with the applied multiplier); nil when unknown.
-- Active play shows the factor the server applies now (`ctx.activeMult`: less than ActivityLogic.MULT
-- near the x6 coin cap), else MULT.
function ShopLogic.boostTip(id: string, ctx: Context?): string?
	local fmt = UiText.boostTip[id]
	if fmt == nil then
		return nil
	end
	local mult: number?
	if id == "active" then
		local now = if ctx then ctx.activeMult else nil
		mult = if finite(now) and (now :: number) > 1 then now else ActivityLogic.MULT
	else
		local key = ShopLogic.TIP_MODIFIER[id]
		mult = if key then modifierMult(key) else nil
	end
	if not finite(mult) or (mult :: number) <= 0 then
		return nil
	end
	return string.format(fmt, ShopLogic.multText(mult :: number))
end

function ShopLogic.boostChips(ctx: Context): { Chip }
	local out: { Chip } = {}
	local heat = ShopLogic.timeLeft(Products.byKey.heatRush, ctx)
	if heat > 0 then
		table.insert(out, { id = "heatRush", text = string.format(S.chipHeat, Format.duration(heat)) })
	end
	local income = ShopLogic.timeLeft(Products.byKey.incomeRush, ctx)
	if income > 0 then
		table.insert(out, { id = "incomeRush", text = string.format(S.chipIncome, Format.duration(income)) })
	end
	local fest = ShopLogic.timeLeft(Products.byKey.festival, ctx)
	if fest > 0 then
		table.insert(out, {
			id = "festival",
			text = string.format(S.chipFestival, ShopLogic.shortName(ctx.festivalBy), Format.duration(fest)),
		})
	end
	-- COR-02 (R12 rev 147 (f)): Core Warmth after a Core Ice reward, its own chip (earned, never an offer)
	local warmthAt = ctx.coreWarmthUntil
	if finite(warmthAt) then
		local warmth = math.max(0, math.floor((warmthAt :: number) - ctx.now))
		if warmth > 0 then
			table.insert(out, {
				id = "coreWarmth",
				text = string.format(UiText.coreIce.warmth, Format.duration(warmth)),
			})
		end
	end
	-- Spec rev 150 (R8): active play after the player's own catch, its own chip with no timer and no number
	-- (owner 2026-12-08: minimal text; a catch refreshes it, so a countdown would only flicker)
	local activeAt = ctx.activeUntil
	if finite(activeAt) and (activeAt :: number) > ctx.now then
		table.insert(out, { id = "active", text = UiText.activity.chip })
	end
	-- spec rev 158: each chip's one-line tip
	for _, c in out do
		c.tip = ShopLogic.boostTip(c.id, ctx)
	end
	-- spec rev 164 (OPS-02): live-ops boosts (server-wide), each with its own chip and tip
	for _, chip in ShopLogic.liveChips(ctx) do
		table.insert(out, chip)
	end
	return out
end

-- Spec rev 164 (OPS-02): the chips of the server-wide live-ops boosts running now ("Coins x2 14:59" or the
-- boost's short name), with the tip naming the effect; boosts that ended show nothing.
function ShopLogic.liveChips(ctx: Context): { Chip }
	local out: { Chip } = {}
	local list = ctx.liveBoosts
	if type(list) ~= "table" then
		return out
	end
	local L = UiText.liveOps
	for _, b in list do
		if type(b) == "table" and type(b.k) == "string" and finite(b.m) and finite(b.u) then
			local left = math.max(0, math.floor(b.u - ctx.now))
			local fmt = L.chip[b.k]
			local tipFmt = L.tip[b.k]
			if left > 0 and fmt and tipFmt then
				local mult = ShopLogic.multText(b.m)
				local text = if type(b.n) == "string" and b.n ~= ""
					then string.format(L.named, b.n, Format.duration(left))
					else string.format(fmt, mult, Format.duration(left))
				table.insert(out, { id = `live_{b.k}`, text = text, tip = string.format(tipFmt, mult) })
			end
		end
	end
	return out
end

return ShopLogic
