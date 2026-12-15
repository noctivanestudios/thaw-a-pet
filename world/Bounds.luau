--!strict
-- The walled world's limits (GAME_SPEC §7, R13). Owner playtest 2026-12-04, "why can I get through
-- here?": a backdrop snow hill reached through a zone's side wall into the playable area as a big
-- non-colliding slab, and only the visible walls (18 to 34 studs, crests, ledges and decor at their
-- feet) kept a player from climbing onto a wall top and walking out over it, past a locked frost
-- barrier. Three rules close every area (the lobby and each zone):
--   1. Invisible collision walls (`Boundary`, Architectural "boundary") stand just in front of every
--      wall face up to TOP, far above anything a player can stand on. The only openings are the gate
--      passages (GATE_HALF either side of the zone axis, up to GATE_TOP), which the gate's bridge
--      roofs and the frost barrier's Seal closes while the zone is locked.
--   2. The backdrop stays BACKDROP_GAP outside every walled footprint (no ghost slabs inside).
--   3. Decor tall enough to jump from onto a wall top stands at least WALL_KEEP from the wall face.
-- Boundary walls collide, so they answer spatial queries (CanQuery only takes effect on parts that
-- do not collide): the runner's wall rays and the ice spawn check see them like the wall behind them.
-- Spec rev 147 (R46, SCAR-04): the Heartwood behind the Radiant Scar is a walled area too
-- (Shared/HeartwoodLayout): the Scar's boundary leaves its far wall's gate opening, and
-- `buildHeartwood` stands the Heartwood's own boundary (gate on its Scar side) and the gate's
-- placeholder root seal. Its visible walls, gate art and backdrop are SCAR-05's (world/Heartwood).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local PlacementLint = require(script.Parent.PlacementLint)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local WorldLimits = require(ReplicatedStorage.Shared.Logic.WorldLimits)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)

local Bounds = {}

Bounds.REASON = "boundary"
-- The wall faces, the gate openings and these heights are shared data (Logic/WorldLimits, spec rev 141):
-- the server's presence check returns a character found outside them (R13).
Bounds.TOP = WorldLimits.WALL_TOP -- top of every boundary wall (studs above the ground)
Bounds.THICK = 2
Bounds.PROUD = 0.5 -- the boundary's inner face stands this far in front of the wall face
Bounds.GATE_HALF = WorldLimits.GATE_HALF -- every gate opening (Biome.GATE_WIDTH is the same 36)
Bounds.GATE_TOP = WorldLimits.GATE_TOP -- lowest underside over a gate passage (post tops, lintel, bridge)
-- what a player reaches in one jump (JumpHeight 7.2 plus a margin; the test's reach)
Bounds.REACH_UP = 7.5
Bounds.REACH_ACROSS = 4
-- decor that rises within REACH_UP (+ 0.5) of a wall top keeps this far from the wall face: the reach
-- plus the snow lip's overhang (0.5 in the lobby) and a margin
Bounds.WALL_KEEP = 5
Bounds.KEEP_JITTER = 8 -- extra studs (random) a nudged prop moves past WALL_KEEP
Bounds.KEEP_TRIES = 6 -- redraw rounds for nudged props that line up (PlacementLint)
Bounds.BACKDROP_GAP = 4
-- lowest wall body top of the lobby walls (Hub: 18 + 0..2 + rise) and the thickness of a zone wall
Bounds.LOBBY_WALL = 18
Bounds.ZONE_WALL_THICK = WorldLimits.ZONE_WALL_THICK
Bounds.LOBBY_WALL_THICK = 16 -- side and south walls; the north wall is a border wall (ZONE_WALL_THICK)

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }
-- `north` is the -Z end (the chain runs towards -Z, as in the lobby's naming)
export type Area = {
	id: string,
	inner: Rect, -- the wall faces: the floor a player walks on
	outer: Rect, -- the walls' outer faces: the walled footprint
	centreX: number, -- gate openings are centred here
	gates: { north: boolean, south: boolean },
}
export type Sides = { north: number, south: number, west: number, east: number }

-- The lobby: side and south walls LOBBY_WALL_THICK, the border wall to zone 1 on the north side. Its
-- wall faces are WorldLimits.hubRect().
function Bounds.hub(): Area
	local r = WorldLimits.hubRect()
	return {
		id = "hub",
		inner = r,
		outer = {
			minX = r.minX - Bounds.LOBBY_WALL_THICK,
			maxX = r.maxX + Bounds.LOBBY_WALL_THICK,
			minZ = r.minZ - Bounds.ZONE_WALL_THICK,
			maxZ = r.maxZ + Bounds.LOBBY_WALL_THICK,
		},
		centreX = WorldLimits.hubCentreX(),
		gates = { north = true, south = false },
	}
end

-- A zone: its walls stand on the border lines (BORDER apart), ZONE_WALL_THICK thick. Its wall faces
-- are WorldLimits.zoneRect(b): 3 studs past the zone's footprint at both ends. Rev 147: the Scar's far
-- (north) wall opens into the Heartwood's gate passage (WorldLimits.heartwoodPassage).
function Bounds.zone(b: Biomes.Biome): Area
	local r = WorldLimits.zoneRect(b)
	local t = Bounds.ZONE_WALL_THICK
	return {
		id = b.id,
		inner = r,
		outer = { minX = r.minX - t, maxX = r.maxX + t, minZ = r.minZ - t, maxZ = r.maxZ + t },
		centreX = b.origin.X,
		gates = { north = Biomes.nextOf(b) ~= nil or b.id == HeartwoodLayout.ZONE, south = true },
	}
end

-- Spec rev 147 (R46): the Heartwood. Its wall faces are WorldLimits.heartwoodRect(); its only gate is on
-- its Scar (south) side, at the gate's axis.
function Bounds.heartwood(): Area
	local r = WorldLimits.heartwoodRect()
	local t = Bounds.ZONE_WALL_THICK
	return {
		id = HeartwoodLayout.PART,
		inner = r,
		outer = { minX = r.minX - t, maxX = r.maxX + t, minZ = r.minZ - t, maxZ = r.maxZ + t },
		centreX = HeartwoodLayout.GATE_X,
		gates = { north = false, south = true },
	}
end

-- Every walled area: the lobby, the zones in chain order and (SCAR-05) the Heartwood last.
function Bounds.areas(): { Area }
	local out = { Bounds.hub() }
	for _, b in Biomes.list do
		table.insert(out, Bounds.zone(b))
	end
	table.insert(out, Bounds.heartwood())
	return out
end

-- Invisible collision walls round `a`: the long sides run past both ends so the corners close; an
-- end with a gate leaves its opening free up to GATE_TOP and closes it above (the lid).
function Bounds.build(parent: Instance, a: Area): Folder
	local f = Kit.folder(parent, "Boundary")
	f:SetAttribute("Architectural", Bounds.REASON)
	local r = a.inner
	local back = Bounds.THICK - Bounds.PROUD -- how far a boundary wall reaches behind the wall face
	local floor = -2
	local function slab(name: string, x0: number, x1: number, z0: number, z1: number, bottom: number)
		local h = Bounds.TOP - bottom
		local p = Kit.part(
			f,
			name,
			Vector3.new(x1 - x0, h, z1 - z0),
			CFrame.new((x0 + x1) / 2, bottom + h / 2, (z0 + z1) / 2),
			Color3.new(1, 1, 1),
			{ transparency = 1, collide = true, query = false, touch = false, castShadow = false }
		)
		p:SetAttribute("Architectural", Bounds.REASON)
	end
	slab("West", r.minX - back, r.minX + Bounds.PROUD, r.minZ - back, r.maxZ + back, floor)
	slab("East", r.maxX - Bounds.PROUD, r.maxX + back, r.minZ - back, r.maxZ + back, floor)
	local function wallEnd(name: string, z0: number, z1: number, gate: boolean)
		if not gate then
			slab(name, r.minX - back, r.maxX + back, z0, z1, floor)
			return
		end
		local g0, g1 = a.centreX - Bounds.GATE_HALF, a.centreX + Bounds.GATE_HALF
		slab(`{name}W`, r.minX - back, g0, z0, z1, floor)
		slab(`{name}E`, g1, r.maxX + back, z0, z1, floor)
		slab(`{name}Lid`, g0, g1, z0, z1, Bounds.GATE_TOP)
	end
	wallEnd("North", r.minZ - back, r.minZ + Bounds.PROUD, a.gates.north)
	wallEnd("South", r.maxZ - Bounds.PROUD, r.maxZ + back, a.gates.south)
	return f
end

-- Spec rev 147 (R46, SCAR-04): the Heartwood's model under the world root: its boundary walls
-- (Bounds.heartwood, gate on the Scar side) and the gate (`Gate`, tag HeartwoodLayout.GATE_TAG; the
-- server sets its attribute `Need`) with its placeholder root seal (`Seal`, tag SEAL_TAG): an invisible
-- wall across the passage mouth on the Scar side that collides for everyone and is made passable
-- locally for a player whose Heartwood is open (Controllers/ZonesController), like a frost barrier's
-- Seal. SCAR-05 builds the visible walls, the root arch and its radiant ice (a folder `Ice` in the gate,
-- melted per player), the tree and the backdrop into this model.
function Bounds.buildHeartwood(parent: Instance): Model
	local m = Kit.model(parent, "Heartwood")
	m:SetAttribute("Part", HeartwoodLayout.PART)
	Bounds.build(m, Bounds.heartwood())
	local gate = Kit.model(m, "Gate")
	gate:SetAttribute("Architectural", "barrier")
	gate:SetAttribute("Part", HeartwoodLayout.PART)
	CollectionService:AddTag(gate, HeartwoodLayout.GATE_TAG)
	local seal = Kit.part(
		gate,
		"Seal",
		HeartwoodLayout.SEAL_SIZE,
		HeartwoodLayout.SEAL_CFRAME,
		Biomes.byId[HeartwoodLayout.ZONE].ice.color,
		{ transparency = 1, collide = true, query = false, touch = false, castShadow = false }
	)
	seal:SetAttribute("Part", HeartwoodLayout.PART)
	seal:SetAttribute("Architectural", "barrier")
	CollectionService:AddTag(seal, HeartwoodLayout.SEAL_TAG)
	return m
end

function Bounds.isBoundary(inst: Instance): boolean
	return inst:GetAttribute("Architectural") == Bounds.REASON
end

-- World-space box of a part (min, max corners).
function Bounds.aabb(p: BasePart): (Vector3, Vector3)
	local cf, h = p.CFrame, p.Size / 2
	local e = Vector3.new(
		math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z,
		math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z,
		math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
	)
	local c = cf.Position
	return c - e, c + e
end

-- Every walled footprint (lobby and zones), each grown by `grow`.
function Bounds.footprints(grow: number): { Rect }
	local out: { Rect } = {}
	for _, a in Bounds.areas() do
		local r = a.outer
		table.insert(out, { minX = r.minX - grow, maxX = r.maxX + grow, minZ = r.minZ - grow, maxZ = r.maxZ + grow })
	end
	return out
end

local footprintCache: { Rect }? = nil

-- Moves a backdrop piece along `out` (one of +-X, +-Z) until none of its parts above the ground
-- reaches into a walled footprint (BACKDROP_GAP clear). A hill set 40 studs past a wall but 150
-- studs wide reached through the wall into the zone (owner playtest 2026-12-04).
function Bounds.pushOut(m: Model, out: Vector3)
	if not footprintCache then
		footprintCache = Bounds.footprints(Bounds.BACKDROP_GAP)
	end
	local rects = footprintCache :: { Rect }
	for _ = 1, 8 do
		local need = 0
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				local lo, hi = Bounds.aabb(d)
				if hi.Y > 0 then
					for _, r in rects do
						if lo.X < r.maxX and hi.X > r.minX and lo.Z < r.maxZ and hi.Z > r.minZ then
							local s = if out.X > 0.5
								then r.maxX - lo.X
								elseif out.X < -0.5 then hi.X - r.minX
								elseif out.Z > 0.5 then r.maxZ - lo.Z
								else hi.Z - r.minZ
							need = math.max(need, s)
						end
					end
				end
			end
		end
		if need <= 0 then
			return
		end
		m:PivotTo(m:GetPivot() + out * (need + 0.5))
	end
end

-- Distance from a box to each wall face of `r`, measured into the area (negative: past the face).
local function faceGaps(r: Rect, lo: Vector3, hi: Vector3): Sides
	return { north = lo.Z - r.minZ, south = r.maxZ - hi.Z, west = lo.X - r.minX, east = r.maxX - hi.X }
end

local INWARD: { [string]: Vector3 } = {
	north = Vector3.new(0, 0, 1),
	south = Vector3.new(0, 0, -1),
	west = Vector3.new(1, 0, 0),
	east = Vector3.new(-1, 0, 0),
}

local function topProps(folder: Instance): { Model }
	local out: { Model } = {}
	local function walk(node: Instance)
		for _, c in node:GetChildren() do
			if c:IsA("Model") and c:GetAttribute("PropKind") ~= nil then
				table.insert(out, c)
			elseif c:IsA("Folder") or c:IsA("Model") then
				walk(c)
			end
		end
	end
	walk(folder)
	return out
end

-- New PlacementLint failures (rows, even spacing, mirrors) in the families of `kinds`, keyed so the
-- failures that were there before a move can be told apart. Lint works per family, so analysing only
-- these families gives the same findings for them as a lint of the whole area.
local function familyFails(lintRoot: Instance, kinds: { [string]: boolean }, centre: Vector3): { [string]: { string } }
	local entries = {}
	for _, e in PlacementLint.collect(lintRoot) do
		if kinds[e.kind] then
			table.insert(entries, e)
		end
	end
	local out: { [string]: { string } } = {}
	for _, f in PlacementLint.analyze(entries, { center = centre }).fails do
		local members = table.clone(f.members)
		table.sort(members)
		out[`{f.check}|{f.kind}|{table.concat(members, ",")}`] = f.members
	end
	return out
end

type Move = { model: Model, from: CFrame, need: Vector3, dir: Vector3 }

-- A structure at a wall that a player must not climb onto either (an exit gate's frame: posts, caps,
-- lintel, keystone, sign): its XZ box, its lowest top, and the way decor moves to keep off it.
export type Frame = { minX: number, maxX: number, minZ: number, maxZ: number, top: number, push: Vector3 }

-- The Frame of `parts`; `push` is one of +-X, +-Z (into the area).
function Bounds.frame(parts: { BasePart }, push: Vector3): Frame
	local f: Frame =
		{ minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge, top = math.huge, push = push }
	for _, p in parts do
		local lo, hi = Bounds.aabb(p)
		f.minX, f.maxX = math.min(f.minX, lo.X), math.max(f.maxX, hi.X)
		f.minZ, f.maxZ = math.min(f.minZ, lo.Z), math.max(f.maxZ, hi.Z)
		f.top = math.min(f.top, hi.Y)
	end
	return f
end

-- Distance from a box to `f` along its push axis (negative: overlapping), and in XZ.
local function frameGaps(f: Frame, lo: Vector3, hi: Vector3): (number, number)
	local along = if f.push.Z > 0.5
		then lo.Z - f.maxZ
		elseif f.push.Z < -0.5 then f.minZ - hi.Z
		elseif f.push.X > 0.5 then lo.X - f.maxX
		else f.minX - hi.X
	local gx = math.max(0, f.minX - hi.X, lo.X - f.maxX)
	local gz = math.max(0, f.minZ - hi.Z, lo.Z - f.maxZ)
	return along, math.sqrt(gx * gx + gz * gz)
end

export type KeepOptions = {
	blocked: ((Vector3) -> boolean)?, -- where decor must not stand (paths, gates, clearings)
	lintRoot: Instance?, -- the area to lint moved props in (PlacementLint)
	centre: Vector3?, -- the area's mirror axis for the lint
	frames: { Frame }?,
}

-- Rule 3: a prop with a collidable part whose top comes within REACH_UP (+ 0.5) of the lowest wall
-- top on a side (`wallTop`: lowest wall body top per side) and stands nearer than WALL_KEEP to that
-- wall face moves inwards until it keeps WALL_KEEP, plus a random 0..KEEP_JITTER so moved props do
-- not end on one line; the same holds for each of `opts.frames` (its lowest top, its box). A move that
-- would land where `opts.blocked` says decor must not stand (paths, gates, clearings) is redrawn, and
-- the prop is removed when no draw fits. With `opts.lintRoot`, a move that adds a PlacementLint
-- failure to its family (`opts.centre`: the area's mirror axis) is redrawn too (KEEP_TRIES rounds).
-- Draws only from its own stream (seeded by the area), so the rest of the layout is unchanged.
-- Returns the number of props moved and removed.
function Bounds.keepDecorOff(folder: Instance, a: Area, wallTop: Sides, opts: KeepOptions?): (number, number)
	local o: KeepOptions = opts or {}
	local blocked, lintRoot, centre = o.blocked, o.lintRoot, o.centre
	local frames: { Frame } = o.frames or {}
	local seed = 0
	for i = 1, #a.id do
		seed = (seed * 31 + string.byte(a.id, i)) % 2147483647
	end
	local rng = Random.new(seed)
	local moves: { Move } = {}
	for _, m in topProps(folder) do
		local need, dir = Vector3.zero, Vector3.zero
		local gaps: { [string]: number } = {}
		local frameGap: { [number]: number } = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide then
				local lo, hi = Bounds.aabb(d)
				local g = faceGaps(a.inner, lo, hi)
				for side, gap in g :: any do
					if hi.Y >= (wallTop :: any)[side] - Bounds.REACH_UP - 0.5 then
						gaps[side] = math.min(gaps[side] or math.huge, gap)
					end
				end
				for i, f in frames do
					local along, flat = frameGaps(f, lo, hi)
					if hi.Y >= f.top - Bounds.REACH_UP - 0.5 and flat < Bounds.WALL_KEEP then
						frameGap[i] = math.min(frameGap[i] or math.huge, along)
					end
				end
			end
		end
		for side, gap in gaps do
			if gap < Bounds.WALL_KEEP then
				need += INWARD[side] * (Bounds.WALL_KEEP - gap + 0.05)
				dir += INWARD[side]
			end
		end
		for i, along in frameGap do
			-- a frame stands at a wall face: its push adds to that side's move instead of repeating it
			local push = frames[i].push
			local more = Bounds.WALL_KEEP - along + 0.05 - math.max(0, need:Dot(push))
			if more > 0 then
				need += push * more
				if dir:Dot(push) < 0.5 then
					dir += push
				end
			end
		end
		if need.Magnitude > 0 then
			table.insert(moves, { model = m, from = m:GetPivot(), need = need, dir = dir })
		end
	end

	local removed = 0
	-- places `mv` with a fresh random extra distance; false when every draw is blocked
	local function place(mv: Move): boolean
		for try = 1, 5 do
			local extra = if try < 5 then rng:NextNumber() * Bounds.KEEP_JITTER else 0
			local cf = mv.from + mv.need + mv.dir * extra
			if not (blocked and blocked(cf.Position)) then
				mv.model:PivotTo(cf)
				return true
			end
		end
		return false
	end

	local kinds: { [string]: boolean } = {}
	local before: { [string]: { string } } = {}
	if lintRoot and #moves > 0 then
		for _, mv in moves do
			local kind = mv.model:GetAttribute("PropKind")
			if type(kind) == "string" then
				kinds[kind] = true
			end
		end
		before = familyFails(lintRoot, kinds, centre or Vector3.zero)
	end
	local kept: { Move } = {}
	for _, mv in moves do
		if place(mv) then
			table.insert(kept, mv)
		else
			mv.model:Destroy()
			removed += 1
		end
	end
	if lintRoot and #kept > 0 then
		for _ = 1, Bounds.KEEP_TRIES do
			local offenders: { [string]: boolean } = {}
			local any = false
			for key, members in familyFails(lintRoot, kinds, centre or Vector3.zero) do
				if not before[key] then
					for _, name in members do
						offenders[name] = true
						any = true
					end
				end
			end
			if not any then
				break
			end
			for _, mv in kept do
				if offenders[mv.model.Name] then
					place(mv)
				end
			end
		end
	end
	return #kept, removed
end

return Bounds
