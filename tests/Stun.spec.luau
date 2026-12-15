--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Archetypes = require(Shared.Config.Archetypes)
local CatchLogic = require(Shared.Logic.CatchLogic)
local StunLogic = require(Shared.Logic.StunLogic)
local Contracts = require(ServerScriptService.Server.Net.Contracts)

return function(t: any)
	t.test("CAT-06 unlocks the eight stun species and gates the zone and catch count", function()
		local ids = {
			"inky_octopus",
			"howl_wolf",
			"bellows_beetle",
			"kiln_tortoise",
			"fungus_tortoise",
			"glimmeye",
			"beluga",
			"radiant_sentinel",
		}
		local count = 0
		for _, twist in Archetypes.TWIST_BY_SPECIES do
			if twist == "stun" then
				count += 1
			end
		end
		t.expect(count).toBe(#ids)
		for _, id in ids do
			t.expect(Archetypes.twistOf(id)).toBe("stun")
		end
		t.expect(StunLogic.allowed(2, true, 100)).toBe(false)
		t.expect(StunLogic.allowed(3, false, 100)).toBe(false)
		t.expect(StunLogic.allowed(3, true, 24)).toBe(false)
		t.expect(StunLogic.allowed(3, true, 25)).toBe(true)
		t.expect(StunLogic.allowed(8, true, 25)).toBe(true)
	end)

	t.test("CAT-06 requires a closing owner close enough for a tell", function()
		local from = Vector3.zero
		t.expect(StunLogic.ready(from, Vector3.new(8, 0, 0), 9.5, 7)).toBe(true)
		t.expect(StunLogic.ready(from, Vector3.new(8, 0, 0), 9.4, 7)).toBe(false)
		t.expect(StunLogic.ready(from, Vector3.new(8.1, 0, 0), 10, 7)).toBe(false)
	end)

	t.test("CAT-06 shrinks the lane at every edge and a jump inside it still counts", function()
		local lane = StunLogic.lane(Vector3.zero, Vector3.xAxis, 10, 0, 0.3)
		t.expect(StunLogic.contains(lane, Vector3.new(5, 0, 0))).toBe(true)
		t.expect(StunLogic.contains(lane, Vector3.new(5, 8, 1.5))).toBe(true)
		t.expect(StunLogic.contains(lane, Vector3.new(5, 8.1, 0))).toBe(false)
		t.expect(StunLogic.contains(lane, Vector3.new(5, 0, -1.51))).toBe(false)
		t.expect(StunLogic.contains(lane, Vector3.new(0.49, 0, 0))).toBe(false)
		t.expect(StunLogic.contains(lane, Vector3.new(9.51, 0, 0))).toBe(false)
	end)

	t.test("CAT-06 adds rewind to a 0.7 second tell and scales stun by Speed behind", function()
		for _, ping in { 0.025, 0.145, 0.35, 0.8 } do
			local rewind = CatchLogic.rewind(ping)
			local lane = StunLogic.lane(Vector3.zero, Vector3.xAxis, 10, 12, rewind)
			t.expect(math.abs(lane.tellEnd - 12.7) < 1e-5).toBe(true)
			t.expect(math.abs(lane.strikeAt - (12.7 + rewind)) < 1e-5).toBe(true)
		end
		t.expect(StunLogic.duration(9, 9)).toBe(0.8)
		t.expect(math.abs(StunLogic.duration(9, 8) - 0.7) < 1e-5).toBe(true)
		t.expect(StunLogic.duration(9, 6)).toBe(0.5)
		t.expect(StunLogic.duration(9, 0)).toBe(0.5)
	end)

	t.test("CAT-06 drawn lane and adjudication agree across 50-350 ms RTT with jitter", function()
		for ms = 50, 350, 25 do
			local ping = ms / 1000
			local lane = StunLogic.lane(Vector3.zero, Vector3.xAxis, 10, 12, CatchLogic.rewind(ping), ping)
			local finish = lane.drawAt + StunLogic.TELL
			for _, jitter in { -0.03, 0, 0.03 } do
				local trip = math.max(0, ping / 2 + 0.025 + jitter)
				for _, leave in { -0.05, 0.1 } do
					local history = {}
					-- A sideways move crosses the edge at the chosen offset on screen.
					for i = 0, 16 do
						local at = 12 + i / 10
						local z = 1.5 + (at - trip - finish - leave) * 16
						CatchLogic.record(history, at, Vector3.new(5, 0, math.max(0, z)))
					end
					local feet = CatchLogic.posAt(history, lane.strikeAt)
					assert(feet, "the server must have a validated sample at strike time")
					t.expect(StunLogic.contains(lane, feet)).toBe(leave > 0)
				end
			end
		end
	end)

	t.test("CAT-06 PanelState is a strictly boolean 4/s burst 4 intent", function()
		local contract = Contracts.REMOTES.PanelState
		t.expect(contract.kind).toBe("event")
		t.expect(contract.rate).toBe(4)
		t.expect(contract.burst).toBe(4)
		t.expect(#contract.args).toBe(1)
		t.expect(contract.args[1].kind).toBe("bool")
	end)
end
