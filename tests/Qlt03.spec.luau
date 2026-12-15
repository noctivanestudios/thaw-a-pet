--!strict
-- QLT-03 (GAME_SPEC §3 Spark, R26, rev 45; policy R1/R3/R4): Spark grades in paid grants, pure half.
-- lune run tools/sim/run_specs.luau Qlt03.spec. The engine half (real receipts through the router)
-- is Qlt03Engine.spec; the trade half (grades travel through the ledger) is TradeJournal.spec and
-- TradeEngine.spec.
-- * spec rev 128 (owner 2026-12-06: "we do not sell pets"): no offer grants a pet, so no grade is sold
--   (the Starter Pack's fixed C+ and the Thaw Charge's aimed grade are gone with them);
-- * a bound pet saved before rev 128 never enters a trade offer;
-- * every grant kind a product can have is one of the reviewed kinds (QLT-03-AC3): none rerolls or
--   raises a grade or changes its odds. A new kind fails here until it is reviewed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SparkLogic = require(Shared.Logic.SparkLogic) :: any
local TradeLogic = require(Shared.Logic.TradeLogic) :: any
local Products = require(Shared.Products) :: any

-- Reviewed 2026-12-04 (design/DECISIONS.md, QLT-03-AC3): what each grant kind does to a Spark grade.
-- Rev 128 removed `starter` (one fixed pet with C+) and `charge` (the aimed block's shown grade).
local REVIEWED: { [string]: string } = {
	voucher = "R48 paid item stack only",
	boost = "timed speed or income factor; no grade",
	coins = "Coins; Coins sinks buy levels, slots, research and zones, never a grade",
	festival = "server-wide Coins x2; no grade",
}

return function(t: any)
	t.test("QLT-03-AC2 pure (rev 128): no offer grants a pet, so no grade is sold", function()
		t.expect(Products.byKey.starter).toBe(nil)
		t.expect(Products.byKey.charge).toBe(nil)
		for _, offer in Products.list do
			t.expect(`{offer.key}:{offer.grant == "starter" or offer.grant == "charge"}`).toBe(`{offer.key}:false`)
		end
		-- a pet granted without a rolled grade (QA) still loads as C+
		t.expect(SparkLogic.sanitize(nil)).toBe(4)
		t.expect(SparkLogic.letter(nil)).toBe("C")
	end)

	t.test("QLT-03 paid prizes: a bound pet never enters an offer, whatever its grade", function()
		for sk = 1, SparkLogic.COUNT do
			local profile = { pets = { p1 = { id = "p1", sp = "x", bd = true, sk = sk } } }
			t.expect(TradeLogic.offerBlock(profile, "p1")).toBe("trade bound")
		end
	end)

	t.test("QLT-03-AC3: every product grant kind is a reviewed kind; passes grant no pet", function()
		for _, offer in Products.list do
			if offer.grant ~= nil then
				local note = REVIEWED[offer.grant]
				t.expect(`{offer.key}:{note ~= nil}`).toBe(`{offer.key}:true`)
			else
				t.expect(`{offer.key} kind {offer.kind}`).toBe(`{offer.key} kind pass`)
			end
		end
	end)
end
