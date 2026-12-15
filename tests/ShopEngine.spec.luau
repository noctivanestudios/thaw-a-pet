--!strict
-- SHP-02 / SHP-03 engine tests: the festival through the real receipt router and Perks, the VIP daily
-- reward through Systems/VipDaily and the ShopAction remote, and the buy path from ShopAction to the
-- prompt with each offer's id. Needs Play with a player and the server's module state: run with
-- ServerStorage.QA:Invoke("runTests", -1, "ShopEngine", -2) (t.skip otherwise). QA receipts and claims mark the profile as
-- QA, so they are rolled back when the session ends; every test restores what it changes.

local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Products = require(Shared:WaitForChild("Products")) :: any
local EconomyLogic = require(Shared.Logic:WaitForChild("EconomyLogic")) :: any
local ShopLogic = require(Shared.Logic:WaitForChild("ShopLogic")) :: any
local Economy = require(Shared.Config:WaitForChild("Economy")) :: any

local GRANTED = "PurchaseGranted"

return function(t: any)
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

	-- SHP-03-AC1 ----------------------------------------------------------------------------------
	t.test(
		"SHP-03-AC1 festival redemption: x2 Coins for all players 15 min, banner names the buyer, +15 min",
		function()
			local p, _PlayerData, Purchases, Perks = setup()
			local Sync = require(Systems:WaitForChild("Sync")) :: any
			local Exhibit = require(Systems:WaitForChild("Exhibit")) :: any
			local ok, err = pcall(function()
				Perks.resetFestivalForQA()
				local base: { [Player]: number } = {}
				local income: { [Player]: number } = {}
				for _, pl in Players:GetPlayers() do
					t.expect(Perks.get(pl).festival).toBe(false)
					base[pl] = EconomyLogic.coinMult(Perks.get(pl))
					income[pl] = Exhibit.incomeMult(pl)
				end
				local Items = require(Systems:WaitForChild("Vouchers")) :: any
				local d1, r1 = Purchases.simulateReceiptForQA(p, "festival")
				t.expect(`{d1} {r1}`).toBe(`{GRANTED} granted`)
				t.expect(Perks.festivalActive()).toBe(false)
				t.expect(Items.use(p, "festival")).toBe(true)
				local t0 = os.time()
				local untilAt, by = Perks.festivalInfo()
				t.expect(math.abs(untilAt - (t0 + 15 * 60)) <= 2).toBe(true)
				t.expect(by).toBe(p.DisplayName)
				-- every player in the server: festival on, coin multiplier x2 (thaw coins, income)
				for _, pl in Players:GetPlayers() do
					local perks = Perks.get(pl)
					t.expect(perks.festival).toBe(true)
					-- thaw coins: x2 (Double Coins x festival stays under the x6 cap without the Bestiary bonus)
					t.expect(EconomyLogic.coinMult(perks)).toBe(base[pl] * 2)
					-- exhibit income: x2 up to the coin cap (x6), Income Rush on top
					local rush = if perks.incomeRush then 2 else 1
					local want = math.min(income[pl] * 2, Economy.COIN_MULT_CAP * rush)
					t.expect(`{pl.Name} income x{math.abs(Exhibit.incomeMult(pl) - want) < 1e-9}`)
						.toBe(`{pl.Name} income xtrue`)
					-- the banner every client draws: the synced end time and the buyer's name
					local snap = Sync.snapshot(pl)
					t.expect(snap.festivalBy).toBe(p.DisplayName)
					t.expect(snap.festivalUntil).toBe(untilAt)
					local chips = ShopLogic.boostChips({
						now = t0,
						restricted = false,
						festivalUntil = snap.festivalUntil,
						festivalBy = snap.festivalBy,
					})
					t.expect(
						string.find(chips[#chips].text, "Festival by " .. ShopLogic.shortName(p.DisplayName), 1, true)
					)
						.toBe(1)
				end
				-- a second activation extends to 30 min (extends, never multiplies: still x2)
				local d2 = Purchases.simulateReceiptForQA(p, "festival")
				t.expect(d2).toBe(GRANTED)
				t.expect(Perks.festivalInfo()).toBe(untilAt)
				t.expect(Items.use(p, "festival")).toBe(true)
				local until2 = Perks.festivalInfo()
				t.expect(math.abs(until2 - (t0 + 30 * 60)) <= 2).toBe(true)
				t.expect(EconomyLogic.coinMult(Perks.get(p))).toBe(base[p] * 2)
			end)
			Perks.resetFestivalForQA()
			if not ok then
				error(err, 0)
			end
		end
	)

	t.test("VOU-04 a second player extends the Festival only after a successful save", function()
		local a, data, purchases, perks = setup()
		local b = QaTarget.participants()[2]
		if not b or not data.get(b) or not RunService:IsStudio() then
			t.skip("requires two loaded Studio players")
			return
		end
		local second = b :: Player
		local items = require(Systems.Vouchers) :: any
		local sync = require(Systems.Sync) :: any
		if perks.festivalActive() then
			t.skip("existing Festival")
			return
		end
		local ok, err = pcall(function()
			for _, pl in { a, second } do
				data.markQA(pl)
				t.expect((purchases.simulateReceiptForQA(pl, "festival"))).toBe(GRANTED)
			end
			t.expect(items.use(a, "festival")).toBe(true)
			local expiry, by = perks.festivalInfo()
			t.expect(by).toBe(a.DisplayName)
			local count = data.get(second).vouchers.festival
			data.failNextSaveForQA(second.UserId)
			t.expect(items.use(second, "festival")).toBe(false)
			t.expect(data.get(second).vouchers.festival).toBe(count)
			local after, stillBy = perks.festivalInfo()
			t.expect(after).toBe(expiry)
			t.expect(stillBy).toBe(a.DisplayName)
			t.expect(items.use(second, "festival")).toBe(true)
			t.expect(data.get(second).vouchers.festival or 0).toBe(count - 1)
			for _, pl in { a, second } do
				local snap = sync.snapshot(pl)
				t.expect(snap.festivalBy).toBe(second.DisplayName)
				t.expect(snap.festivalUntil).toBe(expiry + 900)
			end
		end)
		perks.resetFestivalForQA()
		if not ok then
			error(err, 0)
		end
	end)

	-- SHP-03 VIP daily ---------------------------------------------------------------------------
	t.test("SHP-03 VIP daily: VIP only, 20 min of steady income (min 500) once per UTC day, args ignored", function()
		local p, PlayerData, _Purchases, Perks = setup()
		local VipDaily = require(Systems:WaitForChild("VipDaily")) :: any
		local SteadyIncome = require(Systems:WaitForChild("SteadyIncome")) :: any -- spec rev 168 (was Daily.income)
		local Guard = require(Server:WaitForChild("Net"):WaitForChild("Guard")) :: any
		local Sync = require(Systems:WaitForChild("Sync")) :: any
		local profile = PlayerData.get(p)
		local savedLast = profile.vip.lastDaily
		local savedCoins, savedEarned = profile.coins, profile.stats.coinsEarned
		local ok, err = pcall(function()
			PlayerData.markQA(p)
			profile.vip.lastDaily = 0
			-- no VIP: refused, nothing paid
			Perks.setPassForQA(p, "vip", false)
			local coins = profile.coins
			local ok0, why0 = VipDaily.claim(p)
			t.expect(`{ok0} {why0}`).toBe("false not vip")
			t.expect(profile.coins).toBe(coins)
			-- VIP: the synced amount is the amount paid
			Perks.setPassForQA(p, "vip", true)
			local snap = Sync.snapshot(p)
			local expected = ShopLogic.vipAmount(SteadyIncome.get(p))
			t.expect(snap.vipDaily).toBe(expected)
			t.expect(expected >= 500).toBe(true)
			profile.coins = Economy.MAX_COINS - expected + 1
			local full, reason = VipDaily.claim(p)
			t.expect(`{full} {reason}`).toBe("false Coins full")
			t.expect(profile.coins).toBe(Economy.MAX_COINS - expected + 1)
			t.expect(profile.vip.lastDaily).toBe(0)
			profile.coins = coins
			local ok1, why1, paid = VipDaily.claim(p)
			t.expect(`{ok1} {why1}`).toBe("true nil")
			t.expect(paid).toBe(expected)
			t.expect(profile.coins - coins).toBe(expected)
			-- a second claim the same UTC day is refused
			local ok2, why2 = VipDaily.claim(p)
			t.expect(`{ok2} {why2}`).toBe("false vip claimed")
			t.expect(profile.coins - coins).toBe(expected)
			-- the next UTC day it is claimable again
			t.expect(VipDaily.claimable(p, os.time() + 86400)).toBe(true)
			-- the remote: a client value (an amount, a key) is refused before the handler; a plain
			-- claim on a claimed day pays nothing
			profile.vip.lastDaily = 0
			Guard.dispatch("ShopAction", p, "vipDaily", 999999)
			Guard.dispatch("ShopAction", p, "vipDaily", "vip")
			t.expect(profile.coins - coins).toBe(expected)
			t.expect(profile.vip.lastDaily).toBe(0)
			task.wait(1.1) -- ShopAction rate (1/s, burst 3)
			Guard.dispatch("ShopAction", p, "vipDaily")
			t.expect(profile.coins - coins).toBe(2 * expected)
			t.expect(profile.vip.lastDaily > 0).toBe(true)
		end)
		Perks.setPassForQA(p, "vip", nil)
		profile.vip.lastDaily = savedLast
		profile.coins, profile.stats.coinsEarned = savedCoins, savedEarned
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("SHP-03 VIP daily: a free trial or a failed lookup never pays (real ownership)", function()
		local p, PlayerData, _Purchases, Perks = setup()
		local VipDaily = require(Systems:WaitForChild("VipDaily")) :: any
		local Sync = require(Systems:WaitForChild("Sync")) :: any
		local profile = PlayerData.get(p)
		local savedCoins, savedEarned = profile.coins, profile.stats.coinsEarned
		local offer = table.clone(Products.byKey.vip)
		local savedPass, savedLast = Products.legacyByKey.vip, profile.vip.lastDaily
		local passes = Perks.ownsPass
		local ok, err = pcall(function()
			PlayerData.markQA(p)
			profile.vip.lastDaily = 0
			offer.kind = "pass"
			Products.legacyByKey.vip = offer
			offer.id = 778001 -- a registered-looking id; the QA override is off so the lookup decides
			Perks.setPassForQA(p, "vip", nil)
			-- Perks thinks the player has VIP (a trial looks owned to UserOwnsGamePassAsync)
			Perks.ownsPass = function(pl: Player, key: string): boolean
				return (pl == p and key == "vip") or passes(pl, key)
			end
			local coins = profile.coins
			VipDaily.setLookupForQA(function(): (boolean, boolean)
				return true, false -- answered: Active but not Owned (a trial)
			end)
			t.expect(select(2, VipDaily.claim(p))).toBe("not vip")
			VipDaily.setLookupForQA(function(): (boolean, boolean)
				return false, false -- the platform did not answer
			end)
			t.expect(select(2, VipDaily.claim(p))).toBe("error")
			t.expect(profile.coins).toBe(coins)
			t.expect(profile.vip.lastDaily).toBe(0)
			VipDaily.setLookupForQA(function(): (boolean, boolean)
				return true, true -- bought
			end)
			t.expect((VipDaily.claim(p))).toBe(true)
		end)
		Perks.ownsPass = passes
		VipDaily.setLookupForQA(nil)
		Products.legacyByKey.vip = savedPass
		profile.vip.lastDaily = savedLast
		profile.coins, profile.stats.coinsEarned = savedCoins, savedEarned
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- SHP-02-AC2 (server half) ---------------------------------------------------------------------
	t.test("SHP-02-AC2 engine: ShopAction buy prompts each offer's own id (pass or product)", function()
		local p, _PlayerData, Purchases, Perks = setup()
		local Guard = require(Server:WaitForChild("Net"):WaitForChild("Guard")) :: any
		local prompted: { { kind: string, id: number } } = {}
		local was = Perks.policy(p)
		local saved: { [string]: number } = {}
		Purchases.setPromptBackendForQA({
			product = function(_player: Player, id: number)
				table.insert(prompted, { kind = "product", id = id })
			end,
			pass = function(_player: Player, id: number)
				table.insert(prompted, { kind = "pass", id = id })
			end,
		})
		local ok, err = pcall(function()
			Perks.setPolicyForQA(p, false, false)
			for i, offer in Products.list do
				saved[offer.key] = offer.id
				offer.id = 779000 + i
			end
			local refused: { string } = {}
			for _, offer in Products.list do
				Purchases.releaseHoldsForQA(p)
				local before = #prompted
				local opened, why = Purchases.prompt(p, offer.key)
				if offer.withdrawn then
					t.expect(opened).toBe(false)
					t.expect(why).toBe("unavailable")
					t.expect(#prompted).toBe(before)
				elseif opened then
					t.expect(#prompted).toBe(before + 1)
					local got = prompted[#prompted]
					t.expect(`{offer.key} {got.kind} {got.id}`).toBe(`{offer.key} {offer.kind} {offer.id}`)
				else
					t.expect(#prompted).toBe(before)
					table.insert(refused, `{offer.key}:{why}`)
				end
			end
			-- only offers this profile cannot take now may refuse (rev 128: no Thaw Charge, no Starter Pack)
			for _, r in refused do
				local why = string.split(r, ":")[2]
				local allowed = why == "owned" -- a QA pass on this profile
					or why == "boost full"
				t.expect(`{r} allowed {allowed}`).toBe(`{r} allowed true`)
			end
			-- Give both requests a fresh budget after the preceding VIP tests (1/s, burst 3).
			(require(Server.Net.RateLimit) :: any).clear(p)
			-- the remote reaches the same path
			Purchases.releaseHoldsForQA(p)
			local before = #prompted
			Guard.dispatch("ShopAction", p, "buy", "coinsS")
			t.expect(#prompted).toBe(before)
			Guard.dispatch("ShopAction", p, "buy", "incomeRush")
			t.expect(#prompted).toBe(before + 1)
			t.expect(prompted[#prompted].id).toBe(Products.byKey.incomeRush.id)
			-- restricted: no prompt for any rate boost (R16)
			Perks.setPolicyForQA(p, true, false)
			for _, offer in Products.list do
				if offer.rateBoost then
					Purchases.releaseHoldsForQA(p)
					local n = #prompted
					local opened, why = Purchases.prompt(p, offer.key)
					t.expect(`{offer.key} {opened} {why}`).toBe(`{offer.key} false restricted`)
					t.expect(#prompted).toBe(n)
				end
			end
		end)
		for _, offer in Products.list do
			if saved[offer.key] ~= nil then
				offer.id = saved[offer.key]
			end
		end
		Purchases.releaseHoldsForQA(p)
		Purchases.setPromptBackendForQA(nil)
		Perks.setPolicyForQA(p, was.restrictedRandom, was.paidTrading)
		if not ok then
			error(err, 0)
		end
	end)
end
