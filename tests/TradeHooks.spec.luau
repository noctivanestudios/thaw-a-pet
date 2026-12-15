--!strict
-- TRD-01 hooks: the Pets panel's Trades button (a third list
-- action in single mode while the profile holds a saved trade; the device checks for that header are
-- the "trades" variant in tests/PetsPanel.spec). Pure: runs under Lune
-- (tools/sim/run_specs.luau TradeHooks.spec). The engine half is TRD-01-AC4 in docs/notes/TRD-01.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local UiText = require(Shared.Config.UiText) :: any

return function(t: any)
	t.test("TRD-01-AC4 Trades button: single mode gets a third list action only with a saved trade", function()
		local plain = CollectionLayout.panel(1365, 650)
		local withTrades = CollectionLayout.panel(1365, 650, { trades = true })
		t.expect(#plain.actions).toBe(CollectionLayout.SINGLE_ACTIONS)
		t.expect(#withTrades.actions).toBe(CollectionLayout.SINGLE_ACTIONS + 1)
		-- release mode is unchanged by it
		local release = CollectionLayout.panel(1365, 650, { multi = true, trades = true })
		t.expect(#release.actions).toBe(CollectionLayout.RELEASE_ACTIONS)
		-- 48 px targets, one 12 px gap between neighbours in a row
		for i, r in withTrades.actions do
			t.expect(r.h).toBe(48)
			local prev = withTrades.actions[i - 1]
			if prev and math.abs(prev.y - r.y) < 1e-6 then
				t.expect(math.abs(r.x - (prev.x + prev.w) - 12) < 1e-6).toBe(true)
			end
		end
		t.expect(type(UiText.collection.trades)).toBe("string")
	end)
end
