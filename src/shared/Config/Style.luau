--!strict
-- Style catalogue (GAME_SPEC R28, §3 Achievements, secrets and style; spec rev 111; content
-- design/ACHIEVEMENTS.md "Beam looks" and "Pen decor"). Cosmetic only: a beam look recolours and
-- restyles the drawn beam for everyone, a decor item stands in its owner's pen for everyone; neither
-- changes Heat, speed, a line's width, the corridor, income or any roll, and neither is sold.
--
-- Earned only as achievement rewards (Config/Achievements, the server's secret catalogue); owned ids
-- live in the profile's `style` (Logic/StyleLogic repairs it). Ids are saved: never rename or reuse one.
-- ACH-01 owns the ids, names, colours, styles and slots below; STY-01 (Systems/Style, world/PenDecor,
-- the wardrobe) draws them and may add fields, never rename these.

export type BeamStyle = "solid" | "pulse" | "sparkle"

export type Look = {
	id: string,
	name: string,
	core: Color3, -- the beam's core colour
	edge: Color3, -- its edge colour (the hit glow and its light take it too)
	style: BeamStyle,
}

export type Slot = {
	id: string, -- "S1".."S6"
	x: number, -- in the pen's local frame: X right, Z back from the pen centre (studs)
	z: number,
	yaw: number, -- degrees
	maxHeight: number, -- studs: 4.5 in the front yard (S1-S4), 6 at the back (S5, S6)
	items: { string }, -- the two items that share this home slot
}

export type Item = {
	id: string,
	name: string,
	slot: string, -- its home slot id
}

local Style = {}

-- A look's styles (§3): solid; pulse (width breathes +-15 % at 1.2 Hz; solid with Reduced Motion);
-- sparkle (at most 8 particles a second along the first 70 % of the beam; solid with Low effects).
Style.STYLES = { "solid", "pulse", "sparkle" } :: { BeamStyle }
Style.PULSE = { amount = 0.15, hz = 1.2 }
Style.SPARKLE = { perSecond = 8, along = 0.7, nearestOthers = 3 }

-- The R42 overheat band no look may use (hue under 40 or over 345 degrees at saturation over 0.45).
Style.OVERHEAT_BAND = { hueBelow = 40, hueAbove = 345, saturationOver = 0.45 }

-- Decor budgets (§3, §13): per item.
Style.DECOR_BUDGET = { parts = 12, triangles = 1000, footprint = 4 }

local function look(id: string, name: string, core: string, edge: string, style: BeamStyle): Look
	return { id = id, name = name, core = Color3.fromHex(core), edge = Color3.fromHex(edge), style = style }
end

-- 16 looks, in the order of design/ACHIEVEMENTS.md (9 from zone achievements, 7 from secrets). Owner
-- 2026-12-09: Fern (`fern`, the hollow log's) and Smoke Quartz (`smokeQuartz`, the lava fall's) are removed
-- with their secrets' places; a saved one is dropped on load (Logic/StyleLogic.repair: worn falls back to
-- the heater's own). Never reuse the two ids.
Style.looks = {
	look("birchDawn", "Birch Dawn", "#FFFBEA", "#9EE6B8", "solid"),
	look("honeyGlow", "Honey Glow", "#FFF6D6", "#F2C94C", "solid"),
	look("dustDevil", "Dust Devil", "#FFFFFF", "#E3CFA0", "sparkle"),
	look("lagoon", "Lagoon", "#E9FFFC", "#2EC4B6", "solid"),
	look("moonbeam", "Moonbeam", "#F2F5FF", "#8FA6FF", "pulse"),
	look("moltenGold", "Molten Gold", "#FFF8E1", "#FFD23F", "pulse"),
	look("sporeGlow", "Spore Glow", "#F6EDFF", "#B98CFF", "pulse"),
	look("starlight", "Starlight", "#FFFFFF", "#A8DCFF", "sparkle"),
	look("sunriseHalo", "Sunrise Halo", "#FFFFFF", "#FFE9A3", "sparkle"),
	look("wishwater", "Wishwater", "#F0FFFF", "#5FC8E8", "sparkle"),
	look("oreGlint", "Ore Glint", "#FFFFFF", "#C9C2B8", "sparkle"),
	look("highNoon", "High Noon", "#FFFFFF", "#FFF3A0", "solid"),
	look("nightSky", "Night Sky", "#E6EBFF", "#3D4FD1", "sparkle"),
	look("glowworm", "Glowworm", "#EFFFF6", "#4DEBB0", "sparkle"),
	look("glacier", "Glacier", "#FFFFFF", "#CFF3FF", "pulse"),
	look("lotus", "Lotus", "#FFF5FA", "#FF8FC8", "pulse"),
} :: { Look }

-- 6 slots: an uneven clump of three front-left, a single front-right and a pair at the back right,
-- with clearings front-centre and back-left (no row, mirror, ring or grid). Each base adds its own
-- seeded jitter (yaw +-15 degrees, position +-0.75 studs; Style.JITTER).
Style.slots = {
	{ id = "S1", x = -11, z = -9, yaw = 17, maxHeight = 4.5, items = { "birchStump", "mushroomTrio" } },
	{ id = "S2", x = -15.5, z = -5.5, yaw = -42, maxHeight = 4.5, items = { "amberGeode", "petBed" } },
	{ id = "S3", x = -7.5, z = -4, yaw = 68, maxHeight = 4.5, items = { "shellPile", "toadStatue" } },
	{ id = "S4", x = 8.5, z = -15.5, yaw = -27, maxHeight = 4.5, items = { "littleAnvil", "tideBell" } },
	{ id = "S5", x = 11.5, z = 13.5, yaw = 152, maxHeight = 6, items = { "pineLantern", "snowFriend" } },
	{ id = "S6", x = 5.5, z = 12.5, yaw = -103, maxHeight = 6, items = { "starScope", "sundial" } },
} :: { Slot }
Style.JITTER = { yaw = 15, offset = 0.75 }

-- 12 items, in the order of design/ACHIEVEMENTS.md.
Style.items = {
	{ id = "birchStump", name = "Birch Stump Stool", slot = "S1" },
	{ id = "amberGeode", name = "Amber Geode", slot = "S2" },
	{ id = "shellPile", name = "Shell Pile", slot = "S3" },
	{ id = "pineLantern", name = "Pine Lantern Post", slot = "S5" },
	{ id = "littleAnvil", name = "Little Anvil", slot = "S4" },
	{ id = "mushroomTrio", name = "Mushroom Trio", slot = "S1" },
	{ id = "starScope", name = "Star Scope", slot = "S6" },
	{ id = "sundial", name = "Sundial", slot = "S6" },
	{ id = "petBed", name = "Pet Bed", slot = "S2" },
	{ id = "snowFriend", name = "Snow Friend", slot = "S5" },
	{ id = "tideBell", name = "Tide Bell", slot = "S4" },
	{ id = "toadStatue", name = "Toad Statue", slot = "S3" },
} :: { Item }

Style.lookById = {} :: { [string]: Look }
Style.itemById = {} :: { [string]: Item }
Style.slotById = {} :: { [string]: Slot }

for _, l in Style.looks do
	assert(Style.lookById[l.id] == nil, `Style: duplicate look {l.id}`)
	assert(table.find(Style.STYLES, l.style) ~= nil, `Style: look {l.id} style {l.style}`)
	Style.lookById[l.id] = l
end
for _, s in Style.slots do
	assert(Style.slotById[s.id] == nil, `Style: duplicate slot {s.id}`)
	Style.slotById[s.id] = s
end
for _, item in Style.items do
	assert(Style.itemById[item.id] == nil, `Style: duplicate item {item.id}`)
	local slot = Style.slotById[item.slot]
	assert(slot ~= nil and table.find(slot.items, item.id) ~= nil, `Style: item {item.id} slot {item.slot}`)
	Style.itemById[item.id] = item
end

return Style
