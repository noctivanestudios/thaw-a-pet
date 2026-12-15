--!strict
-- Builds the lobby "Thawing Square" (GAME_SPEC §7 rev 3): the one warm place in a frozen world.
-- A green garden square (~400 x 367 since spec rev 112) with a paved plaza, the Heat Tower in the
-- middle, the Core Ice crater, 16 equal fenced pens (rev 142: two columns of 6 and a south row of 4 on
-- a promenade; rev 112 had 5, 5 and 6), and on the north side the open gate into zone 1 (the zone chain continues towards -Z). Names, tags and attributes the systems
-- rely on: Bases/Base{i} (BaseIndex, tag Base) with Pedestals/P{i} (Slot), Collector (tag,
-- BaseIndex), Sign (BaseIndex), Spawn; CoreAnchor (tag). No starter blocks (spec rev 19). No trade
-- building: trades start face to face between players (spec rev 11). Deterministic: same input, same world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local LakeIce = require(script.Parent.LakeIce)
local Scenery = require(script.Parent.Scenery)
local Bounds = require(script.Parent.Bounds)
local PlacementLint = require(script.Parent.PlacementLint)
local SpatialAudit = require(script.Parent.SpatialAudit)
local Walkways = require(script.Parent.Walkways)
local StepRows = require(ReplicatedStorage.Shared.Logic.StepRows)
local Secrets = require(script.Parent.Secrets) -- SEC-02
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)

local Hub = {}

Hub.SEED = 9001
Hub.CLUSTERS = 30

local M = Enum.Material
local hex = Color3.fromHex

local STONE = hex("#D9C3A0")
local STONE2 = hex("#CDB28A")
local STONE_DARK = hex("#A88A64")
local PATH = hex("#BDAE99") -- weathered stone: walks stand out from the snow (visual review round 5)
local GRASS = hex("#74A05C")
local FROST_GRASS = hex("#D3E0D6") -- thin snow over grass: the band between the green and the snow
local SNOW = hex("#ECF1F7")
-- ice walls: the frozen world closes round the warm square (spec rev 10)
local HEDGE = hex("#C8DAE8")
local BASE_FLOOR = hex("#E9DCC4")
local BASE_TRIM = hex("#B98F62")

-- awning colour pairs, one per base (helps a player find their pen)
local AWNINGS = {
	{ hex("#E8574A"), hex("#FFF3E0") },
	{ hex("#3F8FE0"), hex("#F2F7FF") },
	{ hex("#F2B33D"), hex("#FFF6DD") },
	{ hex("#4DB36B"), hex("#F0FFF2") },
	{ hex("#A56BE0"), hex("#F7F0FF") },
	{ hex("#F0789A"), hex("#FFF0F5") },
	{ hex("#2FB5B0"), hex("#EFFFFE") },
	{ hex("#F08A3C"), hex("#FFF4EA") },
	{ hex("#6A7BE8"), hex("#F2F3FF") },
	{ hex("#9AC23C"), hex("#F8FFE8") },
	-- the south row (rev 112): six more hues, none a near twin of the ten above
	{ hex("#D14FB8"), hex("#FFF0FB") },
	{ hex("#2F5A9E"), hex("#EEF3FF") },
	{ hex("#A0673A"), hex("#FFF5EA") },
	{ hex("#6E8296"), hex("#F1F5F9") },
	{ hex("#A3324A"), hex("#FFF0F2") },
	{ hex("#58BEF0"), hex("#EEFAFF") },
}
assert(#AWNINGS >= HubLayout.BASE_COUNT, "an awning colour pair per base")

local HX = HubLayout.LOBBY_HALF_X
local ZN = HubLayout.LOBBY_MIN_Z -- north edge (gate to zone 1)
local ZS = HubLayout.LOBBY_MAX_Z -- south edge
local NORTH_LINE = ZN - Biomes.BORDER / 2 -- border line with zone 1
-- the south promenade's north edge (rev 112): south of it only the south row and its strip
local SOUTH_EDGE = HubLayout.SOUTH_WALK_Z - HubLayout.SOUTH_WALK_WIDTH / 2
-- The walk surfaces' plan (buildGround; owner 2026-12-09: one top, pieces edge to edge). Every edge lies
-- on the GRID and every side is a whole number of 2 x GRID (TP_Cobble's 1.5-stud tiles run on across a
-- joint); tests/HubGround.spec checks it.
Hub.GRID = 1.5
Hub.KERB = 1.5 -- the plaza's and the court's darker edging
Hub.MAIN_HALF = 7.5 -- half the main walk's width
Hub.PLAZA_HALF = Vector3.new(31.5, 0, 28.5) -- round the Heat Tower (x, z)
-- The Core Ice court round the crater (its octagonal rim reaches 19.5 from the centre): a stepped octagon
-- (the blocky world's octagon, map-wide pass 2026-12-09) of three rows each side of its middle, as
-- {up to |z| from the centre, half width}: its flats 25.5 out, each corner in two 6-stud steps. The
-- second step ends at 22.5, not 19.5: the paving's joint there would lie in the plane of the rim's outer
-- faces (18 out, CoplanarLint)
Hub.COURT_ROWS = { { 13.5, 25.5 }, { 22.5, 19.5 }, { 25.5, 13.5 } }
Hub.COURT_HALF = 25.5
Hub.CROSS_WIDTH = 12

export type Rect = { x0: number, x1: number, z0: number, z1: number }

local function snap(v: number): number
	return math.round(v / Hub.GRID) * Hub.GRID
end

-- The court's half width `dz` from its centre along z (0 outside it).
function Hub.courtHalfAt(dz: number): number
	for _, row in Hub.COURT_ROWS do
		if math.abs(dz) < row[1] then
			return row[2]
		end
	end
	return 0
end

-- The pieces' rects (world x and z; `court` is the court's bounding square). The cross walks lie along
-- the plaza's south side and the court's south rows: the south pair from the main walk's sides, the
-- north pair from the court's middle step (`crossN`, its end `crossNEnd` filling the step's corner), so
-- each meets what it joins at straight edges for its whole width.
function Hub.walks(): {
	plaza: Rect,
	court: Rect,
	crossN: Rect,
	crossNEnd: Rect,
	crossS: Rect,
	col: Rect,
	prom: Rect,
	apron: Rect,
}
	local t, c, ph = HubLayout.TOWER_CENTER, HubLayout.CORE_CENTER, Hub.PLAZA_HALF
	local plaza = { x0 = t.X - ph.X, x1 = t.X + ph.X, z0 = t.Z - ph.Z, z1 = t.Z + ph.Z }
	local h = Hub.COURT_HALF
	local court = { x0 = c.X - h, x1 = c.X + h, z0 = c.Z - h, z1 = c.Z + h }
	local w = Hub.CROSS_WIDTH
	-- the column walks: 36 wide in front of the pens, from 8 studs north of pen 1's floor to 8 studs
	-- south of pen 11's (rev 142), lengthened to the grid
	local colX0 = snap(HubLayout.base(6).cframe.Position.X - HubLayout.BASE_DEPTH / 2 - 30)
	local colZ0 = snap(HubLayout.base(1).cframe.Position.Z - HubLayout.BASE_WIDTH / 2 - 8)
	local colLen = HubLayout.base(11).cframe.Position.Z + HubLayout.BASE_WIDTH / 2 + 8 - colZ0
	local promZ0 = snap(HubLayout.SOUTH_WALK_Z - HubLayout.SOUTH_WALK_WIDTH / 2)
	-- the apron: from half a stud off the gate floor (the sill) 48 studs south
	local apronZ0 = ZN + 0.5
	return {
		plaza = plaza,
		court = court,
		crossN = { x0 = c.X + Hub.courtHalfAt(court.z1 - w + 0.1 - c.Z), x1 = colX0, z0 = court.z1 - w, z1 = court.z1 },
		crossNEnd = {
			x0 = c.X + Hub.courtHalfAt(court.z1 - 0.1 - c.Z),
			x1 = c.X + Hub.courtHalfAt(court.z1 - w + 0.1 - c.Z),
			z0 = c.Z + Hub.COURT_ROWS[2][1],
			z1 = court.z1,
		},
		crossS = { x0 = Hub.MAIN_HALF, x1 = colX0, z0 = plaza.z1, z1 = plaza.z1 + w },
		col = {
			x0 = colX0,
			x1 = colX0 + 36,
			z0 = colZ0,
			z1 = colZ0 + math.ceil(colLen / (2 * Hub.GRID) - 1e-9) * 2 * Hub.GRID,
		},
		prom = { x0 = -colX0, x1 = colX0, z0 = promZ0, z1 = promZ0 + HubLayout.SOUTH_WALK_WIDTH },
		apron = { x0 = -22.5, x1 = 22.5, z0 = apronZ0, z1 = apronZ0 + 48 },
	}
end

-- the lobby as a pseudo-biome for the shared prop builders (style "hub")
local HUB_B: Biomes.Biome = table.clone(Biomes.starter) -- ARC-01-AC4: the first biome, not a fixed id
HUB_B.id = "hub"
-- the snowy part of the lobby, outside the warm circle (style "hubfrost")
local HUB_FROST_B: Biomes.Biome = table.clone(HUB_B)
HUB_FROST_B.id = "hubfrost"

local function buildGround(root: Instance)
	local g = Kit.folder(root, "Ground")
	local minZ, maxZ = NORTH_LINE, ZS + 18
	-- the lobby floor is snow; the green is the Heat Tower's warm circle (buildWarmth)
	Kit.part(
		g,
		"Snowfield",
		Vector3.new(2 * HX + 36, 8, maxZ - minZ),
		CFrame.new(0, -4, (minZ + maxZ) / 2),
		SNOW,
		{ material = M.Snow }
	)
	-- outer meadow under the backdrop (south and both sides)
	Kit.part(
		g,
		"Outer",
		Vector3.new(2 * HX + 1400, 2, 700 + (maxZ - minZ)),
		CFrame.new(0, -1.3, minZ + (700 + maxZ - minZ) / 2),
		hex("#E6EDF5"),
		{ material = M.Snow, collide = false, query = false }
	)
	-- Paths, not one big paved square: a paved plaza round the Heat Tower, the main walk from the gate
	-- apron to the south promenade, cross walks to both pen columns, the walks along the pens, the court
	-- round the Core Ice crater and the apron in front of the gate. One connected network (owner review
	-- 2026-12-03: "why doesn't the road connect").
	-- Owner 2026-12-09 (screenshot 35, "in the hub, see this layer overlap? it's a problem"): the walks
	-- were slabs stacked a LAYER_STEP apart, each running on under the one it met, the plaza two squares
	-- (one turned 45 degrees) and a turned inner square: every covering slab's outline showed as a thin
	-- dark seam with the cobble pattern shifted inside it, and the turned squares drew diagonal lines over
	-- the plaza. Now every walk surface lies at one top (Props.WALK_TOP) and its pieces join edge to edge,
	-- nothing over or under another (world/SurfaceLint, lint "seam"); where a walk meets another it ends
	-- at its side. The plaza and the court are paving inside a darker kerb (the edging a walk butts), and
	-- every walk meets them at a straight edge: the court is a stepped octagon (its turned flats met the
	-- cross walks at a slant), the north cross walks end in its step. Every piece is axis-aligned with its
	-- edges on a GRID-stud grid, and every walk and paving piece is a whole number of 2 x GRID on each
	-- side, so the cobble map (TP_Cobble, 1.5 studs a tile, mapped per part) runs on across a joint
	-- whether a face maps from its centre or a corner (the kerbs are one cell wide, in their own tone).
	-- The cross walks lie along the plaza's and the court's south sides (their centre lines half a stud
	-- off the pen rows).
	-- Plazas are paved; the long walks are plain sand-coloured concrete (visual review 2026-12-03, round
	-- 1; both fold to the hub's cobblestone, MaterialPalette).
	local top = Props.WALK_TOP
	-- every slab is a walkway: decor keeps PlacementLint.WALK_CLEARANCE off it (Walkways.tidy, lint
	-- "path"); path lamps and benches stand beside them (Walkways)
	local function rect(
		name: string,
		x0: number,
		x1: number,
		z0: number,
		z1: number,
		color: Color3,
		walkway: string?
	): Part
		local p = Kit.part(
			g,
			name,
			Vector3.new(x1 - x0, 0.3, z1 - z0),
			CFrame.new((x0 + x1) / 2, top - 0.15, (z0 + z1) / 2),
			color,
			{ material = if color == PATH then M.Concrete else M.Pavement }
		)
		if walkway then
			p:SetAttribute("Walkway", walkway)
		end
		return p
	end
	local kerbTone = STONE:Lerp(STONE_DARK, 0.55)
	-- Paving on the GRID: the cells of a region (`inside(x, z)` at a cell's centre) from (x0, z0), nx by nz
	-- cells; the ring of cells next to the outside (8 neighbours) is a darker kerb KERB wide, the edging a
	-- walk butts, the rest paving, each merged into rectangles (runs along x, then the same run down z).
	-- The largest paving piece keeps `name` (Walkways.find).
	local function pave(
		name: string,
		x0: number,
		z0: number,
		nx: number,
		nz: number,
		inside: (number, number) -> boolean,
		color: Color3,
		walkway: string
	)
		assert(Hub.KERB == Hub.GRID, "the kerb is one cell wide")
		local G = Hub.GRID
		local function cellIn(i: number, k: number): boolean
			return i >= 0 and i < nx and k >= 0 and k < nz and inside(x0 + (i + 0.5) * G, z0 + (k + 0.5) * G)
		end
		local label: { { number } } = {} -- [k + 1][i + 1]: 0 outside, 1 kerb, 2 paving
		for k = 0, nz - 1 do
			local row = {}
			for i = 0, nx - 1 do
				local l = 0
				if cellIn(i, k) then
					l = 2
					for dk = -1, 1 do
						for di = -1, 1 do
							if not cellIn(i + di, k + dk) then
								l = 1
							end
						end
					end
				end
				row[i + 1] = l
			end
			label[k + 1] = row
		end
		local used: { [number]: boolean } = {}
		local function free(i: number, k: number, l: number): boolean
			return i >= 0 and i < nx and k < nz and label[k + 1][i + 1] == l and not used[k * nx + i]
		end
		local pieces: { { r: Rect, kerb: boolean } } = {}
		for k = 0, nz - 1 do
			local i = 0
			while i < nx do
				local l = label[k + 1][i + 1]
				if l == 0 or used[k * nx + i] then
					i += 1
					continue
				end
				local i1 = i
				while free(i1 + 1, k, l) do
					i1 += 1
				end
				-- down z while the next row holds the same run, no longer at either end
				local k1 = k
				while true do
					local ok = not free(i - 1, k1 + 1, l) and not free(i1 + 1, k1 + 1, l)
					for ii = i, i1 do
						ok = ok and free(ii, k1 + 1, l)
					end
					if not ok then
						break
					end
					k1 += 1
				end
				for kk = k, k1 do
					for ii = i, i1 do
						used[kk * nx + ii] = true
					end
				end
				table.insert(pieces, {
					r = { x0 = x0 + i * G, x1 = x0 + (i1 + 1) * G, z0 = z0 + k * G, z1 = z0 + (k1 + 1) * G },
					kerb = l == 1,
				})
				i = i1 + 1
			end
		end
		local biggest, area = 0, -1
		for n, pc in pieces do
			local a = (pc.r.x1 - pc.r.x0) * (pc.r.z1 - pc.r.z0)
			if not pc.kerb and a > area then
				biggest, area = n, a
			end
		end
		local nk, np = 0, 0
		for n, pc in pieces do
			local r = pc.r
			if pc.kerb then
				nk += 1
				rect(`{name}Kerb{nk}`, r.x0, r.x1, r.z0, r.z1, kerbTone, "kerb")
			else
				np += 1
				rect(if n == biggest then name else `{name}{np}`, r.x0, r.x1, r.z0, r.z1, color, walkway)
			end
		end
	end
	local W = Hub.walks()
	local G = Hub.GRID
	local P, Ct = W.plaza, W.court
	pave("TowerPlaza", P.x0, P.z0, math.round((P.x1 - P.x0) / G), math.round((P.z1 - P.z0) / G), function()
		return true
	end, STONE, "walk")
	local cc = HubLayout.CORE_CENTER
	pave(
		"CoreCourt",
		Ct.x0,
		Ct.z0,
		math.round((Ct.x1 - Ct.x0) / G),
		math.round((Ct.z1 - Ct.z0) / G),
		function(x: number, z: number): boolean
			return math.abs(x - cc.X) < Hub.courtHalfAt(z - cc.Z)
		end,
		STONE,
		"court"
	)
	local mw = Hub.MAIN_HALF
	-- the main walk: apron to court, court to plaza, plaza to the south promenade (rev 112: it ends there)
	rect("MainWalkNorth", -mw, mw, W.apron.z1, W.court.z0, PATH, "walk")
	rect("MainWalkMid", -mw, mw, W.court.z1, W.plaza.z0, PATH, "walk")
	-- Flare the last stretch in two steps, leaving 11.2 studs beside each edge of the projector.
	local join = W.plaza.z0
	rect("SpotlightWest", -mw - 9, -mw, join - 12, join, PATH, "walk")
	rect("SpotlightEast", mw, mw + 9, join - 12, join, PATH, "walk")
	rect("SpotlightWestEntry", -mw - 6, -mw, join - 15, join - 12, PATH, "walk")
	rect("SpotlightEastEntry", mw, mw + 6, join - 15, join - 12, PATH, "walk")
	rect("MainWalk", -mw, mw, W.plaza.z1, W.prom.z0, PATH, "walk")
	-- the south promenade under the south row's kerbs (rev 112), between the column walks
	rect("SouthWalk", -W.col.x0, W.col.x0, W.prom.z0, W.prom.z1, PATH, "walk")
	for side = -1, 1, 2 do
		local function xs(a: number, b: number): (number, number)
			return math.min(side * a, side * b), math.max(side * a, side * b)
		end
		-- the cross walks: the north pair from the court's sides, the south pair from the main walk's
		-- (along the plaza's south kerb), both to the column walk
		local n0, n1 = xs(W.crossN.x0, W.crossN.x1)
		rect(`Cross{side}_1`, n0, n1, W.crossN.z0, W.crossN.z1, PATH, "walk")
		local e0, e1 = xs(W.crossNEnd.x0, W.crossNEnd.x1)
		rect(`Cross{side}_1End`, e0, e1, W.crossNEnd.z0, W.crossNEnd.z1, PATH, "walk")
		local s0, s1 = xs(mw, W.col.x0)
		rect(`Cross{side}_2`, s0, s1, W.crossS.z0, W.crossS.z1, PATH, "walk")
		-- the column walks run 8 studs past the end pens' floors (rev 142: six pens a column)
		local c0, c1 = xs(W.col.x0, W.col.x1)
		rect(`Walk{side}`, c0, c1, W.col.z0, W.col.z1, PATH, "walk")
	end
	-- the gate apron, and a darker sill between it and the gate floor (buildGate, a step higher)
	rect("GateApron", W.apron.x0, W.apron.x1, W.apron.z0, W.apron.z1, PATH, "walk")
	rect("GateSill", W.apron.x0, W.apron.x1, ZN, W.apron.z0, kerbTone)
end

-- the gate floor (Biome.GATE_FLOOR_TOP) spans the border wall: on the hub side it meets the gate sill edge to
-- edge (the lobby line), a step higher; on the zone side it lies on the start of zone 1's path
local GATE_FLOOR_TOP = Props.WALK_TOP + 3 * Props.LAYER_STEP

-- The warm circle (spec rev 10): the lobby lies under snow like the rest of the world, and the
-- Heat Tower keeps a green field round itself. Its edge is organic (lobes of uneven size at jittered
-- angles; since the map-wide pass stepped rows, not discs), with a band of frost-touched grass between
-- the green and the snow.
Hub.WARM_RADIUS = 48

-- Soft drifts of brighter and bluer snow on the open snowfield, so it is not one flat sheet
-- (visual debt CORE-07). Outside the warm circle and its frost band. Map-wide pass (2026-12-09, owner: no
-- circles in world models; the Scar's ground patches): each drift is an irregular clump of big cells in
-- three tones (Props.patchCells, 4-8 stud cells), flush with the snow and casting no shadow; drifts
-- that overlap sit a layer step apart (Props.levels on their reach).
local function buildSnowShade(ground: Instance)
	local g = Kit.folder(ground, "SnowShade")
	local rng = Random.new(Hub.SEED + 23)
	local t = HubLayout.TOWER_CENTER
	local placed = 0
	local tries = 0
	local shades: { { x: number, z: number, r: number } } = {}
	while placed < 22 and tries < 400 do
		tries += 1
		local r = 8 + rng:NextNumber() * 18
		local p = Vector3.new(rng:NextNumber(-HX + 12, HX - 12), 0, rng:NextNumber(ZN + 12, ZS - 12))
		local clear = (p - t).Magnitude - r > Hub.WARM_RADIUS + 34
			and (p - HubLayout.CORE_CENTER).Magnitude - r > HubLayout.CORE_RADIUS + 10
		if clear then
			placed += 1
			local bright = rng:NextNumber() < 0.45
			local color = if bright then hex("#F7FAFD") else hex("#DCE6F1")
			local rects, reach = Props.patchCells(2 * r, Hub.SEED + 2300 + placed, math.clamp(2 * r / 5, 4, 8), true)
			table.insert(shades, { x = p.X, z = p.Z, r = reach })
			local level = Props.levels(shades)[placed]
			local top = 0.04 + level * Props.LAYER_STEP
			local frame = CFrame.new(p.X, top - 0.1, p.Z) * CFrame.Angles(0, math.rad((placed * 37) % 90), 0)
			for k, rc in rects do
				Kit.part(
					g,
					`Shade{placed}_{k}`,
					Vector3.new(rc.x1 - rc.x0, 0.2, rc.z1 - rc.z0),
					frame * CFrame.new((rc.x0 + rc.x1) / 2, 0, (rc.z0 + rc.z1) / 2),
					if rc.tone == 1
						then color:Lerp(Color3.new(1, 1, 1), 0.5)
						elseif rc.tone == 3 then Props.shade(color, 0.95)
						else color,
					{ material = M.Snow, castShadow = false }
				)
			end
		end
	end
end

local function buildWarmth(ground: Instance)
	local g = Kit.folder(ground, "Warmth")
	local rng = Random.new(Hub.SEED + 17)
	local t = HubLayout.TOWER_CENTER
	-- each layer is a circle with lobes round its edge (uneven, never an even arc). Map-wide pass
	-- (2026-12-09, owner: no circles in world models): the layer is their union as stepped rows (Logic/
	-- StepRows, ROW deep on a grid round the tower) that butt at one top, so nothing in it overlaps; the
	-- green layer lies a layer step above the frost layer, on a grid half a row off the frost's (no side
	-- faces in one plane), and stays under the walks (Props.WALK_TOP). Returns the layer's centre height.
	local ROW = 6
	local function ring(
		prefix: string,
		radius: number,
		y: number,
		color: Color3,
		mat: Enum.Material,
		lobes: number,
		gridOffset: number
	): number
		local circles: { StepRows.Circle } = { { x = 0, z = 0, r = radius } }
		local a = rng:NextNumber() * math.pi * 2
		for _ = 1, lobes do
			-- uneven steps round the circle: never an even arc
			a += (math.pi * 2 / lobes) * (0.6 + rng:NextNumber() * 0.8)
			local d = radius - 6 + rng:NextNumber() * 8
			local r = 6 + rng:NextNumber() * 8
			table.insert(circles, { x = math.cos(a) * d, z = math.sin(a) * d, r = r })
		end
		for k, rc in StepRows.of(circles, ROW, false, gridOffset) do
			Kit.part(
				g,
				`{prefix}{k}`,
				Vector3.new(rc.x1 - rc.x0, 0.2, rc.z1 - rc.z0),
				CFrame.new(t.X + (rc.x0 + rc.x1) / 2, y, t.Z + (rc.z0 + rc.z1) / 2),
				color,
				{ material = mat, castShadow = false }
			)
		end
		return y
	end
	-- the grids sit a quarter row off the tower's centre, so no row line meets the Heat Tower's square
	-- steps (24 wide, 0.8 in per step) in one plane
	local frostHigh = ring("Frost", Hub.WARM_RADIUS + 14, 0.0, FROST_GRASS, M.Snow, 18, ROW / 4)
	local greenHigh =
		ring("Green", Hub.WARM_RADIUS, frostHigh + Props.LAYER_STEP, GRASS, M.Grass, 16, ROW / 4 + ROW / 2)
	-- the layers are 0.2 thick: the green top must stay a step under the lowest walk
	assert(greenHigh + 0.1 <= Props.WALK_TOP - Props.LAYER_STEP, "warm circle layers reach the walks")
end

local function buildBounds(root: Instance)
	local b = Kit.folder(root, "Bounds")
	b:SetAttribute("Architectural", "walls")
	local rng = Random.new(Hub.SEED + 1)
	-- ice walls with snow, an uneven crest on top (not one flat ring). One body per straight run
	-- (owner review 2026-12-03: "remove the seams on the ice"): Roblox maps a part's texture per
	-- face, so 18-stud segments of random height in two alternating colours showed a seam at every
	-- joint, and their overlaps z-fought. The body is one part in one colour; the crest is separate
	-- ice blocks on its snow lip, narrower than the body and alternating between two depths, each a
	-- different height, so no two of their faces share a plane.
	local CAP = hex("#EEF3FA")
	-- `rise`: a fraction of a stud per run, so two runs that meet never share a top (integer heights
	-- alone could match, and the tops flickered where the runs cross)
	local function wallRun(from: Vector3, to: Vector3, name: string, thick: number, rise: number)
		local dir = to - from
		local len = dir.Magnitude
		local along = dir.Unit
		local yaw = math.atan2(dir.X, dir.Z)
		local height = Bounds.LOBBY_WALL + rng:NextInteger(0, 2) + rise
		Kit.onGround(b, name, Vector3.new(thick, height, len), (from + to) / 2, yaw, HEDGE, { material = M.Glacier })
		Kit.onGround(
			b,
			`{name}Lip`,
			Vector3.new(thick + 1, 1.2, len),
			(from + to) / 2 + Vector3.new(0, height, 0),
			yaw,
			CAP,
			{ material = M.Snow }
		)
		local t, k, prev = 0, 0, 0
		while len - t > 1 do
			k += 1
			local l = 8 + rng:NextNumber() * 14
			if len - t - l < 6 then
				l = len - t
			end
			local ch = 1.5 + rng:NextNumber() * 6.5
			if math.abs(ch - prev) < 1.2 then
				ch += if ch < 4.5 then 1.5 else -1.5
			end
			prev = ch
			local w = thick - (if k % 2 == 0 then 5 else 2.5)
			local c = from + along * (t + l / 2) + Vector3.new(0, height + 1.2, 0)
			Kit.onGround(b, `{name}Crest{k}`, Vector3.new(w, ch, l), c, yaw, HEDGE, { material = M.Glacier })
			Kit.onGround(
				b,
				`{name}Crest{k}Cap`,
				Vector3.new(w + 1, 2, l - 0.3),
				c + Vector3.new(0, ch, 0),
				yaw,
				CAP,
				{ material = M.Snow }
			)
			t += l
		end
	end
	local wx = HX + 8
	local gw = HubLayout.GATE_WIDTH / 2
	wallRun(Vector3.new(-HX - 18, 0, NORTH_LINE), Vector3.new(-gw, 0, NORTH_LINE), "NorthW", 18, 0.5)
	wallRun(Vector3.new(gw, 0, NORTH_LINE), Vector3.new(HX + 18, 0, NORTH_LINE), "NorthE", 18, 0.75)
	-- the south wall starts inside the side walls (from their outer face it shared that face's plane)
	wallRun(Vector3.new(-HX - 15, 0, ZS + 8), Vector3.new(HX + 15, 0, ZS + 8), "South", 16, 0.25)
	wallRun(Vector3.new(-wx, 0, NORTH_LINE), Vector3.new(-wx, 0, ZS + 8), "West", 16, 0)
	wallRun(Vector3.new(wx, 0, NORTH_LINE), Vector3.new(wx, 0, ZS + 8), "East", 16, 0)
end

local function buildGate(root: Instance)
	-- the open gate into zone 1: a warm stone arch, the first zone's name, a bridge over the passage
	local m = Kit.model(root, "ZoneGate")
	m:SetAttribute("Architectural", "gate")
	local first = Biomes.list[1]
	local gw = HubLayout.GATE_WIDTH / 2
	local gcf = CFrame.lookAt(Vector3.new(0, 0, ZN - 2), Vector3.new(0, 0, ZN + 5)) -- faces the lobby
	-- ice like the walls it joins, 0.3 proud of their faces (flush, its ends z-fought with them); its
	-- underside 0.3 above the post caps' (level with them it flickered from below, owner 2026-12-04)
	Kit.part(
		m,
		"Bridge",
		Vector3.new(HubLayout.GATE_WIDTH + 2, 3.7, 18.6),
		CFrame.new(0, 27.15, NORTH_LINE),
		HEDGE,
		{ material = M.Glacier }
	)
	Kit.part(
		m,
		"Floor",
		Vector3.new(HubLayout.GATE_WIDTH, 0.3, Biomes.BORDER),
		CFrame.new(0, GATE_FLOOR_TOP - 0.15, NORTH_LINE),
		PATH,
		{ material = M.Pavement }
	):SetAttribute("Walkway", "gate floor")
	for side = -1, 1, 2 do
		Kit.part(m, `Plinth{side}`, Vector3.new(7, 2, 7), gcf * CFrame.new(side * (gw + 2.6), 1, 0), STONE_DARK, {
			material = M.Cobblestone,
		})
		Kit.part(m, `Post{side}`, Vector3.new(5, 23, 5), gcf * CFrame.new(side * (gw + 2.6), 13.5, 0), STONE, {
			material = M.Cobblestone,
		})
		Kit.part(
			m,
			`PostCap{side}`,
			Vector3.new(6.4, 1.6, 6.4),
			gcf * CFrame.new(side * (gw + 2.6), 25.8, 0),
			BASE_TRIM
		)
		-- 5.5 studs in front of the wall face: at 3 the lantern's roof was a step onto the wall top
		-- (owner playtest 2026-12-04, Bounds.WALL_KEEP)
		Props.lamp(
			m,
			`Lamp{side}`,
			(gcf * CFrame.new(side * (gw + 9), 0, -5.5)).Position,
			0,
			1.1,
			Scenery.STYLE.hub.props
		)
	end
	Kit.part(m, "Lintel", Vector3.new(HubLayout.GATE_WIDTH + 14, 3.6, 6), gcf * CFrame.new(0, 27.4, 0), STONE_DARK, {
		material = M.Cobblestone,
	})
	Kit.part(
		m,
		"Keystone",
		Vector3.new(5, 5, 6.6),
		gcf * CFrame.new(0, 29, 0) * CFrame.Angles(0, 0, math.rad(45)),
		first.ice.color,
		{
			material = M.Ice,
		}
	)
	local sign = Kit.sign(
		m,
		"Sign",
		Vector3.new(22, 5, 0.6),
		gcf * CFrame.new(0, 23, -3.2),
		string.upper(first.name),
		"Zone 1 - open"
	)
	-- The frozen pet leads at spawn. Keep the wayfinding readable for the last seven
	-- seconds of the walk to the arch, including the turn past the crater.
	local face = sign:FindFirstChildOfClass("SurfaceGui")
	if face then
		face.MaxDistance = 120
		-- Range the backing with the lettering so a blank dark plaque never hangs over
		-- the distant path. Keep the same sign face, colours and near lettering.
		sign.Transparency = 1
		sign.CastShadow = false
		local backing = Instance.new("Frame")
		backing.Name = "Plaque"
		backing.Size = UDim2.fromScale(1, 1)
		backing.BackgroundColor3 = sign.Color
		backing.BorderSizePixel = 0
		backing.ZIndex = 0
		backing.Parent = face
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.2, 0)
		corner.Parent = backing
	end
	-- two tall frost spires flank the gate and rise over the walls: the Heat Tower stands on the
	-- spawn-to-gate axis and hides the arch, the spires stay visible on both sides of it (visual
	-- debt CORE-07: gate not visible from spawn). A matched pair: architecture, not decor.
	for side = -1, 1, 2 do
		-- in front of the wall face (plinth back edge 1 stud into it), not sunk into the wall
		local base = CFrame.new(side * 44, 0, NORTH_LINE + 18)
		local spire = Kit.model(m, `FrostSpire{side}`)
		spire:SetAttribute("Architectural", "gate")
		Kit.part(spire, "Plinth", Vector3.new(16, 6, 16), base * CFrame.new(0, 3, 0), STONE_DARK, {
			material = M.Cobblestone,
		})
		local y = 6
		-- ~95 studs to the crystal: well above the 60-stud Heat Tower crown line from the spawn
		-- camera (CORE-07 debt: "spires could be taller")
		local widths = { 14, 12, 10, 8, 5.5 }
		local heights = { 24, 21, 18, 15, 11 }
		for i, w in widths do
			local h = heights[i]
			Kit.part(
				spire,
				`Tier{i}`,
				Vector3.new(w, h, w),
				base * CFrame.new(0, y + h / 2, 0) * CFrame.Angles(0, if i % 2 == 0 then math.rad(45) else 0, 0),
				-- deeper ice than the walls, so the spires stand out against them
				if i % 2 == 0 then hex("#9CCBEB") else hex("#7FB8E0"),
				{ material = M.Glacier }
			)
			y += h
		end
		local crystal = Kit.part(
			spire,
			"Crystal",
			Vector3.new(5, 5, 5),
			base * CFrame.new(0, y + 3.4, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
			hex("#9FE3FF"),
			{ material = M.Neon }
		)
		local beacon = Instance.new("PointLight")
		beacon.Color = hex("#8FD8FF")
		beacon.Range = 36
		beacon.Brightness = 1.2
		beacon.Shadows = false
		beacon.Parent = crystal
	end
	-- no painted diamonds on the road to the gate (owner 2026-12-04: "these diamonds are not needed
	-- here"); the guide trail's chevrons do the wayfinding
end

-- Square to the tower, at the widened entrance to the plaza from Core Ice.
-- Stone footing, brass frame and a cold optical stack echo the tower's warm coils.
local function buildSpotlight(root: Instance)
	local stand = Kit.model(root, "WildlifeSpotlight")
	stand:SetAttribute("Architectural", "Projector housing and paired brass terminals")
	stand.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local cf = CFrame.new(HubLayout.SPOTLIGHT_CENTER + Vector3.yAxis * Props.WALK_TOP)
	local dark, brass, light = hex("#173552"), hex("#DAA855"), hex("#56DBFF")
	local function slab(name: string, size: Vector3, y: number, color: Color3, material: Enum.Material, solid: boolean?)
		return Kit.part(stand, name, size, cf * CFrame.new(0, y, 0), color, {
			material = material,
			collide = solid == true,
			touch = false,
			query = solid == true,
		})
	end
	slab("Footing", HubLayout.SPOTLIGHT_SIZE, HubLayout.SPOTLIGHT_SIZE.Y / 2, STONE_DARK, M.Slate, true)
	slab("BrassSill", Vector3.new(10.1, 0.22, 8.1), 0.59, brass, M.Metal)
	local display = slab("Catalogue", Vector3.new(9.6, 2.65, 7.5), 2.025, dark, M.SmoothPlastic, true)
	slab("Lip", Vector3.new(10, 0.22, 8), 3.46, brass, M.Metal)
	slab("LightBand", Vector3.new(9.55, 0.16, 7.55), 3.65, hex("#158EB8"), M.Neon)
	slab("Deck", Vector3.new(9.9, 0.32, 7.9), 3.89, dark, M.Metal, true)
	slab("Aperture", Vector3.new(6.2, 0.12, 6.2), 4.11, hex("#168BC7"), M.Neon)
	slab("Lens", Vector3.new(5.8, 0.09, 5.8), 4.215, hex("#154574"), M.SmoothPlastic)
	Kit.part(
		stand,
		"Emitter",
		Vector3.new(3.65, 0.08, 3.65),
		cf * CFrame.new(0, 4.3, 0) * CFrame.Angles(0, math.pi / 4, 0),
		hex("#35ACD2"),
		{
			material = M.SmoothPlastic,
			collide = false,
			touch = false,
			query = false,
			castShadow = false,
		}
	)
	local function panel(part: BasePart, face: Enum.NormalId, width: number)
		local sign = Instance.new("SurfaceGui")
		sign.Name = face.Name
		sign.Face = face
		sign.CanvasSize = Vector2.new(width, 265)
		sign.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sign.LightInfluence = 0
		sign.AlwaysOnTop = false
		sign.MaxDistance = 145
		sign.Parent = part
		local function label(id: string, text: string, y: number, h: number, color: Color3)
			local line = Instance.new("TextLabel")
			line.Name = id
			line.BackgroundTransparency = 1
			line.Position = UDim2.fromOffset(53, y)
			line.Size = UDim2.fromOffset(width - 106, h)
			line.TextScaled = true
			line.FontFace = Theme.font.display
			line.TextColor3 = color
			line.Text = text
			line.Parent = sign
		end
		label("Title", "WILDLIFE SPOTLIGHT", 12, 52, light)
		label("Species", "", 68, 98, Color3.new(1, 1, 1))
		label("Habitat", "", 174, 72, light)
	end
	panel(display, Enum.NormalId.Front, 960)
	panel(display, Enum.NormalId.Back, 960)
	for _, side in { -1, 1 } do
		local terminal = Kit.part(
			stand,
			"Terminal",
			Vector3.new(0.26, 2.54, 7.68),
			cf * CFrame.new(side * 4.93, 2.025, 0),
			dark,
			{ material = M.Metal }
		)
		panel(terminal, if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right, 800)
		Kit.part(stand, "Prism", Vector3.new(0.38, 0.37, 4.4), cf * CFrame.new(side * 4.62, 4.235, 0), hex("#26AEDB"), {
			material = M.Neon,
			collide = false,
			touch = false,
			query = false,
		})
	end
end

local function buildTower(root: Instance)
	-- the Heat Tower: a giant heater, the lobby's landmark and the reason the square stays green.
	-- Reads as a heat source (visual review 2026-12-03 #4): a dark iron column wound with glowing
	-- copper coils and a caged orange core on top.
	local m = Kit.model(root, "HeatTower")
	m:SetAttribute("Architectural", "landmark")
	local pos = HubLayout.TOWER_CENTER
	local IRON, COPPER, CORE = hex("#3A3D45"), hex("#B8743A"), hex("#FF8A2B")
	local body = Kit.stepped(m, "Body", Vector3.new(24, 5, 24), pos, 0, 4, 0.8, hex("#B98C5C"), hex("#A87D50"))
	for _, step in body:GetChildren() do
		if step:IsA("BasePart") then
			step.Material = M.Sandstone
		end
	end
	local shaftBase = pos + Vector3.new(0, 20, 0)
	Kit.onGround(m, "Shaft", Vector3.new(6.5, 17, 6.5), shaftBase, math.rad(45), IRON, { material = M.DiamondPlate })
	-- three coils up the shaft: a copper ring with a glowing band inside
	for k, y in { 3.5, 8, 12.5 } do
		local c = CFrame.new(shaftBase + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90))
		Kit.part(
			m,
			`Coil{k}`,
			Vector3.new(1.4, 10.5, 10.5),
			c,
			COPPER,
			{ material = M.Metal, shape = Enum.PartType.Cylinder }
		)
		Kit.part(
			m,
			`CoilGlow{k}`,
			Vector3.new(0.6, 10.9, 10.9),
			c,
			CORE,
			{ material = M.Neon, shape = Enum.PartType.Cylinder }
		)
	end
	local top = shaftBase + Vector3.new(0, 17, 0)
	-- bowl, rim, cap and crown share one orientation so no corner sticks out from under the piece
	-- above it, and the cage posts (on the diagonals) stand on the rim and carry the cap (owner
	-- review 2026-12-03: the cap floated beside the posts and the bowl's corners poked out)
	Kit.onGround(m, "Bowl", Vector3.new(13, 2, 13), top, 0, IRON, { material = M.Metal })
	Kit.onGround(m, "BowlRim", Vector3.new(14, 0.8, 14), top + Vector3.new(0, 2, 0), 0, COPPER, { material = M.Metal })
	-- the core (map-wide pass 2026-12-09, owner: no balls; round masses are stepped boxes, as for the
	-- pets): a glowing column through a wider, lower slab, inside a glass box; all of it inside the cage
	-- (the bands' inner faces 3.98 off the middle, the posts' inner corners on the diagonals at 3.88 x
	-- 3.88) and over the bowl's rim (top 2.8 over `top`)
	local core =
		Kit.part(m, "Core", Vector3.new(5, 8.2, 5), CFrame.new(top + Vector3.new(0, 7, 0)), CORE, { material = M.Neon })
	Kit.part(
		m,
		"CoreSlab",
		Vector3.new(7.2, 5, 7.2),
		CFrame.new(top + Vector3.new(0, 7, 0)),
		CORE,
		{ material = M.Neon }
	)
	Kit.part(
		m,
		"CoreHalo",
		Vector3.new(7.7, 8.3, 7.7),
		CFrame.new(top + Vector3.new(0, 7, 0)),
		hex("#FFC36B"),
		{ material = M.Glass, transparency = 0.6, collide = false }
	)
	-- the cage: four iron posts and a ring round the core, capped with a copper crown
	for k = 1, 4 do
		local a = math.rad(45) + k * math.pi / 2
		Kit.onGround(
			m,
			`CagePost{k}`,
			Vector3.new(1, 12, 1),
			top + Vector3.new(math.cos(a) * 6.2, 2, math.sin(a) * 6.2),
			-a,
			IRON
		)
	end
	-- a band of four bars from post to post round the core (a solid disc used to cut through it)
	for k = 1, 4 do
		local a0 = math.rad(45) + k * math.pi / 2
		local a1 = a0 + math.pi / 2
		local p0 = Vector3.new(math.cos(a0) * 6.2, 0, math.sin(a0) * 6.2)
		local p1 = Vector3.new(math.cos(a1) * 6.2, 0, math.sin(a1) * 6.2)
		-- neighbouring bars overlap at the posts: alternate heights so their faces never coincide
		local mid = top + (p0 + p1) / 2 + Vector3.new(0, 7.5 + (k % 2) * 0.06, 0)
		Kit.part(
			m,
			`CageBand{k}`,
			Vector3.new(0.8, 0.8, (p1 - p0).Magnitude + 1),
			CFrame.lookAt(mid, mid + (p1 - p0)),
			IRON,
			{ material = M.Metal }
		)
	end
	Kit.onGround(m, "Cap", Vector3.new(11, 1.4, 11), top + Vector3.new(0, 14, 0), 0, COPPER, { material = M.Metal })
	Kit.onGround(m, "Crown", Vector3.new(5, 2, 5), top + Vector3.new(0, 15.4, 0), 0, IRON, { material = M.Metal })
	Kit.onGround(
		m,
		"Finial",
		Vector3.new(1.6, 3.5, 1.6),
		top + Vector3.new(0, 17.4, 0),
		math.rad(45),
		CORE,
		{ material = M.Neon }
	)
	-- The copper fork sits flush on the top of the glowing finial. The centre
	-- conductor ends at the same point as the storm event, even with streaming.
	local rod = Kit.model(m, "LightningRod")
	local function section(
		name: string,
		x: number,
		y: number,
		w: number,
		h: number,
		d: number,
		color: Color3,
		glow: boolean?
	)
		Kit.onGround(
			rod,
			name,
			Vector3.new(w, h, d),
			pos + Vector3.new(x, y, 0),
			0,
			color,
			{ material = if glow then M.Neon else M.Metal, collide = false, touch = false, query = false }
		)
	end
	section("Socket", 0, 57.9, 2.6, 0.9, 2.6, COPPER)
	section("Insulator", 0, 58.8, 1.8, 1.3, 1.8, IRON)
	section("Crossbar", 0, 60.1, 5.6, 0.8, 1.2, COPPER)
	for _, side in { -1, 1 } do
		section("Prong" .. side, side * 2.35, 60.9, 0.72, 2.4, 0.72, COPPER)
	end
	section("Conductor", 0, 60.9, 1.05, 4.6, 1.05, COPPER)
	section("Collar", 0, 65.5, 1.45, 0.65, 1.45, IRON)
	section("Charge", 0, 66.15, 1.15, 0.55, 1.15, CORE, true)
	section("Tip", 0, 66.7, 0.68, HubLayout.LIGHTNING_TIP.Y - pos.Y - 66.7, 0.68, hex("#FFD49A"))
	local light = Instance.new("PointLight")
	light.Color = CORE
	-- a soft warm pool round the foot; brighter values blew the base out (visual review round 2)
	light.Range = 45
	light.Brightness = 0.9
	light.Parent = core
	-- heat shimmer: a few slow embers rising from the core (cheap, one emitter)
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Color = ColorSequence.new(hex("#FFB347"), hex("#FF6A2B"))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	embers.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	embers.Lifetime = NumberRange.new(2, 3.5)
	embers.Rate = 6
	embers.Speed = NumberRange.new(3, 5)
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Parent = core
end

local function buildBase(root: Instance, index: number)
	local L = HubLayout.base(index)
	local m = Kit.model(root, `Base{index}`)
	m:SetAttribute("BaseIndex", index)
	m:SetAttribute("Architectural", "base")
	CollectionService:AddTag(m, "Base")
	local cf = L.cframe
	local W, D = HubLayout.BASE_WIDTH, HubLayout.BASE_DEPTH
	local pair = AWNINGS[index]
	-- floor with a darker kerb, one step up from the walkway (the pen walkway runs under the kerb:
	-- its top is 0.12 below the kerb's, 0.02 below flickered). The kerb outlines the whole pen (floor
	-- and stall): decor keeps PlacementLint.WALK_CLEARANCE off it (QA 2026-12-04: a drift on Base8's
	-- floor behind the shelves; Walkways.tidy, lint "keepout")
	Kit.part(
		m,
		"Kerb",
		Vector3.new(W + 2, 0.6, D + 2),
		cf * CFrame.new(0, 0.3, 0),
		BASE_TRIM,
		{ material = M.Cobblestone }
	)
		:SetAttribute("KeepOut", "pen")
	Kit.part(m, "Floor", Vector3.new(W, 0.8, D), cf * CFrame.new(0, 0.4, 0), BASE_FLOOR, { material = M.Pavement })
	-- back wall with a cap, the striped awning over the gallery
	-- stands on the floor (down to the ground, its back face shared the floor's)
	Kit.part(
		m,
		"BackWall",
		Vector3.new(W, 11.6, HubLayout.BACK_WALL),
		cf * CFrame.new(0, 6.6, D / 2 - HubLayout.BACK_WALL / 2),
		BASE_TRIM,
		{ material = M.Brick }
	)
	Kit.part(m, "BackCap", Vector3.new(W + 1, 1, 2.8), cf * CFrame.new(0, 12.9, D / 2 - 1), STONE_DARK)
	local awningAt = cf * CFrame.new(0, 11.6, D / 2 - 2.2)
	local awning = Props.awning(m, "Awning", awningAt, W - 1, 7.5, pair[1], pair[2])
	-- icicles under the valance (Warm Front drips from them where the player spends most time); they hang
	-- over the back row's pets, so none reaches below HubLayout.GALLERY_CLEAR (spec rev 130: exhibit pets
	-- at their real size stand up to that height)
	local valanceY = awning:GetAttribute("ValanceY") :: number
	Props.icicles(
		awning,
		awningAt * CFrame.new(0, valanceY, awning:GetAttribute("ValanceZ") :: number),
		W - 3,
		hex("#CFE9FA"),
		Random.new(Hub.SEED + 300 + index),
		(awningAt.Position.Y - cf.Position.Y) + valanceY - HubLayout.GALLERY_CLEAR
	)
	-- a warm lamp hangs under the awning and a tall flag in the awning colours rises behind the
	-- back wall, so every pen reads from the plaza (visual debt CORE-07: pens small at the edges)
	-- the chain runs from the lamp up into the awning (a 1-stud chain stopped short of it)
	Kit.part(m, "LampChain", Vector3.new(0.2, 2.6, 0.2), cf * CFrame.new(0, 10.8, D / 2 - 5), STONE_DARK)
	local lamp = Kit.part(
		m,
		"AwningLamp",
		Vector3.new(1.2, 1.4, 1.2),
		cf * CFrame.new(0, 8.8, D / 2 - 5),
		hex("#FFC27A"),
		{ material = M.Neon, collide = false }
	)
	local glow = Instance.new("PointLight")
	glow.Color = hex("#FFB766")
	glow.Range = 18
	glow.Brightness = 1.1
	glow.Shadows = false
	glow.Parent = lamp
	local flagAt = cf * CFrame.new(HubLayout.FLAG_X, 0, HubLayout.FLAG_Z)
	Kit.part(m, "FlagFoot", Vector3.new(1.6, 0.8, 1.6), flagAt * CFrame.new(0, 0.4, 0), STONE_DARK)
	Kit.part(m, "FlagPole", Vector3.new(0.7, 28, 0.7), flagAt * CFrame.new(0, 14, 0), hex("#4A3426"), {
		material = M.Wood,
	})
	Kit.part(m, "FlagTop", Vector3.new(1, 1, 1), flagAt * CFrame.new(0, 28.5, 0), hex("#F2C14E"), {
		material = M.Metal,
	})
	Kit.part(m, "Flag", Vector3.new(0.2, 5.6, 9), flagAt * CFrame.new(0, 24.8, -4.85), pair[1], { material = M.Fabric })
	Kit.part(
		m,
		"FlagStripe",
		Vector3.new(0.3, 1.2, 9.1), -- 0.05 proud of the flag (0.01-0.02 flickered)
		flagAt * CFrame.new(0, 24.8, -4.85),
		pair[2],
		{ material = M.Fabric }
	)
	-- side fences (the front stays open), lanterns on the front corners
	for side = -1, 1, 2 do
		Props.fence(
			m,
			`Fence{side}`,
			-- on the kerb (top 0.6)
			(cf * CFrame.new(side * (W / 2 + 0.4), 0.6, -D / 2 + 1)).Position,
			(cf * CFrame.new(side * (W / 2 + 0.4), 0.6, D / 2 - 2)).Position,
			{ height = 3.4, bay = 6.5 }
		)
		Props.lamp(
			m,
			`Lantern{side}`,
			(cf * CFrame.new(side * HubLayout.LANTERN_X, 0, HubLayout.LANTERN_Z)).Position,
			0,
			0.7,
			Scenery.STYLE.hub.props
		)
	end
	-- gallery steps behind the pedestals; each pedestal stands on its step (owner review: the old
	-- 0.6-stud plates were sunk flush into the steps and read as flat stains)
	local plinth = HubLayout.PEDESTAL_HEIGHT
	local lowTop, highTop = HubLayout.PEDESTAL_LOW_TOP - plinth, HubLayout.PEDESTAL_HIGH_TOP - plinth
	local TD = HubLayout.TIER_DEPTH -- the steps' places are HubLayout's (ExhibitLogic.slotRoom reads them)
	Kit.part(m, "TierLow", Vector3.new(W - 4, lowTop, TD), cf * CFrame.new(0, lowTop / 2, HubLayout.TIER_LOW_Z), STONE2)
	Kit.part(
		m,
		"TierHigh",
		Vector3.new(W - 4, highTop, TD),
		cf * CFrame.new(0, highTop / 2, HubLayout.TIER_HIGH_Z),
		STONE
	)
	local pedestals = Kit.folder(m, "Pedestals")
	for i, pcf in L.pedestals do
		local top = pcf.Position
		local turn = pcf - pcf.Position
		local p = Kit.part(
			pedestals,
			`P{i}`,
			Vector3.new(3.2, plinth, 3.2),
			CFrame.new(top - Vector3.new(0, plinth / 2, 0)) * turn,
			hex("#F2E8D6"),
			{ material = M.Marble }
		)
		p:SetAttribute("Slot", i)
		Kit.part(
			pedestals,
			`P{i}Foot`,
			Vector3.new(3.7, 0.16, 3.7),
			CFrame.new(top - Vector3.new(0, plinth - 0.08, 0)) * turn,
			BASE_TRIM
		)
	end
	-- collector pad on the floor (it lay inside the 0.8-stud floor: hidden, and nobody could touch it)
	local floorTop = 0.8
	local pad = Kit.part(
		m,
		"Collector",
		Vector3.new(6, 0.3, 6),
		L.collector * CFrame.new(0, floorTop + 0.15, 0),
		hex("#F2C14E"),
		{ material = M.Neon }
	)
	pad:SetAttribute("BaseIndex", index)
	CollectionService:AddTag(pad, "Collector")
	Kit.part(m, "CollectorRim", Vector3.new(7.4, 0.2, 7.4), L.collector * CFrame.new(0, floorTop + 0.1, 0), BASE_TRIM)
	-- nameplate: the server writes the owner's name into the `Owner` labels (Exhibit)
	local sign = Kit.part(
		m,
		"Sign",
		Vector3.new(8, 3.2, 0.8),
		L.sign * CFrame.new(0, 4.2, 0) * CFrame.Angles(0, math.pi, 0),
		hex("#5A3E2A"),
		{ material = M.WoodPlanks }
	)
	Kit.part(
		m,
		"SignPost",
		Vector3.new(0.8, 2.6, 0.8),
		L.sign * CFrame.new(0, 1.3, 0),
		hex("#5A3E2A"),
		{ material = M.Wood }
	)
	sign:SetAttribute("BaseIndex", index)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `Plate{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Name = "Owner"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.92, 0.8)
		label.Position = UDim2.fromScale(0.04, 0.1)
		label.FontFace = Theme.font.display
		label.TextScaled = true
		label.TextColor3 = Theme.palette.text
		label.TextStrokeTransparency = 0.4
		label.Text = "Free Pen"
		label.Parent = gui
		gui.Parent = sign
	end
	-- spawn point marker (no starter blocks at the pen since spec rev 19)
	local sp = Kit.part(
		m,
		"Spawn",
		Vector3.new(4, 0.2, 4),
		CFrame.new(L.spawn.Position.X, 0.1, L.spawn.Position.Z),
		STONE,
		{ transparency = 1, collide = false, query = false, touch = false }
	)
	sp:SetAttribute("BaseIndex", index)
end

local function buildCoreCrater(root: Instance)
	local m = Kit.model(root, "CoreCrater")
	m:SetAttribute("Architectural", "event stage")
	local c = HubLayout.CORE_CENTER
	local r = HubLayout.CORE_RADIUS
	-- octagonal rim (intentional symmetric architecture: the event stage), closed all round (owner review
	-- 2026-12-03: open corners). Mitred (Studio review 2026-12-09, V13: each side ran past the corner into
	-- its neighbour under a corner stone, and the overlaps showed): Props.octagonRing, one top for all;
	-- the ice is an octagonal sheet inside the rim (a square's corners stuck out past it; the round sheet
	-- went in the map-wide pass).
	local RIM_D, RIM_H = 4, 1.6
	Props.octagonRing(m, "Rim", CFrame.new(c), r - RIM_D / 2, r + RIM_D / 2, RIM_H, RIM_H, function(k)
		return if k % 2 == 0 then STONE_DARK else STONE_DARK:Lerp(STONE, 0.18)
	end, M.Cobblestone)
	-- the ice inside the rim: an octagon under the rim's inner half (map-wide pass 2026-12-09: it was a disc),
	-- its flats on the rim's sides; three butting blocks and four flat corner triangles, top 0.7
	local frame, iceTop = CFrame.new(c), 0.7
	for _, part in Props.octagon(m, "Floor", frame, r - 0.5, iceTop, 0.5, LakeIce.COLOR, LakeIce.MATERIAL) do
		LakeIce.polish(part)
	end
	local frost = Kit.model(m, "IceFrost")
	-- A thin lip inside the stone ring follows its mitres. Neither it nor the glints affect the event.
	local iceEdge = r - RIM_D / 2 - 0.06
	for _, part in
		Props.octagonRing(frost, "Rim", frame, iceEdge - 0.8, iceEdge, iceTop + 0.07, 0.08, function()
			return LakeIce.FROST
		end, LakeIce.MATERIAL)
	do
		LakeIce.highlight(part)
	end
	-- An inscribed square with room to the rim keeps all the bars well within the octagonal floor.
	local glintArea = { { x0 = -8, x1 = 8, z0 = -8, z1 = 8 } }
	local glintLobes = { { x = 0, z = 0, r = 8 } }
	LakeIce.glints(frost, frame, glintArea, glintLobes, iceTop, 3, Random.new(Hub.SEED + 7310))
	local anchor = Kit.part(
		m,
		"CoreAnchor",
		Vector3.new(1, 1, 1),
		CFrame.new(c + Vector3.new(0, 0.5, 0)),
		STONE,
		{ transparency = 1, collide = false, query = false, touch = false }
	)
	CollectionService:AddTag(anchor, "CoreAnchor")
end

local function blocked(p: Vector3): boolean
	local ax, z = math.abs(p.X), p.Z
	if ax > HX - 10 or z < ZN + 10 or z > ZS - 10 then
		return true -- wall feet (edge props go there)
	end
	if ax > 104 and ax < 180 and z > -130 then
		return true -- the pen columns and their walkways (rev 142: down to the south wall's feet)
	end
	if ax < 158 and z > SOUTH_EDGE - 6 then
		return true -- the south row (rev 112), its promenade and the strip behind it
	end
	if (p - HubLayout.TOWER_CENTER).Magnitude < 44 or (p - HubLayout.CORE_CENTER).Magnitude < 36 then
		return true
	end
	if (ax < 30 and z < ZN + 60) or (ax < 62 and z < ZN + 30) then -- gate approach and frost spires
		return true -- gate apron
	end
	if ax < 16 then
		return true -- the main walk
	end
	if ax < 112 and (math.abs(z + 52) < 13 or math.abs(z - 52) < 13) then
		return true -- cross walks
	end
	return false
end

local function buildDressing(root: Instance)
	local f = Kit.folder(root, "Dressing")
	local rng = Random.new(Hub.SEED + 7)
	Scenery.resetRegistry()
	-- over the whole lobby (rev 112: centred on it; it was centred on z 0 while the lobby was symmetric)
	local mid = Vector3.new(0, 0, (ZN + ZS) / 2)
	local centres = Kit.scatter(rng, mid, HX - 10, (ZS - ZN) / 2 - 10, Hub.CLUSTERS, 22, blocked)
	for i, c in centres do
		-- every cluster centre lies outside the warm circle (`blocked` keeps 44 studs round the
		-- tower), so all of them are snowed in
		Scenery.cluster(f, `Cluster{i}`, HUB_FROST_B, c, rng)
	end
	-- trees and bushes along the hedge walls, uneven gaps, the gate kept clear
	local edge = Kit.folder(f, "Edge")
	local sides = {
		{ a = Vector3.new(-HX, 0, ZN), d = Vector3.new(0, 0, 1), inward = Vector3.new(1, 0, 0), len = ZS - ZN },
		{ a = Vector3.new(HX, 0, ZN), d = Vector3.new(0, 0, 1), inward = Vector3.new(-1, 0, 0), len = ZS - ZN },
		{ a = Vector3.new(-HX, 0, ZN), d = Vector3.new(1, 0, 0), inward = Vector3.new(0, 0, 1), len = 2 * HX },
		{ a = Vector3.new(-HX, 0, ZS), d = Vector3.new(1, 0, 0), inward = Vector3.new(0, 0, -1), len = 2 * HX },
	}
	local k = 0
	for _, side in sides do
		local t = 6 + rng:NextNumber() * 16
		while t < side.len - 6 do
			local p = side.a + side.d * t + side.inward * (7 + rng:NextNumber() * 6)
			local nearGate = math.abs(p.X) < 56 and p.Z < ZN + 30 -- gate and its frost spires
			if not nearGate then
				k += 1
				-- Break up the long runs beside the pen columns without changing the random
				-- stream (or the opening in the northern wall).
				if side.d.Z ~= 0 then
					p += side.inward * (2 + 3 * math.sin(k * 0.9)) + side.d * (5 * math.sin(k * 1.1))
				end
				local kind = Scenery.STYLE.hub.edge[rng:NextInteger(1, #Scenery.STYLE.hub.edge)]
				-- Keep side-wall banks off the long drift alignment across the plaza.
				if side.d.Z ~= 0 and kind == "drift" and math.abs(p.Z) < 145 then
					p -= side.d * 4
				end
				Scenery.place(
					kind,
					edge,
					`{kind}{k}`,
					p,
					rng:NextNumber() * math.pi * 2,
					0.9 + rng:NextNumber() * 0.6,
					HUB_B,
					rng
				)
			end
			t += 18 + rng:NextNumber() * 26
		end
	end
end

-- Bounds and walk clearance can both push props back into the clumps. Test the final
-- placement, including the canopy, with the same part boxes as SpatialAudit. Snow may
-- bank shallowly against a trunk. Keep the first prop (cluster heroes precede infill).
local function clips(a: Instance, b: Instance): boolean
	local parts = b:GetDescendants()
	for _, pa in a:GetDescendants() do
		if pa:IsA("BasePart") then
			for _, pb in parts do
				if pb:IsA("BasePart") and SpatialAudit.penetration(pa.CFrame, pa.Size, pb.CFrame, pb.Size) > 0.6 then
					return true
				end
			end
		end
	end
	return false
end

-- Walk clearance uses the ground footprint and wall jump clearance depends on
-- height. Reserve the pen plates and perimeter for the whole silhouette too,
-- including high branches and low banks. Skip a blocked sample without rerolling.
local function hitsStructure(inst: Instance, inner: Bounds.Rect, plates: { HubLayout.Rect }): boolean
	for _, part in inst:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local lo, hi = Bounds.aabb(part)
		if
			lo.X < inner.minX + Bounds.PROUD
			or hi.X > inner.maxX - Bounds.PROUD
			or lo.Z < inner.minZ + Bounds.PROUD
			or hi.Z > inner.maxZ - Bounds.PROUD
		then
			return true
		end
		for _, plate in plates do
			if lo.X < plate.maxX and hi.X > plate.minX and lo.Z < plate.maxZ and hi.Z > plate.minZ then
				return true
			end
		end
	end
	return false
end

local function thinDressing(root: Instance, inner: Bounds.Rect): number
	local plates: { HubLayout.Rect } = {}
	for i = 1, HubLayout.BASE_COUNT do
		table.insert(plates, HubLayout.plate(i))
	end
	local kept: { PlacementLint.Entry } = {}
	local cleared = 0
	for _, e in PlacementLint.collect(root) do
		local inst = e.inst
		if not inst or not e.decor or e.arch then
			continue
		end
		-- Protect the first field's central sightlines from the spawn camera, 8 studs
		-- behind the player. A low bank of snow can stay beneath the view.
		local radius = Vector2.new(e.size.X, e.size.Z).Magnitude / 2
		local clear = (e.size.Y > 3 and e.pos.Z < 0 and math.abs(e.pos.X) < (8 - e.pos.Z) * 0.32 + radius)
			or hitsStructure(inst, inner, plates)
		if not clear then
			for _, prev in kept do
				local other = prev.inst
				if
					other
					and (prev.pos - e.pos).Magnitude <= radius + prev.size.Magnitude / 2
					and clips(inst, other)
				then
					clear = true
					break
				end
			end
		end
		if clear then
			inst:Destroy()
			cleared += 1
		else
			table.insert(kept, e)
		end
	end
	return cleared
end

-- Where lobby furniture must not stand and props pushed off a walk must not land (Walkways).
local function nearStructure(p: Vector3): boolean
	local ax = math.abs(p.X)
	return (ax > 104 and p.Z > -135) -- the pen columns and their walkways (rev 142: to the south wall)
		or (ax < 158 and p.Z > SOUTH_EDGE + 4) -- the south row and its promenade (rev 112; lamps stand
		-- on the promenade's north edge)
		or (ax < 62 and p.Z < ZN + 30) -- the gate and its frost spires
end

-- Path furniture (owner 2026-12-04: "the benches and lamps in the lobby are placed illogically";
-- they were scattered cluster companions): lamps frame the Heat Tower plaza and the crater court,
-- line the main walk (pairs between the courts, staggered to the south) and the cross walks to the
-- pens; benches sit in pairs facing the tower and the crater, and alone beside a lamp by a junction
-- and on the walks. Spots are the plan; Walkways slides one a little along its edge when it is taken
-- and skips it when nothing fits.
local function buildFurniture(root: Instance): Walkways.Layout
	local L = Walkways.layout(root, root:FindFirstChild("Dressing") :: Instance, Scenery.STYLE.hub.props, nearStructure)
	local off = Walkways.OFF
	local t = HubLayout.TOWER_CENTER
	local main = Walkways.find(L, "MainWalk")
	local zAxis = Vector3.zAxis
	-- the plaza (a rect round the tower, Hub.PLAZA_HALF): beyond its two north corners (towards the gate)
	-- and beside the middle of its west and east sides
	local ph = Hub.PLAZA_HALF
	local d = off / math.sqrt(2)
	local nw = Walkways.lamp(L, t + Vector3.new(-(ph.X + d), 0, -(ph.Z + d)))
	Walkways.lamp(L, t + Vector3.new(ph.X + d, 0, -(ph.Z + d)))
	Walkways.lamp(L, t + Vector3.new(-(ph.X + off), 0, 0))
	Walkways.lamp(L, t + Vector3.new(ph.X + off, 0, 0))
	-- a pair on the west edge facing the tower, by the north-west lamp
	if nw then
		Walkways.bench(L, t + Vector3.new(-(ph.X + off), 0, -23.5), zAxis)
		Walkways.bench(L, t + Vector3.new(-(ph.X + off), 0, -17), zAxis)
	end
	-- the crater court (a stepped octagon, Hub.COURT_ROWS): lamps either side of the way in from the gate
	-- (beside its north-west and north-east steps) and one on its east flat, a pair of benches beside them
	-- facing the crater
	local core = HubLayout.CORE_CENTER
	local rows = Hub.COURT_ROWS
	for _, sx in { -1, 1 } do
		Walkways.lamp(L, core + Vector3.new(sx * (rows[1][2] + rows[2][2]) / 2, 0, -(rows[1][1] + off)), Vector3.xAxis)
	end
	local east = rows[1][2] + off
	Walkways.lamp(L, core + Vector3.new(east, 0, 9), zAxis)
	for _, z in { -3.2, 3.2 } do
		Walkways.bench(L, core + Vector3.new(east, 0, z))
	end
	-- the main walk: a pair between the gate apron and the court, a pair between the court and the
	-- plaza, then staggered lamps down to the south promenade (rev 112: it ends there); a bench by the
	-- junction south of the plaza
	local function onMain(z: number): number
		return z - main.c.Z
	end
	for side = -1, 1, 2 do
		Walkways.lamp(L, (Walkways.beside(main, onMain(-112), side)), zAxis)
		Walkways.lamp(L, (Walkways.beside(main, onMain(-30), side)), zAxis)
	end
	local south = Walkways.lampLine(L, main, onMain(68), onMain(92), 22, 1, true)
	Walkways.benchBy(L, south[1], zAxis)
	-- the south promenade (rev 112): lamps on its north edge at uneven gaps, none by the column walks
	-- (their lamps would stand on the pens' side), a bench by one of them
	local prom = Walkways.find(L, "SouthWalk")
	local xAxis = Vector3.xAxis
	for i, x in { -91, -38, 44, 89 } do
		local p = Walkways.beside(prom, (x - prom.c.X) * prom.ax.X, -1)
		local lamp = Walkways.lamp(L, p, xAxis)
		if i == 3 then
			Walkways.benchBy(L, lamp, xAxis)
		end
	end
	-- the cross walks to the pens: two lamps each on alternating edges (no two walks alike), a bench
	-- by one lamp on the west
	local cross = {
		{ name = "Cross1_1", xs = { 52, 82 }, side = -1 },
		{ name = "Cross1_2", xs = { 50, 84 }, side = 1 },
		{ name = "Cross-1_1", xs = { -42, -78 }, side = 1 },
		{ name = "Cross-1_2", xs = { -48, -82 }, side = -1 },
	}
	for _, c in cross do
		local w = Walkways.find(L, c.name)
		local sd = c.side
		for i, x in c.xs do
			local p, along = Walkways.beside(w, (x - w.c.X) * w.ax.X, sd)
			local lamp = Walkways.lamp(L, p, along)
			if c.name == "Cross-1_1" and i == 1 then
				Walkways.benchBy(L, lamp, along)
			end
			sd = -sd
		end
	end
	Walkways.clear(L)
	return L
end

local function buildBackdrop(root: Instance)
	local f = Kit.folder(root, "Backdrop")
	local rng = Random.new(Hub.SEED + 11)
	local wx = HX + 16
	-- beyond the walls the world is frozen (§7: the lobby is the only warm place)
	Scenery.backdropAlong(f, "snowhills", HUB_B, {
		{
			from = Vector3.new(-wx, 0, NORTH_LINE),
			dir = Vector3.new(0, 0, 1),
			out = Vector3.new(-1, 0, 0),
			len = ZS - NORTH_LINE,
		},
		{
			from = Vector3.new(wx, 0, NORTH_LINE),
			dir = Vector3.new(0, 0, 1),
			out = Vector3.new(1, 0, 0),
			len = ZS - NORTH_LINE,
		},
		{
			from = Vector3.new(-wx - 60, 0, ZS + 16),
			dir = Vector3.new(1, 0, 0),
			out = Vector3.new(0, 0, 1),
			len = 2 * wx + 120,
		},
	}, rng)
end

function Hub.build(parent: Instance): Model
	local root = Kit.model(parent, "Hub")
	Props.resetLamps()
	buildGround(root)
	buildWarmth(root:FindFirstChild("Ground") :: Instance)
	buildSnowShade(root:FindFirstChild("Ground") :: Instance)
	buildBounds(root)
	buildGate(root)
	buildTower(root)
	buildSpotlight(root)
	local bases = Kit.folder(root, "Bases")
	for i = 1, HubLayout.BASE_COUNT do
		buildBase(bases, i)
	end
	buildCoreCrater(root)
	-- where characters appear until the FTUE spawns them at their pen (ICE-05): an invisible pad on
	-- the plaza, facing the gate (the template SpawnLocation and its decal are removed by World.ensure)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(0, 0.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = root
	buildDressing(root)
	-- closed boundary (owner playtest 2026-12-04): invisible walls in front of every wall face, open
	-- only in the gate to zone 1, and no decor tall enough to jump from onto a wall top near a wall
	local area = Bounds.hub()
	Bounds.build(root, area)
	local top = Bounds.LOBBY_WALL
	Bounds.keepDecorOff(
		root:FindFirstChild("Dressing") :: Instance,
		area,
		{ north = top, south = top, west = top, east = top },
		{ lintRoot = root :: Instance, centre = Vector3.zero }
	)
	-- no prop on or against a walk; then lamps and benches beside the walks (Walkways)
	-- (a prop pushed off a walk never ends near a wall: Bounds.keepDecorOff ran already)
	local tidyMoved, tidyRemoved = Walkways.tidy(root, function(p: Vector3): boolean
		return nearStructure(p) or math.abs(p.X) > HX - 14 or p.Z > ZS - 14 or p.Z < ZN + 14
	end, Vector3.zero)
	tidyRemoved += thinDressing(root, area.inner)
	local furniture = buildFurniture(root)
	-- Walls and walkway clearance can line up the final snowbanks and pines.
	-- Check their measured centres after every move. Thin one per detected row,
	-- preserving the much denser clusters and purposeful path furniture.
	local dressing = root:FindFirstChild("Dressing") :: Instance
	while true do
		local rows = SpatialAudit.rowMembers(dressing)
		if not rows.drift and not rows.snowPine then
			break
		end
		for family, member in rows do
			if family == "drift" or family == "snowPine" then
				member:Destroy()
				tidyRemoved += 1
			end
		end
	end
	root:SetAttribute("TidyMoved", tidyMoved)
	root:SetAttribute("TidyRemoved", tidyRemoved + furniture.cleared)
	-- SEC-02: the hub's secret props (world/Secrets), after the passes that move or remove decor
	Secrets.buildHub(root, parent)
	buildBackdrop(root)
	return root
end

return Hub
