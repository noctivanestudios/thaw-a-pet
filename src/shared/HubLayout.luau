--!strict
-- Fixed positions in the lobby "Thawing Square" (GAME_SPEC §7 rev 3) shared by the world builder and
-- the server systems: 16 equal bases (spec rev 112, 16 players per server; was 10), twelve in two columns
-- facing the plaza and four in a south row facing north (rev 142), their pedestals and spawn (no starter blocks
-- since spec rev 19), the order a joiner gets them in, the heat tower, the Core Ice crater and the
-- open gate to zone 1 on the north side (the zone chain continues towards -Z). Pure data: no Instances.

local Biomes = require(script.Parent.Config.Biomes)

local HubLayout = {}

HubLayout.GROUND_Y = 0
HubLayout.BASE_COUNT = 16 -- one per player (MaxPlayers 16, rev 112; was 10)
-- pens about 20 % larger than rev 3's 32 x 30 (owner playtest 2026-12-03)
HubLayout.BASE_WIDTH = 38 -- along the column (Z; X in the south row)
HubLayout.BASE_DEPTH = 36 -- away from the plaza (X; Z in the south row)
-- walkable lobby interior (walls stand outside it)
HubLayout.LOBBY_HALF_X = 200
HubLayout.LOBBY_MIN_Z = Biomes.LOBBY_EDGE_Z -- north edge, the gate to zone 1
HubLayout.LOBBY_MAX_Z = 197 -- rev 112: 27 studs further south for the south pens (was 170)
HubLayout.GATE_WIDTH = 36

HubLayout.TOWER_CENTER = Vector3.new(0, 0, 18)
-- Centred on the approach from Core Ice. Also used by the companion clearance pass.
HubLayout.SPOTLIGHT_CENTER = HubLayout.TOWER_CENTER - Vector3.new(0, 0, 24.5)
HubLayout.SPOTLIGHT_SIZE = Vector3.new(10.6, 0.48, 8.6)
HubLayout.LIGHTNING_TIP = HubLayout.TOWER_CENTER + Vector3.new(0, 70, 0)
HubLayout.CORE_CENTER = Vector3.new(0, 0, -72)
HubLayout.CORE_RADIUS = 16

local BASE_Z = { -104, -52, 0, 52, 104, 156 }
local BASE_X = 158
-- Pens 11-16, west to east (rev 112; rev 142 places). Rev 142 (owner 2026-12-08: "it doesn't look
-- symmetric; the side pen slightly overlaps the free space of the central one"): a south row of six
-- reached 150 studs out, past the columns' fronts (x 140), so its end pens stood in the column walks'
-- line with their aprons over pens 5 and 10. Now each column holds six pens (11 west, 16 east, 52
-- studs on from pens 5 and 10 like the rest) and pens 12-15 stand in a south row between the column
-- walks, facing north (at the Heat Tower and the gate): centres 52 studs apart like the columns', a
-- 14-stud gap at the main walk's line and 12 studs from the end kerbs to the column walks (the gap
-- between two kerbs); back walls 24 studs from the south wall, as the columns' are from the side
-- walls. Pens 1-10 keep their rev 7 places (tools/sim/economy_model.mjs reads the two lines above).
local SOUTH_X = { -78, -26, 26, 78 }
HubLayout.SOUTH_Z = 155 -- the south row's centre line
-- The south promenade under the row's fronts (world/Hub): it joins both column walks and the main walk.
HubLayout.SOUTH_WALK_Z = 125
HubLayout.SOUTH_WALK_WIDTH = 36
HubLayout.SOUTH_WALK_HALF_X = 145 -- ends a stud inside the column walks' outer edges (a shared side face flickers)

export type BaseLayout = {
	index: number,
	cframe: CFrame, -- base centre on the ground, LookVector points at the plaza
	spawn: CFrame, -- player spawn at the pen's front, facing the gate to zone 1 (rev 19)
	pedestals: { CFrame }, -- 14 exhibit spots (top surface)
	collector: CFrame,
	sign: CFrame,
}

local function baseFrame(index: number): CFrame
	if index >= 12 and index <= 15 then
		local pos = Vector3.new(SOUTH_X[index - 11], 0, HubLayout.SOUTH_Z)
		return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
	end
	-- the columns: 1-5 west and 6-10 east (rev 7), 11 and 16 their sixth pens (rev 142)
	local east = index > 5 and index ~= 11
	local z = BASE_Z[if index > 10 then 6 else ((index - 1) % 5) + 1]
	local x = if east then BASE_X else -BASE_X
	local pos = Vector3.new(x, 0, z)
	local look = Vector3.new(if east then -1 else 1, 0, 0)
	return CFrame.lookAt(pos, pos + look)
end

-- Pedestals in two stepped tiers (an intentional gallery, not scattered dressing): 7 low in front,
-- 7 raised behind. Local offsets: X right, Z backwards from the base front. Tops (where pets stand)
-- sit a plinth's height above their step; the base floor's top is at 0.8.
HubLayout.PEDESTAL_HEIGHT = 0.8
HubLayout.PEDESTAL_LOW_TOP = 1.9
HubLayout.PEDESTAL_HIGH_TOP = 3.9

local function pedestalOffsets(): { Vector3 }
	local out = {}
	local half = HubLayout.BASE_WIDTH / 2 - 5
	local step = 2 * half / 6
	for i = 1, 7 do
		local x = -half + (i - 1) * step
		local zBow = math.abs(i - 4) * 0.6
		table.insert(out, Vector3.new(x, HubLayout.PEDESTAL_LOW_TOP, 1 + zBow))
	end
	for i = 1, 7 do
		local x = -half + (i - 1) * step
		local zBow = math.abs(i - 4) * 0.6
		table.insert(out, Vector3.new(x, HubLayout.PEDESTAL_HIGH_TOP, 7 + zBow))
	end
	return out
end

local PEDESTALS = pedestalOffsets()
-- the 14 pedestal tops in the pen's local frame (X right, Y up from the pen's ground, Z backwards from
-- the front; spec rev 130: ExhibitLogic.slotRoom reads them)
HubLayout.PEDESTAL_OFFSETS = table.freeze(table.clone(PEDESTALS))
-- The gallery steps under the pedestals (world/Hub TierLow / TierHigh): centre Z and depth along Z in the
-- pen's local frame, so the high step's front face (the riser behind the front row) is at
-- TIER_HIGH_Z - TIER_DEPTH / 2. The back wall's inner face is at BASE_DEPTH / 2 - BACK_WALL.
HubLayout.TIER_LOW_Z = 2.2
HubLayout.TIER_HIGH_Z = 8.2
HubLayout.TIER_DEPTH = 6
HubLayout.BACK_WALL = 2
-- Nothing of the awning (its valance, its icicles) hangs below this height over the gallery (pen-local
-- Y; world/Hub sizes the awning's icicles to it): the back row's pets stand under it (spec rev 130).
HubLayout.GALLERY_CLEAR = 8.25

-- Spec rev 142 (owner 2026-12-08: "the side pen slightly overlaps the free space of the central one"):
-- every pen's plate and apron, the rects tests/HubPens.spec keeps apart. Pen-local: X right, Z backwards
-- from the pen's centre. The gatepost lanterns stand on the kerb's front corners and the flag behind the
-- back right corner (world/Hub builds them here).
HubLayout.LANTERN_X = HubLayout.BASE_WIDTH / 2 + 1.5
HubLayout.LANTERN_Z = -HubLayout.BASE_DEPTH / 2 - 1
HubLayout.FLAG_X = HubLayout.BASE_WIDTH / 2 + 1.4
HubLayout.FLAG_Z = HubLayout.BASE_DEPTH / 2 - 0.6
-- The plate: everything of the pen on the ground (kerb, floor, fences, lanterns, flag, sign, pad); the
-- lantern roofs (2.3 across) reach furthest out at the sides and the front, the kerb at the back.
-- tests/World.spec checks every part of every built pen lies inside it.
HubLayout.PLATE_HALF_X = HubLayout.LANTERN_X + 1.15
HubLayout.PLATE_FRONT = HubLayout.LANTERN_Z - 1.15
HubLayout.PLATE_BACK = HubLayout.BASE_DEPTH / 2 + 1
-- The apron: the free ground in front of the pen's floor, as wide as the plate: the walk it opens onto
-- (the column walks and the south promenade reach 30 studs out from the floors' fronts).
HubLayout.APRON = 30

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }

-- A pen-local rect (x0..x1 across, z0..z1 front to back) as a world rect on the ground (every pen faces
-- along X or Z, so the rect stays axis-aligned).
local function worldRect(cf: CFrame, x0: number, x1: number, z0: number, z1: number): Rect
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, x in { x0, x1 } do
		for _, z in { z0, z1 } do
			local p = cf * Vector3.new(x, 0, z)
			minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
			minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
		end
	end
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

function HubLayout.base(index: number): BaseLayout
	assert(index >= 1 and index <= HubLayout.BASE_COUNT, "base index")
	local cf = baseFrame(index)
	-- Local frame: -Z (LookVector) points at the plaza, +Z goes back into the base. Pets on pedestals
	-- face the plaza.
	local pedestals = {}
	for _, o in PEDESTALS do
		table.insert(pedestals, cf * CFrame.new(o.X, o.Y, o.Z))
	end
	local spawnPos = (cf * CFrame.new(0, 3, -HubLayout.BASE_DEPTH / 2)).Position
	-- a new player walks to zone 1 first (GAME_SPEC §9 rev 19): the spawn faces its gate
	return {
		index = index,
		cframe = cf,
		spawn = CFrame.lookAt(spawnPos, Vector3.new(0, spawnPos.Y, HubLayout.LOBBY_MIN_Z)),
		pedestals = pedestals,
		collector = cf * CFrame.new(13, 0, -11),
		sign = cf * CFrame.new(-14, 0, -13.5),
	}
end

-- The pen's plate on the ground, as a world rect (rev 142).
function HubLayout.plate(index: number): Rect
	local h = HubLayout.PLATE_HALF_X
	return worldRect(baseFrame(index), -h, h, HubLayout.PLATE_FRONT, HubLayout.PLATE_BACK)
end

-- The free ground in front of the pen's floor, as a world rect (rev 142).
function HubLayout.apron(index: number): Rect
	local h, front = HubLayout.PLATE_HALF_X, -HubLayout.BASE_DEPTH / 2
	return worldRect(baseFrame(index), -h, h, front - HubLayout.APRON, front)
end

-- The gate from the lobby to zone 1: centre of the opening on the lobby's north edge, facing out.
HubLayout.ZONE_GATE =
	CFrame.lookAt(Vector3.new(0, 0, HubLayout.LOBBY_MIN_Z), Vector3.new(0, 0, HubLayout.LOBBY_MIN_Z - 1))

-- The order a joiner gets a free pen in (rev 112, Systems/Exhibit via ExhibitLogic.claimBase): nearest
-- the zone 1 gate first (flat distance from the pen's spawn), ties to the lower index. A server of up to
-- 10 players uses the ten nearest pens, 155-308 studs from the gate, so a new player's first walk is
-- never longer than with rev 7's ten pens; only the 11th to 16th player get a pen farther out (rev 142:
-- the south row 308 and 317 studs, the columns' sixth pens 355).
local function claimOrder(): { number }
	local gate = HubLayout.ZONE_GATE.Position
	local dist: { number } = {}
	local order: { number } = {}
	for i = 1, HubLayout.BASE_COUNT do
		local p = (baseFrame(i) * CFrame.new(0, 3, -HubLayout.BASE_DEPTH / 2)).Position
		dist[i] = Vector2.new(p.X - gate.X, p.Z - gate.Z).Magnitude
		order[i] = i
	end
	table.sort(order, function(a: number, b: number): boolean
		if math.abs(dist[a] - dist[b]) > 1e-6 then
			return dist[a] < dist[b]
		end
		return a < b
	end)
	return table.freeze(order)
end
HubLayout.CLAIM_ORDER = claimOrder()

-- Where a player who has no base yet spawns in the lobby (and the target of the Home guide then).
HubLayout.CENTER_SPAWN = CFrame.lookAt(Vector3.new(0, 3, 62), Vector3.new(0, 3, 0))

-- Zone arrival: just inside the zone's entry edge, facing into the zone (towards -Z).
function HubLayout.zoneArrival(zoneId: string): CFrame
	local b = Biomes.get(zoneId)
	local pos = Vector3.new(b.origin.X, 3, Biomes.entryZ(b) - 20)
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
end

return HubLayout
