--!strict
-- Biome look (GAME_SPEC §7 rev 2): material palette per biome, biome-specific props, themed prop
-- clusters placed where a player would expect them (path edges, wall feet, open ground, around the
-- landmark), and a backdrop outside the walls so no view ends in void. Placement is scattered with
-- gaps, varied facing and size, and checked by PlacementLint after every build.

local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Props = require(script.Parent.Props)
local Bounds = require(script.Parent.Bounds)
local Hallow = require(script.Parent.Hallow) -- spec rev 137: the Sanctuary's woodland and its bloom
local Biomes = require(game:GetService("ReplicatedStorage").Shared.Config.Biomes)

type Biome = Biomes.Biome

local Scenery = {}

local M = Enum.Material
local hex = Color3.fromHex
local block = Props.block
local frame = Props.frame
local finish = Props.finish
local shade = Props.shade

export type BiomeStyle = {
	groundMat: Enum.Material,
	ground2Mat: Enum.Material,
	pathMat: Enum.Material,
	path: Color3,
	wallMat: Enum.Material,
	capMat: Enum.Material,
	cap: Color3,
	wallHeight: number,
	backdrop: string,
	props: Props.Style,
	heroes: { string },
	smalls: { string },
	edge: { string },
	flowerColors: { Color3 },
	pathLamps: number?, -- lamps line the zone path this many studs apart (Biome, Walkways)
	pond: string?, -- the prop the pond slots take their draws for (Biome; "frozenPond" when not set)
}

Scenery.STYLE = {
	birch = {
		groundMat = M.Grass,
		ground2Mat = M.Grass,
		-- paths read as paths: the palette folds Ground into Grass, which made the zone path a green
		-- strip (owner review 2026-12-03); Cobblestone is the paths role, as on the lobby walks
		pathMat = M.Cobblestone,
		path = hex("#A07E57"),
		wallMat = M.Rock,
		capMat = M.Grass,
		cap = hex("#6E9E52"),
		wallHeight = 30,
		backdrop = "snowhills", -- the Great Freeze: snow beyond the walls (rev 10)
		props = { leaf = hex("#9DBE8C"), leaf2 = hex("#B6D2A8"), trunk = hex("#7A5233"), stone = hex("#9EA393") },
		heroes = { "birch", "birch", "tree", "logPile" },
		smalls = { "bush", "flowers", "rock", "stump", "log", "flowers" },
		edge = { "rock", "bush", "birch" },
		flowerColors = { hex("#F2D04E"), hex("#F08FB0"), hex("#FFFFFF"):Lerp(hex("#DDE8FF"), 0.5) },
	},
	amber = {
		groundMat = M.Sandstone,
		ground2Mat = M.Sand,
		pathMat = M.Pebble,
		path = hex("#B98552"),
		wallMat = M.Sandstone,
		capMat = M.Sandstone,
		cap = hex("#E3B26A"),
		wallHeight = 32,
		backdrop = "mesas",
		props = {
			stone = hex("#C08A52"),
			stoneMaterial = M.Sandstone,
			wood = hex("#B07A4A"),
			woodDark = hex("#5C3D28"),
			glow = hex("#FFC24A"),
		},
		-- zone fill audit (owner 2026-12-08, design/owner-input/2026-12-08-forge-anvils.md: the scaffolds
		-- "I don't even know what these are"): natural quarry ground in the open (boulders, wind-cut
		-- pillars, amber showing in the rock, prospectors' spoil heaps); the work props (derrick, crates,
		-- tools) stay in the landmark's yards, the scaffold, crate stacks and barrels are gone
		heroes = { "bigRock", "hoodoo", "amberOutcrop", "orePile" },
		smalls = { "rock", "amberShard", "rock", "drift", "rock" },
		edge = { "bigRock", "rock", "hoodoo" },
		flowerColors = { hex("#F5D26B") },
	},
	coral = {
		groundMat = M.Sand,
		ground2Mat = M.Sand,
		pathMat = M.Pebble,
		path = hex("#D6BE8C"),
		wallMat = M.Limestone,
		capMat = M.Limestone,
		cap = hex("#F2E6CC"),
		wallHeight = 24,
		backdrop = "sea",
		props = {
			stone = hex("#D9CBB0"),
			stoneMaterial = M.Limestone,
			leaf = hex("#5DAA5A"),
			leaf2 = hex("#7CC46A"),
			trunk = hex("#A77A4C"),
		},
		heroes = { "palm", "coral", "coral", "palm" },
		smalls = { "shell", "starfish", "rock", "coralSmall", "shell" },
		edge = { "rock", "coral", "palm" },
		flowerColors = { hex("#FF8A7A") },
	},
	pine = {
		groundMat = M.Grass,
		ground2Mat = M.Ground,
		-- stone path (Pebble folds into Rock): Ground folded into Grass and read as a grass strip, and
		-- Cobblestone would be a ninth material here (MAX_PER_AREA)
		pathMat = M.Pebble,
		path = hex("#7D6248"),
		wallMat = M.Rock,
		capMat = M.Grass,
		cap = hex("#4F7A4A"),
		wallHeight = 34,
		backdrop = "peaks",
		props = {
			leaf = hex("#2F5E46"),
			leaf2 = hex("#3F7656"),
			trunk = hex("#6A4A30"),
			stone = hex("#8A8F94"),
			stoneMaterial = M.Rock,
		},
		heroes = { "pine", "pine", "pine", "logPile" },
		smalls = { "rock", "stump", "log", "bush", "rock" },
		edge = { "pine", "rock", "pine" },
		flowerColors = { hex("#E8E2F2") },
	},
	forge = {
		groundMat = M.Basalt,
		ground2Mat = M.CrackedLava,
		pathMat = M.Slate,
		path = hex("#79463A"), -- iron oxide against the pale snow
		wallMat = M.Basalt,
		capMat = M.CorrodedMetal,
		cap = hex("#B86A35"),
		wallHeight = 34,
		backdrop = "volcano",
		props = {
			stone = hex("#3A3842"),
			stoneMaterial = M.Basalt,
			wood = hex("#6A4A38"),
			woodDark = hex("#2A2530"),
			glow = hex("#FF7A2E"),
		},
		-- zone fill audit (owner 2026-12-08: "why are there anvils everywhere"): volcanic ground in the
		-- open (spires, columnar basalt, lava pools, obsidian, trees burnt by an old eruption); the anvil
		-- stands only at the smithy (landmark) and in the lava nook (secret), barrels are gone
		heroes = { "spire", "basaltColumns", "lavaPool", "obsidian", "charredTree" },
		smalls = { "rock", "slag", "rock", "obsidianSmall", "drift" },
		edge = { "spire", "rock", "slag", "basaltColumns" },
		flowerColors = { hex("#FF7A2E") },
	},
	grotto = {
		groundMat = M.Ground,
		ground2Mat = M.Mud,
		pathMat = M.Pebble,
		path = hex("#7A6A96"),
		wallMat = M.Rock,
		capMat = M.Rock,
		cap = hex("#5B4A7A"),
		wallHeight = 38,
		backdrop = "shrooms",
		props = { stone = hex("#5A4E72"), stoneMaterial = M.Rock, glow = hex("#B98CFF") },
		heroes = { "mushroom", "mushroom", "crystal", "mushroom" },
		smalls = { "mushroomSmall", "crystalSmall", "rock", "mushroomSmall" },
		edge = { "mushroom", "rock", "crystal" },
		flowerColors = { hex("#E86FB3"), hex("#B88AF0") },
		-- the prop the zone's pond slots take their draws for (Biome; owner 2026-12-09: no small ponds, so
		-- it is not kept)
		pond = "grottoPond",
	},
	polar = {
		groundMat = M.Snow,
		ground2Mat = M.Snow, -- gentle snow tones instead of little blue glazed puddles
		pathMat = M.Slate,
		path = hex("#7F93AE"),
		wallMat = M.Glacier,
		capMat = M.Snow,
		cap = hex("#E4ECF6"),
		wallHeight = 32,
		backdrop = "glacier",
		props = {
			leaf = hex("#3F6A5A"),
			leaf2 = hex("#4D7C6A"),
			trunk = hex("#5E4632"),
			stone = hex("#8E9AAE"),
			stoneMaterial = M.Rock,
		},
		heroes = { "iceShard", "igloo", "snowPine", "iceShard" },
		smalls = { "drift", "rock", "iceShardSmall", "drift" },
		edge = { "snowPine", "drift", "iceShard" },
		flowerColors = { hex("#9CC8F0") },
	},
	-- spec rev 137 (owner 2026-12-08): a snowy woodland of its own (snow willows, rowans, junipers, mossy
	-- boulders) overtaken by the divine bloom spreading from the terraces (world/Hallow: each prop's
	-- stage comes from the bloom field; ice, drifts and flowers turn to crystal where it is whole)
	sanctum = {
		groundMat = M.Marble,
		ground2Mat = M.Marble,
		pathMat = M.CeramicTiles,
		-- owner 2026-12-09 (the gold ground spreads over the zone): a warm stone path, darker than the snow and
		-- the gold, so the way stays readable (it was pale cream tiles, #E8D9B0)
		path = hex("#B4A283"),
		wallMat = M.Marble,
		capMat = M.Foil,
		cap = hex("#E0A93A"),
		wallHeight = 30,
		backdrop = "crags", -- spec rev 143: no clouds in the Sanctuary (were puffy cumulus props)
		props = {
			leaf = hex("#93AE86"),
			leaf2 = hex("#AFC59C"),
			trunk = hex("#6E6258"),
			stone = hex("#E6E1D3"),
			stoneMaterial = M.Marble,
			woodDark = hex("#B8902E"),
			trim = hex("#F2EEE4"),
			glow = hex("#FFE7A0"),
		},
		heroes = { "willow", "rowan", "willow", "crystalBloom", "rowan", "fir" },
		smalls = { "juniper", "boulder", "crystalSprout", "stump", "juniper", "lightLily", "log" },
		pathLamps = 34, -- its lamps line the path (they were cluster companions in open ground)
		edge = { "willow", "rowan", "boulder", "juniper", "fir" },
		-- unused since review round 3: the bloom turns flowers to light lilies and the wild ground to snowdrops
		-- (world/Hallow); every style needs the field
		flowerColors = { hex("#F4F6FA"), hex("#BFD3F0"), hex("#D9CCF0") },
	},
	-- hub "Thawing Square": a warm market garden (not a biome; used by Hub.luau for its clusters)
	hub = {
		groundMat = M.Grass,
		ground2Mat = M.Grass,
		pathMat = M.Pavement,
		path = hex("#E3CFA8"),
		wallMat = M.Brick,
		capMat = M.Grass,
		cap = hex("#5E9A45"),
		wallHeight = 18,
		backdrop = "hills",
		props = {
			leaf = hex("#6DB04C"),
			leaf2 = hex("#8DCB62"),
			trunk = hex("#7A5233"),
			stone = hex("#B9AE9C"),
			stoneMaterial = M.Pavement,
			wood = hex("#C08850"),
			woodDark = hex("#5C3D28"),
			trim = hex("#EADBC0"),
			glow = hex("#FFB45C"),
		},
		heroes = { "tree", "planter", "tree", "planter", "tree" },
		smalls = { "bush", "flowers", "flowers", "planter", "bush", "barrel" },
		-- frost starts at the walls (§7): snow pines and drifts along them, the square stays green
		edge = { "snowPine", "drift", "snowPine" },
		flowerColors = { hex("#F2D04E"), hex("#F06A6A"), hex("#FFFFFF"):Lerp(hex("#FFE6F0"), 0.5), hex("#8FB8F0") },
	},
} :: { [string]: BiomeStyle }

-- the lobby outside the Heat Tower's warm circle: the same palette, snowed-in props (spec rev 10)
do
	local frost = table.clone(Scenery.STYLE.hub)
	frost.heroes = { "snowPine", "snowPine", "snowPine" }
	-- lamps and benches are path furniture beside the walks (Hub, Walkways), never cluster companions
	frost.smalls = { "drift", "rock", "drift", "logPile", "drift" }
	Scenery.STYLE.hubfrost = frost
end

-- ---------------------------------------------------------------------------------------------
-- Biome-specific props (each a multi-part Model with PropKind)

local function cyl(m: Instance, name: string, cf: CFrame, d: number, h: number, c: Color3, mat: Enum.Material?)
	-- vertical cylinder standing on `cf`
	return Kit.part(
		m,
		name,
		Vector3.new(h, d, d),
		cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		c,
		{ material = mat or M.SmoothPlastic, shape = Enum.PartType.Cylinder }
	)
end

local EXTRA: { [string]: (Instance, string, Vector3, number, number, Props.Style, Random) -> Model } = {}

EXTRA.log = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = st.trunk or hex("#7A5233")
	Kit.part(
		m,
		"Trunk",
		Vector3.new(7 * s, 1.7 * s, 1.7 * s),
		cf * CFrame.new(0, 0.8 * s, 0),
		bark,
		{ material = M.Wood, shape = Enum.PartType.Cylinder }
	)
	Kit.part(
		m,
		"Ring",
		Vector3.new(0.2, 1.4 * s, 1.4 * s),
		cf * CFrame.new(3.5 * s, 0.8 * s, 0),
		hex("#D9B98A"),
		{ shape = Enum.PartType.Cylinder }
	)
	block(m, "Stub", cf, Vector3.new(0.6, 1.2, 0.6) * s, -1.4 * s, 1.4 * s, 0, 0.4, bark, M.Wood)
	block(m, "Moss", cf, Vector3.new(2.6, 0.3, 1.2) * s, -0.6 * s, 1.55 * s, 0, 0, hex("#6FA84E"), M.Grass)
	return finish(m, pos, yaw, "Log")
end

EXTRA.stump = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = st.trunk or hex("#7A5233")
	cyl(m, "Body", cf, 2.4 * s, 1.6 * s, bark, M.Wood)
	cyl(m, "Top", cf * CFrame.new(0, 1.6 * s, 0), 2 * s, 0.12, hex("#D9B98A"))
	block(m, "Root", cf, Vector3.new(1, 0.6, 2.8) * s, 1.1 * s, 0, 0, 0.3, bark, M.Wood)
	block(m, "Root2", cf, Vector3.new(2.6, 0.5, 0.9) * s, -0.6 * s, 0, 0.9 * s, 1.1, bark, M.Wood)
	return finish(m, pos, yaw, "Stump")
end

EXTRA.logPile = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = st.trunk or hex("#7A5233")
	-- round logs nestle the top one in the groove (2.1); square ones (Kit.square, the map-wide pass) stack it
	-- on the two below (2.25: its bottom on their tops, no overlap)
	local pts = { Vector2.new(-1, 0.75), Vector2.new(0.7, 0.75), Vector2.new(-0.15, if Kit.square then 2.25 else 2.1) }
	for i, p in pts do
		Kit.part(
			m,
			`Log{i}`,
			Vector3.new(6 * s, 1.5 * s, 1.5 * s),
			cf * CFrame.new(i * 0.3 * s, p.Y * s, p.X * s),
			bark,
			{ material = M.Wood, shape = Enum.PartType.Cylinder }
		)
	end
	block(m, "Chock", cf, Vector3.new(0.5, 1, 4) * s, 2.6 * s, 0, 0, 0, shade(bark, 0.8), M.Wood)
	return finish(m, pos, yaw, "LogPile")
end

EXTRA.palm = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local bark = st.trunk or hex("#A77A4C")
	local lean = (rng:NextNumber() * 0.6 + 0.4) * s
	local y = 0
	for i = 1, 5 do
		block(
			m,
			`Seg{i}`,
			cf,
			Vector3.new(1.5, 2.6, 1.5) * s,
			lean * (i - 1) * 0.5,
			y,
			0,
			i * 0.3,
			if i % 2 == 0 then shade(bark, 0.9) else bark,
			M.Wood
		)
		y += 2.5 * s
	end
	local top = cf * CFrame.new(lean * 2, y, 0)
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2
		Kit.part(
			m,
			`Frond{i}`,
			Vector3.new(6 * s, 0.3, 1.6 * s),
			-- tilted up towards the trunk, so the crown is set 1.2 studs (x s) lower to grow out of the top
			-- segment instead of hovering 0.4 studs over it
			top * CFrame.Angles(0, a, 0) * CFrame.new(2.6 * s, -0.3 - 1.2 * s, 0) * CFrame.Angles(0, 0, math.rad(-22)),
			if i % 2 == 0 then st.leaf2 or hex("#7CC46A") else st.leaf or hex("#5DAA5A"),
			{ material = M.LeafyGrass }
		)
	end
	Kit.part(
		m,
		"Nut",
		Vector3.new(0.9, 0.9, 0.9) * s,
		top * CFrame.new(0.5, -0.8, 0.4),
		hex("#6A4A2A"),
		{ shape = Enum.PartType.Ball }
	)
	Kit.part(
		m,
		"Nut2",
		Vector3.new(0.9, 0.9, 0.9) * s,
		top * CFrame.new(-0.4, -0.9, -0.3),
		hex("#6A4A2A"),
		{ shape = Enum.PartType.Ball }
	)
	return finish(m, pos, yaw, "Palm")
end

-- Studio build 54 (C7, the Coral zone's freed spot): the peach coral (#FFB26E) read as tan wooden posts on
-- a stone base in the snow light; its place in the list (and so every draw) goes to a deep coral red. Every
-- branch now forks: an arm out from the coral's middle and a twig turning up at its end, a lighter tone
-- (staghorn coral; the arms of the old even branches pointed every way), and the wide caps on the branch
-- tops are gone. No new draws; 3 parts a branch (was 2.5).
local CORAL_COLORS = { hex("#FF7F6E"), hex("#E8456B"), hex("#FF9AC0"), hex("#B88AF0") }

EXTRA.coral = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local c = CORAL_COLORS[rng:NextInteger(1, #CORAL_COLORS)]
	block(m, "Base", cf, Vector3.new(4.4, 1.2, 3.6) * s, 0, 0, 0, 0.2, st.stone or hex("#D9CBB0"), M.Limestone)
	local n = rng:NextInteger(3, 5)
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber()
		local r = (0.6 + rng:NextNumber() * 0.9) * s
		local h = (2.5 + rng:NextNumber() * 3.5) * s
		local x, z = math.cos(a) * r, math.sin(a) * r
		-- h is already scaled: scaling it again left the tips floating over small corals
		block(m, `Branch{i}`, cf, Vector3.new(0.8 * s, h, 0.8 * s), x, 1 * s, z, a, c)
		-- the fork (no wide cap on the branch any more: capped posts read as posts): an arm out from the coral's middle (its turn lays its length along the branch's own
		-- direction from the middle), at one of two heights, and a twig turning up at its end, narrower
		-- than the arm both ways and starting inside it (no shared faces)
		local dx, dz = math.cos(a), math.sin(a)
		local ay = 1 * s + h * (if i % 2 == 0 then 0.55 else 0.42)
		block(m, `Arm{i}`, cf, Vector3.new(1.8, 0.6, 0.6) * s, x + dx * 0.8 * s, ay, z + dz * 0.8 * s, -a, c)
		block(
			m,
			`Twig{i}`,
			cf,
			Vector3.new(0.42 * s, 0.4 * s + h * 0.3, 0.42 * s),
			x + dx * 1.3 * s,
			ay + 0.2 * s,
			z + dz * 1.3 * s,
			-a,
			shade(c, 1.12)
		)
	end
	return finish(m, pos, yaw, "Coral")
end

EXTRA.coralSmall = function(parent, name, pos, yaw, s, st, rng)
	return EXTRA.coral(parent, name, pos, yaw, s * 0.55, st, rng)
end

EXTRA.shell = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local c = if rng:NextNumber() < 0.5 then hex("#F7D9C4") else hex("#F2C2D2")
	for i = -2, 2 do
		-- each rib a little higher than the last: the fanned ribs overlap at the hinge, and one
		-- height flickered there
		block(
			m,
			`Rib{i + 3}`,
			cf,
			Vector3.new(0.4 * s, 0.35 * s + (i + 2) * 0.04, 1.6 * s),
			i * 0.36 * s,
			0,
			0,
			i * 0.28,
			if i % 2 == 0 then c else shade(c, 0.9)
		)
	end
	-- above the highest rib (at one height with a rib, the tops flickered)
	block(m, "Hinge", cf, Vector3.new(0.8 * s, 0.35 * s + 0.2, 0.5 * s), 0, 0, 0.8 * s, 0, shade(c, 0.8))
	return finish(m, pos, yaw, "Shell")
end

EXTRA.starfish = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local c = if rng:NextNumber() < 0.5 then hex("#FF8A5C") else hex("#F2C14E")
	-- above the thickest arm (0.46), so no arm top meets the body's
	block(m, "Body", cf, Vector3.new(0.9 * s, 0.52, 0.9 * s), 0, 0, 0, 0, c)
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2
		Kit.part(
			m,
			`Arm{i}`,
			-- each arm a little thicker than the last: the arms overlap round the body, and one
			-- height flickered there
			Vector3.new(1.4 * s, 0.3 + (i - 1) * 0.04, 0.55 * s),
			cf * CFrame.Angles(0, a, 0) * CFrame.new(0.85 * s, 0.15 + (i - 1) * 0.02, 0),
			shade(c, 0.95)
		)
	end
	return finish(m, pos, yaw, "Starfish")
end

-- Amber in the zone's decor takes the landmark's look (spec rev 146): a deep orange, matte, with Neon only
-- in one small core per piece (lemon-yellow Neon shards read as stickers, and the owner could not tell
-- what the shard rocks were, 2026-12-08).
local AMBER, AMBER_MID, AMBER_DEEP = hex("#D9661C"), hex("#E1731E"), hex("#B8501A")

-- Raw amber in a rock: two matte chunks and a small glowing one, each tilted its own way and set into
-- the rock's top.
EXTRA.amberShard = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	block(m, "Rock", cf, Vector3.new(2.8, 1.1, 2.3) * s, 0, -0.1, 0, 0.3, st.stone or hex("#C08A52"), st.stoneMaterial)
	for i, k in
		{
			{ size = Vector3.new(1.3, 1.8, 1.1), x = -0.5, z = 0.2, tilt = Vector3.new(0.25, 0.4, 0.3), c = AMBER_MID },
			{
				size = Vector3.new(1.0, 1.3, 0.9),
				x = 0.65,
				z = -0.3,
				tilt = Vector3.new(-0.3, 1.3, -0.25),
				c = AMBER_DEEP,
			},
			{ size = Vector3.new(0.6, 0.8, 0.55), x = 0.1, z = 0.7, tilt = Vector3.new(0.35, 2.2, 0.1), c = AMBER },
		}
	do
		Kit.part(
			m,
			`Amber{i}`,
			k.size * s,
			cf
				* CFrame.new(k.x * s, (0.7 + k.size.Y * 0.3) * s, k.z * s)
				* CFrame.Angles(k.tilt.X, k.tilt.Y + rng:NextNumber() * 0.4, k.tilt.Z),
			k.c,
			if i == 3 then { material = M.Neon } else { material = M.SmoothPlastic, reflectance = 0.12 }
		)
	end
	return finish(m, pos, yaw, "AmberShard")
end

-- A prospector's spoil heap: rubble with amber ore in it and a pick driven into the top.
EXTRA.orePile = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone, mat = st.stone or hex("#C08A52"), st.stoneMaterial
	block(m, "Heap", cf, Vector3.new(5, 2, 4) * s, 0, -0.2, 0, 0, stone, mat)
	block(m, "Heap2", cf, Vector3.new(3.4, 1.6, 3) * s, 0.6 * s, 1.6 * s, -0.3 * s, 0.5, shade(stone, 0.9), mat)
	for i = 1, 4 do
		local a = i * 1.7 + rng:NextNumber()
		Kit.part(
			m,
			`Ore{i}`,
			Vector3.new(0.9, 0.75, 0.8) * s,
			cf
				* CFrame.new(math.cos(a) * 1.6 * s, (1.65 + (i % 2) * 0.35) * s, math.sin(a) * 1.25 * s)
				* CFrame.Angles(0.3 * i, a, 0.2),
			if i == 1 then AMBER elseif i % 2 == 0 then AMBER_MID else AMBER_DEEP,
			if i == 1 then { material = M.Neon } else { material = M.SmoothPlastic, reflectance = 0.12 }
		)
	end
	-- the pick: a leaning shaft with its head across the top (a bare stick read as nothing)
	local pick = cf * CFrame.new(2.0 * s, 1.5 * s, 0.9 * s) * CFrame.Angles(0, 0.4, math.rad(-18))
	Kit.part(m, "PickShaft", Vector3.new(0.25, 3.2, 0.25) * s, pick, hex("#5C3D28"), { material = M.Wood })
	Kit.part(
		m,
		"PickHead",
		Vector3.new(0.3, 0.3, 2.2) * s,
		pick * CFrame.new(0, 1.5 * s, 0),
		hex("#4A4D57"),
		{ material = M.Metal }
	)
	return finish(m, pos, yaw, "OrePile")
end

-- A wind-cut sandstone pillar (the mesas' language): a broad foot, two drums narrowing upwards, each a
-- little off the one below and turned, a darker stratum over the foot, and a cap stone wider than the
-- drum it rests on; scree at its foot.
EXTRA.hoodoo = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone, mat = st.stone or hex("#C08A52"), st.stoneMaterial
	local y = 0
	for i, dr in
		{
			{ w = 4.6, d = 4.0, lo = 2.2, hi = 3.0, c = shade(stone, 0.92) },
			{ w = 3.2, d = 2.9, lo = 2.4, hi = 3.4, c = stone },
			{ w = 2.4, d = 2.2, lo = 1.8, hi = 2.6, c = shade(stone, 1.06) },
		}
	do
		local h = (dr.lo + rng:NextNumber() * (dr.hi - dr.lo)) * s
		block(
			m,
			`Drum{i}`,
			cf,
			Vector3.new(dr.w * s, h, dr.d * s),
			(i - 2) * 0.25 * s,
			y,
			((i % 2) - 0.5) * 0.3 * s,
			i * 0.35,
			dr.c,
			mat
		)
		y += h
		if i == 1 then
			-- the stratum rings the second drum's foot: narrower than the foot, wider than the drum
			block(
				m,
				"Stratum",
				cf,
				Vector3.new(3.6, 0.55, 3.3) * s,
				-0.05 * s,
				y - 0.25 * s,
				0.05 * s,
				0.6,
				hex("#A86C3E"),
				mat
			)
		end
	end
	block(m, "Cap", cf, Vector3.new(4.2, 1.1, 3.6) * s, 0.3 * s, y - 0.15 * s, -0.1 * s, 1.4, shade(stone, 1.12), mat)
	block(m, "Scree", cf, Vector3.new(1.6, 0.8, 1.3) * s, 2.7 * s, 0, 1.5 * s, 0.7, shade(stone, 0.85), mat)
	return finish(m, pos, yaw, "Hoodoo")
end

-- A sandstone outcrop with raw amber showing in its broken face: two masses, a slab fallen against one
-- side, four nodules half sunk in the front, one of them a small glowing core.
EXTRA.amberOutcrop = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone, mat = st.stone or hex("#C08A52"), st.stoneMaterial
	block(m, "Mass", cf, Vector3.new(5.6, 3.4, 4.2) * s, 0, -0.2 * s, 0, 0, stone, mat)
	block(m, "Mass2", cf, Vector3.new(3.6, 2.4, 3.0) * s, -0.9 * s, 3.0 * s, 0.4 * s, 0.35, shade(stone, 1.08), mat)
	Kit.part(
		m,
		"Slab",
		Vector3.new(3.2, 1.0, 2.4) * s,
		cf * CFrame.new(2.6 * s, 0.45 * s, 1.5 * s) * CFrame.Angles(0.12, 0.5, -0.18),
		shade(stone, 0.9),
		{ material = mat }
	)
	for i, n in
		{
			{ x = -1.4, y = 1.3, w = 1.3 },
			{ x = 0.2, y = 2.2, w = 1.0 },
			{ x = 1.5, y = 1.0, w = 1.15 },
			{ x = 0.55, y = 0.65, w = 0.6 },
		}
	do
		Kit.part(
			m,
			`Nodule{i}`,
			Vector3.new(n.w, n.w * 0.85, n.w * 0.9) * s,
			cf
				* CFrame.new(n.x * s, n.y * s, -2.1 * s)
				* CFrame.Angles((rng:NextNumber() - 0.5) * 0.6, rng:NextNumber() * 0.8, (rng:NextNumber() - 0.5) * 0.6),
			if i == 4 then AMBER elseif i % 2 == 0 then AMBER_MID else AMBER_DEEP,
			if i == 4 then { material = M.Neon } else { material = M.SmoothPlastic, reflectance = 0.12 }
		)
	end
	return finish(m, pos, yaw, "AmberOutcrop")
end

EXTRA.bigRock = function(parent, name, pos, yaw, s, st, rng)
	local m = Props.rock(parent, name, pos, yaw, s * 2.2, st)
	local cf = frame(pos, yaw)
	block(
		m,
		"Ledge",
		cf,
		Vector3.new(3.4, 1.2, 2.6) * s,
		-1.6 * s,
		4.4 * s,
		-0.4 * s,
		rng:NextNumber(),
		shade(st.stone or hex("#999999"), 1.1),
		st.stoneMaterial
	)
	m:SetAttribute("PropKind", "BigRock")
	return m
end

EXTRA.spire = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = st.stone or hex("#3A3842")
	local y = 0
	for i, w in { 4.4, 3.2, 2.2, 1.2 } do
		local h = (3 + rng:NextNumber() * 2.5) * s
		block(
			m,
			`Seg{i}`,
			cf,
			Vector3.new(w * s, h, w * 0.9 * s), -- h is already scaled (a second * s opened gaps)
			(i % 2 - 0.5) * 0.4 * s,
			y,
			0,
			i * 0.5,
			if i % 2 == 0 then shade(stone, 1.15) else stone,
			M.Basalt
		)
		y += h
	end
	block(
		m,
		"Vein",
		cf,
		Vector3.new(0.3, y * 0.55, 0.3),
		1.5 * s,
		0.6 * s,
		-1.6 * s,
		0,
		st.glow or hex("#FF7A2E"),
		M.Neon
	)
	return finish(m, pos, yaw, "Spire")
end

EXTRA.slag = function(parent, name, pos, yaw, s, st, _rng)
	local m = Props.rock(parent, name, pos, yaw, s * 0.9, st)
	local cf = frame(pos, yaw)
	block(
		m,
		"Ember",
		cf,
		Vector3.new(0.9, 0.4, 0.9) * s,
		0.4 * s,
		1.9 * s,
		0.2 * s,
		0.6,
		st.glow or hex("#FF7A2E"),
		M.Neon
	)
	m:SetAttribute("PropKind", "Slag")
	return m
end

-- The Forge's loose rock (Studio review F06, 2026-12-09: the library rock's level blocks under a snow cap
-- read as "an ice slab tilting on a dark cube"). A broken boulder of warm volcanic rock: a big tilted slab,
-- a block leaning on its side and a chip at its foot, overlapping, each sunk 0.25 at its lowest corner, no
-- snow (NO_FROST: the rock is still warm). No draws from `rng`, like the rock it stands in for.
EXTRA.lavaRock = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = st.stone or hex("#3A3842")
	local mat = st.stoneMaterial or M.Basalt
	for _, c in
		{
			{
				n = "Slab",
				sz = Vector3.new(3.6, 2.2, 2.8),
				x = -0.2,
				y = 1.24,
				z = 0.6,
				a = { 0.12, 0.2, -0.16 },
				k = 1,
			},
			{
				n = "Lean",
				sz = Vector3.new(2.3, 2.6, 2.0),
				x = 1.7,
				y = 1.35,
				z = -0.5,
				a = { -0.1, 0.75, 0.3 },
				k = 0.82,
			},
			{
				n = "Chip",
				sz = Vector3.new(1.4, 1.0, 1.2),
				x = -2.2,
				y = 0.34,
				z = 0.9,
				a = { -0.22, 1.2, 0.14 },
				k = 1.12,
			},
		}
	do
		Kit.part(
			m,
			c.n,
			c.sz * s,
			cf * CFrame.new(c.x * s, c.y * s, c.z * s) * CFrame.Angles(c.a[1], c.a[2], c.a[3]),
			shade(stone, c.k),
			{ material = mat }
		)
	end
	return finish(m, pos, yaw, "LavaRock")
end

-- A molten pool that reads as a liquid (owner 2026-12-08: liquids must read as liquid): a glowing pool
-- with a hotter middle, its outline broken by dark crust shelves at the banks, two crust plates drifting
-- on it, and boulders crowding one bank while the other stays open (the old five rim stones stood in a
-- ring). Tops are set apart from the ground patches' levels (0.06 + 0.04 k) and from each other. Never
-- larger than 1.35: a bigger Neon face glares (LogicLint NEON_FACE).
EXTRA.lavaPool = function(parent, name, pos, yaw, s0, st, rng)
	local s = math.min(s0, 1.35)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local glow = st.glow or hex("#FF7A2E")
	local crust = hex("#2A2026")
	local function slab(nm: string, size: Vector3, x: number, top: number, z: number, turn: number, c: Color3, mat)
		Kit.part(
			m,
			nm,
			size,
			cf * CFrame.new(x, top - size.Y / 2, z) * CFrame.Angles(0, turn, 0),
			c,
			{ material = mat, castShadow = false }
		)
	end
	slab("Lava", Vector3.new(6.4 * s, 0.5, 4.6 * s), 0, 0.32, 0, 0, glow, M.Neon)
	slab("Core", Vector3.new(2.6 * s, 0.2, 1.7 * s), -0.4 * s, 0.36, 0.2 * s, 0.2, hex("#FFB04A"), M.Neon)
	-- crust shelves bite into the banks (their tops at three heights, over the lava's)
	slab("ShelfA", Vector3.new(3.4 * s, 0.5, 1.8 * s), 2.1 * s, 0.4, 1.8 * s, 0.12, crust, M.SmoothPlastic)
	slab(
		"ShelfB",
		Vector3.new(2.2 * s, 0.5, 2.6 * s),
		-3.0 * s,
		0.42,
		-0.9 * s,
		-0.2,
		shade(crust, 1.15),
		M.SmoothPlastic
	)
	slab("ShelfC", Vector3.new(1.6 * s, 0.5, 1.2 * s), 0.6 * s, 0.38, -2.3 * s, 0.4, crust, M.SmoothPlastic)
	-- crust plates drifting on the melt
	slab(
		"PlateA",
		Vector3.new(1.4 * s, 0.12, 0.9 * s),
		1.3 * s,
		0.395,
		-0.6 * s,
		0.6,
		shade(crust, 1.3),
		M.SmoothPlastic
	)
	slab("PlateB", Vector3.new(1.0 * s, 0.12, 0.7 * s), -1.9 * s, 0.40, 1.0 * s, -0.4, crust, M.SmoothPlastic)
	-- boulders on one bank only: uneven gaps, uneven sizes
	local a = rng:NextNumber() * math.pi * 2
	for i = 1, 3 do
		local h = (1.0 + rng:NextNumber() * 0.9) * s
		Kit.part(
			m,
			`Rock{i}`,
			Vector3.new((1.6 + i * 0.4) * s, h, (1.3 + i * 0.25) * s),
			cf
				* CFrame.new(math.cos(a) * 3.7 * s, h / 2 - 0.25 * s, math.sin(a) * 2.9 * s)
				* CFrame.Angles(0.1 * i - 0.2, a + i, 0.12 - 0.08 * i),
			if i % 2 == 0 then shade(st.stone or hex("#3A3842"), 1.15) else st.stone or hex("#3A3842"),
			{ material = M.Basalt }
		)
		a += 0.65 + rng:NextNumber() * 0.5
	end
	return finish(m, pos, yaw, "LavaPool")
end

-- Columnar basalt: square columns packed in a clump, each its own height (the ranges never meet, so no two
-- tops share a plane) and turn; one broken drum lies at the foot.
EXTRA.basaltColumns = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = st.stone or hex("#3A3842")
	for i, c in
		{
			{ x = 0, z = 0, w = 2.4, lo = 8.0, hi = 10.0 },
			{ x = 2.2, z = 0.5, w = 2.1, lo = 6.2, hi = 7.6 },
			{ x = -1.1, z = 2.1, w = 2.2, lo = 5.0, hi = 5.9 },
			{ x = 1.3, z = -2.0, w = 2.0, lo = 3.7, hi = 4.6 },
			{ x = -2.3, z = -0.7, w = 1.9, lo = 2.6, hi = 3.3 },
		}
	do
		local h = (c.lo + rng:NextNumber() * (c.hi - c.lo)) * s
		block(
			m,
			`Column{i}`,
			cf,
			Vector3.new(c.w * s, h, c.w * 0.92 * s),
			c.x * s,
			-0.2 * s,
			c.z * s,
			i * 0.21 + rng:NextNumber() * 0.15,
			if i % 2 == 0 then shade(stone, 1.18) else stone,
			M.Basalt
		)
	end
	Kit.part(
		m,
		"Fallen",
		Vector3.new(1.9, 1.8, 3.6) * s,
		cf * CFrame.new(3.3 * s, 0.6 * s, 2.7 * s) * CFrame.Angles(0.08, 0.7, math.rad(-12)),
		shade(stone, 1.08),
		{ material = M.Basalt }
	)
	return finish(m, pos, yaw, "BasaltColumns")
end

-- Obsidian: black volcanic glass breaking out of a basalt rock in glossy blades leaning outwards, a hot
-- crack glowing in the rock's side.
EXTRA.obsidian = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local glass = hex("#1A1720")
	block(m, "Base", cf, Vector3.new(3.6, 1.1, 3.0) * s, 0, -0.15 * s, 0, 0, st.stone or hex("#3A3842"), M.Basalt)
	for i, bl in
		{
			{ x = -0.6, z = 0.2, w = 1.2, h = 4.6, tx = 0.12, tz = 0.18 },
			{ x = 0.7, z = -0.3, w = 1.0, h = 3.2, tx = -0.2, tz = -0.24 },
			{ x = 0.1, z = 0.9, w = 0.9, h = 2.4, tx = 0.3, tz = 0.05 },
			{ x = -1.2, z = -0.8, w = 0.8, h = 1.8, tx = -0.15, tz = 0.32 },
		}
	do
		local h = bl.h * (0.85 + rng:NextNumber() * 0.3) * s
		Kit.part(
			m,
			`Glass{i}`,
			Vector3.new(bl.w * s, h, bl.w * 0.7 * s),
			cf * CFrame.new(bl.x * s, 0.35 * s + h / 2, bl.z * s) * CFrame.Angles(bl.tx, i * 0.9, bl.tz),
			if i % 2 == 0 then shade(glass, 1.4) else glass,
			{ material = M.SmoothPlastic, reflectance = 0.3 }
		)
	end
	-- on the side, where the snow on the top does not cover it
	block(
		m,
		"Crack",
		cf,
		Vector3.new(0.22, 0.6, 0.3) * s,
		0.5 * s,
		0.1 * s,
		-1.5 * s,
		0,
		st.glow or hex("#FF7A2E"),
		M.Neon
	)
	return finish(m, pos, yaw, "Obsidian")
end

EXTRA.obsidianSmall = function(parent, name, pos, yaw, s, st, rng)
	local m = EXTRA.obsidian(parent, name, pos, yaw, s * 0.5, st, rng)
	m:SetAttribute("PropKind", "ObsidianSmall")
	return m
end

-- A tree burnt in an old eruption (Studio review V21, 2026-12-09: the square trunk in the wood texture read as a
-- brick chimney). Untextured charcoal (no wood or rock texture), so it reads as burnt wood: a trunk of three
-- lengths that taper and kink a little, a splinter where its top snapped off, broken limbs (a long one with a
-- twig, a short one, a stub), roots splayed into the ground, and glowing cracks in the bark (Neon only in the
-- thin cracks: an L-shaped split at the foot and one higher up). Two draws from `rng`, as before.
EXTRA.charredTree = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local char, char2, char3 = hex("#1E1A1B"), hex("#2B2325"), hex("#3B3133")
	local ember = hex("#FF6A1E")
	local SP = M.SmoothPlastic
	local lean = (rng:NextNumber() - 0.5) * 0.1
	local h = (8 + rng:NextNumber() * 3) * s
	local base = cf * CFrame.Angles(lean, 0, lean * 0.6)
	local h1, h2, h3 = h * 0.44, h * 0.32, h * 0.3
	local y0 = -0.3 * s
	-- the trunk: each length narrower, its foot 0.15 down into the one below, off-centre and turned
	local seg1 = base * CFrame.new(0, y0 + h1 / 2, 0)
	Kit.part(m, "Trunk", Vector3.new(1.9 * s, h1, 1.8 * s), seg1, char, { material = SP })
	local foot2 = base * CFrame.new(0.1 * s, y0 + h1 - 0.15 * s, -0.06 * s) * CFrame.Angles(0.04, 0.2, -0.05)
	local seg2 = foot2 * CFrame.new(0, h2 / 2, 0)
	Kit.part(m, "Trunk2", Vector3.new(1.4 * s, h2, 1.35 * s), seg2, char2, { material = SP })
	local foot3 = foot2 * CFrame.new(-0.08 * s, h2 - 0.12 * s, 0.05 * s) * CFrame.Angles(-0.05, 0.25, 0.06)
	Kit.part(m, "Trunk3", Vector3.new(0.95 * s, h3, 0.9 * s), foot3 * CFrame.new(0, h3 / 2, 0), char, { material = SP })
	-- the snapped top: a splinter standing up crooked out of the last length
	Kit.part(
		m,
		"Snag",
		Vector3.new(0.6, 0.9, 0.55) * s,
		foot3 * CFrame.new(0.15 * s, h3 - 0.05 * s, 0) * CFrame.Angles(0.1, 0.4, 0.45) * CFrame.new(0, 0.45 * s, 0),
		char3,
		{ material = SP }
	)
	-- broken limbs: a long one reaching up with a twig, a short one on the other side, a stub up high
	local limb1 = foot2 * CFrame.new(0, h2 * 0.25, 0) * CFrame.Angles(0, 0.4, math.rad(-50)) * CFrame.new(0, 1.6 * s, 0)
	Kit.part(m, "Limb1", Vector3.new(0.6, 3.2, 0.6) * s, limb1, char2, { material = SP })
	Kit.part(
		m,
		"Twig",
		Vector3.new(0.3, 1.2, 0.3) * s,
		limb1 * CFrame.new(0, 1.0 * s, 0) * CFrame.Angles(0, 0, math.rad(45)) * CFrame.new(0, 0.6 * s, 0),
		char,
		{ material = SP }
	)
	Kit.part(
		m,
		"Limb2",
		Vector3.new(0.55, 2.5, 0.55) * s,
		seg1 * CFrame.new(0, h1 * 0.3, 0) * CFrame.Angles(0, 2.7, math.rad(-48)) * CFrame.new(0, 1.2 * s, 0),
		char,
		{ material = SP }
	)
	Kit.part(
		m,
		"Stub",
		Vector3.new(0.4, 1.1, 0.4) * s,
		foot3 * CFrame.new(0, h3 * 0.4, 0) * CFrame.Angles(0, -1.2, math.rad(-60)) * CFrame.new(0, 0.55 * s, 0),
		char2,
		{ material = SP }
	)
	-- roots splayed into the ground
	block(m, "Root1", cf, Vector3.new(3.0, 0.7, 1.0) * s, 0.3 * s, -0.15 * s, 0.15 * s, 0.2, char2, SP)
	block(m, "Root2", cf, Vector3.new(1.0, 0.6, 2.6) * s, -0.3 * s, -0.15 * s, -0.2 * s, 0.5, char, SP)
	block(m, "Root3", cf, Vector3.new(0.8, 0.5, 1.8) * s, 0.5 * s, -0.12 * s, 0.6 * s, -0.6, char2, SP)
	-- glowing cracks in the bark, each a hair proud of its face (the two at the foot at their own depths)
	local front = -0.9 * s
	local function crack(nm: string, size: Vector3, at: CFrame)
		Kit.part(m, nm, size, at, ember, { material = M.Neon, castShadow = false })
	end
	crack("Ember1", Vector3.new(0.16 * s, 1.6 * s, 0.12), seg1 * CFrame.new(0.25 * s, -h1 / 2 + 1.5 * s, front - 0.02))
	crack("Ember2", Vector3.new(0.7 * s, 0.14 * s, 0.12), seg1 * CFrame.new(0, -h1 / 2 + 0.75 * s, front - 0.05))
	crack("Ember3", Vector3.new(0.12, 1.1 * s, 0.14 * s), seg2 * CFrame.new(0.7 * s + 0.02, h2 * 0.05, 0.1 * s))
	return finish(m, pos, yaw, "CharredTree")
end

local SHROOM = { hex("#E86FB3"), hex("#B88AF0"), hex("#6FC7E8"), hex("#F2A65A") }

EXTRA.mushroom = function(parent, name, pos, yaw, s, _st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local c = SHROOM[rng:NextInteger(1, #SHROOM)]
	local h = (5 + rng:NextNumber() * 4) * s
	-- blocky (owner 2026-12-08: no balls, circles or ovals in world models): a plain square stem turned
	-- with the cap (Studio review 2026-12-09, V28: the collar turned 45 degrees against it bulged out of
	-- the stem as a ring disc; it is gone)
	block(m, "Stem", cf, Vector3.new(1.6 * s, h, 1.6 * s), 0, 0, 0, 0.3, hex("#E8DCF2"))
	block(m, "Gills", cf, Vector3.new(5.2, 0.4, 5.2) * s, 0, h, 0, 0.3, shade(c, 0.7))
	block(m, "Cap", cf, Vector3.new(6.4, 1.8, 6.4) * s, 0, h + 0.4 * s, 0, 0.3, c)
	block(m, "CapTop", cf, Vector3.new(4.2, 1.2, 4.2) * s, 0, h + 2.2 * s, 0, 1.0, shade(c, 1.1))
	-- the spots: flat square tiles square to the cap's top (V28: Neon blocks at random turns lit every
	-- face alike, so their outline read as hexagons); painted, so their sides shade darker than their
	-- tops and they read as squares. Tall enough to stand out of the frost cap (0.3 s ended 0.002 above
	-- it and flickered). The draw per spot is kept (it places the spot round the cap); on a circle of
	-- 1.4 s, a 0.95 s tile square to the 4.2 s top stays inside it and clear of the other spots.
	for i = 1, 3 do
		local a = i * 2.1 + rng:NextNumber()
		block(
			m,
			`Spot{i}`,
			cf,
			Vector3.new(0.95, 0.55, 0.95) * s,
			math.cos(a) * 1.4 * s,
			h + 3.4 * s,
			math.sin(a) * 1.4 * s,
			1.0,
			hex("#F7F0FF")
		)
	end
	return finish(m, pos, yaw, "Mushroom")
end

EXTRA.mushroomSmall = function(parent, name, pos, yaw, s, st, rng)
	local m = EXTRA.mushroom(parent, name, pos, yaw, s * 0.35, st, rng)
	m:SetAttribute("PropKind", "MushroomSmall")
	return m
end

EXTRA.crystal = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local glow = st.glow or hex("#B98CFF")
	block(m, "Base", cf, Vector3.new(3, 1, 2.6) * s, 0, -0.1, 0, 0.2, st.stone or hex("#5A4E72"), st.stoneMaterial)
	for i = 1, 4 do
		local h = (2.5 + rng:NextNumber() * 3.5) * s
		Kit.part(
			m,
			`Shard{i}`,
			Vector3.new(0.9 * s, h, 0.9 * s),
			cf
				* CFrame.new((i - 2.5) * 0.6 * s, 0.7 * s + h / 2, ((i % 2) - 0.5) * 0.8 * s)
				* CFrame.Angles(math.rad((i % 2 - 0.5) * 20), i, math.rad((i - 2.5) * 10)),
			glow,
			{ material = M.Neon, transparency = 0.2 }
		)
	end
	return finish(m, pos, yaw, "Crystal")
end

EXTRA.crystalSmall = function(parent, name, pos, yaw, s, st, rng)
	local m = EXTRA.crystal(parent, name, pos, yaw, s * 0.5, st, rng)
	m:SetAttribute("PropKind", "CrystalSmall")
	return m
end

EXTRA.snowPine = function(parent, name, pos, yaw, s, st, _rng)
	local m = Props.pine(parent, name, pos, yaw, s, st)
	local cf = frame(pos, yaw)
	local y = 3 * s
	for i, wdt in { 9, 7.2, 5.4, 3.6 } do
		block(
			m,
			`Snow{i}`,
			cf,
			Vector3.new(wdt * 0.8, 0.5, wdt * 0.8) * s,
			0,
			y + 2.8 * s,
			0,
			if i % 2 == 0 then math.rad(45) else 0,
			hex("#EEF3FA"),
			M.Snow
		)
		y += 2.4 * s
	end
	m:SetAttribute("PropKind", "SnowPine")
	return m
end

EXTRA.iceShard = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local ice = (st :: any).ice or hex("#A9D3F2")
	block(m, "Drift", cf, Vector3.new(4, 1, 3.4) * s, 0, -0.1, 0, 0.3, (st :: any).frost or hex("#E4ECF6"), M.Snow)
	for i = 1, 3 do
		local h = (3 + rng:NextNumber() * 4) * s
		Kit.part(
			m,
			`Shard{i}`,
			Vector3.new(1.2 * s, h, 1.1 * s),
			cf
				* CFrame.new((i - 2) * 0.9 * s, 0.6 * s + h / 2, (i % 2) * 0.5 * s)
				* CFrame.Angles(0, i * 0.8, math.rad((i - 2) * 16)),
			ice,
			{ material = M.Glacier, transparency = 0.1 }
		)
	end
	return finish(m, pos, yaw, "IceShard")
end

EXTRA.iceShardSmall = function(parent, name, pos, yaw, s, st, rng)
	local m = EXTRA.iceShard(parent, name, pos, yaw, s * 0.5, st, rng)
	m:SetAttribute("PropKind", "IceShardSmall")
	return m
end

-- A wind-blown snow drift (owner 2026-12-04: three stacked slabs on a path read as "??"): a low ridge
-- along local X with a gentle windward side (-Z) and a steep lee side (+Z). Studio review 2026-12-09
-- (V45): the pitched wedge ridge (rev 2026-12-04) read from above as flat pale zig-zag paper, so it is a
-- stepped mound of snow layers, as the blocky direction builds everything: a wide base layer sunk a little
-- into the snow, a shorter middle layer and a short crest layer, each set back towards the lee so the lee
-- side stands nearly sheer and the windward side climbs in broad steps; each layer a little longer at one
-- end than the other and turned a few degrees off the one under it, and a loose lump on the base at the
-- long end. Every top a different height (no two coplanar). Sizes, offsets and turns vary with a hash of
-- the spot, so no random stream is drawn. Five parts.
Scenery.DRIFT_SINK = 0.15

local function spotHash(pos: Vector3, salt: number): number
	local h = math.sin(pos.X * 12.9898 + pos.Z * 78.233 + salt * 37.719) * 43758.5453
	return h - math.floor(h)
end

EXTRA.drift = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local snow = (st :: any).frost or hex("#E4ECF6")
	local lee = shade(snow, 0.95):Lerp(hex("#C9D8EE"), 0.2) -- the upper layers, a cool shade
	local k = math.clamp(s, 0.8, 1.3)
	local kh = math.min(k, 1.1)
	local u1, u2, u3 = spotHash(pos, 1), spotHash(pos, 2), spotHash(pos, 3)
	local flip = if u3 < 0.5 then 1 else -1 -- which end is the long one
	local cf = frame(pos, yaw)
	local sink = Scenery.DRIFT_SINK
	-- layers: length, depth, height, x offset (towards the long end), lee offset of the middle, turn
	local L1, D1, H1 = (6.6 + u2 * 1.2) * k, 3.6 * k, 0.6 * kh
	local L2, D2, H2 = L1 * (0.68 + u1 * 0.08), 2.5 * k, 0.5 * kh
	local L3, D3, H3 = L2 * (0.55 + u2 * 0.1), 1.4 * k, 0.42 * kh
	local y1 = -sink
	local y2 = y1 + H1 - 0.08 * kh
	local y3 = y2 + H2 - 0.07 * kh
	local x2 = flip * (L1 - L2) * (0.18 + u1 * 0.12)
	local x3 = x2 + flip * (L2 - L3) * (0.12 + u2 * 0.15)
	-- each layer's lee face set 0.3 / 0.25 back from the one under it
	local z2 = D1 / 2 - 0.3 * k - D2 / 2
	local z3 = z2 + D2 / 2 - 0.25 * k - D3 / 2
	block(m, "Base", cf, Vector3.new(L1, H1, D1), 0, y1, 0, 0, snow, M.Snow)
	block(m, "Middle", cf, Vector3.new(L2, H2, D2), x2, y2, z2, math.rad(3 + u1 * 4) * flip, shade(snow, 0.98), M.Snow)
	block(m, "Crest", cf, Vector3.new(L3, H3, D3), x3, y3, z3, -math.rad(2 + u2 * 4) * flip, lee, M.Snow)
	-- the lump at the long end, on the base's windward half, turned; its top always under the middle's
	local lx = flip * (L1 / 2 - 1.1 * k)
	block(
		m,
		"Lump",
		cf,
		Vector3.new(1.3 * k, 0.4 * kh, 1.1 * k),
		lx,
		y1 + H1 - 0.12 * kh,
		-D1 * 0.18,
		0.5 + u3,
		shade(snow, 1.02),
		M.Snow
	)
	-- a low strip along the windward foot, a step under the base: the slope's last step
	block(
		m,
		"Foot",
		cf,
		Vector3.new(L1 * 0.62, 0.3 * kh, 0.9 * k),
		-x2 * 0.5,
		-sink,
		-D1 / 2 - 0.35 * k,
		-math.rad(2) * flip,
		snow,
		M.Snow
	)
	return finish(m, pos, yaw, "Drift")
end

-- Scar ground polish (owner 2026-12-09, a square zone's pond: "what is this, I don't understand at all":
-- Kit.square had turned the pond's discs into stacked square plates with pale offset edges and two posts).
-- In a square zone a frozen pond is a stepped sheet of ice set into the ground (top 0.08 over the snow, a
-- deeper-blue middle), ringed by a broken rim of stones and snow lumps that straddle its edge, with two
-- reed clumps (blades and cattail heads) on the rim. It takes the same draws from `rng` as the round pond
-- and draws its shape from a stream seeded by them, so the zone's later draws do not move.
local function squarePond(m: Model, cf: CFrame, s: number, st: Props.Style, rng: Random)
	local layout = Props.discLayout(22 * s, 15 * s, rng)
	for _ = 1, 3 do
		rng:NextInteger(1, #layout)
		for _ = 1, 4 do
			rng:NextNumber()
		end
	end
	local reedDraws: { { number } } = {}
	for k = 1, 2 do
		reedDraws[k] = { rng:NextNumber(), rng:NextNumber(), rng:NextNumber() }
	end
	local mix = #layout
	for _, c in layout do
		mix = (mix * 31 + math.floor(math.abs(c.x) * 977) + math.floor(math.abs(c.z) * 613) + math.floor(c.d * 389))
			% 2147483629
	end
	local own = Random.new(mix + 7)
	local ice = (st :: any).ice or hex("#A9D3F2")
	local deep = shade(ice, 0.84)
	local frost = (st :: any).frost or hex("#E4ECF6")
	local stone = (st :: any).pondStone or hex("#8E99A6")
	-- the ice: 3-4 rows across the pond's depth, widest in the middle, each shifted a little along it; they
	-- butt (no overlap), one top
	local nRows = own:NextInteger(3, 4)
	local depth = (12 + own:NextNumber() * 2) * s
	local rows: { { x0: number, x1: number, z0: number, z1: number } } = {}
	local weights: { number } = {}
	local wsum = 0
	for k = 1, nRows do
		weights[k] = 0.7 + own:NextNumber() * 0.6
		wsum += weights[k]
	end
	local z = -depth / 2
	for k = 1, nRows do
		local h = depth * weights[k] / wsum
		local mid = 1 - math.abs((k - 0.5) / nRows - 0.5) * 2 -- 1 in the middle, 0 at the ends
		local w = (11 + mid * 9 + own:NextNumber() * 3) * s
		local x = (own:NextNumber() - 0.5) * 3 * s
		table.insert(rows, { x0 = x - w / 2, x1 = x + w / 2, z0 = z, z1 = z + h })
		z += h
	end
	local ICE_TOP = 0.08
	for k, r in rows do
		Kit.part(
			m,
			`Ice{k}`,
			Vector3.new(r.x1 - r.x0, 0.3, r.z1 - r.z0),
			cf * CFrame.new((r.x0 + r.x1) / 2, ICE_TOP - 0.15, (r.z0 + r.z1) / 2),
			ice,
			{ material = M.Ice, reflectance = 0.15, castShadow = false }
		)
	end
	-- the deeper middle: inset from the widest rows' edges, a step over the ice (no shared plane)
	do
		local a, c = rows[2], rows[nRows - 1]
		local x0 = math.max(a.x0, c.x0) + 2.2 * s
		local x1 = math.min(a.x1, c.x1) - 2.2 * s
		local z0, z1 = a.z0 + 1.2 * s, c.z1 - 1.2 * s
		if x1 - x0 > 2 and z1 - z0 > 2 then
			Kit.part(
				m,
				"IceDeep",
				Vector3.new(x1 - x0, 0.3, z1 - z0),
				cf * CFrame.new((x0 + x1) / 2, ICE_TOP + 0.04 - 0.15, (z0 + z1) / 2),
				deep,
				{ material = M.Ice, reflectance = 0.2, castShadow = false }
			)
		end
	end
	-- the outline: the rows' outer edges, as (point, outward normal, length) runs
	local edges: { { a: Vector3, b: Vector3, n: Vector3 } } = {}
	for k, r in rows do
		table.insert(
			edges,
			{ a = Vector3.new(r.x0, 0, r.z0), b = Vector3.new(r.x0, 0, r.z1), n = Vector3.new(-1, 0, 0) }
		)
		table.insert(
			edges,
			{ a = Vector3.new(r.x1, 0, r.z0), b = Vector3.new(r.x1, 0, r.z1), n = Vector3.new(1, 0, 0) }
		)
		local prev, nxt = rows[k - 1], rows[k + 1]
		-- the part of this row's near (z0) and far (z1) side the neighbour row does not cover
		local function open(z0: number, n: Vector3, other: { x0: number, x1: number }?)
			if not other then
				table.insert(edges, { a = Vector3.new(r.x0, 0, z0), b = Vector3.new(r.x1, 0, z0), n = n })
				return
			end
			if other.x0 > r.x0 then
				table.insert(
					edges,
					{ a = Vector3.new(r.x0, 0, z0), b = Vector3.new(math.min(other.x0, r.x1), 0, z0), n = n }
				)
			end
			if other.x1 < r.x1 then
				table.insert(
					edges,
					{ a = Vector3.new(math.max(other.x1, r.x0), 0, z0), b = Vector3.new(r.x1, 0, z0), n = n }
				)
			end
		end
		open(r.z0, Vector3.new(0, 0, -1), prev)
		open(r.z1, Vector3.new(0, 0, 1), nxt)
	end
	-- the rim: stones and snow lumps over the edge in uneven clumps with gaps (never a kerb)
	local k = 0
	for _, e in edges do
		local len = (e.b - e.a).Magnitude
		local along = if len > 0 then (e.b - e.a) / len else Vector3.xAxis
		local t = own:NextNumber() * 1.5 * s
		while t < len - 0.4 do
			if own:NextNumber() < 0.72 then
				k += 1
				local isStone = own:NextNumber() < 0.55
				local sx = (if isStone then 1 + own:NextNumber() * 1.3 else 1.4 + own:NextNumber() * 1.6) * s
				local sz = (if isStone then 0.9 + own:NextNumber() * 0.8 else 1 + own:NextNumber() * 0.9) * s
				local sy = if isStone
					then (0.45 + own:NextNumber() * 0.55) * s
					else (0.35 + own:NextNumber() * 0.35) * s
				local p = e.a + along * math.min(t + sx / 2, len) + e.n * ((own:NextNumber() - 0.35) * 0.6 * s)
				local turn = math.atan2(along.X, along.Z) + math.rad((own:NextNumber() - 0.5) * 24)
				block(
					m,
					if isStone then `RimStone{k}` else `RimSnow{k}`,
					cf,
					Vector3.new(sz, sy + 0.15, sx), -- local z runs along the edge
					p.X,
					-0.15,
					p.Z,
					turn,
					if isStone then shade(stone, 0.9 + own:NextNumber() * 0.2) else frost,
					if isStone then M.Slate else M.Snow
				)
				t += sx + 0.3 + own:NextNumber() * 1.2 * s
			else
				t += (1.5 + own:NextNumber() * 2.5) * s
			end
		end
	end
	-- two reed clumps on the rim of either long side: a tuft, 3-5 blades leaning out, cattail heads on the
	-- tallest; the blades' feet stand in the tuft
	local reedColor = shade((st :: any).leaf or hex("#7F8F5A"), 0.8)
	local headColor = hex("#6B4A2E")
	for c = 1, 2 do
		local d = reedDraws[c]
		local side = if d[2] < 0.5 then 1 else 2
		local r = rows[if side == 1 then 1 else nRows]
		local x = r.x0 + (0.2 + d[1] * 0.6) * (r.x1 - r.x0)
		local zEdge = if side == 1 then r.z0 else r.z1
		local out = if side == 1 then -1 else 1
		local base = Vector3.new(x, 0, zEdge + out * 0.9 * s)
		local yawT = own:NextNumber() * math.pi
		block(
			m,
			`ReedTuft{c}`,
			cf,
			Vector3.new(1.3 * s, 0.35, 1 * s),
			base.X,
			-0.1,
			base.Z,
			yawT,
			shade(reedColor, 0.85),
			M.LeafyGrass
		)
		local blades = own:NextInteger(3, 5)
		local tallest, tallH, tallCf = 0, 0, CFrame.identity
		for bl = 1, blades do
			local h = (1.8 + d[3] * 0.8 + own:NextNumber() * 1.4) * s
			local a = own:NextNumber() * math.pi * 2
			local foot = base + Vector3.new(math.cos(a), 0, math.sin(a)) * 0.35 * s
			local lean =
				CFrame.Angles(math.rad((own:NextNumber() - 0.5) * 22), 0, math.rad((own:NextNumber() - 0.5) * 22))
			local bcf = cf * CFrame.new(foot.X, 0.1, foot.Z) * lean * CFrame.new(0, h / 2, 0)
			Kit.part(m, `Reed{c}_{bl}`, Vector3.new(0.22, h, 0.22), bcf, reedColor, { material = M.LeafyGrass })
			if h > tallH then
				tallest, tallH, tallCf = bl, h, bcf
			end
		end
		if tallest > 0 then
			Kit.part(
				m,
				`Cattail{c}`,
				Vector3.new(0.4, 0.95 * s, 0.4),
				tallCf * CFrame.new(0, tallH / 2 - 0.3 * s, 0),
				headColor,
				{ material = M.SmoothPlastic }
			)
		end
	end
end

EXTRA.frozenPond = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	if Kit.square then
		squarePond(m, cf, s, st, rng)
		return finish(m, pos, yaw, "FrozenPond")
	end
	local ice = (st :: any).ice or hex("#A9D3F2")
	local frost = (st :: any).frost or hex("#E4ECF6")
	-- organic ice sheet (overlapping discs in a 22 x 15 oval) on a snow rim with the same outline; the
	-- ice starts a layer step above the rim's highest disc (Props.discs), so the two never flicker
	local layout = Props.discLayout(22 * s, 15 * s, rng)
	local _, rimTop = Props.discs(m, "Rim", cf, layout, 5 * s, 0, 0.5 * s, frost, M.Snow)
	Props.discs(m, "Ice", cf, layout, 0, rimTop + Props.LAYER_STEP - 0.3 * s, 0.3 * s, ice, M.Ice)
	-- no crack bars (owner 2026-12-04: they read as sticks lying on the ice); the old draws are still
	-- taken, so the rest of the scatter keeps its layout
	for _ = 1, 3 do
		rng:NextInteger(1, #layout)
		for _ = 1, 4 do
			rng:NextNumber()
		end
	end
	local reedColor = shade((st :: any).leaf or hex("#7F8F5A"), 0.8)
	for k = 1, 2 do
		local x, z = (rng:NextNumber() - 0.5) * 18 * s, (if rng:NextNumber() < 0.5 then -1 else 1) * 7.5 * s
		block(
			m,
			`Reed{k}`,
			cf,
			Vector3.new(0.4, (2 + rng:NextNumber() * 1.5) * s, 0.4),
			x,
			0.3,
			z,
			k,
			reedColor,
			M.LeafyGrass
		)
	end
	return finish(m, pos, yaw, "FrozenPond")
end

-- The Grotto's pond (owner 2026-12-09: "make a proper little pond"; 2026-12-08: no round shapes in
-- world models, a liquid reads as a liquid). Open dark water in a stepped outline of 3-4 butted rows,
-- widest in the middle. The water is one box over the rows' whole extent and the bed one box under it
-- (no seams show through the surface, as the Radiant Scar's pool); bank pieces a little higher than the
-- water cover everything outside the rows, and a lower step runs round the bank down to the snow, so
-- the pond sits in a low snow bank. The bed's dark shows through the water, light stone shelves lie
-- along some ends in the shallows, a shelf of ice clings to one shore and a floe drifts (the freeze);
-- stones and small mushrooms stand on the bank in uneven clumps. The water does not collide: a player
-- wades to the bed. Heights (studs over the snow): the bed clears the highest thaw patch (0.34).
Scenery.POND = { BED = 0.38, SHELF = 0.56, WATER = 0.7, BANK = 0.88, STEP = 0.44 }
Scenery.POND_WATER = hex("#4660B4")
local SHALLOWS = hex("#A9A6C8")

EXTRA.grottoPond = function(parent, name, pos, yaw, s, st, rng)
	local P = Scenery.POND
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = st.stone or hex("#5A4E72")
	local snow = (st :: any).frost or hex("#E4ECF6")
	local floeColor = ((st :: any).ice or hex("#A9D3F2")):Lerp(Color3.new(1, 1, 1), 0.45)
	type Row = { w: number, d: number, x: number, z: number }
	local rows: { Row } = {}
	for _ = 1, rng:NextInteger(3, 4) do
		table.insert(rows, {
			w = (7 + rng:NextNumber() * 7) * s,
			d = (2.6 + rng:NextNumber() * 1.4) * s,
			x = (rng:NextNumber() - 0.5) * 3 * s,
			z = 0,
		})
	end
	-- widest rows in the middle: sorted, then dealt out alternately to either end; each row shares at
	-- least 3 s of its length with its neighbour (one body of water)
	table.sort(rows, function(a, c)
		return a.w > c.w
	end)
	local order: { Row } = {}
	for k, row in rows do
		if k % 2 == 1 then
			table.insert(order, row)
		else
			table.insert(order, 1, row)
		end
	end
	local depth = 0
	for k, row in order do
		if k > 1 then
			local a = order[k - 1]
			local room = (a.w + row.w) / 2 - 3 * s
			row.x = math.clamp(row.x, a.x - room, a.x + room)
		end
		depth += row.d
	end
	local x0, x1 = math.huge, -math.huge
	local z = -depth / 2
	for _, row in order do
		row.z = z
		z += row.d
		x0 = math.min(x0, row.x - row.w / 2)
		x1 = math.max(x1, row.x + row.w / 2)
	end
	local z0, z1 = -depth / 2, depth / 2
	local cx, width = (x0 + x1) / 2, x1 - x0
	local rim = 2 * s -- the bank's mean width beyond the rows' outer rectangle

	block(m, "Bed", cf, Vector3.new(width, P.BED + 0.05, depth), cx, -0.05, 0, 0, shade(stone, 0.35))
	-- the water reaches 0.3 under the bank all round, so none of its sides shows
	local water = block(
		m,
		"Water",
		cf,
		Vector3.new(width + 0.6, P.WATER - P.BED, depth + 0.6),
		cx,
		P.BED,
		0,
		0,
		Scenery.POND_WATER
	)
	-- visual review round 1 ("a flat blue tile"): see-through enough for the dark bed and the light
	-- shallows to show, with a sheen
	water.Transparency = 0.45
	water.Reflectance = 0.3
	water.CanCollide = false
	-- visual review round 1 (flat bank slabs showed their seams): each bank piece stands 0-2 terrace
	-- steps (0.14) over the bank height, so neighbours meet as blocky terraces
	local function terrace(): number
		return P.BANK + rng:NextInteger(0, 2) * 0.14
	end
	local function slab(nm: string, xa: number, xb: number, za: number, zb: number, top: number)
		if xb - xa > 0.05 and zb - za > 0.05 then
			block(
				m,
				nm,
				cf,
				Vector3.new(xb - xa, top + 0.05, zb - za),
				(xa + xb) / 2,
				-0.05,
				(za + zb) / 2,
				0,
				snow,
				M.Snow
			)
		end
	end
	-- the bank: every piece reaches its own distance out (0.75-1.35 of the mean), so the outer edge
	-- steps too; a lower step lies along part of some pieces' outer side. `outer` lists each piece's
	-- outer side: its line (along z for a row end, along x for a shore), the line's span and the side.
	type Outer = { alongZ: boolean, at: number, a0: number, a1: number, dir: number, name: string }
	local outers: { Outer } = {}
	local function reach(): number
		return rim * (0.75 + rng:NextNumber() * 0.6)
	end
	local rowEnds: { { k: number, side: number, width: number } } = {}
	for k, row in order do
		local rl, rr = reach(), reach()
		slab(`BankL{k}`, x0 - rl, row.x - row.w / 2, row.z, row.z + row.d, terrace())
		slab(`BankR{k}`, row.x + row.w / 2, x1 + rr, row.z, row.z + row.d, terrace())
		table.insert(outers, { alongZ = true, at = x0 - rl, a0 = row.z, a1 = row.z + row.d, dir = -1, name = `L{k}` })
		table.insert(outers, { alongZ = true, at = x1 + rr, a0 = row.z, a1 = row.z + row.d, dir = 1, name = `R{k}` })
		table.insert(rowEnds, { k = k, side = -1, width = row.x - row.w / 2 - (x0 - rl) })
		table.insert(rowEnds, { k = k, side = 1, width = x1 + rr - (row.x + row.w / 2) })
	end
	-- the shores beyond the end rows, in two pieces of their own reach each, spanning the end row's
	-- bank pieces (whose outer faces they meet edge to edge)
	for _, shore in { { dir = -1, row = order[1], k = 1 }, { dir = 1, row = order[#order], k = #order } } do
		local left = outers[2 * shore.k - 1].at
		local right = outers[2 * shore.k].at
		local split = left + (right - left) * (0.35 + rng:NextNumber() * 0.3)
		for j, span in { { left, split }, { split, right } } do
			local r = reach()
			local zEdge = if shore.dir < 0 then z0 else z1
			local zOut = zEdge + shore.dir * r
			local nm = `{if shore.dir < 0 then "S" else "N"}{j}`
			slab(`Bank{nm}`, span[1], span[2], math.min(zEdge, zOut), math.max(zEdge, zOut), terrace())
			table.insert(outers, { alongZ = false, at = zOut, a0 = span[1], a1 = span[2], dir = shore.dir, name = nm })
		end
	end
	for _, o in outers do
		if rng:NextNumber() < 0.55 then
			local len = o.a1 - o.a0
			local sl = len * (0.5 + rng:NextNumber() * 0.5)
			local sa = o.a0 + (len - sl) * rng:NextNumber()
			local sw = (0.8 + rng:NextNumber() * 0.7) * s
			local inner, outerAt = o.at, o.at + o.dir * sw
			local lo, hi = math.min(inner, outerAt), math.max(inner, outerAt)
			if o.alongZ then
				slab(`Step{o.name}`, lo, hi, sa, sa + sl, P.STEP)
			else
				slab(`Step{o.name}`, sa, sa + sl, lo, hi, P.STEP)
			end
		end
	end

	-- shallows: a light stone shelf just under the water along most row ends, 0.3 into the bank, so the
	-- water is light at its edges and dark over the deep bed (visual review round 2: Rock's texture
	-- renders near black here and hid the shelves; smooth stone keeps them light)
	for k, row in order do
		for _, side in { -1, 1 } do
			if rng:NextNumber() < 0.85 then
				local sw = (0.9 + rng:NextNumber() * 0.9) * s
				local sd = row.d * (0.5 + rng:NextNumber() * 0.4)
				local sz = row.z + (row.d - sd) * rng:NextNumber()
				local edge = row.x + side * row.w / 2
				block(
					m,
					`Shelf{k}{if side < 0 then "L" else "R"}`,
					cf,
					Vector3.new(sw + 0.3, P.SHELF - P.BED + 0.1, sd),
					edge - side * (sw - 0.3) / 2,
					P.BED - 0.1,
					sz + sd / 2,
					0,
					SHALLOWS
				)
			end
		end
	end

	-- the freeze: a shelf of ice along the south or north shore (0.3 into the bank) and a loose floe
	do
		local north = rng:NextNumber() < 0.5
		local row = if north then order[#order] else order[1]
		local fw = row.w * (0.35 + rng:NextNumber() * 0.25)
		local fd = (1.4 + rng:NextNumber() * 1.0) * s
		local fx = row.x + (rng:NextNumber() - 0.5) * (row.w - fw)
		local fz = if north then z1 - fd / 2 + 0.15 else z0 + fd / 2 - 0.15
		local shelf = block(
			m,
			"IceShelf",
			cf,
			Vector3.new(fw, 0.24, fd + 0.3),
			fx,
			P.WATER - 0.14,
			fz,
			(rng:NextNumber() - 0.5) * 0.16,
			floeColor,
			M.Ice
		)
		shelf.Transparency = 0.1
		local mid = order[math.floor(#order / 2) + 1]
		local lw, ld = (1.3 + rng:NextNumber() * 0.9) * s, (1.0 + rng:NextNumber() * 0.8) * s
		local lx = mid.x + (rng:NextNumber() - 0.5) * math.max(mid.w - 2 * lw, 0)
		local lz = mid.z + mid.d / 2 + (rng:NextNumber() - 0.5) * math.max(mid.d - 2 * ld, 0)
		local floe = block(
			m,
			"Floe",
			cf,
			Vector3.new(lw, 0.2, ld),
			lx,
			P.WATER - 0.12,
			lz,
			rng:NextNumber() * math.pi,
			floeColor,
			M.Ice
		)
		floe.Transparency = 0.1
	end

	-- shore rocks: two short runs of 2-3 rocks on the water's edge, half in the water, standing on
	-- the bed and rising over the bank (a row end or a shore each, chosen at random)
	type Edge = { alongZ: boolean, at: number, a0: number, a1: number, dir: number }
	local edges: { Edge } = {}
	for _, row in order do
		table.insert(edges, { alongZ = true, at = row.x - row.w / 2, a0 = row.z, a1 = row.z + row.d, dir = -1 })
		table.insert(edges, { alongZ = true, at = row.x + row.w / 2, a0 = row.z, a1 = row.z + row.d, dir = 1 })
	end
	local first, last = order[1], order[#order]
	table.insert(edges, { alongZ = false, at = z0, a0 = first.x - first.w / 2, a1 = first.x + first.w / 2, dir = -1 })
	table.insert(edges, { alongZ = false, at = z1, a0 = last.x - last.w / 2, a1 = last.x + last.w / 2, dir = 1 })
	for i = #edges, 2, -1 do
		local j = rng:NextInteger(1, i)
		edges[i], edges[j] = edges[j], edges[i]
	end
	local rockNo = 0
	for run = 1, 2 do
		local e = edges[run]
		local t = e.a0 + rng:NextNumber() * 0.35 * (e.a1 - e.a0)
		for _ = 1, rng:NextInteger(2, 3) do
			local along = (1.1 + rng:NextNumber() * 0.7) * s
			local across = (1.1 + rng:NextNumber() * 0.5) * s
			if t + along > e.a1 then
				break
			end
			rockNo += 1
			local c = t + along / 2
			-- centred on the water's edge (up to 0.2 s either way): half in the water
			local off = e.at + e.dir * (rng:NextNumber() - 0.5) * 0.4 * s
			local size = if e.alongZ
				then Vector3.new(across, P.BANK - P.BED + (0.6 + rng:NextNumber() * 0.6) * s, along)
				else Vector3.new(along, P.BANK - P.BED + (0.6 + rng:NextNumber() * 0.6) * s, across)
			block(
				m,
				`Rock{rockNo}`,
				cf,
				size,
				if e.alongZ then off else c,
				P.BED - 0.05,
				if e.alongZ then c else off,
				(rng:NextNumber() - 0.5) * 0.5,
				-- light lilac boulders: the zone's stone colour reads near black on the Rock texture
				shade(stone, 1.7 + rng:NextNumber() * 0.4),
				M.Rock
			)
			t += along + (0.05 + rng:NextNumber() * 0.5) * s
		end
	end

	-- a clump of 2-3 small mushrooms on the widest bank piece by a row end, each wholly on the bank
	table.sort(rowEnds, function(a, c)
		return a.width > c.width
	end)
	local site = rowEnds[1]
	local row = order[site.k]
	local edge = row.x + site.side * row.w / 2
	local placed: { Vector3 } = {}
	for _ = 1, rng:NextInteger(2, 3) do
		local cap = (1.0 + rng:NextNumber() * 0.5) * s
		local hd = cap * 0.72
		if site.width < 2 * hd + 0.2 or row.d < 2 * hd + 0.2 then
			break
		end
		for _ = 1, 6 do
			local px = edge + site.side * (hd + 0.1 + rng:NextNumber() * (site.width - 2 * hd - 0.2))
			local pz = row.z + hd + 0.1 + rng:NextNumber() * (row.d - 2 * hd - 0.2)
			local free = true
			for _, q in placed do
				if math.max(math.abs(q.X - px), math.abs(q.Z - pz)) < q.Y + hd + 0.15 then
					free = false
				end
			end
			if free then
				table.insert(placed, Vector3.new(px, hd, pz))
				local n = #placed
				local stemH = (0.9 + rng:NextNumber() * 0.9) * s
				local turn = rng:NextNumber() * math.pi
				local capColor = SHROOM[rng:NextInteger(1, #SHROOM)]
				local base = P.BANK - 0.05
				block(
					m,
					`ShroomStem{n}`,
					cf,
					Vector3.new(0.4 * cap, stemH, 0.4 * cap),
					px,
					base,
					pz,
					turn,
					hex("#E8DCF2")
				)
				block(m, `ShroomCap{n}`, cf, Vector3.new(cap, 0.35 * cap, cap), px, base + stemH, pz, turn, capColor)
				block(
					m,
					`ShroomTop{n}`,
					cf,
					Vector3.new(0.6 * cap, 0.25 * cap, 0.6 * cap),
					px,
					base + stemH + 0.35 * cap,
					pz,
					turn + 0.7,
					shade(capColor, 1.1)
				)
				break
			end
		end
	end
	return finish(m, pos, yaw, "GrottoPond")
end

-- Raised flower bed: stone kerb, soil, a bush and flowers in two colours (lobby garden).
EXTRA.planter = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local w, d = (7 + rng:NextNumber() * 4) * s, (4 + rng:NextNumber() * 2) * s
	local stone = (st :: any).trim or hex("#EADBC0")
	block(m, "Kerb", cf, Vector3.new(w, 1.4, d), 0, 0, 0, 0, stone, M.Cobblestone)
	block(m, "Soil", cf, Vector3.new(w - 0.8, 0.3, d - 0.8), 0, 1.25, 0, 0, hex("#5A3E2A"), M.Ground)
	local leaf = (st :: any).leaf or hex("#6DB04C")
	block(m, "Bush", cf, Vector3.new(2.4, 1.8, 2.2) * s, -w * 0.25, 1.4, 0, 0.4, leaf, M.LeafyGrass)
	local colors = { hex("#F2D04E"), hex("#F06A6A"), hex("#F7F0FF"), hex("#8FB8F0") }
	local c1 = colors[rng:NextInteger(1, #colors)]
	local c2 = colors[rng:NextInteger(1, #colors)]
	for k = 1, 5 do
		local x = -w * 0.05 + rng:NextNumber() * w * 0.42
		local z = (rng:NextNumber() - 0.5) * (d - 1.6)
		block(m, `Stem{k}`, cf, Vector3.new(0.25, 0.8, 0.25), x, 1.4, z, 0, shade(leaf, 0.8), M.LeafyGrass)
		block(
			m,
			`Bloom{k}`,
			cf,
			Vector3.new(0.7, 0.5, 0.7),
			x,
			2.15,
			z,
			k,
			if k % 2 == 0 then c1 else c2,
			M.SmoothPlastic
		)
	end
	return finish(m, pos, yaw, "Planter")
end

EXTRA.bench = function(parent, name, pos, yaw, s, st, _rng)
	local m = Props.bench(parent, name, pos, yaw, st)
	m:ScaleTo(math.clamp(s, 0.8, 1.25))
	return m
end

-- An igloo at player scale (owner 2026-12-08, design/owner-input/2026-12-08-houses-scale.md: every
-- house-like building at a normal scale; the rev 9 igloo was 6.6 studs tall with a 2.2-stud door, a
-- doll-house next to the avatar): stepped snow rings 13.2 tall and 18 across, an entrance passage 4
-- wide and 7.8 tall between two snow cheeks under a lintel slab, and the dark way in 3.4 studs deep
-- inside it (a recess with cheeks, not a painted hole: LogicLint). The scale only varies a little
-- (0.95-1.1): a bigger igloo would tower over its cluster.
EXTRA.igloo = function(parent, name, pos, yaw, s, _st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local k = math.clamp(s, 0.95, 1.1)
	local snow = hex("#E8EFF8")
	-- the rings: the second square with the first (Studio review 2026-12-09, V11: turned 45 degrees, its
	-- corner reached 10.75 out, through the door at 9.6, and cut a white wedge into the dark doorway, which
	-- read as a "U"), the third turned (its corner, 7.35 out, stays inside the second's face at 7.5 and
	-- behind the passage) and the cap square on it
	block(m, "Ring1", cf, Vector3.new(18, 4, 18) * k, 0, 0, 0, 0, snow, M.Snow)
	block(m, "Ring2", cf, Vector3.new(15, 4, 15) * k, 0, 4 * k, 0, 0, shade(snow, 0.97), M.Snow)
	block(m, "Ring3", cf, Vector3.new(10.4, 3.2, 10.4) * k, 0, 8 * k, 0, math.rad(45), snow, M.Snow)
	block(m, "Cap", cf, Vector3.new(6, 2, 6) * k, 0, 11.2 * k, 0, 0, shade(snow, 0.97), M.Snow)
	-- the passage: cheeks from the dome's face out to 13 studs, a lintel slab over them
	for i, sx in { -1, 1 } do
		block(m, `Tunnel{i}`, cf, Vector3.new(1.4, 7.8, 6) * k, sx * 2.7 * k, 0, -10 * k, 0, shade(snow, 0.98), M.Snow)
	end
	block(m, "TunnelTop", cf, Vector3.new(6.8, 1.2, 6) * k, 0, 7.8 * k, -10 * k, 0, snow, M.Snow)
	block(m, "Door", cf, Vector3.new(4, 7.8, 0.2) * k, 0, 0, -9.6 * k, 0, hex("#2E3A4E"))
	m:SetAttribute("FrontClear", 13 * k) -- the passage's mouth (Scenery.cluster keeps it free)
	return finish(m, pos, yaw, "Igloo")
end

EXTRA.goldTree = function(parent, name, pos, yaw, s, st, _rng)
	local m = Props.tree(parent, name, pos, yaw, s, st)
	m:SetAttribute("PropKind", "GoldTree")
	return m
end

EXTRA.pillar = function(parent, name, pos, yaw, s, st, _rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone, gold = st.stone or hex("#E6E1D3"), hex("#E0A93A")
	block(m, "Base", cf, Vector3.new(3.4, 0.8, 3.4) * s, 0, 0, 0, 0, stone, M.Marble)
	block(m, "Ring", cf, Vector3.new(2.8, 0.4, 2.8) * s, 0, 0.8 * s, 0, 0, gold, M.Foil)
	block(m, "Shaft", cf, Vector3.new(2, 9, 2) * s, 0, 1.2 * s, 0, 0, stone, M.Marble)
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2 + math.pi / 4
		block(
			m,
			`Flute{i}`,
			cf,
			Vector3.new(0.3, 8.4, 0.3) * s,
			math.cos(a) * 1.05 * s,
			1.5 * s,
			math.sin(a) * 1.05 * s,
			0,
			shade(stone, 0.92),
			M.Marble
		)
	end
	block(m, "Capital", cf, Vector3.new(3.2, 0.9, 3.2) * s, 0, 10.2 * s, 0, 0, gold, M.Foil)
	return finish(m, pos, yaw, "Pillar")
end

EXTRA.pillarBroken = function(parent, name, pos, yaw, s, st, rng)
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone = st.stone or hex("#E6E1D3")
	local ivy = hex("#6FA34E")
	-- stepped plinth, a shaft snapped off at an angle, its fallen drum and a few loose chips
	block(m, "Base", cf, Vector3.new(3.6, 0.6, 3.6) * s, 0, 0, 0, 0, shade(stone, 0.94), M.Marble)
	block(m, "Base2", cf, Vector3.new(2.9, 0.4, 2.9) * s, 0, 0.6 * s, 0, 0, stone, M.Marble)
	block(m, "Shaft", cf, Vector3.new(2, 3.4, 2) * s, 0, 1 * s, 0, 0, stone, M.Marble)
	block(m, "Snap1", cf, Vector3.new(1.2, 1.3, 2) * s, -0.4 * s, 4.4 * s, 0, 0, stone, M.Marble)
	block(m, "Snap2", cf, Vector3.new(0.7, 0.7, 1.1) * s, -0.6 * s, 5.7 * s, 0.3 * s, 0.3, shade(stone, 0.96), M.Marble)
	local drum = Kit.part(
		m,
		"Drum",
		Vector3.new(4.2, 2, 2) * s,
		cf * CFrame.new(2.8 * s, 1 * s, 2.4 * s) * CFrame.Angles(0, 1.1 + rng:NextNumber() * 0.6, 0),
		stone,
		{ material = M.Marble, shape = Enum.PartType.Cylinder }
	)
	drum.CastShadow = true
	block(m, "Chip1", cf, Vector3.new(0.8, 0.5, 0.7) * s, -2.2 * s, 0, 1.6 * s, 0.7, shade(stone, 0.9), M.Marble)
	block(m, "Chip2", cf, Vector3.new(0.5, 0.4, 0.6) * s, 1.2 * s, 0, -2.3 * s, 1.9, shade(stone, 0.9), M.Marble)
	-- ivy creeping up one face: two thin strands of different height and a leafy tuft at the foot
	block(m, "IvyStrand1", cf, Vector3.new(0.5, 2.6, 0.12) * s, -0.4 * s, 1 * s, -1.04 * s, 0, ivy, M.LeafyGrass)
	block(
		m,
		"IvyStrand2",
		cf,
		Vector3.new(0.4, 1.5, 0.12) * s,
		0.45 * s,
		1 * s,
		-1.04 * s,
		0,
		shade(ivy, 1.08),
		M.LeafyGrass
	)
	block(
		m,
		"IvyTuft",
		cf,
		Vector3.new(1.4, 0.5, 0.9) * s,
		-0.1 * s,
		0.6 * s,
		-1.6 * s,
		0.2,
		shade(ivy, 0.94),
		M.LeafyGrass
	)
	return finish(m, pos, yaw, "PillarBroken")
end

EXTRA.urn = function(parent, name, pos, yaw, s, st, _rng)
	-- a gold-banded vessel on a marble foot: foot, belly, shoulder band, neck, lip and two handles
	local m = Kit.model(parent, name)
	local cf = frame(pos, yaw)
	local stone, gold = st.stone or hex("#E6E1D3"), hex("#E0A93A")
	cyl(m, "Foot", cf, 1.8 * s, 0.5 * s, stone, M.Marble)
	cyl(m, "Stem", cf * CFrame.new(0, 0.5 * s, 0), 1 * s, 0.5 * s, stone, M.Marble)
	cyl(m, "Belly", cf * CFrame.new(0, 1 * s, 0), 2.6 * s, 1.8 * s, stone, M.Marble)
	cyl(m, "Band", cf * CFrame.new(0, 2.2 * s, 0), 2.75 * s, 0.35 * s, gold, M.Foil)
	cyl(m, "Shoulder", cf * CFrame.new(0, 2.55 * s, 0), 2 * s, 0.45 * s, stone, M.Marble)
	cyl(m, "Neck", cf * CFrame.new(0, 3 * s, 0), 1.1 * s, 0.7 * s, stone, M.Marble)
	cyl(m, "Lip", cf * CFrame.new(0, 3.7 * s, 0), 1.6 * s, 0.3 * s, gold, M.Foil)
	for side = -1, 1, 2 do
		block(m, `Handle{side}`, cf, Vector3.new(0.35, 1.3, 0.35) * s, side * 1.25 * s, 2.3 * s, 0, 0, gold, M.Foil)
	end
	return finish(m, pos, yaw, "Urn")
end

-- Placement registry for the area being built: positions per prop id. `place` nudges a prop that
-- would continue or complete an evenly spaced line of its own kind (prevention; PlacementLint is
-- the check).
local registry: { [string]: { Vector3 } } = {}
local heroUse: { [string]: number } = {}
-- spec rev 137: the bloom field of the area being built (the Sanctuary), nil elsewhere
local bloom: Hallow.Field? = nil

-- the Sanctuary's woodland species and crystal growths (world/Hallow)
for kind, build in Hallow.PROPS do
	EXTRA[kind] = build
end

function Scenery.resetRegistry()
	table.clear(registry)
	table.clear(heroUse)
	bloom = nil
end

-- Spec rev 137: while set, every prop placed takes its stage from the field (world/Hallow): its id may
-- change (ice to crystal in the bloom, crystal to woodland outside it) and Hallow.dress gives it the
-- stage's look. Biome sets it for the Sanctuary and clears it when the zone is built.
function Scenery.setHallow(f: Hallow.Field?)
	bloom = f
end

-- Hero kind for the next cluster: random from the style list, but a kind listed once may lead at
-- most HERO_CAP clusters per area (many copies of one landmark-ish prop spread by a minimum-gap
-- scatter read as an evenly spaced pattern; PlacementLint "even").
Scenery.HERO_CAP = 4
local function pickHero(heroes: { string }, rng: Random): string
	local listed: { [string]: number } = {}
	for _, k in heroes do
		listed[k] = (listed[k] or 0) + 1
	end
	for _ = 1, 8 do
		local k = heroes[rng:NextInteger(1, #heroes)]
		if (heroUse[k] or 0) < Scenery.HERO_CAP * listed[k] then
			heroUse[k] = (heroUse[k] or 0) + 1
			return k
		end
	end
	-- every kind at its cap: the least used one
	local best, bestUse = heroes[1], math.huge
	for k, n in listed do
		local use = (heroUse[k] or 0) / n
		if use < bestUse then
			best, bestUse = k, use
		end
	end
	heroUse[best] = (heroUse[best] or 0) + 1
	return best
end
Scenery.pickHero = pickHero

local function flatV(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Scenery.formsLine(list: { Vector3 }, p: Vector3): boolean
	for i = 1, #list do
		for j = 1, #list do
			if i ~= j then
				local a, c = list[i], list[j]
				local d = flatV(c - a).Magnitude
				if d >= 1 and d <= 60 then
					-- p continues a -> c
					if flatV(p - (c + (c - a))).Magnitude <= math.max(2, 0.25 * d) then
						return true
					end
					-- p sits halfway between a and c
					if j > i and flatV(p - (a + c) / 2).Magnitude <= math.max(2, 0.25 * d / 2) then
						return true
					end
				end
			end
		end
	end
	return false
end

local function settle(kind: string, pos: Vector3, rng: Random): Vector3
	local list = registry[kind]
	if not list then
		list = {}
		registry[kind] = list
	end
	-- a nudged lantern must still keep its distance from every other lantern (the cluster checked
	-- only the spot before the nudge: two lamps ended up 16 studs apart)
	local function fits(q: Vector3): boolean
		return not Scenery.formsLine(list, q) and (kind ~= "lamp" or Props.lampFree(q))
	end
	local p = pos
	if not fits(p) then
		for k = 1, 16 do
			local a = rng:NextNumber() * math.pi * 2
			local q = pos + Vector3.new(math.cos(a), 0, math.sin(a)) * (3 + k * 0.8)
			if fits(q) then
				p = q
				break
			end
		end
	end
	table.insert(list, p)
	return p
end

-- One entry point for any prop id (library or biome-specific).
function Scenery.place(
	kind: string,
	parent: Instance,
	name: string,
	pos: Vector3,
	yaw: number,
	s: number,
	b: Biome,
	rng: Random
): Model
	-- spec rev 137: in the Sanctuary the bloom decides what grows here and how far it has turned
	local field = bloom
	local stage = if field then Hallow.stage(field, pos) else Hallow.WILD
	if field then
		kind = Hallow.swap(kind, stage)
	end
	pos = settle(kind, pos, rng)
	-- no lamp-free spot near the asked one: a rock stands there instead of a second lantern
	if kind == "lamp" and not Props.lampFree(pos) then
		kind = "rock"
	end
	-- the Forge's loose rock is its own warm boulder (F06); swapped after `settle`, so the spots and the
	-- draws stay the same
	if kind == "rock" and b.id == "forge" then
		kind = "lavaRock"
	end
	local style = Scenery.STYLE[b.id]
	local st = style.props
	if field and kind == "frozenPond" and stage == Hallow.HALLOWED then
		st = Hallow.pondStyle(st)
	end
	local m: Model
	local extra = EXTRA[kind]
	if extra then
		m = extra(parent, name, pos, yaw, s, st, rng)
	elseif kind == "tree" then
		m = Props.tree(parent, name, pos, yaw, s, st)
	elseif kind == "pine" then
		m = Props.pine(parent, name, pos, yaw, s, st)
	elseif kind == "birch" then
		m = Props.birch(parent, name, pos, yaw, s, st)
	elseif kind == "bush" then
		m = Props.bush(parent, name, pos, yaw, s, st)
	elseif kind == "rock" then
		m = Props.rock(parent, name, pos, yaw, s, st)
	elseif kind == "crate" then
		m = Props.crate(parent, name, pos, yaw, s, st)
	elseif kind == "barrel" then
		m = Props.barrel(parent, name, pos, yaw, s, st)
	elseif kind == "lamp" then
		m = Props.lamp(parent, name, pos, yaw, s, st)
	elseif kind == "flowers" then
		m = Props.flowers(parent, name, pos, yaw, s, style.flowerColors, rng)
	else
		error(`unknown prop {kind}`)
	end
	if field then
		Hallow.dress(m, kind, stage, field, rng)
	end
	return m
end

-- A prop a builder no longer keeps (owner 2026-12-09: "Remove the small ponds, except the hub, from the
-- game entirely as decorations"): it is built off the world and destroyed, so it takes exactly the draws
-- from `rng` it always took and every later prop on that stream keeps its place. Only for kinds the bloom
-- does not dress (Hallow.dress would count it), such as the ponds.
function Scenery.skip(kind: string, pos: Vector3, yaw: number, s: number, b: Biome, rng: Random)
	local holder = Instance.new("Folder")
	Scenery.place(kind, holder, "Skipped", pos, yaw, s, b, rng)
	holder:Destroy()
end

-- Footprint radius of a prop id at scale 1 (used to keep cluster members apart).
local RADIUS: { [string]: number } = {
	tree = 5,
	birch = 4,
	pine = 5,
	snowPine = 5,
	goldTree = 5,
	palm = 4,
	coral = 3,
	mushroom = 4,
	crystal = 2.5,
	spire = 3,
	bigRock = 6,
	orePile = 3.5,
	hoodoo = 3,
	amberOutcrop = 4,
	logPile = 3.5,
	igloo = 12, -- player scale (rev 9: 6)
	iceShard = 3,
	frozenPond = 13,
	grottoPond = 13,
	planter = 5,
	bench = 3,
	pillar = 2.5,
	pillarBroken = 4,
	lavaPool = 4.5,
	basaltColumns = 4,
	obsidian = 2.5,
	charredTree = 3,
	-- spec rev 137, the Sanctuary's woodland and its bloom (world/Hallow)
	willow = 5,
	rowan = 4,
	fir = 3.5, -- spec rev 143
	juniper = 2.5,
	boulder = 3,
	crystalBloom = 3.5,
	crystalSprout = 1.5,
	lightLily = 2.2, -- three stems spread round with wide blooms (review round 3: lilies cut into boulders)
	snowdrop = 2.2,
}

function Scenery.radius(kind: string): number
	return RADIUS[kind] or 2
end

-- ---------------------------------------------------------------------------------------------
-- Clusters: a hero prop with 2-4 companions at uneven angles and distances.

Scenery.TALL = {
	spire = true,
	pine = true,
	snowPine = true,
	palm = true,
	goldTree = true,
	pillar = true,
	birch = true,
	tree = true,
	mushroom = true,
	hoodoo = true,
	basaltColumns = true,
	charredTree = true,
	willow = true,
	rowan = true,
	fir = true,
	crystalBloom = true,
} :: { [string]: boolean }

-- Small props of these zones are scaled up so they read as objects at phone size (visual review #7).
-- The Sanctuary's undergrowth (spec rev 137: junipers, boulders, stumps) is already shrub-sized; its
-- old urns needed 1.3.
Scenery.SMALL_SCALE = { coral = 1.45, grotto = 1.55, sanctum = 1.15 } :: { [string]: number }

function Scenery.cluster(
	parent: Instance,
	name: string,
	b: Biome,
	center: Vector3,
	rng: Random,
	heroKind: string?,
	heroScale: number?
)
	local style = Scenery.STYLE[b.id]
	local f = Kit.folder(parent, name)
	local hero = heroKind or pickHero(style.heroes, rng)
	-- tall heroes grow less, so an enlarged one never walls off the view (visual re-review)
	local hs = if heroScale
		then (if Scenery.TALL[hero] then 1 + (heroScale - 1) * 0.45 else heroScale)
		else (0.85 + rng:NextNumber() * 0.6)
	local small = Scenery.SMALL_SCALE[b.id] or 1
	local heroModel = Scenery.place(hero, f, "Hero", center, rng:NextNumber() * math.pi * 2, hs, b, rng)
	-- a hero with a way in (`FrontClear`: studs out along its look, an igloo's passage) keeps its
	-- companions out of a 40-degree sector in front of it, so no drift stands in the doorway
	local frontClear = heroModel:GetAttribute("FrontClear")
	local heroAt = heroModel.WorldPivot
	local n = rng:NextInteger(2, 5)
	local start = rng:NextNumber() * math.pi * 2
	local used: { Vector3 } = { center }
	-- spec rev 137 review round 3: in the Sanctuary companions 3 studs apart cut into each other (lilies
	-- into boulders); there two companions keep 0.9 x the sum of their footprint radii at their largest
	-- scale, the kind the bloom turns them into (other zones unchanged)
	local field = bloom
	local reach: { number } = { 0 }
	for i = 1, n do
		local kind = style.smalls[rng:NextInteger(1, #style.smalls)]
		-- uneven angular gaps and distances (no ring, no row)
		local a = start + i * (1.1 + rng:NextNumber() * 1.3)
		local dist = Scenery.radius(hero) * hs + 1.5 + rng:NextNumber() * 4
		local p = center + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		-- a lantern lights a spot: never a second one in the cluster or near any other lantern
		if kind == "lamp" and not Props.lampFree(p) then
			kind = style.smalls[1]
		end
		local r = 0
		if field then
			r = Scenery.radius(Hallow.swap(kind, Hallow.stage(field, p))) * 1.3 * small
		end
		local ok = true
		for j, q in used do
			local gap = if field and j > 1 then (r + reach[j]) * 0.9 else 3
			if (q - p).Magnitude < gap then
				ok = false
			end
		end
		if ok and type(frontClear) == "number" then
			local v = Vector3.new(p.X - heroAt.X, 0, p.Z - heroAt.Z)
			if v.Magnitude < frontClear + 4 and v.Unit:Dot(heroAt.LookVector) > math.cos(math.rad(40)) then
				ok = false
			end
		end
		if ok then
			table.insert(used, p)
			table.insert(reach, r)
			Scenery.place(
				kind,
				f,
				`{kind}{i}`,
				p,
				rng:NextNumber() * math.pi * 2,
				(0.7 + rng:NextNumber() * 0.6) * small,
				b,
				rng
			)
		end
	end
end

-- A freed pond spot's clump (owner 2026-12-09: no small ponds outside the hub; the freed spots take the
-- zone's own decor). Studio review of build 48 (Coral Spot1: one thin palm and two starfish on open snow
-- read sparse): a spot gets a full clump of the zone's decor in different kinds and sizes, closer together
-- than a scatter cluster: the hero (from `heroes`), a second, smaller hero-sized prop of another kind
-- (`heroes` without the hero's kind and anything wider than MID_MAX; a small when there is none) and two
-- small props of two different kinds, each turned its own way, at uneven angles (1.35-2.35 rad apart, so
-- the gap back to the first is another size) and uneven distances (no ring, no row). Members keep
-- SPOT_APART of their summed footprints apart; with `room` (a Scar pocket's clearing) each stays inside it
-- or is left out. Returns how many props stand in the clump.
Scenery.MID_MAX = 6 -- footprint radius: wider heroes (an igloo, a pond) never stand as the second prop
Scenery.SPOT_APART = 0.75
function Scenery.spotCluster(
	parent: Instance,
	name: string,
	b: Biome,
	center: Vector3,
	rng: Random,
	heroes: { string },
	room: number?
): number
	local style = Scenery.STYLE[b.id]
	local f = Kit.folder(parent, name)
	local small = Scenery.SMALL_SCALE[b.id] or 1
	local field = bloom
	-- the footprint radius of a kind at `p` and scale `s` (in the bloom: the kind it turns into there)
	local function foot(kind: string, p: Vector3, s: number): number
		local k = if field then Hallow.swap(kind, Hallow.stage(field, p)) else kind
		return Scenery.radius(k) * s
	end
	local hero = pickHero(heroes, rng)
	local hs = 0.95 + rng:NextNumber() * 0.35
	if Scenery.TALL[hero] then
		hs = 1 + (hs - 1) * 0.45 -- tall heroes grow less (as in a cluster)
	end
	if room then
		hs = math.min(hs, room * 0.7 / Scenery.radius(hero))
	end
	Scenery.place(hero, f, "Hero", center, rng:NextNumber() * math.pi * 2, hs, b, rng)
	local placed: { { p: Vector3, r: number } } = { { p = center, r = foot(hero, center, hs) } }
	-- the companions: a second hero-sized prop, then two smalls of two different kinds
	local mids: { string } = {}
	for _, k in heroes do
		if k ~= hero and Scenery.radius(k) <= Scenery.MID_MAX and not table.find(mids, k) then
			table.insert(mids, k)
		end
	end
	local smalls: { string } = {}
	for _, k in style.smalls do
		if not table.find(smalls, k) then
			table.insert(smalls, k)
		end
	end
	local wantKind: { string } = {}
	local wantScale: { number } = {}
	if #mids > 0 then
		local k = mids[rng:NextInteger(1, #mids)]
		table.insert(wantKind, k)
		table.insert(wantScale, if Scenery.TALL[k] then 0.6 + rng:NextNumber() * 0.2 else 0.7 + rng:NextNumber() * 0.2)
	end
	while #wantKind < 3 and #smalls > 0 do
		local k = table.remove(smalls, rng:NextInteger(1, #smalls)) :: string
		-- a lantern lights a spot: never one near another lantern
		if k ~= "lamp" or Props.lampFree(center) then
			table.insert(wantKind, k)
			table.insert(wantScale, (0.8 + rng:NextNumber() * 0.35) * small)
		end
	end
	local a = rng:NextNumber() * math.pi * 2
	local heroR = placed[1].r
	for i, kind in wantKind do
		if i > 1 then
			a += 1.35 + rng:NextNumber() * 1.0
		end
		-- up to six tries: straight out, then turned a little either way, then (from the fourth) 0.8 the size
		for try = 0, 5 do
			local s = if try >= 3 then wantScale[i] * 0.8 else wantScale[i]
			local turn = if try % 3 == 1 then 0.35 elseif try % 3 == 2 then -0.35 else 0
			local dir = Vector3.new(math.cos(a + turn), 0, math.sin(a + turn))
			local r = foot(kind, center + dir * heroR, s)
			local d = heroR * 0.5 + r * 0.5 + 0.8 + rng:NextNumber() * 2.2
			if room then
				-- inside the clearing: between the hero's trunk and the room's edge
				local d0, d1 = (heroR * 0.5 + r) * Scenery.SPOT_APART, room - r * 0.5
				if d1 < d0 then
					continue
				end
				d = d0 + rng:NextNumber() * (d1 - d0)
			end
			local p = center + dir * d
			r = foot(kind, p, s)
			local ok = true
			for j, q in placed do
				-- the hero's trunk is in its middle: a companion may stand under the edge of its crown
				local need = if j == 1 then (q.r * 0.5 + r) * Scenery.SPOT_APART else (q.r + r) * Scenery.SPOT_APART
				if (q.p - p).Magnitude < need then
					ok = false
				end
			end
			if ok then
				Scenery.place(kind, f, `{kind}{i}`, p, rng:NextNumber() * math.pi * 2, s, b, rng)
				table.insert(placed, { p = p, r = r })
				break
			end
		end
	end
	return #placed
end

-- The Great Freeze (GAME_SPEC §7 rev 3): a hero ice shard with drifts and small shards around it.
function Scenery.iceCluster(parent: Instance, name: string, b: Biome, center: Vector3, rng: Random)
	local f = Kit.folder(parent, name)
	local hs = 1.3 + rng:NextNumber() * 0.9
	Scenery.place("iceShard", f, "Hero", center, rng:NextNumber() * math.pi * 2, hs, b, rng)
	local n = rng:NextInteger(1, 3)
	local start = rng:NextNumber() * math.pi * 2
	for i = 1, n do
		local kind = if rng:NextNumber() < 0.55 then "drift" else "iceShardSmall"
		local a = start + i * (1.2 + rng:NextNumber() * 1.4)
		local dist = 3 * hs + 2 + rng:NextNumber() * 4
		local p = center + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		Scenery.place(kind, f, `{kind}{i}`, p, rng:NextNumber() * math.pi * 2, 0.8 + rng:NextNumber() * 0.7, b, rng)
	end
end

-- Props that keep their own look in the freeze (already icy, flat or tiny).
local NO_FROST: { [string]: boolean } = {
	IceShard = true,
	IceShardSmall = true,
	Drift = true,
	Igloo = true,
	SnowPine = true,
	FrozenPond = true,
	GrottoPond = true,
	Flowers = true,
	LavaPool = true,
	LavaRock = true,
	Shell = true,
	Starfish = true,
	Slag = true,
	-- spec rev 137: the bloom's crystal growths are warm
	CrystalBloom = true,
	CrystalSprout = true,
	LightLily = true,
	Snowdrop = true,
}

-- Spec rev 137: a prop the bloom has wholly transformed (world/Hallow) is warm: no ice shell, no frost.
local function warm(m: Instance): boolean
	return m:GetAttribute("Bloom") == "hallowed"
end

-- Spec rev 137 review round 1: a willow's strands hang into where an ice shell would stand (the shell
-- cut through them); weeping trees are frosted but never encased.
local NO_SHELL: { [string]: boolean } = { Willow = true, WillowTurning = true }

-- Owner 2026-12-08 ("why can only the stem be frozen in ice, but not the cap, and not the whole
-- mushroom? These two variants are needed too"): a frozen mushroom takes one of three ice forms. The
-- stem form is the generic shell below; the cap form holds only the cap in an ice block over a free
-- stem; the whole form wraps the mushroom in a stepped ice mass that follows its shape (a column round
-- the stem under the cap's block, a chunk at its foot), never the clean upright box of a thaw block.
-- Each mushroom takes the form dealt least so far (ties in a shuffled order), so a zone holds about as
-- many of each and neighbours in a clump differ; a cap or whole form whose ice would cut into a
-- neighbour is passed over (the stem shell always fits). The shuffles have their own stream (biome seed
-- + SHROOM_ICE_STREAM): the freeze stream keeps every draw, so the same props freeze as before.
Scenery.SHROOM_ICE = { "stem", "cap", "whole" }
Scenery.SHROOM_ICE_STREAM = 23
local SHROOM_KINDS: { [string]: boolean } = { Mushroom = true, MushroomSmall = true }

-- A part's footprint for the overlap test of the mushroom ice against its neighbours: the rectangle on
-- the ground, along its most level axis and the one square to it, that holds the part's whole shadow
-- (every axis's reach, the tilted ones too: a 14-stud column leaning a degree reaches 0.25 further),
-- and its height range.
type Foot = { c: Vector3, u: Vector3, v: Vector3, hu: number, hv: number, y0: number, y1: number }
local function footOf(cf: CFrame, size: Vector3): Foot
	local axes = { cf.RightVector * size.X / 2, cf.UpVector * size.Y / 2, cf.LookVector * size.Z / 2 }
	local level = cf.RightVector
	for _, dir in { cf.UpVector, cf.LookVector } do
		if math.abs(dir.Y) < math.abs(level.Y) then
			level = dir
		end
	end
	local flat = Vector3.new(level.X, 0, level.Z)
	local u = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(1, 0, 0)
	local v = Vector3.new(-u.Z, 0, u.X)
	local hu, hv, hy = 0, 0, 0
	for _, ax in axes do
		hu += math.abs(ax:Dot(u))
		hv += math.abs(ax:Dot(v))
		hy += math.abs(ax.Y)
	end
	return { c = Vector3.new(cf.X, 0, cf.Z), u = u, v = v, hu = hu, hv = hv, y0 = cf.Y - hy, y1 = cf.Y + hy }
end

local function feetMeet(a: Foot, b: Foot): boolean
	if a.y0 >= b.y1 - 0.05 or b.y0 >= a.y1 - 0.05 then
		return false
	end
	local d = b.c - a.c
	for _, n in { a.u, a.v, b.u, b.v } do
		local ra = a.hu * math.abs(a.u:Dot(n)) + a.hv * math.abs(a.v:Dot(n))
		local rb = b.hu * math.abs(b.u:Dot(n)) + b.hv * math.abs(b.v:Dot(n))
		if math.abs(d:Dot(n)) > ra + rb - 0.05 then
			return false
		end
	end
	return true
end

-- The box in `basis` (a rotation at the mushroom's foot) that holds every corner of `parts`: its local
-- x, y and z ranges, x and z grown by `margin`.
local function fit(basis: CFrame, parts: { BasePart }, margin: number): (number, number, number, number, number, number)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in parts do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local q = basis:PointToObjectSpace(p.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
					lo = Vector3.new(math.min(lo.X, q.X), math.min(lo.Y, q.Y), math.min(lo.Z, q.Z))
					hi = Vector3.new(math.max(hi.X, q.X), math.max(hi.Y, q.Y), math.max(hi.Z, q.Z))
				end
			end
		end
	end
	return lo.X - margin, hi.X + margin, lo.Y, hi.Y, lo.Z - margin, hi.Z + margin
end

-- The ice of the cap and whole forms, stepped like the mushroom (visual review round 1: one block round
-- the cap read as a box on a post): a block round the gills and cap, a smaller block turned with the
-- cap's top round it and the spots, and (whole) a column round the stem under them with a
-- chunk at its foot. Each block is fitted to the parts it holds, so the cap fills it. `base` is the
-- mushroom's pivot (its foot); `turn`, `zf`, `tx`, `tz` are the freeze stream's draws for the shell it
-- would have had. The blocks share one tilt (at most 1.5 degrees, applied before their turns) so they
-- stack face to face. `others` holds the footprints of the parts around: when a block would cut into
-- one, nothing is built and false is returned.
local function shroomIce(
	m: Model,
	form: string,
	base: Vector3,
	turn: number,
	zf: number,
	tx: number,
	tz: number,
	ice: Color3,
	chunkWidth: number,
	others: { { foot: Foot, model: Instance } }
): boolean
	local stem = m:FindFirstChild("Stem") :: BasePart
	local s = stem.Size.X / 1.6
	local margin = 0.12 + 0.06 * s
	local tilt = CFrame.new(base) * CFrame.Angles(tx * 0.6, 0, tz * 0.6)
	local _, yaw = stem.CFrame:ToOrientation()
	-- the ice turns a little off the cap (at most 0.12 rad) so its sides never run along the cap's
	local d = (turn / math.pi - 0.5) * 0.24
	local function frameAt(y: number): CFrame
		return tilt * CFrame.Angles(0, y, 0)
	end
	local function partsNamed(pattern: string): { BasePart }
		local out = {}
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and string.find(p.Name, pattern) then
				table.insert(out, p)
			end
		end
		return out
	end
	type Plan = { name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, tr: number }
	local plans: { Plan } = {}
	local function plan(
		name: string,
		basis: CFrame,
		x0: number,
		x1: number,
		y0: number,
		y1: number,
		z0: number,
		z1: number
	)
		table.insert(plans, {
			name = name,
			size = Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			cf = basis * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
			color = ice,
			mat = M.Ice,
			tr = 0.35,
		})
	end
	local capFrame = frameAt(yaw + d)
	local low = partsNamed("^Gills$")
	table.insert(low, m:FindFirstChild("Cap") :: BasePart)
	local cx0, cx1, cy0, cy1, cz0, cz1 = fit(capFrame, low, margin)
	local lowBottom, lowTop = cy0 - 0.15 * s, cy1 + 0.1 * s
	plan("IceCap", capFrame, cx0, cx1, lowBottom, lowTop, cz0, cz1 + (zf - 0.8) * s)
	local top = m:FindFirstChild("CapTop") :: BasePart
	local _, topYaw = top.CFrame:ToOrientation()
	local topFrame = frameAt(topYaw - d)
	local high = partsNamed("^Spot")
	table.insert(high, top)
	local tx0, tx1, _, ty1, tz0, tz1 = fit(topFrame, high, margin)
	plan("IceCapTop", topFrame, tx0, tx1, lowTop, ty1 + 0.12 * s, tz0, tz1)
	if form == "whole" then
		local stemFrame = frameAt(yaw - d)
		local sx0, sx1, _, _, sz0, sz1 = fit(stemFrame, { stem }, margin)
		plan("IceShell", stemFrame, sx0, sx1, -0.15, lowBottom, sz0, sz1 + (zf - 0.8) * 0.5 * s)
		-- a chunk of ice heaved up at the foot, as by the stem shell
		local cw = math.min(chunkWidth, (sx1 - sx0) * 0.55)
		local ch = math.min(lowBottom * 0.35, 2.5 * s + 0.5)
		table.insert(plans, {
			name = "IceChunk",
			size = Vector3.new(cw, ch, cw),
			cf = CFrame.new(base)
				* CFrame.Angles(0, yaw - d, 0)
				* CFrame.new(sx1 + cw * 0.15, ch * 0.5 - 0.1, (sz0 + sz1) / 2 + (sz1 - sz0) * 0.2)
				* CFrame.Angles(0, 0.6, math.rad(-14)),
			color = shade(ice, 0.95),
			mat = M.Glacier,
			tr = 0.2,
		})
	end
	for _, pl in plans do
		local foot = footOf(pl.cf, pl.size)
		for _, o in others do
			if o.model ~= m and (o.foot.c - foot.c).Magnitude < 30 and feetMeet(foot, o.foot) then
				return false
			end
		end
	end
	for _, pl in plans do
		Kit.part(m, pl.name, pl.size, pl.cf, pl.color, { material = pl.mat, transparency = pl.tr })
	end
	return true
end

-- Freezes a share of the tall props in `folder` into an ice shell around their lower half (the Great
-- Freeze): a tilted translucent block plus a leaning chunk, in the zone's ice colour. A mushroom takes
-- one of the three forms above.
function Scenery.encase(folder: Instance, b: Biome, rng: Random, share: number, avoid: { Instance }?)
	local deckRng = Random.new(b.seed + Scenery.SHROOM_ICE_STREAM)
	local dealt: { [string]: number } = {}
	for _, f in Scenery.SHROOM_ICE do
		dealt[f] = 0
	end
	-- the footprints of every part here, for the mushroom ice's overlap test (built ice is added)
	local others: { { foot: Foot, model: Instance } } = {}
	local function addFeet(model: Instance)
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.98 then
				local owner: Instance = p:FindFirstAncestorWhichIsA("Model") or model
				local entry: { foot: Foot, model: Instance } = { foot = footOf(p.CFrame, p.Size), model = owner }
				table.insert(others, entry)
			end
		end
	end
	-- gathered at the first mushroom (zones without mushrooms skip it); later ice is added as it is built
	local gathered = false
	for _, m in folder:GetDescendants() do
		local kind = m:GetAttribute("PropKind")
		if
			m:IsA("Model")
			and type(kind) == "string"
			and not NO_FROST[kind]
			and not warm(m)
			and not NO_SHELL[kind]
			and not m:FindFirstChild("IceShell")
			and not m:FindFirstChild("IceCap")
			and rng:NextNumber() < share
		then
			local _, size = m:GetBoundingBox()
			if size.Y >= 4.5 then
				local base = m:GetPivot().Position
				local w = math.clamp(math.min(size.X, size.Z) * 0.55 + 2, 4, 9)
				-- the freeze stream's draws, in the order the shell always took them
				local h = math.clamp(size.Y * (0.35 + rng:NextNumber() * 0.2), 3, 9)
				local turn = rng:NextNumber() * math.pi
				local zf = 0.8 + rng:NextNumber() * 0.3
				local tx = math.rad((rng:NextNumber() - 0.5) * 5)
				local tz = math.rad((rng:NextNumber() - 0.5) * 5)
				local cw = w * (0.4 + rng:NextNumber() * 0.2)
				local ice = b.ice.color:Lerp(Color3.new(1, 1, 1), 0.15)
				local form = "stem"
				if SHROOM_KINDS[kind] and m:FindFirstChild("Stem") then
					if not gathered then
						gathered = true
						addFeet(folder)
						for _, other in (avoid or {}) :: { Instance } do
							addFeet(other)
						end
					end
					-- the forms in a shuffled order, then (stable) the least dealt first
					local order = table.clone(Scenery.SHROOM_ICE)
					for i = #order, 2, -1 do
						local j = deckRng:NextInteger(1, i)
						order[i], order[j] = order[j], order[i]
					end
					local ranked: { string } = {}
					for _, f in order do
						local at = #ranked + 1
						while at > 1 and dealt[ranked[at - 1]] > dealt[f] do
							at -= 1
						end
						table.insert(ranked, at, f)
					end
					for _, f in ranked do
						if f == "stem" or shroomIce(m :: Model, f, base, turn, zf, tx, tz, ice, cw, others) then
							form = f
							break
						end
					end
					dealt[form] += 1
					m:SetAttribute("IceForm", form)
				end
				if form == "stem" then
					-- the pivot sits on the ground (Props.finish); the shell stands on it
					local cf = CFrame.new(base.X, base.Y, base.Z) * CFrame.Angles(0, turn, 0)
					Kit.part(
						m,
						"IceShell",
						Vector3.new(w, h, w * zf),
						cf * CFrame.new(0, h / 2 - 0.15, 0) * CFrame.Angles(tx, 0, tz),
						ice,
						{ material = M.Ice, transparency = 0.35 }
					)
					Kit.part(
						m,
						"IceChunk",
						Vector3.new(cw, h * 0.6, cw),
						cf * CFrame.new(w * 0.55, h * 0.3 - 0.1, w * 0.2) * CFrame.Angles(0, 0.6, math.rad(-14)),
						shade(ice, 0.95),
						{ material = M.Glacier, transparency = 0.2 }
					)
				end
				if gathered then
					addFeet(m)
				end
			end
		end
	end
end

-- Lays a snow cap on the highest upright block of every prop in `folder` (the Great Freeze). Props
-- marked `Indoor` (spec rev 135: the observatory's furniture) stay dry, and so do the ones the bloom
-- has transformed (spec rev 137); a half-turned prop's gold skin and vein take no cap.
function Scenery.frostCaps(folder: Instance, frost: Color3, icicles: Color3?)
	for _, m in folder:GetDescendants() do
		local kind = m:GetAttribute("PropKind")
		if
			m:IsA("Model")
			and type(kind) == "string"
			and not NO_FROST[kind]
			and not m:GetAttribute("Indoor")
			and not warm(m)
			-- a cap in ice takes no snow (ice holds its look, as the ice shards do)
			and (m:GetAttribute("IceForm") == nil or m:GetAttribute("IceForm") == "stem")
		then
			local top: BasePart? = nil
			local topY = -math.huge
			for _, d in m:GetChildren() do
				if
					d:IsA("Part")
					and d.Shape == Enum.PartType.Block
					and d.CFrame.UpVector.Y > 0.95
					and d.Name ~= "BloomSkin"
					and d.Name ~= "BloomVein"
				then
					local y = d.Position.Y + d.Size.Y / 2
					if y > topY and d.Size.X >= 1.5 and d.Size.Z >= 1.5 then
						top, topY = d, y
					end
				end
			end
			if top then
				local t = top :: BasePart
				-- thickness follows the top's size: a thick slab on a small cap reads as a seat. Its sides
				-- stand at least 0.04 proud of the top's (1.02 x alone left 0.015 on small tops: flicker)
				local thick = math.clamp(math.min(t.Size.X, t.Size.Z) * 0.1, 0.15, 0.7)
				-- spec rev 143: on the Sanctuary's rounded crown lumps (props with a Bloom stage) the snow
				-- lies inside the top, thin, so it never reads as a lid over the lump (visual review)
				local inset = m:GetAttribute("Bloom") ~= nil and string.find(t.Name, "^Canopy") ~= nil
				if inset then
					thick = math.min(thick, 0.3)
				end
				Kit.part(
					m,
					"Frost",
					if inset
						then Vector3.new(t.Size.X * 0.78, thick, t.Size.Z * 0.78)
						else Vector3.new(t.Size.X * 1.02 + 0.06, thick, t.Size.Z * 1.02 + 0.06),
					t.CFrame * CFrame.new(0, t.Size.Y / 2 + thick / 2 - 0.05, 0),
					frost,
					{ material = M.Snow }
				)
				-- icicles under the edge of a wide top (tree crowns, caps): the crown is frozen too
				if icicles and t.Size.X >= 3 and t.Size.Z >= 3 and t.Position.Y - t.Size.Y / 2 > 3 then
					for k = 1, 3 do
						local ex = (if k == 2 then -1 else 1) * t.Size.X * (0.25 + 0.08 * k)
						local ez = (if k == 3 then -1 else 1) * t.Size.Z * 0.42
						local h = 0.9 + 0.5 * k
						local icicle = Kit.part(
							m,
							`Icicle{k}`,
							Vector3.new(0.35, h, 0.35),
							t.CFrame * CFrame.new(ex, -t.Size.Y / 2 - h / 2 + 0.05, ez),
							icicles,
							{ material = M.Glacier, transparency = 0.15, collide = false }
						)
						CollectionService:AddTag(icicle, Props.ICICLE_TAG)
					end
				end
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Backdrop outside the walls (non-colliding, no shadows): fills every skyline.

local function noCollide(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
end

-- Tiered mass: same yaw for every tier, centred tiers, shrinking upwards (a hill, peak or mesa).
local function tiers(
	m: Instance,
	cf: CFrame,
	count: number,
	w0: number,
	d0: number,
	hOf: (number) -> number,
	shrink: number,
	colorOf: (number) -> (Color3, Enum.Material)
): (number, number, number)
	local y, w, d = 0, w0, d0
	for t = 1, count do
		local h = hOf(t)
		local c, mat = colorOf(t)
		block(m, `Tier{t}`, cf, Vector3.new(w, h, d), 0, y, 0, 0, c, mat)
		y += h
		if t < count then
			w *= shrink
			d *= shrink
		end
	end
	return y, w, d
end

local function backdropPiece(
	f: Instance,
	i: number,
	kind: string,
	b: Biome,
	pos: Vector3,
	s: number,
	rng: Random
): Model
	local m = Kit.model(f, `Back{i}`)
	local cf = frame(pos, rng:NextNumber() * math.pi * 2)
	local pal = b.palette
	if kind == "snowhills" then
		-- the frozen world beyond the lobby walls: stepped snow hills with snow-laden pines
		local top, w, d = tiers(
			m,
			cf,
			3,
			(90 + rng:NextNumber() * 60) * s,
			(70 + rng:NextNumber() * 40) * s,
			function(t)
				return (12 - t * 2) * s
			end,
			0.72,
			function(t)
				return if t % 2 == 0 then hex("#E4ECF6") else hex("#D3E0EC"), M.Snow
			end
		)
		for k = 1, rng:NextInteger(1, 3) do
			local x, z = (rng:NextNumber() - 0.5) * w * 0.6, (rng:NextNumber() - 0.5) * d * 0.6
			EXTRA.snowPine(
				m,
				`Pine{k}`,
				(cf * CFrame.new(x, top, z)).Position,
				rng:NextNumber() * 6,
				(1.4 + rng:NextNumber() * 0.8) * s,
				Scenery.STYLE.pine.props,
				rng
			)
		end
	elseif kind == "hills" then
		local top, w, d = tiers(
			m,
			cf,
			3,
			(90 + rng:NextNumber() * 60) * s,
			(70 + rng:NextNumber() * 40) * s,
			function(t)
				return (12 - t * 2) * s
			end,
			0.72,
			function(t)
				return shade(hex("#5E8F4C"), 1 + t * 0.05), M.Grass
			end
		)
		for k = 1, rng:NextInteger(1, 3) do
			local x, z = (rng:NextNumber() - 0.5) * w * 0.6, (rng:NextNumber() - 0.5) * d * 0.6
			Props.tree(
				m,
				`Tree{k}`,
				(cf * CFrame.new(x, top, z)).Position,
				rng:NextNumber() * 6,
				(1.8 + rng:NextNumber()) * s,
				Scenery.STYLE.birch.props
			)
		end
	elseif kind == "peaks" or kind == "glacier" then
		local rock = if kind == "glacier" then hex("#A9BED6") else hex("#6F757D")
		local rockMat = if kind == "glacier" then M.Glacier else M.Rock
		local n = 5
		tiers(
			m,
			cf,
			n,
			(80 + rng:NextNumber() * 50) * s,
			(70 + rng:NextNumber() * 40) * s,
			function(t)
				return (18 - t * 1.5) * s
			end,
			0.74,
			function(t)
				if t >= n - 1 then
					return hex("#E6EDF6"), M.Snow
				end
				return shade(rock, 1 + t * 0.04), rockMat
			end
		)
		-- snow apron on the third tier so the cap reads as snow lying on rock
		local snowY = 0
		for t = 1, n - 2 do
			snowY += (18 - t * 1.5) * s
		end
		local sw = (80 * s) * 0.74 ^ (n - 3)
		block(m, "SnowApron", cf, Vector3.new(sw * 0.9, 0.8, sw * 0.8), 0, snowY - 0.2, 0, 0, hex("#E6EDF6"), M.Snow)
	elseif kind == "mesas" then
		tiers(
			m,
			cf,
			3,
			(70 + rng:NextNumber() * 50) * s,
			(55 + rng:NextNumber() * 35) * s,
			function(t)
				return (if t == 1 then 22 else 14) * s
			end,
			0.86,
			function(t)
				return if t % 2 == 0 then hex("#D99A5A") else shade(hex("#B8743F"), 1 + t * 0.03), M.Sandstone
			end
		)
	elseif kind == "volcano" then
		local top, w = tiers(
			m,
			cf,
			4,
			(80 + rng:NextNumber() * 40) * s,
			(75 + rng:NextNumber() * 35) * s,
			function(t)
				return (16 - t) * s
			end,
			0.7,
			function(t)
				return shade(hex("#2A2830"), 1 + t * 0.06), M.Basalt
			end
		)
		block(m, "Crater", cf, Vector3.new(w * 0.45, 0.6, w * 0.45), 0, top - 0.45, 0, 0, hex("#FF5A1E"), M.Neon)
		local y = 0
		for t = 1, 3 do
			local h = (16 - t) * s
			local tw = (80 * s) * 0.7 ^ (t - 1)
			block(
				m,
				`Vein{t}`,
				cf,
				Vector3.new(0.6, h * 0.7, 0.6),
				(rng:NextNumber() - 0.5) * tw * 0.5,
				y + h * 0.15,
				-tw * 0.5 + 0.1,
				0,
				hex("#FF7A2E"),
				M.Neon
			)
			y += h
		end
	elseif kind == "sea" then
		block(m, "Isle", cf, Vector3.new(30, 6, 24) * s, 0, -2, 0, 0, hex("#D9CBB0"), M.Limestone)
		block(m, "Isle2", cf, Vector3.new(18, 6, 14) * s, 4, 3 * s, 2, 0.5, hex("#C9B898"), M.Limestone)
		EXTRA.palm(m, "Palm", (cf * CFrame.new(0, 9 * s - 2, 0)).Position, 0, 2 * s, Scenery.STYLE.coral.props, rng)
	elseif kind == "shrooms" then
		local h = (40 + rng:NextNumber() * 30) * s
		cyl(m, "Stem", cf, 8 * s, h, hex("#D8C8E8"))
		block(m, "Cap", cf, Vector3.new(34, 8, 34) * s, 0, h, 0, 0.4, SHROOM[rng:NextInteger(1, #SHROOM)])
		block(m, "CapTop", cf, Vector3.new(22, 6, 22) * s, 0, h + 8 * s, 0, 1.1, shade(pal.accent, 1.1))
	elseif kind == "crags" then
		-- spec rev 143 (owner: "remove the clouds from Sanctum"; the puffy cumulus props hung low over the
		-- zone): beyond its walls the bloom has reached the hills too. Rough rock crags of three or four
		-- masses, snow on their tops, crystal spires bursting from them; now and then a gold obelisk on a
		-- marble mound
		if rng:NextNumber() < 0.3 then
			block(m, "Mound", cf, Vector3.new(24, 6, 20) * s, 0, 0, 0, 0, hex("#E6E1D3"), M.Marble)
			block(m, "Spire", cf, Vector3.new(4, 46, 4) * s, 0, 6 * s, 0, math.rad(45), hex("#E0A93A"), M.Foil)
			block(m, "SpireTop", cf, Vector3.new(5, 5, 5) * s, 0, 52 * s, 0, math.rad(45), hex("#FFE7A0"), M.Neon)
		else
			local rock = hex("#8F877C")
			local w = (60 + rng:NextNumber() * 40) * s
			local top = 0
			for k = 1, rng:NextInteger(3, 4) do
				local h = (30 + rng:NextNumber() * 30) * s * (1 - (k - 1) * 0.18)
				local mw = w * (1 - (k - 1) * 0.2)
				local x, z = (rng:NextNumber() - 0.5) * w * 0.4, (rng:NextNumber() - 0.5) * w * 0.3
				local turn = rng:NextNumber() * math.pi
				local base = if k == 1 then -2 else top * 0.35
				block(
					m,
					`Rock{k}`,
					cf,
					Vector3.new(mw, h, mw * 0.7),
					x,
					base,
					z,
					turn,
					shade(rock, 0.92 + k * 0.05),
					M.Rock
				)
				block(
					m,
					`Snow{k}`,
					cf,
					Vector3.new(mw * 0.8, 2.2 * s, mw * 0.56),
					x,
					base + h - 0.6,
					z,
					turn,
					hex("#E8EEF6"),
					M.Snow
				)
				top = math.max(top, base + h)
			end
			for k = 1, rng:NextInteger(1, 3) do
				local h = (24 + rng:NextNumber() * 26) * s
				local wd = (5 + rng:NextNumber() * 4) * s
				local a = rng:NextNumber() * math.pi * 2
				local foot = cf
					* CFrame.new(math.cos(a) * w * 0.15, top * (0.55 + rng:NextNumber() * 0.3), math.sin(a) * w * 0.15)
				Kit.part(
					m,
					`Crystal{k}`,
					Vector3.new(wd, h, wd),
					CFrame.new(foot.Position)
						* CFrame.fromAxisAngle(
							Vector3.new(-math.sin(a), 0, math.cos(a)),
							math.rad(8 + rng:NextNumber() * 18)
						)
						* CFrame.new(0, h / 2, 0)
						* CFrame.Angles(0, math.rad(45), 0),
					Hallow.CRYSTALS[(k % 3) + 1],
					{ transparency = 0.12, reflectance = 0.15 }
				)
			end
		end
	end
	return m
end

export type BackdropSide = { from: Vector3, dir: Vector3, out: Vector3, len: number }

-- Backdrop pieces of `kind` along world-space sides (stepping and depth uneven). A piece is up to 210
-- studs wide, so one set 40 studs past a wall reached through it into the playable area as a
-- non-colliding slab (owner playtest 2026-12-04: "why can I get through here?"); each piece is
-- pushed outwards until it clears every walled footprint (Bounds.pushOut, no random draws).
function Scenery.backdropAlong(f: Instance, kind: string, b: Biome, sides: { BackdropSide }, rng: Random)
	local i = #f:GetChildren()
	for _, side in sides do
		local t = rng:NextNumber() * 30
		while t < side.len do
			local depth = 40 + rng:NextNumber() * 90
			local p = side.from + side.dir * t + side.out * depth
			i += 1
			local piece = backdropPiece(f, i, kind, b, p, 0.7 + rng:NextNumber() * 0.7, rng)
			Bounds.pushOut(piece, side.out)
			t += 50 + rng:NextNumber() * 55
		end
	end
	noCollide(f)
end

-- A zone's backdrop: along both long sides (the chain continues at both ends), and beyond the far
-- wall of the last zone.
function Scenery.backdrop(root: Instance, b: Biome, rng: Random, last: boolean)
	local style = Scenery.STYLE[b.id]
	local f = Kit.folder(root, "Backdrop")
	local o = b.origin
	local hx = b.size.X / 2 + 18 -- outer faces of the side walls
	local hz = b.size.Y / 2 + Biomes.BORDER / 2 -- border lines with the neighbours
	if style.backdrop == "sea" then
		-- the sea is frozen too (owner review 2026-12-03: open water in a frozen world)
		Kit.part(
			f,
			"Sea",
			Vector3.new(b.size.X + 2400, 1, b.size.Y + Biomes.BORDER),
			CFrame.new(o + Vector3.new(0, -0.6, 0)),
			hex("#CDE8F0"),
			{ material = M.Ice }
		)
	end
	local sides: { BackdropSide } = {
		{ from = o + Vector3.new(-hx, 0, -hz), dir = Vector3.new(0, 0, 1), out = Vector3.new(-1, 0, 0), len = 2 * hz },
		{ from = o + Vector3.new(hx, 0, -hz), dir = Vector3.new(0, 0, 1), out = Vector3.new(1, 0, 0), len = 2 * hz },
	}
	if last then
		table.insert(sides, {
			from = o + Vector3.new(-hx - 60, 0, -b.size.Y / 2 - 21),
			dir = Vector3.new(1, 0, 0),
			out = Vector3.new(0, 0, -1),
			len = 2 * hx + 120,
		})
	end
	Scenery.backdropAlong(f, style.backdrop, b, sides, rng)
end

return Scenery
