--!strict
-- Pure day/night rules (GAME_SPEC R24): the clock time of a moment in the cycle, how much of night
-- it is (0 day .. 1 night, smooth at dusk and dawn) and whether a weather slot falls at night.

local DayNightData = require(script.Parent.Parent.Config.DayNightData)

local DayNightLogic = {}

-- Seconds into the current cycle.
function DayNightLogic.phase(now: number, epoch: number): number
	return (now - epoch) % DayNightData.CYCLE
end

-- Lighting.ClockTime (0..24) for a phase: day maps SUNRISE..SUNSET over DAY seconds, night maps
-- SUNSET..SUNRISE (through midnight) over the rest; continuous at both ends.
function DayNightLogic.clockTime(phase: number): number
	local d = DayNightData
	local p = phase % d.CYCLE
	if p < d.DAY then
		return d.SUNRISE + (p / d.DAY) * (d.SUNSET - d.SUNRISE)
	end
	local nightHours = 24 - (d.SUNSET - d.SUNRISE)
	return (d.SUNSET + ((p - d.DAY) / (d.CYCLE - d.DAY)) * nightHours) % 24
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 0 in full day, 1 in full night, smooth through dusk and dawn.
function DayNightLogic.nightFactor(clock: number): number
	local d = DayNightData
	local c = clock % 24
	if c >= d.DAWN_END and c <= d.DUSK_START then
		return 0
	elseif c > d.DUSK_START and c < d.DUSK_END then
		return smooth((c - d.DUSK_START) / (d.DUSK_END - d.DUSK_START))
	elseif c > d.DAWN_START and c < d.DAWN_END then
		return 1 - smooth((c - d.DAWN_START) / (d.DAWN_END - d.DAWN_START))
	end
	return 1
end

-- True when at least half of [start, start + duration] (cycle phases) is in the night part.
function DayNightLogic.slotIsNight(startPhase: number, duration: number): boolean
	local d = DayNightData
	local steps = 60
	local night = 0
	for i = 0, steps - 1 do
		local p = (startPhase + (i + 0.5) / steps * duration) % d.CYCLE
		if p >= d.DAY then
			night += 1
		end
	end
	return night * 2 >= steps
end

-- The epoch that makes the clock read `hour` at `now` (QA `time`), on the cycle's day/night split.
function DayNightLogic.epochFor(hour: number, now: number): number
	local d = DayNightData
	local h = hour % 24
	local phase
	if h >= d.SUNRISE and h < d.SUNSET then
		phase = (h - d.SUNRISE) / (d.SUNSET - d.SUNRISE) * d.DAY
	else
		local nightHours = 24 - (d.SUNSET - d.SUNRISE)
		local into = (h - d.SUNSET) % 24
		phase = d.DAY + into / nightHours * (d.CYCLE - d.DAY)
	end
	return now - phase
end

return DayNightLogic
