--!strict
-- ANA-01 ThawRejected (GAME_SPEC §12; Logic/RejectTally, Systems/ThawRejects). Unit: refusals of the
-- thaw remotes are tallied per (remote, reason), the reasons that refuse no thaw (stale, quiet) and
-- other remotes are not; a flood of one reason is one row whose count is the flood; the tally stays
-- small whatever reasons arrive and is empty after a drain. Engine (Play with a player, t.skip
-- otherwise): a forged TraceUpdate for a block that does not exist and one with bad arguments reach
-- the tally through Guard, and a flush sends one ThawRejected per pair.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local RejectTally = require(ReplicatedStorage:WaitForChild("Shared").Logic.RejectTally) :: any

return function(t: any)
	t.test("OVH-02-AC2 only locked PowerSet choices join the thaw report tally, once per remote", function()
		local tally = RejectTally.new()
		for _, reason in { "args", "rate", "quiet", "stale" } do
			t.expect(RejectTally.add(tally, "PowerSet", reason, 1)).toBe(false)
		end
		for _, remote in { "PowerSet", "TraceBegin", "TraceUpdate" } do
			t.expect(RejectTally.add(tally, remote, "power", 1)).toBe(true)
			t.expect(RejectTally.add(tally, remote, "power", 2)).toBe(true)
		end
		local rows = RejectTally.drain(tally)
		t.expect(#rows).toBe(3)
		for i, remote in { "PowerSet", "TraceBegin", "TraceUpdate" } do
			t.expect(rows[i].remote).toBe(remote)
			t.expect(rows[i].reason).toBe("power")
			t.expect(rows[i].count).toBe(3)
		end
		t.expect(#RejectTally.drain(tally)).toBe(0)
	end)

	t.test("ANA-01 RejectTally: per remote and reason, once per flush, bounded", function()
		local tally = RejectTally.new()
		-- a refused report every frame for 10 s at 10 reports a second: one row of 100
		for _ = 1, 100 do
			t.expect(RejectTally.add(tally, "TraceUpdate", "rite", 1)).toBe(true)
		end
		t.expect(RejectTally.add(tally, "TraceUpdate", "shell", 3)).toBe(true)
		t.expect(RejectTally.add(tally, "TraceBegin", "heat", nil)).toBe(true)
		-- not refusals of a thaw, or not a thaw remote: not counted
		t.expect(RejectTally.add(tally, "TraceUpdate", "stale", 1)).toBe(false)
		t.expect(RejectTally.add(tally, "TraceUpdate", "quiet", 1)).toBe(false)
		t.expect(RejectTally.add(tally, "BuyUpgrade", "coins", 1)).toBe(false)
		t.expect(RejectTally.add(tally, "TraceUpdate", "", 1)).toBe(false)
		t.expect(RejectTally.add(tally, "TraceUpdate", 5, 1)).toBe(false)
		-- odd counts count as one
		t.expect(RejectTally.add(tally, "TraceEnd", "args", 0 / 0)).toBe(true)
		t.expect(RejectTally.add(tally, "TraceEnd", "args", -2)).toBe(true)
		local rows = RejectTally.drain(tally)
		local got = {}
		for _, r in rows do
			table.insert(got, `{r.remote}/{r.reason}={r.count}`)
		end
		t.expect(table.concat(got, " "))
			.toBe("TraceBegin/heat=1 TraceEnd/args=2 TraceUpdate/rite=100 TraceUpdate/shell=3")
		t.expect(#RejectTally.drain(tally)).toBe(0)
		-- many distinct reasons: at most MAX_PAIRS pairs, the rest under "other", every refusal kept
		for i = 1, 40 do
			RejectTally.add(tally, "TraceUpdate", `r{i}`, 1)
		end
		local many = RejectTally.drain(tally)
		local total, other = 0, 0
		for _, r in many do
			total += r.count
			if r.reason == "other" then
				other = r.count
			end
		end
		t.expect(#many <= RejectTally.MAX_PAIRS + 1).toBe(true)
		t.expect(total).toBe(40)
		t.expect(other).toBe(40 - RejectTally.MAX_PAIRS)
		-- a long reason is cut
		RejectTally.add(tally, "TraceUpdate", string.rep("x", 200), 1)
		t.expect(#RejectTally.drain(tally)[1].reason).toBe(RejectTally.MAX_REASON)
	end)

	t.test("ANA-01 engine: refused thaw reports reach ThawRejected through Guard, once per pair", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Guard = require(Server.Net.Guard) :: any
		local ThawRejects = require(Server.Systems.ThawRejects) :: any
		ThawRejects.flush(p) -- start from an empty tally
		-- a report for a block that is not there (stale: not counted) and one with broken arguments (args)
		Guard.dispatch("TraceUpdate", p, "qa-no-such-block", 1, 1, 0.1, {}, nil)
		Guard.dispatch("TraceUpdate", p, 42, "x")
		Guard.dispatch("TraceUpdate", p, 43, "y")
		task.wait(0.2)
		t.expect(ThawRejects.flush(p)).toBe(1) -- one ThawRejected: TraceUpdate / args, value 2
		t.expect(ThawRejects.flush(p)).toBe(0)
	end)
end
