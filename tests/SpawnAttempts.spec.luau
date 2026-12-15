--!strict
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Attempts = require(Server.Logic.SpawnAttempts)

local function unexpectedRejoin()
	error("Spawn recovered or player left")
end

return function(t: any)
	t.test("Pen spawn recovers a transient load error and a death during load exactly once", function()
		local calls, reports, waits = 0, 0, {}
		local placed = Attempts.run(function()
			calls += 1
			if calls == 1 then
				error("transient")
			end
			return calls == 3
		end, function()
			return true
		end, function(dt)
			table.insert(waits, dt)
		end, function()
			reports += 1
		end, unexpectedRejoin)
		t.expect(placed).toBe(true)
		t.expect(reports).toBe(1)
		t.expect(calls).toBe(3)
		t.expect(waits).toEqual({ 1, 2 })
	end)
	t.test("Pen spawn cancels on leave or replacement, including during backoff", function()
		for _, available in { false, true } do
			local missing = available
			local calls = 0
			t.expect(Attempts.run(function()
				calls += 1
				return false
			end, function()
				return missing
			end, function()
				missing = false
			end, error, unexpectedRejoin)).toBe(false)
			t.expect(calls).toBe(1)
		end
	end)
	t.test("Unavailable spawn has a bounded retry budget", function()
		local calls, notices = 0, 0
		t.expect(Attempts.run(
			function()
				calls += 1
				return false
			end,
			function()
				return true
			end,
			function() end,
			error,
			function()
				notices += 1
			end
		)).toBe(false)
		t.expect(notices).toBe(1)
		t.expect(calls).toBe(3)
	end)
	t.test("A valid replacement on the final attempt never triggers rejoin", function()
		local calls = 0
		t.expect(Attempts.run(function()
			calls += 1
			return false
		end, function()
			return calls < 3
		end, function() end, error, unexpectedRejoin)).toBe(false)
		t.expect(calls).toBe(3)
	end)
end
