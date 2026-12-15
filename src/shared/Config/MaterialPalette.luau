--!strict
-- Texture palette (spec §7 Textures, MAT-01): one MaterialVariant per surface role, from the free
-- Creator Store pack "Stylized Handpainted Materials" (asset 13591987222, NicCrimson; source and
-- licence in docs/ASSET_LOG.md). The variants themselves live in `materials/*.model.json`, which
-- Rojo syncs into MaterialService.Palette; this module names them and says how the world uses them.
--
-- The builders keep picking stock materials. After an area is built, world/Materials.luau
--   1. folds every stock material into the area's short list (`fold`, then `areaFold`), so each
--      area uses at most MAX_PER_AREA materials;
--   2. gives every part of a role's base material that role's variant;
--   3. lifts the part's colour towards white by the role's `lift`: the pack's colour maps are
--      painted in colour and the engine multiplies them by the part colour, so the builders'
--      palette colours alone would come out too dark.

local MaterialPalette = {}

export type Role = {
	variant: string, -- MaterialVariant name under MaterialService
	base: Enum.Material, -- its BaseMaterial; parts of this material get the variant
	lift: number, -- 0..1: how far the part colour moves towards `tint` (white when not set)
	sat: number?, -- saturation multiplier applied before the lift (1 when not set)
	tint: Color3?, -- the colour the lift moves towards
	-- the variant only on a flat board (MaterialPalette.variantFor): a part lying flat, thin, both of its
	-- flat sides at least this long (studs); the role's other parts keep the engine's stock material
	-- (no variant, no lift)
	plane: number?,
}

MaterialPalette.MAX_PER_AREA = 8
MaterialPalette.MAX_VARIANTS = 12

-- the seven roles of spec §7 (walls has two: carved stone and brick)
local roles: { [string]: Role } = {
	snow = { variant = "TP_Snow", base = Enum.Material.Snow, lift = 0.68 },
	ground = {
		variant = "TP_Grass",
		base = Enum.Material.Grass,
		lift = 0.7,
		sat = 0.55,
		tint = Color3.fromHex("#E8F0E4"),
	},
	ice = { variant = "TP_Glacier", base = Enum.Material.Glacier, lift = 0.2 },
	rock = { variant = "TP_Rock", base = Enum.Material.Rock, lift = 0.5, sat = 0.35, tint = Color3.fromHex("#C4C8D0") },
	stone = { variant = "TP_Sandstone", base = Enum.Material.Sandstone, lift = 0.35 },
	walls = { variant = "TP_Brick", base = Enum.Material.Brick, lift = 0.15 },
	paths = {
		variant = "TP_Cobble",
		base = Enum.Material.Cobblestone,
		lift = 0.8,
		sat = 0.6,
		tint = Color3.fromHex("#F4E6D2"),
	},
	-- Studio review 2 2026-12-09: the pack's "Planks" map is four red-orange boards per 3-stud tile with
	-- staggered butt joints, so on any face that shows more than a board or two (a sign, a post, a timber,
	-- a sleeper) the boards are brick-sized courses with staggered joints and read as red brick (reviews of
	-- rev 134, 135, V07, V21 and P-signs). No StudsPerTile fixes both ends: larger tiles turn a post's
	-- courses into big blocks and the decks' boards into planks a stud wide. The map stays on what it is,
	-- a board floor (decks, the observatory's floor, plank walks: `plane`); every other Wood part is the
	-- engine's stock Wood, grain with no joints, in the builder's own colour.
	wood = { variant = "TP_Wood", base = Enum.Material.Wood, lift = 0.6, plane = 3 },
}

-- Stock materials folded into the palette everywhere. Materials not listed here and not a role base
-- stay stock: SmoothPlastic (painted trim, foliage), Neon (glow), Glass (water).
local fold: { [Enum.Material]: Enum.Material } = {
	-- foliage (canopies, bushes, clumps, ivy) is built with LeafyGrass and stays untextured: the
	-- grass map on leaf blocks read as moss cubes (MAT-01 judge, round 1)
	[Enum.Material.LeafyGrass] = Enum.Material.SmoothPlastic,
	[Enum.Material.Ground] = Enum.Material.Grass,
	[Enum.Material.Mud] = Enum.Material.Grass,
	[Enum.Material.Ice] = Enum.Material.Glacier,
	[Enum.Material.Basalt] = Enum.Material.Rock,
	[Enum.Material.Slate] = Enum.Material.Rock,
	[Enum.Material.Pebble] = Enum.Material.Rock,
	[Enum.Material.Granite] = Enum.Material.Rock,
	[Enum.Material.Limestone] = Enum.Material.Sandstone,
	[Enum.Material.Marble] = Enum.Material.Sandstone,
	[Enum.Material.Sand] = Enum.Material.Sandstone,
	[Enum.Material.ClayRoofTiles] = Enum.Material.Brick,
	[Enum.Material.Pavement] = Enum.Material.Cobblestone,
	[Enum.Material.Concrete] = Enum.Material.Cobblestone,
	[Enum.Material.CeramicTiles] = Enum.Material.Cobblestone,
	[Enum.Material.WoodPlanks] = Enum.Material.Wood,
	[Enum.Material.Plastic] = Enum.Material.SmoothPlastic,
	[Enum.Material.Fabric] = Enum.Material.SmoothPlastic,
	[Enum.Material.Metal] = Enum.Material.SmoothPlastic,
	[Enum.Material.Foil] = Enum.Material.SmoothPlastic,
	[Enum.Material.CorrodedMetal] = Enum.Material.SmoothPlastic,
	[Enum.Material.DiamondPlate] = Enum.Material.SmoothPlastic,
	[Enum.Material.CrackedLava] = Enum.Material.Neon,
}

-- Extra folds for areas that would otherwise pass MAX_PER_AREA (area id: "hub" or a biome id).
local areaFold: { [string]: { [Enum.Material]: Enum.Material } } = {
	hub = {
		[Enum.Material.Sandstone] = Enum.Material.Brick, -- the Heat Tower's plinth steps
		[Enum.Material.Glass] = Enum.Material.Neon, -- the glow round the tower core
		-- the hub's stone is cobblestone (its rocks already are); the rev 119 star stone was slate
		[Enum.Material.Rock] = Enum.Material.Cobblestone,
	},
	coral = {
		[Enum.Material.Rock] = Enum.Material.Sandstone, -- reef rocks are pale limestone
	},
	forge = {
		[Enum.Material.Glass] = Enum.Material.Glacier, -- the furnace trough is frozen
	},
	sanctum = {
		-- rev 119's stone lantern: the Sanctuary's stone is its pale terrace sandstone (the shrine roof
		-- keeps its tiles)
		[Enum.Material.Rock] = Enum.Material.Sandstone,
		-- spec rev 137: the woodland floor shows as moss (TP_Grass) in the surviving pockets; the wood
		-- is painted instead (the texture read as brick on small trunks, rev 135 review)
		[Enum.Material.Wood] = Enum.Material.SmoothPlastic,
	},
}

MaterialPalette.roles = roles
MaterialPalette.fold = fold
MaterialPalette.areaFold = areaFold

-- The material a part of `material` ends up with in area `areaId`.
function MaterialPalette.resolve(material: Enum.Material, areaId: string): Enum.Material
	local m = MaterialPalette.fold[material] or material
	local extra = MaterialPalette.areaFold[areaId]
	if extra and extra[m] then
		m = extra[m]
	end
	return m
end

-- The variant a part of a role's base material takes: the role's, or "" (the engine's stock material)
-- when the role keeps its variant to flat boards (`plane`) and the part is not one: its axis nearest world
-- up within about 25 degrees of it, that side at most a fifth of each of the other two (a board, not a
-- block: a tree's root flare, 1.1 on 3.7, is not one), and both of those at least `plane` studs.
function MaterialPalette.variantFor(role: Role, size: Vector3, cf: CFrame): string
	local least = role.plane
	if not least then
		return role.variant
	end
	local ups = { math.abs(cf.RightVector.Y), math.abs(cf.UpVector.Y), math.abs(cf.LookVector.Y) }
	local dims = { size.X, size.Y, size.Z }
	local up = 1
	for i = 2, 3 do
		if ups[i] > ups[up] then
			up = i
		end
	end
	if ups[up] < 0.9 then
		return ""
	end
	for i = 1, 3 do
		if i ~= up and (dims[i] < least or dims[up] > dims[i] / 5) then
			return ""
		end
	end
	return role.variant
end

-- The role whose base material is `material`, if any.
local byBase: { [Enum.Material]: Role } = {}
for _, role in roles do
	byBase[role.base] = role
end

function MaterialPalette.roleFor(material: Enum.Material): Role?
	return byBase[material]
end

return MaterialPalette
