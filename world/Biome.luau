--!strict
-- Builds one zone of the connected world (GAME_SPEC §7 rev 3). The chain runs towards -Z: a zone is
-- entered on its +Z edge (the lobby or the previous zone's exit wall, built by them) and left
-- through the frost barrier in its own exit wall on the -Z edge. Inside: a winding path from entry
-- to exit around the landmark in the middle, open clearings for the ice blocks by depth band (Small
-- near the entry ... Core by the exit), themed clusters, ice clusters and frozen ponds, frost on
-- every prop and wall, side walls with icicles and a backdrop beyond the long sides. Each group has
-- its own Random stream (RLT lesson 43). The ice blocks themselves have no fixed places (spec rev
-- 17): the zone's `IceField` folder (tag "IceField") carries its path and landmark as attributes and
-- Systems/Ice picks a random valid spot for every block (Logic/IceSpawnLogic).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local LakeIce = require(script.Parent.LakeIce)
local Scenery = require(script.Parent.Scenery)
local Landmarks = require(script.Parent.Landmarks)
local Bounds = require(script.Parent.Bounds)
local Walkways = require(script.Parent.Walkways)
local Vents = require(script.Parent.Vents) -- ZON-06: the Forge's warm vents
local Secrets = require(script.Parent.Secrets) -- SEC-02: the secret props and their anchors
local Hallow = require(script.Parent.Hallow) -- spec rev 137: the Sanctuary's divine bloom
local Ejecta = require(script.Parent.Ejecta) -- owner 2026-12-09: the Radiant Scar crater's ejecta
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local IceSpawnLogic = require(ReplicatedStorage.Shared.Logic.IceSpawnLogic)
local SlickLogic = require(ReplicatedStorage.Shared.Logic.SlickLogic)
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic)
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout) -- SCAR-05: the far wall's gate
local Format = require(ReplicatedStorage.Shared.Format)
local PlacementLint = require(script.Parent.PlacementLint) -- the ground footprints of props
local SpatialAudit = require(script.Parent.SpatialAudit)

local Biome = {}

Biome.CLUSTERS = 30
Biome.ICE_CLUSTERS = 7
-- Polar is the iciest zone: dense blue ice instead of more conifers (visual review 2026-12-03 #5).
Biome.ICE_CLUSTERS_BY_ZONE = { polar = 14 } :: { [string]: number }
-- Share of tall props frozen into an ice shell (the Great Freeze, visual review #2).
Biome.ENCASE_SHARE = 0.4
-- The scatter's pond slots. Owner 2026-12-09: "Remove the small ponds, except the hub, from the game
-- entirely as decorations. If you make them, they must be fairly large." A slot keeps its centre and
-- takes the pond's draws from the freeze stream without keeping it (Scenery.skip), so every other prop
-- keeps its place; the freed spot (and a Scar pocket's, Hallow `noPonds`) takes the zone's own decor
-- from a stream of its own (SPOT_STREAM), placed after the rest of the dressing.
Biome.PONDS = 2
Biome.SPOT_STREAM = 7211
Biome.GATE_WIDTH = 36
Biome.GATE_HEIGHT = 25
-- the frost barrier's invisible Seal across the gate opening (tests/TopSpeedGate.spec: a running jump at
-- the top Speed, 64 studs/s since rev 100, neither clears it nor passes through it in one step)
Biome.SEAL_HEIGHT = Biome.GATE_HEIGHT + 8
Biome.SEAL_THICK = 4
Biome.LANDMARK_T = 0.52 -- landmark depth (0 = entry, 1 = exit)
Biome.PATH_WIDTH = 10
-- spec rev 135: half the width of the clear walk from a landmark's door (`Approach`) to the zone path
Biome.APPROACH_HALF = 6
-- walk layers (Props.WALK_TOP, LAYER_STEP apart): straights at +0 / +1 step, bends +2, gate floors +3
Biome.PATH_TOP = Props.WALK_TOP
-- Spec rev 153 (owner 2026-12-08: no balls, circles or ovals in world models; no visible joints between
-- assets): the zones built square. Their round parts come out as blocks (Kit.square), their ground
-- patches as stepped clumps of cells (Biome.patchCells), their ponds as set-in stepped sheets and their
-- path's straights meet in mitred joints (two flat wedges fill the outer corner) instead of overlapping
-- under a round slab. The Radiant Scar first (and the Grotto's patches); since the map-wide pass
-- (2026-12-09, BUILD_VERSION 33) every zone.
Biome.SQUARE = {} :: { [string]: boolean }
for _, z in Biomes.list do
	Biome.SQUARE[z.id] = true
end
-- Scar ground polish (owner 2026-12-09: the ground patches "are laid on top, like a sheet of metal on the
-- ground ... need darker and lighter variations"): in a square zone a patch is an irregular clump of grid
-- cells (grown from its middle, ragged steps, no holes), split into two or three tones that butt at one
-- height, merged into as few rectangles as the cells allow. It lies flush: its top PATCH_TOP over the snow
-- (CoplanarLint.EPS 0.025 clear of the ground), a patch over another PATCH_STEP higher, and it casts no
-- shadow, so no edge or shadow line shows.
Biome.PATCH_TOP = 0.03
Biome.PATCH_STEP = 0.03
-- tones of a patch's cells: 1 lighter, 2 its own, 3 darker (world/Hallow paints the Scar's by stage)
Biome.PATCH_TONES = 3

export type PatchRect = Props.PatchRect

-- The cells of one square patch (Props.patchCells: it moved there in the map-wide pass so the hub's
-- snow shades share it).
Biome.patchCells = Props.patchCells

-- Open ground kept free of decor: clearings placed as the rev 16 spawn points were (same stream,
-- same rules, the rev 20-27 class bands t0-t1 and gaps), plus one by the exit for the Core. Blocks
-- spawn anywhere valid over the whole zone depth (rev 29, IceSpawnLogic.find), not on these points;
-- the bands stay here so the decor layout does not move.
Biome.CLEARINGS = {
	{ id = "small", count = 13, t0 = 0.06, t1 = 0.4 },
	{ id = "medium", count = 8, t0 = 0.28, t1 = 0.58 },
	{ id = "large", count = 5, t0 = 0.44, t1 = 0.74 },
	{ id = "titan", count = 3, t0 = 0.7, t1 = 0.88 },
}

local M = Enum.Material
local hex = Color3.fromHex

-- The wall icicles' look: the zone's ice accent in the ice texture. Scar ground polish (owner 2026-12-09):
-- the Scar's gold accent (#ECC261 after the palette) rendered green under the ice texture (LogicLint
-- material rule: the texture reads only on pale or cool colours), so a zone whose accent the texture does
-- not read on gets gold-tinted ice instead: smooth, a little see-through and glossy. The Forge's orange
-- accent did the same (LogicLint material warnings; world pass 2026-12-09); its salmon-orange smooth ice
-- (#FFA163) then read as matte flesh-pink plastic under the cold grade (Studio review V44, 2026-12-09: a
-- pale orange with that much blue in it turns pink once the grade desaturates it and the blue ambient
-- lights it). The Forge's icicles are now ice lit warm (`FORGE_ICE`): pale blue-white ice in the ice
-- texture, with a short amber root where each leaves the warm rock, glossy and a little see-through; the
-- root's amber has almost no blue, so the grade cannot turn it pink. (The frost barrier's Forge crest chunks
-- used the root's look until the crests were taken out, P18/P19.) The wall icicles' root itself read as a thin tan outline (Studio review F05b,
-- 2026-12-09): a see-through collar 0.04 wider than its see-through icicle loses the sort, the icicle draws
-- over it and only the rim shows. It is now an opaque band (`collar`), deeper amber, wider and taller, so
-- the icicle inside is hidden and the band reads as warm rock-melt at the root.
-- Studio review R3 (build 42): that band read as a matte tan cap, like a cork (a pale orange with some
-- reflectance mirrors the blue sky and greys out), and the clumps hung in almost even rows. Round 4 (build
-- 44) put a deep amber core (#D9610C) under a glossy, half see-through warm glaze (#FFAA3C, reflectance
-- 0.22) 0.06 wider each side; the Forge's clumps became `organic`: each icicle's length, width and the gap
-- after it come from the zone's own icicle stream (the walls stream's draws stay the same), mostly short with
-- a long one now and then, tight pairs and wider gaps. Its Studio review (build 48, east icicles): the caps
-- still read as matte peach blocks (the pale glaze over the core, lit by the blue sky, blends to peach), not
-- amber melt. Round 5 (build 51): no band at all. Two narrow drips of deep, saturated amber (#E07A10, never
-- peach) run down the pale ice's face towards the zone from its top, each its own width (0.3-0.42 of the
-- icicle's, the other 0.18-0.28) and length (a long one 0.45-0.8 of the body, a short one 0.18-0.4), on
-- opposite sides, the long one's side drawn per icicle, so the melt reads as uneven runs, not a cap. They
-- stand 0.07 proud of the ice, 0.03 into it. They are opaque SmoothPlastic with reflectance 0.04: a
-- see-through drip loses the transparency sort to the see-through ice behind it (F05b: the ice draws over
-- it), and more reflectance mirrors the sky and greys the amber out. The drips draw from a stream of their own (seed + 11), so the
-- icicles' lengths, widths and gaps stay as they were.
-- Studio review of build 54 (C6): the two flat strips read as matte orange tape down one edge. Round 6
-- (BUILD_VERSION 55): one drip per icicle, set in from the edge (0.08-0.22 of the face off its middle), that
-- narrows downwards in steps (3 when it runs 1.4 studs or more, else 2: 0.6 and then 0.28 of the top one's
-- width, each a little nearer the face, the second shifted a hair sideways), in saturated amber that
-- warms towards its thin tip (`steps`, top first). The top step, where the melt leaves the rock, is wrapped
-- in a glossy, see-through warm glaze (`glaze`, 0.04 wider each side, 0.03 prouder, 0.02 into the ice): over
-- the opaque core it reads as wet melt; if it loses the transparency sort to the ice the core still shows,
-- because the ice behind an opaque part is depth-tested away. The glaze is SmoothPlastic (the Forge folds
-- Glass into Glacier, whose texture turns amber green-brown). Tried and rejected before: a band or collar
-- round the root (cork, cap), a pale glaze over the whole top (peach), two flat strips (tape).
Biome.WARM_ICICLES = { sanctum = hex("#FFD978") } :: { [string]: Color3 }
Biome.FORGE_ICE = {
	ice = hex("#DCEEFA"),
	steps = { hex("#D45A06"), hex("#E8720C"), hex("#F58A16") },
	dripProps = {
		material = M.SmoothPlastic,
		reflectance = 0.04,
		collide = false,
		query = false,
	} :: Kit.Props,
	glaze = hex("#FFB03A"),
	glazeProps = {
		material = M.SmoothPlastic,
		transparency = 0.4,
		reflectance = 0.12,
		collide = false,
		query = false,
	} :: Kit.Props,
}
-- `drips`: amber melt running down each icicle's face from its top (the Forge), or nil; `organic`: lengths,
-- widths and gaps from the icicle stream.
export type IcicleLook = {
	color: Color3,
	props: Kit.Props,
	drips: { steps: { Color3 }, props: Kit.Props, glaze: Color3, glazeProps: Kit.Props }?,
	organic: boolean?,
}
function Biome.icicleLook(b: Biomes.Biome): IcicleLook
	if b.id == "forge" then
		return {
			color = Biome.FORGE_ICE.ice,
			props = { material = M.Glacier, transparency = 0.1, collide = false, query = false },
			drips = {
				steps = Biome.FORGE_ICE.steps,
				props = Biome.FORGE_ICE.dripProps,
				glaze = Biome.FORGE_ICE.glaze,
				glazeProps = Biome.FORGE_ICE.glazeProps,
			},
			organic = true,
		}
	end
	local warm = Biome.WARM_ICICLES[b.id]
	if warm then
		return {
			color = warm,
			props = {
				material = M.SmoothPlastic,
				transparency = 0.18,
				reflectance = 0.25,
				collide = false,
				query = false,
			},
		}
	end
	return {
		color = b.ice.accent,
		props = { material = M.Glacier, transparency = 0.12, collide = false, query = false },
	}
end
Biome.GATE_FLOOR_TOP = Props.WALK_TOP + 3 * Props.LAYER_STEP

-- Leave a walkable margin beyond the polished ice before scattering decor.
Biome.SLICK_PAD = 6

-- The landmark's side of a zone's axis (+1: +x) where the layout fixes it instead of the zone's roll.
-- Studio QA 2026-12-09 (V38): the roll comes from the zone's seeded Random, and the engine's Random is not
-- the offline (Lune) stream, so a rolled side can come out differently in Studio and offline. The Radiant
-- Scar's crater (its star beam and floating debris) must stand on the side away from the Heartwood's tree
-- (HeartwoodLayout.CRATER_SIDE). The other zones keep their roll (seeded, the same in every server).
Biome.LANDMARK_SIDE = { [HeartwoodLayout.ZONE] = HeartwoodLayout.CRATER_SIDE } :: { [string]: number }

local function streams(seed: number)
	return {
		spawns = Random.new(seed + 1),
		dressing = Random.new(seed + 2),
		walls = Random.new(seed + 3),
		ground = Random.new(seed + 4),
		landmark = Random.new(seed + 5),
		edge = Random.new(seed + 6),
		backdrop = Random.new(seed + 7),
		freeze = Random.new(seed + 8),
		-- seed + 9 is the Sanctuary's bloom stream (Biome.build)
		icicles = Random.new(seed + 10), -- organic wall icicles (icicleLook.organic)
		drips = Random.new(seed + 11), -- the Forge icicles' amber drips (icicleLook.drips)
	}
end

local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (ap - ab * t).Magnitude
end

-- Lowest wall body top of a zone's walls: `run` makes them wallHeight - 4 + (-1..2) + rise (0..0.75).
function Biome.wallTopMin(biomeId: string): number
	return Scenery.STYLE[biomeId].wallHeight - 5
end

-- Frost colour of a zone: a cool white that keeps a trace of the zone's ground.
function Biome.frostColor(b: Biomes.Biome): Color3
	return hex("#EAF2FB"):Lerp(b.palette.ground, 0.1)
end

-- The Great Freeze: every zone's ground lies under tinted snow. Its own
-- ground shows only in thawed patches. The table lives in Config/Biomes (shared since 2026-12-05 so
-- client ground effects are tested against it).
Biome.FROZEN_GROUND = Biomes.FROZEN_GROUND

local sign = Kit.sign

-- The frost barrier sealing the exit towards `nextZone`: a wall of the next zone's ice up to the bridge,
-- framed by a gate in the next zone's palette (rev 8: no frozen creatures). The invisible
-- `Seal` collides for everyone; the Zones system makes it passable (and melts the ice) locally for a
-- player who unlocked the zone, and checks positions on the server (R13, R21).
local function frostBarrier(root: Instance, b: Biomes.Biome, nextZone: Biomes.Biome, exitCf: CFrame, rng: Random)
	local m = Kit.model(root, "FrostBarrier")
	m:SetAttribute("Architectural", "barrier")
	m:SetAttribute("Zone", nextZone.id)
	CollectionService:AddTag(m, "FrostBarrier")
	local W, H = Biome.GATE_WIDTH, Biome.GATE_HEIGHT
	local seal = Kit.part(
		m,
		"Seal",
		Vector3.new(W, Biome.SEAL_HEIGHT, Biome.SEAL_THICK),
		exitCf * CFrame.new(0, Biome.SEAL_HEIGHT / 2, 0),
		nextZone.ice.color,
		{ transparency = 1, collide = true, query = false, touch = false }
	)
	seal:SetAttribute("Zone", nextZone.id)
	CollectionService:AddTag(seal, "FrostBarrierSeal")
	local ice = Kit.folder(m, "Ice")
	-- the sheet, opaque and up to the bridge's underside
	-- (Studio review 2026-12-09, V31/V32: at 0.12 transparency its back face showed through as a second,
	-- smaller rectangle and lines in the next zone as seams; its top 0.45 under the bridge left a slot
	-- that showed the crest's chunks behind it)
	local sheetTop = H + 0.25
	Kit.part(
		ice,
		"Sheet",
		Vector3.new(W - 0.4, sheetTop - 0.2, 7),
		exitCf * CFrame.new(0, (sheetTop + 0.2) / 2, 0),
		nextZone.ice.color:Lerp(hex("#FFFFFF"), 0.3),
		{ material = M.Ice, collide = false, query = false }
	)
	-- No crest. The chunks along the sheet's top edge stood under the bridge once the sheet reached its
	-- underside (V31/V32), so they read as stray beige, pink and grey blocks stuck under the lintel (Studio
	-- review 2 2026-12-09, P18/P19); there is no wall top left for a crest to sit on. Their draws are still
	-- taken (eight per chunk, as many chunks as before), so the drifts below keep their layout.
	local x = -W / 2 + 1
	while x < W / 2 - 2 do
		local w = 4 + rng:NextNumber() * 7
		for _ = 1, 6 do
			rng:NextNumber()
		end
		x += w * (0.75 + rng:NextNumber() * 0.35)
	end
	-- snow drifts at the foot, uneven; each a different height (drifts that met at one height flickered)
	for d = 1, 3 do
		local dx = (d - 2) * 11 + (rng:NextNumber() - 0.5) * 6
		Kit.part(
			m,
			`Drift{d}`,
			Vector3.new(7 + rng:NextNumber() * 6, 1.2 + (d - 1) * 0.15, 4 + rng:NextNumber() * 3),
			exitCf
				* CFrame.new(dx, 0.5, -7 - rng:NextNumber() * 2)
				* CFrame.Angles(0, (rng:NextNumber() - 0.5) * 0.6, 0),
			Biome.frostColor(b),
			{ material = M.Snow, collide = false }
		)
	end
	return m
end

-- Spec rev 153: opens a zone's ground under a landmark's pit (Landmarks.groundCut: world x/z rectangles,
-- in z order). The base becomes a low layer under everything (down to Landmarks.SANCTUM.BASE_CUT) and
-- the upper layer round the rectangles; every piece keeps the name Base (CoplanarLint skips the buried
-- ground). The backdrop ground (Outer) runs under the zone a stud below the surface and would show in the
-- pit, so only its two sides beyond the base stay.
-- Studio G4 D1 (2026-12-10): the low layer carries `UnderCut` (CatchLogic.UNDER_CUT). In the pit it is the
-- floor of the molten pool only; the crater's own bank and slopes lie over it and are not Ground, so a
-- runner reading it as floor walked 2.4-6.5 studs under them and its owner on the rim could not catch it.
-- Systems/Catch reads no runner floor there (a hole it goes round, as at a ledge's edge).
local function cutBase(ground: Instance, base: BasePart, outer: BasePart?, cuts: { Landmarks.Cut })
	local cf, size = base.CFrame, base.Size
	local bx0, bx1 = cf.X - size.X / 2, cf.X + size.X / 2
	local bz0, bz1 = cf.Z - size.Z / 2, cf.Z + size.Z / 2
	local y0, y1, mid = cf.Y - size.Y / 2, cf.Y + size.Y / 2, Landmarks.SANCTUM.BASE_CUT
	local function piece(x0: number, x1: number, z0: number, z1: number, lo: number, hi: number): BasePart?
		if x1 - x0 > 0.01 and z1 - z0 > 0.01 then
			local p = base:Clone()
			p.Size = Vector3.new(x1 - x0, hi - lo, z1 - z0)
			p.CFrame = CFrame.new((x0 + x1) / 2, (lo + hi) / 2, (z0 + z1) / 2)
			p.Parent = ground
			return p
		end
		return nil
	end
	local low = piece(bx0, bx1, bz0, bz1, y0, mid)
	if low then
		low:SetAttribute(CatchLogic.UNDER_CUT, true)
	end
	-- the cuts come in bands along z; a band's rectangles share its z range and run along x (rev 153: a
	-- stepped crater can open twice across one band)
	local z = bz0
	local k = 1
	while k <= #cuts do
		local c = cuts[k]
		assert(c.z0 >= z - 1e-6 and c.z1 < bz1, "a ground cut leaves the zone's base")
		piece(bx0, bx1, z, c.z0, mid, y1)
		local x = bx0
		while k <= #cuts and cuts[k].z0 == c.z0 do
			local e = cuts[k]
			assert(
				e.z1 == c.z1 and e.x0 >= x - 1e-6 and e.x0 > bx0 and e.x1 < bx1,
				"a ground cut leaves the zone's base"
			)
			piece(x, e.x0, c.z0, c.z1, mid, y1)
			x = e.x1
			k += 1
		end
		piece(x, bx1, c.z0, c.z1, mid, y1)
		z = c.z1
	end
	piece(bx0, bx1, z, bz1, mid, y1)
	base:Destroy()
	if outer then
		local ocf, osz = outer.CFrame, outer.Size
		for _, span in { { ocf.X - osz.X / 2, bx0 }, { bx1, ocf.X + osz.X / 2 } } do
			local p = outer:Clone()
			p.Size = Vector3.new(span[2] - span[1], osz.Y, osz.Z)
			p.CFrame = CFrame.new((span[1] + span[2]) / 2, ocf.Y, ocf.Z)
			p.Parent = ground
		end
		outer:Destroy()
	end
end

-- Ground radii miss rotated logs, ice shells and crowns, especially after the wall and
-- walk passes. Keep authored models intact. Only independently sampled scenery moves.
type Envelope = { part: BasePart, lo: Vector3, hi: Vector3, door: boolean }
type Sample = { model: PVInstance, parts: { Envelope }, lo: Vector3, hi: Vector3 }

local function sceneryClips(a: Sample, b: Sample, shift: Vector3): boolean
	for _, source in a.parts do
		local lo, hi = source.lo + shift, source.hi + shift
		local p = source.part
		for _, target in b.parts do
			if
				not target.door
				and (
					lo.X >= target.hi.X
					or hi.X <= target.lo.X
					or lo.Z >= target.hi.Z
					or hi.Z <= target.lo.Z
					or lo.Y >= target.hi.Y
					or hi.Y <= target.lo.Y
				)
			then
				continue
			end
			local q = target.part
			if SpatialAudit.penetration(p.CFrame + shift, p.Size, q.CFrame, q.Size) > 0.6 then
				return true
			end
			-- An igloo's tunnel can be blocked without either cheek being touched.
			-- Reserve the opening from the door out to the lip of the passage.
			if target.door then
				local opening = q.CFrame * CFrame.new(0, 0, -1.75)
				local size = Vector3.new(q.Size.X, q.Size.Y, 3.5)
				if SpatialAudit.penetration(p.CFrame + shift, p.Size, opening, size) > 0.01 then
					return true
				end
			end
		end
	end
	return false
end

local function separateScenery(
	dressing: Instance,
	walls: Instance,
	landmark: Model,
	allowed: (Vector3, Vector3, Vector3, Vector3) -> boolean
): (number, number)
	local samples: { Sample } = {}
	local heroes: { Sample } = {}
	local details: { Sample } = {}
	local function snapshot(m: Model): Sample?
		local parts: { Envelope } = {}
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.95 then
				local a, b = Bounds.aabb(p)
				lo, hi = lo:Min(a), hi:Max(b)
				local door = p.Name == "Door" and m:GetAttribute("FrontClear") ~= nil
				table.insert(parts, { part = p, lo = a, hi = b, door = door })
			end
		end
		return if #parts > 0 then { model = m :: PVInstance, parts = parts, lo = lo, hi = hi } else nil
	end
	-- Bounds.keepDecorOff handles climb risk. Shorter crowns can still cut into a
	-- ledge, and a landmark's projecting steps can extend past its nominal radius.
	for _, wall in walls:GetChildren() do
		if
			wall:IsA("BasePart")
			and wall.Transparency < 0.95
			and (wall.Name:find("Ledge") or wall.Name:match("^[NESW]+$"))
		then
			local lo, hi = Bounds.aabb(wall)
			local box = { part = wall, lo = lo, hi = hi, door = false }
			table.insert(samples, { model = wall :: PVInstance, parts = { box }, lo = lo, hi = hi })
		end
	end
	local wallCount = #samples
	local structure = snapshot(landmark)
	if structure then
		table.insert(samples, structure)
	end

	local function gather(folder: Instance)
		for _, m in folder:GetChildren() do
			if m:IsA("Folder") then
				gather(m)
			elseif m:IsA("Model") then
				local sample = snapshot(m)
				if not sample then
					continue
				end
				local group = folder.Name
				local scatter = group == "Edge"
					or group:match("Cluster%d+$")
					or group:match("^Grove%d+$")
					or group:match("^Pocket%d+$")
					or group:match("Spot%d+$")
				local bucket = samples
				if scatter and not m:GetAttribute("FrontClear") and not m:GetAttribute("Architectural") then
					bucket = if m.Name == "Hero" or m.Name:match("^Tree%d+$") then heroes else details
				end
				table.insert(bucket, sample)
			end
		end
	end
	gather(dressing)
	local first = #samples + 1
	for _, group in { heroes, details } do
		for _, item in group do
			table.insert(samples, item)
		end
	end
	-- Earlier samples win ties. A new spot has to clear even the later samples,
	-- so correcting one pair cannot displace an unrelated neighbour.
	local function conflict(item: Sample, shift: Vector3, last: number): Sample?
		local lo, hi = item.lo + shift, item.hi + shift
		-- Loose snow and stones can merge into the rock at the wall foot.
		local kind = item.model:GetAttribute("PropKind")
		local blend = kind == "Rock" or kind == "Drift"
		for i = if blend then wallCount + 1 else 1, last do
			local other = samples[i]
			if
				lo.X < other.hi.X
				and hi.X > other.lo.X
				and lo.Z < other.hi.Z
				and hi.Z > other.lo.Z
				and other ~= item
				and other.model.Parent
				and sceneryClips(item, other, shift)
			then
				return other
			end
		end
		return nil
	end
	local moved, dropped = 0, 0
	for i = first, #samples do
		local item = samples[i]
		local other = conflict(item, Vector3.zero, i - 1)
		if not other then
			continue
		end
		local pivot = item.model:GetPivot()
		local away = pivot.Position - other.model:GetPivot().Position
		local againstWall = other.model.Parent == walls
		if againstWall then
			-- Start perpendicular to the face even at the end of a long ledge.
			away = if other.hi.Z - other.lo.Z > other.hi.X - other.lo.X
				then Vector3.new(away.X, 0, 0)
				else Vector3.new(0, 0, away.Z)
		end
		local angle = math.atan2(away.Z, away.X)
		local found = false
		local distances: { number } = if againstWall then { 3, 5, 7, 9, 11 } else { 1.5, 3, 5, 7 }
		for _, distance in distances do
			for _, turn in { 0, 0.78, -0.93, 1.64, -1.8, 2.85 } do
				local a = angle + turn
				local shift = Vector3.new(math.cos(a), 0, math.sin(a)) * distance
				local lo, hi = item.lo + shift, item.hi + shift
				if allowed(pivot.Position, shift, lo, hi) and not conflict(item, shift, #samples) then
					item.model:PivotTo(pivot + shift)
					item.lo, item.hi = lo, hi
					for _, box in item.parts do
						box.lo, box.hi = box.lo + shift, box.hi + shift
					end
					moved += 1
					found = true
					break
				end
			end
			if found then
				break
			end
		end
		if not found then
			item.model:Destroy()
			dropped += 1
		end
	end
	return moved, dropped
end

function Biome.build(parent: Instance, biomeId: string): Model
	local b = Biomes.get(biomeId)
	local square = Biome.SQUARE[b.id] == true
	Kit.square = square -- back to the default (on) at the end of the build
	local style = Scenery.STYLE[b.id]
	local rngs = streams(b.seed)
	local nextZone = Biomes.nextOf(b)
	Scenery.resetRegistry()
	Props.resetLamps()
	local frost = Biome.frostColor(b)
	-- ice and frost colours for the freeze props of this zone
	local st = style.props :: any
	st.ice = b.ice.color
	st.frost = frost
	local root = Kit.model(parent, `Biome_{b.id}`)
	root:SetAttribute("Biome", b.id)
	root:SetAttribute("ZoneIndex", b.index)
	CollectionService:AddTag(root, "BiomeRoot")
	local o = b.origin
	local hx, hz = b.size.X / 2, b.size.Y / 2
	local half = Biomes.BORDER / 2
	local pal = b.palette
	local function depthZ(t: number): number
		return o.Z + hz - t * 2 * hz
	end

	-- ground: tiles exactly with the neighbours along the chain -------------------------------------
	local ground = Kit.folder(root, "Ground")
	local frozen = Biome.FROZEN_GROUND[b.id]
	local basePart = Kit.part(
		ground,
		"Base",
		Vector3.new(b.size.X + 36, 8, b.size.Y + Biomes.BORDER),
		CFrame.new(o + Vector3.new(0, -4, 0)),
		frozen.color,
		{ material = frozen.material }
	)
	local outerPart: BasePart? = nil
	if style.backdrop ~= "sea" then
		outerPart = Kit.part(
			ground,
			"Outer",
			Vector3.new(b.size.X + 1400, 2, b.size.Y + Biomes.BORDER),
			CFrame.new(o + Vector3.new(0, -1.3, 0)),
			Props.shade(frozen.color, 0.93),
			{ material = frozen.material, collide = false, query = false }
		)
	end
	local patches = Kit.folder(ground, "Patches")
	-- Every patch disc of the zone, with its height level. Overlapping discs used to be 0.002-0.004
	-- studs apart and flickered as the player walked (owner review 2026-12-03); now each disc takes
	-- the lowest level no disc it overlaps holds (Props.levels), LAYER_STEP apart, and a second-tone
	-- patch always lies above the thaw patch it sits in. Tops stay below the path (Biome.PATH_TOP).
	local placedDiscs: { { x: number, z: number, r: number, level: number } } = {}
	local MAX_LEVEL = 7
	local function discLevel(x: number, z: number, r: number, above: boolean): number?
		local used: { [number]: boolean } = {}
		local floor = 0
		for _, other in placedDiscs do
			if math.sqrt((x - other.x) ^ 2 + (z - other.z) ^ 2) < r + other.r then
				used[other.level] = true
				if above then
					floor = math.max(floor, other.level + 1)
				end
			end
		end
		local level = floor
		while used[level] do
			level += 1
		end
		return if level <= MAX_LEVEL then level else nil
	end
	-- an organic patch: 3-5 overlapping flat discs of different sizes (rounded, never a polygon); `stream`
	-- (spec rev 137, the Sanctuary's bloom ground) draws from another stream than the zone's ground
	local function blob(
		name: string,
		q: Vector3,
		base: number,
		color: Color3,
		mat: Enum.Material,
		above: boolean,
		stream: Random?
	)
		local rng = stream or rngs.ground
		local n = rng:NextInteger(3, 5)
		if square then
			-- Scar ground polish (2026-12-09): an irregular clump of cells in two or three tones, flush with
			-- the ground (Biome.patchCells). It takes the same draws from the stream as the rev 153 rows did
			-- (the zone's later draws, its path and landmark, do not move) and grows from a seed made of them.
			local mix = n
			for k = 1, n do
				local ox, oz, ow = rng:NextNumber(), rng:NextNumber(), rng:NextNumber()
				mix = (mix * 31 + math.floor(ox * 9973) + math.floor(oz * 7919) * 3 + math.floor(ow * 6007) * k)
					% 2147483629
			end
			-- no one-cell tone strips (V20), except in the Scar (another branch's area)
			local rects, r = Biome.patchCells(base, mix + 1, nil, b.id ~= "scar")
			local yaw = ((mix % 1000) / 1000) * math.pi / 2
			local level = discLevel(q.X, q.Z, r, above)
			if not level then
				return
			end
			table.insert(placedDiscs, { x = q.X, z = q.Z, r = r, level = level })
			local top = Biome.PATCH_TOP + level * Biome.PATCH_STEP
			local frame = CFrame.new(q.X, top - 0.1, q.Z) * CFrame.Angles(0, yaw, 0)
			for k, rc in rects do
				local part = Kit.part(
					patches,
					`{name}_{k}`,
					Vector3.new(rc.x1 - rc.x0, 0.2, rc.z1 - rc.z0),
					frame * CFrame.new((rc.x0 + rc.x1) / 2, 0, (rc.z0 + rc.z1) / 2),
					if rc.tone == 1
						then color:Lerp(Color3.new(1, 1, 1), 0.3)
						elseif rc.tone == 3 then Props.shade(color, 0.88)
						else color,
					{ material = mat, castShadow = false }
				)
				-- the patch's centre and reach (world/Hallow colours a patch as one) and the cell's tone
				part:SetAttribute("BlobAt", q)
				part:SetAttribute("BlobR", r)
				part:SetAttribute("Tone", rc.tone)
			end
			return
		end
		for k = 1, n do
			local off = Vector3.new((rng:NextNumber() - 0.5) * base * 0.9, 0, (rng:NextNumber() - 0.5) * base * 0.9)
			local d = base * (0.45 + rng:NextNumber() * 0.5)
			local c = q + off
			local level = discLevel(c.X, c.Z, d / 2, above)
			if level then
				table.insert(placedDiscs, { x = c.X, z = c.Z, r = d / 2, level = level })
				-- 0.2 thick: tops from 0.06 (level 0) to 0.06 + MAX_LEVEL * LAYER_STEP
				Kit.part(
					patches,
					`{name}_{k}`,
					Vector3.new(0.2, d, d),
					CFrame.new(c + Vector3.new(0, -0.04 + level * Props.LAYER_STEP, 0))
						* CFrame.Angles(0, 0, math.rad(90)),
					color,
					{ material = mat, shape = Enum.PartType.Cylinder }
				)
			end
		end
	end
	local function randomInside(margin: number): Vector3
		return o
			+ Vector3.new(
				(rngs.ground:NextNumber() * 2 - 1) * (hx - margin),
				0,
				(rngs.ground:NextNumber() * 2 - 1) * (hz - margin)
			)
	end
	-- thawed patches: the zone's own ground shows through the snow, a second tone inside some
	for i = 1, 13 do
		local q = randomInside(26)
		local base = 16 + rngs.ground:NextNumber() * 22
		blob(`Thaw{i}`, q, base, pal.ground, style.groundMat, false)
		if i % 2 == 0 then
			blob(`Patch{i}`, q, base * 0.45, pal.ground2, style.ground2Mat, true)
		end
	end

	-- landmark in the middle, pushed to one side; the path passes it on the other ---------------------
	-- A side fixed by layout (Biome.LANDMARK_SIDE) wins over the roll; the roll is drawn either way, so
	-- the zone's later ground draws stay where they were. `LandmarkSide` records the built side (QA).
	local sideRoll = rngs.ground:NextNumber()
	local sx = Biome.LANDMARK_SIDE[b.id] or (if sideRoll < 0.5 then -1 else 1)
	root:SetAttribute("LandmarkSide", sx)
	local lmPos = Vector3.new(o.X + sx * 18, 0, depthZ(Biome.LANDMARK_T))
	-- spec rev 137: the Sanctuary's divine bloom spreads from its landmark; every prop placed from here
	-- on takes its stage from the field (Scenery.place, world/Hallow). Its own stream: seed + 9.
	local bloom: Hallow.Field? = nil
	local bloomRng = Random.new(b.seed + 9)
	if Hallow.ZONES[b.id] then
		local field = Hallow.newField(lmPos, b.seed)
		field.noPonds = true -- owner 2026-12-09: no small ponds (the pockets' spots are dressed below)
		-- owner 2026-12-09 ("more yellow in this zone, like a cluster that stretches toward the centre, into the
		-- crater"): the bloom reaches farther, by distance more than by chance, in fingers running out from the
		-- crater; the gold ground (world/Ejecta's spread) and the decor's stages follow this one field (its
		-- props transformed where the ground is gold, turning where it breaks up, frosted past it)
		field.reach = Hallow.SCAR_REACH
		field.wobble = Hallow.SCAR_WOBBLE
		field.rays = Hallow.SCAR_RAYS
		field.turnAt = Hallow.SCAR_TURN_AT
		field.hallowAt = Hallow.SCAR_HALLOW_AT
		bloom = field
		Scenery.setHallow(field)
	end
	-- world pass 2026-12-09: spots kept clear at a designed place (Secrets.reserve: the Forge's clearing where
	-- the lava crag stood until owner 2026-12-09 removed it, and owner 2026-12-10 every secret's footprint
	-- with its cover): the landmark's scattered pieces, the ice slabs, clearings, clumps, edge props and vents
	-- keep off them, so the engine's Random lays nothing on a secret's spot (Studio as offline)
	local reserved = Secrets.reserve(b, lmPos, sx)
	local function inReserve(p: Vector3, d: number): boolean
		for _, k in reserved do
			if Vector3.new(p.X - k.c.X, 0, p.Z - k.c.Z).Magnitude < k.r + d then
				return true
			end
		end
		return false
	end
	Landmarks.keepOff = reserved
	local lmRadius = Landmarks.build(root, b, lmPos, rngs.landmark)
	Landmarks.keepOff = nil
	-- spec rev 153: the Radiant Scar's crater is a real pit: the ground opens under it
	local cuts = Landmarks.groundCut(b.id)
	if #cuts > 0 then
		cutBase(ground, basePart, outerPart, cuts)
	end
	assert(hx - (18 + lmRadius) >= 18, `landmark of {b.id} too close to the side wall`)
	-- partly encased in ice: slabs pushing up around its foot
	local landmark = root:FindFirstChild("Landmark") :: Model
	-- Footprints (XZ) of the landmark's architecture; a slab never cuts a fence, pier or rim.
	local keep: { { c: Vector3, h: Vector3 } } = {}
	-- spec rev 137 review round 3: in the Sanctuary a slab also keeps off the landmark's props (one cut
	-- through a light lily); other zones unchanged
	for _, child in landmark:GetChildren() do
		local architecture = child:GetAttribute("Architectural") ~= nil
		local bloomProp = bloom ~= nil and child:GetAttribute("PropKind") ~= nil
		if child:IsA("Model") and (architecture or bloomProp) then
			local bcf, bsize = child:GetBoundingBox()
			-- a piece may keep the slabs `EncaseMargin` studs farther off (Studio review 2026-12-09, V07: a
			-- slab filled the Pine gate's approach and buried its lamps)
			local margin = child:GetAttribute("EncaseMargin")
			local grow = if type(margin) == "number" then margin else 0
			table.insert(keep, { c = bcf.Position, h = bsize / 2 + Vector3.new(grow, 0, grow) })
		end
	end
	local function clear(q: Vector3, rad: number): boolean
		-- (a turned, tilted slab reaches its half diagonal and a little more: rad is its larger half side)
		if inReserve(q, rad * math.sqrt(2) + 1) then
			return false
		end
		for _, k in keep do
			if math.abs(q.X - k.c.X) < k.h.X + rad and math.abs(q.Z - k.c.Z) < k.h.Z + rad then
				return false
			end
		end
		return true
	end
	local encase = Kit.model(landmark, "Encased")
	-- tilted ice slabs break out of the frozen ground on purpose: their lower ends are below the
	-- surface, which SpatialAudit would report as sunk (CORE-06-AC2 audits decor only)
	encase:SetAttribute("Architectural", "ice encasement")
	encase:SetAttribute("AuditIgnore", "slabs break through the ground on purpose")
	-- a landmark may keep the slabs farther out (`EncaseFrom`, studs from its centre) and in the third of
	-- the ring facing away from `EncaseAway` (spec rev 135: the observatory is a building to walk into)
	local encaseFrom = landmark:GetAttribute("EncaseFrom")
	local encaseAway = landmark:GetAttribute("EncaseAway")
	local slabs = 0
	for _ = 1, 14 do
		if slabs >= 5 then
			break
		end
		local a = rngs.freeze:NextNumber() * math.pi * 2
		local r = lmRadius * (0.45 + rngs.freeze:NextNumber() * 0.6)
		local size = Vector3.new(
			10 + rngs.freeze:NextNumber() * 12,
			5 + rngs.freeze:NextNumber() * 9,
			6 + rngs.freeze:NextNumber() * 6
		)
		local at = lmPos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if not clear(at, math.max(size.X, size.Z) / 2) then
			continue
		end
		if type(encaseFrom) == "number" and r < encaseFrom then
			continue
		end
		if typeof(encaseAway) == "Vector3" and Vector3.new(math.cos(a), 0, math.sin(a)):Dot(encaseAway) > -0.5 then
			continue
		end
		slabs += 1
		local k = slabs
		Kit.part(
			encase,
			`Slab{k}`,
			size,
			CFrame.new(lmPos + Vector3.new(math.cos(a) * r, size.Y / 2 - 1.5, math.sin(a) * r))
				* CFrame.Angles(
					0,
					-a + (rngs.freeze:NextNumber() - 0.5) * 0.8,
					math.rad((rngs.freeze:NextNumber() - 0.5) * 14)
				),
			b.ice.color:Lerp(hex("#FFFFFF"), 0.15),
			{ material = M.Glacier, transparency = 0.25 }
		)
	end

	-- winding path: entry -> past the landmark on the open side -> exit ------------------------------
	-- The path starts and ends just inside the border, under the gate floors (lobby gate, exit gates),
	-- which lie on top of it: it used to run 13 studs over the lobby's gate floor. Neighbouring
	-- straights overlap at a bend, so they sit at two heights, and a round slab a step higher covers
	-- the joint at any angle (a square turned 45 degrees left corners and flickered with the straights).
	local paths = Kit.folder(root, "Path")
	local sideX = -sx * math.min(18 + lmRadius + 16, hx - 18)
	local pA = Vector3.new(o.X, 0, o.Z + hz + 1)
	local pB = Vector3.new(o.X - sx * (22 + rngs.ground:NextNumber() * 16), 0, depthZ(0.24))
	local pC = Vector3.new(o.X + sideX, 0, lmPos.Z + 10)
	local pD = Vector3.new(o.X + sideX * 0.85, 0, lmPos.Z - lmRadius * 0.7)
	local pE = Vector3.new(o.X - sx * (12 + rngs.ground:NextNumber() * 14), 0, depthZ(0.86))
	-- the last zone's path runs into its far wall; the others end under the exit gate's floor
	local pF = Vector3.new(o.X, 0, o.Z - hz - (if nextZone then 1 else 2))
	local pathPts = { pA, pB, pC, pD, pE, pF }
	local pathSegs = {}
	if square then
		-- spec rev 153 (owner 2026-12-08: "no visible joints between assets"; a round slab over a bend
		-- bulged past the outer edge and left an arc seam): every straight stops where its inner edge
		-- meets the next one's (trimmed by (w / 2) tan(turn / 2) at each bend), all at one top, and two
		-- flat wedges fill the outer corner up to the mitre point. Nothing overlaps, nothing is round.
		local w = Biome.PATH_WIDTH
		local up = Vector3.yAxis
		local trims: { number } = {}
		for i = 2, #pathPts - 1 do
			local d1 = (pathPts[i] - pathPts[i - 1]).Unit
			local d2 = (pathPts[i + 1] - pathPts[i]).Unit
			local turn = math.acos(math.clamp(d1:Dot(d2), -1, 1))
			trims[i] = w / 2 * math.tan(turn / 2)
		end
		for i = 1, #pathPts - 1 do
			local a, c = pathPts[i], pathPts[i + 1]
			table.insert(pathSegs, { a, c })
			local dir = (c - a).Unit
			-- the ends under the gate floors reach 1.5 past their points, as before
			local a2 = a + dir * (if i > 1 then trims[i] else -1.5)
			local c2 = c - dir * (if i < #pathPts - 1 then trims[i + 1] else -1.5)
			assert((c2 - a2):Dot(dir) > 2, `path straight {i} of {b.id} is used up by its bends`)
			Kit.part(
				paths,
				`Path{i}`,
				Vector3.new(w, 0.3, (c2 - a2).Magnitude),
				CFrame.lookAt((a2 + c2) / 2, c2) + Vector3.new(0, Biome.PATH_TOP - 0.15, 0),
				style.path,
				{ material = style.pathMat }
			):SetAttribute("Walkway", "path")
		end
		for i = 2, #pathPts - 1 do
			local p = pathPts[i]
			local d1 = (p - pathPts[i - 1]).Unit
			local d2 = (pathPts[i + 1] - p).Unit
			if d1:Cross(d2).Magnitude > 1e-3 then
				local t = trims[i]
				-- the inside of the bend: towards d2 from d1's point of view
				local inSide = if d1:Cross(d2).Y > 0 then 1 else -1
				local n1 = up:Cross(d1) * inSide -- unit, across the first straight, towards the inside
				local n2 = up:Cross(d2) * inSide
				local o1 = p - d1 * t - n1 * (w / 2) -- the first straight's outer end corner
				local o2 = p + d2 * t - n2 * (w / 2) -- the second's outer start corner
				-- each right triangle (right angle at o1 / o2, legs w across and 2t along) is a wedge
				-- lying flat: local Y across towards the inside, Z against the run
				for k, spec in { { o = o1, y = n1, z = -d1 }, { o = o2, y = n2, z = d2 } } do
					local x = spec.y:Cross(spec.z)
					local centre = spec.o + spec.y * (w / 2) - spec.z * t
					local joint = Instance.new("WedgePart")
					joint.Name = `Joint{i}_{k}`
					joint.Anchored = true
					joint.Size = Vector3.new(0.3, w, 2 * t)
					joint.CFrame =
						CFrame.fromMatrix(centre + Vector3.new(0, Biome.PATH_TOP - 0.15, 0), x, spec.y, spec.z)
					joint.Color = style.path
					joint.Material = style.pathMat
					joint:SetAttribute("Walkway", "path")
					joint.Parent = paths
				end
			end
		end
	end
	for i = 1, if square then 0 else #pathPts - 1 do
		local a, c = pathPts[i], pathPts[i + 1]
		table.insert(pathSegs, { a, c })
		local top = Biome.PATH_TOP + (if i % 2 == 0 then Props.LAYER_STEP else 0)
		-- Walkway: decor keeps PlacementLint.WALK_CLEARANCE off it (Walkways.tidy, lint "path")
		Kit.part(
			paths,
			`Path{i}`,
			Vector3.new(Biome.PATH_WIDTH, 0.3, (c - a).Magnitude + 3),
			CFrame.lookAt((a + c) / 2, c) + Vector3.new(0, top - 0.15, 0),
			style.path,
			{ material = style.pathMat }
		):SetAttribute("Walkway", "path")
		if i > 1 then
			local d = Biome.PATH_WIDTH + 0.4
			Kit.part(
				paths,
				`Bend{i}`,
				Vector3.new(0.3, d, d),
				CFrame.new(a + Vector3.new(0, Biome.PATH_TOP + 2 * Props.LAYER_STEP - 0.15, 0))
					* CFrame.Angles(0, 0, math.rad(90)),
				style.path,
				{ material = style.pathMat, shape = Enum.PartType.Cylinder }
			):SetAttribute("Walkway", "path")
		end
	end
	-- spec rev 134: no landmark track crosses the path any more (Amber's railway to a wall tunnel moved
	-- into the Forge landmark), so the path alone keeps clearings and decor off it
	local function onPath(p: Vector3, d: number): boolean
		for _, seg in pathSegs do
			if segDist(p, seg[1], seg[2]) < d then
				return true
			end
		end
		return false
	end
	-- spec rev 140: a landmark piece outside the footprint (`KeepClear`: the Forge's mine in the side
	-- wall) keeps clearings, decor and wall ledges off its footprint as the path does
	local keepOut: { { c: Vector3, r: number } } = {}
	for _, child in landmark:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("KeepClear") then
			local kcf, ksize = child:GetBoundingBox()
			table.insert(keepOut, { c = Vector3.new(kcf.X, 0, kcf.Z), r = math.max(ksize.X, ksize.Z) / 2 })
		end
	end
	local function nearPath(p: Vector3, d: number): boolean
		if onPath(p, d) then
			return true
		end
		for _, k in keepOut do
			if Vector3.new(p.X - k.c.X, 0, p.Z - k.c.Z).Magnitude < k.r + d then
				return true
			end
		end
		return false
	end
	-- spec rev 135/140: a landmark with a way in (`Approach`: the direction to the zone path, from its
	-- centre or from `ApproachFrom`, the Forge's mine mouth) keeps a straight walk to the path clear
	local walkFrom, walkDir, walkLen, walkStart = lmPos, Vector3.zero, 0, 0
	do
		local door, from = landmark:GetAttribute("Approach"), landmark:GetAttribute("ApproachFrom")
		if typeof(door) == "Vector3" then
			walkDir = Vector3.new(door.X, 0, door.Z).Unit
			walkFrom = if typeof(from) == "Vector3" then Vector3.new(from.X, 0, from.Z) else lmPos
			local reach = if typeof(from) == "Vector3" then 0 else lmRadius
			walkStart = reach
			local limit = reach + (if typeof(from) == "Vector3" then 300 else 80)
			while reach < limit and not onPath(walkFrom + walkDir * reach, Biome.PATH_WIDTH / 2) do
				reach += 2
			end
			walkLen = reach
		end
	end
	-- a footprint of radius `r` at `p` touches the walk (Biome.APPROACH_HALF either side of it)
	local function inWalk(p: Vector3, r: number): boolean
		if walkLen <= 0 then
			return false
		end
		local rel = Vector3.new(p.X - walkFrom.X, 0, p.Z - walkFrom.Z)
		local along = rel:Dot(walkDir)
		return along > 0 and along < walkLen + r and (rel - walkDir * along).Magnitude < Biome.APPROACH_HALF + r
	end
	-- what Systems/Ice needs to place blocks at random (Logic/IceSpawnLogic); also the gate zones and
	-- the exit sightline the decor keeps clear
	local field: IceSpawnLogic.Field = {
		biome = b.id,
		origin = o,
		halfX = hx,
		halfZ = hz,
		path = pathPts,
		pathWidth = Biome.PATH_WIDTH,
		landmark = lmPos,
		landmarkRadius = lmRadius,
	}

	-- walls: side walls along the zone, the exit wall with its gate; snow on top, icicles inside -------
	-- One body per straight run (owner review 2026-12-03: "seams on the stones"): Roblox maps a part's
	-- texture per face, so 20-stud segments of random height and shade showed a hard vertical seam
	-- at every joint, and their 1-stud overlaps z-fought. The body is one part in one colour; the
	-- uneven top is a crest of separate blocks standing on it, narrower than the body (their faces
	-- never share its plane) and alternating between two depths, each a different height.
	local walls = Kit.folder(root, "Walls")
	-- `rise`: a fraction of a stud per run, so two runs that meet never share a top (integer heights
	-- alone could match, and the tops and snow lips flickered where the runs cross)
	-- `corners`: where a run's ends meet another wall or the exit gate's frame (how far it reaches
	-- along the run from that end, and its lowest top). A ledge near such a corner stays low enough
	-- that it is never a step onto it: at Pine's entry a 18-stud ledge stood against Coral's 19.5-stud
	-- exit wall (owner playtest 2026-12-04, Bounds).
	-- `crest`: how far this run's crests stop short of that end, because the other wall's crests and
	-- snow caps cover the corner (nil: this run's crests cover it). Corners (Codex audit 2026-12-04 row
	-- 10): two crests that crossed at a corner had tops and caps 0.005 studs apart at the Forge's NW
	-- corner, and side-wall crests stood level with the previous zone's exit wall lip. Now the end
	-- wall's crests cover the corner (they reach across the side wall's whole top) and a side wall's
	-- crests stop clear of their caps, so no two caps cross; the entry corners meet the wall built
	-- before this zone (the previous zone's exit wall or the lobby's border wall) the same way.
	-- `ice`: icicles keep this far from that end, clear of the other wall and its snow lip (nil: no
	-- limit; the gate frame's end keeps its icicles as they were).
	type Corner = { face: number, top: number, crest: number?, ice: number? }
	local CREST_WIDE, CREST_NARROW, CAP_OVER = 13, 10.6, 0.3 -- crest widths; a snow cap's overhang
	local CREST_REACH = CREST_WIDE / 2 + CAP_OVER + 0.05 -- an end wall's crest caps reach this far over a side wall
	local MIN_CREST = 2 -- a crest cut shorter than this at a corner is left out
	local PLANE_CLEAR = 0.06 -- flat faces over one another end at least this far apart (CoplanarLint.EPS 0.025)
	-- the wall built before this zone that its side walls end in (in the chain the entry is on +Z)
	local entryWall: Instance? = nil
	do
		local prev = Biomes.list[b.index - 1]
		local holder: Instance? = if prev
			then parent:FindFirstChild(`Biome_{prev.id}`)
			elseif parent.Parent then parent.Parent:FindFirstChild("Hub")
			else nil
		if holder then
			entryWall = holder:FindFirstChild(if prev then "Walls" else "Bounds")
		end
	end
	local zEntryLine = o.Z + hz + half
	-- How far the entry wall's crests and caps reach into this zone over the side wall at `x` (plus a
	-- hair): that side wall's crests stop this far short of its entry end. Nil without an entry wall.
	local function entryCrestReach(x: number): number?
		if not entryWall then
			return nil
		end
		local reach: number? = nil
		for _, d in entryWall:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 and string.find(d.Name, "Crest") then
				local lo, hi = Bounds.aabb(d)
				if lo.Z < zEntryLine and hi.Z > zEntryLine and lo.X < x + 9.2 and hi.X > x - 9.2 then
					reach = math.max(reach or 0, zEntryLine - lo.Z + 0.05)
				end
			end
		end
		return reach
	end
	type Box = { lo: Vector3, hi: Vector3 }
	-- The visible wall parts a new top could lie over: the entry wall's and the runs built so far.
	local function boxesOf(folder: Instance?, out: { Box })
		if folder then
			for _, d in folder:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 0.95 then
					local lo, hi = Bounds.aabb(d)
					table.insert(out, { lo = lo, hi = hi })
				end
			end
		end
	end
	-- True when a top face at one of `ups` or an underside at one of `downs` over lo..hi would lie
	-- within PLANE_CLEAR of a face of a box in `around` that points the same way and overlaps it.
	local function clash(around: { Box }, lo: Vector3, hi: Vector3, ups: { number }, downs: { number }): boolean
		for _, q in around do
			if q.lo.X < hi.X - 0.05 and q.hi.X > lo.X + 0.05 and q.lo.Z < hi.Z - 0.05 and q.hi.Z > lo.Z + 0.05 then
				for _, y in ups do
					if math.abs(q.hi.Y - y) < PLANE_CLEAR then
						return true
					end
				end
				for _, y in downs do
					if math.abs(q.lo.Y - y) < PLANE_CLEAR then
						return true
					end
				end
			end
		end
		return false
	end
	local function run(
		from: Vector3,
		to: Vector3,
		name: string,
		inward: Vector3,
		rise: number,
		startCorner: Corner?,
		endCorner: Corner?
	)
		local dir = to - from
		local len = dir.Magnitude
		local along = dir.Unit
		local yaw = math.atan2(dir.X, dir.Z)
		local h = style.wallHeight - 4 + rngs.walls:NextInteger(-1, 2) + rise
		local color = Props.shade(pal.wall, 0.96 + rngs.walls:NextNumber() * 0.08)
		local around: { Box } = {}
		boxesOf(entryWall, around)
		boxesOf(walls, around)
		-- the plan box of the stretch t0..t1 of this run, `halfW` either side of its centre line
		local function footprint(t0: number, t1: number, halfW: number): (Vector3, Vector3)
			local a, c = from + along * t0, from + along * t1
			local across = Vector3.new(math.abs(along.Z), 0, math.abs(along.X)) * halfW
			return a:Min(c) - across, a:Max(c) + across
		end
		-- lying over a wall built before it (a corner), the body top, snow lip and the lip's underside
		-- keep clear of that wall's faces: the run rises a little, never sinks (Biome.wallTopMin)
		do
			local lo, hi = footprint(0, len, 9.2)
			for step = 0, 12 do
				local y = h + step * 0.1
				if not clash(around, lo, hi, { y, y + 0.4 }, { y }) then
					h = y
					break
				end
			end
		end
		Kit.onGround(walls, name, Vector3.new(18, h, len), (from + to) / 2, yaw, color, { material = style.wallMat })
		Kit.onGround(
			walls,
			`{name}SnowLip`,
			Vector3.new(18.4, 0.4, len),
			(from + to) / 2 + Vector3.new(0, h, 0),
			yaw,
			frost,
			{ material = M.Snow }
		)
		-- crest: blocks of uneven length on the wall top, each with a snow cap; at a corner the other
		-- wall's crests may cover (`crest`), so this run's stop short there (the draws stay the same)
		local cut0 = if startCorner and startCorner.crest then startCorner.crest else 0
		local cut1 = len - (if endCorner and endCorner.crest then endCorner.crest else 0)
		local t, k, prev = 0, 0, 0
		while len - t > 1 do
			k += 1
			local l = 9 + rngs.walls:NextNumber() * 15
			if len - t - l < 7 then
				l = len - t
			end
			local ch = 2 + rngs.walls:NextNumber() * 9
			if math.abs(ch - prev) < 1.2 then
				ch += if ch < 7 then 1.5 else -1.5
			end
			prev = ch
			local w = if k % 2 == 0 then CREST_NARROW else CREST_WIDE
			local t0, t1 = math.max(t, cut0), math.min(t + l, cut1)
			if t1 - t0 >= MIN_CREST then
				-- over another wall's top (a corner) its top, cap top and cap underside keep clear of
				-- that wall's faces: the height moves by the smallest step that clears them
				local lo, hi = footprint(t0, t1, w / 2 + CAP_OVER)
				local base = h + 0.4
				for i = 0, 16 do
					local d = (if i % 2 == 1 then 1 else -1) * math.ceil(i / 2) * 0.15
					local top = base + ch + d
					if ch + d >= 1.5 and not clash(around, lo, hi, { top, top + 0.7 }, { top }) then
						ch += d
						break
					end
				end
				-- on the snow lip (from the wall top, its ends shared the lip's end faces)
				local cl = t1 - t0
				local c = from + along * ((t0 + t1) / 2) + Vector3.new(0, base, 0)
				Kit.onGround(
					walls,
					`{name}Crest{k}`,
					Vector3.new(w, ch, cl),
					c,
					yaw,
					color,
					{ material = style.wallMat }
				)
				Kit.onGround(
					walls,
					`{name}Crest{k}Snow`,
					Vector3.new(w + 2 * CAP_OVER, 0.7, cl - 0.3),
					c + Vector3.new(0, ch, 0),
					yaw,
					frost,
					{ material = M.Snow }
				)
			end
			t += l
		end
		-- rock ledges at the inner foot, uneven lengths and gaps
		t = 6 + rngs.walls:NextNumber() * 10
		k = 0
		while t < len - 8 do
			if rngs.walls:NextNumber() < 0.55 then
				k += 1
				local ll = math.min(6 + rngs.walls:NextNumber() * 10, len - 4 - t)
				local lh = h * (0.25 + rngs.walls:NextNumber() * 0.3)
				-- its snow top stays REACH_UP + 0.5 below a wall it stands within reach of
				local reach = Bounds.REACH_ACROSS + 1
				if startCorner and t < startCorner.face + reach then
					lh = math.min(lh, startCorner.top - Bounds.REACH_UP - 1)
				end
				if endCorner and t + ll > len - endCorner.face - reach then
					lh = math.min(lh, endCorner.top - Bounds.REACH_UP - 1)
				end
				local ledgePos = from + along * (t + ll / 2) + inward * 11
				-- (rev 140) no ledge against a landmark piece set into the wall (the Forge's mine); the
				-- draws stay the same
				local free = true
				for _, ko in keepOut do
					local rel = ledgePos - ko.c
					if math.abs(rel:Dot(inward)) < 20 and math.abs(rel:Dot(along)) < ll / 2 + ko.r + 6 then
						free = false
					end
				end
				if free then
					Kit.onGround(
						walls,
						`{name}Ledge{k}`,
						Vector3.new(5, lh, ll),
						ledgePos,
						yaw,
						Props.shade(pal.wall, 1.08),
						{ material = style.wallMat }
					)
					Kit.onGround(
						walls,
						`{name}Ledge{k}Snow`,
						Vector3.new(5.3, 0.5, ll + 0.3),
						ledgePos + Vector3.new(0, lh, 0),
						yaw,
						frost,
						{ material = M.Snow }
					)
				end
				t += ll + 8 + rngs.walls:NextNumber() * 20
			else
				t += 10 + rngs.walls:NextNumber() * 14
			end
		end
		-- icicles hanging from the inner top edge in small clumps, uneven count and spacing; each top
		-- sits inside the snow lip at its own height (equal tops of touching icicles flickered). None
		-- where the run lies inside another wall at a corner (`ice`: an icicle there was buried in it,
		-- its top level with that wall's snow lip: Sanctum's N icicles in the E wall flickered, Codex
		-- audit 2026-12-04 row 10); the draws stay the same. An `organic` look (the Forge, Studio review R3:
		-- clumps hung in almost even rows) takes each icicle's length, width and the gap after it from the
		-- zone's icicle stream instead (the walls stream still makes every draw it made before): lengths
		-- mostly short with a long one now and then, the longer ones wider, gaps mostly tight with a wide
		-- one now and then, each gap measured between the bodies (0.42 or more: the glazes stay apart).
		local iceLook = Biome.icicleLook(b)
		local organic = iceLook.organic == true
		local ice0 = if startCorner and startCorner.ice then startCorner.ice else -math.huge
		local ice1 = len - (if endCorner and endCorner.ice then endCorner.ice else -math.huge)
		t = 3 + rngs.walls:NextNumber() * 6
		k = 0
		while t < len - 4 do
			if rngs.walls:NextNumber() < 0.6 then
				local x = t
				local first = true
				local prevLen, prevGap = 0, 0
				for _ = 1, rngs.walls:NextInteger(2, 4) do
					k += 1
					local il = 2.5 + rngs.walls:NextNumber() * 4
					local iw = 0.9 + rngs.walls:NextNumber() * 0.6
					local top = h + 0.05 + rngs.walls:NextNumber() * 0.3
					if organic then
						local u = rngs.icicles:NextNumber()
						il = 1.7 + u * u * 5.6
						-- neighbours differ by a third or more (two alike side by side read as a pair in a row)
						if prevLen > 0 and math.abs(il - prevLen) < 0.34 * math.max(il, prevLen) then
							il = if prevLen < 4.2 then prevLen + 1.6 + u * 1.6 else prevLen * (0.45 + u * 0.15)
						end
						il = math.clamp(il, 1.7, 7.4)
						prevLen = il
						iw = math.min(0.62 + il * 0.11 + rngs.icicles:NextNumber() * 0.3, 1.6)
						if not first then
							x += iw / 2
						end
					end
					first = false
					local at = from + along * x + inward * 9.4
					if x - iw / 2 > ice0 and x + iw / 2 < ice1 then
						Kit.part(
							walls,
							`{name}Icicle{k}`,
							Vector3.new(iw, il, iw),
							CFrame.new(at + Vector3.new(0, top - il / 2, 0)) * CFrame.Angles(0, yaw, 0),
							iceLook.color,
							iceLook.props
						)
						-- the Forge's amber melt (round 6): one drip down the ice's face towards the zone, from 0.1
						-- under its top, narrowing downwards in steps, its top step under a glossy glaze (FORGE_ICE)
						local drips = iceLook.drips
						if drips then
							local u, v, q, side =
								rngs.drips:NextNumber(),
								rngs.drips:NextNumber(),
								rngs.drips:NextNumber(),
								if rngs.drips:NextNumber() < 0.5 then -1 else 1
							local dl = math.clamp(il * (0.5 + v * 0.3), 0.6, il - 0.25)
							local w1 = iw * (0.24 + u * 0.08)
							local fr: { number } = if dl >= 1.4 then { 0.42, 0.34, 0.24 } else { 0.6, 0.4 }
							local ws = { w1, w1 * 0.6, math.max(w1 * 0.28, 0.06) }
							-- each step's front and back off the ice face (none within CoplanarLint.EPS of another
							-- face it meets: the steps overlap 0.06, the glaze wraps the top step only)
							local front = { 0.1, 0.065, 0.035 }
							local back = { -0.03, -0.06, -0.03 }
							local off = side * iw * (0.08 + q * 0.14)
							local y = top - 0.1
							local face = at + inward * (iw / 2)
							local function slab(
								nm: string,
								f0: number,
								f1: number,
								y0: number,
								y1: number,
								w: number,
								c: Color3,
								props: Kit.Props
							)
								Kit.part(
									walls,
									nm,
									Vector3.new(f1 - f0, y0 - y1, w),
									CFrame.new(
										face + inward * ((f0 + f1) / 2) + along * off + Vector3.new(0, (y0 + y1) / 2, 0)
									) * CFrame.Angles(0, yaw, 0),
									c,
									props
								)
							end
							for s, f in fr do
								local y0 = y + (if s > 1 then 0.06 else 0)
								local nm = `{name}IcicleDrip{k}{string.char(64 + s)}`
								slab(nm, back[s], front[s], y0, y - dl * f, ws[s], drips.steps[s], drips.props)
								if s == 1 then
									-- the glaze: from 0.05 over the top step to 0.08 short of its foot
									local y1 = y - dl * f + 0.08
									slab(
										`{name}IcicleGlaze{k}`,
										-0.07,
										0.14,
										y + 0.05,
										y1,
										ws[1] + 0.08,
										drips.glaze,
										drips.glazeProps
									)
								end
								y -= dl * f
								-- the second step a hair towards the face's middle (side faces stay 0.03+ apart)
								off -= if s == 1 then side * (ws[1] - ws[2]) * 0.05 else 0
							end
						end
						local tip = Kit.part(
							walls,
							`{name}IcicleTip{k}`,
							Vector3.new(iw * 0.45, il * 0.6, iw * 0.45),
							CFrame.new(at + Vector3.new(0, top - il - il * 0.3, 0)) * CFrame.Angles(0, yaw, 0),
							iceLook.color,
							iceLook.props
						)
						CollectionService:AddTag(tip, Props.ICICLE_TAG)
					end
					local step = rngs.walls:NextNumber()
					if organic then
						local v = rngs.icicles:NextNumber()
						local gap = 0.42 + v * v * 2.6
						-- and the gaps on either side of an icicle differ by half or more (no even spacing)
						if prevGap > 0 and math.abs(gap - prevGap) < 0.5 * math.max(gap, prevGap) then
							gap = if prevGap < 1.3 then prevGap * 2 + 0.3 + v * 0.8 else math.max(0.42, prevGap * 0.4)
						end
						gap = math.min(gap, 3.3)
						prevGap = gap
						x += iw / 2 + gap
					else
						x += iw + 0.6 + step * 1.4
					end
					if x > len - 2 then
						break
					end
				end
				t = x + 6 + rngs.walls:NextNumber() * 16
			else
				t += 6 + rngs.walls:NextNumber() * 12
			end
		end
	end
	local WX = hx + 9
	local zEntry, zExit = o.Z + hz + half, o.Z - hz - half
	-- lowest wall tops: this zone's walls, and the entry wall (the lobby's or the previous zone's exit)
	local prevZone = Biomes.list[b.index - 1]
	local ownTop = Biome.wallTopMin(b.id)
	local entryTop = if prevZone then Biome.wallTopMin(prevZone.id) else Bounds.LOBBY_WALL
	-- the end walls' faces stand 9 studs from the side walls' ends; the side walls' faces 17 studs
	-- from the end walls' ends (they start inside the side walls). The end walls' crests cover the
	-- corners at the exit; at the entry the entry wall's crests do (`crest`, row 10). Icicles keep
	-- 0.6 past the other wall's face (its snow lip overhangs by 0.2, the lobby's by 0.5).
	local exitCorner = { face = 9, top = ownTop, crest = CREST_REACH, ice = 9.6 }
	local entryW = { face = 9, top = entryTop, crest = entryCrestReach(o.X - WX), ice = 9.6 }
	local entryE = { face = 9, top = entryTop, crest = entryCrestReach(o.X + WX), ice = 9.6 }
	local sideCorner = { face = 17, top = ownTop, ice = 17.6 }
	-- the exit gate's frame (posts, caps, lintel: GATE_WIDTH + 12 wide) reaches 6 studs along the
	-- exit wall from the opening; its lowest top is the post top (GATE_HEIGHT). In Studio's Pine
	-- layout an 18.5-stud ledge at the opening was a step onto a post and over the lintel onto the
	-- wall tops (World.spec climb test, 2026-12-04)
	local gateCorner = { face = 6, top = Biome.GATE_HEIGHT }
	run(
		Vector3.new(o.X - WX, 0, zExit),
		Vector3.new(o.X - WX, 0, zEntry),
		"W",
		Vector3.new(1, 0, 0),
		0,
		exitCorner,
		entryW
	)
	run(
		Vector3.new(o.X + WX, 0, zExit),
		Vector3.new(o.X + WX, 0, zEntry),
		"E",
		Vector3.new(-1, 0, 0),
		0.25,
		exitCorner,
		entryE
	)
	local gw = Biome.GATE_WIDTH / 2
	-- SCAR-05 (rev 147): the Scar's far wall opens into the Heartwood's gate passage (its frame and
	-- radiant ice are world/Heartwood's, in the Heartwood's Gate model)
	if nextZone or b.id == HeartwoodLayout.ZONE then
		-- the exit wall starts inside the side wall (from its outer face it shared that face's plane)
		run(
			Vector3.new(o.X - hx - 17, 0, zExit),
			Vector3.new(o.X - gw, 0, zExit),
			"NW",
			Vector3.new(0, 0, 1),
			0.5,
			sideCorner,
			gateCorner
		)
		run(
			Vector3.new(o.X + gw, 0, zExit),
			Vector3.new(o.X + hx + 17, 0, zExit),
			"NE",
			Vector3.new(0, 0, 1),
			0.75,
			gateCorner,
			sideCorner
		)
	else
		run(
			Vector3.new(o.X - hx - 17, 0, zExit),
			Vector3.new(o.X + hx + 17, 0, zExit),
			"N",
			Vector3.new(0, 0, 1),
			0.5,
			sideCorner,
			sideCorner
		)
	end

	-- exit gate: a frame in the next zone's palette around its frost barrier --------------------------
	if nextZone then
		local npal = nextZone.palette
		local gate = Kit.model(root, "ExitGate")
		gate:SetAttribute("Architectural", "gate")
		local exitCf = CFrame.lookAt(Vector3.new(o.X, 0, zExit), Vector3.new(o.X, 0, zExit + 1))
		local gcf = CFrame.lookAt(Vector3.new(o.X, 0, o.Z - hz - 2), Vector3.new(o.X, 0, o.Z - hz - 1))
		local over = style.wallHeight + 4 - Biome.GATE_HEIGHT
		-- the lintel and post caps in the zone's cap material, but stone where that is grass (Studio review
		-- 2026-12-09, V31: a grass lintel over the Pine and Birch gates)
		local capMat = if style.capMat == M.Grass then style.wallMat else style.capMat
		-- 0.3 proud of the wall faces on both sides: flush, its ends z-fought with the wall's faces.
		-- Its underside sits 0.25 above the lintel's and the post caps' (one height flickered when
		-- seen from below in the passage, owner review 2026-12-04)
		Kit.part(
			gate,
			"Bridge",
			Vector3.new(Biome.GATE_WIDTH + 2, over - 0.25, 18.6),
			exitCf * CFrame.new(0, Biome.GATE_HEIGHT + 0.25 + (over - 0.25) / 2, 0),
			Props.shade(pal.wall, 0.96),
			{ material = style.wallMat }
		)
		Kit.part(
			gate,
			"BridgeSnow",
			Vector3.new(Biome.GATE_WIDTH + 2.4, 0.7, 19),
			exitCf * CFrame.new(0, Biome.GATE_HEIGHT + over + 0.35, 0),
			frost,
			{ material = M.Snow }
		)
		-- the floor of the passage spans the whole border; both zones' paths end under it
		Kit.part(
			gate,
			"Floor",
			Vector3.new(Biome.GATE_WIDTH, 0.3, Biomes.BORDER),
			exitCf * CFrame.new(0, Biome.GATE_FLOOR_TOP - 0.15, 0),
			Props.shade(style.path, 0.92),
			{ material = style.pathMat }
		):SetAttribute("Walkway", "gate floor")
		for side = -1, 1, 2 do
			Kit.part(
				gate,
				`Plinth{side}`,
				Vector3.new(6.5, 2, 6.5),
				gcf * CFrame.new(side * (gw + 2.4), 1, 0),
				Props.shade(npal.wall, 1.15),
				{ material = style.wallMat }
			)
			Kit.part(
				gate,
				`Post{side}`,
				Vector3.new(4.6, Biome.GATE_HEIGHT - 2, 4.6),
				gcf * CFrame.new(side * (gw + 2.4), 2 + (Biome.GATE_HEIGHT - 2) / 2, 0),
				npal.wall,
				{ material = style.wallMat }
			)
			Kit.part(
				gate,
				`PostCap{side}`,
				Vector3.new(5.8, 1.4, 5.8),
				-- 0.2 below the lintel's underside (level with it, the overlap flickered from below)
				gcf * CFrame.new(side * (gw + 2.4), Biome.GATE_HEIGHT + 0.5, 0),
				npal.accent,
				{ material = capMat }
			)
			-- 7.5 studs in front of the wall face (rev 140, owner 2026-12-08 "the lanterns look sunk into the
			-- rock"): at 4 the lantern stood inside the wall's foot ledges, which reach 4.65 out of the face
			Props.lamp(gate, `Lamp{side}`, (gcf * CFrame.new(side * (gw + 8), 0, -6.5)).Position, 0, 0.9, style.props)
		end
		Kit.part(
			gate,
			"Lintel",
			Vector3.new(Biome.GATE_WIDTH + 12, 3.4, 5.4),
			gcf * CFrame.new(0, Biome.GATE_HEIGHT + 1.7, 0),
			npal.accent,
			{ material = capMat }
		)
		Kit.part(
			gate,
			"Keystone",
			Vector3.new(5, 5, 6),
			gcf * CFrame.new(0, Biome.GATE_HEIGHT + 3, 0) * CFrame.Angles(0, 0, math.rad(45)),
			nextZone.ice.color,
			{ material = M.Ice }
		)
		local board = sign(
			gate,
			"Sign",
			Vector3.new(22, 5, 0.6),
			gcf * CFrame.new(0, Biome.GATE_HEIGHT + 6.6, -3),
			string.upper(nextZone.name),
			`Unlock: {Format.coins(nextZone.unlock)} Coins`
		)
		board:SetAttribute("Zone", nextZone.id)
		frostBarrier(root, b, nextZone, exitCf, rngs.freeze)
	end

	-- the ice field and its clearings: class bands by depth, the Core's by the exit ----------------------
	-- Systems/Ice reads the field from these attributes and places every block at random (rev 20).
	local iceField = Kit.folder(root, "IceField")
	for name, value in IceSpawnLogic.toAttributes(field) do
		iceField:SetAttribute(name, value)
	end
	CollectionService:AddTag(iceField, "IceField")
	-- ZON-08 (R32): the slick sheets of a zone with the mechanic (Polar), laid out from this field and
	-- the biome seed (Logic/SlickLogic, the layout the server and every client use), stepped rows of flat
	-- ice that hold every lobe (SlickLogic.parts; 2026-12-09, no round parts) in the folder beside the IceField. Only once these parts exist do the server and clients treat
	-- the sheets as slick (no invisible ice); Systems/Ice keeps blocks off them.
	local sheets = SlickLogic.forZone(field)
	if #sheets > 0 then
		local slick = Kit.folder(root, SlickLogic.FOLDER)
		for i, sheet in sheets do
			local m = Kit.model(slick, `SlickIce{i}`)
			m:SetAttribute("PropKind", "SlickIce")
			local top = o.Y + SlickLogic.TOP
			for k, spec in SlickLogic.parts(sheet, top) do
				local row =
					Kit.part(m, `Sheet{k}`, spec.size, spec.cframe, LakeIce.COLOR, { material = LakeIce.MATERIAL })
				LakeIce.polish(row)
			end
			local highlights = Kit.model(m, "Frost")
			local rows = SlickLogic.rows(sheet)
			LakeIce.rim(highlights, CFrame.identity, rows, top)
			LakeIce.glints(
				highlights,
				CFrame.identity,
				rows,
				sheet.lobes,
				top,
				2 + math.floor(sheet.across / 25),
				Random.new(b.seed * 13 + 7300 + i)
			)
		end
		-- Remove all painted ground cells whose faces could overlap the polished ice.
		for _, d in patches:GetChildren() do
			if d:IsA("BasePart") and SlickLogic.overlaps(sheets, Bounds.aabb(d)) then
				d:Destroy()
			end
		end
	end
	local function onSheet(p: Vector3, pad: number): boolean
		return #sheets > 0 and SlickLogic.on(sheets, p.X, p.Z, pad)
	end
	local function gateZone(p: Vector3): boolean
		return IceSpawnLogic.inGate(field, p)
	end
	local pts: { { pos: Vector3, class: string, gap: number } } = {}
	local function clearOf(p: Vector3, gap: number): boolean
		for _, q in pts do
			if (q.pos - p).Magnitude < math.max(gap, q.gap) then
				return false
			end
		end
		return true
	end
	local function blockedClearing(p: Vector3): boolean
		return gateZone(p) or (p - lmPos).Magnitude < lmRadius + 8 or nearPath(p, 8) or inReserve(p, 12)
	end
	for _, want in Biome.CLEARINGS do
		local band = IceSpawnLogic.band(want.id)
		local zc = depthZ((want.t0 + want.t1) / 2)
		local halfZ = (want.t1 - want.t0) * hz
		local got = 0
		local tries = 0
		while got < want.count and tries < want.count * 400 do
			tries += 1
			local p = Vector3.new(
				o.X + (rngs.spawns:NextNumber() * 2 - 1) * (hx - IceSpawnLogic.SIDE_MARGIN),
				0,
				zc + (rngs.spawns:NextNumber() * 2 - 1) * halfZ
			)
			if not blockedClearing(p) and clearOf(p, band.gap) then
				table.insert(pts, { pos = p, class = want.id, gap = band.gap })
				got += 1
			end
		end
		assert(got == want.count, `{b.id}: only {got}/{want.count} {want.id} clearings fit`)
	end
	do
		-- the Core's clearing: beside the exit barrier, off the path
		local gap = IceSpawnLogic.band("core").gap
		local placed = false
		for k = 0, 40 do
			local p = Vector3.new(o.X + sx * (36 + k * 1.5), 0, depthZ(0.9 + (k % 4) * 0.008))
			if not blockedClearing(p) and clearOf(p, gap) then
				table.insert(pts, { pos = p, class = "core", gap = gap })
				placed = true
				break
			end
		end
		assert(placed, `{b.id}: no room for the Core clearing`)
	end
	local function nearClearing(p: Vector3, d: number): boolean
		for _, q in pts do
			if (q.pos - p).Magnitude < d + q.gap * 0.3 then
				return true
			end
		end
		return false
	end

	-- dressing: themed clusters, ice clusters and frozen ponds in the open, props at the wall feet -----
	local dressing = Kit.folder(root, "Dressing")
	local function approach(p: Vector3): boolean
		-- keep the sightline to the exit barrier clear (visual review #3)
		return IceSpawnLogic.inSightline(field, p)
	end
	local function blockedDecor(p: Vector3): boolean
		return gateZone(p)
			or onSheet(p, Biome.SLICK_PAD)
			or approach(p)
			or (p - lmPos).Magnitude < lmRadius + 10
			or nearPath(p, 11)
			or nearClearing(p, 11)
			or inReserve(p, 12)
	end
	local iceClusters = Biome.ICE_CLUSTERS_BY_ZONE[b.id] or Biome.ICE_CLUSTERS
	-- the entry grove: the zone's own hero props, large and frozen, either side of the path just past
	-- the entry, so the zone is named by its look from the first step (visual review #1)
	local grove = Kit.folder(dressing, "EntryGrove")
	local groveAt: { Vector3 } = {}
	for g, want in
		{
			{ side = -1, t = 0.07 + rngs.dressing:NextNumber() * 0.03, x0 = 32 },
			{ side = 1, t = 0.19 + rngs.dressing:NextNumber() * 0.05, x0 = 46 },
		}
	do
		for k = 0, 60 do
			local x = want.side * (want.x0 + (k % 6) * 6 + rngs.dressing:NextNumber() * 8)
			local p = Vector3.new(o.X + x, 0, depthZ(want.t + math.floor(k / 6) * 0.012))
			if not blockedDecor(p) and math.abs(x) < hx - 22 then
				Scenery.cluster(grove, `Grove{g}`, b, p, rngs.dressing, nil, 1.75 + rngs.dressing:NextNumber() * 0.35)
				table.insert(groveAt, p)
				break
			end
		end
	end
	local function nearGrove(p: Vector3): boolean
		for _, q in groveAt do
			if (q - p).Magnitude < 26 then
				return true
			end
		end
		return false
	end
	-- spec rev 137: pockets of the untouched woodland survive in the bloom (clear of the entry grove,
	-- which shows the bloom from the first step, and of the gates)
	if bloom then
		Hallow.pickPockets(bloom, bloomRng, {
			origin = o,
			hx = hx,
			hz = hz,
			radius = lmRadius,
			crater = if Ejecta.ZONES[b.id] then Hallow.craterFrame(lmPos, o).centre else nil,
			avoid = function(p: Vector3, r: number): boolean
				for _, q in groveAt do
					if (q - p).Magnitude < r + 12 then
						return true
					end
				end
				-- owner 2026-12-10 (Studio G1: the Scar's two entry corners had no gold): in the Scar a pocket
				-- (whose clip the spread keeps Ejecta.POCKET_GAP off) never reaches a corner's core, the
				-- square Ejecta.SPREAD.CORNER_KEEP studs on a side inside the walls' faces (as Ejecta.build
				-- gets them), so every corner keeps its far patches whatever the engine's Random draws
				if Ejecta.ZONES[b.id] then
					local K = Ejecta.SPREAD.CORNER_KEEP
					local dx = math.max(0, (hx - K) - math.abs(p.X - o.X))
					local dz = math.max(0, (hz + half - 9 - K) - math.abs(p.Z - o.Z))
					if math.sqrt(dx * dx + dz * dz) < r + Ejecta.POCKET_GAP + 3 then
						return true
					end
				end
				return gateZone(p)
			end,
			blocked = blockedDecor,
		})
		for k, q in bloom.pockets do
			root:SetAttribute(`HallowPocket{k}`, q.c)
			root:SetAttribute(`HallowPocketR{k}`, q.r)
		end
	end
	local centres = Kit.scatter(
		rngs.dressing,
		o,
		hx - 18,
		hz - 18,
		Biome.CLUSTERS + iceClusters + Biome.PONDS,
		16,
		function(p: Vector3): boolean
			return blockedDecor(p) or nearGrove(p)
		end
	)
	local spots: { Vector3 } = {} -- the freed pond slots (owner 2026-12-09), dressed after the pockets
	for i, c in centres do
		if i <= Biome.PONDS and not nearPath(c, 18) and not nearClearing(c, 15) then
			Scenery.skip(
				style.pond or "frozenPond",
				c,
				rngs.freeze:NextNumber() * math.pi,
				0.8 + rngs.freeze:NextNumber() * 0.4,
				b,
				rngs.freeze
			)
			table.insert(spots, c)
		elseif i <= Biome.PONDS + iceClusters then
			Scenery.iceCluster(dressing, `IceCluster{i}`, b, c, rngs.freeze)
		else
			Scenery.cluster(dressing, `Cluster{i}`, b, c, rngs.dressing)
		end
	end
	local edge = Kit.folder(dressing, "Edge")
	local sides = {
		{ a = Vector3.new(-hx, 0, -hz), d = Vector3.new(0, 0, 1), inward = Vector3.new(1, 0, 0), len = 2 * hz },
		{ a = Vector3.new(hx, 0, -hz), d = Vector3.new(0, 0, 1), inward = Vector3.new(-1, 0, 0), len = 2 * hz },
		{ a = Vector3.new(-hx, 0, -hz), d = Vector3.new(1, 0, 0), inward = Vector3.new(0, 0, 1), len = 2 * hx },
		{ a = Vector3.new(-hx, 0, hz), d = Vector3.new(1, 0, 0), inward = Vector3.new(0, 0, -1), len = 2 * hx },
	}
	local k = 0
	for _, side in sides do
		local t = 8 + rngs.edge:NextNumber() * 20
		local lastDrift = false
		while t < side.len - 8 do
			-- 7-22 studs off the wall: enough spread that props along one wall never line up
			local p = o + side.a + side.d * t + side.inward * (7 + rngs.edge:NextNumber() * 15)
			if
				not gateZone(p)
				and not nearClearing(p, 9)
				and not nearPath(p, 8)
				and not onSheet(p, Biome.SLICK_PAD)
				and not inReserve(p, 6)
			then
				k += 1
				local roll = rngs.edge:NextNumber()
				local pick = style.edge[rngs.edge:NextInteger(1, #style.edge)]
				-- never two drifts in a row along one wall
				local kind = if roll < 0.3 and not lastDrift then "drift" else pick
				lastDrift = kind == "drift"
				Scenery.place(
					kind,
					edge,
					`{kind}{k}`,
					p,
					rngs.edge:NextNumber() * math.pi * 2,
					0.8 + rngs.edge:NextNumber() * 0.7,
					b,
					rngs.edge
				)
			end
			t += 24 + rngs.edge:NextNumber() * 30
		end
	end
	-- spec rev 137: the pockets' own woodland, then the ground (bloom-coloured thaw patches, gold-pearl
	-- ground round the heart, moss in the pockets, the veins), kept off the gates (rev 151: the ember pit
	-- they also kept clear of is gone with the Ember mechanic)
	if bloom then
		Hallow.pocketWoods(
			dressing,
			bloom,
			bloomRng,
			function(kind: string, into: Instance, name: string, pos: Vector3, yaw: number, s: number): Model
				return Scenery.place(kind, into, name, pos, yaw, s, b, bloomRng)
			end,
			blockedDecor
		)
		Hallow.ground(bloom, bloomRng, {
			patches = patches,
			ground = ground,
			blob = blob,
			origin = o,
			hx = hx,
			hz = hz,
			radius = lmRadius,
			avoid = function(p: Vector3, _r: number): boolean
				return gateZone(p)
			end,
			nearPath = nearPath,
			pathHalf = Biome.PATH_WIDTH / 2,
		})
		root:SetAttribute("HallowHeart", lmPos)
	end
	-- the freed pond spots (owner 2026-12-09: no small ponds outside the hub) take the zone's own decor so
	-- the ground there is not left bare. Studio review of build 48 (Coral Spot1: a thin palm and two starfish
	-- on open snow read sparse): every spot, a scatter slot's or a Scar pocket's, gets a full clump of the
	-- zone's decor (Scenery.spotCluster: a hero, a smaller second hero-sized prop of another kind and two
	-- smalls of two kinds, no pool kind: the Forge's lava pool), a pocket's inside the room its woods kept
	-- clear. Their own stream, after every other prop of the dressing: nothing else moves.
	do
		local spotRng = Random.new(b.seed + Biome.SPOT_STREAM)
		local heroes: { string } = {}
		for _, h in style.heroes do
			if not string.find(h, "Pool$") and not string.find(h, "Pond$") then
				table.insert(heroes, h)
			end
		end
		local holder = Kit.folder(dressing, "PondSpots")
		for n, c in spots do
			Scenery.spotCluster(holder, `Spot{n}`, b, c, spotRng, heroes)
		end
		local pocketSpots: { Hallow.Pocket } = if bloom then bloom.spots else {}
		for n, q in pocketSpots do
			-- the clump's middle a little off the spot's, inside the room the pocket's woods kept clear
			local a = spotRng:NextNumber() * math.pi * 2
			local off = spotRng:NextNumber() * q.r * 0.2
			local at = q.c + Vector3.new(math.cos(a), 0, math.sin(a)) * off
			Scenery.spotCluster(holder, `PocketSpot{n}`, b, at, spotRng, heroes, q.r - off)
		end
	end
	-- spec rev 153: no ground patch or vein lies over the pit (they were laid on the ground before it opened)
	if #cuts > 0 then
		for _, d in ground:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "Base" and d.Name ~= "Outer" then
				local lo, hi = Bounds.aabb(d)
				for _, c in cuts do
					if lo.X < c.x1 and hi.X > c.x0 and lo.Z < c.z1 and hi.Z > c.z0 then
						d:Destroy()
						break
					end
				end
			end
		end
	end
	-- spec rev 135: a landmark with a door (`Approach`: the way it faces) keeps a walk from it to the zone
	-- path clear: any decor model whose footprint touches the corridor goes
	-- (rev 140: the walk may start at `ApproachFrom`, the Forge's mine mouth in the side wall; inWalk)
	if walkLen > 0 then
		for _, d in dressing:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil and d:IsDescendantOf(dressing) then
				local cf, size = d:GetBoundingBox()
				if inWalk(cf.Position, math.max(size.X, size.Z) / 2) then
					d:Destroy()
				end
			end
		end
	end
	-- owner 2026-12-09 (the Grotto's pond sits in its own snow bank): no other prop stands on a pond's
	-- bank or water; a cluster member whose ground footprint meets the pond's goes
	for _, pond in dressing:GetChildren() do
		local pondFoot = if pond:GetAttribute("PropKind") == "GrottoPond" then PlacementLint.footprint(pond) else nil
		if pondFoot then
			for _, d in dressing:GetDescendants() do
				if
					d:IsA("Model")
					and d ~= pond
					and d:GetAttribute("PropKind") ~= nil
					and d:IsDescendantOf(dressing)
					and not d:IsDescendantOf(pond)
				then
					local foot = PlacementLint.footprint(d)
					if foot and PlacementLint.overlaps(pondFoot, foot) then
						d:Destroy()
					end
				end
			end
		end
	end
	-- the mushroom ice keeps clear of the walls' ledges and the landmark as of the other decor
	local iceAvoid: { Instance } = { walls, landmark }
	Scenery.encase(grove, b, rngs.freeze, 1, iceAvoid)
	Scenery.encase(dressing, b, rngs.freeze, Biome.ENCASE_SHARE, iceAvoid)
	Scenery.frostCaps(dressing, frost, b.ice.color)
	Scenery.frostCaps(landmark, frost)
	-- ZON-06 (R30): the Forge's warm vents (own stream; after the frost, so a vent stays warm; before the
	-- boundary and path rules below, which keep them off the walls and walks like any prop)
	Vents.build(dressing, b.id, b.seed, {
		origin = o,
		hx = hx,
		hz = hz,
		blocked = function(p: Vector3): boolean
			return blockedDecor(p) or inWalk(p, 6) -- (rev 140) off the walk to the mine
		end,
	})

	-- closed boundary (owner playtest 2026-12-04): invisible walls in front of every wall face, open
	-- only in the gate passages, and no decor tall enough to jump from onto a wall top near a wall
	local area = Bounds.zone(b)
	assert(
		Biome.GATE_WIDTH / 2 == Bounds.GATE_HALF and Biome.GATE_HEIGHT >= Bounds.GATE_TOP,
		"gate opening and boundary hole disagree"
	)
	Bounds.build(root, area)
	-- the exit gate's frame is a step onto the wall tops too: decor near it stays out of jump reach
	local frames: { Bounds.Frame } = {}
	local exitGate = root:FindFirstChild("ExitGate")
	if exitGate then
		local parts: { BasePart } = {}
		for _, name in { "Post-1", "Post1", "PostCap-1", "PostCap1", "Lintel", "Keystone", "Sign" } do
			local p = exitGate:FindFirstChild(name)
			if p and p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
		table.insert(frames, Bounds.frame(parts, Vector3.new(0, 0, 1)))
	end
	Bounds.keepDecorOff(dressing, area, {
		north = ownTop,
		south = entryTop,
		west = ownTop,
		east = ownTop,
	}, {
		blocked = function(p: Vector3): boolean
			return gateZone(p)
				or nearPath(p, 8)
				or nearClearing(p, 9)
				or onSheet(p, Biome.SLICK_PAD)
				or inReserve(p, 4)
				or inWalk(p, 4)
		end,
		lintRoot = root :: Instance,
		centre = o,
		frames = frames,
	})
	-- no prop on or against the path (owner 2026-12-04: a drift on the Birch path); the props were
	-- placed by their centres' distance from the path's centre line, so wide ones reached onto it
	local function keepClear(p: Vector3): boolean
		return gateZone(p) or nearClearing(p, 9) or onSheet(p, Biome.SLICK_PAD) or inReserve(p, 4) or inWalk(p, 4)
	end
	-- a prop pushed off the path never ends near a side wall (Bounds.keepDecorOff ran already): it
	-- goes instead
	local tidyMoved, tidyRemoved = Walkways.tidy(root, function(p: Vector3): boolean
		return keepClear(p) or math.abs(p.X - o.X) > hx - 14
	end, o)
	-- lamps line the path where the zone has them (path furniture, never cluster companions)
	if style.pathLamps then
		local L = Walkways.layout(root, dressing, style.props, keepClear)
		for i = 1, #pathPts - 1 do
			local w = Walkways.find(L, `Path{i}`)
			local reach = math.max(w.hx, w.hz) - 8
			Walkways.lampLine(L, w, -reach, reach, style.pathLamps, if i % 2 == 0 then 1 else -1, true)
		end
		tidyRemoved += Walkways.clear(L)
	end
	root:SetAttribute("TidyMoved", tidyMoved)
	root:SetAttribute("TidyRemoved", tidyRemoved)
	-- Owner 2026-12-10 (Studio LogicLint: a cluster's hero stood in the Polar observatory's approach
	-- corridor): the landmark's walk to the path is a keep-out for decor as LogicLint's rule `blocked` reads
	-- it, after the last pass that moves decor (Bounds, the path's tidy-up and the lamps keep off it too). A
	-- decor model goes when the box of its parts at its foot (the lowest 3 studs) meets the corridor's
	-- rectangle (from the landmark's edge to the path, Biome.APPROACH_HALF either side, a stud of margin); the
	-- circle test above under-reaches a turned square prop's corners.
	if walkLen > walkStart then
		local len = walkLen - walkStart + 2
		local mid = walkFrom + walkDir * (walkStart + len / 2)
		local perp = Vector3.new(-walkDir.Z, 0, walkDir.X)
		local W = Biome.APPROACH_HALF + 1
		local function meets(lo: Vector3, hi: Vector3): boolean
			local d = Vector3.new((lo.X + hi.X) / 2 - mid.X, 0, (lo.Z + hi.Z) / 2 - mid.Z)
			local ex, ez = (hi.X - lo.X) / 2, (hi.Z - lo.Z) / 2
			for _, ax in { Vector3.xAxis, Vector3.zAxis, walkDir, perp } do
				local rr = ex * math.abs(ax.X) + ez * math.abs(ax.Z)
				local rc = (len / 2) * math.abs(walkDir:Dot(ax)) + W * math.abs(perp:Dot(ax))
				if math.abs(d:Dot(ax)) > rr + rc then
					return false
				end
			end
			return true
		end
		-- a decor model: one with a PropKind and none above it in the dressing
		local function outer(m: Instance): boolean
			local node = m.Parent
			while node and node ~= dressing do
				if node:GetAttribute("PropKind") ~= nil then
					return false
				end
				node = node.Parent
			end
			return node == dressing
		end
		local gone = 0
		for _, d in dressing:GetDescendants() do
			if
				d:IsA("Model")
				and d:GetAttribute("PropKind") ~= nil
				and d:GetAttribute("Architectural") == nil
				and outer(d)
			then
				local boxes: { { Vector3 } } = {}
				local floor = math.huge
				for _, q in d:GetDescendants() do
					if q:IsA("BasePart") and q.Transparency < 0.95 then
						local qlo, qhi = Bounds.aabb(q)
						table.insert(boxes, { qlo, qhi })
						floor = math.min(floor, qlo.Y)
					end
				end
				local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
				for _, bx in boxes do
					if bx[1].Y <= floor + 3 then
						lo, hi = lo:Min(bx[1]), hi:Max(bx[2])
					end
				end
				if #boxes > 0 and meets(lo, hi) then
					d:Destroy()
					gone += 1
				end
			end
		end
		root:SetAttribute("CorridorRemoved", gone)
	end

	-- After path furniture and all clearance passes, keep every projecting canopy and prop off the ice.
	if #sheets > 0 then
		for _, d in dressing:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil and d:IsDescendantOf(dressing) then
				for _, part in d:GetDescendants() do
					if part:IsA("BasePart") and SlickLogic.overlaps(sheets, Bounds.aabb(part)) then
						d:Destroy()
						break
					end
				end
			end
		end
	end

	local inner = area.inner
	local moved, removed = separateScenery(dressing, walls, landmark, function(from, shift, lo, hi)
		local p = Vector3.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2)
		local radius = Vector2.new(hi.X - lo.X, hi.Z - lo.Z).Magnitude / 2
		return lo.X >= inner.minX + Bounds.WALL_KEEP
			and hi.X <= inner.maxX - Bounds.WALL_KEEP
			and lo.Z >= inner.minZ + Bounds.WALL_KEEP
			and hi.Z <= inner.maxZ - Bounds.WALL_KEEP
			and not blockedDecor(p)
			and not inWalk(p, radius + 1)
			and not nearPath(p, Biome.PATH_WIDTH / 2 + radius + PlacementLint.WALK_CLEARANCE + 2)
			and (p - lmPos).Magnitude >= lmRadius + radius
			and not SlickLogic.overlaps(sheets, lo, hi)
			and (not bloom or Hallow.stage(bloom, from) == Hallow.stage(bloom, from + shift))
	end)
	root:SetAttribute("OverlapMoved", moved)
	root:SetAttribute("OverlapRemoved", removed)

	-- owner 2026-12-09: the Radiant Scar crater's ejecta (world/Ejecta), after every pass that moves or
	-- removes decor, so its thrown blocks keep off the props where they finally stand; before the secrets,
	-- which keep off the blocks. The cells are ground; they take the place of the zone's patches in the
	-- dense blanket and give way to the others.
	if Ejecta.ZONES[b.id] then
		local built = Ejecta.build({
			zone = root,
			ground = ground,
			patches = patches,
			landmark = landmark,
			frame = Hallow.craterFrame(lmPos, o),
			bowl = Landmarks.SANCTUM_BOWL,
			origin = o,
			hx = hx,
			hz = hz,
			-- the walls' inner faces: the side walls' at hx, the end walls' (18 thick, centred on the border
			-- strip's middle) 9 studs short of it
			faceX = hx,
			faceZ = hz + half - 9,
			nearPath = nearPath,
			pathHalf = Biome.PATH_WIDTH / 2,
			nearClearing = nearClearing,
			gateZone = gateZone,
			pockets = if bloom then bloom.pockets else {},
			cuts = cuts,
			-- the ring the ice field keeps blocks out of (its raised steps lie inside it)
			fieldClear = { c = lmPos, r = lmRadius + IceSpawnLogic.LANDMARK_CLEAR },
			-- owner 2026-12-09: the zone's gold ground is one cluster spreading from the crater, laid by the
			-- bloom's level (the field the decor's stages follow)
			density = if bloom
				then function(p: Vector3): number
					return Hallow.rawLevel(bloom, p)
				end
				else nil,
		})
		root:SetAttribute("EjectaCells", built.cells)
		root:SetAttribute("EjectaParts", built.parts)
		root:SetAttribute("EjectaThrown", built.thrown)
		root:SetAttribute("EjectaPatchesTaken", built.removedPatches)
		root:SetAttribute("SpreadCells", built.spreadCells)
		root:SetAttribute("SpreadParts", built.spreadParts)
	end

	-- SEC-02: the secret props (world/Secrets), after every pass that moves or removes decor; near the
	-- landmark on purpose, but off the gates, the exit sightline, the slick sheets, the path and the
	-- block clearings
	Secrets.buildZone(root, parent.Parent or parent, b, {
		dressing = dressing,
		landmark = landmark,
		lmPos = lmPos,
		lmRadius = lmRadius,
		side = sx,
		blocked = function(p: Vector3, r: number): boolean
			return gateZone(p)
				or onSheet(p, Biome.SLICK_PAD + r)
				or approach(p)
				or inWalk(p, r)
				or nearPath(p, Biome.PATH_WIDTH / 2 + 3 + r)
				or nearClearing(p, r + 3)
		end,
	})

	-- backdrop beyond the long sides -----------------------------------------------------------------
	-- the last zone's far side is the Heartwood's (SCAR-05: it builds its own ridge behind its far wall)
	Scenery.backdrop(root, b, rngs.backdrop, nextZone == nil and b.id ~= HeartwoodLayout.ZONE)

	-- arrival marker just inside the entry ------------------------------------------------------------
	local arrival = Kit.part(
		root,
		"Arrival",
		Vector3.new(4, 0.2, 4),
		CFrame.new(o + Vector3.new(0, 0.1, hz - 20)),
		pal.ground,
		{ transparency = 1, collide = false, query = false, touch = false }
	)
	arrival:SetAttribute("Biome", b.id)
	if bloom then
		-- the props of each stage that stayed after every tidy pass (World.spec, docs)
		local counts = { wild = 0, turning = 0, hallowed = 0 }
		for _, d in root:GetDescendants() do
			local stage = d:GetAttribute("Bloom")
			if type(stage) == "string" and counts[stage] then
				counts[stage] += 1
			end
		end
		root:SetAttribute("HallowWild", counts.wild)
		root:SetAttribute("HallowTurning", counts.turning)
		root:SetAttribute("HallowHallowed", counts.hallowed)
		Scenery.setHallow(nil)
	end
	Kit.square = true
	return root
end

return Biome
