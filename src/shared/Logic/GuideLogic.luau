--!strict
-- Pure guide-trail geometry (GAME_SPEC §9, ZON-01; spec rev 26: the trail follows walkable ground).
-- Controllers/GuideController gets a walkable route (PathfindingService waypoints, or the gates of
-- the walkable chain when no path is found) and draws chevrons on the ground along it. This module
-- holds everything about that route that needs no engine: cleaning, densifying and smoothing it,
-- arc length, where the player is on it and whether they strayed, when to compute a new one, where
-- the chevrons go and how strongly they show, and the checks that keep them on walkable floor.
-- Also the first-minute prompt rules (which block is reached, which chip matches what is shown).
-- No Instances and no services: GuideController, FtueController and tests/Guide.spec call it.
--
-- Distances along the route are horizontal (XZ). A vertical step therefore has no length, so a
-- chevron never stands on a wall face, and the spacing on the ground stays even on gentle slopes.

local GuideLogic = {}

-- Reserve the first walk for the frozen block. A saved first catch restores the
-- pen hint, including on rejoin, independent of which pets are still owned.
function GuideLogic.showPen(stats: any): boolean
	return type(stats) == "table" and type(stats.freed) == "number" and stats.freed > 0
end

-- Route shape
GuideLogic.MIN_GAP = 0.3 -- route points closer than this (horizontal) are merged
GuideLogic.MAX_SEGMENT = 4 -- long segments are split first, so smoothing cuts a corner by <= 1 stud
GuideLogic.SMOOTH = 2 -- corner-cutting passes (Chaikin) over the route
-- Chevrons
GuideLogic.SPACING = 4 -- studs between two chevrons
GuideLogic.WINDOW = 52 -- chevrons are drawn only this far ahead of the player
GuideLogic.MAX_MARKERS = 14 -- WINDOW / SPACING + 1
GuideLogic.NEAR_GAP = 3 -- no chevron closer than this in front of the player ...
GuideLogic.FADE_IN = 6 -- ... then they fade in over this many studs
GuideLogic.FADE_OUT = 14 -- and fade out over the last studs of the window
GuideLogic.END_GAP = 2 -- no chevron on the last studs of the route (the end marker stands there)
GuideLogic.FADE_END = 6 -- they fade out before the end
GuideLogic.FLOW = 2.5 -- studs per second the chevrons drift forward along the route
-- Lead-in (owner playtest 2026-12-04: "the line does not go through the centre of my character but
-- from its left side"): the route is kept while the player walks up to STRAY studs beside it, so
-- the drawn trail starts at the player's feet and blends into the route over JOIN studs.
GuideLogic.JOIN = 10
GuideLogic.JOIN_MAX = 6 -- a player farther than this from the route gets no lead-in (a new route comes)
-- Recomputing
GuideLogic.STRAY = 8 -- a new route when the player is farther than this from the current one
GuideLogic.REFRESH = 3 -- a route not walkable end to end is renewed this often anyway (s)
GuideLogic.BEHIND = 10 -- locate looks back this far along the route from the last progress ...
GuideLogic.AHEAD = 24 -- ... and this far ahead (a route that turns back never steals the progress)
GuideLogic.LEG_REACH = 300 -- one path leg ends at the farthest chain point this close (straight line)
GuideLogic.HEADING = 2 -- a chevron faces along the route over this many studs centred on it
-- Ground probes
GuideLogic.PROBE_STEP = 2 -- studs between two ground probes along the route
GuideLogic.PROBE_LENGTH = 140 -- the route is probed this far from its start (window + a walk of ~5 s)
GuideLogic.MIN_NORMAL_Y = 0.72 -- walkable floor: at most ~44 degrees of slope
-- A hit farther than this from the route's own floor height is a prop top or a ledge (the world's
-- floor layers, ground, walks and pen floors, lie within 0.8 studs of each other).
GuideLogic.GROUND_TOL = 0.9
-- Two probes whose height difference is off by more than this from what their slopes predict stand
-- on two floors (a step, a walk's edge, a pen floor): no chevron between them.
GuideLogic.STEP_TOL = 0.25

export type Route = {
	points: { Vector3 },
	cum: { number }, -- horizontal distance from the start to each point
	total: number,
}

local function flat(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end
GuideLogic.flat = flat

-- Route shape --------------------------------------------------------------------------------------

-- Points closer than MIN_GAP (horizontal) to the previous kept point are dropped; the last point
-- always stays (it replaces a kept point that is too close to it).
function GuideLogic.clean(points: { Vector3 }): { Vector3 }
	local out: { Vector3 } = {}
	local n = #points
	for i, p in points do
		if #out == 0 or flat(out[#out], p) >= GuideLogic.MIN_GAP then
			table.insert(out, p)
		elseif i == n and #out > 1 then
			out[#out] = p
		end
	end
	return out
end

-- Splits every segment longer than `maxSegment` (horizontal) into equal pieces.
function GuideLogic.densify(points: { Vector3 }, maxSegment: number?): { Vector3 }
	local step = maxSegment or GuideLogic.MAX_SEGMENT
	local out: { Vector3 } = {}
	for i, p in points do
		if i > 1 then
			local a = points[i - 1]
			local pieces = math.ceil(flat(a, p) / step)
			for k = 1, pieces - 1 do
				table.insert(out, a:Lerp(p, k / pieces))
			end
		end
		table.insert(out, p)
	end
	return out
end

-- Chaikin corner cutting that keeps both ends: each pass replaces every segment by the points at a
-- quarter and three quarters of it. Densify first: a corner moves by at most a quarter of its
-- shorter neighbouring segment.
function GuideLogic.smooth(points: { Vector3 }, passes: number?): { Vector3 }
	local cur = points
	for _ = 1, passes or GuideLogic.SMOOTH do
		local n = #cur
		if n < 3 then
			break
		end
		local nxt: { Vector3 } = table.create(2 * n)
		table.insert(nxt, cur[1])
		for i = 1, n - 1 do
			local a, b = cur[i], cur[i + 1]
			table.insert(nxt, a:Lerp(b, 0.25))
			table.insert(nxt, a:Lerp(b, 0.75))
		end
		table.insert(nxt, cur[n])
		cur = nxt
	end
	return cur
end

-- Horizontal distance from the start to each point, and the total.
function GuideLogic.lengths(points: { Vector3 }): ({ number }, number)
	local cum: { number } = table.create(#points)
	local d = 0
	for i, p in points do
		if i > 1 then
			d += flat(points[i - 1], p)
		end
		cum[i] = d
	end
	return cum, d
end

-- The drawable route from raw waypoints: cleaned, densified, smoothed, measured.
function GuideLogic.build(raw: { Vector3 }): Route
	local points = GuideLogic.smooth(GuideLogic.densify(GuideLogic.clean(raw)))
	local cum, total = GuideLogic.lengths(points)
	return { points = points, cum = cum, total = total }
end

-- The gate fallback when no path is found: the start, then ZoneLogic.route's gate waypoints and
-- target (they stand `lift` studs up, ZoneLogic.GUIDE_Y) lowered to the floor.
function GuideLogic.fallback(from: Vector3, gates: { Vector3 }, lift: number): { Vector3 }
	local out = { from }
	local down = Vector3.new(0, lift, 0)
	for _, g in gates do
		table.insert(out, g - down)
	end
	return out
end

-- Where one path leg ends: the index of the farthest point of `chain` (ZoneLogic.route: the gates,
-- then the target) within `reach` studs (straight line, horizontal) of `from`, at least 1. A client
-- only sees the parts streamed in around it, and a path to a far target fails as a whole; a leg to a
-- nearby gate does not, and the rest follows the gates until the player gets closer.
function GuideLogic.legEnd(from: Vector3, chain: { Vector3 }, reach: number?): number
	local limit = reach or GuideLogic.LEG_REACH
	local best = 1
	for i, p in chain do
		if flat(from, p) <= limit then
			best = i
		end
	end
	return best
end

-- `goal` moved `back` studs (horizontal) towards `from`, never past it: a goal inside a solid
-- block (the FTUE target is an ice block) has no path, a spot in front of it has.
function GuideLogic.pullBack(goal: Vector3, from: Vector3, back: number): Vector3
	local d = flat(goal, from)
	if back <= 0 or d < 1e-6 then
		return goal
	end
	local t = math.min(back, d) / d
	return Vector3.new(goal.X + (from.X - goal.X) * t, goal.Y, goal.Z + (from.Z - goal.Z) * t)
end

-- Along the route ------------------------------------------------------------------------------------

-- Index i with cum[i] <= s <= cum[i + 1] and the fraction of s between them, searched from `hint`
-- (sorted `cum` of `count` entries). nil when there are fewer than two entries.
function GuideLogic.bracket(cum: { number }, count: number, s: number, hint: number?): (number?, number)
	if count < 2 then
		return nil, 0
	end
	local i = math.clamp(hint or 1, 1, count - 1)
	while i > 1 and cum[i] > s do
		i -= 1
	end
	while i < count - 1 and cum[i + 1] < s do
		i += 1
	end
	local a, b = cum[i], cum[i + 1]
	local f = if b - a > 1e-9 then math.clamp((s - a) / (b - a), 0, 1) else 1
	return i, f
end

-- The point `s` studs (horizontal) along the route, clamped to its ends.
function GuideLogic.pointAt(route: Route, s: number): Vector3
	local pts = route.points
	local i, f = GuideLogic.bracket(route.cum, #pts, s, 1)
	if not i then
		return pts[1]
	end
	return pts[i]:Lerp(pts[i + 1], f)
end

-- The route from `s` studs along it to its end, measured from there: the rest of a route whose
-- probed part ran out is probed again without a new path (same points, so nothing moves).
function GuideLogic.tail(route: Route, s: number): Route
	local pts, cum = route.points, route.cum
	local i, f = GuideLogic.bracket(cum, #pts, s, 1)
	if not i then
		return route
	end
	local start = math.clamp(s, 0, route.total)
	local points, out = { pts[i]:Lerp(pts[i + 1], f) }, { 0 }
	for k = i + 1, #pts do
		if cum[k] - start > 1e-6 then
			table.insert(points, pts[k])
			table.insert(out, cum[k] - start)
		end
	end
	return { points = points, cum = out, total = route.total - start }
end

-- The route's direction at `s`: from the point HEADING / 2 studs before it to the one HEADING / 2
-- after it, so a chevron drifting along a curve turns smoothly; and the segment index of the first,
-- the hint for the next chevron further on.
function GuideLogic.heading(route: Route, s: number, hint: number?): (Vector3, number)
	local pts, cum, n = route.points, route.cum, #route.points
	local half = GuideLogic.HEADING / 2
	local i, f = GuideLogic.bracket(cum, n, s - half, hint)
	if not i then
		return Vector3.zero, 1
	end
	local j, g = GuideLogic.bracket(cum, n, s + half, i)
	local k = j or i
	return pts[k]:Lerp(pts[k + 1], g) - pts[i]:Lerp(pts[i + 1], f), i
end

-- Where `pos` is on the route: (distance along it, horizontal distance from it, segment index).
-- Only segments from BEHIND studs before to AHEAD studs after the last progress (`hint`, a segment
-- index) count, so a route that bends back past the player never makes the progress jump.
function GuideLogic.locate(route: Route, pos: Vector3, hint: number?): (number, number, number)
	local pts, cum = route.points, route.cum
	local n = #pts
	if n == 0 then
		return 0, math.huge, 1
	end
	if n == 1 then
		return 0, flat(pts[1], pos), 1
	end
	local h = math.clamp(hint or 1, 1, n - 1)
	local base = cum[h]
	local i = h
	while i > 1 and cum[i] > base - GuideLogic.BEHIND do
		i -= 1
	end
	local best, bestS, bestI = math.huge, base, h
	while i <= n - 1 and cum[i] <= base + GuideLogic.AHEAD do
		local a, b = pts[i], pts[i + 1]
		local abx, abz = b.X - a.X, b.Z - a.Z
		local len2 = abx * abx + abz * abz
		local t = 0
		if len2 > 1e-9 then
			t = math.clamp(((pos.X - a.X) * abx + (pos.Z - a.Z) * abz) / len2, 0, 1)
		end
		local dx, dz = pos.X - (a.X + abx * t), pos.Z - (a.Z + abz * t)
		local d = math.sqrt(dx * dx + dz * dz)
		if d < best then
			best, bestS, bestI = d, cum[i] + (cum[i + 1] - cum[i]) * t, i
		end
		i += 1
	end
	return bestS, best, bestI
end

function GuideLogic.strayed(distance: number): boolean
	return distance > GuideLogic.STRAY
end

-- Why a new route is needed now, or nil: "strayed" (off the route), "refresh" (`age` seconds since
-- the last one, only for a route that is not a path end to end: `settled` false), "ahead" (the
-- window runs past `solid`, the part of a longer route that is probed and walked by a path). A
-- path to the target is never renewed on a timer: a new one could shift the chevrons sideways.
function GuideLogic.needsRoute(
	age: number,
	distance: number,
	progress: number,
	solid: number,
	total: number,
	settled: boolean
): string?
	if GuideLogic.strayed(distance) then
		return "strayed"
	end
	if not settled and age >= GuideLogic.REFRESH then
		return "refresh"
	end
	if solid < total - 1e-6 and progress + GuideLogic.WINDOW > solid then
		return "ahead"
	end
	return nil
end

-- Chevrons ---------------------------------------------------------------------------------------------

-- The offset of the chevron grid at time `now`: chevrons stand at shift + k * SPACING and drift
-- forward at FLOW studs per second. `base` keeps them in place when a new route is adopted.
function GuideLogic.shift(now: number, base: number): number
	return (now * GuideLogic.FLOW - base) % GuideLogic.SPACING
end

-- The `base` for a new route so the chevrons stay where they were in the world: the player was
-- `oldProgress` along the old route and is `newProgress` along the new one.
function GuideLogic.rebase(base: number, oldProgress: number, newProgress: number): number
	return (base + oldProgress - newProgress) % GuideLogic.SPACING
end

-- Fills `out` with the distances along the route of the chevrons to draw (evenly spaced, from
-- NEAR_GAP in front of the player to the end of the window or END_GAP before the route's end) and
-- returns how many. At most MAX_MARKERS; entries past the count are stale.
function GuideLogic.markers(progress: number, total: number, shift: number, out: { number }): number
	local S = GuideLogic.SPACING
	local first = progress + GuideLogic.NEAR_GAP
	local last = math.min(progress + GuideLogic.WINDOW, total - GuideLogic.END_GAP)
	local s = shift + math.ceil((first - shift) / S) * S
	local n = 0
	while s <= last + 1e-9 and n < GuideLogic.MAX_MARKERS do
		n += 1
		out[n] = s
		s += S
	end
	return n
end

local function smoothstep(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- How strongly the chevron at `s` shows (0..1): it fades in in front of the player, out towards the
-- end of the window and before the end of the route.
function GuideLogic.alpha(s: number, progress: number, total: number): number
	local near = (s - progress - GuideLogic.NEAR_GAP) / GuideLogic.FADE_IN
	local far = (progress + GuideLogic.WINDOW - s) / GuideLogic.FADE_OUT
	local fin = (total - GuideLogic.END_GAP - s) / GuideLogic.FADE_END
	return smoothstep(math.min(near, far, fin))
end

-- How much of the player's sideways offset from the route the chevron at `s` carries: 1 at the
-- player, easing to 0 at JOIN studs ahead (smoothstep); and its rate of change per stud along the
-- route, so a chevron on the blend faces along the blended line.
function GuideLogic.leadIn(s: number, progress: number): (number, number)
	local x = (s - progress) / GuideLogic.JOIN
	if x <= 0 then
		return 1, 0
	elseif x >= 1 then
		return 0, 0
	end
	return 1 - x * x * (3 - 2 * x), -6 * x * (1 - x) / GuideLogic.JOIN
end

-- A route point `base` on ground with unit normal `normal`, moved sideways by the horizontal
-- `shift`: the height follows the ground plane, so a blended chevron still lies on a slope.
function GuideLogic.leadPoint(base: Vector3, normal: Vector3, shift: Vector3): Vector3
	local dy = if normal.Y > 0.1 then -(normal.X * shift.X + normal.Z * shift.Z) / normal.Y else 0
	return base + Vector3.new(shift.X, dy, shift.Z)
end

-- Ground ------------------------------------------------------------------------------------------------

-- Distances along the route of the ground probes: every PROBE_STEP studs from the start up to
-- PROBE_LENGTH (or the end), plus that last point. Fills `out`, returns the count.
function GuideLogic.probes(total: number, out: { number }): number
	local limit = math.min(total, GuideLogic.PROBE_LENGTH)
	local n = 0
	local s = 0
	while s < limit - 1e-6 do
		n += 1
		out[n] = s
		s += GuideLogic.PROBE_STEP
	end
	n += 1
	out[n] = limit
	return n
end

-- The typical height of the probed floor above the route's own points (the median of the offsets
-- of the hits with a walkable normal; 0 without any): waypoints and gate points need not sit
-- exactly on the floor, but they are all off by about the same.
function GuideLogic.floorBias(offsets: { number }): number
	local n = #offsets
	if n == 0 then
		return 0
	end
	local sorted = table.clone(offsets)
	table.sort(sorted)
	if n % 2 == 1 then
		return sorted[(n + 1) // 2]
	end
	return (sorted[n // 2] + sorted[n // 2 + 1]) / 2
end

-- Whether a probe hit is walkable floor on the route: a gentle slope at about the route's height
-- (`routeY` + `bias`). Prop tops, wall faces and steep rock are not.
function GuideLogic.walkable(normalY: number, hitY: number, routeY: number, bias: number): boolean
	return normalY >= GuideLogic.MIN_NORMAL_Y and math.abs(hitY - routeY - bias) <= GuideLogic.GROUND_TOL
end

-- How much a surface with unit normal `n` rises over the horizontal offset (dx, dz).
local function rise(n: Vector3, dx: number, dz: number): number
	return -(n.X * dx + n.Z * dz) / math.max(n.Y, 1e-3)
end

-- Whether a chevron may lie between two walkable probe hits `a` and `b` with unit normals `na` and
-- `nb`: they are on one floor, so the height between them is what their slopes predict (within
-- STEP_TOL). Two flat floors at different heights (a step, a walk's edge, a pen floor) are not.
function GuideLogic.span(a: Vector3, na: Vector3, b: Vector3, nb: Vector3): boolean
	local dx, dz = b.X - a.X, b.Z - a.Z
	local predicted = (rise(na, dx, dz) + rise(nb, dx, dz)) / 2
	return math.abs(b.Y - a.Y - predicted) <= GuideLogic.STEP_TOL
end

-- First-minute prompt (FtueController) ---------------------------------------------------------------

-- The block the player has reached: `id` once within `near` studs (`d`), kept until they walk
-- farther than `near + reguide` away or the target changes; nil otherwise. While a block is reached
-- the hand marks it and no trail leads to it.
function GuideLogic.reached(prev: string?, id: string?, d: number, near: number, reguide: number): string?
	if id == nil then
		return nil
	end
	if d <= near then
		return id
	end
	if prev == id and d <= near + reguide then
		return id
	end
	return nil
end

-- The arrival radius (flat, round the block's centre) of a trail to an ice block: arriving puts the
-- player within `reach` of the block's surface whatever way it faces (the footprint's inscribed
-- circle), so the trail ends only where the block can be tapped (owner 2026-12-04: walk up to it).
function GuideLogic.blockRadius(size: Vector3, reach: number): number
	return reach + math.min(size.X, size.Z) / 2
end

-- Where the first-minute hand points: "block" (the reached block, close enough to tap: `d` within
-- `near`), "seam" (in Thaw focus on that block: its first seam), or nil (not reached, too far to
-- tap, started, or focused on another block).
function GuideLogic.hand(
	reached: boolean,
	d: number,
	near: number,
	focus: "none" | "this" | "other",
	started: boolean
): string?
	if not reached or started or focus == "other" then
		return nil
	end
	if focus == "this" then
		return "seam"
	end
	return if d <= near then "block" else nil
end

-- Which chip the first-minute guidance shows, so it never claims what is not on screen:
-- "trace" (reached, within `near`), "closer" (reached, walked back a little: the hand still marks
-- it), "walk" (the ftue trail shows), "explore" (no trail of any kind and no block known), or nil
-- (another trail the player opened, or a known target with no trail: say nothing).
function GuideLogic.prompt(
	reached: boolean,
	d: number,
	near: number,
	trail: string?,
	ftueKey: string,
	hasTarget: boolean,
	focused: boolean?,
	hasArrows: boolean?
): string?
	if reached then
		if d > near then
			return "closer"
		end
		-- the seams show only in Thaw focus: first the player taps the block itself (owner 2026-12-04:
		-- a hand on a seam start of a face turned away pointed "somewhere to the side")
		return if focused then "trace" else "tap"
	end
	if trail == ftueKey then
		-- The path can stop short of solid ice or still be loading.
		if hasArrows == false then
			return if hasTarget then "closer" else "explore"
		end
		return "walk"
	end
	if trail == nil and not hasTarget then
		return "explore"
	end
	return nil
end

-- Catch chips (spec rev 63, §9 steps 3 and 5, FTU-01) ------------------------------------------------

-- Seconds each catch chip shows once its reveal card has closed.
GuideLogic.PRAISE = { firstPet = 4, secondPet = 6 } :: { [string]: number }
GuideLogic.PRAISE_WAIT = 20 -- s: a chip waiting for its card shows after this at the latest
GuideLogic.HOLD_GRACE = 1 -- s after the first chase ends before the follower hold needs the card

-- A catch chip: which one, when its catch arrived, when it began to show (nil: waiting for the card).
export type Praise = { key: string, at: number, shownAt: number?, pausedAt: number?, paired: boolean? }

-- The chip for a catch seen live, `before` = pets caught before it: the first and second catches
-- get one, later catches none.
function GuideLogic.praiseFor(before: number, now: number, current: Praise?): Praise?
	local key = if before == 0 then "firstPet" elseif before == 1 then "secondPet" else nil
	-- Two grants can queue while tracing. Explain both placements together
	-- instead of telling the player to catch a pet they already own.
	if not key then
		return nil
	end
	local chip: Praise = { key = key, at = now }
	if before == 1 and current and current.key == "firstPet" and not current.shownAt then
		chip.paired = true
		chip.at = current.at -- the second grant never extends the initial follower hold
	end
	return chip
end

-- The first chip can outwait a long chase. A trace, panel or reveal still
-- owns the screen and must not consume the first unseen message.
function GuideLogic.stepPraise(p: Praise?, now: number, blocked: boolean, occupied: boolean?): (Praise?, string?)
	if not p then
		return nil, nil
	end
	-- The menu tour follows the income message. Charge only time the player
	-- can read it, even when they immediately start another chase or thaw.
	if p.key == "secondPet" then
		if blocked or occupied then
			p.pausedAt = p.pausedAt or now
			return p, nil
		end
		if p.pausedAt and p.shownAt then
			p.shownAt += now - p.pausedAt
		end
		p.pausedAt = nil
	end
	if p.shownAt == nil then
		if occupied or (blocked and now - p.at < GuideLogic.PRAISE_WAIT) then
			return p, nil
		end
		p.shownAt = now
	end
	if now - (p.shownAt :: number) >= (GuideLogic.PRAISE[p.key] or 4) then
		return nil, nil
	end
	-- Keep the original deadline and release the follower on schedule. A quick
	-- next thaw needs the whole face clear, even if the card timeout elapsed.
	return p, if occupied then nil elseif p.paired then "bothPets" else p.key
end

-- Catch count (Codex audit 2026-12-04 #2): pets caught as far as the client knows. The throttled
-- StateSync (`stats.freed`) and the live catch (BlockCracked) can arrive in either order, so a catch
-- seen live carries the server's ordinal (BlockCracked reveal `n`: `stats.freed` after this grant)
-- and only the two catches that can display a guide need remembered ids.
export type CatchCount = { caught: number, lastFreed: number?, seen: { [string]: boolean } }

function GuideLogic.newCount(): CatchCount
	return { caught = 0, lastFreed = nil, seen = {} }
end

-- Folds in the synced `freed` and returns the count. A lower `freed` than last time is a reset
-- profile (Studio QA freshJoin): the count starts over.
function GuideLogic.syncCount(c: CatchCount, freed: number): number
	if c.lastFreed ~= nil and freed < c.lastFreed then
		c.caught = freed
		table.clear(c.seen)
	end
	c.lastFreed = freed
	c.caught = math.max(c.caught, freed)
	return c.caught
end

-- A catch seen live: `petId` the granted record's id, `ordinal` the server's count after it (nil
-- from an older server: the local count + 1). Returns the pets caught before this one (praiseFor's
-- `before`), or nil for an already announced catch.
function GuideLogic.countCatch(c: CatchCount, freed: number, petId: string?, ordinal: number?): number?
	-- Clear old ids before testing the first live catch after a profile reset.
	local known = GuideLogic.syncCount(c, freed)
	if petId ~= nil then
		if c.seen[petId] then
			return nil
		end
		if (ordinal or (known + 1)) <= 2 then
			c.seen[petId] = true
		end
	end
	if ordinal ~= nil then
		c.caught = math.max(known, ordinal)
		return ordinal - 1
	end
	c.caught = known + 1
	return known
end

-- Whether the first pet's follower is held back (FollowerController.holdOwn): through the first
-- chase (`caught` 0, `sinceChase` seconds since a chase last ran, within HOLD_GRACE) and while the
-- first catch's chip waits for its card. It then appears beside the player as the card closes.
-- `fresh` (Codex audit B5): nothing caught and nothing following yet, as the synced state says. An
-- instant-release catch (Core Ice, QA blocks) has no chase, and its Followers attribute arrives with
-- the grant, before BlockCracked starts the card's wait, so the hold must already be on then.
function GuideLogic.holdFollower(caught: number, sinceChase: number, p: Praise?, fresh: boolean?, now: number?): boolean
	local firstChase = caught == 0 and sinceChase < GuideLogic.HOLD_GRACE
	local firstCard = p ~= nil
		and (p.key == "firstPet" or p.paired == true)
		and p.shownAt == nil
		and (not now or now - p.at < GuideLogic.PRAISE_WAIT)
	local beforeFirst = caught == 0 and fresh == true
	return firstChase or firstCard or beforeFirst
end

-- The widest the chip may be (HUD logical px): the centred column between the rail and the player
-- list, kept symmetric about the centre; on a frame where that is under `minWidth` (portrait
-- phones) the frame minus its margins. A longer text wraps onto a second line.
function GuideLogic.chipWidth(
	w: number,
	centreMinLeft: number,
	centreMaxRight: number,
	margin: number,
	minWidth: number?
): number
	local symmetric = math.min(2 * (w / 2 - centreMinLeft), 2 * (centreMaxRight - w / 2))
	if symmetric >= (minWidth or 240) then
		return symmetric
	end
	return math.max(0, w - 2 * margin)
end

-- The chevron's forward direction: the route tangent laid onto the ground plane with normal
-- `normal` (unit), or nil when the tangent is (almost) along the normal.
function GuideLogic.forward(tangent: Vector3, normal: Vector3): Vector3?
	local along = tangent - normal * tangent:Dot(normal)
	if along.Magnitude < 1e-4 then
		return nil
	end
	return along.Unit
end

-- Only count visible time. A stalled frame must not skip an entire hint.
function GuideLogic.advanceTour(state: { index: number, elapsed: number }, dt: number, total: number)
	if state.index > total then
		return
	end
	state.elapsed += math.clamp(dt, 0, 0.25)
	if state.elapsed >= 4 then
		state.index += 1
		state.elapsed = 0
	end
end

return GuideLogic
