--!strict
-- Exercise the real receipt router, migration, voucher and trade rules on disposable tables.
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = game:GetService("ServerScriptService").Server
local Migrate = require(Server.Data.Migrate)
local Security = require(Server.Data.ItemSecurity)
local Journal = require(Server.Data.JournalLogic) :: any
local Receipts = require(Server.Systems.Receipts)
local Products = require(Shared.Products)
local Config = require(Shared.Config.Vouchers)
local Purchase = require(Shared.Logic.PurchaseLogic)
local Voucher = require(Shared.Logic.VoucherLogic)
local Trade = require(Shared.Logic.TradeLogic)
local Rewards = require(Shared.Config.Achievements)
local Achievements = require(Shared.Logic.AchievementLogic)
local now = os.time()

local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

local function fresh(): any
	local p: any = { version = 5 }
	Migrate.run(p)
	Migrate.sanitize(p)
	return p
end

return function(t: any)
	t.test("VOU-01 migration recovers each pending paid item once without refreshing a completed rush", function()
		local p: any = { version = 5, boosts = { incomeUntil = now + 14100 }, purchases = {}, pendingGrants = {} }
		p.achievements = { done = { ["gen.pack"] = 1 } }
		for i, key in { "heatRush", "coinsS", "festival" } do
			local id = "order" .. i
			p.purchases[id] = now
			p.pendingGrants[id] = { k = key, at = now }
		end
		local keys, ids = {}, {}
		for _ = 1, 2 do
			Migrate.run(p)
			Migrate.sanitize(p, keys, ids)
			t.expect(p.earnedItems).toEqual({})
			t.expect(p.vouchers).toEqual({ heatRush = 1, coinsS = 1, festival = 1 })
			t.expect(p.voucherStats.bought).toEqual(p.vouchers)
			t.expect(p.boosts.incomeUntil).toBe(now + 14100)
			t.expect(p.achievements.done["gen.pack"]).toBe(1)
			t.expect(p.pendingGrants).toEqual({})
			t.expect(#keys).toBe(3)
			t.expect(#ids).toBe(3)
			local refs: any = {}
			for i, id in ids do
				refs[id] = keys[i]
				t.expect(p.purchases[id]).toBe(now)
			end
			t.expect(refs).toEqual({ order1 = "heatRush", order2 = "coinsS", order3 = "festival" })
			t.expect(#Security.check(p, now)).toBe(0)
		end
	end)

	t.test("VOU-02 nine market offers, three redemption-only, four restricted and two earned-only", function()
		local active, free = 0, 0
		local restricted, withdrawn = {}, {}
		local kinds: any = { boost = true, unlock = true, coins = true, festival = true }
		t.expect(#Config.list).toBe(14)
		for i, offer in Products.list do
			local registered = table.clone(offer)
			registered.id = 1000 + i
			t.expect(offer.kind).toBe("product")
			t.expect(offer.grant).toBe("voucher")
			t.expect(kinds[Config.byKey[offer.key].kind]).toBe(true)
			local refusal = Purchase.promptRefusal(registered, { restricted = true })
			if offer.withdrawn then
				table.insert(withdrawn, offer.key)
				t.expect(refusal).toBe("unavailable")
				t.expect(Purchase.promptRefusal(registered, { restricted = false })).toBe("unavailable")
			else
				active += 1
				if refusal == "restricted" then
					table.insert(restricted, offer.key)
					t.expect(offer.unlisted).toBe(true)
				else
					t.expect(refusal).toBe(nil)
					free += 1
				end
				t.expect(Purchase.promptRefusal(registered, { restricted = false, voucherCount = 999 }))
					.toBe("vouchers full")
			end
		end
		table.sort(restricted)
		table.sort(withdrawn)
		t.expect(restricted).toEqual({ "doubleHeat", "heatRush", "twinBeam", "wideBeam" })
		t.expect(withdrawn).toEqual({ "coinsL", "coinsM", "coinsS" })
		t.expect(active).toBe(9)
		t.expect(free).toBe(5)
		local p = fresh()
		for _, key in { "incomeRush10", "incomeRush15" } do
			t.expect(Products.byKey[key]).toBe(nil)
			t.expect(Voucher.purchase(p, key, now)).toBe(false)
			t.expect(Voucher.adminGrant(p, key, "paid", 1)).toBe(false)
		end
		t.expect(p.vouchers).toEqual({})
	end)

	t.test("VOU-02 a real paid stack survives replay, failed save and a crash before apply", function()
		local p = fresh()
		local offer = table.clone(Products.byKey.heatRush)
		offer.id = 101
		local permits = true
		local stored: any = nil
		local applied: { [string]: number } = {}
		local env: any = {
			offerForProduct = function()
				return offer
			end,
			playerFor = function()
				return { UserId = 44 }
			end,
			profileFor = function()
				return p
			end,
			now = function()
				return now
			end,
			save = function(_player: any, confirm: any)
				if not permits then
					return false
				end
				stored = copy(p)
				return confirm(stored)
			end,
			handlers = {
				voucher = {
					apply = function(_player: any, profile: any, o: any, entry: any)
						return Voucher.purchase(profile, o.key, entry.at)
					end,
					after = function(_player: any, _profile: any, _offer: any, _entry: any, id: string)
						applied[id] = (applied[id] or 0) + 1
					end,
				},
			},
		}
		local function process(id: string): string
			local result = Receipts.process({ PlayerId = 44, ProductId = 101, PurchaseId = id }, env)
			return result
		end
		permits = false
		t.expect(process("first")).toBe("NotProcessedYet")
		t.expect(p.vouchers).toEqual({})
		t.expect(p.purchases.first).toBe(nil)
		t.expect(p.pendingGrants.first).toBe(nil)
		permits = true
		t.expect(process("first")).toBe("PurchaseGranted")
		t.expect(stored.purchases.first).toBe(now)
		t.expect(stored.pendingGrants.first.k).toBe("heatRush")
		t.expect(stored.vouchers).toEqual({})
		t.expect(process("first")).toBe("PurchaseGranted")
		t.expect(applied.first).toBe(1)
		t.expect(p.voucherStats.bought.heatRush).toBe(1)
		p = copy(stored)
		Migrate.run(p)
		Migrate.sanitize(p)
		t.expect(p.vouchers.heatRush).toBe(1)
		for i = 1, 150 do
			t.expect(process(tostring(i))).toBe("PurchaseGranted")
		end
		t.expect(process("first")).toBe("PurchaseGranted")
		t.expect(p.vouchers.heatRush).toBe(151)
		t.expect(p.voucherStats.bought.heatRush).toBe(151)
		t.expect(p.earnedItems).toEqual({})
		t.expect(#Security.check(p, now)).toBe(0)
		assert(Voucher.add(p, "heatRush", "paid", 848))
		t.expect(process("delayed")).toBe("PurchaseGranted")
		t.expect(p.vouchers.heatRush).toBe(1000)
	end)

	t.test("VOU-03 invalid quantities, forged origins and both earned-only offers fail validation", function()
		local p = fresh()
		assert(Voucher.add(p, "heatRush", "paid", 3))
		assert(Voucher.purchase(p, "heatRush", now))
		assert(Voucher.purchase(p, "heatRush", now))
		assert(Voucher.add(p, "heatRush", "earned", 5))
		local original = copy(p)
		for _, n in { 0, -1, 0 / 0, 2.5, 100, math.huge } do
			local _, why = Trade.parseOffer(2, {}, { heatRush = n })
			t.expect(why).toBe("voucher count")
		end
		local bound: { { [string]: number } } =
			{ { incomeRush10 = 1 }, { incomeRush15 = 1 }, { incomeRush10 = 1, incomeRush15 = 1 } }
		for _, forged in bound do
			local _, why = Trade.parseOffer(2, {}, forged)
			t.expect(why).toBe("bound")
		end
		local malformed: { any } = { { heatRush = { n = 1, o = "paid" } }, { [1] = 1 }, false }
		for _, forged in malformed do
			local _, why = Trade.parseOffer(2, {}, forged)
			t.expect(why).toBe("args")
		end
		for _, n in { 4, 6 } do
			t.expect(Trade.checkVouchers(p, { heatRush = n }, now)).toBe("not enough vouchers")
		end
		t.expect(Trade.checkVouchers(p, { heatRush = 3 }, now)).toBe(nil)
		t.expect(p).toEqual(original)
	end)

	t.test(
		"INV-01 and VOU-04 the 15-minute cap refuses without mutation, then a 10-minute unit fits exactly",
		function()
			local p = fresh()
			for _, key in { "incomeRush10", "incomeRush15" } do
				assert(Voucher.add(p, key, "earned", 1))
			end
			p.boosts.incomeUntil = now + 13800
			local prior = copy(p)
			local spent, why = Voucher.use(p, "incomeRush15", { now = now })
			t.expect(spent).toBe(nil)
			t.expect(why).toBe("Boost full (4 h max)")
			t.expect(p).toEqual(prior)
			t.expect(assert(Voucher.use(p, "incomeRush10", { now = now })).origin).toBe("earned")
			t.expect(p.boosts.incomeUntil).toBe(now + 14400)
			t.expect(p.earnedItems).toEqual({ incomeRush15 = 1 })
			t.expect(p.earnedStats.used).toEqual({ incomeRush10 = 1 })
			t.expect(#Security.check(p, now)).toBe(0)
			for _, origin in { "earned", "paid" } do
				local q = fresh()
				assert(Voucher.add(q, "heatRush", origin, 1))
				q.pendingTrade = "settling"
				local before = copy(q)
				local _, reason = Voucher.use(q, "heatRush", { now = now, restricted = false })
				t.expect(reason).toBe("in trade")
				t.expect((Voucher.take(q, "heatRush", origin, 1, 0))).toBe(false)
				t.expect(q).toEqual(before)
				q.pendingTrade = ""
				q.boosts.heatUntil = now + 13800
				before = copy(q)
				t.expect((Voucher.use(q, "heatRush", { now = now, restricted = false }))).toBe(nil)
				t.expect(q).toEqual(before)
				q.boosts.heatUntil = now + 13200
				t.expect(assert(Voucher.use(q, "heatRush", { now = now, restricted = false })).origin).toBe(origin)
				t.expect(q.boosts.heatUntil).toBe(now + 14100)
			end
		end
	)

	t.test("INV-01 all eleven earned rewards bank and redeem exactly 120 minutes after reload", function()
		local p = fresh()
		for _, ach in Rewards.list do
			for tier, info in ach.tiers do
				if info.reward.kind == "boost" then
					Achievements.markDone(p, ach, tier)
					local reward = Achievements.applyReward(p, ach, info.reward, now)
					t.expect(reward.id).toBe("incomeRush" .. tostring(info.reward.minutes))
					t.expect(p.achievements.done[ach.id]).toBe(tier)
				end
			end
		end
		Migrate.run(p)
		Migrate.sanitize(p)
		t.expect(p.earnedItems).toEqual({ incomeRush10 = 9, incomeRush15 = 2 })
		t.expect(p.earnedStats.got).toEqual(p.earnedItems)
		t.expect(p.boosts.incomeUntil).toBe(0)
		for key, n in copy(p.earnedItems) do
			for _ = 1, n do
				t.expect(assert(Voucher.use(p, key, { now = now })).origin).toBe("earned")
			end
		end
		t.expect(p.earnedItems).toEqual({})
		t.expect(p.vouchers).toEqual({})
		t.expect(p.earnedStats.used).toEqual({ incomeRush10 = 9, incomeRush15 = 2 })
		t.expect(p.boosts.incomeUntil).toBe(now + 7200)
		t.expect(#Security.check(p, now)).toBe(0)
	end)

	t.test("INV-02 the journal stores origin, quantity and reference once for a repeated batch", function()
		local events = {}
		local lines: { { string | number } } = {
			{ "itemIn", "paid", "buy", "purchase-1", 1 },
			{ "itemIn", "earned", "achievement", "pack", 1 },
			{ "itemOut", "paid", "use", "paid:heatRush:1", 1 },
			{ "itemOut", "earned", "use", "earned:incomeRush10:1", 1 },
			{ "itemOut", "paid", "trade", "trade-1", 2 },
			{ "itemIn", "earned", "admin", "audit-1", 1 },
			{ "itemOut", "earned", "case", "case-1", 1 },
		}
		for _, line in lines do
			local payload = {
				type = if line[2] == "paid" then "heatRush" else "incomeRush10",
				origin = line[2],
				how = line[3],
				ref = line[4],
				n = line[5],
			}
			local event = assert(Journal.event(now, line[1], payload))
			t.expect(event.d).toEqual(payload)
			table.insert(events, event)
		end
		local page = assert(Journal.appendTo(nil, 44, 1, events, "flush-1"))
		local second, why = Journal.appendTo(page, 44, 1, events, "flush-1")
		t.expect(why).toBe("dup")
		t.expect(second).toBe(nil)
		t.expect(#page.e).toBe(7)
		t.expect(page.e).toEqual(events)
	end)
end
