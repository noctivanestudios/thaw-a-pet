--!strict
-- Other players' beams (AUD-01; GAME_SPEC §4 Audio, §13): the server relay. Systems/Ice calls
-- BeamRelay.publish once per TraceUpdate it accepted (samples validated, reservation, range, face,
-- layer and sight checked) with the report's samples and whether they melted; nothing else reaches it
-- and no client remote leads here. A loop sends what changed at most BeamSyncLogic.HZ times a second
-- to every client over the unreliable remote BeamSync (Logic/BeamSyncLogic: payload, batches of at
-- most BATCH beams), so the rate is the server's, whatever a client sends. A beam with no accepted
-- report for STALE seconds (the player stopped, lifted, left focus, lost the reservation or the block
-- cracked) is sent off. Cosmetic only: clients draw and hear it (Controllers/OtherBeamsController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local BeamSyncLogic = require(ReplicatedStorage.Shared.Logic.BeamSyncLogic)

local BeamRelay = {}

local states: { [number]: BeamSyncLogic.State } = {}
local sent = 0 -- events fired (QA)

-- An accepted beam report of `player` on block `blockId` (flat u, v, dt samples; `hot`: they melted).
function BeamRelay.publish(player: Player, blockId: string, samples: { number }, hot: boolean)
	local s = states[player.UserId]
	if not s then
		s = BeamSyncLogic.newState()
		states[player.UserId] = s
	end
	BeamSyncLogic.report(s, blockId, samples, hot, os.clock())
end

-- One tick: sends every changed beam (tests and the loop).
function BeamRelay.tick(now: number?)
	local flat = BeamSyncLogic.collect(states, now or os.clock(), {})
	if #flat == 0 then
		return
	end
	local remote = Net.unreliable("BeamSync")
	for _, chunk in BeamSyncLogic.chunks(flat) do
		remote:FireAllClients(chunk)
		sent += 1
	end
end

-- The relay's state for QA and engine specs: beams on, players tracked, events fired.
function BeamRelay.stats(): { on: number, tracked: number, sent: number }
	local on, tracked = 0, 0
	for _, s in states do
		tracked += 1
		if s.id ~= "" then
			on += 1
		end
	end
	return { on = on, tracked = tracked, sent = sent }
end

function BeamRelay.start()
	-- a player who leaves mid-beam: turned off on the next tick (clients hide it)
	Players.PlayerRemoving:Connect(function(player: Player)
		local s = states[player.UserId]
		if s then
			s.id, s.hot = "", false
		end
	end)
	task.spawn(function()
		local period = 1 / BeamSyncLogic.HZ
		while true do
			task.wait(period)
			local ok, err = pcall(function()
				BeamRelay.tick()
			end)
			if not ok then
				warn(`[BeamRelay] {err}`)
			end
		end
	end)
end

return BeamRelay
