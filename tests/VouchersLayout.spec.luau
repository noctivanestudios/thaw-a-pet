--!strict
-- Items read models and device geometry. Run with lune run tools/sim/run_specs.luau VouchersLayout.spec.
local Shared = game:GetService("ReplicatedStorage").Shared
local HudLayout = require(Shared.Logic.HudLayout)
local Layout = require(Shared.Logic.VouchersLayout)

return function(t: any)
	t.test(
		"one card per known held type, both origins counted, shop order with earned Rushes beside paid Rush",
		function()
			local cards, mixed = Layout.cards({
				vouchers = { wideBeam = 2, incomeRush = 2, festival = 1, coinsS = 1, unknown = 999 },
				earnedItems = { incomeRush10 = 1, incomeRush15 = 1, incomeRush = 1, heatRush = 0 },
				policy = { restrictedRandom = false },
				coinPacks = { coinsS = 41000 },
			}, 1000)
			local keys = {}
			for _, card in cards do
				table.insert(keys, card.key)
			end
			t.expect(table.concat(keys, ",")).toBe("wideBeam,incomeRush,incomeRush10,incomeRush15,festival,coinsS")
			t.expect(mixed).toBe(true)
			t.expect(cards[2].total).toBe(3)
			t.expect(cards[2].paid).toBe(2)
			t.expect(cards[2].earned).toBe(1)
			t.expect(cards[3].group).toBe("Boosts")
			t.expect(cards[3].earned).toBe(1)
			t.expect(cards[3].paid).toBe(0)
			t.expect(cards[5].group).toBe("Boosts")
			local after, stillMixed = Layout.cards({
				vouchers = { incomeRush = 2 },
				earnedItems = { incomeRush = 0, incomeRush10 = 1 },
			}, 1000)
			t.expect(stillMixed).toBe(false)
			t.expect(after[1].total).toBe(2)
			t.expect(after[1].earned).toBe(0)
		end
	)

	t.test("blocked states and held or frozen counts come from the latest snapshot", function()
		local state = {
			vouchers = { wideBeam = 1, vip = 1, incomeRush = 1, coinsS = 1, festival = 1, heatRush = 1 },
			earnedItems = { incomeRush = 1 },
			unlocks = { vip = true },
			voucherBlocked = { coinsS = "Coins full", festival = "Festival full", heatRush = "Trade in progress" },
			voucherFrozen = { incomeRush = 1, vip = 1 },
			voucherTradableAt = { wideBeam = 1000 + 5 * 3600 },
		}
		local wide = assert(Layout.card(state, "wideBeam", 1000))
		t.expect(wide.blocked).toBe("Not available for your account")
		t.expect(wide.tradable).toBe("Tradable in 5 h")
		t.expect(assert(Layout.card(state, "wideBeam", 1000 + 5 * 3600)).tradable).toBe(nil)
		t.expect(assert(Layout.card(state, "vip", 1000)).blocked).toBe("Under review")
		t.expect(assert(Layout.card(state, "incomeRush", 1000)).blocked).toBe(nil)
		t.expect(assert(Layout.card(state, "incomeRush", 1000)).frozen).toBe(1)
		t.expect(assert(Layout.card(state, "coinsS", 1000)).blocked).toBe("Coins full")
		t.expect(assert(Layout.card(state, "festival", 1000)).blocked).toBe("Festival full here (2 h max)")
		t.expect(assert(Layout.card(state, "heatRush", 1000)).blocked).toBe("In trade")
		t.expect(Layout.reason("in trade")).toBe("In trade")
		t.expect(assert(Layout.card({ vouchers = { vip = 1 }, perks = { vip = true } }, "vip", 1000)).blocked)
			.toBe("Already yours")
		t.expect(assert(Layout.card({ vouchers = { coinsM = 1 } }, "coinsM", 1000)).blocked)
			.toBe("Waiting for the Coin amount.")
		t.expect(assert(Layout.card({
			earnedItems = { incomeRush15 = 1 },
			voucherBlocked = { incomeRush15 = "Boost full (4 h max)" },
		}, "incomeRush15", 1000)).blocked).toBe("Boost full (4 h max)")
	end)

	t.test("the confirmation uses the exact displayed coin quote and describes fixed effects", function()
		local line, seen = Layout.preview({ coinPacks = { coinsS = 41000 } }, "coinsS", 1000, 7)
		t.expect(line).toBe("+41K Coins")
		t.expect(seen).toBe(41000)
		line, seen = Layout.preview({ coinPacks = { coinsS = 41049 } }, "coinsS", 1000, 7)
		t.expect(line).toBe("+41,049 Coins")
		t.expect(seen).toBe(41049)
		line, seen = Layout.preview({}, "coinsS", 1000, 7)
		t.expect(line).toBe(nil)
		t.expect(seen).toBe(nil)
		line, seen = Layout.preview({ boosts = { heatUntil = 1000 + 720 } }, "heatRush", 1000, 7)
		t.expect(line).toBe("Thaw speed x2: 12 min left → 27 min left")
		t.expect(seen).toBe(nil)
		for _, key in { "incomeRush10", "incomeRush15", "incomeRush" } do
			local preview = assert(Layout.preview({}, key, 1000, 7))
			t.expect(string.find(preview, "Up to x2 | x24 cap", 1, true)).toBe(1)
		end
		line, seen = Layout.preview({}, "festival", 1000, 7)
		t.expect(line).toBe("Coins x2 for everyone in this server (7 players) for 15 min")
		t.expect(seen).toBe(nil)
		line, seen = Layout.preview({}, "vip", 1000, 7)
		assert(line, "expected the VIP voucher effect line")
		t.expect(string.find(line, "daily VIP reward", 1, true) ~= nil).toBe(true)
		t.expect(seen).toBe(nil)
	end)

	t.test("rail grids and Items panel stay inside the safe frame and keep the touch zones clear", function()
		local frames = {
			{ name = "320 portrait", w = 320, h = 490, touch = true, cols = 2, rows = 3, lead = 1 },
			{ name = "375 portrait", w = 375, h = 589, touch = true, cols = 1, rows = 6, lead = 1 },
			{ name = "667x375", w = 666, h = 316, touch = true, cols = 2, rows = 3, lead = 0 },
			{ name = "Android A06", w = 705, h = 280, touch = true, cols = 3, rows = 2, lead = 0 },
			{ name = "Android A16", w = 685, h = 280, touch = true, cols = 3, rows = 2, lead = 0 },
			{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true, cols = 2, rows = 3, lead = 0 },
			{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true, cols = 2, rows = 3, lead = 0 },
			{ name = "Fire HD 10", w = 959, h = 541, touch = true, cols = 6, rows = 1, lead = 0 },
			{ name = "iPad 10th gen", w = 1179, h = 761, touch = true, cols = 3, rows = 2, lead = 0 },
			{ name = "Desktop", w = 1919, h = 1021, touch = false, cols = 1, rows = 6, lead = 0 },
		}
		for _, device in frames do
			local scale = HudLayout.scaleFor(device.w, device.h, device.touch, false)
			local l = HudLayout.compute({
				w = device.w,
				h = device.h,
				touch = device.touch,
				scale = scale,
				lead = device.lead,
			})
			local r = Layout.panelRect(l)
			t.expect(`{device.name} {l.railCols}x{l.railRows}`).toBe(`{device.name} {device.cols}x{device.rows}`)
			assert(math.abs(r.x + r.w / 2 - l.w / 2) < 1e-6, device.name)
			t.expect(r.y >= 0 and r.y + r.h <= l.h).toBe(true)
			if l.compact then
				t.expect(r.w * scale <= 600 + 1e-6).toBe(true)
			elseif device.name == "Desktop" then
				t.expect(r.w * scale > 1000 and r.h > 478 and r.h <= 692).toBe(true)
				local shifted = Layout.panelRect(l, "inventory", nil, -29 / scale)
				assert(math.abs((shifted.y + shifted.h / 2) * scale + 58 - 1079 / 2) < 1, "Items centre on HD")
				t.expect(shifted.y >= 0 and shifted.y + shifted.h <= l.h).toBe(true)
			end
			for _, zone in { "thumbstick", "jump" } do
				assert(not l.reserved[zone] or not HudLayout.overlaps(l.reserved[zone], r), device.name .. " " .. zone)
			end
			local width = r.w - 2 * 16 - Layout.GUTTER
			if device.name == "320 portrait" then
				t.expect(Layout.inlineAction(width)).toBe(false)
			elseif device.name == "Desktop" then
				t.expect(Layout.inlineAction(width)).toBe(true)
			end
			local buttons = Layout.filterRects(width)
			t.expect(#buttons).toBe(4)
			for i, button in buttons do
				t.expect(button.w >= 48 and button.h >= 48 and button.y == 0).toBe(true)
				assert(button.x + button.w <= width + 1e-6, device.name)
				if i > 1 then
					local prev = buttons[i - 1]
					assert(button.x - prev.x - prev.w >= 12 - 1e-6, device.name)
				end
			end
			local dialog = Layout.panelRect(l, "confirmation", 232)
			local empty = Layout.panelRect(l, "empty")
			t.expect(dialog.w <= r.w and dialog.h <= r.h and dialog.h <= 232).toBe(true)
			t.expect(empty.w <= r.w and empty.h <= 218).toBe(true)
			assert(math.abs(dialog.x + dialog.w / 2 - l.w / 2) < 1e-6, device.name)
			for _, zone in { "thumbstick", "jump" } do
				assert(
					not l.reserved[zone] or not HudLayout.overlaps(l.reserved[zone], dialog),
					device.name .. " confirmation " .. zone
				)
			end
		end
	end)
end
