--!strict
-- The walled world's extent (GAME_SPEC R13, spec rev 141). Pure data and one rule, shared by the world
-- builder (world/Bounds stands its invisible boundary walls on these rects and leaves exactly these
-- gate openings) and the server's presence check (Systems/Zones through Logic/ZoneLogic). No Instances.
--
-- The world is the union of
--   * the walled areas: the lobby and the eight zones, each the floor inside its wall faces (`rect`),
--     from FLOOR up to CEILING;
--   * the gate passages: one through each border wall, between two areas of the chain, GATE_HALF either
--     side of the gate axis, from FLOOR up to the boundary lid over the gate (GATE_TOP);
--   * spec rev 147 (R46, SCAR-04): the Heartwood behind the Radiant Scar (its floor inside its wall faces,
--     Shared/HeartwoodLayout.FACES) and its gate passage through the Scar's far wall (HeartwoodLayout
--     .PASSAGE, lid at GATE_TOP): 19 boxes. Whether a player may stand there is Logic/ZoneLogic's call
--     (ZoneLogic.partAt, ZoneLogic.allowed: only with the Heartwood open), not this module's.
-- Every place a player can walk to stands in it: the lobby (plaza, pens, crater, tower), every zone
-- (landmarks, the walk-in observatory, the Forge yard, secrets) and every passage between
-- zones (tests/WorldLimits.spec, tests/World.spec check spawns, arrivals, walkways, secret
-- anchors and the highest standable tops against it). A character whose root is anywhere else got there
-- by noclip, flying or a teleport the server did not make.

local Shared = script.Parent.Parent
local Biomes = require(Shared.Config.Biomes)
local HubLayout = require(Shared.HubLayout)
local HeartwoodLayout = require(Shared.HeartwoodLayout)

local WorldLimits = {}

WorldLimits.WALL_TOP = 200 -- top of every invisible boundary wall (world/Bounds.TOP)
WorldLimits.GATE_TOP = 25 -- the boundary lid's underside over every gate passage (world/Bounds.GATE_TOP)
WorldLimits.GATE_HALF = HubLayout.GATE_WIDTH / 2 -- half width of every gate opening (world/Bounds)
WorldLimits.ZONE_WALL_THICK = 18 -- every border wall (world/Bounds.ZONE_WALL_THICK)
-- Studs a character's root may stand past a wall face or a passage side before it counts as outside:
-- a boundary wall's inner face stands 0.5 inside the wall face and a root is 1 stud wide, so a player
-- pressed against a wall is still 1.5 inside; the rest is room for a physics push.
WorldLimits.SLACK = 4
-- The ground's top is Y 0 everywhere (lobby, zones, gate floors) and a standing root is 3 studs above
-- it: a root below FLOOR has fallen through the ground.
WorldLimits.FLOOR = -20
-- Nothing a player can stand on reaches the boundary walls' top (tests/World.spec: the highest top
-- inside the walls plus a jump stays below WALL_TOP); a root above CEILING flew there.
WorldLimits.CEILING = WorldLimits.WALL_TOP + 10

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Box = { id: string, minX: number, maxX: number, minZ: number, maxZ: number, top: number }

-- The lobby's floor inside its walls: side and south wall faces, and the face of the border wall to
-- zone 1 on the north (-Z) side.
function WorldLimits.hubRect(): Rect
	local o = Biomes.HUB_ORIGIN
	local hx = HubLayout.LOBBY_HALF_X
	local northLine = HubLayout.LOBBY_MIN_Z - Biomes.BORDER / 2
	return {
		minX = o.X - hx,
		maxX = o.X + hx,
		minZ = northLine + WorldLimits.ZONE_WALL_THICK / 2,
		maxZ = HubLayout.LOBBY_MAX_Z,
	}
end

-- A zone's floor inside its walls: its walls stand on the border lines (BORDER apart), so the floor
-- reaches (BORDER - ZONE_WALL_THICK) / 2 past the zone's footprint at both ends.
function WorldLimits.zoneRect(b: Biomes.Biome): Rect
	local o = b.origin
	local hx, hz = b.size.X / 2, b.size.Y / 2
	local face = Biomes.BORDER / 2 - WorldLimits.ZONE_WALL_THICK / 2
	return { minX = o.X - hx, maxX = o.X + hx, minZ = o.Z - hz - face, maxZ = o.Z + hz + face }
end

-- The gate axis of an area (its openings are centred here): the lobby's centre, a zone's origin.
function WorldLimits.hubCentreX(): number
	return Biomes.HUB_ORIGIN.X
end

-- The gate passage through the border wall before zone `index`: from the zone's entry wall face to
-- the previous area's exit wall face, across the part of both gate openings that lines up.
function WorldLimits.passage(index: number): Box
	local b = Biomes.list[index]
	local prev = Biomes.list[index - 1]
	local outer = if prev then WorldLimits.zoneRect(prev) else WorldLimits.hubRect()
	local outerX = if prev then prev.origin.X else WorldLimits.hubCentreX()
	local inner = WorldLimits.zoneRect(b)
	local g = WorldLimits.GATE_HALF
	return {
		id = `gate_{b.id}`,
		minX = math.max(outerX, b.origin.X) - g,
		maxX = math.min(outerX, b.origin.X) + g,
		minZ = inner.maxZ,
		maxZ = outer.minZ,
		top = WorldLimits.GATE_TOP,
	}
end

-- Spec rev 147 (R46): the Heartwood's floor inside its wall faces (HeartwoodLayout.FACES), as
-- zoneRect is a zone's.
function WorldLimits.heartwoodRect(): Rect
	local f = HeartwoodLayout.FACES
	return { minX = f.minX, maxX = f.maxX, minZ = f.minZ, maxZ = f.maxZ }
end

-- Spec rev 147 (R46): the Heartwood's gate passage through the Scar's far wall, from the Heartwood's
-- entry wall face to the Scar's far wall face, the gate's width, up to the lid.
function WorldLimits.heartwoodPassage(): Box
	local p = HeartwoodLayout.PASSAGE
	return {
		id = `gate_{HeartwoodLayout.PART}`,
		minX = p.minX,
		maxX = p.maxX,
		minZ = p.minZ,
		maxZ = p.maxZ,
		top = WorldLimits.GATE_TOP,
	}
end

local function area(id: string, r: Rect): Box
	return { id = id, minX = r.minX, maxX = r.maxX, minZ = r.minZ, maxZ = r.maxZ, top = WorldLimits.CEILING }
end

local function build(): { Box }
	local out: { Box } = { table.freeze(area("hub", WorldLimits.hubRect())) }
	for _, b in Biomes.list do
		table.insert(out, table.freeze(area(b.id, WorldLimits.zoneRect(b))))
	end
	for i = 1, #Biomes.list do
		table.insert(out, table.freeze(WorldLimits.passage(i)))
	end
	-- spec rev 147 (R46): the Heartwood and its gate passage
	table.insert(out, table.freeze(area(HeartwoodLayout.PART, WorldLimits.heartwoodRect())))
	table.insert(out, table.freeze(WorldLimits.heartwoodPassage()))
	return out
end

-- Every box of the world: the lobby, the zones in chain order, the gate passages, then the Heartwood
-- and its passage (19 in all; 17 before spec rev 147).
WorldLimits.BOXES = table.freeze(build())

-- The id of the world box `pos` stands in ("hub", a zone id, "gate_<zone id>", "inner" or "gate_inner"),
-- or nil outside the world. Each box is grown by SLACK in X and Z; heights from FLOOR to the box's top.
function WorldLimits.boxAt(pos: Vector3): string?
	local x, y, z = pos.X, pos.Y, pos.Z
	if not (y >= WorldLimits.FLOOR) or x ~= x or z ~= z then
		return nil -- below the ground, or NaN
	end
	local s = WorldLimits.SLACK
	for _, box in WorldLimits.BOXES do
		if y <= box.top and x >= box.minX - s and x <= box.maxX + s and z >= box.minZ - s and z <= box.maxZ + s then
			return box.id
		end
	end
	return nil
end

-- R13 (rev 141): whether a character's root at `pos` is inside the world.
function WorldLimits.inWorld(pos: Vector3): boolean
	return WorldLimits.boxAt(pos) ~= nil
end

return WorldLimits
