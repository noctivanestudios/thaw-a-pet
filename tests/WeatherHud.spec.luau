--!strict
-- Spec rev 115 (owner 2026-12-05: "a Blizzard window at the top flashes on and off at once"): the HUD
-- chip and toast follow a weather change only once it has settled (Logic/WeatherLogic.hudStep; the
-- client, Controllers/WeatherController). Pure: offline in Lune
-- (`lune run tools/sim/run_specs.luau WeatherHud.spec`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeatherLogic = require(Shared.Logic.WeatherLogic)

return function(t: any)
	t.test("rev 115: the HUD shows a weather once it has settled; a flip and back shows nothing", function()
		local S, L = WeatherLogic.SETTLE, WeatherLogic.TOAST_LEFT
		t.expect(S).toBe(1.5)
		t.expect(L).toBe(5)
		-- joining: the weather in place, shown at once without a toast
		t.expect(WeatherLogic.hudStep("clear", nil, 0, 400)).toBe("chip")
		-- a change waits SETTLE seconds, then shows with its toast
		t.expect(WeatherLogic.hudStep("blizzard", "clear", 0, 600)).toBe("wait")
		t.expect(WeatherLogic.hudStep("blizzard", "clear", S - 0.1, 600)).toBe("wait")
		t.expect(WeatherLogic.hudStep("blizzard", "clear", S, 600)).toBe("toast")
		t.expect(WeatherLogic.hudStep("blizzard", "blizzard", 30, 570)).toBe("none")
		-- blizzard set and clear set back within SETTLE (a QA run): the HUD still shows clear, nothing to do
		t.expect(WeatherLogic.hudStep("clear", "clear", 0.2, 600)).toBe("none")
		-- a weather about to end gets the chip, not a toast (nor one read off the old end time)
		t.expect(WeatherLogic.hudStep("snowfall", "clear", S, L - 0.1)).toBe("chip")
		t.expect(WeatherLogic.hudStep("snowfall", "clear", S, -3)).toBe("chip")
		t.expect(WeatherLogic.hudStep("snowfall", "clear", S, nil)).toBe("chip")
		for _, left in { 0 / 0, math.huge, -math.huge, 4.99 } do
			t.expect(WeatherLogic.hudStep("snowfall", "clear", S, left)).toBe("chip")
		end
		t.expect(WeatherLogic.hudStep("snowfall", "clear", S, 5)).toBe("toast")
	end)
end
