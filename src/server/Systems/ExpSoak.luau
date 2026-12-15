--!strict
-- EXP-01 Living Field, slice S1 P4 Optional precision (Sandbox exp-living-field/PLAN.md). Inert
-- until that slice fills it: an Ice.onAttempt hook that adds the soak rate to the melt (TraceLogic
-- ambient) and sets calm.
-- Hooks register only while the flag is on (Experiments.whileOn with Config/LivingField.FLAG). Started
-- from init.server.luau already, so the slice never edits the bootstrap.

local ExpSoak = {}

function ExpSoak.start() end

return ExpSoak
