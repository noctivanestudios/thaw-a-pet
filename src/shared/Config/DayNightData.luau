--!strict
-- Day and night (GAME_SPEC R24, rev 13 owner request: the time of day never depends on the weather).
-- One shared clock for the server: a 30-minute cycle, 20 minutes of day (sunrise 6:30 to sunset
-- 18:00) and 10 minutes of night, so a night is exactly one 10-minute weather slot. The server
-- publishes the cycle start (Workspace attribute `DayEpoch`); every client derives the same time.

local hex = Color3.fromHex

local DayNightData = {}

DayNightData.CYCLE = 1800
DayNightData.DAY = 1200
DayNightData.SUNRISE = 6.5
DayNightData.SUNSET = 18

-- Night lighting (moonlit, readable): blended in by the night factor (DayNightLogic.nightFactor).
DayNightData.NIGHT = {
	brightness = 1.6,
	exposure = 0.5,
	outdoorAmbient = hex("#7A8FBF"),
	ambient = hex("#56638A"),
	sunShift = hex("#9FB8FF"), -- Lighting.ColorShift_Top (moonlight)
}

-- Dusk and dawn: the night factor rises from 0 at DUSK_START to 1 at DUSK_END, and falls from 1 at
-- DAWN_START to 0 at DAWN_END (hours).
DayNightData.DUSK_START = 17
DayNightData.DUSK_END = 19.5
DayNightData.DAWN_START = 4.5
DayNightData.DAWN_END = 7

return DayNightData
