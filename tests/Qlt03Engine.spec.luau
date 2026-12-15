--!strict
-- QLT-03-AC2 engine (spec rev 128): paid grants through the real receipt router
-- (Purchases.simulateReceiptForQA, Studio-only QA ProductIds), ProfileStore (Mock in Studio). Needs Play
-- with a player: run with ServerStorage.QA:Invoke("runTests", nil, "Qlt03Engine") (t.skip otherwise).
-- Owner 2026-12-06: "we do not sell pets". The Starter Pack and Thaw Charge are retired products: a
-- receipt for either resolves once (PurchaseGranted, PurchaseId recorded) and grants nothing (no pet,
-- grade, heater, one-time flag, token or pending grant); the same PurchaseId again is a duplicate.
-- The pure half (no offer grants a pet, retired ids, the load migration) is NoPetSales.spec.

local QaTarget = require(script.Parent.QaTarget) :: any
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")

local GRANTED = "PurchaseGranted"

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	local function setup(): (Player, any, any)
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local PlayerData = require(Server:WaitForChild("Data"):WaitForChild("PlayerData")) :: any
		if not PlayerData.get(p) then
			t.skip("needs a loaded profile")
		end
		return p :: Player, PlayerData, require(Systems:WaitForChild("Purchases")) :: any
	end

	t.test("QLT-03-AC2 engine: a Starter Pack or Thaw Charge receipt grants no pet and no grade", function()
		local p, PlayerData, Purchases = setup()
		local profile = PlayerData.get(p)
		for _, key in { "starter", "charge" } do
			local pets, heater = count(profile.pets), profile.heater
			local best = profile.album.sunpatch_lynx and profile.album.sunpatch_lynx.b
			local oneTime = profile.oneTime[key]
			local pending = count(profile.pendingGrants)
			local d1, r1, id = Purchases.simulateReceiptForQA(p, key)
			t.expect(`{key}:{d1}:{r1}`).toBe(`{key}:{GRANTED}:retired`)
			t.expect(profile.purchases[id] ~= nil).toBe(true) -- idempotent: the PurchaseId is recorded
			t.expect(profile.pendingGrants[id]).toBe(nil)
			t.expect(count(profile.pendingGrants)).toBe(pending)
			t.expect(count(profile.pets)).toBe(pets)
			t.expect(profile.heater).toBe(heater)
			t.expect(profile.oneTime[key]).toBe(oneTime)
			t.expect(profile.charges).toBe(nil)
			t.expect(profile.album.sunpatch_lynx and profile.album.sunpatch_lynx.b).toBe(best)
			local d2, r2 = Purchases.simulateReceiptForQA(p, key, id)
			t.expect(`{key}:{d2}:{r2}`).toBe(`{key}:{GRANTED}:duplicate`)
			t.expect(count(profile.pets)).toBe(pets)
		end
	end)
end
