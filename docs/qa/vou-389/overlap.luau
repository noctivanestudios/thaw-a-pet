--!nocheck
-- Offline service-boundary probes for VOU-04 and INV-01. Run as a standalone Lune process.
local env = require("../../../tools/sim/lune_env")
local server = env.services.ServerScriptService.Server
local shared = env.services.ReplicatedStorage.Shared
local systems = server.Systems
local players = env.services.Players
local profiles, people, waiting, levels, paused, events = {}, {}, {}, {}, {}, {}
local now = 0
local wallTime = os.time()
env.globals.os = table.clone(os)
env.globals.os.time = function()
	return wallTime
end
local function noop() end
local function resume(thread, ...)
	local ok, result = coroutine.resume(thread, ...)
	assert(ok, tostring(result))
	return result
end
env.globals.task = {
	spawn = function(fn, ...)
		local thread = coroutine.create(fn)
		resume(thread, ...)
		return thread
	end,
	wait = coroutine.yield,
	delay = noop,
}
players.PlayerAdded = table.clone(players.PlayerRemoving)
players.PlayerAdded._fns = {}
players.GetPlayerByUserId = function(_, uid)
	return people[uid]
end
env.services.Workspace = {
	GetServerTimeNow = function()
		return os.time()
	end,
}
local prompts = 0
local market = {
	PromptGamePassPurchaseFinished = { Connect = noop },
	PromptProductPurchaseFinished = { Connect = noop },
	PromptProductPurchase = function()
		prompts += 1
	end,
	GetUsersPriceLevelsAsync = function(_, ids)
		local id = ids[1]
		local level = levels[id]
		if level == nil then
			waiting[id] = coroutine.running()
			level = coroutine.yield()
		end
		return if type(level) == "table" then level else { { UserId = id, PriceLevel = level } }
	end,
}
env.services.MarketplaceService = market
env.services.PolicyService = {
	GetPolicyInfoForPlayerAsync = function(_, player)
		waiting[player] = coroutine.running()
		return coroutine.yield()
	end,
}
local function record(p, event, value, key)
	table.insert(events, `{p.UserId}/{event}/{key}/{value}`)
end
local data = {
	get = function(player)
		return profiles[player]
	end,
	onLoaded = noop,
	onReleasing = noop,
	save = noop,
	saveConfirmed = function(player, _, confirm)
		local persisted = coroutine.yield("saving")
		return persisted and confirm(profiles[player])
	end,
}
local mocks = {
	[shared.Net] = {
		event = function()
			return { FireClient = noop, FireAllClients = noop }
		end,
	},
	[server.Data.PlayerData] = data,
	[server.Data.TradeStore] = {},
	[server.Data.ItemCases] = {},
	[server.Data.StorePort] = {},
	[systems.KillSwitch] = {
		refusal = function(key)
			return if paused[key] then "paused" else nil
		end,
		onChanged = noop,
	},
	[systems.Sync] = { markDirty = noop, markAllDirty = noop, addProvider = noop },
	[systems.QA] = { register = noop },
	[systems.Settings] = { onChanged = noop },
	[systems.Pets] = { setTradeLocked = noop },
	[systems.Ice] = { inFocus = noop, setTradeCheck = noop },
	[systems.Catch] = { active = noop },
	[systems.Exhibit] = { rushBlocked = noop },
	[systems.Journal] = {
		log = function(p, what, item)
			if what == "itemIn" or what == "itemOut" then
				record(p, what, item.origin, item.type)
			end
		end,
	},
}
for _, name in { "PetRegistry", "Titles", "EconomyGuard", "Wallet", "Suspicion", "SteadyIncome", "VipDaily" } do
	mocks[systems[name]] = {}
end
mocks[systems.VipDaily].start = noop
env.globals.require = function(node)
	return mocks[node] or env.require(node)
end
local Guard = env.require(server.Net.Guard)
local Analytics = env.require(server.Analytics)
Analytics.setBackend({
	onboarding = noop,
	custom = function(p, event, value, fields)
		record(p, event, value, fields.CustomField01)
	end,
	economy = function(p, flow, resource, amount, balance, transaction, key)
		record(p, `{flow}-{resource}-{transaction}-{amount}`, balance, key)
	end,
})
local kinds = { IAP = true, Redeem = true }
for _, list in { Analytics.SOURCES, Analytics.SINKS } do
	for key in list do
		kinds[key] = true
	end
end
local total = 0
for _ in kinds do
	total += 1
end
assert(total <= 20 and Analytics.CURRENCY == "Coins", "transaction or resource budget")
local Rate = env.require(server.Net.RateLimit)
local Migrate = env.require(server.Data.Migrate)
local Items = env.require(shared.Logic.VoucherLogic)
local Products = env.require(shared.Products)
local Perks = env.require(systems.Perks)
local Purchases = env.require(systems.Purchases)
local Vouchers = env.require(systems.Vouchers)
local Trade = env.require(systems.Trade)
Trade.distance = function()
	return 1
end
local rejection
Guard.setTransport({
	listen = noop,
	notify = noop,
	log = function(line)
		if not string.find(line, "ActionRejected", 1, true) then
			error(line)
		end
	end,
})
Guard.onReject(function(_, _, why)
	rejection = why
end)
Rate.setClock(function()
	return now
end)
Perks.start()
Purchases.start()
Vouchers.start()
Trade.start()

local function join(id, level)
	local player = { Name = `P{id}`, DisplayName = `P{id}`, UserId = id, Parent = players, SetAttribute = noop }
	local profile = { version = 5 }
	Migrate.run(profile)
	Migrate.sanitize(profile)
	profiles[player], people[id], levels[id] = profile, player, level
	env.globals.task.spawn(players.PlayerAdded.Fire, players.PlayerAdded, player)
	return player, profile
end
local function policy(player, flag)
	resume(waiting[player], { IsPaidItemTradingAllowed = flag, ArePaidRandomItemsRestricted = false })
end
local function dispatch(why, name, player, ...)
	now += 2
	rejection = nil
	Guard.dispatch(name, player, ...)
	assert(rejection == why, `{name} expected {why}, got {rejection}`)
end
local function open(a, b)
	assert(Trade.invite(a, b.UserId), "eligible invite")
	assert(Trade.respond(b, Trade.invitesOf(b)[1].id, true), "invite accepted")
end
local a, p = join(11, 400)
local b = join(12, nil)
policy(a, true)
assert(not Trade.isOpen(b), "policy must load first")
dispatch("trade policy", "TradeInvite", a, b.UserId)
policy(b, true)
open(a, b)
assert(Items.add(p, "incomeRush", "earned", 1), "seed earned copy")
assert(Items.add(p, "incomeRush", "paid", 1), "seed transferable paid copy")
local Achievements = env.require(shared.Logic.AchievementLogic)
local TradeJournal = env.require(server.Data.TradeJournal)
local function offer(player, n, why)
	dispatch(why, "TradeSetOffer", player, {}, { incomeRush = n })
end
offer(a, 1, "voucher policy")
resume(waiting[b.UserId], 400)
dispatch("bound", "TradeSetOffer", a, {}, { incomeRush15 = 1 })
offer(a, 2, "not enough vouchers")
offer(a, 1, nil)
assert(Vouchers.offered(a, "incomeRush") == 1, "only one paid unit offered")
print("PASS delayed policy and price, bound item, mixed-origin escrow")
for i, bad in { 399, 400.5, 0, 1001, 0 / 0, { { UserId = 11, PriceLevel = 400 } } } do
	local x, profile = join(20 + i, 400)
	local y = join(30 + i, bad)
	policy(x, true)
	policy(y, true)
	assert(Items.add(profile, "incomeRush", "paid", 1), "seed price test")
	open(x, y)
	offer(x, 1, "voucher policy")
	assert(Vouchers.offered(x, "incomeRush") == 0, "invalid or mismatched price accepted")
end
local badPolicy = join(51, 400)
policy(badPolicy, "true")
assert(not Trade.isOpen(badPolicy), "policy flag must be Boolean")
print("PASS unequal, fractional, zero, too large, NaN, wrong user levels and malformed policy")

-- No catalogue or product ID changes. Route one synthetic receipt through the real callback.
local receipt = { PlayerId = a.UserId, ProductId = 1, PurchaseId = "offline-389" }
Purchases.env.offerForProduct = function(id)
	assert(id == receipt.ProductId, "unexpected receipt")
	return Products.byKey.incomeRush
end
local function deliver()
	return market.ProcessReceipt(receipt).Name
end
for _, key in { "coinsS", "coinsM", "coinsL" } do
	local copy = table.clone(Products.byKey[key])
	copy.id = receipt.ProductId
	assert(copy.withdrawn and Purchases.refusal(a, copy) == "unavailable", "withdrawn pack available")
	dispatch("unavailable", "ShopAction", a, "buy", key)
end
paused.shop = true
dispatch("paused", "ShopAction", a, "buy", "incomeRush")
assert(prompts == 0, "unexpected prompt")
assert(Items.add(p, "festival", "paid", 1), "seed festival")
local purchase = coroutine.create(deliver)
assert(resume(purchase) == "saving", "wait for receipt write")
assert(p.pendingGrants[receipt.PurchaseId] and p.vouchers.incomeRush == 1, "grant must wait for write")
-- Complete a real reward grant while the paid receipt save is suspended.
local award = Achievements.applyReward(p, nil, { kind = "boost", minutes = 10 }, os.time())
assert(
	award.id == "incomeRush10" and p.earnedStats.got.incomeRush10 == 1 and p.boosts.incomeUntil == 0,
	"earned award must stay inactive"
)
dispatch("bound", "TradeSetOffer", a, {}, { incomeRush10 = 1 })
local blocked = TradeJournal.commit(
	{
		profile = function(id)
			return profiles[people[id]]
		end,
		cap = 500,
		now = os.time,
	},
	"offline-commit",
	{
		{ userId = a.UserId, name = a.Name, give = {}, vouchers = { incomeRush = 1 } },
		{ userId = b.UserId, name = b.Name, give = {} },
	}
)
assert(blocked.result == "aborted" and blocked.reason == "grant waiting", "commit despite pending receipt")
assert(not p.pendingTrade or p.pendingTrade == "", "pending marker leaked")
local replay = coroutine.create(deliver)
assert(resume(replay) == 0.05, "concurrent replay should wait on the receipt lock")
local festival = coroutine.create(function()
	return Vouchers.use(a, "festival")
end)
assert(resume(festival) == "saving" and Vouchers.isSaving(a), "festival debit pending")
assert(resume(purchase, true) == "PurchaseGranted", "saved but not yet applied")
assert(resume(replay) == "PurchaseGranted", "concurrent delivery acknowledged")
assert(p.pendingGrants[receipt.PurchaseId] and p.vouchers.incomeRush == 1, "replay granted during provisional debit")
dispatch("busy", "VoucherAction", a, "use", "incomeRush")
assert(resume(festival, false) == false, "failed festival save")
assert(
	not Vouchers.isSaving(a) and p.vouchers.festival == 1 and not p.voucherStats.used.festival,
	"restore festival debit once"
)
assert(not Perks.festivalActive(), "festival activated after failed save")
-- Simulate a separate pending trade marker. A voucher commit itself was blocked above.
p.pendingTrade = "closing"
assert(Purchases.retryPending(a) == 0 and deliver() == "PurchaseGranted", "defer until trade settles")
dispatch("in trade", "VoucherAction", a, "use", "incomeRush")
dispatch("in trade", "VoucherAction", a, "use", "incomeRush10")
assert(p.earnedItems.incomeRush == 1 and p.earnedItems.incomeRush10 == 1, "pending trade consumed earned items")
assert(p.pendingGrants[receipt.PurchaseId] and p.vouchers.incomeRush == 1, "pending trade let grant through")
p.pendingTrade = ""
assert(deliver() == "PurchaseGranted" and p.pendingGrants[receipt.PurchaseId] == nil, "first unblocked replay applies")
assert(deliver() == "PurchaseGranted" and Purchases.retryPending(a) == 0, "second replay stays idempotent")
assert(p.vouchers.incomeRush == 2 and p.voucherStats.bought.incomeRush == 2, "one extra paid copy")
assert(
	Items.held(p, "incomeRush", os.time()) == 1 and Items.tradable(p, "incomeRush", os.time()) == 1,
	"only the fresh unit held"
)
print("PASS shop paused, festival rollback, concurrent retry, pending trade and duplicate delivery")

offer(a, 2, "not enough vouchers")
dispatch("args", "VoucherAction", a, "use", "incomeRush", nil, "paid")
dispatch("args", "VoucherAction", a, "use", "incomeRush", 0 / 0)
paused.voucherUse = true
dispatch("paused", "VoucherAction", a, "use", "incomeRush")
paused.voucherUse = nil
assert(p.earnedItems.incomeRush == 1 and p.vouchers.incomeRush == 2, "rejected use changed inventory")
dispatch(nil, "VoucherAction", a, "use", "incomeRush")
assert(
	not p.earnedItems.incomeRush and p.vouchers.incomeRush == 2 and Items.held(p, "incomeRush", os.time()) == 1,
	"earned unit first"
)
dispatch(nil, "VoucherAction", a, "use", "incomeRush")
assert(p.vouchers.incomeRush == 1 and Items.held(p, "incomeRush", os.time()) == 0, "held unit before escrow")
dispatch("in trade", "VoucherAction", a, "use", "incomeRush")
assert(Vouchers.offered(a, "incomeRush") == 1 and p.vouchers.incomeRush == 1, "protect the offered unit")
local Admin = env.require(server.Data.AdminItems)
local context = {
	reason = "offline test",
	offered = function(sku)
		return Vouchers.offered(a, sku)
	end,
}
for _, delta in { -1, 1 } do
	local act = { k = "item", sku = "incomeRush", origin = "paid", delta = delta }
	local result = Admin.apply(p, act, context)
	assert(not result.ok and p.vouchers.incomeRush == 1, "admin cannot take escrow or directly grant paid items")
end
assert(Trade.cancel(a), "release escrow")
dispatch(nil, "VoucherAction", a, "use", "incomeRush")
assert(
	not p.vouchers.incomeRush and p.voucherStats.used.incomeRush == 2 and p.earnedStats.used.incomeRush == 1,
	"spent both paid copies and one earned"
)
dispatch(nil, "VoucherAction", a, "use", "incomeRush10")
assert(not p.earnedItems.incomeRush10 and p.earnedStats.used.incomeRush10 == 1, "earned award used exactly once")
local expected = {
	`11/PurchaseConfirmed/incomeRush/{Products.byKey.incomeRush.price}`,
	"11/itemIn/incomeRush/paid",
	"11/source-Vouchers-IAP-1/incomeRush/3",
	"11/itemOut/incomeRush/earned",
	"11/EarnedItemUsed/incomeRush/30",
	"11/itemOut/incomeRush/paid",
	"11/sink-Vouchers-Redeem-1/incomeRush/2",
	"11/itemOut/incomeRush/paid",
	"11/sink-Vouchers-Redeem-1/incomeRush/1",
	"11/itemOut/incomeRush10/earned",
	"11/EarnedItemUsed/incomeRush10/10",
}
assert(table.concat(events, ",") == table.concat(expected, ","), table.concat(events, ","))
print("PASS earned, held and unreserved order, escrow, exact item and analytics events")

-- Both earned lengths, in a separate session without an existing paid offer.
local x, xp = join(61, 400)
local y, yp = join(62, 400)
policy(x, true)
policy(y, true)
xp.boosts.incomeUntil = wallTime + 230 * 60
for _, minutes in { 10, 15 } do
	Achievements.applyReward(xp, nil, { kind = "boost", minutes = minutes }, wallTime)
end
assert(xp.boosts.incomeUntil == wallTime + 230 * 60, "award auto-applied")
open(x, y)
local before = env.services.HttpService:JSONEncode(yp)
for _, gift in { { incomeRush10 = 1 }, { incomeRush15 = 1 }, { incomeRush10 = 1, incomeRush15 = 1 } } do
	dispatch("bound", "TradeSetOffer", x, {}, gift)
	assert(next(Trade.view(x).me.vouchers) == nil, "earned gift entered escrow")
end
local n = #events
dispatch("Boost full (4 h max)", "VoucherAction", x, "use", "incomeRush15")
dispatch(nil, "VoucherAction", x, "use", "incomeRush10")
assert(xp.earnedItems.incomeRush15 == 1 and not xp.earnedItems.incomeRush10, "preserve longer item")
assert(xp.boosts.incomeUntil == wallTime + 240 * 60 and Perks.get(x).incomeRush, "exact cap")
assert(#events == n + 2 and events[n + 2] == "61/EarnedItemUsed/incomeRush10/10", "one use plus journal")
assert(env.services.HttpService:JSONEncode(yp) == before, "recipient changed")
local change = Admin.apply(xp, { k = "item", sku = "incomeRush", delta = 1 }, { reason = "offline test" })
assert(change.ok and xp.earnedItems.incomeRush == 1 and not xp.vouchers.incomeRush, "admin defaults to earned")
offer(x, 1, "not enough vouchers")
assert(env.services.HttpService:JSONEncode(yp) == before, "admin changed recipient")
print("PASS one-sided gifts, exact cap, isolated admin change and unchanged recipient")

local function confirmFestival(player, seconds)
	local start = coroutine.create(function()
		return Vouchers.use(player, "festival")
	end)
	assert(resume(start) == "saving" and resume(start, true), "confirmed festival")
	local endsAt, by = Perks.festivalInfo()
	assert(endsAt == wallTime + seconds and by == player.DisplayName, "wrong festival duration or owner")
	assert(Perks.get(a).festival and Perks.get(b).festival, "both players see festival")
end
confirmFestival(a, 900)
assert(Items.add(profiles[b], "festival", "paid", 1), "seed second festival")
confirmFestival(b, 1800)
local handled = Guard.stats("VoucherAction").handled
for _ = 1, 20 do
	Guard.dispatch("VoucherAction", y, "use", "incomeRush10")
end
assert(Guard.stats("VoucherAction").handled == handled + 4, "burst")
now += 0.5
Guard.dispatch("VoucherAction", y, "use", "incomeRush10")
Guard.dispatch("VoucherAction", y, "use", "incomeRush10")
assert(Guard.stats("VoucherAction").handled == handled + 5, "one token per half second")
print("PASS two confirmed festivals, player attribution and voucher rate limit")
