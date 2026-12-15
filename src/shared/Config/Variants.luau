--!strict
-- Variant looks (GAME_SPEC §3 Variants, CNT-02): the one table every view reads through
-- Logic/PetLook. Normal / Frost / Golden / Crystal / Starfall (rev 110, comet-only) / Radiant (rev 147, Great
-- Ice only): the palette PetBuilder lerps a pet's colours
-- toward, the sparkle (colour and rate; a world ParticleEmitter, a UI twinkle over ViewportFrames,
-- which render no particles), the dark tint of the silhouette inside an ice block and the Bestiary
-- swatch. Names stay in UiText (`collection.variants`, `bestiary.looks`).
--
-- The variant sparkle is drifting coloured motes around the body, so it never reads as the Spark
-- S / S+ glint (GlintController: one white star flash on the head, rev 45).

export type Variant = {
	id: string,
	order: number,
	tint: Color3?, -- colour the palette moves toward (nil: the species' own colours)
	highlight: Color3?, -- two-tone metal: light parts move toward this, dark parts toward `tint`
	k: number, -- how far body colours move to the tint
	reflect: number,
	transparency: number,
	sparkle: Color3?, -- nil: no sparkle (normal)
	rate: number, -- sparkle particles per second (world emitter)
	ice: Color3, -- the silhouette's tint inside an ice block (R2: variant visible before the thaw)
	swatch: Color3?, -- Bestiary swatch (nil: the species' body colour)
}

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

local Variants = {}

Variants.list = {
	{
		id = "normal",
		order = 1,
		tint = nil,
		highlight = nil,
		k = 0,
		reflect = 0,
		transparency = 0,
		sparkle = nil,
		rate = 0,
		ice = hex("#1C2230"), -- Theme.world.silhouette
		swatch = nil,
	},
	{
		id = "frost",
		order = 2,
		tint = hex("#BFE6FF"),
		highlight = nil,
		k = 0.55,
		reflect = 0.12,
		transparency = 0,
		sparkle = hex("#E2F6FF"),
		rate = 3,
		ice = hex("#33506E"),
		swatch = hex("#BFE6FF"),
	},
	{
		-- QA 2026-12-04 (Bestiary golden swatch): one pale tint at k 0.72 with Reflectance 0.28 read
		-- beige in ViewportFrames (the reflection washes the colour out). Now a deep warm gold for dark
		-- parts and a bright highlight for light ones, no reflectance; the deep tone stays clear of the
		-- Coins colour (Theme.palette.coins, tests/Cnt02.spec colour distances).
		id = "golden",
		order = 3,
		tint = hex("#E0960F"),
		highlight = hex("#FFD54F"),
		k = 0.9,
		reflect = 0,
		transparency = 0,
		sparkle = hex("#FFE27A"),
		rate = 7, -- G2 judge 2026-12-10: 5 left too few motes to see on a follower
		ice = hex("#7A5C17"),
		swatch = hex("#E0960F"), -- drawn with the highlight as a gradient (BestiaryController)
	},
	{
		id = "crystal",
		order = 4,
		tint = hex("#C9A7FF"),
		highlight = nil,
		k = 0.55,
		reflect = 0.32,
		transparency = 0.22,
		sparkle = hex("#E6D2FF"),
		rate = 7,
		ice = hex("#5A3A80"),
		swatch = hex("#C9A7FF"),
	},
	{
		-- Spec rev 110 (owner 2026-12-05, comets): Starfall, comet-only (EconomyData `source`). A night
		-- sky: dark parts toward deep indigo, light parts toward pale starlight (two-tone, like golden,
		-- so the species' pattern survives), warm white star motes. The same parts as every variant:
		-- palette and sparkle only, inside the sparkle budget below (no extra world effect).
		id = "starfall",
		order = 5,
		tint = hex("#2E3A8C"),
		highlight = hex("#DCE4FF"),
		k = 0.8,
		reflect = 0.05,
		transparency = 0,
		sparkle = hex("#FFF6D6"),
		rate = 6,
		ice = hex("#232C8A"),
		swatch = hex("#2E3A8C"), -- drawn with the highlight as a gradient (BestiaryController)
	},
	{
		-- Spec rev 147 (R47, SCAR-06; owner 2026-12-08): Radiant, Great Ice only (EconomyData `source`
		-- "great"): every Great Ice reward pet, never any other block. A pearl-white body with warm gold:
		-- two-tone like golden, so the species' pattern survives (dark parts toward the soft gold tint, light
		-- parts toward pearl), a soft gold-white sparkle and pale gold ice. Palette and sparkle only.
		id = "radiant",
		order = 6,
		tint = hex("#D2A452"),
		highlight = hex("#FFF7E6"),
		k = 0.78,
		reflect = 0.04,
		transparency = 0,
		sparkle = hex("#FFF1C8"),
		rate = 6,
		ice = hex("#B59A5A"),
		swatch = hex("#D2A452"), -- drawn with the highlight as a gradient (BestiaryController)
	},
} :: { Variant }

Variants.byId = {} :: { [string]: Variant }
Variants.ids = {} :: { string }
for _, v in Variants.list do
	Variants.byId[v.id] = v
	table.insert(Variants.ids, v.id)
end

-- Sparkle particle size at model scale 1, in studs (it scales with the model). G2 judge 2026-12-10: 0.32
-- motes were lost on snow around a Golden follower; 0.45 with a lower LightEmission (normal blending, so a
-- mote keeps its colour on a white ground; PetBuilder) reads at follow distance.
Variants.SPARKLE_SIZE = 0.45
Variants.SPARKLE_EMISSION = 0.15

-- The evolution star badge (R9, §3: ★1-★5). Drawn, never a glyph (Ui.spec glyph lint): a gold plate
-- with an eight-point star (two rounded squares, one turned 45 degrees) and the count. Shown from ★2
-- (every pet is ★1), in the Pets panel and the trade preview only (never in the world, spec rev 87).
Variants.STAR = {
	from = 2,
	plate = hex("#FFC93C"), -- Theme.palette.coins
	ink = hex("#0E121B"), -- Theme.palette.stroke
	icon = 0.66, -- star icon side / plate height
	pad = 3, -- px left of the icon in a UI plate
	gap = 3, -- px between the icon and the count
	chipIcon = 16, -- px: the star icon in the Pets detail chip (CHIP_H 26)
	chipGap = 4,
}

-- World budget (GAME_SPEC §13; picked by Logic/PetLook.fxPick every 0.25 s, nearest the camera
-- first): variant sparkle emitters drawn at once. Low effects: no sparkles. No star badge is drawn in
-- the world (spec rev 87), so there is no badge budget.
Variants.FX = {
	sparkleMax = 24,
	sparkleRange = 150, -- studs from the camera
	tick = 0.25,
}

return Variants
