--!strict
-- What a zone's ice blocks are and where they appear (GAME_SPEC R1, R20, §3 Ice block classes, §4
-- Ice; spec rev 20, owner 2026-12-04: rarer Epic and Legendary on view, no fixed places; rev 29, owner
-- 2026-12-04: blocks cover the whole zone evenly, no clusters, the far end as full as the near end).
-- Pure rules:
-- * Class: a refilled slot rolls its class from the per-spawn weights (EconomyData
--   `classes[].spawnWeight`) among the classes still below their cap in that zone (`spawnCap`,
--   overridden per zone by `zones[].spawnCaps`); the pet's rarity then comes from the class pool
--   (IceLogic.rollClass). No purchase enters either roll.
-- * Place: best-candidate sampling (Mitchell's algorithm, `find`): TRIES random points over the whole
--   zone depth (bigger classes lean deeper), keeping those outside the gate zones and the corridor in
--   front of the exit, clear of the landmark and the path, the class gap from every other block and
--   clear of players; the one farthest from the zone's other blocks wins, provided the engine reports
--   the block's box (queryBox) free of props and walls (Systems/Ice), else the next farthest. The
--   world builder (world/Biome.luau) writes each zone's field (path, landmark) on its `IceField`
--   folder (toAttributes) and keeps its decor clearings (Biome.CLEARINGS) and the same gates and
--   sightline.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local IceClasses = require(script.Parent.Parent.Config.IceClasses)
local Pets = require(script.Parent.Parent.Config.Pets)
local IceLogic = require(script.Parent.IceLogic)

local IceSpawnLogic = {}

IceSpawnLogic.PER_ZONE = EconomyData.blocksPerZone :: number
assert(
	type(IceSpawnLogic.PER_ZONE) == "number" and IceSpawnLogic.PER_ZONE >= 1,
	"EconomyData.blocksPerZone must be a positive number"
)

-- zone id -> class id -> cap in that zone (EconomyData zones[].spawnCaps), checked at load
local ZONE_CAPS: { [string]: { [string]: number } } = {}
for _, z in EconomyData.zones do
	local caps = z.spawnCaps
	if caps ~= nil then
		assert(type(caps) == "table", `EconomyData zone {z.id}: spawnCaps must be an object`)
		for classId, n in caps do
			assert(IceClasses.byId[classId] ~= nil, `EconomyData zone {z.id}: spawnCaps names unknown class {classId}`)
			assert(type(n) == "number" and n >= 0 and n == math.floor(n), `EconomyData zone {z.id}: bad cap {classId}`)
		end
		ZONE_CAPS[z.id] = caps
	end
end

export type Band = { t0: number, t1: number, gap: number, bias: number }

-- Where blocks may stand, by class (§3 Placement): the depth range (t: 0 = the zone's entry edge,
-- 1 = its exit edge), the depth bias and the minimum distance between block centres. Since rev 29
-- every class may stand anywhere from the entry buffer (DEPTH_T0) to the exit buffer (DEPTH_T1); a
-- candidate's depth is t0 + (t1 - t0) * u ^ (1 / bias) for a uniform u, so bias 1 is uniform and a
-- larger bias leans deeper (density grows with depth ^ (bias - 1)): Small uniform, Medium slightly
-- deeper, Large, Titan and Core increasingly deep (median depth 0.50 / 0.56 / 0.62 / 0.70 / 0.75).
-- Rev 151: the `ember` band (the removed Ember block's entry band) is gone.
IceSpawnLogic.DEPTH_T0 = 0.06
IceSpawnLogic.DEPTH_T1 = 0.93
IceSpawnLogic.BANDS = {
	small = { t0 = 0.06, t1 = 0.93, gap = 13, bias = 1 },
	medium = { t0 = 0.06, t1 = 0.93, gap = 15, bias = 1.25 },
	large = { t0 = 0.06, t1 = 0.93, gap = 18, bias = 1.6 },
	titan = { t0 = 0.06, t1 = 0.93, gap = 22, bias = 2.2 },
	core = { t0 = 0.06, t1 = 0.93, gap = 24, bias = 3 },
} :: { [string]: Band }

IceSpawnLogic.SIDE_MARGIN = 16 -- block centres stay this far inside the zone's long sides
-- Gate zones: |x| < GATE_HALF from the zone axis within ENTRY_GATE of the entry edge or EXIT_GATE of
-- the exit edge (the passages and their floors).
IceSpawnLogic.GATE_HALF = 30
IceSpawnLogic.ENTRY_GATE = 34
IceSpawnLogic.EXIT_GATE = 30
-- The sightline to the exit barrier (visual review #3): |x| < SIGHT_HALF within SIGHT_DEPTH of the
-- exit edge. Decor keeps all of it clear. Blocks keep its corridor straight in front of the exit gate
-- clear (|x| < GATE_HALF over the same depth), so a Titan or Core block never stands in front of the
-- barrier; beside it, where the Core's clearing is, they may stand (the Core spot of the fixed layout).
IceSpawnLogic.SIGHT_HALF = 48
IceSpawnLogic.SIGHT_DEPTH = 75
IceSpawnLogic.PATH_CLEAR = 3 -- studs between a block's footprint and the path's edge
IceSpawnLogic.LANDMARK_CLEAR = 8 -- studs between a block's footprint and the landmark's radius
IceSpawnLogic.PLAYER_CLEAR = 6 -- studs between a block's footprint and any character
-- The engine query (Systems/Ice): the block's own box grown by QUERY_MARGIN on every side, from
-- QUERY_FLOOR (above the flat ground patches) to 1 stud over the block's top.
IceSpawnLogic.QUERY_MARGIN = 1.5
IceSpawnLogic.QUERY_FLOOR = 0.5
IceSpawnLogic.TRIES = 24 -- candidates per refill attempt (all ranked); a slot that finds no place tries next second
IceSpawnLogic.YAW_JITTER = 0.9 -- radians: blocks face the zone entry +- 0.45

export type Field = {
	biome: string,
	origin: Vector3, -- the zone's centre on the ground
	halfX: number, -- half the zone's width (X)
	halfZ: number, -- half the zone's length (Z); the entry edge is at origin.Z + halfZ
	path: { Vector3 }, -- the winding path's centre line, entry to exit
	pathWidth: number,
	landmark: Vector3,
	landmarkRadius: number,
	-- ZON-08 (R32): whether a block footprint of `radius` at `p` touches a slick sheet (SlickLogic.blocks
	-- over the zone's built sheets). Systems/Ice sets it once the world has built the zone's `Slick`
	-- folder; nil = no sheets. Not an IceField attribute (the sheets come from the field and the seed).
	onSheet: ((p: Vector3, radius: number) -> boolean)?,
	-- SCAR-05: whether a block footprint of `radius` at `p` lies in a place the field keeps clear (the
	-- Heartwood's court and roots: HeartwoodLayout.fieldSpot). Systems/Ice sets it for the Heartwood's
	-- field; nil = none. Not an IceField attribute.
	keepOut: ((p: Vector3, radius: number) -> boolean)?,
}

export type Other = { pos: Vector3, gap: number } -- another block: its centre and class gap

local function flat(v: Vector3): number
	return math.sqrt(v.X * v.X + v.Z * v.Z)
end

local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (ap - ab * t).Magnitude
end

function IceSpawnLogic.band(classId: string): Band
	return IceSpawnLogic.BANDS[classId] or IceSpawnLogic.BANDS.small
end

-- z of depth t in the zone (the chain runs towards -Z).
function IceSpawnLogic.depthZ(field: Field, t: number): number
	return field.origin.Z + field.halfZ - t * 2 * field.halfZ
end

function IceSpawnLogic.depthOf(field: Field, p: Vector3): number
	return (field.origin.Z + field.halfZ - p.Z) / (2 * field.halfZ)
end

-- `radius` (a block's footprint, default 0) grows the zone so no part of the footprint enters it.
function IceSpawnLogic.inGate(field: Field, p: Vector3, radius: number?): boolean
	local r = radius or 0
	local lx, lz = p.X - field.origin.X, p.Z - field.origin.Z
	return (lz > field.halfZ - IceSpawnLogic.ENTRY_GATE - r or lz < -field.halfZ + IceSpawnLogic.EXIT_GATE + r)
		and math.abs(lx) < IceSpawnLogic.GATE_HALF + r
end

-- The decor's sightline (Biome.luau).
function IceSpawnLogic.inSightline(field: Field, p: Vector3): boolean
	local lx, lz = p.X - field.origin.X, p.Z - field.origin.Z
	return lz < -field.halfZ + IceSpawnLogic.SIGHT_DEPTH and math.abs(lx) < IceSpawnLogic.SIGHT_HALF
end

-- The blocks' part of the sightline: the corridor in front of the exit gate.
function IceSpawnLogic.inCorridor(field: Field, p: Vector3, radius: number?): boolean
	local r = radius or 0
	local lx, lz = p.X - field.origin.X, p.Z - field.origin.Z
	return lz < -field.halfZ + IceSpawnLogic.SIGHT_DEPTH + r and math.abs(lx) < IceSpawnLogic.GATE_HALF + r
end

-- Horizontal distance from `p` to the path's centre line.
function IceSpawnLogic.pathDistance(field: Field, p: Vector3): number
	local best = math.huge
	for i = 1, #field.path - 1 do
		best = math.min(best, segDist(p, field.path[i], field.path[i + 1]))
	end
	return best
end

-- Radius of a block's footprint: half the diagonal of its X/Z size (any facing fits inside it).
function IceSpawnLogic.footprint(size: Vector3): number
	return math.sqrt(size.X * size.X + size.Z * size.Z) / 2
end

-- A random point on the ground in the class's depth range: x uniform between the side margins,
-- depth leaning deeper by the class's bias.
function IceSpawnLogic.candidate(field: Field, classId: string, rng: Random): Vector3
	local b = IceSpawnLogic.band(classId)
	local x = field.origin.X + (rng:NextNumber() * 2 - 1) * (field.halfX - IceSpawnLogic.SIDE_MARGIN)
	local z = IceSpawnLogic.depthZ(field, b.t0 + (b.t1 - b.t0) * rng:NextNumber() ^ (1 / b.bias))
	return Vector3.new(x, field.origin.Y, z)
end

-- Why `p` cannot hold a block of `classId` whose footprint radius is `radius` ("band", "gate",
-- "sightline", "landmark", "keepout", "path", "slick", "gap", "player"), or nil when it can. `others` are
-- the zone's blocks, `players` the characters' positions. "slick" (ZON-08, R32): blocks never stand on a
-- sheet. "keepout" (SCAR-05): the field's own clear places (Field.keepOut).
function IceSpawnLogic.reject(
	field: Field,
	classId: string,
	p: Vector3,
	radius: number,
	others: { Other },
	players: { Vector3 }
): string?
	local b = IceSpawnLogic.band(classId)
	local t = IceSpawnLogic.depthOf(field, p)
	if
		math.abs(p.X - field.origin.X) > field.halfX - IceSpawnLogic.SIDE_MARGIN + 1e-6
		or t < b.t0 - 1e-6
		or t > b.t1 + 1e-6
	then
		return "band"
	end
	if IceSpawnLogic.inGate(field, p, radius) then
		return "gate"
	end
	if IceSpawnLogic.inCorridor(field, p, radius) then
		return "sightline"
	end
	if flat(p - field.landmark) < field.landmarkRadius + IceSpawnLogic.LANDMARK_CLEAR + radius then
		return "landmark"
	end
	if field.keepOut and field.keepOut(p, radius) then
		return "keepout"
	end
	if IceSpawnLogic.pathDistance(field, p) < field.pathWidth / 2 + IceSpawnLogic.PATH_CLEAR + radius then
		return "path"
	end
	if field.onSheet and field.onSheet(p, radius) then
		return "slick"
	end
	for _, o in others do
		if flat(o.pos - p) < math.max(b.gap, o.gap) then
			return "gap"
		end
	end
	for _, q in players do
		if flat(q - p) < radius + IceSpawnLogic.PLAYER_CLEAR then
			return "player"
		end
	end
	return nil
end

-- The block's frame at `p` (centre of its bottom face): facing the zone entry, with a random jitter.
function IceSpawnLogic.facing(field: Field, p: Vector3, rng: Random): CFrame
	local dx = field.origin.X - p.X
	local dz = field.origin.Z + field.halfZ - p.Z
	local yaw = math.atan2(-dx, -dz) + (rng:NextNumber() - 0.5) * IceSpawnLogic.YAW_JITTER
	return CFrame.new(p) * CFrame.Angles(0, yaw, 0)
end

-- The box Systems/Ice asks the engine about for a block of `size` at `cf` (bottom-face frame).
function IceSpawnLogic.queryBox(cf: CFrame, size: Vector3): (CFrame, Vector3)
	local bottom, top = IceSpawnLogic.QUERY_FLOOR, size.Y + 1
	local m = IceSpawnLogic.QUERY_MARGIN
	return cf * CFrame.new(0, (bottom + top) / 2, 0), Vector3.new(size.X + 2 * m, top - bottom, size.Z + 2 * m)
end

-- How much room `p` has for best-candidate sampling: the distance to the nearest other block, with
-- each long side of the zone counted as a mirrored neighbour (twice the distance to that side), so
-- the spread does not push blocks against the walls.
function IceSpawnLogic.spread(field: Field, p: Vector3, others: { Other }): number
	local d = 2 * (field.halfX - math.abs(p.X - field.origin.X))
	for _, o in others do
		d = math.min(d, flat(o.pos - p))
	end
	return d
end

-- Best-candidate placement (Mitchell's algorithm, rev 29): TRIES random candidates in the class's
-- range, those `reject` accepts ranked by `spread` (most room first); the first whose query box
-- `blocked` reports free, as the block's frame; nil when none fits this time. Every candidate is
-- drawn before any facing jitter, so a clone of `rng` taken before the call replays them.
function IceSpawnLogic.find(
	field: Field,
	classId: string,
	size: Vector3,
	others: { Other },
	players: { Vector3 },
	rng: Random,
	blocked: (CFrame, Vector3) -> boolean
): CFrame?
	local radius = IceSpawnLogic.footprint(size)
	local ranked: { { p: Vector3, room: number } } = {}
	for _ = 1, IceSpawnLogic.TRIES do
		local p = IceSpawnLogic.candidate(field, classId, rng)
		if IceSpawnLogic.reject(field, classId, p, radius, others, players) == nil then
			table.insert(ranked, { p = p, room = IceSpawnLogic.spread(field, p, others) })
		end
	end
	table.sort(ranked, function(a, b)
		return a.room > b.room
	end)
	for _, c in ranked do
		local cf = IceSpawnLogic.facing(field, c.p, rng)
		local boxCf, boxSize = IceSpawnLogic.queryBox(cf, size)
		if not blocked(boxCf, boxSize) then
			return cf
		end
	end
	return nil
end

-- Class roll --------------------------------------------------------------------------------------------

-- A class's cap in one zone: the zone's override (EconomyData zones[].spawnCaps), else the class's
-- `spawnCap`; nil = no cap.
function IceSpawnLogic.cap(biomeId: string, classId: string): number?
	local zone = ZONE_CAPS[biomeId]
	local override = zone and zone[classId]
	if override ~= nil then
		return override
	end
	local c = IceClasses.byId[classId]
	return if c then c.spawnCap else nil
end

-- Weights of the classes a refilled slot of zone `biomeId` may roll, given the zone's class counts
-- (blocks on view plus rolls waiting for a place): every class below its cap, at its spawn weight.
function IceSpawnLogic.classWeights(biomeId: string, counts: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for _, c in IceClasses.list do
		local cap = IceSpawnLogic.cap(biomeId, c.id)
		if c.spawnWeight > 0 and (cap == nil or (counts[c.id] or 0) < cap) then
			out[c.id] = c.spawnWeight
		end
	end
	return out
end

-- The class of a refilled slot (R1, rev 20).
function IceSpawnLogic.pickClass(biomeId: string, counts: { [string]: number }, rng: Random): string
	local weights = IceSpawnLogic.classWeights(biomeId, counts)
	local total = 0
	for _, w in weights do
		total += w
	end
	local first = IceClasses.list[1].id
	if total <= 0 then
		return first
	end
	local x = rng:NextNumber() * total
	local last = first
	for _, c in IceClasses.list do -- class order: deterministic for a seeded rng
		local w = weights[c.id]
		if w then
			last = c.id
			x -= w
			if x <= 0 then
				return c.id
			end
		end
	end
	return last
end

-- Refill of a zone's free slots (R1, R20; Codex checkpoint finding 3 and full audit 2.6, 2026-12-04) ----

-- A rolled block waiting for a place and the refill passes (seconds) it has found none.
export type Waiting = { roll: IceLogic.Roll, tries: number }
-- One zone's waiting rolls, kept between passes: each free slot's own roll, and the rolls their slot
-- handed back after PENDING_TRIES failed passes (oldest first).
export type Refill = { pending: { [number]: Waiting }, held: { Waiting } }

IceSpawnLogic.PENDING_TRIES = 30 -- failed passes before a slot hands its roll back and rolls again
IceSpawnLogic.MAX_HELD = 4 -- held rolls kept per zone; past it the oldest is dropped (a zone blocked for minutes)

function IceSpawnLogic.newRefill(): Refill
	return { pending = {}, held = {} }
end

-- Every roll still waiting for a place in the zone: they count towards the class caps (classWeights).
function IceSpawnLogic.waiting(r: Refill): { IceLogic.Roll }
	local out: { IceLogic.Roll } = {}
	for _, w in r.pending do
		table.insert(out, w.roll)
	end
	for _, w in r.held do
		table.insert(out, w.roll)
	end
	return out
end

-- One refill pass (each second) over the zone's free slots `free` (slot indices). `draw()` rolls a
-- fresh block (class from the weights and caps counting the waiting rolls, then its pet);
-- `place(roll, slot)` looks for a place and spawns the block in that slot, returning whether it did.
-- For each free slot a held roll goes first (the oldest that fits; a held roll that found no place is
-- not tried again in the same pass), else the slot's own roll, drawn when it has none. A slot roll
-- that finds no place for PENDING_TRIES passes is handed to `held` and the slot draws again on the
-- next pass: a class that cannot fit never keeps its slot empty and its cap taken forever (checkpoint
-- finding 3), and the roll is not lost either, so hard-to-place classes (Titan, Core) keep their
-- share of the spawns (audit 2.6). A slot taken by a held roll hands its own roll to `held`.
function IceSpawnLogic.refill(
	r: Refill,
	free: { number },
	draw: () -> IceLogic.Roll,
	place: (IceLogic.Roll, number) -> boolean
)
	local failed: { [Waiting]: boolean } = {}
	for _, slot in free do
		local taken = false
		for k, w in r.held do
			if not failed[w] then
				if place(w.roll, slot) then
					table.remove(r.held, k)
					taken = true
					break
				end
				failed[w] = true
			end
		end
		local own = r.pending[slot]
		if taken then
			if own then
				r.pending[slot] = nil
				table.insert(r.held, own)
			end
		else
			if not own then
				own = { roll = draw(), tries = 0 }
				r.pending[slot] = own
			end
			local w = own :: Waiting
			if place(w.roll, slot) then
				r.pending[slot] = nil
			else
				w.tries += 1
				if w.tries >= IceSpawnLogic.PENDING_TRIES then
					r.pending[slot] = nil
					table.insert(r.held, w)
					failed[w] = true
				end
			end
		end
	end
	while #r.held > IceSpawnLogic.MAX_HELD do
		table.remove(r.held, 1)
	end
end

-- Expected blocks of each class in a zone's slots: `fresh` = the spawn shares of the classes the
-- zone allows (a zone whose blocks are all cracked alike), `settled` = every capped class at its cap
-- and the rest by share (a zone where nobody cracks the capped classes, the usual case for Titan and
-- Core: their heat is ahead of the heaters players hold while they play that zone).
function IceSpawnLogic.classCounts(biomeId: string, kind: "fresh" | "settled"): { [string]: number }
	local out: { [string]: number } = {}
	local free, total = IceSpawnLogic.PER_ZONE, 0
	for _, c in IceClasses.list do
		local cap = IceSpawnLogic.cap(biomeId, c.id)
		if cap == 0 or c.spawnWeight <= 0 then
			out[c.id] = 0
		elseif kind == "settled" and cap ~= nil then
			out[c.id] = cap
			free -= cap
		else
			total += c.spawnWeight
		end
	end
	for _, c in IceClasses.list do
		if out[c.id] == nil then
			out[c.id] = if total > 0 then free * c.spawnWeight / total else 0
		end
	end
	return out
end

-- Expected blocks of each rarity on view in a zone holding `counts` blocks per class (each class's
-- rarity pool restricted to the zone and to the species the class may hold, IceLogic.classOdds; rev
-- 37). GAME_SPEC §3 quotes these numbers.
function IceSpawnLogic.onView(biomeId: string, counts: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for _, c in IceClasses.list do
		local n = counts[c.id] or 0
		if n > 0 then
			for spId, p in IceLogic.classOdds(biomeId, c.id) do
				local rarity = Pets.byId[spId].rarity
				out[rarity] = (out[rarity] or 0) + n * p
			end
		end
	end
	return out
end

-- Field attributes -------------------------------------------------------------------------------------

-- The attributes world/Biome.luau sets on a zone's `IceField` folder.
function IceSpawnLogic.toAttributes(field: Field): { [string]: any }
	local a: { [string]: any } = {
		Biome = field.biome,
		Origin = field.origin,
		HalfX = field.halfX,
		HalfZ = field.halfZ,
		PathWidth = field.pathWidth,
		PathCount = #field.path,
		Landmark = field.landmark,
		LandmarkRadius = field.landmarkRadius,
	}
	for i, p in field.path do
		a[`Path{i}`] = p
	end
	return a
end

-- A zone's field from its `IceField` attributes, or nil when one is missing or of the wrong type.
function IceSpawnLogic.fromAttributes(a: { [string]: any }): Field?
	local count = a.PathCount
	if
		type(a.Biome) ~= "string"
		or typeof(a.Origin) ~= "Vector3"
		or type(a.HalfX) ~= "number"
		or type(a.HalfZ) ~= "number"
		or type(a.PathWidth) ~= "number"
		or type(count) ~= "number"
		or count < 2
		or typeof(a.Landmark) ~= "Vector3"
		or type(a.LandmarkRadius) ~= "number"
	then
		return nil
	end
	local path: { Vector3 } = {}
	for i = 1, count do
		local p = a[`Path{i}`]
		if typeof(p) ~= "Vector3" then
			return nil
		end
		table.insert(path, p)
	end
	return {
		biome = a.Biome,
		origin = a.Origin,
		halfX = a.HalfX,
		halfZ = a.HalfZ,
		path = path,
		pathWidth = a.PathWidth,
		landmark = a.Landmark,
		landmarkRadius = a.LandmarkRadius,
	}
end

-- Crowd slots (spec rev 112, 16 players per server; R1) ----------------------------------------------

-- A zone with more than CROWD_FROM players in it keeps one more block slot per player above that, at
-- most CROWD_EXTRA more (Systems/Ice counts the characters in each zone once a second). With up to
-- CROWD_FROM players a zone keeps PER_ZONE, as before. `tools/sim/crowd_sim.mjs --check` measures it.
IceSpawnLogic.CROWD_FROM = 10
IceSpawnLogic.CROWD_EXTRA = 6

-- The slots zone keeps with `players` in it.
function IceSpawnLogic.slotsFor(players: number): number
	local n = if type(players) == "number" and players == players then math.floor(players) else 0
	return IceSpawnLogic.PER_ZONE + math.clamp(n - IceSpawnLogic.CROWD_FROM, 0, IceSpawnLogic.CROWD_EXTRA)
end

return IceSpawnLogic
