--!strict
-- Studio mock only. Exercise the same use path as VoucherAction without prompting a purchase.
local QaTarget = require(script.Parent.QaTarget) :: any
local RunService = game:GetService("RunService")
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Logic = require(Shared.Logic.VoucherLogic)
return function(t: any)
	local function fixture(body: (Player, any, any, any, any) -> ())
		local p = QaTarget.player()
		if not RunService:IsStudio() or not RunService:IsRunning() or not p then
			t.skip("Studio Play only")
			return
		end
		local Data = require(Server.Data.PlayerData) :: any
		local profile = Data.get(p)
		if not profile then
			t.skip("Profile not loaded")
			return
		end
		local Items = require(Server.Systems.Vouchers) :: any
		local Perks = require(Server.Systems.Perks) :: any
		Data.markQA(p)
		local backup = table.clone(profile)
		profile.stats = table.clone(profile.stats)
		profile.purchases = table.clone(profile.purchases)
		profile.pendingGrants = table.clone(profile.pendingGrants)
		for _, field in
			{ "vouchers", "earnedItems", "voucherHolds", "voucherStats", "earnedStats", "boosts", "unlocks", "sec" }
		do
			profile[field] = {}
		end
		profile.boosts = { heatUntil = 0, incomeUntil = 0 }
		profile.pendingTrade = ""
		Logic.sanitize(profile, os.time())
		local ok, err = pcall(function(): any
			body(p, profile, Data, Items, Perks)
			return nil
		end)
		for k, v in backup do
			profile[k] = v
		end
		Perks.itemChanged(p)
		if not ok then
			error(err, 0)
		end
	end
	t.test("VOU-01 the QA command validates amount, type, target and origin before granting", function()
		fixture(function(p, d)
			local qa = require(Server.Systems.QA) :: any
			t.expect(qa.call(false, "voucher", p.UserId, "heatRush", 1, "paid")).toBe("refused")
			t.expect(qa.call(true, "voucher", 0, "heatRush", 1, "paid")).toBe(false)
			for _, n in { -1, 0, 2.5, 1000, math.huge, 0 / 0, "1" :: any } do
				t.expect(qa.call(true, "voucher", p.UserId, "heatRush", n, "earned")).toBe(false)
			end
			local invalidOrigins: { any } = { "", "Paid", "other", true, 7, {} }
			for _, origin in invalidOrigins do
				t.expect(qa.call(true, "voucher", p.UserId, "heatRush", 1, origin)).toBe(false)
			end
			t.expect(qa.call(true, "voucher", p.UserId, "heatRush", 1)).toBe(false)
			t.expect(qa.call(true, "voucher", p.UserId, "incomeRush10", 1, "paid")).toBe(false)
			t.expect(qa.call(true, "voucher", p.UserId, "unknown", 1, "earned")).toBe(false)
			t.expect(next(d.vouchers)).toBe(nil)
			t.expect(next(d.earnedItems)).toBe(nil)
			t.expect(next(d.voucherStats.bought)).toBe(nil)
			t.expect(next(d.earnedStats.got)).toBe(nil)
			t.expect(qa.call(true, "voucher", p.UserId, "heatRush", 999, "paid")).toBe(true)
			t.expect(qa.call(true, "voucher", p.UserId, "heatRush", 1, "earned")).toBe(true)
			t.expect(d.vouchers.heatRush).toBe(999)
			t.expect(d.earnedItems.heatRush).toBe(1)
			t.expect(d.voucherStats.bought.heatRush).toBe(999)
			t.expect(d.earnedStats.got.heatRush).toBe(1)
		end)
	end)

	t.test("VOU-02 restricted prompts, cap and late receipts have distinct rules", function()
		fixture(function(p, d, _, items, perks)
			local purchases = require(Server.Systems.Purchases) :: any
			local receipts = require(Server.Systems.Receipts) :: any
			local products = require(Shared.Products) :: any
			local policy = perks.policy(p)
			local prompted: { number } = {}
			local ids: { [string]: number } = {}
			local env = table.clone(purchases.env)
			env.save = function(_: Player, confirm: any)
				return confirm(d)
			end
			purchases.setPromptBackendForQA({
				product = function(_: Player, id: number)
					table.insert(prompted, id)
				end,
			})
			local ok, err = pcall(function()
				perks.setPolicyForQA(p, true, false)
				purchases.releaseHoldsForQA(p)
				for i, offer in products.list do
					ids[offer.key] = offer.id
					offer.id = 770000 + i
					local before = #prompted
					local opened, why = purchases.prompt(p, offer.key)
					if offer.withdrawn then
						t.expect(opened).toBe(false)
						t.expect(why).toBe("unavailable")
						t.expect(#prompted).toBe(before)
					elseif offer.rateBoost then
						t.expect(opened).toBe(false)
						t.expect(why).toBe("restricted")
						t.expect(#prompted).toBe(before)
					else
						t.expect(opened).toBe(true)
						t.expect(#prompted).toBe(before + 1)
						t.expect(prompted[#prompted]).toBe(offer.id)
					end
				end
				t.expect(#prompted).toBe(5)
				purchases.releaseHoldsForQA(p)
				perks.setPolicyForQA(p, false, false)
				for _, key in { "incomeRush", "heatRush" } do
					assert(Logic.add(d, key, "paid", 999), "failed to fill stack")
					local opened, why = purchases.prompt(p, key)
					t.expect(opened).toBe(false)
					t.expect(why).toBe("vouchers full")
					t.expect(#prompted).toBe(5)
				end
				for key, id in ids do
					products.byKey[key].id = id
				end
				local function deliver(key: string)
					local r = {
						PurchaseId = `qa-late-{key}-{os.clock()}`,
						PlayerId = p.UserId,
						ProductId = purchases.testProductIdForQA(key),
						CurrencySpent = products.byKey[key].price,
					}
					for _ = 1, 2 do
						t.expect((receipts.process(r, env))).toBe("PurchaseGranted")
					end
				end
				deliver("incomeRush")
				deliver("heatRush")
				t.expect(d.vouchers.heatRush).toBe(1000)
				perks.setPolicyForQA(p, true, false)
				deliver("heatRush")
				t.expect(d.voucherStats.bought.heatRush).toBe(1001)
				t.expect(d.vouchers.incomeRush).toBe(1000)
				t.expect(d.voucherStats.bought.incomeRush).toBe(1000)
				t.expect(d.vouchers.heatRush).toBe(1001)
				t.expect(items.use(p, "heatRush")).toBe(false)
				t.expect(d.vouchers.heatRush).toBe(1001)
				t.expect(d.boosts.heatUntil).toBe(0)
			end)
			for key, id in ids do
				products.byKey[key].id = id
			end
			purchases.releaseHoldsForQA(p)
			purchases.setPromptBackendForQA(nil)
			perks.setPolicyForQA(p, policy.restrictedRandom, policy.paidTrading)
			if not ok then
				error(err, 0)
			end
		end)
	end)

	t.test("INV-01 earned first, review, manual boost and duplicate unlock through server", function()
		fixture(function(p, d, _, Items, Perks)
			Logic.add(d, "incomeRush", "paid", 1)
			Logic.add(d, "incomeRush", "earned", 1)
			d.sec.hold = true
			t.expect(Items.use(p, "incomeRush")).toBe(false)
			d.sec.hold = false
			t.expect(Items.use(p, "incomeRush", 1)).toBe(false)
			t.expect(Items.use(p, "incomeRush")).toBe(true)
			t.expect(d.earnedItems.incomeRush).toBe(nil)
			t.expect(d.vouchers.incomeRush).toBe(1)
			t.expect(d.boosts.incomeUntil > os.time() + 1790).toBe(true)
			Logic.add(d, "exhibitPlus", "paid", 2)
			t.expect(Items.use(p, "exhibitPlus")).toBe(true)
			t.expect(Perks.owns(p, "exhibitPlus")).toBe(true)
			t.expect(Items.use(p, "exhibitPlus")).toBe(false)
			t.expect(d.vouchers.exhibitPlus).toBe(1)
		end)
	end)
	t.test("VOU-04 Coin Pouch checks exact room before Wallet writes", function()
		fixture(function(p, d, _, Items)
			local Purchases = require(Server.Systems.Purchases) :: any
			local offer = require(Shared.Products).byKey.coinsS
			local amount = Purchases.coinAmount(p, offer)
			local cap = require(Shared.Config.Economy).MAX_COINS
			t.expect(amount > 1).toBe(true)
			local earned = d.stats.coinsEarned
			Logic.add(d, "coinsS", "paid", 1)
			for _, room in { 0, amount - 1 } do
				d.coins = cap - room
				local used, why = Items.use(p, "coinsS", amount)
				t.expect(used).toBe(false)
				t.expect(why).toBe("Coins full")
				t.expect(d.coins).toBe(cap - room)
				t.expect(d.stats.coinsEarned).toBe(earned)
				t.expect(d.vouchers.coinsS).toBe(1)
				t.expect(d.voucherStats.used.coinsS).toBe(nil)
			end
			d.coins = cap - amount
			t.expect(Items.use(p, "coinsS", amount)).toBe(true)
			t.expect(d.coins).toBe(cap)
			t.expect(d.stats.coinsEarned).toBe(earned + amount)
			t.expect(d.vouchers.coinsS).toBe(nil)
			t.expect(d.voucherStats.used.coinsS).toBe(1)
		end)
	end)
	t.test("VOU-02 failed festival save restores held unit, only confirmed debit starts festival", function()
		fixture(function(p, d, Data, Items, Perks)
			if Perks.festivalActive() then
				t.skip("Existing festival")
				return
			end
			Logic.purchase(d, "festival", os.time())
			Data.failNextSaveForQA(p.UserId)
			t.expect(Items.use(p, "festival")).toBe(false)
			t.expect(d.vouchers.festival).toBe(1)
			t.expect(Logic.held(d, "festival", os.time())).toBe(1)
			t.expect(Perks.festivalActive()).toBe(false)
			local used = Items.use(p, "festival")
			local started = Perks.festivalActive()
			Perks.resetFestivalForQA()
			t.expect(used).toBe(true)
			t.expect(started).toBe(true)
			t.expect(d.vouchers.festival).toBe(nil)
			t.expect(d.voucherStats.used.festival).toBe(1)
		end)
	end)
	t.test("VOU-02 provisional debit reserves room until rollback", function()
		fixture(function(p, d, Data, Items)
			local Purchases = require(Server.Systems.Purchases) :: any
			Logic.purchase(d, "festival", os.time())
			local real = Data.saveConfirmed
			local busy, staged, applied
			Data.saveConfirmed = function()
				busy = Items.isSaving(p)
				local handler = Purchases.handlers.voucher
				staged = handler.check(p, d, { key = "festival" })
				applied = handler.apply(p, d, { key = "festival" }, { at = os.time() })
				return false
			end
			local ok, used = pcall(Items.use, p, "festival")
			Data.saveConfirmed = real
			t.expect(ok).toBe(true)
			t.expect(used).toBe(false)
			t.expect(busy).toBe(true)
			t.expect(staged).toBe(false)
			t.expect(applied).toBe(false)
			t.expect(Items.isSaving(p)).toBe(false)
			t.expect(d.vouchers.festival).toBe(1)
			t.expect(Logic.held(d, "festival", os.time())).toBe(1)
		end)
	end)
	t.test("VOU-02 releasing while festival is provisional saves the refund once, even on late confirmation", function()
		fixture(function(p, d, Data, Items, Perks)
			if Perks.festivalActive() then
				t.skip("Existing festival")
				return
			end
			Logic.purchase(d, "festival", os.time())
			local real = Data.saveConfirmed
			local final
			Data.saveConfirmed = function()
				Items.beforeRelease(p, d)
				Items.beforeRelease(p, d)
				final = Data.deepCopy(d)
				return true
			end
			local ok, used = pcall(Items.use, p, "festival")
			Data.saveConfirmed = real
			t.expect(ok).toBe(true)
			t.expect(used).toBe(false)
			t.expect(Items.isSaving(p)).toBe(false)
			t.expect(Perks.festivalActive()).toBe(false)
			t.expect(final.vouchers.festival).toBe(1)
			t.expect(final.voucherStats.used.festival).toBe(nil)
			t.expect(Logic.held(final, "festival", os.time())).toBe(1)
			t.expect(d.vouchers.festival).toBe(1)
		end)
	end)
	t.test("paid receipt, discount, earned use, paid use and swap produce distinct events", function()
		fixture(function(p, d, _, Items)
			local Purchases = require(Server.Systems.Purchases) :: any
			local Receipts = require(Server.Systems.Receipts) :: any
			local Analytics = require(Server.Analytics) :: any
			local offer = require(Shared.Products).byKey.incomeRush
			local flow: { string } = {}
			local coins: { string } = {}
			local custom: { [string]: { string } } = {}
			local keys = Enum.AnalyticsCustomFieldKeys
			d.purchases = table.clone(d.purchases)
			d.pendingGrants = table.clone(d.pendingGrants)
			local env = table.clone(Purchases.env)
			env.save = function(_: Player, confirm: any)
				return confirm(d)
			end
			Analytics.setBackend({
				economy = function(player: Player, kind, currency, amount, balance, transaction, key)
					if player == p and currency == "Vouchers" then
						table.insert(flow, `{kind}/{amount}/{balance}/{transaction}/{key}`)
					elseif player == p and currency == "Coins" then
						table.insert(coins, `{kind}/{amount}/{balance}/{transaction}/{key}`)
					end
				end,
				custom = function(player: Player, name, value, fields)
					if player ~= p or not fields then
						return
					end
					custom[name] = custom[name] or {}
					local a, b, c =
						fields[keys.CustomField01.Name],
						fields[keys.CustomField02.Name],
						fields[keys.CustomField03.Name]
					table.insert(custom[name], `{value}/{a}/{b}/{c}`)
				end,
				onboarding = function() end,
			})
			local ok, err = pcall(function()
				Logic.add(d, "incomeRush10", "earned", 1)
				local receipt = {
					PurchaseId = `qa-discount-{os.clock()}`,
					PlayerId = p.UserId,
					ProductId = Purchases.testProductIdForQA("incomeRush"),
					CurrencySpent = offer.price - 1,
				}
				for _ = 1, 2 do
					t.expect((Receipts.process(receipt, env))).toBe("PurchaseGranted")
				end
				t.expect(#flow).toBe(1)
				t.expect(flow[1]).toBe("source/1/1/IAP/incomeRush")
				t.expect(#custom.PurchaseConfirmed).toBe(1)
				t.expect(custom.PurchaseConfirmed[1]).toBe(`{offer.price - 1}/incomeRush/nil/nil`)
				t.expect(#custom.VoucherDiscount).toBe(1)
				t.expect(custom.VoucherDiscount[1]).toBe(`{offer.price - 1}/incomeRush/{offer.price}/nil`)
				t.expect(Items.use(p, "incomeRush10")).toBe(true)
				t.expect(#custom.EarnedItemUsed).toBe(1)
				t.expect(custom.EarnedItemUsed[1]).toBe("10/incomeRush10/nil/nil")
				t.expect(#flow).toBe(1)
				t.expect(Items.use(p, "incomeRush")).toBe(true)
				t.expect(#flow).toBe(2)
				t.expect(flow[2]).toBe("sink/1/0/Redeem/incomeRush")
				t.expect(#coins).toBe(0)
				local amount = Purchases.coinAmount(p, require(Shared.Products).byKey.coinsS)
				Logic.add(d, "coinsS", "paid", 1)
				d.coins = 0
				t.expect(Items.use(p, "coinsS", amount)).toBe(true)
				t.expect(#coins).toBe(1)
				t.expect(coins[1]).toBe(`source/{amount}/{amount}/CoinPack/coinsS`)
				t.expect(#flow).toBe(3)
				t.expect(flow[3]).toBe("sink/1/0/Redeem/coinsS")
				Analytics.voucherTraded(p, { vip = 2 }, { heatRush = 1 }, false)
				t.expect(#custom.VoucherTraded).toBe(1)
				t.expect(custom.VoucherTraded[1]).toBe("2/vip/1/swap")
			end)
			Analytics.setBackend(nil)
			if not ok then
				error(err, 0)
			end
		end)
	end)
	t.test("VOU-03 a pending trade defers a new receipt before recording it", function()
		fixture(function(p, d)
			local Purchases = require(Server.Systems.Purchases) :: any
			d.pendingTrade = "ledger"
			local decision, why, id = Purchases.simulateReceiptForQA(p, "incomeRush")
			d.pendingTrade = ""
			t.expect(decision).toBe("NotProcessedYet")
			t.expect(why).toBe("trade closing")
			t.expect(d.purchases[id]).toBe(nil)
			t.expect(d.vouchers.incomeRush).toBe(nil)
		end)
	end)
end
