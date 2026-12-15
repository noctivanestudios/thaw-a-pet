--!strict
-- Synthetic geometry for CAT-05's flight tests (spec rev 173, R27 Flight): tests/Flight.spec.luau steps
-- CatchLogic's flight decision and flights over it. Pure (no Instances, no services): axis-aligned boxes on a
-- flat walkable floor at y = 0 that answer the same query contract Systems/Catch answers on the live world
-- (CatchLogic.World `probe`, `floor`, `ground`, `ray`, `room`, `hazards`, `noLand`, `secrets`, `slick`):
-- * solids: what players collide with (ridges, walls, a roof slab, props): rays, the knee probe and the room
--   box meet them; never floor (a runner never stands on a prop or a roof);
-- * ledges: walkable raised floor (a Path platform): floor and ground at their top, collidable at their side;
-- * drifts: low snow drifts a runner walks over (its floor, never its ground: never a landing); rays and the
--   room box do not see them (Systems/Catch's sight excludes them), `noLand` holds their boxes;
-- * holes and hazard boxes: no floor at all there (a gap, the molten pit);
-- * slick: walkable sheets (R32) at y = 0.
-- As on the engine, a ray that starts inside a box does not meet that box. Every query is counted (`count`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic) :: any

local FlightWorld = {}

export type Box = { lo: Vector3, hi: Vector3 }
export type Rect = { x0: number, x1: number, z0: number, z1: number }
export type Spec = {
	solids: { Box }?,
	ledges: { Box }?,
	drifts: { Box }?,
	holes: { Rect }?,
	hazards: { { cframe: CFrame, size: Vector3 } }?,
	slick: { Rect }?,
	secrets: { Vector3 }?,
}
export type Counter = { n: number, rays: number, rooms: number, floors: number, probes: number }

-- A box from x0..x1, z0..z1, y0..y1 (y0 default 0).
function FlightWorld.box(x0: number, x1: number, z0: number, z1: number, y1: number, y0: number?): Box
	return {
		lo = Vector3.new(math.min(x0, x1), y0 or 0, math.min(z0, z1)),
		hi = Vector3.new(math.max(x0, x1), y1, math.max(z0, z1)),
	}
end

function FlightWorld.rect(x0: number, x1: number, z0: number, z1: number): Rect
	return { x0 = math.min(x0, x1), x1 = math.max(x0, x1), z0 = math.min(z0, z1), z1 = math.max(z0, z1) }
end

local function inRect(r: Rect, x: number, z: number): boolean
	return x >= r.x0 and x <= r.x1 and z >= r.z0 and z <= r.z1
end

local function insideBox(b: Box, p: Vector3): boolean
	return p.X > b.lo.X and p.X < b.hi.X and p.Y > b.lo.Y and p.Y < b.hi.Y and p.Z > b.lo.Z and p.Z < b.hi.Z
end
FlightWorld.insideBox = insideBox

-- The segment o -> o + d (t in 0..1) against a box: the t it enters at, nil when it misses or starts inside.
local function segBox(o: Vector3, d: Vector3, b: Box): number?
	if insideBox(b, o) then
		return nil
	end
	local tin, tout = 0, 1
	for _, ax in { { o.X, d.X, b.lo.X, b.hi.X }, { o.Y, d.Y, b.lo.Y, b.hi.Y }, { o.Z, d.Z, b.lo.Z, b.hi.Z } } do
		local p, v, lo, hi = ax[1], ax[2], ax[3], ax[4]
		if math.abs(v) < 1e-12 then
			if p < lo or p > hi then
				return nil
			end
		else
			local t1, t2 = (lo - p) / v, (hi - p) / v
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tin, tout = math.max(tin, t1), math.min(tout, t2)
			if tin > tout then
				return nil
			end
		end
	end
	return tin
end
FlightWorld.segBox = segBox

local function overlaps(b: Box, c: Vector3, s: Vector3): boolean
	return c.X + s.X / 2 > b.lo.X
		and c.X - s.X / 2 < b.hi.X
		and c.Y + s.Y / 2 > b.lo.Y
		and c.Y - s.Y / 2 < b.hi.Y
		and c.Z + s.Z / 2 > b.lo.Z
		and c.Z - s.Z / 2 < b.hi.Z
end

-- The hazard box's footprint holds (x, z).
local function inHazard(h: { cframe: CFrame, size: Vector3 }, x: number, z: number): boolean
	local l = h.cframe:Inverse() * Vector3.new(x, h.cframe.Position.Y, z)
	return math.abs(l.X) <= h.size.X / 2 and math.abs(l.Z) <= h.size.Z / 2
end

-- The world's queries over `spec` and a counter of every query made.
function FlightWorld.queries(spec: Spec): ({ [string]: any }, Counter)
	local solids: { Box } = spec.solids or {}
	local ledges: { Box } = spec.ledges or {}
	local drifts: { Box } = spec.drifts or {}
	local holes: { Rect } = spec.holes or {}
	local hazards: { { cframe: CFrame, size: Vector3 } } = spec.hazards or {}
	local slick: { Rect } = spec.slick or {}
	local count: Counter = { n = 0, rays = 0, rooms = 0, floors = 0, probes = 0 }
	local collide: { Box } = table.clone(solids)
	for _, b in ledges do
		table.insert(collide, b)
	end

	local function firstHit(o: Vector3, d: Vector3): (number?, Box?)
		local best, which = nil :: number?, nil :: Box?
		for _, b in collide do
			local t = segBox(o, d, b)
			if t and (best == nil or t < (best :: number)) then
				best, which = t, b
			end
		end
		return best, which
	end

	local function base(x: number, z: number): number?
		for _, h in holes do
			if inRect(h, x, z) then
				return nil
			end
		end
		for _, h in hazards do
			if inHazard(h, x, z) then
				return nil
			end
		end
		return 0
	end

	local function floorOf(x: number, z: number, fromY: number, withDrifts: boolean): number?
		local best = base(x, z)
		if best and best > fromY then
			best = nil
		end
		local function consider(b: Box)
			if x >= b.lo.X and x <= b.hi.X and z >= b.lo.Z and z <= b.hi.Z and b.hi.Y <= fromY then
				if best == nil or b.hi.Y > (best :: number) then
					best = b.hi.Y
				end
			end
		end
		for _, b in ledges do
			consider(b)
		end
		if withDrifts then
			for _, b in drifts do
				consider(b)
			end
		end
		return best
	end

	local q: { [string]: any } = {}
	q.ray = function(from: Vector3, to: Vector3): (number?, Box?)
		count.n += 1
		count.rays += 1
		local d = to - from
		local t, obstacle = firstHit(from, d)
		return if t then t * d.Magnitude else nil, obstacle
	end
	q.room = function(centre: Vector3, size: Vector3): boolean
		count.n += 1
		count.rooms += 1
		for _, b in collide do
			if overlaps(b, centre, size) then
				return false
			end
		end
		return true
	end
	q.floor = function(x: number, z: number, fromY: number): number?
		count.n += 1
		count.floors += 1
		return floorOf(x, z, fromY, true)
	end
	-- The synthetic ground is one plane with rectangular cutouts. Hazard
	-- footprints are tested separately by the route's swept box check.
	q.floorSpan = function(a: Vector3, b: Vector3, fromY: number): number?
		count.n += 1
		count.floors += 1
		if fromY < 0 or a.Y > CatchLogic.FLY_DROP then
			return nil
		end
		local d = b - a
		for _, h in holes do
			if inRect(h, a.X, a.Z) or segBox(a, d, FlightWorld.box(h.x0, h.x1, h.z0, h.z1, 100, -100)) then
				return nil
			end
		end
		return d.Magnitude
	end
	q.ground = function(x: number, z: number, fromY: number): number?
		count.n += 1
		count.floors += 1
		return floorOf(x, z, fromY, false)
	end
	q.probe = function(origin: Vector3, dir: Vector3, range: number): (number, Vector3?)
		count.n += 1
		count.probes += 1
		local o = origin + Vector3.new(0, 1, 0)
		local d = dir * range
		local t, b = firstHit(o, d)
		if not t or not b then
			return range, nil
		end
		local hit = o + d * t
		local bb = b :: Box
		-- the face it entered through
		local n = -dir
		if math.abs(hit.X - bb.lo.X) < 1e-6 then
			n = Vector3.new(-1, 0, 0)
		elseif math.abs(hit.X - bb.hi.X) < 1e-6 then
			n = Vector3.new(1, 0, 0)
		elseif math.abs(hit.Z - bb.lo.Z) < 1e-6 then
			n = Vector3.new(0, 0, -1)
		elseif math.abs(hit.Z - bb.hi.Z) < 1e-6 then
			n = Vector3.new(0, 0, 1)
		end
		return t * range, n
	end
	q.slick = function(x: number, z: number): boolean
		for _, r in slick do
			if inRect(r, x, z) then
				return true
			end
		end
		return false
	end
	q.hazards = hazards
	local noLand = {}
	for _, b in drifts do
		table.insert(noLand, { cframe = CFrame.new((b.lo + b.hi) / 2), size = b.hi - b.lo })
	end
	q.noLand = noLand
	q.secrets = spec.secrets or {}
	q.collide = collide
	q.insideAny = function(p: Vector3): boolean
		for _, b in collide do
			if insideBox(b, p) then
				return true
			end
		end
		return false
	end
	return q, count
end

-- A World for a runner at home (0, 0, 0) in a zone `zone` (index; its speed, walk and chase space), with
-- the flight queries over `spec`, the owner at `owner` and twist "flight" (nil: `twist`).
function FlightWorld.world(
	spec: Spec,
	zone: number,
	owner: Vector3,
	opts: { [string]: any }?
): ({ [string]: any }, Counter, { [string]: any })
	local o: { [string]: any } = opts or {}
	local q, count = FlightWorld.queries(spec)
	local gear = o.gear or 0
	local w: { [string]: any } = {
		owner = owner,
		others = {},
		home = o.home or Vector3.zero,
		boundsCentre = o.boundsCentre or Vector3.zero,
		boundsHalf = o.boundsHalf or Vector2.new(300, 300),
		speedMult = CatchLogic.zoneSpeed(zone),
		maxSpeed = CatchLogic.speedCap(gear),
		ownerWalk = o.ownerWalk or CatchLogic.speedCap(gear),
		probe = q.probe,
		floor = q.floor,
		floorY = 0,
		trickRate = o.trickRate or 1,
		space = o.space or 1,
		twist = if o.twist == false then nil else (o.twist or "flight"),
		slick = q.slick,
		reach = o.reach or CatchLogic.netRadius(0),
		ray = q.ray,
		room = q.room,
		ground = q.ground,
		floorSpan = q.floorSpan,
		hazards = q.hazards,
		noLand = q.noLand,
		secrets = q.secrets,
		decide = o.decide,
	}
	return w, count, q
end

return FlightWorld
