--!strict
-- Weather (GAME_SPEC R22, §4 Weather; rev 9 owner request). One weather for the whole server,
-- changed every DURATION seconds, never the same twice in a row; a fresh server starts in FIRST.
-- Numbers only: names and effect texts are in UiText.weather, the modifiers are read through
-- WeatherLogic.effects, the look is applied by the client (Controllers/WeatherController).

export type Effects = {
	respawnSeconds: number?, -- block respawn time while active (default: the Ice system's 6 s)
	thawSpeed: number?, -- multiplies thaw speed (R14, inside the x40 cap)
	catchCoins: number?, -- multiplies catch Coins (inside the x6 coin cap)
	variantChance: number?, -- multiplies the Frost/Golden/Crystal variant chance of blocks rolled now
}

-- Look relative to the time of day (day/night: Config/DayNightData, rev 13): the weather never sets
-- the clock; it scales the light and sets haze, clouds, grade and particles. ColorCorrection.TintColor
-- and Atmosphere.Color/Decay stay with the per-area look (ZoneLook).
export type Look = {
	brightnessK: number?, -- multiplies Lighting.Brightness
	exposureDelta: number?, -- added to ExposureCompensation
	nightExposureDelta: number?, -- defaults to the daytime offset
	sunShift: Color3?, -- Lighting.ColorShift_Top by day (moonlight takes over at night)
	density: number?, -- Atmosphere
	haze: number?,
	cloudCover: number?,
	nightCloudCover: number?, -- cloud cover at full night (default: cloudCover); a clear night shows stars
	cloudDensity: number?,
	ccBrightness: number?, -- ColorCorrection
	saturation: number?,
	snow: number?, -- particles per second (falling flakes round the camera)
	wind: number?, -- sideways push on the flakes (studs/s^2); 0 = they fall almost straight down
	gust: number?, -- driven snow per second in a small box round the camera (reads through fog)
	streaks: number?, -- wind streaks per second
	drips: number?, -- meltwater drips per second, summed over the icicles near the camera
	aurora: boolean?, -- northern lights, visible only at night
	-- night light for this weather (default: DayNightData.NIGHT), blended in by the night factor
	nightAmbient: Color3?,
	nightOutdoorAmbient: Color3?,
	moonShift: Color3?, -- Lighting.ColorShift_Top at night
	contrast: number?, -- ColorCorrection
	bloomIntensity: number?, -- BloomEffect (default: LightingData.BLOOM)
	bloomThreshold: number?,
	bloomSize: number?,
	-- blocky sky (Config/SkyData): share of the cloud slabs shown 0..1 (default 0.5), at night (default
	-- `clouds`), their day colour (default SkyData.DAY; night is SkyData.NIGHT), and the stars (Sky.StarCount)
	clouds: number?,
	nightClouds: number?,
	cloudTint: Color3?,
	nightCloudTint: Color3?, -- the clouds' night colour (default SkyData.NIGHT)
	stars: number?,
}

export type Weather = {
	id: string,
	weight: number,
	nightOnly: boolean?, -- drawn only for a weather slot that falls at night (rev 13)
	effects: Effects,
	look: Look,
}

local hex = Color3.fromHex

local WeatherData = {}

WeatherData.DURATION = 600
WeatherData.FIRST = "clear"
WeatherData.BLEND = 8 -- seconds the look takes to change

-- Thundershow rolls independently in each outdoor field. Times in seconds, distances in studs.
WeatherData.THUNDER = {
	radius = 6,
	warning = 2,
	stun = 1.5,
	targetChance = 0.38,
	heavyChance = 0.4,
	towerWarning = 0.35,
	light = { fieldMin = 7, fieldMax = 11, rodMin = 2.3, rodMax = 4.2 },
	heavy = { fieldMin = 3.8, fieldMax = 6.2, rodMin = 1.1, rodMax = 2.05 },
	visualRange = 540,
}

WeatherData.list = {
	{
		id = "clear",
		weight = 35,
		effects = {},
		look = { density = 0.32, haze = 1.65, nightCloudCover = 0.32, clouds = 0.6, nightClouds = 0.4 },
	},
	{
		id = "snowfall",
		weight = 25,
		effects = { respawnSeconds = 4.5 },
		look = {
			brightnessK = 0.86,
			exposureDelta = -0.05,
			density = 0.54,
			haze = 3.2,
			cloudCover = 0.8,
			cloudDensity = 0.6,
			snow = 210, -- 140 read as sparse (judge, WTH-01-AC3)
			wind = 3,
			clouds = 0.9,
			cloudTint = hex("#C9D0DA"),
		},
	},
	{
		id = "warmFront",
		weight = 15,
		effects = { thawSpeed = 1.15 },
		look = {
			brightnessK = 1.3,
			exposureDelta = 0.2,
			sunShift = hex("#FFC48A"),
			density = 0.38,
			haze = 1.4,
			cloudCover = 0.42,
			cloudDensity = 0.35,
			saturation = 0,
			drips = 50,
			clouds = 0.6,
		},
	},
	{
		id = "blizzard",
		weight = 15,
		effects = { thawSpeed = 0.9, catchCoins = 1.4 },
		look = {
			brightnessK = 0.64,
			exposureDelta = -0.1,
			density = 0.66,
			haze = 4.2, -- dense frost (Snowfall 3.2); 5 washed every flake out (judge round 3)
			cloudCover = 0.92,
			cloudDensity = 0.85,
			ccBrightness = 0,
			saturation = -0.25,
			-- the fog hides far flakes, so Blizzard read sparser than Snowfall (judges rounds 2-3): the
			-- particle budget moves to a small box round the camera (dense driven snow and the streaks
			-- in front of the fog); fewer far flakes, about 1,900 particles alive in all (was 2,500)
			snow = 170,
			wind = 26, -- driven snow: the flakes fly sideways with the streaks (judge, WTH-01-AC3)
			gust = 620,
			streaks = 110,
			clouds = 1,
			cloudTint = hex("#A7AFBA"),
		},
	},
	{
		id = "aurora",
		weight = 10,
		nightOnly = true,
		effects = { variantChance = 2 },
		-- the event's hero is the sky (owner reference 2026-12-04, docs/notes/AURORA.md): a darker, colder,
		-- calmer night (blue-violet ambient on the snow, less saturation), clear air and few clouds so the
		-- curtains show, and a soft bloom on their bright teal bottoms
		look = {
			exposureDelta = -0.4,
			density = 0.2,
			haze = 0.3,
			cloudCover = 0.12,
			cloudDensity = 0.25,
			saturation = -0.2,
			contrast = 0.14,
			nightAmbient = hex("#4E4E7C"),
			nightOutdoorAmbient = hex("#6A689C"),
			moonShift = hex("#AEB4E8"),
			bloomIntensity = 0.35,
			bloomThreshold = 1,
			bloomSize = 40,
			clouds = 0.65, -- many small dark slabs in front of the glow (the reference)
			-- dark navy slabs in front of the glow (gate 8: the Clear night colour glows white with bloom here)
			nightCloudTint = hex("#3B4058"),
			stars = 1500, -- sparse small bluish stars (the reference)
			aurora = true,
		},
	},
	{
		id = "thundershow",
		weight = 2,
		effects = {},
		look = {
			-- Same particle budget as Blizzard. Denser cloud, darker daylight.
			brightnessK = 0.5,
			exposureDelta = -0.95,
			nightExposureDelta = -1.65,
			sunShift = hex("#A4BADE"),
			density = 0.735,
			haze = 5.1,
			ccBrightness = 0,
			snow = 170,
			gust = 620,
			cloudCover = 1,
			cloudDensity = 1,
			clouds = 1,
			nightClouds = 1,
			cloudTint = hex("#111628"),
			nightCloudTint = hex("#080B14"),
			saturation = -0.14,
			streaks = 110,
			wind = 30,
			stars = 0,
		},
	},
} :: { Weather }

WeatherData.byId = {} :: { [string]: Weather }
for _, w in WeatherData.list do
	WeatherData.byId[w.id] = w
end

-- A storm rolls once per weather slot. Both strengths share the same rarity and game rules.
local light = table.clone(WeatherData.byId.thundershow.look)
light.brightnessK = 0.56
light.exposureDelta = -0.6
light.nightExposureDelta = -1.3
light.density = 0.69
light.haze = 4.5
light.clouds = 0.94
light.nightClouds = 0.94
light.cloudTint = hex("#252F44")
light.nightCloudTint = hex("#141B2D")
light.gust = 420
light.streaks = 70
light.wind = 22
WeatherData.LIGHT_STORM = light

return WeatherData
