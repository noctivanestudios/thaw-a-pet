--!strict
-- Thaw focus framing (owner 2026-12-04: "while thawing my own character model is not visible").
-- Pure maths, tested in tests/FocusFrame.spec.luau. On entering Thaw focus the character walks to a
-- thaw spot beside the block's front face (outside the face's horizontal span, on the side nearest to
-- where it stood) and turns to the face. The camera is a calm third-person shot: nearly square on to
-- the face (YAW across it from the character's side, PITCH down), the whole face in the left/centre
-- and at least FACE_MIN of the view's height (seams a fingertip can trace on a phone), the character
-- in the lower outer part, never in front of the face: whole and at most CHAR_MAX tall when the face
-- is big enough, else larger and, if it must, cropped at the knees or the waist (CROPS).

local FocusFrame = {}

-- Owner 2026-12-04 ("place the character a bit further"; the muzzle reached into a Medium face): FRONT
-- 1.8 -> 1.9. Further breaks the framing (tests/FocusFrame.spec: at FRONT 2.0 or SIDE 2.95 the camera
-- swings over 20 degrees off square or the character grows past CHAR_MAX), so the clear margin comes
-- from the side and the turn below.
FocusFrame.FRONT = 1.9 -- studs from the face plane to the thaw spot (the character's root)
FocusFrame.SIDE = 2.8 -- studs from the face's side edge to the thaw spot
-- The heater's nozzle (the beam's start) stays at least NOZZLE_CLEAR studs in front of the face plane
-- (owner 2026-12-04: "the beam comes out of the middle of the ice although I stand at the side"; 0.4
-- until the owner saw the muzzle touch the ice: Studio QA measured 0.447 at tier 12 on a Small block's
-- narrow face). On the face's right side (+1) the heater hand is toward the ice, and every heater
-- (tiers 1-12, Tip 1.1 to 3.15 studs along the Handle) put its nozzle inside the block. The character
-- goes to the side whose nozzle sits further out (FocusFrame.pickSide) and turns the heater out from
-- the face centre by what is still missing (FocusFrame.aim; at most 9 degrees from the planned spot
-- for any heater and block). BeamController checks the live nozzle afterwards (TIP_MIN below).
FocusFrame.NOZZLE_CLEAR = 1.5
FocusFrame.TURN_MAX = 10 -- degrees: the most the planned stance turns the heater out from the face centre
-- Where a held heater's Handle sits in the character's frame in the tool-hold pose (R15, Studio
-- 2026-12-04: 1.93 studs ahead of the root, 1.40 to its right); its Tip lies further along the heater.
FocusFrame.HAND_FORWARD = 1.93
FocusFrame.HAND_RIGHT = 1.4
-- The camera looks a little across the face toward the character (negative: from the face's other
-- side). The character then stands a little further away than the face, so the face is larger for
-- the same character size, and the character is seen from its front, aiming the heater.
FocusFrame.YAW = math.rad(-12)
FocusFrame.PITCH = math.rad(10) -- and a little down
FocusFrame.FACE_PAD = 0.5 -- studs round the face kept in view (crack glow at the edge)
-- The character's box round its root (R15 defaults; BeamController passes the measured ones): from
-- BODY_LOW below the root (the feet) to BODY_TOP above it (the head top), BODY_HALF to each side.
FocusFrame.BODY_HALF = 1
FocusFrame.BODY_LOW = 3
FocusFrame.BODY_TOP = 2.4
-- the character's screen height about this share of the view's height at most; its silhouette
-- (hair, shoes, the heater) measures a little more on screen, about 0.38 in Studio
FocusFrame.CHAR_MAX = 0.35
-- The face's shorter side at least this share of the view's height (Studio check 2026-12-04: a Small
-- face at 15 % of a phone screen had seams a few millimetres long). On the 388 px phone view that is
-- 30+ px per face unit, so the shortest seam (Config/Trace MIN_SEAM, 1.0 unit since rev 69) spans
-- about 30 px after perspective (29.3 measured). A side face narrower than it is tall (rev 69: the
-- trace face is the side the player stands at) cannot reach this share across under the HUD band; it
-- is framed by its height, and its seams span at least Trace.MIN_SEAM_PX (tests/FocusFrame.spec). It wins over CHAR_MAX: on a Small block the character
-- is then about two thirds of the view's height. Where the head above a low Small block leaves no
-- room, the face gets as close as it can (at least 0.31 on a phone).
FocusFrame.FACE_MIN = 0.37
-- Where the character may be cropped (studs below its root: the knees, then the waist) when the
-- whole of it and a FACE_MIN face do not fit together; head, torso and the heater hand stay in view.
FocusFrame.CROPS = { 1.6, 0.6 }
-- The face centre this far (of the half view) from the middle, away from the character; the margins
-- shift it further when the character needs the room.
FocusFrame.FACE_X = 0
FocusFrame.GAP = 0.04 -- screen gap (of the half view) kept between the character and the face
FocusFrame.YAW_STEP = math.rad(2) -- the camera turns square-on in these steps until that gap holds
-- Free screen share at each edge (fractions of the half view): room for the HUD at the top (Coins,
-- Home, Settings, weather) and the EXIT button at the bottom left.
export type Margin = { left: number, right: number, top: number, bottom: number }
FocusFrame.MARGIN = { left = 0.08, right = 0.08, top = 0.22, bottom = 0.18 } :: Margin
-- With touch controls: EXIT and the thumbstick on the left, the jump button on the right.
FocusFrame.TOUCH_MARGIN = { left = 0.32, right = 0.3, top = 0.22, bottom = 0.2 } :: Margin
FocusFrame.TOP_MAX = 0.7
-- OVH-02 (§8 Overheat and power): the most of the half view the tool cluster's keep takes at the right
-- or at the bottom
FocusFrame.KEEP_MAX = 0.7

-- The margins for a view whose HUD top band ends `band` of the half view down (0: unknown), with or
-- without touch controls. `right` and `bottom` (OVH-02): the share of the half view the tool cluster
-- keeps at the bottom (Logic/PowerLayout.keep, UI/FocusKeep picks one edge);
-- that margin is at least the share, at most KEEP_MAX, so the face and the character stay clear of them.
function FocusFrame.margin(band: number, touch: boolean, right: number?, bottom: number?): Margin
	local m = table.clone(if touch then FocusFrame.TOUCH_MARGIN else FocusFrame.MARGIN)
	m.top = math.clamp(band, m.top, FocusFrame.TOP_MAX)
	if right and right == right and right > m.right then
		m.right = math.min(right, FocusFrame.KEEP_MAX)
	end
	if bottom and bottom == bottom and bottom > m.bottom then
		m.bottom = math.min(bottom, FocusFrame.KEEP_MAX)
	end
	return m
end

export type Face = {
	centre: Vector3,
	u: Vector3, -- to the viewer's right along the face
	v: Vector3, -- up along the face
	n: Vector3, -- out of the face
	hw: number, -- half width and half height (studs)
	hh: number,
	depth: number, -- block depth behind the face
}

-- Side face k of a block at `cf` with `size` (rev 69: the trace face is the side the player approaches
-- from): 1 the front (+LookVector), 2 the right (+RightVector), 3 the back, 4 the left. u runs to the
-- right of a viewer looking at the face (along -n), v up; the same frame BeamController draws the
-- seams in. Face 1 is the rev 30 front face.
function FocusFrame.face(cf: CFrame, size: Vector3, k: number?): Face
	local i = if k and k >= 1 and k <= 4 then math.floor(k) else 1
	local n, across, depth
	if i == 1 then
		n, across, depth = cf.LookVector, size.X, size.Z
	elseif i == 2 then
		n, across, depth = cf.RightVector, size.Z, size.X
	elseif i == 3 then
		n, across, depth = -cf.LookVector, size.X, size.Z
	else
		n, across, depth = -cf.RightVector, size.Z, size.X
	end
	local half = if i % 2 == 1 then size.Z / 2 else size.X / 2
	return {
		centre = cf.Position + n * half,
		u = (-n):Cross(cf.UpVector),
		v = cf.UpVector,
		n = n,
		hw = across / 2,
		hh = size.Y / 2,
		depth = depth,
	}
end

-- How squarely `pos` stands before each side face (rev 69): the offset along the face's normal over the
-- block's half depth in that direction (1 at the face's plane, more further out, negative behind).
function FocusFrame.faceScores(cf: CFrame, size: Vector3, pos: Vector3): { number }
	local rel = pos - cf.Position
	local z = rel:Dot(cf.LookVector) / math.max(size.Z / 2, 1e-3)
	local x = rel:Dot(cf.RightVector) / math.max(size.X / 2, 1e-3)
	return { z, x, -z, -x }
end

-- Whether a player at `pos` may trace face k (the server's check of a TraceBegin, rev 69): its score
-- within `slack` of the best and the player not behind its plane. Spec rev 160 (fix/thaw-face-desync,
-- owner 2026-12-09 "it threw me out after 2 seconds"): `lag` (studs, default 0) is how far the player
-- may really stand from `pos` (the server sees a walking character up to ~0.25 s behind its client,
-- 9 studs at walk 39, so the face a running player's client picked failed the 0.45 slack): the face is
-- allowed when that holds anywhere within `lag` (horizontally) of `pos`. The scores are linear in the
-- position, so the faces' rule is a convex region and the nearest point of it is the projection of
-- `pos` onto one of its edges or one of its corners.
function FocusFrame.faceAllowed(
	cf: CFrame,
	size: Vector3,
	pos: Vector3,
	k: number,
	slack: number,
	lag: number?
): boolean
	if k < 1 or k > 4 or k ~= math.floor(k) then
		return false
	end
	local scores = FocusFrame.faceScores(cf, size, pos)
	local best = math.max(scores[1], scores[2], scores[3], scores[4])
	if scores[k] >= best - slack and scores[k] > 0 then
		return true
	end
	local l = if type(lag) == "number" and lag == lag then math.min(lag, 1e4) else 0
	if l <= 0 then
		return false
	end
	-- block-local horizontal position (x along RightVector, z along LookVector) and each face's score
	-- as a linear form a·(x, z) (faceScores)
	local rel = pos - cf.Position
	local x0, z0 = rel:Dot(cf.RightVector), rel:Dot(cf.LookVector)
	local iz, ix = 1 / math.max(size.Z / 2, 1e-3), 1 / math.max(size.X / 2, 1e-3)
	local coef = { { 0, iz }, { ix, 0 }, { 0, -iz }, { -ix, 0 } }
	local ck = coef[k]
	-- half-planes a·q >= b: face k within `slack` of every other face, and in front of the centre plane
	local planes: { { number } } = {}
	for j = 1, 4 do
		if j ~= k then
			table.insert(planes, { ck[1] - coef[j][1], ck[2] - coef[j][2], -slack })
		end
	end
	table.insert(planes, { ck[1], ck[2], 1e-6 })
	local function inside(x: number, z: number): boolean
		for _, p in planes do
			if p[1] * x + p[2] * z < p[3] - 1e-9 then
				return false
			end
		end
		return true
	end
	local function near(x: number, z: number): boolean
		return (x - x0) ^ 2 + (z - z0) ^ 2 <= l * l + 1e-9
	end
	for i, p in planes do
		local nn = p[1] * p[1] + p[2] * p[2]
		if nn > 1e-12 then
			local t = (p[3] - (p[1] * x0 + p[2] * z0)) / nn
			local x, z = x0 + t * p[1], z0 + t * p[2]
			if near(x, z) and inside(x, z) then
				return true
			end
		end
		for j = i + 1, #planes do
			local q = planes[j]
			local det = p[1] * q[2] - p[2] * q[1]
			if math.abs(det) > 1e-12 then
				local x = (p[3] * q[2] - p[2] * q[3]) / det
				local z = (p[1] * q[3] - p[3] * q[1]) / det
				if near(x, z) and inside(x, z) then
					return true
				end
			end
		end
	end
	return false
end

-- The trace face for a player at `pos` (rev 69): the side face it stands most squarely before; at a
-- corner the face `keep` (the one used last on this block) stays while its score is within `slack`
-- of the best (hysteresis).
function FocusFrame.pickFace(cf: CFrame, size: Vector3, pos: Vector3, keep: number?, slack: number?): number
	local scores = FocusFrame.faceScores(cf, size, pos)
	local best = 1
	for k = 2, 4 do
		if scores[k] > scores[best] then
			best = k
		end
	end
	if keep and keep >= 1 and keep <= 4 and keep ~= best and scores[keep] >= scores[best] - (slack or 0) then
		return math.floor(keep)
	end
	return best
end

-- Spec rev 160: studs from a thaw spot (FocusFrame.spot) within which the face traced last stays.
FocusFrame.KEEP_SPOT = 2

-- Whether face `keep` (the one traced last on this block) stays the trace face for a player at `pos`
-- (spec rev 160): the player stands at one of its thaw spots (within KEEP_SPOT) and the server takes the
-- face from there (faceAllowed with `slack` and `lag`). The focus walks the character to a spot 2.8 studs
-- past the face's side edge, where the neighbouring face scores higher (a narrow side face's by up to
-- 1.2), so a press from there after a release or an overheat (rev 69) turned the thaw to the next face.
function FocusFrame.keptAtSpot(
	cf: CFrame,
	size: Vector3,
	pos: Vector3,
	keep: number?,
	slack: number,
	lag: number
): boolean
	if not keep or keep < 1 or keep > 4 or keep ~= math.floor(keep) then
		return false
	end
	local face = FocusFrame.face(cf, size, keep)
	for _, side in { -1, 1 } do
		local spot = FocusFrame.spot(face, side, pos.Y)
		if (Vector3.new(pos.X, spot.Y, pos.Z) - spot).Magnitude <= FocusFrame.KEEP_SPOT then
			return FocusFrame.faceAllowed(cf, size, pos, keep, slack, lag)
		end
	end
	return false
end

-- How far (studs) `pos` stands in front of side face k's plane (negative: behind it).
function FocusFrame.faceOffset(cf: CFrame, size: Vector3, pos: Vector3, k: number): number
	local f = FocusFrame.face(cf, size, k)
	return (pos - f.centre):Dot(f.n)
end

-- Spec rev 160b (Studio batch 2026-12-09 F-a): the studs a TraceUpdate allows a player behind the traced
-- face's plane beyond the fixed slack (Trace.FACE_BEHIND). The server sees a running character up to
-- ~0.25 s behind its client, so after a press while running past a corner the updates found it behind
-- the face its client stood before and dropped their melt (`face`). The allowance is `lag` (the walk
-- speed's, IceLogic.lagFor) while the server sees the character move, falling to 0 over `hold` seconds
-- after it last saw it move (`sinceMoved`, nil: never in this attempt), and 0 once it saw the player
-- standing before the face in this attempt (`settled`): a standing character is where the server sees
-- it, so a forged far face from a standing player melts nothing.
function FocusFrame.updateLag(lag: number, sinceMoved: number?, hold: number, settled: boolean): number
	if settled or type(sinceMoved) ~= "number" or not (sinceMoved >= 0) or not (hold > 0) then
		return 0
	end
	local l = if lag == lag then math.clamp(lag, 0, 1e4) else 0
	return l * math.max(0, 1 - sinceMoved / hold)
end

-- One participant's lag state for the update face check (spec rev 160b; Systems/Ice keeps it on the
-- cursor and starts it over at every TraceBegin it takes): when the server last saw the character move
-- (nil: not since that begin) and whether it saw it standing before the face since.
export type LagState = { movedAt: number?, settled: boolean? }

-- The TraceUpdate face check (Systems/Ice, spec rev 160b): the player `out` studs before the face's
-- plane (FocusFrame.faceOffset of where the server sees it), `moving` as the server sees it at `now`,
-- `lag` the walk speed's (IceLogic.lagFor), `behind` the fixed slack (Trace.FACE_BEHIND), `hold` the
-- allowance's fall after a stop (Trace.FACE_LAG_HOLD). Updates `state`.
function FocusFrame.updateFaceOk(
	state: LagState,
	out: number,
	moving: boolean,
	now: number,
	lag: number,
	behind: number,
	hold: number
): boolean
	if moving then
		state.movedAt = now
	end
	local movedAt = state.movedAt
	local allow = FocusFrame.updateLag(lag, if movedAt then now - movedAt else nil, hold, state.settled == true)
	if not moving and out >= -behind then
		state.settled = true -- standing before the face: no lag from here on in this attempt
	end
	return out >= -(behind + allow)
end

-- A point on the face in face units (IceLogic.FACE_HALF = 2 at the edges; the same mapping the focus
-- draws the seams with), `out` studs in front of it.
function FocusFrame.toWorld(face: Face, p: Vector2, out: number?): Vector3
	local half = 2 -- IceLogic.FACE_HALF (not required here: FocusFrame stays free of game config)
	return face.centre + face.u * (p.X / half) * face.hw + face.v * (p.Y / half) * face.hh + face.n * (out or 0)
end

local function flat(d: Vector3): Vector3
	local f = Vector3.new(d.X, 0, d.Z)
	return if f.Magnitude > 1e-6 then f.Unit else Vector3.new(0, 0, -1)
end

-- Which side of the face the character goes to: +1 the viewer's right (u), -1 the left; the side
-- nearest to where it stands.
function FocusFrame.side(face: Face, from: Vector3): number
	return if (from - face.centre):Dot(face.u) < 0 then -1 else 1
end

-- The nozzle's offset in the character's frame, (ahead, right) studs from its root, for a held heater
-- whose Tip sits at `tip` in its Handle's space (nil: the beam starts at the hand).
function FocusFrame.reach(tip: Vector3?): Vector2
	local t = tip or Vector3.zero
	return Vector2.new(FocusFrame.HAND_FORWARD - t.Z, FocusFrame.HAND_RIGHT + t.X)
end

-- How far the nozzle sits in front of the face plane (negative: inside the ice) for a character at
-- `root` facing `toward` (level), its nozzle at `reach` (FocusFrame.reach).
function FocusFrame.nozzleOut(face: Face, root: Vector3, toward: Vector3, reach: Vector2): number
	local look = flat(toward - root)
	local right = look:Cross(Vector3.yAxis)
	local tip = root + look * reach.X + right * reach.Y
	return (tip - face.centre):Dot(flat(face.n))
end

-- The beam is drawn and melts only while the live nozzle sits at least TIP_MIN studs in front of the
-- trace face's plane (the beam's end is drawn 0.1 in front of it), so it never starts in the ice. The
-- spot and the aim above only estimate the nozzle; a prop that stops the walk short, or a pose that
-- differs, can leave it inside (Codex audit 2026-12-04 #5). BeamController then turns out with the
-- measured nozzle, and steps back from the face if that is not enough.
FocusFrame.TIP_MIN = 0.1
-- After the walk and the turn the live nozzle counts as clear from LIVE_CLEAR studs out; under it the
-- character turns out with the measured nozzle (to NOZZLE_CLEAR), then steps back from the face. A
-- little under NOZZLE_CLEAR, so the idle pose's sway does not start a turn.
FocusFrame.LIVE_CLEAR = 1.2

-- How far a world point (the live nozzle) sits in front of the face plane, level (studs; negative:
-- behind the plane, in the ice).
function FocusFrame.tipOut(face: Face, at: Vector3): number
	return (at - face.centre):Dot(flat(face.n))
end

-- The offset (ahead, right; as FocusFrame.reach) of a world point from a character's root CFrame.
function FocusFrame.reachOf(root: CFrame, at: Vector3): Vector2
	local rel = root:PointToObjectSpace(at)
	return Vector2.new(-rel.Z, rel.X)
end

-- The point a character at `root` faces: the face centre, or, when its nozzle (`reach`) would then sit
-- less than NOZZLE_CLEAR in front of the face, the least turn out from the face that clears it (the
-- heater pointed more along the face). At most 60 degrees.
function FocusFrame.aim(face: Face, root: Vector3, reach: Vector2?): Vector3
	local centre = Vector3.new(face.centre.X, root.Y, face.centre.Z)
	if not reach or FocusFrame.nozzleOut(face, root, centre, reach) >= FocusFrame.NOZZLE_CLEAR then
		return centre
	end
	local look = flat(centre - root)
	-- turn the look toward the face's normal (away from the ice)
	local turn = if look:Cross(flat(face.n)).Y >= 0 then 1 else -1
	local toward = centre
	for k = 1, 20 do
		toward = root + CFrame.Angles(0, turn * math.rad(3 * k), 0):VectorToWorldSpace(look) * 10
		if FocusFrame.nozzleOut(face, root, toward, reach) >= FocusFrame.NOZZLE_CLEAR then
			break
		end
	end
	return toward
end

-- Keeping the nozzle clear through the whole trace (Studio full-matrix QA 2026-12-05, P2): during a
-- trace the live nozzle came as close as 0.76 studs to the face (Rare Small) and 0.92 (Epic Medium),
-- against LIVE_CLEAR 1.2. The stance measured it once, after the turn; afterwards the held heater sways
-- with the idle pose and the root may drift. BeamController feeds the live nozzle to `keep` every frame
-- once the stance is done. The keeper remembers the nozzle offset (in the character's frame) that came
-- nearest to the face, and turns the character out from the face until that offset sits KEEP_WANT
-- studs out: only outwards (it never turns back, so a swaying pose cannot make it jitter), with an
-- eased speed (accelerating at KEEP_ACCEL up to KEEP_RATE, slowing into the target), KEEP_MAX in all.
-- Where KEEP_MAX is not enough it asks once for a step straight back from the face.
FocusFrame.KEEP_WANT = 1.5 -- studs: NOZZLE_CLEAR, so a sway starting from there stays above LIVE_CLEAR
FocusFrame.KEEP_RATE = math.rad(90) -- the fastest turn (radians per second)
FocusFrame.KEEP_ACCEL = math.rad(720) -- radians per second squared
FocusFrame.KEEP_MAX = math.rad(40) -- the most the keeper turns the character out in one focus

export type Keeper = {
	worst: Vector2?, -- the nozzle offset (FocusFrame.reachOf) nearest to the face seen so far
	sign: number, -- the turn's direction (out from the face), fixed at the first turn; 0: none yet
	turned: number, -- radians turned out so far
	target: number, -- radians to turn out in all
	speed: number, -- radians per second now
	backed: boolean, -- the step back was asked for
}

function FocusFrame.keeper(): Keeper
	return { worst = nil, sign = 0, turned = 0, target = 0, speed = 0, backed = false }
end

-- After the character was turned to the face again (a walk, the stance's turn): the turn starts from
-- zero; the nozzle offsets seen (the pose's sway) still count.
function FocusFrame.keeperReset(k: Keeper)
	k.sign, k.turned, k.target, k.speed = 0, 0, 0, 0
end

-- How far a nozzle at offset `reach` sits in front of the face for a root at `root` turned by `yaw`
-- radians about the vertical (world space).
local function outTurned(face: Face, root: CFrame, reach: Vector2, yaw: number): number
	local rot = CFrame.Angles(0, yaw, 0) * root.Rotation
	return FocusFrame.tipOut(face, root.Position + rot.LookVector * reach.X + rot.RightVector * reach.Y)
end

-- One frame of the keeper: the live nozzle at `tip` for the root at `root`, `dt` seconds. Returns the
-- turn to apply now (radians about the vertical, world space: CFrame.Angles(0, turn, 0) * rotation) and
-- the studs to step straight back from the face (0: none; asked at most once).
function FocusFrame.keep(k: Keeper, face: Face, root: CFrame, tip: Vector3, dt: number): (number, number)
	local reach = FocusFrame.reachOf(root, tip)
	local worst = k.worst
	if not worst or outTurned(face, root, reach, 0) < outTurned(face, root, worst, 0) then
		worst = reach
		k.worst = reach
	end
	local w = worst :: Vector2
	if k.sign == 0 then
		local look = flat(root.LookVector)
		k.sign = if look:Cross(flat(face.n)).Y >= 0 then 1 else -1
	end
	local back = 0
	if outTurned(face, root, w, 0) < FocusFrame.KEEP_WANT - 1e-3 then
		-- the least further turn (in 1 degree steps) that puts the nearest offset KEEP_WANT out; 0 when
		-- the turn still under way already does
		local room = FocusFrame.KEEP_MAX - k.target
		local extra = 0
		local cleared = false
		local base = k.target - k.turned -- the part of the target not turned yet
		for d = 0, 90 do
			extra = math.min(room, math.rad(d))
			if outTurned(face, root, w, k.sign * (base + extra)) >= FocusFrame.KEEP_WANT then
				cleared = true
				break
			end
			if extra >= room then
				break
			end
		end
		k.target += math.max(0, extra)
		if not cleared and not k.backed then
			local out = outTurned(face, root, w, k.sign * (k.target - k.turned))
			if out < FocusFrame.LIVE_CLEAR then
				k.backed = true
				back = FocusFrame.KEEP_WANT - out
			end
		end
	end
	local left = k.target - k.turned
	if left <= 1e-6 then
		k.speed = 0
		return 0, back
	end
	-- eased: accelerate up to KEEP_RATE, slow down into the target (never past it)
	local vmax = math.min(FocusFrame.KEEP_RATE, math.sqrt(2 * FocusFrame.KEEP_ACCEL * left))
	k.speed = math.min(vmax, k.speed + FocusFrame.KEEP_ACCEL * dt)
	local step = math.min(left, math.max(k.speed, 1e-3) * dt)
	k.speed = step / math.max(dt, 1e-6) -- the speed really turned (a short last step is slower)
	k.turned += step
	return k.sign * step, back
end

-- The thaw spot on `side` (at the height `y`) and the point the character faces (the face centre).
function FocusFrame.spot(face: Face, side: number, y: number): (Vector3, Vector3)
	local p = face.centre + face.u * side * (face.hw + FocusFrame.SIDE) + flat(face.n) * FocusFrame.FRONT
	return Vector3.new(p.X, y, p.Z), Vector3.new(face.centre.X, y, face.centre.Z)
end

-- The side the character thaws from: the nearest side when its spot keeps the nozzle (`reach`,
-- FocusFrame.reach) at least NOZZLE_CLEAR out of the ice while it faces the face centre, else the side
-- whose nozzle sits further out (then FocusFrame.aim turns the heater out by what is missing).
function FocusFrame.pickSide(face: Face, from: Vector3, reach: Vector2?): number
	local near = FocusFrame.side(face, from)
	if not reach then
		return near
	end
	local function out(side: number): number
		local spot, centre = FocusFrame.spot(face, side, 0)
		return FocusFrame.nozzleOut(face, spot, centre, reach)
	end
	local a = out(near)
	if a < FocusFrame.NOZZLE_CLEAR and out(-near) > a then
		return -near
	end
	return near
end

-- The walk from `from` to the spot on `side`: straight there; round the back corner first when the
-- character stands behind the block; straight out to the spot's distance from the face first when the
-- spot is on the other side and it stands closer to the face plane (a straight line would run into the
-- block or scrape along the face). Every point at `from.Y`.
function FocusFrame.path(face: Face, side: number, from: Vector3): { Vector3 }
	local spot = FocusFrame.spot(face, side, from.Y)
	local rel = from - face.centre
	local ahead = rel:Dot(flat(face.n))
	local lateral = math.abs(rel:Dot(face.u))
	if ahead < 0 and lateral < face.hw + FocusFrame.SIDE * 0.5 then
		local corner = face.centre
			+ face.u * side * (face.hw + FocusFrame.SIDE)
			- flat(face.n) * (face.depth + FocusFrame.SIDE)
		return { Vector3.new(corner.X, from.Y, corner.Z), spot }
	end
	if FocusFrame.side(face, from) ~= side and ahead < FocusFrame.FRONT then
		local out = from + flat(face.n) * (FocusFrame.FRONT - ahead)
		return { Vector3.new(out.X, from.Y, out.Z), spot }
	end
	return { spot }
end

-- The camera's axes: looking across the face from the character's `side` by `yaw`, down by `pitch`
-- (PITCH unless the view is blocked, FocusFrame.unblocked).
local function axes(face: Face, side: number, yaw: number, pitch: number?): (Vector3, Vector3, Vector3)
	local h = flat(-face.n * math.cos(yaw) - face.u * side * math.sin(yaw))
	local pt = pitch or FocusFrame.PITCH
	local look = (h * math.cos(pt) - Vector3.yAxis * math.sin(pt)).Unit
	local right = look:Cross(Vector3.yAxis).Unit
	local up = right:Cross(look).Unit
	return right, up, look
end

-- The face's corners, padded by `pad` studs.
function FocusFrame.facePoints(face: Face, pad: number?): { Vector3 }
	local out = {}
	local pw, ph = face.hw + (pad or 0), face.hh + (pad or 0)
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			table.insert(out, face.centre + face.u * a * pw + face.v * b * ph)
		end
	end
	return out
end

-- Points the view must reach on the face (owner 2026-12-04: "a pet covered the view while thawing;
-- it needs protection"): a 3 x 3 grid over the face at `share` of its half sizes, `out` studs in front.
function FocusFrame.viewPoints(face: Face, share: number?, out: number?): { Vector3 }
	local k = share or 0.85
	local o = out or 0.05
	local pts = {}
	for _, a in { -1, 0, 1 } do
		for _, b in { -1, 0, 1 } do
			table.insert(pts, face.centre + face.u * a * k * face.hw + face.v * b * k * face.hh + face.n * o)
		end
	end
	return pts
end

-- Whether the segment a -> b passes through the box at `cf` with half sizes `half` (slab test in the
-- box's frame). A segment that only touches the box's surface counts as passing through.
function FocusFrame.segmentHitsBox(a: Vector3, b: Vector3, cf: CFrame, half: Vector3): boolean
	local p = cf:PointToObjectSpace(a)
	local d = cf:PointToObjectSpace(b) - p
	local t0, t1 = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local pa, da, h = (p :: any)[axis] :: number, (d :: any)[axis] :: number, (half :: any)[axis] :: number
		if math.abs(da) < 1e-9 then
			if pa < -h or pa > h then
				return false
			end
		else
			local u0, u1 = (-h - pa) / da, (h - pa) / da
			if u0 > u1 then
				u0, u1 = u1, u0
			end
			t0, t1 = math.max(t0, u0), math.min(t1, u1)
			if t0 > t1 then
				return false
			end
		end
	end
	return true
end

-- The corners of the character's box at `root` (`low`: its feet below the root, `top`: its head top
-- above it).
function FocusFrame.bodyPoints(face: Face, root: Vector3, low: number?, top: number?): { Vector3 }
	local out = {}
	local fu, fn = flat(face.u), flat(face.n)
	local h = FocusFrame.BODY_HALF
	for _, y in { -(low or FocusFrame.BODY_LOW), top or FocusFrame.BODY_TOP } do
		for _, a in { -1, 1 } do
			for _, c in { -1, 1 } do
				table.insert(out, root + fu * a * h + Vector3.yAxis * y + fn * c * h)
			end
		end
	end
	return out
end

-- Every point the view must hold: the face (padded) and the whole character at `root`.
function FocusFrame.points(face: Face, root: Vector3, low: number?, top: number?): { Vector3 }
	local out = FocusFrame.facePoints(face, FocusFrame.FACE_PAD)
	table.move(FocusFrame.bodyPoints(face, root, low, top), 1, 8, #out + 1, out)
	return out
end

-- The camera with the axes for `side` and `yaw` (closed form). Every point lies inside the view less
-- the margin; the camera no nearer than the character's CHAR_MAX share allows unless the face needs
-- it for FACE_MIN (its shorter side); the lowest point on the bottom margin (the character low, the
-- HUD band free); the face centre FACE_X off the middle away from the character, further if the
-- character's centre would leave the outer third, as far as the margins allow. `low` and `top`: the
-- character's extent below and above its root (a crop when `low` is short). fovY: vertical field of
-- view (degrees), aspect: width / height. `pitch`: down from the level (PITCH when nil).
function FocusFrame.fit(
	face: Face,
	side: number,
	root: Vector3,
	fovY: number,
	aspect: number,
	yaw: number?,
	low: number?,
	top: number?,
	margin: Margin?,
	pitch: number?
): CFrame
	local right, up, look = axes(face, side, yaw or FocusFrame.YAW, pitch)
	local tv = math.tan(math.rad(fovY) / 2)
	local th = tv * aspect
	local m = margin or FocusFrame.MARGIN
	local tl, tr, tt, tb = th * (1 - m.left), th * (1 - m.right), tv * (1 - m.top), tv * (1 - m.bottom)
	local ax, bx, ay, by = -math.huge, math.huge, -math.huge, math.huge
	for _, p in FocusFrame.points(face, root, low, top) do
		local x, y, z = p:Dot(right), p:Dot(up), p:Dot(look)
		ax = math.max(ax, x - tr * z)
		bx = math.min(bx, x + tl * z)
		ay = math.max(ay, y - tt * z)
		by = math.min(by, y + tb * z)
	end
	-- the nearest depth each axis allows; back off until the character is small enough, but never so
	-- far that the face falls under FACE_MIN of the view's height
	local height = (low or FocusFrame.BODY_LOW) + (top or FocusFrame.BODY_TOP)
	local near = root:Dot(look) - FocusFrame.BODY_HALF - height / (2 * tv * FocusFrame.CHAR_MAX)
	local short = math.min(face.hh * math.abs(face.v:Dot(up)), face.hw * math.abs(face.u:Dot(right)))
	local faceNear = face.centre:Dot(look) - short / (tv * FocusFrame.FACE_MIN)
	local cz = math.min((bx - ax) / (tl + tr), (by - ay) / (tt + tb), math.max(near, faceNear))
	local cy = by - tb * cz
	local xf, zf = face.centre:Dot(right), face.centre:Dot(look)
	local lo, hi = ax + tr * cz, bx - tl * cz
	-- the face centre FACE_X off the middle, panned further away from the character if that keeps the
	-- character's centre in the outer third of the view on its side
	local want = xf + side * FocusFrame.FACE_X * th * (zf - cz)
	local outer = root:Dot(right) - side * th * (root:Dot(look) - cz) / 3
	want = if side > 0 then math.min(want, outer) else math.max(want, outer)
	local cx = if hi > lo then math.clamp(want, lo, hi) else (lo + hi) / 2
	local pos = right * cx + up * cy + look * cz
	return CFrame.fromMatrix(pos, right, up, -look)
end

-- How far the character's screen box clears the face's on its own side (half-view units; negative:
-- it overlaps the face), on `cam`.
function FocusFrame.clearance(
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: Face,
	side: number,
	body: { Vector3 }
): number
	local fl, fh = FocusFrame.rect(cam, fovY, aspect, FocusFrame.facePoints(face))
	local bl, bh = FocusFrame.rect(cam, fovY, aspect, body)
	if not (fl and fh and bl and bh) then
		return -math.huge
	end
	return if side > 0 then bl.X - fh.X else fl.X - bh.X
end

-- The face's height and width on `cam`, each as a share of the view's height (0 when it is not in
-- front of the camera). A seam of L face units spans at least L / 4 of the smaller one on screen.
function FocusFrame.faceSize(cam: CFrame, fovY: number, aspect: number, face: Face): (number, number)
	local lo, hi = FocusFrame.rect(cam, fovY, aspect, FocusFrame.facePoints(face))
	if not (lo and hi) then
		return 0, 0
	end
	return (hi.Y - lo.Y) / 2, (hi.X - lo.X) / 2 * aspect
end

-- The face's shorter side on `cam` as a share of the view's height (what FACE_MIN bounds).
function FocusFrame.faceShare(cam: CFrame, fovY: number, aspect: number, face: Face): number
	local h, w = FocusFrame.faceSize(cam, fovY, aspect, face)
	return math.min(h, w)
end

-- At YAW, turned square-on step by step (to at most YAW the other way) while the character's box
-- (`low` below the root to `top` above it) would come within GAP of the face; if no yaw clears it,
-- the one that keeps them furthest apart.
local function turned(
	face: Face,
	side: number,
	root: Vector3,
	fovY: number,
	aspect: number,
	low: number?,
	top: number?,
	margin: Margin?,
	pitch: number?
): CFrame
	local body = FocusFrame.bodyPoints(face, root, low, top)
	local best, bestGap = nil :: CFrame?, -math.huge
	local yaw0 = FocusFrame.YAW
	local step = if yaw0 >= 0 then FocusFrame.YAW_STEP else -FocusFrame.YAW_STEP
	for k = 0, math.floor(2 * math.abs(yaw0) / FocusFrame.YAW_STEP + 0.5) do
		local cam = FocusFrame.fit(face, side, root, fovY, aspect, yaw0 - k * step, low, top, margin, pitch)
		local gap = FocusFrame.clearance(cam, fovY, aspect, face, side, body)
		if gap >= FocusFrame.GAP then
			return cam
		elseif gap > bestGap then
			best, bestGap = cam, gap
		end
	end
	return best :: CFrame
end

-- The focus camera for a character whose root stands at `root` beside the face on `side`, `low` and
-- `top` its measured feet and head top round the root, `margin` the free screen edges: the whole
-- character if the face then still gets FACE_MIN (less a 0.02 tolerance), else cropped at the knees,
-- then the waist (CROPS); if none gets there, the framing with the largest face. `pitch`: down from
-- the level (PITCH when nil; FocusFrame.unblocked raises it when world geometry hides the face).
function FocusFrame.camera(
	face: Face,
	side: number,
	root: Vector3,
	fovY: number,
	aspect: number,
	low: number?,
	top: number?,
	margin: Margin?,
	pitch: number?
): CFrame
	local lows = { low or FocusFrame.BODY_LOW }
	for _, crop in FocusFrame.CROPS do
		if crop < lows[#lows] then
			table.insert(lows, crop)
		end
	end
	local best, bestShare = nil :: CFrame?, -1
	for _, l in lows do
		local cam = turned(face, side, root, fovY, aspect, l, top, margin, pitch)
		local share = FocusFrame.faceShare(cam, fovY, aspect, face)
		if share >= FocusFrame.FACE_MIN - 0.01 then
			return cam
		elseif share > bestShare then
			best, bestShare = cam, share
		end
	end
	return best :: CFrame
end

-- World geometry between the focus camera and the face (Studio gate after thaw round 4, S1 HIGH: in
-- the sanctum, with the player on terrace 2 and a Divine Core on terrace 1, the eye landed 0.7 studs
-- from the top terrace's trim and the face was fully hidden on a phone). The framing knew nothing of
-- the world. `unblocked` checks the eye and its sight lines to the face against the world's solids
-- (parts with a side of SOLID_MIN studs or more, BeamController) and raises the camera in PITCH_STEP
-- steps up to PITCH_MAX while that hides less of the face; every other framing rule holds at each
-- pitch (FocusFrame.camera). What still hides the face (a face pressed against a terrace's riser hides
-- its lower part from anywhere in front) fades on this client (UI/FocusClear, any size since round 5).
-- Pulling the eye in along its sight line was not used: the framing already sits at the nearest
-- distance its margins allow, so a nearer eye loses the face's edges.
FocusFrame.PITCH_STEP = math.rad(5)
FocusFrame.PITCH_MAX = math.rad(35)
FocusFrame.SOLID_MIN = 8 -- studs: a world part with a side this long is a solid for the camera
FocusFrame.EYE_PAD = 0.6 -- studs kept between the eye and a solid (the near plane clips closer)

export type Box = { cf: CFrame, half: Vector3 }

-- Whether `p` lies inside the box `b` grown by `pad` studs on every side.
local function inBox(p: Vector3, b: Box, pad: number): boolean
	local l = b.cf:PointToObjectSpace(p)
	return math.abs(l.X) <= b.half.X + pad and math.abs(l.Y) <= b.half.Y + pad and math.abs(l.Z) <= b.half.Z + pad
end

-- How much of the face world boxes hide from `eye`: the number of its sight points (FocusFrame.viewPoints
-- at 0.9, just in front of it) with a box on the segment from the eye; the eye inside a box (EYE_PAD
-- round it) counts as every point and one more.
function FocusFrame.hidden(eye: Vector3, face: Face, boxes: { Box }): number
	local pts = FocusFrame.viewPoints(face, 0.9)
	for _, b in boxes do
		if inBox(eye, b, FocusFrame.EYE_PAD) then
			return #pts + 1
		end
	end
	local n = 0
	for _, p in pts do
		for _, b in boxes do
			if FocusFrame.segmentHitsBox(eye, p, b.cf, b.half) then
				n += 1
				break
			end
		end
	end
	return n
end

-- The focus camera (FocusFrame.camera, the same arguments) that world solids `boxes` hide the least of
-- the face from: the usual framing when nothing hides it, else raised PITCH_STEP at a time up to
-- PITCH_MAX, keeping the least raise among the best. Returns the camera and how much is still hidden
-- (FocusFrame.hidden).
function FocusFrame.unblocked(
	face: Face,
	side: number,
	root: Vector3,
	fovY: number,
	aspect: number,
	low: number?,
	top: number?,
	margin: Margin?,
	boxes: { Box }
): (CFrame, number)
	local best = FocusFrame.camera(face, side, root, fovY, aspect, low, top, margin)
	if #boxes == 0 then
		return best, 0
	end
	local bestN = FocusFrame.hidden(best.Position, face, boxes)
	local k = 1
	while bestN > 0 do
		local pitch = FocusFrame.PITCH + k * FocusFrame.PITCH_STEP
		if pitch > FocusFrame.PITCH_MAX + 1e-6 then
			break
		end
		local cam = FocusFrame.camera(face, side, root, fovY, aspect, low, top, margin, pitch)
		local n = FocusFrame.hidden(cam.Position, face, boxes)
		if n < bestN then
			best, bestN = cam, n
		end
		k += 1
	end
	return best, bestN
end

-- The local character in front of the face (Studio gate after thaw round 4, S2 MEDIUM: on a phone the
-- character covered the face's lower-left corner, 26 x 87 px on flat ground and 29 x 90 on a terrace,
-- 2 px from a line). The framing keeps a 2 x 2 stud box round the root clear; the real silhouette (the
-- arms and the shoulder toward the camera, a stance turned out by the nozzle keeper) reaches further.
-- BeamController fades the parts of the character that lie over the face's points or its lines to
-- BODY_FADE (LocalTransparencyModifier, this client only, eased like the held heater), so the face
-- shows through while the rest of the character stays solid. The held heater and its arm keep their own
-- rule (HELD_FADE over the beam's point or an open line, round 7 S7). Spec rev 161g: the stance keeps the
-- character beside the face (ThawFeel.stance), so the fade is the fallback where a step aside is stopped
-- (a wall, another block, a Core Ice crowd) and for the silhouette's edge; 0.7 -> 0.85, the ghost other
-- players' characters and world props get in the view (FocusClear.FADE; owner: nothing over the face).
FocusFrame.BODY_FADE = 0.85

-- Which of the boxes `parts` (the character's parts) lie over any of `points` on `cam`: a part whose
-- screen box overlaps the face's (`face`) and that sits on the segment from the eye to a point. Returns
-- one boolean per part.
function FocusFrame.covering(
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: Face,
	parts: { Box },
	points: { Vector3 }
): { boolean }
	local out = table.create(#parts, false)
	local flo, fhi = FocusFrame.rect(cam, fovY, aspect, FocusFrame.facePoints(face))
	if not (flo and fhi) then
		return out
	end
	local eye = cam.Position
	for i, b in parts do
		local corners = {}
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					table.insert(corners, b.cf:PointToWorldSpace(Vector3.new(x * b.half.X, y * b.half.Y, z * b.half.Z)))
				end
			end
		end
		local lo, hi = FocusFrame.rect(cam, fovY, aspect, corners)
		-- a box reaching behind the camera is tested on the sight lines directly
		if not (lo and hi) or (lo.X < fhi.X and hi.X > flo.X and lo.Y < fhi.Y and hi.Y > flo.Y) then
			for _, p in points do
				if FocusFrame.segmentHitsBox(eye, p, b.cf, b.half) then
					out[i] = true
					break
				end
			end
		end
	end
	return out
end

-- Spec rev 115 (owner 2026-12-05: "the character's head looks broken in Thaw focus"): `covering`
-- decides per part, and an accessory (hair, a hat, glasses) is a part of its own, so over the face the
-- head faded to a ghost while the hair or glasses beside it stayed solid, floating on the ghost (or the
-- other way round). Each part has a group (`groupOf[i]`: the index of the body part an accessory is
-- worn on, else its own index); a group fades as one when any of its parts covers the face. Returns
-- one boolean per part.
function FocusFrame.groupCover(over: { boolean }, groupOf: { number }): { boolean }
	local hit: { [number]: boolean } = {}
	for i, o in over do
		if o then
			hit[groupOf[i] or i] = true
		end
	end
	local out = table.create(#over, false)
	for i in over do
		out[i] = hit[groupOf[i] or i] == true
	end
	return out
end

-- When FocusClear queries the world props near the sight lines again (Codex audit 2026-12-05b C6: the
-- list was refreshed only when the camera moved, so a sign that streamed in across the face later
-- stayed opaque for the rest of the focus): at the first pass, when the eye has moved `move` studs
-- since the last query, and every `every` seconds (one spatial query each time, a small fixed budget).
function FocusFrame.propsDue(
	lastEye: Vector3?,
	lastAt: number,
	eye: Vector3,
	now: number,
	move: number,
	every: number
): boolean
	return lastEye == nil or (lastEye - eye).Magnitude >= move or now - lastAt >= every
end

-- A world point on the screen of `cam`: x right, y up, both -1..1 at the view's edges, or nil when
-- it is behind the camera.
function FocusFrame.project(cam: CFrame, fovY: number, aspect: number, p: Vector3): Vector2?
	local l = cam:PointToObjectSpace(p)
	if l.Z >= -1e-3 then
		return nil
	end
	local tv = math.tan(math.rad(fovY) / 2)
	return Vector2.new(l.X / (-l.Z * tv * aspect), l.Y / (-l.Z * tv))
end

-- The held heater and the arm holding it in front of the line being traced (Studio full-matrix QA
-- 2026-12-05, P3: on a wide face they covered its leftmost line). The character stands beside the face
-- and aims across it, so a long heater reaches over the face's near edge on screen (up to ~3 studs on
-- the top tiers); a stance or framing far enough out to clear it breaks the framing (FRONT 2.0 or SIDE
-- 2.95, tests/FocusFrame.spec). Instead, while they cover the beam's point or an open line, BeamController
-- fades them to HELD_FADE (LocalTransparencyModifier, this client only): the line shows through and the
-- heater stays visible as a ghost. Round 7 S7 (TRC-02 final Studio gate, desktop): the fade engaged only
-- over the beam's point or the traced line, so with nothing traced the nozzle covered the first ~16 px
-- of a fresh line; now any open line of the drawn layer counts, traced or not. The beam itself (a Beam
-- from the nozzle's Tip) is not faded, so its origin still reads. Spec rev 161g (QA revs 156-160: "the
-- character and the heater partly cover the left lines"; owner 2026-12-09): 0.7 -> 0.85, the ghost of
-- world props and other players in the view (FocusClear.FADE), so a line under the heater reads.
FocusFrame.HELD_RADIUS = 0.35 -- studs: the arm's and the heater's half thickness
FocusFrame.HELD_PAD = 0.03 -- of the half view (about 6 px on a phone) kept round them
FocusFrame.HELD_FADE = 0.85 -- their LocalTransparencyModifier while they cover an open line
FocusFrame.HELD_EASE = 6 -- fade change per second (in and out, no flicker at the edge)
-- studs between the points checked along a line (`alongLines`): under HELD_RADIUS, so the heater
-- cannot lie over a line between two of its points unseen
FocusFrame.HELD_STEP = 0.2

-- Points along polylines on the face (`lines`, face units), at most `step` studs apart, every vertex
-- included, `out` studs in front of the face.
function FocusFrame.alongLines(face: Face, lines: { { Vector2 } }, step: number, out: number?): { Vector3 }
	local pts = {}
	for _, line in lines do
		local a: Vector3? = nil
		for _, q in line do
			local b = FocusFrame.toWorld(face, q, out)
			if a then
				local n = math.max(1, math.ceil((b - a).Magnitude / step))
				for j = 1, n do
					table.insert(pts, a:Lerp(b, j / n))
				end
			else
				table.insert(pts, b)
			end
			a = b
		end
	end
	return pts
end

-- Whether any of the segments (`segs`: pairs of world points, e.g. shoulder -> hand -> nozzle), drawn
-- `radius` studs thick, lies in front of any of `points` on `cam` and over it on screen (within
-- HELD_PAD). Screen distances in half-view heights, so the aspect does not enter.
function FocusFrame.covers(
	cam: CFrame,
	fovY: number,
	segs: { { Vector3 } },
	radius: number,
	points: { Vector3 }
): boolean
	local tv = math.tan(math.rad(fovY) / 2)
	-- a point on screen in half-view-height units, and its depth; nil behind the camera
	local function onScreen(p: Vector3): (Vector2?, number)
		local l = cam:PointToObjectSpace(p)
		if l.Z >= -1e-3 then
			return nil, 0
		end
		return Vector2.new(l.X / (-l.Z * tv), l.Y / (-l.Z * tv)), -l.Z
	end
	local drawn = {}
	for _, s in segs do
		local a, za = onScreen(s[1])
		local b, zb = onScreen(s[2])
		if a and b then
			table.insert(drawn, { a = a, b = b, za = za, zb = zb })
		end
	end
	for _, p in points do
		local q, zq = onScreen(p)
		if q then
			for _, d in drawn do
				local ab = d.b - d.a
				local t = math.clamp((q - d.a):Dot(ab) / math.max(ab:Dot(ab), 1e-12), 0, 1)
				local z = d.za + (d.zb - d.za) * t
				if z < zq and (q - (d.a + ab * t)).Magnitude <= radius / (z * tv) + FocusFrame.HELD_PAD then
					return true
				end
			end
		end
	end
	return false
end

-- Screen px per stud of a drawn line's thickness at face point `p` (face units), for a line running
-- along `dir` (face units), on `cam` with a view `viewH` px tall: the strip's width on screen,
-- measured square to the line as it is drawn there. The focus camera sees the face a little from
-- the side and from above (YAW, PITCH) and its far part deeper, so a line drawn a set number of studs
-- wide is thinner on screen than the face centre's px per stud says (TRC-02 Studio gate 2026-12-05:
-- Small lines 6.9 px on a 667 x 375 phone with an 8 px floor).
function FocusFrame.acrossPx(cam: CFrame, fovY: number, viewH: number, face: Face, p: Vector2, dir: Vector2): number
	local along = face.u * dir.X * face.hw + face.v * dir.Y * face.hh
	if along.Magnitude < 1e-9 then
		return math.huge
	end
	along = along.Unit
	local across = face.n:Cross(along).Unit
	local at = FocusFrame.toWorld(face, p)
	local k = viewH / (2 * math.tan(math.rad(fovY) / 2))
	local function screen(q: Vector3): Vector2?
		local l = cam:PointToObjectSpace(q)
		if l.Z >= -1e-3 then
			return nil
		end
		return Vector2.new(l.X / -l.Z, l.Y / -l.Z) * k
	end
	local e = 0.01
	local a, b, c = screen(at), screen(at + along * e), screen(at + across * e)
	if not (a and b and c) then
		return math.huge
	end
	local d, w = b - a, c - a
	if d.Magnitude < 1e-12 then
		return w.Magnitude / e
	end
	return math.abs(w.X * d.Y - w.Y * d.X) / (d.Magnitude * e)
end

-- The fewest screen px per stud across any of the polylines `lines` (face units), at each segment's
-- ends and middle with its own direction, on `cam` (`acrossPx`), and the most; math.huge and 0
-- without a segment.
function FocusFrame.thinPx(
	cam: CFrame,
	fovY: number,
	viewH: number,
	face: Face,
	lines: { { Vector2 } }
): (number, number)
	local least, most = math.huge, 0
	for _, pts in lines do
		for i = 2, #pts do
			local a, b = pts[i - 1], pts[i]
			local dir = b - a
			if dir.Magnitude > 1e-9 then
				for _, t in { 0, 0.5, 1 } do
					local px = FocusFrame.acrossPx(cam, fovY, viewH, face, a:Lerp(b, t), dir)
					if px < math.huge then
						least, most = math.min(least, px), math.max(most, px)
					end
				end
			end
		end
	end
	return least, most
end

-- The width (screen-consistent units) every sample of a line `thick` units thick is drawn with on a view
-- whose thinnest drawn line has `ppu` px per unit across it (BeamController: the px per unit the contact
-- is counted with, `thinPx`): at least `minPx` on screen there (and so everywhere: the rest of the face
-- has more px per unit), never wider than the contact (2 x `contact`).
-- Spec rev 105 (owner 2026-12-05: "it's hard to hit the cracks"): one width in face terms for the whole
-- layer, the drawn part of the contact, so the corridor reaches past the drawn edge only by the contact's
-- TOL_PX everywhere. Round 4 (phone LOW) had drawn each sample no wider on screen than the face centre's
-- line, so on the near side of a face (up to 27 % nearer) the corridor reached up to 4 px past the drawn
-- edge on a phone (median 2.6-2.8 px; tools/sim/crack_probe.luau): a hit beside the visible line counted.
-- Spec rev 125 (thicker lines, 7 px floor): never wider than `maxUnits` either (Config/Trace DRAWN_MAX,
-- half the gap between two lines, so their clear space stays at least a line; TraceLogic.drawn).
function FocusFrame.lineUnits(thick: number, ppu: number, minPx: number, contact: number, maxUnits: number?): number
	local w = math.max(thick, minPx / math.max(ppu, 1e-6))
	if maxUnits then
		w = math.min(w, math.max(maxUnits, thick))
	end
	return math.min(w, 2 * contact)
end

-- The screen rectangle (min, max) of points on `cam`, or nil when any is behind it.
function FocusFrame.rect(cam: CFrame, fovY: number, aspect: number, points: { Vector3 }): (Vector2?, Vector2?)
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	for _, p in points do
		local s = FocusFrame.project(cam, fovY, aspect, p)
		if not s then
			return nil, nil
		end
		lo = Vector2.new(math.min(lo.X, s.X), math.min(lo.Y, s.Y))
		hi = Vector2.new(math.max(hi.X, s.X), math.max(hi.Y, s.Y))
	end
	return lo, hi
end

-- The same rectangle in viewport px (y down) on a view `view` px in size, or nil.
function FocusFrame.pxRect(cam: CFrame, fovY: number, view: Vector2, points: { Vector3 }): (Vector2?, Vector2?)
	local lo, hi = FocusFrame.rect(cam, fovY, if view.Y > 0 then view.X / view.Y else 16 / 9, points)
	if not (lo and hi) then
		return nil, nil
	end
	return Vector2.new((lo.X + 1) / 2 * view.X, (1 - hi.Y) / 2 * view.Y),
		Vector2.new((hi.X + 1) / 2 * view.X, (1 - lo.Y) / 2 * view.Y)
end

-- The screen box (min, max; viewport px, y down) of a BillboardGui hanging at world point `at` (its
-- StudsOffsetWorldSpace added) seen from `cam` on a view `view` px in size: `so` its StudsOffset (X
-- right, Y up on the camera), `size` its Size (Offset px, Scale studs) and `sizeOffset` its SizeOffset
-- (a share of its own size, +Y up). Nil when it is behind the camera.
function FocusFrame.boardBox(
	cam: CFrame,
	fovY: number,
	view: Vector2,
	at: Vector3,
	so: Vector3,
	size: UDim2,
	sizeOffset: Vector2
): (Vector2?, Vector2?)
	local l = cam:PointToObjectSpace(at + cam.RightVector * so.X + cam.UpVector * so.Y)
	local depth = -l.Z
	if depth <= 1e-3 then
		return nil, nil
	end
	local k = view.Y / (2 * math.tan(math.rad(fovY) / 2) * depth) -- px per stud at its depth
	local w = size.X.Offset + size.X.Scale * k
	local h = size.Y.Offset + size.Y.Scale * k
	local cx = view.X / 2 + l.X * k + sizeOffset.X * w
	local cy = view.Y / 2 - l.Y * k - sizeOffset.Y * h
	return Vector2.new(cx - w / 2, cy - h / 2), Vector2.new(cx + w / 2, cy + h / 2)
end

-- px added round the face's screen box when a billboard is tested against it: camera shake moves the
-- face against a far label by up to about 2 px, and a label's stroke may reach past its canvas.
FocusFrame.BOARD_PAD = 4

-- Whether the thaw focus hides a billboard (UI/BandClear), seen from the focus framing `cam`: its
-- screen box (`boardBox`) reaches above `band` (viewport px: the HUD band's bottom edge; 0: no band) or
-- overlaps the traced face's screen box (`flo`, `fhi`; `pxRect`) grown by BOARD_PAD. Returns (hide,
-- over the face, the box's top edge or nil when it is behind the camera).
-- Round 6 (Studio QA S4): the billboard's MaxDistance is not consulted. BandClear used to skip a
-- billboard farther than MaxDistance from the camera as not drawn, but the engine drew a chip
-- (MaxDistance 70) 76.1 studs from the camera over the face; it was 60.1 studs from Camera.Focus, which
-- the focus sets to the face centre. The Creator Docs say only "how far from the camera". Hiding a
-- billboard the engine would not draw changes nothing on screen, so every one whose box reaches the
-- face or the band hides, whatever its distance and wherever the engine measures it from.
-- Round 8 (TRC-02 close gate S10): `own` marks a billboard on the local player's own character (the
-- TitleController tag: the player's name and title, 8 x 1.7 studs over the head). It hides for the
-- whole focus wherever it is. The face and band rules hid it in most framings, but in the gate's view
-- it hung clear of both and floated large beside the face (after a title was earned), and the player
-- needs neither line while tracing (owner: minimal player text).
function FocusFrame.boardHides(
	cam: CFrame,
	fovY: number,
	view: Vector2,
	at: Vector3,
	so: Vector3,
	size: UDim2,
	sizeOffset: Vector2,
	band: number,
	flo: Vector2?,
	fhi: Vector2?,
	own: boolean?
): (boolean, boolean, number?)
	local lo, hi = FocusFrame.boardBox(cam, fovY, view, at, so, size, sizeOffset)
	if not (lo and hi) then
		return own == true, false, nil
	end
	local pad = FocusFrame.BOARD_PAD
	local over = flo ~= nil
		and fhi ~= nil
		and lo.X < fhi.X + pad
		and hi.X > flo.X - pad
		and lo.Y < fhi.Y + pad
		and hi.Y > flo.Y - pad
	return own == true or over or (band > 0 and lo.Y < band), over, lo.Y
end

-- Whether the world box at `cf` (half sizes `half`) may hide some of `face` from `eye` and is a prop,
-- not the ground or the block: it pokes up more than `lift` studs over the face's lowest edge (a floor,
-- a path or a platform the block stands on never covers it) and its centre is not inside the block
-- (the ice, its pet and its visuals). The thaw focus fades such boxes on a sight line (UI/FocusClear).
function FocusFrame.isProp(face: Face, cf: CFrame, half: Vector3, lift: number): boolean
	local r = cf.Rotation
	local up = math.abs(r.RightVector.Y) * half.X + math.abs(r.UpVector.Y) * half.Y + math.abs(r.LookVector.Y) * half.Z
	local low = face.centre.Y - math.abs(face.u.Y) * face.hw - math.abs(face.v.Y) * face.hh
	if cf.Position.Y + up <= low + lift then
		return false
	end
	local d = cf.Position - (face.centre - face.n * face.depth / 2)
	local inside = math.abs(d:Dot(face.u)) <= face.hw
		and math.abs(d:Dot(face.v)) <= face.hh
		and math.abs(d:Dot(face.n)) <= face.depth / 2
	return not inside
end

-- Round 8 (TRC-02 close gate S9, HIGH): a neighbouring ice block between the focus camera and the face
-- never faded; on a phone its opaque frost cap hid 60 % of line 4 and 75 % of line 7. A block is the
-- server's hitbox (tag "IceBlock", Transparency 1, the only part of it a spatial query sees) plus the
-- parts IceController draws round it (shell, frost cap, chipped corners, pet; all CanQuery false). So
-- FocusClear's prop query never returned a drawn part and dropped the hitbox as invisible. Other blocks
-- now come from the tag list and IceController's model for each, never from a query: at each prop
-- refresh (FocusClear PROP_REFRESH, PROP_MOVE) `nearBlocks` keeps the blocks whose sphere comes near
-- the sight lines, with the boxes of their drawn parts; each pass a kept block hides whole while one of
-- those boxes lies on a sight line (`blockOnSight`). The focused block is never one of them.
FocusFrame.BLOCK_GROW = 1.25 -- a block's sphere: the hitbox's half diagonal times this (cap and chips reach ~1.12)
FocusFrame.BLOCK_SLACK = 2 -- studs added to the sight radius (the character's points move between refreshes)

export type Block = {
	model: Model, -- the drawn block (IceController.visualFor)
	hull: Box, -- round every box below, turned like the hitbox
	boxes: { Box }, -- each drawn part of the shell, and one box round each child model (the pet)
}

-- The box turned like `frame` that holds every box of `boxes`, or nil when there are none.
function FocusFrame.hull(frame: CFrame, boxes: { Box }): Box?
	local lo, hi = nil :: Vector3?, nil :: Vector3?
	for _, b in boxes do
		local h = b.half
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					local l = frame:PointToObjectSpace(b.cf:PointToWorldSpace(Vector3.new(x * h.X, y * h.Y, z * h.Z)))
					lo = if lo then lo:Min(l) else l
					hi = if hi then hi:Max(l) else l
				end
			end
		end
	end
	if not (lo and hi) then
		return nil
	end
	return { cf = frame * CFrame.new((lo + hi) / 2), half = (hi - lo) / 2 }
end

-- How far `targets` reach from `centre` (studs).
function FocusFrame.sightRadius(centre: Vector3, targets: { Vector3 }): number
	local r = 0
	for _, p in targets do
		r = math.max(r, (p - centre).Magnitude)
	end
	return r
end

-- Whether a sphere at `at` with radius `r` may meet a segment from `eye` to a point within `radius` of
-- `centre`. The point a share s along such a segment lies s * |point - centre| <= radius from the point
-- the same share along the segment from `eye` to `centre`, so a sphere farther than radius + r from
-- that axis meets none of them.
function FocusFrame.nearSight(eye: Vector3, centre: Vector3, radius: number, at: Vector3, r: number): boolean
	local d = centre - eye
	local len2 = d:Dot(d)
	local s = if len2 > 1e-12 then math.clamp((at - eye):Dot(d) / len2, 0, 1) else 0
	return (at - (eye + d * s)).Magnitude <= radius + r
end

-- The drawn boxes of a block's model `m`, turned like its hitbox `frame`: each BasePart child (the shell,
-- the frost cap, the chipped corners) and one box round the parts of each child model (the pet), and
-- the hull round them all (nil when it draws no part).
function FocusFrame.blockBoxes(frame: CFrame, m: Instance): (Box?, { Box })
	local boxes: { Box } = {}
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") then
			table.insert(boxes, { cf = d.CFrame, half = d.Size / 2 })
		elseif d:IsA("Model") then
			local parts: { Box } = {}
			for _, p in d:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(parts, { cf = p.CFrame, half = p.Size / 2 })
				end
			end
			local pet = FocusFrame.hull(frame, parts)
			if pet then
				table.insert(boxes, pet)
			end
		end
	end
	return FocusFrame.hull(frame, boxes), boxes
end

-- The other blocks that may stand between `eye` and the face (centre `centre`, sight `targets`): each
-- hitbox of `tagged` ("IceBlock") but `focus` whose drawn model (`visual`) is in the world and whose
-- sphere (`BLOCK_GROW`) comes within the sight lines' reach (`nearSight`, `BLOCK_SLACK` added). One
-- sphere test per block; the boxes only for the blocks kept.
function FocusFrame.nearBlocks(
	eye: Vector3,
	centre: Vector3,
	targets: { Vector3 },
	tagged: { Instance },
	focus: Instance?,
	visual: (BasePart) -> Model?
): { Block }
	local radius = FocusFrame.sightRadius(centre, targets) + FocusFrame.BLOCK_SLACK
	local out: { Block } = {}
	for _, inst in tagged do
		if inst == focus or not inst:IsA("BasePart") then
			continue
		end
		local part = inst :: BasePart
		local m = visual(part)
		if not m or not m.Parent then
			continue
		end
		local cf = part.CFrame
		if FocusFrame.nearSight(eye, centre, radius, cf.Position, part.Size.Magnitude / 2 * FocusFrame.BLOCK_GROW) then
			local hull, boxes = FocusFrame.blockBoxes(cf, m)
			if hull then
				table.insert(out, { model = m, hull = hull, boxes = boxes })
			end
		end
	end
	return out
end

-- Whether block `b` lies on a segment from `eye` to any of `targets`: its hull first, then its boxes.
function FocusFrame.blockOnSight(eye: Vector3, targets: { Vector3 }, b: Block): boolean
	local near = false
	for _, pt in targets do
		if FocusFrame.segmentHitsBox(eye, pt, b.hull.cf, b.hull.half) then
			near = true
			break
		end
	end
	if not near then
		return false
	end
	for _, box in b.boxes do
		for _, pt in targets do
			if FocusFrame.segmentHitsBox(eye, pt, box.cf, box.half) then
				return true
			end
		end
	end
	return false
end

-- Round 9 (AC8 re-check S11, MEDIUM): on a phone a sanctum lamp's opaque Collar stayed drawn over 5.7 %
-- of the face while its Post faded, so it read as a floating box. World props faded part by part, and a
-- part only while it lay on a sight line to the sampled points (the 3 x 3 grid, the seam points, the
-- beam, the body); the collar sat between those lines. Now:
--   * a decor prop fades as one whole Model: the outermost Model with a `PropKind` attribute above the
--     part, below any instance marked `Architectural` without one (`propGroup`). A path lamp carries both
--     and is a prop; a lamp in an Architectural gate is the lamp, not the gate.
--   * a decor prop also fades while one of its parts covers the face on screen, between the sampled
--     lines too (`overFace`: the part of the part's box in front of the face plane, projected, against
--     the face's screen rect; the plane cut keeps a prop behind the block, seen through the ice, drawn).
--   * architecture keeps the round 5 S1 rule: a part with no decor Model above it (terraces, stairs,
--     walls, gates, a pen's nameplate in its Architectural base, the ground) and a decor Model whose box
--     has a side over PROP_WHOLE fade part by part, each only while it lies on a sight line. A terrace is
--     wide and regular: fading all of it for one riser would empty the view (round 5: the riser in front
--     ghosts, the rest stays), and its parts are big enough that a sight line meets them where they cover
--     the face. PROP_WHOLE is the size above which a prop counts as architecture (the old part cap).
-- FocusClear groups its query's candidates at each prop refresh (`propUnits`: 0.5 s or a 2-stud camera
-- move; the screen test runs there, never per frame) and each pass fades a unit while `unitOnSight`.
-- The focused block (inside it: `isProp`) and the player's character with its heater (left out of the
-- query) are never candidates.
FocusFrame.PROP_WHOLE = 24 -- studs: the longest side of a decor prop's box that still fades it whole

export type PropUnit = {
	inst: Instance, -- the decor Model (faded whole) or one part (architecture, structure)
	parts: { BasePart }, -- its query candidates, tested on the sight lines each pass
	over: boolean, -- a decor prop with a candidate part over the face on screen at the last refresh
}

-- The decor prop Model `part` belongs to: the outermost ancestor Model with a `PropKind` attribute that
-- has no instance marked `Architectural` (without a PropKind) between it and the part; nil when there is
-- none (architecture, structure, the ground).
function FocusFrame.propGroup(part: Instance): Model?
	local found: Model? = nil
	local node: Instance? = part
	while node do
		if node:IsA("Model") and node:GetAttribute("PropKind") ~= nil then
			found = node :: Model
		elseif node:GetAttribute("Architectural") ~= nil then
			break
		end
		node = node.Parent
	end
	return found
end

-- The box round a Model's drawn parts (Transparency under 1), turned like its biggest part; nil when it
-- draws none.
function FocusFrame.propBox(m: Instance): Box?
	local boxes: { Box } = {}
	local frame: CFrame? = nil
	local big = -1
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local size = d.Size
			table.insert(boxes, { cf = d.CFrame, half = size / 2 })
			local vol = size.X * size.Y * size.Z
			if vol > big then
				big, frame = vol, d.CFrame.Rotation
			end
		end
	end
	return if frame then FocusFrame.hull(frame, boxes) else nil
end

-- Whether decor Model `m` fades whole: its box's longest side at most PROP_WHOLE.
function FocusFrame.wholeProp(m: Instance): boolean
	local box = FocusFrame.propBox(m)
	return box ~= nil and 2 * math.max(box.half.X, box.half.Y, box.half.Z) <= FocusFrame.PROP_WHOLE + 1e-6
end

-- The 12 edges of a box's corners in the order x, y, z each -1 then 1 (corner 1 all -1, 8 all +1).
local EDGES = {
	{ 1, 2 },
	{ 3, 4 },
	{ 5, 6 },
	{ 7, 8 },
	{ 1, 3 },
	{ 2, 4 },
	{ 5, 7 },
	{ 6, 8 },
	{ 1, 5 },
	{ 2, 6 },
	{ 3, 7 },
	{ 4, 8 },
}

-- Whether the box at `cf` (half sizes `half`) covers some of the face on `cam`: the part of it in front
-- of the face plane (its corners there and the points where its edges cross the plane), projected,
-- overlaps the face's screen rect `flo`..`fhi` (FocusFrame.rect of facePoints). Every such point lies on
-- a ray from the eye to a face point, before the face. False when the box lies wholly behind the plane;
-- nil when a point is behind the camera (the sight lines decide then).
function FocusFrame.overFace(
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: Face,
	cf: CFrame,
	half: Vector3,
	flo: Vector2,
	fhi: Vector2
): boolean?
	local pts: { Vector3 } = {}
	local ds: { number } = {}
	local ahead = false
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local p = cf:PointToWorldSpace(Vector3.new(x * half.X, y * half.Y, z * half.Z))
				local d = (p - face.centre):Dot(face.n)
				table.insert(pts, p)
				table.insert(ds, d)
				ahead = ahead or d > 1e-3
			end
		end
	end
	if not ahead then
		return false
	end
	local front: { Vector3 } = {}
	for i, d in ds do
		if d >= 0 then
			table.insert(front, pts[i])
		end
	end
	for _, e in EDGES do
		local da, db = ds[e[1]], ds[e[2]]
		if (da < 0) ~= (db < 0) then
			table.insert(front, pts[e[1]]:Lerp(pts[e[2]], da / (da - db)))
		end
	end
	local lo, hi = FocusFrame.rect(cam, fovY, aspect, front)
	if not (lo and hi) then
		return nil
	end
	return lo.X < fhi.X and hi.X > flo.X and lo.Y < fhi.Y and hi.Y > flo.Y
end

-- The fade units of FocusClear's prop candidates `parts` (the query's, already through `isProp`) seen
-- from `cam`: one per decor Model that fades whole (`propGroup`, `wholeProp`; cached in `fits` across
-- refreshes), its `over` set when one of its candidate parts is `overFace`; one per other part.
function FocusFrame.propUnits(
	parts: { BasePart },
	cam: CFrame,
	fovY: number,
	aspect: number,
	face: Face,
	fits: { [Instance]: boolean }?
): { PropUnit }
	local cache: { [Instance]: boolean } = fits or {}
	local flo, fhi = FocusFrame.rect(cam, fovY, aspect, FocusFrame.facePoints(face))
	local out: { PropUnit } = {}
	local byModel: { [Instance]: PropUnit } = {}
	for _, part in parts do
		local g: Model? = FocusFrame.propGroup(part)
		if g then
			local ok = cache[g]
			if ok == nil then
				ok = FocusFrame.wholeProp(g)
				cache[g] = ok
			end
			if not ok then
				g = nil
			end
		end
		if g then
			local u: PropUnit? = byModel[g]
			if not u then
				local made: PropUnit = { inst = g :: Instance, parts = {}, over = false }
				byModel[g] = made
				table.insert(out, made)
				u = made
			end
			local unit = u :: PropUnit
			table.insert(unit.parts, part)
			if
				not unit.over
				and flo
				and fhi
				and FocusFrame.overFace(cam, fovY, aspect, face, part.CFrame, part.Size / 2, flo, fhi) == true
			then
				unit.over = true
			end
		else
			local lone: PropUnit = { inst = part :: Instance, parts = { part }, over = false }
			table.insert(out, lone)
		end
	end
	return out
end

-- Whether unit `u` hides some of the view from `eye`: over the face at the last refresh, or one of its
-- candidate parts (still in the world) on a segment from `eye` to any of `targets`.
function FocusFrame.unitOnSight(eye: Vector3, targets: { Vector3 }, u: PropUnit): boolean
	if u.over then
		return true
	end
	for _, p in u.parts do
		if p.Parent then
			local cf, half = p.CFrame, p.Size / 2
			for _, pt in targets do
				if FocusFrame.segmentHitsBox(eye, pt, cf, half) then
					return true
				end
			end
		end
	end
	return false
end

-- One fade record's step (FocusClear.step): `fd.value` moves towards `fd.target` by `rate`. Returns
-- whether the owned properties are written now (`write`) and whether the record is dropped after that
-- (`drop`). `attached`: the faded instance is still in the watched hierarchy (the Workspace).
-- Codex audit 2026-12-05c #6: a detached instance was never written again and its record was dropped
-- once it had eased to 0, so a decor prop that left the Workspace faded (streamed out, removed) came
-- back with its fade and its lettering off. One that leaves is restored at once (value and target 0,
-- written) before its record is dropped.
function FocusFrame.fadeTick(fd: { value: number, target: number }, rate: number, attached: boolean): (boolean, boolean)
	if not attached then
		fd.value, fd.target = 0, 0
		return true, true
	end
	local write = false
	if fd.value ~= fd.target then
		if fd.value < fd.target then
			fd.value = math.min(fd.target, fd.value + rate)
		else
			fd.value = math.max(fd.target, fd.value - rate)
		end
		write = attached
	end
	local drop = fd.value <= 0 and fd.target <= 0
	if drop and attached then
		write = true
	end
	return write, drop
end

return FocusFrame
