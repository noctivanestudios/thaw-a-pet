--!strict
-- EXP-01 Living Field (experiment, branch exp/living-field; brief and plan in
-- C:/Noctivane/Sandbox/thaw-a-pet/exp-living-field). Every constant of the experiment lives here, never in
-- Config/Trace or EconomyData, so variant A (flag off) keeps today's numbers untouched. Shared: the client
-- reads the flag mirror's name, and later slices predict with these numbers.

local LivingField = {}

-- S0 flag (Systems/Experiments): the flag's name, and its attribute. The start value is
-- ServerStorage[ATTRIBUTE] (Studio only; live servers fail closed); the server mirrors the flag to
-- Workspace[ATTRIBUTE] (true, or no attribute while off) for client behaviour only.
LivingField.FLAG = "livingField"
LivingField.ATTRIBUTE = "ExpLivingField"

-- S0 session meter (Systems/ExpMeter, Logic/ExpMeterLogic; Studio only, A and B alike)
LivingField.Meter = {
	PERIOD = 1, -- seconds between samples of every player
	-- a sample's seconds are capped (a debugger pause or a long frame does not count as minutes)
	MAX_DT = 3,
	-- horizontal studs per second below which a player outside focus and chase stands still
	STILL_SPEED = 1.5,
	MAX_GAPS = 1000, -- crack gaps kept per variant for the median (the mean counts all)
	MAX_KINDS = 16, -- distinct mark kinds per variant
}

-- S1 P4 Optional precision (Systems/ExpSoak, Logic/TraceLogic ambient and calm)

-- S2 P1 Warm ground (Systems/WarmField, Logic/WarmFieldLogic)

-- S3 P2 The pack helps (Systems/PackHelp, Logic/PackLogic)

-- S4 P3 Calm meeting (Systems/ExpMeet, Logic/MeetLogic)

return LivingField
