--!strict
-- Stepped rows (owner 2026-12-08, design/owner-input/2026-12-08-no-round-shapes.md: no balls, circles or
-- ovals in world models, stepped squares and rectangles as for the pets). A flat round outline (one
-- circle or a union of overlapping circles: a pond, a slick sheet, a court) becomes rectangles in rows
-- along z that butt without overlapping, one per run of a row the outline covers. Rows lie on a grid
-- of `depth` from z = `offset` (default 0) of the caller's frame. Two flat layers that overlap in height
-- (a pond's ice on its rim, the hub's green on its frost) take grids half a row apart, so no two of their
-- side faces share a plane (CoplanarLint).
-- Pure: no Instances, no services.

local StepRows = {}

export type Circle = { x: number, z: number, r: number }
export type Rect = { x0: number, x1: number, z0: number, z1: number }

-- A row's run of one circle: half its width at the row's middle (`cover` false: the rows follow the
-- outline, as much outside as inside) or the widest chord the circle has inside the row (`cover` true:
-- the rows hold the whole outline, so nothing of it is left uncovered).
local function halfWidth(c: Circle, a: number, b: number, cover: boolean): number?
	local zz = if cover then math.clamp(c.z, a, b) else (a + b) / 2
	local dz = zz - c.z
	if math.abs(dz) >= c.r then
		return nil
	end
	local w = math.sqrt(c.r * c.r - dz * dz)
	return if w > 0.05 then w else nil
end

-- The rows of the union of `circles` (x, z, radius in the caller's frame), `depth` deep, the grid's row
-- lines at `offset` + k * depth. `bridge` (default 0): two runs of one row at most this far apart become
-- one (Studio review 2026-12-09, P02: two lobes of the Birch pond whose runs ended 0.13 apart in one row
-- showed the shore through the slit as a straight seam between two slabs of ice).
function StepRows.of(circles: { Circle }, depth: number, cover: boolean?, offset: number?, bridge: number?): { Rect }
	assert(depth > 0, "StepRows.of: depth must be positive")
	local zMin, zMax = math.huge, -math.huge
	for _, c in circles do
		zMin = math.min(zMin, c.z - c.r)
		zMax = math.max(zMax, c.z + c.r)
	end
	local out: { Rect } = {}
	if zMin >= zMax then
		return out
	end
	local o = offset or 0
	local join = bridge or 0
	for k = math.floor((zMin - o) / depth), math.ceil((zMax - o) / depth) - 1 do
		local a, b = o + k * depth, o + (k + 1) * depth
		local runs: { { number } } = {}
		for _, c in circles do
			local w = halfWidth(c, a, b, cover == true)
			if w then
				table.insert(runs, { c.x - w, c.x + w })
			end
		end
		table.sort(runs, function(p, q)
			return p[1] < q[1]
		end)
		local cur: { number }? = nil
		for _, r in runs do
			if cur and r[1] <= cur[2] + join then
				cur[2] = math.max(cur[2], r[2])
			else
				if cur then
					table.insert(out, { x0 = cur[1], x1 = cur[2], z0 = a, z1 = b })
				end
				cur = { r[1], r[2] }
			end
		end
		if cur then
			table.insert(out, { x0 = cur[1], x1 = cur[2], z0 = a, z1 = b })
		end
	end
	return out
end

-- Whether (x, z) lies in one of `rects` (edges included).
function StepRows.inside(rects: { Rect }, x: number, z: number): boolean
	for _, r in rects do
		if x >= r.x0 and x <= r.x1 and z >= r.z0 and z <= r.z1 then
			return true
		end
	end
	return false
end

return StepRows
