--!strict
-- Seam geometry (spec rev 115, owner 2026-12-05 on Studio: "if the crack lines turn, they must never
-- cross or run onto other lines"; design/owner-input/2026-12-05-studio-look.md). Pure helpers shared by
-- the layout generator (Logic/IceLogic), the straightening assist (Logic/ThawAssist), the drawn line
-- (Controllers/BeamController) and the tests (tests/SeamLayout.spec):
-- * distances between points and segments, and whether two segments cross;
-- * `audit`: the layout rules of one face (no crossing, the gap between seams, the gap between far
--   parts of one seam, the sharpest turn) measured in a metric (x scaled by kx, y by ky); `outlineOk`:
--   the same own-seam rules for one closed shape outline, fast (rev 161f);
-- * `pieces`: a line cut into straight pieces at its melt samples' bounds and at its corners, with a
--   round joint at every corner and both ends, so the drawn line is one continuous outline.
-- Plain numbers with + - * / and sqrt only, so the server and every client get the same answers.

local SeamGeom = {}

-- Distance from (px, py) to the segment (ax, ay)-(bx, by).
function SeamGeom.pointSeg(px: number, py: number, ax: number, ay: number, bx: number, by: number): number
	local dx, dy = bx - ax, by - ay
	local l2 = dx * dx + dy * dy
	local t = if l2 > 0 then ((px - ax) * dx + (py - ay) * dy) / l2 else 0
	if t < 0 then
		t = 0
	elseif t > 1 then
		t = 1
	end
	local qx, qy = ax + dx * t - px, ay + dy * t - py
	return math.sqrt(qx * qx + qy * qy)
end

-- Whether the segments a-b and c-d cross at a point inside both (touching ends do not count here:
-- their distance is 0 in `segSeg`).
function SeamGeom.crosses(
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	dx: number,
	dy: number
): boolean
	local ux, uy = bx - ax, by - ay
	local vx, vy = dx - cx, dy - cy
	local o1 = ux * (cy - ay) - uy * (cx - ax)
	local o2 = ux * (dy - ay) - uy * (dx - ax)
	local o3 = vx * (ay - cy) - vy * (ax - cx)
	local o4 = vx * (by - cy) - vy * (bx - cx)
	return o1 * o2 < 0 and o3 * o4 < 0
end

-- Distance between the segments a-b and c-d (0 when they cross).
function SeamGeom.segSeg(
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	dx: number,
	dy: number
): number
	if SeamGeom.crosses(ax, ay, bx, by, cx, cy, dx, dy) then
		return 0
	end
	return math.min(
		SeamGeom.pointSeg(ax, ay, cx, cy, dx, dy),
		SeamGeom.pointSeg(bx, by, cx, cy, dx, dy),
		SeamGeom.pointSeg(cx, cy, ax, ay, bx, by),
		SeamGeom.pointSeg(dx, dy, ax, ay, bx, by)
	)
end

-- The gap two parts of one seam must keep (`gap` x at least `nearShare`), by the arc length `g` between
-- them (along the seam, in the metric): the full `gap` from `selfArc` on, less for nearer parts (a line
-- that turns cannot be farther from itself than the arc between). Adjacent pieces (g = 0) meet at a
-- corner and are not compared; `audit` checks their turn instead.
function SeamGeom.selfNeed(g: number, gap: number, selfArc: number, nearShare: number): number
	local share = if selfArc > 0 then g / selfArc else 1
	if share > 1 then
		share = 1
	end
	if share < nearShare then
		share = nearShare
	end
	return gap * share
end

-- Spec rev 161 (crack shapes, Logic/SeamShapes): a closed seam's last point is its first (the same
-- point), so the player traces around it. At least 4 points (3 pieces) make a closed path.
function SeamGeom.closed(pts: { Vector2 }): boolean
	local n = #pts
	return n >= 4 and pts[1] == pts[n]
end

-- The same for plain coordinate lists (TraceLogic lines, the metric copies here).
function SeamGeom.closedXY(xs: { number }, ys: { number }): boolean
	local n = #xs
	return n >= 4 and xs[1] == xs[n] and ys[1] == ys[n]
end

-- The arc between pieces s and r (r > s) of a polyline, along the line (`cum`: arc length per point);
-- on a closed one the shorter way round. 0: they meet (adjacent, or across a closed line's join).
function SeamGeom.arcBetween(cum: { number }, s: number, r: number, closed: boolean): number
	local g = cum[r] - cum[s + 1]
	if closed then
		local back = cum[#cum] - cum[r + 1] + cum[s]
		if back < g then
			g = back
		end
	end
	return if g > 0 then g else 0
end

export type Rules = {
	kx: number, -- the layout metric: x (face units) x kx, y x ky (at most every real face's scale)
	ky: number,
	gap: number, -- metric distance every seam keeps from every other seam of its face
	selfArc: number, -- metric arc length from which two parts of one seam keep the full gap
	nearShare: number, -- nearer parts (not adjacent) keep at least this share of it
	turnCos: number, -- the cosine of the sharpest turn allowed at a corner
	half: number, -- every point within [-half, half] on both axes (face units)
	-- spec rev 161: a closed shape's sharpest corner (a star's tip; Config/Trace SHAPE_TURN_COS); nil:
	-- turnCos for every seam
	shapeTurnCos: number?,
}

export type Audit = {
	crossings: number, -- pairs of segments that cross (two seams, or two non-adjacent parts of one)
	gap: number, -- the smallest metric distance between two seams (math.huge: one seam)
	selfRatio: number, -- the smallest distance / SeamGeom.selfNeed between parts of one seam (>= 1: kept)
	turnCos: number, -- the cosine of the sharpest turn (1: none)
	-- every corner keeps its limit (rules.turnCos; a closed shape's rules.shapeTurnCos, spec rev 161)
	turnOk: boolean,
	outside: number, -- points outside [-half, half]
	worst: string, -- where the first broken rule was found ("" when none)
}

-- The metric copy of one seam's points: x scaled by kx, y by ky, and the metric arc length per point.
local function metricOf(pts: { Vector2 }, kx: number, ky: number): ({ number }, { number }, { number })
	local xs, ys, cum = table.create(#pts), table.create(#pts), table.create(#pts)
	local total = 0
	for i, p in pts do
		xs[i], ys[i] = p.X * kx, p.Y * ky
		if i > 1 then
			local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
			total += math.sqrt(dx * dx + dy * dy)
		end
		cum[i] = total
	end
	return xs, ys, cum
end

-- Measures one face's seams (`lines`: each seam's points in face units) against `rules` in the metric
-- (kx, ky; a real face's scale, TraceLogic.faceScale, may be passed instead): what tests/SeamLayout.spec
-- asserts. `selfGaps` (spec rev 161d, SeamShapes.selfGaps): per seam index, the gap its own far parts
-- keep instead of rules.gap (a star's arms, Trace.STAR_GAP); the gap between seams is always rules.gap.
function SeamGeom.audit(
	lines: { { Vector2 } },
	rules: Rules,
	kx: number?,
	ky: number?,
	selfGaps: { [number]: number }?
): Audit
	local mx, my = kx or rules.kx, ky or rules.ky
	local out: Audit = {
		crossings = 0,
		gap = math.huge,
		selfRatio = math.huge,
		turnCos = 1,
		turnOk = true,
		outside = 0,
		worst = "",
	}
	local ms: { { xs: { number }, ys: { number }, cum: { number } } } = {}
	for li, pts in lines do
		local xs, ys, cum = metricOf(pts, mx, my)
		ms[li] = { xs = xs, ys = ys, cum = cum }
		for _, p in pts do
			if math.abs(p.X) > rules.half + 1e-6 or math.abs(p.Y) > rules.half + 1e-6 then
				out.outside += 1
				if out.worst == "" then
					out.worst = `seam {li} leaves the face`
				end
			end
		end
	end
	for li, a in ms do
		local n = #a.xs
		-- spec rev 161: a closed shape turns at its join too, and may turn as sharply as a star's tip
		local closed = SeamGeom.closedXY(a.xs, a.ys)
		local limit = if closed then rules.shapeTurnCos or rules.turnCos else rules.turnCos
		-- a closed shape's near parts are held to their arc alone (gap x arc / selfArc, no nearShare floor):
		-- a circle's neighbouring chords lie close by nature and it never folds back; its far parts (selfArc
		-- or more round it, the short way) keep the full gap like a line's
		local nearShare = if closed then 0 else rules.nearShare
		-- rev 161d: a star's own parts keep its own gap (only inside the star)
		local ownGap = (selfGaps and selfGaps[li]) or rules.gap
		-- the turn at every corner
		for i = 2, if closed then n else n - 1 do
			local nx, ny = if i < n then a.xs[i + 1] else a.xs[2], if i < n then a.ys[i + 1] else a.ys[2]
			local ux, uy = a.xs[i] - a.xs[i - 1], a.ys[i] - a.ys[i - 1]
			local vx, vy = nx - a.xs[i], ny - a.ys[i]
			local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
			if lu > 1e-9 and lv > 1e-9 then
				local c = (ux * vx + uy * vy) / (lu * lv)
				if c < out.turnCos then
					out.turnCos = c
				end
				if c < limit - 1e-9 then
					out.turnOk = false
					if out.worst == "" then
						out.worst = `seam {li} turns too sharply at point {i}`
					end
				end
			end
		end
		-- parts of one seam that are not adjacent (on a closed one, the shorter way round; its first and
		-- last pieces meet at the join)
		for s = 1, n - 1 do
			for r = s + 2, n - 1 do
				if closed and s == 1 and r == n - 1 then
					continue
				end
				local d = SeamGeom.segSeg(
					a.xs[s],
					a.ys[s],
					a.xs[s + 1],
					a.ys[s + 1],
					a.xs[r],
					a.ys[r],
					a.xs[r + 1],
					a.ys[r + 1]
				)
				if
					SeamGeom.crosses(
						a.xs[s],
						a.ys[s],
						a.xs[s + 1],
						a.ys[s + 1],
						a.xs[r],
						a.ys[r],
						a.xs[r + 1],
						a.ys[r + 1]
					)
				then
					out.crossings += 1
					if out.worst == "" then
						out.worst = `seam {li} crosses itself (segments {s}, {r})`
					end
				end
				local need =
					SeamGeom.selfNeed(SeamGeom.arcBetween(a.cum, s, r, closed), ownGap, rules.selfArc, nearShare)
				local ratio = if need > 0 then d / need else math.huge
				if ratio < out.selfRatio then
					out.selfRatio = ratio
					if ratio < 1 - 1e-6 and out.worst == "" then
						out.worst = `seam {li} runs onto itself (segments {s}, {r}: {d} < {need})`
					end
				end
			end
		end
		-- every other seam of the face
		for lk = li + 1, #ms do
			local b = ms[lk]
			for s = 1, n - 1 do
				for r = 1, #b.xs - 1 do
					local ax, ay, bx, by = a.xs[s], a.ys[s], a.xs[s + 1], a.ys[s + 1]
					local cx, cy, dx, dy = b.xs[r], b.ys[r], b.xs[r + 1], b.ys[r + 1]
					if SeamGeom.crosses(ax, ay, bx, by, cx, cy, dx, dy) then
						out.crossings += 1
						if out.worst == "" then
							out.worst = `seams {li} and {lk} cross`
						end
					end
					local d = SeamGeom.segSeg(ax, ay, bx, by, cx, cy, dx, dy)
					if d < out.gap then
						out.gap = d
						if d < rules.gap - 1e-6 and out.worst == "" then
							out.worst = `seams {li} and {lk} are {d} apart`
						end
					end
				end
			end
		end
	end
	return out
end

-- Spec rev 161f (irregular shape outlines, Logic/SeamShapes): whether one closed outline (plain metric
-- coordinates, its last point its first) keeps `audit`'s own-seam rules: no corner sharper than
-- rules.shapeTurnCos (or turnCos), no two parts crossing, far parts `gap` apart (nil: rules.gap) and
-- nearer ones by their arc (no nearShare floor, as a closed seam in `audit`). Stops at the first broken
-- rule and skips pairs whose midpoints are too far apart to matter, so a layout can test every outline
-- it draws; tests/SeamShapes.spec checks that it agrees with `audit`.
function SeamGeom.outlineOk(xs: { number }, ys: { number }, rules: Rules, gap: number?): boolean
	local n = #xs
	if n < 4 or xs[1] ~= xs[n] or ys[1] ~= ys[n] then
		return false
	end
	local own = gap or rules.gap
	local limit = rules.shapeTurnCos or rules.turnCos
	local cum, len, mx, my = table.create(n), table.create(n), table.create(n), table.create(n)
	local total = 0
	cum[1] = 0
	for i = 2, n do
		local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
		local l = math.sqrt(dx * dx + dy * dy)
		total += l
		cum[i], len[i - 1] = total, l
		mx[i - 1], my[i - 1] = (xs[i] + xs[i - 1]) / 2, (ys[i] + ys[i - 1]) / 2
	end
	-- the turn at every corner, the join too
	for i = 2, n do
		local nx, ny = if i < n then xs[i + 1] else xs[2], if i < n then ys[i + 1] else ys[2]
		local ux, uy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
		local vx, vy = nx - xs[i], ny - ys[i]
		local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
		if lu > 1e-9 and lv > 1e-9 and (ux * vx + uy * vy) / (lu * lv) < limit - 1e-9 then
			return false
		end
	end
	-- the pairs of pieces that are not adjacent (the shorter way round; the first and last meet at the
	-- join); arcBetween and selfNeed (nearShare 0) written out, as every pair is visited
	local selfArc = rules.selfArc
	for s = 1, n - 1 do
		local ms, ns, ls, ends = mx[s], my[s], len[s], cum[s + 1]
		for r = s + 2, if s == 1 then n - 2 else n - 1 do
			local g = cum[r] - ends
			local back = total - cum[r + 1] + cum[s]
			if back < g then
				g = back
			end
			local share = if selfArc > 0 then g / selfArc else 1
			if share > 1 then
				share = 1
			end
			local need = own * share
			if need <= 0 then
				-- pieces with no arc between (a zero-length piece): only a crossing counts, as in `audit`
				if SeamGeom.crosses(xs[s], ys[s], xs[s + 1], ys[s + 1], xs[r], ys[r], xs[r + 1], ys[r + 1]) then
					return false
				end
				continue
			end
			-- two pieces whose midpoints are farther apart than half their lengths and what they must keep
			-- neither cross nor come too near
			local ex, ey = ms - mx[r], ns - my[r]
			local reach = (ls + len[r]) / 2 + need * (1 + 1e-6)
			if ex * ex + ey * ey > reach * reach then
				continue
			end
			local ax, ay, bx, by = xs[s], ys[s], xs[s + 1], ys[s + 1]
			local cx, cy, dx, dy = xs[r], ys[r], xs[r + 1], ys[r + 1]
			if
				SeamGeom.crosses(ax, ay, bx, by, cx, cy, dx, dy)
				or SeamGeom.segSeg(ax, ay, bx, by, cx, cy, dx, dy) < need * (1 + 1e-6)
			then
				return false
			end
		end
	end
	return true
end

-- Douglas-Peucker (face units): marks the points of pts[i..j] that stay farther than `eps` from the
-- simplified line (its ends are kept by the caller).
local function dp(pts: { Vector2 }, i: number, j: number, eps: number, keep: { boolean })
	if j <= i + 1 then
		return
	end
	local a, b = pts[i], pts[j]
	local abx, aby = b.X - a.X, b.Y - a.Y
	local len = math.sqrt(abx * abx + aby * aby)
	local worst, at = -1, i
	for k = i + 1, j - 1 do
		local p = pts[k]
		local d = if len > 1e-9
			then math.abs(abx * (p.Y - a.Y) - aby * (p.X - a.X)) / len
			else math.sqrt((p.X - a.X) ^ 2 + (p.Y - a.Y) ^ 2)
		if d > worst then
			worst, at = d, k
		end
	end
	if worst > eps then
		keep[at] = true
		dp(pts, i, at, eps, keep)
		dp(pts, at, j, eps, keep)
	end
end

-- The interior point of pts[i..j] farthest from the chord pts[i]-pts[j].
local function farthest(pts: { Vector2 }, i: number, j: number): number
	local a, b = pts[i], pts[j]
	local best, at = -1, i + 1
	for k = i + 1, j - 1 do
		local d = SeamGeom.pointSeg(pts[k].X, pts[k].Y, a.X, a.Y, b.X, b.Y)
		if d > best then
			best, at = d, k
		end
	end
	return at
end

-- One face's seams straightened (ThawAssist, PathComplexity; spec rev 115: straightening never makes a
-- line cross or run onto another or itself): each seam's points within `eps` face units of the line
-- between their neighbours are dropped (Douglas-Peucker, ends kept), then, while a straightened piece
-- breaks a rule of `rules` (`audit`: the gap to the seams before it as straightened and after it as
-- generated, to its own far parts, the turn limit), the point of its span farthest from it comes back.
-- The generated layout keeps every rule, so this ends at worst with the seam as generated.
function SeamGeom.simplifyLayer(layer: { { Vector2 } }, eps: number, rules: Rules): { { Vector2 } }
	local kx, ky = rules.kx, rules.ky
	local out: { { Vector2 } } = {}
	for i, pts in layer do
		local n = #pts
		-- spec rev 161: a closed shape is never straightened (it would fold to a polygon or a stroke);
		-- the other seams still keep their gap from it
		if eps <= 0 or n <= 2 or SeamGeom.closed(pts) then
			out[i] = pts
			continue
		end
		local keep = table.create(n, false)
		keep[1], keep[n] = true, true
		dp(pts, 1, n, eps, keep)
		-- the other seams in the metric: straightened ones before, generated ones after
		local others: { { xs: { number }, ys: { number } } } = {}
		for k, o in layer do
			if k ~= i then
				local src = if k < i then out[k] else o
				local oxs, oys = metricOf(src, kx, ky)
				table.insert(others, { xs = oxs, ys = oys })
			end
		end
		local legal = false
		while true do
			local idx: { number } = {}
			for k = 1, n do
				if keep[k] then
					table.insert(idx, k)
				end
			end
			local m = #idx
			local sub = table.create(m)
			for a, k in idx do
				sub[a] = pts[k]
			end
			local xs, ys, cum = metricOf(sub, kx, ky)
			local bad = table.create(m, false)
			for a = 2, m - 1 do
				local ux, uy = xs[a] - xs[a - 1], ys[a] - ys[a - 1]
				local vx, vy = xs[a + 1] - xs[a], ys[a + 1] - ys[a]
				local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
				if lu > 1e-9 and lv > 1e-9 and (ux * vx + uy * vy) / (lu * lv) < rules.turnCos + 1e-6 then
					bad[a - 1], bad[a] = true, true
				end
			end
			for s = 1, m - 1 do
				for r = s + 2, m - 1 do
					local need = SeamGeom.selfNeed(cum[r] - cum[s + 1], rules.gap, rules.selfArc, rules.nearShare)
					local d = SeamGeom.segSeg(xs[s], ys[s], xs[s + 1], ys[s + 1], xs[r], ys[r], xs[r + 1], ys[r + 1])
					if d < need + 1e-6 then
						bad[s], bad[r] = true, true
					end
				end
				for _, o in others do
					local oxs, oys = o.xs, o.ys
					for r = 1, #oxs - 1 do
						local d =
							SeamGeom.segSeg(xs[s], ys[s], xs[s + 1], ys[s + 1], oxs[r], oys[r], oxs[r + 1], oys[r + 1])
						if d < rules.gap + 1e-6 then
							bad[s] = true
							break
						end
					end
				end
			end
			local changed, any = false, false
			for a = 1, m - 1 do
				if bad[a] then
					any = true
					if idx[a + 1] > idx[a] + 1 then
						keep[farthest(pts, idx[a], idx[a + 1])] = true
						changed = true
					end
				end
			end
			if not any then
				legal = true
				out[i] = sub
				break
			end
			if not changed then
				break
			end
		end
		if not legal then
			out[i] = pts -- a generated piece breaks a rule (not a layout of SeamLayout): left as it was
		end
	end
	return out
end

export type Piece = { j: number, ax: number, ay: number, bx: number, by: number }

-- A bend gets a round joint when the line turns by more than about 10 degrees (cos 10 deg): below it
-- the notch at the outer corner is under 0.05 of the line's width (a third of a px at 7 px).
SeamGeom.JOINT_COS = 0.985
export type Joint = { j: number, x: number, y: number }

-- The drawn pieces of a line (spec rev 115: "where a seam turns, its pieces join cleanly"): the
-- polyline (xs, ys; `cum` its arc length per point) cut at its melt samples' bounds (n samples of `h`
-- arc each, as TraceLogic.line makes them) and at its corners. Each piece is straight, lies in one
-- sample (`j`) and ends exactly where the next begins, so no two overlap along the line; a round joint
-- (as wide as the line) sits at every bend (JOINT_COS) and at both ends, in the sample
-- there. Drawn with the joints the line is one outline with rounded corners and ends: the shape the hit
-- test measures (the distance to the polyline). A closed shape (spec rev 161) has no end joints; its
-- join gets one only where it bends.
function SeamGeom.pieces(xs: { number }, ys: { number }, cum: { number }, h: number, n: number): ({ Piece }, { Joint })
	local pieces: { Piece } = {}
	local joints: { Joint } = {}
	local count = #xs
	if count < 2 or n < 1 or h <= 0 then
		return pieces, joints
	end
	local function sampleAt(s: number): number
		local j = math.floor(s / h) + 1
		return math.clamp(j, 1, n)
	end
	for i = 1, count - 1 do
		local s0, s1 = cum[i], cum[i + 1]
		local len = s1 - s0
		if len > 1e-9 then
			local dx, dy = (xs[i + 1] - xs[i]) / len, (ys[i + 1] - ys[i]) / len
			local a = s0
			-- the sample bounds inside this segment
			local k = math.floor(s0 / h) + 1
			while a < s1 - 1e-9 do
				local b = math.min(s1, k * h)
				if b > a + 1e-9 then
					local j = sampleAt((a + b) / 2)
					table.insert(pieces, {
						j = j,
						ax = xs[i] + dx * (a - s0),
						ay = ys[i] + dy * (a - s0),
						bx = xs[i] + dx * (b - s0),
						by = ys[i] + dy * (b - s0),
					})
				end
				a = math.max(b, a)
				k += 1
				if b >= s1 then
					break
				end
			end
		end
	end
	-- spec rev 161: a closed shape has no ends; its join is a corner like any other (a joint only where
	-- it bends), so no two discs stack there
	local closed = SeamGeom.closedXY(xs, ys)
	if not closed then
		table.insert(joints, { j = 1, x = xs[1], y = ys[1] })
	end
	for i = 2, if closed then count else count - 1 do
		local nx, ny = if i < count then xs[i + 1] else xs[2], if i < count then ys[i + 1] else ys[2]
		local ux, uy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
		local vx, vy = nx - xs[i], ny - ys[i]
		local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
		-- a bend: the direction turns by more than JOINT_COS allows
		if lu > 1e-9 and lv > 1e-9 and ux * vx + uy * vy < SeamGeom.JOINT_COS * lu * lv then
			table.insert(joints, { j = if i < count then sampleAt(cum[i]) else n, x = xs[i], y = ys[i] })
		end
	end
	if not closed then
		table.insert(joints, { j = n, x = xs[count], y = ys[count] })
	end
	return pieces, joints
end

return SeamGeom
