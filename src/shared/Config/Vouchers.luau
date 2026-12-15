--!strict
-- R48 item definitions. No paid ids, price data or entitlement checks in item stacks.
local Products = require(script.Parent.Parent.Products)

local Vouchers = {
	MAX_STACK = 999, -- prompt limit only
	TRADE_MAX = 99,
	TRADE_HOLD_SECONDS = 86400,
	FRESH_TRADE_SECONDS = 86400,
	PRICE_LEVEL_GATE = true,
	PRICE_LEVEL_TOLERANCE = 0,
}

export type Definition = {
	key: string,
	name: string,
	effect: string,
	kind: string,
	rateBoost: boolean,
	minutes: number?,
	field: string?,
	earnedOnly: boolean?,
}

local list: { Definition } = {}
local byKey: { [string]: Definition } = {}
local rushByMinutes: { [number]: string } = {}

local function register(definition: Definition)
	assert(not byKey[definition.key], "duplicate item type")
	byKey[definition.key] = definition
	table.insert(list, definition)
end

for _, offer in Products.list do
	local kind = offer.useKind or "unlock"
	register({
		key = offer.key,
		name = offer.name,
		effect = offer.effect,
		kind = kind,
		rateBoost = offer.rateBoost,
		minutes = offer.minutes,
		field = if offer.key == "heatRush" then "heatUntil" elseif offer.key == "incomeRush" then "incomeUntil" else nil,
	})
	if offer.key == "incomeRush" then
		for _, minutes in { 10, 15 } do
			local key = `incomeRush{minutes}`
			rushByMinutes[minutes] = key
			register({
				key = key,
				name = `Income Rush {minutes} min`,
				effect = `Up to x2 income for {minutes} min | x24 total cap.`,
				kind = "boost",
				rateBoost = false,
				field = "incomeUntil",
				minutes = minutes,
				earnedOnly = true,
			})
		end
	end
end

Vouchers.list = list
Vouchers.byKey = byKey
Vouchers.rushByMinutes = rushByMinutes
return Vouchers
