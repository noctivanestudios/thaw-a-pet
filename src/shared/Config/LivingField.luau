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

-- S4 P3 Calm meeting (Systems/ExpMeet, Logic/MeetLogic): studs, seconds, studs per second. A freed pet keeps
-- `keep` (+ its body) from its owner; while the owner stays calm for `calmNeed` (/ help) its kept distance
-- shrinks by `approach` (x help) a second to `meet` (+ its body, at most MEET_IN of the net radius); the ring
-- fills at the chase's rate (CatchLogic.fillRate x FILL) while the net covers it, the owner is calm and gives it
-- its room (EASE), and never drains. An owner closing on it at `rush` or more, or jumping, within its kept distance + `startleMargin`
-- startles it: a dash `startleOver` over its walk for `startleFor` (State "burst"), and it keeps `backOff`
-- more (at most keep + backOff). `walk`: share of its archetype's top speed it walks at.
LivingField.Meet = {
	-- the owner, from server-validated positions (Movement.check)
	SMOOTH = 0.25, -- time constant of the owner's smoothed closing speed
	CALM_CLOSE = 4, -- closing on the pet at most this is calm (PC has no slow walk: standing, drifting, past, away)
	SENSE_GAP = 0.5, -- a longer gap between two validated positions starts the closing estimate afresh
	JUMP_LIFT = 1.2, -- the root this far over its standing height (CatchLogic.STAND) is up in a jump
	-- the pet
	BODY_MAX = 6, -- the pet's half length it keeps over its distances, at most
	MEET_IN = 0.8, -- its meeting spot is at most this share of the owner's net radius (the ring can fill)
	EASE = 2, -- the ring fills only while the owner stands no closer than its kept distance less this
	STOP = 0.5, -- it stands still this close to its spot ...
	GO = 1.2, -- ... and walks again once its spot is this far (no shuffling on the spot)
	ARRIVE = 2.5, -- it slows down within this of its spot ...
	SLOW_SHARE = 0.35, -- ... to at least this share of its walk
	WOBBLE_RATE = 0.9, -- radians a second of the slow sway of its line in (wobble)
	CIRCLE_LOOK = 0.6, -- a circling pet aims this many seconds ahead on its circle
	CIRCLE_AHEAD = 0.9, -- radians ahead at most
	STARTLE_GAP = 1.5, -- after a startle's dash, no other startle for this long
	STARTLE_SPREAD = 0.5, -- radians either side of straight away it dashes
	BLINK_RETRY = 0.5, -- a blink refused (no clear line or floor) is tried again this much later
	FILL = 1, -- x the chase's ring rate
	-- the pack and the Steady skill calm it faster: help = 1 + per follower + x Steady's drain cut (0.15-0.5)
	FOLLOWER_HELP = 0.12,
	FOLLOWER_CAP = 4,
	STEADY_HELP = 1,
	HELP_MAX = 2,
	temperaments = {
		-- skittish but curious: startles early, comes back quickly
		runner = {
			style = "keep",
			keep = 10,
			meet = 3.5,
			calmNeed = 0.6,
			approach = 2.5,
			walk = 0.5,
			wobble = 0.3,
			startleMargin = 5,
			rush = 7,
			backOff = 6,
			startleFor = 0.5,
			startleOver = 4,
		},
		-- shy: a wider distance, longer stillness, slow to come
		heavy = {
			style = "keep",
			keep = 15,
			meet = 4.5,
			calmNeed = 2.5,
			approach = 1.5,
			walk = 0.4,
			wobble = 0.1,
			startleMargin = 6,
			rush = 8,
			backOff = 8,
			startleFor = 0.6,
			startleOver = 2,
		},
		-- circles its owner at `circle` studs/s and spirals in
		flyer = {
			style = "circle",
			keep = 11,
			meet = 4,
			calmNeed = 1,
			approach = 2,
			walk = 0.45,
			circle = 5,
			startleMargin = 4,
			rush = 8,
			backOff = 5,
			startleFor = 0.5,
			startleOver = 4,
		},
		-- hops round its owner: a hop of up to hopLen (hopArc of it round them) every hopEvery + hopFor, turning
		-- back every flipEvery hops
		jumper = {
			style = "hop",
			keep = 10,
			meet = 3.5,
			calmNeed = 0.8,
			approach = 2.2,
			walk = 0.5,
			hopEvery = 0.6,
			hopFor = 0.45,
			hopLen = 3.5,
			hopArc = 2.5,
			hopHeight = 1.4,
			flipEvery = 3,
			startleMargin = 4,
			rush = 8,
			backOff = 6,
			startleFor = 0.5,
			startleOver = 4,
		},
		-- walks slowly, blinks blinkMin..blinkMax closer to its spot every blinkEvery (the chase's blink tell
		-- and mark, then out of sight for blinkHide)
		phantom = {
			style = "blink",
			keep = 12,
			meet = 3.5,
			calmNeed = 1.2,
			approach = 2,
			walk = 0.3,
			blinkEvery = 3,
			blinkMin = 4,
			blinkMax = 8,
			blinkTell = 0.5,
			blinkHide = 0.3,
			startleMargin = 4,
			rush = 8,
			backOff = 6,
			startleFor = 0.5,
			startleOver = 4,
		},
		-- plays: while its owner comes for it, the chase's own steering (dashes and cuts, CatchLogic.steer)
		-- and its ring fills whenever the net covers it; it comes back when they stop (never startles)
		trickster = {
			style = "play",
			plays = true,
			keep = 9,
			meet = 3.5,
			calmNeed = 0.8,
			approach = 3,
			walk = 0.55,
			wobble = 0.3,
		},
	},
}

return LivingField
