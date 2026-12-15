--!strict
-- Seam placement on one face (spec rev 115; owner 2026-12-05 on Studio,
-- design/owner-input/2026-12-05-studio-look.md: "if the crack lines turn, they must never cross or run
-- onto other lines", and "prefer longer cracks over shorter ones in greater number"). One layer's seams
-- are grown step by step so that, in the layout metric (`Rules`: x x kx, y x ky, at most every real
-- face's scale of the zone, so each rule holds on every face of it):
-- * no seam crosses another of its layer or comes within `gap` of it;
-- * no seam crosses itself, and its far parts keep `gap` from each other (nearer parts a share of it,
--   SeamGeom.selfNeed: a bend cannot be farther from itself than the arc between);
-- * no corner turns more than the rules allow (clean bends: no hairpins that fold onto themselves);
-- * every point stays SEAM_MARGIN inside the face.
-- Each step is the zone style's own move (zigzag, arc, jagged, bolt; a ring is placed whole). A move that
-- would break a rule turns by the smallest angle that keeps them all (towards the face centre first),
-- or a half step; a seam that cannot go on ends there. Each seam is tried from TRIES starts and the
-- first that reaches its length (else the longest) is kept. Plain numbers with + - * / and sqrt only
-- (no trig, no engine vector maths), so the server and every client grow bit-identical seams.

local SeamGeom = require(script.Parent.SeamGeom)
local Trace = require(script.Parent.Parent.Config.Trace)

local SeamLayout = {}

-- ZON-02 (R27): a ring is an open loop of RING_SWEEP degrees whose ends are at least RING_GAP units
-- apart (face units); a seam too short for that, or one whose loop breaks a rule, is grown as an arc.
SeamLayout.RING_SWEEP = { 240, 300 }
SeamLayout.RING_GAP = 1.3
SeamLayout.RING_STEP = 0.3 -- chord length of the ring's polygon (face units, at least 12 chords)
SeamLayout.TRIES = 12 -- starts tried per seam
-- A layer is placed again (at most LAYER_TRIES times) while a seam fell short of `SeamLayout.need`.
SeamLayout.LAYER_TRIES = 16

-- What a seam planned `length` long must reach for its layer to be kept at once: SEAM_FILL of it, and
-- MIN_SEAM (or all of it when shorter), so no seam is under the shortest a phone shows well.
function SeamLayout.need(length: number): number
	return math.max(Trace.SEAM_FILL * length, math.min(length, Trace.MIN_SEAM)) - 1e-5
end

-- Every rule is kept by this much more than SeamGeom.audit asks (the points are stored as Vector2).
local MARGIN = 1e-4

-- Turns tried when a move breaks a rule, as half-angle tangents (`rotate`): 15, 30, 45, 60, 80, 100,
-- 130 and 160 degrees.
local FAN = { 0.13165, 0.26795, 0.41421, 0.57735, 0.83910, 1.19175, 2.14451, 5.67128 }

-- The largest half-angle tangent a zigzag, bolt or jagged swing takes either side of its heading: two
-- swings in turn change the direction by at most 2 x 49 degrees, inside a 100 degree turn limit.
local SWING_MAX = 0.455

export type Rules = SeamGeom.Rules
export type Placed = { points: { Vector2 }, style: string }

-- Spec rev 161: boxes held by closed shapes (Logic/SeamShapes; the layout metric): lines keep `gap`
-- from them and never start inside one.
export type Box = { x0: number, y0: number, x1: number, y1: number }

-- A seam in the metric: its points, arc length per point and bounding box.
type Line = { xs: { number }, ys: { number }, cum: { number }, x0: number, y0: number, x1: number, y1: number }

-- Rotates (x, y) by the angle whose half-angle tangent is t (t = 1 is 90 degrees, counter-clockwise).
function SeamLayout.rotate(x: number, y: number, t: number): (number, number)
	local k = 1 / (1 + t * t)
	local c, s = (1 - t * t) * k, 2 * t * k
	return x * c - y * s, x * s + y * c
end
local rotate = SeamLayout.rotate

local function unit(x: number, y: number): (number, number)
	local m = math.sqrt(x * x + y * y)
	if m < 1e-9 then
		return 1, 0
	end
	return x / m, y / m
end

-- tan(x) for |x| <= 0.25 from its series, in + and * only (no trig: bit-identical on every client).
local function tanSmall(x: number): number
	local x2 = x * x
	return x * (1 + x2 * (1 / 3 + x2 * (2 / 15 + x2 * (17 / 315 + x2 * (62 / 2835)))))
end

local DEG = 3.141592653589793 / 180

-- The ring polygon of `length` from (x0, y0), tangent to (hx, hy) at its start, turning `sign` by
-- `sweep` radians in n equal chords. Returns its points, cumulative lengths and the distance between
-- its ends.
local function ringPoints(
	x0: number,
	y0: number,
	hx: number,
	hy: number,
	length: number,
	sweep: number,
	sign: number,
	n: number
): ({ number }, { number }, { number }, number)
	local c = length / n
	local turn = tanSmall(sweep / n / 2) * sign -- one chord's turn (rotate takes the half-angle tangent)
	local dx, dy = unit(hx, hy)
	dx, dy = rotate(dx, dy, tanSmall(sweep / n / 4) * sign) -- the first chord: half a turn off the tangent
	local xs, ys, cum = { x0 }, { y0 }, { 0 }
	local px, py, total = x0, y0, 0
	for k = 1, n do
		local nx, ny = px + dx * c, py + dy * c
		local ax, ay = nx - px, ny - py
		total += math.sqrt(ax * ax + ay * ay)
		px, py = nx, ny
		xs[k + 1], ys[k + 1], cum[k + 1] = px, py, total
		dx, dy = rotate(dx, dy, turn)
	end
	local ex, ey = px - x0, py - y0
	return xs, ys, cum, math.sqrt(ex * ex + ey * ey)
end

-- ZON-02 (R27): a ring crack of `length` (face units) from (x0, y0) heading (hx, hy): an open loop of
-- RING_SWEEP degrees (drawn uniformly) whose ends are at least RING_GAP apart; the widest sweep that
-- keeps them apart when the drawn one does not. Moved as a whole to lie within `half` of the centre.
-- nil, nil when no sweep in the range keeps the ends apart or the loop does not fit. Always takes the
-- same two draws from `rng`. Returns face-unit points (xs, ys).
function SeamLayout.ring(
	rng: Random,
	x0: number,
	y0: number,
	hx: number,
	hy: number,
	length: number,
	half: number
): ({ number }?, { number }?)
	local lo, hi = SeamLayout.RING_SWEEP[1] * DEG, SeamLayout.RING_SWEEP[2] * DEG
	local sweep = lo + rng:NextNumber() * (hi - lo)
	local sign = if rng:NextNumber() < 0.5 then 1 else -1
	local n = math.max(12, math.ceil(length / SeamLayout.RING_STEP - 1e-9))
	local xs, ys, _, gap = ringPoints(x0, y0, hx, hy, length, sweep, sign, n)
	if gap < SeamLayout.RING_GAP then
		-- a wider loop leaves a narrower gap: the narrowest sweep is the last try
		xs, ys, _, gap = ringPoints(x0, y0, hx, hy, length, lo, sign, n)
		if gap < SeamLayout.RING_GAP then
			return nil, nil
		end
	end
	local x0b, y0b, x1b, y1b = math.huge, math.huge, -math.huge, -math.huge
	for k = 1, #xs do
		x0b, y0b = math.min(x0b, xs[k]), math.min(y0b, ys[k])
		x1b, y1b = math.max(x1b, xs[k]), math.max(y1b, ys[k])
	end
	if x1b - x0b > 2 * half or y1b - y0b > 2 * half then
		return nil, nil
	end
	local sx = if x0b < -half then -half - x0b elseif x1b > half then half - x1b else 0
	local sy = if y0b < -half then -half - y0b elseif y1b > half then half - y1b else 0
	for k = 1, #xs do
		xs[k] = math.clamp(xs[k] + sx, -half, half)
		ys[k] = math.clamp(ys[k] + sy, -half, half)
	end
	return xs, ys
end

local function newLine(x: number, y: number): Line
	return { xs = { x }, ys = { y }, cum = { 0 }, x0 = x, y0 = y, x1 = x, y1 = y }
end

local function push(l: Line, x: number, y: number)
	local n = #l.xs
	local dx, dy = x - l.xs[n], y - l.ys[n]
	l.xs[n + 1], l.ys[n + 1] = x, y
	l.cum[n + 1] = l.cum[n] + math.sqrt(dx * dx + dy * dy)
	l.x0, l.y0 = math.min(l.x0, x), math.min(l.y0, y)
	l.x1, l.y1 = math.max(l.x1, x), math.max(l.y1, y)
end

-- Whether the segment a-b keeps `gap` from every placed seam.
local function clearOf(lines: { Line }, ax: number, ay: number, bx: number, by: number, gap: number): boolean
	local g = gap + MARGIN
	local lx, hx, ly, hy = math.min(ax, bx) - g, math.max(ax, bx) + g, math.min(ay, by) - g, math.max(ay, by) + g
	for _, l in lines do
		if l.x1 < lx or l.x0 > hx or l.y1 < ly or l.y0 > hy then
			continue
		end
		local xs, ys = l.xs, l.ys
		for s = 1, #xs - 1 do
			local cx, cy, dx, dy = xs[s], ys[s], xs[s + 1], ys[s + 1]
			if math.max(cx, dx) < lx or math.min(cx, dx) > hx or math.max(cy, dy) < ly or math.min(cy, dy) > hy then
				continue
			end
			if SeamGeom.segSeg(ax, ay, bx, by, cx, cy, dx, dy) < g then
				return false
			end
		end
	end
	return true
end

-- Whether the next segment of `own` (its last point to b) keeps the rules with `own` itself: the turn
-- at its last point, and the gap (SeamGeom.selfNeed by the arc between) from every earlier segment but
-- the one it joins.
local function selfClear(own: Line, bx: number, by: number, rules: Rules): boolean
	local xs, ys, cum = own.xs, own.ys, own.cum
	local r = #xs
	local ax, ay = xs[r], ys[r]
	if r >= 2 then
		local ux, uy = ax - xs[r - 1], ay - ys[r - 1]
		local vx, vy = bx - ax, by - ay
		local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
		if lu > 1e-9 and lv > 1e-9 and (ux * vx + uy * vy) / (lu * lv) < rules.turnCos + MARGIN then
			return false
		end
	end
	local g = rules.gap + MARGIN
	local lx, hx, ly, hy = math.min(ax, bx) - g, math.max(ax, bx) + g, math.min(ay, by) - g, math.max(ay, by) + g
	for s = 1, r - 2 do
		local cx, cy, dx, dy = xs[s], ys[s], xs[s + 1], ys[s + 1]
		if math.max(cx, dx) < lx or math.min(cx, dx) > hx or math.max(cy, dy) < ly or math.min(cy, dy) > hy then
			continue
		end
		local need = SeamGeom.selfNeed(cum[r] - cum[s + 1], rules.gap, rules.selfArc, rules.nearShare) + MARGIN
		if SeamGeom.segSeg(cx, cy, dx, dy, ax, ay, bx, by) < need then
			return false
		end
	end
	return true
end

-- One crack grown from (x0, y0) (metric) along (hx, hy) for `length` face units in a style. Zigzag
-- swings left and right of its heading, arc bends steadily, jagged turns at random, bolt makes long
-- strokes with kinks. Returns the line (metric) and the face-unit length it reached.
local function grow(
	rng: Random,
	rules: Rules,
	lines: { Line },
	x0: number,
	y0: number,
	hx: number,
	hy: number,
	length: number,
	style: string,
	bend: number
): (Line, number)
	local kx, ky = rules.kx, rules.ky
	local bx0, by0 = rules.half * kx, rules.half * ky
	local own = newLine(x0, y0)
	local mx, my = unit(hx, hy)
	local sign = if rng:NextNumber() < 0.5 then 1 else -1
	-- rev 69: later zones bend their seams more (Biomes rules.trace.bend); rev 115: two swings in turn
	-- stay inside the turn limit
	local swing = math.min(SWING_MAX / 1.2, (0.32 + rng:NextNumber() * 0.26) * bend) -- zigzag: 35-49 degrees
	local turn = (0.07 + rng:NextNumber() * 0.08) * sign * bend -- arc: 8-18 degrees per step
	local done = 0
	local guard = 0
	while length - done > 1e-6 and guard < 400 do
		guard += 1
		local step, t = 0.3, 0
		if style == "zigzag" then
			step = 0.3 + rng:NextNumber() * 0.22
			t = sign * swing * (0.8 + rng:NextNumber() * 0.4)
			sign = -sign
			mx, my = rotate(mx, my, (rng:NextNumber() - 0.5) * 0.12)
		elseif style == "arc" then
			step = 0.24 + rng:NextNumber() * 0.12
			mx, my = rotate(mx, my, turn + (rng:NextNumber() - 0.5) * 0.06)
		elseif style == "bolt" then
			step = 0.45 + rng:NextNumber() * 0.35
			t = (if rng:NextNumber() < 0.75 then sign else -sign)
				* math.min(SWING_MAX, (0.34 + rng:NextNumber() * 0.12) * bend)
			sign = -sign
		else -- jagged
			step = 0.2 + rng:NextNumber() * 0.32
			t = math.clamp((rng:NextNumber() - 0.5) * 0.9 * bend, -SWING_MAX, SWING_MAX)
			mx, my = rotate(mx, my, (rng:NextNumber() - 0.5) * 0.2)
		end
		local dx, dy = rotate(mx, my, t)
		local n = #own.xs
		local px, py = own.xs[n], own.ys[n]
		-- the side to turn to first: towards the face centre
		local pref = if dy * px - dx * py >= 0 then 1 else -1
		local found = false
		for half = 0, 1 do
			local scale = if half == 0 then 1 else 0.5
			for c = 0, 2 * #FAN do
				local turnT = 0
				if c > 0 then
					turnT = FAN[(c + 1) // 2] * (if c % 2 == 1 then pref else -pref)
				end
				local ex, ey = if c > 0 then rotate(dx, dy, turnT) else dx, dy
				-- the face-unit length of one metric unit this way; the last step ends at `length`
				local rate = math.sqrt((ex / kx) * (ex / kx) + (ey / ky) * (ey / ky))
				local s = math.min(step * scale, (length - done) / rate)
				local qx, qy = px + ex * s, py + ey * s
				if
					math.abs(qx) <= bx0
					and math.abs(qy) <= by0
					and selfClear(own, qx, qy, rules)
					and clearOf(lines, px, py, qx, qy, rules.gap)
				then
					if c > 0 then
						mx, my = rotate(mx, my, turnT) -- the style goes on from the new heading
					end
					push(own, qx, qy)
					done += s * rate
					found = true
					break
				end
			end
			if found then
				break
			end
		end
		if not found then
			break
		end
	end
	return own, done
end

-- Whether (x, y) (metric) lies in one of the shapes' boxes (spec rev 161).
local function insideBox(fixed: { Box }?, x: number, y: number): boolean
	if fixed then
		for _, b in fixed do
			if x >= b.x0 - MARGIN and x <= b.x1 + MARGIN and y >= b.y0 - MARGIN and y <= b.y1 + MARGIN then
				return true
			end
		end
	end
	return false
end

-- A box's outline as a placed line (the gap checks then keep lines `gap` from it).
local function boxLine(b: Box): Line
	local l = newLine(b.x0, b.y0)
	push(l, b.x1, b.y0)
	push(l, b.x1, b.y1)
	push(l, b.x0, b.y1)
	push(l, b.x0, b.y0)
	return l
end

-- A whole line (a ring) against the rules: inside, clear of the placed seams, of itself and its turns.
local function lineOk(l: Line, lines: { Line }, rules: Rules): boolean
	local test = newLine(l.xs[1], l.ys[1])
	for k = 2, #l.xs do
		local qx, qy = l.xs[k], l.ys[k]
		local px, py = l.xs[k - 1], l.ys[k - 1]
		if not selfClear(test, qx, qy, rules) or not clearOf(lines, px, py, qx, qy, rules.gap) then
			return false
		end
		push(test, qx, qy)
	end
	return true
end

-- One placement of a layer's seams: a seam runs in from a face edge, starts beside an earlier seam of
-- the layer (`gap` off it, running away from it) or inside the face. A seam that could not reach its
-- length is shorter. Returns the seams and the smallest share of its length a seam reached. `fixed`
-- (spec rev 161): shapes' boxes already on the face (lines keep `gap` from them, never start inside).
local function attempt(
	rng: Random,
	lengths: { number },
	styles: { string },
	bend: number,
	rules: Rules,
	fixed: { Box }?
): ({ Placed }, number)
	local kx, ky, h = rules.kx, rules.ky, rules.half
	local lines: { Line } = {}
	local nFixed = 0
	if fixed then
		for _, b in fixed do
			table.insert(lines, boxLine(b))
		end
		nFixed = #fixed
	end
	local out: { Placed } = {}
	local worst = math.huge -- the smallest share of its `need` a seam reached (>= 1: every seam did)
	-- the longest seams first (they need the most room; shorter ones fit between), each in its place in
	-- the layer's order
	local order = table.create(#lengths)
	for i = 1, #lengths do
		order[i] = i
	end
	table.sort(order, function(a: number, b: number): boolean
		if lengths[a] ~= lengths[b] then
			return lengths[a] > lengths[b]
		end
		return a < b
	end)
	for placedN, i in order do
		local length = lengths[i]
		local style = styles[rng:NextInteger(1, #styles)]
		local best: Line? = nil
		local bestLen, bestStyle = -1, style
		for _ = 1, SeamLayout.TRIES do
			local kind = rng:NextNumber()
			local x0, y0, hx, hy = 0, 0, 1, 0 -- face units
			local metricStart: Line? = nil
			-- (a box is never a parent: the draw is over the placed seams only)
			local parent = if placedN > 1 and kind < 0.3 then lines[rng:NextInteger(nFixed + 1, #lines)] else nil
			if parent and #parent.xs >= 2 then
				-- beside an earlier seam: `gap` (and a little) off one of its points, running away from it
				local p = parent
				local at = p.cum[#p.cum] * (0.25 + rng:NextNumber() * 0.5)
				local k = 2
				while k < #p.xs and p.cum[k] < at do
					k += 1
				end
				local len = p.cum[k] - p.cum[k - 1]
				local f = if len > 0 then math.clamp((at - p.cum[k - 1]) / len, 0, 1) else 0
				local tx, ty = unit(p.xs[k] - p.xs[k - 1], p.ys[k] - p.ys[k - 1])
				local side = if rng:NextNumber() < 0.5 then 1 else -1
				local ox, oy = -ty * side, tx * side
				local d = rules.gap * 1.2
				local sx = p.xs[k - 1] + (p.xs[k] - p.xs[k - 1]) * f + ox * d
				local sy = p.ys[k - 1] + (p.ys[k] - p.ys[k - 1]) * f + oy * d
				local ux, uy = rotate(ox, oy, (rng:NextNumber() - 0.5) * 0.7)
				metricStart = newLine(math.clamp(sx, -h * kx, h * kx), math.clamp(sy, -h * ky, h * ky))
				hx, hy = ux, uy
			elseif placedN == 1 or kind < 0.85 then
				-- a crack running in from one of the four edges
				local along = (rng:NextNumber() * 2 - 1) * h * 0.85
				local edge = rng:NextInteger(1, 4)
				local nx, ny = 0, 0
				if edge == 1 then
					x0, y0, nx = -h, along, 1
				elseif edge == 2 then
					x0, y0, nx = h, along, -1
				elseif edge == 3 then
					x0, y0, ny = along, -h, 1
				else
					x0, y0, ny = along, h, -1
				end
				hx, hy = rotate(nx, ny, (rng:NextNumber() - 0.5) * 1.1)
			else
				-- a crack that starts inside the ice, any direction
				x0 = (rng:NextNumber() * 2 - 1) * h * 0.8
				y0 = (rng:NextNumber() * 2 - 1) * h * 0.8
				hx, hy = rotate(if rng:NextNumber() < 0.5 then 1 else -1, 0, rng:NextNumber() * 2 - 1)
			end
			local sx, sy, mhx, mhy
			if metricStart then
				sx, sy, mhx, mhy = metricStart.xs[1], metricStart.ys[1], hx, hy
			else
				sx, sy, mhx, mhy = x0 * kx, y0 * ky, hx * kx, hy * ky
			end
			local line: Line? = nil
			local got, drawn = 0, style
			if insideBox(fixed, sx, sy) then
				continue -- rev 161: never inside a shape (its box)
			end
			if style == "ring" then
				-- ZON-02: a ring when the seam is long enough to loop with its ends apart and the loop keeps
				-- every rule, else an arc (R27)
				local fx, fy = sx / kx, sy / ky
				local rx, ry = SeamLayout.ring(rng, fx, fy, mhx / kx, mhy / ky, length, h)
				if rx and ry then
					local l = newLine(rx[1] * kx, ry[1] * ky)
					for k = 2, #rx do
						push(l, rx[k] * kx, ry[k] * ky)
					end
					if lineOk(l, lines, rules) then
						line, got = l, length
					end
				end
				if not line then
					drawn = "arc"
				end
			end
			if not line then
				line, got = grow(rng, rules, lines, sx, sy, mhx, mhy, length, drawn, bend)
			end
			if got > bestLen + 1e-9 then
				best, bestLen, bestStyle = line, got, drawn
			end
			if got >= length - 1e-6 then
				break
			end
		end
		if bestLen <= 0 then
			-- no start moved (a crowded face or a degenerate stream): scan starts over the face, the first
			-- that grows at all is kept (never a seam without length)
			for gy = -3, 3 do
				for gx = -3, 3 do
					for _, hd in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
						if bestLen <= 0 and not insideBox(fixed, gx / 3 * h * 0.9 * kx, gy / 3 * h * 0.9 * ky) then
							local line, got = grow(
								rng,
								rules,
								lines,
								gx / 3 * h * 0.9 * kx,
								gy / 3 * h * 0.9 * ky,
								hd[1],
								hd[2],
								length,
								"arc",
								bend
							)
							if got > 0 then
								best, bestLen, bestStyle = line, got, "arc"
							end
						end
					end
				end
			end
		end
		local l = best :: Line
		worst = math.min(worst, bestLen / SeamLayout.need(length))
		table.insert(lines, l)
		local points = table.create(#l.xs)
		for k = 1, #l.xs do
			points[k] = Vector2.new(math.clamp(l.xs[k] / kx, -h, h), math.clamp(l.ys[k] / ky, -h, h))
		end
		out[i] = { points = points, style = bestStyle }
	end
	return out, worst
end

-- Places one layer's seams (`lengths`, face units, in order) on a face (see the top). The layer is
-- placed again (LAYER_TRIES at most) while a seam fell short of `need`, and the attempt whose worst
-- seam came closest is kept. Returns each seam's points (face units) and the style it
-- was drawn in ("arc" for a ring that could not loop), and the smallest share of its `need` a seam
-- reached (>= 1: every seam did). `fixed` (spec rev 161): closed shapes' boxes on the face already.
function SeamLayout.place(
	rng: Random,
	lengths: { number },
	styles: { string },
	bend: number,
	rules: Rules,
	fixed: { Box }?
): ({ Placed }, number)
	local best: { Placed } = {}
	local bestWorst = -1
	for _ = 1, SeamLayout.LAYER_TRIES do
		local out, worst = attempt(rng, lengths, styles, bend, rules, fixed)
		if worst > bestWorst then
			best, bestWorst = out, worst
		end
		if worst >= 1 then
			break
		end
	end
	return best, bestWorst
end

return SeamLayout
