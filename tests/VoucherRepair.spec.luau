--!strict
-- R48 profile repair on isolated v6 data. Never advances the live schema.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local VoucherLogic = require(Shared.Logic.VoucherLogic)
local NOW = 100000

return function(t: any)
	t.test("R48 item fields are v6-only and a second load makes no repairs", function()
		local old: any = { version = 5, boosts = { incomeUntil = NOW + 30 } }
		t.expect((pcall(VoucherLogic.sanitize, old, NOW))).toBe(false)
		t.expect(old.vouchers).toBe(nil)
		t.expect(old.earnedItems).toBe(nil)
		t.expect(old.boosts.incomeUntil).toBe(NOW + 30)
		local p: any = { version = 6, earnedStats = false, voucherHolds = 45, vouchers = "bad" }
		local log = VoucherLogic.sanitize(p, NOW)
		t.expect(#log).toBe(16)
		t.expect(next(p.earnedItems)).toBe(nil)
		t.expect(next(p.vouchers)).toBe(nil)
		for _, column in { "used", "admin", "got", "removed" } do
			t.expect(type(p.earnedStats[column])).toBe("table")
			t.expect(type(p.voucherStats[column])).toBe("table")
		end
		t.expect(type(p.voucherStats.given)).toBe("table")
		t.expect(type(p.voucherStats.bought)).toBe("table")
		t.expect(#VoucherLogic.sanitize(p, NOW + 1)).toBe(0)
	end)

	t.test("R48 repairs are per-origin, keep unknown keys and never round a stack up", function()
		local p: any = { version = 6 }
		VoucherLogic.sanitize(p, NOW)
		for i, side in { "vouchers", "earnedItems" } do
			p[side] = {
				coinsS = "4",
				wideBeam = 0 / 0,
				festival = -2,
				incomeRush = 2.7,
				vip = i * 5000,
				heatRush = math.huge,
				doubleHeat = 0,
				twinBeam = 0.8,
				retired = "as stored",
			}
		end
		p.earnedItems.incomeRush10 = 5
		p.voucherStats.bought = { vip = 5000.9, wideBeam = -1 }
		p.earnedStats.got = { vip = 10000, incomeRush10 = 5, wideBeam = 0 / 0 }
		p.unlocks = { wideBeam = "yes", unknown = 2, vip = -1, doubleCoins = 0 }
		local log = VoucherLogic.sanitize(p, NOW)
		t.expect(#log).toBe(19)
		for i, side in { "vouchers", "earnedItems" } do
			for _, key in { "coinsS", "wideBeam", "festival", "heatRush", "doubleHeat", "twinBeam" } do
				t.expect(p[side][key]).toBe(nil)
				t.expect(table.find(log, `{side}.{key}`) ~= nil).toBe(true)
			end
			t.expect(p[side].incomeRush).toBe(2)
			t.expect(p[side].vip).toBe(i * 5000)
			t.expect(p[side].retired).toBe("as stored")
		end
		t.expect(p.vouchers.incomeRush10).toBe(nil)
		t.expect(p.earnedItems.incomeRush10).toBe(5)
		t.expect(p.unlocks.wideBeam).toBe(NOW)
		t.expect(p.unlocks.vip).toBe(NOW)
		t.expect(p.unlocks.doubleCoins).toBe(0)
		t.expect(p.unlocks.unknown).toBe(2)
		t.expect(p.voucherStats.bought.vip).toBe(5000)
		t.expect(p.voucherStats.bought.wideBeam).toBe(0)
		t.expect(p.earnedStats.got.wideBeam).toBe(0)
		t.expect(VoucherLogic.take(p, "retired", "earned", 1, 0)).toBe(false)
		t.expect(#VoucherLogic.sanitize(p, NOW + 1)).toBe(0)
	end)

	t.test("R48 expired or malformed holds drop, excess rows merge without unlocking early", function()
		local p: any = { version = 6 }
		VoucherLogic.sanitize(p, NOW)
		local malformed: { any } = {
			{ t = "vip", n = 1, u = NOW },
			false,
			{ t = "vip", n = -1, u = NOW + 9 },
			{ t = "vip", n = 0 / 0, u = NOW + 9 },
			{ t = "", n = 1, u = NOW + 9 },
			{ t = "vip", n = 1, u = math.huge },
		}
		p.voucherHolds = malformed
		t.expect(#VoucherLogic.sanitize(p, NOW)).toBe(6)
		t.expect(#p.voucherHolds).toBe(0)
		for i = 1, 65 do
			p.voucherHolds[i] = { t = if i == 1 then "future" else "vip", n = 2, u = NOW + i }
		end
		VoucherLogic.sanitize(p, NOW)
		t.expect(#p.voucherHolds <= 64).toBe(true)
		t.expect(p.voucherHolds[1].t).toBe("future")
		t.expect(p.voucherHolds[1].n).toBe(2)
		local total = 0
		for i, row in p.voucherHolds do
			if i > 1 then
				t.expect(row.t).toBe("vip")
				total += row.n
				t.expect(row.u >= NOW + 1 + total / 2).toBe(true)
			end
		end
		t.expect(total).toBe(128)
		t.expect(#VoucherLogic.sanitize(p, NOW)).toBe(0)
		t.expect(VoucherLogic.sanitize(p, NOW + 65)[1] ~= nil).toBe(true)
		t.expect(#p.voucherHolds).toBe(0)
	end)
end
