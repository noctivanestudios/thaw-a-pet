--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Logic = require(Shared.Logic.VoucherLogic)
local Economy = require(Shared.Config.Economy)
local Config = require(Shared.Config.Vouchers)
local Products = require(Shared.Products)
local Migrate = require(game:GetService("ServerScriptService"):WaitForChild("Server").Data.Migrate)
local now = os.time()

local function fresh(): any
	local p: any = { coins = 0, version = 6, pendingTrade = "", boosts = {}, sec = { items = {} } }
	Logic.sanitize(p, now)
	return p
end

return function(t: any)
	t.test("VOU-01 all paid products grant held units, only thaw-rate offers unlisted", function()
		local p = fresh()
		local restricted = 0
		for _, o in Products.list do
			t.expect(o.grant).toBe("voucher")
			t.expect(o.kind).toBe("product")
			t.expect(o.unlisted == true).toBe(o.rateBoost)
			if o.rateBoost then
				restricted += 1
			end
			t.expect(Logic.purchase(p, o.key, now)).toBe(true)
			t.expect(p.voucherStats.bought[o.key]).toBe(1)
			t.expect(Logic.tradable(p, o.key, now + 86399)).toBe(0)
			t.expect(Logic.tradable(p, o.key, now + 86400)).toBe(1)
			t.expect(p.unlocks[o.key]).toBe(nil)
		end
		t.expect(restricted).toBe(4)
		t.expect(Logic.totalPaid(p)).toBe(12)
		t.expect(next(p.boosts)).toBe(nil)
	end)

	t.test("VOU-01 pending receipts recover once, including a damaged timestamp, never by payload amount", function()
		local p: any = {
			version = 5,
			purchases = { a = now },
			pendingGrants = {
				a = { k = "incomeRush", at = now, n = 999 },
				b = { k = "vip", at = -1 },
				c = {
					k = "notYetKnown",
					at = now,
				},
			},
		}
		Migrate.run(p)
		local recovered: { string } = {}
		for _ = 1, 2 do
			Migrate.sanitize(p, recovered)
		end
		table.sort(recovered)
		t.expect(table.concat(recovered, ",")).toBe("incomeRush,vip")
		t.expect(p.version).toBe(7)
		t.expect(p.pendingGrants.a).toBe(nil)
		t.expect(p.pendingGrants.b).toBe(nil)
		t.expect(p.pendingGrants.c.k).toBe("notYetKnown")
		t.expect(Logic.totalPaid(p)).toBe(2)
		t.expect(p.purchases.a).toBe(now)
		t.expect(p.voucherStats.bought.incomeRush).toBe(1)
		t.expect(p.unlocks.vip).toBe(nil)
		t.expect(Logic.held(p, "vip", now)).toBe(1)
	end)

	t.test("VOU-02 unknown or restricted policy blocks all four thaw boosts even when earned", function()
		for _, o in Products.list do
			if not o.rateBoost then
				continue
			end
			for _, origin in { "paid", "earned" } do
				local p = fresh()
				t.expect(Logic.add(p, o.key, origin, 1)).toBe(true)
				for _, ctx in { { now = now }, { now = now, restricted = true } } do
					local debit, why = Logic.use(p, o.key, ctx)
					t.expect(debit).toBe(nil)
					t.expect(why).toBe("Not available for your account")
					t.expect(Logic.available(p, o.key, origin, 0)).toBe(1)
				end
				t.expect(assert(Logic.use(p, o.key, { now = now, restricted = false })).origin).toBe(origin)
			end
		end
	end)

	t.test("Income cap keeps all lengths of earned Rush and the paid voucher in Items", function()
		for _, k in { "incomeRush", "incomeRush10", "incomeRush15" } do
			local p = fresh()
			local origin = if k == "incomeRush" then "paid" else "earned"
			Logic.add(p, k, origin, 1)
			local debit, why = Logic.use(p, k, { now = now, rushBlocked = true })
			t.expect(debit).toBe(nil)
			t.expect(why).toBe("Income at cap")
			t.expect(p.boosts.incomeUntil or 0).toBe(0)
			t.expect(Logic.available(p, k, origin, 0)).toBe(1)
			t.expect(assert(Logic.use(p, k, { now = now, rushBlocked = false })).origin).toBe(origin)
		end
	end)

	t.test("INV-01 use earned, held, free in order, preserve escrow and frozen balances", function()
		local p = fresh()
		local k = "incomeRush"
		Logic.add(p, k, "paid", 3)
		Logic.purchase(p, k, now)
		Logic.add(p, k, "earned", 2)
		p.sec.items["earned:" .. k] = { n = 1 }
		p.sec.items["paid:" .. k] = { n = 1 }
		local ctx = { now = now, escrow = 1 }
		t.expect(Logic.tradable(p, k, now)).toBe(2)
		t.expect(assert(Logic.use(p, k, ctx)).origin).toBe("earned")
		t.expect(Logic.held(p, k, now)).toBe(1)
		t.expect(assert(Logic.use(p, k, ctx)).origin).toBe("paid")
		t.expect(Logic.held(p, k, now)).toBe(0)
		t.expect(assert(Logic.use(p, k, ctx)).origin).toBe("paid")
		local debit, why = Logic.use(p, k, ctx)
		t.expect(debit).toBe(nil)
		t.expect(why).toBe("in trade")
		t.expect(p.vouchers[k]).toBe(2)
		t.expect(p.earnedItems[k]).toBe(1)
		t.expect(p.earnedStats.used[k]).toBe(1)
		t.expect(p.voucherStats.used[k]).toBe(2)
		t.expect(p.boosts.incomeUntil).toBe(now + 5400)
	end)

	t.test("VOU-04 coin claims require the entire payout to fit", function()
		local p = fresh()
		Logic.add(p, "coinsM", "paid", 1)
		local ctx = {
			now = now,
			seen = 400,
			amount = 400,
			credit = function(n: number)
				p.coins += n
				return true
			end,
		}
		for _, room in { 0, 1, 399 } do
			p.coins = Economy.MAX_COINS - room
			local result, why = Logic.use(p, "coinsM", ctx)
			t.expect(result).toBe(nil)
			t.expect(why).toBe("Coins full")
			t.expect(p.coins).toBe(Economy.MAX_COINS - room)
			t.expect(p.vouchers.coinsM).toBe(1)
			t.expect(p.voucherStats.used.coinsM).toBe(nil)
		end
		p.coins = Economy.MAX_COINS - 400
		t.expect(Logic.use(p, "coinsM", ctx) ~= nil).toBe(true)
		t.expect(p.coins).toBe(Economy.MAX_COINS)
		t.expect(p.voucherStats.used.coinsM).toBe(1)
	end)
	t.test("SAFE-04 a traded or earned pack redeems against the actual debit, failed credit restores holds", function()
		local Guard = require(game:GetService("ServerScriptService").Server.Logic.EconomyGuardLogic) :: any
		for _, origin in { "paid", "earned" } do
			local p = fresh()
			local stack = if origin == "paid" then p.vouchers else p.earnedItems
			local stats = if origin == "paid" then p.voucherStats else p.earnedStats
			stack.coinsM = 1
			if origin == "paid" then
				p.voucherHolds = { { t = "coinsM", n = 1, u = now + 3600 } }
			end
			local ctx: any = {
				now = now,
				amount = 400,
				seen = 400,
				credit = function()
					return false
				end,
			}
			t.expect(Logic.use(p, "coinsM", ctx)).toBe(nil)
			t.expect(stack.coinsM).toBe(1)
			t.expect(stats.used.coinsM).toBe(nil)
			if origin == "paid" then
				t.expect(p.voucherHolds[1].u).toBe(now + 3600)
			end
			ctx.credit = function(n: number, o: string, s: number, u: number)
				return Guard.matchesDebit(
					p,
					{ origin = o, sku = "coinsM", amount = n, serial = s, units = u },
					"coinsM",
					400,
					`voucher/{origin}/coinsM/1`
				)
			end
			t.expect(Logic.use(p, "coinsM", ctx) ~= nil).toBe(true)
			t.expect(stack.coinsM).toBe(nil)
			t.expect(stats.used.coinsM).toBe(1)
		end
	end)
	t.test("VOU-02 coin preview, wallet failure, higher credit and double tap", function()
		local p = fresh()
		Logic.add(p, "coinsM", "paid", 1)
		local total = 0
		local ctx: any = {
			now = now,
			amount = 100,
			credit = function(n: number)
				total += n
				return true
			end,
		}
		for _, seen in { false, "100", -1, 0 / 0, math.huge, 1.1, 101 } :: { any } do
			ctx.seen = seen
			t.expect(Logic.use(p, "coinsM", ctx)).toBe(nil)
		end
		t.expect(total).toBe(0)
		ctx.seen = 99
		local denied = table.clone(ctx)
		denied.credit = function()
			return false
		end
		t.expect(Logic.use(p, "coinsM", denied)).toBe(nil)
		t.expect(p.vouchers.coinsM).toBe(1)
		t.expect(assert(Logic.use(p, "coinsM", ctx)).origin).toBe("paid")
		t.expect(Logic.use(p, "coinsM", ctx)).toBe(nil)
		t.expect(total).toBe(100)
		t.expect(p.voucherStats.used.coinsM).toBe(1)
	end)

	t.test("VOU-02 trade, hold, owned and duplicate unlock refuse without debit", function()
		local p = fresh()
		Logic.add(p, "vip", "paid", 2)
		p.pendingTrade = "open"
		t.expect(Logic.use(p, "vip", { now = now })).toBe(nil)
		p.pendingTrade = ""
		p.sec.hold = true
		t.expect(Logic.use(p, "vip", { now = now })).toBe(nil)
		p.sec.hold = false
		t.expect(Logic.use(p, "vip", { now = now, owned = true })).toBe(nil)
		t.expect(assert(Logic.use(p, "vip", { now = now })).origin).toBe("paid")
		t.expect(Logic.use(p, "vip", { now = now + 1 })).toBe(nil)
		t.expect(p.unlocks.vip).toBe(now)
		t.expect(p.vouchers.vip).toBe(1)
		t.expect(p.voucherStats.used.vip).toBe(1)
	end)

	t.test("VOU-02 a new type fits 64 holds without releasing the merged units early", function()
		local p = fresh()
		for i = 1, 64 do
			t.expect(Logic.purchase(p, "heatRush", now - 64 + i)).toBe(true)
		end
		t.expect(#p.voucherHolds).toBe(64)
		t.expect(Logic.purchase(p, "festival", now)).toBe(true)
		t.expect(#p.voucherHolds).toBe(64)
		t.expect(Logic.held(p, "heatRush", now + 86400 - 63)).toBe(64)
		t.expect(Logic.held(p, "heatRush", now + 86400 - 62)).toBe(62)
		t.expect(Logic.tradable(p, "festival", now + 86399)).toBe(0)
		t.expect(Logic.tradable(p, "heatRush", now + 86400)).toBe(64)
		t.expect(Logic.tradable(p, "festival", now + 86400)).toBe(1)
		local other = fresh()
		for i = 1, 64 do
			table.insert(other.voucherHolds, { t = `legacy{i}`, n = 1, u = now + 3600 })
		end
		t.expect(Logic.purchase(other, "festival", now)).toBe(false)
		t.expect(other.vouchers.festival).toBe(nil)
		t.expect(other.voucherStats.bought.festival).toBe(nil)
	end)
	t.test("VOU-02 festival cap and save rollback preserve a simultaneous grant and both holds", function()
		local p = fresh()
		Logic.purchase(p, "festival", now)
		t.expect(Logic.use(p, "festival", { now = now, festivalUntil = now + 86400 })).toBe(nil)
		local debit = Logic.use(p, "festival", { now = now, festivalUntil = now })
		t.expect(p.vouchers.festival).toBe(nil)
		Logic.purchase(p, "festival", now + 1)
		Logic.restoreFestival(p, debit)
		t.expect(p.voucherStats.used.festival).toBe(nil)
		t.expect(p.vouchers.festival).toBe(2)
		t.expect(Logic.held(p, "festival", now)).toBe(2)
		t.expect(Logic.held(p, "festival", now + Config.TRADE_HOLD_SECONDS)).toBe(1)
	end)
end
