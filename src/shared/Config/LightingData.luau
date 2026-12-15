--!strict
-- Lighting and atmosphere (GAME_SPEC §7): the base values the server applies to Lighting, and the
-- per-area look (ColorCorrection tint, Atmosphere colour and decay) the client blends to when the
-- camera crosses a border. The lobby is the warm square; each zone uses its palette's tint and fog.
-- Exactly three post effects: Bloom, ColorCorrection and SunRays (§7: ≤ 3).

local Biomes = require(script.Parent.Biomes)

export type Look = {
	tint: Color3, -- ColorCorrection.TintColor
	fog: Color3, -- Atmosphere.Color
	decay: Color3, -- Atmosphere.Decay
}

local LightingData = {}

-- Lighting service properties. LightingStyle Soft + PrioritizeLightingQuality = shadow-mapped,
-- stylised light (the replacement for Technology = ShadowMap). Both are place settings that only
-- Studio (plugin context) can write: world/Lighting.luau `applyPlace`.
LightingData.LIGHTING = {
	ClockTime = 14.5,
	Brightness = 2.2,
	ExposureCompensation = -0.2,
	GlobalShadows = true,
	ShadowSoftness = 0.25,
	EnvironmentDiffuseScale = 0.35,
	EnvironmentSpecularScale = 0.25,
	Ambient = Color3.fromHex("#5A6270"),
	OutdoorAmbient = Color3.fromHex("#8A93A3"),
	GeographicLatitude = 35,
}
LightingData.STYLE = "Soft"
LightingData.PRIORITIZE_QUALITY = true

-- Spec rev 11 (owner: the game's filter itself must be cold, with a light frosty haze): a
-- frosty haze over the whole world (Density 0.46, Offset 0.1) and a pale horizon (Haze 2.4).
LightingData.ATMOSPHERE = {
	Density = 0.46,
	Offset = 0.1,
	Haze = 2.4,
	Glare = 0,
}

-- The air the client breathes by area (Atmosphere Density, Offset, Haze, Glare; Controllers/ZoneLookController
-- blends it with the per-area look, Controllers/WeatherController scales the weather's density and haze
-- by it). Every area breathes ATMOSPHERE except the ones in AREA_AIR.
export type Air = { density: number, offset: number, haze: number, glare: number }
LightingData.AIR = {
	density = LightingData.ATMOSPHERE.Density,
	offset = LightingData.ATMOSPHERE.Offset,
	haze = LightingData.ATMOSPHERE.Haze,
	glare = LightingData.ATMOSPHERE.Glare,
} :: Air

-- Studio QA 2026-12-09 (docs/qa/STUDIO-VISUAL-WORLD-2-2026-12-09.md, H02 and H06b FAIL): in the global air
-- the Heartwood's gold tree read as a blue-grey ghost past about 100 studs. Atmosphere docs (fetched
-- 2026-12-09): Density "the higher the density ... the more in-game objects/terrain will be obscured";
-- a low Offset "may cause 'ghosting' where the skybox can be seen through objects/terrain", raising it
-- "more clearly silhouettes distant objects/terrain against the sky"; Haze is a visible effect "above the
-- horizon and into the distance" tinted by Color; Decay shows only with Haze and Glare above 0. The crown
-- (450-640 studs up) took the sky's blue: Offset 0.1 ghosting plus Density 0.46. Owner 2026-12-09: the giant
-- tree must read majestic and gold; owner 2026-12-09 (later): "generally a golden fog in the Sanctum area".
-- The Radiant Scar and its Heartwood (one look area, "sanctum") breathe clearer, golden air: about 0.65x the
-- density (the tree stays readable), a golden haze at 0.67x the global haze (Haze is tinted by Color, so
-- the gold shows in the distance and over the horizon), Offset 0.6 (a silhouette, no sky through the crown)
-- and some glare so the amber decay shows. Everywhere else the global frosty air is unchanged.
LightingData.AREA_AIR = {
	sanctum = { density = 0.3, offset = 0.6, haze = 1.6, glare = 0.35 } :: Air,
} :: { [string]: Air }
-- ... and its look: a golden air colour (Atmosphere.Color, the haze's hue), an amber decay (the hue away
-- from the sun) and a warm ColorCorrection tint. Owner 2026-12-09: the sanctum is golden, so its look
-- replaces the cold grade (spec rev 11, ZONE_COLD_BLEND) there: blended 0.7 towards COLD_LOOK the golden
-- tint would read cold. Every other area keeps the cold grade.
LightingData.AREA_LOOK = {
	sanctum = {
		tint = Color3.fromHex("#FFECC6"),
		fog = Color3.fromHex("#F7D27C"),
		decay = Color3.fromHex("#E9A443"),
	} :: Look,
} :: { [string]: Look }
-- Seconds to blend into or out of these areas (a slower, smoother change than BLEND: the golden air
-- comes over the player as they walk in from the Polar Expanse).
LightingData.AREA_BLEND = { sanctum = 4 } :: { [string]: number }

-- The air of `area` ("hub" or a biome id).
function LightingData.air(area: string): Air
	return LightingData.AREA_AIR[area] or LightingData.AIR
end

-- Studio QA 2026-12-09 (docs/qa/STUDIO-HEARTWOOD-R2-2026-12-09.md, P01/E06 FAIL): from the Polar Expanse
-- (650-1,100 studs) the Heartwood's tree is a faint blue ghost in the global air; only the star beam's thin
-- Neon core reads (its 12-20 stud LightEmission-1 Beam glow, plain up close, is gone at that range too). The
-- global air stays (owner). Atmosphere docs: Density obscures every in-game object with distance and a low
-- Offset lets the sky show through it ("ghosting"); neither has a per-object exception. So the client lays
-- one gold Highlight over the tree (Controllers/TreeAuraController; Highlight docs: an outline round the
-- object's silhouette and a fill over it; DepthMode Occluded hides it behind nearer objects; 255 per client;
-- the first one on screen costs up to 1 ms of GPU on mobile, more the more of the screen it covers; none
-- while disabled or fully transparent). Its strength (0..1): how cold the air is (the share of the way from
-- the sanctum's Offset back to the global one, so it follows ZoneLookController's 4 s blend) times a
-- distance ramp from the camera to the trunk: none within near0, full from near1 to far0, none past far1.
-- The fill and outline transparencies run from 1 (strength 0) to these values (strength 1).
LightingData.FAR_GLOW = {
	fill = Color3.fromHex("#FFC23A"),
	outline = Color3.fromHex("#FFE7A0"),
	fillTransparency = 0.35,
	outlineTransparency = 0.1,
	near0 = 450,
	near1 = 650,
	far0 = 1250,
	far1 = 1750,
}

-- Owner 2026-12-09 (screenshot from Polar): the Highlight reads as a flat gold cut-out pasted on the
-- view, "definitely not this look" -- switched off; the curve below is kept for a later approach.
LightingData.FAR_GLOW_ON = false

function LightingData.farGlow(air: Air, dist: number): number
	local gold, cold = LightingData.AREA_AIR.sanctum.offset, LightingData.AIR.offset
	local k = math.clamp((gold - air.offset) / (gold - cold), 0, 1)
	local g = LightingData.FAR_GLOW
	local rise = math.clamp((dist - g.near0) / (g.near1 - g.near0), 0, 1)
	local fall = 1 - math.clamp((dist - g.far0) / (g.far1 - g.far0), 0, 1)
	return k * rise * fall
end

-- How an area's air scales the weather's Atmosphere density and haze (WeatherController): the area's share of
-- the global value, so a blizzard stays thicker than a clear day in every area.
function LightingData.airScale(air: Air): (number, number)
	return air.density / LightingData.AIR.density, air.haze / LightingData.AIR.haze
end

-- Dynamic clouds (a Clouds object under Workspace.Terrain), pale and cold.
-- Dark air and a solid cloud ceiling behind the drifting block silhouettes.
LightingData.CLEAR_HUB_OFFSET = 0.6 -- preserve the real Heartwood silhouette at 4,076 studs
LightingData.THUNDER_SKY = {
	fog = Color3.fromHex("#8C99AB"),
	decay = Color3.fromHex("#323A4C"),
	ceiling = Color3.fromHex("#293142"),
	offset = 0.05,
}

LightingData.CLOUDS = {
	Cover = 0.64,
	Density = 0.5,
	Color = Color3.fromHex("#EAF0F6"),
}

LightingData.BLOOM = { Intensity = 0.2, Threshold = 1.5, Size = 24 }
LightingData.COLOR_CORRECTION = { Brightness = 0.02, Contrast = 0.05, Saturation = -0.12 }
LightingData.SUN_RAYS = { Intensity = 0.03, Spread = 0.6 }

-- Post effects the place may contain; anything else in Lighting is removed by the server.
LightingData.POST_EFFECTS = { "Bloom", "ColorCorrection", "SunRays" }

-- Seconds to blend from one area's look to the next.
LightingData.BLEND = 1.5

-- Seconds to blend from area `from` to area `to` (the slower of their AREA_BLEND, at least BLEND).
function LightingData.blendTime(from: string?, to: string): number
	local a = if from then LightingData.AREA_BLEND[from] else nil
	return math.max(LightingData.BLEND, a or 0, LightingData.AREA_BLEND[to] or 0)
end

local function decayOf(fog: Color3): Color3
	local h, s, v = fog:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.1), v * 0.55)
end

-- The cold grade (spec rev 11): the whole game is seen through a cool filter and a frosty haze;
-- warmth comes only from local light (the Heat Tower, lamps), never from the grade. The lobby uses
-- it as is; each zone keeps its own hue, blended halfway towards it.
LightingData.COLD_LOOK = {
	tint = Color3.fromHex("#E6EFFA"),
	fog = Color3.fromHex("#CFE0EE"),
	decay = Color3.fromHex("#A9C2DA"),
} :: Look
LightingData.ZONE_COLD_BLEND = 0.7 -- enough that even the warm zones (Forge, Amber, Sanctum) read cold

LightingData.HUB_LOOK = LightingData.COLD_LOOK

function LightingData.look(area: string): Look
	if area == "hub" then
		return LightingData.HUB_LOOK
	end
	local b = Biomes.byId[area]
	if not b then
		return LightingData.HUB_LOOK
	end
	local own = LightingData.AREA_LOOK[area]
	if own then
		return own
	end
	local cold, k = LightingData.COLD_LOOK, LightingData.ZONE_COLD_BLEND
	local fog = b.palette.fog:Lerp(cold.fog, k)
	local tint = b.palette.tint:Lerp(cold.tint, k)
	return { tint = tint, fog = fog, decay = decayOf(fog):Lerp(cold.decay, k) }
end

-- The area a world Z position belongs to: the lobby until the middle of the border before zone 1,
-- then each zone until the middle of the border after it.
function LightingData.areaAt(z: number): string
	local first = Biomes.list[1]
	if z > (Biomes.LOBBY_EDGE_Z + Biomes.entryZ(first)) / 2 then
		return "hub"
	end
	for _, b in Biomes.list do
		local nextZone = Biomes.nextOf(b)
		local edge = if nextZone then (Biomes.exitZ(b) + Biomes.entryZ(nextZone)) / 2 else -math.huge
		if z > edge then
			return b.id
		end
	end
	return Biomes.list[#Biomes.list].id
end

return LightingData
