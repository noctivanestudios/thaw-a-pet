--!strict
-- EXP-01 Living Field, slice S3 P2 The pack helps (Sandbox exp-living-field/PLAN.md). Inert until
-- that slice fills it: an Ice.onAttempt hook that adds the pack's melt rate (Logic/PackLogic) to the
-- melt.
-- Hooks register only while the flag is on (Experiments.whileOn with Config/LivingField.FLAG). Started
-- from init.server.luau already, so the slice never edits the bootstrap.

local PackHelp = {}

function PackHelp.start() end

return PackHelp
