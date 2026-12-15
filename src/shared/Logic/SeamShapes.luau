--!strict
-- Crack shapes (GAME_SPEC R3, spec rev 161; owner 2026-12-09: "Cracks need different shapes: circles,
-- squares, ovals, little stars. Either big ones or a bunch of small ones. And the lines we have now. So
-- thawing is not so monotonous."). Pure and deterministic: plain + - * / and sqrt, no trig, so the
-- server and every client build the same shapes from the block's seed (as Logic/SeamLayout does).
-- * `regime`: a layer's crack set (Config/Trace SHAPE_MIX by zone x SHAPE_RARITY by tier): "lines" (as
--   before), "big" (one or two big shapes) or "cluster" (independently drawn small shapes).
-- * `unit`: a kind's closed outline (circle, oval, square, five-tip star or a faceted silhouette), rotated, in outline units.
-- * `place`: a shape layer's shapes, each in its own box (its outline's bounding box in the zone's
--   layout metric, Trace.SEAM_METRIC), the boxes inside the face and SEAM_GAP apart. Lines placed beside
--   them keep SEAM_GAP from the boxes (SeamLayout.place `fixed`).
-- * `points`: a shape's path on a face of scale (sx, sy) (TraceLogic.faceScale): the outline scaled
--   alike on both screen axes (a circle stays round, a square square on every face), as large as its box
--   allows on that face and never smaller than in the metric. So the gap to every other seam (outside
--   the box) and to its own far parts (a larger copy) holds on every face the zone has.
-- A shape is one seam whose last point is its first: the melt (TraceLogic), the server's replay, the
-- contact, warm-up, finish, overheat and Twin Beam treat it as a line traced round the loop.

local SeamGeom = require(script.Parent.SeamGeom)
local Trace = require(script.Parent.Parent.Config.Trace)

local SeamShapes = {}

SeamShapes.KINDS = { "circle", "oval", "square", "star" }
-- Ordered weights: never draw in hash order. A cluster only adds cuts that
-- pass the full gap check at the small floor. Keep the rare cut out of all rolls.
type Weights = { [string]: number }
local pools: { [string]: { [string]: Weights } } = {}
for _, unlock in Trace.SHAPE_UNLOCKS do
	for _, kind in unlock.kinds do
		table.insert(SeamShapes.KINDS, kind)
	end
	local pool: { [string]: Weights } = {}
	for _, regime in { "big", "cluster" } do
		local base: Weights = Trace.SHAPE_KINDS[regime]
		local weights: Weights = table.clone(base)
		for _, kind in SeamShapes.KINDS do
			if not weights[kind] and (regime == "big" or not Trace.SHAPE_MIN[kind]) then
				local debut = table.find(unlock.kinds, kind)
				weights[kind] = Trace.SHAPE_CUT_WEIGHT * (if debut then Trace.SHAPE_DEBUT else 1)
			end
		end
		pool[regime] = weights
	end
	pools[unlock.zone] = pool
end
table.insert(SeamShapes.KINDS, "parasol")
SeamShapes.REGIMES = { "lines", "big", "cluster" }
-- Points on a circle's or an oval's outline (a 9 degree turn between chords: under SeamGeom.JOINT_COS,
-- so the drawn circle needs no joint discs).
SeamShapes.ROUND_N = 40
-- A star's tips and their radius in outline units; its inner corners sit at Trace.STAR_INNER of it, so
-- its body (inside the inner corners) is about a circle of the same size. A big star's arms keep
-- SEAM_GAP from Trace.SHAPE_MIN.star on; a small star (a cluster's, rev 161d) is blunter
-- (Trace.STAR_INNER_SMALL) and its arms keep Trace.STAR_GAP from Trace.STAR_SMALL[1] on
-- (tests/SeamShapes.spec).
SeamShapes.STAR_TIPS = 5
SeamShapes.STAR_TIP = 1.8
-- Rotation (as a half-angle tangent, `rotate`): any for circles and ovals, a tilt for squares (15
-- degrees) and stars (11 degrees), so a square reads as a square and a star stands upright.
SeamShapes.TILT = { circle = 1, oval = 1, square = 0.13165, star = 0.1 }
SeamShapes.TRIES = 40 -- centres tried per shape
SeamShapes.OUTLINE_TRIES = 10 -- centres tried per outline (a new proportion and rotation after)
SeamShapes.LAYER_TRIES = 12 -- a shape layer is placed again while fewer shapes fit than it wants
-- Layer line per small shape (face units): a cluster wants about the layer's planned line / this many
-- shapes (Trace.SHAPE_CLUSTER bounds it).
SeamShapes.CLUSTER_PER = 2.4
-- A cluster that fits fewer than this many small shapes falls back to a big shape (the narrowest
-- zone faces hold two or three small shapes side by side).
SeamShapes.CLUSTER_MIN = 2
-- Count override layers (Core Ice, the Great Ice: their line count is a rule): a cluster turns at most
-- this many of a layer's lines into small shapes, a big set one.
SeamShapes.OVERRIDE_CLUSTER = 2

-- Tools only (tools/sim/trace_sim.luau --only shapes): force every layer's regime and every shape's
-- kind. nil in the game.
SeamShapes.force = {} :: { regime: string?, kind: string? }

local MARGIN = 1e-4 -- every box keeps the gap by this much more than the audit asks

-- A shape as placed: its kind, its centre (face units), its size (metric units per outline unit), its
-- closed outline (outline units, last point = first) and the layout metric it was placed in.
export type Spec = {
	kind: string,
	cx: number,
	cy: number,
	r: number,
	ux: { number },
	uy: { number },
	kx: number,
	ky: number,
}

-- A seam (polyline, face units) as every thaw module sees it (IceLogic, TraceLogic, ThawAssist alias
-- this): `shape` is a closed shape seam's spec, nil on a line.
export type Seam = { points: { Vector2 }, length: number, cum: { number }, shape: Spec? }

-- An axis-aligned box in the layout metric (SeamLayout keeps lines SEAM_GAP away from it).
export type Box = { x0: number, y0: number, x1: number, y1: number }

-- Rotates (x, y) by the angle whose half-angle tangent is t (as SeamLayout.rotate).
local function rotate(x: number, y: number, t: number): (number, number)
	local k = 1 / (1 + t * t)
	local c, s = (1 - t * t) * k, 2 * t * k
	return x * c - y * s, x * s + y * c
end

-- tan(x) for |x| <= 0.32 from its series, in + and * only (as SeamLayout's): exact enough for a
-- polygon's step (the outline is closed by copying its first point).
local function tanSmall(x: number): number
	local x2 = x * x
	return x * (1 + x2 * (1 / 3 + x2 * (2 / 15 + x2 * (17 / 315 + x2 * (62 / 2835 + x2 * (1382 / 155925))))))
end

local PI = 3.141592653589793

local function lerp(range: { number }, t: number): number
	return range[1] + (range[2] - range[1]) * t
end

-- Spec rev 161f (owner 2026-12-09: "make them not even circles or ovals but slightly unusual shapes, so
-- it doesn't feel the same"): every outline is drawn a little irregular, from the shape stream, so no
-- two look alike and the server and every client draw the same one.
-- * circle and oval: the outline moves by Trace.SHAPE_WOBBLE of its minor semi-axis along it (from the
--   least to the most), a mix of three low radial harmonics with random weights and phases (HARMONICS:
--   an egg, a flattened or bean-like side, a gentle lump); a circle only grows (it holds the plain one),
--   an oval dents only towards its long ends, so neither is narrower than plain on a phone;
-- * square: each corner pushed out up to Trace.SQUARE_SKEW on both axes (uneven sides, a slight skew)
--   and rounded over Trace.SQUARE_SOFT (each corner its own), SQUARE_ROUND points per corner;
-- * star: each tip up to Trace.STAR_TIP_VAR shorter and turned by up to Trace.STAR_TIP_TURN, each inner
--   corner up to Trace.STAR_INNER_VAR further out (the arms' bases never narrow).
-- Every placed shape keeps the layout rules (`settle`, SeamGeom.outlineOk, at its size; a bulge on an
-- oval's narrow end may lengthen the arc round it so its far parts come under the gap, about 1 small
-- oval in 70): one that breaks one is redrawn from the same draws half as irregular, then plain, taking
-- the first that keeps the rules and lies inside its placed box (so its place and gaps hold). Only the
-- placed shapes are checked, so a layout's cost stays near rev 161's.
SeamShapes.HARMONICS = { 0.5, 1, 0.6 } -- the largest weight of harmonics 1, 2, 3 (exactly three)
SeamShapes.SQUARE_ROUND = 4
SeamShapes.FALLBACKS = { 0.5, 0 } -- the irregularity a placed shape is redrawn at, in turn

-- Redraws an outline from its draws at a share of its irregularity (1: as drawn, 0: plain): closed,
-- rotated, outline units.
export type Redraw = (f: number) -> ({ number }, { number })

-- A random unit vector (cos, sin) without trig: a half-angle tangent in [-1, 1] and a sign (two draws).
local function unitVector(rng: Random): (number, number)
	local t = rng:NextNumber() * 2 - 1
	local k = 1 / (1 + t * t)
	local c, s = (1 - t * t) * k, 2 * t * k
	if rng:NextNumber() < 0.5 then
		return -c, -s
	end
	return c, s
end

-- The round outline's directions (ROUND_N points from (1, 0), counter-clockwise) and, per harmonic h,
-- cos and sin of h times each one's angle: worked out once (the same arithmetic on every machine).
local ROUND_X, ROUND_Y, HARM_C, HARM_S = {}, {}, {}, {}
do
	local n = SeamShapes.ROUND_N
	local step = tanSmall(PI / n)
	local dx, dy = 1, 0
	for h = 1, #SeamShapes.HARMONICS do
		HARM_C[h], HARM_S[h] = table.create(n), table.create(n)
	end
	for k = 1, n do
		ROUND_X[k], ROUND_Y[k] = dx, dy
		local er, ei = 1, 0
		for h = 1, #SeamShapes.HARMONICS do
			er, ei = er * dx - ei * dy, er * dy + ei * dx
			HARM_C[h][k], HARM_S[h][k] = er, ei
		end
		dx, dy = rotate(dx, dy, step)
	end
end

-- A circle's or an oval's outline (open) at share `f` of its wobble: radius 1 (an oval's x / q) moved
-- along the outline by the wobble, in minor semi-axes (draws: the wobble, a weight and phase per
-- harmonic).
local function roundOutline(rng: Random, q: number): (f: number) -> ({ number }, { number })
	local wob = lerp(Trace.SHAPE_WOBBLE, rng:NextNumber())
	-- sum over h of amp x cos(h theta + phase) = amp (cos h theta x pc - sin h theta x ps)
	local al, be = {}, {}
	for h, weight in SeamShapes.HARMONICS do
		local amp = weight * rng:NextNumber()
		local pc, ps = unitVector(rng)
		al[h], be[h] = amp * pc, amp * ps
	end
	local n = SeamShapes.ROUND_N
	local c1, c2, c3, s1, s2, s3 = HARM_C[1], HARM_C[2], HARM_C[3], HARM_S[1], HARM_S[2], HARM_S[3]
	local a1, a2, a3, b1, b2, b3 = al[1], al[2], al[3], be[1], be[2], be[3]
	local w = table.create(n)
	local lo, hi = math.huge, -math.huge
	for k = 1, n do
		local sum = a1 * c1[k] - b1 * s1[k] + a2 * c2[k] - b2 * s2[k] + a3 * c3[k] - b3 * s3[k]
		w[k] = sum
		if sum < lo then
			lo = sum
		end
		if sum > hi then
			hi = sum
		end
	end
	local span = hi - lo
	local scale = if span > 1e-9 then wob / span else 0
	-- a circle only grows (0 .. wob); an oval's offset is centred (-wob / 2 .. wob / 2) and dents only
	-- towards its long ends (x cos^2 of the direction), so its short axis, its narrowest width on a
	-- phone, never narrows and its box stays about the plain one's (a cluster of ovals still fits)
	local centre = if q < 1 then wob / 2 else 0
	return function(f: number)
		local xs, ys = table.create(n + 1), table.create(n + 1)
		for k = 1, n do
			local cx, cy = ROUND_X[k], ROUND_Y[k]
			-- the plain outline moved `d` minor semi-axes along the direction (outward on an oval too)
			local d = scale * (w[k] - lo) - centre
			if d < 0 then
				d *= cx * cx
			end
			d *= f
			xs[k], ys[k] = cx * (1 / q + d), cy * (1 + d)
		end
		return xs, ys
	end
end

-- A square's outline (open) at share `f` of its skew: corners pushed out by up to SQUARE_SKEW, each
-- rounded (SQUARE_SOFT) by a quadratic curve through SQUARE_ROUND points (draws: two per corner, then a
-- softness per corner).
local function squareOutline(rng: Random): (f: number) -> ({ number }, { number })
	local sx, sy = { 1, -1, -1, 1 }, { 1, 1, -1, -1 }
	local ax, ay, soft = {}, {}, {}
	for k = 1, 4 do
		ax[k], ay[k] = rng:NextNumber(), rng:NextNumber()
	end
	for k = 1, 4 do
		soft[k] = lerp(Trace.SQUARE_SOFT, rng:NextNumber())
	end
	local m = SeamShapes.SQUARE_ROUND
	return function(f: number)
		local px, py = {}, {}
		for k = 1, 4 do
			px[k] = sx[k] * (1 + Trace.SQUARE_SKEW * f * ax[k])
			py[k] = sy[k] * (1 + Trace.SQUARE_SKEW * f * ay[k])
		end
		local xs, ys = table.create(4 * m + 1), table.create(4 * m + 1)
		for k = 1, 4 do
			local pk, nk = if k == 1 then 4 else k - 1, if k == 4 then 1 else k + 1
			local ex, ey = px[pk] - px[k], py[pk] - py[k]
			local fx, fy = px[nk] - px[k], py[nk] - py[k]
			local le, lf = math.sqrt(ex * ex + ey * ey), math.sqrt(fx * fx + fy * fy)
			local qx, qy = px[k] + ex * soft[k] / le, py[k] + ey * soft[k] / le
			local bx, by = px[k] + fx * soft[k] / lf, py[k] + fy * soft[k] / lf
			for j = 0, m - 1 do
				-- the quadratic curve q -> corner -> b at u = j / (m - 1)
				local u = j / (m - 1)
				local wq, wc, wb = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
				table.insert(xs, wq * qx + wc * px[k] + wb * bx)
				table.insert(ys, wq * qy + wc * py[k] + wb * by)
			end
		end
		return xs, ys
	end
end

-- A star's outline (open) at share `f` of its irregularity: tips at STAR_TIP up to STAR_TIP_VAR shorter
-- and turned by up to STAR_TIP_TURN, inner corners at `inner` of it up to STAR_INNER_VAR further out; one
-- tip up (draws: a length per corner, a turn per tip).
local function starOutline(rng: Random, inner: number): (f: number) -> ({ number }, { number })
	local n = 2 * SeamShapes.STAR_TIPS
	local step = tanSmall(PI / n)
	local a, b = table.create(n), table.create(n)
	for k = 1, n do
		a[k] = rng:NextNumber()
		b[k] = if k % 2 == 1 then rng:NextNumber() * 2 - 1 else 0
	end
	return function(f: number)
		local dx, dy = 0, 1
		local xs, ys = table.create(n + 1), table.create(n + 1)
		for k = 1, n do
			if k % 2 == 1 then
				local rad = SeamShapes.STAR_TIP * (1 - Trace.STAR_TIP_VAR * f * a[k])
				local tx, ty = rotate(dx, dy, b[k] * Trace.STAR_TIP_TURN * f)
				xs[k], ys[k] = tx * rad, ty * rad
			else
				local rad = SeamShapes.STAR_TIP * inner * (1 + Trace.STAR_INNER_VAR * f * a[k])
				xs[k], ys[k] = dx * rad, dy * rad
			end
			dx, dy = rotate(dx, dy, step)
		end
		return xs, ys
	end
end

-- Original silhouettes, in outline units with +Y up. Each coordinate pair is one
-- corner. Leave the loop open here so unit adds the join exactly once. A slight
-- seeded stretch and lean vary each cut while keeping its corners legible.
-- stylua: ignore
local CUTS: { [string]: { number } } = {
	triangle = { 0, 1.24, -1.22, -0.9, 1.22, -0.9 },
	diamond = { 0, 1.37, -1.03, 0, 0, -1.37, 1.03, 0 },
	hexagon = { 0, 1.25, -1.1, 0.63, -1.1, -0.63, 0, -1.25, 1.1, -0.63, 1.1, 0.63 },
	shield = { 0, 1.2, -1.06, 0.76, -0.9, -0.49, 0, -1.3, 0.9, -0.49, 1.06, 0.76 },
	gem = { -0.72, 0.91, -1.34, 0.26, 0, -1.28, 1.34, 0.26, 0.72, 0.91 },
	drop = { 0, 1.44, -0.89, 0.25, -1, -0.43, -0.67, -0.99, 0, -1.22, 0.67, -0.99, 1, -0.43, 0.89, 0.25 },
	peak = { -0.46, 1.19, -1.47, -0.95, 1.46, -0.95, 0.69, 0.77, 0.16, 0.18 },
	arrow = { 0, 1.53, -1.12, -0.08, -0.48, -0.08, -0.48, -1.17, 0.48, -1.17, 0.48, -0.08, 1.12, -0.08 },
	heart = {
		0, 0.69, -0.55, 1.1, -1.08, 0.93, -1.33, 0.42,
		-1.15, -0.17, 0, -1.31, 1.15, -0.17, 1.33, 0.42,
		1.08, 0.93, 0.55, 1.1,
	},
	butterfly = {
		0, 0.53, -1.23, 1.13, -1.36, 0.36, -0.79, -0.16,
		-1.02, -0.91, -0.51, -1.1, 0, -0.61, 0.51, -1.1,
		1.02, -0.91, 0.79, -0.16, 1.36, 0.36, 1.23, 1.13,
	},
	crown = { 0, 1.32, -0.64, 0.36, -1.38, 0.71, -1.12, -0.98, 1.12, -0.98, 1.38, 0.71, 0.64, 0.36 },
	moon = {
		0.82, 1.09, -0.16, 1.29, -1.02, 0.71, -1.28, -0.19,
		-0.86, -1.04, 0.08, -1.34, 0.98, -0.92, 0.17, -0.52,
		-0.07, 0.25,
	},
	pine = {
		0, 1.55, -0.97, 0.29, -0.49, 0.29, -1.36, -0.82,
		-0.42, -0.82, -0.42, -1.41, 0.42, -1.41, 0.42, -0.82,
		1.36, -0.82, 0.49, 0.29, 0.97, 0.29,
	},
	spark = { 0, 1.45, -0.53, 0.53, -1.45, 0, -0.53, -0.53, 0, -1.45, 0.53, -0.53, 1.45, 0, 0.53, 0.53 },
	parasol = {
		0, 1.33, -0.74, 1.05, -1.14, 0.59, -1.25, -0.03,
		-0.39, 0.23, -0.39, -0.94, -1.1, -0.89, -1.02, -1.6,
		0.07, -1.7, 0.39, -1.37, 0.39, 0.23, 1.25, -0.03,
		1.14, 0.59, 0.74, 1.05,
	},
}

local function cutOutline(rng: Random, coords: { number }): Redraw
	local stretch = rng:NextNumber() * 0.05
	local lean = (rng:NextNumber() - 0.5) * 0.08
	return function(f: number)
		local xs, ys = {}, {}
		for i = 1, #coords, 2 do
			local x, y = coords[i], coords[i + 1]
			table.insert(xs, x + f * lean * y)
			table.insert(ys, y * (1 + f * stretch))
		end
		return xs, ys
	end
end

-- A kind's closed outline in outline units, rotated by `t` (a half-angle tangent): circle radius 1;
-- oval minor semi-axis 1, major 1 / q (Trace.OVAL_RATIO); square half side 1; star tips at STAR_TIP,
-- inner corners at Trace.STAR_INNER of it (a small star's, `small`: Trace.STAR_INNER_SMALL), one tip
-- up; made irregular (rev 161f, above). Also returns its `Redraw` (the same outline at a share of its
-- irregularity, for `settle`). Draws from `rng`: the oval's ratio or the star's inner share (one), the
-- irregularity (a fixed count per kind), then the rotation (one).
function SeamShapes.unit(kind: string, rng: Random, small: boolean?): ({ number }, { number }, Redraw)
	local open
	if CUTS[kind] then
		open = cutOutline(rng, CUTS[kind])
	elseif kind == "square" then
		open = squareOutline(rng)
	elseif kind == "star" then
		open = starOutline(rng, lerp(if small then Trace.STAR_INNER_SMALL else Trace.STAR_INNER, rng:NextNumber()))
	else
		open = roundOutline(rng, if kind == "oval" then lerp(Trace.OVAL_RATIO, rng:NextNumber()) else 1)
	end
	local tilt = SeamShapes.TILT[kind] or 0.06
	local t = (rng:NextNumber() * 2 - 1) * tilt
	-- the rotation by t (as `rotate`), applied in place
	local k = 1 / (1 + t * t)
	local c, s = (1 - t * t) * k, 2 * t * k
	local function redraw(f: number): ({ number }, { number })
		local xs, ys = open(f)
		local n = #xs
		for i = 1, n do
			local x, y = xs[i], ys[i]
			xs[i], ys[i] = x * c - y * s, x * s + y * c
		end
		xs[n + 1], ys[n + 1] = xs[1], ys[1]
		return xs, ys
	end
	local xs, ys = redraw(1)
	return xs, ys, redraw
end

-- The layout rules an irregular outline must keep (in the metric: its near parts by their arc, its far
-- parts the gap, a small star's arms Trace.STAR_GAP; corners up to SHAPE_TURN_COS).
local VALID_RULES: SeamGeom.Rules = {
	kx = 1,
	ky = 1,
	gap = Trace.SEAM_GAP,
	selfArc = Trace.SEAM_SELF_ARC,
	nearShare = Trace.SEAM_NEAR,
	turnCos = Trace.SEAM_TURN_COS,
	shapeTurnCos = Trace.SHAPE_TURN_COS,
	half = math.huge,
}

-- Rev 161f: whether a kind's outline (closed, outline units) keeps the layout rules at `size` metric
-- units per outline unit (scaling it up only widens its gaps; its corners' turns do not change); a small
-- star's arms keep STAR_GAP (rev 161d).
function SeamShapes.valid(kind: string, ux: { number }, uy: { number }, size: number, small: boolean?): boolean
	local n = #ux
	local px, py = table.create(n), table.create(n)
	for k = 1, n do
		px[k], py[k] = ux[k] * size, uy[k] * size
	end
	return SeamGeom.outlineOk(px, py, VALID_RULES, if small and kind == "star" then Trace.STAR_GAP else nil)
end

-- Rev 161f: a placed shape keeps the layout rules at its size, or takes its outline redrawn (`redraw`)
-- at the first of FALLBACKS that keeps them: as placed where its box stays inside the placed one or
-- `room` (its box in the metric -> whether the face and the other shapes leave room) allows it, else
-- shrunk into the placed box (the same centre, never under its kind's floor). Changes `spec` in place;
-- false when none does (the shape is left out; never seen offline: a plain outline keeps the rules from
-- its floor up, rev 161).
function SeamShapes.settle(spec: Spec, redraw: Redraw?, small: boolean?, room: ((Box) -> boolean)?): boolean
	if SeamShapes.valid(spec.kind, spec.ux, spec.uy, spec.r, small) then
		return true
	end
	if not redraw then
		return false
	end
	local x0, y0, x1, y1 = SeamShapes.bounds(spec.ux, spec.uy)
	local least = SeamShapes.least(spec.kind, small)
	local mx, my = spec.cx * spec.kx, spec.cy * spec.ky
	for _, f in SeamShapes.FALLBACKS do
		local xs, ys = redraw(f)
		local a0, b0, a1, b1 = SeamShapes.bounds(xs, ys)
		-- the outline spans both sides of its centre (every kind does), so each ratio is positive
		local c = math.min(1, x0 / a0, x1 / a1, y0 / b0, y1 / b1)
		local r = spec.r
		if
			c < 1 and not (room and room({ x0 = mx + a0 * r, y0 = my + b0 * r, x1 = mx + a1 * r, y1 = my + b1 * r }))
		then
			r *= c
		end
		if r >= least - 1e-12 and SeamShapes.valid(spec.kind, xs, ys, r, small) then
			spec.ux, spec.uy, spec.r = xs, ys, r
			return true
		end
	end
	return false
end

-- The smallest size of a kind (metric units per outline unit): SHAPE_SMALL[1], or its SHAPE_MIN
-- (its far arms keep SEAM_GAP), a small star (`small`, rev 161d) STAR_SMALL[1] (they keep STAR_GAP).
function SeamShapes.least(kind: string, small: boolean?): number
	if small and kind == "star" then
		return Trace.STAR_SMALL[1]
	end
	return math.max(Trace.SHAPE_SMALL[1], Trace.SHAPE_MIN[kind] or 0)
end

-- The sizes a shape of `kind` is drawn in (metric units per outline unit): a cluster's (`cluster`)
-- SHAPE_SMALL, a small star's STAR_SMALL (rev 161d); a big set's first shape SHAPE_BIG, a second one
-- from SHAPE_SMALL[1] up to SHAPE_BIG[1] (`second`).
function SeamShapes.sizes(kind: string, cluster: boolean, second: boolean?): { number }
	if cluster then
		return if kind == "star" then Trace.STAR_SMALL else Trace.SHAPE_SMALL
	end
	return if second then { Trace.SHAPE_SMALL[1], Trace.SHAPE_BIG[1] } else Trace.SHAPE_BIG
end

-- Rev 161d: the gap a shape's own far parts keep (SeamGeom.audit `selfGaps`): a star's Trace.STAR_GAP
-- (its arms; only inside the star), nil for every other kind (the layout's SEAM_GAP).
function SeamShapes.selfGap(spec: Spec?): number?
	return if spec and spec.kind == "star" then Trace.STAR_GAP else nil
end

-- The self gaps of a layer's seams by index (SeamGeom.audit `selfGaps`; lines and other kinds: none).
function SeamShapes.selfGaps(seams: { Seam }): { [number]: number }
	local out: { [number]: number } = {}
	for i, seam in seams do
		local g = SeamShapes.selfGap(seam.shape)
		if g then
			out[i] = g
		end
	end
	return out
end

-- The outline's bounding box (outline units).
function SeamShapes.bounds(ux: { number }, uy: { number }): (number, number, number, number)
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for k = 1, #ux do
		x0, x1 = math.min(x0, ux[k]), math.max(x1, ux[k])
		y0, y1 = math.min(y0, uy[k]), math.max(y1, uy[k])
	end
	return x0, y0, x1, y1
end

-- A shape's box in the layout metric.
function SeamShapes.box(spec: Spec): Box
	local x0, y0, x1, y1 = SeamShapes.bounds(spec.ux, spec.uy)
	local mx, my = spec.cx * spec.kx, spec.cy * spec.ky
	return { x0 = mx + x0 * spec.r, y0 = my + y0 * spec.r, x1 = mx + x1 * spec.r, y1 = my + y1 * spec.r }
end

-- The clear distance between two boxes (0 when they touch or overlap).
function SeamShapes.boxGap(a: Box, b: Box): number
	local dx = math.max(0, a.x0 - b.x1, b.x0 - a.x1)
	local dy = math.max(0, a.y0 - b.y1, b.y0 - a.y1)
	return math.sqrt(dx * dx + dy * dy)
end

-- A shape's path (face units) on a face of scale (sx, sy) (default: the metric it was placed in): its
-- outline scaled by the same screen size on both axes, the largest its box allows there,
-- r x min(sx / kx, sy / ky). Closed: the last point is the first (the same Vector2).
function SeamShapes.points(spec: Spec, sx: number?, sy: number?): { Vector2 }
	local fx, fy = sx or spec.kx, sy or spec.ky
	local size = spec.r * math.min(fx / spec.kx, fy / spec.ky)
	local ux, uy = spec.ux, spec.uy
	local out = table.create(#ux)
	for k = 1, #ux - 1 do
		out[k] = Vector2.new(spec.cx + size * ux[k] / fx, spec.cy + size * uy[k] / fy)
	end
	out[#ux] = out[1]
	return out
end

-- A layer's crack set from one draw of `rng` (always one): Config/Trace SHAPE_MIX for the zone (or
-- `default`), the shape regimes x SHAPE_RARITY[tier].
function SeamShapes.regime(rng: Random, zone: string?, tier: number): string
	local x = rng:NextNumber()
	local forced = SeamShapes.force.regime
	if forced then
		return forced
	end
	local mix = (zone and Trace.SHAPE_MIX[zone]) or Trace.SHAPE_MIX.default
	local tilt = Trace.SHAPE_RARITY[tier] or 1
	local wl, wb, wc = mix.lines, mix.big * tilt, mix.cluster * tilt
	local sum = wl + wb + wc
	if sum <= 0 then
		return "lines"
	end
	x *= sum
	if x < wl then
		return "lines"
	elseif x < wl + wb then
		return "big"
	end
	return "cluster"
end

-- A shape's kind for a regime (Config/Trace SHAPE_KINDS), one draw.
function SeamShapes.kind(rng: Random, regime: string, zone: string?): string
	local x = rng:NextNumber()
	local forced = SeamShapes.force.kind
	if forced then
		return forced
	end
	local pool = if zone then pools[zone] else nil
	local w = (pool and pool[regime]) or Trace.SHAPE_KINDS[regime] or Trace.SHAPE_KINDS.big
	local sum = 0
	for _, k in SeamShapes.KINDS do
		sum += w[k] or 0
	end
	x *= sum
	for _, k in SeamShapes.KINDS do
		x -= w[k] or 0
		if x < 0 then
			return k
		end
	end
	return SeamShapes.KINDS[1]
end

-- How many shapes a shape layer wants: a cluster about its planned line / CLUSTER_PER small shapes
-- (Trace.SHAPE_CLUSTER), a big set two when its line is at least SHAPE_SECOND, else one. A count
-- override layer (`count` lines, Core Ice) converts at most OVERRIDE_CLUSTER (cluster) or one (big).
function SeamShapes.count(regime: string, line: number, count: number?): number
	if count then
		return math.min(count, if regime == "cluster" then SeamShapes.OVERRIDE_CLUSTER else 1)
	end
	if regime == "cluster" then
		local lo, hi = Trace.SHAPE_CLUSTER[1], Trace.SHAPE_CLUSTER[2]
		return math.clamp(math.floor(line / SeamShapes.CLUSTER_PER + 0.5), lo, hi)
	end
	return if line >= Trace.SHAPE_SECOND then 2 else 1
end

-- One placement of a shape layer's shapes (see the top): shape i of kind `kinds[i]` (drawn once per layer by
-- `place`, so a kind that fits less often is not swapped for one that fits more: the weights hold). Each is
-- tried at TRIES centres (sizes and rotations drawn per try); one that fits nowhere is left out.
local function attempt(
	rng: Random,
	regime: string,
	kinds: { string },
	rules: SeamGeom.Rules,
	redraws: { [Spec]: Redraw }
): { Spec }
	local kx, ky = rules.kx, rules.ky
	local hx, hy = rules.half * kx, rules.half * ky
	local cluster = regime == "cluster"
	local specs: { Spec } = {}
	local boxes: { Box } = {}
	for i, want in kinds do
		local kind, ux, uy = want, {}, {}
		local x0, y0, x1, y1, rmax, least, cap = 0, 0, 0, 0, 0, 0, 0
		-- rev 161d: a cluster's star is a small star (blunter, STAR_SMALL, its arms STAR_GAP apart)
		local small = cluster and kind == "star"
		local range = SeamShapes.sizes(kind, cluster, i > 1)
		local lo = range[1]
		local pick: Spec?, pickBox: Box?, pickNear = nil, nil, math.huge
		local redraw: Redraw?, pickRedraw: Redraw? = nil, nil
		for try = 1, SeamShapes.TRIES do
			if try % SeamShapes.OUTLINE_TRIES == 1 then
				-- a new outline (proportions, rotation) every OUTLINE_TRIES centres
				ux, uy, redraw = SeamShapes.unit(kind, rng, small)
				x0, y0, x1, y1 = SeamShapes.bounds(ux, uy)
				rmax = math.min(2 * hx / (x1 - x0), 2 * hy / (y1 - y0)) -- the largest box the face holds
				least = SeamShapes.least(kind, small)
				-- a big shape spans at most SHAPE_FILL of the face (one filling it read as a frame round the
				-- block, offline review 2026-12-09), never under its kind's floor
				cap = math.max(Trace.SHAPE_FILL * rmax, math.min(least, rmax))
				lo = math.min(math.max(range[1], least), range[2])
			end
			local r = lo + (range[2] - lo) * rng:NextNumber()
			if not cluster then
				r = math.min(r, cap) -- a big shape shrinks to the face, never under its kind's floor
			end
			local px, py = rng:NextNumber(), rng:NextNumber()
			if r < least or r > rmax + 1e-12 then
				continue
			end
			-- the centre: its box inside the face
			local lox, hix = -hx - x0 * r, hx - x1 * r
			local loy, hiy = -hy - y0 * r, hy - y1 * r
			local mx, my = lox + (hix - lox) * px, loy + (hiy - loy) * py
			local box: Box = { x0 = mx + x0 * r, y0 = my + y0 * r, x1 = mx + x1 * r, y1 = my + y1 * r }
			local near = math.huge
			for _, b in boxes do
				near = math.min(near, SeamShapes.boxGap(box, b))
			end
			if near < rules.gap + MARGIN then
				continue
			end
			-- big shapes: the first centre that fits; a cluster's: the one nearest the shapes placed, of
			-- all TRIES (a bunch, leaving the face room for more)
			if not cluster or #boxes == 0 then
				pick, pickBox =
					{ kind = kind, cx = mx / kx, cy = my / ky, r = r, ux = ux, uy = uy, kx = kx, ky = ky }, box
				pickRedraw = redraw
				break
			elseif near < pickNear then
				pickNear = near
				pick, pickBox =
					{ kind = kind, cx = mx / kx, cy = my / ky, r = r, ux = ux, uy = uy, kx = kx, ky = ky }, box
				pickRedraw = redraw
			end
		end
		if pick and pickBox then
			table.insert(specs, pick)
			table.insert(boxes, pickBox)
			if pickRedraw then
				redraws[pick] = pickRedraw
			end
		end
	end
	return specs
end

-- A shape layer's shapes (`regime` "big" or "cluster"; `line`: the layer's planned line, face units;
-- `count`: a count override layer's line count; `least`: the fewest shapes the layer takes, a block's
-- only layer on a block that may be a shell: 2, for its two stages) on a face under `rules`
-- (IceLogic.seamRules: the zone's metric, gap and margin). Placed again (LAYER_TRIES) while fewer fit
-- than wanted; the most that fit is kept. nil when too few fit (a cluster under CLUSTER_MIN, a big set
-- none, fewer than `least`): the caller falls back.
function SeamShapes.place(
	rng: Random,
	regime: string,
	line: number,
	rules: SeamGeom.Rules,
	count: number?,
	least: number?,
	zone: string?,
	forcedKind: string?
): { Spec }?
	local floor = if count then 1 else least or 1
	-- A rare layer gets one guaranteed silhouette, independent of line budget.
	local want = if forcedKind then floor else math.max(SeamShapes.count(regime, line, count), floor)
	-- the kinds, drawn once: independently per outline, including small shapes
	local kinds = { forcedKind or SeamShapes.kind(rng, regime, zone) }
	for i = 2, want do
		kinds[i] = SeamShapes.kind(rng, regime, zone)
	end
	local best: { Spec } = {}
	local redraws: { [Spec]: Redraw } = {}
	for _ = 1, SeamShapes.LAYER_TRIES do
		local specs = attempt(rng, regime, kinds, rules, redraws)
		if #specs > #best then
			best = specs
		end
		if #best >= want then
			break
		end
	end
	-- rev 161f: each placed shape keeps the layout rules at its size (`settle`): a redrawn outline stays
	-- on the face and SEAM_GAP (its boxes) from the other shapes
	local hx, hy = rules.half * rules.kx, rules.half * rules.ky
	local kept: { Spec } = {}
	for i, spec in best do
		local function room(b: Box): boolean
			if b.x0 < -hx or b.x1 > hx or b.y0 < -hy or b.y1 > hy then
				return false
			end
			for j, o in best do
				if j ~= i and SeamShapes.boxGap(b, SeamShapes.box(o)) < rules.gap + MARGIN then
					return false
				end
			end
			return true
		end
		if SeamShapes.settle(spec, redraws[spec], regime == "cluster" and spec.kind == "star", room) then
			table.insert(kept, spec)
		end
	end
	best = kept

	local fewest = if regime == "cluster" and not count
		then math.max(math.min(want, SeamShapes.CLUSTER_MIN), floor)
		else floor
	return if #best >= fewest then best else nil
end

return SeamShapes
