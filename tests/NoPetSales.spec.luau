--!strict
-- Spec rev 128 (owner 2026-12-06: "Прибери цей пак. Не будемо продавати петів" - "remove this pack, we
-- will not sell pets"; GAME_SPEC §10, R15, R16): no product or offer grants a pet or a pet outcome.
-- The Starter Pack (Sunpatch Lynx + Heat Gun) and Thaw Charge (crack the aimed block) are retired
-- developer products. Pure half, runs offline: `lune run tools/sim/run_specs.luau NoPetSales.spec`.
-- * every offer's grant is a reviewed non-pet kind (boost, coins, festival); passes grant no goods;
-- * the old products are retired, not offers, and their ids never clash with an offer's;
-- * a receipt for a retired id through the real router (Systems/Receipts, fake environment) grants
--   nothing: its PurchaseId is recorded and saved, PurchaseGranted once the save holds it (so Roblox
--   stops offering it again), a duplicate at once; a failed save is NotProcessedYet with nothing kept;
-- * a pending grant saved under a retired key is dropped at load and on redelivery; unused Thaw Charge
--   tokens are cleared (Data/Migrate);
-- * the purchase sources never grant a pet or crack a block (offline source read).
-- The engine half (real receipts, ProfileStore Mock) is Qlt03Engine.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Products = require(Shared:WaitForChild("Products")) :: any
local PurchaseLogic = require(Shared.Logic:WaitForChild("PurchaseLogic")) :: any
local Server = ServerScriptService:WaitForChild("Server")
local Receipts = require(Server:WaitForChild("Systems"):WaitForChild("Receipts")) :: any
local Migrate = require(Server:WaitForChild("Data"):WaitForChild("Migrate")) :: any

local GRANTED, NOT_YET = "PurchaseGranted", "NotProcessedYet"
-- the grant kinds an offer may have; none gives a pet, a heater or a crack
local NON_PET: { [string]: boolean } = { voucher = true }
local STARTER_ID, CHARGE_ID, USER = 9001, 9002, -4242

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = deepCopy(v)
	end
	return out
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- A fake world for the router: one player, one profile; every grant handler is a trap (a retired
-- receipt must never reach one), the store keeps a deep copy of each save.
local function world(): (any, any)
	local state: any = {
		profile = {
			purchases = {},
			pendingGrants = {},
			pets = { owned = { id = "owned", sp = "sunpatch_lynx" } },
			heater = 1,
			oneTime = {},
			coins = 10,
			boosts = { heatUntil = 0, incomeUntil = 0 },
		},
		player = { UserId = USER, Name = "buyer" },
		saveOk = true,
		inServer = true,
		hasProfile = true,
		saves = 0,
		stored = nil :: any,
		retired = {} :: { string },
		handlerCalls = 0,
	}
	local trap = {
		check = function(): boolean
			state.handlerCalls += 1
			return true
		end,
		apply = function(): boolean
			state.handlerCalls += 1
			return true
		end,
	}
	local ids: { [number]: any } = {
		[STARTER_ID] = Products.retiredByKey.starter,
		[CHARGE_ID] = Products.retiredByKey.charge,
	}
	local env: any = {
		offerForProduct = function(_id: number): any
			return nil -- the retired products are no offers
		end,
		retiredForProduct = function(id: number): any
			return ids[id]
		end,
		playerFor = function(uid: number): any
			return if uid == USER and state.inServer then state.player else nil
		end,
		profileFor = function(_player: any): any
			return if state.hasProfile then state.profile else nil
		end,
		save = function(_player: any, confirm: (any) -> boolean): boolean
			state.saves += 1
			if not state.saveOk then
				return false
			end
			state.stored = deepCopy(state.profile)
			return confirm(state.stored)
		end,
		handlers = { boost = trap, coins = trap, festival = trap, starter = trap, charge = trap },
		onRetired = function(_player: any, retired: any, purchaseId: string)
			table.insert(state.retired, `{retired.key}:{purchaseId}`)
		end,
		onGranted = function()
			state.handlerCalls += 1
		end,
		now = function(): number
			return 1000000
		end,
		log = function() end,
	}
	return env, state
end

local function receipt(purchaseId: string, productId: number): { [string]: any }
	return { PurchaseId = purchaseId, PlayerId = USER, ProductId = productId, CurrencySpent = 99 }
end

-- the goods part of a profile (everything but the receipt ledger)
local function goods(p: any): string
	local petIds = {}
	for id in p.pets do
		table.insert(petIds, id)
	end
	table.sort(petIds)
	local once = {}
	for k, v in p.oneTime do
		table.insert(once, `{k}={v}`)
	end
	table.sort(once)
	return `pets {table.concat(petIds, ",")} | heater {p.heater} | oneTime {table.concat(once, ",")} | coins {p.coins} | charges {p.charges} | pending {count(
		p.pendingGrants
	)}`
end

return function(t: any)
	t.test("rev 128: no product or offer grants a pet; passes grant no goods", function()
		t.expect(#Products.list > 0).toBe(true)
		for _, offer in Products.list do
			if offer.kind == "product" then
				t.expect(`{offer.key}:{offer.grant ~= nil and NON_PET[offer.grant] == true}`).toBe(`{offer.key}:true`)
			else
				t.expect(`{offer.key}:{offer.kind}:{offer.grant}`).toBe(`{offer.key}:pass:nil`)
			end
			t.expect(`{offer.key} one-time {offer.oneTime == true}`).toBe(`{offer.key} one-time false`)
			-- no offer text sells a pet or a crack
			local text = string.lower(`{offer.name} {offer.effect}`)
			for _, word in { "pet", "lynx", "crack", "bound" } do
				t.expect(`{offer.key} says {word}: {string.find(text, word, 1, true) ~= nil}`)
					.toBe(`{offer.key} says {word}: false`)
			end
		end
		t.expect(Products.STARTER_PET).toBe(nil)
		t.expect(Products.STARTER_HEATER).toBe(nil)
	end)

	t.test("rev 128: the Starter Pack and Thaw Charge are retired products, not offers", function()
		local keys = {}
		for _, r in Products.retired do
			table.insert(keys, r.key)
			t.expect(r.kind).toBe("product")
			t.expect(Products.byKey[r.key]).toBe(nil)
			t.expect(Products.retiredByKey[r.key]).toBe(r)
		end
		table.sort(keys)
		t.expect(table.concat(keys, ",")).toBe("charge,starter")
		-- a registered retired id is found by id; no offer shares one
		for id, r in Products.retiredByProductId do
			t.expect(Products.retiredForProduct(id)).toBe(r)
			t.expect(Products.byProductId[id]).toBe(nil)
		end
		t.expect(Products.retiredForProduct("9001")).toBe(nil)
		t.expect(Products.retiredForProduct(nil)).toBe(nil)
	end)

	t.test("a retired receipt grants nothing, is saved as resolved, and a redelivery is a duplicate", function()
		local cases: { { key: string, id: number } } = {
			{ key = "starter", id = STARTER_ID },
			{ key = "charge", id = CHARGE_ID },
		}
		for _, case in cases do
			local key, id = case.key, case.id
			local env, state = world()
			local before = goods(state.profile)
			local d, r = Receipts.process(receipt(`P-{key}`, id), env)
			t.expect(`{key}:{d}:{r}`).toBe(`{key}:{GRANTED}:retired`)
			t.expect(state.saves).toBe(1)
			-- the save that answered PurchaseGranted holds the PurchaseId (Roblox stops offering it)
			t.expect(state.stored.purchases[`P-{key}`] ~= nil).toBe(true)
			t.expect(goods(state.profile)).toBe(before)
			t.expect(goods(state.stored)).toBe(before)
			t.expect(state.handlerCalls).toBe(0)
			t.expect(table.concat(state.retired, ",")).toBe(`{key}:P-{key}`)
			-- the same PurchaseId again: PurchaseGranted at once, no save, nothing granted, no second notice
			local d2, r2 = Receipts.process(receipt(`P-{key}`, id), env)
			t.expect(`{key}:{d2}:{r2}`).toBe(`{key}:{GRANTED}:duplicate`)
			t.expect(state.saves).toBe(1)
			t.expect(goods(state.profile)).toBe(before)
			t.expect(#state.retired).toBe(1)
			t.expect(state.handlerCalls).toBe(0)
		end
	end)

	t.test("a retired receipt whose save fails: NotProcessedYet, nothing kept; the retry resolves once", function()
		local env, state = world()
		local before = goods(state.profile)
		state.saveOk = false
		local d, r = Receipts.process(receipt("P-fail", STARTER_ID), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(r).toBe("save failed")
		t.expect(state.profile.purchases["P-fail"]).toBe(nil)
		t.expect(#state.retired).toBe(0)
		state.saveOk = true
		t.expect((Receipts.process(receipt("P-fail", STARTER_ID), env))).toBe(GRANTED)
		t.expect(state.profile.purchases["P-fail"] ~= nil).toBe(true)
		t.expect(goods(state.profile)).toBe(before)
		t.expect(state.handlerCalls).toBe(0)
	end)

	t.test("a retired receipt for a buyer elsewhere or without a profile: NotProcessedYet, nothing kept", function()
		local env, state = world()
		state.inServer = false
		t.expect(select(2, Receipts.process(receipt("P-away", CHARGE_ID), env))).toBe("not in server")
		state.inServer = true
		state.hasProfile = false
		t.expect(select(2, Receipts.process(receipt("P-away", CHARGE_ID), env))).toBe("no profile")
		t.expect(count(state.profile.purchases)).toBe(0)
		t.expect(state.saves).toBe(0)
		-- an id that is neither an offer nor retired stays unknown
		t.expect(select(2, Receipts.process(receipt("P-x", 9999), env))).toBe("unknown product")
	end)

	t.test("a pending grant under a retired key never applies; unused Thaw Charge tokens are cleared", function()
		-- a profile saved before rev 128 with grants waiting (a crash between the save and the grant)
		local old: any = {
			version = Migrate.CURRENT,
			purchases = { A = 10, B = 11, C = 12 },
			pendingGrants = {
				A = { k = "starter", at = 10 },
				B = { k = "charge", at = 11 },
				C = { k = "festival", at = 12 },
			},
			charges = 3,
		}
		local repaired = Migrate.sanitize(old)
		t.expect(old.pendingGrants.A).toBe(nil)
		t.expect(old.pendingGrants.B).toBe(nil)
		t.expect(old.pendingGrants.C).toBe(nil)
		t.expect(old.vouchers.festival).toBe(1)
		t.expect(old.purchases.C).toBe(12)
		t.expect(old.vouchers.starter).toBe(nil)
		t.expect(old.vouchers.charge).toBe(nil)
		-- the receipts stay, so a redelivery is a duplicate
		t.expect(old.purchases.A).toBe(10)
		t.expect(old.purchases.B).toBe(11)
		t.expect(old.charges).toBe(nil)
		local joined = table.concat(repaired, ";")
		t.expect(string.find(joined, "pendingGrants[A] retired", 1, true) ~= nil).toBe(true)
		t.expect(string.find(joined, "pendingGrants[B] retired", 1, true) ~= nil).toBe(true)
		-- PurchaseLogic.dropRetired alone: the dropped ids, sorted
		local ledger = { purchases = { X = 1, Y = 2 }, pendingGrants = { Y = { k = "charge" }, X = { k = "starter" } } }
		t.expect(table.concat(PurchaseLogic.dropRetired(ledger), ",")).toBe("X,Y")
		t.expect(count(ledger.pendingGrants)).toBe(0)
		-- a redelivery of a receipt whose grant was still pending: a duplicate, and the grant goes
		local env, state = world()
		state.profile.purchases.Z = 5
		state.profile.pendingGrants.Z = { k = "starter", at = 5 }
		t.expect(select(2, Receipts.process(receipt("Z", STARTER_ID), env))).toBe("duplicate")
		t.expect(state.profile.pendingGrants.Z).toBe(nil)
		t.expect(state.handlerCalls).toBe(0)
		-- a fresh profile has no tokens field
		local fresh: any = { version = Migrate.CURRENT }
		Migrate.run(fresh)
		t.expect(fresh.charges).toBe(nil)
	end)

	t.test("source read: the purchase path never grants a pet or cracks a block", function()
		local fs: any = nil
		pcall(function()
			fs = (require :: any)("@lune/fs")
		end)
		if not fs then
			t.skip("reads the sources (offline runner)")
		end
		local function code(path: string): string
			return (string.gsub(fs.readFile(path), "%-%-[^\n]*", ""))
		end
		for _, path in
			{
				"src/server/Systems/Purchases.luau",
				"src/server/Systems/Receipts.luau",
				"src/shared/Logic/PurchaseLogic.luau",
				"src/shared/Products.luau",
				"src/shared/Logic/ShopLogic.luau",
			}
		do
			local src = code(path)
			for _, call in
				{ "Pets.grant(", "Ice.crack(", "Rewards.create(", "Rewards.grant(", "HeaterTool", "ChargeLogic" }
			do
				t.expect(`{path} {call}: {string.find(src, call, 1, true) ~= nil}`).toBe(`{path} {call}: false`)
			end
		end
		t.expect(fs.isFile("src/shared/Logic/ChargeLogic.luau")).toBe(false)
		-- the retired receipt's analytics event is a known custom event (Analytics.custom refuses others)
		t.expect(string.find(code("src/server/Analytics.luau"), "PurchaseRetired = true", 1, true) ~= nil).toBe(true)
		local purchases = code("src/server/Systems/Purchases.luau")
		t.expect(string.find(purchases, 'Analytics.custom(player, "PurchaseRetired"', 1, true) ~= nil).toBe(true)
	end)
end
