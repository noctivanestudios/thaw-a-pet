--!strict
-- Side cracks (spec rev 161; owner 2026-12-09: "When you melt a crack, visually little cracks spread out
-- sideways from it. That existed before but for some reason was removed."). Rev 66 drew fractures
-- beside a seam that opened as its heat front passed; rev 69 replaced the heat front with the melt
-- under the beam and its BeamController rewrite dropped them with it. Rebuilt on the rev 69 melt:
-- where to draw the fractures of one line (`build`), how wide (`width`, rev 161c) and how far each
-- shows for its sample's melt (`look`). Cosmetic and client-only (BeamController draws them; nothing
-- here reaches the melt, the server or the hit test). Pure and deterministic per block, layer and line
-- (the same cracks every time the layer is drawn). Units: screen-consistent (TraceLogic.Line xs, ys).
-- * one crack every Trace.SIDE_EVERY units of arc (x 0.75-1.25; every second one on Low effects), off
--   the ends of an open line;
-- * at SIDE_ANGLE degrees off the line, SIDE_LENGTH long, with one kink (a crack, not a dash); rev 161e
--   (owner 2026-12-09): on both sides of a line, the next one usually on the other side (FLIP), not
--   drawn three in a row on one side; outward on a closed shape (Logic/SeamShapes: the shape keeps its
--   outline), some inward where there is room (INWARD; `inward`: not on a star, whose arms are narrow);
-- * clear of every line of the layer by SIDE_CLEAR (its own far parts too) and inside the face: a
--   crack that would come nearer is tried shorter and on the other side, else left out;
-- * rev 161e: drawn like the cleared part of its seam (`width`, `rimAlpha`, `look`); rev 161h (owner
--   2026-12-09: "they should look like the big cleared crack in colour"): the cleared seam's look at
--   every stage of its sample (`cleared`, `sampleLook`: one colour, material and depth for both,
--   RIM_PART);
-- * rev 161h (owner 2026-12-09: "If I clear a big crack instantly, the small side cracks appear with a
--   delay of half a second to one second"): shown on the frame its sample melts (`frame`).

local Trace = require(script.Parent.Parent.Config.Trace)
local SeamGeom = require(script.Parent.SeamGeom)
local TraceLogic = require(script.Parent.TraceLogic)

local SideCracks = {}

SideCracks.KINK = { 0.45, 0.6 } -- the kink's share of the crack's length
SideCracks.KINK_TURN = 20 -- degrees the crack turns at its kink (either way, at most)
SideCracks.END_KEEP = 0.12 -- an open line's ends stay bare this far (units of arc)
SideCracks.SHOW = 0.35 -- a crack shows once its sample has melted this share
-- Rev 161h: a crack shows START of its length on the frame its sample melts past SHOW and the rest over
-- GROW seconds (Reduced Motion and Low effects: all of it at once). Rev 161 to 161f showed none of it on
-- that frame and grew it over 0.3 s from nothing, at the scar's 0.8 see-through, so an instantly cleared
-- seam's cracks read as cracks only near the end of that growth, well after the seam had cleared.
SideCracks.GROW = 0.08
SideCracks.START = 0.5
-- Rev 161e: an open line's next crack goes to the other side this often (and always after two on one
-- side); a closed shape's crack (`inward`) is tried inside first this often, outside if it has no room.
SideCracks.FLIP = 0.7
SideCracks.INWARD = 0.3
SideCracks.ROOT_SKIP = 0.01 -- the share of a crack's first piece next to its root the own-line test skips

-- A drawn line (TraceLogic.Line: xs, ys, cum, length, h, melt, closed are read).
export type LineLike = TraceLogic.Line

-- One side crack: the melt sample it belongs to and its root (on the line), kink and tip.
-- `side` (rev 161e): +1 left of the line's path, -1 right.
export type Crack = {
	j: number,
	rx: number,
	ry: number,
	kx: number,
	ky: number,
	tx: number,
	ty: number,
	side: number,
}

-- The point at arc `s` of `l` and the unit direction of the piece it lies on, and that piece's index.
local function pointAt(l: LineLike, s: number): (number, number, number, number, number)
	local xs, ys, cum = l.xs, l.ys, l.cum
	for i = 2, #xs do
		if cum[i] >= s or i == #xs then
			local seg = cum[i] - cum[i - 1]
			local f = if seg > 0 then math.clamp((s - cum[i - 1]) / seg, 0, 1) else 0
			local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
			local len = math.sqrt(dx * dx + dy * dy)
			if len < 1e-9 then
				return xs[i], ys[i], 1, 0, i
			end
			return xs[i - 1] + dx * f, ys[i - 1] + dy * f, dx / len, dy / len, i
		end
	end
	return xs[1], ys[1], 1, 0, 2
end

-- Twice the signed area of a closed line (> 0: counter-clockwise, so its outside is to the right).
local function area2(l: LineLike): number
	local a = 0
	for i = 2, #l.xs do
		a += l.xs[i - 1] * l.ys[i] - l.xs[i] * l.ys[i - 1]
	end
	return a
end

-- The arc between positions a and b of `l` (the short way round a closed line).
local function arcGap(l: LineLike, a: number, b: number): number
	local d = math.abs(a - b)
	if l.closed then
		d = math.min(d, l.length - d)
	end
	return d
end

-- Whether the crack root-kink-tip keeps `clear` from every line of `lines` (line `k`'s own pieces near
-- the root, within `near` of arc, excepted) and stays inside |x| <= hx, |y| <= hy.
local function clearOf(
	lines: { LineLike },
	k: number,
	at: number,
	near: number,
	pts: { number },
	clear: number,
	hx: number,
	hy: number
): boolean
	for p = 3, 5, 2 do
		if math.abs(pts[p]) > hx or math.abs(pts[p + 1]) > hy then
			return false
		end
	end
	for li, o in lines do
		local xs, ys, cum = o.xs, o.ys, o.cum
		for i = 2, #xs do
			if li == k then
				-- the crack's own line: its pieces near the root meet the crack there, so they are only
				-- never crossed (a crack from near a star's tip must not cut its other edge). Rev 161e: the
				-- test starts a hair off the root (ROOT_SKIP of the first piece): the root lies on the line
				-- only to float precision, so a crack leaving it was read as crossing its own piece about
				-- half the time, and each such crack went to the other side or was left out (owner
				-- 2026-12-09: the cracks run along one side)
				local mid = (cum[i - 1] + cum[i]) / 2
				local half = (cum[i] - cum[i - 1]) / 2
				if arcGap(o, mid, at) <= near + half then
					local sx = pts[1] + (pts[3] - pts[1]) * SideCracks.ROOT_SKIP
					local sy = pts[2] + (pts[4] - pts[2]) * SideCracks.ROOT_SKIP
					if
						SeamGeom.crosses(sx, sy, pts[3], pts[4], xs[i - 1], ys[i - 1], xs[i], ys[i])
						or SeamGeom.crosses(pts[3], pts[4], pts[5], pts[6], xs[i - 1], ys[i - 1], xs[i], ys[i])
					then
						return false
					end
					continue
				end
			end
			for p = 1, 3, 2 do
				local d =
					SeamGeom.segSeg(pts[p], pts[p + 1], pts[p + 2], pts[p + 3], xs[i - 1], ys[i - 1], xs[i], ys[i])
				if d < clear then
					return false
				end
			end
		end
	end
	return true
end

-- The side cracks of line `k` of `lines` (the drawn layer, TraceLogic lines) on a face whose half
-- extents are (hx, hy) (screen-consistent units: 2 x the face scale). `seed`: the block's, layer and
-- line mixed in by the caller. `low`: Low effects (every second crack). `inward` (rev 161e): a closed
-- shape's cracks may also run inside it (not a star's).
function SideCracks.build(
	lines: { LineLike },
	k: number,
	seed: number,
	low: boolean,
	hx: number,
	hy: number,
	inward: boolean?
): { Crack }
	local l = lines[k]
	local out: { Crack } = {}
	if not l or l.length <= 0 or #l.melt == 0 then
		return out
	end
	local rng = Random.new(seed)
	local outward = if l.closed then (if area2(l) >= 0 then 1 else -1) else 0
	local keep = if l.closed then 0 else SideCracks.END_KEEP
	local at = keep + Trace.SIDE_EVERY * (0.3 + 0.5 * rng:NextNumber())
	local count = 0
	local stop = if l.closed then l.length - 0.3 * Trace.SIDE_EVERY else l.length - keep
	-- an open line's side for the last crack (+1: left of the path) and how many in a row it was drawn for
	-- (every crack's, Low or not, so Low keeps a subset of the same cracks)
	local last, run = 0, 0
	while at < stop do
		-- every draw happens for every crack (the same cracks on Low, every second one kept)
		local sideDraw, angDraw, lenDraw = rng:NextNumber(), rng:NextNumber(), rng:NextNumber()
		local kinkDraw, turnDraw, backDraw = rng:NextNumber(), rng:NextNumber(), rng:NextNumber()
		count += 1
		-- the sides tried in turn: a closed shape's outside (right of a counter-clockwise path), its inside
		-- first when drawn; an open line's other side from the last crack's mostly (always after two in a
		-- row), then the other one
		local tries: { number }
		if outward ~= 0 then
			tries = if inward and sideDraw < SideCracks.INWARD then { outward, -outward } else { -outward }
		else
			local side = if last == 0
				then (if sideDraw < 0.5 then 1 else -1)
				elseif run >= 2 or sideDraw < SideCracks.FLIP then -last
				else last
			run = if side == last then run + 1 else 1
			last = side
			tries = { side, -side }
		end
		if not (low and count % 2 == 0) then
			local rx, ry, dx, dy = pointAt(l, at)
			local back = if backDraw < 0.5 then -1 else 1
			local ang = math.rad(Trace.SIDE_ANGLE[1] + (Trace.SIDE_ANGLE[2] - Trace.SIDE_ANGLE[1]) * angDraw)
			local len = Trace.SIDE_LENGTH[1] + (Trace.SIDE_LENGTH[2] - Trace.SIDE_LENGTH[1]) * lenDraw
			local share = SideCracks.KINK[1] + (SideCracks.KINK[2] - SideCracks.KINK[1]) * kinkDraw
			local turn = math.rad(SideCracks.KINK_TURN * (2 * turnDraw - 1))
			-- each side at full length, then 0.6 of it; an open line's other side only shorter (rev 161:
			-- attempt 3)
			for _, s in tries do
				local placed = false
				for _, l2 in { len, len * 0.6 } do
					if outward == 0 and s ~= tries[1] and l2 == len then
						continue
					end
					-- direction: `ang` off the line (forward or back along it), towards side s (+: left of the path)
					local c, sn = math.cos(ang) * back, math.sin(ang) * s
					local ux, uy = dx * c - dy * sn, dy * c + dx * sn
					local kx, ky = rx + ux * l2 * share, ry + uy * l2 * share
					local ct, st = math.cos(turn), math.sin(turn)
					local vx, vy = ux * ct - uy * st, ux * st + uy * ct
					local tx, ty = kx + vx * l2 * (1 - share), ky + vy * l2 * (1 - share)
					local pts = { rx, ry, kx, ky, tx, ty }
					if clearOf(lines, k, at, l2 + Trace.SPOT, pts, Trace.SIDE_CLEAR, hx, hy) then
						local j = math.clamp(math.floor(at / l.h) + 1, 1, #l.melt)
						table.insert(out, { j = j, rx = rx, ry = ry, kx = kx, ky = ky, tx = tx, ty = ty, side = s })
						placed = true
						break
					end
				end
				if placed then
					break
				end
			end
		end
		at += Trace.SIDE_EVERY * (0.75 + 0.5 * rng:NextNumber())
	end
	return out
end

-- Both the shell and the painter must use exactly the same branches. Keep
-- their union on the ice even if the player toggles Low during a stroke.
function SideCracks.forLine(
	m: TraceLogic.State,
	layout: { { TraceLogic.Seam } },
	seed: number,
	layer: number,
	k: number,
	low: boolean
): { Crack }
	local mix = seed * 131 + layer * 7919 + k * 104729
	local seam = layout[layer][k]
	local shape = seam.shape
	local inward = shape ~= nil and shape.kind ~= "star"
	return SideCracks.build(m.layers[layer], k, mix % 2147483647, low, 1.95 * m.sx, 1.95 * m.sy, inward)
end

-- Spec rev 161h: the parts a seam's dark rim and a side crack are drawn with (BeamController: every
-- rim piece and joint, every crack piece). One table for both, so a crack has the cleared seam's colour
-- (the line's own rim, CRACK_RIM), material (SmoothPlastic, never Neon: nothing on a closed line glows,
-- rev 69) and depth off the face (studs; before, a crack was half as deep as the rim).
SideCracks.RIM_PART = table.freeze({
	color = Color3.fromHex("#17324F"),
	material = Enum.Material.SmoothPlastic,
	depth = 0.04,
})
-- ZON-09 rite block (and rev 161b, a line another player holds): an unlit line's rim and core
-- transparency (placeholder look; moved here from BeamController in rev 161h with the rest of the look)
SideCracks.DIM_RIM = 0.7
SideCracks.DIM_CORE = 0.85

-- Spec rev 161e: a crack's drawn width (units) beside a line drawn `line` units wide: the cleared
-- seam's, SCAR_WIDTH of the line (the kink-to-tip piece Trace.SIDE_TAPER of it), so always thinner.
function SideCracks.width(line: number): number
	return Trace.SCAR_WIDTH * line
end

-- Spec rev 161e: the transparency of a seam's dark rim over a sample melted `m` (BeamController
-- paintLine draws it): RIM_MELT x the melt while it melts, SCAR_ALPHA once the sample closed (the
-- cleared seam's scar).
function SideCracks.rimAlpha(m: number): number
	return if m >= Trace.CLOSED then Trace.SCAR_ALPHA else Trace.RIM_MELT * math.clamp(m, 0, 1)
end

-- A nearly complete pass can leave just one or two very short targets. Use
-- remaining arc length, never average heat (an untouched gap matters too).
function SideCracks.lastSpots(open: number, samples: number, spacing: number): boolean
	return open > 0 and open * 8 <= samples and open * spacing <= 2 * Trace.SPOT + 1e-6
end

function SideCracks.shortGaps(line: LineLike): boolean
	local open, samples, spacing = line.open, #line.melt, line.h
	if open <= 0 or open * 8 > samples then
		return false
	end
	if SideCracks.lastSpots(open, samples, spacing) then
		return true
	end
	local diameter = 2 * Trace.SPOT + 1e-6
	-- Two short gaps separated by cleared ice each need their own cue. On
	-- loops the last and first runs are a single gap across the join.
	local first, run = 0, 0
	for j, heat in line.melt do
		if heat < Trace.CLOSED then
			run += 1
			if run * spacing > diameter then
				return false
			end
			if j == run then
				first = run
			end
		else
			run = 0
		end
	end
	return not line.closed or (first + run) * spacing <= diameter
end

-- How one sample of a seam drawn `w` wide shows its melt `mv` (BeamController paintLine; moved here in
-- rev 161h so a spec compares it with the cracks): the rim's width and transparency, then the core's.
-- A closed sample leaves only a faint thin scar, its core hidden (rev 69: nothing on a closed line
-- glows); an unlit line (`dim`, ZON-09 or a line another player holds) is faint; a melting sample
-- narrows and fades.
function SideCracks.sampleLook(
	mv: number,
	w: number,
	dim: boolean,
	lastSpots: boolean?
): (number, number, number, number)
	if mv >= Trace.CLOSED then
		return w * Trace.SCAR_WIDTH, SideCracks.rimAlpha(mv), w * Trace.SCAR_WIDTH, 1
	elseif dim then
		return w * 0.7, SideCracks.DIM_RIM, math.max(0.01, w * 0.3), SideCracks.DIM_CORE
	elseif lastSpots then
		-- A steady light against the original rim, within the initial width.
		return w, 0, math.max(0.01, w * 0.56), 0
	end
	-- Keep the last uncut tip legible, especially on a narrow phone. The
	-- luminous centre only disappears once the sample actually closes.
	return w * (1 - 0.48 * mv), SideCracks.rimAlpha(mv), math.max(0.01, w * (0.5 - 0.24 * mv)), 0.1 + 0.28 * mv
end

-- Spec rev 161h: the cleared seam beside a line drawn `w` wide, as `sampleLook` draws a closed sample:
-- its rim's width and transparency (the only part of it that shows).
function SideCracks.cleared(w: number): (number, number)
	local rimW, rimA = SideCracks.sampleLook(1, w, false)
	return rimW, rimA
end

-- How far a crack shows (0..1 of its length) and how see-through it is (0 solid .. 1 hidden) for its
-- sample's melt `m` and the seconds since it showed (`age`; nil: not shown yet). Hidden until its
-- sample melts past SHOW; then START of it at once and the rest over GROW (`reduced`: Reduced Motion,
-- all of it at once). Keep small channels visible on the new faceted skin.
SideCracks.CHANNEL_ALPHA = 0.12
SideCracks.RIME_ALPHA = 0.19

function SideCracks.look(m: number, age: number?, reduced: boolean): (number, number)
	if m < SideCracks.SHOW or age == nil then
		return 0, 1
	end
	local alpha = SideCracks.CHANNEL_ALPHA
	if reduced or SideCracks.GROW <= 0 then
		return 1, alpha
	end
	return SideCracks.START + (1 - SideCracks.START) * math.clamp(age / SideCracks.GROW, 0, 1), alpha
end

-- A crack's clock (BeamController SideFx): os.clock() it showed (nil: hidden).
export type Clock = { from: number? }

-- Spec rev 161h: one paint of crack `c` for the melt its sample shows now (`m`, the client's own melt as
-- the seam draws it, never waiting for the server) at clock `now`: shown on this very paint once `m`
-- reaches SHOW (`atOnce`: the layer's first paint or Low effects, at full length), hidden again (and its
-- clock cleared, so it grows anew) when `m` falls back under SHOW (a traceSync that rolled the melt
-- back). Returns its share of length and transparency (`look`) and whether it has settled (nothing left
-- to animate until its sample changes again).
function SideCracks.frame(
	c: Clock,
	m: number,
	now: number,
	atOnce: boolean,
	reduced: boolean
): (number, number, boolean)
	if m < SideCracks.SHOW then
		c.from = nil
		return 0, 1, true
	end
	local from: number = c.from or (if atOnce then now - SideCracks.GROW else now)
	c.from = from
	-- (`atOnce`: grown on this paint, whatever the float error in now - (now - GROW))
	local age = if atOnce then math.max(now - from, SideCracks.GROW) else now - from
	local t, alpha = SideCracks.look(m, age, reduced)
	return t, alpha, reduced or age >= SideCracks.GROW
end

return SideCracks
