--!strict
-- The eight zones (GAME_SPEC §3, §7 rev 3). Ids and order are stable. The world is one connected
-- chain: the lobby, then zone 1, zone 2, ... towards -Z, each zone ZONE_WIDTH x ZONE_LENGTH, borders
-- BORDER thick. A zone is entered on its +Z side (from the lobby or the previous zone) and left on
-- its -Z side through the next zone's frost barrier. Unlock prices come from EconomyData.json.

-- selene: allow(unused_variable)
local UnlockLogic = require(script.Parent.Parent.Logic.UnlockLogic) -- types only (Biome.requires)

export type IceShape = "slab" | "chunk" | "plate" | "boulder" | "veined" | "matte" | "ringed" | "core"

-- Biome rules (GAME_SPEC §4 Extension seams, ARC-01): everything that makes a zone play differently
-- lives on the biome itself, so systems read `biome.rules.<x>` and never index a table by zone number.
-- The typed slots at the end are for the zone's own mechanics later (none yet).
-- Rev 69 zone toughness (owner: "ice in later zones should get tougher and tougher", chosen "harder
-- to trace"): the styles a layout draws from (R27), extra seams before the doubling, how much the
-- seams bend, and the R27 contact factor on Config/Trace TOL_PX. The time with the zone-matched heater
-- stays the same (the width absorbs the extra lines).
export type TraceRules = {
	styles: { string },
	seams: number,
	bend: number,
	contact: number,
}

export type BiomeRules = {
	thickness: number, -- thaw time multiplier (R3)
	heat: number, -- heater heat the zone's blocks are balanced for (rev 3, EconomyData zones)
	gear: number, -- catch gear level (rev 3, EconomyData zones)
	income: number, -- zone base income of its species (EconomyData zones, rev 3)
	tierTilt: number, -- spawn weight multiplier for tiers >= Epic
	trace: TraceRules, -- rev 69 zone toughness
	mechanics: { string },
	trickRate: number, -- R27 (rev 39, built rev 73): runner trick intervals are divided by this
	abilities: { string }, -- Config/Abilities ids available only here
	targets: { string }, -- extra target types (beyond ice blocks)
	interactions: { string },
}

export type Biome = {
	id: string,
	index: number,
	name: string,
	family: string,
	unlock: number,
	mult: number,
	origin: Vector3,
	size: Vector2, -- walkable footprint X x Z in studs
	ice: { shape: IceShape, color: Color3, accent: Color3, transparency: number },
	palette: { ground: Color3, ground2: Color3, accent: Color3, wall: Color3, fog: Color3, tint: Color3 },
	-- number of species per rarity tier (Common..Divine)
	mix: { number },
	seed: number,
	rules: BiomeRules,
	-- extra unlock conditions beyond chain order and price (ZON-01 seam; none yet). Logic/ZoneLogic
	-- checks the previous zone, then these, then the price, each through Logic/UnlockLogic.
	requires: { UnlockLogic.Condition }?,
}

local EconomyData = require(script.Parent.EconomyData) :: any

local Biomes = {}

Biomes.ZONE_WIDTH = 240
Biomes.ZONE_LENGTH = 440
Biomes.BORDER = 24
-- interior edge of the lobby on the zone side (HubLayout.LOBBY_MIN_Z)
Biomes.LOBBY_EDGE_Z = -170

-- centre of zone i: the chain runs from the lobby towards -Z
local function v(index: number): Vector3
	local entry = Biomes.LOBBY_EDGE_Z - Biomes.BORDER - (index - 1) * (Biomes.ZONE_LENGTH + Biomes.BORDER)
	return Vector3.new(0, 0, entry - Biomes.ZONE_LENGTH / 2)
end

-- per-zone thaw thickness and tier tilt (unchanged from Economy.THICKNESS and IceLogic.TIER_TILT
-- before ARC-01); heat and gear come from EconomyData.json, income is the zone's multiplier
local THICKNESS: { [string]: number } =
	{ birch = 1, amber = 1.5, coral = 2.2, pine = 3.2, forge = 4.4, grotto = 6, polar = 8, sanctum = 10 }
local TILT_STEPS: { [string]: number } =
	{ birch = 0, amber = 1, coral = 2, pine = 3, forge = 4, grotto = 5, polar = 6, sanctum = 7 }
-- Runners block (rev 73, ZON-02 runner part): the zone's trick rate (R27) and the mechanics the
-- runner and movement code read ("slick": Polar sheets, R32; Logic/SlickLogic).
local TRICK_RATE: { [string]: number } =
	{ birch = 1.0, amber = 1.0, coral = 1.0, pine = 1.1, forge = 1.1, grotto = 1.2, polar = 1.2, sanctum = 1.3 }
local MECHANICS: { [string]: { string } } = { polar = { "slick" } }
-- Seams block (build round 2026-12-05): Coral shell blocks (R29, ZON-05) and Sanctuary rite seams
-- (R34, ZON-09); IceLogic.rollShell / isRite read them.
MECHANICS.coral = { "shell" }
MECHANICS.sanctum = { "rite" }
-- Co-thaw block (ZON-07, R31; Logic/CoThawLogic): Titan and Core blocks of these zones take helpers,
-- and Grotto's blocks glow in their rarity colour.
local COTHAW_MECHANICS: { [string]: { string } } =
	{ grotto = { "cothaw", "glow" }, polar = { "cothaw" }, sanctum = { "cothaw" } }
for id, list in COTHAW_MECHANICS do
	local m = MECHANICS[id] or {}
	MECHANICS[id] = m
	for _, name in list do
		table.insert(m, name)
	end
end
-- rev 69 zone toughness (TraceRules above). Styles per R27 (ZON-02: Polar and the Sanctuary add ring,
-- IceLogic.RING_*; a ring draw too short for a ring is an arc); contact = R27's tolerance factor, now on
-- the px tolerance.
local TRACE: { [string]: TraceRules } = {
	birch = { styles = { "zigzag", "arc" }, seams = 0, bend = 1.0, contact = 1.15 },
	amber = { styles = { "zigzag", "arc", "jagged" }, seams = 0, bend = 1.05, contact = 1.1 },
	coral = { styles = { "zigzag", "arc", "jagged" }, seams = 0, bend = 1.1, contact = 1.05 },
	pine = { styles = { "zigzag", "arc", "jagged" }, seams = 1, bend = 1.15, contact = 1.0 },
	forge = { styles = { "zigzag", "arc", "jagged", "bolt" }, seams = 1, bend = 1.2, contact = 1.0 },
	grotto = { styles = { "zigzag", "arc", "jagged", "bolt" }, seams = 1, bend = 1.25, contact = 0.95 },
	polar = { styles = { "zigzag", "arc", "jagged", "bolt", "ring" }, seams = 2, bend = 1.3, contact = 0.95 },
	sanctum = { styles = { "zigzag", "arc", "jagged", "bolt", "ring" }, seams = 2, bend = 1.35, contact = 0.92 },
}

local function rules(id: string): BiomeRules
	local zone
	for _, z in EconomyData.zones do
		if z.id == id then
			zone = z
		end
	end
	assert(zone, `EconomyData has no zone {id}`)
	return {
		thickness = THICKNESS[id],
		heat = zone.heat,
		gear = zone.gear,
		income = zone.income, -- zone base income (rev 3: 1, 10, 100, ...)
		tierTilt = 1.25 ^ TILT_STEPS[id],
		trace = TRACE[id],
		mechanics = table.clone(MECHANICS[id] or {}),
		trickRate = TRICK_RATE[id],
		abilities = {},
		targets = {},
		interactions = {},
	}
end

Biomes.list = {
	{
		id = "birch",
		index = 1,
		name = "Birch Backwater",
		family = "Forest babies",
		unlock = 0, -- EconomyData.json (checked at load)
		mult = 1,
		origin = v(1),
		size = Vector2.new(240, 440),
		ice = {
			shape = "slab",
			color = Color3.fromHex("#A9D8F2"),
			accent = Color3.fromHex("#E3F3FB"),
			transparency = 0.32,
		},
		palette = {
			ground = Color3.fromHex("#6FA85A"),
			ground2 = Color3.fromHex("#8CBF6A"),
			accent = Color3.fromHex("#EDE6D8"),
			wall = Color3.fromHex("#5C7A4A"),
			fog = Color3.fromHex("#CFE6D2"),
			tint = Color3.fromHex("#F4FFF2"),
		},
		mix = { 6, 4, 3, 3, 1, 0, 0, 0, 0 }, -- rev 148: Sproutling (C), Honey Queen (E; owner: Epic)
		seed = 1101,
		rules = rules("birch"),
	},
	{
		id = "amber",
		index = 2,
		name = "Amber Quarry",
		family = "Burrowers",
		unlock = 1000, -- EconomyData.json (checked at load)
		mult = 4,
		origin = v(2),
		size = Vector2.new(240, 440),
		ice = {
			shape = "chunk",
			color = Color3.fromHex("#F2C46B"),
			accent = Color3.fromHex("#FFE39A"),
			transparency = 0.3,
		},
		palette = {
			ground = Color3.fromHex("#C98A45"),
			ground2 = Color3.fromHex("#DDA35A"),
			accent = Color3.fromHex("#F5D26B"),
			wall = Color3.fromHex("#9A5F30"),
			fog = Color3.fromHex("#F1D9B0"),
			tint = Color3.fromHex("#FFF6E6"),
		},
		mix = { 4, 4, 5, 2, 1, 1, 0, 0, 0 }, -- rev 148: Jarling, Glowball Scarab (R)
		seed = 2202,
		rules = rules("amber"),
	},
	{
		id = "coral",
		index = 3,
		name = "Coral Tide",
		family = "Sea life",
		unlock = 28000, -- EconomyData.json (checked at load)
		mult = 16,
		origin = v(3),
		size = Vector2.new(240, 440),
		ice = {
			shape = "plate",
			color = Color3.fromHex("#5ED9CF"),
			accent = Color3.fromHex("#B8F2EC"),
			transparency = 0.3,
		},
		palette = {
			ground = Color3.fromHex("#E9D7A6"),
			ground2 = Color3.fromHex("#F2E3B8"),
			accent = Color3.fromHex("#FF7F6E"),
			wall = Color3.fromHex("#2F9C9A"),
			fog = Color3.fromHex("#BDEDEA"),
			tint = Color3.fromHex("#F0FFFD"),
		},
		mix = { 5, 4, 3, 2, 2, 1, 0, 0, 0 }, -- rev 148: Tidepool Slime (C), Glowlure Angler (U)
		seed = 3303,
		rules = rules("coral"),
	},
	{
		id = "pine",
		index = 4,
		name = "Pine Gorge",
		family = "Night animals",
		unlock = 640000, -- EconomyData.json (checked at load)
		mult = 60,
		origin = v(4),
		size = Vector2.new(240, 440),
		ice = {
			shape = "boulder",
			color = Color3.fromHex("#3FBF8A"),
			accent = Color3.fromHex("#9CEBC6"),
			transparency = 0.3,
		},
		palette = {
			ground = Color3.fromHex("#4E6B4F"),
			ground2 = Color3.fromHex("#5E7E5C"),
			accent = Color3.fromHex("#B07A4A"),
			wall = Color3.fromHex("#3B4B45"),
			fog = Color3.fromHex("#9DB8B0"),
			tint = Color3.fromHex("#E8F4FF"),
		},
		mix = { 4, 3, 4, 3, 2, 1, 0, 0, 0 }, -- rev 148: Sap Slime (C), Will-o'-Wisp (R, night)
		seed = 4404,
		rules = rules("pine"),
	},
	{
		id = "forge",
		index = 5,
		name = "Obsidian Forge",
		family = "Fire pets",
		unlock = 30000000, -- EconomyData.json (checked at load)
		mult = 240,
		origin = v(5),
		size = Vector2.new(240, 440),
		ice = {
			shape = "veined",
			color = Color3.fromHex("#65D4FF"),
			accent = Color3.fromHex("#DCF8FF"),
			transparency = 0.32,
		},
		palette = {
			-- Melt patches expose steel-blue basalt and a darker cracked core.
			ground = Color3.fromHex("#607D92"),
			ground2 = Color3.fromHex("#463D49"),
			accent = Color3.fromHex("#C8763A"),
			wall = Color3.fromHex("#1F1E25"),
			fog = Color3.fromHex("#6B4E45"),
			tint = Color3.fromHex("#FFEFE2"),
		},
		mix = { 3, 3, 3, 3, 4, 3, 3, 0, 0 }, -- Kilncoil joins the two existing Epics
		seed = 5505,
		rules = rules("forge"),
	},
	{
		id = "grotto",
		index = 6,
		name = "Mushroom Grotto",
		family = "Cave amphibians",
		unlock = 1900000000, -- EconomyData.json (checked at load)
		mult = 1000,
		origin = v(6),
		size = Vector2.new(240, 440),
		ice = {
			shape = "matte",
			color = Color3.fromHex("#9B7BD6"),
			accent = Color3.fromHex("#D6C2FF"),
			transparency = 0.22,
		},
		palette = {
			ground = Color3.fromHex("#4A3B63"),
			ground2 = Color3.fromHex("#5A4877"),
			accent = Color3.fromHex("#E86FB3"),
			wall = Color3.fromHex("#33284A"),
			fog = Color3.fromHex("#7D6A9E"),
			tint = Color3.fromHex("#F6EEFF"),
		},
		mix = { 3, 3, 2, 5, 2, 3, 3, 4, 0 }, -- includes Moon Maid (C)
		seed = 6606,
		rules = rules("grotto"),
	},
	{
		id = "polar",
		index = 7,
		name = "Polar Observatory",
		family = "Polar species",
		unlock = 55000000000, -- EconomyData.json (checked at load)
		mult = 4000,
		origin = v(7),
		size = Vector2.new(240, 440),
		ice = {
			shape = "ringed",
			color = Color3.fromHex("#3F6FE0"),
			accent = Color3.fromHex("#9FD0FF"),
			transparency = 0.28,
		},
		palette = {
			ground = Color3.fromHex("#B3C2D6"),
			ground2 = Color3.fromHex("#A3B5CE"),
			accent = Color3.fromHex("#2E4FA8"),
			wall = Color3.fromHex("#7C8DAE"),
			fog = Color3.fromHex("#A9B9D6"),
			tint = Color3.fromHex("#EEF4FF"),
		},
		mix = { 2, 2, 2, 2, 4, 2, 4, 5, 0 }, -- includes Cloud Courier (C)
		seed = 7707,
		rules = rules("polar"),
	},
	{
		id = "sanctum",
		index = 8,
		name = "Radiant Scar", -- spec rev 147 (SCAR-01): was "Sanctuary of the First Thaw"; id stays
		family = "Mythic and divine beings",
		unlock = 1200000000000, -- EconomyData.json (checked at load)
		mult = 16000,
		origin = v(8),
		size = Vector2.new(240, 440),
		ice = {
			shape = "core",
			color = Color3.fromHex("#EEF2FA"),
			accent = Color3.fromHex("#E8B33A"),
			transparency = 0.26,
		},
		palette = {
			ground = Color3.fromHex("#E6E1D3"),
			ground2 = Color3.fromHex("#D8D1BE"),
			accent = Color3.fromHex("#E0A93A"),
			wall = Color3.fromHex("#BFB59A"),
			fog = Color3.fromHex("#F1E6C8"),
			tint = Color3.fromHex("#FFF8EA"),
		},
		mix = { 3, 3, 3, 3, 2, 3, 4, 2, 8 }, -- includes Aurora Princess (Ce)
		seed = 8808,
		rules = rules("sanctum"),
	},
} :: { Biome }

Biomes.byId = {} :: { [string]: Biome }
-- the first zone of the chain: where new players find their first block
Biomes.starter = Biomes.list[1]
for i, b in Biomes.list do
	Biomes.byId[b.id] = b
	local zone = EconomyData.zones[i]
	assert(zone and zone.id == b.id, `EconomyData zone {i} must be {b.id}`)
	assert(b.unlock == zone.unlock, `unlock price of {b.id} differs from EconomyData`)
end

-- z of the zone's entry edge (+Z side) and exit edge (-Z side)
function Biomes.entryZ(b: Biome): number
	return b.origin.Z + b.size.Y / 2
end

function Biomes.exitZ(b: Biome): number
	return b.origin.Z - b.size.Y / 2
end

-- the zone after `b` in the chain, if any
function Biomes.nextOf(b: Biome): Biome?
	return Biomes.list[b.index + 1]
end

Biomes.HUB_ORIGIN = Vector3.new(0, 0, 0)

-- The Great Freeze: every zone's ground lies under tinted snow. Its own
-- ground shows only in thawed patches. world/Biome builds it (Biome.FROZEN_GROUND is this table);
-- shared so client effects drawn on the ground can be checked against it (the Sure-foot puff,
-- Logic/SkillFxLogic, tests/SkillFx.spec; re-check 2026-12-05).
Biomes.FROZEN_GROUND = {
	birch = { color = Color3.fromHex("#D3E5CE"), material = Enum.Material.Snow },
	amber = { color = Color3.fromHex("#EFDDBF"), material = Enum.Material.Snow },
	coral = { color = Color3.fromHex("#E9EDE0"), material = Enum.Material.Snow },
	pine = { color = Color3.fromHex("#C6D6D0"), material = Enum.Material.Snow },
	forge = { color = Color3.fromHex("#E3F5FF"), material = Enum.Material.Snow },
	grotto = { color = Color3.fromHex("#BEB3D6"), material = Enum.Material.Snow },
	polar = { color = Color3.fromHex("#DCE5F2"), material = Enum.Material.Snow },
	sanctum = { color = Color3.fromHex("#F0EDE4"), material = Enum.Material.Snow },
} :: { [string]: { color: Color3, material: Enum.Material } }

function Biomes.get(id: string): Biome
	local b = Biomes.byId[id]
	assert(b, `unknown biome {id}`)
	return b
end

return Biomes
