--!strict
-- EXP-01 Living Field, slice S2 P1 Warm ground (Sandbox exp-living-field/PLAN.md). Inert until
-- that slice fills it: Ice.onCracked adds a warm patch, a 1 Hz pass writes the block attribute
-- `Warmth`, an Ice.onAttempt hook pre-melts from fresh warmth and marks cascades (ExpMeter.mark).
-- Hooks register only while the flag is on (Experiments.whileOn with Config/LivingField.FLAG). Started
-- from init.server.luau already, so the slice never edits the bootstrap.

local WarmField = {}

function WarmField.start() end

return WarmField
