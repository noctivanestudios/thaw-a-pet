--!strict
-- R48 earned subset. Explicit v6 fixtures, independent of the live v5 profile and receipt pipeline.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Achievements = require(Shared.Config.Achievements)
local AchievementLogic = require(Shared.Logic.AchievementLogic)
local Vouchers = require(Shared.Config.Vouchers)
local VoucherLogic = require(Shared.Logic.VoucherLogic)
local Products = require(Shared.Products)

local NOW = 100000

local function profile(): any
	return {
		version = 6,
		earnedItems = {},
		earnedStats = { got = {}, used = {}, removed = {}, admin = {} },
		vouchers = { incomeRush = 8 },
		voucherStats = { bought = { incomeRush = 8 } },
		boosts = { incomeUntil = NOW + 14100, heatUntil = 23 },
		sec = { items = {} },
		pendingTrade = "",
	}
end

return function(t: any)
	t.test("R48 catalog: 12 offers and two bound rushes, no paid route to either", function()
		t.expect(#Vouchers.list).toBe(14)
		for i, key in { "incomeRush10", "incomeRush15" } do
			local def = Vouchers.list[8 + i]
			t.expect(def.key).toBe(key)
			t.expect(def.earnedOnly).toBe(true)
			t.expect(Products.byKey[key]).toBe(nil)
			local p = profile()
			t.expect(VoucherLogic.add(p, key, "paid", 1)).toBe(false)
			t.expect(p.vouchers[key]).toBe(nil)
			t.expect(p.voucherStats.bought[key]).toBe(nil)
		end
	end)

	t.test("R48 all achievement grants keep their full duration near the 4h cap", function()
		local p = profile()
		local total, minutes = 0, 0
		for _, ach in Achievements.list do
			for _, tier in ach.tiers do
				local reward = tier.reward
				if reward.kind == "boost" then
					local view = AchievementLogic.applyReward(p, ach, reward, NOW)
					local key = `incomeRush{reward.minutes}`
					t.expect(view.id).toBe(key)
					t.expect(p.earnedItems[key]).toBe(p.earnedStats.got[key])
					t.expect(p.vouchers[key]).toBe(nil)
					total += 1
					minutes += reward.minutes :: number
				end
			end
		end
		t.expect(total).toBe(11)
		t.expect(minutes).toBe(120)
		t.expect(p.earnedItems.incomeRush10).toBe(9)
		t.expect(p.earnedItems.incomeRush15).toBe(2)
		t.expect(p.boosts.incomeUntil).toBe(NOW + 14100)
		t.expect(p.vouchers.incomeRush).toBe(8)
	end)

	t.test("R48 insufficient room keeps 15 min, 10 min fills exactly, repeat has no effect", function()
		local p = profile()
		p.boosts.incomeUntil = NOW + 13800
		for _, key in { "incomeRush10", "incomeRush15" } do
			t.expect(VoucherLogic.add(p, key, "earned", 1)).toBe(true)
		end
		local ok, why = VoucherLogic.useEarnedRush(p, "incomeRush15", NOW)
		t.expect(ok).toBe(false)
		t.expect(why).toBe("Boost full (4 h max)")
		t.expect(p.earnedItems.incomeRush15).toBe(1)
		t.expect(p.earnedStats.used.incomeRush15).toBe(nil)
		t.expect(p.boosts.incomeUntil).toBe(NOW + 13800)
		t.expect(VoucherLogic.useEarnedRush(p, "incomeRush10", NOW)).toBe(true)
		t.expect(p.boosts.incomeUntil).toBe(NOW + 14400)
		t.expect(p.earnedItems.incomeRush10).toBe(nil)
		t.expect(VoucherLogic.useEarnedRush(p, "incomeRush10", NOW + 15000)).toBe(false)
		t.expect(p.earnedStats.used.incomeRush10).toBe(1)
		t.expect(p.boosts.heatUntil).toBe(23)
		t.expect(p.vouchers.incomeRush).toBe(8)
	end)

	t.test("R48 held, frozen and malformed states cannot spend", function()
		local p = profile()
		local key = "incomeRush10"
		p.boosts.incomeUntil = 0
		t.expect(VoucherLogic.add(p, key, "earned", 2)).toBe(true)
		p.sec.hold = true
		t.expect(VoucherLogic.useEarnedRush(p, key, NOW)).toBe(false)
		p.sec.hold = false
		p.pendingTrade = "ledger"
		t.expect(VoucherLogic.useEarnedRush(p, key, NOW)).toBe(false)
		p.pendingTrade = ""
		p.earnedStats.used[key] = -1
		t.expect(VoucherLogic.useEarnedRush(p, key, NOW)).toBe(false)
		p.earnedStats.used[key] = nil
		t.expect(p.earnedItems[key]).toBe(2)
		t.expect(p.boosts.incomeUntil).toBe(0)
		p.sec.items["earned:" .. key] = { n = 1 }
		t.expect(VoucherLogic.useEarnedRush(p, key, NOW)).toBe(true)
		t.expect(VoucherLogic.useEarnedRush(p, key, NOW)).toBe(false)
		t.expect(p.earnedItems[key]).toBe(1)
		t.expect(p.earnedStats.used[key]).toBe(1)
		t.expect(p.boosts.incomeUntil).toBe(NOW + 600)
	end)

	t.test("R48 broken grants cannot leave partial credits or silently switch origin", function()
		local p = profile()
		local key = "incomeRush15"
		for _, n in { 0, -2, 0.1, math.huge, 0 / 0, 2 ^ 53 } do
			t.expect(VoucherLogic.add(p, key, "earned", n)).toBe(false)
		end
		t.expect(VoucherLogic.add(p, "unknown", "earned", 1)).toBe(false)
		t.expect(VoucherLogic.add(p, key, "free", 1)).toBe(false)
		t.expect(next(p.earnedStats.got)).toBe(nil)
		p.earnedStats.got = nil
		local reward: Achievements.Reward = { kind = "boost", minutes = 15 }
		local ok = pcall(AchievementLogic.applyReward, p, nil, reward, NOW)
		t.expect(ok).toBe(false)
		t.expect(next(p.earnedItems)).toBe(nil)
		t.expect(p.boosts.incomeUntil).toBe(NOW + 14100)
	end)
end
