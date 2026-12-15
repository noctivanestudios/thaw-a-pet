--!strict
-- CORE-10: one Analytics module for the §12 funnel, economy and custom events. A recorder backend
-- checks order and once-per-player; one pass through the real AnalyticsService checks the calls
-- are accepted without errors.

local QaTarget = require(script.Parent.QaTarget) :: any
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics")) :: any

type Call = { kind: string, player: any, a: any, b: any, c: any }

local function recorder(): (any, { Call })
	local calls: { Call } = {}
	local backend = {
		onboarding = function(player, step, name)
			table.insert(calls, { kind = "funnel", player = player, a = step, b = name, c = nil })
		end,
		economy = function(player, flow, currency, amount, _balance, transactionType, _sku)
			table.insert(calls, { kind = flow, player = player, a = transactionType, b = amount, c = currency })
		end,
		custom = function(player, name, value, fields)
			table.insert(calls, { kind = "custom", player = player, a = name, b = value, c = fields })
		end,
	}
	return backend, calls
end

return function(t: any)
	t.test("funnel steps are logged in order, once per player, skipped steps filled in", function()
		local backend, calls = recorder()
		Analytics.setBackend(backend)
		local ok, err = pcall(function()
			local a, b = { name = "A" } :: any, { name = "B" } :: any
			local pa, pb = { step = 0 }, { step = 0 }
			-- player A reaches every step, with a skip and repeats
			t.expect(Analytics.funnel(a, "Spawned", pa)).toBe(true)
			t.expect(Analytics.funnel(a, "TraceStarted", pa)).toBe(true) -- logs IceTargeted too
			t.expect(Analytics.funnel(a, "IceTargeted", pa)).toBe(false) -- already counted
			t.expect(Analytics.funnel(a, "Spawned", pa)).toBe(false)
			t.expect(Analytics.funnel(a, "FirstCatch", pa)).toBe(false) -- retired step
			t.expect(pa.step).toBe(3)
			for _, step in Analytics.FUNNEL do
				Analytics.funnel(a, step, pa)
			end
			t.expect(Analytics.funnel(a, "SecondZone", pa)).toBe(false)
			-- player B is independent
			Analytics.funnel(b, "Spawned", pb)
			Analytics.funnel(b, "Spawned", pb)
			-- an unknown step is refused
			t.expect(Analytics.funnel(a, "Bogus", pa)).toBe(false)

			local stepsA, stepsB = {}, {}
			for _, c in calls do
				if c.kind == "funnel" then
					table.insert(if c.player == a then stepsA else stepsB, c.a)
					t.expect(c.b).toBe(Analytics.FUNNEL[c.a])
				end
			end
			t.expect(table.concat(Analytics.FUNNEL, ","))
				.toBe("Spawned,IceTargeted,TraceStarted,TraceCompleted,FirstPet,SecondPet,FirstUpgrade,SecondZone")
			t.expect(#stepsA).toBe(8)
			for i, step in stepsA do
				t.expect(step).toBe(i)
			end
			t.expect(#stepsB).toBe(1)
			t.expect(pa.step).toBe(8)
			t.expect(pb.step).toBe(1)
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("economy: spec sources and sinks accepted, anything else refused", function()
		local backend, calls = recorder()
		Analytics.setBackend(backend)
		local ok, err = pcall(function()
			local p = {} :: any
			t.expect(Analytics.economy(p, "source", 25, 125, "Catch", "common")).toBe(true)
			t.expect(Analytics.economy(p, "sink", 100, 25, "Heater", "tier2")).toBe(true)
			t.expect(Analytics.economy(p, "source", 5, 30, "Heater", "x")).toBe(false) -- a sink as source
			t.expect(Analytics.economy(p, "source", 5, 30, "Thaw", "x")).toBe(false) -- not in §12
			t.expect(Analytics.economy(p, "source", 0, 30, "Catch", "x")).toBe(false)
			t.expect(Analytics.economy(p, "source", 0 / 0, 30, "Catch", "x")).toBe(false)
			t.expect(Analytics.economy(p, "source", math.huge, 30, "Catch", "x")).toBe(false)
			t.expect(#calls).toBe(2)
			t.expect(calls[1].kind).toBe("source")
			t.expect(calls[1].c).toBe("Coins")
			t.expect(calls[2].kind).toBe("sink")
			t.expect(calls[2].a).toBe("Heater")
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("custom events: spec names only, string fields mapped to CustomField01..03", function()
		local backend, calls = recorder()
		Analytics.setBackend(backend)
		local ok, err = pcall(function()
			local p = {} :: any
			t.expect(Analytics.custom(p, "PetCaught", 3, { "rare", "Runner", "1.4", "extra" })).toBe(true)
			t.expect(Analytics.custom(p, "PetFreed", 1)).toBe(false)
			t.expect(#calls).toBe(1)
			local fields = calls[1].c
			t.expect(fields[Enum.AnalyticsCustomFieldKeys.CustomField01.Name]).toBe("rare")
			t.expect(fields[Enum.AnalyticsCustomFieldKeys.CustomField03.Name]).toBe("1.4")
			local n = 0
			for _ in fields do
				n += 1
			end
			t.expect(n).toBe(3)
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("the real AnalyticsService accepts each funnel step and a source and a sink", function()
		local player = QaTarget.player()
		if not player then
			t.skip("needs Play with a player for real AnalyticsService")
			return
		end
		Analytics.setBackend(nil)
		Analytics.lastError = nil
		local progress = { step = 0 } -- throwaway: the player's saved ftue step is not touched
		for _, step in Analytics.FUNNEL do
			Analytics.funnel(player, step, progress)
		end
		t.expect(Analytics.economy(player, "source", 10, 10, "Catch", "common")).toBe(true)
		t.expect(Analytics.economy(player, "sink", 10, 0, "Heater", "tier2")).toBe(true)
		t.expect(Analytics.custom(player, "NewSpecies", 1, { "test" })).toBe(true)
		t.expect(Analytics.lastError).toBe(nil)
		t.expect(progress.step).toBe(8)
	end)

	t.test("a failed funnel call does not advance the saved cursor and is retried later", function()
		local failAt = 3
		local logged: { number } = {}
		Analytics.setBackend({
			onboarding = function(_player, step, _name)
				if step == failAt then
					return false
				end
				table.insert(logged, step)
				return true
			end,
			economy = function() end,
			custom = function() end,
		} :: any)
		local ok, err = pcall(function()
			local p = { name = "C" } :: any
			local progress = { step = 0 }
			t.expect(Analytics.funnel(p, "TraceCompleted", progress)).toBe(false) -- steps 1, 2 ok; 3 fails
			t.expect(progress.step).toBe(2)
			failAt = -1
			t.expect(Analytics.funnel(p, "TraceCompleted", progress)).toBe(true) -- 3 and 4 now
			t.expect(progress.step).toBe(4)
			t.expect(table.concat(logged, ",")).toBe("1,2,3,4")
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)
end
