--!strict
-- SHP-02 / R16. Run in a dedicated Lune process. No service or price lookups.
local env = require("./lune_env")
local services = env.services
local players = services.Players
local server = services.ServerScriptService.Server
local shared = services.ReplicatedStorage.Shared
local join
players.PlayerAdded = {
	Connect = function(_, fn)
		join = fn
	end,
}
services.MarketplaceService = { PromptGamePassPurchaseFinished = { Connect = function() end } }
services.PolicyService = {
	GetPolicyInfoForPlayerAsync = function(_, player)
		if player.pause then
			return coroutine.yield()
		end
		if player.left then
			players.PlayerRemoving:Fire(player)
		end
		return player.info
	end,
}
env.globals.task = {
	spawn = function(fn, ...)
		fn(...)
	end,
}
env.globals.require = function(node)
	return if node == server.Data.PlayerData then {} else env.require(node)
end
local Perks = env.require(server.Systems.Perks)
local Products = env.require(shared.Products)
local Purchase = env.require(shared.Logic.PurchaseLogic)
local Shop = env.require(shared.Logic.ShopLogic)
local Voucher = env.require(shared.Logic.VoucherLogic)
local changes = 0
Perks.onChanged(function()
	changes += 1
end)
Perks.start()
local failures = {}
local allowed = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
local function check(name, info, restricted, paidTrading, left)
	local player = { Name = name, info = info, left = left }
	local before = changes
	assert(Perks.policy(player).restrictedRandom, "unknown policy allowed speed products")
	join(player)
	local policy = Perks.policy(player)
	local prompts, cards, redemptions = 0, 0, 0
	for i, key in { "wideBeam", "doubleHeat", "twinBeam", "heatRush" } do
		local offer = table.clone(Products.byKey[key])
		offer.id = 9000 + i -- In-memory copies only, never prompt a purchase.
		local context = { restricted = policy.restrictedRandom, now = 1000 }
		local card = Shop.card(offer, context)
		if card.enabled then
			cards += 1
		elseif card.button ~= nil or card.note ~= "Not available for your account" then
			error(`{name} {key} wrong restricted card`)
		end
		if not Purchase.promptRefusal(offer, context) then
			prompts += 1
		end
		local profile = { vouchers = { [key] = 1 }, voucherStats = { used = {} }, boosts = {}, unlocks = {} }
		if Voucher.check(profile, key, context) then
			redemptions += 1
		end
	end
	local count = if restricted then 0 else 4
	local notified = changes - before
	local ok = prompts == count
		and cards == count
		and redemptions == count
		and policy.paidTrading == paidTrading
		and notified == (if left then 0 else 1)
	print(
		`{if ok then "ok" else "FAIL"} {name} buy={prompts} cards={cards} use={redemptions} trade={policy.paidTrading} changes={notified}`
	)
	if not ok then
		table.insert(failures, name)
	end
end
check("explicit allow", allowed, false, true)
check("explicit restriction", { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = true }, true, true)
check("missing flag", {}, true, false)
check("wrong type", { ArePaidRandomItemsRestricted = "false", IsPaidItemTradingAllowed = 1 }, true, false)
check("left before response", allowed, true, false, true)
assert(#failures == 0, `unexpected policy in {table.concat(failures, ", ")}`)

-- A delayed answer from an earlier load cannot loosen the new load's policy.
local reloaded = { Name = "reloaded", info = allowed, pause = false }
join(reloaded)
assert(not Perks.policy(reloaded).restrictedRandom, "initial load blocked")
reloaded.pause = true
local delayed = coroutine.create(join)
assert(coroutine.resume(delayed, reloaded))
assert(
	coroutine.status(delayed) == "suspended" and Perks.policy(reloaded).restrictedRandom,
	"reload kept old permission"
)
reloaded.pause = false
reloaded.info = { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = false }
join(reloaded)
local before = changes
assert(coroutine.resume(delayed, allowed))
local latest = Perks.policy(reloaded)
assert(latest.restrictedRandom and not latest.paidTrading and changes == before, "old lookup won")
print("ok reloaded while lookup pending")
