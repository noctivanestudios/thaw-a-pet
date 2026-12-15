--!strict
-- Pet animation (ANM-01, GAME_SPEC §7 Pet animation, §13 budget; owner: "simple animations:
-- quadrupeds: leg movement and head bobbing; birds: wing flaps and hopping; flying creatures: smooth
-- levitation; slimes: squash and stretch when jumping; snakes: wave-like movement; heavy creatures:
-- slow swaying and heavy steps"). Pure: families, clocks, poses and the part CFrames they give, for the
-- client animator (Controllers/PetAnimController), the specs (tests/PetAnim.spec) and the cost probe
-- (tools/sim/pet_anim_probe). No Instances, no services, no animation assets.
--
-- Families (§7): bird plans are bird; any other Flyer archetype is flyer; a huge quad, sitter or lizard
-- is heavy; then the plan table (PLAN_FAMILY). A pet's rig (Logic/PetRig) names its groups; each update
-- turns them about their pivots:
--   quadruped  legs swing in diagonal pairs (tripods for six), the head nods once per step, the tail
--              wags, the body rises a little mid-stride; idle: breathing, an occasional head tilt
--   bird       small hops with wing flaps in short bursts (a long-legged crane walks); idle: head turns
--              and a wing shuffle
--   flyer      levitation bob over a hover, wings beat (faster with speed); idle: a slower bob
--   slime      squash and stretch on each hop (up x1.25 tall and x0.9 wide, landing x0.8 and x1.12, the
--              volume kept); idle: a slow pulse
--   snake      a side-to-side wave down the segments, the head following; idle: a slow wave, head up
--   heavy      slow side sway, slow steps with a small body dip on each; idle: slow breathing
--   swimmer    the flyer's float plus a tail and fin wave; idle: a slower float
-- Rates scale with ground speed over body length (clamped); below IDLE_SPEED the idle plays, blended
-- so nothing pops. Low effects or Reduced Motion: only a body bob of at most LOW_BOB studs. `react`
-- starts the happy reaction (two hops or a bounce, fast wag, flaps).
--
-- A part's world CFrame is pivot * base * upper * offset[group] * rest, where `base` (hops, hover)
-- moves the whole pet, `upper` (bob, sway, breathing) everything but planted legs, and the group
-- offset turns the group about its pivot. Legs lift by a table (PetRig) so a foot never sinks.

local Shared = script.Parent.Parent
local Archetypes = require(Shared.Config.Archetypes)
local FollowRest = require(script.Parent.FollowRest)
local PetRig = require(script.Parent.PetRig)

type Rig = PetRig.Rig
type Group = PetRig.Group

local PetAnim = {}

export type Family = "quadruped" | "bird" | "flyer" | "slime" | "snake" | "heavy" | "swimmer"
export type Context = "follower" | "exhibit" | "runner" | "view"
export type Mode = "move" | "hold" | "slide"

PetAnim.FAMILIES = { "quadruped", "bird", "flyer", "slime", "snake", "heavy", "swimmer" } :: { Family }

-- §7 "Plans to families" (step 4): the plan's own family
PetAnim.PLAN_FAMILY = {
	quad = "quadruped",
	sitter = "quadruped",
	lizard = "quadruped",
	turtle = "heavy",
	serpent = "snake",
	insect = "quadruped",
	bird = "bird",
	fish = "swimmer",
	whale = "heavy",
	frog = "slime",
	owl = "bird",
	crab = "quadruped",
	seal = "heavy", -- grounded belly slide, articulated head and flippers
	blob = "slime",
	penguin = "bird",
	star = "slime",
	jelly = "slime",
	snail = "slime",
	seahorse = "swimmer",
	octopus = "swimmer",
	ray = "swimmer",
	bat = "flyer",
	wyvern = "flyer",
	hydra = "heavy",
	crane = "bird",
	-- spec rev 148 (§7, docs/notes/BESTIARY-148.md §5.3): the four new plans; the spirit is a legless
	-- floater with the flyer's bob (R28's 1.6-stud limit holds)
	object = "slime",
	golem = "heavy",
	plant = "slime",
	spirit = "flyer",
	heroine = "flyer",
} :: { [string]: Family }
-- step 1: always bird
PetAnim.BIRD_PLANS = { bird = true, owl = true, penguin = true, crane = true } :: { [string]: boolean }
-- step 3: these plans in the huge size class are heavy
PetAnim.HEAVY_PLANS = { quad = true, sitter = true, lizard = true } :: { [string]: boolean }
PetAnim.HEAVY_CLASS = "huge"
-- crabs walk without a head bob (§7 table)
PetAnim.NO_HEAD_BOB = { crab = true } :: { [string]: boolean }

-- The family of a species record (Config/Pets: id, plan, sizeClass); nil for a plan missing from the
-- table (the spec fails on it).
function PetAnim.familyOf(sp: { id: string, plan: string, sizeClass: string? }): Family?
	if PetAnim.BIRD_PLANS[sp.plan] then
		return "bird"
	end
	if Archetypes.forSpecies(sp) == "flyer" then
		return "flyer"
	end
	if PetAnim.HEAVY_PLANS[sp.plan] and sp.sizeClass == PetAnim.HEAVY_CLASS then
		return "heavy"
	end
	return PetAnim.PLAN_FAMILY[sp.plan]
end

-- Numbers ----------------------------------------------------------------------------------------------

PetAnim.IDLE_SPEED = 0.5 -- studs/s: below this the idle plays (§7)
PetAnim.BLEND_RATE = 6 -- 1/s: moving <-> idle blend
PetAnim.HOLD_RATE = 5 -- 1/s: how fast motion fades out on hold (a runner dug in or freezing)
PetAnim.SLIDE_TIME = 0.2 -- seconds into and out of the belly slide (a runner's slide or vault), eased
PetAnim.WAG_HZ = { idle = 0.7, move = 1.6, happy = 3.5 } -- tail wags per second (happy: extra over the reaction)
PetAnim.FLOAT_HZ = { flyer = { 0.55, 1.1 }, swimmer = { 0.35, 0.6 } } :: { [string]: { number } } -- idle, moving
PetAnim.LOW_BOB = 0.05 -- studs: the only motion left with Low effects or Reduced Motion
PetAnim.LOW_HZ = 0.5
PetAnim.HAPPY_TIME = 1.0 -- seconds of the happy reaction
PetAnim.LIFT_MAX = 1.6 -- studs above the floor (R28)
PetAnim.FOLLOW_HOP = 0.3 -- FollowerController's own walking hop, reserved under LIFT_MAX
PetAnim.RUNNER_LIFT = 1.5 -- a Flyer runner's server lift and bob (1.1 + 0.4), reserved under LIFT_MAX

-- cycles per second: base + k * speed / length, clamped (length in studs); idle: the idle clock
export type Rate = { base: number, k: number, min: number, max: number, idle: number }
PetAnim.RATE = {
	quadruped = { base = 0, k = 0.8, min = 1.0, max = 4.5, idle = 0.3 },
	heavy = { base = 0, k = 0.55, min = 0.55, max = 1.6, idle = 0.22 },
	bird = { base = 0, k = 0.55, min = 1.4, max = 3.2, idle = 0.3 },
	flyer = { base = 2.0, k = 0.5, min = 2.0, max = 5.5, idle = 1.4 },
	slime = { base = 0, k = 0.45, min = 1.1, max = 2.4, idle = 0.5 },
	snake = { base = 0, k = 0.45, min = 0.6, max = 2.2, idle = 0.35 },
	swimmer = { base = 0.8, k = 0.45, min = 0.8, max = 3.0, idle = 0.45 },
} :: { [string]: Rate }

local rad = math.rad

-- swing amplitudes (radians) and lengths (share of the pet's height unless noted)
PetAnim.AMP = {
	leg = rad(26),
	legHeavy = rad(14),
	legCrab = rad(16),
	legInsect = rad(18),
	legBird = rad(20),
	stepLift = 0.14, -- share of the leg's length a swinging foot rises
	footLift = 0.05, -- a flat foot's rise
	footSlide = 0.04, -- ... and its slide forwards and back
	slide = rad(40), -- a runner's belly slide: front legs forward, hind legs back
	bob = 0.035, -- quadruped body rise mid-stride
	breath = 0.012,
	nod = rad(5),
	nodHeavy = rad(3),
	tilt = rad(9),
	look = rad(28), -- a bird's idle head turn
	snakeHead = rad(8), -- a snake's raised head at rest
	tail = rad(16),
	tailIdle = rad(8),
	tailHappy = rad(28),
	tailGrow = 0.25, -- each link further out swings this much more
	tailLag = 0.7, -- radians of phase per link
	wing = rad(50), -- the most a wing opens from rest
	wingDown = rad(10), -- a spread wing's down-stroke below rest
	wingShuffle = rad(12),
	dragonWing = rad(23),
	fin = rad(20),
	finIdle = rad(9),
	arm = rad(14),
	sway = rad(2.5),
	dip = 0.03,
	waddle = rad(7),
	hop = 0.14, -- a bird's hop, share of height ...
	hopMax = 0.4, -- ... at most (studs)
	slimeHop = 0.15, -- studs per stud of height, plus SLIME_HOP_BASE
	slimeHopBase = 0.25,
	slimeHopMax = 0.7,
	pulse = 0.04,
	snakeWave = 0.2, -- lateral share of a segment's width at the tail end
	snakeYaw = rad(14),
	snakeLag = 0.8,
	swimYaw = rad(4),
	happyHop = 0.08, -- studs per stud of height, plus HAPPY_HOP_BASE, at most HAPPY_HOP_MAX
	happyHopBase = 0.2,
	happyHopMax = 0.5,
}

-- hover over the floor (studs) for flyers and swimmers by context; a runner flies on the server's lift
-- Studio G4 O3 (2026-12-10): on show a flyer rose 0.1-0.3 studs over its pedestal and a swimmer 0.08-0.2;
-- ANM-01-AC4 allows 0.1. On a pedestal it hovers 0.02 and its bob stops EXHIBIT_SWAY short of
-- EXHIBIT_RISE (room for its own limbs' sway: an octopus's arms lift its lowest point 0.005), so a flyer
-- or a swimmer bobs 0.065 and still floats, slowly, within the limit.
PetAnim.HOVER = {
	flyer = { follower = 0.45, exhibit = 0.02, runner = 0, view = 0.15 },
	swimmer = { follower = 0.3, exhibit = 0.02, runner = 0, view = 0.12 },
} :: { [string]: { [string]: number } }
PetAnim.FLOAT_BOB = { flyer = 0.2, swimmer = 0.12 } :: { [string]: number }
PetAnim.EXHIBIT_RISE = 0.1 -- studs: the most an exhibit pet's float lifts it over its pedestal (ANM-01-AC4)
PetAnim.EXHIBIT_SWAY = 0.015

-- Runner states (the PetRunner part's `State`, Logic/CatchLogic.state, rev 73): how the pet moves in
-- each; anything else runs (running, tired, rise, the blink and cut tells, cut, vanished)
PetAnim.STATE_MODE = {
	freezing = "hold", -- the ice grows round it: the motion fades to the static pose
	dig = "hold", -- underground
	stunTell = "hold", -- CAT-06: plant while charging the lane
	vault = "slide", -- the leap: front legs reach forward, hind legs back
	slide = "slide", -- the belly slide
	land = "slide", -- spec rev 173: a flight touches down, wings folding (the tell and the air beat them: move)
} :: { [string]: Mode }

-- Drawing budget (§7 Cost, §13)
PetAnim.FULL_MAX = 24 -- pets animated every frame ...
PetAnim.FULL_DIST = 60 -- ... the nearest within this many studs of the camera
PetAnim.SLOW_DIST = 120 -- the rest within this distance at SLOW_DT; none beyond (the follower cull)
PetAnim.SLOW_DT = 0.1
PetAnim.PART_BUDGET = 960 -- parts written every frame at most (24 pets of 40 parts); the rest wait

-- Keep a fixed phase per rig. An accumulator reset to zero synchronizes all slow rigs
-- after a long frame or a simultaneous demotion from full rate. Distribute successive
-- registrations around the cycle, independently of the gameplay random stream.
function PetAnim.nextPhase(phase: number): number
	return (phase + 0.61803398875 * PetAnim.SLOW_DT) % PetAnim.SLOW_DT
end

-- One update at most on a stalled frame. Pose time is the actual time since the last write.
function PetAnim.slowDue(previous: number, now: number, phase: number): boolean
	return math.floor((now + phase) / PetAnim.SLOW_DT) > math.floor((previous + phase) / PetAnim.SLOW_DT)
end

-- Families and rates ---------------------------------------------------------------------------------

-- Seconds between a bird's bursts of wing flaps at `speed` studs/s (shorter when it goes faster).
function PetAnim.burst(speed: number): number
	return math.clamp(1.4 - 0.03 * speed, 0.6, 1.4)
end
PetAnim.FLAPS = 3 -- flaps in a burst ...
PetAnim.FLAP_TIME = 0.45 -- ... over this many seconds
local GLIDE_HZ = 1.25 -- eight samples per beat at the distant 10 Hz update rate

-- Update rate limits (the SLOW_DT tier runs at 10 Hz): a clock advances at most CYCLE_CAP cycles per
-- update, and a motion faster than its clock (a nod twice per step, a burst of flaps, a happy flutter)
-- fades out as it nears KEEP_TO cycles per update, so a far pet steps slower instead of strobing.
PetAnim.CYCLE_CAP = 0.35
PetAnim.KEEP_FROM = 0.25
PetAnim.KEEP_TO = 0.4

-- 1 for a motion of `hz` cycles per second that updates every `dt` seconds draw smoothly, easing to 0 as
-- it nears KEEP_TO cycles per update.
function PetAnim.keep(hz: number, dt: number): number
	local c = hz * dt
	if c <= PetAnim.KEEP_FROM then
		return 1
	end
	return math.clamp((PetAnim.KEEP_TO - c) / (PetAnim.KEEP_TO - PetAnim.KEEP_FROM), 0, 1)
end

-- Cycles per second of the family's main motion (steps, hops, beats, waves) at `speed` studs/s for a
-- pet `length` studs long.
function PetAnim.rate(family: string, speed: number, length: number): number
	local r = PetAnim.RATE[family] or PetAnim.RATE.quadruped
	local s = if speed == speed and speed > 0 then math.min(speed, 200) else 0
	return math.clamp(r.base + r.k * s / math.max(length, 0.5), r.min, r.max)
end

-- State -------------------------------------------------------------------------------------------------

export type State = {
	t: number, -- seconds since the pet was first seen
	phase: number, -- main cycle (radians)
	laps: number, -- main cycles done (a penguin's waddle changes side every hop)
	move: number, -- 0 idle .. 1 moving (blended)
	speed: number,
	seed: number, -- 0..1, desyncs pets
	happy: number, -- seconds left of the happy reaction
	amp: number, -- 1, fading to 0 on hold
	slide: number, -- 0 .. 1 into the belly slide (a ramp; the pose eases it)
	-- clocks whose rate changes with the blends, integrated (a rate times the time since the pet was
	-- first seen jumped by a whole number of cycles per second of age while a blend ran; 2026-12-05)
	wag: number, -- tail wag (radians)
	bob: number, -- a flyer's or swimmer's float (radians)
	flap: number, -- seconds into a bird's burst of flaps
	hz: number, -- the main cycle's rate now (cycles per second)
	detail: number, -- 1 for full motion, 0 for the sparse tier
	dt: number, -- the last update's step (s): what is too fast for it calms (PetAnim.keep)
}

export type Runtime = {
	companion: FollowRest.State?,
	lids: { [number]: number }, -- eye part -> matching iris, to keep catches on the closing lid
	mouth: number?,
	blink: number,
	staticLids: boolean, -- reduced motion: sleep expression without a blink or yawn
	crouch: number,
	rig: Rig,
	family: string,
	ctx: Context,
	st: State,
	h0: number, -- studs per rig unit at model scale 1 (the model's built height)
	scale: number, -- the model scale the rest below is at
	k: number, -- studs per rig unit now
	rest0: { CFrame }, -- rest part CFrames in pivot space at model scale 1
	size0: { Vector3 },
	rest: { CFrame }, -- ... at `scale`
	size: { Vector3 },
	base: CFrame,
	upper: CFrame,
	offsets: { CFrame }, -- per group, pivot space (studs)
	world: { CFrame }, -- per group, pivot space, scratch
	squash: Vector3,
	pose: { CFrame }, -- per part: its CFrame in pivot space (out = pivot * pose)
	out: { CFrame }, -- per part: the world CFrame to write
	pivot: CFrame?, -- the model pivot the last pose was written round (PetAnim.pivotFrom)
	outSize: { Vector3 }, -- per part: the size to write when `squashing`
	squashing: boolean,
	restLow: number, -- the lowest rest corner over the floor (studs, at `scale`)
	walkLegs: boolean, -- legs swing (not a hopping bird or a flyer's dangling legs)
	lowBob: boolean,
	outline: { number }, -- x, y pairs: the lower outline of what rolls with the body (studs, scale 1)
	clearance: number, -- how high the lowest part off the legs sits over the floor (studs, scale 1)
}

function PetAnim.newState(seed: number): State
	local tau = 2 * math.pi
	return {
		t = 0,
		phase = seed * tau,
		laps = 0,
		move = 0,
		speed = 0,
		seed = seed,
		happy = 0,
		amp = 1,
		slide = 0,
		wag = (seed * 3.7 % 1) * tau,
		bob = (seed * 5.3 % 1) * tau,
		flap = (seed * 2.9 % 1) * PetAnim.burst(0),
		hz = 0,
		detail = 1,
		dt = 0,
	}
end

-- the lowest corner of a box (pivot space)
local function bottomOf(cf: CFrame, size: Vector3): number
	local h = size / 2
	return cf.Y - (math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z)
end

-- The lower outline (x, y pairs in pivot space at model scale 1, the convex hull's lower chain seen
-- from the front) of every part that rolls with the upper body: planted walking legs do not.
local function lowOutline(rig: Rig, rest0: { CFrame }, size0: { Vector3 }, walkLegs: boolean): { number }
	local pts: { Vector2 } = {}
	for i, cf in rest0 do
		local g = rig.groups[rig.partGroup[i]]
		if g and not (g.kind == "leg" and walkLegs) then
			local h = size0[i] / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local c = cf * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z)
						table.insert(pts, Vector2.new(c.X, c.Y))
					end
				end
			end
		end
	end
	table.sort(pts, function(a: Vector2, b: Vector2): boolean
		return a.X < b.X or (a.X == b.X and a.Y < b.Y)
	end)
	local hull: { Vector2 } = {}
	for _, q in pts do
		while #hull >= 2 do
			local a, b = hull[#hull - 1], hull[#hull]
			if (b.X - a.X) * (q.Y - a.Y) - (b.Y - a.Y) * (q.X - a.X) <= 0 then
				table.remove(hull)
			else
				break
			end
		end
		table.insert(hull, q)
	end
	local out = table.create(2 * #hull, 0)
	for j, q in hull do
		out[2 * j - 1], out[2 * j] = q.X, q.Y
	end
	return out
end

local function restLow(rt: Runtime): number
	local low = math.huge
	for i, cf in rt.rest do
		low = math.min(low, bottomOf(cf, rt.size[i]))
	end
	return if low < math.huge then low else 0
end

-- Only flat eye assemblies close. Already smiling lids and bespoke multi-block
-- eyeballs retain their authored shape. Search once, never during animation.
local function eyeParts(rig: Rig): { [number]: number }
	local lids: { [number]: number } = {}
	local eyes = {}
	for i, p in rig.parts do
		local name = string.gsub(p.name, "%d+$", "")
		if name == "EyeWhite" or name == "EyeLid" then
			return lids
		elseif name == "Eye" then
			table.insert(eyes, i)
		end
	end
	for i, p in rig.parts do
		local name = string.gsub(p.name, "%d+$", "")
		if name == "Eye" or name == "EyeShine" or name == "EyeRim" or name == "Pupil" then
			local nearest = math.huge
			for _, j in eyes do
				local q = rig.parts[j]
				local dist = (p.cf.Position - q.cf.Position).Magnitude
				if dist < nearest and p.cf.UpVector:Dot(q.cf.UpVector) > 0.99 and dist < q.size.Y then
					lids[i] = j
					nearest = dist
				end
			end
		end
	end
	return lids
end

-- A runtime for one drawn pet. `rest0` / `size0`: its parts in pivot space at model scale 1 in the
-- rig's part order; `h0`: its height in studs at model scale 1.
function PetAnim.newRuntime(
	rig: Rig,
	rest0: { CFrame },
	size0: { Vector3 },
	h0: number,
	ctx: Context,
	seed: number
): Runtime
	PetAnim.fit(rig)
	local n = #rig.parts
	local g = #rig.groups
	local walkLegs = rig.family == "quadruped" or rig.family == "heavy"
	if rig.family == "bird" and rig.legReach > 0.3 then
		walkLegs = true -- a crane walks on its long legs
	end
	local rt: Runtime = {
		lids = if ctx == "follower" then eyeParts(rig) else {},
		blink = 0,
		staticLids = false,
		crouch = 0,
		rig = rig,
		family = rig.family,
		ctx = ctx,
		st = PetAnim.newState(seed),
		h0 = h0,
		scale = 1,
		k = h0,
		rest0 = rest0,
		size0 = size0,
		rest = table.clone(rest0),
		size = table.clone(size0),
		base = CFrame.identity,
		upper = CFrame.identity,
		offsets = table.create(g, CFrame.identity),
		world = table.create(g, CFrame.identity),
		squash = Vector3.one,
		pose = table.clone(rest0),
		out = table.create(n, CFrame.identity),
		pivot = nil,
		outSize = table.clone(size0),
		squashing = false,
		restLow = 0,
		walkLegs = walkLegs,
		lowBob = false,
		outline = lowOutline(rig, rest0, size0, walkLegs),
		clearance = 0,
	}
	if ctx == "follower" then
		for i, p in rig.parts do
			if p.name == "Mouth" and p.size.X > 2 * p.size.Y then
				rt.mouth = i
				break
			end
		end
	end
	rt.restLow = restLow(rt)
	local low = math.huge
	for i, cf in rest0 do
		local gr = rig.groups[rig.partGroup[i]]
		if not (gr and gr.kind == "leg" and gr.mode == "swing") then
			low = math.min(low, bottomOf(cf, size0[i]))
		end
	end
	rt.clearance = if low < math.huge then math.max(0, low - rt.restLow) else 0
	return rt
end

-- Starts the happy reaction (not with Low effects: the controller skips it).
function PetAnim.react(rt: Runtime)
	rt.st.happy = PetAnim.HAPPY_TIME
end

-- Advances the clocks by dt at ground `speed` (studs/s) in `mode`.
function PetAnim.step(rt: Runtime, dt: number, speed: number, mode: Mode)
	local st = rt.st
	local d = if dt == dt and dt > 0 then math.min(dt, 0.5) else 0
	st.t += d
	local s = if speed == speed and speed > 0 then speed else 0
	st.speed = s
	local moving = mode ~= "hold" and rt.ctx ~= "view" and rt.ctx ~= "exhibit" and s >= PetAnim.IDLE_SPEED
	local target = if moving then 1 else 0
	-- A hold damps movement and amplitude together. Soften just the
	-- first sparse update, then use elapsed time so the pose fully stops.
	local fade = if mode == "hold" and st.amp >= 0.9 then math.min(d, 1 / 20) else d
	st.move += (target - st.move) * (1 - math.exp(-PetAnim.BLEND_RATE * fade))
	if st.move < 1e-3 then
		st.move = 0
	end
	local ampTarget = if mode == "hold" then 0 else 1
	st.amp += (ampTarget - st.amp) * (1 - math.exp(-PetAnim.HOLD_RATE * fade))
	if mode == "hold" and st.amp < 0.01 then
		st.amp = 0
	end
	local ramp = d / PetAnim.SLIDE_TIME
	-- The cranes tuck their wings as their long legs fold. Spread both
	-- the drop and the recovery across at least four poses at a distance.
	if rt.family == "bird" and rt.walkLegs then
		ramp = math.min(ramp, 0.25)
	end
	st.slide = if mode == "slide" then math.min(1, st.slide + ramp) else math.max(0, st.slide - ramp)
	local tau = 2 * math.pi
	local r = PetAnim.RATE[rt.family] or PetAnim.RATE.quadruped
	local f = PetAnim.rate(rt.family, s, rt.rig.length * rt.k) * st.move + r.idle * (1 - st.move)
	if rt.rig.plan == "heroine" then
		-- Ease into the regular chase cadence as ground speed rises.
		local pace = if rt.rig.species == "moon_maid"
			then 0.75
			elseif rt.rig.species == "cloud_courier" then 1.32
			else 0.88
		f *= 1 + (pace - 1) * (1 - st.move)
		-- A full fan needs at least five distinct poses, even at the 10 Hz tier.
		f = math.min(f, 3.2, if d > 0 then 0.20 / d else math.huge)
	end
	-- At the distant follower tier a full stride in 2.5 samples can skip
	-- the entire anticipation between a tucked pose and the first step.
	-- A flying wing needs four samples for the two ends and the two passes
	-- between them. Keep the separate distant companion limits below.
	local samples = if rt.family == "flyer" then 0.25 else PetAnim.CYCLE_CAP
	if rt.companion then
		samples = if rt.family == "slime" then 0.085 else 0.12
	end
	local cap = if d > 0 then samples / d else math.huge
	f = math.min(f, cap)
	st.hz = f
	-- A 15 FPS client alternates 1 and 2 frames per distant update. Both
	-- intervals belong to the same sparse tier. Crossfade on a real tier
	-- change without filtering elapsed time for the motion clocks.
	local sparse = PetAnim.SLOW_DT / 2
	local detail = math.clamp((sparse - d) / (sparse - 1 / 30), 0, 1)
	local blend = math.min(1, d / 0.25)
	st.detail = if st.dt == 0 then detail else st.detail + (detail - st.detail) * blend
	st.dt = d
	st.phase += tau * f * d
	if st.phase >= tau then
		st.laps += math.floor(st.phase / tau)
		st.phase %= tau
	end
	-- the side clocks advance at their own rates (never a rate times the age: no jump while blending)
	local W = PetAnim.WAG_HZ
	local wagHz = W.idle + (W.move - W.idle) * st.move
	if st.happy > 0 then
		wagHz += W.happy / PetAnim.HAPPY_TIME
	end
	st.wag = (st.wag + tau * math.min(wagHz, cap) * d) % tau
	local float = PetAnim.FLOAT_HZ[rt.family]
	if float then
		st.bob = (st.bob + tau * (float[1] + (float[2] - float[1]) * st.move) * d) % tau
	end
	st.flap += d
	local burst = PetAnim.burst(s)
	if st.flap >= burst then
		st.flap = (st.flap - burst) % burst
	end
	if st.happy > 0 then
		st.happy = math.max(0, st.happy - d)
	end
end

-- Pose helpers ------------------------------------------------------------------------------------------

-- a turn `rot` about the point `p`
local function about(p: Vector3, rot: CFrame): CFrame
	return rot + (p - rot * p)
end

-- 0..1 ease in and out
local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

-- An occasional look: 0 most of the time, easing to +-1 and back once per `period` seconds (the sign
-- alternates), so idles never loop in step.
local function lookAt(t: number, period: number): number
	local cyc = t / period
	local i = math.floor(cyc)
	local u = cyc - i
	local sign = if i % 2 == 0 then 1 else -1
	if u < 0.55 then
		return 0
	end
	local v = (u - 0.55) / 0.45
	return sign * math.sin(math.pi * smooth(v))
end

-- squash keys for one hop cycle u in [0, 1): crouch, launch stretch, apex, fall, land
local SLIME_KEYS = { { 0, 0.9 }, { 0.1, 0.8 }, { 0.3, 1.25 }, { 0.55, 1.0 }, { 0.85, 1.06 }, { 1, 0.9 } }
local function slimeTall(u: number): number
	for i = 1, #SLIME_KEYS - 1 do
		local a, b = SLIME_KEYS[i], SLIME_KEYS[i + 1]
		if u <= b[1] then
			local f = smooth((u - a[1]) / (b[1] - a[1]))
			return a[2] + (b[2] - a[2]) * f
		end
	end
	return SLIME_KEYS[#SLIME_KEYS][2]
end
local function slimeRise(u: number): number
	if u < 0.25 or u > 0.85 then
		return 0
	end
	return math.sin(math.pi * (u - 0.25) / 0.6)
end
PetAnim.slimeTall = slimeTall

-- At distant update rates the 0.2-cycle launch can pass between samples.
-- Use a single smooth rise and an earlier stretch, with a soft landing.
local function bounce(u: number, keep: number): (number, number)
	if keep == 1 then
		return slimeTall(u), slimeRise(u)
	end
	local phase = 2 * math.pi * u
	local stretch = 1 - 0.15 * math.cos(phase + 0.6)
	local arc = 0.5 - 0.5 * math.cos(phase)
	if keep == 0 then
		return stretch, arc
	end
	return stretch + keep * (slimeTall(u) - stretch), arc + keep * (slimeRise(u) - arc)
end

-- The angle a wing or fin opens to for a raw opening `a` (radians, + is out and up), kept within what
-- its rest elevation allows: a folded wing never closes into the flank, no wing passes over the back.
local function wingLimit(g: Group, a: number): number
	local hi = math.clamp(rad(75) - g.elev, rad(12), PetAnim.AMP.wing)
	local lo = if g.elev < -0.6 or g.kind == "fin" then 0 else -PetAnim.AMP.wingDown
	return math.clamp(a, lo, hi)
end
PetAnim.wingLimit = wingLimit

-- A fairy folds its wings back along the spine, dipping the leading edge.
-- Share the exact same shoulder arc between the clearance test and the pose.
local FAIRY_FOLD = rad(43)
local function wingTurn(rig: Rig, side: number, a: number): CFrame
	local turn = side * a
	if rig.plan == "heroine" then
		if rig.species == "cloud_courier" then
			-- Pitch her swept feather away from the bun as she folds.
			return CFrame.Angles(0.18 * a, -0.95 * turn, -0.17 * turn)
		end
		return CFrame.Angles(0, -0.98 * turn, -0.17 * turn)
	end
	return CFrame.Angles(0, 0, turn)
end

-- `a` (>= 0) eased into `lim` over its last fifth: identity below, never past it, no corner.
local function ease(a: number, lim: number): number
	local knee = 0.8 * lim
	if a <= knee then
		return a
	end
	local w = lim - knee
	if w <= 1e-9 then
		return lim
	end
	return knee + w * (1 - math.exp(-(a - knee) / w))
end

-- A swing `a` (radians) kept inside the range the fit leaves (lo <= 0 <= hi) without a hard stop:
-- scaled by how much narrower the range is than the motion's own peak (`peak` up, `peakLo` down),
-- then eased into it, so a happy burst on top bends in instead of stopping dead. A clamp turned a
-- 50 degree flap in a 21 degree range into a held wing that twitched down (audit 2026-12-05).
local HAPPY_FLUTTER = 5 -- wing flutters per second in the happy reaction

local function fitted(a: number, lo: number, hi: number, peak: number, peakLo: number?): number
	if a >= 0 then
		local lim = math.max(hi, 0)
		if peak > lim and peak > 1e-9 then
			a *= lim / peak
		end
		return ease(a, lim)
	end
	local lim = math.max(-lo, 0)
	local down = peakLo or peak
	if down > lim and down > 1e-9 then
		a *= lim / down
	end
	return -ease(-a, lim)
end
PetAnim.fitted = fitted

-- Motion fit ----------------------------------------------------------------------------------------------

-- Parts no moving limb, wing, fin or tail may cross into (names without their number), and how much
-- deeper than at rest one may go (rig units: share of the pet's height). The head turns within the
-- same allowance against the moving groups, so the two together stay under twice it.
PetAnim.CORE = { Body = true, BodyCore = true, Belly = true, Thorax = true, Head = true, HeadCore = true } :: {
	[string]: boolean,
}
PetAnim.FIT_ALLOW = 0.02
local FLOOR_ALLOW = 0.005 -- rig units a moving part may dip under the lowest rest corner
local FIT_STEP = rad(5)
local FIT_PHASES = 8
local HAPPY_ROLL = rad(10) -- the head's tilt in the happy reaction
local SNAKE_HAPPY = rad(15)

local function baseName(name: string): string
	return (string.gsub(name, "%d+$", ""))
end

-- The farthest any corner of `parts` lies from `p` (rig units).
local function farthest(rig: Rig, parts: { number }, p: Vector3): number
	local r = 0
	for _, i in parts do
		local part = rig.parts[i]
		for _, c in PetRig.corners(part.cf, part.size) do
			r = math.max(r, (c - p).Magnitude)
		end
	end
	return r
end

-- The widest value in [0, max] for which `ok` holds all the way: walked out in `step`s, the last step
-- halved twice.
local function noPause() end
local fitPause: () -> () = noPause -- PetAnim.fit's `pause` while a fit runs

local function widest(max: number, step: number, ok: (number) -> boolean): number
	local a = 0
	while a < max do
		fitPause()
		local nextA = math.min(a + step, max)
		if not ok(nextA) then
			local lo, hi = a, nextA
			for _ = 1, 2 do
				local mid = (lo + hi) / 2
				if ok(mid) then
					lo = mid
				else
					hi = mid
				end
			end
			return lo
		end
		a = nextA
	end
	return math.max(max, 0)
end

-- How far the point `p` lies outside the union of boxes `host` (0 inside it), each box shrunk by
-- `inset` on every side, and the way out of the nearest one (not unit).
local function outsideOf(rig: Rig, host: { number }, p: Vector3, inset: number?): (number, Vector3)
	local best, way = math.huge, Vector3.zero
	local k = inset or 0
	for _, j in host do
		local q = rig.parts[j]
		local l = q.cf:PointToObjectSpace(p)
		local h = (q.size / 2 - Vector3.new(k, k, k)):Max(Vector3.zero)
		local e = Vector3.new(
			math.sign(l.X) * math.max(0, math.abs(l.X) - h.X),
			math.sign(l.Y) * math.max(0, math.abs(l.Y) - h.Y),
			math.sign(l.Z) * math.max(0, math.abs(l.Z) - h.Z)
		)
		local d = e.Magnitude
		if d < best then
			best, way = d, q.cf:VectorToWorldSpace(e)
			if d <= 0 then
				break
			end
		end
	end
	return best, way
end

local POKE_SIDEWAYS = 0.3 -- cosine: a way out further than this from the limb's own direction pokes
local ROOT_DEPTH = 0.005 -- rig units a bar's root end must be set into the body or head

-- How far a corner pokes out of `host` away from the limb's direction `along` (0: inside, or out
-- where the limb leaves anyway).
local function pokeOf(rig: Rig, host: { number }, p: Vector3, along: Vector3): number
	local d, way = outsideOf(rig, host, p)
	if d <= 0 or way:Dot(along) >= POKE_SIDEWAYS * d then
		return 0
	end
	return d
end

-- A swinging leg turned `s` about its hip, lifted clear of the floor (rig units, PetAnim.pose).
local function swungLeg(rig: Rig, h: Group, s: number): CFrame
	return about(h.pivot, CFrame.Angles(s, 0, 0)) + Vector3.new(0, PetRig.liftAt(h, s) + rig.dip, 0)
end

-- A test for one moving set: `ok(t)` when the `moved` parts carried by `t` cross no deeper than the
-- allowance past their rest into the obstacles (PetRig.cross) and keep above the floor line. Pairs
-- further apart at rest than `slack` (the most any point can move) are left out up front. `free`: no
-- floor line (`t` is a frame relative to another moving set, not the pet's).
local function tester(
	rig: Rig,
	moved: { number },
	obstacles: { number },
	slack: number,
	free: boolean?
): (CFrame) -> boolean
	local mine: { [number]: boolean } = {}
	for _, i in moved do
		mine[i] = true
	end
	local pa: { number } = {}
	local pb: { number } = {}
	local rest: { number } = {}
	local maskA: { number } = {}
	local maskB: { number } = {}
	for _, i in moved do
		for _, j in obstacles do
			if not mine[j] then
				local p, q = rig.parts[i], rig.parts[j]
				local g = PetRig.gap(p.cf, p.size, q.cf, q.size)
				if g <= slack then
					table.insert(pa, i)
					table.insert(pb, j)
					table.insert(rest, g)
					table.insert(maskA, PetRig.outside(p.cf, p.size, q.cf, q.size))
					table.insert(maskB, PetRig.outside(q.cf, q.size, p.cf, p.size))
				end
			end
		end
	end
	local floor = math.huge
	for _, p in rig.parts do
		floor = math.min(floor, bottomOf(p.cf, p.size))
	end
	floor = if free then -math.huge else floor - FLOOR_ALLOW
	local allow = PetAnim.FIT_ALLOW
	-- a limb bar set into the body or head keeps its root end in them: no corner of it pokes out away
	-- from where the limb leaves (a wing's inner feather out of the back; owner 2026-12-05: the
	-- squirrel's shoulders)
	local host: { number } = {}
	local rootPart: { number } = {}
	local rootCorner: { Vector3 } = {}
	local rootAlong: { Vector3 } = {}
	local rootRest: { number } = {}
	if not free then
		for _, j in obstacles do
			local kind = rig.groups[rig.partGroup[j]].kind
			if
				not mine[j]
				and PetAnim.CORE[baseName(rig.parts[j].name)]
				and (kind == "body" or kind == "head" or rig.plan == "octopus")
			then
				table.insert(host, j)
			end
		end
	end
	if #host > 0 then
		for _, i in moved do
			local p = rig.parts[i]
			local g = rig.groups[rig.partGroup[i]]
			local h = p.size / 2
			local axes = { Vector3.xAxis * h.X, Vector3.yAxis * h.Y, Vector3.zAxis * h.Z }
			local long = if h.X >= h.Y and h.X >= h.Z then 1 elseif h.Y >= h.Z then 2 else 3
			local second = 0
			for k = 1, 3 do
				if k ~= long then
					second = math.max(second, axes[k].Magnitude)
				end
			end
			if g.kind ~= "body" and g.kind ~= "head" and g.mode ~= "lift" and axes[long].Magnitude >= 1.25 * second then
				-- the end deeper in the host, at least ROOT_DEPTH inside it (an end on its surface is a flap
				-- lying on it: float noise must not decide)
				local tip = axes[long]
				local dIn = outsideOf(rig, host, p.cf * tip, ROOT_DEPTH)
				local dOut = outsideOf(rig, host, p.cf * -tip, ROOT_DEPTH)
				if math.min(dIn, dOut) <= 0 then
					local root = if dIn <= dOut then tip else -tip
					local along = -root.Unit
					local a, b = axes[long % 3 + 1], axes[(long + 1) % 3 + 1]
					for _, sa in { -1, 1 } do
						for _, sb in { -1, 1 } do
							local c = root + a * sa + b * sb
							table.insert(rootPart, i)
							table.insert(rootCorner, c)
							table.insert(rootAlong, along)
							table.insert(rootRest, pokeOf(rig, host, p.cf * c, p.cf:VectorToWorldSpace(along)))
						end
					end
				end
			end
		end
	end
	return function(t: CFrame): boolean
		for _, i in moved do
			local p = rig.parts[i]
			if bottomOf(t * p.cf, p.size) < floor then
				return false
			end
		end
		for n, i in rootPart do
			local cf = t * rig.parts[i].cf
			if pokeOf(rig, host, cf * rootCorner[n], cf:VectorToWorldSpace(rootAlong[n])) > rootRest[n] + allow / 2 then
				return false
			end
		end
		for n, i in pa do
			local p, q = rig.parts[i], rig.parts[pb[n]]
			if PetRig.cross(t * p.cf, p.size, q.cf, q.size, rest[n], maskA[n], maskB[n]) > allow then
				return false
			end
		end
		return true
	end
end

-- Sets every moving group's motion range (lo, hi) on `rig` once, so no wing, fin, arm, leg or tail
-- goes deeper into the body or head (or a wing into the other wing) than FIT_ALLOW past its rest:
--   wings, fins  lo..hi  opening angle (wingLimit narrowed)
--   tails, arms  +-hi    angle (a tail link carries the links hanging from it)
--   swing legs   +-hi    angle; lo: the most a foot rises over the floor-keeping lift
--   flat feet    hi      share 0..1 of the step's rise and slide
--   heads        hi      share 0..1 of the nod, turn and tilt (against the moving groups at rest)
-- and rig.dip: the most a heavy body dips onto its legs.
-- `pause`, when given, is called between steps (a caller running this in a coroutine may yield there
-- to spread the work over frames).
function PetAnim.fit(rig: Rig, pause: (() -> ())?)
	if rig.fitted then
		return
	end
	rig.fitted = true
	fitPause = pause or noPause
	local A = PetAnim.AMP
	local core: { number } = {}
	local movers: { number } = {}
	local legParts: { number } = {}
	for i, p in rig.parts do
		if PetAnim.CORE[baseName(p.name)] then
			table.insert(core, i)
		end
		local kind = rig.groups[rig.partGroup[i]].kind
		if kind == "wing" or kind == "fin" or kind == "arm" or kind == "tail" or kind == "leg" then
			table.insert(movers, i)
		end
		if kind == "leg" then
			table.insert(legParts, i)
		end
	end
	-- a tail link carries the links that hang from it
	local function carried(gi: number): { number }
		local out = table.clone(rig.groups[gi].parts)
		for gj, h in rig.groups do
			local up = h.parent
			while up > 0 and up ~= gi do
				up = rig.groups[up].parent
			end
			if gj ~= gi and up == gi then
				for _, i in h.parts do
					table.insert(out, i)
				end
			end
		end
		return out
	end
	-- a heavy walker's body dips onto its legs: as far as the legs allow (half the allowance)
	rig.dip = 0
	if rig.family == "heavy" and #legParts > 0 then
		local ok = tester(rig, legParts, core, A.dip)
		local half = PetAnim.FIT_ALLOW / 2
		rig.dip = widest(A.dip, A.dip / 6, function(y: number): boolean
			return ok(CFrame.new(0, y + half, 0)) -- what is left of the allowance stays for the steps
		end)
	end
	-- ... and rolls over them only as far as their tops stay in it (a dragon's leg tops showed out of
	-- its flank as it swayed; audit 2026-12-05)
	rig.sway = 1
	if rig.family == "heavy" and #legParts > 0 then
		local ok = tester(rig, legParts, core, A.sway * rig.width + rig.dip)
		rig.sway = widest(1, 0.1, function(share: number): boolean
			for _, sign in { 1, -1 } do
				for _, y in { 0, rig.dip } do
					if not ok(CFrame.Angles(0, 0, -sign * A.sway * share) + Vector3.new(0, y, 0)) then
						return false
					end
				end
			end
			return true
		end)
	end
	for gi, g in rig.groups do
		fitPause()
		local p = g.pivot
		local kind = g.kind
		if g.id == "ArmCrown" then
			local max = rad(3)
			local ok = tester(rig, carried(gi), core, g.reach * max)
			g.hi = widest(max, max / 4, function(a: number): boolean
				return ok(about(p, CFrame.Angles(0, a, 0))) and ok(about(p, CFrame.Angles(0, -a, 0)))
			end)
		elseif kind == "wing" or kind == "fin" then
			local others: { number } = table.clone(core)
			for _, h in rig.groups do
				if h.kind == kind and h.side ~= g.side then
					for _, i in h.parts do
						table.insert(others, i)
					end
				end
			end
			local fairy = rig.plan == "heroine"
			local hi0 = if fairy then FAIRY_FOLD else wingLimit(g, math.huge)
			local lo0 = if fairy then 0 else wingLimit(g, -math.huge)
			local ok = tester(rig, g.parts, others, farthest(rig, g.parts, p) * math.max(hi0, -lo0))
			local function open(a: number): boolean
				return ok(about(p, wingTurn(rig, g.side, a)))
			end
			g.hi = widest(hi0, FIT_STEP, open)
			g.lo = -widest(-lo0, FIT_STEP, function(a: number): boolean
				return open(-a)
			end)
		elseif kind == "tail" or kind == "arm" then
			local moved = if kind == "tail" then carried(gi) else g.parts
			local max = if kind == "tail"
				then (A.tail + A.tailHappy) * (1 + A.tailGrow * math.max(g.rank - 1, 0))
				else A.arm * 1.5
			-- a tail link swings on top of the links it hangs from: test it with them turned all one way
			local chain: { Group } = {}
			local up = if kind == "tail" then g.parent else 0
			while up > 0 do
				table.insert(chain, 1, rig.groups[up])
				up = rig.groups[up].parent
			end
			local reach = max
			for _, h in chain do
				reach += h.hi
			end
			local slack = farthest(rig, moved, p) * reach + reach * rig.length
			local ok = tester(rig, moved, core, slack)
			-- a tail also keeps out of the legs it lies beside, standing or swung either way (a curled
			-- tail swung through a hind leg; audit 2026-12-05): tested in each leg's own frame
			local legsBy: { { h: Group, ok: (CFrame) -> boolean } } = {}
			if kind == "tail" then
				for _, h in rig.groups do
					if h.kind == "leg" and h.mode == "swing" then
						table.insert(legsBy, { h = h, ok = tester(rig, moved, h.parts, 2 * slack, true) })
					end
				end
			end
			local function clear(t: CFrame): boolean
				if not ok(t) then
					return false
				end
				for _, o in legsBy do
					for _, s in { 0, o.h.hi, -o.h.hi } do
						if not o.ok(swungLeg(rig, o.h, s):Inverse() * t) then
							return false
						end
					end
				end
				return true
			end
			local function turned(a: number, sign: number): CFrame
				local t = CFrame.identity
				for _, h in chain do
					t = t * about(h.pivot, CFrame.fromAxisAngle(h.axis, sign * h.hi))
				end
				return t * about(p, CFrame.fromAxisAngle(g.axis, a))
			end
			g.hi = widest(max, FIT_STEP, function(a: number): boolean
				for _, sign in { 0, 1, -1 } do
					if not clear(turned(a, sign)) or not clear(turned(-a, sign)) then
						return false
					end
				end
				return true
			end)
		elseif kind == "leg" and g.mode == "swing" then
			local max = math.max(A.leg, A.slide)
			local reach = farthest(rig, g.parts, p) * max + A.stepLift * g.length + rig.dip
			local ok = tester(rig, g.parts, core, reach)
			-- a leg on the same side stepping the other way (a crab's or an insect's next leg): the two
			-- swing towards each other, so test this one in that leg's own frame (audit 2026-12-05)
			local against: { { h: Group, ok: (CFrame) -> boolean } } = {}
			local legGroups: { number } = rig.byKind.leg
			for _, hj in legGroups do
				local h = rig.groups[hj]
				if h ~= g and h.mode == "swing" and h.side == g.side and math.cos(h.phase - g.phase) < 0 then
					table.insert(against, { h = h, ok = tester(rig, g.parts, h.parts, 2 * reach, true) })
				end
			end
			g.hi = widest(max, FIT_STEP, function(a: number): boolean
				for _, s in { a, -a } do
					local t = swungLeg(rig, g, s)
					if not ok(t) then
						return false
					end
					for _, o in against do
						if not o.ok(swungLeg(rig, o.h, -s):Inverse() * t) then
							return false
						end
					end
				end
				return true
			end)
			g.lo = widest(A.stepLift * g.length, A.stepLift * g.length / 4, function(y: number): boolean
				return ok(CFrame.new(0, y + rig.dip, 0))
			end)
		elseif kind == "leg" then
			local ok = tester(rig, g.parts, core, A.footLift + A.footSlide + rig.dip)
			g.hi = widest(1, 0.2, function(share: number): boolean
				for f = 0, FIT_PHASES - 1 do
					local x = 2 * math.pi * f / FIT_PHASES
					local y = A.footLift * share * math.max(0, math.cos(x)) + rig.dip
					if not ok(CFrame.new(0, y, -A.footSlide * share * math.sin(x))) then
						return false
					end
				end
				return true
			end)
		elseif kind == "head" then
			-- the most the head turns each way (PetAnim.pose)
			local pitch, yaw, roll = 0, 0, HAPPY_ROLL
			if rig.family == "snake" then
				pitch, roll = A.snakeHead + SNAKE_HAPPY, 0
			elseif rig.family == "bird" then
				pitch, yaw = A.nod * 0.6, A.look
			elseif rig.plan == "heroine" then
				pitch, yaw, roll = rad(12), rad(13), rad(10)
			elseif not PetAnim.NO_HEAD_BOB[rig.plan] then
				pitch = if rig.family == "heavy" then A.nodHeavy else A.nod
				roll += A.tilt
			end
			local obstacles: { number } = table.clone(movers)
			for _, i in core do
				if rig.groups[rig.partGroup[i]].kind ~= "head" then
					table.insert(obstacles, i)
				end
			end
			local ok = tester(rig, g.parts, obstacles, farthest(rig, g.parts, p) * (pitch + yaw + roll))
			g.hi = widest(1, 0.2, function(share: number): boolean
				for c = 0, 7 do
					local sp = if c % 2 == 0 then 1 else -1
					local sy = if c % 4 < 2 then 1 else -1
					local sr = if c < 4 then 1 else -1
					local turn = CFrame.Angles(sp * pitch * share, sy * yaw * share, sr * roll * share)
					if not ok(about(p, turn)) then
						return false
					end
				end
				return true
			end)
		end
	end
	-- mirrored groups swing alike, and tails fanned from one root sway alike: each takes the narrower
	-- range of its set (a held acorn narrowed one arm, one tail of five reached a leg; audit 2026-12-05)
	local mid = rig.mid
	local TOL = 0.05 -- rig units
	local function narrow(a: number, b: number): number
		return if math.abs(a) <= math.abs(b) then a else b
	end
	for gi, g in rig.groups do
		for gj, h in rig.groups do
			if gj <= gi or h.kind ~= g.kind or g.kind == "body" then
				continue
			end
			local same = false
			if g.kind == "tail" then
				same = g.parent == h.parent and g.rank == h.rank
			elseif g.side ~= 0 and h.side == -g.side then
				local a, b = g.pivot, h.pivot
				same = math.abs((a.X - mid) + (b.X - mid)) <= TOL
					and math.abs(a.Y - b.Y) <= TOL
					and math.abs(a.Z - b.Z) <= TOL
			end
			if same then
				local lo, hi = narrow(g.lo, h.lo), narrow(g.hi, h.hi)
				g.lo, h.lo, g.hi, h.hi = lo, lo, hi, hi
			end
		end
	end
	fitPause = noPause
end

-- Pose ---------------------------------------------------------------------------------------------------

-- Fills rt.base, rt.upper, rt.offsets and rt.squash for the current clocks.
function PetAnim.pose(rt: Runtime, _mode: Mode, low: boolean)
	local rig, st, k, family = rt.rig, rt.st, rt.k, rt.family
	local offsets = rt.offsets
	local groups = rig.groups
	for i = 1, #groups do
		offsets[i] = CFrame.identity
	end
	rt.squash = Vector3.one
	rt.squashing = false
	rt.upper = CFrame.identity
	rt.blink = 0
	rt.staticLids = false
	rt.crouch = 0
	if low then
		-- Only the whole pet bobs. Sleep is a static face change, keyed off
		-- the phase so the first wake frame opens the eyes immediately.
		local c = rt.companion
		rt.staticLids = c ~= nil and c.phase == "sleep"
		local b = PetAnim.LOW_BOB * (0.5 + 0.5 * math.sin(2 * math.pi * PetAnim.LOW_HZ * st.t + st.seed * 6.28))
		rt.base = if rig.plan == "seal" then CFrame.identity else CFrame.new(0, b * st.amp, 0)
		return
	end
	local A = PetAnim.AMP
	local amp = st.amp
	local c = rt.companion
	local sit, sleep, stretch, yawn, glance, joy = 0, 0, 0, 0, 0, 0
	if c then
		sit, sleep, stretch, yawn, glance = c.sit, c.sleep, c.stretch, c.yawn, c.look
		joy = math.sin(math.pi * math.clamp(c.wake / 0.63, 0, 1)) ^ 2
		rt.blink = 0.86 * sleep + 0.68 * yawn
	end
	local m = st.move * amp * (1 - sit) * (if c then 1 - 0.65 * c.wake else 1)
	local idle = (1 - st.move) * amp * (1 - 0.65 * sit - 0.35 * sleep)
	local ph = st.phase
	local t = st.t + st.seed * 13.7
	local H = rig.height * k -- studs
	local ctx = rt.ctx
	local sl = st.slide * st.slide * (3 - 2 * st.slide) -- 0 .. 1 into the belly slide, eased both ends
	-- The newt's short legs keep the belly up until late in the fold.
	if rig.species == "glow_newt" then
		-- Start tucking earlier so the drop spans both steps at 10 Hz. 2.36, not 2.25: the five-star
		-- frill fan (AscendedWild) makes the evolved newt 1.33x taller, so its walking bob is larger and
		-- met the second step of the drop (27 parts popped in SalamanderArt); 2.36 keeps both forms clean.
		sl = 1 - (1 - sl) ^ 2.36
	end
	-- Fold the paws within the same per-rig joint limits used for the slide.
	-- The hind legs tuck forward while sitting, the front pair reach on a stretch.
	local settle = math.max(sit * 0.7 + sleep * 0.3, stretch)
	-- happy reaction: u 0..1 over HAPPY_TIME, envelope e
	local hu = if st.happy > 0 then 1 - st.happy / PetAnim.HAPPY_TIME else 0
	local he = if st.happy > 0 then math.sin(math.pi * hu) * amp else 0
	-- The second harmonic of a double hop is the sharp landing. At five
	-- samples per hop it can snap against a walking nod. Keep the original
	-- curves on the full tier and round the impact as samples get sparse.
	-- An exhibited flyer relies on the original lift to clear its pedestal during a bank.
	local landing = if ctx == "exhibit" and family == "flyer" then 1 else st.detail
	local happyHop = 0
	if st.happy > 0 then
		local rise = math.abs(math.sin(2 * math.pi * hu))
		rise *= landing + (1 - landing) * rise
		happyHop = math.min(A.happyHopBase + A.happyHop * H, A.happyHopMax) * rise * amp
	end

	local fairy = rig.plan == "heroine"
	local maid = fairy and rig.species == "moon_maid"
	local courier = fairy and rig.species == "cloud_courier"
	-- Both wings share a beat. Shape it once, then mirror it about each shoulder.
	-- The built shape is the broad open fan, 1 is fully folded back.
	local fold = 0
	if fairy then
		local beat = 0.5 + 0.5 * math.sin(ph)
		local reach = (if maid then 0.68 elseif courier then 0.86 else 0.8)
		reach += (1 - reach) * st.move
		if maid then
			-- Soft, slow return. Fold in close while bowing.
			fold = reach * beat * beat * (3 - 2 * beat)
			fold += (0.96 - fold) * he
		elseif courier then
			-- A quick downstroke and two indignant flicks as she turns away.
			-- The squared beat adds a second harmonic. Fade it at sparse updates
			-- so the fully spread wings ease back out of the two flicks.
			local snap = PetAnim.keep(2 * st.hz, st.dt)
			fold = reach * beat * (1 + snap * (beat - 1))
			local kick = 0.5 - 0.5 * math.cos(4 * math.pi * hu)
			fold += (kick - fold) * he * PetAnim.keep(2, st.dt)
		else
			-- Draw in, bloom to the full butterfly silhouette at the apex of
			-- the rise, then ease back into the uninterrupted hover cycle.
			fold = reach * (1 - (1 - beat) ^ 2)
			local gather = math.sin(math.min(hu / 0.4, 1) * math.pi) ^ 2
			local bloom = math.sin(math.pi * hu) ^ 2
			fold += (1 - fold) * gather * amp
			fold *= 1 - bloom
		end
		fold += (0.92 - fold) * settle
		fold *= FAIRY_FOLD * amp
	end
	local baseY, basePitch = 0, 0
	local upY, upRoll, upYaw = 0, 0, 0

	-- whole-pet motion by family
	if family == "quadruped" then
		-- The basilisk slides on its long tail. Soften the walking bounce
		-- while the legs fold instead of carrying the tail above the ice.
		local stride = if rig.species == "myco_basilisk" then 1 - 0.5 * sl else 1
		upY = A.bob * H * m * stride * math.sin(ph) ^ 2
			+ A.breath * H * idle * (0.5 + 0.5 * math.sin(2 * math.pi * 0.3 * t))
		baseY = happyHop
	elseif rig.plan == "seal" then
		-- Paddle along the ice. Even catch-up and greeting use the fins
		-- and head, never a vertical launch or the slime squash cycle.
		upYaw = rad(2) * m * math.sin(ph)
	elseif family == "heavy" then
		upRoll = A.sway * rig.sway * (m * math.sin(ph) + idle * 0.4 * math.sin(2 * math.pi * 0.22 * t))
		local legged = rig.byKind.leg ~= nil -- (no table per frame)
		local dip = (if legged then math.min(A.dip, rig.dip) else A.dip) * H * m * math.sin(ph) ^ 2
		upY = (if legged then -dip else dip) + A.breath * H * idle * (0.5 + 0.5 * math.sin(2 * math.pi * 0.25 * t))
		baseY = happyHop
	elseif family == "bird" then
		if rt.walkLegs then
			-- Two rises per stride can alias against the slow wing lift.
			upY = A.bob * H * m * (0.25 + 0.75 * st.detail) * math.sin(ph) ^ 2
		else
			local hop = math.abs(math.sin(ph / 2))
			baseY = math.min(A.hop * H, A.hopMax) * m * hop * (landing + (1 - landing) * hop)
		end
		if rig.plan == "penguin" then
			-- one lean per hop, to the other side on the next
			upRoll = A.waddle * m * math.sin(ph / 2) * (if st.laps % 2 == 0 then 1 else -1)
		end
		upY += A.breath * H * idle * (0.5 + 0.5 * math.sin(2 * math.pi * 0.35 * t))
		baseY += happyHop
	elseif family == "flyer" or family == "swimmer" then
		local hover = (PetAnim.HOVER[family] :: any)[ctx] or 0
		local bob = if ctx == "runner" then 0 else (PetAnim.FLOAT_BOB[family] or 0)
		if ctx == "exhibit" then
			bob = math.max(0, math.min(bob, PetAnim.EXHIBIT_RISE - PetAnim.EXHIBIT_SWAY - hover))
		end
		baseY = hover + bob * amp * (0.5 + 0.5 * math.sin(st.bob))
		if family == "flyer" and hover > 0 then
			-- lean into the flight, never tipping a nose below the floor
			local reach = rig.length * k / 2
			basePitch = -math.min(rad(6), math.asin(math.clamp(hover / math.max(reach, 0.1), 0, 1))) * m
		end
		if family == "swimmer" then
			upYaw = A.swimYaw * (m * math.sin(ph) + idle * 0.5 * math.sin(ph))
		end
		if fairy then
			-- Keep the whole pose about the visual pivot. The runner itself follows
			-- the server path. The exhibit has a strict cap on clearance.
			local sway = math.sin(st.bob)
			local lift = if ctx == "exhibit" or ctx == "runner" then 0 else math.min(H * 0.09, 0.29)
			local envelope = he * math.sin(math.pi * hu)
			if maid then
				-- A still hover, wings draw in, then a measured curtsy.
				baseY -= bob * 0.24 * amp * (1 + sway)
				baseY += lift * (0.12 * he - 0.37 * envelope)
				upYaw = rad(3) * idle * math.sin(st.bob - 0.45)
				upRoll = rad(1.5) * idle * sway
				basePitch -= rad(5) * envelope
			elseif courier then
				-- An indignant double kick, look away, recover.
				local kick = math.sin(4 * math.pi * hu)
				baseY += lift * he * (0.65 + 0.35 * kick)
				upYaw = rad(6) * idle * sway - rad(26) * envelope
				upRoll = rad(3) * idle * math.sin(st.bob + 0.55) + rad(6) * he * kick
				basePitch += rad(4) * envelope
			else
				-- Aurora traces one gentle arc, with a delayed head tilt.
				baseY += lift * envelope
				upYaw = rad(6) * idle * math.sin(st.bob - 0.6) + rad(12) * envelope
				upRoll = rad(3) * idle * sway - rad(4) * envelope
			end
		else
			baseY += 0.6 * happyHop
			-- Banking a broad flyer drops its wingtip by up to half the span
			-- times the sine of the roll. Limit exhibit banks to the available lift.
			local roll = rad(10)
			if rig.plan == "ray" and ctx == "exhibit" and he > 0 then
				roll = math.min(roll, math.atan2(baseY, 0.5 * rig.width * k))
			end
			upRoll += roll * he * math.sin(4 * math.pi * hu)
		end
	elseif family == "slime" then
		local hopH = math.min(A.slimeHopBase + A.slimeHop * H, A.slimeHopMax)
		local u = ph / (2 * math.pi)
		local stretchY, lift = bounce(u, landing)
		local tall = 1 + m * (stretchY - 1) + idle * A.pulse * math.sin(2 * math.pi * 0.5 * t)
		local rise = hopH * m * lift
		if st.happy > 0 then
			local hu2 = (hu * 2) % 1
			local happyY, happyLift = bounce(hu2, landing)
			-- A distant follower may already be midway through a stride. Give
			-- the reaction half the vertical range when both hops coincide.
			local strength = 1 - 0.5 * (1 - landing) * m
			tall += he * (happyY - 1) * strength
			rise += math.min(A.happyHopBase + A.happyHop * H, A.happyHopMax) * happyLift * amp * strength
		end
		tall += (0.85 - tall) * sl
		tall += 0.12 * stretch + 0.06 * yawn - 0.12 * sit - 0.12 * sleep
		local wide = 1 / math.sqrt(math.max(tall, 0.1))
		if sit > 0 then
			wide = math.min(wide, 1.08)
		end
		rt.squash = Vector3.new(wide, tall, wide)
		rt.squashing = true
		baseY = rise
	end
	if c then
		-- A rigid turn keeps the marks on even headless pets. Limit excursions
		-- on long bodies. Land the hover and slow to one breath every four seconds.

		local breath = 0.5 + 0.5 * math.sin(2 * math.pi * 0.25 * t)
		if family == "flyer" or family == "swimmer" then
			baseY *= 1 - 0.68 * sit - 0.32 * sleep
			upRoll *= 1 - sleep
		end
		if family == "slime" then
			local tall = rt.squash.Y + 0.018 * sleep * breath
			rt.squash = Vector3.new(rt.squash.X, tall, rt.squash.Z)
		else
			upY += math.min(0.055, H * 0.012) * sleep * breath
			-- Short-legged and legless rigs need an unmistakable change of
			-- silhouette too. Settle vertically, without widening the footprint.
			local tuck = if family == "flyer" or family == "swimmer"
				then 0.04
				elseif family == "quadruped" then 0.05
				elseif family == "heavy" then 0.08
				else 0.12
			rt.crouch = tuck * (sit - 0.65 * stretch - 0.38 * yawn)
				+ (if family == "quadruped" then 0.035 else 0.07) * sleep
		end
		baseY += math.min(0.09, 0.025 * H) * joy
	end
	-- a roll or a dip would push what rides the body (a belly, a tail on the floor) under the floor:
	-- lift it back to the rest floor line, no further (half the width lifted a wide pet off its feet:
	-- audit 2026-12-05)
	if upRoll ~= 0 or upY < 0 then
		local sn, cs = math.sin(upRoll), math.cos(upRoll)
		local o = rt.outline
		local lowest = math.huge
		for j = 1, #o, 2 do
			lowest = math.min(lowest, o[j] * sn + o[j + 1] * cs)
		end
		if lowest < math.huge then
			upY = math.max(upY, rt.restLow - lowest * rt.scale)
		end
	end
	local turn = if glance ~= 0 then math.min(rad(10), 0.12 * H / math.max(0.1, rig.length * k)) * glance else 0
	rt.base = CFrame.new(0, baseY, 0) * CFrame.Angles(basePitch, turn, 0)
	rt.upper = CFrame.new(0, upY, 0) * CFrame.Angles(0, upYaw, upRoll)

	-- groups (a squashing slime scales as one body: compose ignores the group offsets)
	if rt.squashing then
		return
	end
	local segFirstX = 0
	local footsUp = math.huge -- the lowest swinging foot's height off the floor (studs; the slide)
	for gi, g in groups do
		local kind = g.kind
		local p = g.pivot * k
		if fairy and (kind == "arm" or kind == "leg") then
			-- One alternating stroke per float cycle. Hands lead the opposite
			-- boot and spread out as the torso leans into forward flight.
			local phase = st.bob + g.phase
			local hover = idle * (1 - sit)
			if kind == "arm" then
				local spread = (9 + 8 * math.sin(phase)) * hover + (15 + 9 * math.sin(phase)) * m
				local pitch = (5 + 4 * math.cos(phase)) * hover + (4 + 4 * math.cos(phase)) * m
				-- As the head bows on reveal, lower the sleeves clear of the side locks.
				if maid then
					pitch -= 8 * he
				elseif rig.species == "aurora_princess" then
					spread *= 1 - 0.85 * he
				end
				offsets[gi] = about(p, CFrame.Angles(rad(pitch), 0, rad(g.side * spread)))
			else
				local kick = math.cos(phase - 0.55)
				local pitch = if g.mode == "lift"
					then (2 + 16 * kick) * hover + (9 + 13 * kick) * m
					else (3 + 15 * kick) * hover + (20 + 16 * kick) * m
				offsets[gi] = about(p, CFrame.Angles(rad(-pitch), 0, 0))
				-- Runner and exhibit poses have little or no local hover.
				-- Clear the lowest tilted toe without separating it from the leg.
				local frame = rt.base * rt.upper * offsets[gi]
				for _, i in g.parts do
					local bottom = bottomOf(frame * rt.rest[i], rt.size[i])
					if bottom < rt.restLow then
						rt.base += Vector3.new(0, rt.restLow - bottom, 0)
					end
				end
			end
		elseif kind == "leg" then
			local ang = 0
			local lift = 0
			local legPh = ph + g.phase
			if g.mode == "swing" then
				local legAmp = A.leg
				if family == "heavy" then
					legAmp = A.legHeavy
				elseif rig.plan == "crab" then
					legAmp = A.legCrab
				elseif rig.plan == "insect" then
					legAmp = A.legInsect
				elseif family == "bird" then
					legAmp = A.legBird
				end
				if rt.walkLegs then
					ang = fitted(legAmp * m * math.sin(legPh), -g.hi, g.hi, legAmp)
					lift = math.min(A.stepLift * g.length * m * math.max(0, math.cos(legPh)), g.lo) * k * (1 - sl)
				end
				if settle > 0 then
					local reach = math.min(A.slide, g.hi)
					local bend = if g.rank == 0 then 0.24 * sit + 0.46 * sleep + 0.65 * stretch else settle
					ang = ang * (1 - settle) + reach * bend
				end
				if sl > 0 then
					-- the belly slide: front legs reach forward, hind legs back (blended in and out)
					local reach = math.min(A.slide, g.hi) * amp
					ang += ((if g.rank == 0 then reach else -reach) - ang) * sl
				end
				ang = math.clamp(ang, -g.hi, g.hi)
				if sl > 0 or settle > 0 then
					footsUp = math.min(footsUp, PetRig.riseAt(g, ang) * k + lift)
				end
				lift += PetRig.liftAt(g, ang) * k
				offsets[gi] = about(p, CFrame.Angles(ang, 0, 0)) + Vector3.new(0, lift, 0)
			elseif rt.walkLegs and sl < 1 then
				local contact = math.max(0, math.cos(legPh)) * g.hi
				local slide = -A.footSlide * H * m * g.hi * math.sin(legPh)
				offsets[gi] = CFrame.new(0, A.footLift * H * m * contact * (1 - sl), slide * (1 - sl))
			end
		elseif kind == "head" then
			local pitch, yaw, roll = 0, 0, 0
			if family == "snake" then
				pitch = A.snakeHead * (idle + 0.4 * m)
			elseif family == "bird" then
				yaw = A.look * idle * lookAt(t, 3.2 + 1.6 * st.seed)
				pitch = A.nod * 0.6 * m * math.sin(ph)
			elseif fairy then
				local sway = math.sin(st.bob - 0.40)
				if maid then
					pitch = rad(1.8) * sway * idle - rad(10) * he
					yaw = rad(3) * idle * math.sin(st.bob + 0.15)
				elseif courier then
					pitch = rad(6) * he - rad(3) * m
					yaw = -rad(12) * he
					roll = -rad(5) * he * math.sin(4 * math.pi * hu)
				else
					pitch = rad(3) * sway * idle - rad(4) * he
					roll = rad(3) * idle * sway - rad(7) * he
				end
			elseif not PetAnim.NO_HEAD_BOB[rig.plan] then
				local nod = if family == "heavy" then A.nodHeavy else A.nod
				pitch = nod * m * PetAnim.keep(2 * st.hz, st.dt) * math.sin(2 * ph)
					+ 0.4 * nod * idle * math.sin(2 * math.pi * 0.3 * t)
				roll = A.tilt * idle * lookAt(t, 4.5 + 2 * st.seed)
			end
			if family == "snake" then
				pitch += SNAKE_HAPPY * he
			elseif not fairy then
				roll += HAPPY_ROLL * he
			end
			if c then
				local lift = yawn + joy - sleep - 0.65 * stretch
				local nod = if family == "heavy" or family == "bird" then rad(3) else A.nod
				if family == "snake" then
					pitch += SNAKE_HAPPY * (yawn + joy) + A.snakeHead * stretch
				elseif not PetAnim.NO_HEAD_BOB[rig.plan] then
					pitch += (nod * lift - pitch) * math.min(1, math.abs(lift))
					roll += A.tilt * 0.7 * (sleep - yawn)
				end
			end
			-- within what the fit leaves the head (no turning into a wing, arm or tail)
			local off = about(p, CFrame.Angles(pitch * g.hi, yaw * g.hi, roll * g.hi))
			if rig.plan == "serpent" then
				off = off + Vector3.new(segFirstX * 0.8, 0, 0)
			end
			offsets[gi] = off
		elseif kind == "tail" then
			local link = g.rank - 1
			local grow = 1 + A.tailGrow * link
			local lag = A.tailLag * link + g.phase
			local a, peak
			if family == "swimmer" or family == "heavy" then
				-- the stroke follows the main cycle; the happy wag rides on top and fades with it
				local stroke = if family == "swimmer" then rad(18) else rad(8)
				local strokeAmp = stroke * (m + 0.5 * idle) * grow
				local happyAmp = A.tailHappy * he * grow
				peak = math.max(stroke * grow, strokeAmp + happyAmp)
				a = strokeAmp * math.sin(ph - lag) + happyAmp * math.sin(st.wag - lag)
			else
				local wagAmp = (A.tail * m + A.tailIdle * idle + A.tailHappy * he) * grow
				peak = math.max(A.tail * grow, wagAmp)
				a = wagAmp * math.sin(st.wag - lag)
			end
			-- scaled into the fitted range, never pressed flat against it (a held wag then flipped sides
			-- in a frame or two: audit 2026-12-05)
			a = fitted(a, -g.hi, g.hi, peak)
			local rot = CFrame.fromAxisAngle(g.axis, a)
			local own = about(p, rot)
			offsets[gi] = if g.parent > 0 then offsets[g.parent] * own else own
		elseif kind == "wing" or kind == "fin" then
			local a = 0
			local isWing = kind == "wing"
			-- the motion's own peak up and down (radians) and how far it can reach now
			local peak, peakLo, env = 0, 0, 0
			if fairy then
				a, peak = fold, FAIRY_FOLD
			elseif family == "flyer" then
				local beat = 0.5 + 0.5 * math.sin(ph)
				local down = g.elev >= -0.6
				-- a full beat in flight, 0.55 of it hovering, blended (a switch at move 0.5 jumped the
				-- wings when a flyer stopped; audit 2026-12-05)
				local up = A.wing * (0.55 + 0.45 * st.move) * amp
				a = up * beat + (if down then -A.wingDown * amp * (1 - beat) else 0)
				peak, peakLo, env = A.wing, if down then A.wingDown else 0, up
			elseif family == "heavy" and isWing then
				-- The grounded dragons lift their wings once per stride. Ease
				-- into the lift, then push down as the planted feet take weight.
				-- On sparse frames use the same smooth cycle without the accent.
				local sweep = (A.dragonWing * m + A.finIdle * idle) * PetAnim.keep(st.hz, st.dt)
				local beat = ph - 0.26 * st.detail * math.sin(ph)
				a = sweep * (0.5 + 0.5 * math.sin(beat))
				peak, env = A.dragonWing, sweep
			elseif family == "bird" or (family == "quadruped" and isWing) then
				-- bursts of three flaps while moving, a shuffle now and then at rest
				local tb = st.flap / PetAnim.FLAP_TIME
				local flapKeep = PetAnim.keep(PetAnim.FLAPS / PetAnim.FLAP_TIME, st.dt)
				local flap = if tb < 1 and flapKeep > 0 then math.sin(math.pi * PetAnim.FLAPS * tb) ^ 2 else 0
				local shuffle = math.max(0, lookAt(t * 1.3, 3.5 + st.seed * 2))
				local moveAmp = if family == "bird" then A.wing else A.wingShuffle
				a = moveAmp * m * flap * flapKeep + A.wingShuffle * idle * shuffle
				peak = math.max(moveAmp, A.wingShuffle)
				env = moveAmp * m * flapKeep + A.wingShuffle * idle
				-- The slow lift continues even as speed changes the burst interval.
				if family == "bird" and flapKeep < 1 and m > 0 then
					local sweep = moveAmp * m * 0.32 * (1 - flapKeep) * PetAnim.keep(GLIDE_HZ, st.dt)
					a += sweep * math.sin(math.pi * (t * GLIDE_HZ + st.seed)) ^ 2
					env += sweep
				end
			elseif family == "swimmer" or family == "heavy" then
				local finAmp = if family == "heavy" then rad(12) else A.fin
				-- A paddle on a heavy walker can sweep twice just as its gait
				-- comes to a stop. At distance draw one round stroke per cycle.
				local detail = if family == "heavy" and kind == "fin" then st.detail else 1
				local sweep = (finAmp * m + A.finIdle * idle) * PetAnim.keep((1 + detail) * st.hz, st.dt)
				local stroke = math.sin(2 * ph)
				if detail < 1 then
					stroke += (math.sin(ph) - stroke) * (1 - detail)
				end
				a = sweep * (0.5 + 0.5 * stroke)
				peak, env = math.max(finAmp, A.finIdle), sweep
			end
			if not fairy and st.happy > 0 then
				local flutter = A.wing * 0.60 * he * PetAnim.keep(HAPPY_FLUTTER, st.dt)
				a += flutter * (0.5 + 0.5 * math.sin(2 * math.pi * HAPPY_FLUTTER * hu))
				env += flutter
			end
			if not fairy and family == "flyer" then
				a *= 1 - settle
			end
			a *= 1 - sl -- folded in the belly slide
			-- inside wingLimit narrowed by the fit, the flap's shape kept (a happy flutter on top scales
			-- the whole swing down rather than pressing it into the stop)
			a = fitted(a, g.lo, g.hi, math.max(peak, env), peakLo)
			offsets[gi] = about(p, wingTurn(rig, g.side, a))
		elseif kind == "arm" then
			local a
			if family == "swimmer" then
				local wave = math.sin(ph - g.pivot.X * 3 - g.pivot.Z * 3)
				a = (A.arm * m + A.arm * 0.5 * idle) * wave
			else
				-- in turn, or together when they hold one thing (PetRig: the arms' phase)
				a = A.arm * m * math.sin(ph + math.pi + g.phase)
					+ A.arm * 0.4 * idle * math.sin(2 * math.pi * 0.5 * t + (if g.phase > 0 then 1 else -1))
			end
			local own = about(p, CFrame.fromAxisAngle(g.axis, fitted(a, -g.hi, g.hi, A.arm)))
			offsets[gi] = if g.parent > 0 then offsets[g.parent] * own else own
		elseif kind == "seg" and rig.plan == "octopus" then
			-- Pump the mantle and steer the crown against the body's yaw.
			-- The short delay down to the arm tips reads as one swimming stroke.
			local strength = m + 0.5 * idle
			if g.rank == 1 then
				offsets[gi] = CFrame.new(0, 0.014 * H * strength * math.sin(ph), 0)
			else
				offsets[gi] = about(p, CFrame.Angles(0, -g.hi * strength * math.sin(ph - 0.5), 0))
			end
		elseif kind == "seg" then
			local link = g.rank - 1
			local segs = rig.byKind.seg
			local n = if segs then #segs else 0
			local w = 0.35 + 0.65 * (if n > 1 then link / (n - 1) else 0)
			local width = 0
			local part = rig.parts[g.parts[1]]
			if part then
				width = math.min(part.size.X, part.size.Z)
			end
			local waveAmp = (m + 0.5 * idle + 0.6 * he) * w
			-- The airborne chain trails the hover cycle, independent of fast wing beats.
			local wave = if family == "flyer" then st.bob else ph
			local s = math.sin(wave - A.snakeLag * link)
			local x = A.snakeWave * width * k * waveAmp * s
			local yaw = A.snakeYaw * waveAmp * math.cos(wave - A.snakeLag * link)
			if link == 0 then
				segFirstX = x
			end
			offsets[gi] = about(p, CFrame.Angles(0, yaw, 0)) + Vector3.new(x, 0, 0)
		end
	end
	-- the belly slide reaches the legs out front and back: lower the pet onto its feet or belly,
	-- whichever comes down first, instead of hovering on raised feet (audit 2026-12-05)
	if footsUp < math.huge then
		local drop = math.max(sl, settle) * math.min(footsUp, rt.clearance * rt.scale)
		rt.base = CFrame.new(0, rt.base.Y - drop, 0) * rt.base.Rotation
	end
end

-- Compose ------------------------------------------------------------------------------------------------

-- Sets the rest pose to model scale `scale` (Model:GetScale(); only huge followers change it).
function PetAnim.setScale(rt: Runtime, scale: number)
	if math.abs(scale - rt.scale) < 1e-5 then
		return
	end
	rt.scale = scale
	rt.k = rt.h0 * scale
	for i, cf in rt.rest0 do
		rt.rest[i] = CFrame.new(cf.Position * scale) * cf.Rotation
		rt.size[i] = rt.size0[i] * scale
	end
	rt.restLow = restLow(rt)
end

-- Writes rt.pose (each part in pivot space), rt.out (each part's world CFrame for the model pivot
-- `pivot`) and rt.outSize while squashing.
function PetAnim.compose(rt: Runtime, pivot: CFrame)
	local rig = rt.rig
	local base = rt.base
	local up = base * rt.upper
	local world = rt.world
	for gi, g in rig.groups do
		-- walking legs stay planted under the body's bob and sway; a hopping bird's or a flyer's ride with it
		world[gi] = (if g.kind == "leg" and rt.walkLegs then base else up) * rt.offsets[gi]
	end
	local pose, out, rest, partGroup = rt.pose, rt.out, rt.rest, rig.partGroup
	if rt.squashing then
		local S = rt.squash
		local size, outSize = rt.size, rt.outSize
		local low = math.huge
		for i, cf in rest do
			local r = cf.Rotation
			local at = CFrame.new(cf.Position * S) * r
			-- each local axis stretches by the squash along it
			local x, y, z = r.RightVector, r.UpVector, r.LookVector
			local sx = math.sqrt((S.X * x.X) ^ 2 + (S.Y * x.Y) ^ 2 + (S.Z * x.Z) ^ 2)
			local sy = math.sqrt((S.X * y.X) ^ 2 + (S.Y * y.Y) ^ 2 + (S.Z * y.Z) ^ 2)
			local sz = math.sqrt((S.X * z.X) ^ 2 + (S.Y * z.Y) ^ 2 + (S.Z * z.Z) ^ 2)
			local s0 = size[i]
			local sized = Vector3.new(s0.X * sx, s0.Y * sy, s0.Z * sz)
			outSize[i] = sized
			pose[i] = at
			low = math.min(low, bottomOf(at, sized))
		end
		-- a widened tilted part reaches lower: lift so nothing goes under the rest floor line
		local frame = up * CFrame.new(0, math.max(0, rt.restLow - low), 0)
		for i = 1, #rest do
			pose[i] = frame * pose[i]
		end
	else
		for i, cf in rest do
			pose[i] = world[partGroup[i]] * cf
		end
	end
	if rt.crouch > 0 then
		local h = 1 - rt.crouch
		local q = h * h - 1
		local low = math.huge
		for i, cf in pose do
			local scaled = cf - Vector3.new(0, cf.Y * rt.crouch, 0)
			local x, y, z = cf.RightVector.Y, cf.UpVector.Y, cf.LookVector.Y
			local size = rt.size[i]
				* Vector3.new(math.sqrt(1 + q * x * x), math.sqrt(1 + q * y * y), math.sqrt(1 + q * z * z))
			rt.outSize[i] = size
			pose[i] = scaled
			low = math.min(low, bottomOf(scaled, size))
		end
		if low < rt.restLow then
			local lift = Vector3.new(0, rt.restLow - low, 0)
			for i, cf in pose do
				pose[i] = cf + lift
			end
		end
	end
	-- In reduced motion no squash or crouch refreshed the sizes. Start
	-- from the current scale before the drawer sets just the lid strokes.
	if rt.staticLids then
		table.move(rt.size, 1, #rt.size, 1, rt.outSize)
	elseif rt.blink > 0 then
		local mouth, c = rt.mouth, rt.companion
		if mouth and c and c.yawn > 0 then
			local size = rt.outSize[mouth]
			rt.outSize[mouth] = Vector3.new(size.X, size.Y * (1 + 1.55 * c.yawn), size.Z)
		end
		for i, eye in rt.lids do
			local cf = pose[i]
			local size = rt.outSize[i]
			rt.outSize[i] = Vector3.new(size.X, size.Y * (1 - rt.blink), size.Z)
			local dy = (pose[eye].Position - cf.Position):Dot(cf.UpVector)
			pose[i] = cf + cf.UpVector * (dy * rt.blink)
		end
	end
	for i = 1, #rest do
		out[i] = pivot * pose[i]
	end
end

-- One update of a drawn pet: clocks, pose, part CFrames for `pivot` at model scale `scale`.
function PetAnim.update(rt: Runtime, dt: number, speed: number, mode: Mode, low: boolean, scale: number, pivot: CFrame)
	PetAnim.setScale(rt, scale)
	PetAnim.step(rt, dt, speed, mode)
	PetAnim.pose(rt, mode, low)
	PetAnim.compose(rt, pivot)
end

-- The rest pose (every offset identity) for `pivot`, into rt.pose, rt.out and rt.outSize.
function PetAnim.restPose(rt: Runtime, pivot: CFrame)
	rt.staticLids = false
	rt.blink = 0
	for i, cf in rt.rest do
		rt.pose[i] = cf
		rt.out[i] = pivot * cf
		rt.outSize[i] = rt.size[i]
	end
end

-- Model pivot ---------------------------------------------------------------------------------------
-- The controller writes every part round the model's pivot and sets the body's PivotOffset so that
-- Model:GetPivot() keeps answering the unposed pivot (FollowerController and the others keep moving
-- the model with PivotTo and ScaleTo). Two engine facts (Creator Docs, CFrame) make that a feedback
-- loop when the offset is derived from what is read back: CFrame:Inverse() transposes the rotation,
-- which undoes only an orthonormal one, and BasePart.CFrame orthonormalizes what it is given while
-- PivotOffset keeps it as given. Before 2026-12-04 the controller wrote
-- PivotOffset = out[body]:Inverse() * GetPivot(); with G the pivot read back, the next one was the
-- orthonormal body times L^T * G^T * G (L the body's pose), so the pivot rotation's error from
-- orthonormal doubled every frame (squared its scale): within about 20 frames each animated
-- pet's parts collapsed onto the pivot's vertical axis (or flew off), because yaw-only turns leave the
-- vertical axis exact. Lune's Inverse is a true inverse, so the specs never saw it (tests/EnginePivot
-- now does what the engine does). So:
--   * PetAnim.bodyOffset: the body's pose (pivot space, from the rig and the clocks) inverted; never
--     anything read back from the model;
--   * PetAnim.pivotFrom: the pivot read back is the last one written while it matches it (nothing
--     accumulates frame after frame), and is taken orthonormalized when another controller moved the
--     model.
PetAnim.PIVOT_MOVE = 1e-3 -- studs: a read-back pivot this close to the last one is the last one ...
PetAnim.PIVOT_TURN = 1e-4 -- ... with each axis this close too

-- The pivot to pose round for the model's measured pivot (Model:GetPivot()).
function PetAnim.pivotFrom(rt: Runtime, measured: CFrame): CFrame
	local last = rt.pivot
	if
		last
		and (measured.Position - last.Position).Magnitude <= PetAnim.PIVOT_MOVE
		and (measured.RightVector - last.RightVector).Magnitude <= PetAnim.PIVOT_TURN
		and (measured.UpVector - last.UpVector).Magnitude <= PetAnim.PIVOT_TURN
		and (measured.LookVector - last.LookVector).Magnitude <= PetAnim.PIVOT_TURN
	then
		return last
	end
	local pivot = measured:Orthonormalize()
	rt.pivot = pivot
	return pivot
end

-- The PivotOffset for the model's PrimaryPart (part `index`) after writing rt.out: its pose inverted,
-- so PrimaryPart.CFrame * PivotOffset is the pivot the pose was written round.
function PetAnim.bodyOffset(rt: Runtime, index: number): CFrame
	return rt.pose[index]:Orthonormalize():Inverse()
end

-- Budget ---------------------------------------------------------------------------------------------------

export type Slot = {
	dist: number, -- studs from the camera
	visible: boolean, -- on screen (or nearly)
	parts: number,
	tier: number, -- out: 2 every frame, 1 at SLOW_DT, 0 hold
}

local function byDist(a: Slot, b: Slot): boolean
	return a.dist < b.dist
end

-- Sorts `list` nearest first and gives each its tier: the nearest FULL_MAX visible within FULL_DIST
-- (and within PART_BUDGET parts) every frame, the other visible ones within SLOW_DIST at SLOW_DT, the
-- rest hold. Returns the counts (full, slow).
function PetAnim.rank(list: { Slot }): (number, number)
	table.sort(list, byDist)
	local full, slow, parts = 0, 0, 0
	for _, s in list do
		if not s.visible or s.dist > PetAnim.SLOW_DIST or s.dist ~= s.dist then
			s.tier = 0
		elseif s.dist <= PetAnim.FULL_DIST and full < PetAnim.FULL_MAX and parts + s.parts <= PetAnim.PART_BUDGET then
			s.tier = 2
			full += 1
			parts += s.parts
		else
			s.tier = 1
			slow += 1
		end
	end
	return full, slow
end

return PetAnim
