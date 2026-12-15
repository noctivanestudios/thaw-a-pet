--!strict
-- Test helper (rev 69 melt model, not a spec): an honest hand for specs that trace a TraceLogic state
-- (TracePath, Thaw, Ice02, Beam, Seams). It lands on the first open sample of the first open line of
-- the current layer, then keeps the spot's trailing edge on that line's first open sample (a player
-- leads the glow along the line as fast as it melts), and returns every beam sample it sent, so a spec
-- can hand the same samples to the server (TraceLogic.replay, Systems/Ice TraceUpdate).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any

local TraceHand = {}

-- A point of line `l` at arc length `at` (screen-consistent units).
function TraceHand.pointOn(l: any, at: number): (number, number)
	for i = 2, #l.xs do
		if l.cum[i] >= at or i == #l.xs then
			local seg = l.cum[i] - l.cum[i - 1]
			local f = if seg > 0 then math.clamp((at - l.cum[i - 1]) / seg, 0, 1) else 0
			return l.xs[i - 1] + (l.xs[i] - l.xs[i - 1]) * f, l.ys[i - 1] + (l.ys[i] - l.ys[i - 1]) * f
		end
	end
	return l.xs[1], l.ys[1]
end

-- The first open sample of a line.
function TraceHand.firstOpen(l: any): number
	for j, m in l.melt do
		if m < Trace.CLOSED then
			return j
		end
	end
	return #l.melt
end

export type Hand = { layer: number, k: number, at: number, speed: number }

-- A new hand moving at most `speed` units/s along a line (default 3).
function TraceHand.new(speed: number?): Hand
	return { layer = 0, k = 0, at = 0, speed = speed or 3 }
end

-- The hand's next beam sample on state `s` after `dt` seconds: (u, v, dt), dt = Trace.START when it
-- lands on a new line (no time passes then). It lands on the first open sample of the first open line
-- of the current layer, then keeps the spot's trailing edge on that line's first open sample. The
-- caller feeds the sample to the state (TraceLogic.sample) or sends it.
function TraceHand.next(s: any, hand: Hand, dt: number): (number, number, number)
	local lines = s.layers[s.layer]
	-- spec rev 161b (F-g): a line another player holds (`blocked` on a client copy, drawn faint) is left
	-- for a free open one, as a player does when the line under the beam goes faint; with every open line
	-- held the hand stays on the first open one
	local held = s.blocked
	local free = 0
	for i, l in lines do
		if l.open > 0 and not (held ~= nil and held[l] == true) then
			free = i
			break
		end
	end
	local onHeld = held ~= nil and hand.k > 0 and held[lines[hand.k]] == true and free > 0
	if s.layer ~= hand.layer or hand.k == 0 or lines[hand.k].open <= 0 or onHeld then
		hand.layer, hand.k = s.layer, free
		if hand.k == 0 then
			for i, l in lines do
				if l.open > 0 then
					hand.k = i
					break
				end
			end
		end
		if hand.k == 0 then
			hand.k = 1
		end
		local l = lines[hand.k]
		hand.at = (TraceHand.firstOpen(l) - 0.5) * l.h
		local x, y = TraceHand.pointOn(l, hand.at)
		return x / s.sx, y / s.sy, Trace.START
	end
	local l = lines[hand.k]
	local first = TraceHand.firstOpen(l)
	local dir = if first < #l.melt and l.melt[first + 1] < Trace.CLOSED then 1 else -1
	local target = math.clamp((first - 0.5) * l.h + dir * Trace.SPOT * 0.85, 0, l.length)
	local step = hand.speed * dt
	hand.at += math.clamp(target - hand.at, -step, step)
	local x, y = TraceHand.pointOn(l, hand.at)
	return x / s.sx, y / s.sy, dt
end

-- An honest hand (`next`) tracing `s` at `fps` samples a second until the block completes or `seconds`
-- pass. Returns the seconds used and every sample sent (u, v, dt triples).
function TraceHand.trace(s: any, opts: { [string]: any }): (number, { number })
	local dt = 1 / (opts.fps or 60)
	local hand = TraceHand.new(opts.speed)
	local flat: { number } = {}
	local t = 0
	while t < (opts.seconds or 60) and not TraceLogic.complete(s) do
		local u, v, d = TraceHand.next(s, hand, dt)
		TraceLogic.sample(s, u, v, d)
		table.insert(flat, u)
		table.insert(flat, v)
		table.insert(flat, d)
		if d ~= Trace.START then
			t += d
		end
	end
	return t, flat
end

-- The samples split into reports of at most Trace.MAX_REPORT samples (u, v, dt triples each).
function TraceHand.reports(flat: { number }): { { number } }
	local out = {}
	local i = 1
	while i <= #flat do
		table.insert(out, table.move(flat, i, math.min(#flat, i + 3 * Trace.MAX_REPORT - 1), 1, {}))
		i += 3 * Trace.MAX_REPORT
	end
	return out
end

-- A beam sample at arc `at` of line k of layer `layer` (face units), `off` units beside it.
function TraceHand.at(s: any, layer: number, k: number, at: number, off: number?): (number, number)
	local l = s.layers[layer][k]
	local x, y = TraceHand.pointOn(l, at)
	if off and off ~= 0 then
		local a = math.max(0, at - 0.01)
		local b = math.min(l.length, at + 0.01)
		local ax, ay = TraceHand.pointOn(l, a)
		local bx, by = TraceHand.pointOn(l, b)
		local dx, dy = bx - ax, by - ay
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 0 then
			x, y = x - dy / len * off, y + dx / len * off
		end
	end
	return x / s.sx, y / s.sy
end

-- The unit normal of line `l` at arc length `at` (screen-consistent units).
local function normalAt(l: any, at: number): (number, number)
	for i = 2, #l.xs do
		if l.cum[i] >= at or i == #l.xs then
			local dx, dy = l.xs[i] - l.xs[i - 1], l.ys[i] - l.ys[i - 1]
			local d = math.sqrt(dx * dx + dy * dy)
			return if d > 0 then -dy / d else 0, if d > 0 then dx / d else 1
		end
	end
	return 0, 1
end

-- A seeded 0..1 stream (xorshift32): the same numbers in Studio and offline (Lune), unlike Random.
local function stream(seed: number): () -> number
	local x = math.floor(seed) % 4294967296
	if x == 0 then
		x = 2463534242
	end
	return function(): number
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		return x / 4294967296
	end
end

local function gauss(rnd: () -> number): number
	local u1, u2 = math.max(rnd(), 1e-12), rnd()
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

export type PassOptions = {
	pace: number?, -- the hand's mean speed along the line, x the closing pace 2 SPOT / need (default 1)
	maxPx: number?, -- but at most this many px/s: a careful trace (default none)
	fps: number?, -- mean frame rate (default 60)
	ppu: number?, -- px per screen-consistent unit of the view (default 80, a desktop face)
	jitter: number?, -- px: the hand's wander across the line, at most this either way (default 0)
	dtVar: number?, -- frame times vary uniformly by this share either way (default 0)
	speedVar: number?, -- the hand's speed swings by this share either way, slowly (default 0)
	lag: number?, -- seconds the hand trails its aim, so it rounds bends (default 0: on the line)
	pixel: boolean?, -- the pointer snaps to whole screen px (default false)
	reverse: boolean?, -- from the line's last end
	seed: number?, -- the noise stream's seed (default 1; the same noise in Studio and offline)
	-- Round 4 calibration to the Studio gate's real mouse (2026-12-05: a 1.0 x pass on a Divine Core
	-- opened 2 of 6 lines, the rest stayed at 0.909-0.939; a 1.2 x pass left 0.87 and 0.89):
	lineVar: number?, -- each line's real pace differs from the asked one by up to this share either way
	-- (the hand's speed is set in screen px from one px per unit, and a Core face's near and far parts
	-- differ by about that much: FocusFrame.acrossPx) (default 0)
	short: number?, -- px: the hand releases up to this far before the line's end (it lets go as the beam
	-- reaches the drawn end, whose rim reaches past the last sample; the release frame's move is
	-- dropped) (default 0: at the end)
}

-- One player's pass along line k of the current layer, end to end, with no wait at either end, as a
-- real hand makes it (TRC-02 Studio gate 2026-12-05: a pass at the closing pace finished offline but
-- left dashed remnants in Studio). The hand aims along the line at `pace` x the closing pace on
-- average, its speed swinging `speedVar` either way over 0.5-1.5 s; it trails its aim by `lag`
-- seconds (rounding bends inside); it wanders across the line by up to `jitter` px (smoothed noise);
-- frames last 1 / fps, varied by `dtVar`; the pointer may snap to whole px. The hand moves in real
-- time, so a longer frame carries a longer stroke. Returns every beam sample fed (u, v, dt triples).
function TraceHand.pass(s: any, k: number, opts: PassOptions?): { number }
	local o: PassOptions = opts or {}
	local rnd = stream(o.seed or 1)
	local l = s.layers[s.layer][k]
	local ppu = o.ppu or 80
	local v0 = (o.pace or 1) * 2 * Trace.SPOT / s.need
	if o.maxPx then
		v0 = math.min(v0, o.maxPx / ppu)
	end
	-- the calibration draws come first and only when asked, so the other passes keep their noise
	if (o.lineVar or 0) > 0 then
		v0 *= 1 + (o.lineVar :: number) * (2 * rnd() - 1)
	end
	local stop = if (o.short or 0) > 0 then (o.short :: number) * rnd() / ppu else 0
	local base = 1 / (o.fps or 60)
	local jitter, dtVar, speedVar, lag = o.jitter or 0, o.dtVar or 0, o.speedVar or 0, o.lag or 0
	local period, phase = 0.5 + rnd(), rnd() * 2 * math.pi
	local reverse = o.reverse == true
	local flat: { number } = {}
	local function feed(x: number, y: number, n: number, nx: number, ny: number, dt: number)
		local px, py = x + nx * n / ppu, y + ny * n / ppu
		if o.pixel then
			px, py = math.floor(px * ppu + 0.5) / ppu, math.floor(py * ppu + 0.5) / ppu
		end
		local u, v = px / s.sx, py / s.sy
		TraceLogic.sample(s, u, v, dt)
		table.insert(flat, u)
		table.insert(flat, v)
		table.insert(flat, dt)
	end
	local aim = if reverse then l.length else 0
	local hx, hy = TraceHand.pointOn(l, aim)
	local noise = if jitter > 0 then math.clamp(gauss(rnd) * jitter / 2, -jitter, jitter) else 0
	local nx, ny = normalAt(l, aim)
	feed(hx, hy, noise, nx, ny, Trace.START)
	local time = 0
	local layer = s.layer
	for _ = 1, 100000 do
		local ex, ey = TraceHand.pointOn(l, if reverse then 0 else l.length)
		local done = (if reverse then aim <= 0 else aim >= l.length)
		if done and ((hx - ex) ^ 2 + (hy - ey) ^ 2) * ppu * ppu <= 0.25 then
			break -- the hand is at the end (within half a px)
		end
		if s.layer ~= layer then
			break -- the layer burst under the beam
		end
		local dt = base * (1 + dtVar * (2 * rnd() - 1))
		time += dt
		local v = v0 * (1 + speedVar * math.sin(2 * math.pi * time / period + phase))
		aim = if reverse then math.max(0, aim - v * dt) else math.min(l.length, aim + v * dt)
		local released = false
		if stop > 0 and (if reverse then aim <= stop else aim >= l.length - stop) then
			aim = if reverse then stop else l.length - stop
			released = true
		end
		local tx, ty = TraceHand.pointOn(l, aim)
		if lag > 0 then
			local a = 1 - math.exp(-dt / lag)
			hx, hy = hx + (tx - hx) * a, hy + (ty - hy) * a
		else
			hx, hy = tx, ty
		end
		if jitter > 0 then
			noise = math.clamp(0.85 * noise + gauss(rnd) * jitter * 0.25, -jitter, jitter)
		end
		nx, ny = normalAt(l, aim)
		feed(hx, hy, noise, nx, ny, dt)
		if released then
			break
		end
	end
	-- the hand lets go: reported like BeamController (Trace.LIFT), so a replay finishes what it finished
	TraceLogic.sample(s, 0, 0, Trace.LIFT)
	table.insert(flat, 0)
	table.insert(flat, 0)
	table.insert(flat, Trace.LIFT)
	return flat
end

-- Distance (screen-consistent units) from (x, y) to line l.
local function distTo(l: any, x: number, y: number): number
	local best = math.huge
	for i = 2, #l.xs do
		local ax, ay = l.xs[i - 1], l.ys[i - 1]
		local dx, dy = l.xs[i] - ax, l.ys[i] - ay
		local len2 = dx * dx + dy * dy
		local f = if len2 > 0 then math.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1) else 0
		best = math.min(best, math.sqrt((ax + dx * f - x) ^ 2 + (ay + dy * f - y) ^ 2))
	end
	return best
end

-- A point (face units) `off` beside a straight stretch of a line of the layer and at least `off` from
-- every line there (its own bends and the other lines included), or nil. Studio QA 2026-12-04: a point
-- beside the middle of line 1 sometimes lay on a bend of it or on another line (Thaw.spec flake).
function TraceHand.beside(s: any, layer: number, off: number): (number?, number?)
	for k, l in s.layers[layer] do
		for step = 1, 19 do
			local at = l.length * step / 20
			for _, side in { 1, -1 } do
				local u, v = TraceHand.at(s, layer, k, at, side * off)
				local x, y = u * s.sx, v * s.sy
				local clear = true
				for _, o in s.layers[layer] do
					if distTo(o, x, y) < off * 0.999 then
						clear = false
						break
					end
				end
				if clear then
					return u, v
				end
			end
		end
	end
	return nil, nil
end

return TraceHand
