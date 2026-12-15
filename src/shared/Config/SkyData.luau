--!strict
-- Blocky sky. Owner 2026-12-04, in order: "А от квадратні хмари і сонце - це та, я це хочу бачити"
-- (design/owner-input/2026-12-04-blocky-style.md); "Хмари мають менші, вище і мати різні форми. Не просто з
-- одного квадратів."; "НІЧОГО НЕ МАЄ БУТИ СИМЕТРИЧНО. У смар [хмар] теж прибери симетрію"; "І полярне сяйво
-- має бути вижче хмар, які теж мають бути високо" (design/owner-input/2026-12-04-aurora-owner-design.md).
-- Owner 2026-12-04 night (design/owner-input/2026-12-04-clouds-one-layer.md): "хмари мають бути з 1 шару, не
-- з 2-3. І рухатись повільно. і мати прозорість 75%", then "І може чуть чуть нижче їх".
-- Owner 2026-12-04 night, on a screenshot of overlapping slabs (design/owner-input/2026-12-04-clouds-one-layer.md):
-- "воно все має бути одним слоєм. Ні зверху ні знизу. Секції хмар - квадрати одного розміру. Хмара може
-- складатись з кількох секцій ... від 3 секцій до 15 ... Секції НЕ ПЕРЕСІКАЮТЬСЯ, і НЕ НАКЛАДАЮТЬСЯ одна на
-- одну. І секції не мають розташовуватись симетрично", then "Квадратики секції мають мати заокруглені краї
-- там, де вони не з'єднуються з іншими секціями (тобто там де виступають назовні)".
-- Then, on a screenshot of thin sheets (gate 9: the haze washed SurfaceGui sheets out): "щоб розташування
-- секцій хмар не було незбалансованим. І добав їм глибини по висоті".
-- So every cloud is ONE layer (one block of height, nothing stacked above or below) made of 3-15 equal
-- square sections, edge to edge on one grid, never overlapping, in a compact balanced outline (no thin
-- arms, mass round its middle) with no mirror or turn symmetry and no two clouds alike; every corner that
-- sticks out (no section on either side of it) is rounded, top to bottom. Each cloud is ONE closed mesh
-- (EditableMesh, Neon, 75 % visible): no faces inside it, so the transparency is even and no layers show;
-- if the engine refuses editable meshes (a published game without "Enable Mesh / Image APIs") it falls
-- back to non-overlapping Neon blocks with square corners. Clouds
-- are scattered at random and evenly (no clumps); they hang in the world and drift slowly with the wind,
-- wrapping round a square field centred on the camera, fading out before its edge. White by day, grey-blue
-- at night; the weather sets how many show and their tint (Config/WeatherData `clouds`, `cloudTint`,
-- `nightCloudTint`). They replace the engine's Clouds (REPLACE_CLOUDS). Layout rules: Logic/SkyLogic;
-- checks: tests/Sky.spec.luau; client: Effects/SkyClouds.
-- Owner 2026-12-05 (design/owner-input/2026-12-05-clouds.md, spec rev 108): more variation in height ("частина
-- вище, частина нижче"), a speed per layer (near faster, far slower: parallax), a size mix (60 % medium,
-- 25 % small, 15 % massive) and a very light grey-blue underside. So the clouds hang in two LAYERS, each its
-- own even scatter with its own wind speed; every cloud is still one flat block of THICK; a cloud's size class
-- sets its number of sections and the side of its (equal) squares; the underside is toned grey-blue (TONE).

local HeartwoodLayout = require(script.Parent.Parent.HeartwoodLayout)

local hex = Color3.fromHex

local SkyData = {}

-- A tall landmark the sky keeps clear of: an upright cylinder in world space (centre's XZ, radius, and the
-- band of world heights from `bottom` to `top`, studs).
export type Volume = { id: string, centre: Vector3, radius: number, bottom: number, top: number }

SkyData.REPLACE_CLOUDS = true -- the engine's Terrain Clouds stay off while the clouds are in the sky
SkyData.SEED = 41204
-- Cached draw counts for rejected outlines at this seed. One draw per section.
-- Skip their grid searches on mobile. Sky.spec compares the full generator on every change.
SkyData.SHAPE_SKIPS = {
	0,
	28,
	0,
	3,
	55,
	0,
	8,
	135,
	25,
	0,
	14,
	11,
	15,
	30,
	9,
	36,
	36,
	17,
	8,
	0,
	127,
	88,
	38,
	27,
	164,
	34,
	37,
	131,
	0,
	176,
	442,
	394,
	263,
	2217,
	403,
	39,
	233,
	11,
	672,
	467,
	40,
	0,
	390,
	495,
	62,
	113,
	100,
	32,
	230,
	178,
	20,
	265,
	0,
	43,
	283,
	474,
	32,
	202,
	1263,
	52,
	297,
	1016,
	63,
	0,
	31,
	53,
	1548,
	272,
}
-- Layers, near (low) to far (high). `altitude`: the band of underside heights above the camera, studs (each
-- cloud its own, at random); `speed`: its wind, studs per second (one direction, WIND); `count`: its clouds.
-- One layer at 370 before rev 108 (was 440: "чуть чуть нижче"); now 340-432: the near third under that height
-- and faster, the far two thirds over it and slower ("ближні ... швидше, дальні — повільніше"), all under the
-- old 440 and from 340 (rev 83: "хмари, які теж мають бути високо"). The aurora's far ring
-- (AuroraData.FAR.LOW_ALT) stays 60 studs over the highest cloud top. The bands keep 10 studs of air between
-- a near cloud's top and a far cloud's underside, so clouds passing over one another never touch.
-- Two layers, a third and two thirds (sweeps in design/DECISIONS.md rev 108): layers at different speeds
-- slide over one another, so the whole sky is only as even as their overlay; one main layer keeps it the
-- most even (mean Clark-Evans about 1.21 over moments, against 1.16 for two halves and 1.07 for three
-- thirds; one layer, rev 88, was 1.6 but cannot drift at two speeds).
SkyData.LAYERS = {
	{ altitude = { 340, 364 }, speed = 3.6, base = 12, count = 33 },
	{ altitude = { 386, 432 }, speed = 2.7, base = 25, count = 35 },
}
SkyData.SECTION = 36 -- a medium cloud's section side, studs (every section of one cloud the same square)
SkyData.SECTIONS = { 3, 15 } -- sections per cloud (owner: small from 3, large to 15)
-- Size classes (owner 2026-12-05: "60% середні, 25% маленькі, 15% більші масивні"): a share of the clouds,
-- their sections (within the owner's 3-15) and their squares' side as a share of SECTION. The k-th cloud of
-- a layer takes its class from a seeded round robin (Logic/SkyLogic `classes`), so every layer and every
-- weather share (a prefix of each layer) keeps the mix. A small cloud is mostly a cloud of smaller squares,
-- not of fewer: no two clouds may share an outline, and few outlines are balanced and asymmetric at low
-- counts (1 each of 3, 4, 5 and 6 sections, 4 of 7, 7 of 8, 20 of 9, 23 of 10, 133 of 11 within MAX_SPAN).
SkyData.SIZES = {
	{ id = "small", share = 0.25, sections = { 3, 9 }, scale = 0.7 },
	{ id = "medium", share = 0.6, sections = { 7, 11 }, scale = 1 },
	{ id = "large", share = 0.15, sections = { 11, 15 }, scale = 1.35 },
}
SkyData.THICK = 12 -- the cloud's depth, studs (owner: "добав їм глибини по висоті"), the same for every size
SkyData.MAX_SPAN = 5 -- a cloud's outline fits in this many sections each way
-- balance (owner: "не незбалансованим"): the outline's sides differ by at most one section, it fills at least
-- FILL of its box (from 5 sections), its sections' mean sits within OFF_CENTRE of the box's side from the
-- middle, at most one section hangs on by one side (two below 6 sections), no two sections touch only at a
-- corner, and no hole
SkyData.FILL = 0.55
SkyData.OFF_CENTRE = 0.15
SkyData.CORNER = 1 / 3 -- a rounded corner's radius, as a share of the section's side
SkyData.ARC = 3 -- straight steps per rounded corner
-- Face tones (vertex colour x the cloud colour), so the depth reads on self-lit Neon (gate 11: one colour
-- on every face read as flat cut-outs). Until rev 108 the underside the player mostly sees was a flat grey
-- 0.88 and the top and walls white, so each wall showed as a lighter rim (gate 12: 0.94 / 0.8 read but
-- dimmed the sky to +73 near by day, +19..29 at night; 1 / 0.88 kept the rim and gave +129 near). Owner
-- 2026-12-05: "дуже легкий сірувато-блакитний відтінок знизу або м'яке затінення". Now the underside is a
-- very light grey-blue, deepest at the cloud's middle (`core`, about where a real cloud is thickest) and
-- lighter towards its outline (`rim`, straight with the distance from the middle); each wall runs soft from
-- the underside's tone at its foot to the white `top` at its crown. The core keeps about the old 0.88
-- brightness (luma 0.86), the rim is brighter (0.94), so the cloud stays bright; under the warm day colour
-- (#FFF4E0) the core still reads a touch blue.
SkyData.TONE = {
	top = Color3.new(1, 1, 1),
	rim = Color3.new(0.9, 0.94, 1),
	core = Color3.new(0.8, 0.86, 1),
}
SkyData.TRANSPARENCY = 0.25 -- "прозорість 75%" read as 75 % visible, like the aurora (one value to flip)

-- Owner 2026-12-05 (translated): "For some reason your clouds spawn in clusters, not randomly. Fix it."
-- (design/DECISIONS.md rev 88): the clouds are scattered at random and evenly over the whole wrap square,
-- one spot per cloud, no clumps (the decor clump rule is for ground decor, not the sky). Every weather
-- share shows an even part. If a change here fails the Sky.spec spread test, try another SEED.
SkyData.COUNT = SkyData.LAYERS[1].count + SkyData.LAYERS[2].count
SkyData.FAIR_SHARE = 0.65 -- through Aurora, preserve both original layers exactly
SkyData.FADE_TIME = 0.8 -- seconds to roll an individual cloud in or out
SkyData.STORM_TRANSPARENCY = 0.03
-- Rev 108: each layer is its own even scatter, and its rank is the place in its own list, so a weather share
-- shows an even part of every layer. Layers drift at their own speeds, so their clouds slide over one another
-- (the parallax the owner asked for); no layout keeps the layers apart for all time, so the evenness rule
-- holds within a layer and the whole sky is checked at many moments (tests/Sky.spec).
-- The k-th cloud of a layer lands at a random spot at least SPACING x (field side) / sqrt(k) from every
-- earlier one of its layer, so the first k (what a weather showing that share draws) are spread for their
-- own number.
SkyData.SPACING = 0.5 -- share of the even spacing (field side / sqrt(k)); more: more even, less random
SkyData.PICK = 2 -- of this many free random spots the cloud takes the one farthest from the rest
SkyData.TRIES = 200 -- random spots tried at one spacing
SkyData.SHRINKS = 40 -- then the spacing shrinks by a tenth, at most this often
SkyData.GAP = 1 -- clouds' bounding squares in one layer keep at least this many SECTIONs apart

-- Slow drift: one wind direction for every client (server time), each layer at its own speed (LAYERS); the
-- field wraps round a square of side 2 x WRAP centred on the camera (a cloud leaves it far out in the haze
-- and comes back opposite).
SkyData.WIND = Vector3.new(0.82, 0, 0.57) -- direction (not along an axis)
SkyData.WRAP = 900 -- the haze hides clouds past about 700 studs (gate 7); the wrap edge is past that
-- self-lit colours (Neon), measured in gate 8 against the hazy sky (luma of cloud minus sky): by day a warm
-- white that renders neutral (+114 near, +79 mid; #EEF1F6 read blue-white); at night a grey-blue that
-- shows in Clear (+52 near; #3B4058 was invisible, +1). Aurora Night keeps its own dark navy
-- (WeatherData `nightCloudTint`): this colour glows white with bloom there.
SkyData.DAY = hex("#FFF4E0")
-- a cloud fades out between these shares of WRAP (horizontal distance from the camera), so the wrap never pops
SkyData.FADE = { 0.72, 0.95 }
-- the client draws a cloud's fade in this many even steps of its opacity (was 8 until 2026-12-10: a step of
-- 0.094 transparency; now 0.023, too small to read as a pop) and repaints a cloud only when its step changes
SkyData.FADE_STEPS = 32
SkyData.NIGHT = hex("#8E99BC") -- #7A84A3 / 0.88: the darker underside keeps its night +52 (gate 12)
SkyData.LOW_SHARE = 0.55 -- Low effects shows this share of the clouds the weather asks for
-- spec rev 143 (owner 2026-12-08: "remove the clouds from Sanctum"): no cloud hangs over these zones; a
-- cloud the wind carries towards one fades out over CLEAR_MARGIN studs before its edge reaches the zone
SkyData.CLEAR_ZONES = { "sanctum" }
SkyData.CLEAR_MARGIN = 120
-- Owner 2026-12-10 (on the Heartwood's giant tree): "А хмари щось крізь це дерево пролітають. Щоб і полярне
-- с'яйво такого не робило, бо буде некрасиво" (clouds fly through the tree; the aurora must not either). The
-- clouds hang 340-444 studs over the camera, so beside the tree (640 tall) they crossed its crown. The sky
-- keeps clear of these landmarks (world space, each one's own envelope; add an entry for another landmark
-- that reaches the cloud band). A cloud whose box comes within KEEP_CLEAR_MARGIN of one is gone, and it fades
-- back in over the next KEEP_CLEAR_FADE studs (Logic/SkyLogic.keepClear), so it fades out before it touches
-- and never pops; clouds farther away are untouched. An aurora pillar that would stand in a landmark, or
-- show in front of it from the camera, fades out the same way (Logic/AuroraLogic.keepClear). Checks:
-- tests/SkyKeepClear.spec.
SkyData.KEEP_CLEAR = {
	{
		id = "heartwoodTree",
		centre = HeartwoodLayout.TREE,
		radius = HeartwoodLayout.TREE_REACH,
		bottom = HeartwoodLayout.TREE.Y,
		top = HeartwoodLayout.TREE.Y + HeartwoodLayout.TREE_TOP,
	},
} :: { Volume }
SkyData.KEEP_CLEAR_MARGIN = 16 -- studs of air round a landmark's envelope that no visible cloud or pillar enters
SkyData.KEEP_CLEAR_FADE = 90 -- studs past that margin over which a cloud or pillar fades back in

SkyData.MAX_TRIS = 16000 -- whole set at full storm strength, one mesh per cloud
-- Limit peak editable vertices and the sum of projected areas (section area / altitude squared).
SkyData.BASE_BUDGET = { tris = 10572, verts = 400, cover = 3.52 }
SkyData.BUDGET = { tris = 16000, verts = 400, cover = 6.8 }

-- Square sun and moon (owner 2026-12-04: "квадратні хмари і сонце"; the moon follows the sun's shape). The
-- engine draws them: the Sky's sun and moon textures become a plain white rectangle that ships with the
-- client, so each body is a square. Gate 7 measured why: the engine bodies are not fogged by the frosty
-- haze (Atmosphere Density 0.46), while parts 3000 studs out vanish in it and parts close enough to show
-- (800 studs or less) sit in front of the clouds and block the sun rays. The atmosphere's glow is the
-- halo. No moon spots (they would need an uploaded texture).
SkyData.REPLACE_BODIES = true
-- Owner 2026-12-04 night: "Сонце і місяць мають бути теж квадратні, пласкі, з заокругленими краями". The
-- texture is the client's filled white rounded square (32 px, corners rounded about 6 px; gate 9: the
-- button sprite ui/btn_white.png drew a hollow ring, its middle is black and the sky adds it).
SkyData.BODY_TEXTURE = "rbxasset://textures/ui/RoundedRect8px.png"
SkyData.BODY_FILL = 1 -- the share of the sprite the square fills
SkyData.SUN = { size = 5.5 } -- Sky.SunAngularSize: degrees across
SkyData.MOON = { size = 4.2 } -- Sky.MoonAngularSize
-- The engine draws them at full brightness in any weather, so thick air hides them: from this Atmosphere
-- density (blizzard 0.66; snowfall 0.54 and Clear 0.46 still show them).
SkyData.BODY_HIDE_DENSITY = 0.6

return SkyData
