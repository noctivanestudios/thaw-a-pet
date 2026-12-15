--!strict
-- The Heartwood (GAME_SPEC R46, §7; spec rev 147, SCAR-04): the Radiant Scar's second part, rev 148's
-- inner area. This module is the ONLY source of its coordinates: the walkable rect, the wall faces, the
-- gate passage through the Scar's far wall, the gate and its seal, the arrival, the entry band, the tree,
-- the court (the Great Ice, R47) and the field. The world (world/Bounds now, world/Heartwood with
-- SCAR-05), the server (Logic/WorldLimits, Logic/ZoneLogic, Systems/Zones; Systems/Ice and the Great
-- Ice later) and the client read it. Pure data, no Instances. Everything is derived from the Scar's
-- place in the chain (Config/Biomes), so the numbers below are the §5 targets of
-- docs/notes/RADIANT-SCAR-147.md: x -150..150, z -3906..-4246, centre (0, -4076), 300 x 340.

local Biomes = require(script.Parent.Config.Biomes)

local HeartwoodLayout = {}

-- One id serves the part (ZoneLogic.partAt), the profile stamp (`areas.inner`) and rev 148's species
-- condition (`area = "inner"`); "the Heartwood" is only its display name (UiText.heartwood).
HeartwoodLayout.PART = "inner"
HeartwoodLayout.ZONE = "sanctum" -- the zone it belongs to (one unlock price, one economy chain)
-- CollectionService tags of the gate model (attribute `Need`, set by Systems/Zones) and its seal
HeartwoodLayout.GATE_TAG = "HeartwoodGate"
HeartwoodLayout.SEAL_TAG = "HeartwoodSeal"

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Circle = { centre: Vector3, radius: number }

local scar = Biomes.byId[HeartwoodLayout.ZONE]
assert(scar and scar.index == #Biomes.list, "the Heartwood lies behind the last zone of the chain")

HeartwoodLayout.WIDTH = 300 -- wider than a zone (240), so the tree is framed from the gate
HeartwoodLayout.LENGTH = 340
-- every wall is a zone wall: ZONE_WALL_THICK (Logic/WorldLimits) thick, centred on its border line
HeartwoodLayout.WALL_THICK = 18
-- a wall face stands this far past the footprint at both ends (BORDER / 2 - WALL_THICK / 2), as a zone's
HeartwoodLayout.FACE_INSET = Biomes.BORDER / 2 - HeartwoodLayout.WALL_THICK / 2

local cx = scar.origin.X
local scarExit = Biomes.exitZ(scar) -- -3882: the Scar's footprint ends here
local entryZ = scarExit - Biomes.BORDER -- -3906: one border (the Scar's far wall) further on
local farZ = entryZ - HeartwoodLayout.LENGTH -- -4246

-- The walkable footprint (what a zone's `size` is): ZoneLogic.areaAt says "sanctum" in it.
HeartwoodLayout.RECT = table.freeze({
	minX = cx - HeartwoodLayout.WIDTH / 2,
	maxX = cx + HeartwoodLayout.WIDTH / 2,
	minZ = farZ,
	maxZ = entryZ,
}) :: Rect
HeartwoodLayout.CENTRE = Vector3.new(cx, 0, (entryZ + farZ) / 2)
HeartwoodLayout.SIZE = Vector2.new(HeartwoodLayout.WIDTH, HeartwoodLayout.LENGTH)

-- The floor inside its wall faces (what WorldLimits.zoneRect is for a zone): the side walls stand outside
-- the footprint; the entry face is the Heartwood side of the Scar's far wall and the far wall stands on a
-- line BORDER / 2 past the footprint. world/Bounds stands the invisible walls here; the world box, R13.
HeartwoodLayout.FACES = table.freeze({
	minX = HeartwoodLayout.RECT.minX,
	maxX = HeartwoodLayout.RECT.maxX,
	minZ = farZ - HeartwoodLayout.FACE_INSET,
	maxZ = entryZ + HeartwoodLayout.FACE_INSET,
}) :: Rect

-- The gate: one 36-stud opening at the Scar's axis through its far wall (the standard gate size), the
-- boundary lid over it at 25 (WorldLimits.GATE_TOP), the arch's posts at GATE_HEIGHT.
HeartwoodLayout.GATE_WIDTH = 36
HeartwoodLayout.GATE_TOP = 25
HeartwoodLayout.GATE_HEIGHT = 25
HeartwoodLayout.GATE_X = cx
HeartwoodLayout.GATE_Z = scarExit - Biomes.BORDER / 2 -- -3894: the border's centre line

-- The gate passage: through the Scar's far wall from the Scar's wall face (-3885) to the Heartwood's
-- (-3903), the gate's width. ZoneLogic.partAt counts it as the Heartwood (R46), so the seal stands at
-- its Scar end: a player whose Heartwood is closed can walk up to the seal without ever being in it.
HeartwoodLayout.PASSAGE = table.freeze({
	minX = cx - HeartwoodLayout.GATE_WIDTH / 2,
	maxX = cx + HeartwoodLayout.GATE_WIDTH / 2,
	minZ = HeartwoodLayout.FACES.maxZ,
	maxZ = scarExit - HeartwoodLayout.FACE_INSET,
}) :: Rect

-- The root seal (R46): collides for everyone, made passable locally for an open player (Controllers/
-- ZonesController), like a frost barrier's Seal (world/Biome: SEAL_HEIGHT, SEAL_THICK). Its Scar face
-- stands SEAL_PROUD in front of the Scar's wall face, so it never shares the wall's plane.
HeartwoodLayout.SEAL_HEIGHT = HeartwoodLayout.GATE_HEIGHT + 8
HeartwoodLayout.SEAL_THICK = 4
HeartwoodLayout.SEAL_PROUD = 0.2
HeartwoodLayout.SEAL_SIZE =
	Vector3.new(HeartwoodLayout.GATE_WIDTH, HeartwoodLayout.SEAL_HEIGHT, HeartwoodLayout.SEAL_THICK)
HeartwoodLayout.SEAL_CFRAME = CFrame.new(
	cx,
	HeartwoodLayout.SEAL_HEIGHT / 2,
	HeartwoodLayout.PASSAGE.maxZ + HeartwoodLayout.SEAL_PROUD - HeartwoodLayout.SEAL_THICK / 2
)

-- Where the QA move puts a player (3 studs up, facing in), 20 studs past the gate like a zone arrival.
HeartwoodLayout.ARRIVAL = CFrame.lookAt(Vector3.new(cx, 3, entryZ - 20), Vector3.new(cx, 3, entryZ - 21))

-- The entry band: the first 60 studs in (rev 148 put inner-only species' Ember blocks here; rev 151
-- removed Embers, nothing uses it yet).
HeartwoodLayout.ENTRY_BAND = table.freeze({
	minX = HeartwoodLayout.RECT.minX + 16,
	maxX = HeartwoodLayout.RECT.maxX - 16,
	minZ = entryZ - 60,
	maxZ = entryZ - 8,
}) :: Rect

-- The side of the Scar's axis its landmark stands on (-1: -x, the left seen from the Scar's entry): the
-- SCAR-02 crater, its star beam (x cx - 31) and the floating debris over it. A fixed layout value, not a
-- roll (Studio QA 2026-12-09, V38): world/Biome rolled every zone's landmark side from its seeded Random,
-- and the engine's Random is not the offline (Lune) stream, so the crater stood at x -31 in Studio (the
-- live game) and at x +31 offline. Owner 2026-12-09: the crater stays where the live game builds it, on
-- the left; world/Biome builds the Scar's landmark on this side (Biome.LANDMARK_SIDE).
HeartwoodLayout.CRATER_SIDE = -1

-- The tree (SCAR-05; owner 2026-12-09: three times bigger, "in the centre of the location"): its foot at
-- the Heartwood's centre. ROOT_REACH: the keep-out round the tree that the field's blocks stay out of
-- (world/Heartwood: its buttresses, Heartwood.BUTTRESSES, reach up to 132 from the trunk's centre on the
-- sides away from the court; the field roots run on past them to the walls).
HeartwoodLayout.TREE = Vector3.new(cx, 0, (entryZ + farZ) / 2)
HeartwoodLayout.ROOT_REACH = 112
-- The tree's envelope: an upright cylinder round TREE from its foot up TREE_TOP studs, TREE_REACH studs in
-- radius, that holds every part of the tree, trunk and crown (built 2026-12-10: top 629, the crown's widest
-- pads 309 out). The sky keeps clear of it (owner 2026-12-10, Config/SkyData.KEEP_CLEAR: no cloud or
-- aurora pillar through the tree). tests/SkyKeepClear.spec builds the tree and checks it fits, at most
-- TREE_SLACK loose, so a change to the tree's size fails there until these follow it. Reach 336, not 320
-- (Studio QA 2026-12-15): in the engine build the crown's glint volume (AuraCrown, 0.9 of the pads' box,
-- whose centre sits about 42 studs off the trunk) reaches 334.8 out at a corner; the visible parts reach
-- 298.9. The offline build (Lune's Random) reaches 317.1.
HeartwoodLayout.TREE_TOP = 640
HeartwoodLayout.TREE_REACH = 336
HeartwoodLayout.TREE_SLACK = 24

-- The court (R47, the Great Ice rises here): level and clear, in the roots' open wedge between the gate
-- and the trunk, a little off the centre line (98 studs from the trunk's centre, so the trunk's corners
-- and the roots stay clear of it), a short walk from the gate.
HeartwoodLayout.COURT = table.freeze({
	centre = Vector3.new(cx - 12, 0, entryZ - 72),
	radius = 34,
}) :: Circle

-- The field (SCAR-05, spawn keys `inner#1..16`): blocks in the clearings inside FIELD_RECT, never in the
-- court or on the roots (FIELD_KEEP_OUT, each grown by a block's room).
HeartwoodLayout.FIELD_BLOCKS = 16
-- SCAR-05: the tag of the Heartwood's field folder (world/Heartwood; Systems/Ice keys it by PART). Not
-- "IceField", so the systems that key IceField folders by zone never mistake it for the Scar's field.
HeartwoodLayout.FIELD_TAG = "HeartwoodField"
-- Owner 2026-12-09: the giant tree's golden aura. Its ParticleEmitters carry this tag and the numbers
-- BaseRate and LowRate (world/Heartwood); Controllers/TreeAuraController runs them at LowRate under the
-- Low effects setting or Reduced Motion.
HeartwoodLayout.AURA_TAG = "TreeAura"
-- Studio QA 2026-12-09 (R2, P01/E06 FAIL: from the Polar Expanse the tree is a faint blue ghost): the tree's
-- model carries this tag; Controllers/TreeAuraController lays a gold Highlight over it while the camera
-- breathes the cold air far from it (LightingData.farGlow).
HeartwoodLayout.TREE_TAG = "HeartwoodTree"
HeartwoodLayout.FIELD_RECT = table.freeze({
	minX = HeartwoodLayout.RECT.minX + 16,
	maxX = HeartwoodLayout.RECT.maxX - 16,
	minZ = HeartwoodLayout.RECT.minZ + 16,
	maxZ = HeartwoodLayout.RECT.maxZ - 16,
}) :: Rect
HeartwoodLayout.FIELD_KEEP_OUT = table.freeze({
	table.freeze({ centre = HeartwoodLayout.COURT.centre, radius = HeartwoodLayout.COURT.radius + 8 }),
	table.freeze({ centre = HeartwoodLayout.TREE, radius = HeartwoodLayout.ROOT_REACH + 8 }),
}) :: { Circle }

-- Whether (x, z) lies in `r` (edges included).
function HeartwoodLayout.inRect(r: Rect, x: number, z: number): boolean
	return x >= r.minX and x <= r.maxX and z >= r.minZ and z <= r.maxZ
end

-- Whether a field block may stand at `pos` (XZ): inside FIELD_RECT and outside every keep-out. SCAR-05:
-- `radius` (a block's footprint, default 0) keeps the whole footprint out of the keep-outs.
function HeartwoodLayout.fieldSpot(pos: Vector3, radius: number?): boolean
	local r = radius or 0
	if not HeartwoodLayout.inRect(HeartwoodLayout.FIELD_RECT, pos.X, pos.Z) then
		return false
	end
	for _, c in HeartwoodLayout.FIELD_KEEP_OUT do
		if Vector3.new(pos.X - c.centre.X, 0, pos.Z - c.centre.Z).Magnitude < c.radius + r then
			return false
		end
	end
	return true
end

return HeartwoodLayout
