--!strict
-- EXP-01 Living Field, slice S4 P3 Calm meeting (Sandbox exp-living-field/PLAN.md): the wiring. While the flag
-- is on (Experiments.whileOn with Config/LivingField.FLAG; Studio only, live servers fail closed) it holds
-- Catch.useMeet, so every new release meets its owner calmly (Logic/MeetLogic) instead of the chase; at turn
-- off the hold is released and new releases chase as always (a run keeps the mode it began with). Started
-- from init.server.luau already, so the slice never edits the bootstrap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LivingField = require(ReplicatedStorage.Shared.Config.LivingField)
local Experiments = require(script.Parent.Experiments)

local ExpMeet = {}

-- Runs `use` (in the game Catch.useMeet, which returns its release) while the flag of `set` (default: the
-- server's) is on. Returns the disconnect.
function ExpMeet.wire(use: () -> () -> (), set: Experiments.Set?): () -> ()
	return Experiments.whileOn(LivingField.FLAG, use, set)
end

function ExpMeet.start()
	-- required here: Catch needs the running game, the wiring above does not (tests/Meet.spec)
	local Catch = require(script.Parent.Catch) :: any
	ExpMeet.wire(Catch.useMeet)
end

return ExpMeet
