--!strict
-- Thaw feel (spec rev 125, owner 2026-12-06: "the thaw works crookedly, it is not ASMR, it is
-- annoying"; docs/notes/THAW-FEEL.md). Pure decisions BeamController makes every focus frame, so the
-- offline specs (tests/ThawFeel.spec.luau) pin them:
--
-- * Settling in (`standHere`, `walkStep`): owner "it again did not let me start thawing at once, it
--   thought for about two seconds" and "the camera changes the view". Before, focus always walked the
--   character to the thaw spot beside the face; a leg ended only within BeamController.ARRIVE (1.2 studs)
--   or after WALK_LEG (2 s), so a blocked spot left the character standing still for 2 s, and only then
--   did the turn and a second camera framing start. Now a player who already stands within reach of the
--   face does not walk at all (the turn and the one framing start at once); a walk leg ends as soon as
--   the character stops making progress (STALL_TIME of horizontal speed under STALL_SPEED); the camera
--   frames once, and frames again only when the walk ended far from where it framed (`reframe`).
--   Rev 161g (`stance`, `drifted`): it stays only where it does not stand between the focus camera and
--   the face; squarely before the face it steps aside to the thaw spot, and again (once) if it drifts
--   over the face while tracing.
-- * The miss glow (`missGlow`): owner "bring back the red-orange circle that shows the overheat". A
--   red-orange disc at the beam point whenever the beam is on the ice off every seam (from the first
--   frame of a miss), its colour, size and glow following the overheat meter; it holds MISS_HOLD after
--   the last miss frame and eases out (no flicker on a hand that wobbles at a seam's edge).
-- * Sound levels (`hiss`, `strain`, `limiter`): a continuous contact hiss whose volume and pitch follow
--   the melt rate (eased, never switched on and off frame by frame); a strained "the laser cannot pierce
--   the ice" hum while the beam misses, growing with the meter, with one sharper warning when the meter
--   crosses WARN_AT (re-armed under WARN_REARM); one-shots rate-limited.
-- * Corrections (`ease`): a server re-sync (traceSync) moves a drawn sample's melt; a small change
--   eases over EASE_TIME, a large one snaps (it is a real correction, not a stutter).
-- * Layer fade (`fade`): an instant or easy layer that bursts dissolves over FADE_TIME instead of
--   vanishing in one frame.

local FocusFrame = require(script.Parent.FocusFrame)

local ThawFeel = {}

-- Settling in. Within reach of the face: the root at least AHEAD_MIN and at most AHEAD_MAX studs in
-- front of the face plane, at most SIDE_MAX studs past either side edge, and the nozzle at least
-- NOZZLE_HERE studs out of the ice once the character faces FocusFrame.aim from there (the beam needs
-- FocusFrame.TIP_MIN; BeamController's stance then turns or steps the character out to LIVE_CLEAR while
-- the player already traces).
ThawFeel.AHEAD_MIN = 1
ThawFeel.NOZZLE_HERE = 0.5
ThawFeel.AHEAD_MAX = 6
ThawFeel.SIDE_MAX = FocusFrame.SIDE + 1.5
-- A walk leg: ends within ARRIVE studs of its point; or once the root's horizontal speed has stayed under
-- STALL_SPEED studs/s for STALL_TIME s (blocked: stand where it got to), not in the leg's first
-- STALL_GRACE s (the character speeding up); or after LEG_MAX s whatever happens.
ThawFeel.ARRIVE = 1.2
ThawFeel.STALL_SPEED = 0.6
ThawFeel.STALL_TIME = 0.2
ThawFeel.STALL_GRACE = 0.15
ThawFeel.LEG_MAX = 2
-- The camera frames again only when the character ended its walk this far from where it framed.
ThawFeel.REFRAME_MIN = 1.5
-- The beam may be held back after the click (the nozzle in the ice while the character turns) at most
-- this long; BeamController draws it from the hand after that (tests/ThawFeel.spec measures the
-- settle timeline against it).
ThawFeel.TRACE_BLOCK_MAX = 0.3

local function flat(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-6 then h.Unit else Vector3.zero
end

-- Whether a character at `root` can thaw `face` from where it stands (no walk). `reach`: the held
-- heater's nozzle offset (FocusFrame.reach; nil: no heater measured, the nozzle is not checked).
function ThawFeel.standHere(face: FocusFrame.Face, root: Vector3, reach: Vector2?): boolean
	local rel = root - face.centre
	local ahead = rel:Dot(flat(face.n))
	if ahead < ThawFeel.AHEAD_MIN or ahead > ThawFeel.AHEAD_MAX then
		return false
	end
	if math.abs(rel:Dot(face.u)) > face.hw + ThawFeel.SIDE_MAX then
		return false
	end
	if reach then
		local toward = FocusFrame.aim(face, root, reach)
		if FocusFrame.nozzleOut(face, root, toward, reach) < ThawFeel.NOZZLE_HERE - 1e-6 then
			return false
		end
	end
	return true
end

-- The side a character thawing from `root` is framed from: the side it stands on.
function ThawFeel.sideHere(face: FocusFrame.Face, root: Vector3): number
	return FocusFrame.side(face, root)
end

-- Spec rev 161g (owner 2026-12-09: "you did nothing about the character blocking the camera? Before, at
-- least he stepped aside"). Rev 125's no-walk zone (`standHere`) reaches across the whole front of the
-- face, so a player who pressed Thaw squarely before the face stayed there, and the focus camera, which
-- frames a character beside the face (FocusFrame.camera), had it between the eye and the seams; only the
-- 0.7 body fade (round 5 S2) was left. The character now stays where it stands only when, framed there,
-- its box clears the face on screen by VIEW_CLEAR (half-view units, FocusFrame.clearance); anywhere else
-- it steps aside to the thaw spot (FocusFrame.spot, beside the face, as before rev 125).
ThawFeel.VIEW_CLEAR = 0
-- While tracing (a push in a crowd, a drift): once its box lies VIEW_DRIFT over the face on the focus
-- camera, it steps aside to the thaw spot again, at most ASIDE_MAX times in one focus (a wall, a block or
-- a crowd that stops the step leaves the body fade).
ThawFeel.VIEW_DRIFT = 0.04
ThawFeel.ASIDE_MAX = 1
ThawFeel.VIEW_EVERY = 0.25 -- seconds between the checks while tracing

-- How far the character's box at `root` (`low` below it to `top` above it) clears the face on its `side`
-- on `cam` (half-view units; negative: over the face).
function ThawFeel.viewClear(
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: FocusFrame.Face,
	side: number,
	root: Vector3,
	low: number?,
	top: number?
): number
	return FocusFrame.clearance(cam, fovY, aspect, face, side, FocusFrame.bodyPoints(face, root, low, top))
end

-- Where a character at `from` thaws `face` from: whether it stays (`here`), the side it is framed from,
-- its root, and the camera already framed there when it stays. `reach`: the held heater's nozzle offset
-- (FocusFrame.reach); `frame(side, root)`: the focus camera for a root on a side (BeamController: the
-- framing raised over world solids; the specs: FocusFrame.camera); fovY, aspect, `low` and `top` as
-- FocusFrame.camera's.
function ThawFeel.stance(
	face: FocusFrame.Face,
	from: Vector3,
	reach: Vector2?,
	frame: (side: number, root: Vector3) -> CFrame,
	fovY: number,
	aspect: number,
	low: number?,
	top: number?,
	canSee: ((Vector3) -> boolean)?
): (boolean, number, Vector3, CFrame?)
	if ThawFeel.standHere(face, from, reach) then
		local side = ThawFeel.sideHere(face, from)
		local cam = frame(side, from)
		if ThawFeel.viewClear(cam, fovY, aspect, face, side, from, low, top) >= ThawFeel.VIEW_CLEAR then
			return true, side, from, cam
		end
	end
	local side = FocusFrame.pickSide(face, from, reach)
	local spot = FocusFrame.spot(face, side, from.Y)
	-- The camera can fade a tree that still blocks the server's view from
	-- the character. Prefer a visible destination before starting a walk.
	if canSee and not canSee(spot) then
		local other = FocusFrame.spot(face, -side, from.Y)
		if canSee(other) then
			return false, -side, other, nil
		end
		if ThawFeel.standHere(face, from, reach) and canSee(from) then
			local current = ThawFeel.sideHere(face, from)
			return true, current, from, frame(current, from)
		end
	end
	return false, side, spot, nil
end

-- Whether a character at `root`, framed on `side` by the focus camera `cam`, has come over the face by
-- VIEW_DRIFT or more while tracing (BeamController then steps it aside, at most ASIDE_MAX times), and
-- its clearance (ThawFeel.viewClear).
function ThawFeel.drifted(
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: FocusFrame.Face,
	side: number,
	root: Vector3,
	low: number?,
	top: number?
): (boolean, number)
	local clear = ThawFeel.viewClear(cam, fovY, aspect, face, side, root, low, top)
	return clear <= -ThawFeel.VIEW_DRIFT, clear
end

export type Walker = { age: number, still: number }

function ThawFeel.walker(): Walker
	return { age = 0, still = 0 }
end

-- One frame of a walk leg: `dt` seconds, the root's horizontal `speed` (studs/s) and its horizontal
-- distance `dist` to the leg's point. "go": keep walking; "next": this leg is over (arrived, stalled or
-- out of time); the walker restarts for the next leg.
function ThawFeel.walkStep(w: Walker, dt: number, speed: number, dist: number): "go" | "next"
	w.age += math.max(dt, 0)
	if dist <= ThawFeel.ARRIVE then
		w.age, w.still = 0, 0
		return "next"
	end
	if speed < ThawFeel.STALL_SPEED then
		w.still += math.max(dt, 0)
	else
		w.still = 0
	end
	if (w.age >= ThawFeel.STALL_GRACE and w.still >= ThawFeel.STALL_TIME) or w.age >= ThawFeel.LEG_MAX then
		w.age, w.still = 0, 0
		return "next"
	end
	return "go"
end

-- Whether the camera frames again after the walk: once, when the character stands REFRAME_MIN or more
-- from where the first framing put it.
function ThawFeel.reframe(framedAt: Vector3, at: Vector3, already: boolean): boolean
	if already then
		return false
	end
	return Vector3.new(at.X - framedAt.X, 0, at.Z - framedAt.Z).Magnitude >= ThawFeel.REFRAME_MIN
end

-- The miss glow. `level` follows the meter's share (0..1) up at once and down at FALL a second; `shown`
-- (0..1, the disc's opacity) rises at RISE a second while the beam misses and falls at FALL a second
-- once it has not missed for MISS_HOLD.
ThawFeel.MISS_HOLD = 0.25
ThawFeel.RISE = 12
ThawFeel.FALL = 4
ThawFeel.MIN_SIZE = 3 -- the disc's diameter at an empty meter, in drawn line widths (BeamController)
ThawFeel.MAX_SIZE = 5 -- added at a full meter
ThawFeel.MISS_COLOR = Color3.fromRGB(255, 120, 40) -- red-orange at an empty meter
ThawFeel.FULL_COLOR = Color3.fromRGB(255, 30, 20) -- red at a full meter

export type Glow = { level: number, shown: number, since: number }

function ThawFeel.glow(): Glow
	return { level = 0, shown = 0, since = math.huge }
end

-- One frame: `miss` the beam is on the ice off every seam this frame (a free slip included), `share` the
-- meter's share of capacity (nil: no meter, the disc shows at its smallest). Returns the opacity (0..1),
-- the size factor (MIN_SIZE..MIN_SIZE + MAX_SIZE) and the colour.
function ThawFeel.missGlow(g: Glow, miss: boolean, share: number?, dt: number): (number, number, Color3)
	local s = math.clamp(share or 0, 0, 1)
	if miss then
		g.since = 0
	else
		g.since += math.max(dt, 0)
	end
	local on = g.since <= ThawFeel.MISS_HOLD
	if on then
		g.shown = math.min(1, g.shown + ThawFeel.RISE * dt)
	else
		g.shown = math.max(0, g.shown - ThawFeel.FALL * dt)
	end
	if s >= g.level then
		g.level = s
	else
		g.level = math.max(s, g.level - ThawFeel.FALL * 0.25 * dt)
	end
	local size = ThawFeel.MIN_SIZE + ThawFeel.MAX_SIZE * g.level
	return g.shown, size, ThawFeel.MISS_COLOR:Lerp(ThawFeel.FULL_COLOR, g.level)
end

-- The contact hiss. `rate`: line melted this frame per second (screen-consistent units/s); `contact`:
-- the beam is on an open line (melting or warming up). The target volume is 0 off the lines, HISS_WARM
-- while warming, rising to 1 at RATE_FULL; volume and pitch ease toward it over EASE_TIME.
ThawFeel.HISS_WARM = 0.35
ThawFeel.RATE_FULL = 1.5
ThawFeel.EASE_TIME = 0.15
ThawFeel.PITCH_LOW = 0.92
ThawFeel.PITCH_HIGH = 1.12

export type Level = { volume: number, pitch: number }

function ThawFeel.level(): Level
	return { volume = 0, pitch = ThawFeel.PITCH_LOW }
end

local function toward(x: number, target: number, dt: number): number
	local a = math.clamp(dt / ThawFeel.EASE_TIME, 0, 1)
	return x + (target - x) * a
end

function ThawFeel.hiss(h: Level, rate: number, contact: boolean, dt: number): (number, number)
	local r = math.clamp(rate / ThawFeel.RATE_FULL, 0, 1)
	local want = if contact then ThawFeel.HISS_WARM + (1 - ThawFeel.HISS_WARM) * r else 0
	h.volume = toward(h.volume, want, dt)
	h.pitch = toward(h.pitch, ThawFeel.PITCH_LOW + (ThawFeel.PITCH_HIGH - ThawFeel.PITCH_LOW) * r, dt)
	return h.volume, h.pitch
end

-- The strain hum while the beam misses: volume STRAIN_BASE + the rest with the meter's share, pitch
-- STRAIN_LOW..STRAIN_HIGH with it; eased like the hiss. `warn`: true on the frame the share crosses
-- WARN_AT going up (once until it falls under WARN_REARM).
ThawFeel.STRAIN_BASE = 0.3
ThawFeel.STRAIN_LOW = 0.8
ThawFeel.STRAIN_HIGH = 1.3
ThawFeel.WARN_AT = 0.75
ThawFeel.WARN_REARM = 0.6

export type Strain = { volume: number, pitch: number, armed: boolean }

function ThawFeel.strainState(): Strain
	return { volume = 0, pitch = ThawFeel.STRAIN_LOW, armed = true }
end

function ThawFeel.strain(st: Strain, missing: boolean, share: number?, dt: number): (number, number, boolean)
	local s = math.clamp(share or 0, 0, 1)
	local want = if missing then ThawFeel.STRAIN_BASE + (1 - ThawFeel.STRAIN_BASE) * s else 0
	st.volume = toward(st.volume, want, dt)
	st.pitch = toward(st.pitch, ThawFeel.STRAIN_LOW + (ThawFeel.STRAIN_HIGH - ThawFeel.STRAIN_LOW) * s, dt)
	local warn = false
	if st.armed and s >= ThawFeel.WARN_AT then
		st.armed = false
		warn = true
	elseif not st.armed and s < ThawFeel.WARN_REARM then
		st.armed = true
	end
	return st.volume, st.pitch, warn
end

-- One-shots at most once per `gap` seconds.
export type Limiter = { gap: number, at: number }

function ThawFeel.limiter(gap: number): Limiter
	return { gap = gap, at = -math.huge }
end

function ThawFeel.allow(l: Limiter, now: number): boolean
	if now - l.at < l.gap then
		return false
	end
	l.at = now
	return true
end

-- A drawn sample's melt after a re-sync: `shown` moves toward `target` over EASE_TIME when the change is
-- at most SNAP, else it snaps. A sample melting under the beam (`own`) is drawn at once.
ThawFeel.SNAP = 0.25

function ThawFeel.ease(shown: number, target: number, dt: number, own: boolean): number
	if own or math.abs(target - shown) > ThawFeel.SNAP then
		return target
	end
	local next = toward(shown, target, dt)
	if math.abs(target - next) < 0.01 then
		return target
	end
	return next
end

-- The melt a block already has when focus starts (a re-entry restoring the server's melt, Thermal
-- Recovery's kept share) is drawn growing in over REVEAL seconds, as the player's own progress, instead
-- of the lines appearing with melted gaps (owner 2026-12-06: "at the start some cracks still have thawed
-- segments"). `reveal`: the share of it shown `age` seconds after focus started (eased, 0..1).
ThawFeel.REVEAL = 0.4

function ThawFeel.reveal(age: number): number
	local a = math.clamp(age / ThawFeel.REVEAL, 0, 1)
	return a * a * (3 - 2 * a)
end

-- A bursting layer's opacity `age` seconds after the burst: 1 down to 0 over FADE_TIME (eased).
ThawFeel.FADE_TIME = 0.2

function ThawFeel.fade(age: number): number
	local a = math.clamp(age / ThawFeel.FADE_TIME, 0, 1)
	return 1 - a * a * (3 - 2 * a)
end

return ThawFeel
