--!strict
-- Regression for QLT-03 / SHP-01. Local synthetic receipts only. No Roblox services or writes.
local modules = require("../../../tools/sim/lune_env")
local shared = modules.game:GetService("ReplicatedStorage").Shared
local server = modules.game:GetService("ServerScriptService").Server
local Receipts = modules.require(server.Systems.Receipts)
local Purchase = modules.require(shared.Logic.PurchaseLogic)
local Voucher = modules.require(shared.Logic.VoucherLogic)
local Products = modules.require(shared.Products)
local user = -331
local active = 11
local productIds: { [string]: number } = { starter = 21, charge = 22, active = active }
local offers: { [number]: any } = { [active] = Products.byKey.festival }
local retired: { [number]: any } = { [21] = Products.retiredByKey.starter, [22] = Products.retiredByKey.charge }

local function inspect(n: number, key: string, fault: string): number
	local now = os.time() - 30 * 86400
	local issue = ""
	local saved: any = {}
	local profile: any = {
		purchases = {},
		pendingGrants = {},
		vouchers = {},
		voucherStats = { bought = {} },
		voucherHolds = {},
	}
	local totals = 0
	local env = {
		now = function()
			return now
		end,
		offerForProduct = function(id: number)
			return offers[id]
		end,
		retiredForProduct = function(id: number)
			return retired[id]
		end,
		playerFor = function(id: number)
			return if id == user then { UserId = user } else nil
		end,
		profileFor = function()
			return profile
		end,
		save = function(_: any, confirm: (any) -> boolean)
			if issue == "refuse" then
				return false
			end
			if issue == "throw" then
				error("simulated store failure")
			end
			if issue == "stale" then
				return confirm(saved)
			end
			saved = { purchases = table.clone(profile.purchases) }
			return confirm(saved)
		end,
		handlers = {
			voucher = {
				apply = function(_: any, p: any, offer: any, entry: any)
					return Voucher.purchase(p, offer.key, entry.at)
				end,
			},
		},
		log = function() end,
	}
	local function send(index: number, product: number)
		now += 6000
		return Receipts.process({ PlayerId = user, PurchaseId = `fixture-{index}`, ProductId = product }, env)
	end
	for index = 1, n do
		local decision, why = send(index, active)
		assert(decision == "PurchaseGranted" and why == "granted", why)
	end
	local oldest = "fixture-1"
	assert(
		profile.vouchers.festival == n and profile.voucherStats.bought.festival == n and saved.purchases[oldest],
		"initial grant series"
	)
	issue = fault
	local denied, why = send(n + 1, productIds[key])
	-- since the same-timestamp fix a full ledger refuses before any save ("ledger full")
	local refusal = if n >= Purchase.MAX_RECEIPTS then "ledger full" else "save failed"
	assert(denied == "NotProcessedYet" and why == refusal, why)
	assert(
		profile.purchases[`fixture-{n + 1}`] == nil and next(profile.pendingGrants) == nil,
		"new receipt survived failed save"
	)
	assert(profile.vouchers.festival == n and saved.purchases[oldest], "failed write changed stored receipts or goods")
	for _ in profile.purchases do
		totals += 1
	end
	local retained = profile.purchases[oldest] == saved.purchases[oldest]
	issue = ""
	local decision, result = send(1, active)
	assert(decision == "PurchaseGranted", "valid redelivery refused")
	print(
		`{key} {fault} | saved {n}, memory {totals}, oldest {retained}, replay {result}, festival {profile.vouchers.festival}, bought {profile.voucherStats.bought.festival}`
	)
	return if retained
			and result == "duplicate"
			and profile.vouchers.festival == n
			and profile.voucherStats.bought.festival == n
		then 0
		else 1
end

local failures = 0
for _, n in { Purchase.MAX_RECEIPTS - 1, Purchase.MAX_RECEIPTS } do
	for _, key in { "starter", "charge", "active" } do
		for _, fault in { "refuse", "throw", "stale" } do
			failures += inspect(n, key, fault)
		end
	end
end
assert(failures == 0, `{failures} cases lost an earlier receipt on an unconfirmed save`)
