--!strict
-- EXP-01 Living Field S0: the experiment flag (Systems/Experiments) and the session meter's pure part
-- (Logic/ExpMeterLogic). Pure: runs offline (`lune run tools/sim/run_specs.luau Experiments.spec`) and in
-- Studio. Every flag case uses its own set, never the server's (a Studio run must not flip the game).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Experiments = require(Server:WaitForChild("Systems"):WaitForChild("Experiments")) :: any
local M = require(Server:WaitForChild("Logic"):WaitForChild("ExpMeterLogic")) :: any
local LivingField = require(ReplicatedStorage.Shared.Config.LivingField) :: any

local FLAG = LivingField.FLAG

return function(t: any)
	t.test("EXP-01 the flag is known, off by default and fails closed outside Studio", function()
		t.expect(Experiments.FLAGS[FLAG]).toBe("ExpLivingField")
		local live = Experiments.new(false)
		t.expect(Experiments.isOn(FLAG, live)).toBe(false)
		t.expect(Experiments.set(FLAG, true, live)).toBe(false)
		t.expect(Experiments.isOn(FLAG, live)).toBe(false)
		local studio = Experiments.new(true)
		t.expect(Experiments.isOn(FLAG, studio)).toBe(false)
		-- the start value: Studio and an attribute that is exactly true
		t.expect(Experiments.startValue(true, true)).toBe(true)
		t.expect(Experiments.startValue(false, true)).toBe(false)
		for _, v in { "true" :: any, 1, false, {} } do
			t.expect(Experiments.startValue(true, v)).toBe(false)
		end
		t.expect(Experiments.startValue(true, nil)).toBe(false)
	end)

	t.test("EXP-01 set refuses unknown flags and non-booleans; listeners hear changes only", function()
		local s = Experiments.new(true)
		t.expect(Experiments.set("noSuchFlag", true, s)).toBe(false)
		t.expect(Experiments.set(FLAG, "on" :: any, s)).toBe(false)
		local heard = {}
		local disconnect = Experiments.onChanged(FLAG, function(on: boolean)
			table.insert(heard, on)
		end, s)
		t.expect(Experiments.set(FLAG, false, s)).toBe(true) -- already off: no change
		t.expect(#heard).toBe(0)
		t.expect(Experiments.set(FLAG, true, s)).toBe(true)
		t.expect(Experiments.set(FLAG, true, s)).toBe(true)
		t.expect(Experiments.isOn(FLAG, s)).toBe(true)
		t.expect(Experiments.set(FLAG, false, s)).toBe(true)
		t.expect(heard).toEqual({ true, false })
		disconnect()
		Experiments.set(FLAG, true, s)
		t.expect(#heard).toBe(2)
	end)

	t.test("EXP-01 whileOn registers only while the flag is on and cleans up at off and disconnect", function()
		local s = Experiments.new(true)
		local registered, setups, cleanups = 0, 0, 0
		local function setup(): () -> ()
			setups += 1
			registered += 1
			return function()
				cleanups += 1
				registered -= 1
			end
		end
		local stop = Experiments.whileOn(FLAG, setup, s)
		t.expect(setups).toBe(0) -- flag off: nothing registered
		Experiments.set(FLAG, true, s)
		Experiments.set(FLAG, true, s)
		t.expect(setups).toBe(1)
		t.expect(registered).toBe(1)
		Experiments.set(FLAG, false, s)
		t.expect(registered).toBe(0)
		Experiments.set(FLAG, true, s)
		t.expect(setups).toBe(2)
		stop()
		t.expect(cleanups).toBe(2)
		t.expect(registered).toBe(0)
		Experiments.set(FLAG, false, s)
		Experiments.set(FLAG, true, s)
		t.expect(setups).toBe(2)
		-- already on: setup runs at once; a setup with no cleanup is fine
		local ran = 0
		local stop2 = Experiments.whileOn(FLAG, function(): (() -> ())?
			ran += 1
			return nil
		end, s)
		t.expect(ran).toBe(1)
		stop2()
		-- a listener error is contained; the others still hear the change
		local later = 0
		Experiments.onChanged(FLAG, function()
			error("boom")
		end, s)
		Experiments.onChanged(FLAG, function()
			later += 1
		end, s)
		Experiments.set(FLAG, false, s)
		t.expect(later).toBe(1)
		-- a live set never runs a setup
		local live = Experiments.new(false)
		local liveRan = 0
		Experiments.whileOn(FLAG, function(): (() -> ())?
			liveRan += 1
			return nil
		end, live)
		Experiments.set(FLAG, true, live)
		t.expect(liveRan).toBe(0)
	end)

	t.test("EXP-01 meter: state priority, speed and the still threshold", function()
		t.expect(M.classify(true, true, 0, 1.5)).toBe("focus")
		t.expect(M.classify(false, true, nil, 1.5)).toBe("chase")
		t.expect(M.classify(false, false, nil, 1.5)).toBe("away")
		t.expect(M.classify(false, false, 1.49, 1.5)).toBe("still")
		t.expect(M.classify(false, false, 1.5, 1.5)).toBe("moving")
		t.expect(M.speed(nil, nil, 1)).toBe(nil)
		t.expect(M.speed(nil, Vector3.new(0, 0, 0), 1)).toBe(math.huge)
		t.expect(M.speed(Vector3.new(0, 0, 0), Vector3.new(3, 0, 4), 1)).toBe(5)
		t.expect(M.speed(Vector3.new(0, 0, 0), Vector3.new(3, 9, 4), 2)).toBe(2.5) -- height is ignored
		t.expect(M.speed(Vector3.new(0, 0, 0), Vector3.new(3, 0, 4), 0)).toBe(math.huge)
	end)

	t.test("EXP-01 meter: seconds per state and variant, stops count entries into still", function()
		local s = M.new()
		for _, st in { "moving", "still", "still", "focus", "still", "chase", "away" } do
			M.sample(s, "A", st, 1)
		end
		M.sample(s, "B", "still", 2)
		M.sample(s, "B", "still", 1)
		M.sample(s, "B", "moving", 0.5)
		local a, b = M.summary(s.tallies.A), M.summary(s.tallies.B)
		t.expect(a.seconds).toBe(7)
		t.expect(a.stops).toBe(2)
		t.expect(math.abs(a.shares.still - 3 / 7) < 1e-9).toBe(true)
		t.expect(math.abs(a.forced - 2 / 7) < 1e-9).toBe(true)
		t.expect(math.abs(a.shares.away - 1 / 7) < 1e-9).toBe(true)
		t.expect(b.seconds).toBe(3.5)
		t.expect(b.stops).toBe(1)
		t.expect(b.forced).toBe(0)
		local sum = 0
		for _, share in a.shares do
			sum += share
		end
		t.expect(math.abs(sum - 1) < 1e-9).toBe(true)
		-- a flip mid-stop keeps the previous state: the stop counted once, in the variant it began in
		local f = M.new()
		M.sample(f, "A", "still", 1)
		M.sample(f, "B", "still", 1)
		t.expect(f.tallies.A.stops).toBe(1)
		t.expect(f.tallies.B.stops).toBe(0)
		-- an empty tally has no NaN
		local e = M.summary(M.tallyOf(M.new(), "A"))
		t.expect(e.perMinute).toBe(0)
		t.expect(e.forced).toBe(0)
		t.expect(e.gapMedian).toBe(nil)
		t.expect(e.gapMean).toBe(nil)
	end)

	t.test("EXP-01 meter: crack gaps, blocks per minute, the gap cap and marks", function()
		local s = M.new()
		M.sample(s, "A", "moving", 120)
		for _, at in { 10, 20, 50, 60 } do
			M.crack(s, "A", at, 2)
		end
		local a = M.summary(s.tallies.A)
		t.expect(a.cracks).toBe(4)
		t.expect(a.perMinute).toBe(2)
		t.expect(a.gapMedian).toBe(20) -- the first two gaps (10, 30) under the cap of 2
		t.expect(a.gapMean).toBe(50 / 3) -- every gap (10, 30, 10)
		t.expect(M.median({ 3, 1, 2 })).toBe(2)
		t.expect(M.median({ 4, 1, 3, 2 })).toBe(2.5)
		local tally = M.tallyOf(s, "B")
		for _ = 1, 3 do
			M.mark(tally, "cascade", 2)
		end
		M.mark(tally, "nudge", 2)
		M.mark(tally, "third", 2) -- over the kind cap: dropped
		t.expect(tally.marks).toEqual({ cascade = 3, nudge = 1 })
		local line = M.format("Tester", -1, "B", M.summary(tally))
		t.expect(string.find(line, "[ExpMeter] B Tester (-1)", 1, true) ~= nil).toBe(true)
		t.expect(string.find(line, "cascade 3, nudge 1", 1, true) ~= nil).toBe(true)
		local aLine = M.format("Tester", -1, "A", a)
		t.expect(string.find(aLine, "blocks 4 (2.00/min) gap median 20.0s mean 16.7s", 1, true) ~= nil).toBe(true)
	end)
end
