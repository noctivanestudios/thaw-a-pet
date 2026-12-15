--!strict
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Guard = require(Server:WaitForChild("Logic"):WaitForChild("EconomyGuardLogic")) :: any
local function check(kind: string, amount: number, w: any): any
	return Guard.check({ b0 = 0, bal = amount, inn = { [kind] = amount }, out = {} }, w)
end
return function(t: any)
	t.test("SAFE-04 reconcile sources, sinks, admin adjustments and earned counter", function()
		local d: any = {
			b0 = 100,
			bal = 106,
			inn = { Catch = 60, Admin = 1 },
			out = { Net = 50, Admin = 5 },
			e0 = 300,
			earned = 360,
		}
		local w = Guard.window()
		t.expect(next(Guard.check(d, w))).toBe(nil)
		d.bal = 305
		t.expect(Guard.check(d, w)["econ.drift"]).toBe("199")
		d.bal, d.earned = 106, 298
		t.expect(Guard.check(d, w)["econ.drift"]).toBe("earned -2")
	end)
	t.test("SAFE-04 per-source rates, nonrepeatable credits and reference integrity", function()
		local m = Guard.model
		for kind, cap in m.single do
			t.expect(cap > 0).toBe(true)
			local w = Guard.window()
			Guard.credit(w, kind, "bad", cap + 1, "x")
			t.expect(check(kind, cap + 1, w)["econ.impossible"]).toBe(kind)
		end
		for _, kind in { "Income", "Catch" } do
			local w = Guard.window()
			t.expect(next(check(kind, m.minute[kind], w))).toBe(nil)
			t.expect(check(kind, m.minute[kind] * 2, w)["econ.rate"]).toBe(kind)
			t.expect(check(kind, m.minute[kind] * 3, w)["econ.impossible"]).toBe(kind)
		end
		local w = Guard.window()
		Guard.credit(w, "VipDaily", "vip", 10, nil)
		t.expect(next(check("VipDaily", 10, w))).toBe(nil)
		Guard.credit(w, "VipDaily", "vip", 10, nil)
		t.expect(check("VipDaily", 20, w)["econ.impossible"]).toBe("VipDaily")
		w = Guard.window()
		Guard.credit(w, "VipDaily", "vip", 10, nil, true)
		t.expect(check("VipDaily", 10, w)["econ.impossible"]).toBe("VipDaily")
		w = Guard.window()
		Guard.credit(w, "CoinPack", "coinsS", 50, nil)
		t.expect(check("CoinPack", 50, w)["econ.impossible"]).toBe("CoinPack")
		w = Guard.window()
		for i = 1, 12 do
			Guard.credit(w, "CoinPack", "coinsS", 50, `voucher/paid/coinsS/{i}`, false, true)
		end
		t.expect(next(check("CoinPack", 600, w))).toBe(nil)
		Guard.credit(w, "CoinPack", "coinsS", 50, "voucher/paid/coinsS/9", false, true)
		t.expect(check("CoinPack", 650, w)["econ.impossible"]).toBe("CoinPack")
	end)
	t.test("SAFE-04 coin references require actual matching redemptions", function()
		local w = Guard.window()
		Guard.credit(w, "CoinPack", "coinsS", 50, "voucher/paid/coinsS/1")
		t.expect(check("CoinPack", 50, w)["econ.impossible"]).toBe("CoinPack")
		for _, origin in { "paid", "earned" } do
			local debit = { origin = origin, sku = "coinsS", serial = 7, amount = 50, units = 3 }
			local p: any =
				{ vouchers = {}, earnedItems = {}, voucherStats = { used = {} }, earnedStats = { used = {} } }
			local stats = if origin == "paid" then p.voucherStats else p.earnedStats
			local stack = if origin == "paid" then p.vouchers else p.earnedItems
			local ref = `voucher/{origin}/coinsS/7`
			stack.coinsS = 3
			stats.used.coinsS = 7
			t.expect(Guard.matchesDebit(p, debit, "coinsS", 50, ref)).toBe(false)
			stack.coinsS = 2
			t.expect(Guard.matchesDebit(p, debit, "coinsS", 50, ref)).toBe(true)
			for _, bad in
				{ "anything", "voucher/fake/coinsS/7", `voucher/{origin}/coinsS/8`, `voucher/{origin}/coinsM/7` }
			do
				t.expect(Guard.matchesDebit(p, debit, "coinsS", 50, bad)).toBe(false)
			end
			t.expect(Guard.matchesDebit(p, debit, "coinsS", 51, ref)).toBe(false)
			stats.used.coinsS = 6
			t.expect(Guard.matchesDebit(p, debit, "coinsS", 50, ref)).toBe(false)
		end
	end)
	t.test("SAFE-04 uid substitution and thaw counts", function()
		t.expect(Guard.petMismatch({ p = true }, { p = {} }, 50)).toBe(nil)
		t.expect(Guard.petMismatch({ p = true }, { q = {} }, 1)).toBe("missing uid")
		t.expect(Guard.petMismatch({ p = true }, { p = {}, q = {} }, 1)).toBe("unlogged uid")
		t.expect(Guard.petMismatch({}, {}, 51)).toBe("thaws 51")
	end)
end
