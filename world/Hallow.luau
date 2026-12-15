--!strict
-- Spec rev 137 (owner 2026-12-08): the Sanctuary of the First Thaw is a snowy woodland of its own
-- (snow willows, rowans, firs, junipers, mossy boulders; not zone 1's birches) overtaken by a divine bloom
-- that spreads from the landmark, the First Thaw's heart. Crystal growths in gold, pearl and pale rose
-- burst from the ground and the trees; trees turn pearl-gold with crystal leaves and a crest of crystal
-- points; gold veins run through the ground from the source hill; a few light motes drift. The bloom
-- fades with distance from the heart (noise makes its front ragged), and a few pockets of the untouched
-- woodland survive. Where the two meet, props are half turned: gold on the side that faces the heart,
-- crystals creeping up from the ground. A transformed prop is warm, so it carries no frost cap and no ice
-- shell. Genre idea (a spreading biome); the look is this game's own.
--
-- Rev 143 (owner, Sanctum round 2: "too few elements and decorations of the normal zone ... the zone must
-- be more expressive and special"): up to four pockets of dense woodland with ragged borders (trees of
-- three species in several sizes, shrubs, stumps, fallen logs, mossy rocks, snowdrops and moss, a frozen
-- pond), a frontier of half-turned trees and crystal-crept rocks round them, eight veins out of the
-- source, and trees whose crowns are 3-5 rounded lumps over a tapered trunk (rowans show their berries)
-- with no crown rim.
--
-- Rev 147 (owner 2026-12-08: the zone is the Radiant Scar): the source is the crater of the star-core
-- (Hallow.CRATER, built by Landmarks); the veins run out from under its rim; the rev 143 heart tree is
-- gone (the zone's one giant tree stands in the Heartwood, part 2); the transformed bark is a deeper
-- amber (it read khaki or cream under the cold grade).
--
-- Scar ground polish (owner 2026-12-09, "what are these yellow lines? Remove."): the gold veins on the
-- snow are gone; the bloom's ground patches are tinted snow in several tones, flush with the ground.
--
-- Deterministic: the field is pure maths (math.noise, no random draws). Props draw from the caller's
-- stream; the pockets, the pocket woods and the ground pass use the zone's own stream (seed + 9), so
-- no other zone's layout moves. Scenery.place asks this module for a prop's stage (Scenery.setHallow).

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)

local Hallow = {}

local M = Enum.Material
local hex = Color3.fromHex
local block = Props.block
local frame = Props.frame
local finish = Props.finish
local shade = Props.shade

-- zones whose builder runs the bloom (Biome.build)
Hallow.ZONES = { sanctum = true } :: { [string]: boolean }

Hallow.WILD = 0
Hallow.TURNING = 1
Hallow.HALLOWED = 2
Hallow.STAGE = { [0] = "wild", [1] = "turning", [2] = "hallowed" } :: { [number]: string }
Hallow.TURN_AT = 0.36 -- bloom level where a prop starts to turn
Hallow.HALLOW_AT = 0.58 -- ... and where it is wholly transformed
Hallow.REACH = 250 -- studs: the base level falls by 1 over this distance from the heart
-- the Radiant Scar's own field (owner 2026-12-09, the infection as one cluster from the crater; Biome sets
-- them): a longer reach, less chance in it, fingers running out from the crater (Field.wobble, Field.rays)
Hallow.SCAR_REACH = 280
Hallow.SCAR_WOBBLE = 0.3
Hallow.SCAR_RAYS = 0.15
Hallow.SCAR_TURN_AT = 0.43
Hallow.SCAR_HALLOW_AT = 0.66
Hallow.POCKET_LEVEL = 0.12 -- the level inside a surviving pocket
Hallow.POCKET_EDGE = 12 -- studs: the ragged border band round a pocket, where props turn
-- zone depth of each pocket (rev 143: four bands, the first two overlap so the entry can hold two)
Hallow.POCKET_BANDS = { { 0.08, 0.3 }, { 0.2, 0.42 }, { 0.44, 0.64 }, { 0.66, 0.9 } }
Hallow.POCKET_R = { 27, 37 } -- a pocket's radius, studs (rev 137: 22-31)
Hallow.POCKET_GAP = 26 -- studs of bloom between two pockets' edges at least
Hallow.POCKET_OPEN = 0.45 -- share of a pocket's disc that must be open ground
-- studs from the crater's centre (PocketOptions.crater) to a pocket's near edge at least (Studio B68-2 and
-- B66: World.spec "Scar gold spreads from the crater" failed with 30-53 wild pocket props within 120 of the
-- centre, and so did 14 of 40 offline Random streams; with this edge 0 of 120, 2-3 pockets a stream:
-- tools/sim/scar_gold_probe.luau --edge)
Hallow.POCKET_CRATER_EDGE = 100
Hallow.WALL_KEEP = 14 -- studs between a pocket's props and the walls
Hallow.MAX_MOTES = 6 -- light-mote emitters in the decor (cheap and few); the star-core has its own
Hallow.MOTE_GAP = 45 -- studs between two mote emitters
Hallow.MOTE_HEART = 62 -- studs: none this close to the heart (the star-core has its own)
Hallow.MAX_LIGHTS = 3 -- warm point lights in the decor (crystal blooms by the heart)
Hallow.LIGHT_LEVEL = 0.85
Hallow.LIGHT_GAP = 40
Hallow.BLOBS = 6 -- gold ground discs round the heart (review round 1: 10 read as sand stains)
-- studs between a gold disc's edge and the path's edge (review round 3: a gold patch beside the path read
-- as spilled paint); a thaw patch closer than this keeps the pale turning tone
Hallow.GOLD_PATH_GAP = 4

-- palette (roles: crystal, bark, leaf, glow, stone, berry; the wild woodland keeps the zone's props
-- style). Under the zone's cold grade pale golds read as sand and rose as lilac (review round 1), so
-- the ground is a deeper gold and the transformed leaves two tones, pearl and gold.
Hallow.GOLD = hex("#F0CD72")
Hallow.PEARL = hex("#FAF3E3")
Hallow.ROSE = hex("#F7CBAE") -- a warm rose (a cool pink read as lilac under the cold grade, round 2)
Hallow.CRYSTALS = { Hallow.GOLD, Hallow.PEARL, Hallow.ROSE }
-- rev 143 (visual review: pearl and cream crowns read as pale block piles, then light golds read khaki
-- under the haze): a saturated light and deep gold, opaque and not reflective (reflections took the sky's
-- blue)
Hallow.LEAVES = { hex("#F2C14E"), hex("#DFA22B") }
-- gilded wood, not white (white trunks read as posts, round 2); rev 147: a deeper amber (the rev 143
-- #DDBB78 trunks and logs read khaki or cream under the cold grade, SANCTUM-137 round 2 open item)
Hallow.BARK = hex("#C8913A")
Hallow.GLOW = hex("#FFE6A3")
Hallow.STONE = hex("#E6DAC0") -- rev 143: a warmer marble (near-white stone read as a pale block)
Hallow.BERRY = hex("#E2683A") -- rev 143: ember berries on a transformed rowan
Hallow.LOW_BARK = hex("#B8833A") -- transformed stumps and logs (rev 147: deeper with the bark, was #CFAB62)
Hallow.ROCK = hex("#9A9082") -- rev 143: the crater's rock and a crystal growth's broken ground
-- Scar ground polish (owner 2026-12-09: the patches "are done badly and ugly. Need darker and lighter
-- variations ... like a sheet of metal on the ground"): the bloom's ground is the zone's own snow texture
-- in three tones per stage (1 lighter, 2 the stage's own, 3 darker; Biome's blob marks each cell's tone).
-- The parts are bound to the palette's snow variant here, so world/Materials does not lift them again: these
-- are the colours the texture is multiplied by, a step warmer than they read under the zone's cold grade.
-- A flat smooth colour on the textured snow read as a metal sheet.
Hallow.GROUND_TONES = {
	hallowed = { hex("#FFE6A2"), hex("#FFD36C"), hex("#F2B64A") },
	turning = { hex("#FFF4DA"), hex("#FBE7BA"), hex("#EFD69C") },
}
Hallow.GROUND_VARIANT = "TP_Snow"
Hallow.GROUND = { hallowed = Hallow.GROUND_TONES.hallowed[2], turning = Hallow.GROUND_TONES.turning[2] }
Hallow.MOSS = { hex("#7FA062"), hex("#97B47A") }

export type Pocket = { c: Vector3, r: number }
export type Field = {
	heart: Vector3,
	-- the zone's box (set by Hallow.pickPockets): the pocket woods keep off its walls
	area: { origin: Vector3, hx: number, hz: number }?,
	seed: number,
	-- SCAR-05: studs over which the base level falls by 1 (default Hallow.REACH; the Heartwood's is longer)
	reach: number?,
	-- 2026-12-09 (owner: the Scar's infection is one cluster spreading from the crater): how far the level's
	-- long-wave noise moves it (default 0.55; less, the spread thins out by distance more than by chance) and
	-- the streaks that run out from the heart (default 0: none), so the gold reaches out in fingers
	wobble: number?,
	rays: number?,
	-- the levels from which a prop turns and is transformed (default Hallow.TURN_AT, Hallow.HALLOW_AT); the
	-- Scar's are higher, so its gold props stand where its gold ground lies and the far ones stay frosted
	turnAt: number?,
	hallowAt: number?,
	pockets: { Pocket },
	ponds: { Pocket }, -- rev 143: the pockets' frozen ponds (centre, radius); trees and moss keep off them
	-- owner 2026-12-09 ("Remove the small ponds, except the hub, from the game entirely as decorations"):
	-- set, a pocket builds no pond. Its spot is chosen with the same draws and kept clear of trees, the moss
	-- grows over it, and the zone builder dresses it (`spots`, Biome). The Heartwood does not set it yet.
	noPonds: boolean?,
	spots: { Pocket }, -- the freed pond spots (centre, the room the trees kept clear)
	motes: { Vector3 },
	lights: { Vector3 },
	counts: { [string]: number },
}

function Hallow.newField(heart: Vector3, seed: number): Field
	return {
		heart = Vector3.new(heart.X, 0, heart.Z),
		-- off the integer lattice (math.noise is 0 there)
		seed = (seed % 89) + 0.37,
		pockets = {},
		ponds = {},
		spots = {},
		motes = {},
		lights = {},
		counts = { wild = 0, turning = 0, hallowed = 0 },
	}
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDist(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- How far inside pocket `k`'s ragged edge `p` lies (studs; negative outside).
function Hallow.pocketDepth(f: Field, k: number, p: Vector3): number
	local q = f.pockets[k]
	local dx, dz = p.X - q.c.X, p.Z - q.c.Z
	local a = math.atan2(dz, dx)
	local rr = q.r * (1 + 0.3 * math.noise(math.cos(a) * 1.6 + k * 3.1, math.sin(a) * 1.6, f.seed))
	return rr - math.sqrt(dx * dx + dz * dz)
end

-- The bloom's level at `p` before the clamp (above 1 nearer the heart than the bloom needs to be whole;
-- the untouched pockets and their borders hold it down as in Hallow.level). 2026-12-09, owner: the Scar's
-- ground is one infection cluster spreading from the crater; world/Ejecta lays that gold ground by this,
-- so the ground and the decor's stages follow one field.
function Hallow.rawLevel(f: Field, p: Vector3): number
	local d = flatDist(p, f.heart)
	local n = math.noise(p.X / 62, p.Z / 62, f.seed) + 0.5 * math.noise(p.X / 21 + 5.3, p.Z / 21, f.seed + 1.7)
	local level = 1.2 - d / (f.reach or Hallow.REACH) + n * (f.wobble or 0.55)
	local rays = f.rays
	if rays and d > 1e-3 then
		-- a noise round the heart, bent a little with distance: ridges that run outwards (fingers)
		local cx, cz = (p.X - f.heart.X) / d, (p.Z - f.heart.Z) / d
		local ray = math.noise(cx * 2.2 + d / 140, cz * 2.2, f.seed + 3.3)
		level += rays * math.clamp(d / 120, 0, 1) * ray * 2
	end
	for k in f.pockets do
		local depth = Hallow.pocketDepth(f, k, p)
		if depth > 0 then
			level = math.min(level, Hallow.POCKET_LEVEL)
		elseif depth > -Hallow.POCKET_EDGE then
			-- the border: turning at the edge, the open bloom farther out
			level = math.min(level, (f.turnAt or Hallow.TURN_AT) + (-depth / Hallow.POCKET_EDGE) * 0.4)
		end
	end
	return level
end

-- Bloom level at `p`, 0 (untouched) .. 1 (wholly transformed).
function Hallow.level(f: Field, p: Vector3): number
	return math.clamp(Hallow.rawLevel(f, p), 0, 1)
end

function Hallow.stage(f: Field, p: Vector3): number
	local l = Hallow.level(f, p)
	return if l >= (f.hallowAt or Hallow.HALLOW_AT)
		then Hallow.HALLOWED
		elseif l >= (f.turnAt or Hallow.TURN_AT) then Hallow.TURNING
		else Hallow.WILD
end

-- The pocket `p` lies in (its index), or nil.
function Hallow.pocketAt(f: Field, p: Vector3): number?
	for k in f.pockets do
		if Hallow.pocketDepth(f, k, p) > 0 then
			return k
		end
	end
	return nil
end

-- What a prop id becomes at a stage: ice and snow give way to crystal in the bloom, and the bloom's
-- own props give way to the woodland where it has not reached (lilies and the shared leaf-plate flower
-- become snowdrops there, review round 3).
local SWAP: { [number]: { [string]: string } } = {
	[0] = { crystalBloom = "boulder", crystalSprout = "juniper", lightLily = "snowdrop", flowers = "snowdrop" },
	[1] = { lightLily = "snowdrop", flowers = "snowdrop" },
	-- rev 143: a transformed juniper (pale low clumps) read as an unclear block by the path; it grows a
	-- crystal sprout instead
	[2] = {
		iceShard = "crystalBloom",
		iceShardSmall = "crystalSprout",
		drift = "crystalSprout",
		flowers = "lightLily",
		juniper = "crystalSprout",
	},
}

function Hallow.swap(kind: string, stage: number): string
	return SWAP[stage][kind] or kind
end

-- props the bloom transforms (by Scenery prop id); the rest keep their look
local DRESS: { [string]: boolean } = {
	willow = true,
	rowan = true,
	fir = true,
	juniper = true,
	boulder = true,
	stump = true,
	log = true,
	rock = true,
	crystalBloom = true,
	crystalSprout = true,
	lightLily = true,
}
local TREES: { [string]: boolean } = { willow = true, rowan = true, fir = true }
-- rev 143: wood of the transformed stumps and logs is a deeper gold (pale bark on a low prop read as an
-- unclear block by the path, review round 3)
local LOW_WOOD: { [string]: boolean } = { stump = true, log = true }

-- A frozen pond in the bloom: pale ice on a pearl rim with gold stones. Scar ground polish (2026-12-09):
-- the gilded ice (#EDCF83) rendered teal-green under the ice texture (LogicLint material rule: the ice
-- texture reads only on pale or cool colours), so the ice stays ice and the bloom shows on its rim.
function Hallow.pondStyle(st: Props.Style): Props.Style
	local out = table.clone(st :: any)
	out.ice = hex("#DDEEF3")
	out.frost = hex("#F4ECD8")
	out.pondStone = hex("#E9BE57")
	return out :: Props.Style
end

-- ---------------------------------------------------------------------------------------------------
-- Pieces

-- A crystal prism standing at `base` (world; the centre of its foot on the ground), leaning `lean`
-- degrees towards the flat unit vector `out`, turned 45 degrees about its axis (a diamond section).
-- Its foot sinks 0.35 so it breaks out of the ground. A wide prism leans less: its lowest foot corner
-- stays within 0.6 + 0.35 of the ground (PlacementLint "ground" allows 1.2), its highest within 0.25.
local function shard(
	m: Instance,
	name: string,
	base: Vector3,
	out: Vector3,
	h: number,
	w: number,
	leanWanted: number,
	color: Color3,
	tip: boolean?,
	transparency: number?,
	sink: number? -- rev 143: how deep the foot goes (default 0.35); set, the lean is not limited
): (Part, CFrame)
	local down = sink or 0.35
	local lean = if sink
		then leanWanted
		else math.min(leanWanted, math.deg(math.atan(0.6 / math.max(w * 0.7071, 0.01))))
	local axis = Vector3.new(0, 1, 0):Cross(out)
	local cf = CFrame.new(base)
	if axis.Magnitude > 1e-4 and lean ~= 0 then
		cf = cf * CFrame.fromAxisAngle(axis.Unit, math.rad(lean))
	end
	local p = Kit.part(
		m,
		name,
		Vector3.new(w, h, w),
		cf * CFrame.new(0, h / 2 - down, 0) * CFrame.Angles(0, math.rad(45), 0),
		color,
		{ reflectance = 0.12, transparency = transparency or 0.06 }
	)
	if tip then
		local t = w * 0.74
		Kit.part(
			m,
			`{name}Tip`,
			Vector3.new(t, t, t),
			cf * CFrame.new(0, h - down, 0) * CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.rad(45), 0, 0),
			shade(color, 1.04),
			{ reflectance = 0.12, transparency = transparency or 0.06 }
		)
	end
	return p, cf
end
Hallow.shard = shard

local function kp(t: number, v: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(t, v)
end

-- Light motes drifting out of a part (one cheap emitter, the built-in sparkle sprite).
function Hallow.motes(part: BasePart, rate: number, size: number?)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Motes"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(hex("#FFF4D2"), hex("#FFD98A"))
	e.LightEmission = 1
	e.LightInfluence = 0
	local sz = size or 0.4
	e.Size = NumberSequence.new({ kp(0, 0), kp(0.25, sz), kp(1, 0) })
	e.Transparency = NumberSequence.new({ kp(0, 1), kp(0.2, 0.15), kp(0.8, 0.35), kp(1, 1) })
	e.Lifetime = NumberRange.new(5, 8)
	e.Rate = rate
	e.Speed = NumberRange.new(0.4, 1)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 0.35, 0)
	e.Drag = 0.4
	e.Parent = part
end

-- A warm, pearly point light (no shadows).
function Hallow.light(part: BasePart, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Name = "BloomLight"
	l.Color = hex("#FFE2A8")
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
end

-- ---------------------------------------------------------------------------------------------------
-- The woodland species (wild look; Hallow.dress turns them). Each is a multi-part Model whose pivot is
-- the centre of its footprint on the ground (Props.finish).

local PROPS: { [string]: (Instance, string, Vector3, number, number, Props.Style, Random) -> Model } = {}
Hallow.PROPS = PROPS

-- A crown lump (spec rev 143, review round 3 of rev 137: flat stacked slabs read as tables and signposts):
-- a wide block with a narrower, taller block turned 45 degrees through it, so the lump reads rounded from
-- every side and stays blocky (the game's square style). (x, y, z): the centre of its foot in `cf`. The
-- two blocks share the name's stem (`Canopy2`, `Canopy2b`), so Hallow.dress colours a lump as one.
local function lump(
	m: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	x: number,
	y: number,
	z: number,
	turn: number,
	color: Color3
): Part
	local main = block(
		m,
		name,
		cf,
		Vector3.new(size.X, size.Y * 0.7, size.Z),
		x,
		y + size.Y * 0.12,
		z,
		turn,
		color,
		M.LeafyGrass
	)
	block(
		m,
		`{name}b`,
		cf,
		Vector3.new(size.X * 0.7, size.Y, size.Z * 0.7),
		x,
		y,
		z,
		turn + math.rad(45),
		shade(color, 1.05),
		M.LeafyGrass
	)
	return main
end
Hallow.lump = lump

-- The bottom of a lump's wide block (local y in its frame): strands and berries hang from just above it.
local function lumpUnder(y: number, h: number): number
	return y + h * 0.12
end

-- Snow willow (rev 143): a tapered trunk, two boughs, a wide low crown of four or five rounded lumps that
-- droop at the rim, and weeping strands hanging from the rim lumps.
PROPS.willow = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = hex("#6E6258")
	local leaf, leaf2 = st.leaf or hex("#93AE86"), st.leaf2 or hex("#AFC59C")
	local function j(): number
		return (rng:NextNumber() - 0.5) * 0.6 * s
	end
	block(m, "Root", cf, Vector3.new(3, 0.7, 3) * s, 0, 0, 0, math.rad(45), shade(bark, 0.85), M.Wood)
	-- tapered: a stout foot and a slimmer upper trunk, turned and leaning a little
	block(m, "Trunk", cf, Vector3.new(2, 3.8, 2) * s, 0, 0, 0, 0, bark, M.Wood)
	Kit.part(
		m,
		"Trunk2",
		Vector3.new(1.45, 3.4, 1.45) * s,
		cf * CFrame.new(0.2 * s, 5.3 * s, 0) * CFrame.Angles(0, math.rad(25), math.rad(-6)),
		shade(bark, 1.04),
		{ material = M.Wood }
	)
	Kit.part(
		m,
		"Bough",
		Vector3.new(0.9, 3.8, 0.9) * s,
		cf * CFrame.new(1.6 * s, 6.1 * s, 0.6 * s) * CFrame.Angles(0, 0, math.rad(-52)),
		bark,
		{ material = M.Wood }
	)
	Kit.part(
		m,
		"Bough2",
		Vector3.new(0.8, 3.4, 0.8) * s,
		cf * CFrame.new(-1.4 * s, 6 * s, -0.9 * s) * CFrame.Angles(0, math.rad(35), math.rad(48)),
		bark,
		{ material = M.Wood }
	)
	-- the crown: a big middle lump, rim lumps hanging lower (the weeping dome) and one on top
	local lumps = {
		{ size = Vector3.new(7.4, 3.6, 6.8), x = 0, y = 6.6, z = 0, turn = 10, c = leaf, rim = false },
		{ size = Vector3.new(5, 3, 4.6), x = 3.7, y = 5.4, z = 1.2, turn = 35, c = leaf2, rim = true },
		{
			size = Vector3.new(4.8, 2.8, 4.6),
			x = -3.5,
			y = 5.6,
			z = -1.6,
			turn = 58,
			c = shade(leaf, 1.04),
			rim = true,
		},
		{ size = Vector3.new(4.2, 2.6, 4), x = -0.8, y = 5.2, z = 3.5, turn = 20, c = shade(leaf2, 0.97), rim = true },
		{
			size = Vector3.new(4.4, 2.8, 4.2),
			x = 0.6,
			y = 9.4,
			z = -0.5,
			turn = 40,
			c = shade(leaf, 1.08),
			rim = false,
		},
	}
	if rng:NextNumber() < 0.5 then
		table.insert(
			lumps,
			{ size = Vector3.new(4, 2.6, 3.8), x = 1.4, y = 5.5, z = -3.6, turn = 70, c = leaf2, rim = true }
		)
	end
	local strands = 0
	for k, l in lumps do
		local lx, lz = l.x * s + j(), l.z * s + j()
		lump(m, `Canopy{k}`, cf, l.size * s, lx, l.y * s, lz, math.rad(l.turn), l.c)
		if l.rim then
			-- two weeping strands from under the rim lump, on its outer side, of uneven length
			local out = Vector3.new(l.x, 0, l.z).Unit
			local side = Vector3.new(-out.Z, 0, out.X)
			for q = -1, 1, 2 do
				strands += 1
				local len = (2.4 + rng:NextNumber() * 1.6) * s
				local at = Vector3.new(lx, 0, lz) + out * l.size.X * 0.3 * s + side * q * 0.8 * s
				local top = lumpUnder(l.y * s, l.size.Y * s) + 0.12
				local strand = Kit.part(
					m,
					`Strand{strands}`,
					Vector3.new(0.5 * s, len, 0.5 * s),
					cf * CFrame.new(at.X, top - len / 2, at.Z),
					shade(leaf2, 0.94),
					{ material = M.LeafyGrass, collide = false }
				)
				strand.CastShadow = false
			end
		end
	end
	return finish(m, pos, yaw, "Willow")
end

-- A bunch of three rowan berries hanging under a lump: the top berry 0.1 into the lump's wide block, the
-- other two lower and out to the sides (visible from the ground; review round 3: hidden berries).
local function berries(m: Instance, k: number, cf: CFrame, x: number, top: number, z: number, s: number, c: Color3)
	local b = 0.75 * s
	block(m, `Berry{k}a`, cf, Vector3.new(b, b, b), x, top - b, z, 0.4, c)
	block(m, `Berry{k}b`, cf, Vector3.new(b, b, b) * 0.9, x + 0.45 * s, top - 1.2 * s, z + 0.2 * s, 1.1, shade(c, 0.9))
	block(
		m,
		`Berry{k}c`,
		cf,
		Vector3.new(b, b, b) * 0.85,
		x - 0.3 * s,
		top - 1.35 * s,
		z - 0.35 * s,
		0.7,
		shade(c, 1.08)
	)
end

-- Rowan (rev 143): a tall tapered trunk that forks into an upright, open crown of three or four rounded
-- lumps, with bunches of red berries hanging out from under them.
PROPS.rowan = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = hex("#7A716A")
	local leaf, leaf2 = shade(st.leaf or hex("#93AE86"), 0.88), shade(st.leaf2 or hex("#AFC59C"), 0.9)
	local berry = hex("#C8452F")
	local function j(): number
		return (rng:NextNumber() - 0.5) * 0.5 * s
	end
	block(m, "Root", cf, Vector3.new(2.2, 0.6, 2.2) * s, 0, 0, 0, math.rad(45), shade(bark, 0.85), M.Wood)
	block(m, "Trunk", cf, Vector3.new(1.3, 5.2, 1.3) * s, 0, 0, 0, 0, bark, M.Wood)
	Kit.part(
		m,
		"Trunk2",
		Vector3.new(0.95, 3.6, 0.95) * s,
		cf * CFrame.new(-0.15 * s, 6.8 * s, 0) * CFrame.Angles(0, math.rad(30), math.rad(5)),
		shade(bark, 1.05),
		{ material = M.Wood }
	)
	Kit.part(
		m,
		"Fork1",
		Vector3.new(0.7, 3.4, 0.7) * s,
		cf * CFrame.new(-1 * s, 7.6 * s, 0.2 * s) * CFrame.Angles(0, 0, math.rad(30)),
		bark,
		{ material = M.Wood }
	)
	Kit.part(
		m,
		"Fork2",
		Vector3.new(0.65, 3, 0.65) * s,
		cf * CFrame.new(1.1 * s, 8 * s, -0.3 * s) * CFrame.Angles(0, 0, math.rad(-32)),
		bark,
		{ material = M.Wood }
	)
	local lumps = {
		{ size = Vector3.new(4.2, 3.4, 3.8), x = -1.9, y = 7.6, z = 0.3, turn = 11, c = leaf, berry = true },
		{ size = Vector3.new(3.9, 3.2, 4), x = 1.9, y = 8.4, z = -0.5, turn = 40, c = leaf2, berry = true },
		{
			size = Vector3.new(3.4, 3.2, 3.2),
			x = 0.1,
			y = 10.6,
			z = 0.3,
			turn = 23,
			c = shade(leaf, 1.08),
			berry = false,
		},
	}
	if rng:NextNumber() < 0.6 then
		table.insert(lumps, {
			size = Vector3.new(3, 2.6, 3),
			x = -0.4,
			y = 9,
			z = -2.3,
			turn = 63,
			c = shade(leaf2, 1.04),
			berry = true,
		})
	end
	local bunches = 0
	for k, l in lumps do
		local lx, lz = l.x * s + j(), l.z * s + j()
		lump(m, `Clump{k}`, cf, l.size * s, lx, l.y * s, lz, math.rad(l.turn), l.c)
		if l.berry then
			bunches += 1
			local out = Vector3.new(l.x, 0, l.z).Unit
			local at = Vector3.new(lx, 0, lz) + out * math.min(l.size.X, l.size.Z) * 0.34 * s
			berries(m, bunches, cf, at.X, lumpUnder(l.y * s, l.size.Y * s) + 0.1, at.Z, s, berry)
		end
	end
	return finish(m, pos, yaw, "Rowan")
end

-- Silver fir (rev 143, the surviving woodland's third tree): a short trunk under a slim stack of dark
-- blue-green tiers, each turned against the one below, snow lying on the two lowest.
PROPS.fir = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	block(m, "Trunk", cf, Vector3.new(1.1, 3.4, 1.1) * s, 0, 0, 0, 0, hex("#5E5248"), M.Wood)
	local dark, dark2 = hex("#3F5E55"), hex("#4C6D60")
	local y = 2.4 * s
	for k, w in { 6.2, 5, 3.8, 2.6 } do
		local h = (1.9 - k * 0.1) * s
		local turn = (k % 2) * math.rad(45) + (rng:NextNumber() - 0.5) * 0.3
		local tier = block(
			m,
			`Tier{k}`,
			cf,
			Vector3.new(w * s, h, w * s),
			0,
			y,
			0,
			turn,
			if k % 2 == 0 then dark2 else dark,
			M.LeafyGrass
		)
		if k <= 2 then
			-- snow on the tier's rim, its top 0.3 over the tier's (the next tier stands through it)
			Kit.part(
				m,
				`Snow{k}`,
				Vector3.new(w * s * 0.92, 0.4, w * s * 0.92),
				tier.CFrame * CFrame.new(0, h / 2 + 0.1, 0),
				hex("#EEF3FA"),
				{ material = M.Snow }
			)
		end
		y += h * 0.78
	end
	block(m, "Tip", cf, Vector3.new(1.1, 1.8, 1.1) * s, 0, y, 0, math.rad(45), dark2, M.LeafyGrass)
	return finish(m, pos, yaw, "Fir")
end

-- Juniper: a low spreading shrub of dark blue-green clumps with a few frosty blue berries.
PROPS.juniper = function(parent, name, pos, yaw, s, _st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local dark, dark2 = hex("#4E6B5C"), hex("#5F7D68")
	local berry = hex("#8EA6C8")
	block(m, "Clump1", cf, Vector3.new(4.2, 2, 3.4) * s, 0, 0, 0, 0, dark, M.LeafyGrass)
	block(m, "Clump2", cf, Vector3.new(3.2, 2.6, 2.8) * s, 1.3 * s, 0, 0.5 * s, math.rad(30), dark2, M.LeafyGrass)
	block(
		m,
		"Clump3",
		cf,
		Vector3.new(2.6, 1.7, 2.4) * s,
		-1.6 * s,
		0,
		-0.6 * s,
		math.rad(55),
		shade(dark, 1.1),
		M.LeafyGrass
	)
	block(m, "Berry1", cf, Vector3.new(0.5, 0.5, 0.5) * s, 0.6 * s, 2 * s - 0.05, -0.6 * s, 0.5, berry)
	block(m, "Berry2", cf, Vector3.new(0.5, 0.5, 0.5) * s, 1.4 * s, 2.6 * s - 0.05, 0.9 * s, 1.2, shade(berry, 1.08))
	return finish(m, pos, yaw, "Juniper")
end

-- Mossy boulder: a big stone, a second stone and a pebble, moss on the shady side.
PROPS.boulder = function(parent, name, pos, yaw, s, _st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = hex("#9C9890")
	block(m, "Stone", cf, Vector3.new(4.6, 3, 3.8) * s, 0, -0.3 * s, 0, 0, stone, M.Rock)
	-- a smaller stone set into its top, turned (review round 1: one block read as a plain box)
	block(
		m,
		"StoneCap",
		cf,
		Vector3.new(3, 1.1, 2.4) * s,
		-0.4 * s,
		2.45 * s,
		0.3 * s,
		math.rad(22),
		shade(stone, 1.05),
		M.Rock
	)
	block(
		m,
		"Stone2",
		cf,
		Vector3.new(3, 2.2, 2.6) * s,
		2.4 * s,
		-0.25 * s,
		0.9 * s,
		math.rad(38),
		shade(stone, 0.9),
		M.Rock
	)
	block(
		m,
		"Pebble",
		cf,
		Vector3.new(1.4, 0.9, 1.2) * s,
		-2.6 * s,
		-0.1 * s,
		1.3 * s,
		math.rad(62),
		shade(stone, 1.08),
		M.Rock
	)
	block(m, "Moss", cf, Vector3.new(0.3, 1.8, 2.6) * s, -2.3 * s - 0.1, 0.3 * s, -0.2 * s, 0, hex("#7C9A5E"), M.Grass)
	return finish(m, pos, yaw, "Boulder")
end

-- Divine crystal growth: a cracked pearl mound with four to six prisms in gold, pearl and pale rose
-- bursting out at uneven angles; the tallest glows from inside (a Neon core in a clearer prism).
PROPS.crystalBloom = function(parent, name, pos, yaw, scale, _st, rng)
	-- an ice cluster's hero (up to 2.2) becomes one of these in the bloom: kept below house height
	local s = math.min(scale, 1.6)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	-- rev 143: the crystals break out of rock (a pale marble mound read as a slab by the path)
	block(m, "Mound", cf, Vector3.new(4.6, 1, 3.8) * s, 0, -0.3 * s, 0, 0, Hallow.ROCK, M.Rock)
	block(
		m,
		"Mound2",
		cf,
		Vector3.new(2.8, 1.1, 2.6) * s,
		1.4 * s,
		-0.25 * s,
		-0.9 * s,
		math.rad(34),
		shade(Hallow.ROCK, 1.1),
		M.Rock
	)
	local tallest = (6.5 + rng:NextNumber() * 2.5) * s
	local lean0 = cf:VectorToWorldSpace(Vector3.new(1, 0, 0.3).Unit)
	local _, ccf = shard(m, "Shard1", cf.Position, lean0, tallest, 1.9 * s, 6, Hallow.GOLD, true, 0.3)
	local core = Kit.part(
		m,
		"Core",
		Vector3.new(0.75 * s, tallest * 0.72, 0.75 * s),
		ccf * CFrame.new(0, tallest * 0.36 - 0.05, 0) * CFrame.Angles(0, math.rad(45), 0),
		Hallow.GLOW,
		{ material = M.Neon }
	)
	core.CastShadow = false
	local n = rng:NextInteger(4, 6)
	local a = rng:NextNumber() * math.pi * 2
	for k = 2, n do
		a += 0.9 + rng:NextNumber() * 1.1
		local r = (0.9 + rng:NextNumber()) * s
		local dir = cf:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		shard(
			m,
			`Shard{k}`,
			cf.Position + dir * r,
			dir,
			(2.6 + rng:NextNumber() * 3.6) * s,
			(0.9 + rng:NextNumber() * 0.7) * s,
			14 + rng:NextNumber() * 20,
			Hallow.CRYSTALS[k % 3 + 1],
			k == 2
		)
	end
	return finish(m, pos, yaw, "CrystalBloom")
end

-- A small growth: three prisms on a little mound.
PROPS.crystalSprout = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	block(m, "Mound", cf, Vector3.new(2.2, 0.6, 1.9) * s, 0, -0.2 * s, 0, 0, Hallow.ROCK, M.Rock)
	local a = rng:NextNumber() * math.pi * 2
	for k = 1, 3 do
		a += 1.4 + rng:NextNumber() * 0.9
		local dir = cf:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		shard(
			m,
			`Shard{k}`,
			cf.Position + dir * 0.4 * s,
			dir,
			(1.6 + rng:NextNumber() * 1.6) * s * (if k == 1 then 1.3 else 1),
			(0.6 + rng:NextNumber() * 0.3) * s,
			10 + rng:NextNumber() * 20,
			Hallow.CRYSTALS[k],
			k == 1
		)
	end
	return finish(m, pos, yaw, "CrystalSprout")
end

-- Light lilies: three single stems planted in the snow, each with a leaf blade and a big bloom of two
-- upright petals crossed at right angles (a star from every side); one bud glows out of its bloom.
-- Review rounds 1 and 2: flat petal squares, then a leaf plate under the stems, read as a stool. The
-- petals are 0.26 thick round a 0.18 stem and differ in height (no shared plane).
-- `wild`: the same stems as a plain woodland snowdrop (white and green, a small dull yellow centre, no
-- glow) for the wild and turning ground (review round 3: the shared flower on a leaf plate read as a stool).
local function lily(parent: Instance, name: string, pos: Vector3, yaw: number, s: number, rng: Random, wild: boolean)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stem = if wild then hex("#8FAE6C") else hex("#BFC48C")
	local leaf = if wild then Hallow.MOSS[1] else hex("#A9C27E")
	local a = rng:NextNumber() * math.pi * 2
	for k = 1, 3 do
		a += 1.6 + rng:NextNumber() * 0.8
		local r = (0.5 + rng:NextNumber() * 0.7) * s
		local x, z = math.cos(a) * r, math.sin(a) * r
		local h = (0.7 + rng:NextNumber() * 0.6) * s
		block(m, `Stem{k}`, cf, Vector3.new(0.18, h + 0.2, 0.18), x, -0.2, z, 0, stem)
		local turn = math.rad(45) + k * 0.4
		Kit.part(
			m,
			`Leaf{k}`,
			Vector3.new(0.7 * s, 0.12, 0.32 * s),
			cf
				* CFrame.new(x, h * 0.35, z)
				* CFrame.Angles(0, turn + 0.9, 0)
				* CFrame.Angles(0, 0, math.rad(30))
				* CFrame.new(0.3 * s, 0, 0),
			leaf,
			{ material = M.LeafyGrass }
		)
		local yb = h - 0.15
		if wild then
			-- a snowdrop: white outer petals, a green-white inner pair, a small yellow eye crowning them
			block(m, `Petal{k}`, cf, Vector3.new(1.1 * s, 0.9 * s, 0.26), x, yb, z, turn, hex("#F7F8F3"))
			block(
				m,
				`PetalB{k}`,
				cf,
				Vector3.new(1.1 * s, 0.76 * s, 0.26),
				x,
				yb + 0.04,
				z,
				turn + math.pi / 2,
				hex("#E2ECD3")
			)
			-- turned 45 degrees to the petals: at some scales its faces came within 0.025 of a petal's (CoplanarLint)
			block(
				m,
				`Eye{k}`,
				cf,
				Vector3.new(0.36, 0.36, 0.36) * s,
				x,
				yb + 0.7 * s, -- its top 0.16 s over the petals' (0.55 s put it flush with them)
				z,
				turn + math.pi / 4,
				hex("#E6CF63")
			)
		else
			local petalB = if k == 2 then Hallow.ROSE else hex("#FBE7B0")
			block(m, `Petal{k}`, cf, Vector3.new(1.3 * s, 1 * s, 0.26), x, yb, z, turn, Hallow.PEARL)
			block(m, `PetalB{k}`, cf, Vector3.new(1.3 * s, 0.86 * s, 0.26), x, yb + 0.04, z, turn + math.pi / 2, petalB)
			if k == 1 then
				local bud = block(
					m,
					"Bud",
					cf,
					Vector3.new(0.56, 0.56, 0.56) * s,
					x,
					yb + 0.62 * s,
					z,
					turn,
					Hallow.GLOW,
					M.Neon
				)
				bud.CastShadow = false
			end
		end
	end
	return finish(m, pos, yaw, if wild then "Snowdrop" else "LightLily")
end
PROPS.lightLily = function(parent, name, pos, yaw, s, _st, rng)
	return lily(parent, name, pos, yaw, s, rng, false)
end
PROPS.snowdrop = function(parent, name, pos, yaw, s, _st, rng)
	return lily(parent, name, pos, yaw, s, rng, true)
end

-- ---------------------------------------------------------------------------------------------------
-- Dressing a placed prop for its stage

local function roleOf(p: BasePart): string
	local n = p.Name
	if
		string.find(n, "^Canopy")
		or string.find(n, "^Clump")
		or string.find(n, "^Leaves")
		or string.find(n, "^Tier")
		or n == "Tip"
	then
		return "leaf"
	elseif string.find(n, "^Strand") then
		return "strand"
	elseif string.find(n, "^Berr") then
		return "berry"
	elseif string.find(n, "^Moss") then
		return "moss"
	elseif string.find(n, "^Stone") or string.find(n, "^Pebble") then
		return "stone"
	elseif string.find(n, "^Shard") or string.find(n, "^Core") or string.find(n, "^Petal") or n == "Bud" then
		return "crystal"
	elseif string.find(n, "^Bloom") or string.find(n, "^Halo") then
		return "bloom"
	elseif p.Material == M.Wood or string.find(n, "^Trunk") or string.find(n, "^Bough") or string.find(n, "^Fork") then
		return "wood"
	end
	return "other"
end

-- Recolours one part as transformed; `i` varies the crystal colour; `low`: a stump or log (deeper gold).
local function gild(p: BasePart, i: number, low: boolean?)
	local role = roleOf(p)
	if role == "crystal" or role == "bloom" then
		return
	end
	p.Material = if p.Material == M.Rock or p.Material == M.Marble then M.Marble else M.SmoothPlastic
	if role == "leaf" then
		-- two tones by lump (rev 143: Canopy2 and Canopy2b are one lump): lumps 2 and 5 gold, the rest pearl
		local k = tonumber(string.match(p.Name, "%a(%d+)b?$")) or 1
		p.Color = if k % 3 == 2 then Hallow.LEAVES[2] else Hallow.LEAVES[1]
		p.Transparency = 0
		p.Reflectance = 0
	elseif role == "strand" then
		-- a thin crystal drip (review round 1: full-width pale strands read as table legs): 0.3 across,
		-- 0.6 of the length, hanging from the same point
		local len = p.Size.Y * 0.6
		local top = p.Position + Vector3.new(0, p.Size.Y / 2, 0)
		p.Size = Vector3.new(0.3, len, 0.3)
		p.CFrame = CFrame.new(top - Vector3.new(0, len / 2, 0))
		p.Color = if i % 2 == 0 then Hallow.PEARL else Hallow.GOLD
		p.Transparency = 0.15
		p.Reflectance = 0.3
	elseif role == "berry" then
		-- ember berries: gold berries vanished in the pearl and gold crown (rev 143: visible berries)
		p.Color = Hallow.BERRY
		p.Reflectance = 0.3
	elseif role == "moss" then
		p.Color = Hallow.GOLD
	elseif role == "stone" then
		p.Color = shade(Hallow.STONE, 0.97 + (i % 3) * 0.02)
	elseif role == "wood" then
		p.Color = if low then Hallow.LOW_BARK else Hallow.BARK
		p.Reflectance = 0.05
	else
		p.Color = Hallow.PEARL
	end
end

local function parts(m: Instance): { BasePart }
	local out = {}
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- The largest upright block of a role (a crown or a stone), or nil.
local function largest(m: Instance, role: string): Part?
	local best: Part? = nil
	local area = 0
	for _, p in parts(m) do
		if p:IsA("Part") and p.Shape == Enum.PartType.Block and roleOf(p) == role and p.CFrame.UpVector.Y > 0.99 then
			local a = p.Size.X * p.Size.Z
			if a > area then
				best, area = p, a
			end
		end
	end
	return best
end

-- The block's local horizontal axis that faces `dir` most (unit, in its object space), and its half size.
local function faceTowards(p: BasePart, dir: Vector3): (Vector3, number)
	local l = p.CFrame:VectorToObjectSpace(dir)
	if math.abs(l.X) >= math.abs(l.Z) then
		return Vector3.new(math.sign(l.X), 0, 0), p.Size.X / 2
	end
	return Vector3.new(0, 0, math.sign(l.Z)), p.Size.Z / 2
end

-- A gold skin over the half of block `p` that faces `dir`, standing 0.06 proud of its faces.
local function skin(m: Instance, p: Part, dir: Vector3, color: Color3)
	local axis, half = faceTowards(p, dir)
	local ax = math.abs(axis.X) > 0.5
	local along = (if ax then p.Size.X else p.Size.Z) * 0.55 + 0.12
	local size = if ax
		then Vector3.new(along, p.Size.Y + 0.12, p.Size.Z + 0.12)
		else Vector3.new(p.Size.X + 0.12, p.Size.Y + 0.12, along)
	local off = axis * (half + 0.06 - along / 2)
	local s =
		Kit.part(m, "BloomSkin", size, p.CFrame * CFrame.new(off), color, { reflectance = 0.2, transparency = 0.08 })
	s.CastShadow = p.CastShadow
	s:SetAttribute("Covers", p.Name)
end

-- A gold vein up the face of the trunk that faces `dir` (from the foot to three quarters of its height).
local function trunkVein(m: Instance, trunk: Part, dir: Vector3)
	local axis, half = faceTowards(trunk, dir)
	local ax = math.abs(axis.X) > 0.5
	local h = trunk.Size.Y * 0.75
	local wide = (if ax then trunk.Size.Z else trunk.Size.X) * 0.55
	local size = if ax then Vector3.new(0.24, h, wide) else Vector3.new(wide, h, 0.24)
	Kit.part(
		m,
		"BloomVein",
		size,
		trunk.CFrame * CFrame.new(axis * (half + 0.07) + Vector3.new(0, -trunk.Size.Y / 2 + h / 2, 0)),
		Hallow.GOLD,
		{ reflectance = 0.3 }
	)
end

-- Rev 143: small crystal points burst out of the crown, one each from up to four of its lumps, leaning well
-- out (round 3 of rev 137: a gold circlet read as a lid; visual review: two tall points on the top lump read
-- as rabbit ears). Each starts inside its lump, near the top of its outer side.
local function crest(m: Instance, tops: { BasePart }, centre: Vector3, rng: Random)
	local n = math.min(#tops, rng:NextInteger(3, 4))
	for j = 1, n do
		local top = tops[j]
		local out = Vector3.new(top.Position.X - centre.X, 0, top.Position.Z - centre.Z)
		if out.Magnitude < 0.3 then
			local a = rng:NextNumber() * math.pi * 2
			out = Vector3.new(math.cos(a), 0, math.sin(a))
		end
		out = out.Unit
		local k = math.clamp(math.min(top.Size.X, top.Size.Z) / 4, 0.6, 2.4)
		local foot = top.Position + out * math.min(top.Size.X, top.Size.Z) * 0.25 + Vector3.new(0, top.Size.Y * 0.2, 0)
		shard(
			m,
			`Crest{j}`,
			foot,
			out,
			(1.6 + rng:NextNumber() * 1.2) * k,
			(0.55 + rng:NextNumber() * 0.2) * k,
			42 + rng:NextNumber() * 20,
			Hallow.CRYSTALS[(j % 3) + 1],
			true,
			0.12
		)
	end
end

-- The wide blocks of a crown's lumps (`Canopy3`, not `Canopy3b`), the highest first.
local function lumpTops(list: { BasePart }): { BasePart }
	local out: { BasePart } = {}
	for _, p in list do
		if roleOf(p) == "leaf" and not string.find(p.Name, "b$") and math.min(p.Size.X, p.Size.Z) >= 1.5 then
			table.insert(out, p)
		end
	end
	table.sort(out, function(a, b)
		return a.Position.Y + a.Size.Y / 2 > b.Position.Y + b.Size.Y / 2
	end)
	return out
end

local function roomFor(list: { Vector3 }, p: Vector3, gap: number): boolean
	for _, q in list do
		if flatDist(p, q) < gap then
			return false
		end
	end
	return true
end

-- A mote emitter fits here: under the budget, MOTE_GAP from the others, and away from the heart (the
-- sun's own motes light it), so the few there are spread over the bloom.
local function moteRoom(f: Field, p: Vector3): boolean
	return #f.motes < Hallow.MAX_MOTES
		and roomFor(f.motes, p, Hallow.MOTE_GAP)
		and flatDist(p, f.heart) > Hallow.MOTE_HEART
end

-- Gives a freshly placed prop (Scenery prop id `kind`) its stage's look and sets the attribute `Bloom`
-- (wild / turning / hallowed); turned and transformed props get a PropKind suffix (Turning, Hallowed).
function Hallow.dress(m: Model, kind: string, stage: number, f: Field, rng: Random)
	if not DRESS[kind] then
		return
	end
	local name = Hallow.STAGE[stage]
	m:SetAttribute("Bloom", name)
	f.counts[name] += 1
	local crystalKind = kind == "crystalBloom" or kind == "crystalSprout" or kind == "lightLily"
	if stage == Hallow.WILD or crystalKind then
		if kind == "crystalBloom" and stage == Hallow.HALLOWED then
			local core = m:FindFirstChild("Core")
			local at = m:GetPivot().Position
			if core and core:IsA("BasePart") then
				if
					#f.lights < Hallow.MAX_LIGHTS
					and Hallow.level(f, at) >= Hallow.LIGHT_LEVEL
					and roomFor(f.lights, at, Hallow.LIGHT_GAP)
				then
					table.insert(f.lights, at)
					Hallow.light(core, 16, 1.1)
				end
				if moteRoom(f, at) then
					table.insert(f.motes, at)
					Hallow.motes(core, 2.5)
				end
			end
		end
		return
	end
	-- rev 143 visual review: a moss slab on a turned or transformed stone, gilded, read as a flat yellow
	-- slab; the bloom has burnt it off
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") and roleOf(d) == "moss" then
			d:Destroy()
		end
	end
	local base = m:GetPivot().Position
	local _, size = m:GetBoundingBox()
	local reach = math.max(size.X, size.Z) / 2
	local kindAttr = m:GetAttribute("PropKind")
	local list = parts(m)
	if stage == Hallow.TURNING then
		-- gold on the side that faces the heart, crystals creeping up from the ground on that side
		local toHeart = flat(f.heart - base)
		local dir = if toHeart.Magnitude > 1e-3 then toHeart.Unit else Vector3.xAxis
		for i, p in list do
			if flat(p.Position - base):Dot(dir) > 0.6 then
				gild(p, i)
			end
		end
		-- a gold skin over the crown's heart side (rev 143: not on a stone, where it read as a flat slab)
		local cover = largest(m, "leaf")
		if cover then
			skin(m, cover, dir, Hallow.LEAVES[2])
		end
		local trunk = m:FindFirstChild("Trunk")
		if TREES[kind] and trunk and trunk:IsA("Part") then
			trunkVein(m, trunk, dir)
		end
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local k = math.clamp(size.Y / 8, 0.6, 1.3)
		local n = rng:NextInteger(2, 3)
		for j = 1, n do
			local at = base
				+ dir * (math.min(reach, 4) * 0.55 + 0.4 + rng:NextNumber() * 0.8)
				+ side * ((j - (n + 1) / 2) * 1.3 + (rng:NextNumber() - 0.5) * 0.8)
			shard(
				m,
				`BloomShard{j}`,
				at,
				-dir,
				(1.8 + rng:NextNumber() * 1.8) * k,
				(0.6 + rng:NextNumber() * 0.4) * k,
				12 + rng:NextNumber() * 14,
				Hallow.CRYSTALS[(j + 1) % 3 + 1],
				j == 1
			)
		end
		if type(kindAttr) == "string" then
			m:SetAttribute("PropKind", `{kindAttr}Turning`)
		end
		return
	end
	-- wholly transformed: gilded bark, crystal leaves, ember berries; crystal points through a tree's crown
	-- (rev 143: no circlet); crystals out of a stone, stump, log or shrub
	local low = LOW_WOOD[kind] == true
	for i, p in list do
		gild(p, i, low)
	end
	local crown = if TREES[kind] then largest(m, "leaf") else nil
	if crown then
		local tops = lumpTops(list)
		if #tops == 0 then
			tops = { crown }
		end
		-- the crown's centre: the middle of its lumps
		local centre = Vector3.zero
		for _, t in tops do
			centre += t.Position
		end
		crest(m, tops, centre / #tops, rng)
		-- three roots flare out of the snow instead of the square foot (review round 2: a pale foot read
		-- as a base plate): each runs from inside the trunk, dipping 20 degrees, its outer end in the snow
		local root = m:FindFirstChild("Root")
		local trunk = m:FindFirstChild("Trunk")
		if root and trunk and trunk:IsA("BasePart") then
			root:Destroy()
			local k = trunk.Size.X / 1.9
			local foot = Vector3.new(trunk.Position.X, base.Y, trunk.Position.Z)
			local a0 = rng:NextNumber() * math.pi * 2
			for j = 1, 3 do
				local ra = a0 + j * 2.1 + (rng:NextNumber() - 0.5) * 0.6
				local out = Vector3.new(math.cos(ra), 0, math.sin(ra))
				Kit.part(
					m,
					`RootFlare{j}`,
					Vector3.new(1.8, 1, 0.8) * k,
					CFrame.new(foot + out * (trunk.Size.X * 0.45) + Vector3.new(0, 0.25 * k, 0))
						* CFrame.Angles(0, math.atan2(-out.Z, out.X), 0)
						* CFrame.Angles(0, 0, -math.rad(20)),
					shade(Hallow.BARK, 0.92),
					{}
				)
			end
		end
		local a = rng:NextNumber() * math.pi * 2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		shard(
			m,
			"BloomShard1",
			base + out * 1.1,
			out,
			(2.4 + rng:NextNumber() * 1.4) * math.clamp(size.Y / 12, 0.8, 1.4),
			0.9,
			22,
			Hallow.ROSE,
			true
		)
		if moteRoom(f, base) then
			table.insert(f.motes, base)
			Hallow.motes(crown, 2)
		end
	else
		-- a stone, stump, log or shrub: two or three prisms out of its top. Heights and widths are the
		-- parts' world extents: a squared cylinder keeps the cylinder's turn (its X axis up), so its own
		-- Size.Y is not its height (2026-12-09: shards stood 2.6 studs over a stump's cap)
		local top: BasePart? = nil
		local topY = -math.huge
		local across = 0
		for _, p in list do
			local cf, sz = p.CFrame, p.Size
			local rx, uy, lz = math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(cf.LookVector.Y)
			local y = p.Position.Y + (rx * sz.X + uy * sz.Y + lz * sz.Z) / 2
			-- the narrower of its two sizes across the axis nearest the vertical
			local w = if rx >= uy and rx >= lz
				then math.min(sz.Y, sz.Z)
				elseif uy >= lz then math.min(sz.X, sz.Z)
				else math.min(sz.X, sz.Y)
			if roleOf(p) ~= "bloom" and y > topY and w >= 1 then
				top, topY, across = p, y, w
			end
		end
		if top then
			local t = top :: BasePart
			local n = rng:NextInteger(2, 3)
			local a = rng:NextNumber() * math.pi * 2
			local k = math.clamp(across / 3, 0.5, 1.2)
			for j = 1, n do
				a += 1.5 + rng:NextNumber() * 1.2
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				local foot = Vector3.new(t.Position.X, topY, t.Position.Z) + out * across * 0.22
				shard(
					m,
					`BloomShard{j}`,
					foot,
					out,
					(1.6 + rng:NextNumber() * 1.6) * k,
					(0.55 + rng:NextNumber() * 0.3) * k,
					10 + rng:NextNumber() * 22,
					Hallow.CRYSTALS[j],
					j == 1
				)
			end
		end
	end
	if type(kindAttr) == "string" then
		m:SetAttribute("PropKind", `{kindAttr}Hallowed`)
	end
end

-- ---------------------------------------------------------------------------------------------------
-- Rev 147: the crater of the star-core (owner 2026-12-08: "remove the monument in part 1; in its place a
-- crater of something that started the spread of divinity in this land ... the tree is already a
-- consequence"). The heart tree is gone: the zone's one giant tree stands in the Heartwood (part 2).
-- The crater's geometry is shared here so the landmark (world/Landmarks) and the bloom's veins agree.
-- Landmark frame: +x towards the zone path (mirrored with the landmark's side), +z towards the entry.

Hallow.CRATER = {
	CENTRE = Vector2.new(-10, -12), -- the bowl's centre (landmark frame x, z)
	TRAVEL = Vector2.new(-0.6, -0.8), -- the way the core came in: from uprange (the path's side) to the far rim
	HALF = Vector2.new(38, 33), -- half length along TRAVEL, half width across (a lopsided 76 x 66 bowl)
	-- owner 2026-12-09 (the furrow is gone: "asteroids don't really have" a tail): Lantern 4 stands this far
	-- uprange of the rim's middle (HALF.X), in the ejecta's forbidden zone, where the furrow's head was
	UPRANGE = 70,
	-- the star-core rests this far past the centre along TRAVEL (rev 153 round 2: 2 hid most of the pool under
	-- the core; past the middle, the open melt lies before it, on the uprange side)
	CORE = 5,
}

export type CraterFrame = {
	centre: Vector3, -- world, y 0
	travel: Vector3, -- world unit: the core's heading (towards the far rim)
	across: Vector3, -- world unit, travel turned a quarter towards the path side
	half: Vector2,
	ux: number, -- +1 when the landmark frame's +x is world +x
}

-- The crater's frame in the world for the landmark at `heart`, the zone centred on `origin` (the
-- landmark stands on the side away from the path, so the frame mirrors with it).
function Hallow.craterFrame(heart: Vector3, origin: Vector3): CraterFrame
	local C = Hallow.CRATER
	local ux = if heart.X < origin.X then 1 else -1
	local t = Vector3.new(C.TRAVEL.X * ux, 0, C.TRAVEL.Y).Unit
	local n = Vector3.new(-C.TRAVEL.Y * ux, 0, C.TRAVEL.X).Unit
	return {
		centre = Vector3.new(heart.X + C.CENTRE.X * ux, 0, heart.Z + C.CENTRE.Y),
		travel = t,
		across = n,
		half = C.HALF,
		ux = ux,
	}
end

-- A point of the crater frame: `u` studs along the travel, `v` across (world, y 0).
function Hallow.craterPoint(cf: CraterFrame, u: number, v: number): Vector3
	return cf.centre + cf.travel * u + cf.across * v
end

-- The bowl's rim radius (studs from the centre) at angle `phi` from the travel direction.
function Hallow.rimRadius(phi: number): number
	local h = Hallow.CRATER.HALF
	return 1 / math.sqrt((math.cos(phi) / h.X) ^ 2 + (math.sin(phi) / h.Y) ^ 2)
end

Hallow.EARTH = hex("#776756") -- rev 147: the torn-up earth of the crater and the floating chunks
Hallow.ROOT = hex("#5E4A39")

-- A chunk of earth torn out by the impact and lifted by the bloom: a block of earth on a narrower rock
-- underside and a thin snow cap. Built at `cf` (its top's centre, turned), `s` studs across. Returns its
-- parts (the caller makes them float and bob). Spec rev 153: no stub under the rock and no hanging roots
-- (review round 1: the dark rod under each chunk read as a glitch).
function Hallow.earthChunk(parent: Instance, name: string, cf: CFrame, s: number, rng: Random): { BasePart }
	local out: { BasePart } = {}
	table.insert(
		out,
		Kit.part(
			parent,
			`{name}Earth`,
			Vector3.new(s, s * 0.42, s * 0.82),
			cf * CFrame.new(0, -s * 0.21, 0),
			shade(Hallow.EARTH, 0.95 + rng:NextNumber() * 0.1),
			{ material = M.Rock }
		)
	)
	-- the underside tapers: a smaller rock turned against the body
	table.insert(
		out,
		Kit.part(
			parent,
			`{name}Rock`,
			Vector3.new(s * 0.66, s * 0.4, s * 0.58),
			cf * CFrame.new(s * 0.06, -s * 0.52, -s * 0.04) * CFrame.Angles(0, math.rad(23), math.rad(6)),
			shade(Hallow.ROCK, 0.9),
			{ material = M.Rock }
		)
	)
	-- the snow cap, inset from the body's edges and a little thicker than a frost sheet
	table.insert(
		out,
		Kit.part(
			parent,
			`{name}Snow`,
			Vector3.new(s - 0.7, 0.5, s * 0.82 - 0.7),
			cf * CFrame.new(0, 0.2, 0),
			hex("#F3F6FA"),
			{ material = M.Snow }
		)
	)
	return out
end

-- ---------------------------------------------------------------------------------------------------
-- Pockets of the untouched woodland

export type PocketOptions = {
	origin: Vector3,
	hx: number,
	hz: number,
	radius: number, -- the landmark's footprint radius
	crater: Vector3?, -- the crater's centre (y 0), where the zone has one: pockets keep POCKET_CRATER_EDGE off it
	avoid: (p: Vector3, r: number) -> boolean,
	-- true where no decor may stand (the zone's rule: path, block clearings, gates, sightline)
	blocked: (p: Vector3) -> boolean,
}

-- Share of a disc (r * 0.65 round `c`, a fixed pattern of 13 points) where decor may stand.
local function openShare(c: Vector3, r: number, blocked: (Vector3) -> boolean): number
	local free = if blocked(c) then 0 else 1
	for i = 1, 12 do
		local a = i * 2.4
		local d = r * (if i % 2 == 0 then 0.35 else 0.65)
		if not blocked(c + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)) then
			free += 1
		end
	end
	return free / 13
end

-- Picks up to one pocket per depth band (Hallow.POCKET_BANDS) well clear of the heart and of each
-- other, where most of the disc is open ground for its woodland (Biome keeps the centres and radii as
-- attributes HallowPocket<k>, HallowPocketR<k>). Rev 143 (owner: too little of the normal zone): four
-- bands (two overlap by the entry, so two pockets can stand either side of the path there) and larger
-- pockets, 27-37 studs across the radius.
function Hallow.pickPockets(f: Field, rng: Random, o: PocketOptions)
	f.area = { origin = o.origin, hx = o.hx, hz = o.hz }
	for _, band in Hallow.POCKET_BANDS do
		for _ = 1, 240 do
			local t = band[1] + rng:NextNumber() * (band[2] - band[1])
			local r = Hallow.POCKET_R[1] + rng:NextNumber() * (Hallow.POCKET_R[2] - Hallow.POCKET_R[1])
			local p = Vector3.new(
				o.origin.X + (rng:NextNumber() * 2 - 1) * (o.hx - r * 0.5 - 16),
				0,
				o.origin.Z + o.hz - t * 2 * o.hz
			)
			local ok = flatDist(p, f.heart) >= o.radius + r + 14
				and (o.crater == nil or flatDist(p, o.crater) - r >= Hallow.POCKET_CRATER_EDGE)
				and not o.avoid(p, r)
				and openShare(p, r, o.blocked) >= Hallow.POCKET_OPEN
			for _, q in f.pockets do
				if flatDist(p, q.c) < r + q.r + Hallow.POCKET_GAP then
					ok = false
				end
			end
			if ok then
				table.insert(f.pockets, { c = p, r = r })
				break
			end
		end
	end
end

-- the surviving woodland: trees of three species, undergrowth (rev 143: more kinds, no drifts or plain
-- flowers: snowdrops), the frontier's props (they turn: the border band)
local WOOD_TREES = { "willow", "rowan", "fir", "rowan", "fir", "willow", "fir", "rowan" }
local WOOD_SMALLS = {
	"juniper",
	"boulder",
	"stump",
	"juniper",
	"log",
	"snowdrop",
	"boulder",
	"juniper",
	"snowdrop",
	"stump",
	"log",
}
local FRONT_KINDS = { "rowan", "boulder", "willow", "juniper", "boulder", "fir" }
-- footprint radius at scale 1 (studs; Scenery.RADIUS's values, which this module cannot require)
local WOOD_R: { [string]: number } = {
	willow = 5,
	rowan = 4,
	fir = 3.5,
	juniper = 2.5,
	boulder = 3,
	stump = 1.6,
	log = 3.6,
	snowdrop = 2.2,
	crystalSprout = 1.5,
	frozenPond = 13,
}

-- A surviving pocket's own woodland (rev 143: dense, the zone's "before"): a small frozen pond in the
-- open middle of a large pocket (only its spot when `f.noPonds`, owner 2026-12-09), trees of three
-- species and several sizes, undergrowth (junipers, mossy boulders, stumps, fallen logs, snowdrops), then the frontier: props in the border band that the bloom
-- has half turned (crystals creeping up their heart side) and crystal sprouts creeping in. `blocked` is
-- the zone's decor rule; nothing stands within 14 studs of a wall.
function Hallow.pocketWoods(
	dressing: Instance,
	f: Field,
	rng: Random,
	place: (
		kind: string,
		parent: Instance,
		name: string,
		pos: Vector3,
		yaw: number,
		s: number
	) -> Model,
	blocked: (Vector3) -> boolean
)
	-- decor already standing in the pockets keeps its room (as a 3-stud disc)
	local discs: { { p: Vector3, r: number, pond: boolean? } } = {}
	for _, d in dressing:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil then
			table.insert(discs, { p = d:GetPivot().Position, r = 3 })
		end
	end
	local area = f.area
	local function inside(p: Vector3): boolean
		return area == nil
			or (
				math.abs(p.X - area.origin.X) < area.hx - Hallow.WALL_KEEP
				and math.abs(p.Z - area.origin.Z) < area.hz - Hallow.WALL_KEEP
			)
	end
	for k, q in f.pockets do
		local folder = Kit.folder(dressing, `Pocket{k}`)
		-- `squeeze`: share of the two footprints' radii that must lie between their centres (trees in a
		-- wood stand close, their crowns touching)
		local function try(
			kind: string,
			name: string,
			r0: number,
			r1: number,
			s0: number,
			s1: number,
			squeeze: number
		): boolean
			for _ = 1, 30 do
				local a = rng:NextNumber() * math.pi * 2
				local d = r0 + rng:NextNumber() * (r1 - r0)
				local p = q.c + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
				local s = s0 + rng:NextNumber() * (s1 - s0)
				local r = (WOOD_R[kind] or 2) * s
				local ok = inside(p) and not blocked(p)
				if ok then
					for _, o in discs do
						-- a pond keeps its whole rim free (visual review: trees stood on the ice)
						if flatDist(p, o.p) < (r + o.r) * (if o.pond then 1.1 else squeeze) then
							ok = false
							break
						end
					end
				end
				if ok then
					table.insert(discs, { p = p, r = r })
					place(kind, folder, name, p, rng:NextNumber() * math.pi * 2, s)
					return true
				end
			end
			return false
		end
		-- a small frozen pond in the open middle (every large pocket, half of the others); the rim must be
		-- clear of the path and the block clearings too
		if q.r >= 31 or rng:NextNumber() < 0.5 then
			for _ = 1, 12 do
				local a = rng:NextNumber() * math.pi * 2
				local c = q.c + Vector3.new(math.cos(a), 0, math.sin(a)) * q.r * 0.3 * rng:NextNumber()
				local clear = inside(c) and not blocked(c)
				for j = 1, 6 do
					local ra = j * 1.05
					if blocked(c + Vector3.new(math.cos(ra), 0, math.sin(ra)) * 8) then
						clear = false
					end
				end
				if clear then
					local s = 0.5 + rng:NextNumber() * 0.12
					table.insert(discs, { p = c, r = WOOD_R.frozenPond * s, pond = true })
					if f.noPonds then
						-- owner 2026-12-09: no small ponds. The pond is built off the world for its draws (the
						-- pocket's trees keep their places) and its spot is left to the zone builder
						table.insert(f.spots, { c = c, r = WOOD_R.frozenPond * s })
						local holder = Instance.new("Folder")
						place("frozenPond", holder, "Pond", c, rng:NextNumber() * math.pi, s)
						holder:Destroy()
					else
						table.insert(f.ponds, { c = c, r = WOOD_R.frozenPond * s })
						place("frozenPond", folder, "Pond", c, rng:NextNumber() * math.pi, s)
					end
					break
				end
			end
		end
		local trees = math.clamp(math.floor(q.r * q.r / 95), 6, 13)
		for i = 1, trees do
			-- several sizes: young trees to old ones
			local s0 = if i % 3 == 0 then 0.7 else 0.95
			try(WOOD_TREES[rng:NextInteger(1, #WOOD_TREES)], `Tree{i}`, 0, q.r * 0.85, s0, s0 + 0.45, 0.75)
		end
		local smalls = math.clamp(math.floor(q.r * q.r / 55), 10, 22)
		for i = 1, smalls do
			try(WOOD_SMALLS[rng:NextInteger(1, #WOOD_SMALLS)], `Under{i}`, 0, q.r * 0.92, 0.75, 1.2, 0.9)
		end
		-- the frontier: half-turned props in the border band, crystals creeping in from the bloom
		for i = 1, rng:NextInteger(3, 5) do
			try(FRONT_KINDS[rng:NextInteger(1, #FRONT_KINDS)], `Border{i}`, q.r + 1, q.r + 9, 0.85, 1.25, 0.85)
		end
		for i = 1, rng:NextInteger(2, 4) do
			try("crystalSprout", `Front{i}`, q.r + 2, q.r + 10, 0.9, 1.4, 1)
		end
	end
end

-- ---------------------------------------------------------------------------------------------------
-- The ground: thaw patches recoloured by the bloom, gold-pearl ground round the heart and along the
-- veins, moss in the pockets, and the veins themselves.

export type GroundContext = {
	patches: Instance,
	ground: Instance,
	-- the zone's organic patch (Biome: overlapping discs at their own levels)
	blob: (
		name: string,
		q: Vector3,
		base: number,
		color: Color3,
		mat: Enum.Material,
		above: boolean,
		rng: Random
	) -> (),
	origin: Vector3,
	hx: number,
	hz: number,
	radius: number,
	-- true where nothing may lie on the ground (`r`: how far round `p`): the ember pit, the gates
	avoid: (p: Vector3, r: number) -> boolean,
	-- true within `d` studs of the zone path
	nearPath: (p: Vector3, d: number) -> boolean,
	pathHalf: number, -- half the path's width
}

function Hallow.ground(f: Field, rng: Random, ctx: GroundContext)
	local o, hx, hz = ctx.origin, ctx.hx, ctx.hz
	local function inside(p: Vector3, margin: number): boolean
		return math.abs(p.X - o.X) < hx - margin and math.abs(p.Z - o.Z) < hz - margin
	end
	-- 1. gold ground: a few patches near the heart, only where the bloom is whole, off the path; smooth
	-- (a textured gold read as sand, review round 1)
	local made = 0
	for i = 1, 60 do
		if made >= Hallow.BLOBS then
			break
		end
		local a = rng:NextNumber() * math.pi * 2
		local dist = ctx.radius * 0.75 + rng:NextNumber() ^ 1.3 * 150
		local p = f.heart + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		local base = 10 + rng:NextNumber() * 8
		if
			inside(p, 18)
			and Hallow.level(f, p) >= Hallow.HALLOW_AT
			and not ctx.avoid(p, base * 0.7)
			and not ctx.nearPath(p, base * 1.1 + ctx.pathHalf + Hallow.GOLD_PATH_GAP) -- its discs spread to 1.1 base
		then
			made += 1
			ctx.blob(`Bloom{i}`, p, base, Hallow.GROUND.hallowed, M.Snow, false, rng)
		end
	end
	-- 2. moss in the pockets (the woodland floor showing through the snow; rev 143: three patches)
	for k, q in f.pockets do
		for j = 1, 3 do
			local a = rng:NextNumber() * math.pi * 2
			local p = q.c + Vector3.new(math.cos(a), 0, math.sin(a)) * q.r * (0.15 + rng:NextNumber() * 0.35)
			local base = q.r * (0.55 + rng:NextNumber() * 0.25)
			-- rev 143: the moss stops a stud short of a pond's rim (visual review: it covered the ice)
			for _, pond in f.ponds do
				base = math.min(base, (flatDist(p, pond.c) - pond.r - 1) / 1.1)
			end
			if base >= 4 and inside(p, 18) and not ctx.avoid(p, base * 0.7) then
				ctx.blob(`Moss{k}_{j}`, p, base, Hallow.MOSS[1], M.Grass, false, rng)
				if j == 1 then
					ctx.blob(`MossPatch{k}`, p, base * 0.45, Hallow.MOSS[2], M.Grass, true, rng)
				end
			end
		end
		-- rev 143, the frontier on the ground: pale bloom patches creeping up to the pocket's edge
		local a0 = rng:NextNumber() * math.pi * 2
		for j = 1, 4 do
			a0 += 1.2 + rng:NextNumber() * 0.9
			local p = q.c + Vector3.new(math.cos(a0), 0, math.sin(a0)) * (q.r + 4 + rng:NextNumber() * 5)
			local base = 6 + rng:NextNumber() * 5
			if
				inside(p, 18)
				and not ctx.avoid(p, base * 0.7)
				and not ctx.nearPath(p, base * 1.1 + ctx.pathHalf + Hallow.GOLD_PATH_GAP)
			then
				ctx.blob(`Front{k}_{j}`, p, base, Hallow.GROUND.turning, M.Snow, false, rng)
			end
		end
	end
	-- 3. every patch in its stage's tones: the zone's thaw patches take the bloom's colour where they lie (by
	-- the path a hallowed one keeps the turning tones, GOLD_PATH_GAP), the gold ground is hallowed, the
	-- frontier turning and the moss green. A patch reads its centre and reach (every cell of it the same
	-- stage) and each cell keeps its tone.
	for _, d in ctx.patches:GetChildren() do
		if d:IsA("BasePart") then
			local at = d:GetAttribute("BlobAt")
			local reach = d:GetAttribute("BlobR")
			local q = if typeof(at) == "Vector3" then at else d.Position
			local r = if type(reach) == "number" then reach else d.Size.Z / 2
			local tone = d:GetAttribute("Tone")
			local t = if type(tone) == "number" then math.clamp(math.floor(tone), 1, 3) else 2
			local kind = "moss"
			if string.find(d.Name, "^Bloom") then
				kind = "hallowed"
			elseif string.find(d.Name, "^Front") then
				kind = "turning"
			elseif not string.find(d.Name, "^Moss") then
				local stage = Hallow.stage(f, q)
				local byPath = ctx.nearPath(q, r + ctx.pathHalf + Hallow.GOLD_PATH_GAP)
				if stage == Hallow.HALLOWED and not byPath then
					kind = "hallowed"
				elseif stage == Hallow.TURNING or stage == Hallow.HALLOWED then
					kind = "turning"
				end
			end
			if kind == "moss" then
				local second = string.find(d.Name, "^Patch") ~= nil or string.find(d.Name, "^MossPatch") ~= nil
				local own = if second then Hallow.MOSS[2] else Hallow.MOSS[1]
				d.Color = if t == 1 then own:Lerp(Color3.new(1, 1, 1), 0.15) elseif t == 3 then shade(own, 0.9) else own
				d.Material = M.Grass
			else
				d.Color = Hallow.GROUND_TONES[kind][t]
				d.Material = M.Snow
				d.MaterialVariant = Hallow.GROUND_VARIANT
			end
			d:SetAttribute("Ground", kind)
		end
	end
end

return Hallow
