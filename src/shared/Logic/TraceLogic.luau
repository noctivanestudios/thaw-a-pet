--!strict
-- Thaw melt rules (GAME_SPEC R3, R4; spec rev 69, docs/notes/TRACE-REWORK.md). One implementation for
-- the client (BeamController feeds every beam sample to `sample`) and the server (Systems/Ice replays
-- the same samples with `replay`), so the client never shows a melt the server would not make.
--
-- Rev 69 (owner 2026-12-04: "it must thaw the line RIGHT WHERE I HOLD, not so that I can just hold the
-- button and it thaws by itself"; "the width of a line is how long you have to lead over one spot to
-- close it"). Rev 66's traced front and heat front are gone. Every seam is cut into melt samples
-- (Config/Trace SAMPLE apart, each 0..1). While the beam point lies on a drawn line (within `contact`
-- of it), the samples within SPOT of the beam's nearest point on that line melt by dt / `need`, where
-- `need` is the seconds of contact one spot needs (its width at the player's heat). Nothing melts
-- anywhere else: a still beam melts its spot and stops there, a beam beside the line melts nothing,
-- and a gap left by moving too fast stays open until the beam comes back.
--
-- The stretch between two beam samples is swept (STEP), so a stroke counts the line it crossed and
-- the time is shared along it. Every sample closes only under its own spot. All maths is in plain numbers (no Vector2 arithmetic), so the client and
-- the server compute identical melts from the same samples.

local Trace = require(script.Parent.Parent.Config.Trace)
local PowerLogic = require(script.Parent.PowerLogic)
local OverheatLogic = require(script.Parent.OverheatLogic)

local TraceLogic = {}

local SeamShapes = require(script.Parent.SeamShapes)
export type Seam = SeamShapes.Seam -- spec rev 161: `shape` on a closed shape seam (the melt reads only the points)

-- One seam as the melt sees it: points in screen-consistent units, its samples and their melt.
export type Line = {
	xs: { number },
	ys: { number },
	cum: { number }, -- arc length at each point (screen-consistent units)
	length: number,
	h: number, -- arc length per sample
	melt: { number }, -- per sample 0..1
	pend: { number }, -- per sample: warm-up contact held for it (seconds), melted once the line is warm
	open: number, -- samples still below Trace.CLOSED
	-- spec rev 161 (crack shapes): the seam is a closed path (its last point is its first). Its samples
	-- run round the loop: the spot, a swept stroke and the finish reach across the join, and it has no
	-- ends (no end boost, no tips)
	closed: boolean,
	x0: number, -- bounding box
	y0: number,
	x1: number,
	y1: number,
}

export type State = {
	layers: { { Line } },
	lens: { number }, -- each layer's total line length (screen-consistent units; rev 105 `layerDwell`)
	layer: number, -- the layer being melted (later layers wait; earlier ones are closed)
	sx: number, -- face units to screen-consistent units (faceScale)
	sy: number,
	need: number, -- seconds of contact one spot needs
	contact: number, -- contact half-width (screen-consistent units)
	twin: boolean, -- Twin Beam: a second spot at the same share of the next open line
	-- ZON-09 rite block (R34, rev 92): only the first `lit` open lines of the current layer, in layout
	-- order, take the beam; a beam on a later (dim) line is on no line. 0: every line takes it.
	lit: number,
	lastX: number?, -- the last beam sample (screen-consistent units); nil after a lift
	lastY: number?,
	-- the contact warm-up (Config/Trace WARMUP; INSTANT_WARMUP on an instant layer, rev 121, `warmup`):
	-- the line it is gathered on (0: none) and the seconds gathered (0..warm-up + WARM_HOLD); the line
	-- melts from the warm-up
	onK: number,
	onFor: number,
	-- seconds of beam time off every line since the beam was last on one, and the part of them that
	-- drains nothing (rev 105, Config/Trace SLIP_GRACE: the warm-up gathered when the slip began, at
	-- most SLIP_GRACE)
	offFor: number,
	slip: number,
	-- spec rev 149 (R42): seconds of the miss under way (off every line or on cleared ice) since the beam
	-- was last on an open spot of a line, and the part of them inside rev 105's slip grace (`missFree`):
	-- one grace per miss however it moves between cleared ice and bare ice. Off every line alone they
	-- equal `offFor` and `slip` (the meter's grace before rev 149).
	missFor: number,
	missSlip: number,
	held: boolean, -- some line's `pend` holds warm-up contact
	heldLayer: number, -- the layer whose lines hold it (only the current layer gathers warm-up contact)
	-- seconds of beam time left in which the layer that just appeared melts nothing (Config/Trace
	-- BURST_GRACE; 0: none). A lift or a landing ends it.
	grace: number,
	-- feedback for the caller (the client draws from these; the server ignores them)
	-- the line the beam last touched in the current layer (0: none); rev 149: also a closed line or a
	-- closed stretch the beam is on (cleared ice), which takes no beam (`meltAt`)
	hit: number,
	hitS: number, -- arc position of that contact
	warming: boolean, -- the beam gathered warm-up contact on an open spot since the caller last cleared it
	melting: boolean, -- some sample melted since the caller last cleared it
	melted: number, -- arc length melted since the caller last cleared it (crackles)
	dirty: { [Line]: boolean }, -- lines whose melt changed since the caller last cleared it
	burst: number, -- layers closed since the caller last cleared it (the layer burst)
	-- Co-thaw (R31, R12; spec rev 93, Logic/CoThawLogic): lines another player advanced in the last
	-- CoThawLogic.LOCK seconds. The beam is on none of them for this state: they take no melt, warm-up,
	-- Twin Beam spill or finish. nil on blocks without helpers; on the server set only while a report
	-- replays. Spec rev 161b (F-g): on the client, the lines the last traceSync said others hold, until
	-- their hold ends (`setHeld`); the client draws them faint (`held`).
	blocked: { [Line]: boolean }?,
	-- OVH-01 / OVH-04 (spec rev 106, rev 114; Logic/OverheatLogic): the attempt's tool and power mode
	-- (`setTool`, `setMode`). Without a tool: no meter, Normal, every line needed, the fair band.
	tool: OverheatLogic.Tool?,
	meter: OverheatLogic.Meter?, -- nil when the attempt cannot overheat (OverheatLogic.canFail)
	mode: string, -- the power mode of the samples now (PowerLogic.Mode)
	base: number, -- seconds per spot in Normal; `need` is it in the mode (PowerLogic.scaleNeed)
	speed: number, -- the R14 speed factor `base` was computed at (the mode's melt stays inside x40)
	fac: number, -- the mode's overheat factor x (1 - Cooling)
	cmult: number, -- the mode's corridor multiplier (the caller widens `contact`)
	burstAt: number, -- share of a layer's line length that bursts it (1: every sample)
	pure: { boolean }, -- per layer: every sample that melted it so far melted in a burst mode

	odLast: boolean, -- the last layer completed in solo Overdrive: Systems/Power.burst at the crack
	moving: boolean, -- the step being melted moves at least OverheatLogic.MOVING units/s
	gain: number, -- line length melted so far (never cleared; the meter's tracing credit)
}

-- Face units are not square (the face spans 4 units across and 4 up, whatever its shape); the focus
-- camera frames a block by its larger side, so a distance on screen is the same fraction of that side
-- on every block. Multiplying a face-unit offset by this scale gives those screen-consistent units (the
-- larger side spans 4 of them). A square face gives (1, 1).
function TraceLogic.faceScale(width: number, height: number): Vector2
	local m = math.max(width, height, 1e-6)
	return Vector2.new(width / m, height / m)
end

-- Nearest point on the seam to `p`, searched only between arc lengths [from, to]. Returns (arc length
-- of the nearest point, distance, segment index); the distance is in screen-consistent units when
-- `scale` is given (`faceScale`), else in face units. Arc lengths stay in face units.
function TraceLogic.project(seam: Seam, p: Vector2, from: number, to: number, scale: Vector2?): (number, number, number)
	local bestS, bestD, bestI = from, math.huge, 2
	local pts, cum = seam.points, seam.cum
	local k = scale or Vector2.one
	local pk = p * k
	for i = 2, #pts do
		local s0, s1 = cum[i - 1], cum[i]
		if s1 >= from and s0 <= to then
			local a, b = pts[i - 1] * k, pts[i] * k
			local ab = b - a
			local len = s1 - s0
			local abLen2 = ab:Dot(ab)
			local t = if abLen2 > 0 then math.clamp((pk - a):Dot(ab) / abLen2, 0, 1) else 0
			local tMin = if len > 0 then math.clamp((from - s0) / len, 0, 1) else 0
			local tMax = if len > 0 then math.clamp((to - s0) / len, 0, 1) else 1
			t = math.clamp(t, tMin, tMax)
			local q = a + ab * t
			local d = (pk - q).Magnitude
			if d < bestD then
				bestD = d
				bestS = s0 + len * t
				bestI = i
			end
		end
	end
	return bestS, bestD, bestI
end

-- Point on the seam at arc length s (face units).
function TraceLogic.pointAt(seam: Seam, s: number): Vector2
	local pts, cum = seam.points, seam.cum
	if s <= 0 then
		return pts[1]
	end
	for i = 2, #pts do
		if s <= cum[i] then
			local len = cum[i] - cum[i - 1]
			local t = if len > 0 then (s - cum[i - 1]) / len else 0
			return pts[i - 1]:Lerp(pts[i], t)
		end
	end
	return pts[#pts]
end

-- A line from a seam (face units) at `scale`, its samples melted to `initial` from its first end.
function TraceLogic.line(seam: Seam, sx: number, sy: number, initial: number?): Line
	local xs, ys, cum = {}, {}, {}
	local total = 0
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for k, p in seam.points do
		local x, y = p.X * sx, p.Y * sy
		if k > 1 then
			local dx, dy = x - xs[k - 1], y - ys[k - 1]
			total += math.sqrt(dx * dx + dy * dy)
		end
		xs[k], ys[k], cum[k] = x, y, total
		x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
	end
	local n = math.max(1, math.floor(total / Trace.SAMPLE + 0.5))
	local melt = table.create(n, 0)
	local open = n
	local share = math.clamp(initial or 0, 0, 1)
	if share > 0 then
		-- samples whose centre lies within the first `share` of the line
		local upTo = math.floor(share * n + 1e-9)
		for j = 1, math.min(upTo, n) do
			melt[j] = 1
			open -= 1
		end
	end
	local last = #xs
	return {
		xs = xs,
		ys = ys,
		cum = cum,
		length = total,
		h = total / n,
		melt = melt,
		pend = table.create(n, 0),
		open = open,
		closed = last >= 4 and xs[1] == xs[last] and ys[1] == ys[last],
		x0 = x0,
		y0 = y0,
		x1 = x1,
		y1 = y1,
	}
end

-- Total line length of seams (face units) at a face scale, in screen-consistent units.
function TraceLogic.screenLength(seams: { Seam }, scale: Vector2): number
	local sx, sy = scale.X, scale.Y
	local total = 0
	for _, seam in seams do
		local pts = seam.points
		for k = 2, #pts do
			local dx, dy = (pts[k].X - pts[k - 1].X) * sx, (pts[k].Y - pts[k - 1].Y) * sy
			total += math.sqrt(dx * dx + dy * dy)
		end
	end
	return total
end

-- The melt state of a reservation: every layer's seams (face units), the face scale, the seconds of
-- contact a spot needs and the contact half-width. `initial` melts that share of every seam.
function TraceLogic.state(
	layers: { { Seam } },
	scale: Vector2,
	need: number,
	contact: number,
	twin: boolean?,
	initial: number?
): State
	local sx, sy = scale.X, scale.Y
	local out: { { Line } } = {}
	local lens: { number } = {}
	for i, seams in layers do
		local lines = {}
		local len = 0
		for k, seam in seams do
			lines[k] = TraceLogic.line(seam, sx, sy, initial)
			len += lines[k].length
		end
		out[i] = lines
		lens[i] = len
	end
	local pure: { boolean } = table.create(#out, true)
	local s: State = {
		layers = out,
		lens = lens,
		layer = 1,
		sx = sx,
		sy = sy,
		need = math.max(need, 1e-6),
		contact = contact,
		twin = twin == true,
		lit = 0,
		lastX = nil,
		lastY = nil,
		onK = 0,
		onFor = 0,
		offFor = 0,
		slip = 0,
		missFor = 0,
		missSlip = 0,
		held = false,
		heldLayer = 0,
		grace = 0,
		hit = 0,
		hitS = 0,
		warming = false,
		melting = false,
		melted = 0,
		dirty = {},
		burst = 0,
		tool = nil,
		meter = nil,
		mode = PowerLogic.DEFAULT,
		base = math.max(need, 1e-6),
		speed = 1,
		fac = 1,
		cmult = 1,
		burstAt = 1,
		pure = pure,

		odLast = false,
		moving = false,
		gain = 0,
	}
	TraceLogic.settle(s)
	return s
end

-- OVH-02 (R43, rev 109): the power mode of the samples from here on (any time, also mid-attempt): the
-- seconds per spot (the Normal `base` at the mode's melt, inside the x40 cap), the overheat factor, the
-- corridor multiplier (the caller applies it to `contact`: TraceLogic.corridor / serverCorridor) and the
-- burst share. An unknown mode is Normal.
function TraceLogic.setMode(s: State, mode: any)
	-- spec rev 157: Normal on no-fail ice (OverheatLogic.modeFor), whatever mode the player chose
	local id: string = OverheatLogic.modeFor(s.tool, mode)
	local n = OverheatLogic.mode(s.tool, id)
	s.mode = id
	s.need = math.max(PowerLogic.scaleNeed(s.base, s.speed, id), 1e-6)
	s.fac = n.overheat
	s.cmult = n.corridor
	s.burstAt = n.burst
end

-- Core and Great Ice change the cost of future contact. Keep the work
-- already under the beam as the same fraction of each touched sample.
-- Warm-up duration stays in wall seconds. Nothing is committed here.
function TraceLogic.rescaleEvent(s: State, ratio: number)
	local previous = s.need
	s.base = math.max(s.base * ratio, 1e-6)
	TraceLogic.setMode(s, s.mode)
	if s.held then
		local scale = s.need / previous
		for _, line in s.layers[s.heldLayer] do
			for j, seconds in line.pend do
				if seconds > 0 then
					line.pend[j] = seconds * scale
				end
			end
		end
	end
end

-- OVH-01 (R42, R44, R45): the attempt's tool (fixed at its start; OverheatLogic.tool) and the R14 speed
-- factor the state's seconds per spot were computed at. A fresh meter when the tool has one.
function TraceLogic.setTool(s: State, tool: OverheatLogic.Tool?, speed: number?)
	s.tool = tool
	s.speed = if type(speed) == "number" and speed > 0 and speed < math.huge then speed else 1
	s.meter = OverheatLogic.meter(tool)
	TraceLogic.setMode(s, s.mode)
end

-- The tool's band (R45): "fair" without a tool.
function TraceLogic.band(s: State): string
	local t = s.tool
	return if t then t.band else "fair"
end

local function layerOpen(lines: { Line }): boolean
	for _, l in lines do
		if l.open > 0 then
			return true
		end
	end
	return false
end

-- ZON-09 (R34, rev 92): a rite block lights `n` lines at a time (IceLogic.riteLit: one per working
-- beam, at least 1); 0 turns the rule off. The client and the server set the same before any sample.
function TraceLogic.setLit(s: State, n: number)
	s.lit = if n == n and n > 0 then math.max(1, math.floor(n)) else 0
end

-- The dim lines of a layer on a rite block (open, after the first `lit` open lines in layout order):
-- dim[k] is true for line k. nil when every line takes the beam (not a rite block).
local function dimOf(s: State, lines: { Line }): { boolean }?
	if s.lit <= 0 then
		return nil
	end
	local out, open = table.create(#lines, false), 0
	for k, l in lines do
		if l.open > 0 then
			open += 1
			out[k] = open > s.lit
		end
	end
	return out
end

-- Whether line k of the current layer is dim (a rite block's unlit open line; the client draws it so).
function TraceLogic.dim(s: State, k: number): boolean
	local dim = dimOf(s, s.layers[s.layer] or {})
	return dim ~= nil and dim[k] == true
end

-- Spec rev 161b (F-g, co-thaw and Core Ice): the client's copy of the server's line holds. `ks` are the
-- current layer's lines another player holds now (CoThawLogic.heldAt); they become `blocked`, so the
-- prediction melts nothing on them, exactly as the server's replay. A line whose hold starts or ends is
-- marked changed (`dirty`: the client draws it again). Returns whether any changed.
function TraceLogic.setHeld(s: State, ks: { number }): boolean
	local lines: { Line } = s.layers[s.layer] or {}
	local want: { [Line]: boolean }? = nil
	for _, k in ks do
		local l = lines[k]
		if l then
			local set = want or {}
			want = set
			set[l] = true
		end
	end
	local was = s.blocked
	local changed = false
	if was then
		for l in was do
			if not (want and want[l]) then
				s.dirty[l] = true
				changed = true
			end
		end
	end
	if want then
		for l in want do
			if not (was and was[l]) then
				s.dirty[l] = true
				changed = true
			end
		end
	end
	s.blocked = want
	return changed
end

-- Spec rev 161b: whether line k of the current layer is held by another player (`blocked`): open, and
-- the client draws it faint like a rite's unlit line (its beam does nothing there).
function TraceLogic.held(s: State, k: number): boolean
	local l = (s.layers[s.layer] or {})[k]
	return l ~= nil and l.open > 0 and s.blocked ~= nil and s.blocked[l] == true
end

-- Drops the warm-up contact held. Only the layer that gathered it holds any (Codex verification audit
-- 2026-12-05 N5: every sample of every layer was cleared on each break, on the client and in the
-- server's replay, so alternating short contacts on deep ice swept the whole block each time).
local function dropHeld(s: State)
	if s.held then
		local lines: { Line } = s.layers[s.heldLayer] or {}
		for _, l in lines do
			local pend = l.pend
			for j = 1, #pend do
				pend[j] = 0
			end
			s.dirty[l] = true -- rev 125: the glow of the dropped contact cools (BeamController)
		end
		s.held = false
	end
end

-- A break in the contact: the warm-up starts again and what it held is dropped.
local function breakContact(s: State)
	s.onK, s.onFor, s.offFor, s.slip = 0, 0, 0, 0
	dropHeld(s)
end

-- Line numbers and arc coordinates are local to one layer. A teammate
-- can burst it without a local input to refresh the dwell cue.
local function advanceLayer(s: State)
	s.layer += 1
	s.burst += 1
	s.hit, s.hitS = 0, 0
	breakContact(s)
end

-- The current layer closed under the beam: it bursts and the next one appears. The warm-up starts again
-- and the new layer melts nothing for BURST_GRACE of beam time (a drag that carries on over it is not
-- a trace of it; round 4, Config/Trace BURST_GRACE).
local function nextLayer(s: State)
	advanceLayer(s)
	s.grace = Trace.BURST_GRACE
end

-- Moves past closed layers (initial progress or a re-sync can close one without a melt); the warm-up
-- of a closed layer does not carry over.
function TraceLogic.settle(s: State)
	while s.layer < #s.layers and not layerOpen(s.layers[s.layer]) do
		advanceLayer(s)
	end
end

function TraceLogic.complete(s: State): boolean
	return s.layer >= #s.layers and not layerOpen(s.layers[#s.layers])
end

-- R45 shows the cracks but asks for one press anywhere on the face.
function TraceLogic.shatterReady(s: State): boolean
	return TraceLogic.band(s) == "shatter" and not TraceLogic.complete(s)
end

-- Whether line k of the current layer is closed.
function TraceLogic.lineClosed(l: Line): boolean
	return l.open <= 0
end

-- The highest share a block that is not melted out reports.
TraceLogic.OPEN_MAX = 1 - 1e-9

-- Share of the block's lines melted (every layer), 0..1: exactly 1 once every line is closed, else
-- below 1. A sum of sample lengths drifts from the line length (13 closed samples of a 1.01 line
-- summed to 1.0000000000000002), and the server refuses a share over 1 ("args", the whole report
-- with it) and re-syncs a finished client only when its share is 1 (Codex audit 2026-12-04 #3).
function TraceLogic.progress(s: State): number
	if TraceLogic.complete(s) then
		return 1
	end
	local done, total = 0, 0
	for _, lines in s.layers do
		for _, l in lines do
			for _, m in l.melt do
				done += math.min(m, 1) * l.h
			end
			total += l.length
		end
	end
	return if total > 0 then math.clamp(done / total, 0, TraceLogic.OPEN_MAX) else 0
end

-- Whether a client's melted share `progress` (sent with a report) has drifted from the server's melt
-- `s`: more than Trace.SYNC_GAP apart, or finished while the server's is not. Systems/Ice then counts a
-- `drift` and sends its melt back (traceSync).
function TraceLogic.drifted(s: State, progress: number): boolean
	return math.abs(TraceLogic.progress(s) - progress) > Trace.SYNC_GAP
		or (progress >= 1 and not TraceLogic.complete(s))
end

-- The samples of `l` whose centres lie within `reach` of the arc stretch [a0, a1]: (lo, hi), sample
-- indices before `wrap`. On an open line they are clamped to 1..#melt; on a closed one (spec rev 161)
-- they run on past either end round the loop, at most #melt of them.
local function range(l: Line, a0: number, a1: number, reach: number): (number, number)
	local h, n = l.h, #l.melt
	local lo = math.ceil((a0 - reach) / h + 0.5 - 1e-9)
	local hi = math.floor((a1 + reach) / h + 0.5 + 1e-9)
	if l.closed then
		return lo, math.min(hi, lo + n - 1)
	end
	return math.max(1, lo), math.min(n, hi)
end
TraceLogic.range = range

-- Sample index j of `range` on line l: itself on an open line, round the loop on a closed one.
local function wrap(l: Line, j: number): number
	if l.closed then
		return (j - 1) % #l.melt + 1
	end
	return j
end
TraceLogic.wrap = wrap

-- Whether any sample of `l` within SPOT of arc position `at` is still open.
local function spotOpen(l: Line, at: number): boolean
	local lo, hi = range(l, at, at, Trace.SPOT)
	for j = lo, hi do
		if l.melt[wrap(l, j)] < Trace.CLOSED then
			return true
		end
	end
	return false
end

-- The dwell of layer `layer` (default: the current one; seconds, spec rev 105): what one steady pass
-- over all its lines at the closing pace takes, the seconds per spot x its line length / the spot's
-- width (2 SPOT). The owner's "segment at that depth": a layer is what the ice shows at one depth.
function TraceLogic.layerDwell(s: State, layer: number?): number
	return s.need * (s.lens[layer or s.layer] or 0) / (2 * Trace.SPOT)
end

-- After the short contact warm-up, only samples within the swept spot close on contact.
-- Brittle seams keep this rule even on long layers. A tap never clears the entire line.
-- The melt only ever touches the current layer's lines. Rev 136 (R45): only on weak ice, the attempt's
-- tool at P >= OverheatLogic.INSTANT_FROM (or Core Ice; `Tool.weak`). Review 2026-12-08 (low 5): a state
-- without a tool fails closed (no instant layer), so a melt that missed its setTool never pops a layer;
-- offline probes that want rev 105's instant layers give their state a weak tool.
local function instantNow(s: State, layer: number?): boolean
	local tool = s.tool
	if not tool or not tool.weak then
		return false
	end
	return tool.band == "brittle" or TraceLogic.layerDwell(s, layer) < Trace.INSTANT_SECONDS
end
TraceLogic.instant = instantNow

-- The contact a line of the current layer gathers before it melts (spec rev 121): Config/Trace WARMUP,
-- or INSTANT_WARMUP on an instant layer (rev 105 had none there, so every crossing, the click that
-- entered focus and a carried drag opened the spot they touched: "cracks appear with gaps").
local function warmupOf(s: State): number
	return if instantNow(s) then Trace.INSTANT_WARMUP else Trace.WARMUP
end
TraceLogic.warmup = warmupOf

-- Squared distance from (x, y) to l, the nearest arc position, and the segment's end index. math.huge
-- when (x, y) lies outside l's bounding box grown by `c` (it cannot be within `c` of the line).
local function closest(l: Line, x: number, y: number, c: number): (number, number, number)
	if x < l.x0 - c or x > l.x1 + c or y < l.y0 - c or y > l.y1 + c then
		return math.huge, 0, 0
	end
	local xs, ys, cum = l.xs, l.ys, l.cum
	local lineD2, lineS, segment = math.huge, 0, 0
	for i = 2, #xs do
		local ax, ay = xs[i - 1], ys[i - 1]
		local dx, dy = xs[i] - ax, ys[i] - ay
		local len2 = dx * dx + dy * dy
		local t = if len2 > 0 then math.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1) else 0
		local qx, qy = ax + dx * t - x, ay + dy * t - y
		local d2 = qx * qx + qy * qy
		if d2 < lineD2 then
			lineD2 = d2
			segment = i
			lineS = cum[i - 1] + (cum[i] - cum[i - 1]) * t
		end
	end
	return lineD2, lineS, segment
end

-- The line of the current layer the beam at (x, y) is on, within `c`: (line index, arc position of its
-- nearest point, whether that spot is still open, segment) or 0. Where lines meet (a branch's root on its parent)
-- the beam is on every one of them; it melts the nearest whose spot there is still open, so a closed
-- line never hides an open one. A closed line, or a closed stretch of one, is returned with `open`
-- false only when no line there is open (spec rev 149: cleared ice, which takes no beam; `meltAt`).
-- `dim` (a rite block, `dimOf`): those lines are not there for the beam. `skip` (co-thaw, rev 93):
-- lines the beam is never on (State.blocked).
local function nearest(
	lines: { Line },
	x: number,
	y: number,
	c: number,
	dim: { boolean }?,
	skip: { [Line]: boolean }?
): (number, number, boolean, number)
	local best, bestS, bestD2, bestOpen, bestSegment = 0, 0, c * c, false, 0
	for k, l in lines do
		if (dim and dim[k]) or (skip and skip[l]) then
			continue
		end
		local lineD2, lineS, segment = closest(l, x, y, c)
		if lineD2 <= c * c then
			local open = l.open > 0 and spotOpen(l, lineS)
			if (open and not bestOpen) or (open == bestOpen and lineD2 <= bestD2) or best == 0 then
				best, bestS, bestD2, bestOpen = k, lineS, lineD2, open
				bestSegment = segment
			end
		end
	end
	return best, bestS, bestOpen, bestSegment
end

-- Whether (x, y) lies within `c` of line l.
local function within(l: Line, x: number, y: number, c: number): boolean
	if x < l.x0 - c or x > l.x1 + c or y < l.y0 - c or y > l.y1 + c then
		return false
	end
	local xs, ys = l.xs, l.ys
	for i = 2, #xs do
		local ax, ay = xs[i - 1], ys[i - 1]
		local dx, dy = xs[i] - ax, ys[i] - ay
		local len2 = dx * dx + dy * dy
		local t = if len2 > 0 then math.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1) else 0
		local qx, qy = ax + dx * t - x, ay + dy * t - y
		if qx * qx + qy * qy <= c * c then
			return true
		end
	end
	return false
end

-- Melts sample j of `l` by `amount` (a share of its need). Returns whether it changed.
local function meltSample(s: State, l: Line, j: number, amount: number): boolean
	local m = l.melt[j]
	if m >= Trace.CLOSED then
		return false
	end
	local nm = m + amount
	nm = if nm >= Trace.SNAP then 1 else math.min(1, nm)
	l.melt[j] = nm
	s.melted += (nm - m) * l.h
	s.gain += (nm - m) * l.h
	if s.mode ~= "overdrive" or (s.tool and s.tool.shared) then
		s.pure[s.layer] = false
	end
	if nm >= Trace.CLOSED then
		l.open -= 1
	end
	s.dirty[l] = true
	return true
end

-- How much faster sample j of `l` melts under the spot than a sample in the middle of the line (Studio
-- full-matrix QA 2026-12-05, P1: "one steady pass along a line stops at 0.96-0.99; the tip stays open
-- until you hold on it", Legendary and Divine). A sample is under the spot while the beam's arc
-- position lies within SPOT of its centre; in the middle of the line that stretch is 2 SPOT long, but
-- the beam's position never leaves the line, so near an end it is shorter (the first sample: half a
-- sample plus SPOT, two thirds of it). A steady pass at the pace that closes the middle left the end
-- samples at two thirds. They melt faster by the share cut off, so one steady pass gives every sample
-- the same contact: 1 in the middle (exactly, so nothing there changes), up to 2 at the very end.
local function endBoost(l: Line, j: number): number
	if l.closed then
		return 1 -- spec rev 161: a closed shape has no ends, the spot reaches round its join
	end
	local c = (j - 0.5) * l.h
	if c - Trace.SPOT >= 0 and c + Trace.SPOT <= l.length then
		return 1
	end
	local reach = math.min(c + Trace.SPOT, l.length) - math.max(c - Trace.SPOT, 0)
	return math.min(2, 2 * Trace.SPOT / math.max(reach, 1e-6))
end
TraceLogic.endBoost = endBoost

-- `dt` seconds of the beam's spot at arc position `at` of `l`: the samples within SPOT of it melt by
-- dt / need (x `endBoost` near the line's ends), or, while the line warms up (`hold`), keep that
-- contact as warm-up contact. Closed samples take nothing. Returns whether any open sample took it.
-- `half`: half the arc the beam moved over these dt seconds (a swept stroke's step; 0 for a still
-- beam). Each sample takes the share of that stretch during which it lay under the spot. Counting a
-- sample wholly in or wholly out at the step's midpoint gave a steady pass 0.87 to 1.17 x the designed
-- contact per sample, one step more or less of the ~7 a 60 fps frame rate gives (Studio QA
-- 2026-12-05: middle bits left at 0.97 by a pass just under the closing pace).
local function spot(s: State, l: Line, at: number, dt: number, hold: boolean, half: number, travel: number): boolean
	local h = l.h
	local a0, a1 = at, at
	if half > 0 then
		-- spec rev 161: a closed shape's stroke runs on round its join (no end to stop at)
		a0, a1 =
			if l.closed then at - half else math.max(0, at - half),
			if l.closed then at + half else math.min(l.length, at + half)
		if a1 - a0 <= 1e-9 then
			a0, a1 = at, at
		end
	end
	local span = a1 - a0
	local lo, hi = range(l, a0, a1, Trace.SPOT)
	-- rev 105: an instant line closes every open sample the spot touches, unless the stroke is faster
	-- than INSTANT_SPEED (then it melts by its time, as any line does). Rev 121: during its warm-up
	-- (`hold`) such contact is held as a whole spot's worth (`need`), so it opens once the line warms.
	local inst = instantNow(s) and travel <= Trace.INSTANT_SPEED * dt + 1e-9
	local any = false
	for j = lo, hi do
		local share = 1
		if span > 0 then
			local c = (j - 0.5) * h
			share = math.max(0, math.min(a1, c + Trace.SPOT) - math.max(a0, c - Trace.SPOT)) / span
		end
		local wj = wrap(l, j)
		local d = dt * share * endBoost(l, wj)
		if d <= 0 then
			continue
		end
		if hold then
			if l.melt[wj] < Trace.CLOSED then
				l.pend[wj] += if inst then math.max(d, s.need) else d
				s.held = true
				s.heldLayer = s.layer
				s.dirty[l] = true -- rev 125: the client draws warm-up contact as the spot's glow
				any = true
			end
		elseif meltSample(s, l, wj, if inst then 1 else d / s.need) then
			any = true
		end
	end
	return any
end

-- `dt` seconds of the beam at arc position `at` of line k (`half` the projected half-step,
-- `travel` the full distance the pointer moved for the instant speed check), and
-- with Twin Beam (rev 69) at the same share of the next open line when `spill` (rev 149: not from
-- cleared ice, which gives no progress). Returns whether any open sample took it.
local function heat(
	s: State,
	lines: { Line },
	k: number,
	at: number,
	dt: number,
	hold: boolean,
	half: number,
	travel: number,
	spill: boolean
): boolean
	local l = lines[k]
	if not l then
		return false
	end
	local any = spot(s, l, at, dt, hold, half, travel)
	if s.twin and spill then
		local share = if l.length > 0 then at / l.length else 0
		-- a rite block: the second beam takes only another lit line (ZON-09)
		local dim = dimOf(s, lines)
		for step = 1, #lines - 1 do
			local idx = (k - 1 + step) % #lines + 1
			local o = lines[idx]
			if o.open > 0 and not (dim and dim[idx]) and not (s.blocked and s.blocked[o]) then
				local scale = if l.length > 0 then o.length / l.length else 1
				any = spot(s, o, share * o.length, dt, hold, half * scale, travel * scale) or any
				break
			end
		end
	end
	return any
end

-- The line is warm: the warm-up contact held on its spots melts now. Returns whether any sample changed.
local function credit(s: State, lines: { Line }): boolean
	if not s.held then
		return false
	end
	local changed = false
	local skip = s.blocked
	for _, l in lines do
		local pend = l.pend
		-- co-thaw (rev 93): warm-up held on a line another player took since is dropped, not melted
		local off = skip ~= nil and skip[l] == true
		for j, p in pend do
			if p > 0 then
				pend[j] = 0
				if not off then
					changed = meltSample(s, l, j, p / s.need) or changed
				end
			end
		end
	end
	s.held = false
	return changed
end

-- A lift, a switch or another sample's heat cannot clear an untouched gap.
-- Forge credit follows the final layer, and only for unassisted Overdrive.
local function settleLayer(s: State, lines: { Line })
	if layerOpen(lines) then
		return
	end
	if s.layer < #s.layers then
		nextLayer(s)
	else
		s.odLast = s.mode == "overdrive" and s.pure[s.layer] and not (s.tool and s.tool.shared)
	end
end

-- dt seconds of the beam at (x, y) (screen-consistent units). A line melts once the beam has gathered
-- WARMUP seconds of contact on it (Config/Trace: a stroke that only crosses a line melts nothing);
-- then the contact gathered on the way melts too, so a trace melts from where it started. Off every
-- line the warm-up drains (WARM_DRAIN) after the slip grace (SLIP_GRACE, rev 105) and its contact goes
-- once it is empty; a lift keeps it (no samples, no time). An instant layer (rev 105, `instantNow`)
-- warms up for INSTANT_WARMUP (rev 121) and then opens what the warm-up held at once. Another line
-- starts again, except where lines meet: a step from one line onto
-- another keeps it when the beam is still on the first or was already on the second one step before
-- (`px`, `py`: the previous step's point, nil after a lift). A hand shaking at a branch's root would
-- otherwise never warm up, and a swipe along a line over an open branch's root (the open line takes
-- the beam there) lost its own line's warm-up on every pass (Codex audit 2026-12-04 #1).
-- Whether (x, y) lies in the overheat corridor (R42): within `contact` of any drawn line of the layer,
-- lit or dim, held by another player or not, where its spot is still open. Spec rev 149 (owner
-- 2026-12-08: "if I keep pressing on a section I've already cleared, overheat for some reason doesn't
-- count"): a closed line, or a closed stretch of an open one, is cleared ice and no longer the
-- corridor (rev 106-148 counted every drawn line, open or closed), so a beam held there is an
-- excursion exactly like one off every line.
local function inCorridor(s: State, lines: { Line }, x: number, y: number): boolean
	local c = s.contact
	for _, l in lines do
		if l.open > 0 then
			local d2, at = closest(l, x, y, c)
			if d2 <= c * c and spotOpen(l, at) then
				return true
			end
		end
	end
	return false
end
TraceLogic.inCorridor = function(s: State, u: number, v: number): boolean
	return inCorridor(s, s.layers[s.layer] or {}, u * s.sx, v * s.sy)
end

-- R42: the part of `dt` seconds of a miss inside rev 105's slip grace (which R42 counts as on the line):
-- the warm-up gathered when the miss began, at most SLIP_GRACE, none without a warm-up line. Spec rev
-- 149: a miss is the beam off every line or on cleared ice; the grace is granted once per miss however
-- it moves between the two (`missFor` restarts only on an open spot of a line; a contact break, which
-- comes only after the grace ran out, leaves it), so off every line alone it is what `offFor` / `slip`
-- gave before rev 149.
local function missFree(s: State, dt: number): number
	local before = s.missFor
	if before <= 0 then
		s.missSlip = if s.onK > 0 then math.min(Trace.SLIP_GRACE, s.onFor) else 0
	end
	s.missFor = before + dt
	return math.clamp(s.missSlip - before, 0, dt)
end

-- OVH-01 (R42): dt seconds of the beam on no line that takes it (`k` 0; rev 149: cleared ice included),
-- `free` of them inside rev 105's slip grace, which R42 counts as on the line. In the corridor of any
-- drawn line's open spot, or within the grace, no excursion runs; outside both the beam's time counts,
-- its first OverheatLogic.SLIP seconds free.
-- Spec rev 125 (owner 2026-12-06: "I aimed past the crack and it does not register that I missed";
-- "it must count the overheat in that case too"): a beam held still off every line is a miss as much as
-- a sweep; before, only moving time counted and a still miss paused the excursion.
local function offLine(s: State, lines: { Line }, x: number, y: number, dt: number, free: number)
	local meter = s.meter
	if not meter or meter.over then
		return
	end
	if inCorridor(s, lines, x, y) or TraceLogic.complete(s) then
		-- rev 125: a melted-out block waiting for the server's confirmation is no miss either
		OverheatLogic.inside(meter)
		return
	end
	if free >= dt - 1e-12 then
		OverheatLogic.inside(meter)
		meter.slip = true -- feedback: a slip inside the grace (the beam turns orange)
		return
	end
	local tool = s.tool :: OverheatLogic.Tool
	OverheatLogic.excursion(meter, dt - free, s.fac, tool.emergency)
end

local function meltAt(
	s: State,
	x: number,
	y: number,
	dt: number,
	travel: number,
	dx: number,
	dy: number,
	px: number?,
	py: number?
)
	local lines = s.layers[s.layer]
	if not lines or dt <= 0 or (s.meter and s.meter.over) then
		return
	end
	local k, at, open, i = nearest(lines, x, y, s.contact, dimOf(s, lines), s.blocked)
	s.hit, s.hitS = k, at
	-- Spec rev 149 (owner 2026-12-08: "if I keep pressing on a section I've already cleared, overheat
	-- for some reason doesn't count"): on cleared ice (a closed line, or a closed stretch of an open one,
	-- with no open spot of any line there) the R42 meter counts an excursion exactly as off every line
	-- (rev 105's slip grace, shared with the misses off every line through `missFree`, then the slip and
	-- the curve). The melt there is unchanged (nothing to melt; the warm-up and a warm line's finish
	-- behave as on its line), except that it gives no progress: no Twin Beam spill.
	local cleared = k ~= 0 and not open
	local meter = s.meter
	if meter and ((k ~= 0 and not cleared) or s.grace > 0) then
		-- on an open spot of a line, or on a layer that just appeared (its burst grace): no excursion (R42)
		OverheatLogic.inside(meter)
	end
	if s.grace > 0 then
		-- the layer just appeared: a drag carried over from the burst melts and warms nothing on it
		s.grace = math.max(0, s.grace - dt)
		return
	end
	-- The same timed beam substeps drive prediction and server replay. No charge on
	-- lift, between layers or while waiting for a completed block to be confirmed.
	if meter and s.mode == "overdrive" and not TraceLogic.complete(s) then
		OverheatLogic.overdrive(meter, dt, s.fac, (s.tool :: OverheatLogic.Tool).emergency)
		if meter.over then
			return
		end
	end
	if k == 0 then
		local free = missFree(s, dt)
		if s.onK > 0 then
			-- a slip (rev 105): off every line the warm-up drains nothing for as long as the beam was on
			-- the line before it (the warm-up gathered), at most SLIP_GRACE; then WARM_DRAIN. A hand that
			-- slips off and back keeps it; strokes that only cross the line (on it for a moment, off it
			-- for long) still drain it.
			local before = s.offFor
			if before <= 0 then
				s.slip = math.min(Trace.SLIP_GRACE, s.onFor)
			end
			s.offFor = before + dt
			local over = s.offFor - math.max(before, s.slip)
			if over > 0 then
				s.onFor -= Trace.WARM_DRAIN * over
				if s.onFor <= 0 then
					breakContact(s)
				end
			end
		end
		offLine(s, lines, x, y, dt, free)
		return
	end
	if cleared then
		offLine(s, lines, x, y, dt, missFree(s, dt))
	else
		s.missFor = 0
	end
	s.offFor = 0
	if k ~= s.onK then
		local was = if s.onK > 0 then lines[s.onK] else nil
		local joined = was ~= nil
			and (within(was, x, y, s.contact) or (px ~= nil and py ~= nil and within(lines[k], px, py, s.contact)))
		if not joined then
			breakContact(s)
		end
		s.onK = k
	end
	-- Only motion along the nearest segment sweeps the spot along the seam. Lateral motion
	-- inside the corridor still counts towards the instant speed limit, but must not heat
	-- untouched samples beyond the spot or steal dwell from those just inside its edge.
	local half = 0
	if travel > 0 then
		local l = lines[k]
		local len = l.cum[i] - l.cum[i - 1]
		if len > 0 then
			half = math.abs(dx * (l.xs[i] - l.xs[i - 1]) + dy * (l.ys[i] - l.ys[i - 1])) / (2 * len)
		end
	end
	-- rev 121: an instant layer warms up too, for INSTANT_WARMUP (rev 105 had none: every crossing opened
	-- the spot it touched); a warm line stays warm through WARM_HOLD of drain on either kind of layer
	local warm = warmupOf(s)
	s.onFor = math.min(s.onFor + dt, warm + Trace.WARM_HOLD)
	if s.onFor <= warm then
		if heat(s, lines, k, at, dt, true, half, travel, not cleared) then
			s.warming = true
		end
		return
	end
	local changed = credit(s, lines)
	-- the whole step: its part before WARMUP was warm-up contact as well
	changed = heat(s, lines, k, at, dt, false, half, travel, not cleared) or changed
	if changed then
		s.melting = true
		settleLayer(s, lines)
	end
end

-- The beam moved from the last sample to (x, y) over dt seconds: the stroke is swept in steps of at
-- most STEP, each holding its share of dt over its own stretch (`spot`).
-- OVH-01 (R42): line melted since `g0` (s.gain) while the beam moved lowers the meter (a still beam's
-- spot, a burst or another player's melt never does).
local function traceCredit(s: State, g0: number)
	local meter = s.meter
	if meter and s.mode ~= "overdrive" and s.moving and s.gain > g0 then
		OverheatLogic.trace(meter, s.gain - g0)
	end
end

local function stroke(s: State, x: number, y: number, dt: number)
	local px, py = s.lastX, s.lastY
	if px == nil or py == nil then
		s.moving = false
		meltAt(s, x, y, dt, 0, 0, 0)
		return
	end
	local dx, dy = x - px, y - py
	local dist = math.sqrt(dx * dx + dy * dy)
	-- The two sampled face coordinates can each round to float32. At exactly
	-- MOVING, subtraction otherwise drops different strokes at different FPS.
	-- Bound the rounding allowance even for a very short replay interval.
	local threshold = OverheatLogic.MOVING * dt
	local tolerance = math.min(2 ^ -22 * math.max(s.sx, s.sy), threshold * 0.0005)
	s.moving = dist > 0 and dist + tolerance >= threshold
	local n = math.clamp(math.ceil(dist / Trace.STEP - 1e-9), 1, Trace.MAX_SUBSTEPS)
	local part = dt / n
	local travel, stepX, stepY = dist / n, dx / n, dy / n
	local qx, qy = px, py
	for i = 1, n do
		local t = (i - 0.5) / n
		local mx, my = px + dx * t, py + dy * t
		local g0 = s.gain
		meltAt(s, mx, my, part, travel, stepX, stepY, qx, qy)
		traceCredit(s, g0)
		if s.meter and s.meter.over then
			break -- the tool overheated: the rest of the stroke does nothing (the attempt ends)
		end
		qx, qy = mx, my
	end
end

-- One beam sample (face units): `dt` seconds since the previous one, Trace.START when the beam
-- (re)landed here (no stroke from the previous sample, no time), or Trace.LIFT when it lifted (u, v
-- ignored). The client calls this for every sample it sends; the server replays the same (`replay`).
-- OVH-04 (R45): shatter ice. The first beam sample on the trace face cracks the block: every line of
-- every layer closes (a press; no meter).
local function shatter(s: State)
	for i = s.layer, #s.layers do
		for _, l in s.layers[i] do
			if l.open > 0 then
				for j, m in l.melt do
					if m < Trace.CLOSED then
						s.melted += (1 - m) * l.h
						l.melt[j] = 1
					end
				end
				l.open = 0
				s.dirty[l] = true
			end
		end
	end
	s.burst += #s.layers - s.layer
	s.layer = #s.layers
	s.melting = true
	s.hit = 0
end

-- The trace face spans -2..2 on both axes (face units); a shatter press counts only on it.
local FACE_HALF = 2

function TraceLogic.sample(s: State, u: number, v: number, dt: number)
	-- the tool overheated (R42): the attempt has ended, nothing more melts or costs
	if s.meter and s.meter.over then
		return
	end
	if dt == Trace.LIFT then
		TraceLogic.lift(s)
		return
	end
	local x, y = u * s.sx, v * s.sy
	if s.tool and s.tool.band == "shatter" and math.abs(u) <= FACE_HALF and math.abs(v) <= FACE_HALF then
		if not TraceLogic.complete(s) then
			shatter(s)
		end
		s.lastX, s.lastY = x, y
		return
	end
	if dt ~= Trace.START and dt > 0 then
		stroke(s, x, y, dt)
	else
		s.moving = false
		-- a landing (or a sample with no time): where the beam is, nothing melts; the warm-up stays
		-- (Codex audit 2026-12-04 #1: a finger lifted between swipes lost it). A landing is a new
		-- stroke: whatever the last one left is a lift (a client sends Trace.LIFT before it anyway).
		if dt == Trace.START then
			TraceLogic.lift(s)
		end
		local lines = s.layers[s.layer] or {}
		s.hit, s.hitS = nearest(lines, x, y, s.contact, dimOf(s, lines), s.blocked)
	end
	s.lastX, s.lastY = x, y
end

-- The beam lifted (released, off the face, the window lost focus): the next sample starts a new stroke.
-- The warm-up is kept: no time passes while
-- lifted, and a landing on another line starts it again. A burst's grace ends: the next press is the
-- player's own (Config/Trace BURST_GRACE). The client reports it (Trace.LIFT) so the server replays it.
function TraceLogic.lift(s: State)
	s.grace = 0
	s.moving = false
	if s.meter then
		OverheatLogic.inside(s.meter) -- R42: a lift ends the excursion and costs nothing
	end
	s.lastX, s.lastY = nil, nil
	s.hit = 0
end

-- How far the spot under the beam has come, 0..1: the mean, over the samples of the hit line within
-- SPOT of the hit, of their melt plus the warm-up contact they hold (pend / need, melted once the line
-- is warm); nil while the beam is on no line. 1: the spot is open. The client's dwell cue (owner
-- 2026-12-04: "not intuitive that you must hold the laser on part of the line ... a small concise
-- progress bar").
function TraceLogic.spotShare(s: State): number?
	local lines = s.layers[s.layer]
	local l = if s.hit > 0 and lines then lines[s.hit] else nil
	-- an instant layer (rev 105) shows no dwell bar: its spots open as the beam passes
	if not l or instantNow(s) then
		return nil
	end
	local lo, hi = range(l, s.hitS, s.hitS, Trace.SPOT)
	local sum, n = 0, 0
	for j = lo, hi do
		local wj = wrap(l, j)
		-- Pending heat can be lost before the warm-up ends. Only committed
		-- contact can hide the cue as complete.
		sum += if l.melt[wj] >= Trace.CLOSED then 1 else math.min(TraceLogic.OPEN_MAX, l.melt[wj] + l.pend[wj] / s.need)
		n += 1
	end
	return if n > 0 then sum / n else nil
end

-- Whether the beam point (face units) lies on a line of the current layer, or of layer `layer`.
function TraceLogic.onLine(s: State, u: number, v: number, layer: number?): boolean
	local lines = s.layers[layer or s.layer] or {}
	local k = nearest(lines, u * s.sx, v * s.sy, s.contact, dimOf(s, lines))
	return k ~= 0
end

-- Spec rev 161b (F-g): whether any positioned beam sample of a report (`flat`, validated) lies on an
-- open line of the current layer that is `blocked` (held by another player). The server asks before
-- the replay and then sends that player the holds at once (Systems/Ice), so a second tracer learns
-- within one report that its line is taken. False when nothing is blocked.
function TraceLogic.onBlocked(s: State, flat: { number }): boolean
	local skip = s.blocked
	local lines = s.layers[s.layer]
	if not skip or not lines then
		return false
	end
	for i = 1, #flat - 2, 3 do
		if flat[i + 2] ~= Trace.LIFT then
			local x, y = flat[i] * s.sx, flat[i + 1] * s.sy
			for _, l in lines do
				if skip[l] and l.open > 0 and within(l, x, y, s.contact) then
					return true
				end
			end
		end
	end
	return false
end

-- ZON-09 (R34): whether a report's beam samples (`flat`, validated) all lie on dim lines of a rite
-- block and on no line that takes the beam (a lit or a closed one): a report on unlit seams only.
-- False when the block lights every line or the report has no positioned sample. Systems/Ice refuses
-- such a report (reason `rite`) after replaying it, which melts nothing there either way.
function TraceLogic.unlitOnly(s: State, flat: { number }): boolean
	local lines = s.layers[s.layer]
	local dim = if lines then dimOf(s, lines) else nil
	if not lines or not dim then
		return false
	end
	local any = false
	for i = 1, #flat - 2, 3 do
		if flat[i + 2] ~= Trace.LIFT then
			local x, y = flat[i] * s.sx, flat[i + 1] * s.sy
			if nearest(lines, x, y, s.contact, dim) ~= 0 then
				return false -- on a line that takes the beam
			end
			local onDim = false
			for k, l in lines do
				if dim[k] and within(l, x, y, s.contact) then
					onDim = true
					break
				end
			end
			if not onDim then
				return false
			end
			any = true
		end
	end
	return any
end

-- Whether the beam point (face units) lies on a closed line, or a closed stretch of one, of the current
-- layer: on a line, with no open sample under its spot and no open line there. The client hides the
-- beam's hit glow there (TRC-02 AC8: a closed line shows no glow; Studio gate 2026-12-05 D7).
function TraceLogic.onClosed(s: State, u: number, v: number): boolean
	local lines = s.layers[s.layer] or {}
	local k, at = nearest(lines, u * s.sx, v * s.sy, s.contact, dimOf(s, lines))
	local l = lines[k]
	return l ~= nil and (l.open <= 0 or not spotOpen(l, at))
end

-- Drawn thickness of a line (screen-consistent units). Spec rev 105 (owner: "make every crack wider"):
-- every line is Trace.THICK thick whatever its width (seconds of contact per spot); rev 69 drew it
-- 0.07-0.26 units by its width ("line width = dwell"), which the samples' fill shows now.
function TraceLogic.thickness(_width: number): number
	return Trace.THICK
end

-- The drawn line (screen-consistent units) at `ppu` px per unit: `thick`, at least MIN_PX on screen, and
-- (rev 125) never wider than Trace.DRAWN_MAX, so the clear gap between two lines stays at least a line.
function TraceLogic.drawn(thick: number, ppu: number): number
	return math.min(math.max(thick, Trace.MIN_PX / math.max(ppu, Trace.PX_MIN)), math.max(Trace.DRAWN_MAX, thick))
end

-- The client's contact half-width (screen-consistent units): half the drawn line (`drawn`: at least
-- MIN_PX on screen, at most DRAWN_MAX) plus TOL_PX x the zone's factor, and at least half of HIT_PX (rev
-- 115: a thin line keeps a corridor a finger can hold), at `ppu` px per screen-consistent unit (clamped
-- to PX_MIN).
function TraceLogic.contact(thick: number, ppu: number, zone: number?): number
	local p = math.max(ppu, Trace.PX_MIN)
	return math.max(TraceLogic.drawn(thick, p) / 2 + Trace.TOL_PX * (zone or 1) / p, Trace.HIT_PX / (2 * p))
end

-- The server's bound on a report's contact: the widest any honest view of this line may use.
function TraceLogic.serverContact(thick: number, zone: number?): number
	return TraceLogic.contact(thick, Trace.PX_MIN, zone) + Trace.SERVER_EPS
end

-- The drawn half-thickness at `ppu` px per unit (half of `drawn`).
function TraceLogic.drawnHalf(thick: number, ppu: number): number
	return TraceLogic.drawn(thick, ppu) / 2
end

-- R43 (rev 106, OVH-02): the contact in a power mode: the view's contact x the mode's corridor
-- multiplier (State.cmult: Low 1.4, Overdrive 0.8 or more with Mastery,, at most 1.8),
-- never narrower than the drawn line, so no mode makes the visible crack miss.
function TraceLogic.corridor(contact: number, thick: number, ppu: number, cmult: number): number
	return math.max(contact * cmult, math.min(contact, TraceLogic.drawnHalf(thick, ppu)))
end

-- The server's bound on a report's contact in a mode: the widest honest contact x the multiplier, and
-- never under the widest honest drawn line (R4 x R43).
function TraceLogic.serverCorridor(thick: number, zone: number?, cmult: number): number
	local bound = TraceLogic.serverContact(thick, zone)
	return math.max(bound * cmult, math.min(bound, TraceLogic.drawnHalf(thick, Trace.PX_MIN) + Trace.SERVER_EPS))
end

-- Server (R4 rev 69): replays a report's beam samples (`flat`: u, v, dt triples, validated) on the
-- reservation's state. `bank`: the seconds of contact the server holds for the player. A report whose
-- time is more than the bank melts with its times scaled down to it (the client re-syncs). Returns
-- (seconds used, whether the times were scaled, the report's own beam seconds; SAFE-03's `thaw.rate`
-- reads the excess of a scaled report).
function TraceLogic.replay(s: State, flat: { number }, bank: number): (number, boolean, number)
	local total = 0
	for k = 3, #flat, 3 do
		local dt = flat[k]
		if dt ~= Trace.START and dt > 0 then
			total += dt
		end
	end
	local k = 1
	local scaled = false
	if total > bank + 1e-9 then
		k = if total > 0 then math.max(bank, 0) / total else 0
		scaled = true
	end
	for i = 1, #flat - 2, 3 do
		local dt = flat[i + 2]
		TraceLogic.sample(s, flat[i], flat[i + 1], if dt == Trace.START or dt == Trace.LIFT then dt else dt * k)
	end
	return total * k, scaled, total
end

-- Whether a beam point (face units) may be sent: finite and within MAX_COORD on both axes. The client
-- lifts the beam beyond it (BeamController), since the server refuses a whole report with one such
-- point ("args"), valid samples included (Codex audit 2026-12-04 #2).
function TraceLogic.onFace(u: number, v: number): boolean
	return math.abs(u) <= Trace.MAX_COORD and math.abs(v) <= Trace.MAX_COORD
end

-- Server: the per-report argument check of a sample list (finite, in range, at most MAX_REPORT).
function TraceLogic.samplesOk(flat: any): boolean
	if type(flat) ~= "table" then
		return false
	end
	local n = #flat
	if n % 3 ~= 0 or n > 3 * Trace.MAX_REPORT then
		return false
	end
	local count = 0
	for key, v in flat do
		count += 1
		if type(key) ~= "number" or type(v) ~= "number" or v ~= v or math.abs(v) == math.huge then
			return false
		end
		local slot = (key - 1) % 3
		if slot < 2 then
			if math.abs(v) > Trace.MAX_COORD then
				return false
			end
		elseif v ~= Trace.START and v ~= Trace.LIFT and (v < 0 or v > Trace.MAX_DT + 1e-6) then
			return false
		end
	end
	return count == n
end

-- The melt of every line for a re-sync (`traceSync`): layer index, per layer, per line, the samples,
-- and the last beam sample (so the next stroke starts from the same point on both sides).
export type Snapshot = {
	layer: number,
	melt: { { { number } } },
	lastX: number?,
	lastY: number?,
	onK: number,
	onFor: number,
	offFor: number, -- rev 105: beam time off every line so far, and its part that drains nothing
	slip: number,
	missFor: number, -- rev 149: the miss under way (off every line or on cleared ice) and its grace
	missSlip: number,
	-- the warm-up contact held on the current layer: per line, (sample, seconds) pairs (Codex audit
	-- 2026-12-04 #4: a re-sync without it made the client skip spots the server then melted)
	pend: { { number } },
	-- round 4: the line the beam was last on (leaving it may finish it) and a burst's grace left
	hit: number,
	hitS: number?, -- location along the hit line, before any local replay
	grace: number,
	lit: number, -- ZON-09: lines a rite block lights at a time (0: every line takes the beam)
	-- OVH-01 / OVH-02 (rev 106, rev 114): the attempt's tool, the R14 speed and Normal seconds per spot,
	-- the mode, the meter, which layers are still pure Overdrive, and whether
	-- the last layer burst early
	tool: { [string]: any }?,
	speed: number,
	base: number,
	mode: string,
	meter: { [string]: any }?,
	pure: { boolean },

	odLast: boolean,
}
function TraceLogic.snapshot(s: State): Snapshot
	local out = {}
	for i, lines in s.layers do
		local layer = {}
		for k, l in lines do
			layer[k] = table.clone(l.melt)
		end
		out[i] = layer
	end
	local pend = {}
	local current: { Line } = s.layers[s.layer] or {}
	for k, l in current do
		local list = {}
		if s.held then
			for j, v in l.pend do
				if v > 0 then
					table.insert(list, j)
					table.insert(list, v)
				end
			end
		end
		pend[k] = list
	end
	return {
		layer = s.layer,
		melt = out,
		lastX = s.lastX,
		lastY = s.lastY,
		onK = s.onK,
		onFor = s.onFor,
		offFor = s.offFor,
		slip = s.slip,
		missFor = s.missFor,
		missSlip = s.missSlip,
		pend = pend,
		hit = s.hit,
		hitS = if s.hit > 0 then s.hitS else 0,
		grace = s.grace,
		lit = s.lit,
		tool = if s.tool then table.clone(s.tool) :: any else nil,
		speed = s.speed,
		base = s.base,
		mode = s.mode,
		meter = OverheatLogic.snapshot(s.meter),
		pure = table.clone(s.pure),

		odLast = s.odLast,
	}
end

-- The server's `traceSync` payload (Systems/Ice): `extra` (block id, report number, face, thaw numbers)
-- plus the whole snapshot, so nothing `restore` takes is left out (Codex audit 2026-12-04 #4: the
-- warm-up contact was, and the client skipped spots the server then melted).
function TraceLogic.syncPayload(s: State, extra: { [string]: any }): { [string]: any }
	local out: { [string]: any } = table.clone(extra)
	for k, v in TraceLogic.snapshot(s) :: any do
		out[k] = v
	end
	return out
end

-- Takes a server snapshot (`snapshot`). Lines whose sample count differs are left alone (the caller
-- rebuilds the state first when the layout differs).
function TraceLogic.restore(s: State, snap: any)
	if type(snap) ~= "table" or type(snap.melt) ~= "table" then
		return
	end
	-- ZON-09: the server's lit count (one per working beam) before the lines are read
	if type(snap.lit) == "number" and snap.lit == snap.lit and snap.lit >= 0 and snap.lit <= 64 then
		TraceLogic.setLit(s, snap.lit)
	end
	-- OVH-01 (rev 114): the attempt's tool and its speed, the Normal seconds per spot, then the mode and
	-- the meter (the client's prediction takes the server's)
	if type(snap.base) == "number" and snap.base == snap.base and snap.base > 0 and snap.base < math.huge then
		s.base = snap.base
	end
	if type(snap.tool) == "table" then
		TraceLogic.setTool(s, OverheatLogic.fromWire(snap.tool), snap.speed)
		OverheatLogic.restore(s.meter, snap.meter)
	end
	TraceLogic.setMode(s, if PowerLogic.isMode(snap.mode) then snap.mode else s.mode)
	if type(snap.pure) == "table" then
		for i = 1, #s.layers do
			if type(snap.pure[i]) == "boolean" then
				s.pure[i] = snap.pure[i]
			end
		end
	end
	s.odLast = snap.odLast == true
	for i, lines in s.layers do
		local layer = snap.melt[i]
		if type(layer) == "table" then
			for k, l in lines do
				local m = layer[k]
				if type(m) == "table" and #m == #l.melt then
					local open = 0
					for j = 1, #l.melt do
						local v = m[j]
						local x = if type(v) == "number" and v == v then math.clamp(v, 0, 1) else 0
						l.melt[j] = x
						if x < Trace.CLOSED then
							open += 1
						end
					end
					l.open = open
					s.dirty[l] = true
				end
			end
		end
	end
	if type(snap.layer) == "number" and snap.layer >= 1 and snap.layer <= #s.layers then
		s.layer = math.floor(snap.layer)
	end
	local x, y = snap.lastX, snap.lastY
	if type(x) == "number" and type(y) == "number" and x == x and y == y then
		s.lastX, s.lastY = x, y
	else
		s.lastX, s.lastY = nil, nil
	end
	s.hit, s.hitS = 0, 0
	s.grace = 0
	local onK, onFor = snap.onK, snap.onFor
	breakContact(s)
	TraceLogic.settle(s)
	local lines = s.layers[s.layer]
	-- round 4: the line the beam was on (the leave check uses it) and a burst's grace left
	local hit, grace = snap.hit, snap.grace
	if type(hit) == "number" and hit == math.floor(hit) and hit > 0 and hit <= #lines then
		s.hit = hit
		local at = snap.hitS
		if type(at) == "number" and at >= 0 and at <= lines[hit].length then
			s.hitS = at
		elseif s.lastX and s.lastY then
			-- Older snapshots only identify the line. Reproject onto that line.
			local _, projected = closest(lines[hit], s.lastX, s.lastY, math.huge)
			s.hitS = projected
		end
	end
	if type(grace) == "number" and grace == grace and grace > 0 then
		s.grace = math.min(grace, Trace.BURST_GRACE)
	end
	if
		type(onK) == "number"
		and type(onFor) == "number"
		and onK >= 0
		and onK <= #lines
		and onFor == onFor
		and onFor >= 0
	then
		s.onK, s.onFor =
			math.floor(onK), math.min(onFor, math.max(Trace.WARMUP, Trace.INSTANT_WARMUP) + Trace.WARM_HOLD)
		local off, slip = snap.offFor, snap.slip
		if type(off) == "number" and off == off and off >= 0 and off < math.huge then
			s.offFor = off
		end
		if type(slip) == "number" and slip == slip and slip >= 0 then
			s.slip = math.min(slip, Trace.SLIP_GRACE)
		end
		-- rev 149: the miss under way and its grace (a re-sync mid-miss neither repeats nor skips it)
		local missFor, missSlip = snap.missFor, snap.missSlip
		if type(missFor) == "number" and missFor == missFor and missFor >= 0 and missFor < math.huge then
			s.missFor = missFor
		end
		if type(missSlip) == "number" and missSlip == missSlip and missSlip >= 0 then
			s.missSlip = math.min(missSlip, Trace.SLIP_GRACE)
		end
		local pend = snap.pend
		if type(pend) == "table" then
			for k, l in lines do
				local list = pend[k]
				if type(list) == "table" and #list % 2 == 0 then
					for i = 1, #list - 1, 2 do
						local j, v = list[i], list[i + 1]
						if
							type(j) == "number"
							and type(v) == "number"
							and j == math.floor(j)
							and j >= 1
							and j <= #l.pend
							and v == v
							and v > 0
							and v < math.huge
						then
							l.pend[j] = v
							s.held = true
							s.heldLayer = s.layer
						end
					end
				end
			end
		end
	end
end

return TraceLogic
