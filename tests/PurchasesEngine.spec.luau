--!strict
-- SHP-01 engine tests: receipts through the real router, profile and ProfileStore (Mock in Studio)
-- using Studio-only QA test ProductIds (Purchases.simulateReceiptForQA). Needs Play with a player and
-- the server's module state: run with ServerStorage.QA:Invoke("runTests") (t.skip otherwise). QA
-- receipts mark the profile as QA, so they are rolled back when the session ends. Spec rev 128: the
-- router cases use Income Rush (the Thaw Charge token that served here is retired). A retired
-- product's receipt (Starter Pack, Thaw Charge) is Qlt03Engine.spec.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local Products = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Products")) :: any

local GRANTED, NOT_YET = "PurchaseGranted", "NotProcessedYet"

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	-- Requiring the systems only in Play keeps Edit runs from starting anything.
	local function setup(): (Player, any, any, any)
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local PlayerData = require(Server:WaitForChild("Data"):WaitForChild("PlayerData")) :: any
		if not PlayerData.get(p) then
			t.skip("needs a loaded profile")
		end
		local Purchases = require(Systems:WaitForChild("Purchases")) :: any
		local Perks = require(Systems:WaitForChild("Perks")) :: any
		return p :: Player, PlayerData, Purchases, Perks
	end

	-- Check the actual paid ledger delta as well as the voucher handler call count.
	local function countingGrants(Purchases: any, profile: any, body: (applied: () -> number) -> ())
		local handler = Purchases.handlers.voucher
		local realApply = handler.apply
		local n = 0
		handler.apply = function(...): boolean
			local done = realApply(...)
			if done then
				n += 1
			end
			return done
		end
		local incomeUntil = profile.boosts.incomeUntil
		local paid = profile.vouchers.incomeRush or 0
		local bought = profile.voucherStats.bought.incomeRush or 0
		local earned = profile.earnedItems.incomeRush
		local ok, err = pcall(function()
			body(function(): number
				return n
			end)
			t.expect(profile.vouchers.incomeRush).toBe(paid + n)
			t.expect(profile.voucherStats.bought.incomeRush).toBe(bought + n)
			t.expect(profile.earnedItems.incomeRush).toBe(earned)
			t.expect(profile.boosts.incomeUntil).toBe(incomeUntil)
		end)
		handler.apply = realApply
		profile.boosts.incomeUntil = incomeUntil
		if not ok then
			error(err, 0)
		end
	end

	t.test("SHP-01-AC1 engine: one PurchaseId twice and after 150 newer receipts grants once", function()
		local p, PlayerData, Purchases = setup()
		local profile = PlayerData.get(p)
		local env = Purchases.env
		local realSave = env.save
		local ok, err = pcall(function()
			countingGrants(Purchases, profile, function(applied: () -> number)
				local atSave = {}
				env.save = function(player: any, confirm: any): boolean
					-- PurchaseGranted only after the save: the goods are not there yet when it starts
					table.insert(atSave, applied())
					return realSave(player, confirm)
				end
				local d1, r1, id = Purchases.simulateReceiptForQA(p, "incomeRush")
				t.expect(d1).toBe(GRANTED)
				t.expect(r1).toBe("granted")
				t.expect(atSave[1]).toBe(0)
				local d2, r2 = Purchases.simulateReceiptForQA(p, "incomeRush", id)
				t.expect(d2).toBe(GRANTED)
				t.expect(r2).toBe("duplicate")
				for i = 1, 150 do
					t.expect((Purchases.simulateReceiptForQA(p, "incomeRush", `{id}-newer{i}`))).toBe(GRANTED)
				end
				local d3, r3 = Purchases.simulateReceiptForQA(p, "incomeRush", id)
				t.expect(d3).toBe(GRANTED)
				t.expect(r3).toBe("duplicate")
				t.expect(applied()).toBe(151)
				t.expect(count(profile.pendingGrants)).toBe(0)
			end)
		end)
		env.save = realSave
		if not ok then
			error(err, 0)
		end
	end)

	t.test("a failed save: NotProcessedYet, nothing in the profile or the stored copy", function()
		local p, PlayerData, Purchases = setup()
		local profile = PlayerData.get(p)
		countingGrants(Purchases, profile, function(applied: () -> number)
			local before = profile.boosts.incomeUntil
			local paid = profile.vouchers.incomeRush
			local bought = profile.voucherStats.bought.incomeRush
			local earned = profile.earnedItems.incomeRush
			PlayerData.failNextSaveForQA(p.UserId)
			local d, r, id = Purchases.simulateReceiptForQA(p, "incomeRush")
			t.expect(d).toBe(NOT_YET)
			t.expect(r).toBe("save failed")
			t.expect(applied()).toBe(0)
			t.expect(profile.boosts.incomeUntil).toBe(before)
			t.expect(profile.purchases[id]).toBe(nil)
			t.expect(profile.pendingGrants[id]).toBe(nil)
			-- the next real save carries neither the receipt nor the goods
			local clean = PlayerData.saveConfirmed(p, 15, function(saved: any): boolean
				return saved.purchases[id] == nil
					and saved.pendingGrants[id] == nil
					and saved.boosts.incomeUntil == before
					and saved.vouchers.incomeRush == paid
					and saved.voucherStats.bought.incomeRush == bought
					and saved.earnedItems.incomeRush == earned
			end)
			t.expect(clean).toBe(true)
			-- the redelivery grants once
			t.expect((Purchases.simulateReceiptForQA(p, "incomeRush", id))).toBe(GRANTED)
			t.expect(applied()).toBe(1)
		end)
	end)

	t.test("unknown and placeholder product ids are refused by the live ProcessReceipt callback", function()
		local p, PlayerData, Purchases = setup()
		local profile = PlayerData.get(p)
		local receipts = count(profile.purchases)
		local unknown = Purchases.processReceipt({ PurchaseId = "unknown-1", PlayerId = p.UserId, ProductId = 424242 })
		t.expect(unknown).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
		for _, offer in Products.placeholders() do
			local d =
				Purchases.processReceipt({ PurchaseId = `ph-{offer.key}`, PlayerId = p.UserId, ProductId = offer.id })
			t.expect(d).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
		end
		t.expect(count(profile.purchases)).toBe(receipts)
	end)

	t.test("R16 and placeholders at the prompt: restricted users get no rate boost prompt", function()
		local p, _PlayerData, Purchases, Perks = setup()
		local prompted: { number } = {}
		local was = Perks.policy(p)
		Purchases.setPromptBackendForQA({
			product = function(_player: Player, id: number)
				table.insert(prompted, id)
			end,
			pass = function(_player: Player, id: number)
				table.insert(prompted, id)
			end,
		})
		local rush = Products.byKey.incomeRush
		local rushId = rush.id
		local ok, err = pcall(function()
			Perks.setPolicyForQA(p, true, false)
			for _, offer in Products.list do
				local opened, reason = Purchases.prompt(p, offer.key)
				if Products.isPlaceholder(offer) then
					t.expect(opened).toBe(false)
					t.expect(reason).toBe("unavailable")
				end
				local copy = table.clone(offer)
				copy.id = 777000 + #offer.key
				local why = Purchases.refusal(p, copy)
				if offer.rateBoost then
					t.expect(why).toBe("restricted")
				else
					t.expect(why == "restricted").toBe(false)
				end
			end
			t.expect(#prompted).toBe(0)
			-- a registered id that passes the checks opens exactly one prompt with that id
			Perks.setPolicyForQA(p, false, false)
			rush.id = 777001
			Purchases.releaseHoldsForQA(p)
			local opened = Purchases.prompt(p, "incomeRush")
			t.expect(opened).toBe(true)
			t.expect(#prompted).toBe(1)
			t.expect(prompted[1]).toBe(777001)
			-- one purchase of a product at a time: the open prompt holds the offer
			local again, why = Purchases.prompt(p, "incomeRush")
			t.expect(again).toBe(false)
			t.expect(why).toBe("in progress")
			t.expect(#prompted).toBe(1)
		end)
		rush.id = rushId
		Purchases.releaseHoldsForQA(p)
		Purchases.setPromptBackendForQA(nil)
		Perks.setPolicyForQA(p, was.restrictedRandom, was.paidTrading)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("a receipt banks a voucher and only explicit use extends the clock or credits coins", function()
		local p, PlayerData, Purchases, Perks = setup()
		local Vouchers = require(Systems:WaitForChild("Vouchers")) :: any
		local Wallet = require(Systems:WaitForChild("Wallet")) :: any
		local profile = PlayerData.get(p)
		local saved, coins = profile.boosts.incomeUntil, profile.coins
		local ok, err = pcall(function()
			profile.boosts.incomeUntil = 0
			local n = profile.vouchers.incomeRush or 0
			t.expect((Purchases.simulateReceiptForQA(p, "incomeRush"))).toBe(GRANTED)
			t.expect(profile.vouchers.incomeRush).toBe(n + 1)
			t.expect(profile.boosts.incomeUntil).toBe(0)
			local startAt = os.time()
			t.expect((Vouchers.use(p, "incomeRush"))).toBe(true)
			t.expect(profile.boosts.incomeUntil >= startAt + 1800).toBe(true)
			t.expect(Perks.get(p).incomeRush).toBe(true)
			t.expect((Purchases.simulateReceiptForQA(p, "coinsS"))).toBe(GRANTED)
			local quoted = Purchases.coinAmount(p, Products.byKey.coinsS)
			local before = profile.coins
			t.expect((Vouchers.use(p, "coinsS", quoted + 1))).toBe(false)
			t.expect(profile.coins).toBe(before)
			t.expect((Vouchers.use(p, "coinsS", quoted))).toBe(true)
			t.expect(profile.coins - before).toBe(quoted)
		end)
		profile.boosts.incomeUntil = saved
		Wallet.setForQA(p, coins)
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit A3: Wallet.add wrote the Coins, then raised on a malformed `stats.coinsEarned` (or a
	-- raising analytics call), so the coin pack's apply failed after paying and the grant stayed pending
	-- to pay again at the next recover. Now the counter is repaired, the writes come last together and
	-- the side effects never raise: one receipt pays once, nothing stays pending.
	t.test("audit A3 engine: a malformed coinsEarned or a failing analytics call never pays twice", function()
		local p, PlayerData, Purchases = setup()
		local Wallet = require(Systems:WaitForChild("Wallet")) :: any
		local Receipts = require(Systems:WaitForChild("Receipts")) :: any
		local Analytics = require(Server:WaitForChild("Analytics")) :: any
		local profile = PlayerData.get(p)
		local saved = { coins = profile.coins, earned = profile.stats.coinsEarned, stats = profile.stats }
		local ok, err = pcall(function()
			for round, broken in { "broken", 0 / 0, -3 } :: { any } do
				profile.stats.coinsEarned = broken
				if round == 2 then
					-- a raising analytics backend (the real one is pcall'ed; a test recorder may not be)
					Analytics.setBackend({
						onboarding = function() end,
						economy = function()
							error("analytics down")
						end,
						custom = function() end,
					} :: any)
				end
				local quoted = Purchases.coinAmount(p, Products.byKey.coinsS)
				local coins = profile.coins
				local decision, reason = Purchases.simulateReceiptForQA(p, "coinsS")
				t.expect((require(Systems:WaitForChild("Vouchers")).use(p, "coinsS", quoted))).toBe(true)
				Analytics.setBackend(nil)
				t.expect(`{round} {decision} {reason}`).toBe(`{round} {GRANTED} granted`)
				t.expect(`{round} paid {profile.coins - coins}`).toBe(`{round} paid {quoted}`)
				t.expect(`{round} pending {count(profile.pendingGrants)}`).toBe(`{round} pending 0`)
				-- a later recover (the next load, the periodic retry) pays nothing more
				Receipts.recover(Purchases.env, p, p.UserId, profile, true)
				t.expect(`{round} after recover {profile.coins - coins}`).toBe(`{round} after recover {quoted}`)
				local e = profile.stats.coinsEarned
				t.expect(`{round} earned {type(e) == "number" and e == e and e >= 0}`).toBe(`{round} earned true`)
			end
			-- no stats table: nothing is credited (the load repair rebuilds it; Wallet never pays without it)
			local stats = profile.stats
			profile.stats = nil
			local coins = profile.coins
			t.expect(Wallet.add(p, 5, "Catch", "common")).toBe(nil)
			profile.stats = stats
			t.expect(profile.coins).toBe(coins)
		end)
		Analytics.setBackend(nil)
		profile.stats = saved.stats
		profile.stats.coinsEarned = saved.earned
		Wallet.setForQA(p, saved.coins)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("placeholder passes are never asked about", function()
		local p, _PlayerData, _Purchases, Perks = setup()
		for _, offer in Products.list do
			if offer.kind == "pass" and Products.isPlaceholder(offer) then
				t.expect(Perks.checkPassAsync(p, offer)).toBe(false)
			end
		end
	end)
end
