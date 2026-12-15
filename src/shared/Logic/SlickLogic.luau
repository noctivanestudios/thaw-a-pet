--!strict
-- Polar slick ice (GAME_SPEC R32, ZON-08, spec rev 73). Pure rules: no Instances, no services.
--
-- Polar's two large, irregular lakes use a deterministic layout from the IceField and biome seed.
-- The visible slabs, slick movement and ice block exclusion all use the same stepped outline.
--
-- Player drift (R32): on a sheet the character keeps momentum: its horizontal velocity moves towards
-- what the player asks for by at most ACCEL studs/s² and never exceeds the walk speed, so the R21
-- movement budget (walk x 1.3 per second) never overdraws (`drift`).
--
-- No invisible ice: the server and clients treat a zone's sheets as slick only once the world builder
-- has put their parts in the zone's FOLDER (a sibling of its IceField); until then the zone has none.

local Biomes = require(script.Parent.Parent.Config.Biomes)
local IceSpawnLogic = require(script.Parent.IceSpawnLogic)
local StepRows = require(script.Parent.StepRows)

local SlickLogic = {}

SlickLogic.ACCEL = 20 -- studs/s²: the most a player's velocity changes per second on a sheet
SlickLogic.FOLDER = "Slick" -- the zone folder holding the built sheets (`parts`); runners walk on it
SlickLogic.LAKES = 2
SlickLogic.MIN_ACROSS = 84 -- studs: a sheet's outline measured across its widest pair of lobes
SlickLogic.MAX_ACROSS = 124
SlickLogic.PATH_CLEAR = 3 -- studs between a sheet and the path's edge
SlickLogic.LANDMARK_CLEAR = 10 -- studs between a sheet and the landmark's radius
SlickLogic.SIDE = 12 -- studs a sheet keeps from the zone's long sides
SlickLogic.SIZE_SPREAD = 8 -- studs: the largest sheet is wider than the smallest by more than this
SlickLogic.GAP = 16 -- studs of clearing at least between two sheets
local TRIES = 600 -- candidates in each half of the zone
SlickLogic.SEED_OFFSET = 73 -- own stream: the zone's other layout draws are unchanged
SlickLogic.TOP = 0.3 -- studs: default top of a sheet over the zone ground (below the walk layers)
SlickLogic.ROW = 2.5 -- studs: the depth of a sheet's stepped rows (`parts`)

export type Lobe = { x: number, z: number, r: number }
export type Sheet = {
	x: number, -- centre of the lobes
	z: number,
	across: number, -- widest extent of the outline
	lobes: { Lobe },
	rows: { StepRows.Rect },
}

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = ax - bx, az - bz
	return math.sqrt(dx * dx + dz * dz)
end

-- The widest extent of a set of lobes (the outline's diameter along its longest pair).
function SlickLogic.across(lobes: { Lobe }): number
	local best = 0
	for i, a in lobes do
		best = math.max(best, 2 * a.r)
		for j = i + 1, #lobes do
			local b = lobes[j]
			best = math.max(best, dist(a.x, a.z, b.x, b.z) + a.r + b.r)
		end
	end
	return best
end

local function finish(lobes: { Lobe }): Sheet
	local cx, cz = 0, 0
	for _, l in lobes do
		cx += l.x
		cz += l.z
	end
	cx /= #lobes
	cz /= #lobes
	return {
		x = cx,
		z = cz,
		across = SlickLogic.across(lobes),
		lobes = lobes,
		rows = StepRows.of(lobes, SlickLogic.ROW, true),
	}
end

-- One irregular blob round (cx, cz) aiming at `target` studs across: a core lobe and 2-4 smaller
-- ones at uneven angles and reaches.
local function blob(rng: Random, cx: number, cz: number, target: number): { Lobe }
	local core = target * rng:NextNumber(0.26, 0.34)
	local lobes: { Lobe } = { { x = cx, z = cz, r = core } }
	local n = rng:NextInteger(2, 4)
	local a0 = rng:NextNumber(0, 2 * math.pi)
	for k = 1, n do
		local a = a0 + (k - 1) * (2 * math.pi / n) + rng:NextNumber(-0.6, 0.6)
		local r = target * rng:NextNumber(0.15, 0.27)
		local d = (target / 2 - r) * rng:NextNumber(0.75, 1.0)
		table.insert(lobes, { x = cx + math.cos(a) * d, z = cz + math.sin(a) * d, r = r })
	end
	return lobes
end

-- Whether a lobe keeps clear of the path, the landmark, the gates and the long sides.
local function lobeOk(field: IceSpawnLogic.Field, l: Lobe): boolean
	local p = Vector3.new(l.x, field.origin.Y, l.z)
	if math.abs(l.x - field.origin.X) > field.halfX - SlickLogic.SIDE - l.r then
		return false
	end
	if math.abs(l.z - field.origin.Z) > field.halfZ - SlickLogic.SIDE - l.r then
		return false
	end
	if IceSpawnLogic.inGate(field, p, l.r) then
		return false
	end
	if IceSpawnLogic.pathDistance(field, p) < field.pathWidth / 2 + SlickLogic.PATH_CLEAR + l.r then
		return false
	end
	local lm = field.landmark
	return dist(l.x, l.z, lm.X, lm.Z) >= field.landmarkRadius + SlickLogic.LANDMARK_CLEAR + l.r
end

-- The general world linter measures a whole model's rectangular envelope against paths.
-- Keep that envelope clear too, so the path tidy pass never shifts or deletes a lake.
local function boxClearsPath(field: IceSpawnLogic.Field, rows: { StepRows.Rect }): boolean
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, row in rows do
		x0, x1 = math.min(x0, row.x0), math.max(x1, row.x1)
		z0, z1 = math.min(z0, row.z0), math.max(z1, row.z1)
	end
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local hx, hz = (x1 - x0) / 2, (z1 - z0) / 2
	local pad = field.pathWidth / 2 + 4
	for i = 1, #field.path - 1 do
		local a, b = field.path[i], field.path[i + 1]
		local vx, vz = (b.X - a.X) / 2, (b.Z - a.Z) / 2
		local dx, dz = (a.X + b.X) / 2 - cx, (a.Z + b.Z) / 2 - cz
		if
			math.abs(dx) <= hx + math.abs(vx) + pad
			and math.abs(dz) <= hz + math.abs(vz) + pad
			and math.abs(vz * dx - vx * dz)
				<= hx * math.abs(vz) + hz * math.abs(vx) + pad * math.sqrt(vx ^ 2 + vz ^ 2)
		then
			return false
		end
	end
	return true
end

-- Place one lake on each side of the landmark's latitude, in separate clearings.
function SlickLogic.layout(field: IceSpawnLogic.Field, seed: number): { Sheet }
	local rng = Random.new(seed + SlickLogic.SEED_OFFSET)
	local lakes: { Sheet } = {}
	for _, direction in { 1, -1 } do
		for _ = 1, TRIES do
			local target = rng:NextNumber(SlickLogic.MIN_ACROSS + 12, SlickLogic.MAX_ACROSS + 2)
			local cx = field.origin.X + rng:NextNumber(-1, 1) * (field.halfX - SlickLogic.SIDE - target / 2)
			local cz = field.origin.Z
				+ direction * rng:NextNumber(field.halfZ * 0.25, field.halfZ - SlickLogic.SIDE - target / 2)
			local lobes = blob(rng, cx, cz, target)
			local across = SlickLogic.across(lobes)
			local other = lakes[1]
			if
				across < SlickLogic.MIN_ACROSS
				or across > SlickLogic.MAX_ACROSS
				or (other and math.abs(across - other.across) <= SlickLogic.SIZE_SPREAD)
			then
				continue
			end
			local ok = true
			for _, l in lobes do
				if not lobeOk(field, l) then
					ok = false
					break
				end
				if other then
					for _, m in other.lobes do
						if dist(l.x, l.z, m.x, m.z) < l.r + m.r + SlickLogic.GAP then
							ok = false
							break
						end
					end
				end
				if not ok then
					break
				end
			end
			if ok then
				local lake = finish(lobes)
				if boxClearsPath(field, lake.rows) then
					table.insert(lakes, lake)
					break
				end
			end
		end
	end
	assert(#lakes == SlickLogic.LAKES, "Polar Observatory needs two clear lake sites")
	return lakes
end

-- Whether a zone has slick sheets (its rules carry the mechanic "slick").
function SlickLogic.hasSheets(biomeId: string): boolean
	local b = Biomes.byId[biomeId]
	return b ~= nil and table.find(b.rules.mechanics, "slick") ~= nil
end

-- A zone's sheets, or none when the zone has no slick ice.
function SlickLogic.forZone(field: IceSpawnLogic.Field): { Sheet }
	local b = Biomes.byId[field.biome]
	if not b or not SlickLogic.hasSheets(b.id) then
		return {}
	end
	return SlickLogic.layout(field, b.seed)
end

-- Whether the point (or a disc of radius \`pad\`) touches any of the rendered ice slabs.
function SlickLogic.on(sheets: { Sheet }, x: number, z: number, pad: number?): boolean
	local p = pad or 0
	for _, sheet in sheets do
		for _, r in sheet.rows do
			local dz = math.max(r.z0 - z, z - r.z1, 0)
			if dz <= p then
				local dx = math.max(r.x0 - x, x - r.x1, 0)
				if dx * dx + dz * dz <= p * p then
					return true
				end
			end
		end
	end
	return false
end

-- Whether a projected part box intersects the visible lake, with optional shore clearance.
function SlickLogic.overlaps(sheets: { Sheet }, lo: Vector3, hi: Vector3, pad: number?): boolean
	local p = pad or 0
	for _, sheet in sheets do
		for _, r in sheet.rows do
			if lo.X - p < r.x1 and hi.X + p > r.x0 and lo.Z - p < r.z1 and hi.Z + p > r.z0 then
				return true
			end
		end
	end
	return false
end

-- Hook for the block placement (IceSpawnLogic.find, R32: blocks never stand on a sheet): whether a
-- footprint of `radius` at `p` touches a sheet.
function SlickLogic.blocks(sheets: { Sheet }, p: Vector3, radius: number): boolean
	return SlickLogic.on(sheets, p.X, p.Z, radius)
end

-- Part specs for the world builder: the sheet's lobes as stepped rows of flat blocks (Logic/StepRows,
-- ROW deep, owner 2026-12-08: no circles or discs in world models; the 2026-12-09 map-wide pass) at one
-- top, butting, so no two tops share a plane where they overlap. The rows hold every lobe whole, so
-- wherever `on` says slick the player sees ice (no invisible ice); a step's corner reaches at most ROW
-- past a lobe, inside PATH_CLEAR. `top`: the sheet's top height.
export type PartSpec = { cframe: CFrame, size: Vector3 }
SlickLogic.THICK = 0.2

-- The same stepped rows used by movement and spawning.
function SlickLogic.rows(sheet: Sheet): { StepRows.Rect }
	return sheet.rows
end

function SlickLogic.parts(sheet: Sheet, top: number?): { PartSpec }
	local y = top or SlickLogic.TOP
	local out: { PartSpec } = {}
	for _, r in SlickLogic.rows(sheet) do
		table.insert(out, {
			cframe = CFrame.new((r.x0 + r.x1) / 2, y - SlickLogic.THICK / 2, (r.z0 + r.z1) / 2),
			size = Vector3.new(r.x1 - r.x0, SlickLogic.THICK, r.z1 - r.z0),
		})
	end
	return out
end

-- Studio G4 D3 (2026-12-10, ZON-08-AC4: the sheets read as water): the look of polished ice. A white frost
-- rim RIM studs wide runs along the whole stepped outline (row ends and the stretches of a row's long sides
-- no neighbouring row covers) and pairs of short white glint bars lie across the ice at a slant, the
-- cartoon sign of a shine. Both stand a little over the ice (no shared plane, CoplanarLint) and are
-- decoration: not solid, not queried. The rim keeps INSET inside the ice's edge so no side face shares
-- the ice's plane; the glints keep GLINT_KEEP off the rim.
SlickLogic.RIM = 0.8
SlickLogic.RIM_UP = 0.07 -- studs the rim's top stands over the ice
SlickLogic.GLINT_UP = 0.035 -- studs a glint's top stands over the ice (and under the rim's)
SlickLogic.SINK = 0.01 -- studs both reach into the ice (one piece with it)
SlickLogic.INSET = 0.03
SlickLogic.GLINT_W = 0.4
SlickLogic.GLINT_KEEP = 0.6 -- studs between a glint and the rim
SlickLogic.GLINT_LEN = { 3, 5.5 } -- studs: the long bar of a pair (the short one is GLINT_SHORT of it)
SlickLogic.GLINT_SHORT = 0.55
SlickLogic.GLINT_GAP = 0.9 -- studs between the two bars' centre lines
SlickLogic.GLINT_YAW = { 35, 55 } -- degrees off the x axis, either way

-- The [a, b] stretches of `from`..`to` that none of `covers` ({ x0, x1 } pairs) covers.
local function uncovered(from: number, to: number, covers: { { number } }): { { number } }
	table.sort(covers, function(p, q)
		return p[1] < q[1]
	end)
	local out: { { number } } = {}
	local function add(a: number, b: number)
		-- The engine needs a minimum-sized part. Slightly extend a tiny run along the existing ice.
		local width = math.max(b - a, 0.055)
		local left = math.clamp((a + b - width) / 2, from, math.max(from, to - width))
		local right = left + width
		local last = out[#out]
		if last and left <= last[2] then
			last[2] = math.max(last[2], right)
		else
			table.insert(out, { left, right })
		end
	end
	local x = from
	for _, c in covers do
		if c[2] > x and c[1] < to then
			if c[1] > x then
				add(x, math.min(c[1], to))
			end
			x = math.max(x, c[2])
		end
	end
	if x < to then
		add(x, to)
	end
	return out
end

-- The frost rim of `rows` (SlickLogic.rows) over ice whose top is `top`: strips that butt without
-- overlapping. A row no wider than two rims is rim all across.
function SlickLogic.rim(rows: { StepRows.Rect }, top: number): { PartSpec }
	local w, inset = SlickLogic.RIM, SlickLogic.INSET
	local y0, y1 = top - SlickLogic.SINK, top + SlickLogic.RIM_UP
	local out: { PartSpec } = {}
	local function add(x0: number, x1: number, z0: number, z1: number)
		if x1 - x0 > 0.05 and z1 - z0 > 0.05 then
			table.insert(out, {
				cframe = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
				size = Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			})
		end
	end
	local EPS = 1e-6
	-- an end strip keeps INSET off the ice's edge in z too where no row goes on past it there
	local function zEnds(r: StepRows.Rect, x: number): (number, number)
		local z0 = if StepRows.inside(rows, x, r.z0 - 0.05) then r.z0 else r.z0 + inset
		local z1 = if StepRows.inside(rows, x, r.z1 + 0.05) then r.z1 else r.z1 - inset
		return z0, z1
	end
	for _, r in rows do
		if r.x1 - r.x0 <= 2 * w + 0.1 then
			local z0, z1 = zEnds(r, (r.x0 + r.x1) / 2)
			add(r.x0 + inset, r.x1 - inset, z0, z1)
			continue
		end
		local a0, a1 = zEnds(r, r.x0 + w / 2)
		add(r.x0 + inset, r.x0 + w, a0, a1)
		local b0, b1 = zEnds(r, r.x1 - w / 2)
		add(r.x1 - w, r.x1 - inset, b0, b1)
		local below: { { number } }, above: { { number } } = {}, {}
		for _, q in rows do
			if math.abs(q.z1 - r.z0) < EPS then
				table.insert(below, { q.x0, q.x1 })
			elseif math.abs(q.z0 - r.z1) < EPS then
				table.insert(above, { q.x0, q.x1 })
			end
		end
		for _, s in uncovered(r.x0 + w, r.x1 - w, below) do
			add(s[1], s[2], r.z0 + inset, r.z0 + w)
		end
		for _, s in uncovered(r.x0 + w, r.x1 - w, above) do
			add(s[1], s[2], r.z1 - w, r.z1 - inset)
		end
	end
	return out
end

-- Whether a flat bar (centre `c`, half length `half` along `dir`, half width `hw`) lies on the ice of
-- `rows` with `keep` studs of ice round each corner.
local function onIce(rows: { StepRows.Rect }, c: Vector3, dir: Vector3, half: number, hw: number, keep: number): boolean
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			local q = c + dir * (half * a) + side * (hw * b)
			for _, o in { Vector2.new(keep, 0), Vector2.new(-keep, 0), Vector2.new(0, keep), Vector2.new(0, -keep) } do
				if not StepRows.inside(rows, q.X + o.X, q.Z + o.Y) then
					return false
				end
			end
		end
	end
	return true
end

-- The glints of a sheet: up to `count` pairs of parallel bars (a long one and a short one beside it) at a
-- slant, each pair its own length, slant and side, where they fit on the ice clear of the rim and of each
-- other; fewer when the ice has no room. `rng` is the caller's own stream.
function SlickLogic.glints(
	lobes: { Lobe },
	rows: { StepRows.Rect },
	top: number,
	count: number,
	rng: Random
): { PartSpec }
	local out: { PartSpec } = {}
	local y0, y1 = top - SlickLogic.SINK, top + SlickLogic.GLINT_UP
	local hw = SlickLogic.GLINT_W / 2
	local keep = SlickLogic.RIM + SlickLogic.GLINT_KEEP
	local placed: { Vector3 } = {}
	for _ = 1, count do
		for _ = 1, 40 do
			local lobe = lobes[rng:NextInteger(1, #lobes)]
			local a = rng:NextNumber(0, 2 * math.pi)
			local d = lobe.r * math.sqrt(rng:NextNumber(0, 0.7))
			local c = Vector3.new(lobe.x + math.cos(a) * d, (y0 + y1) / 2, lobe.z + math.sin(a) * d)
			local yaw = math.rad(rng:NextNumber(SlickLogic.GLINT_YAW[1], SlickLogic.GLINT_YAW[2]))
				* (if rng:NextNumber() < 0.5 then -1 else 1)
			local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
			local long = rng:NextNumber(SlickLogic.GLINT_LEN[1], SlickLogic.GLINT_LEN[2])
			local short = long * SlickLogic.GLINT_SHORT
			local side = Vector3.new(-dir.Z, 0, dir.X)
			local c2 = c + side * SlickLogic.GLINT_GAP - dir * (long * 0.12)
			local far = true
			for _, p in placed do
				if Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude < long + 4 then
					far = false
				end
			end
			if far and onIce(rows, c, dir, long / 2, hw, keep) and onIce(rows, c2, dir, short / 2, hw, keep) then
				table.insert(
					out,
					{ cframe = CFrame.lookAt(c, c + dir), size = Vector3.new(SlickLogic.GLINT_W, y1 - y0, long) }
				)
				table.insert(
					out,
					{ cframe = CFrame.lookAt(c2, c2 + dir), size = Vector3.new(SlickLogic.GLINT_W, y1 - y0, short) }
				)
				table.insert(placed, c)
				break
			end
		end
	end
	return out
end

-- Player drift on a sheet (R32): the horizontal velocity `v` after `dt` seconds of asking for `want`
-- (both horizontal, studs/s): it moves towards `want` by at most accel x dt and never exceeds `walk`.
function SlickLogic.drift(v: Vector3, want: Vector3, walk: number, dt: number, accel: number?): Vector3
	local a = math.max(0, accel or SlickLogic.ACCEL)
	local w = Vector3.new(want.X, 0, want.Z)
	if w.Magnitude > walk then
		w = w.Unit * walk
	end
	local cur = Vector3.new(v.X, 0, v.Z)
	local delta = w - cur
	local step = a * math.max(0, dt)
	local nextV = if delta.Magnitude <= step then w else cur + delta.Unit * step
	if nextV.Magnitude > walk then
		nextV = nextV.Unit * walk
	end
	return nextV
end

return SlickLogic
