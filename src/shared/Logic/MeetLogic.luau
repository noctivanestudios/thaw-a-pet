--!strict
-- EXP-01 Living Field, slice S4 P3 Calm meeting (C:/Noctivane/Sandbox/thaw-a-pet/exp-living-field, BRIEF.md
-- P3 and PLAN.md S4). Pure rules of the meeting that replaces the chase while the experiment flag is on
-- (Systems/Catch `run.meet`, wired by Systems/ExpMeet; flag off, nothing here runs). A freed pet is wary, not
-- fleeing: it keeps a distance from its owner. While the owner stays calm (closing on it at most CALM_CLOSE
-- studs/s, measured from server-validated positions, and not up in a jump) it comes closer, and the catch ring
-- fills while their net covers it. An owner who rushes at it or jumps within its kept distance startles it:
-- it dashes off a little (State "burst", the chase's own puff) and keeps a wider distance. The ring never
-- drains and no clock fails the meeting: only the chase's far safety re-freezes it (refreezeWhy).
--
-- Temperament by archetype (Config/LivingField Meet.temperaments): the Runner is skittish but curious, the
-- Heavy shy (a wider distance, a longer stillness), the Flyer circles its owner, the Vaulter hops round them,
-- the Blinker blinks closer (the chase's blink tell, mark and vanish states), and the Zigzagger plays: it keeps
-- CatchLogic.steer's dashes and cuts while its owner comes for it, comes back when they stop, and its ring
-- fills whenever the net covers it. Followers and the Steady skill calm it faster (help). It walks by the
-- chase's ground rules (CatchLogic.walkStep); every temperament but the Zigzagger follows its owner, so the
-- leash round its block does not hold it (the zone edge does).
--
-- No Instances, no services: Systems/Catch runs it at 10 Hz; tests/Meet.spec and tools/sim/catch_sim.luau
-- --meet call it with plain values.

local LivingField = require(script.Parent.Parent.Config.LivingField)
local CatchLogic = require(script.Parent.CatchLogic)

local MeetLogic = {}

local C = LivingField.Meet

export type Temperament = {
	style: string, -- "keep" | "circle" | "hop" | "blink" | "play"
	plays: boolean?, -- the Zigzagger: the chase's steering while its owner comes for it
	keep: number,
	meet: number,
	calmNeed: number,
	approach: number,
	walk: number,
	wobble: number?,
	startleMargin: number?,
	rush: number?,
	backOff: number?,
	startleFor: number?,
	startleOver: number?,
	circle: number?,
	hopEvery: number?,
	hopFor: number?,
	hopLen: number?,
	hopArc: number?,
	hopHeight: number?,
	flipEvery: number?,
	blinkEvery: number?,
	blinkMin: number?,
	blinkMax: number?,
	blinkTell: number?,
	blinkHide: number?,
}

-- One meeting (Systems/Catch keeps it on the run).
export type Meet = {
	arch: string,
	t: Temperament,
	body: number, -- the pet's half length, kept over its distances
	want: number, -- studs it keeps from its owner now
	calmFor: number, -- seconds the owner has been calm in a row
	closing: number, -- the owner's smoothed speed towards it (studs/s; negative: away)
	dist: number, -- studs from the owner's validated position at the last sense
	last: Vector3?, -- the owner's last validated position ...
	lastAt: number, -- ... and when
	valid: boolean, -- the last sense had a validated position
	airborne: boolean, -- ... up in a jump
	help: number, -- followers and Steady (MeetLogic.help)
	steady: number, -- the Steady skill's drain cut (0 without it; Systems/Catch)
	startle: number, -- seconds left of the startle's dash
	startleCd: number,
	startleDir: Vector3,
	startles: number,
	moving: boolean,
	orbit: number, -- +1 | -1 the way it goes round its owner (0: not chosen yet)
	wob: number,
	hopAt: number, -- seconds before the next hop
	hopLeft: number, -- seconds left of the hop under way
	hopDir: Vector3,
	hopSpeed: number,
	hops: number,
	blinkCd: number,
	blinks: number,
	playing: boolean, -- the Zigzagger runs its chase steering now
}

function MeetLogic.temperament(archetypeId: string): Temperament
	local all = C.temperaments :: any
	return (all[archetypeId] or all.runner) :: Temperament
end

-- A meeting with a pet of `archetypeId`; `body`: its half length (studs, at most BODY_MAX).
function MeetLogic.new(archetypeId: string, body: number?): Meet
	local t = MeetLogic.temperament(archetypeId)
	local b = if type(body) == "number" and body == body and body > 0 then math.min(body, C.BODY_MAX) else 0
	return {
		arch = archetypeId,
		t = t,
		body = b,
		want = t.keep + b,
		calmFor = 0,
		closing = 0,
		dist = math.huge,
		last = nil,
		lastAt = 0,
		valid = false,
		airborne = false,
		help = 1,
		steady = 0,
		startle = 0,
		startleCd = 0,
		startleDir = Vector3.new(0, 0, 1),
		startles = 0,
		moving = false,
		orbit = 0,
		wob = 0,
		hopAt = 0,
		hopLeft = 0,
		hopDir = Vector3.new(0, 0, 1),
		hopSpeed = 0,
		hops = 0,
		blinkCd = 0,
		blinks = 0,
		playing = false,
	}
end

-- How much faster calm comes: `followers` with their owner (FOLLOWER_HELP each, at most FOLLOWER_CAP) and the
-- Steady skill (`steady`: its drain cut), at most HELP_MAX.
function MeetLogic.help(followers: number, steady: number): number
	local n = if type(followers) == "number" and followers == followers
		then math.clamp(math.floor(followers), 0, C.FOLLOWER_CAP)
		else 0
	local s = if type(steady) == "number" and steady == steady then math.clamp(steady, 0, 1) else 0
	return math.min(C.HELP_MAX, 1 + C.FOLLOWER_HELP * n + C.STEADY_HELP * s)
end

-- Whether a root at `rootY` is up in a jump over the ground at `groundY` (nil: none within reach).
function MeetLogic.airborne(rootY: number, groundY: number?): boolean
	return groundY == nil or rootY - groundY > CatchLogic.STAND + C.JUMP_LIFT
end

function MeetLogic.calm(m: Meet): boolean
	return m.valid and not m.airborne and m.startle <= 0 and m.closing <= C.CALM_CLOSE
end

-- Whether the ring may fill now while the net covers it: the owner is calm and gives it its room (no closer than
-- its kept distance less EASE: an owner who ran up and stands over it waits until it has come in by itself, or
-- backed off). The Zigzagger plays: any owner whose position was validated.
function MeetLogic.accepts(m: Meet): boolean
	if m.t.plays then
		return m.valid
	end
	return MeetLogic.calm(m) and m.dist >= m.want - C.EASE
end

-- The owner's validated position now (`owner`; nil: none this tick) and whether they are up in a jump: their
-- speed towards the pet (its own steps do not count), smoothed, and how long they have been calm.
function MeetLogic.sense(m: Meet, owner: Vector3?, pet: Vector3, airborne: boolean, now: number)
	if not owner then
		m.valid, m.airborne, m.last, m.calmFor = false, false, nil, 0
		return
	end
	local last, gap = m.last, now - m.lastAt
	m.last, m.lastAt, m.valid, m.airborne = owner, now, true, airborne == true
	m.dist = Vector2.new(pet.X - owner.X, pet.Z - owner.Z).Magnitude
	if last and gap > 1e-4 and gap <= C.SENSE_GAP then
		local vx, vz = (owner.X - last.X) / gap, (owner.Z - last.Z) / gap
		local closing = 0
		-- faster than any walk: a respawn or a server move, not a run
		if vx * vx + vz * vz <= CatchLogic.OWNER_RUN_MAX * CatchLogic.OWNER_RUN_MAX then
			local dx, dz = pet.X - owner.X, pet.Z - owner.Z
			local d = math.sqrt(dx * dx + dz * dz)
			closing = if d > 1e-3 then (vx * dx + vz * dz) / d else math.sqrt(vx * vx + vz * vz)
		end
		m.closing += (closing - m.closing) * (1 - math.exp(-gap / C.SMOOTH))
		m.calmFor = if MeetLogic.calm(m) then m.calmFor + gap else 0
	else
		if not last or gap > C.SENSE_GAP then
			m.closing = 0 -- a fresh estimate
		end
		if not MeetLogic.calm(m) then
			m.calmFor = 0
		end
	end
end

-- The startle rule: an owner within its kept distance + startleMargin who closes on it at `rush` or more, or
-- jumps. Never during a startle or STARTLE_GAP after one, never for the Zigzagger (it plays instead).
function MeetLogic.startles(m: Meet, dist: number): boolean
	local t = m.t
	if t.plays or not m.valid or m.startle > 0 or m.startleCd > 0 then
		return false
	end
	if dist > m.want + (t.startleMargin or 0) then
		return false
	end
	return m.airborne or m.closing >= (t.rush or math.huge)
end

-- One ring step: it fills at `rate` x FILL while `open` (the net covers it and it accepts) and not `paused`
-- (out of sight); otherwise it stays. It never drains.
function MeetLogic.fill(ring: number, open: boolean, dt: number, rate: number, paused: boolean?): number
	if paused or not open or not (dt > 0) or not (rate > 0) or rate == math.huge then
		return ring
	end
	return math.max(ring, math.min(1, ring + rate * C.FILL * dt))
end

-- The chase's re-freeze reasons (CatchLogic.refreezeStep) a meeting keeps: only the far safety (no timeout).
function MeetLogic.refreezeWhy(why: string?): string?
	return if why == "far" then why else nil
end

-- What the client draws (the runner's State, with the chase's mark and peak): "burst" while startled (the
-- chase's puff), the blink or the Zigzagger's chase states, else "running" (standing, it idles).
function MeetLogic.state(m: Meet, r: CatchLogic.Runner): (string, Vector3?, number?)
	if m.startle > 0 then
		return "burst", nil, nil
	end
	if r.act ~= nil or m.playing then
		return CatchLogic.state(r)
	end
	return "running", nil, nil
end

-- The spot it comes to at last: `meet` + its body, at most MEET_IN of the owner's net radius.
function MeetLogic.meetAt(m: Meet, reach: number?): number
	local r = if type(reach) == "number" and reach > 0 then reach else CatchLogic.netRadius(0)
	return math.min(m.t.meet + m.body, r * C.MEET_IN)
end

-- Its walk: `walk` x its archetype's top speed x the zone's speed, never over the zone's walk.
function MeetLogic.walkSpeed(m: Meet, w: CatchLogic.World): number
	local tu = CatchLogic.TUNING[m.arch] or CatchLogic.TUNING.runner
	local s = tu.speed * (w.speedMult or 1) * m.t.walk
	local cap = w.maxSpeed
	return if cap then math.min(s, cap) else s
end

local function hdist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- The horizontal unit of `v`, or of `fallback` when `v` is too short.
local function flatOr(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude > 1e-3 then
		return f.Unit
	end
	local g = Vector3.new(fallback.X, 0, fallback.Z)
	return if g.Magnitude > 1e-3 then g.Unit else Vector3.new(0, 0, 1)
end

local function rotate(v: Vector3, a: number): Vector3
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c + v.Z * s, 0, v.Z * c - v.X * s)
end

-- The world it walks in: the Zigzagger plays round its block (the chase's leash); every other temperament
-- follows its owner, so its leash centre is where it stands (the zone edge still holds it).
local function walkWorld(m: Meet, r: CatchLogic.Runner, w: CatchLogic.World): CatchLogic.World
	if m.t.plays then
		return w
	end
	local lw = table.clone(w)
	lw.home = r.pos
	return lw
end

-- The Flyer's flutter (its archetype's bob, drawn only), as in the chase.
local function bob(m: Meet, r: CatchLogic.Runner)
	local tu = CatchLogic.TUNING[m.arch]
	if tu and tu.bob then
		r.hop = tu.bob * (0.5 + 0.5 * math.sin(2 * math.pi * r.phase / (tu.bobEvery or 0.9)))
	end
end

-- Stands where it is, facing `face`.
local function stand(r: CatchLogic.Runner, lw: CatchLogic.World, dt: number, face: Vector3)
	CatchLogic.walkStep(r, lw, dt, face, 0, face)
end

-- The blink under way (the chase's act: State "blinkTell" with its mark, then "vanished"): it shimmers where
-- it stands, jumps to the mark and stays out of sight blinkHide (the ring pauses), then stands there.
local function blinkStep(m: Meet, r: CatchLogic.Runner, a: CatchLogic.Act, dt: number, owner: Vector3)
	a.left -= dt
	r.started, r.blinked, r.pullRays, r.speed, r.hop = nil, false, 0, 0, 0
	r.age += dt
	r.phase += dt
	if a.stage == "tell" then
		r.vanished = false
		if a.left <= 1e-6 then
			local to = a.to :: Vector3
			r.pos, r.supported = to, to
			r.blinked, r.vanished = true, true
			local hide = m.t.blinkHide or 0.3
			a.stage, a.left, a.dur = "hide", hide, hide
			m.blinks += 1
		end
	else
		r.vanished = true
		if a.left <= 1e-6 then
			r.act, r.vanished = nil, false
			r.heading = flatOr(owner - r.pos, r.heading)
		end
	end
end

-- Starts a blink of up to blinkMax towards its spot when the line is clear and the mark has floor (checked
-- now, as the chase's tell shows its mark at once). False: it walks on and tries again BLINK_RETRY later.
local function startBlink(m: Meet, r: CatchLogic.Runner, lw: CatchLogic.World, dt: number, to: Vector3): boolean
	local t = m.t
	local e = Vector3.new(to.X, 0, to.Z).Magnitude
	local dir = Vector3.new(to.X, 0, to.Z) / e
	local ghost = table.clone(r)
	if not CatchLogic.rushStep(ghost, lw, dt, dir, math.min(e, t.blinkMax or e)) then
		m.blinkCd = C.BLINK_RETRY
		return false
	end
	local tell = t.blinkTell or 0.5
	r.act = {
		kind = "blink",
		stage = "tell",
		left = tell,
		dur = tell,
		dir = dir,
		to = ghost.pos,
		height = 0,
		cuts = 0,
		side = 0,
	}
	m.blinkCd = t.blinkEvery or 3
	m.moving = false
	stand(r, lw, dt, dir)
	return true
end

-- The Vaulter: a hop of up to hopLen towards its kept distance, hopArc of it round its owner, every hopEvery
-- after it lands (its arc drawn with `hop`); between hops it stands facing them.
local function hopStep(
	m: Meet,
	r: CatchLogic.Runner,
	lw: CatchLogic.World,
	dt: number,
	owner: Vector3,
	away: Vector3,
	keepAt: number
)
	local t = m.t
	local hopFor = t.hopFor or 0.45
	if m.hopLeft <= 0 then
		m.hopAt -= dt
		local target = owner + rotate(away, m.orbit * (t.hopArc or 0) / math.max(keepAt, 2)) * keepAt
		local to = Vector3.new(target.X - r.pos.X, 0, target.Z - r.pos.Z)
		local e = to.Magnitude
		if m.hopAt > 0 or e < C.GO then
			stand(r, lw, dt, -away)
			return
		end
		m.hopDir = to / e
		m.hopSpeed = math.min(e, t.hopLen or 3) / hopFor
		m.hopLeft = hopFor
		m.hopAt = t.hopEvery or 0.6
		m.hops += 1
		if m.hops % (t.flipEvery or 3) == 0 then
			m.orbit = -m.orbit
		end
	end
	m.hopLeft -= dt
	CatchLogic.walkStep(r, lw, dt, m.hopDir, m.hopSpeed)
	r.hop = (t.hopHeight or 1.4) * math.sin(math.pi * math.clamp(1 - m.hopLeft / hopFor, 0, 1))
end

-- One server step of the pet (the owner's signals from the last `sense`): its kept distance, a startle, then
-- its temperament's way of keeping that distance. `w.owner` is where its owner stands now.
function MeetLogic.step(m: Meet, r: CatchLogic.Runner, w: CatchLogic.World, dt: number, rng: Random)
	dt = math.clamp(dt, 0, CatchLogic.MAX_STEP)
	local t = m.t
	if m.orbit == 0 then
		m.orbit = if rng:NextNumber() < 0.5 then -1 else 1
	end
	m.startleCd = math.max(0, m.startleCd - dt)
	m.blinkCd = math.max(0, m.blinkCd - dt)
	local owner = w.owner
	local seen = if m.valid and m.last then m.last :: Vector3 else owner
	local dist = hdist(r.pos, seen)
	local calm = MeetLogic.calm(m)
	-- calm long enough: its kept distance shrinks towards its meeting spot (never grows back by itself)
	if calm and m.calmFor >= t.calmNeed / m.help then
		m.want = math.max(MeetLogic.meetAt(m, w.reach), m.want - t.approach * m.help * dt)
	end
	-- the Zigzagger plays: the chase's own steering while its owner comes for it, until they stay calm and its
	-- trick is over
	if t.plays then
		local curious = calm and m.calmFor >= t.calmNeed / m.help
		if m.playing then
			m.playing = not curious or r.act ~= nil or r.trick > 0
		else
			m.playing = m.valid and not calm
		end
		if m.playing then
			CatchLogic.steer(r, m.arch, w, dt, rng)
			return
		end
	end
	local lw = walkWorld(m, r, w)
	local a = r.act
	if a and a.kind == "blink" then
		if a.stage == "tell" and MeetLogic.startles(m, dist) then
			r.act = nil -- a startle breaks the tell (its mark goes with the state)
		else
			blinkStep(m, r, a, dt, owner)
			return
		end
	end
	-- startled: a short dash away, then a wider distance
	if m.startle <= 0 and MeetLogic.startles(m, dist) then
		local backOff = t.backOff or 0
		m.startle = t.startleFor or 0.5
		m.startleCd = m.startle + C.STARTLE_GAP
		m.want = math.min(m.want + backOff, t.keep + m.body + backOff)
		m.calmFor = 0
		m.startles += 1
		m.moving = false
		m.hopLeft = 0
		m.startleDir = rotate(flatOr(r.pos - seen, -r.heading), rng:NextNumber(-C.STARTLE_SPREAD, C.STARTLE_SPREAD))
	end
	if m.startle > 0 then
		m.startle -= dt
		local speed = CatchLogic.dashSpeed(CatchLogic.walkOf(w, m.arch), t.startleOver, 0)
		CatchLogic.walkStep(r, lw, dt, m.startleDir, speed)
		bob(m, r)
		return
	end
	local away = flatOr(r.pos - owner, -r.heading)
	-- the distance it keeps now: its kept distance while the owner is calm; otherwise it never comes closer
	local keepAt = if calm then m.want else math.max(m.want, hdist(r.pos, owner))
	if t.style == "hop" then
		hopStep(m, r, lw, dt, owner, away, keepAt)
		return
	end
	-- its spot: that far from the owner, ahead on its circle (Flyer) or swaying a little
	local target
	if t.style == "circle" then
		local ahead = math.min(C.CIRCLE_AHEAD, (t.circle or 0) * C.CIRCLE_LOOK / math.max(keepAt, 2))
		target = owner + rotate(away, m.orbit * ahead) * keepAt
	else
		-- coming in, its line sways a little (watching a restless owner, it holds still)
		m.wob += C.WOBBLE_RATE * dt
		local sway = if calm then (t.wobble or 0) * math.sin(m.wob) else 0
		target = owner + rotate(away, sway) * keepAt
	end
	local to = Vector3.new(target.X - r.pos.X, 0, target.Z - r.pos.Z)
	local e = to.Magnitude
	if t.style == "blink" and m.blinkCd <= 0 and e >= (t.blinkMin or 4) + C.GO and startBlink(m, r, lw, dt, to) then
		return
	end
	m.moving = if m.moving then e > C.STOP else e > C.GO
	if m.moving then
		local walk = MeetLogic.walkSpeed(m, w)
		local speed = if t.style == "circle"
			then math.min(walk, e / C.CIRCLE_LOOK)
			else walk * math.clamp(e / C.ARRIVE, C.SLOW_SHARE, 1)
		CatchLogic.walkStep(r, lw, dt, to, math.min(speed, e / math.max(dt, 1e-3)))
	else
		stand(r, lw, dt, -away)
	end
	bob(m, r)
end

return MeetLogic
