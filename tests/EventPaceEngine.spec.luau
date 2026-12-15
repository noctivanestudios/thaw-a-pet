--!strict
-- Run only on an isolated Studio Play server, before spawning a visual fixture.
local RunService = game:GetService("RunService")

return function(t: any)
	t.test("Event clocks reject a late stroke before cleanup and end without cracking", function()
		local ok, ready = pcall(function()
			return RunService:IsRunning() and RunService:IsServer() and RunService:IsStudio()
		end)
		if not ok or not ready then
			t.skip("requires Studio Play")
			return
		end
		local Players = game:GetService("Players")
		local Workspace = game:GetService("Workspace")
		if not Workspace:GetAttribute("CoreIceNext") or #Players:GetPlayers() ~= 1 then
			t.skip("requires an isolated Studio server with one player")
			return
		end
		local player = Players:GetPlayers()[1]
		local Systems = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Systems")
		local Ice = require(Systems.Ice) :: any
		local Core = require(Systems.CoreIce) :: any
		local Great = require(Systems.GreatIce) :: any
		if Core.live() or Great.live() then
			t.skip("an event is already live")
			return
		end
		for _, event in { Core, Great } do
			local core = event == Core
			local seconds = if core then 300 else 600
			local block = if core then Core.spawn() else Great.rise()
			assert(block and event.strength().n == 1, "initial strength must be solo")
			assert(not block.expires and not block.part:GetAttribute("ThawEndsAt"), "early timer")
			local idle = block.idleUntil
			assert(idle > os.clock(), "idle expiry missing")
			block.idleUntil = os.clock() - 1
			Ice.startEventClock(block, seconds)
			assert(Ice.expired(block) and not block.expires, "idle timeout bypassed")
			local joined, reason = Ice.handlers.begin(player, block.id, 1, 1, nil)
			assert(not joined and reason == "stale", "late join accepted")
			block.idleUntil = idle
			Ice.startEventClock(block, seconds)
			local deadline = block.expires
			local stamp = block.part:GetAttribute("ThawEndsAt")
			assert(math.abs(deadline - os.clock() - seconds) < 1, "server deadline")
			assert(math.abs(stamp - Workspace:GetServerTimeNow() - seconds) < 1, "replicated deadline")
			Ice.startEventClock(block, seconds + 10)
			assert(deadline == block.expires and stamp == block.part:GetAttribute("ThawEndsAt"), "timer reset")
			block.expires = os.clock() - 1
			assert(Ice.expired(block), "late update window")
			local accepted, why = Ice.handlers.update(player, block.id, 1, 1, nil, nil, 0, nil, nil)
			assert(not accepted and why == "stale", "late melt accepted")
			event.step(0)
			assert(not Ice.get(block.id) and not event.live() and not block.cracked, "timer failed to remove ice")
			local ending = event.lastEnd()
			assert(ending.outcome == (if core then "faded" else "sunk"), "unexpected outcome")
			event.step(0)
			assert(event.lastEnd() == ending, "event ended twice")
		end
	end)
end
