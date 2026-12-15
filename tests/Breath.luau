--!strict
-- Studio runs a spec on one server thread, and the engine stops a thread that works about 10 s
-- without yielding ("Script timeout: exhausted allowed execution time"; QA 2026-12-15: FocusFrame,
-- PetBuilder and SkyKeepClear never finished). `Breath.take()` yields one frame after every 50 ms of
-- work; `Breath.tests(t)` starts every test of a spec with one. The checks themselves are unchanged.
-- Lune without the DOM shim has no task library: there a breath does nothing.

local Breath = {}

local last = os.clock()

function Breath.take()
	if os.clock() - last >= 0.05 then
		pcall(function()
			task.wait()
		end)
		last = os.clock()
	end
end

-- The spec runner `t` with a breath before each test body.
function Breath.tests(t: any): any
	return setmetatable({
		test = function(name: string, fn: () -> ())
			t.test(name, function()
				Breath.take()
				fn()
			end)
		end,
	}, { __index = t })
end

return Breath
