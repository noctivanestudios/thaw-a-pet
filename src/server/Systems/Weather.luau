--!strict
-- The server weather cycle (GAME_SPEC R22, §4 Weather). One weather for the server: a fresh server
-- starts in Clear Skies; every DURATION seconds the next one is drawn (WeatherLogic.next, never the
-- same twice). Published as Workspace attributes `Weather` (id) and `WeatherEndsAt` (server time);
-- clients show the look, the HUD chip and a toast per change. No remotes. The modifiers are read
-- through Weather.effects (WTH-02): Systems/Ice (respawn seconds, thaw speed, the variant chance of
-- blocks rolled now) and Systems/Rewards (catch Coins). Those systems require this module, so it
-- requires QA only inside `start` (QA requires Ice: a top-level require would be a cycle).
-- Day and night (R24) run on their own clock: the server publishes the cycle start `DayEpoch`
-- (the moment the first weather began, so a night is exactly the third 10-minute slot); a weather
-- never changes the time of day. Night-only weathers (Aurora Night) are drawn only for night slots.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeatherData = require(ReplicatedStorage.Shared.Config.WeatherData)
local WeatherLogic = require(ReplicatedStorage.Shared.Logic.WeatherLogic)
local DayNightLogic = require(ReplicatedStorage.Shared.Logic.DayNightLogic)
local Analytics = require(script.Parent.Parent.Analytics)

local Weather = {}

local current = WeatherData.FIRST
local endsAt = 0
local epoch = 0
local rng = Random.new()
local listeners: { (string) -> () } = {}

function Weather.current(): string
	return current
end

function Weather.endsAt(): number
	return endsAt
end

function Weather.effects(): WeatherLogic.Effects
	return WeatherLogic.effects(current)
end

function Weather.onChanged(cb: (string) -> ())
	table.insert(listeners, cb)
end

-- Sets the weather now for `seconds` (default DURATION). Server code and QA only.
function Weather.set(id: any, seconds: any?, heavy: boolean?): (boolean, string?)
	if not WeatherLogic.get(id) then
		return false, "unknown weather"
	end
	local duration = if seconds == nil then WeatherData.DURATION else seconds
	if type(duration) ~= "number" or duration ~= duration or duration < 1 or duration > 3600 then
		return false, "duration must be 1-3600 s"
	end
	current = id
	endsAt = Workspace:GetServerTimeNow() + duration
	local severe = id == "thundershow"
		and (if heavy ~= nil then heavy else rng:NextNumber() < WeatherData.THUNDER.heavyChance)
	Workspace:SetAttribute("HeavyStorm", severe)
	Workspace:SetAttribute("Weather", id)
	Workspace:SetAttribute("WeatherEndsAt", endsAt)
	-- analytics: one event per change for the server (logged against one player in it)
	local someone = Players:GetPlayers()[1]
	if someone then
		Analytics.custom(someone, "WeatherChanged", 1, { id })
	end
	for _, cb in listeners do
		task.spawn(cb, id)
	end
	return true
end

-- Whether the slot starting at `at` (default now) falls at night.
function Weather.nightSlot(at: number?): boolean
	local t = at or Workspace:GetServerTimeNow()
	return DayNightLogic.slotIsNight(DayNightLogic.phase(t, epoch), WeatherData.DURATION)
end

local function setEpoch(value: number)
	epoch = value
	Workspace:SetAttribute("DayEpoch", epoch)
end

function Weather.start()
	local QA = require(script.Parent.QA) :: any
	setEpoch(Workspace:GetServerTimeNow())
	Weather.set(WeatherData.FIRST)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = Workspace:GetServerTimeNow()
			if now >= endsAt then
				-- the next slot starts at the scheduled boundary, not at this (up to 0.25 s late) wake-up,
				-- so the slots stay on the DayEpoch grid over a long server life (Codex review); after a
				-- long stall or a QA weather the grid restarts from now
				local boundary = endsAt
				local nextEnd = boundary + WeatherData.DURATION
				if nextEnd <= now + 1 then
					boundary, nextEnd = now, now + WeatherData.DURATION
				end
				local id = WeatherLogic.next(current, rng:NextNumber(), Weather.nightSlot(boundary))
				Weather.set(id, nextEnd - now)
			end
		end
	end)
	QA.register("time", "time <hour 0-24>: move the day/night clock so it reads that hour now", function(hour: any): any
		local h = tonumber(hour)
		if not h or h ~= h or h < 0 or h > 24 then
			return "hour must be 0-24"
		end
		setEpoch(DayNightLogic.epochFor(h, Workspace:GetServerTimeNow()))
		return { epoch = epoch }
	end)
	QA.register(
		"weather",
		"weather <id> [seconds] [light|heavy]: set the weather now for seconds (default 600)",
		function(id: any, seconds: any, strength: any): any
			local duration = tonumber(seconds)
			if seconds ~= nil and duration == nil then
				return "seconds must be a number"
			end
			if strength ~= nil and (id ~= "thundershow" or (strength ~= "light" and strength ~= "heavy")) then
				return "use light or heavy with thundershow"
			end
			local ok, reason = Weather.set(id, duration, if strength == nil then nil else strength == "heavy")
			if not ok then
				return reason
			end
			return { weather = current, endsAt = endsAt }
		end
	)
end

return Weather
