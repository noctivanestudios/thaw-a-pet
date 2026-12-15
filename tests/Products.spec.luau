--!strict
-- SHP-01-AC2 release check: every pass and developer product in Shared/Products has a registered id
-- (> 0) and MarketplaceService:GetProductInfoAsync returns it as the matching type (Product ->
-- ProductId, GamePass -> TargetId) and IsForSale. While any id is a placeholder the test is reported
-- as skipped with "RELEASE BLOCKER" (the owner registers the offers, docs/notes/SHP-01.md); with the
-- Workspace attribute ReleaseCheck = true it fails instead, so a release run cannot pass on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Products = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Products")) :: any

return function(t: any)
	t.test("all configured IDs including withdrawn vouchers resolve to their exact catalogue entry", function()
		local seen: { [string]: boolean } = {}
		for _, offer in Products.list do
			if not Products.isPlaceholder(offer) then
				local tag = `{offer.kind}:{offer.id}`
				t.expect(seen[tag]).toBe(nil)
				seen[tag] = true
				local resolve = if offer.kind == "pass" then Products.offerForPass else Products.offerForProduct
				t.expect(resolve(offer.id) == offer).toBe(true)
			end
		end
	end)
	t.test("SHP-01-AC2 every id > 0; GetProductInfoAsync returns the matching type and IsForSale", function()
		local missing = {}
		for _, offer in Products.placeholders() do
			table.insert(missing, `{offer.name} ({offer.kind})`)
		end
		if #missing > 0 then
			local message = `RELEASE BLOCKER: {#missing} placeholder ids: {table.concat(missing, ", ")}`
			if Workspace:GetAttribute("ReleaseCheck") == true then
				error(message, 0)
			end
			t.skip(message)
		end
		local MarketplaceService = game:GetService("MarketplaceService")
		for _, offer in Products.list do
			if offer.withdrawn then
				continue
			end
			local infoType = if offer.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(offer.id, infoType)
			end)
			if not ok or type(info) ~= "table" then
				error(`{offer.name}: GetProductInfoAsync({offer.id}, {infoType.Name}) failed: {info}`, 0)
			end
			if offer.kind == "pass" then
				t.expect(info.TargetId).toBe(offer.id)
			else
				t.expect(info.ProductId).toBe(offer.id)
			end
			if info.IsForSale ~= true then
				error(`{offer.name} ({offer.id}) is not for sale`, 0)
			end
		end
	end)

	t.test("placeholder ids never resolve to an offer", function()
		for _, offer in Products.placeholders() do
			t.expect(Products.offerForProduct(offer.id)).toBe(nil)
			t.expect(Products.offerForPass(offer.id)).toBe(nil)
		end
		for id, offer in Products.byProductId do
			t.expect(id > 0 and offer.kind == "product").toBe(true)
		end
		for id, offer in Products.byPassId do
			t.expect(id > 0 and offer.kind == "pass").toBe(true)
		end
	end)
end
