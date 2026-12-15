--!strict
-- SHP-01 unit tests (no Play needed): the receipt router (Systems/Receipts) with a fake environment,
-- the pure purchase rules (Logic/PurchaseLogic) and the offer config (Shared/Products).
-- SHP-01-AC1: the same PurchaseId twice, and again after 150 newer receipts, grants once;
-- PurchaseGranted only after the save that holds the PurchaseId. Also: a failed save returns
-- NotProcessedYet and leaves nothing durable, unknown and placeholder products are refused,
-- restricted users (R16) cannot be prompted for paid rate boosts. The engine half is
-- PurchasesEngine.spec; the release check of the real ids is Products.spec (AC2). Spec rev 128: the
-- router is exercised with the festival offer and fake handlers (the Thaw Charge token that served
-- here is retired); retired products and "no offer grants a pet" are NoPetSales.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Products = require(Shared:WaitForChild("Products")) :: any
local PurchaseLogic = require(Shared.Logic:WaitForChild("PurchaseLogic")) :: any
local Biomes = require(Shared.Config:WaitForChild("Biomes")) :: any
local Server = ServerScriptService:WaitForChild("Server")
local Receipts = require(Server:WaitForChild("Systems"):WaitForChild("Receipts")) :: any
local Migrate = require(Server:WaitForChild("Data"):WaitForChild("Migrate")) :: any

local GRANTED, NOT_YET = "PurchaseGranted", "NotProcessedYet"
local R16_KEYS = { "wideBeam", "doubleHeat", "twinBeam", "heatRush" }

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

-- A copy of a real offer with a registered-looking id (the shipped config has placeholders only).
local function registered(key: string, id: number): any
	local offer = table.clone(Products.byKey[key])
	offer.id = id
	return offer
end

-- TOKEN_ID: the festival offer with a fake handler that counts `tokens` (a plain saved grant)
local TOKEN_ID, RUSH_ID, POUCH_ID = 101, 102, 103

-- A fake world for the router: one player, one profile, a store that keeps a deep copy of each save.
local function world(userId: number, opts: any?): (any, any)
	local o: any = opts or {}
	local profile: any = {
		purchases = {},
		pendingGrants = {},
		tokens = 0,
		boosts = { heatUntil = 0, incomeUntil = 0 },
		oneTime = {},
	}
	local state: any = {
		profile = profile,
		player = { UserId = userId, Name = `fake{userId}` },
		clock = 1000000,
		saveOk = true,
		lateWrite = false, -- a failed save whose write still lands in the store
		staleSave = false, -- the save that lands is one taken before the receipt was recorded
		granted = {} :: { any }, -- onGranted calls { key, applied }
		saves = 0,
		tokensAtSave = {} :: { number },
		stored = nil :: any,
		applyOk = true,
		checkOk = true,
		inServer = true,
		hasProfile = true,
		logs = {} :: { string },
	}
	local offers: { [number]: any } = {
		[TOKEN_ID] = registered("festival", TOKEN_ID),
		[RUSH_ID] = registered("heatRush", RUSH_ID),
		[POUCH_ID] = registered("coinsS", POUCH_ID),
	}
	local env: any = {
		offerForProduct = function(id: number): any
			return offers[id]
		end,
		playerFor = function(uid: number): any
			return if uid == userId and state.inServer then state.player else nil
		end,
		profileFor = function(_player: any): any
			return if state.hasProfile then state.profile else nil
		end,
		save = function(_player: any, confirm: (any) -> boolean): boolean
			state.saves += 1
			table.insert(state.tokensAtSave, state.profile.tokens)
			if o.onSave then
				o.onSave()
			end
			if not state.saveOk then
				if state.lateWrite then
					state.stored = deepCopy(state.profile)
				end
				return false
			end
			local copy = deepCopy(state.profile)
			if state.staleSave then
				copy.purchases = {}
				copy.pendingGrants = {}
			end
			state.stored = copy
			return confirm(copy)
		end,
		handlers = {
			festival = {
				check = function(): (boolean, string?)
					if state.checkOk then
						return true
					end
					return false, "refused for the test"
				end,
				apply = function(_player: any, p: any): boolean
					if not state.applyOk then
						return false
					end
					p.tokens += 1
					return true
				end,
			},
			boost = {
				-- as Systems/Purchases' boost handler (Codex audit 2026-12-09 M3: every bought minute)
				apply = function(_player: any, p: any, offer: any): boolean
					local field = PurchaseLogic.BOOST_FIELD[offer.key]
					p.boosts[field] = PurchaseLogic.extendPaid(p.boosts[field], state.clock, offer.minutes * 60)
					return true
				end,
			},
			coins = {
				stage = function(): number?
					return 400
				end,
				apply = function(_player: any, p: any, _offer: any, entry: any): boolean
					p.coins = (p.coins or 0) + entry.n
					return true
				end,
			},
		},
		now = function(): number
			return state.clock
		end,
		wait = o.wait,
		log = function(message: string)
			table.insert(state.logs, message)
		end,
		onGranted = function(_player: any, offer: any, _purchaseId: string, _info: any, applied: boolean)
			table.insert(state.granted, { offer.key, applied })
		end,
	}
	-- Keep the generic receipt router stress fixtures independent of the catalogue.
	env.handlers.voucher = {
		check = function(player: any, data: any, offer: any)
			local fn = env.handlers[offer.useKind].check
			if fn then
				return fn(player, data, offer)
			end
			return true, nil
		end,
		stage = function(player: any, data: any, offer: any)
			local fn = env.handlers[offer.useKind].stage
			return if fn then fn(player, data, offer) else nil
		end,
		apply = function(player: any, data: any, offer: any, entry: any)
			return env.handlers[offer.useKind].apply(player, data, offer, entry)
		end,
	}
	return env, state
end

local function receipt(userId: number, purchaseId: string, productId: number): { [string]: any }
	return { PurchaseId = purchaseId, PlayerId = userId, ProductId = productId, CurrencySpent = 49 }
end

return function(t: any)
	-- AC1 ---------------------------------------------------------------------------------------
	t.test("SHP-01-AC1 the same PurchaseId delivered twice grants once", function()
		local env, state = world(-9101)
		local d1, r1 = Receipts.process(receipt(-9101, "A", TOKEN_ID), env)
		local d2, r2 = Receipts.process(receipt(-9101, "A", TOKEN_ID), env)
		t.expect(d1).toBe(GRANTED)
		t.expect(r1).toBe("granted")
		t.expect(d2).toBe(GRANTED)
		t.expect(r2).toBe("duplicate")
		t.expect(state.profile.tokens).toBe(1)
		t.expect(state.saves).toBe(1)
	end)

	t.test("SHP-01-AC1 the same PurchaseId once more after 150 newer receipts grants nothing", function()
		local env, state = world(-9102)
		t.expect((Receipts.process(receipt(-9102, "first", TOKEN_ID), env))).toBe(GRANTED)
		for i = 1, 150 do
			state.clock += 1
			t.expect((Receipts.process(receipt(-9102, `newer{i}`, TOKEN_ID), env))).toBe(GRANTED)
		end
		state.clock += 1
		local d, r = Receipts.process(receipt(-9102, "first", TOKEN_ID), env)
		t.expect(d).toBe(GRANTED)
		t.expect(r).toBe("duplicate")
		t.expect(state.profile.tokens).toBe(151)
		t.expect(count(state.profile.purchases)).toBe(151)
		t.expect(count(state.profile.pendingGrants)).toBe(0)
	end)

	t.test("SHP-01-AC1 PurchaseGranted only after the save that holds the PurchaseId", function()
		local env, state = world(-9103)
		local d = Receipts.process(receipt(-9103, "A", TOKEN_ID), env)
		t.expect(d).toBe(GRANTED)
		-- at save time the goods were not applied yet; the stored copy holds the receipt and its
		-- pending grant, so a crash right after the save still delivers the goods at the next load
		t.expect(state.tokensAtSave[1]).toBe(0)
		t.expect(state.stored.purchases.A ~= nil).toBe(true)
		t.expect(state.stored.pendingGrants.A ~= nil).toBe(true)
		t.expect(state.stored.pendingGrants.A.k).toBe("festival")
		-- after the grant the pending entry is gone in memory
		t.expect(state.profile.pendingGrants.A).toBe(nil)
		t.expect(state.profile.tokens).toBe(1)
	end)

	-- Save failure --------------------------------------------------------------------------------
	t.test("a failed save returns NotProcessedYet, grants nothing and leaves nothing in the profile", function()
		local env, state = world(-9104)
		state.saveOk = false
		local d, r = Receipts.process(receipt(-9104, "A", TOKEN_ID), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(r).toBe("save failed")
		t.expect(state.profile.tokens).toBe(0)
		t.expect(state.profile.purchases.A).toBe(nil)
		t.expect(state.profile.pendingGrants.A).toBe(nil)
		t.expect(state.stored).toBe(nil)
		-- the redelivery after the store recovers grants exactly once
		state.saveOk = true
		t.expect((Receipts.process(receipt(-9104, "A", TOKEN_ID), env))).toBe(GRANTED)
		t.expect((Receipts.process(receipt(-9104, "A", TOKEN_ID), env))).toBe(GRANTED)
		t.expect(state.profile.tokens).toBe(1)
		t.expect(#state.granted).toBe(1)
	end)

	t.test("unconfirmed receipts never evict confirmed receipts at capacity", function()
		for _, product in { TOKEN_ID, 923456 } do
			for _, failure in { "throw", "refuse", "stale" } do
				local env, state = world(-9119)
				env.retiredForProduct = function(productId: number)
					return if productId == 923456 then Products.retiredByKey.charge else nil
				end
				local ledger = state.profile.purchases
				-- 299 live receipts and one past the retention: the new one fits, and its save would prune
				for i = 1, PurchaseLogic.MAX_RECEIPTS do
					ledger[tostring(i)] = state.clock - i
				end
				ledger[tostring(PurchaseLogic.MAX_RECEIPTS)] = state.clock - PurchaseLogic.RETENTION_SECONDS - 1
				local expected = table.clone(ledger)
				local save = env.save
				env.save = function(_, confirmed)
					if failure == "throw" then
						error("simulated exception")
					end
					return failure == "stale" and confirmed({ purchases = {} })
				end
				local _, failed = Receipts.process(receipt(-9119, "retry", product), env)
				t.expect(failed).toBe("save failed")
				t.expect(ledger.retry).toBe(nil)
				t.expect(state.profile.pendingGrants.retry).toBe(nil)
				env.save = save
				t.expect(ledger).toEqual(expected)
				local _, why = Receipts.process(receipt(-9119, tostring(PurchaseLogic.MAX_RECEIPTS), TOKEN_ID), env)
				t.expect(why).toBe("duplicate")
				t.expect(state.profile.tokens).toBe(0)
			end
		end
	end)

	t.test("a full ledger of same-second receipts evicts none: new receipts wait until the retention ends", function()
		local env, state = world(-9119)
		env.retiredForProduct = function()
			return Products.retiredByKey.charge
		end
		for i = 1, PurchaseLogic.MAX_RECEIPTS do
			state.profile.purchases["old" .. i] = state.clock
		end
		local before = table.clone(state.profile.purchases)
		for _, info in { receipt(-9119, "A", 923456), receipt(-9119, "B", TOKEN_ID) } do
			local d, why = Receipts.process(info, env)
			t.expect(d).toBe(NOT_YET)
			t.expect(why).toBe("ledger full")
		end
		t.expect(state.profile.purchases).toEqual(before)
		t.expect(state.saves).toBe(0)
		-- every old receipt is still a duplicate
		t.expect(select(2, Receipts.process(receipt(-9119, "old1", TOKEN_ID), env))).toBe("duplicate")
		-- once they pass the retention, the waiting receipt settles and they go with its save
		state.clock += PurchaseLogic.RETENTION_SECONDS + 1
		local info = receipt(-9119, "A", 923456)
		t.expect((Receipts.process(info, env))).toBe(GRANTED)
		t.expect(state.stored.purchases.A).toBe(state.clock)
		t.expect(count(state.stored.purchases)).toBe(1)
		local _, why = Receipts.process(info, env)
		t.expect(why).toBe("duplicate")
		t.expect(state.saves).toBe(1)
		t.expect(state.profile.tokens).toBe(0)
	end)

	t.test("throwing saves leave neither a duplicate nor a recoverable grant, including retired receipts", function()
		for _, retired in { false, true } do
			local env, state = world(-9119)
			local id = if retired then 923456 else TOKEN_ID
			env.retiredForProduct = function(productId: number)
				return if productId == 923456 then Products.retiredByKey.charge else nil
			end
			local save = env.save
			env.save = function()
				error("simulated save exception")
			end
			local info = receipt(-9119, "thrown", id)
			local decision, reason = Receipts.process(info, env)
			t.expect(decision).toBe(NOT_YET)
			t.expect(reason).toBe("save failed")
			t.expect(state.profile.purchases.thrown).toBe(nil)
			t.expect(state.profile.pendingGrants.thrown).toBe(nil)
			t.expect(Receipts.recover(env, state.player, -9119, state.profile)).toBe(0)
			t.expect(state.profile.tokens).toBe(0)
			env.save = save
			t.expect((Receipts.process(info, env))).toBe(GRANTED)
			t.expect(state.stored.purchases.thrown).toBe(state.clock)
			t.expect((Receipts.process(info, env))).toBe(GRANTED)
			t.expect(state.saves).toBe(1)
			t.expect(state.profile.tokens).toBe(if retired then 0 else 1)
		end
	end)

	t.test("a write that lands after the save gave up is applied once at the next load", function()
		local env, state = world(-9113)
		state.saveOk = false
		state.lateWrite = true
		local d = Receipts.process(receipt(-9113, "A", TOKEN_ID), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(state.profile.tokens).toBe(0)
		t.expect(state.stored.purchases.A ~= nil).toBe(true) -- not granted, but in the store
		-- the server goes down before the next save; the next session loads the late write
		state.profile = deepCopy(state.stored)
		state.saveOk = true
		t.expect(Receipts.recover(env, state.player, -9113, state.profile)).toBe(1)
		t.expect((Receipts.process(receipt(-9113, "A", TOKEN_ID), env))).toBe(GRANTED)
		t.expect(state.profile.tokens).toBe(1)
	end)

	t.test("a save that lands without the PurchaseId (an older auto-save) does not confirm it", function()
		local env, state = world(-9105)
		state.staleSave = true
		local d, r = Receipts.process(receipt(-9105, "A", TOKEN_ID), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(r).toBe("save failed")
		t.expect(state.profile.tokens).toBe(0)
		t.expect(state.profile.purchases.A).toBe(nil)
		t.expect(state.stored.purchases.A).toBe(nil)
	end)

	-- Refusals ------------------------------------------------------------------------------------
	t.test("an unknown product is refused before anything is recorded", function()
		local env, state = world(-9106)
		local d, r = Receipts.process(receipt(-9106, "A", 999999), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(r).toBe("unknown product")
		t.expect(state.saves).toBe(0)
		t.expect(count(state.profile.purchases)).toBe(0)
		-- a pass id is not a developer product either
		local passEnv = table.clone(env)
		passEnv.offerForProduct = function(): any
			local pass = registered("vip", 555)
			pass.kind = "pass"
			return pass
		end
		t.expect((Receipts.process(receipt(-9106, "B", 555), passEnv))).toBe(NOT_YET)
	end)

	t.test("placeholder ids are refused for prompts and receipts", function()
		t.expect(Products.PLACEHOLDER_ID).toBe(0)
		for _, bad in { 0, -5, 1.5, 0 / 0 } do
			local o = registered("heatRush", 1)
			o.id = bad
			t.expect(Products.isPlaceholder(o)).toBe(true)
			t.expect(PurchaseLogic.promptRefusal(o, { restricted = false })).toBe("unavailable")
		end
		t.expect(Products.isPlaceholder(registered("heatRush", 123))).toBe(false)
		-- every offer still on a placeholder never resolves and is never prompted
		for _, offer in Products.placeholders() do
			t.expect(Products.offerForProduct(offer.id)).toBe(nil)
			t.expect(Products.offerForPass(offer.id)).toBe(nil)
			t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false })).toBe("unavailable")
			local env, state = world(-9107)
			env.offerForProduct = Products.offerForProduct
			local d = Receipts.process(receipt(-9107, `p-{offer.key}`, offer.id), env)
			t.expect(d).toBe(NOT_YET)
			t.expect(state.saves).toBe(0)
		end
	end)

	t.test("R16: restricted users cannot be prompted for paid rate boosts", function()
		local flagged = {}
		for _, offer in Products.list do
			if offer.rateBoost then
				table.insert(flagged, offer.key)
			end
		end
		table.sort(flagged)
		local expected = table.clone(R16_KEYS)
		table.sort(expected)
		t.expect(flagged).toEqual(expected)
		local now = 1000000
		for i, offer in Products.list do
			local o = registered(offer.key, 1000 + i)
			local restricted = PurchaseLogic.promptRefusal(o, { restricted = true, now = now })
			local open = PurchaseLogic.promptRefusal(o, { restricted = false, now = now })
			if offer.withdrawn then
				t.expect(restricted).toBe("unavailable")
				t.expect(open).toBe("unavailable")
			elseif offer.rateBoost then
				t.expect(restricted).toBe("restricted")
				t.expect(open == "restricted").toBe(false)
			else
				t.expect(restricted).toBe(nil)
			end
		end
	end)

	t.test("a refused grant check records nothing", function()
		local env, state = world(-9108)
		state.checkOk = false
		local d, r = Receipts.process(receipt(-9108, "S", TOKEN_ID), env)
		t.expect(d).toBe(NOT_YET)
		t.expect(r).toBe("refused for the test")
		t.expect(state.saves).toBe(0)
		t.expect(count(state.profile.purchases)).toBe(0)
		state.checkOk = true
		t.expect((Receipts.process(receipt(-9108, "S", TOKEN_ID), env))).toBe(GRANTED)
		t.expect(state.profile.tokens).toBe(1)
	end)

	t.test("buyer not on this server or without a profile: NotProcessedYet, nothing recorded", function()
		local env, state = world(-9109)
		state.inServer = false
		t.expect(select(2, Receipts.process(receipt(-9109, "A", TOKEN_ID), env))).toBe("not in server")
		state.inServer = true
		state.hasProfile = false
		t.expect(select(2, Receipts.process(receipt(-9109, "A", TOKEN_ID), env))).toBe("no profile")
		t.expect(state.saves).toBe(0)
		t.expect(count(state.profile.purchases)).toBe(0)
	end)

	t.test("malformed receipts are refused", function()
		local env, state = world(-9110)
		local bad: { any } = {
			"nope",
			{ PlayerId = -9110, ProductId = TOKEN_ID },
			{ PurchaseId = "", PlayerId = -9110, ProductId = TOKEN_ID },
			{ PurchaseId = string.rep("x", 129), PlayerId = -9110, ProductId = TOKEN_ID },
			{ PurchaseId = "A", PlayerId = 0 / 0, ProductId = TOKEN_ID },
			{ PurchaseId = "A", PlayerId = -9110, ProductId = 0 },
			{ PurchaseId = "A", PlayerId = -9110, ProductId = 1.5 },
		}
		for _, info in bad do
			t.expect((Receipts.process(info, env))).toBe(NOT_YET)
		end
		t.expect(state.saves).toBe(0)
	end)

	-- Pending grants ----------------------------------------------------------------------------
	t.test("a grant that cannot apply yet stays pending and is applied once later", function()
		local env, state = world(-9111)
		state.applyOk = false
		local d, r = Receipts.process(receipt(-9111, "A", TOKEN_ID), env)
		t.expect(d).toBe(GRANTED) -- saved: the purchase is durable, the goods follow
		t.expect(r).toBe("pending")
		t.expect(state.profile.pendingGrants.A ~= nil).toBe(true)
		t.expect(state.profile.tokens).toBe(0)
		local waiting: { any } = { "festival", false }
		t.expect(state.granted[1]).toEqual(waiting) -- onGranted(applied = false): the player is told it waits
		t.expect(PurchaseLogic.hasPendingKey(state.profile, "festival")).toBe(true)
		t.expect(PurchaseLogic.hasPendingKey(state.profile, "coinsS")).toBe(false)
		-- an in-session retry that still cannot apply keeps it (quietly)
		local logs = #state.logs
		t.expect(Receipts.recover(env, state.player, -9111, state.profile, true)).toBe(0)
		t.expect(#state.logs).toBe(logs)
		state.applyOk = true
		local applied, keys = Receipts.recover(env, state.player, -9111, state.profile, true)
		t.expect(applied).toBe(1)
		t.expect(keys).toEqual({ "festival" })
		t.expect(Receipts.recover(env, state.player, -9111, state.profile)).toBe(0)
		t.expect((Receipts.process(receipt(-9111, "A", TOKEN_ID), env))).toBe(GRANTED)
		t.expect(state.profile.tokens).toBe(1)
	end)

	t.test("a pending grant left by a crash after the save is applied at load, once", function()
		local env, state = world(-9112)
		state.profile.purchases.X = 999000
		state.profile.pendingGrants.X = { k = "festival", at = 999000 }
		t.expect(Receipts.recover(env, state.player, -9112, state.profile)).toBe(1)
		t.expect(state.profile.tokens).toBe(1)
		local d, r = Receipts.process(receipt(-9112, "X", TOKEN_ID), env)
		t.expect(d).toBe(GRANTED)
		t.expect(r).toBe("duplicate")
		t.expect(state.profile.tokens).toBe(1)
	end)

	t.test("two deliveries of one PurchaseId at the same time grant once", function()
		-- delivery 1 yields inside its save; delivery 2 waits for the player's lock; then 1 finishes
		local env, state = world(-9113, {
			onSave = function()
				coroutine.yield()
			end,
			wait = function()
				coroutine.yield()
			end,
		})
		local results = {}
		local c1 = coroutine.create(function()
			results[1] = Receipts.process(receipt(-9113, "A", TOKEN_ID), env)
		end)
		local c2 = coroutine.create(function()
			results[2] = Receipts.process(receipt(-9113, "A", TOKEN_ID), env)
		end)
		coroutine.resume(c1) -- recorded, waiting in save
		coroutine.resume(c2) -- waiting for the lock
		t.expect(results[2]).toBe(nil)
		coroutine.resume(c1) -- save done, goods applied, lock released
		coroutine.resume(c2) -- sees the ledger entry
		t.expect(results[1]).toBe(GRANTED)
		t.expect(results[2]).toBe(GRANTED)
		t.expect(state.profile.tokens).toBe(1)
		t.expect(state.saves).toBe(1)
	end)

	t.test("coin pack amount is fixed when recorded and saved with the receipt", function()
		local env, state = world(-9114)
		t.expect((Receipts.process(receipt(-9114, "C", POUCH_ID), env))).toBe(GRANTED)
		t.expect(state.stored.pendingGrants.C.n).toBe(400)
		t.expect((state.profile :: any).coins).toBe(400)
	end)

	-- Ledger bounds -----------------------------------------------------------------------------
	t.test("ledger: 90-day retention, at most 300 live receipts, none evicted, pending grants never dropped", function()
		local now = 100000000
		local day = 24 * 3600
		local ledger: any = { purchases = {}, pendingGrants = {} }
		ledger.purchases.old = now - 91 * day
		ledger.purchases.oldPending = now - 200 * day
		ledger.pendingGrants.oldPending = { k = "festival", at = now - 200 * day }
		ledger.purchases.recent = now - 89 * day
		t.expect(PurchaseLogic.prune(ledger, now)).toBe(1)
		t.expect(ledger.purchases.old).toBe(nil)
		t.expect(ledger.purchases.oldPending ~= nil).toBe(true)
		t.expect(ledger.purchases.recent ~= nil).toBe(true)
		-- 2 live so far (recent, oldPending); 298 more fill the ledger
		t.expect(PurchaseLogic.liveCount(ledger, now)).toBe(2)
		for i = 1, PurchaseLogic.MAX_RECEIPTS - 3 do
			ledger.purchases[`r{i}`] = now - 400 + i
		end
		t.expect(PurchaseLogic.ledgerFull(ledger, now)).toBe(false)
		ledger.purchases.last = now
		t.expect(PurchaseLogic.ledgerFull(ledger, now)).toBe(true)
		-- a ledger over the bound (an older build) loses nothing that is live, nor a receipt another
		-- server stamped ahead of this server's clock
		for i = 1, 99 do
			ledger.purchases[`over{i}`] = now
		end
		ledger.purchases.ahead = now + 3600
		t.expect(PurchaseLogic.prune(ledger, now)).toBe(0)
		t.expect(count(ledger.purchases)).toBe(PurchaseLogic.MAX_RECEIPTS + 100)
		-- receipts leave only by age
		t.expect(PurchaseLogic.prune(ledger, now + day)).toBe(0) -- `recent` is exactly 90 days old
		t.expect(PurchaseLogic.prune(ledger, now + day + 1)).toBe(1) -- `recent`
		t.expect(PurchaseLogic.ledgerFull(ledger, now + day + 1)).toBe(true)
		PurchaseLogic.prune(ledger, now + 91 * day)
		t.expect(count(ledger.purchases)).toBe(1) -- oldPending
		t.expect(PurchaseLogic.ledgerFull(ledger, now + 91 * day)).toBe(false)
		t.expect(PurchaseLogic.MAX_RECEIPTS > 150).toBe(true)
	end)

	-- Boosts, festival, coin packs ------------------------------------------------------------------
	t.test("R14 time caps apply at use and voucher stack caps apply at prompt", function()
		local now = 5000
		t.expect(PurchaseLogic.extendUntil(0, now, 900, 14400)).toBe(now + 900)
		t.expect(PurchaseLogic.extendUntil(now + 600, now, 900, 14400)).toBe(now + 1500)
		t.expect(PurchaseLogic.extendUntil(now + 14000, now, 900, 14400)).toBe(now + 14400)
		t.expect(PurchaseLogic.hasRoom(now + 13500, now, 900, 14400)).toBe(true)
		t.expect(PurchaseLogic.hasRoom(now + 13501, now, 900, 14400)).toBe(false)
		local rush = registered("heatRush", 7)
		local ctx = { restricted = false, now = now, boostUntil = now + 14000 }
		t.expect(PurchaseLogic.promptRefusal(rush, ctx)).toBe(nil)
		ctx.boostUntil = now
		t.expect(PurchaseLogic.promptRefusal(rush, ctx)).toBe(nil)
		local fest = registered("festival", 8)
		t.expect(PurchaseLogic.promptRefusal(fest, { restricted = true, now = now, festivalUntil = now + 7000 }))
			.toBe(nil)
		t.expect(PurchaseLogic.promptRefusal(fest, { restricted = true, now = now, festivalUntil = 0 })).toBe(nil)
		t.expect(PurchaseLogic.promptRefusal(fest, { restricted = false, voucherCount = 999 })).toBe("vouchers full")
		t.expect(PurchaseLogic.promptRefusal(fest, { restricted = false, voucherCount = 998 })).toBe(nil)
	end)

	t.test("R48 product prompts allow a spare unlock and reject an overlapping prompt", function()
		for _, key in { "incomeRush", "vip" } do
			local offer = registered(key, 3)
			t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false, inProgress = true })).toBe("in progress")
			t.expect(PurchaseLogic.promptRefusal(offer, { restricted = false, ownsPass = true })).toBe(nil)
		end
		t.expect(PurchaseLogic.BOOST_FIELD.heatRush).toBe("heatUntil")
		t.expect(PurchaseLogic.BOOST_FIELD.incomeRush).toBe("incomeUntil")
	end)

	t.test("coin packs: minutes of income, at least the minimum x best zone base (§10)", function()
		local s, m, l = Products.byKey.coinsS, Products.byKey.coinsM, Products.byKey.coinsL
		t.expect(PurchaseLogic.coinPackAmount(s, 0, 1)).toBe(400)
		t.expect(PurchaseLogic.coinPackAmount(m, 0, 1)).toBe(2000)
		t.expect(PurchaseLogic.coinPackAmount(l, 0, 10)).toBe(90000)
		t.expect(PurchaseLogic.coinPackAmount(s, 10, 1)).toBe(3000) -- 5 min x 10/s
		-- 75 min x 2.5/s = 11,250, rounded to 2 significant digits (SHP-02: the shop shows "11K" exactly)
		t.expect(PurchaseLogic.coinPackAmount(l, 2.5, 1)).toBe(11000)
		t.expect(PurchaseLogic.coinPackAmount(l, 2.6, 1)).toBe(12000) -- 11,700 rounds half up
		t.expect(PurchaseLogic.coinPackAmount(s, 0 / 0, 1)).toBe(400)
		t.expect(PurchaseLogic.coinPackAmount(Products.byKey.heatRush, 10, 1)).toBe(nil)
		t.expect(PurchaseLogic.bestZoneBase({ [Biomes.starter.id] = true })).toBe(Biomes.starter.rules.income)
		local second = Biomes.list[2]
		t.expect(PurchaseLogic.bestZoneBase({ [Biomes.starter.id] = true, [second.id] = true }))
			.toBe(second.rules.income)
	end)

	t.test("platform lookups: pcall with retries, then give up", function()
		local calls = 0
		local waits = {}
		local ok, value = PurchaseLogic.retry(function()
			calls += 1
			if calls < 3 then
				error("http")
			end
			return "yes"
		end, { 1, 2, 4 }, function(s: number)
			table.insert(waits, s)
		end)
		t.expect(ok).toBe(true)
		t.expect(value).toBe("yes")
		t.expect(calls).toBe(3)
		t.expect(waits).toEqual({ 1, 2 })
		calls = 0
		local ok2 = PurchaseLogic.retry(function()
			calls += 1
			error("down")
		end, { 1, 2, 4 }, function() end)
		t.expect(ok2).toBe(false)
		t.expect(calls).toBe(4)
	end)

	-- Save data ---------------------------------------------------------------------------------
	t.test("save data: older saves get the ledger fields; malformed entries are dropped, valid kept", function()
		local old: any = { version = Migrate.CURRENT, coins = 5, purchases = { kept = 123 } }
		Migrate.run(old)
		t.expect(old.version).toBe(Migrate.CURRENT) -- additive fields, no version bump
		t.expect(type(old.pendingGrants)).toBe("table")
		t.expect(old.charges).toBe(nil) -- rev 128: the Thaw Charge tokens field is gone
		t.expect(old.purchases.kept).toBe(123)
		old.purchases.bad = "x"
		old.purchases[7] = 1
		old.pendingGrants.ok = { k = "festival", at = 10 }
		old.pendingGrants.noKey = { at = 10 }
		old.pendingGrants.notTable = 5
		old.pendingGrants.badTime = { k = "vip", at = "bad" }
		old.charges = -2.5
		local recovered: { string } = {}
		local repaired = Migrate.sanitize(old, recovered)
		t.expect(#repaired >= 5).toBe(true)
		t.expect(old.purchases.kept).toBe(123)
		t.expect(old.purchases.bad).toBe(nil)
		t.expect(old.purchases[7]).toBe(nil)
		t.expect(old.pendingGrants.ok).toBe(nil)
		t.expect(old.vouchers.festival).toBe(1)
		Migrate.sanitize(old, recovered)
		t.expect(table.concat(recovered, ",")).toBe("festival")
		t.expect(old.vouchers.vip).toBe(nil)
		t.expect(old.voucherStats.bought.festival).toBe(1)
		t.expect(old.pendingGrants.noKey).toBe(nil)
		t.expect(old.pendingGrants.notTable).toBe(nil)
		t.expect(old.charges).toBe(nil) -- unused tokens are ignored and cleared (rev 128)
		-- a kept pending grant always has its receipt (else its redelivery would grant again)
		t.expect(old.purchases.ok).toBe(10)
		-- a ledger field of the wrong type is reset, so the player can still be served receipts
		old.pendingGrants = "broken"
		Migrate.sanitize(old)
		t.expect(type(old.pendingGrants)).toBe("table")
	end)

	-- Offer config --------------------------------------------------------------------------------
	t.test("§10 offers: kinds, prices, grant kinds (rev 128: no Starter Pack, no Thaw Charge)", function()
		local expected: { [string]: { any } } = {
			wideBeam = { "product", 79 },
			doubleCoins = { "product", 149 },
			exhibitPlus = { "product", 199 },
			doubleHeat = { "product", 249 },
			twinBeam = { "product", 349 },
			vip = { "product", 399 },
			heatRush = { "product", 39 },
			incomeRush = { "product", 59 },
			coinsS = { "product", 29 },
			coinsM = { "product", 99 },
			coinsL = { "product", 299 },
			festival = { "product", 149 },
		}
		t.expect(#Products.list).toBe(12)
		for _, offer in Products.list do
			local e = expected[offer.key]
			t.expect(e ~= nil).toBe(true)
			t.expect(offer.kind).toBe(e[1])
			t.expect(offer.price).toBe(e[2])
			t.expect((offer.kind == "product") == (offer.grant ~= nil)).toBe(true)
		end
		t.expect(Products.byKey.heatRush.minutes).toBe(15)
		t.expect(Products.byKey.incomeRush.minutes).toBe(30)
		t.expect(Products.byKey.festival.minutes).toBe(15)
		t.expect(Products.byKey.starter).toBe(nil)
		t.expect(Products.byKey.charge).toBe(nil)
		-- the owner's 2026-12-06 wording: the coin pack lines carry no "(exact amount shown)"; the exact
		-- amount is the card's state line (ShopLogic, "Gives 41K Coins")
		for _, key in { "coinsS", "coinsM", "coinsL" } do
			t.expect(`{key}:{string.find(Products.byKey[key].effect, "(", 1, true) == nil}`).toBe(`{key}:true`)
		end
	end)

	t.test("Codex M3: a receipt that settles after the stored time grew grants every bought minute, once", function()
		local now = 5000
		-- the old grant capped at now + 4 h: 15 min bought at 3 h 53 min left kept only 100 s of it
		t.expect(PurchaseLogic.extendUntil(now + 14000, now, 900, 14400)).toBe(now + 14400)
		t.expect(PurchaseLogic.extendPaid(now + 14000, now, 900)).toBe(now + 14900)
		t.expect(PurchaseLogic.extendPaid(now - 50, now, 900)).toBe(now + 900) -- an ended boost starts now
		t.expect(PurchaseLogic.extendPaid(0 / 0, now, 900)).toBe(now + 900)
		t.expect(PurchaseLogic.extendPaid(now, now, -60)).toBe(now) -- never takes time away
		-- the festival (2 h cap) on a server where other receipts already filled it
		t.expect(PurchaseLogic.extendPaid(now + 7000, now, 900)).toBe(now + 7900)
		-- a free grant (achievement rush) never shortens time a receipt put past the cap
		t.expect(PurchaseLogic.extendUntil(now + 14900, now, 600, 14400)).toBe(now + 14900)
		t.expect(PurchaseLogic.extendUntil(now + 14000, now, 600, 14400)).toBe(now + 14400)
		-- the voucher can be bought even at the cap
		local rush = registered("heatRush", 7)
		t.expect(PurchaseLogic.promptRefusal(rush, { restricted = false, now = now, boostUntil = now + 14900 }))
			.toBe(nil)
		-- through the receipt router: a delayed Heat Rush receipt at 3 h 53 min left, then redelivered
		local env, state = world(-9301)
		state.profile.boosts.heatUntil = state.clock + 14000
		local d1 = Receipts.process(receipt(-9301, "late", RUSH_ID), env)
		t.expect(d1).toBe(GRANTED)
		t.expect(state.profile.boosts.heatUntil).toBe(state.clock + 14000 + 15 * 60)
		local d2, r2 = Receipts.process(receipt(-9301, "late", RUSH_ID), env)
		t.expect(`{d2} {r2}`).toBe(`{GRANTED} duplicate`) -- idempotent: granted once
		t.expect(state.profile.boosts.heatUntil).toBe(state.clock + 14000 + 15 * 60)
	end)
end
