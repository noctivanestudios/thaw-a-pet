--!strict
-- SHP-01 / SHP-02. Exercise copies only, without prompting or querying the platform.
local Shared = game:GetService("ReplicatedStorage").Shared
local Products = require(Shared.Products)
local Purchase = require(Shared.Logic.PurchaseLogic)

return function(t: any)
	t.test("prompt eligibility and receipts both reject nonfinite product ids", function()
		local offer = table.clone(Products.byKey.heatRush)
		for _, id in { math.huge, -math.huge, 0 / 0, 0, -1, 1.5, 12345 } do
			offer.id = id
			local valid = id == 12345
			t.expect(Products.isPlaceholder(offer)).toBe(not valid)
			local refusal = Purchase.promptRefusal(offer, { restricted = false, now = 1000 })
			t.expect(refusal).toBe(if valid then nil else "unavailable")
			local accepted = Purchase.validReceipt({ PlayerId = 123, PurchaseId = "fixture", ProductId = id })
			t.expect(accepted).toBe(valid)
		end
	end)
end
