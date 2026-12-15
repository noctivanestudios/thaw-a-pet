--!strict
-- AUD-01 engine half (Hooks agent): the server relay in the live server. Run inside the game's module
-- state: ServerStorage.QA:Invoke("runTests", -1, "Aud01Engine", -2) in Play (t.skip otherwise). The
-- clients' half (drawn beams, at most 3 sizzles at 25 %) is the AUD-01 Studio checklist with
-- OtherBeamsController.state() on a second client (docs/notes/AUD-01.md).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

return function(t: any)
	t.test("AUD-01 relay: BeamSync is unreliable; a published beam is sent once, then off after STALE", function()
		local list = QaTarget.participants()
		if not RunService:IsRunning() or #list < 1 then
			t.skip("needs a Studio test server with a player")
		end
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild("BeamSync")
		t.expect(remote ~= nil and remote:IsA("UnreliableRemoteEvent")).toBe(true)
		local Systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
		local BeamRelay = require(Systems:WaitForChild("BeamRelay")) :: any
		local BeamSyncLogic = require(ReplicatedStorage.Shared.Logic.BeamSyncLogic) :: any
		local player = list[1]
		local now = os.clock()
		local sent0 = BeamRelay.stats().sent
		BeamRelay.publish(player, "qaBeamBlock", { 0.5, -0.5, 0.02 }, true)
		BeamRelay.tick(now)
		local s1 = BeamRelay.stats()
		t.expect(s1.sent >= sent0 + 1).toBe(true)
		t.expect(s1.on >= 1).toBe(true)
		-- the same spot again: nothing new to send
		BeamRelay.publish(player, "qaBeamBlock", { 0.5, -0.5, 0.02 }, true)
		BeamRelay.tick(os.clock())
		local s2 = BeamRelay.stats()
		-- no report for longer than STALE: turned off (one more event), then forgotten
		BeamRelay.tick(os.clock() + BeamSyncLogic.STALE + 0.05)
		local s3 = BeamRelay.stats()
		t.expect(s3.sent >= s2.sent + 1).toBe(true)
		BeamRelay.tick(os.clock() + BeamSyncLogic.STALE + 0.1)
		t.expect(BeamRelay.stats().tracked <= s3.tracked).toBe(true)
	end)
end
