--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local View = require(Shared.Logic.TradeView)

return function(t: any)
	t.test("voucher picker shows free paid units and current escrow in Shop order", function()
		local available = { coinsL = 2, heatRush = 4, incomeRush10 = 50, unlisted = 1 }
		local offered = { incomeRush = 1, heatRush = 2, incomeRush15 = 1 }
		t.expect(table.concat(View.picker(available, offered), ",")).toBe("heatRush,incomeRush,coinsL")
		local stacks = View.stacks(offered)
		t.expect(#stacks).toBe(2)
		t.expect(stacks[1].key).toBe("heatRush")
		t.expect(stacks[1].count).toBe(2)
		t.expect(stacks[2].key).toBe("incomeRush")
		t.expect(#View.stacks({ heatRush = 2.1, coinsS = math.huge, coinsL = -1 })).toBe(0)
	end)

	t.test("voucher controls change counts or remove a slot and leave the server snapshot intact", function()
		local pets = { "a", "b", "c", "d", "e" }
		local paid = { heatRush = 1 }
		t.expect(View.size(pets, paid)).toBe(6)
		local more = assert(View.step("heatRush", 1, pets, paid, { heatRush = 1 }), "adding to escrow uses its slot")
		t.expect(more.heatRush).toBe(2)
		t.expect(paid.heatRush).toBe(1)
		local blocked, reason = View.step("coinsL", 1, pets, paid, { coinsL = 2 })
		t.expect(blocked).toBe(nil)
		t.expect(reason).toBe("offer full")
		local removed =
			assert(View.step("heatRush", -1, pets, paid, {}), "escrow can be removed even with zero free units")
		t.expect(removed.heatRush).toBe(nil)
		t.expect(View.size(pets, removed)).toBe(5)
		t.expect((View.step("heatRush", 1, {}, { heatRush = 99 }, { heatRush = 10 }))).toBe(nil)
		t.expect((View.step("incomeRush10", 1, {}, {}, { incomeRush10 = 10 }))).toBe(nil)
		t.expect((View.step("heatRush", 1, {}, {}, {}))).toBe(nil)
	end)

	t.test("count-only changes, gifts, receiver notes and history use voucher stacks", function()
		t.expect(View.voucherChanged({ heatRush = 1 }, { heatRush = 2 })).toBe(true)
		t.expect(View.voucherChanged({ heatRush = 2 }, { heatRush = 2 })).toBe(false)
		t.expect(View.voucherChanged({ heatRush = 2 }, {})).toBe(true)
		t.expect(View.voucherChanged({}, { coinsL = 2 })).toBe(true)
		t.expect(View.gift({}, { heatRush = 2 }, {}, nil)).toBe(true)
		t.expect(View.gift({}, nil, {}, { heatRush = 2 })).toBe(false)
		t.expect(View.gift({}, { heatRush = 2 }, { "pet" }, nil)).toBe(false)
		t.expect(View.gift({ "pet" }, {}, {}, { heatRush = 2 })).toBe(false)
		t.expect(View.describe("heatRush", 3)).toBe("Heat Rush ×3: thaw speed x2 for 15 min each")
		t.expect(View.describe("coinsL", 1)).toBe("Coin Vault ×1: Coins equal to 75 minutes of your exhibit income.")
		t.expect(View.note({ heatRush = "You can't use this" }, "heatRush")).toBe("You can't use this")
		t.expect(View.note({ heatRush = "You can't use this" }, "coinsL")).toBe(nil)
		t.expect(table.concat(View.history({ coinsL = 2, heatRush = 1, futureKey = 3 }), ", "))
			.toBe("Heat Rush ×1, Coin Vault ×2, Unknown voucher ×3")
	end)
end
