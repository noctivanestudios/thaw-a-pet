--!strict
-- Followers in a group and out of the thaw view (GAME_SPEC §4 Pets rev 60, R41; FOL-03, FOL-01).
-- Pure maths: no instances, no services, the same result on every client. Tested in
-- tests/FollowFormation.spec.luau.
--
-- Formation (`layout`): up to MAX followers in an uneven fan beside and behind the owner, never ahead
-- of the walking direction. Slot lines alternate sides and each next one sits further back; each pet
-- keeps a small offset of its own (angle, distance) and its own follow lag, all stable from its key
-- (the pet's uid, `seed`). The biggest pets are placed first, on the rear lines; each takes the
-- nearest distance on its line where its footprint (with GAP) clears the owner's arms band and the
-- pets already placed, never mirroring another slot or lining up three. Nearest edges stay within EDGE
-- studs of the owner's root while there is room, else within EDGE_MAX. When the lines leave a pet beyond
-- EDGE, a packed shape built from the footprints themselves is tried, whose bounds hold for any sizes:
-- one or two pets of any size and five tiny or small ones always have room, and every species stays
-- within EDGE_MAX. Footprints are the followers' drawn boxes: FollowerController lays out the moving
-- boxes (spec rev 65: at most the Large class size, PetLogic.followBox, at most about 18 by 18 studs)
-- and, when a huge follower grows back while its owner stands (rev 67), the full ones too.
--
-- Thaw view (`focusSpots`, R41, owner in capitals: followers must absolutely not block the view while
-- thawing): every follower stands behind the plane of the block's front face. The camera and the
-- character are in front of that plane, and every sight line (camera to the face, its seams, the beam
-- and the character) stays in front of it, so a box behind it can never cover any of them, however big
-- the pet. Given the focus camera (`view`), a spot must also stay off the part of the screen the thaw
-- view keeps (`keepRect`: the block with its depth, the beam and the character, plus VIEW_MARGIN): a
-- pet behind the clear ice or just behind the character shows through or round them (Studio review
-- 2026-12-04). Spots are tried beside the block on the character's side, then the other side, then
-- behind the block, nearest to the character first; a spot must pass the caller's `free` check
-- (walkable floor, no prop, wall, block or other follower in the box). A pet with no free spot is
-- hidden.
--
-- Cost (2026-12-04, coordinator: no visible hitch): a line search skips whole runs of grid points the
-- arms band, a gap or a mirror image rules out (intervals along the line) and checks only the rest;
-- a sweep searches the other lines only below the best edge found. Same result as the plain scan
-- (`PRUNE` false, tests/FollowLayout.spec.luau), about 25 times faster for five huge pets. `layoutJob`
-- and `stepJob` spread one layout over frames; `provisional` is the cheap stand-in meanwhile.
--
-- Rest slots (spec rev 72; the owner chose "Ставати збоку", stand to the side, when a huge pet at rest
-- stood between the camera and the player and turned translucent): `layout` may take a `Strip`, the
-- strip from the owner's root toward the local camera (walking space, VIEW_HALF either side of its
-- centre line: the arms band plus GAP). Every footprint keeps off it while there is room within
-- EDGE_MAX, before the EDGE preference: a pet first tries its line and the sweep within EDGE off the
-- strip, then within EDGE_MAX off it, then the same on it (`slot.clear` false: only when nothing off it
-- fits). Every other rule holds as without a strip. FollowerController lays out the local player's
-- stopped formation with the strip toward its camera; walking and other players' formations take none.
--
-- Walking space: X to the owner's right, Z behind the owner (+Z is behind), both along the walking
-- direction. A footprint is the pet's box seen from above: `w` across (X), `l` along its facing (Z).

local FocusFrame = require(script.Parent.FocusFrame)
local PetLogic = require(script.Parent.PetLogic)

local FollowFormation = {}

FollowFormation.MAX = 5 -- follow slots (GAME_SPEC §3 Follow slots: 1 free, up to 5)
FollowFormation.GAP = 0.3 -- studs kept between footprints, and from the owner's arms band
FollowFormation.ARMS = 2 -- the owner's arms band: studs from the root's centre
-- Expand the search envelope with the animals. The first fit still starts
-- at the player's unchanged arms band, so smaller companions stay close.
FollowFormation.EDGE = 6 * PetLogic.WORLD_SCALE
FollowFormation.EDGE_MAX = 12 * PetLogic.WORLD_SCALE
-- Slot lines, degrees from straight behind (+ the owner's right): sides alternate, each next line
-- further back, unevenly spaced (never a mirrored pair or an even fan).
FollowFormation.LINES = { 68, -54, 37, -23, 6 }
FollowFormation.JITTER_ANGLE = 10 -- a pet's own angle offset: up to this many degrees either way
FollowFormation.JITTER_DIST = 0.8 -- ... and up to this many studs further out
FollowFormation.LAG_MIN = 0.10 -- a pet's own follow lag (seconds)
FollowFormation.LAG_MAX = 0.25
FollowFormation.MIRROR = 0.5 -- two slots closer than this to mirror images count as mirrored
FollowFormation.LINE = 0.3 -- three slots within this of one straight line count as a row
FollowFormation.STEP = 0.1 -- studs between tried distances along a line
FollowFormation.SWEEP = 3 -- degrees between lines tried when a pet's own line has no room
-- The packed formation (`layout`'s fallback, bounds for any footprint): studs beyond the arms band for
-- the pets beside the owner, the left one this much further back, the one behind this far off the
-- walking line, and how far each may move out to pass the mirror and row rules.
FollowFormation.PACK_IN = 0.1
FollowFormation.PACK_STAGGER = 0.6
FollowFormation.PACK_OFFSET = 0.4
FollowFormation.PACK_PUSH = 3 * PetLogic.WORLD_SCALE
FollowFormation.PACK_STEP = FollowFormation.STEP * PetLogic.WORLD_SCALE -- keep 30 steps at either scale
FollowFormation.PACK_DEPTH = 0.7 -- ... the one behind this much further back in the second shape

-- R41 thaw view
FollowFormation.BEHIND = 0.5 -- every follower box at least this far behind the face plane
FollowFormation.SPOT_STEP = 1 -- studs between tried spots (a quarter of a big pet's short side)
FollowFormation.SPOT_OUT = 12 -- beside the block: up to this far (plus the pet's width) out from its side
FollowFormation.BACK_OUT = 12 -- behind the block: up to this far (plus the pet's length) back
FollowFormation.MAX_QUERIES = 1200 -- `free` checks per focus at most (each is an engine box query)
FollowFormation.VIEW_MARGIN = 0.04 -- screen units (the view is -1..1 across) kept round the thaw view
-- Kept on top of GAP and BEHIND when spots are chosen in face space (doubles): a spot is stored as a
-- world CFrame (Vector3 is single precision, about 2e-6 studs at 30 studs from the origin), so a box
-- chosen exactly GAP from another came back 1e-6 short of it (FOL-03-AC1 after the 2026-12-04 wing
-- merge changed footprints so two pets landed exactly GAP apart).
FollowFormation.SLACK = 1e-3
-- Rest slots (rev 72): half-width of the strip toward the camera that rest footprints keep off
FollowFormation.VIEW_HALF = FollowFormation.ARMS + FollowFormation.GAP
-- Studs: no slot's centre is further than this from the owner's root, with the follow leash's 1.5 of
-- slack, including the half-diagonal of a full-size Huge specimen. FollowerController steps another
-- owner's followers while the owner is within its cull distance plus this, and draws each one by its
-- own distance (Codex audit B8).
FollowFormation.OWNER_REACH = 30 * PetLogic.WORLD_SCALE

-- The strip from the owner's root toward the camera: unit direction (walking space: x right, z behind)
-- and half-width.
export type Strip = { x: number, z: number, c: number }

export type Pet = {
	w: number, -- footprint across (X) at the pet's world size
	l: number, -- footprint along its facing (Z)
	h: number?, -- height (focus spots)
	key: (string | number)?, -- the pet's uid or its `seed`: the stable offset and lag
}

export type Slot = {
	pos: Vector2, -- walking space: X right, Y here = Z behind
	line: number, -- slot line index (LINES)
	angle: number, -- the line's angle with the pet's own offset (degrees)
	edge: number, -- nearest edge from the owner's root (studs, horizontal)
	room: boolean, -- placed within EDGE
	crowded: boolean, -- nowhere within EDGE_MAX cleared the others (never for the game's pets)
	clear: boolean, -- off the strip toward the camera (rev 72; always true without a strip)
	lag: number, -- follow lag (seconds)
}

-- A stable number from a key (a uid string, or already a number): djb2 kept below 2^31, so every
-- client gets the same value with plain double arithmetic.
function FollowFormation.seed(key: (string | number)?): number
	if type(key) == "number" then
		return if key == key and key >= 0 and key < 2 ^ 31 then math.floor(key) else 0
	end
	local h = 5381
	if type(key) == "string" then
		for i = 1, #key do
			h = (h * 33 + string.byte(key, i)) % 2147483647
		end
	end
	return h
end

-- The pet's own offset and lag from its key: angle offset (degrees, within +-JITTER_ANGLE), extra
-- distance (0..JITTER_DIST studs) and lag (LAG_MIN..LAG_MAX seconds).
function FollowFormation.jitter(key: (string | number)?): (number, number, number)
	local s = FollowFormation.seed(key)
	local a = (s % 1009) / 1008
	local d = (math.floor(s / 1009) % 1013) / 1012
	local g = (math.floor(s / (1009 * 1013)) % 997) / 996
	return (a * 2 - 1) * FollowFormation.JITTER_ANGLE,
		d * FollowFormation.JITTER_DIST,
		FollowFormation.LAG_MIN + g * (FollowFormation.LAG_MAX - FollowFormation.LAG_MIN)
end

local function finitePositive(n: any): number
	return if type(n) == "number" and n == n and n > 0 and n < math.huge then n else 0
end

-- Distance from the owner's root (the origin) to an axis-aligned footprint centred at `c`.
function FollowFormation.edgeOf(c: Vector2, w: number, l: number): number
	local dx = math.max(math.abs(c.X) - w / 2, 0)
	local dz = math.max(math.abs(c.Y) - l / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Gap between two axis-aligned footprints (0 when they touch or overlap).
function FollowFormation.gapOf(a: Vector2, aw: number, al: number, b: Vector2, bw: number, bl: number): number
	local dx = math.max(math.abs(a.X - b.X) - (aw + bw) / 2, 0)
	local dz = math.max(math.abs(a.Y - b.Y) - (al + bl) / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Whether two slots are mirror images across the walking line (within MIRROR).
function FollowFormation.mirrored(a: Vector2, b: Vector2): boolean
	return math.abs(a.X + b.X) < FollowFormation.MIRROR and math.abs(a.Y - b.Y) < FollowFormation.MIRROR
end

-- The smallest height of the triangle a, b, c: how far the three are from lying on one line.
function FollowFormation.lineness(a: Vector2, b: Vector2, c: Vector2): number
	local area2 = math.abs((b.X - a.X) * (c.Y - a.Y) - (b.Y - a.Y) * (c.X - a.X))
	local longest = math.max((b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude)
	return if longest > 1e-9 then area2 / longest else 0
end

-- The strip toward the camera at `angle` (degrees from straight behind, + the owner's right: the
-- LINES convention), `half` studs either side (VIEW_HALF by default).
function FollowFormation.strip(angle: number, half: number?): Strip
	local a = math.rad(angle)
	return { x = math.sin(a), z = math.cos(a), c = if half then half else FollowFormation.VIEW_HALF }
end

-- The direction from an owner at `root` walking along `heading` to `cam` in walking space: degrees
-- from straight behind, + the owner's right (the `strip` and LINES convention; the inverse of
-- PetLogic.followTarget's mapping). Nil within a stud of the root (first person) or without a heading.
function FollowFormation.cameraAngle(heading: Vector3, root: Vector3, cam: Vector3): number?
	local d = Vector3.new(cam.X - root.X, 0, cam.Z - root.Z)
	local hf = Vector3.new(heading.X, 0, heading.Z)
	if d.Magnitude < 1 or hf.Magnitude < 1e-4 then
		return nil
	end
	local h = hf.Unit
	local right = Vector3.new(-h.Z, 0, h.X)
	return math.deg(math.atan2(d:Dot(right), -d:Dot(h)))
end

-- Narrows (lo, hi) to where `a * r + b > 0` (an empty interval: lo >= hi).
local function above(a: number, b: number, lo: number, hi: number): (number, number)
	if math.abs(a) < 1e-12 then
		if b > 0 then
			return lo, hi
		end
		return 1, 0
	end
	local r = -b / a
	if a > 0 then
		return math.max(lo, r), hi
	end
	return lo, math.min(hi, r)
end

-- Where the footprint centred at r * (sx, cz) overlaps the strip (more than touching): the open
-- interval of r, or nil. Separating axes of a box and a half-strip: the strip's normal, its start (the
-- owner, along its direction) and the box's own two axes; they overlap where no axis separates them.
-- `onStrip` is the same test at one point.
local function stripSpan(sx: number, cz: number, hx: number, hz: number, s: Strip): (number?, number?)
	local dx, dz, c = s.x, s.z, s.c
	local nx, nz = -dz, dx
	local across = c + hx * math.abs(nx) + hz * math.abs(nz)
	local un = sx * nx + cz * nz
	local lo, hi = -math.huge, math.huge
	lo, hi = above(-un, across, lo, hi)
	lo, hi = above(un, across, lo, hi)
	lo, hi = above(sx * dx + cz * dz, hx * math.abs(dx) + hz * math.abs(dz), lo, hi)
	local ex, ez = c * math.abs(nx), c * math.abs(nz)
	if dx >= -1e-12 then
		lo, hi = above(sx, hx + ex, lo, hi)
	end
	if dx <= 1e-12 then
		lo, hi = above(-sx, hx + ex, lo, hi)
	end
	if dz >= -1e-12 then
		lo, hi = above(cz, hz + ez, lo, hi)
	end
	if dz <= 1e-12 then
		lo, hi = above(-cz, hz + ez, lo, hi)
	end
	if lo >= hi then
		return nil, nil
	end
	return lo, hi
end

-- Whether a footprint centred at `c` overlaps the strip (touching does not count).
function FollowFormation.onStrip(c: Vector2, w: number, l: number, s: Strip): boolean
	local lo, hi = stripSpan(c.X, c.Y, w / 2, l / 2, s)
	return lo ~= nil and hi ~= nil and lo < 1 and 1 < hi
end

-- Rev 72 (FOL-04-AC3, Studio 2026-12-05: a huge wyrm at 2.6 standing beside its owner in a clear rest
-- slot kept UI/FocusClear's 0.6 "big on screen" fade for up to 6.8 s): whether a follower stands in its
-- owner's rest layout off the camera's strip. The own owner is stopped (`stopped`), the rest layout was
-- laid out toward a camera direction (`restAngle`; nil: no strip, nothing to stand off) and is in place
-- (`restOk`), the pet follows (not on a focus or return way: `following`) on that layout's slot
-- (`slot` is `restSlot`, pet.slotFull) and the slot is clear of the strip.
function FollowFormation.restsClear(
	stopped: boolean,
	restAngle: number?,
	restOk: boolean,
	following: boolean,
	slot: Slot?,
	restSlot: Slot?
): boolean
	return stopped
		and restAngle ~= nil
		and restOk
		and following
		and slot ~= nil
		and slot == restSlot
		and slot.clear == true
end

-- UI/FocusClear's walking fade for one follower outside the thaw focus (FOL-01, FOL-04): "hide" when the
-- camera is in or right next to its box (`near`), "fade" while it lies on the line from the camera to
-- the character (`onLine`), "big" while it covers more than FocusClear.WALK_AREA of the screen (`big`);
-- nil: drawn as it is. Rev 72: a follower that stands in a clear rest slot (`resting`, restsClear) is
-- never faded for its size: standing, the own followers are beside the player at full size and visible.
-- The line and the camera inside it still fade it (a camera turned onto it: the rest layout follows).
function FollowFormation.walkFade(near: boolean, onLine: boolean, big: boolean, resting: boolean): string?
	if near then
		return "hide"
	elseif onLine then
		return "fade"
	elseif big and not resting then
		return "big"
	end
	return nil
end

type Placed = { pos: Vector2, x: number, z: number, w: number, l: number } -- x, z: pos as plain numbers

-- Work done since the counters were last reset (tests: the layout's cost in operations, not time):
-- line searches (`onLine`) and fit checks (`fits`).
FollowFormation.work = { lines = 0, fits = 0 }

local function fits(c: Vector2, w: number, l: number, placed: { Placed }, strip: Strip?): boolean
	FollowFormation.work.fits += 1
	if c.Y < 0 then
		return false -- never ahead of the walking direction
	end
	if FollowFormation.edgeOf(c, w, l) < FollowFormation.ARMS + FollowFormation.GAP then
		return false
	end
	if strip and FollowFormation.onStrip(c, w, l, strip) then
		return false -- rev 72: a rest slot keeps off the camera's strip
	end
	for _, p in placed do
		if FollowFormation.gapOf(c, w, l, p.pos, p.w, p.l) < FollowFormation.GAP then
			return false
		end
		if FollowFormation.mirrored(c, p.pos) then
			return false
		end
	end
	for i = 1, #placed do
		for j = i + 1, #placed do
			if FollowFormation.lineness(c, placed[i].pos, placed[j].pos) < FollowFormation.LINE then
				return false
			end
		end
	end
	return true
end

local function along(angle: number, r: number): Vector2
	local a = math.rad(angle)
	return Vector2.new(math.sin(a) * r, math.cos(a) * r)
end

-- Time slicing (`layoutJob`): the running job's slice ends at this os.clock() time; math.huge outside
-- a job's step, so a plain `layout` call never yields.
local sliceEnd = math.huge
local function checkpoint()
	if os.clock() > sliceEnd and coroutine.isyieldable() then
		coroutine.yield()
	end
end

-- Where the line r -> (sx, cz) * r (r >= 0) runs inside the open box |x - x0| < hx, |z - z0| < hz:
-- (lo, hi), or nil.
local function rayBox(sx: number, cz: number, x0: number, z0: number, hx: number, hz: number): (number?, number?)
	local lo, hi = -math.huge, math.huge
	if math.abs(sx) < 1e-12 then
		if math.abs(x0) >= hx then
			return nil, nil
		end
	else
		local a, b = (x0 - hx) / sx, (x0 + hx) / sx
		lo, hi = math.max(lo, math.min(a, b)), math.min(hi, math.max(a, b))
	end
	if math.abs(cz) < 1e-12 then
		if math.abs(z0) >= hz then
			return nil, nil
		end
	else
		local a, b = (z0 - hz) / cz, (z0 + hz) / cz
		lo, hi = math.max(lo, math.min(a, b)), math.min(hi, math.max(a, b))
	end
	if lo >= hi then
		return nil, nil
	end
	return lo, hi
end

-- The disc of radius g round (qx, qz) along the line: widens (lo, hi) by where the line is inside it.
local function rayDisc(
	sx: number,
	cz: number,
	qx: number,
	qz: number,
	g: number,
	lo: number,
	hi: number
): (number, number)
	local m = sx * qx + cz * qz
	local d = m * m - (qx * qx + qz * qz - g * g)
	if d > 0 then
		local root = math.sqrt(d)
		return math.min(lo, m - root), math.max(hi, m + root)
	end
	return lo, hi
end

-- Where that line runs closer than `g` to the box |x - x0| <= hx, |z - z0| <= hz (a rounded rectangle:
-- the box grown by g along each axis, and a disc of radius g on each corner; convex, so one interval).
local function rayRounded(
	sx: number,
	cz: number,
	x0: number,
	z0: number,
	hx: number,
	hz: number,
	g: number
): (number?, number?)
	local lo, hi = math.huge, -math.huge
	local a, b = rayBox(sx, cz, x0, z0, hx + g, hz)
	if a and b then
		lo, hi = math.min(lo, a), math.max(hi, b)
	end
	a, b = rayBox(sx, cz, x0, z0, hx, hz + g)
	if a and b then
		lo, hi = math.min(lo, a), math.max(hi, b)
	end
	lo, hi = rayDisc(sx, cz, x0 - hx, z0 - hz, g, lo, hi)
	lo, hi = rayDisc(sx, cz, x0 - hx, z0 + hz, g, lo, hi)
	lo, hi = rayDisc(sx, cz, x0 + hx, z0 - hz, g, lo, hi)
	lo, hi = rayDisc(sx, cz, x0 + hx, z0 + hz, g, lo, hi)
	if lo >= hi then
		return nil, nil
	end
	return lo, hi
end

-- Interval pruning tolerance (studs): a grid point within this of an interval's ends is checked with
-- `fits` itself (positions are single precision in the engine), so pruning never skips a point the
-- plain scan would take.
local PRUNE_TOL = 1e-4
-- false: the plain scan (every grid point through `fits`, unbounded sweeps), the reference the tests
-- compare the pruned search with (tests/FollowLayout.spec.luau)
FollowFormation.PRUNE = true

-- onLine's rule intervals (shrunk by PRUNE_TOL). Shared scratch: onLine only yields at its start, so a
-- job resumed between two calls never sees another job's intervals.
local ruleLo: { number } = table.create(16, 0)
local ruleHi: { number } = table.create(16, 0)
local ruleCount = 0

local function addRule(lo: number?, hi: number?)
	if lo and hi and hi - lo > 2 * PRUNE_TOL then
		ruleCount += 1
		ruleLo[ruleCount] = lo + PRUNE_TOL
		ruleHi[ruleCount] = hi - PRUNE_TOL
	end
end

-- The first grid index from `k` on outside every rule interval (one jump can land in another).
local function pastRules(k: number, step: number): number
	local moved = true
	while moved do
		moved = false
		local r = k * step
		for j = 1, ruleCount do
			if r > ruleLo[j] and r < ruleHi[j] then
				k = math.max(k + 1, math.ceil(ruleHi[j] / step))
				moved = true
				break
			end
		end
	end
	return k
end

-- The nearest point on the line at `angle` where the footprint fits with its nearest edge within
-- `limit`, then `extra` studs further out if that still fits; nil when none. The points are the STEP
-- grid along the line (the plain scan tries each in turn); runs of points the arms band, a gap to a
-- placed pet or a mirror image rule out are skipped whole (each rule is an interval along the line),
-- and only the rest go through `fits` (which adds the row rule), so the result is the plain scan's.
-- The arms band comes first: when the first point past it is already beyond `limit` (a bounded sweep,
-- `swept`), the line is done before the other rules are built.
local function onLine(
	angle: number,
	w: number,
	l: number,
	placed: { Placed },
	limit: number,
	extra: number,
	strip: Strip?
): Vector2?
	checkpoint()
	FollowFormation.work.lines += 1
	local step = FollowFormation.STEP
	local reach = limit + math.max(w, l) / 2 * 1.5 + 1
	local rad = math.rad(angle)
	local sx, cz = math.sin(rad), math.cos(rad)
	ruleCount = 0
	-- a nearest edge is never further than the centre, so nothing nearer than the arms band can fit
	local k = math.floor((FollowFormation.ARMS + FollowFormation.GAP) / step)
	if FollowFormation.PRUNE then
		addRule(rayRounded(sx, cz, 0, 0, w / 2, l / 2, FollowFormation.ARMS + FollowFormation.GAP))
		k = pastRules(k, step)
		if k * step > reach or FollowFormation.edgeOf(along(angle, k * step), w, l) > limit then
			return nil -- further out only grows the edge
		end
		for _, p in placed do
			addRule(rayRounded(sx, cz, p.x, p.z, (w + p.w) / 2, (l + p.l) / 2, FollowFormation.GAP))
			addRule(rayBox(sx, cz, -p.x, p.z, FollowFormation.MIRROR, FollowFormation.MIRROR))
		end
		if strip then
			addRule(stripSpan(sx, cz, w / 2, l / 2, strip))
		end
	end
	while true do
		k = pastRules(k, step)
		if k * step > reach then
			break
		end
		local r = k * step
		k += 1
		local c = along(angle, r)
		local edge = FollowFormation.edgeOf(c, w, l)
		if edge > limit then
			if r > limit then
				return nil -- further out only grows the edge from here on
			end
		elseif fits(c, w, l, placed, strip) then
			if extra > 0 then
				local c2 = along(angle, r + extra)
				if FollowFormation.edgeOf(c2, w, l) <= limit and fits(c2, w, l, placed, strip) then
					return c2
				end
			end
			return c
		end
	end
	return nil
end

-- Lines other than the pet's own, nearest angle first (-90..90: never ahead), the smaller angle first
-- on a tie: the SWEEP grid merged outwards from `own` (the order a sort by distance gives).
local function sweep(own: number): { number }
	local grid = {}
	local a = -90
	while a <= 90 + 1e-9 do
		table.insert(grid, a)
		a += FollowFormation.SWEEP
	end
	local out = table.create(#grid)
	local hi = 1
	while hi <= #grid and grid[hi] < own do
		hi += 1
	end
	local lo = hi - 1
	while lo >= 1 or hi <= #grid do
		if hi > #grid or (lo >= 1 and math.abs(grid[lo] - own) <= math.abs(grid[hi] - own)) then
			table.insert(out, grid[lo])
			lo -= 1
		else
			table.insert(out, grid[hi])
			hi += 1
		end
	end
	return out
end

-- The best spot within `limit` on any swept line: the smallest nearest edge. Once a spot is found the
-- other lines are searched only below its edge (the first fit along a line has that line's smallest
-- edge, so the answer is the same and most lines stop after a few points).
local function swept(
	own: number,
	w: number,
	l: number,
	placed: { Placed },
	limit: number,
	strip: Strip?
): (Vector2?, number)
	local best: Vector2? = nil
	local bestEdge, bestAngle = math.huge, own
	for _, a in sweep(own) do
		local bound = if FollowFormation.PRUNE then math.min(limit, bestEdge - 1e-6) else limit
		local c = onLine(a, w, l, placed, bound, 0, strip)
		if c then
			local e = FollowFormation.edgeOf(c, w, l)
			if e < bestEdge - 1e-6 then
				best, bestEdge, bestAngle = c, e, a
			end
		end
	end
	return best, bestAngle
end

-- One pet's spot: its own line within EDGE; else the best line within EDGE_MAX, which is the best line
-- within EDGE when its edge is within EDGE (a sweep takes the smallest edge, and along a line the
-- first fit has that line's smallest); else its own line within EDGE_MAX, else that best line. The
-- same order as sweeping within EDGE and then within EDGE_MAX, with one sweep less. Nil: none within
-- EDGE_MAX.
local function search(
	angle: number,
	w: number,
	l: number,
	placed: { Placed },
	extra: number,
	strip: Strip?
): (Vector2?, number)
	local c = onLine(angle, w, l, placed, FollowFormation.EDGE, extra, strip)
	if c then
		return c, angle
	end
	local best, at = swept(angle, w, l, placed, FollowFormation.EDGE_MAX, strip)
	if best and FollowFormation.edgeOf(best, w, l) <= FollowFormation.EDGE then
		return best, at
	end
	local own = onLine(angle, w, l, placed, FollowFormation.EDGE_MAX, extra, strip)
	if own then
		return own, angle
	end
	return best, at
end

-- One try at the formation: the pet of rank k (biggest footprint first) takes line `lineOf[k]`, the
-- line angles times `sign` (1, or -1 for the mirror image). Returns the slots, how many came out
-- crowded, how many have no room within EDGE and how many stand on the `strip` (rev 72).
local function tryLayout(
	pets: { Pet },
	order: { number },
	lineOf: { [number]: number },
	sign: number,
	strip: Strip?
): ({ Slot }, number, number, number)
	local placed: { Placed } = {}
	local out: { Slot } = {}
	local crowdedCount, noRoomCount, stripCount = 0, 0, 0
	for rank, i in order do
		local p = pets[i]
		local w, l = finitePositive(p.w), finitePositive(p.l)
		local da, dd, lag = FollowFormation.jitter(p.key)
		local line = lineOf[rank]
		local angle = sign * FollowFormation.LINES[line] + da
		-- rev 72: off the strip within EDGE, then within EDGE_MAX; only then on it
		local c: Vector2?, at = nil, angle
		if strip then
			c, at = search(angle, w, l, placed, dd, strip)
		end
		if not c then
			c, at = search(angle, w, l, placed, dd, nil)
		end
		local crowded = c == nil
		if crowded then
			crowdedCount += 1
		end
		local pos = c or along(angle, FollowFormation.EDGE_MAX + math.min(w, l) / 2)
		local edge = FollowFormation.edgeOf(pos, w, l)
		local room = edge <= FollowFormation.EDGE + 1e-9
		if not room then
			noRoomCount += 1
		end
		local clear = not (strip and FollowFormation.onStrip(pos, w, l, strip))
		if not clear then
			stripCount += 1
		end
		table.insert(placed, { pos = pos, x = pos.X, z = pos.Y, w = w, l = l })
		out[i] = {
			pos = pos,
			line = line,
			angle = at,
			edge = edge,
			room = room,
			crowded = crowded,
			clear = clear,
			lag = lag,
		}
	end
	return out, crowdedCount, noRoomCount, stripCount
end

type Box = { x0: number, x1: number, y0: number, y1: number }

-- The packed formation: a fixed shape built from the pets' own footprints, so its bounds hold for any
-- sizes. By rank (biggest first): beside the owner on the right (1), beside on the left PACK_STAGGER
-- further back (2: never the right one's mirror image), behind PACK_OFFSET off the walking line and
-- `depth` further back (3), behind on the right (4) and behind on the left (5), times `sign`. (With
-- equal pets the last three nearly line up at depth 0, and moving the last one out to break the row
-- can cost more than the room left; at PACK_DEPTH the middle one is clearly behind.) Each starts clear of the ones
-- before it by GAP + SLACK along one axis and out of the arms band, and moves straight out in STEP
-- steps until `fits` passes (the mirror and row rules; moving out never closes a gap to an earlier
-- pet). With every side at most S studs the nearest edges start at most 2.4, 2.5, 0.9 + S / 2 + depth,
-- hypot(0.7 + S / 2, 0.3 + S / 2) and hypot(S / 2 - 0.1, 0.9 + S / 2). At 1.5x, S reaches
-- 9.36 for Small and 23.4 for Huge. The first two stand beside the owner, so one or two pets of any
-- size always have room. With a `strip` (rev 72) each pet first moves out to a spot off it, then (none
-- within PACK_PUSH) as without one. Returns what `tryLayout` does.
local function packed(
	pets: { Pet },
	order: { number },
	sign: number,
	depth: number,
	strip: Strip?
): ({ Slot }, number, number, number)
	local gap = FollowFormation.GAP + FollowFormation.SLACK
	local inner = FollowFormation.ARMS + FollowFormation.GAP + FollowFormation.PACK_IN
	local n = #order
	local placed: { Placed } = {}
	local boxes: { Box } = {}
	local out: { Slot } = {}
	local crowdedCount, noRoomCount, stripCount = 0, 0, 0
	for rank, i in order do
		local p = pets[i]
		local w, l = finitePositive(p.w), finitePositive(p.l)
		local _, _, lag = FollowFormation.jitter(p.key)
		-- the box's left and front sides (before `sign`) and the direction it moves out in
		local x0, y0, dx, dy
		if rank == 1 then
			x0, y0, dx, dy = inner, -l / 2, 1, 0
		elseif rank == 2 then
			x0, y0, dx, dy = -inner - w, FollowFormation.PACK_STAGGER - l / 2, -1, 0
		elseif rank == 3 then
			x0 = FollowFormation.PACK_OFFSET - w / 2
			y0 = math.max(inner, boxes[1].y1 + gap, boxes[2].y1 + gap) + depth
			dx, dy = 0, 1
		elseif rank == 4 then
			x0, y0, dx, dy = boxes[3].x1 + gap, math.max(inner, boxes[1].y1 + gap), 0, 1
		else
			x0, y0, dx, dy = boxes[3].x0 - gap - w, math.max(inner, boxes[2].y1 + gap), 0, 1
		end
		local function centre(t: number): Vector2
			return Vector2.new(sign * (x0 + dx * t + w / 2), y0 + dy * t + l / 2)
		end
		local t, c = 0, nil :: Vector2?
		checkpoint()
		for _, s in (if strip then { strip, false } else { false }) :: { any } do
			local avoid: Strip? = if s then s else nil
			t = 0
			while t <= FollowFormation.PACK_PUSH + 1e-9 do
				local at = centre(t)
				if FollowFormation.edgeOf(at, w, l) > FollowFormation.EDGE_MAX then
					break -- further out only grows the edge
				end
				if fits(at, w, l, placed, avoid) then
					c = at
					break
				end
				t += FollowFormation.PACK_STEP
			end
			if c then
				break
			end
		end
		local crowded = c == nil
		if crowded then
			crowdedCount += 1
			t = 0
		end
		local pos = c or centre(0)
		local edge = FollowFormation.edgeOf(pos, w, l)
		local room = edge <= FollowFormation.EDGE + 1e-9
		if not room then
			noRoomCount += 1
		end
		local clear = not (strip and FollowFormation.onStrip(pos, w, l, strip))
		if not clear then
			stripCount += 1
		end
		boxes[rank] = { x0 = x0 + dx * t, x1 = x0 + dx * t + w, y0 = y0 + dy * t, y1 = y0 + dy * t + l }
		table.insert(placed, { pos = pos, x = pos.X, z = pos.Y, w = w, l = l })
		out[i] = {
			pos = pos,
			line = n - rank + 1,
			angle = math.deg(math.atan2(pos.X, pos.Y)),
			edge = edge,
			room = room,
			crowded = crowded,
			clear = clear,
			lag = lag,
		}
	end
	return out, crowdedCount, noRoomCount, stripCount
end

-- The formation for `pets` (in follow order; at most MAX are placed): one slot per pet, in the same
-- order. Same input, same output on every call. The biggest pet takes the rearmost of the first n
-- lines, the next the one before, and so on. When that leaves a pet beyond EDGE (big pets can wall in
-- a smaller one), the packed formation is tried (two depths, both mirror images), and the try with
-- the fewest pets beyond EDGE_MAX, then beyond EDGE, wins; the line try first on a tie. Rotating and
-- mirroring the line assignment is the last resort. (Before 2026-12-04 the line tries were rotated
-- until none was beyond EDGE_MAX and the first such won: after the wing merge five Inky Octopi at size
-- 2.6, 0.09 studs shorter than before, left one beyond EDGE. Over five equal footprints on a 0.3-stud
-- grid up to 6.3 studs that missed EDGE for 31 of 441 sets, and a crowded set of big pets could take
-- over a second; one line try and the packed formation are cheap.)
local function orderOf(pets: { Pet }): { number }
	local n = math.min(#pets, FollowFormation.MAX)
	local order = {}
	for i = 1, n do
		table.insert(order, i)
	end
	local function area(i: number): number
		local p = pets[i]
		return finitePositive(p.w) * finitePositive(p.l)
	end
	table.sort(order, function(a: number, b: number): boolean
		local fa, fb = area(a), area(b)
		if fa ~= fb then
			return fa > fb
		end
		return a < b
	end)
	return order
end

-- Keep unobstructed followers parked. For a blocked pet prefer a short step on
-- its own side, even when the opposite side is closer to the owner.
local function adjustRest(pets: { Pet }, strip: Strip?, previous: { Slot }): { Slot }?
	if #previous ~= #pets or #pets > FollowFormation.MAX then
		return nil
	end
	local placed: { Placed } = {}
	local slots: { Slot } = {}
	local order = orderOf(pets)
	local function reserve(i: number, pos: Vector2)
		local p = pets[i]
		local slot = table.clone(previous[i])
		slot.pos = pos
		slot.angle = math.deg(math.atan2(pos.X, pos.Y))
		slot.edge = FollowFormation.edgeOf(pos, p.w, p.l)
		slot.room = slot.edge <= FollowFormation.EDGE
		slot.clear, slot.crowded = true, false
		slots[i] = slot
		table.insert(placed, { pos = pos, x = pos.X, z = pos.Y, w = p.w, l = p.l })
	end
	for _, i in order do
		local p, pos = pets[i], previous[i].pos
		if FollowFormation.edgeOf(pos, p.w, p.l) <= FollowFormation.EDGE_MAX and fits(pos, p.w, p.l, placed, strip) then
			reserve(i, pos)
		end
	end
	for _, i in order do
		if slots[i] then
			continue
		end
		local p, from = pets[i], previous[i].pos
		local best: Vector2? = nil
		local cost = math.huge
		for _, angle in sweep(previous[i].angle) do
			local pos = onLine(angle, p.w, p.l, placed, FollowFormation.EDGE_MAX, 0, strip)
			if pos then
				local cross = if from.X * pos.X < 0 then 4 else 0
				local distance = (pos - from).Magnitude + cross
				if distance < cost then
					best, cost = pos, distance
				end
			end
		end
		if not best then
			return nil -- only a complete repack can make room
		end
		reserve(i, best)
	end
	return slots
end

-- Rev 72: with a strip, a try with fewer pets on it wins before one with fewer beyond EDGE (the owner
-- chose pets beside the player over pets near it but on the camera line).
local function layoutCore(pets: { Pet }, strip: Strip?): { Slot }
	local n = math.min(#pets, FollowFormation.MAX)
	local order = orderOf(pets)
	local best: { Slot } = {}
	local bestCrowded, bestStrip, bestNoRoom = math.huge, math.huge, math.huge
	local function keep(slots: { Slot }, crowded: number, noRoom: number, onStrip: number): boolean
		if
			crowded < bestCrowded
			or (crowded == bestCrowded and onStrip < bestStrip)
			or (crowded == bestCrowded and onStrip == bestStrip and noRoom < bestNoRoom)
		then
			best, bestCrowded, bestStrip, bestNoRoom = slots, crowded, onStrip, noRoom
		end
		return crowded == 0 and noRoom == 0 and onStrip == 0
	end
	local function lineTry(k: number): ({ Slot }, number, number, number)
		local rot, sign = k // 2, if k % 2 == 0 then 1 else -1
		local lineOf: { [number]: number } = {}
		for rank = 1, n do
			lineOf[rank] = (n - rank + rot) % n + 1
		end
		return tryLayout(pets, order, lineOf, sign, strip)
	end
	if keep(lineTry(0)) then
		return best
	end
	for _, depth in { 0, FollowFormation.PACK_DEPTH } do
		for _, sign in { 1, -1 } do
			if keep(packed(pets, order, sign, depth, strip)) then
				return best
			end
		end
	end
	if bestCrowded == 0 then
		-- When a broad wing or tail blocks the camera in a mixed group, try
		-- the mirrored starting lines once before accepting the obstruction.
		if strip and bestStrip > 0 and n >= 3 then
			local largest, smallest = pets[order[1]], pets[order[n]]
			if largest.w ~= smallest.w or largest.l ~= smallest.l then
				keep(lineTry(1))
			end
		end
		return best
	end
	-- (never for the game's pets without a strip: the packed formation keeps every species within
	-- EDGE_MAX; with a strip, the other line assignments may put more pets off it)
	for k = 1, 2 * n - 1 do
		if keep(lineTry(k)) then
			return best
		end
	end
	return best
end

-- `strip` (rev 72): the rest strip toward the local camera, or nil.
function FollowFormation.layout(pets: { Pet }, strip: Strip?): { Slot }
	return layoutCore(pets, strip)
end

-- A cheap formation to stand in while a `layoutJob` runs: the packed shape (one pass, well under a
-- millisecond for five pets), which keeps the gap, arms band, mirror and row rules.
function FollowFormation.provisional(pets: { Pet }, strip: Strip?): { Slot }
	return (packed(pets, orderOf(pets), 1, 0, strip))
end

-- The same layout spread over frames: `stepJob(job, budget)` runs it for about `budget` seconds (it
-- yields at the next check after the budget: each check is one line search or one packed pet, tens of
-- microseconds) and returns true once `job.slots` holds the result, exactly `layout`'s. `work` is the
-- total time spent, `slices` the steps taken and `maxSlice` the longest one (seconds).
export type Job = {
	slots: { Slot }?,
	done: boolean,
	err: string?,
	work: number,
	slices: number,
	maxSlice: number,
	pets: { Pet },
	strip: Strip?,
	co: thread,
}

function FollowFormation.layoutJob(pets: { Pet }, strip: Strip?, previous: { Slot }?): Job
	local list = table.clone(pets)
	return {
		slots = nil,
		done = false,
		err = nil,
		work = 0,
		slices = 0,
		maxSlice = 0,
		pets = list,
		strip = strip,
		co = coroutine.create(function(): { Slot }
			if previous then
				local stable = adjustRest(list, strip, previous)
				if stable then
					return stable
				end
			end
			return layoutCore(list, strip)
		end),
	}
end

function FollowFormation.stepJob(job: Job, budget: number): boolean
	if job.done then
		return true
	end
	local t0 = os.clock()
	sliceEnd = t0 + math.max(budget, 0)
	local ok, result = coroutine.resume(job.co)
	sliceEnd = math.huge
	local spent = os.clock() - t0
	job.work += spent
	job.slices += 1
	job.maxSlice = math.max(job.maxSlice, spent)
	if not ok then
		job.done = true
		job.err = tostring(result)
		job.slots = FollowFormation.provisional(job.pets, job.strip)
		return true
	end
	if coroutine.status(job.co) == "dead" then
		job.done = true
		job.slots = result :: any
		return true
	end
	return false
end

-- Thaw view (R41) -------------------------------------------------------------------------------------

-- The face of the block in Thaw focus (Logic/FocusFrame.face): centre, u to the viewer's right, v up,
-- n out of the face, half sizes and depth.
export type Face = {
	centre: Vector3,
	u: Vector3,
	v: Vector3,
	n: Vector3,
	hw: number,
	hh: number,
	depth: number,
}

export type FocusPet = { w: number, l: number, h: number }

export type FocusSpot = {
	hidden: boolean, -- no free spot: the pet stays hidden until the focus ends
	zone: string?, -- "side" (the character's), "other", "back"
	pos: Vector3?, -- ground point under the pet's centre (Y: the floor height given)
	yaw: number?, -- facing: CFrame.Angles(0, yaw, 0), looking out of the face
	cf: CFrame?, -- the pet's box (centre and facing)
	size: Vector3?, -- the box: w, h, l
}

-- The focus camera spots are chosen for (BeamController.frameAt): its CFrame, vertical field of view
-- (degrees) and aspect (width / height).
export type View = { cam: CFrame, fovY: number, aspect: number }

-- The screen rectangle (min, max; -1..1 across the view) the thaw view keeps clear: the block (its
-- front face padded and its back corners: a pet behind the clear ice shows through it) and the whole
-- character at `root` (FocusFrame.points); the beam runs between them inside it. nil when a point is
-- behind the camera.
function FollowFormation.keepRect(
	face: Face,
	view: View,
	root: Vector3,
	low: number?,
	top: number?
): (Vector2?, Vector2?)
	local pts = FocusFrame.points(face, root, low, top)
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			table.insert(pts, face.centre + face.u * a * face.hw + face.v * b * face.hh - face.n * face.depth)
		end
	end
	return FocusFrame.rect(view.cam, view.fovY, view.aspect, pts)
end

-- Whether the box at `cf` with `size` shows on the screen of `view` inside lo..hi grown by `margin`.
-- A box reaching behind the camera lies off to the side of a thaw view (false).
function FollowFormation.boxInRect(
	view: View,
	cf: CFrame,
	size: Vector3,
	lo: Vector2,
	hi: Vector2,
	margin: number
): boolean
	local h = size / 2
	local pts = {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				table.insert(pts, cf:PointToWorldSpace(Vector3.new(x * h.X, y * h.Y, z * h.Z)))
			end
		end
	end
	local blo, bhi = FocusFrame.rect(view.cam, view.fovY, view.aspect, pts)
	if not blo or not bhi then
		return false
	end
	return blo.X < hi.X + margin and bhi.X > lo.X - margin and blo.Y < hi.Y + margin and bhi.Y > lo.Y - margin
end

local function flat(d: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(d.X, 0, d.Z)
	return if f.Magnitude > 1e-6 then f.Unit else fallback
end

-- How far the box at `cf` with `size` reaches in front of the face plane (studs; negative: wholly
-- behind it by that much).
function FollowFormation.planeReach(face: Face, cf: CFrame, size: Vector3): number
	local n = face.n
	local reach = (cf.Position - face.centre):Dot(n)
	reach += size.X / 2 * math.abs(cf.RightVector:Dot(n))
	reach += size.Y / 2 * math.abs(cf.UpVector:Dot(n))
	reach += size.Z / 2 * math.abs(cf.LookVector:Dot(n))
	return reach
end

-- The yaw that looks along `d` (CFrame.Angles(0, yaw, 0) has LookVector (-sin, 0, -cos)).
local function yawOf(d: Vector3): number
	return math.atan2(-d.X, -d.Z)
end

type Cand = { a: number, b: number, zone: string, dist: number }

-- Spots for `pets` (any order; the result has one entry per pet in the same order). `side`: the
-- character's side of the face (+1 the viewer's right, FocusFrame.side), `root` its thaw spot, `floor`
-- the floor height there. `free(cf, size)`: whether a box there stands on walkable floor clear of
-- props, walls, blocks (an engine box query in the game; a pure stand-in in tests). `view`: the focus
-- camera (spots then stay off its keepRect).
function FollowFormation.focusSpots(
	face: Face,
	side: number,
	root: Vector3,
	floor: number,
	pets: { FocusPet },
	free: ((CFrame, Vector3) -> boolean)?,
	view: View?
): { FocusSpot }
	local fu = flat(face.u, Vector3.new(1, 0, 0))
	local fn = flat(face.n, Vector3.new(0, 0, 1))
	local yaw = yawOf(fn)
	local rot = CFrame.Angles(0, yaw, 0)
	local s = if side < 0 then -1 else 1
	local gap, step = FollowFormation.GAP, FollowFormation.SPOT_STEP
	local hw = face.hw * math.abs(face.u:Dot(fu)) + face.hh * math.abs(face.v:Dot(fu))
	local depth = face.depth
	local origin = Vector3.new(face.centre.X, floor, face.centre.Z)
	local keepLo, keepHi = nil :: Vector2?, nil :: Vector2?
	if view then
		keepLo, keepHi = FollowFormation.keepRect(face, view, root)
	end
	local function world(a: number, b: number): Vector3
		return origin + fu * a + fn * b
	end
	local order = {}
	for i = 1, #pets do
		table.insert(order, i)
	end
	table.sort(order, function(i: number, j: number): boolean
		local ai = finitePositive(pets[i].w) * finitePositive(pets[i].l)
		local aj = finitePositive(pets[j].w) * finitePositive(pets[j].l)
		if ai ~= aj then
			return ai > aj
		end
		return i < j
	end)
	type Box = { a: number, b: number, w: number, l: number }
	local boxes: { Box } = {}
	local queries = 0
	local out: { FocusSpot } = {}
	for _, i in order do
		local p = pets[i]
		local w, l, h = finitePositive(p.w), finitePositive(p.l), finitePositive(p.h)
		local size = Vector3.new(w, h, l)
		-- spots a pet's own size apart at most (a huge pet needs no 1-stud grid), out to the lane's
		-- reach plus the pet's own size, so five huge pets still find room
		local st = math.max(step, math.min(w, l) / 4)
		-- Leave room for a large pet to clear the view without sending it past
		-- the immediate surroundings of the block to get round a wall.
		local out1 = math.min(38, FollowFormation.SPOT_OUT * PetLogic.WORLD_SCALE + w)
		local back = FollowFormation.BACK_OUT + l
		local front = -(FollowFormation.BEHIND + FollowFormation.SLACK + l / 2) -- the nearest centre to the plane
		local function zoneCands(zone: string): { Cand }
			local cands: { Cand } = {}
			local function add(a: number, b: number)
				local at = world(a, b)
				table.insert(
					cands,
					{ a = a, b = b, zone = zone, dist = Vector3.new(at.X - root.X, 0, at.Z - root.Z).Magnitude }
				)
			end
			if zone ~= "back" then
				-- beside the block: out from its side edge, the pet's front still beside the block
				local sgn = if zone == "side" then s else -s
				local k = 0
				while k * st <= out1 + 1e-9 do
					local a = sgn * (hw + gap + FollowFormation.SLACK + w / 2 + k * st)
					local j = 0
					while true do
						local b = front - j * st
						if b + l / 2 < -depth and j > 0 then
							break
						end
						add(a, b)
						j += 1
					end
					k += 1
				end
			else
				local j = 0
				while j * st <= back + 1e-9 do
					local b = math.min(front, -(depth + gap + FollowFormation.SLACK + l / 2)) - j * st
					local a = -(hw + out1)
					while a <= hw + out1 + 1e-9 do
						add(a, b)
						a += st
					end
					j += 1
				end
			end
			table.sort(cands, function(x: Cand, y: Cand): boolean
				if math.abs(x.dist - y.dist) > 1e-9 then
					return x.dist < y.dist
				end
				if x.a ~= y.a then
					return x.a < y.a
				end
				return x.b > y.b
			end)
			return cands
		end
		local found: FocusSpot? = nil
		local spent = false
		for _, zone in { "side", "other", "back" } do
			for _, c in zoneCands(zone) do
				local clear = true
				local keep = gap + FollowFormation.SLACK
				for _, o in boxes do
					if math.abs(c.a - o.a) < (w + o.w) / 2 + keep and math.abs(c.b - o.b) < (l + o.l) / 2 + keep then
						clear = false
						break
					end
				end
				if not clear then
					continue
				end
				local at = world(c.a, c.b)
				local cf = CFrame.new(at + Vector3.new(0, h / 2, 0)) * rot
				if FollowFormation.planeReach(face, cf, size) > -FollowFormation.BEHIND + 1e-6 then
					continue -- a tilted face: this one still reaches the plane
				end
				if
					view
					and keepLo
					and keepHi
					and FollowFormation.boxInRect(view, cf, size, keepLo, keepHi, FollowFormation.VIEW_MARGIN)
				then
					continue -- on screen behind the ice, the beam or the character
				end
				if free then
					if queries >= FollowFormation.MAX_QUERIES then
						spent = true
						break
					end
					queries += 1
					if not free(cf, size) then
						continue
					end
				end
				found = { hidden = false, zone = c.zone, pos = at, yaw = yaw, cf = cf, size = size }
				table.insert(boxes, { a = c.a, b = c.b, w = w, l = l })
				break
			end
			if found or spent then
				break
			end
		end
		out[i] = found or { hidden = true }
	end
	return out
end

-- The way from `from` to `to` (ground points) round the block's footprint, grown by `radius` (a
-- pet's half diagonal plus a gap): straight when that does not cross the block, else through the
-- fewest corners, shortest first. Every point at `to.Y`.
function FollowFormation.route(face: Face, from: Vector3, to: Vector3, radius: number): { Vector3 }
	local fu = flat(face.u, Vector3.new(1, 0, 0))
	local fn = flat(face.n, Vector3.new(0, 0, 1))
	local c = face.centre
	local hw = face.hw * math.abs(face.u:Dot(fu)) + face.hh * math.abs(face.v:Dot(fu))
	local r = math.max(radius, 0)
	local ax, az0, az1 = hw + r, -(face.depth + r), r -- the grown footprint: |a| <= ax, az0 <= b <= az1
	local function local2(p: Vector3): Vector2
		local d = p - c
		return Vector2.new(d:Dot(fu), d:Dot(fn))
	end
	local function world(q: Vector2): Vector3
		local p = c + fu * q.X + fn * q.Y
		return Vector3.new(p.X, to.Y, p.Z)
	end
	-- whether the open segment p -> q passes through the grown footprint's inside
	local function crosses(p: Vector2, q: Vector2): boolean
		local t0, t1 = 0, 1
		local d = q - p
		for _, ax3 in { { p.X, d.X, -ax + 1e-6, ax - 1e-6 }, { p.Y, d.Y, az0 + 1e-6, az1 - 1e-6 } } do
			local s0, ds, lo, hi = ax3[1], ax3[2], ax3[3], ax3[4]
			if math.abs(ds) < 1e-12 then
				if s0 <= lo or s0 >= hi then
					return false
				end
			else
				local u0, u1 = (lo - s0) / ds, (hi - s0) / ds
				if u0 > u1 then
					u0, u1 = u1, u0
				end
				t0, t1 = math.max(t0, u0), math.min(t1, u1)
				if t0 >= t1 then
					return false
				end
			end
		end
		return true
	end
	local a, b = local2(from), local2(to)
	-- a start inside the grown footprint first steps out to its nearest edge
	local pre: { Vector2 } = {}
	if math.abs(a.X) < ax and a.Y > az0 and a.Y < az1 then
		local outs = {
			Vector2.new(ax, a.Y),
			Vector2.new(-ax, a.Y),
			Vector2.new(a.X, az0),
			Vector2.new(a.X, az1),
		}
		table.sort(outs, function(x: Vector2, y: Vector2): boolean
			return (x - a).Magnitude < (y - a).Magnitude
		end)
		a = outs[1]
		table.insert(pre, a)
	end
	local function done(mid: { Vector2 }): { Vector3 }
		local out: { Vector3 } = {}
		for _, q in pre do
			table.insert(out, world(q))
		end
		for _, q in mid do
			table.insert(out, world(q))
		end
		table.insert(out, Vector3.new(to.X, to.Y, to.Z))
		return out
	end
	if not crosses(a, b) then
		return done({})
	end
	-- corners in ring order: front right, back right, back left, front left
	local ring = { Vector2.new(ax, az1), Vector2.new(ax, az0), Vector2.new(-ax, az0), Vector2.new(-ax, az1) }
	local best: { Vector2 }? = nil
	local bestLen = math.huge
	for start = 1, 4 do
		for _, dir in { 1, -1 } do
			local path: { Vector2 } = {}
			local prev = a
			for k = 0, 3 do
				local q = ring[(start - 1 + dir * k) % 4 + 1]
				if crosses(prev, q) then
					break
				end
				table.insert(path, q)
				prev = q
				if not crosses(q, b) then
					local len = 0
					local last = a
					for _, s in path do
						len += (s - last).Magnitude
						last = s
					end
					len += (b - last).Magnitude
					if len < bestLen - 1e-9 then
						best, bestLen = table.clone(path), len
					end
					break
				end
			end
		end
	end
	return done(best or {})
end

-- Points every `step` face units (default 0.25) along each seam (face units, IceLogic.FACE_HALF = 2
-- at the edges), `out` studs in front of the face (default 0.05), in world space.
function FollowFormation.seamPoints(face: Face, seams: { { Vector2 } }, step: number?, out: number?): { Vector3 }
	local st = step or 0.25
	local o = out or 0.05
	local function toWorld(p: Vector2): Vector3
		return face.centre + face.u * (p.X / 2) * face.hw + face.v * (p.Y / 2) * face.hh + face.n * o
	end
	local pts: { Vector3 } = {}
	for _, seam in seams do
		if #seam == 0 then
			continue
		end
		table.insert(pts, toWorld(seam[1]))
		local carry = 0
		for k = 2, #seam do
			local p0, p1 = seam[k - 1], seam[k]
			local len = (p1 - p0).Magnitude
			local t = st - carry
			while t <= len + 1e-9 do
				table.insert(pts, toWorld(p0:Lerp(p1, if len > 0 then t / len else 0)))
				t += st
			end
			carry = len - (t - st)
		end
		table.insert(pts, toWorld(seam[#seam]))
	end
	return pts
end

-- Points along the beam from the heater hand to the face centre (both ends included).
function FollowFormation.beamPoints(face: Face, hand: Vector3, count: number?): { Vector3 }
	local n = math.max(2, count or 6)
	local target = face.centre + face.n * 0.05
	local pts = {}
	for k = 0, n - 1 do
		table.insert(pts, hand:Lerp(target, k / (n - 1)))
	end
	return pts
end

-- Followers (FOL-01): the `Followers` player attribute, "key=descriptor;key=descriptor" in follow
-- order, key a pet's `seed` (so other clients get its offsets without its uid). --------------------

export type Entry = { key: number, desc: string }

function FollowFormation.encode(entries: { Entry }): string
	local parts = {}
	for i, e in entries do
		if i > FollowFormation.MAX then
			break
		end
		table.insert(parts, `{e.key}={e.desc}`)
	end
	return table.concat(parts, ";")
end

function FollowFormation.decode(text: any): { Entry }
	local out: { Entry } = {}
	if type(text) ~= "string" or text == "" then
		return out
	end
	for _, part in string.split(text, ";") do
		local key, desc = string.match(part, "^(%d+)=(.+)$")
		local k = tonumber(key)
		if k and desc and #out < FollowFormation.MAX then
			table.insert(out, { key = k, desc = desc })
		end
	end
	return out
end

-- One pet's box in the ground plane: centre, right and look axes, half sizes.
export type Box2 = { p: Vector3, r: Vector3, f: Vector3, hw: number, hl: number }

-- How far two boxes overlap (with `gap`) along their separating axis with the least overlap, and that
-- axis pointing from a to b; nil when they are at least `gap` apart.
function FollowFormation.overlap(a: Box2, b: Box2, gap: number): (number?, Vector3?)
	local d = b.p - a.p
	local best, axis = math.huge, nil :: Vector3?
	for _, ax in { a.r, a.f, b.r, b.f } do
		local ra = a.hw * math.abs(a.r:Dot(ax)) + a.hl * math.abs(a.f:Dot(ax))
		local rb = b.hw * math.abs(b.r:Dot(ax)) + b.hl * math.abs(b.f:Dot(ax))
		local dist = d:Dot(ax)
		local o = ra + rb + gap - math.abs(dist)
		if o <= 0 then
			return nil, nil
		end
		if o < best then
			best, axis = o, if dist >= 0 then ax else -ax
		end
	end
	return best, axis
end

function FollowFormation.separate(boxes: { Box2 }, rootPos: Vector3, gap: number, obstacle: Box2?)
	local origin = Vector3.new(rootPos.X, 0, rootPos.Z)
	local arms = FollowFormation.ARMS + gap
	for _ = 1, 3 do
		local moved = false
		for i = 1, #boxes do
			for j = i + 1, #boxes do
				local a, b = boxes[i], boxes[j]
				local o, axis = FollowFormation.overlap(a, b, gap)
				if o and axis then
					a.p -= axis * (o / 2)
					b.p += axis * (o / 2)
					moved = true
				end
			end
		end
		for _, b in boxes do
			local rel = origin - b.p
			local cx = math.clamp(rel:Dot(b.r), -b.hw, b.hw)
			local cz = math.clamp(rel:Dot(b.f), -b.hl, b.hl)
			local near = b.p + b.r * cx + b.f * cz
			local away = near - origin
			local d = away.Magnitude
			if d < arms then
				local dir = if d > 1e-3
					then away / d
					else (if (b.p - origin).Magnitude > 1e-4 then (b.p - origin).Unit else Vector3.xAxis)
				b.p += dir * (arms - d)
				moved = true
			end
			-- A fixed prop cannot take half the displacement like another follower.
			if obstacle then
				local depth, axis = FollowFormation.overlap(obstacle, b, math.max(gap, 0.35))
				if depth and axis then
					b.p += axis * (depth + 0.001)
					moved = true
				end
			end
		end
		if not moved then
			break
		end
	end
end

return FollowFormation
