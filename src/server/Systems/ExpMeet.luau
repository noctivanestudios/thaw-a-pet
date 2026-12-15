--!strict
-- EXP-01 Living Field, slice S4 P3 Calm meeting (Sandbox exp-living-field/PLAN.md). Inert until
-- that slice fills it: the meeting's server wiring around Systems/Catch (Logic/MeetLogic).
-- Hooks register only while the flag is on (Experiments.whileOn with Config/LivingField.FLAG). Started
-- from init.server.luau already, so the slice never edits the bootstrap.

local ExpMeet = {}

function ExpMeet.start() end

return ExpMeet
