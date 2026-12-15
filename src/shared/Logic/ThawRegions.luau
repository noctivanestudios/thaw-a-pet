--!strict
-- The shell is peeled inwards. Each radial strip starts on the outside
-- and ends in a permanent face over the pet. Only the breakout removes it.
local Trace = require(script.Parent.Parent.Config.Trace)
local TraceLogic = require(script.Parent.TraceLogic)
local SideCracks = require(script.Parent.SideCracks)
local Cuts = require(script.Parent.FractureCuts)
local Regions = {}

type Guard = { layer: number, seam: number }
export type Plate = {
	a: Vector2,
	b: Vector2,
	c: Vector2,
	outer: number?,
	core: boolean,
	threshold: number,
	guards: { Guard },
}
export type Plan = { plates: { Plate }, total: number }

-- In normalised face space, the top edge is +1 and standing pets have
-- their feet at -0.84. The lower part of the centre stays under their feet.
local heart = {
	Vector2.new(-0.34, 0.32),
	Vector2.new(-0.18, 0.46),
	Vector2.new(0.17, 0.39),
	Vector2.new(0.4, 0.24),
	Vector2.new(0.48, -0.29),
	Vector2.new(0.4, -0.69),
	Vector2.new(0.2, -0.88),
	Vector2.new(-0.22, -0.89),
	Vector2.new(-0.43, -0.62),
	Vector2.new(-0.46, -0.21),
}

-- The separating axes are the three edge normals and the segment normal.
-- Expand by the widest possible rim, so even a resized phone, a bend or
-- a segment crossing with both endpoints outside has solid backing.
-- Precompute each plate's three inward half-planes once. Reuse the line's
-- scalar coordinates for every plate, including the small side branches.
type Axis = { x: number, y: number, dx: number, dy: number, length: number }
type Triangle = { a: Axis, b: Axis, c: Axis }

local function axis(a: Vector2, b: Vector2, c: Vector2): Axis
	local dx, dy = b.X - a.X, b.Y - a.Y
	if dx * (c.Y - a.Y) - dy * (c.X - a.X) < 0 then
		dx, dy = -dx, -dy
	end
	return { x = a.X, y = a.Y, dx = dx, dy = dy, length = math.sqrt(dx * dx + dy * dy) }
end

local function triangle(t: Plate): Triangle
	return { a = axis(t.a, t.b, t.c), b = axis(t.b, t.c, t.a), c = axis(t.c, t.a, t.b) }
end

local function apart(e: Axis, px: number, py: number, qx: number, qy: number, r: number): boolean
	local reach = -r * e.length
	return e.dx * (py - e.y) - e.dy * (px - e.x) < reach and e.dx * (qy - e.y) - e.dy * (qx - e.x) < reach
end

local function crosses(t: Triangle, px: number, py: number, qx: number, qy: number, r: number): boolean
	local a, b, c = t.a, t.b, t.c
	if apart(a, px, py, qx, qy, r) or apart(b, px, py, qx, qy, r) or apart(c, px, py, qx, qy, r) then
		return false
	end
	local dx, dy = qx - px, qy - py
	local u = dx * (a.y - py) - dy * (a.x - px)
	local v = dx * (b.y - py) - dy * (b.x - px)
	local w = dx * (c.y - py) - dy * (c.x - px)
	local reach = r * math.sqrt(dx * dx + dy * dy)
	return math.min(u, v, w) <= reach and math.max(u, v, w) >= -reach
end

function Regions.crosses(t: Plate, p: Vector2, q: Vector2, r: number): boolean
	return crosses(triangle(t), p.X, p.Y, q.X, q.Y, r)
end

local function supports(t: Triangle, l: TraceLogic.Line, sides: { SideCracks.Crack }): boolean
	local r = Trace.DRAWN_MAX / 2 + 0.022
	for i = 2, #l.xs do
		if crosses(t, l.xs[i - 1], l.ys[i - 1], l.xs[i], l.ys[i], r) then
			return true
		end
	end
	local width = SideCracks.width(Trace.DRAWN_MAX) / 2 + 0.022
	for _, side in sides do
		if
			crosses(t, side.rx, side.ry, side.kx, side.ky, width)
			or crosses(t, side.kx, side.ky, side.tx, side.ty, width)
		then
			return true
		end
	end
	return false
end

-- Cache against the fixed layout, never against predicted melt samples.
-- The unbroken shell uses the same tessellation before and during focus.
function Regions.plates(scale: Vector2, quiet: boolean, distant: boolean?, profile: Cuts.Cut?): { Plate }
	local cut = profile or Cuts.forSeed(0)
	local rim, waist = cut.rim, cut.waist
	local plates: { Plate } = {}
	-- Distant idle faces keep the same perimeter and centre, omitting the inner rings.
	local rings = if distant then { rim } elseif quiet then { rim, heart } else { rim, waist, heart }
	local inner = rings[#rings]
	for i = 1, #rim do
		local j = i % #rim + 1
		local outer: number? = nil
		local function add(a: Vector2, b: Vector2, c: Vector2, core: boolean)
			local depth = #plates % (2 * #rings - 1)
			-- Vary erosion around the perimeter. Only *whole* seams count.
			local phase = (cut.order[i] + 0.5) / #rim
			local threshold = if distant then 1 else (depth + phase) / (2 * (#rings - 1))
			table.insert(plates, {
				a = a * scale,
				b = b * scale,
				c = c * scale,
				outer = outer,
				core = core,
				threshold = threshold,
				guards = {},
			})
			outer = #plates
		end
		for k = 1, #rings - 1 do
			local a, b, c, d = rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]
			if i % 2 == 0 then
				add(a, b, d, false)
				add(b, c, d, false)
			else
				add(a, b, c, false)
				add(a, c, d, false)
			end
		end
		add(inner[i], inner[j], Vector2.new(0, -0.21), true)
	end
	return plates
end

function Regions.plan(
	m: TraceLogic.State,
	layout: { { TraceLogic.Seam } },
	seed: number,
	quiet: boolean,
	profile: Cuts.Cut?
): Plan
	local plates = Regions.plates(Vector2.new(2 * m.sx, 2 * m.sy), quiet, nil, profile)
	local checks: { [Plate]: Triangle } = {}
	for _, t in plates do
		if not t.core then
			checks[t] = triangle(t)
		end
	end
	local total = 0
	for layer, lines in m.layers do
		for seam, line in lines do
			total += line.length
			local sides = SideCracks.forLine(m, layout, seed, layer, seam, false)
			local guard = { layer = layer, seam = seam }
			for t, axes in checks do
				if supports(axes, line, sides) then
					table.insert(t.guards, guard)
				end
			end
		end
	end
	return { plates = plates, total = total }
end

function Regions.closedLength(m: TraceLogic.State): number
	local length = 0
	for _, lines in m.layers do
		for _, line in lines do
			if TraceLogic.lineClosed(line) then
				length += line.length
			end
		end
	end
	return length
end

-- Evaluated outside-in so surviving ice is always connected to the centre.
function Regions.detached(m: TraceLogic.State, t: Plate, share: number, exposed: boolean): boolean
	if t.core or not exposed or share < t.threshold then
		return false
	end
	for _, guard in t.guards do
		if not TraceLogic.lineClosed(m.layers[guard.layer][guard.seam]) then
			return false
		end
	end
	return true
end

return Regions
