--!strict
-- WTH-01: the next weather is never the previous one and follows the renormalised weights (AC1);
-- effects, clock text and UI texts; in a running server the Workspace attributes hold a known
-- weather and its end time (AC2 engine part; the full cycle is a playtest).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeatherData = require(Shared:WaitForChild("Config"):WaitForChild("WeatherData"))
local WeatherLogic = require(Shared:WaitForChild("Logic"):WaitForChild("WeatherLogic"))
local UiText = require(Shared.Config.UiText)
local DayNightData = require(Shared.Config.DayNightData)
local DayNightLogic = require(Shared.Logic.DayNightLogic)

return function(t: any)
	t.test("six weathers with the R22 weights; Clear Skies first; 600 s", function()
		local weights: { [string]: number } = {}
		for _, w in WeatherData.list do
			weights[w.id] = w.weight
		end
		t.expect(#WeatherData.list).toBe(6)
		t.expect(weights.clear).toBe(35)
		t.expect(weights.snowfall).toBe(25)
		t.expect(weights.warmFront).toBe(15)
		t.expect(weights.blizzard).toBe(15)
		t.expect(weights.aurora).toBe(10)
		t.expect(weights.thundershow).toBe(2)
		t.expect(WeatherData.FIRST).toBe("clear")
		t.expect(WeatherData.DURATION).toBe(600)
	end)

	t.test(
		"10,000 picks after each weather, day and night slots: never the same, Aurora only at night, shares within 2 points (AC1)",
		function()
			local rng = Random.new(20261203)
			local problems = {}
			for _, night in { false, true } do
				for _, prev in WeatherData.list do
					local counts: { [string]: number } = {}
					local total = 0
					for _, w in WeatherData.list do
						if WeatherLogic.eligible(w, prev.id, night) then
							total += w.weight
						end
					end
					local n = 10000
					for _ = 1, n do
						local nextId = WeatherLogic.next(prev.id, rng:NextNumber(), night)
						if nextId == prev.id then
							table.insert(problems, `{prev.id} repeated`)
							break
						end
						counts[nextId] = (counts[nextId] or 0) + 1
					end
					if not night and (counts.aurora or 0) > 0 then
						table.insert(problems, `Aurora Night drawn for a day slot after {prev.id}`)
					end
					for _, w in WeatherData.list do
						if WeatherLogic.eligible(w, prev.id, night) then
							local share = (counts[w.id] or 0) / n
							local want = w.weight / total
							if math.abs(share - want) > 0.02 then
								table.insert(
									problems,
									string.format(
										"night=%s after %s: %s %.3f vs %.3f",
										tostring(night),
										prev.id,
										w.id,
										share,
										want
									)
								)
							end
						end
					end
				end
			end
			t.expect(WeatherLogic.next("clear", 0) ~= "clear").toBe(true)
			t.expect(WeatherLogic.next("clear", 0.9999999, true) ~= "clear").toBe(true)
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
		end
	)

	t.test("day and night: clock, night factor, night slot (R24, WTH-01-AC4)", function()
		local D = DayNightData
		t.expect(D.CYCLE).toBe(1800)
		t.expect(D.DAY).toBe(1200)
		t.expect(math.abs(DayNightLogic.clockTime(0) - 6.5) < 1e-6).toBe(true)
		t.expect(math.abs(DayNightLogic.clockTime(600) - 12.25) < 1e-6).toBe(true)
		t.expect(math.abs(DayNightLogic.clockTime(1200) - 18) < 1e-6).toBe(true)
		t.expect(math.abs(DayNightLogic.clockTime(1800 - 1e-6) - 6.5) < 1e-3).toBe(true)
		-- midnight lands inside the night part
		local mid = DayNightLogic.clockTime(1200 + 600 * (6 / 12.5))
		t.expect(math.abs(mid - 0) < 1e-6 or math.abs(mid - 24) < 1e-6).toBe(true)
		t.expect(DayNightLogic.nightFactor(12)).toBe(0)
		t.expect(DayNightLogic.nightFactor(0)).toBe(1)
		t.expect(DayNightLogic.nightFactor(18) > 0 and DayNightLogic.nightFactor(18) < 1).toBe(true)
		-- with slots aligned to the cycle, the third 10-minute slot of each cycle is the night one
		t.expect(DayNightLogic.slotIsNight(0, 600)).toBe(false)
		t.expect(DayNightLogic.slotIsNight(600, 600)).toBe(false)
		t.expect(DayNightLogic.slotIsNight(1200, 600)).toBe(true)
		-- QA time: the epoch it returns makes the clock read that hour
		for _, hour in { 0, 3, 6.5, 12, 17.9, 22.6 } do
			local epoch = DayNightLogic.epochFor(hour, 1000)
			local clock = DayNightLogic.clockTime(DayNightLogic.phase(1000, epoch))
			local diff = math.abs(clock - hour) % 24
			t.expect(math.min(diff, 24 - diff) < 1e-3).toBe(true)
		end
	end)

	t.test("the weather never sets the time of day (R24)", function()
		for _, w in WeatherData.list do
			t.expect((w.look :: any).clockTime).toBe(nil)
		end
		t.expect(WeatherData.byId.aurora.nightOnly).toBe(true)
	end)

	t.test("effects (R22) and defaults", function()
		t.expect(WeatherLogic.effects("snowfall").respawnSeconds).toBe(4.5)
		t.expect(WeatherLogic.effects("warmFront").thawSpeed).toBe(1.15)
		t.expect(WeatherLogic.effects("blizzard").thawSpeed).toBe(0.9)
		t.expect(WeatherLogic.effects("blizzard").catchCoins).toBe(1.4)
		t.expect(WeatherLogic.effects("aurora").variantChance).toBe(2)
		local clear = WeatherLogic.effects("clear")
		t.expect(clear.thawSpeed).toBe(1)
		t.expect(clear.catchCoins).toBe(1)
		t.expect(clear.variantChance).toBe(1)
		t.expect(clear.respawnSeconds).toBe(nil)
		t.expect(WeatherLogic.effects("nope").thawSpeed).toBe(1)
		t.expect(WeatherLogic.get(42)).toBe(nil)
	end)

	t.test("HUD texts: a name, effect and icon for every weather", function()
		for _, w in WeatherData.list do
			local text = UiText.weather[w.id]
			t.expect(type(text) == "table" and type(text.name) == "string" and type(text.effect) == "string").toBe(true)
			t.expect(type(text.icon)).toBe("string")
			t.expect(text.nightIcon == nil or type(text.nightIcon) == "string").toBe(true)
		end
	end)

	t.test("a running server publishes the weather and its end (AC2, engine)", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local id = Workspace:GetAttribute("Weather")
		local endsAt = Workspace:GetAttribute("WeatherEndsAt")
		t.expect(WeatherLogic.get(id) ~= nil).toBe(true)
		t.expect(type(endsAt)).toBe("number")
		local left = (endsAt :: number) - Workspace:GetServerTimeNow()
		t.expect(left > -1 and left <= 3600).toBe(true)
		t.expect(type(Workspace:GetAttribute("DayEpoch"))).toBe("number")
	end)
end
