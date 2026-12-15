--!strict
-- ANA-01 `ThawRejected` (GAME_SPEC §12 custom event, reason): the server's refusals of the thaw remotes
-- (TraceBegin, TraceUpdate, TraceEnd; Systems/Ice), heard through Guard.onReject (the refusal path of
-- every Guard remote, quiet reasons included: shell, rite, layer, face, moved, rate, args...). They are
-- tallied per player and (remote, reason) (Logic/RejectTally) and sent every FLUSH_EVERY seconds and when
-- the player leaves: one event per pair, value = refusals since the last flush, fields { reason,
-- remote }. No remote; nothing here changes a thaw.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RejectTally = require(ReplicatedStorage.Shared.Logic.RejectTally)
local Guard = require(script.Parent.Parent.Net.Guard)
local Analytics = require(script.Parent.Parent.Analytics)

local ThawRejects = {}

ThawRejects.FLUSH_EVERY = 60 -- seconds

local tallies: { [Player]: RejectTally.Tally } = {}
local started = false

-- Counts one refusal hook call (Guard.onReject: player, remote, reason, count).
function ThawRejects.note(player: Player, remote: string, reason: string, count: number)
	local tally = tallies[player]
	if not tally then
		if player.Parent ~= Players then
			return
		end
		tally = RejectTally.new()
		tallies[player] = tally
	end
	RejectTally.add(tally, remote, reason, count)
end

-- Sends the player's tally now (one ThawRejected per remote and reason) and clears it. Returns the
-- events sent.
function ThawRejects.flush(player: Player): number
	local tally = tallies[player]
	if not tally then
		return 0
	end
	local rows = RejectTally.drain(tally)
	for _, row in rows do
		Analytics.custom(player, "ThawRejected", row.count, { row.reason, row.remote })
	end
	return #rows
end

function ThawRejects.start()
	if started then
		return
	end
	started = true
	Guard.onReject(ThawRejects.note)
	Players.PlayerRemoving:Connect(function(player)
		ThawRejects.flush(player)
		tallies[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(ThawRejects.FLUSH_EVERY)
			for player in tallies do
				ThawRejects.flush(player)
			end
		end
	end)
end

return ThawRejects
