--!strict
-- R48: placeholders only. Each developer product delivers one paid voucher.
export type GrantKind = "voucher"

export type Offer = {
	key: string,
	kind: "pass" | "product",
	id: number, -- pass TargetId or developer product id; 0 = placeholder (not registered yet)
	price: number,
	name: string,
	effect: string, -- exact player-facing effect text
	rateBoost: boolean, -- raises thaw speed: blocked for ArePaidRandomItemsRestricted players (R16)
	useKind: string?,
	withdrawn: boolean?,
	grant: GrantKind?, -- developer products: the Systems/Purchases grant handler that delivers it
	oneTime: boolean?,
	minutes: number?,
	unlisted: boolean?, -- not shown on store surfaces outside the game (owner setting)
}

local Products = {}

-- The id a not-yet-registered offer carries. Any id that is not a positive whole number counts as a
-- placeholder too.
Products.PLACEHOLDER_ID = 0

Products.list = {
	{
		key = "wideBeam",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 79,
		name = "Wide Beam",
		effect = "Every thaw line melts 40% faster. Forever.",
		rateBoost = true,
		unlisted = true,
	},
	{
		key = "doubleCoins",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 149,
		name = "Double Coins",
		effect = "x2 Coins from thawing, exhibit income and Core Ice. Forever.",
		rateBoost = false,
	},
	{
		key = "exhibitPlus",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 199,
		name = "Exhibit +3",
		effect = "+3 exhibit slots that earn income. Forever.",
		rateBoost = false,
	},
	{
		key = "doubleHeat",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 249,
		name = "Double Heat",
		effect = "x2 thaw speed on every block. Forever.",
		rateBoost = true,
		unlisted = true,
	},
	{
		key = "twinBeam",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 349,
		name = "Twin Beam",
		effect = "Heats the next seam at the same time as the one you trace. Forever.",
		rateBoost = true,
		unlisted = true,
	},
	{
		key = "vip",
		kind = "product",
		grant = "voucher",
		useKind = "unlock",
		id = 0, -- TODO(owner): product id
		price = 399,
		name = "VIP",
		effect = "+1 exhibit slot, a daily VIP reward (20 min of your income, at least 500 Coins) and a gold nameplate.",
		rateBoost = false,
	},
	{
		key = "heatRush",
		kind = "product",
		id = 0, -- TODO(owner): developer product id
		price = 39,
		name = "Heat Rush",
		effect = "x2 thaw speed for 15 minutes. Using another adds 15 minutes.",
		rateBoost = true,
		unlisted = true,
		grant = "voucher",
		useKind = "boost",
		minutes = 15,
	},
	{
		key = "incomeRush",
		kind = "product",
		id = 0, -- TODO(owner): developer product id
		price = 59,
		name = "Income Rush",
		effect = "Up to x2 income for 30 min | x24 total cap. Each use adds 30 min.",
		rateBoost = false,
		grant = "voucher",
		useKind = "boost",
		minutes = 30,
	},
	{
		key = "coinsS",
		withdrawn = true, -- Redemption and receipt recovery only.
		kind = "product",
		id = 0,
		price = 29,
		name = "Coin Pouch",
		effect = "Coins equal to 5 minutes of your exhibit income.",
		rateBoost = false,
		grant = "voucher",
		useKind = "coins",
		minutes = 5,
	},
	{
		key = "coinsM",
		withdrawn = true, -- Redemption and receipt recovery only.
		kind = "product",
		id = 0,
		price = 99,
		name = "Coin Chest",
		effect = "Coins equal to 20 minutes of your exhibit income.",
		rateBoost = false,
		grant = "voucher",
		useKind = "coins",
		minutes = 20,
	},
	{
		key = "coinsL",
		withdrawn = true, -- Redemption and receipt recovery only.
		kind = "product",
		id = 0,
		price = 299,
		name = "Coin Vault",
		effect = "Coins equal to 75 minutes of your exhibit income.",
		rateBoost = false,
		grant = "voucher",
		useKind = "coins",
		minutes = 75,
	},
	{
		key = "festival",
		kind = "product",
		id = 0, -- TODO(owner): developer product id
		price = 149,
		name = "Thaw Festival",
		effect = "x2 Coins for everyone in this server for 15 minutes. Using another adds 15 minutes.",
		rateBoost = false,
		grant = "voucher",
		useKind = "festival",
		minutes = 15,
	},
} :: { Offer }

local function registeredId(id: any): boolean
	return type(id) == "number" and id > 0 and id < math.huge and math.floor(id) == id
end

-- True until the offer has a finite positive whole id.
function Products.isPlaceholder(offer: Offer): boolean
	return not registeredId(offer.id)
end

-- Offers still waiting for their Roblox id (release blockers).
function Products.placeholders(): { Offer }
	local out = {}
	for _, o in Products.list do
		if not o.withdrawn and Products.isPlaceholder(o) then
			table.insert(out, o)
		end
	end
	return out
end

-- Lookups by registered id only: a placeholder id never resolves to an offer.
Products.byKey = {} :: { [string]: Offer }
Products.byProductId = {} :: { [number]: Offer }
Products.byPassId = {} :: { [number]: Offer }
for _, o in Products.list do
	Products.byKey[o.key] = o
	if not Products.isPlaceholder(o) then
		if o.kind == "pass" then
			assert(Products.byPassId[o.id] == nil, "duplicate registered ID in byPassId")
			Products.byPassId[o.id] = o
		else
			assert(Products.byProductId[o.id] == nil, "duplicate registered ID in byProductId")
			Products.byProductId[o.id] = o
		end
	end
end

function Products.offerForProduct(productId: any): Offer?
	return if type(productId) == "number" then Products.byProductId[productId] else nil
end

function Products.offerForPass(passId: any): Offer?
	return if type(passId) == "number" then Products.byPassId[passId] else nil
end

-- Coin pack minimums (x best unlocked zone base income), GAME_SPEC §10.
Products.COIN_PACK_MIN = { coinsS = 400, coinsM = 2000, coinsL = 9000 } :: { [string]: number }

-- Retired developer products (spec rev 128): no longer offered anywhere and never granted. They stay
-- listed only so a receipt that still arrives for one (a purchase made before the update, a store
-- surface outside the game, a client that prompts the id itself) is resolved once, records its
-- PurchaseId and grants nothing (Systems/Receipts). Their keys are never Products.byKey keys; a pending
-- grant saved under one is dropped at load (Data/Migrate, PurchaseLogic.dropRetired).
--
-- TODO(owner): if either product was created on Roblox, paste its developer product id here (a
-- placeholder id resolves nothing: such a receipt stays unresolved and is offered again at every join)
-- and take the product off sale or archive it in the Creator Dashboard (agents make no external writes).
export type Retired = { key: string, kind: "product", id: number, name: string }

Products.retired = {
	{ key = "starter", kind = "product", id = 0, name = "Starter Pack" }, -- was 99 R$: Sunpatch Lynx (Bound) + Heat Gun
	{ key = "charge", kind = "product", id = 0, name = "Thaw Charge" }, -- was 49 R$: crack the aimed block (Bound)
} :: { Retired }

Products.retiredByKey = {} :: { [string]: Retired }
Products.retiredByProductId = {} :: { [number]: Retired }
for _, r in Products.retired do
	assert(Products.byKey[r.key] == nil, `retired product {r.key} is still offered`)
	Products.retiredByKey[r.key] = r
	local id = r.id
	if registeredId(id) then
		assert(Products.byProductId[id] == nil, `retired product {r.key} shares an id with an offer`)
		assert(Products.retiredByProductId[id] == nil, "duplicate registered ID in retiredByProductId")
		Products.retiredByProductId[id] = r
	end
end

function Products.retiredForProduct(productId: any): Retired?
	return if type(productId) == "number" then Products.retiredByProductId[productId] else nil
end

Products.legacyPasses = {} :: { Offer }
Products.legacyByKey = {} :: { [string]: Offer }
for _, pass in Products.legacyPasses do
	if pass.kind == "pass" and not Products.isPlaceholder(pass) then
		Products.legacyByKey[pass.key] = pass
		assert(Products.byPassId[pass.id] == nil, "duplicate registered ID in byPassId")
		Products.byPassId[pass.id] = pass
	end
end
return Products
