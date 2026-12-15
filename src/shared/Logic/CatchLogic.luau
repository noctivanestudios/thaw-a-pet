--!strict
-- Pure rules of the Catch chase (GAME_SPEC R19, §3 gear, CAT-01, rev 21): net radius, catch ring
-- rate, drain, tiring, re-freeze, the zone speed and the runner's steering. No Instances, no
-- services: the server runs it at 10 Hz with a raycast probe (Systems/Catch); the tests and the
-- offline chase sim (tools/sim/catch_sim.luau) call it with plain values and their own probe.
--
-- Steering (rev 21, owner: "smarter, faster, sees where to run"): every tick the runner looks
-- along 16 compass directions (half of them re-cast per tick, the rest estimated from the last
-- cast and its own movement) and scores each by distance gained from the owner (and other players
-- nearby), open space ahead, room left inside the leash and the zone here and further on (corners,
-- dead ends), keeping its line (curves, not zigzags) and a slow wander. It turns towards the best
-- at a limited rate and changes speed with limited acceleration: it never stops dead. Archetype
-- tricks ride on top: sprinter bursts, dodger jukes, bounding hops, phantom blinks.
--
-- Ground (rev 27, owner: "why is it flying so much?"): a runner stands only on walkable ground a
-- player can follow (the zone floor and its path, `World.floor`), never on props, rocks, ice blocks
-- or fences, and never more than CLIMB studs above the zone floor; higher ground is a wall it
-- goes round. Hops (Jumper) and the Flyer's low flutter are drawn above it (CatchLogic.drawnHeight).
-- Spec rev 86 (Studio gate 2026-12-05): low snow drifts (RUNNER_GROUND) are ground it steps over, as
-- a player does; its knee-high eyes saw only their crests and it waded through their low ends.
--
-- Escape styles (spec rev 73, owner: "some wild pets should vault over objects, some make sharp
-- zigzags, someone teleports"): an act is a committed trick with stages the client can read from the
-- runner's State (CatchLogic.state). Vaulter (archetype "jumper"): when its flee line is blocked
-- close ahead by something low and short enough (World.hurdle), it jumps it on an arc and lands on
-- clear walkable floor beyond; its ground track (pos) runs straight under the arc, so range and the
-- look-back still measure the ground. Zigzagger ("trickster"): plants (the tell) and cuts sharply off
-- its flee line, alternating sides. Blinker ("phantom"): shimmers while the spot it will reappear on
-- is marked (the tell), vanishes (ring and re-freeze clocks paused) and reappears there. Between tricks
-- a runner stays at or under the zone's walk speed (speedCap); spec rev 167 (owner 2026-12-10: the
-- dodges and teleports were "not even felt in the chase") lets a trick's dash (a sprint, a cut, a vault's
-- leap) run up to TRICK_OVER studs/s over it while it lasts, and a blink jump 18-24 studs, so every trick
-- opens a gap the owner sees. Twists (R27) ride on top: Dig (underground along a clear line, hidden)
-- and Slide (belly slide, longer on slick ice). A zone's trick rate divides every trick interval.
-- Slick ice (R32): on a sheet (World.slick) a runner accelerates and turns at half its rate.
--
-- Zone chase (spec rev 116, owner 2026-12-06): Polar and the Sanctuary have faster runners in a bigger
-- chase space (EconomyData catch.zoneChase, CatchLogic.zoneChase; World.space). The leash, the edge keep,
-- how far it sees (SENSE) and judges a line (LOOK_MAX), the owner's hands (PASS, OWNER_AHEAD), the alarm
-- distances (NEAR, FAR) and the re-freeze distances are x the space; tricks, BODY and the walkable-ground
-- rules are not (docs/notes/RUNNER-LOOPS.md, "Zones 7-8, rev 116").

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Archetypes = require(script.Parent.Parent.Config.Archetypes)
local Breakout = require(script.Parent.Parent.Config.Breakout)

local CatchLogic = {}

CatchLogic.TICK = 0.1 -- 10 Hz server steering
CatchLogic.MAX_STEP = 0.15 -- s: longest steering step (a late tick moves less instead of jumping)
CatchLogic.LEASH = 45 -- studs around the block (rev 116: x the zone's chase space, CatchLogic.leash)
CatchLogic.HEIGHT_TOL = 6 -- max height difference for "in range"
CatchLogic.DRAIN = 0.10 -- ring per second outside range
CatchLogic.DRAIN_DELAY = 1 -- seconds outside range before the ring drains
CatchLogic.TIRE_AFTER = 25 -- seconds of chase, then
CatchLogic.TIRE_SLOW = 0.7 -- speed x 0.7
-- Re-freeze (rev 36, owner: "the runaway pet re-freezes rather quickly"): only when the owner has
-- given up, never while they are still chasing it.
CatchLogic.REFREEZE_DIST = 60 -- owner farther than this ...
CatchLogic.FAR_GRACE = 3 -- ... for this many seconds in a row -> re-freeze
CatchLogic.CHASE_DIST = 25 -- owner within this (horizontal) is still chasing: the give-up clock waits
CatchLogic.REFREEZE_OUT = 20 -- seconds out of range AND farther than CHASE_DIST in a row -> re-freeze
CatchLogic.REFREEZE_MAX_OUT = 60 -- seconds out of range in a row, chasing or not -> re-freeze
-- the shortest window of a re-frozen personal block (spec rev 139: a block's own window grows with its
-- thaw time, EconomyLogic.refreezeSeconds; Systems/Catch falls back to this only without one)
CatchLogic.REFROZEN_HOLD = 90
CatchLogic.FREEZE = 0.45 -- s: a pet that got away stands still while the ice grows round it
-- What the owner's screen shows (rev 41, owner: "small pets get inside my net circle but still don't
-- get caught"): the runner is drawn VIEW_DELAY (SnapshotLogic.DELAY 0.16 + the draw smoothing) plus
-- the owner's round trip late, and the server sees the owner a one-way trip late. In range counts
-- anywhere along the runner's last `rewind(ping)` seconds; the margin covers ping jitter.
CatchLogic.VIEW_DELAY = 0.2
CatchLogic.REWIND = 0.25 -- s: shortest span looked back over
CatchLogic.REWIND_MAX = 0.6 -- s: longest (a lag spike never stretches it further)
CatchLogic.REWIND_JITTER = 0.1
-- A jump never takes the owner out of range (rev 41): their height is where their root stands on
-- the ground below them, up to a jump high; flying higher still counts from the root.
CatchLogic.STAND = 3 -- studs from a standing character's feet to its root's centre
CatchLogic.JUMP_REACH = 8 -- studs the feet may be above that ground (a default jump is 7.2)

-- steering
CatchLogic.NEAR = 12 -- owner this close: full speed
CatchLogic.FAR = 32 -- owner farther than this: cruise (the old 24-stud ALERT step is now a ramp)
CatchLogic.CRUISE = 0.6 -- share of the top speed while the owner is far: it trots, never stops
CatchLogic.ACCEL = 40 -- studs/s² speeding up (x zone speed)
CatchLogic.DECEL = 28 -- studs/s² slowing down (x zone speed)
CatchLogic.START = 0.6 -- share of the top speed it bolts out of the block with
CatchLogic.DIRS = 16 -- compass directions it looks along
CatchLogic.SENSE = 18 -- studs it looks ahead for walls, props and blocks
CatchLogic.LOOK_MAX = 16 -- studs: the farthest it judges a line's gain over (its look: 0.8 s of its run)
CatchLogic.BODY = 1.6 -- studs it keeps from them
CatchLogic.CLIMB = 2 -- studs above the zone floor it may stand (a player steps about this high)
-- Decor a runner walks over as ground (spec rev 86), by the model's PropKind: low snow drifts (at most
-- 1.6 studs, under CLIMB), which a player walks over too. Its eyes do not see them; its floor does.
-- Re-frozen blocks still stand only on Ground and Path (CAT-03-AC4), never on a drift.
CatchLogic.RUNNER_GROUND = { Drift = true } :: { [string]: boolean }
-- Studio G4 D1 (2026-12-10): the attribute world/Biome puts on a zone's base layer under a landmark's
-- ground cut (the Radiant Scar's pit). It is Ground (a player wading in the molten pool stands on it), but
-- the crater's bank and slopes lie over it, so it is never a runner's floor: a ray down that meets it
-- first finds no floor (Systems/Catch), and the pit is a hole a runner goes round.
CatchLogic.UNDER_CUT = "UnderCut"
CatchLogic.DRAWN_MAX = 1.6 -- studs above its ground it is ever drawn (hop or flutter)
CatchLogic.SCAN_UP = 8 -- studs above CLIMB it reads the floor from (sees ledges up to that high)
CatchLogic.ROOM = 10 -- studs from the leash or zone edge where it starts to turn in
CatchLogic.LEAD = 0.3 -- s: it flees from where the owner will be
-- studs/s: an owner moving faster between two ticks was respawned or moved by the server, not running.
-- 1.5 x the full-Speed walk (rev 100: 64 studs/s; Sure-foot adds 12 % and the R21 budget 30 %). It was
-- a fixed 40, so since rev 100 every owner with Speed 25 or more read as teleporting and the runner
-- fled from where they stood instead of where they would be (2026-12-06, runners in zones 7-8).
CatchLogic.OWNER_RUN_MAX = 1.5
	* (EconomyData.boots.walkSpeed + EconomyData.boots.speedStep * EconomyData.boots.maxLevel)
CatchLogic.PASS = 6 -- studs: a line that passes the owner closer than this is avoided
CatchLogic.OTHERS = 20 -- studs: other players closer than this are avoided too
CatchLogic.HYST = 0.08 -- score margin before it leaves its current line
CatchLogic.MIN_FLEE = 0.35 -- flee weight while the owner is far (keeps drifting away)
-- Escape lines (2026-12-05, owner: "щось дикий пет як тікає то дуже круги намотує", a fleeing wild pet
-- winds circles). It held no line: its keep pulled towards wherever it was already heading, so the room
-- term (which looked 2 x look, about 32 studs, ahead in a 45-stud leash) and an owner cutting inside its
-- turn bent it a little more every tick, the same way, round and round the block with the owner in tow
-- (tools/sim/catch_sim.luau --loops). Now it runs a held line, judges room by how far that line runs
-- before the leash or zone edge (EDGE_KEEP inside it), and picks a new line only when the held one is
-- spent, blocked or runs at the owner; it then picks from every direction at once, and turning on the
-- same way as it has just turned (a fading memory of its turns) counts against a line.
CatchLogic.RUN_FULL = 1.5 -- x look: a line that runs this far is open room
CatchLogic.CORNER = 0.5 -- s at its speed (+ BODY): a held line with less run than this left is spent
CatchLogic.LINE_BLOCKED = 0.4 -- s a held line may stay blocked (it steers round) before it is dropped
CatchLogic.LINE_MIN = 0.6 -- s a new line is held at least (unless spent or blocked): a line, not a spin
CatchLogic.WEAVE = 0.6 -- x wander weight: how far (radians per radian of wander) it weaves about its line
CatchLogic.TURNING = math.rad(45) -- still this far off a new line, it is turning onto it (judged after)
CatchLogic.OWNER_AHEAD = 12 -- studs: where the owner will be stands ahead on its line this close: a new line at once
CatchLogic.HAIRPIN = math.rad(100) -- a sharper turn goes round the other way when a wall is on its side
CatchLogic.SLID = math.rad(10) -- a step turned more than this by what it slid along ends a hairpin's way
CatchLogic.WIND_FREE = math.rad(90) -- turning one way past this (the fading memory) counts against a line
CatchLogic.WIND_TAU = 8 -- s: the memory of its turns fades with this time constant
-- Score taken from a line that winds a further quarter turn past WIND_FREE or past what it has already
-- wound, whichever is more (2026-12-06): measured from WIND_FREE alone, every line cost the full UNWIND
-- once the memory passed half a turn, so it could no longer tell unwinding from winding on.
CatchLogic.UNWIND = 4
-- Once tired a flyer loses its aerial shortcuts. Prefer an S-bend over
-- orbiting a ridge, unless the clearance test forces the other side.
local TIRED_FLYER_MEMORY = 12
local TIRED_FLYER_TURN = math.rad(55)
-- Remember the last two changes of direction across a stun cycle.
local STUN_TURN_MEMORY = 15
local STUN_REVERSE = math.rad(130)
local STUN_PIVOT = math.rad(65)
local STUN_MAX_STEP = 1.5 -- half the four-stud lane less its half-stud margin
CatchLogic.EDGE_KEEP = 5 -- studs: it plans its lines this far inside the leash and zone edge, and a line
CatchLogic.EDGE_HUG = 0.6 -- whose reach ends closer than EDGE_KEEP loses up to this share of the room weight

-- escape styles (rev 73)
CatchLogic.VAULT_DRAWN_MAX = 9 -- studs: the highest a vault arc is ever drawn above its ground track
CatchLogic.VAULT_CLEAR = 1 -- studs the arc keeps over what it jumps
CatchLogic.VAULT_LAND_GAP = 1 -- studs past body clearance it lands beyond what it jumps
CatchLogic.VAULT_MIN_TIME = 0.5 -- s: the shortest arc (readable on a phone)
CatchLogic.VAULT_LOOK = 0.25 -- s between two looks for something to vault (a look costs a few rays)
-- score margin a blocked flee line needs over the best open one (rev 167: below it, so a Vaulter jumps a
-- hurdle on a line nearly as good as the best open one instead of running round it; was +0.1)
CatchLogic.VAULT_GAIN = -0.2
-- studs: the longest leap (rev 167). A Vaulter whose dash carries further than the first clear landing in
-- its shortest arc (VAULT_MIN_TIME) lands that far on, up to this, where the floor beyond is clear too
CatchLogic.VAULT_LEAP_MAX = 24
CatchLogic.VAULT_SPEED = 0.8 -- share of its top speed it jumps at, at least (without a vaultOver dash)
CatchLogic.ZIG_TELL_SPEED = 0.55 -- share of its target speed while it plants before a cut
CatchLogic.ZIG_MARK = 6 -- studs along a cut its tell points at (State TrickTo)
CatchLogic.BLINK_TELL_SPEED = 0.5 -- share of its target speed while it shimmers before a blink
-- Felt tricks (spec rev 167, owner 2026-12-10: "Зараз у диких петів ще заслабкі ухилення і закороткі
-- телепорти. Ці механіки навіть не відчуваваються у погоні", the wild pets' dodges are too weak and the
-- teleports too short, not even felt in the chase; "І інші механіки втечі петів теж посилити", strengthen
-- the other escape mechanics too). Rev 40 held every trick at or under the zone's walk; in Birch a runner's
-- own 15 studs/s already met the owner's 16, so a sprint or a cut could not gain a stud. Now a dash runs
-- its archetype's `...Over` studs/s faster than the zone's walk while it lasts, never more than TRICK_OVER;
-- between tricks the runner stays at or under the walk.
CatchLogic.TRICK_OVER = 8
-- studs (rev 167): a cut (the Zigzagger's, the Flyer's swoop) runs only where its dash ends with this much
-- room left inside the leash and the zone: a dash cut along the edge ran a slow owner's Zigzagger round its
-- block (CAT-03-AC9; was 0)
CatchLogic.CUT_ROOM = 6
-- studs: the shortest blink (rev 167, owner decision 2026-12-10: blinks are far, 18-24 studs, and
-- predictable, the spot marked in advance; was 3). A line with less room is tried BLINK_TURN either side;
-- with no blink that far anywhere it runs on and looks again after BLINK_RETRY s
CatchLogic.BLINK_MIN = 18
CatchLogic.BLINK_TURN = math.rad(35)
CatchLogic.BLINK_RETRY = 0.3
CatchLogic.DRY_TRIES = 6 -- maximum ground samples at a fresh turn after tiring
CatchLogic.DRY_BIAS = 2.5 -- favour footing only among otherwise viable lines
CatchLogic.SLICK = 0.5 -- on slick ice (R32) it accelerates and turns at this share of its rate

-- Flight (spec rev 173, R27 Flight; CAT-05; owner 2026-12-10: "Оце зроби", the last pet mechanics before
-- release): six Rare-and-up Flyers from Coral on (Config/Archetypes TWIST_BY_SPECIES "flight") take off over
-- a span a player cannot cross and land on walkable floor beyond it, where a player's side route is longer
-- but fair. The timings and limits are in Archetypes.TWISTS.flight; the geometry is here.
CatchLogic.FLY_AHEAD = 12 -- studs: a span starts this close on its flee line ...
CatchLogic.FLY_CONE = math.rad(25) -- ... or this far either side
CatchLogic.FLY_SPAN_MIN = 7.5 -- what players collide with is a span when it rises more than this (a jump: 7.2)
CatchLogic.FLY_SPAN_MAX = 12 -- ... and at most this over its floor (taller, a trunk or a wall: it goes round)
CatchLogic.FLY_GAP = 4 -- or this much line with no floor a player stands on ...
CatchLogic.FLY_DROP = 4 -- ... within this far below
-- Maximum spacing for gap samples. Include the exact start limit even off the grid.
CatchLogic.FLY_GAP_STEP = 3
CatchLogic.FLY_LAND_MIN = 10 -- studs from take-off to landing
CatchLogic.FLY_LAND_MAX = 28
CatchLogic.FLY_LAND_STEP = 4 -- landings are tried from the farthest in, this far apart ...
CatchLogic.FLY_LAND_TRIES = 3 -- ... at most this many a line past the checks that need no query
CatchLogic.FLY_ROUTE = { 6, 10, 14, 18 } -- studs off the flight line a player's side route goes round the span
CatchLogic.FLY_ROUTE_EXTRA = 8 -- studs the side route is longer than the straight line, at least (worth it)
CatchLogic.FLY_ROUTE_TIME = 2.0 -- s at the owner's walk (walkOf) the side route takes, at most (fair)
CatchLogic.FLY_HEAD = 4.5 -- studs: a player's head over its floor (each route leg is clear at knee and here)
CatchLogic.FLY_PEAK = 14 -- studs: the highest the arc rises over the take-off floor
CatchLogic.FLY_PEAK_MIN = 5 -- studs: the lowest peak (a flight reads as one)
CatchLogic.FLY_CLEAR = 2 -- studs the arc keeps over everything under it
-- studs more it keeps over the span it flies: more than an arc ray's chord ever sags under the arc (0.082 at
-- a 14-stud peak), so the rays that check the rest of the arc never graze the span's own edge (so the
-- tallest span it can fly is FLY_PEAK - FLY_CLEAR - FLY_MARGIN = 11.75 studs, under the plateau)
CatchLogic.FLY_MARGIN = 0.25
CatchLogic.FLY_OPEN = 4 -- studs over the peak the landing is open (nothing players collide with)
-- share of the flight it rises over (and comes down over): eased, then level. With air >= 1.1 s (a 10-stud
-- flight) and a 14-stud peak it climbs at most 4.8 studs a 0.1 s tick, so two poses are never a jump
-- (SnapshotLogic.CUT; CAT-05-AC2's lag test)
CatchLogic.FLY_RISE = 0.32
local FLY_RAMP = 0.05 -- accelerate, climb at constant speed, then ease into the glide
CatchLogic.FLY_SECRET = 10 -- studs from every secret spot, the landing and the whole arc
CatchLogic.FLY_HAZARD = 6 -- studs from a hazard box, the landing
CatchLogic.FLY_AIR_MIN = 0.9 -- air time max(FLY_AIR_MIN + FLY_AIR_PER x length, length / (walkOf + TRICK_OVER))
CatchLogic.FLY_AIR_PER = 0.02
CatchLogic.FLY_AIR_MAX = 1.6 -- s: else a nearer landing
CatchLogic.FLY_PING = 10 -- studs: never a landing this close to its last take-off ...
CatchLogic.FLY_PING_FOR = 12 -- ... within this many seconds (no ping-pong over one obstacle)
CatchLogic.FLY_QUERIES = 64 -- spatial queries a decision may use; at the cap it gives up and does not fly
CatchLogic.FLY_PER_TICK = 2 -- decisions a server tick (Systems/Catch; the rest wait a tick)
CatchLogic.FLY_PULL_LINES = 2 -- a ready flight looks over at most this many blocked lines a tick ...
-- Probe just above each height boundary. The pull and the final decision must agree on low ridges.
local SPAN_EPS = 0.0001
CatchLogic.FLY_PULL_UP = CatchLogic.FLY_SPAN_MIN + SPAN_EPS
-- Ground steering can see a flank before it lines up with the much narrower
-- take-off cone. These controls grant no extra flight decisions or distance.
local COVER_VIEW = math.cos(math.rad(75))
local COVER_ALIGNMENT = 0.8
local COVER_RUN_UP = 0.66 * CatchLogic.FLY_AHEAD
local COVER_MIN_PACE = 0.55
CatchLogic.FLY_CATCHES = 25 -- catches a profile needs before its pets fly (FTUE)
CatchLogic.FLY_ZONE_MIN = 3 -- Coral on (zones 3-8 and the Heartwood)

-- Score weights; an archetype's tuning may override any of them.
CatchLogic.WEIGHTS = { flee = 2.2, open = 0.9, room = 1.6, keep = 0.9, wander = 0.35 }

-- Archetype tuning lives in Config/Archetypes (`tuning`); keyed here for the steering step.
CatchLogic.TUNING = {} :: { [string]: { [string]: number } }
for _, a in Archetypes.list do
	CatchLogic.TUNING[a.id] = a.tuning
end

local function tuning(archetypeId: string): { [string]: number }
	return CatchLogic.TUNING[archetypeId] or CatchLogic.TUNING.runner
end

function CatchLogic.netRadius(net: number): number
	local n = EconomyData.net
	return n.radius + n.radiusStep * math.clamp(net, 0, n.maxLevel)
end

-- A Speed (Boots) level in zone gear steps (spec rev 100): Speed has `boots.perGear` levels per gear
-- step (1.6: Speed 0..48 against Net 0..30 and zone gear 0..21), so the zone's expected Speed level is
-- gear x perGear and Boots counts as level / perGear wherever it meets the gear.
function CatchLogic.bootsGear(boots: number): number
	return boots / (EconomyData.boots.perGear or 1)
end

-- The three late zones are reached several equipment levels ahead of
-- schedule. Only taper the extra exponent beyond a full zone of advantage.
-- Direct Net steps, radius and the matched chase curve are unchanged.
local leadTail: { [number]: number } = {}
for _, zone in EconomyData.zones do
	leadTail[zone.gear] = EconomyData.catch.extraLeadByZone[zone.id] or EconomyData.catch.extraLead
end

function CatchLogic.gearFactor(zoneGear: number, boots: number, net: number): number
	local c = EconomyData.catch
	local lead = (CatchLogic.bootsGear(boots) + net) / 2 - zoneGear
	if lead > c.fullLead then
		local extra = lead - c.fullLead
		local tail = leadTail[zoneGear] or c.extraLead
		lead = c.fullLead + extra / (1 + extra / tail)
	end
	return math.clamp(c.gearRatio ^ -lead, c.minFactor, c.maxFactor)
end

-- A zone's own chase (spec rev 116, owner 2026-12-06 for Polar and the Sanctuary: "Швидші пети в удвічі
-- більшому колі погоні", faster pets in a chase circle twice as big): EconomyData catch.zoneChase[zone
-- id] = { speed = its runners' speed x this on top of the rev 21 zone step, space = the leash and the
-- distances a runner steers and re-freezes by x this }. Zones without an entry: 1 and 1.
function CatchLogic.zoneChase(
	zoneIndex: number,
	archetype: string?,
	speciesTwist: string?
): { speed: number, space: number }
	local zone = EconomyData.zones[math.clamp(math.floor(zoneIndex), 1, #EconomyData.zones)]
	local all = EconomyData.catch.zoneChase
	local c = if zone and type(all) == "table" then all[zone.id] else nil
	local function ok(v: any): number
		return if type(v) == "number" and v == v and v >= 1 and v < 10 then v else 1
	end
	local speed = c and (if archetype == "runner" then c.runnerSpeed or c.speed else c.speed)
	if speciesTwist == "flight" or speciesTwist == "stun" then
		speed = c and c.flightStunSpeed
	end
	return { speed = ok(speed), space = ok(c and c.space) }
end

-- Runner speed multiplier of a zone (rev 21): 1 + step x (zone index - 1); the step follows what the
-- zone's expected Speed adds to the walk speed (see EconomyData catch.zoneSpeedStep; rev 100: the walk
-- rises 1.6 x 3 studs/s a zone). Rev 116: x the zone's chase speed (zoneChase).
function CatchLogic.zoneSpeed(zoneIndex: number, archetype: string?, speciesTwist: string?): number
	local step = 1 + (EconomyData.catch.zoneSpeedStep or 0) * math.max(0, zoneIndex - 1)
	return step * CatchLogic.zoneChase(zoneIndex, archetype, speciesTwist).speed
end

-- The zone's chase space (rev 116; World.space): 1 except where catch.zoneChase scales it.
function CatchLogic.chaseSpace(zoneIndex: number): number
	return CatchLogic.zoneChase(zoneIndex).space
end

-- A zone's speed ceiling (rev 40, Codex audit 2.4): the walk speed of an owner with the zone's
-- expected Speed (rev 100: Speed level = zone gear x perGear), 16 + 1 x 1.6 x gear. Nothing a runner
-- does is faster, tricks included: a sprint or a juke at most matches the owner's walk, so it stays
-- catchable. Also the walk of an owner `zoneGear` gear steps up (the catch sim's bot).
function CatchLogic.speedCap(zoneGear: number): number
	local b = EconomyData.boots
	return b.walkSpeed + b.speedStep * (b.perGear or 1) * math.max(0, zoneGear)
end

-- Seconds the rarity needs in range at net rate 1 (midpoint of its catch range in EconomyData).
function CatchLogic.rarityResist(rarityId: string): number
	for _, r in EconomyData.rarities do
		if r.id == rarityId then
			return (r.catch[1] + r.catch[2]) / 2
		end
	end
	return Rarities.get(rarityId).tier
end

function CatchLogic.archetypeResist(archetypeId: string): number
	local t = CatchLogic.TUNING[archetypeId]
	return if t then t.resist else 1
end

-- Seconds a pet needs in range at net rate 1. Rev 51, owner after Amber: "in the new zone I don't
-- feel catching got harder time-wise, only that the pets are faster", then "rebalance the net catch
-- time: double all of them, and add a per-zone multiplier". The rarity catch times are doubled in
-- EconomyData; without a zone it is rarity resist x archetype resist. In zone k (1..8) it is
--   (1 + net.rateStep x zone gear) x (rarity x archetype x (1 + catch.zoneTimeStep)^(k-1)
--                                     + catch.zoneRunUp x (k-1) + approachAdjustment[zone])
-- The first factor cancels the ring-rate gain of the zone's expected Net level (before, the Net
-- levels outgrew the runner's +8 % per zone and a gear-matched Common chase fell from 5.2 s in Birch
-- to 2.1 s in the Sanctuary). The zone multiplier alone left the whole chase flat (6.9 s in Birch,
-- 7.0 s in Pine): a bigger net and a faster owner reach the pet sooner each zone, so zoneRunUp adds
-- that lost run-up back to the ring. Rev 100: Speed 0..48 lets the zone's owner walk 16 + 1.6 x gear
-- (49.6 studs/s in the Sanctuary, was 25.5) while runners keep their speeds, so the run-up shrank
-- again and zoneRunUp went 0.6 -> 1.1 s a zone. A player above or below the zone's gear still fills
-- faster or slower (fillRate keeps their own Net). Gated by tools/sim/catch_sim.luau --check.
function CatchLogic.ringSeconds(rarityId: string, archetypeId: string, zoneIndex: number?): number
	local base = CatchLogic.rarityResist(rarityId) * CatchLogic.archetypeResist(archetypeId)
	if type(zoneIndex) ~= "number" or zoneIndex ~= zoneIndex then
		return base
	end
	local index = math.clamp(math.floor(zoneIndex), 1, #EconomyData.zones)
	local gear = math.min(EconomyData.zones[index].gear, EconomyData.net.maxLevel)
	local c = EconomyData.catch
	-- Matched seconds. Amber's first speed upgrades shorten the approach. Polar
	-- adds slippery ground, with a smaller correction one stop before it.
	local adjust = c.approachAdjustment[EconomyData.zones[index].id] or 0
	local zone = base * (1 + (c.zoneTimeStep or 0)) ^ (index - 1) + (c.zoneRunUp or 0) * (index - 1) + adjust
	return (1 + EconomyData.net.rateStep * gear) * zone
end

-- Ring fill per second while in range: net rate / CatchLogic.ringSeconds (rarity, archetype, zone).
function CatchLogic.fillRate(
	rarityId: string,
	archetypeId: string,
	zoneGear: number,
	boots: number,
	net: number,
	zoneIndex: number?,
	rateMultiplier: number?
): number
	local netRate = (1 + EconomyData.net.rateStep * math.clamp(net, 0, EconomyData.net.maxLevel))
		/ CatchLogic.gearFactor(zoneGear, boots, net)
	local rate = netRate / CatchLogic.ringSeconds(rarityId, archetypeId, zoneIndex) * (rateMultiplier or 1)
	-- After all boosts, taper only exceptionally short holds. Both the value
	-- and slope match at the knee. Each upgrade still saves contact time.
	local knee = EconomyData.catch.softContactSeconds
	if rate > 1 / knee then
		return (2 - 1 / (rate * knee)) / knee
	end
	return rate
end

-- Horizontal distance within the radius and height difference within HEIGHT_TOL.
function CatchLogic.inRange(pet: Vector3, owner: Vector3, radius: number): boolean
	local d = Vector2.new(pet.X - owner.X, pet.Z - owner.Z).Magnitude
	return d <= radius and math.abs(pet.Y - owner.Y) <= CatchLogic.HEIGHT_TOL
end

-- Recent ground positions of a runner (server clock), newest last; kept about 1 s. `cut`: the runner
-- got there by a jump (a blink, rev 73), so it was never anywhere between the two entries.
export type Trail = { { t: number, pos: Vector3, cut: boolean? } }

function CatchLogic.record(trail: Trail, t: number, pos: Vector3, cut: boolean?)
	table.insert(trail, { t = t, pos = pos, cut = if cut then true else nil })
	while #trail > 2 and trail[2].t < t - 1 do
		table.remove(trail, 1)
	end
end

-- Where the runner was at time `t` (interpolated; clamped to the oldest and newest entries). Across a
-- cut it stays where it was until the jump, as the owner's screen shows it (SnapshotLogic.CUT).
function CatchLogic.posAt(trail: Trail, t: number): Vector3?
	local n = #trail
	if n == 0 then
		return nil
	end
	if t <= trail[1].t then
		return trail[1].pos
	end
	for i = 2, n do
		local b = trail[i]
		if t <= b.t then
			local a = trail[i - 1]
			if b.cut then
				return if t >= b.t then b.pos else a.pos
			end
			local span = b.t - a.t
			return a.pos:Lerp(b.pos, if span > 1e-6 then (t - a.t) / span else 1)
		end
	end
	return trail[n].pos
end

-- How far back the owner's screen can show the runner, from their round-trip ping in seconds
-- (Player:GetNetworkPing); an unusable ping counts as none.
function CatchLogic.rewind(ping: number?): number
	local p = if type(ping) == "number" and ping == ping and ping >= 0 then ping else 0
	local span = CatchLogic.VIEW_DELAY + p + CatchLogic.REWIND_JITTER
	return math.clamp(span, CatchLogic.REWIND, CatchLogic.REWIND_MAX)
end

-- CAT-03-AC8 (Studio 2026-12-05: under 25 +- 150 ms jitter each way the drawn pet was in the net 1.1 s
-- before it counted). The look-back covers the owner's screen lag plus the trip their own position
-- takes to the server. Under jitter the ordered replication stream holds every packet behind a late
-- one, so poses reach the client later than half the ping says and the snapshot buffer (which follows
-- their arrival) drew the pet further back than rewind() covers (offline model: tests/LagModel.luau).
-- The owner's own runner is therefore drawn at most drawLagMax(ping, trip) behind the server clock
-- (Workspace:GetServerTimeNow): the look-back less their position's trip to the server, the draw
-- smoothing and UP_MARGIN. Client rendering only: the server's range rule and its bounds are unchanged,
-- so nothing here can widen what an exploiter gets.
-- QA 2026-12-05 eve (Studio, main f4605cd): with that cap the late flags left came while the owner
-- bunny-hopped (0.5 s on a clean link, 0.67 s under jitter) and at the start of a chase (0.53 s; 1.13 s
-- under jitter while hopping), and a pose took about the whole ping to arrive (0.13 s against a ping/2
-- of 0.065 s). The offline model (tests/LagModel.luau `start`, `hop`) misses there when the server's
-- view of an owner in the air is about 0.1 s staler than on the ground, and with half the ping as the
-- owner's trip under jitter. So the owner's trip is the larger of half the ping and the pose trip this
-- client measures (`trip`, SnapshotLogic.tripStep; at most the whole ping), and UP_MARGIN (their
-- character's send interval, the server's smoothing of it in the air and on the ground, its jitter) is
-- 0.2 s. The cost is drawing past the newest pose more often (SnapshotLogic.MAX_EXTRAPOLATE at most):
-- in the model (catch_sim --lag) the drawn pet strays at most 0.65 studs off the runner's path on a clean
-- link or 4G, 2.5 studs under 25 + 150 ms jitter and 2.7 at a jittery 350 ms. Never under DRAW_LAG_MIN,
-- nor so low that it would draw more than DRAW_AHEAD_MAX past the newest pose a steady stream can
-- have delivered (the pose trip + one tick).
CatchLogic.DRAW_SMOOTH_LAG = 0.04 -- s: CatchController's DRAW_SMOOTH (25/s) trails a steady runner by 1/25 s
CatchLogic.UP_MARGIN = 0.2
CatchLogic.DRAW_LAG_MIN = 0.05
CatchLogic.DRAW_AHEAD_MAX = 0.25 -- s: SnapshotLogic.MAX_EXTRAPOLATE (no require between pure modules)
function CatchLogic.drawLagMax(ping: number?, trip: number?): number
	local p = if type(ping) == "number" and ping == ping and ping >= 0 then ping else 0
	local measured = if type(trip) == "number" and trip == trip and trip >= 0 and trip < math.huge then trip else nil
	-- the owner's position to the server: half the ping, or the trip poses take here (at most the ping)
	local up = if measured then math.max(p / 2, math.min(measured, p)) else p / 2
	local fit = CatchLogic.rewind(p) - up - CatchLogic.DRAW_SMOOTH_LAG - CatchLogic.UP_MARGIN
	-- the poses' own trip: never ask for more than DRAW_AHEAD_MAX past what can have arrived
	local down = math.max(p / 2, measured or 0)
	local low = math.max(CatchLogic.DRAW_LAG_MIN, down + CatchLogic.TICK - CatchLogic.DRAW_AHEAD_MAX)
	return math.max(fit, low)
end

-- The owner's position for the range check: a root up in a jump counts from where it stands on
-- `groundY` (the surface below it, nil when none within reach).
function CatchLogic.standing(owner: Vector3, groundY: number?): Vector3
	if groundY == nil or owner.Y - groundY > CatchLogic.STAND + CatchLogic.JUMP_REACH then
		return owner
	end
	return Vector3.new(owner.X, math.min(owner.Y, groundY + CatchLogic.STAND), owner.Z)
end

-- In range now, or anywhere the owner's screen may still show the runner (the last `rewind`
-- seconds, default REWIND): a faster runner would otherwise be out of range while it is drawn
-- inside the net. The server still decides, from its own positions.
function CatchLogic.nearOwner(
	pos: Vector3,
	trail: Trail,
	now: number,
	owner: Vector3,
	radius: number,
	rewind: number?
): boolean
	if CatchLogic.inRange(pos, owner, radius) then
		return true
	end
	local from = now - math.clamp(rewind or CatchLogic.REWIND, 0, CatchLogic.REWIND_MAX)
	local seen = CatchLogic.posAt(trail, from)
	if seen ~= nil and CatchLogic.inRange(seen, owner, radius) then
		return true
	end
	for i = #trail, 1, -1 do
		local e = trail[i]
		if e.t < from then
			break
		end
		if e.t <= now and CatchLogic.inRange(e.pos, owner, radius) then
			return true
		end
	end
	return false
end

-- Re-freeze clocks (seconds in a row): out of net range, given up (out of range and farther than
-- CHASE_DIST), and farther than REFREEZE_DIST.
export type Clocks = { outFor: number, giveUpFor: number, farFor: number }

-- The re-freeze distances in a zone whose chase space is `space` (rev 116; nil or 1: REFREEZE_DIST and
-- CHASE_DIST): both x the space, so an owner who stands at the block keeps the pet about as long as in
-- zones 1-6 (20-22 s in Polar and the Sanctuary, 16-21 s in zones 1-6; with the 60 studs unscaled a
-- pet in the 108-stud leash re-froze 5 s after the crack) and the give-up clock waits while a chasing
-- owner is within 60 studs of it (2026-12-06, catch_sim --loops: re-frozen chases and their length).
local function scaled(base: number, space: number?): number
	local s = if type(space) == "number" and space == space and space >= 1 and space < 10 then space else 1
	return base * s
end
function CatchLogic.refreezeDist(space: number?): number
	return scaled(CatchLogic.REFREEZE_DIST, space)
end
function CatchLogic.chaseDist(space: number?): number
	return scaled(CatchLogic.CHASE_DIST, space)
end

-- Advances the clocks by `dt` and returns why the pet re-freezes now ("far" | "timeout"), or nil.
-- `valid`: the owner's movement check passed (a failed check freezes the range clocks, R21);
-- `near`: in net range; `vanished`: a Phantom out of sight: the range clocks pause, neither
-- counting nor resetting (rev 40, Codex audit 2.5: a vanish mid-chase used to restart the 20 s and
-- 60 s clocks), so only real net contact resets them; `dist`: horizontal distance owner to pet.
-- `space`: the zone's chase space (rev 116; nil: 1), see refreezeDist and chaseDist.
function CatchLogic.refreezeStep(
	c: Clocks,
	valid: boolean,
	near: boolean,
	vanished: boolean,
	dist: number,
	dt: number,
	space: number?
): string?
	if valid and not vanished then
		c.outFor = if near then 0 else c.outFor + dt
		c.giveUpFor = if near or dist <= CatchLogic.chaseDist(space) then 0 else c.giveUpFor + dt
	end
	c.farFor = if dist > CatchLogic.refreezeDist(space) then c.farFor + dt else 0
	if c.farFor >= CatchLogic.FAR_GRACE then
		return "far"
	elseif c.giveUpFor >= CatchLogic.REFREEZE_OUT or c.outFor >= CatchLogic.REFREEZE_MAX_OUT then
		return "timeout"
	end
	return nil
end

-- One ring step. `outFor`: seconds the owner has been out of range before this step. `drain` and
-- `grace` (stats "ringDrain" / "ringGrace", the Steady skill) default to DRAIN and DRAIN_DELAY.
function CatchLogic.stepRing(
	ring: number,
	inRange: boolean,
	outFor: number,
	dt: number,
	rate: number,
	paused: boolean,
	drain: number?,
	grace: number?
): number
	if paused then
		return ring
	end
	if inRange then
		return math.min(1, ring + rate * dt)
	end
	local delay = grace or CatchLogic.DRAIN_DELAY
	if outFor + dt > delay then
		local drainTime = math.min(dt, outFor + dt - delay)
		return math.max(0, ring - (drain or CatchLogic.DRAIN) * drainTime)
	end
	return ring
end

-- How far it can go from `origin` along the horizontal unit `dir` within `range` studs, and the
-- horizontal normal of what stops it (nil when nothing does). The server casts rays; tests and
-- the offline sim intersect their own shapes.
export type Probe = (origin: Vector3, dir: Vector3, range: number, sweep: boolean?) -> (number, Vector3?)

-- The walkable ground under (x, z): the height of the highest floor surface at or below `fromY`
-- (zone ground and path only, never props or blocks), or nil when there is none.
export type Floor = (x: number, z: number, fromY: number) -> number?

-- A hurdle a Vaulter might jump (rev 73): what stands `front` studs ahead of `from` (on its ground)
-- along the horizontal unit `dir`. Returns `land`, the studs along `dir` to the first clear spot
-- beyond it (a body's room free of anything players collide with), `back`, its far side, and `top`,
-- its highest point above from.Y; nil when it is higher than `maxTop`, anything higher stands on the
-- line, its far side or a clear spot lies past `span`. The server raycasts (Systems/Catch); tests and
-- the offline sim intersect their own shapes.
export type Hurdle = (
	from: Vector3,
	dir: Vector3,
	front: number,
	span: number,
	maxTop: number,
	minLand: number? -- rev 167: the landing is searched from here on (at least past the hurdle and a body)
) -> (number?, number?, number?)

-- What a runner steers by this tick.
export type World = {
	owner: Vector3,
	others: { Vector3 }?, -- other players' positions
	home: Vector3, -- the block it came from (leash centre)
	boundsCentre: Vector3,
	boundsHalf: Vector2,
	speedMult: number?, -- zone speed (CatchLogic.zoneSpeed)
	-- the zone's walk (CatchLogic.speedCap): the runner's speed ceiling between tricks, and what a trick's
	-- dash runs over (rev 167: by at most TRICK_OVER); nil: no ceiling, dashes over its own top speed
	maxSpeed: number?,
	-- the owner's own walk speed (Systems/Movement.walkSpeed: their Speed level); rev 167: a dash runs over
	-- it, held to [its top speed, maxSpeed] (CatchLogic.walkOf); nil: over maxSpeed
	ownerWalk: number?,
	probe: Probe?, -- nil: open ground everywhere
	floor: Floor?, -- nil: flat ground, the runner keeps its height
	floorY: number?, -- the zone floor's height (default home.Y); it stands at most CLIMB above it
	trickRate: number?, -- R27: the zone's trick rate (trick intervals / rate); default 1
	speciesTwist: string?, -- original species movement, independent of action eligibility or kill switches
	twist: string?, -- R27: the species' twist ("dig" | "slide"), Config/Archetypes
	slick: ((x: number, z: number) -> boolean)?, -- R32: whether (x, z) is on a slick sheet
	hurdle: Hurdle?, -- rev 73: nil, no vaults
	-- rev 116: the zone's chase space (CatchLogic.chaseSpace): the leash (at most the zone's half
	-- width, CatchLogic.leash) and the distances it steers by are x this; nil: 1
	space: number?,
	-- Flight (rev 173, twist "flight"; all optional: without `ray` and `room` it never flies)
	reach: number?, -- the owner's net radius (Wide net included); nil: CatchLogic.netRadius(0)
	-- the first hit (studs from `from`) of anything players collide with on the segment, nil when clear
	ray: ((from: Vector3, to: Vector3) -> (number?, unknown?))?, -- distance and stable obstacle identity
	-- whether the box (centre, size, axis-aligned) is free of anything players collide with but walkable floor
	room: ((centre: Vector3, size: Vector3) -> boolean)?,
	-- Length of proven support from a towards b in a single downward query. Nil means a gap.
	floorSpan: ((a: Vector3, b: Vector3, fromY: number) -> number?)?,
	ground: Floor?, -- walkable floor only (no drifts): where a flight lands; nil: `floor`
	hazards: { HazardBox }?, -- hazard boxes (HazardPool, §4 Hazards)
	noLand: { HazardBox }?, -- boxes it never lands in (the drifts it walks over: never a drift landing)
	secrets: { Vector3 }?, -- the area's secret spots (the server's secret catalogue)
	decide: (() -> boolean)?, -- the server's decision budget (FLY_PER_TICK a tick); nil: always
}

-- A box (HazardLogic.Area's shape): turned about the vertical only.
export type HazardBox = { cframe: CFrame, size: Vector3 }

-- What the last flight decision did (tests, the sim and the engine spec read Runner.flyLog).
export type FlyLog = {
	emptyLines: number, -- approaches where the scan ended before reaching any span
	queries: number, -- spatial queries it used (at most FLY_QUERIES)
	capped: boolean, -- it reached the cap and gave up
	why: string, -- "flight" or the last reason it found no flight
	lines: { string }, -- why each line it looked along (flee, +FLY_CONE, -FLY_CONE) gave no flight, or "flight"
	tried: { string }, -- every landing refused: "<line>:<studs>:<why>"
	span: { kind: string, front: number, back: number, top: number }?, -- the span it would fly over
}

-- A committed trick (rev 73). Stages: vault "air"; zig "tell" | "cut"; blink "tell" | "hide";
-- dig "under"; slide "slide" | "rise".
export type Act = {
	kind: string, -- "vault" | "zig" | "blink" | "dig" | "slide"
	stage: string,
	left: number, -- s left in this stage
	dur: number, -- this stage's length
	dir: Vector3, -- the line it jumps, cuts, blinks, digs or slides along (horizontal unit)
	from: Vector3?, -- vault and dig: where it left the ground
	mid: Vector3?, -- dig (rev 167): where it turns underground (its path is from -> mid -> to)
	to: Vector3?, -- vault, dig, blink: where it lands, pops up or reappears (on its ground)
	height: number, -- vault: the arc's peak above its ground track
	cuts: number, -- zig: cuts left, this one included
	side: number, -- zig: side of this cut (+1 | -1)
	axis: Vector3?, -- zig: the line its cuts alternate about (2026-12-05: fixed for the whole zigzag)
	-- fly (rev 173): stages "tell" (carried from `start` to its take-off `from`), "air" (carried along the
	-- arc to `to`, `height` its peak over the ground track), "land" (it runs on at landMult)
	start: Vector3?, -- fly: where the tell began
	air: number?, -- fly: seconds in the air
	glideDelay: number?, -- fraction of the flight borrowed from the flat glide for the climb
	top: number?, -- fly: the arc's peak (world Y), State TrickTop
	route: number?, -- fly: studs of a player's side route to the landing
	straight: number?, -- fly: studs of the straight line from the owner to the landing
	crossing: unknown?, -- server-only identity of the obstacle this flight crosses
	span: { kind: string, front: number, back: number, top: number }?, -- fly: what it flies over
}

export type Runner = {
	pos: Vector3, -- on the ground (the caller sets Y; lift and hop are drawn above it)
	supported: Vector3, -- the last spot it stood on with walkable floor found under it (Codex audit
	-- 2026-12-04 #4, #7: recovery and the re-freeze fall back here); `pos` while there is no floor data
	heading: Vector3, -- unit, horizontal
	speed: number, -- studs/s now
	age: number,
	phase: number, -- archetype timer
	vanished: boolean, -- out of sight (blink, dig): ring and re-freeze clocks pause
	blinked: boolean, -- jumped this tick (blink): the trail cuts here
	hop: number, -- studs drawn above its ground (+ the archetype's lift) this tick: hop, flutter or arc
	wander: number, -- radians, drifts slowly
	trick: number, -- seconds left of a burst
	rest: number, -- seconds left of the breather after a burst (rev 167: burstRest, burstRestFor)
	cooldown: number, -- seconds before the archetype's next trick (burst, vault, zigzag, blink)
	twistCd: number, -- seconds before the next twist (dig, slide)
	vaultLook: number, -- seconds before the next look for something to vault
	act: Act?, -- the trick under way (rev 73)
	started: string?, -- the trick that started this tick ("burst" or an act kind), for tests and the sim
	onSlick: boolean, -- stood on slick ice this tick (R32)
	ownerLast: Vector3?, -- owner position last tick (its velocity)
	line: Vector3?, -- the line it runs (2026-12-05): held until spent, blocked or run at the owner
	lineAge: number, -- seconds it has held that line
	footingRetry: number?, -- next age when an unbroken sheet may trigger another turn
	lineWhy: string?, -- why it picked a new line this tick ("new", "spent", "blocked", "owner", "bent")
	lineBlocked: number, -- seconds the held line has been blocked in a row
	wind: number, -- radians it has turned, signed, fading (WIND_TAU): turning on the same way costs
	windRef: Vector3?, -- its heading when `wind` was last updated
	trackPos: Vector3?, -- last resolved step, independent of facing while sliding or telling
	travel: Vector3?,
	rightArc: number,
	leftArc: number,
	trackOwner: Vector3?, -- previous owner sample paired with that step
	bearing: Vector3?,
	orbitRight: number,
	orbitLeft: number,
	homeBearing: Vector3?,
	homeRight: number,
	homeLeft: number,
	hairpin: number, -- +1 | -1: the way round it turns a hairpin onto its line; 0: no hairpin under way
	hairpinTo: Vector3?, -- the line that hairpin turns onto
	clear: { number }, -- free studs per compass direction at the last cast
	clearX: { number }, -- where each was cast from (X, Z)
	clearZ: { number },
	scan: number, -- which half of the compass is cast next
	sense: number, -- studs it looks along each direction (SENSE x the chase space, rev 116)
	-- flight (rev 173)
	firstCrossing: unknown?, -- no third crossing of the same obstacle in this chase
	secondCrossing: unknown?,
	flights: number, -- flights taken this chase (at most TWISTS.flight.cap)
	flyLook: number, -- seconds before its next flight decision (TWISTS.flight.retry after one found none)
	flyHold: number?, -- age limit for waiting on the approach to the first crossing
	flyFrom: Vector3?, -- its last take-off spot ...
	flyAt: number?, -- ... and its age then (no landing within FLY_PING of it for FLY_PING_FOR s)
	flyLog: FlyLog?, -- the last decision
	pull: { [number]: number }, -- compass lines a ready flight counts as open this tick, and how far
	pullRays: number, -- head-height rays the pull cast this tick
}

-- With a fixed iteration order the same ten flyers could claim every slot on
-- a five-tick retry cycle. Reserve the next tick for the oldest waiting worlds.
-- Only live requests count. A skipped turn expires and cannot block later ticks.
function CatchLogic.newFlightBudget()
	local waiting: { World } = {}
	local pending: { [World]: boolean } = {}
	local seen: { [World]: boolean } = {}
	local reserved: { [World]: boolean } = {}
	local slots = CatchLogic.FLY_PER_TICK

	local function beginTick()
		slots = CatchLogic.FLY_PER_TICK
		table.clear(reserved)
		local kept = 0
		for _, world in waiting do
			if not seen[world] then
				pending[world] = nil
			elseif slots > 0 then
				pending[world] = nil
				reserved[world] = true
				slots -= 1
			else
				kept += 1
				waiting[kept] = world
			end
		end
		for i = #waiting, kept + 1, -1 do
			waiting[i] = nil
		end
		table.clear(seen)
	end

	local function request(world: World): boolean
		if seen[world] then
			return false
		end
		seen[world] = true
		if reserved[world] then
			return true
		elseif slots > 0 then
			slots -= 1
			return true
		end
		if not pending[world] then
			pending[world] = true
			table.insert(waiting, world)
		end
		return false
	end

	return { beginTick = beginTick, request = request }
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-6 then f.Unit else Vector3.new(0, 0, 1)
end

local function hdist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- compass directions (from +Z towards +X), as X and Z components: the scoring runs on numbers
local DIRS = CatchLogic.DIRS
local STEP_ANGLE = 2 * math.pi / DIRS
local DX: { number }, DZ: { number } = {}, {}
CatchLogic.COMPASS = {} :: { Vector3 }
for k = 1, DIRS do
	local a = (k - 1) * STEP_ANGLE
	DX[k], DZ[k] = math.sin(a), math.cos(a)
	CatchLogic.COMPASS[k] = Vector3.new(DX[k], 0, DZ[k])
end

local function wrap(k: number): number
	return (k - 1) % DIRS + 1
end

-- Rotates the horizontal unit `v` by `a` radians about +Y (from +Z towards +X).
local function rotate(v: Vector3, a: number): Vector3
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c + v.Z * s, 0, v.Z * c - v.X * s)
end

-- Signed angle from `a` to `b` (horizontal units), in the same sense as `rotate`.
local function angleTo(a: Vector3, b: Vector3): number
	return math.atan2(a.Z * b.X - a.X * b.Z, a.X * b.X + a.Z * b.Z)
end

-- The chase space of a world (rev 116): World.space when usable, else 1.
local function spaceOf(w: World): number
	local s = w.space
	return if type(s) == "number" and s == s and s >= 1 and s < 10 then s else 1
end

-- The leash radius round the block (rev 116): LEASH x the chase space, but never wider than the zone's
-- runner rectangle is half wide or long, so a block on the zone's middle line keeps its whole circle
-- (Polar and the Sanctuary: 228 x 428 studs inside ZONE_MARGIN, so 45 x 2.4 = 108 fits under 114; a
-- block nearer a side has its circle cut by the zone edge, CatchLogic.bounds). Never under LEASH.
function CatchLogic.leash(w: World): number
	local space = spaceOf(w)
	if space == 1 then
		return CatchLogic.LEASH
	end
	local half = w.boundsHalf
	return math.min(CatchLogic.LEASH * space, math.max(CatchLogic.LEASH, math.min(half.X, half.Y)))
end

-- The leash and zone as numbers: home X/Z, bounds centre X/Z, bounds half X/Z, the leash radius and
-- the edge keep (rev 116: both x the chase space).
type Area = { number }

local function area(w: World): Area
	return {
		w.home.X,
		w.home.Z,
		w.boundsCentre.X,
		w.boundsCentre.Z,
		w.boundsHalf.X,
		w.boundsHalf.Y,
		CatchLogic.leash(w),
		CatchLogic.EDGE_KEEP * spaceOf(w),
	}
end

local function roomXZ(x: number, z: number, a: Area): number
	local hx, hz = x - a[1], z - a[2]
	local leash = a[7] - math.sqrt(hx * hx + hz * hz)
	local zx = a[5] - math.abs(x - a[3])
	local zz = a[6] - math.abs(z - a[4])
	return math.min(leash, zx, zz)
end

-- Studs from `x` to the nearest edge of where the runner may be (leash circle and zone
-- rectangle); negative outside.
function CatchLogic.room(x: Vector3, w: World): number
	return roomXZ(x.X, x.Z, area(w))
end

-- Studs from (x, z) along the horizontal unit (dx, dz) until it leaves, for the last time, the room it
-- plans its lines in: the leash circle and the zone rectangle, EDGE_KEEP inside their edges (it turns
-- before the invisible edge, not along it). From inside the margin band, a line back in runs until it
-- leaves the room again on the far side; a line on out runs 0.
local function runXZ(x: number, z: number, dx: number, dz: number, a: Area): number
	local keep = a[8]
	local rad = a[7] - keep
	local hx, hz = x - a[1], z - a[2]
	local b = hx * dx + hz * dz
	local disc = b * b - (hx * hx + hz * hz - rad * rad)
	if disc <= 0 then
		return 0
	end
	local t = -b + math.sqrt(disc)
	local halfX, halfZ = a[5] - keep, a[6] - keep
	if dx > 1e-9 then
		t = math.min(t, (a[3] + halfX - x) / dx)
	elseif dx < -1e-9 then
		t = math.min(t, (a[3] - halfX - x) / dx)
	end
	if dz > 1e-9 then
		t = math.min(t, (a[4] + halfZ - z) / dz)
	elseif dz < -1e-9 then
		t = math.min(t, (a[4] - halfZ - z) / dz)
	end
	return math.max(t, 0)
end

-- Studs `x` can run along the horizontal unit `dir` in the room it plans its lines in (runXZ).
function CatchLogic.run(x: Vector3, dir: Vector3, w: World): number
	return runXZ(x.X, x.Z, dir.X, dir.Z, area(w))
end

function CatchLogic.newRunner(pos: Vector3, heading: Vector3): Runner
	return {
		pos = pos,
		supported = pos,
		heading = flat(heading),
		speed = 0,
		age = 0,
		phase = 0,
		vanished = false,
		blinked = false,
		hop = 0,
		wander = 0,
		trick = 0,
		rest = 0,
		cooldown = 0,
		twistCd = 0,
		vaultLook = 0,
		act = nil,
		started = nil,
		onSlick = false,
		ownerLast = nil,
		line = nil,
		lineAge = 0,
		lineWhy = nil,
		lineBlocked = 0,
		wind = 0,
		windRef = nil,
		rightArc = 0,
		leftArc = 0,
		orbitRight = 0,
		orbitLeft = 0,
		homeRight = 0,
		homeLeft = 0,
		hairpin = 0,
		hairpinTo = nil,
		clear = {},
		clearX = {},
		clearZ = {},
		scan = 0,
		sense = CatchLogic.SENSE,
		flights = 0,
		flyLook = 0,
		flyFrom = nil,
		flyAt = nil,
		flyLog = nil,
		pull = {},
		pullRays = 0,
	}
end

-- 0 while the owner is FAR or farther, 1 within NEAR, smooth in between (rev 116: both x `space`, the
-- zone's chase space).
function CatchLogic.urgency(ownerDist: number, space: number?): number
	local d = ownerDist / (space or 1)
	local x = math.clamp((CatchLogic.FAR - d) / (CatchLogic.FAR - CatchLogic.NEAR), 0, 1)
	return x * x * (3 - 2 * x)
end

-- Target speed before tricks: archetype top speed x zone x alarm (CRUISE .. 1 as the owner comes
-- from FAR to NEAR, x the chase space) x tiring (TIRE_SLOW after TIRE_AFTER seconds).
function CatchLogic.speed(
	archetypeId: string,
	age: number,
	ownerDist: number,
	zoneMult: number?,
	space: number?
): number
	local s = tuning(archetypeId).speed * (zoneMult or 1)
	s *= CatchLogic.CRUISE + (1 - CatchLogic.CRUISE) * CatchLogic.urgency(ownerDist, space)
	if age >= CatchLogic.TIRE_AFTER then
		s *= CatchLogic.TIRE_SLOW
	end
	return s
end

-- The walk a trick's dash is measured against (rev 167): the zone's walk (World.maxSpeed, which
-- Systems/Catch sets to speedCap; no ceiling, as in tests: its top speed) for an owner geared for the zone,
-- and for each Speed level their own walk (World.ownerWalk) is below it a 1/DASH_BEHIND share of the way
-- down to the archetype's top speed in the zone: an owner DASH_BEHIND levels behind (about as fast as the
-- pet) meets dashes TRICK_OVER over the pet's own run. In the zones past Birch a geared owner runs far
-- faster than the pets, so only a dash over their walk is felt; measured against the zone's walk for every
-- owner, a 3-levels-behind owner's Amber pets ran round their block (CAT-03-AC9). Without ownerWalk: the
-- zone's walk.
CatchLogic.DASH_BEHIND = 3 -- Speed levels
function CatchLogic.walkOf(w: World, archetypeId: string): number
	local top = tuning(archetypeId).speed * (w.speedMult or 1)
	local walk = w.maxSpeed or top
	local own = w.ownerWalk
	if own == nil then
		return walk
	end
	local step = CatchLogic.speedCap(1) - CatchLogic.speedCap(0) -- one Speed level, studs/s
	local behind = math.clamp((walk - own) / (CatchLogic.DASH_BEHIND * step), 0, 1)
	return walk - (walk - math.min(top, walk)) * behind
end

-- A dash's speed (rev 167): `over` studs/s over the walk, at most TRICK_OVER; a tired runner (TIRE_AFTER)
-- dashes at TIRE_SLOW of it, as it runs.
function CatchLogic.dashSpeed(walk: number, over: number?, age: number): number
	local s = walk + math.clamp(over or 0, 0, CatchLogic.TRICK_OVER)
	if age >= CatchLogic.TIRE_AFTER then
		s *= CatchLogic.TIRE_SLOW
	end
	return s
end

CatchLogic.ZONE_MARGIN = 6 -- studs a runner keeps from the zone's edge

-- The rectangle a runner stays in (centre, half extents X/Z). A block inside its zone keeps the
-- runner in that zone. A block elsewhere (a QA block at the player's base, spec §8) uses the leash
-- square around the block: the zone's rectangle would pull the runner across the map at once.
function CatchLogic.bounds(at: Vector3, zoneCentre: Vector3, zoneSize: Vector2): (Vector3, Vector2)
	local half = Vector2.new(zoneSize.X / 2, zoneSize.Y / 2)
	local inside = math.abs(at.X - zoneCentre.X) <= half.X and math.abs(at.Z - zoneCentre.Z) <= half.Y
	if inside then
		return zoneCentre, Vector2.new(half.X - CatchLogic.ZONE_MARGIN, half.Y - CatchLogic.ZONE_MARGIN)
	end
	return at, Vector2.new(CatchLogic.LEASH, CatchLogic.LEASH)
end

-- Free studs along compass direction k now: the last cast, less what the runner has moved along it.
-- (px, pz: where the runner is now)
local function clearance(r: Runner, k: number, px: number, pz: number): number
	local c = r.clear[k]
	if c == nil then
		return r.sense
	end
	local moved = (px - r.clearX[k]) * DX[k] + (pz - r.clearZ[k]) * DZ[k]
	return math.clamp(c - moved, 0, r.sense)
end

-- Conservative clearance along any horizontal unit (dx, dz): the smaller of its compass neighbours.
local function clearanceAlong(r: Runner, dx: number, dz: number, px: number, pz: number): number
	local k = math.floor(math.atan2(dx, dz) / STEP_ANGLE) % DIRS + 1
	return math.min(clearance(r, k, px, pz), clearance(r, wrap(k + 1), px, pz))
end

-- A hairpin swings two turn radii to one side. Use the cached compass for
-- both route scoring and steering. Zero leaves the short turn available.
local function forcedSide(r: Runner, turnRate: number, unwind: boolean): number
	local swing = 2 * math.max(r.speed, 4) / turnRate + CatchLogic.BODY
	local a, b = rotate(r.heading, math.pi / 2), rotate(r.heading, -math.pi / 2)
	local right = clearanceAlong(r, a.X, a.Z, r.pos.X, r.pos.Z)
	local left = clearanceAlong(r, b.X, b.Z, r.pos.X, r.pos.Z)
	if math.min(right, left) < swing then
		return math.sign(right - left)
	end
	return if unwind and math.abs(r.wind) > TIRED_FLYER_TURN then -math.sign(r.wind) else 0
end

-- Casts half the compass (all of it on the first tick) and remembers where from.
local function sense(r: Runner, probe: Probe)
	local all = r.clear[1] == nil
	local p = r.pos
	for k = 1, DIRS do
		if all or (k + r.scan) % 2 == 0 then
			local free = probe(p, CatchLogic.COMPASS[k], r.sense)
			r.clear[k] = free
			r.clearX[k], r.clearZ[k] = p.X, p.Z
		end
	end
	r.scan = 1 - r.scan
end

type Ctx = {
	a: Area,
	arch: string, -- its archetype id (rev 167: what its dashes run over, CatchLogic.walkOf)
	px: number, -- runner
	pz: number,
	hx: number, -- its heading
	hz: number,
	lx: number, -- the line it holds (2026-12-05; its heading while it holds none)
	lz: number,
	wind: number, -- radians it has turned lately, signed (Runner.wind)
	swingSide: number,
	wu: number, -- weight against turning on the same way (UNWIND)
	deadEnd: number, -- studs: picking a new line, one that runs less far than this loses room (0: off)
	ox: number, -- where the owner will be (LEAD)
	oz: number,
	po: number, -- runner to that point
	others: { Vector3 },
	flee: number, -- flee weight x alarm
	u: number,
	look: number,
	sense: number, -- rev 116: SENSE, PASS and OWNER_AHEAD x the chase space
	pass: number,
	ahead: number,
	wx: number, -- wander line
	wz: number,
	wo: number,
	wr: number,
	wk: number,
	ww: number,
}

-- Score of running along (dx, dz) with `clear` free studs ahead and `open` (0..1) openness around
-- that line. Higher is better.
local function score(c: Ctx, dx: number, dz: number, clear: number, open: number): number
	local look = c.look
	local reach = math.clamp(clear - CatchLogic.BODY, 0, look)
	local qx, qz = c.px + dx * reach, c.pz + dz * reach
	-- distance gained from where the owner will be, and from other players nearby
	local ex, ez = qx - c.ox, qz - c.oz
	local s = c.flee * (math.sqrt(ex * ex + ez * ez) - c.po) / look
	for _, other in c.others do
		local ax, az = c.px - other.X, c.pz - other.Z
		local dp = math.sqrt(ax * ax + az * az)
		if dp < CatchLogic.OTHERS then
			local bx, bz = qx - other.X, qz - other.Z
			s += c.flee * 0.6 * (1 - dp / CatchLogic.OTHERS) * (math.sqrt(bx * bx + bz * bz) - dp) / look
		end
	end
	-- open space, and room: how far the line runs before the leash or the zone edge (2026-12-05: the
	-- room at points 1 and 2 looks ahead bent every line long before the edge)
	s += c.wo * open
	local run = runXZ(c.px, c.pz, dx, dz, c.a)
	if clear < c.sense then
		run = math.min(run, math.max(clear - CatchLogic.BODY, 0)) -- it ends at what it sees on the line
	end
	s += c.wr * math.clamp(run / (look * CatchLogic.RUN_FULL), 0, 1)
	if run < c.deadEnd then
		s -= c.wr * (1 - run / c.deadEnd) -- a new line into a corner is spent before it is run
	end
	-- and a line that ends hugging that edge (along the leash, the invisible fence) is no open room
	s += c.wr * CatchLogic.EDGE_HUG * math.clamp(roomXZ(qx, qz, c.a) / c.a[8] - 1, -1, 0)
	-- keep the line it holds and the slow wander about it
	s += c.wk * (dx * c.lx + dz * c.lz) + c.ww * (dx * c.wx + dz * c.wz)
	-- turning on the same way as it has lately turned (round and round) counts against the line: by how
	-- far it would wind past what it has already wound (a line that unwinds is free)
	if c.wu > 0 then
		local turn = math.atan2(c.hz * dx - c.hx * dz, c.hx * dx + c.hz * dz)
		if c.swingSide * turn < -CatchLogic.HAIRPIN then
			turn += c.swingSide * 2 * math.pi
		end
		local over = math.abs(c.wind + turn) - math.max(math.abs(c.wind), CatchLogic.WIND_FREE)
		if over > 0 then
			s -= c.wu * math.min(over / (math.pi / 2), 1)
		end
	end
	if clear < CatchLogic.BODY + 1 then
		-- a wall, a prop or a block right there: more than the turn memory, a dead end and the edge
		-- together take from any open line, so an open line always wins (CAT-03-AC1)
		s -= 4 + c.wu + c.wr * (1 + CatchLogic.EDGE_HUG)
	end
	-- do not run past the owner's hands: closest approach of the line to the owner
	if c.u > 0 then
		local ax, az = c.ox - c.px, c.oz - c.pz
		local t = math.clamp((ax * dx + az * dz) / math.max(reach, 1e-6), 0, 1) * reach
		local fx, fz = ax - dx * t, az - dz * t
		local pass = math.sqrt(fx * fx + fz * fz)
		if pass < c.pass then
			s -= 1.5 * c.u * (1 - pass / c.pass)
		end
	end
	return s
end

-- The best line to run along this tick (horizontal unit) and its score; `scores` receives the
-- compass scores (tests read them). It keeps the line it holds while that is nearly as good, unless
-- `fresh` (a new line is being picked).
local function choose(
	c: Ctx,
	r: Runner,
	scores: { number }?,
	fresh: boolean?,
	footing: ((number, number) -> boolean)?,
	checkBend: boolean?,
	preferDry: boolean?
): (Vector3, number, boolean)
	local S = scores or table.create(DIRS, 0)
	local best, bestS = 1, -math.huge
	local clr = table.create(DIRS, 0)
	for k = 1, DIRS do
		clr[k] = clearance(r, k, c.px, c.pz)
		-- rev 173: a ready flight counts a line it could fly over as open past what blocks it (flyPull)
		local pulled = r.pull[k]
		if pulled and pulled > clr[k] then
			clr[k] = pulled
		end
	end
	for k = 1, DIRS do
		local ck = clr[k]
		local open = (0.6 * ck + 0.2 * clr[wrap(k - 1)] + 0.2 * clr[wrap(k + 1)]) / c.sense
		local s = score(c, DX[k], DZ[k], ck, open)
		-- Prefer a first potential crossing, without chasing it back and forth.
		if r.pull[k] and r.flights == 0 then
			s += 2 * c.wo
		end
		S[k] = s
		if s > bestS then
			best, bestS = k, s
		end
	end
	-- Prefer dry ground among competitive routes after a long chase.
	-- Sample only on a new decision, with no extra world casts.
	local dry = false
	if footing then
		local original, top = best, bestS
		-- A dry escape may have to turn back into the recent arc. Tired
		-- flyers and stunners can afford that turn to avoid another long
		-- run on ice. A wall never qualifies as a dry exit.
		local bias = CatchLogic.DRY_BIAS + (if preferDry then c.wu else 0)
		local left, right = wrap(best - 1), wrap(best + 1)
		local leftScore, rightScore = S[left], S[right]
		for attempt = 1, CatchLogic.DRY_TRIES do
			local reach = math.clamp(clr[best] - CatchLogic.BODY, 0, c.look)
			if preferDry and reach < 1 then
				break
			end
			if not footing(c.px + DX[best] * reach, c.pz + DZ[best] * reach) then
				-- On the last probe, keep the proven direction. There is
				-- no sampling budget left to check an interpolated bend.
				if checkBend and attempt == CatchLogic.DRY_TRIES then
					return CatchLogic.COMPASS[best], bestS, true
				end
				dry = true
				break
			end
			S[best] -= bias
			bestS = S[best]
			for k = 1, DIRS do
				if S[k] > bestS then
					best, bestS = k, S[k]
				end
			end
			if bestS <= top - bias then
				break
			end
		end
		if not dry then
			best, bestS = original, top
			S[best], S[left], S[right] = top, leftScore, rightScore
		end
	end
	-- keep the line it holds while it is nearly as good (no dithering between two equal lines)
	if not fresh then
		local hc = clearanceAlong(r, c.lx, c.lz, c.px, c.pz)
		local hs = score(c, c.lx, c.lz, hc, hc / c.sense)
		if hs >= bestS - CatchLogic.HYST then
			return Vector3.new(c.lx, 0, c.lz), hs, false
		end
	end
	-- between compass lines: the peak of a parabola through the best and its neighbours
	local sm, sp = S[wrap(best - 1)], S[wrap(best + 1)]
	local den = sm - 2 * bestS + sp
	local off = if den < -1e-6 then math.clamp(0.5 * (sm - sp) / den, -0.5, 0.5) else 0
	local a = (best - 1 + off) * STEP_ANGLE
	local dir = Vector3.new(math.sin(a), 0, math.cos(a))
	-- A wide turn can aim back across the lip of an ice sheet even when
	-- the winning compass line was dry. Reuse that line if the blend slips.
	if dry and footing and checkBend and off ~= 0 then
		local reach = math.clamp(clr[best] - CatchLogic.BODY, 0, c.look)
		if footing(c.px + dir.X * reach, c.pz + dir.Z * reach) then
			dir = CatchLogic.COMPASS[best]
		end
	end
	return dir, bestS, dry
end

-- The ground height a runner at height `y` reaches at (x, z), or nil when that ground is too high
-- (more than CLIMB above where it stands or above the zone floor: a ledge, a step players cannot
-- walk up). The floor is read from SCAN_UP above the zone floor, so a ledge is seen, not entered.
local function settle(w: World, x: number, z: number, y: number): number?
	local floor = w.floor
	if not floor then
		return y
	end
	local base = w.floorY or w.home.Y
	local g = floor(x, z, math.max(y, base) + CatchLogic.CLIMB + CatchLogic.SCAN_UP)
	if not g then
		-- no walkable floor there (past a ledge's edge, over a gap, off the built ground): blocked, as a
		-- wall is (Codex audit 2026-12-04 #4: a miss used to keep the height and walk on over nothing)
		return nil
	end
	if g > y + CatchLogic.CLIMB + 1e-6 or g > base + CatchLogic.CLIMB + 1e-6 then
		return nil
	end
	return g
end

-- Where a pet that got away re-freezes (rev 27, owner: "it does not freeze again, it just
-- disappears"): on the walkable floor right under it (`floor` sees only walkable ground, read from
-- just above its feet), moved aside onto free floor at most CLIMB higher or lower when `free` says
-- the spot is taken. `free(p)` checks the block that would stand on p (Systems/Catch: its real size
-- and facing, and room to thaw it). Codex audit 2026-12-04 (#3, #4): a spot with no floor under it is
-- never used, and nothing free nearby no longer falls back to the unchecked spot: the same search runs
-- round each of `fallbacks` (its last supported spot, the release spot), then nil (the caller keeps
-- the prize and tries again later).
CatchLogic.REFREEZE_RINGS = { 7, 13 }
-- Audit 2026-12-05 N1 (Systems/Catch): after this many failed searches the zone's own block places are
-- searched too, and after REFREEZE_PARK_AFTER the chase ends and the prize waits for a spot (parked),
-- so a re-freeze never keeps its owner busy for good (C3: a recheck miss counts too, refreezeMissed).
CatchLogic.REFREEZE_WIDE_AFTER = 2
CatchLogic.REFREEZE_PARK_AFTER = 4
function CatchLogic.refreezeSpot(
	at: Vector3,
	floor: Floor,
	free: (Vector3) -> boolean,
	fallbacks: { Vector3 }?
): Vector3?
	local function search(c: Vector3): Vector3?
		local y0 = floor(c.X, c.Z, c.Y + 3)
		if y0 then
			local first = Vector3.new(c.X, y0, c.Z)
			if free(first) then
				return first
			end
		end
		local ref = y0 or c.Y
		for _, radius in CatchLogic.REFREEZE_RINGS do
			for k = 0, 7 do
				local a = k * math.pi / 4
				local x, z = c.X + math.cos(a) * radius, c.Z + math.sin(a) * radius
				local y = floor(x, z, ref + CatchLogic.CLIMB + 1)
				if y and math.abs(y - ref) <= CatchLogic.CLIMB then
					local p = Vector3.new(x, y, z)
					if free(p) then
						return p
					end
				end
			end
		end
		return nil
	end
	local searched = { at }
	local spot = search(at)
	local others: { Vector3 } = fallbacks or {}
	for _, fb in others do
		if spot then
			break
		end
		local seen = false
		for _, c in searched do
			if hdist(c, fb) < 1 then
				seen = true
				break
			end
		end
		if not seen then
			table.insert(searched, fb)
			spot = search(fb)
		end
	end
	return spot
end

-- Codex audit 2026-12-05 C3: what a failed re-freeze means, wherever it failed (Systems/Catch): the
-- search when the pet got away, or the recheck when its ice has grown and a block or a prop took the
-- spot meanwhile. Both count against the same limit: the miss is counted, the next search waits
-- REFREEZE_RETRY s, and true once REFREEZE_PARK_AFTER searches missed (the caller parks the prize and
-- ends the chase). A recheck miss used to count but always resume the chase, so a spot taken at every
-- recheck kept the runner going past the limit and its owner unable to thaw another block.
CatchLogic.REFREEZE_RETRY = 1
export type RefreezeTries = { fails: number, retryAt: number }
function CatchLogic.refreezeMissed(c: RefreezeTries, now: number): boolean
	c.fails += 1
	c.retryAt = now + CatchLogic.REFREEZE_RETRY
	return c.fails >= CatchLogic.REFREEZE_PARK_AFTER
end

-- Codex audit 2026-12-05 C7: parked prizes share the chase tick, so at most PARKED_BUDGET of them search
-- in one tick. `parkedDue` returns the indices of the due ones that have waited longest (earliest
-- retryAt, list order on a tie); a due prize left out keeps its time, so it goes before every prize that
-- searched after it and none waits for ever. `parkedNext` sets the time of a prize's next search once it
-- searched: PARK_RETRY s, doubled after each miss up to PARK_RETRY_MAX, so a crowd of parked prizes
-- spreads over the ticks instead of coming due together again. A prize is never dropped here.
CatchLogic.PARKED_BUDGET = 2
CatchLogic.PARK_RETRY = 2
CatchLogic.PARK_RETRY_MAX = 8
export type ParkedTries = { retryAt: number, tries: number }
function CatchLogic.parkedDue(list: { ParkedTries }, now: number, budget: number): { number }
	local due: { number } = {}
	for i, p in list do
		if now >= p.retryAt then
			table.insert(due, i)
		end
	end
	table.sort(due, function(a: number, b: number): boolean
		local ra, rb = list[a].retryAt, list[b].retryAt
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	for i = #due, math.max(budget, 0) + 1, -1 do
		due[i] = nil
	end
	return due
end

function CatchLogic.parkedNext(p: ParkedTries, now: number)
	p.tries += 1
	p.retryAt = now + math.min(CatchLogic.PARK_RETRY * 2 ^ (p.tries - 1), CatchLogic.PARK_RETRY_MAX)
end

-- The re-frozen block's frame on its floor point `pos`: turned to face `toward` (the owner), level.
function CatchLogic.refreezeFrame(pos: Vector3, toward: Vector3): CFrame
	local face = Vector3.new(toward.X - pos.X, 0, toward.Z - pos.Z)
	return if face.Magnitude > 0.05 then CFrame.lookAt(pos, pos + face) else CFrame.new(pos)
end

-- Where a player stands to thaw each side face of a block whose floor centre is `cf` (as
-- Ice.spawnBlock takes it) with `size`: THAW_STAND studs out from the face, at the block's floor level;
-- the front (+LookVector, turned to the owner) first, then right, back, left (FocusFrame.face order).
-- A re-frozen block needs at least one of them open (audit #3: a usable thaw face).
CatchLogic.THAW_STAND = 2.5
function CatchLogic.thawStands(cf: CFrame, size: Vector3): { Vector3 }
	local p = cf.Position
	local out = {}
	for k, n in { cf.LookVector, cf.RightVector, -cf.LookVector, -cf.RightVector } do
		local half = if k % 2 == 1 then size.Z / 2 else size.X / 2
		table.insert(out, p + Vector3.new(n.X, 0, n.Z) * (half + CatchLogic.THAW_STAND))
	end
	return out
end

-- How high it is drawn above its ground: the archetype's lift plus this tick's hop or flutter; mid-
-- vault (rev 73) the arc, at most VAULT_DRAWN_MAX; on its belly or underground, nothing.
function CatchLogic.drawnHeight(archetypeId: string, r: Runner): number
	local a = r.act
	if a and a.kind == "vault" then
		return math.clamp(r.hop, 0, CatchLogic.VAULT_DRAWN_MAX)
	elseif a and (a.kind == "dig" or (a.kind == "slide" and a.stage == "slide")) then
		return 0
	end
	return math.min((tuning(archetypeId).lift or 0) + r.hop, CatchLogic.DRAWN_MAX)
end

-- Moves `step` studs along `h`, sliding along what it meets instead of stopping. Returns the new
-- position and heading.
local function move(pos: Vector3, h: Vector3, step: number, probe: Probe?): (Vector3, Vector3)
	if not probe or step <= 0 then
		return pos + h * step, h
	end
	local body = CatchLogic.BODY
	local free, normal = probe(pos, h, step + body, true)
	if free >= step + body then
		return pos + h * step, h
	end
	local go = math.max(0, free - body)
	pos += h * go
	if not normal then
		return pos, h
	end
	local n = flat(normal)
	local tangent = h - n * h:Dot(n)
	if tangent.Magnitude < 0.05 then
		-- head on: turn along the wall, to the side with more room
		local left, right = Vector3.new(-n.Z, 0, n.X), Vector3.new(n.Z, 0, -n.X)
		local fl = probe(pos, left, body + 2)
		local fr = probe(pos, right, body + 2)
		return pos, if fl >= fr then left else right
	end
	tangent = tangent.Unit
	local rest = step - go
	local free2 = probe(pos, tangent, rest + body, true)
	return pos + tangent * math.clamp(free2 - body, 0, rest), tangent
end

-- Lines tried round higher ground, nearest the heading first.
local DETOUR = { math.pi / 4, -math.pi / 4, math.pi / 2, -math.pi / 2, 3 * math.pi / 4, -3 * math.pi / 4 }
-- Lines tried when it is wedged (2026-12-05), nearest the line it wants first.
local UNSTICK = { 0, math.pi / 4, -math.pi / 4, math.pi / 2, -math.pi / 2, 3 * math.pi / 4, -3 * math.pi / 4, math.pi }

-- Keeps `pos` inside the leash and the zone; a heading that pushes out is turned along the edge.
local function confine(pos: Vector3, h: Vector3, w: World): (Vector3, Vector3)
	local off = Vector3.new(pos.X - w.home.X, 0, pos.Z - w.home.Z)
	local leash = CatchLogic.leash(w)
	if off.Magnitude > leash then
		local n = off.Unit
		pos = Vector3.new(w.home.X + n.X * leash, pos.Y, w.home.Z + n.Z * leash)
		if h:Dot(n) > 0 then
			local t = h - n * h:Dot(n)
			h = if t.Magnitude > 0.05 then t.Unit else -n
		end
	end
	local c, half = w.boundsCentre, w.boundsHalf
	local x = math.clamp(pos.X, c.X - half.X, c.X + half.X)
	local z = math.clamp(pos.Z, c.Z - half.Y, c.Z + half.Y)
	if x ~= pos.X or z ~= pos.Z then
		local hx = if x ~= pos.X and (pos.X - x) * h.X > 0 then 0 else h.X
		local hz = if z ~= pos.Z and (pos.Z - z) * h.Z > 0 then 0 else h.Z
		local t = Vector3.new(hx, 0, hz)
		h = if t.Magnitude > 0.05 then t.Unit else flat(Vector3.new(c.X - x, 0, c.Z - z))
		pos = Vector3.new(x, pos.Y, z)
	end
	return pos, h
end

-- `move`, then `confine`. Pulled back from past the leash or zone edge, it goes there only along a clear
-- straight line from `from` (the pull back once set it inside a prop by the edge, 2026-12-05);
-- otherwise it stays at `from`, turned along the edge.
local function stepTo(from: Vector3, h: Vector3, step: number, probe: Probe?, w: World): (Vector3, Vector3)
	local moved, heading = move(from, h, step, probe)
	local pos
	pos, heading = confine(moved, heading, w)
	if probe and pos ~= moved then
		local d = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z)
		local dist = d.Magnitude
		if dist > 1e-3 and probe(from, d / dist, dist + CatchLogic.BODY, true) < dist + CatchLogic.BODY then
			return from, heading
		end
	end
	return pos, heading
end

-- EXP-01 Living Field S4 (Logic/MeetLogic, the calm meeting; Sandbox exp-living-field/PLAN.md): one plain
-- walking step of `speed` studs/s along the horizontal `dir` by the chase's own rules, stepTo (collision,
-- leash, zone) and settle (walkable ground: a ledge or a gap is a wall), round them by the lines `steer`
-- tries (DETOUR) when the straight step is refused or wedged. No steering, tricks or tiring. It is drawn
-- facing `face` (default: the way it went, or `dir` when it stood). True when it moved.
local WALK_LINES = { 0, table.unpack(DETOUR) }
function CatchLogic.walkStep(r: Runner, w: World, dt: number, dir: Vector3, speed: number, face: Vector3?): boolean
	dt = math.clamp(dt, 0, CatchLogic.MAX_STEP)
	local from, want = r.pos, flat(dir)
	local step = if speed == speed then math.max(0, speed) * dt else 0
	local moved = false
	if step > 1e-3 then
		for _, off in WALK_LINES do
			local pos = stepTo(from, rotate(want, off), step, w.probe, w)
			local y = settle(w, pos.X, pos.Z, from.Y)
			if y and hdist(pos, from) >= 0.25 * step then
				r.pos = Vector3.new(pos.X, y, pos.Z)
				r.supported = r.pos
				moved = true
				break
			end
		end
	end
	r.heading = flat(face or (if moved then r.pos - from else want))
	r.speed = if moved then hdist(r.pos, from) / math.max(dt, 1e-3) else 0
	r.started, r.blinked, r.vanished, r.hop, r.pullRays = nil, false, false, 0, 0
	r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
	r.age += dt
	r.phase += dt
	return moved
end

-- Escape styles and twists (rev 73) ----------------------------------------------------------------

-- The zone's trick rate (R27): every trick interval is divided by it (1 when unset or unusable).
function CatchLogic.trickRate(w: World): number
	local rate = w.trickRate
	return if type(rate) == "number" and rate == rate and rate > 0 and rate < math.huge then rate else 1
end

-- The peak of a vault arc that clears `top` (+ VAULT_CLEAR) over the stretch from `front` to `back`
-- studs of a jump `land` studs long; the arc is peak x 4k(1 - k) at k = distance / land.
function CatchLogic.arcPeak(front: number, back: number, land: number, top: number): number
	if land <= 1e-6 then
		return math.huge
	end
	local function shape(d: number): number
		local k = math.clamp(d / land, 0, 1)
		return 4 * k * (1 - k)
	end
	local m = math.min(shape(front), shape(back))
	if m <= 1e-3 then
		return math.huge
	end
	return (math.max(top, 0) + CatchLogic.VAULT_CLEAR) / m
end

-- Breakout (spec rev 162b, owner 2026-12-09: "it starts running while my ice-breaking animation is still
-- playing"; Config/Breakout). A fresh runner stands where its block stood until the client's break
-- animation of the block's class has ended, then BEAT more; Systems/Catch and the chase sim ask this every
-- tick. `age`: seconds since the crack; `classId`: the block's ice class (nil: the longest break).
-- "break": still breaking out: no steering, no ring, no re-freeze clock (State "breakout");
-- "beat": free and standing, glancing at its owner (`glance`): the ring fills while the owner's net covers
-- it (an owner who thawed it from close by is rewarded), still no re-freeze clock; nil: it runs. The
-- owner's controls come back with the camera (BeamController), before the bolt.
CatchLogic.GLANCE = math.rad(50) -- how far the beat's glance turns it towards its owner (drawn only)

-- The interval ending at age may straddle both boundaries on a slow server.
-- The glance contributes to the catch ring only. Steering and clocks start after it.
function CatchLogic.breakoutTime(age: number, dt: number, classId: string?): (number, number)
	local hold = Breakout.holdSeconds(classId)
	if age - dt >= hold then
		return 0, dt
	end
	local beat = math.min(age, hold) - math.max(age - dt, Breakout.breakSeconds(classId))
	return math.max(0, beat), math.clamp(age - hold, 0, dt)
end

function CatchLogic.breakout(age: number, classId: string?): ("break" | "beat")?
	if age < Breakout.breakSeconds(classId) then
		return "break"
	elseif age < Breakout.holdSeconds(classId) then
		return "beat"
	end
	return nil
end

-- The heading a runner standing in its beat is drawn with: its flee heading turned GLANCE towards the side
-- its owner stands on (a look over the shoulder at who freed it); its steering heading is not changed.
function CatchLogic.glance(heading: Vector3, toOwner: Vector3): Vector3
	local h = flat(heading)
	local o = flat(toOwner)
	local a, b = rotate(h, CatchLogic.GLANCE), rotate(h, -CatchLogic.GLANCE)
	return if a:Dot(o) >= b:Dot(o) then a else b
end

-- CAT-07. A committed rush may stop short, never slide or bounce out of its warning.
function CatchLogic.rushStep(r: Runner, w: World, dt: number, direction: Vector3, distance: number): boolean
	r.started = nil
	r.blinked = false
	r.pullRays = 0 -- a rush replaces normal steering this tick
	r.heading = direction
	r.age += dt
	r.phase += dt
	r.hop, r.speed = 0, 0
	if distance <= 0 then
		return true
	end
	local p = r.pos + direction * distance
	local probe = w.probe
	if
		CatchLogic.room(p, w) < 0
		or (probe and probe(r.pos, direction, distance + CatchLogic.BODY, true) < distance + CatchLogic.BODY)
	then
		return false
	end
	local y = settle(w, p.X, p.Z, r.pos.Y)
	if not y then
		return false
	end
	r.pos = Vector3.new(p.X, y, p.Z)
	r.supported = r.pos
	r.speed = distance / dt
	return true
end

local function orbitStep(last: Vector3?, right: number, left: number, relative: Vector3): (Vector3?, number, number)
	-- The bearing is undefined during a close pass through the centre.
	if relative.X ^ 2 + relative.Z ^ 2 <= 9 then
		return nil, right, left
	end
	local turn = if last then angleTo(last, relative) else 0
	return relative, math.clamp(right + turn, 0, math.pi * 2), math.clamp(left - turn, 0, math.pi * 2)
end

-- A slide or a planted tell can change facing without taking that path.
-- Keep the two actual arcs separately: a long straight does not undo a turn.
local function trackPath(r: Runner, w: World)
	if w.twist == "stun" and not w.slick then
		local owner = r.trackOwner
		r.trackOwner = w.owner
		if owner then
			r.bearing, r.orbitRight, r.orbitLeft = orbitStep(r.bearing, r.orbitRight, r.orbitLeft, r.pos - owner)
			r.homeBearing, r.homeRight, r.homeLeft = orbitStep(r.homeBearing, r.homeRight, r.homeLeft, r.pos - w.home)
		end
	end
	local before = r.trackPos
	r.trackPos = r.pos
	if not before then
		return
	end
	local delta = Vector3.new(r.pos.X - before.X, 0, r.pos.Z - before.Z)
	if delta.Magnitude <= 0.2 then
		return
	end
	local last = r.travel
	local dir = delta.Unit
	r.travel = dir
	if last then
		local turn = angleTo(last, dir)
		r.rightArc = math.clamp(r.rightArc + turn, 0, math.pi * 2)
		r.leftArc = math.clamp(r.leftArc - turn, 0, math.pi * 2)
	end
end

local function closesArc(r: Runner, dir: Vector3, limit: number): number
	local travel = r.travel
	if travel then
		local bend = angleTo(travel, dir)
		local arc = if bend > 0 then r.rightArc else r.leftArc
		if arc + math.abs(bend) > limit then
			return math.sign(bend)
		end
	end
	return 0
end

local function startLine(r: Runner, direction: Vector3)
	r.line = direction
	r.lineAge = 0
	r.lineBlocked = 0
	r.wander = 0
	r.hairpin = 0
	r.hairpinTo = nil
end

-- The fixed stun lane can leave a runner cutting across the same side of the
-- block or its moving owner after each tell. Break a three-quarter orbit on
-- open ground, keeping the normal line if the detour would hit an obstacle.
local function orbitTurn(last: Vector3?, right: number, left: number, relative: Vector3): (number, number)
	if last and relative.X ^ 2 + relative.Z ^ 2 > 9 then
		local turn = angleTo(last, relative)
		local total = (if turn > 0 then right else left) + math.abs(turn)
		if total > math.rad(270) and math.abs(turn) > math.rad(1) then
			return turn, total
		end
	end
	return 0, 0
end

local function breakOrbit(
	r: Runner,
	w: World,
	c: Ctx,
	travel: Vector3,
	pos: Vector3,
	step: number,
	maxTurn: number
): (Vector3?, Vector3?)
	local bearing, centre = r.homeBearing, w.home
	local delta, total = orbitTurn(bearing, r.homeRight, r.homeLeft, pos - centre)
	if delta == 0 then
		bearing, centre = r.bearing, w.owner
		delta, total = orbitTurn(bearing, r.orbitRight, r.orbitLeft, pos - centre)
	end
	if not bearing or delta == 0 then
		return nil, nil
	end
	local from = r.pos
	local best, gain = travel, 0
	for _, dir in CatchLogic.COMPASS do
		local projected = from + dir * step
		local back = math.abs(delta) - math.sign(delta) * angleTo(bearing, projected - centre)
		if
			back > gain
			and dir:Dot(travel) >= 0
			and closesArc(r, dir, math.rad(300)) == 0
			and roomXZ(projected.X, projected.Z, c.a) > CatchLogic.BODY
			and clearanceAlong(r, dir.X, dir.Z, from.X, from.Z) > step + CatchLogic.BODY
		then
			best, gain = dir, back
		end
	end
	if gain <= 0 then
		return nil, nil
	end
	local near = angleTo(travel, best)
	local first = if math.abs(near) <= maxTurn or total > math.rad(300)
		then best
		else rotate(travel, math.sign(near) * maxTurn)
	local p, h = stepTo(from, first, step, w.probe, w)
	local gy = settle(w, p.X, p.Z, from.Y)
	if
		gy
		and hdist(p, from) > step * 0.75
		and math.sign(delta) * angleTo(bearing, p - centre) < math.abs(delta)
		and closesArc(r, p - from, math.rad(330)) == 0
	then
		startLine(r, best)
		return Vector3.new(p.X, gy, p.Z), h
	end
	return nil, nil
end

-- Check the resolved step, including wall slides and ledge detours. Turn
-- earlier when we are losing room for the turn radius. A single alternate
-- step goes through the same collision, leash and floor checks as the first.
local function breakArc(
	r: Runner,
	w: World,
	c: Ctx,
	travel: Vector3,
	pos: Vector3,
	step: number,
	maxTurn: number,
	radius: number,
	skating: boolean
): (Vector3?, Vector3?)
	local from = r.pos
	local roomNow = roomXZ(pos.X, pos.Z, c.a)
	local corner = not skating and roomNow < CatchLogic.EDGE_KEEP + radius and roomNow < roomXZ(from.X, from.Z, c.a)
	local side = -closesArc(r, pos - from, if corner then math.rad(210) else math.rad(330))
	if side == 0 then
		if w.twist == "stun" and not w.slick then
			return breakOrbit(r, w, c, travel, pos, step, maxTurn)
		end
		return nil, nil
	end
	-- Search one side of the compass, stopping short of a reversal.
	local best, reach = travel, 0
	for k = 1, 7 do
		local dir = rotate(travel, side * k * STEP_ANGLE)
		local free = clearanceAlong(r, dir.X, dir.Z, c.px, c.pz)
		local room = math.min(free - CatchLogic.BODY, runXZ(c.px, c.pz, dir.X, dir.Z, c.a))
		if room > reach and closesArc(r, dir, math.rad(300)) == 0 then
			best, reach = dir, room
			if room > c.look then
				break
			end
		end
	end
	local urgent = closesArc(r, pos - from, math.rad(345)) ~= 0
	if reach <= 0 then
		if not urgent then
			return nil, nil
		end
		best = rotate(travel, side * 7 * STEP_ANGLE)
	end
	if skating and w.slick and w.slick(from.X + best.X * c.look, from.Z + best.Z * c.look) then
		return nil, nil
	end
	local safe = not urgent and roomNow > radius + CatchLogic.BODY
	local first = if safe then rotate(travel, side * math.min(maxTurn, math.abs(angleTo(travel, best)))) else best
	local p, h = stepTo(from, first, step, w.probe, w)
	local gy = settle(w, p.X, p.Z, from.Y)
	local bend = side * angleTo(travel, p - from)
	if
		gy
		and hdist(p, from) >= 0.5 * step
		and bend > 0
		and bend < math.rad(175)
		and closesArc(r, p - from, math.rad(320)) == 0
	then
		startLine(r, best)
		if math.abs(angleTo(h, best)) > CatchLogic.HAIRPIN then
			r.hairpin, r.hairpinTo = side, best
		end
		return Vector3.new(p.X, gy, p.Z), h
	end
	return nil, nil
end

-- Catch owns the lane and timing. The tell moves in the same collision and leash space as a run.
function CatchLogic.stunTellStep(r: Runner, w: World, dt: number, direction: Vector3, speed: number)
	trackPath(r, w)
	-- A near reversal towards the owner used to complete another circuit.
	-- Plant one foot on the open side of the same lane while already facing
	-- the marked target. Later ticks run straight along the committed line.
	local ref = r.windRef
	local wind = r.wind + (if ref then angleTo(ref, r.heading) else 0)
	local turn = angleTo(r.heading, direction)
	local step = direction
	if r.heading ~= direction and speed * dt <= STUN_MAX_STEP then
		local pathTurn = angleTo(r.travel or r.heading, direction)
		if math.abs(pathTurn) > math.rad(100) and closesArc(r, direction, math.rad(350)) ~= 0 then
			-- Carry the pivot just past 180 degrees so the first step really
			-- takes the open side. Keep a positive component along the lane.
			local pivot = math.max(STUN_PIVOT, math.rad(185) - math.abs(pathTurn))
			step = rotate(direction, math.sign(pathTurn) * pivot)
		elseif math.abs(turn) > STUN_REVERSE and turn * wind > 0 then
			step = rotate(direction, math.sign(turn) * STUN_PIVOT)
		end
	end
	local pos = stepTo(r.pos, step, speed * dt, w.probe, w)
	local height = settle(w, pos.X, pos.Z, r.pos.Y)
	-- Count the displacement the floor and collision probe actually allowed.
	local delta = pos - r.pos
	local actual = if height and delta.Magnitude > 1e-3 then delta.Unit else direction
	r.wind = wind + angleTo(r.heading, actual) + angleTo(actual, direction)
	r.windRef = direction
	if height then
		r.pos = Vector3.new(pos.X, height, pos.Z)
		r.supported = r.pos
	end
	-- The runner has just committed to this lane. On the first free tick, steering
	-- must not turn back onto a path chosen before the tell during hit rewind.
	startLine(r, direction)
	r.heading = direction
	r.hop = 0
	r.speed = speed
	r.age += dt
	r.phase += dt
end

function CatchLogic.stunRecovery(r: Runner, arch: string, w: World, noDashFor: number)
	r.trick = 0
	r.cooldown = math.max(r.cooldown, noDashFor)
	r.speed = math.min(CatchLogic.speed(arch, r.age, 0, w.speedMult or 1, 1), CatchLogic.walkOf(w, arch))
end

-- Rev 173: whether a flight carries it through the air now (Systems/Catch re-freezes only once it lands).
function CatchLogic.airborne(r: Runner): boolean
	local a = r.act
	return a ~= nil and a.kind == "fly" and a.stage == "air"
end

-- What the client draws (the runner's State attribute) and the point its tell shows: a blink's mark,
-- a vault's landing, a cut's line (ZIG_MARK studs along it); a dig's pop-up is not shown (rev 167). Without an act: "burst"
-- while a sprint or a charge dashes (rev 167: the client kicks up a puff), else "tired" after
-- TIRE_AFTER, else "running". Rev 173: a flight is "flyTell", "fly" and "land"; the tell and the air send
-- the landing (never earlier: it is planned as the tell starts) and the arc's peak (world Y, TrickTop).
function CatchLogic.state(r: Runner): (string, Vector3?, number?)
	local a = r.act
	if a then
		if a.kind == "fly" then
			if a.stage == "land" then
				return "land", nil, nil
			end
			return if a.stage == "tell" then "flyTell" else "fly", a.to, a.top
		elseif a.kind == "vault" then
			return "vault", a.to
		elseif a.kind == "dig" then
			return "dig", nil -- rev 167: never sent ahead (the chaser follows the mound)
		elseif a.kind == "blink" then
			return if a.stage == "tell" then "blinkTell" else "vanished", a.to
		elseif a.kind == "zig" then
			return if a.stage == "tell" then "cutTell" else "cut", r.pos + a.dir * CatchLogic.ZIG_MARK
		elseif a.kind == "slide" then
			return if a.stage == "slide" then "slide" else "rise", nil
		end
	end
	if r.trick > 0 then
		return "burst", nil
	end
	return if r.age >= CatchLogic.TIRE_AFTER then "tired" else "running", nil
end

local function compassOf(v: Vector3): number
	return math.floor(math.atan2(v.X, v.Z) / STEP_ANGLE + 0.5) % DIRS + 1
end

local function newAct(kind: string, stage: string, dur: number, dir: Vector3): Act
	return { kind = kind, stage = stage, left = dur, dur = dur, dir = dir, height = 0, cuts = 0, side = 0 }
end

-- Acts that carry the runner (in the air, underground, out of sight): it neither looks nor steers.
local function carried(a: Act?): boolean
	return a ~= nil and (a.kind == "vault" or a.kind == "dig" or (a.kind == "blink" and a.stage == "hide"))
end

-- One step of a carried act: along the arc's ground track, underground along the line, or hidden
-- on its mark (blink: drawn faint there). At its end it stands on `to` and casts the whole compass
-- again. Returns nil while the act still carries it, else the seconds of this tick it runs on for
-- (never a still or crawling "running" tick): a blink's hiding that ends within this tick runs on for
-- the whole tick; a vault or a dig that ends within it lands or comes up and runs on for the rest of
-- the tick (Studio gate 2026-12-05: the last tick held only the rest of the line, a sliver when the
-- server's step is not exactly 0.1 s, while the State already read "running").
local function carry(r: Runner, a: Act, dt: number): number?
	if a.kind == "blink" and a.left - dt <= 1e-6 then
		r.act = nil
		r.vanished = false
		r.hop = 0
		table.clear(r.clear)
		return dt
	end
	local rest = math.max(0, dt - a.left)
	a.left -= dt
	local done = a.left <= 1e-6
	local k = if a.dur > 0 then math.clamp(1 - a.left / a.dur, 0, 1) else 1
	local from, to = a.from, a.to
	r.heading = a.dir
	r.hop = 0
	if a.kind == "vault" and from and to then
		r.pos = from:Lerp(to, k) -- straight under the arc, between the two floors
		r.hop = a.height * 4 * k * (1 - k)
		r.vanished = false
	elseif a.kind == "dig" and from and to then
		-- rev 167: from -> mid -> to (two equal legs), facing the leg it is on
		local mid = a.mid
		if mid and k < 0.5 then
			r.pos = from:Lerp(mid, k * 2)
		elseif mid then
			r.pos = mid:Lerp(to, k * 2 - 1)
			local d = Vector3.new(to.X - mid.X, 0, to.Z - mid.Z)
			if d.Magnitude > 1e-6 then
				r.heading = d.Unit
			end
		else
			r.pos = from:Lerp(to, k)
		end
		r.vanished = true
	else
		r.vanished = true -- blink: hidden on its mark
	end
	if done then
		r.act = nil
		r.vanished = false
		r.hop = 0
		if to then
			r.pos = to
			r.supported = to -- settled when the act began (vault landing, dig pop-up)
		end
		table.clear(r.clear)
		return rest
	end
	return nil
end

-- The trick clock when a trick starts: its interval divided by the zone's trick rate (R27), less the
-- part of this step it was already allowed for (`left` is at most one step below zero). On the 10 Hz
-- tick the mean interval is then exact; no two tricks are closer than the interval less one step.
local function rearm(left: number, every: number, rate: number): number
	return every / rate + math.min(left, 0)
end

-- Vaulter: the blocked flee line worth jumping (near its heading, scored as if open, better than
-- the best open line by VAULT_GAIN), its hurdle and a landing inside the leash and the zone on
-- walkable floor, with an arc no higher than VAULT_DRAWN_MAX. One look costs a probe and the hurdle.
local function tryVault(c: any, r: Runner, t: { [string]: number }, w: World, bestS: number, zone: number): Act?
	local hurdle, probe = w.hurdle, w.probe
	if not hurdle or not probe then
		return nil
	end
	local near = t.vaultNear or 6
	local hk = compassOf(r.heading)
	local bestK: number? = nil
	local bestOpen = bestS + CatchLogic.VAULT_GAIN
	for off = -3, 3 do
		local k = wrap(hk + off)
		local clr = clearance(r, k, c.px, c.pz)
		if clr > CatchLogic.BODY and clr < near + CatchLogic.BODY then
			local s = score(c, DX[k], DZ[k], c.sense, 1)
			if s > bestOpen then
				bestK, bestOpen = k, s
			end
		end
	end
	if not bestK then
		return nil
	end
	r.vaultLook = CatchLogic.VAULT_LOOK
	local dir = CatchLogic.COMPASS[bestK]
	local front = probe(r.pos, dir, near + CatchLogic.BODY)
	if front >= near + CatchLogic.BODY or front <= CatchLogic.BODY * 0.5 then
		return nil
	end
	local span = t.vaultSpan or 12
	local land, back, top = hurdle(r.pos, dir, front, span, t.vaultTop or 6)
	if not land or not back or not top or land > span or back <= front then
		return nil
	end
	local to = r.pos + dir * land
	if CatchLogic.room(to, w) < 0 then
		return nil
	end
	local y = settle(w, to.X, to.Z, r.pos.Y)
	if not y then
		return nil
	end
	local peak = CatchLogic.arcPeak(front, back, land, top + math.max(0, r.pos.Y - y))
	if peak > CatchLogic.VAULT_DRAWN_MAX then
		return nil
	end
	-- it leaps at its run, at least VAULT_SPEED of its top; rev 167: a Vaulter with `vaultOver` leaps as a
	-- dash (vaultOver over the zone's walk), so the jump itself gains on an owner who has to go round
	local v = math.max(r.speed, (t.speed or 14) * zone * CatchLogic.VAULT_SPEED)
	if t.vaultOver then
		v = math.max(v, CatchLogic.dashSpeed(CatchLogic.walkOf(w, c.arch), t.vaultOver, r.age))
	end
	if w.maxSpeed then
		v = math.min(v, w.maxSpeed + CatchLogic.TRICK_OVER)
	end
	-- rev 167: a leap that carries past the first clear landing in its shortest arc lands that far on (up to
	-- VAULT_LEAP_MAX), when the hurdle finds clear floor there and the arc still clears what it jumps
	local reach = math.min(v * CatchLogic.VAULT_MIN_TIME, CatchLogic.VAULT_LEAP_MAX)
	if t.vaultOver and reach > land + 1 then
		local far, farBack, farTop = hurdle(r.pos, dir, front, reach, t.vaultTop or 6, reach - 2)
		if far and farBack and farTop and far <= reach and farBack > front then
			local farTo = r.pos + dir * far
			local farY = if CatchLogic.room(farTo, w) >= 0 then settle(w, farTo.X, farTo.Z, r.pos.Y) else nil
			if farY then
				local farPeak = CatchLogic.arcPeak(front, farBack, far, farTop + math.max(0, r.pos.Y - farY))
				if farPeak <= CatchLogic.VAULT_DRAWN_MAX then
					land, to, y, peak = far, farTo, farY, farPeak
				end
			end
		end
	end
	local dur = math.max(land / math.max(v, 1e-3), CatchLogic.VAULT_MIN_TIME)
	r.speed = land / dur
	local a = newAct("vault", "air", dur, dir)
	a.from, a.to, a.height = r.pos, Vector3.new(to.X, y, to.Z), peak
	return a
end

-- Zigzagger: the next cut, zigAngle off the flee line on its side (the other side when that one is
-- blocked); the act enters its tell. A cut needs its whole run clear (what it covers in zigFor at
-- its cut speed, plus a body) and must end inside the leash and the zone. False when both sides fail.
-- A later cut (`alternate`, 2026-12-05) tries only its own side: two cuts to one side bent its line.
local function zigTell(
	c: any,
	r: Runner,
	t: { [string]: number },
	a: Act,
	away: Vector3,
	w: World,
	alternate: boolean?
): boolean
	local run = (t.zigFor or 0.4) * CatchLogic.dashSpeed(CatchLogic.walkOf(w, c.arch), t.zigOver, r.age)
	local ang = math.rad(t.zigAngle or 55)
	-- clear for the whole run, or as far as it sees (rev 167: a cut can run past SENSE; the step slides
	-- along anything it meets beyond)
	local need = math.min(CatchLogic.BODY + math.max(run, 2), r.sense - 3)
	local function open(dir: Vector3): boolean
		return clearanceAlong(r, dir.X, dir.Z, c.px, c.pz) > need
			and CatchLogic.room(r.pos + dir * run, w) >= CatchLogic.CUT_ROOM
			-- A swoop can bypass the dry line the flyer just chose.
			and not (
				w.slick
				and w.twist == "flight"
				and r.age >= CatchLogic.TIRE_AFTER
				and w.slick(c.px + dir.X * run, c.pz + dir.Z * run)
			)
	end
	for _ = 1, if alternate then 1 else 2 do
		local dir = rotate(away, a.side * ang)
		-- A flyer seeking cover may still unwind or start a fresh swoop. When the
		-- only clear side keeps winding, try again on the next tick
		-- instead of dashing round the same obstruction.
		local winds = w.twist == "flight"
			and math.abs(r.wind) > math.rad(30)
			and math.abs(r.wind + angleTo(r.heading, dir)) > math.max(math.abs(r.wind), CatchLogic.WIND_FREE)
		if not winds and closesArc(r, dir, math.rad(300)) == 0 and open(dir) then
			a.dir = dir
			a.stage, a.left, a.dur = "tell", t.zigTell or 0.2, t.zigTell or 0.2
			return true
		end
		a.side = -a.side
	end
	return false
end

-- Blinker: the mark it will reappear on, `blink` studs past what it covers while it shimmers, on a clear
-- line (never through a wall), inside the leash and the zone, on walkable floor. Rev 167 (owner: "the
-- teleports are too short"): it is no longer held to the walk's average (rev 40 cut an 8-stud blink to
-- the walk x its tell and hiding); its best line first, then BLINK_TURN either side, each from its full
-- length down to BLINK_MIN; nil when no felt blink fits anywhere (a wall or a prop close ahead used to
-- halve it to a 3-stud hop).
local function tryBlink(r: Runner, t: { [string]: number }, w: World, dir: Vector3): Act?
	local tell = t.blinkTell or 0.5
	local v = math.min(r.speed, w.maxSpeed or math.huge)
	local tellRun = tell * v * CatchLogic.BLINK_TELL_SPEED
	local dist = t.blink or 8
	for _, turn in { 0, CatchLogic.BLINK_TURN, -CatchLogic.BLINK_TURN } do
		local line = if turn == 0 then dir else rotate(dir, turn)
		local reach = tellRun + dist + CatchLogic.BODY
		local free = if w.probe then (w.probe(r.pos, line, reach)) else reach
		local d = math.min(dist, free - CatchLogic.BODY - tellRun)
		while d >= CatchLogic.BLINK_MIN - 1e-6 do
			local to = r.pos + line * (tellRun + d)
			if CatchLogic.room(to, w) >= 0 then
				local y = settle(w, to.X, to.Z, r.pos.Y)
				if y then
					local a = newAct("blink", "tell", tell, line)
					a.to = Vector3.new(to.X, y, to.Z)
					return a
				end
			end
			if d <= CatchLogic.BLINK_MIN + 1e-6 then
				break
			end
			d = math.max(CatchLogic.BLINK_MIN, d * 0.75)
		end
	end
	return nil
end

-- The blink itself at the end of the tell: from where it stands to the mark along a clear line, no
-- further than the mark was set; false when the line closed meanwhile (it runs on instead).
local function blinkClear(r: Runner, a: Act, w: World, t: { [string]: number }): boolean
	local to = a.to
	if not to then
		return false
	end
	local gap = Vector3.new(to.X - r.pos.X, 0, to.Z - r.pos.Z)
	local d = gap.Magnitude
	if d < 1e-3 then
		return true
	end
	if d > (t.blink or 8) + (t.blinkTell or 0.5) * (w.maxSpeed or 40) + 1 then
		return false
	end
	local free = if w.probe then (w.probe(r.pos, gap / d, d + CatchLogic.BODY)) else math.huge
	return free >= d + CatchLogic.BODY - 1e-6
end

-- Dig (R27; rev 167, owner decision 2026-12-10: short but unpredictable): `dist` studs underground in two
-- equal legs, the first along its best line (else 45 degrees either side), the second turned `turnMin` to
-- `turnMax` degrees to a side it picks at random, each leg a clear line (never under a wall) and the
-- pop-up inside the leash and the zone on walkable floor, no nearer the owner than where it went down.
-- Where it can, it comes up behind something: a pop-up the owner cannot see along the ground (their
-- line to it is blocked) is taken first. The client draws a mound moving above it all the way; the
-- pop-up is never sent ahead (CatchLogic.state), so the chaser follows the mound.
local function tryDig(r: Runner, tw: { [string]: number }, w: World, dir: Vector3, rng: Random): Act?
	local leg = (tw.dist or 12) / 2
	local lo, hi = math.rad(tw.turnMin or 50), math.rad(tw.turnMax or 100)
	local turns = { lo, (lo + hi) / 2, hi }
	local first = if rng:NextNumber() < 0.5 then 1 else -1 -- the side it tries first: unpredictable
	local ownerGap = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z).Magnitude
	local function clear(from: Vector3, line: Vector3): boolean
		local free = if w.probe then (w.probe(from, line, leg + CatchLogic.BODY)) else math.huge
		return free >= leg + CatchLogic.BODY - 1e-6
	end
	local fallback: Act? = nil
	for _, line in { dir, rotate(dir, math.pi / 4), rotate(dir, -math.pi / 4) } do
		local mid = r.pos + line * leg
		if clear(r.pos, line) and CatchLogic.room(mid, w) >= 0 then
			for _, side in { first, -first } do
				for _, turn in turns do
					local line2 = rotate(line, side * turn)
					local to = mid + line2 * leg
					local away = Vector3.new(to.X - w.owner.X, 0, to.Z - w.owner.Z)
					if away.Magnitude >= ownerGap and clear(mid, line2) and CatchLogic.room(to, w) >= 0 then
						local y = settle(w, to.X, to.Z, r.pos.Y)
						if y then
							local a = newAct("dig", "under", tw.hide or 0.8, line)
							a.from, a.to = r.pos, Vector3.new(to.X, y, to.Z)
							a.mid = Vector3.new(mid.X, (r.pos.Y + y) / 2, mid.Z)
							-- behind something: the line from the pop-up back to the owner meets an obstacle
							local hidden = w.probe ~= nil
								and away.Magnitude > 2 * CatchLogic.BODY
								and (w.probe(a.to :: Vector3, -away.Unit, away.Magnitude))
									< away.Magnitude - CatchLogic.BODY
							if hidden then
								return a
							end
							fallback = fallback or a
						end
					end
				end
			end
		end
	end
	return fallback
end
CatchLogic.tryDig = tryDig -- tests (rev 167: the dig's path and its cover)

-- Flight (spec rev 173, R27 Flight; CAT-05) --------------------------------------------------------------

-- Whether a chase may fly at all (Systems/Catch asks once at the release): the zone (its index; 3-8, the
-- Heartwood is zone 8's inner part), the block inside a zone or the Heartwood (a Core Ice, comet or QA block
-- in the hub runs plain), and the owner's catches (FLY_CATCHES; the FTUE). Anywhere else a flight species
-- is a plain Flyer.
function CatchLogic.flightAllowed(zoneIndex: number, inZone: boolean, catches: number): boolean
	return type(zoneIndex) == "number"
		and zoneIndex >= CatchLogic.FLY_ZONE_MIN
		and inZone
		and type(catches) == "number"
		and catches >= CatchLogic.FLY_CATCHES
end

-- The arc's shape, 0..1 at k (0 take-off, 1 touch-down): it rises over the first FLY_RISE of the flight
-- (eased: it lifts off and levels out gently), holds its peak and comes down over the last FLY_RISE.
function CatchLogic.flyShape(k: number): number
	local t = math.min(k, 1 - k)
	local ramp = FLY_RAMP
	local lift = CatchLogic.FLY_RISE - ramp
	if t <= 0 then
		return 0
	elseif t < ramp then
		return t * t / (2 * ramp * lift)
	elseif t <= lift then
		return (t - ramp / 2) / lift
	elseif t < CatchLogic.FLY_RISE then
		local rest = CatchLogic.FLY_RISE - t
		return 1 - rest * rest / (2 * ramp * lift)
	end
	return 1
end

-- Where a flight is at k: on the ground track from `from` to `to` (straight between the two floors) and
-- `height` x flyShape(k) above it.
function CatchLogic.flyAt(from: Vector3, to: Vector3, height: number, k: number): Vector3
	local kk = math.clamp(k, 0, 1)
	return from:Lerp(to, kk) + Vector3.new(0, height * CatchLogic.flyShape(kk), 0)
end

-- The peak (over the ground track) an arc of `length` studs needs to clear something `top` studs high
-- (over the take-off floor) from `front` to `back` studs along it by FLY_CLEAR + FLY_MARGIN, the landing `drop` studs
-- lower than the take-off; at least FLY_PEAK_MIN. math.huge when the span lies where the arc is on the ground.
function CatchLogic.flyPeak(front: number, back: number, length: number, top: number, drop: number): number
	if length <= 1e-6 then
		return math.huge
	end
	local m = math.min(CatchLogic.flyShape(front / length), CatchLogic.flyShape(back / length))
	if m <= 1e-3 then
		return math.huge
	end
	local need = math.max(top, 0) + CatchLogic.FLY_CLEAR + CatchLogic.FLY_MARGIN + math.max(drop, 0)
	return math.max(CatchLogic.FLY_PEAK_MIN, need / m)
end

-- The square shadow under a flying pet (the client's one flat Block per flying runner, spec rev 173): its
-- side (studs) for a pet `footprint` studs long and its transparency at `height` studs over the surface
-- below; smaller and fainter the higher it flies (at FLY_PEAK: FLY_SHADOW_SHRINK of the side).
CatchLogic.FLY_SHADOW_SHRINK = 0.55
CatchLogic.FLY_SHADOW_CLEAR = 0.35 -- transparency on the ground ...
CatchLogic.FLY_SHADOW_FAINT = 0.75 -- ... and at FLY_PEAK
function CatchLogic.flyShadow(footprint: number, height: number): (number, number)
	local k = math.clamp(height / CatchLogic.FLY_PEAK, 0, 1)
	local side = math.max(footprint, 0.5) * (1 - (1 - CatchLogic.FLY_SHADOW_SHRINK) * k)
	return side, CatchLogic.FLY_SHADOW_CLEAR + (CatchLogic.FLY_SHADOW_FAINT - CatchLogic.FLY_SHADOW_CLEAR) * k
end

-- Seconds in the air for a flight of `length` studs at an owner's walk `walk` (spec: max(0.9 + 0.02 x
-- length, length / (walk + TRICK_OVER))): no second covers more than walkOf + TRICK_OVER (CAT-03-AC7).
function CatchLogic.flyAir(length: number, walk: number): number
	return math.max(
		CatchLogic.FLY_AIR_MIN + CatchLogic.FLY_AIR_PER * length,
		length / math.max(walk + CatchLogic.TRICK_OVER, 1e-3)
	)
end

-- Spend longer lifting clear of the ridge, then sweep over its top. Keep
-- the planned arc, air time and entire descent. Only the level part gains
-- speed, capped below the snapshot cut even with very fast boots.
local GLIDE_BLEND = 0.02
function CatchLogic.flyDelay(length: number, walk: number, air: number): number
	local ceiling = math.min(48, walk + CatchLogic.TRICK_OVER)
	local cruise = 1 - 2 * CatchLogic.FLY_RISE
	-- Leave room for both linear velocity ramps within the flat portion.
	return math.clamp(cruise * (1 - length / math.max(ceiling * air, 1e-6)) - GLIDE_BLEND, 0, 0.21)
end

-- Fraction along the checked arc and instantaneous horizontal speed as a
-- multiple of the mean. Integrating the ramps makes both continuous.
function CatchLogic.flyProgress(k: number, delay: number): (number, number)
	local rise = CatchLogic.FLY_RISE
	local descent = 1 - rise
	if delay <= 0 or k >= descent then
		return k, 1
	end
	local climb = rise + delay
	local slow = rise / climb
	if k <= climb then
		return k * slow, slow
	end
	local ramp = GLIDE_BLEND
	local fast = (descent - rise - ramp * (slow + 1) / 2) / (descent - climb - ramp)
	local x, left = k - climb, descent - k
	if x < ramp then
		local dv = (fast - slow) * x / ramp
		return rise + x * (slow + dv / 2), slow + dv
	elseif left < ramp then
		local dv = (fast - 1) * left / ramp
		return descent - left * (1 + dv / 2), 1 + dv
	end
	return rise + x * fast - ramp * (fast - slow) / 2, fast
end

-- The XZ footprint of a box seen from `p` (studs to its edge, 0 inside).
local function boxGap(b: HazardBox, p: Vector3): number
	local l = b.cframe:Inverse() * p
	local dx = math.max(math.abs(l.X) - b.size.X / 2, 0)
	local dz = math.max(math.abs(l.Z) - b.size.Z / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end
CatchLogic.boxGap = boxGap

-- Where the horizontal line from `p` along the unit `dir` enters and leaves a box's XZ footprint (studs),
-- nil when it misses or the box lies behind.
local function boxSpan(b: HazardBox, p: Vector3, dir: Vector3): (number?, number?)
	local inv = b.cframe:Inverse()
	local o = inv * p
	local d = inv:VectorToWorldSpace(dir)
	local tin, tout = -math.huge, math.huge
	for _, axis in { { o.X, d.X, b.size.X / 2 }, { o.Z, d.Z, b.size.Z / 2 } } do
		local q, v, h = axis[1], axis[2], axis[3]
		if math.abs(v) < 1e-9 then
			if math.abs(q) > h then
				return nil, nil
			end
		else
			local t1, t2 = (-h - q) / v, (h - q) / v
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tin, tout = math.max(tin, t1), math.min(tout, t2)
		end
	end
	if tout < math.max(tin, 0) then
		return nil, nil
	end
	return math.max(tin, 0), tout
end
CatchLogic.boxSpan = boxSpan

-- Whether the horizontal segment a -> b passes through a box's footprint grown by `pad`.
local function crosses(b: HazardBox, a: Vector3, c: Vector3, pad: number): boolean
	local d = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
	local len = d.Magnitude
	if len < 1e-6 then
		return boxGap(b, a) <= pad
	end
	local grown = { cframe = b.cframe, size = b.size + Vector3.new(2 * pad, 0, 2 * pad) }
	local tin = boxSpan(grown, a, d / len)
	return tin ~= nil and tin <= len
end

-- The lift is linear between the ramps. Split the rounded shoulders into two
-- chords each. At peak 14 the largest gap under the curve is 0.082 studs.
-- Above the body, use the shoulder tangents instead to cover the whole curve.
local liftEnd = CatchLogic.FLY_RISE - FLY_RAMP
local shoulder = CatchLogic.FLY_RISE - FLY_RAMP / 2
local ARC_KS =
	{ 0.08, liftEnd, shoulder, CatchLogic.FLY_RISE, 1 - CatchLogic.FLY_RISE, 1 - shoulder, 1 - liftEnd, 0.92 }
CatchLogic.ARC_KS = ARC_KS
local ARC_TOP_KS = { 0.08, shoulder, 1 - shoulder, 0.92 }
CatchLogic.ARC_TOP_KS = ARC_TOP_KS
CatchLogic.FLY_BODY_RAY = 1.5
CatchLogic.KNEE_RAY = 1 -- studs over the ground track: the lowest an arc ray runs (a runner's knee)

local function arcTop(from: Vector3, to: Vector3, peak: number, k: number): Vector3
	local h = math.min(1, (math.min(k, 1 - k) - FLY_RAMP / 2) / liftEnd)
	return from:Lerp(to, k) + Vector3.new(0, peak * h + CatchLogic.FLY_BODY_RAY, 0)
end

-- The flight decision (rev 173): from `r` (on its floor) over a span on `flee` or FLY_CONE either side, to
-- the farthest landing that passes every rule, with a player's side route that is worth it and fair; nil
-- when none passes (r.flyLog says why). Every spatial query counts towards FLY_QUERIES; at the cap it gives up.
local function tryFlight(r: Runner, tw: { [string]: number }, w: World, flee: Vector3, arch: string): Act?
	local log: FlyLog =
		{ emptyLines = 0, queries = 0, capped = false, why = "none", span = nil, lines = {}, tried = {} }
	r.flyLog = log
	local rayFn, roomFn = w.ray, w.room
	if not rayFn or not roomFn then
		log.why = "no queries"
		return nil
	end
	local probe, floorFn = w.probe, w.floor
	local groundFn = w.ground or w.floor
	local function spend(): boolean
		if log.queries >= CatchLogic.FLY_QUERIES then
			log.capped = true
			return false
		end
		log.queries += 1
		return true
	end
	-- the queries, each counted; past the cap each answers "blocked" (and the decision is dropped below)
	local function rayQ(from: Vector3, to: Vector3): (number?, unknown?)
		if not spend() then
			return 0, nil
		end
		return rayFn(from, to)
	end
	local function kneeQ(from: Vector3, dir: Vector3, range: number): number
		if not spend() then
			return 0
		end
		if probe then
			return (probe(from, dir, range))
		end
		local o = from + Vector3.new(0, 1, 0)
		local hit = rayFn(o, o + dir * range)
		return if hit then hit else range
	end
	local p = r.pos
	local y0 = p.Y
	local base = w.floorY or w.home.Y
	local function floorQ(x: number, z: number): number?
		if not spend() then
			return nil
		end
		return if floorFn then floorFn(x, z, y0 + CatchLogic.CLIMB + CatchLogic.SCAN_UP) else y0
	end
	local function groundQ(x: number, z: number): number?
		if not spend() then
			return nil
		end
		return if groundFn then groundFn(x, z, y0 + CatchLogic.CLIMB + CatchLogic.SCAN_UP) else y0
	end
	local function roomQ(centre: Vector3, size: Vector3): boolean
		if not spend() then
			return false
		end
		return roomFn(centre, size)
	end
	local hazards: { HazardBox } = w.hazards or {}
	local noLand: { HazardBox } = w.noLand or {}
	local secrets: { Vector3 } = w.secrets or {}
	local walk = CatchLogic.walkOf(w, arch)
	local owner = Vector3.new(w.owner.X, y0, w.owner.Z)
	local keep = CatchLogic.EDGE_KEEP * spaceOf(w)
	local tellRun = (tw.tell or 0.4) * (tw.tellMult or 0.3) * math.max(r.speed, 0)
	local maxRoute = CatchLogic.FLY_ROUTE_TIME * walk
	local farthest = math.min(
		CatchLogic.FLY_LAND_MAX,
		CatchLogic.FLY_AIR_MAX * (walk + CatchLogic.TRICK_OVER),
		(CatchLogic.FLY_AIR_MAX - CatchLogic.FLY_AIR_MIN) / CatchLogic.FLY_AIR_PER
	)
	local function noFloor(y: number?): boolean
		return y == nil or y < y0 - CatchLogic.FLY_DROP
	end

	-- The span on `dir`: { kind, front, back, top } in studs from p (top over y0), and `far`, how far on the
	-- line the landing may lie (the knee-high stretch from its far side to `far` is clear); nil when none.
	type Span = { key: unknown?, kind: string, front: number, back: number, top: number, far: number }
	local function findSpan(dir: Vector3): Span?
		-- Landing distances start at take-off, not at the obstacle. Looking back
		-- from beyond the furthest landing can mistake a second ridge for the
		-- trailing face of the one ahead. Keep room for the landing footprint.
		local reach = tellRun + farthest + CatchLogic.BODY
		local key: unknown? = nil
		local kind, front, back, top = nil :: string?, 0, 0, 0
		local free = kneeQ(p, dir, CatchLogic.FLY_AHEAD + CatchLogic.BODY)
		if free <= CatchLogic.FLY_AHEAD then
			-- something players collide with: a span when it rises more than FLY_SPAN_MIN (one ray just over it)
			front = free
			local up = Vector3.new(0, CatchLogic.FLY_PULL_UP, 0)
			local hit, obstacle = rayQ(p + up, p + up + dir * (front + 1.5))
			key = obstacle
			if hit == nil then
				log.why = "low"
				return nil
			end
			kind = "wall"
		else
			-- a hazard box (§4 Hazards), else a stretch with no floor a player stands on (a pit, a gap)
			for _, b in hazards do
				local tin, tout = boxSpan(b, p, dir)
				if tin and tout and tin <= CatchLogic.FLY_AHEAD and (kind == nil or tin < front) then
					key, kind, front, back = b, "hazard", tin, tout
					top = b.cframe.Position.Y + b.size.Y / 2 - y0
				end
			end
			if kind == nil then
				local step = CatchLogic.FLY_GAP_STEP
				local miss: number? = nil
				local t = 2
				local lastFloor = 0
				while true do
					local at = p + dir * t
					if noFloor(floorQ(at.X, at.Z)) then
						miss = t
						break
					end
					if t >= CatchLogic.FLY_AHEAD then
						break
					end
					lastFloor = t
					t = math.min(t + step, CatchLogic.FLY_AHEAD)
				end
				if not miss then
					log.emptyLines += 1
					log.why = "no span"
					return nil
				end
				-- its far edge: on in steps until there is floor again
				local hit: number? = nil
				local u = miss + step
				while u <= reach do
					local at = p + dir * u
					if not noFloor(floorQ(at.X, at.Z)) then
						hit = u
						break
					end
					u += step
				end
				if not hit then
					log.why = "no far side"
					return nil
				end
				-- both edges halved twice (to within step / 4) between a floor sample and a no-floor one
				local function edge(floorT: number, holeT: number): (number, number)
					for _ = 1, 2 do
						local m = (floorT + holeT) / 2
						local at = p + dir * m
						if noFloor(floorQ(at.X, at.Z)) then
							holeT = m
						else
							floorT = m
						end
					end
					return floorT, holeT
				end
				local fFloor, fHole = edge(lastFloor, miss)
				local bFloor, bHole = edge(hit :: number, (hit :: number) - step)
				-- the gap counts only where it surely runs FLY_GAP (between its no-floor samples); the arc and the
				-- landing use its outer bounds
				if bHole - fHole < CatchLogic.FLY_GAP then
					log.why = "short gap"
					return nil
				end
				front, back = fFloor, bFloor
				kind = "gap"
			end
		end
		-- nothing taller than FLY_SPAN_MAX on the line (one ray at that height)
		local hi = Vector3.new(0, CatchLogic.FLY_SPAN_MAX + SPAN_EPS, 0)
		local over = rayQ(p + hi, p + hi + dir * reach)
		local overAt = if over then over else math.huge
		if overAt <= math.max(front + 1.5, back) then
			log.why = "too tall"
			return nil
		end
		-- Keep the obstruction distance here. The landing limit below takes
		-- the body's clearance once, just as it does for a lower second wall.
		local far = math.min(reach, overAt)
		if kind == "wall" then
			-- Find clear space beyond this wall before looking back for its trailing face.
			-- Starting the reverse ray at the landing limit can hit another wall first.
			local clearFrom = front + CatchLogic.FLY_GAP_STEP
			local down = Vector3.new(0, hi.Y - 0.5, 0)
			while clearFrom < far do
				local at = p + dir * clearFrom + hi
				if rayQ(at, at - down) == nil then
					break
				end
				if log.capped then
					return nil
				end
				clearFrom += CatchLogic.FLY_GAP_STEP
			end
			if clearFrom >= far then
				log.why = "no far side"
				return nil
			end
			local from = p + dir * clearFrom
			local behind = kneeQ(from, -dir, clearFrom - front)
			back = math.max(clearFrom - behind, front + 0.2)
			-- its top: rays down from just over FLY_SPAN_MAX over its front and back
			local ks: { number } = { (back - front) / 2 }
			if back - front > 1 then
				ks = { 0.3, back - front - 0.3 }
			end
			top = CatchLogic.FLY_SPAN_MIN
			for _, d in ks do
				local at = p + dir * (front + d) + hi
				local hit = rayQ(at, at - down)
				if hit then
					top = math.max(top, hi.Y - hit)
				end
			end
		else
			-- A gap or hazard already has a far edge. A prop beyond it limits the landing
			-- instead of making the span wider.
			local clearFrom = back + 0.2
			if clearFrom >= far then
				log.why = "no far side"
				return nil
			end
		end
		-- Forward clearance above a walkable ledge. The landing and arc still
		-- check low props and the floor at their actual heights.
		local clearanceY = Vector3.new(0, CatchLogic.CLIMB + 0.1, 0)
		local clearStart = p + dir * (back + 0.2) + clearanceY
		local nextBlocker = rayQ(clearStart, p + dir * far + clearanceY)
		if nextBlocker then
			far = math.min(far, back + 0.2 + nextBlocker)
		end
		if front - tellRun < CatchLogic.BODY then
			log.why = "no run-up"
			return nil
		end
		return { key = key, kind = kind :: string, front = front, back = back, top = top, far = far }
	end

	-- a landing refused: why (and every landing tried, for the tests and the sim's reports)
	local function reject(line: number, length: number, why: string)
		log.why = why
		table.insert(log.tried, `{line}:{math.floor(length + 0.5)}:{why}`)
	end
	local routeCache: { [string]: boolean } = {}
	local lines = { flee, rotate(flee, CatchLogic.FLY_CONE), rotate(flee, -CatchLogic.FLY_CONE) }
	for li, dir in lines do
		local span = findSpan(dir)
		if not span then
			log.lines[li] = log.why
			continue
		end
		-- The 12-second landing rule alone permits three passes over one
		-- ridge at different points. Keep trying the other two approach lines.
		if span.key ~= nil and span.key == r.firstCrossing and span.key == r.secondCrossing then
			log.why = "repeat crossing"
			log.lines[li] = log.why
			continue
		end
		table.clear(routeCache)
		log.span = { kind = span.kind, front = span.front, back = span.back, top = span.top }
		local from = p + dir * tellRun
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local lo = math.max(CatchLogic.FLY_LAND_MIN, span.back - tellRun + CatchLogic.BODY + CatchLogic.VAULT_LAND_GAP)
		local hi = math.min(farthest, span.far - tellRun - CatchLogic.BODY)
		local f0, b0 = span.front - tellRun, span.back - tellRun
		local length = hi
		local tried = 0 -- landings that reached the queries (FLY_LAND_TRIES a line)
		while length >= lo - 1e-6 and tried < CatchLogic.FLY_LAND_TRIES do
			local L = length
			length = if length > lo + 1e-6 then math.max(lo, length - CatchLogic.FLY_LAND_STEP) else -math.huge
			local to0 = from + dir * L
			-- Vector3 rounds both endpoints to float32. At a limit, move half a
			-- millistud inside the interval and validate the stored distance again.
			local actual = hdist(from, to0)
			if actual > hi or actual < lo then
				local inset = math.min(0.0005, math.max(0, hi - lo) / 2)
				to0 = from + dir * (if actual > hi then hi - inset else lo + inset)
				actual = hdist(from, to0)
				if actual > hi or actual < lo then
					reject(li, L, "length")
					continue
				end
			end
			-- Keep the unrounded grid cursor for the next candidate. Otherwise
			-- a rounded-up centre can schedule itself again when its arc fails.
			local peak = CatchLogic.flyPeak(f0, b0, actual, span.top, 0)
			if peak > CatchLogic.FLY_PEAK then
				reject(li, L, "arc")
				-- A symmetric arc maximises the smaller clearance at the two faces when
				-- f0/L == 1 - b0/L. Try that point if both grid samples miss the ridge.
				local centred = f0 + b0
				if
					centred < L - 1e-6
					and centred > length + 1e-6
					and length >= lo
					and CatchLogic.flyPeak(f0, b0, length, span.top, 0) > CatchLogic.FLY_PEAK
				then
					length = centred
				end
				continue
			end
			if roomXZ(to0.X, to0.Z, area(w)) < keep then
				reject(li, L, "edge")
				continue
			end
			if
				r.flyFrom
				and r.flyAt
				and r.age - r.flyAt < CatchLogic.FLY_PING_FOR
				and hdist(to0, r.flyFrom) < CatchLogic.FLY_PING
			then
				reject(li, L, "ping-pong")
				continue
			end
			local bad = false
			for _, b in hazards do
				if boxGap(b, to0) < CatchLogic.FLY_HAZARD then
					bad = true
				end
			end
			for _, b in noLand do
				if boxGap(b, to0) < CatchLogic.BODY then
					bad = true
				end
			end
			for _, s in secrets do
				-- Exact planar projection, including between sample points.
				local along = math.clamp((s - from):Dot(dir), 0, L)
				if hdist(from + dir * along, s) < CatchLogic.FLY_SECRET then
					bad = true
					break
				end
			end
			if bad then
				reject(li, L, "hazard or secret")
				continue
			end
			local air = CatchLogic.flyAir(actual, walk)
			if air > CatchLogic.FLY_AIR_MAX then
				reject(li, L, "air")
				continue
			end
			local straight = hdist(owner, to0)
			if straight + CatchLogic.FLY_ROUTE_EXTRA > maxRoute then
				reject(li, L, "unfair")
				continue
			end
			-- a player's side route round the span, FLY_ROUTE studs off the flight line (nearest first, either
			-- side): to that offset level with the span's near side (A), along beside it to its far side (B), then
			-- to the landing. Its length bounds come first (no query): none short enough is unfair, none long
			-- enough is not worth it.
			local ways: { { a: Vector3, b: Vector3, key: string, len: number } } = {}
			local shortest, longest = math.huge, 0
			for _, off in CatchLogic.FLY_ROUTE do
				for _, sgn in { 1, -1 } do
					local wa = from + dir * f0 + side * (sgn * off)
					local wb = from + dir * b0 + side * (sgn * off)
					local len = hdist(owner, wa) + hdist(wa, wb) + hdist(wb, to0)
					shortest, longest = math.min(shortest, len), math.max(longest, len)
					table.insert(ways, {
						a = Vector3.new(wa.X, y0, wa.Z),
						b = Vector3.new(wb.X, y0, wb.Z),
						key = `{off}:{sgn}`,
						len = len,
					})
				end
			end
			if shortest > maxRoute then
				reject(li, L, "unfair")
				continue
			end
			if longest < straight + CatchLogic.FLY_ROUTE_EXTRA then
				reject(li, L, "not worth it")
				continue
			end
			tried += 1
			local to = to0
			-- Test the relatively cheap blockers first. Only sample the full floor
			-- of routes whose three legs all have clearance.
			local function supported(a0: Vector3, a1: Vector3): boolean
				local spanAt = w.floorSpan
				local legLength = hdist(a0, a1)
				local offset = 0
				while offset < legLength do
					local pt = a0:Lerp(a1, offset / legLength)
					if spanAt then
						if not spend() then
							return false
						end
						local run = spanAt(pt, a1, y0 + CatchLogic.CLIMB + CatchLogic.SCAN_UP)
						if not run then
							return false
						end
						offset += math.max(0, run)
					elseif noFloor(floorQ(pt.X, pt.Z)) then
						return false
					end
					-- Cross a seam once. Curved and sloped surfaces have no proven run.
					offset += 0.25
				end
				return true
			end
			local function leg(a0: Vector3, a1: Vector3): boolean
				for _, hb in hazards do
					if crosses(hb, a0, a1, CatchLogic.BODY) then
						return false
					end
				end
				local d = Vector3.new(a1.X - a0.X, 0, a1.Z - a0.Z)
				local len = d.Magnitude
				if len < 1e-3 then
					return true
				end
				local lo0 = Vector3.new(a0.X, y0, a0.Z)
				if kneeQ(lo0, d / len, len) < len - 1e-3 then
					return false
				end
				local head = Vector3.new(0, CatchLogic.FLY_HEAD, 0)
				return rayQ(lo0 + head, lo0 + d + head) == nil
			end
			-- When a trench spans the route, test its centre before spending knee and head rays.
			local function crossesGap(a0: Vector3, a1: Vector3): boolean
				if span.kind ~= "gap" then
					return false
				end
				local mid = (f0 + b0) * 0.5
				local pa = (a0 - from):Dot(dir)
				local pb = (a1 - from):Dot(dir)
				if (mid - pa) * (mid - pb) >= 0 then
					return false
				end
				local pt = a0:Lerp(a1, (mid - pa) / (pb - pa))
				return noFloor(floorQ(pt.X, pt.Z))
			end
			local found: { a: Vector3, b: Vector3, key: string, len: number }? = nil
			for _, way in ways do
				if way.len > maxRoute then
					continue -- longer than fair: the shortest clear way decides (unfair below if it is this one)
				end
				local ok = routeCache[way.key]
				if ok == nil then
					-- the leg beside the span first: an offset too near its end fails there at once
					ok = not crossesGap(way.a, way.b)
						and leg(way.a, way.b)
						and not noFloor(floorQ(way.a.X, way.a.Z))
						and not noFloor(floorQ(way.b.X, way.b.Z))
						and leg(owner, way.a)
					routeCache[way.key] = ok
				end
				if ok and leg(way.b, to) then
					found = way
					break
				end
			end
			if log.capped then
				log.why = "cap"
				return nil
			end
			if not found then
				reject(li, L, "no way round")
				continue
			end
			local route = found.len
			if route < straight + CatchLogic.FLY_ROUTE_EXTRA then
				reject(li, L, "not worth it")
				-- Save the final attempt for a length where this same detour
				-- could pay off. The actual legs still have to pass at that point.
				if tried == CatchLogic.FLY_LAND_TRIES - 1 then
					local fixed = route - hdist(found.b, to)
					while length > lo + 1e-6 do
						local candidate = from + dir * length
						local shorter = math.max(lo, length - CatchLogic.FLY_LAND_STEP)
						if
							fixed + hdist(found.b, candidate)
								>= hdist(owner, candidate) + CatchLogic.FLY_ROUTE_EXTRA
							or CatchLogic.flyPeak(f0, b0, shorter, span.top, 0) > CatchLogic.FLY_PEAK
						then
							break
						end
						length = shorter
					end
				end
				continue
			end
			-- walkable floor (never a drift, a prop, a roof or a ledge), then its room and the sky over it
			local y1 = groundQ(to0.X, to0.Z)
			if not y1 or y1 > base + CatchLogic.CLIMB + 1e-6 or y1 < y0 - CatchLogic.FLY_DROP then
				reject(li, L, "floor")
				continue
			end
			to = Vector3.new(to0.X, y1, to0.Z)
			peak = CatchLogic.flyPeak(f0, b0, actual, span.top, y0 - y1)
			local rise = math.max(0, y1 - y0)
			if peak + rise > CatchLogic.FLY_PEAK then
				reject(li, L, "arc")
				continue
			end
			local bottom, ceiling = y1 + 0.3, y0 + peak + rise + CatchLogic.FLY_OPEN
			local column = Vector3.new(2 * CatchLogic.BODY, ceiling - bottom, 2 * CatchLogic.BODY)
			if not roomQ(Vector3.new(to.X, (bottom + ceiling) / 2, to.Z), column) then
				reject(li, L, "room")
				continue
			end
			-- A known knee hit on the very same ray already rules out a straight walk.
			local startDelta = owner - p
			local onRay = math.abs(startDelta:Dot(side)) < 1e-5 and startDelta:Dot(dir) <= 0
			local supportedStraight = not (span.kind == "wall" and onRay) and not crossesGap(owner, to)
			if supportedStraight and leg(owner, to) and supported(owner, to) then
				reject(li, L, "straight open") -- (a capped query answers "blocked": never open)
				continue
			end
			-- the arc clears everything under it by FLY_CLEAR: rays along it that far below it (it keeps
			-- FLY_CLEAR + FLY_MARGIN over the span, so the rays never graze the span's own edge); and nothing
			-- hangs into its path: rays along it at the drawn body (FLY_BODY_RAY over the arc)
			local blocked = false
			for i = 1, #ARC_TOP_KS - 1 do
				local k0, k1 = ARC_TOP_KS[i], ARC_TOP_KS[i + 1]
				if rayQ(arcTop(from, to, peak, k0), arcTop(from, to, peak, k1)) then
					blocked = true
					break
				end
			end
			for i = 1, #ARC_KS - 1 do
				if blocked then
					break
				end
				local k0, k1 = ARC_KS[i], ARC_KS[i + 1]
				local drop = CatchLogic.FLY_CLEAR
				local h0 = math.max(CatchLogic.KNEE_RAY, peak * CatchLogic.flyShape(k0) - drop)
				local h1 = math.max(CatchLogic.KNEE_RAY, peak * CatchLogic.flyShape(k1) - drop)
				local pa = from:Lerp(to, k0) + Vector3.new(0, h0, 0)
				local pb = from:Lerp(to, k1) + Vector3.new(0, h1, 0)
				if rayQ(pa, pb) then
					blocked = true
					break
				end
			end
			if log.capped then
				log.why = "cap"
				return nil
			end
			if blocked then
				reject(li, L, "arc blocked")
				continue
			end
			-- Check the preferred route before committing. A gap vetoes this landing,
			-- even if another, more distant route might also work.
			if not (supported(owner, found.a) and supported(found.a, found.b) and supported(found.b, to)) then
				if log.capped then
					log.why = "cap"
					return nil
				end
				reject(li, L, "no floor")
				continue
			end
			local a = newAct("fly", "tell", tw.tell or 0.4, dir)
			a.start, a.from, a.to = p, Vector3.new(from.X, y0, from.Z), to
			a.height, a.air, a.top = peak, air, y0 + peak + rise
			a.glideDelay = CatchLogic.flyDelay(actual, walk, air)
			a.route, a.straight = route, straight
			a.crossing = span.key
			a.span = log.span
			log.why = "flight"
			log.lines[li] = "flight"
			return a
		end
		log.lines[li] = log.why
		if log.capped then
			log.why = "cap"
			log.lines[li] = "cap"
			return nil
		end
	end
	return nil
end
CatchLogic.tryFlight = tryFlight -- tests (rev 173: each rule of the decision)

-- Whether a flight is ready (rev 173): its twist on, no act under way, its interval over, under the cap and
-- not tired. While ready it heads for cover it can cross (flyPull).
local function flightReady(r: Runner, w: World): boolean
	local tw = Archetypes.TWISTS.flight
	return w.twist == "flight"
		and tw ~= nil
		and w.ray ~= nil
		and r.act == nil
		and r.twistCd <= 0
		and r.flights < (tw.cap or 3)
		and r.age < CatchLogic.TIRE_AFTER
end
CatchLogic.flightReady = flightReady

-- The pull towards cover (rev 173; DECISIONS "spec revision 173" default 10): a ready flight counts a line
-- blocked within its current ground scan by something taller than FLY_PULL_UP as open (its clearance the whole sense: past
-- the span it lands on open floor, which the decision checks), so it runs at cover it can fly over. At most
-- FLY_PULL_LINES such lines a tick (the nearest to running straight away from the owner), one ray each.
local function flyPull(r: Runner, w: World, away: Vector3, px: number, pz: number)
	table.clear(r.pull)
	local rayFn = w.ray
	if not rayFn then
		return
	end
	local picks: { number } = {}
	local flight = Archetypes.TWISTS.flight
	-- Until the next decision and its tell finish, a ridge is still solid.
	-- Avoid spending the two probes on cover already too close for a run-up.
	local runUp = CatchLogic.BODY + r.speed * (r.flyLook + flight.tell * flight.tellMult)
	for k = 1, DIRS do
		local c = clearance(r, k, px, pz)
		-- A clear ray can appear shorter one tick later only because the runner moved.
		-- It did not hit a blocker and must not use one of the two cover probes.
		if (r.clear[k] or r.sense) < r.sense and c >= runUp and DX[k] * away.X + DZ[k] * away.Z >= COVER_VIEW then
			table.insert(picks, k)
		end
	end
	table.sort(picks, function(a: number, b: number): boolean
		return DX[a] * away.X + DZ[a] * away.Z > DX[b] * away.X + DZ[b] * away.Z
	end)
	local up = Vector3.new(px, r.pos.Y + CatchLogic.FLY_PULL_UP, pz)
	for i = 1, math.min(#picks, CatchLogic.FLY_PULL_LINES) do
		local k = picks[i]
		local c = clearance(r, k, px, pz)
		r.pullRays += 1
		if rayFn(up, up + CatchLogic.COMPASS[k] * (c + 1)) then
			r.pull[k] = r.sense
		end
	end
end

-- A failed open-ground check can cost the entire crossing as the runner
-- travels past the ridge during retry. Save the first take-off opportunity
-- for confirmed cover, never extend the wait past one retry or chase a
-- second crossing back over the same ridge.
local function approachingCover(r: Runner, w: World): boolean
	local retry = Archetypes.TWISTS.flight.retry
	if r.flights > 0 or (r.flyHold and r.age >= r.flyHold) then
		return false
	end
	local approaching = false
	for k in r.pull do
		local c = clearance(r, k, r.pos.X, r.pos.Z)
		if c <= CatchLogic.FLY_AHEAD then
			return false
		end
		local along = r.heading:Dot(CatchLogic.COMPASS[k])
		if along > 0.7 and c < CatchLogic.FLY_AHEAD + r.speed * along * retry then
			approaching = true
		end
	end
	if not approaching then
		return false
	end
	local hazards: { HazardBox } = w.hazards or {}
	for _, b in hazards do
		if boxGap(b, r.pos) <= CatchLogic.FLY_AHEAD then
			return false
		end
	end
	r.flyHold = r.flyHold or r.age + retry
	return true
end

-- One step of a flight's carried stages: the tell (from where it began to its take-off, at tellMult of its
-- speed) and the air (along the arc). Returns nil while it carries the runner, else the seconds of this tick
-- it runs on for (touched down: the "land" stage steers). A tell whose twist was switched off meanwhile (kill
-- switch `flight`) ends there and it runs on as a plain Flyer; a flight in the air always lands as planned.
local function flyCarry(r: Runner, a: Act, w: World, dt: number, tw: { [string]: number }): number?
	r.hop = 0
	r.vanished = false
	r.heading = a.dir
	local start, from, to = a.start :: Vector3, a.from :: Vector3, a.to :: Vector3
	if a.stage == "tell" then
		if w.twist ~= "flight" then
			r.act = nil
			return dt
		end
		a.left -= dt
		local k = if a.dur > 0 then math.clamp(1 - a.left / a.dur, 0, 1) else 1
		r.pos = start:Lerp(from, k)
		r.speed = if a.dur > 0 then (from - start).Magnitude / a.dur else 0
		if a.left > 1e-6 then
			return nil
		end
		-- take-off: the rest of this tick is in the air
		local over = -a.left
		local air = a.air or 1
		a.stage, a.left, a.dur = "air", air - over, air
		r.flyFrom, r.flyAt = from, r.age
	elseif a.stage == "air" then
		a.left -= dt
	else
		return dt
	end
	r.speed = hdist(from, to) / math.max(a.dur, 1e-3)
	if a.left > 1e-6 then
		local along, rate = CatchLogic.flyProgress(1 - a.left / a.dur, a.glideDelay or 0)
		r.speed *= rate
		r.pos = CatchLogic.flyAt(from, to, a.height, along)
		return nil
	end
	-- touch-down: the landing stage (wings fold) at landMult, then it runs on
	local rest = math.clamp(-a.left, 0, dt)
	r.pos = to
	r.supported = to
	a.stage, a.left, a.dur = "land", (tw.landFor or 0.4) - rest, tw.landFor or 0.4
	table.clear(r.clear)
	return rest
end

-- One steering step: the runner is updated in place and returned. `rng` gives the wander and the
-- archetype's chance; `scores` (optional) receives the 16 compass scores of this tick.
function CatchLogic.steer(
	r: Runner,
	archetypeId: string,
	w: World,
	dt: number,
	rng: Random,
	scores: { number }?
): Runner
	dt = math.clamp(dt, 0, CatchLogic.MAX_STEP)
	local t = tuning(archetypeId)
	local speciesTwist = w.speciesTwist or w.twist
	local zigNear = t.zigNear or 12
	if speciesTwist ~= "flight" and speciesTwist ~= "stun" and t.zigEvery then
		zigNear = math.max(zigNear, 0.32 * t.speed * (w.speedMult or 1))
	end
	local W = CatchLogic.WEIGHTS
	local zone = w.speedMult or 1
	local rate = CatchLogic.trickRate(w)
	local probe = w.probe
	local space = spaceOf(w)
	r.sense = CatchLogic.SENSE * space
	r.started = nil
	r.blinked = false
	r.pullRays = 0 -- before the tell and air stages can return without steering
	-- trick clocks run down to at most one step below zero: the part of a step a trick was already
	-- allowed for carries into its next interval (`rearm`)
	r.cooldown = math.max(-dt, r.cooldown - dt)
	r.twistCd = math.max(-dt, r.twistCd - dt)
	r.vaultLook = math.max(0, r.vaultLook - dt)
	local bursting = r.trick > 0
	r.trick = math.max(0, r.trick - dt)
	if bursting and r.trick <= 0 then
		r.rest = t.burstRestFor or 0 -- rev 167: the sprint is spent; it catches its breath
	else
		r.rest = math.max(0, r.rest - dt)
	end
	-- the owner: where it is, how fast it closes in, where it will be
	local owner = w.owner
	local vel = Vector3.zero
	local last = r.ownerLast
	if last and dt > 0 then
		vel = Vector3.new(owner.X - last.X, 0, owner.Z - last.Z) / dt
		if vel.Magnitude > CatchLogic.OWNER_RUN_MAX then
			vel = Vector3.zero -- a respawn or a server move, not a run
		end
	end
	r.ownerLast = owner
	-- the memory of its turns (2026-12-05): last tick's turn added, fading over WIND_TAU
	local tiredFlyer = w.twist == "flight" and r.age >= CatchLogic.TIRE_AFTER
	local track = w.twist == "flight" or w.twist == "stun"
	if track then
		trackPath(r, w)
	elseif r.trackPos then
		-- The flight switch can change in mid-chase. A plain Flyer starts fresh.
		r.travel, r.trackPos = nil, nil
		r.rightArc, r.leftArc = 0, 0
	end
	local memory = if w.twist == "stun"
		then STUN_TURN_MEMORY
		elseif tiredFlyer then TIRED_FLYER_MEMORY
		else CatchLogic.WIND_TAU
	local windRef = r.windRef
	r.wind = r.wind * math.exp(-dt / memory) + (if windRef then angleTo(windRef, r.heading) else 0)
	r.windRef = r.heading
	local preferBend = tiredFlyer or ((w.twist == "flight" or w.twist == "stun") and math.abs(r.wind) > math.pi / 2)
	-- in the air, underground or out of sight: the act carries it
	local act = r.act
	local runDt = dt -- the part of this tick it runs on the ground for
	local landed = false -- a vault or a dig ended within this tick
	local touched = false -- rev 173: a flight touched down within this tick (its landing stage began)
	r.flyLook = math.max(0, r.flyLook - dt)
	if act and act.kind == "fly" and act.stage ~= "land" then
		-- rev 173: the tell and the air carry it (a tell switched off by the kill switch ends: it runs on)
		local rest = flyCarry(r, act, w, dt, Archetypes.TWISTS.flight)
		if not rest then
			r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
			r.age += dt
			r.phase += dt
			return r
		end
		runDt = rest
		touched = r.act ~= nil
	elseif act and carried(act) then
		local rest = carry(r, act, dt)
		if not rest then
			r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
			r.age += dt
			r.phase += dt
			return r
		end
		runDt = rest
		landed = act.kind ~= "blink"
	end
	if probe then
		sense(r, probe)
	end
	local onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
	local turnRate = math.rad(t.turn or 280) * (if onSlick then CatchLogic.SLICK else 1)
	r.onSlick = onSlick
	local ownerDist = hdist(r.pos, owner)
	local away = flat(r.pos - owner)
	local u = CatchLogic.urgency(ownerDist, space)
	-- wander: a slow drift of the preferred line, so an open run curves instead of going ruler-straight
	r.wander = math.clamp(r.wander * (1 - 0.6 * dt) + rng:NextNumber(-1, 1) * 2.2 * dt, -0.9, 0.9)
	local held = r.line or r.heading
	local wanderDir = rotate(held, r.wander)
	-- the lead never reaches past half the gap: an owner right behind must not read as one ahead
	local leadVec = vel * CatchLogic.LEAD
	if leadVec.Magnitude > ownerDist * 0.5 then
		leadVec = leadVec.Unit * ownerDist * 0.5
	end
	local lead = owner + leadVec
	local c: Ctx = {
		a = area(w),
		arch = archetypeId,
		px = r.pos.X,
		pz = r.pos.Z,
		hx = r.heading.X,
		hz = r.heading.Z,
		lx = held.X,
		lz = held.Z,
		wind = r.wind,
		swingSide = 0,
		wu = if tiredFlyer then 2 * CatchLogic.UNWIND else CatchLogic.UNWIND,
		deadEnd = 0,
		ox = lead.X,
		oz = lead.Z,
		po = hdist(r.pos, lead),
		others = w.others or {},
		flee = (t.flee or W.flee) * math.max(u, CatchLogic.MIN_FLEE),
		u = u,
		look = math.clamp(math.max(r.speed, 8) * 0.8, 6, CatchLogic.LOOK_MAX * space),
		sense = r.sense,
		pass = CatchLogic.PASS * space,
		ahead = CatchLogic.OWNER_AHEAD * space,
		wx = wanderDir.X,
		wz = wanderDir.Z,
		wo = t.open or W.open,
		wr = t.room or W.room,
		wk = t.keep or W.keep,
		ww = t.wander or W.wander,
	}
	-- rev 173: a ready flight heads for cover it can fly over (while the owner presses it)
	if u > 0 and flightReady(r, w) then
		flyPull(r, w, away, c.px, c.pz)
	elseif next(r.pull) ~= nil then
		table.clear(r.pull)
	end
	local desired, bestS = held, -math.huge
	-- The line it runs (2026-12-05). It holds the line straight (weaving a little with the wander) and
	-- steers off it only round something on it. It picks a new line when the held one is spent (less
	-- than CORNER of run left before the leash or zone edge), blocked for LINE_BLOCKED, or, once held
	-- LINE_MIN, when the owner is ahead on it or it closes in on them; the new one is picked from every
	-- direction at once (no pull towards the old line, no wander), so a corner is a sharp turn, a
	-- double back or a juke past the owner, never a slow bend round the leash.
	do
		local line = r.line
		local why: string? = nil
		local corner = CatchLogic.CORNER * math.max(r.speed, 4) + CatchLogic.BODY
		local clr = if line then clearanceAlong(r, line.X, line.Z, c.px, c.pz) else 0
		-- On a clear held line the weave below replaces the compass result.
		-- A vault can still compare scores and a flight can turn towards cover.
		-- Diagnostic callers asking for the full compass always get it.
		local clearLine = line ~= nil and clr >= math.min(c.look + CatchLogic.BODY, c.sense - 3)
		if scores or (line and (not clearLine or t.vaultEvery or next(r.pull) ~= nil)) then
			desired, bestS = choose(c, r, scores)
		end
		r.lineBlocked = if line and clr < CatchLogic.BODY + 1 then r.lineBlocked + dt else 0
		-- still turning onto a new line: its turn is under way (judging the line from the middle of the
		-- turn picked a second one and slid it along the edge)
		local turning = line ~= nil
			and r.lineAge < CatchLogic.LINE_MIN
			and math.abs(angleTo(r.heading, line)) > CatchLogic.TURNING
		local coverTurn = line ~= nil
			and r.lineAge >= CatchLogic.LINE_MIN
			and next(r.pull) ~= nil
			and r.pull[compassOf(desired)] ~= nil
			and math.abs(angleTo(line, desired)) > STEP_ANGLE * 0.5
		if not line then
			why = "new"
		elseif r.lineBlocked >= CatchLogic.LINE_BLOCKED then
			why = "blocked"
		elseif turning then
			why = nil
		elseif runXZ(c.px, c.pz, line.X, line.Z, c.a) < corner then
			why = "spent"
		elseif coverTurn then
			why = "cover"
		elseif u > 0 then
			-- where the owner will be lies ahead on the line within its hands' reach: at once within two
			-- PASS (it never runs on into them), once held LINE_MIN within two looks (an owner heading it
			-- off further ahead turned it every tick); or, once held LINE_MIN, running on along the line
			-- brings it closer to them
			local ax, az = c.ox - c.px, c.oz - c.pz
			local along = ax * line.X + az * line.Z
			local fx, fz = ax - line.X * along, az - line.Z * along
			local settled = r.lineAge >= CatchLogic.LINE_MIN
			local ahead = if settled then math.max(2 * c.look, c.ahead) else c.ahead
			local qx, qz = c.px + line.X * c.look - c.ox, c.pz + line.Z * c.look - c.oz
			if
				(along > 0 and along < ahead and fx * fx + fz * fz < c.pass * c.pass)
				or (settled and qx * qx + qz * qz < c.po * c.po)
			then
				why = "owner"
			end
		end
		-- Dry footing is optional. Never suppress an owner-avoidance turn if
		-- the sheet ahead has no dry alternative.
		if
			not why
			and line
			and not turning
			and r.age >= CatchLogic.TIRE_AFTER
			and w.slick
			and not onSlick
			and r.lineAge >= CatchLogic.LINE_MIN
			and r.age >= (r.footingRetry or 0)
			and w.slick(c.px + line.X * c.look, c.pz + line.Z * c.look)
		then
			why = "ice"
		end
		r.lineAge += dt
		r.lineWhy = why
		if why then
			-- the wander weaves about the line it holds and starts again at zero (a wander kept from one
			-- line to the next turned it round and round)
			local keep, weave = c.wk, c.ww
			c.wk, c.ww, c.deadEnd = 0, 0, 2 * corner
			-- Score the turn the runner can actually make. A blocked short
			-- turn that looks like an unwind can add most of another loop.
			-- Flyers swing wide. Stun runners also need to account for
			-- the reversal they made when turning to face the owner.
			if archetypeId == "flyer" or w.twist == "stun" then
				c.swingSide = forcedSide(r, turnRate, preferBend)
			end
			local candidate, value, dry =
				choose(c, r, scores, true, if r.age >= CatchLogic.TIRE_AFTER then w.slick else nil, tiredFlyer, track)
			c.wk, c.ww, c.deadEnd = keep, weave, 0
			if why == "ice" and not dry then
				-- No viable exit. Hold course instead of repeatedly restarting
				-- the turn while the sheet still fills the view.
				r.footingRetry = r.age + CatchLogic.LINE_MIN
				r.lineWhy = nil
			else
				desired, bestS = candidate, value
				startLine(r, desired)
			end
		end
		if not r.lineWhy and line and clearLine then
			-- nothing on the line ahead: straight along it, weaving a little (the bound stays clear of
			-- SENSE: half the rays are a tick old, and an empty one less the studs since reads as a prop)
			desired = rotate(line, r.wander * c.ww * CatchLogic.WEAVE)
		end
		-- else something stands on the line ahead: `desired` steers round it, pulled back to the line
	end
	local phase = r.phase + dt
	local boost = 1
	local accel, decel = CatchLogic.ACCEL * zone, CatchLogic.DECEL * zone
	if onSlick then
		-- R32: slick ice halves how fast it speeds up, slows down and turns
		accel *= CatchLogic.SLICK
		decel *= CatchLogic.SLICK
	end
	-- start a trick: the twist first (R27), then the archetype's escape style (rev 73), then a burst
	local twist = if w.twist then Archetypes.TWISTS[w.twist] else nil
	-- rev 173: a flight is pressed by an owner within their net radius + `near`; the others by `near` studs
	local twistNear = if twist and w.twist == "flight"
		then (w.reach or CatchLogic.netRadius(0)) + (twist.near or 3)
		else if twist then twist.near or 10 else 0
	if r.act == nil and twist and r.twistCd <= 0 and ownerDist <= twistNear then
		if w.twist == "flight" then
			-- rev 173: at most one decision every `retry` s, FLY_PER_TICK a server tick (w.decide), under the cap
			-- and before it tires; a decision that finds no landing looks again `retry` s later and it swoops
			if
				flightReady(r, w)
				and r.flyLook <= 1e-6
				and not approachingCover(r, w)
				and (w.decide == nil or w.decide())
			then
				r.flyHold = nil
				local a = tryFlight(r, twist, w, away, archetypeId)
				if a then
					r.act, r.twistCd, r.started = a, rearm(r.twistCd, twist.every or 7, rate), "flight"
					if r.flights == 0 then
						r.firstCrossing = a.crossing
					elseif r.flights == 1 then
						r.secondCrossing = a.crossing
					end
					r.flights += 1
					table.clear(r.pull)
					r.heading = a.dir -- it plants facing where it flies (the tell counts from the next tick)
					r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
					r.age += dt
					r.phase = phase
					return r
				end
				r.flyLook = twist.retry or 0.5
			end
		elseif w.twist == "dig" then
			local a = tryDig(r, twist, w, desired, rng)
			if a then
				r.act, r.twistCd, r.started = a, rearm(r.twistCd, twist.every or 5, rate), "dig"
				carry(r, a, runDt)
				r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
				r.age += dt
				r.phase = phase
				return r
			end
			r.twistCd = 0.3 -- no clear line now: look again shortly (not a twist)
		elseif w.twist == "slide" then
			local dur = if onSlick then twist.slick or 2 else twist.slideFor or 1
			r.act, r.started = newAct("slide", "slide", dur, r.heading), "slide"
			r.twistCd = rearm(r.twistCd, twist.every or 4, rate)
		end
	end
	-- Keep the short run-up we just reserved. A close owner's ordinary
	-- swoop would otherwise consume the whole take-off window.
	local liningUp = false
	local log = r.flyLog
	-- Only an empty scan can reserve the next window. A rejected span
	-- (height, detour, landing or budget) must leave the swoop available.
	local approach = r.flyLook > 0
		and r.flights == 0
		and next(r.pull) ~= nil
		and log
		and not log.capped
		and log.emptyLines == 3
	if approach then
		for k in r.pull do
			local along = r.heading:Dot(CatchLogic.COMPASS[k])
			local reach = CatchLogic.FLY_AHEAD + r.speed * r.flyLook * along
			if along > COVER_ALIGNMENT and clearance(r, k, c.px, c.pz) <= reach then
				liningUp = true
				break
			end
		end
	end
	local holding = liningUp or w.twist == "flight" and r.flyHold and r.age < r.flyHold and flightReady(r, w)
	if r.act == nil and r.cooldown <= 0 and not holding then
		if t.vaultEvery and r.vaultLook <= 0 then
			local a = tryVault(c, r, t, w, bestS, zone)
			if a then
				r.act, r.cooldown, r.started = a, rearm(r.cooldown, t.vaultEvery, rate), "vault"
				carry(r, a, runDt)
				r.onSlick = w.slick ~= nil and w.slick(r.pos.X, r.pos.Z)
				r.age += dt
				r.phase = phase
				return r
			end
		-- Allow one reaction window at cruising speed. In late zones a pursuer following
		-- the visible position can otherwise stay just outside a fixed eight-stud trigger.
		elseif t.zigEvery and ownerDist < zigNear then
			-- the cuts are about the line it flees along (2026-12-05: the line it holds, while that runs
			-- away from the owner; cuts about the owner's bearing turned with an owner cutting inside)
			local line = r.line
			local axis = if line and line:Dot(away) > 0 then line else away
			-- the first cut goes to the side that scores better (a little chance on top)
			local ang = math.rad(t.zigAngle or 55)
			local la, lb = rotate(axis, ang), rotate(axis, -ang)
			local ca, cb = clearanceAlong(r, la.X, la.Z, c.px, c.pz), clearanceAlong(r, lb.X, lb.Z, c.px, c.pz)
			local sa = score(c, la.X, la.Z, ca, ca / c.sense) + rng:NextNumber(0, 0.3)
			local sb = score(c, lb.X, lb.Z, cb, cb / c.sense) + rng:NextNumber(0, 0.3)
			local a = newAct("zig", "tell", t.zigTell or 0.2, axis)
			-- the whole zigzag fits inside the leash and the zone, every cut (2026-12-05: by the leash
			-- edge the third cut, outwards, failed, so each zigzag ended off its line, bent the same
			-- way, and the Zigzagger ran round the edge); an odd zigzag ends on the side it began, so
			-- with room both ways, after turning one way lately it begins on the other
			local cuts = t.zigCuts or 3
			-- (rev 167: each cut runs zigFor at its dash, as zigTell plans it)
			local run = (t.zigFor or 0.4) * CatchLogic.dashSpeed(CatchLogic.walkOf(w, archetypeId), t.zigOver, r.age)
			local function fits(sd: number): boolean
				local p = r.pos
				for k = 1, cuts do
					p += rotate(axis, (if k % 2 == 1 then sd else -sd) * ang) * run
					if CatchLogic.room(p, w) < CatchLogic.BODY then
						return false
					end
				end
				return true
			end
			local fa, fb = fits(1), fits(-1)
			local side = if sa >= sb then 1 else -1
			if math.abs(r.wind) > math.rad(30) then
				side = if r.wind > 0 then -1 else 1
			end
			if not (fa and fb) then
				side = if fa then 1 else -1
			end
			a.cuts, a.side, a.axis = cuts, side, axis
			if (fa or fb) and zigTell(c, r, t, a, axis, w) then
				r.act, r.cooldown, r.started = a, rearm(r.cooldown, t.zigEvery, rate), "zig"
			end
		elseif t.blinkEvery and ownerDist < (t.blinkNear or 14) then
			local a = tryBlink(r, t, w, desired)
			if a then
				r.act, r.cooldown, r.started = a, rearm(r.cooldown, t.blinkEvery, rate), "blink"
				r.heading = a.dir -- it faces its mark while it shimmers
			else
				r.cooldown = CatchLogic.BLINK_RETRY -- no felt blink fits now: look again shortly (rev 167)
			end
		end
	end
	-- sprinter (and rev 167 the Heavy's charge): a burst when the owner gets close, a dash burstOver over
	-- the zone's walk for burstFor s (rev 40 held it at the walk, where in Birch it gained nothing)
	local walk = CatchLogic.walkOf(w, archetypeId)
	local dash: number? = nil -- this tick's dash speed (rev 167): a burst or a cut, over the walk
	if
		t.burstOver
		and r.act == nil
		and r.trick <= 0
		and r.rest <= 0
		and r.cooldown <= 0
		and ownerDist < (t.burstNear or 11)
	then
		local duration = if speciesTwist == "stun" then t.stunBurstFor or t.burstFor else t.burstFor
		r.trick, r.cooldown, r.started = duration, rearm(r.cooldown, t.burstEvery, rate), "burst"
	end
	if t.burstOver and r.trick > 0 and r.act == nil then
		local over = if speciesTwist == "stun" then t.stunBurstOver or t.burstOver else t.burstOver
		dash = CatchLogic.dashSpeed(walk, over, r.age)
	elseif r.rest > 0 then
		-- rev 167: after a sprint it runs at burstRest of its speed for burstRestFor s, so the owner wins back
		-- what the sprint took (in Birch a runner's 15 against the owner's 16 never gave it back)
		boost *= t.burstRest or 1
	end
	-- the act under way: its stage steers this tick. Tells count time from the tick after the one
	-- they start on, so a tell of 0.2 s shows for two whole ticks before the cut or the blink.
	local a = r.act
	if a and a.kind == "zig" then
		if r.started ~= "zig" then
			a.left -= dt
		end
		if a.left <= 1e-6 then
			if a.stage == "tell" then
				a.stage, a.left, a.dur = "cut", t.zigFor or 0.4, t.zigFor or 0.4
				r.heading = a.dir -- the cut: sharp, no curve
			else
				a.cuts -= 1
				a.side = -a.side
				if a.cuts <= 0 or not zigTell(c, r, t, a, a.axis or away, w, true) then
					r.act = nil
				end
			end
		end
		if r.act == a and a.stage == "tell" then
			-- the tell: it plants and leans into the coming cut, holding its line
			desired = r.heading
			boost *= CatchLogic.ZIG_TELL_SPEED
		elseif r.act == a then
			desired = a.dir
			dash = CatchLogic.dashSpeed(walk, t.zigOver, r.age) -- rev 167: the cut is a dash
			turnRate *= 3
		end
	elseif a and a.kind == "blink" then
		if r.started ~= "blink" then
			a.left -= dt
		end
		desired = a.dir
		boost *= CatchLogic.BLINK_TELL_SPEED
		if a.left <= 1e-6 then
			if blinkClear(r, a, w, t) then
				-- the blink: gone from here, waiting on its mark (ring and clocks paused), and right after it
				-- shows it still stands still for the hiding (rev 167: no longer held to the walk's average)
				r.pos = a.to :: Vector3
				r.supported = r.pos -- the mark was settled on walkable floor (tryBlink)
				r.blinked = true
				r.vanished = true
				a.stage, a.left, a.dur = "hide", t.blinkHide or 0.25, t.blinkHide or 0.25
				r.hop = 0
				r.age += dt
				r.phase = phase
				table.clear(r.clear)
				return r
			end
			r.act = nil -- the line closed while it shimmered: it runs on
		end
	elseif a and a.kind == "fly" then
		-- rev 173: touched down: it folds its wings and runs on at landMult for landFor s
		local fly = Archetypes.TWISTS.flight
		if not touched then
			a.left -= dt
		end
		boost *= fly.landMult or 0.5
		if a.left <= 1e-6 then
			r.act = nil
		end
	elseif a and a.kind == "slide" and twist then
		a.left -= dt
		if a.stage == "slide" then
			-- on its belly: straight on, turning at a third of its rate
			boost *= twist.mult or 1.3
			turnRate *= twist.turn or 1 / 3
			if a.left <= 1e-6 then
				a.stage, a.left, a.dur = "rise", twist.rise or 0.4, twist.rise or 0.4
			end
		else
			boost *= twist.riseMult or 0.6
			if a.left <= 1e-6 then
				r.act = nil
			end
		end
	end
	-- bounding gait: faster in the air, slower on landing, never a pause
	local hop = 0
	if t.hopEvery then
		local k = (phase % t.hopEvery) / t.hopEvery
		hop = (t.hopHeight or 1.5) * math.sin(math.pi * k)
		boost *= 1 - (t.bound or 0.3) * math.cos(2 * math.pi * k)
	end
	-- flutter: a gentle bob just above the ground (drawn only)
	if t.bob then
		hop = t.bob * (0.5 + 0.5 * math.sin(2 * math.pi * phase / (t.bobEvery or 0.9)))
	end
	-- turn at a limited rate
	local turn = angleTo(r.heading, desired)
	local pin = r.hairpinTo
	if pin and math.abs(angleTo(pin, desired)) > CatchLogic.TURNING then
		r.hairpin = 0 -- it wants another line now: that turn is judged afresh
	end
	if math.abs(turn) > CatchLogic.HAIRPIN then
		-- a hairpin keeps the way round it began (near half a turn the short way flips from tick to tick:
		-- it swayed on the spot, 2026-12-05). It swings out about two turn radii to the side it turns
		-- through: with a wall or a prop on that side it goes the other way round (a sharp new line swung
		-- it into the wall it ran along).
		local side = r.hairpin
		if side == 0 then
			side = forcedSide(r, turnRate, preferBend)
			if side == 0 then
				side = math.sign(turn)
			end
			r.hairpin, r.hairpinTo = side, desired
		end
		if turn * side < 0 then
			turn += side * 2 * math.pi
		end
	else
		r.hairpin, r.hairpinTo = 0, nil
	end
	local maxTurn = turnRate * dt
	local heading = if math.abs(turn) <= maxTurn then desired else rotate(r.heading, math.sign(turn) * maxTurn)
	-- speed: towards the target with limited acceleration, a little slower into sharp turns
	local target = if dash then dash else CatchLogic.speed(archetypeId, r.age, ownerDist, zone, space) * boost
	if r.flights == 0 and r.act == nil and r.flyLook > 0 then
		-- Arrive with room left for the tell. Both probes share one pace
		-- floor, even when adjacent lines hit the same ridge.
		local minimum = target * COVER_MIN_PACE
		local flight = Archetypes.TWISTS.flight
		for k in r.pull do
			local along = heading:Dot(CatchLogic.COMPASS[k])
			if along > COVER_ALIGNMENT then
				local free = clearance(r, k, c.px, c.pz)
				local window = r.flyLook * along + flight.tell * flight.tellMult
				target = math.min(target, math.max(minimum, (free - COVER_RUN_UP) / window))
			end
		end
	end
	-- A breather already slows the runner. Do not stack a hairpin
	-- on top of it below half its current (zone/tired) running pace.
	local turnScale = 1 - 0.25 * math.clamp(math.abs(turn) / math.pi, 0, 1)
	if r.rest > 0 and t.burstRest and not dash and not r.act then
		turnScale = math.max(turnScale, math.min(1, 0.505 / t.burstRest))
	end
	target *= turnScale
	local speed = r.speed
	if touched then
		speed = target -- rev 173: down from the air, it runs on at landMult of its speed (wings folding)
	elseif (r.age <= 0 and speed <= 0) or landed then
		-- out of the block, or up from a dig or down from a vault: it bolts on at least at START of
		-- its target (a dig at the release used to come up at 0, gate 2026-12-05)
		speed = math.max(speed, target * CatchLogic.START)
	end
	speed = math.max(0, speed + math.clamp(target - speed, -decel * dt, accel * dt))
	if dash and not onSlick then
		-- rev 167: a dash springs off at once (a cut ramping up from its plant's 0.55, or a sprint from its
		-- run, at the zone's acceleration spent much of the dash getting up to speed); on slick ice it
		-- ramps at half the rate (R32)
		speed = math.max(speed, target)
	end
	-- rev 40: slides, bounds and its run never beat the zone's walk speed; rev 167: a dash (a burst or a
	-- cut) runs over it while it lasts, never more than TRICK_OVER (dashSpeed)
	local ceiling = w.maxSpeed
	if ceiling then
		speed = math.min(speed, if dash then math.max(ceiling, dash) else ceiling)
	end
	local from = r.pos
	local step = speed * runDt
	local pos
	local meant = heading
	pos, heading = stepTo(from, heading, step, probe, w)
	if r.hairpin ~= 0 and math.abs(angleTo(meant, heading)) > CatchLogic.SLID then
		r.hairpin = 0 -- it slid along something on the side it turns through: the turn is judged afresh
	end
	if step > 0.3 and hdist(pos, from) < 0.25 * step then
		-- wedged (a prop ahead, a prop or the edge beside it): the first line round its wish that moves
		for _, off in UNSTICK do
			local p, h = stepTo(from, rotate(desired, off), step, probe, w)
			if hdist(p, from) >= 0.5 * step then
				pos, heading = p, h
				break
			end
		end
	end
	local y = settle(w, pos.X, pos.Z, from.Y)
	local settled = y ~= nil
	if not y then
		-- higher ground ahead (a ledge it cannot walk up) or no floor (an edge): go round it, sideways
		-- first; when every line fails it stays where it stood
		local tried = heading
		y = from.Y
		pos, heading = from, rotate(tried, math.pi / 2)
		for _, off in DETOUR do
			local p, h = stepTo(from, rotate(tried, off), step, probe, w)
			local gy = settle(w, p.X, p.Z, from.Y)
			if gy then
				pos, heading, y, settled = p, h, gy, true
				break
			end
		end
	end
	local travel = r.travel
	local skating = w.slick ~= nil and r.age >= CatchLogic.TIRE_AFTER
	-- The tired flyer already scored a dry turn in the ice field.
	-- A late detour can put its owner straight back onto the sheet.
	local keepFooting = skating and (onSlick or tiredFlyer)
	if track and travel and not keepFooting and (not r.act or (r.act.kind == "fly" and not touched)) then
		local p, h = breakArc(r, w, c, travel, pos, step, maxTurn, speed / turnRate, skating)
		if p and h then
			pos, heading, y, settled = p, h, p.Y, true
		end
	end
	pos = Vector3.new(pos.X, y :: number, pos.Z)
	if settled then
		r.supported = pos
	end
	r.pos = pos
	r.heading = heading
	r.speed = speed
	r.age += dt
	r.phase = phase
	r.vanished = false
	r.hop = hop
	return r
end

return CatchLogic
