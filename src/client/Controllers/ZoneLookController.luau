--!strict
-- Per-area look (GAME_SPEC §7): when the camera crosses a border, blends Lighting's
-- ColorCorrection tint and the Atmosphere colour and decay to that area's look (LightingData) over
-- LightingData.BLEND seconds. Local only: every player sees the area their own camera is in.
-- Owner 2026-12-09 (the Heartwood's gold tree in the haze): each area also has its air
-- (LightingData.air): Offset and Glare are tweened here; the density and haze are the weather's
-- (WeatherController), scaled by `ZoneLookController.air()`, which blends over the same seconds.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local LightingData = require(ReplicatedStorage.Shared.Config.LightingData)

local ZoneLookController = {}
ZoneLookController.order = 5

local current: string? = nil
local listeners: { (string) -> () } = {}
-- the air blend: from `airFrom` (the air when the camera last crossed a border) to `airTo`
local airFrom: LightingData.Air = LightingData.AIR
local airTo: LightingData.Air = LightingData.AIR
local airStart = 0
local airSeconds = 0

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The air now (Sine in-out over the blend, as the tweens).
function ZoneLookController.air(): LightingData.Air
	local t = if airSeconds <= 0 then 1 else math.clamp((os.clock() - airStart) / airSeconds, 0, 1)
	t = 0.5 - 0.5 * math.cos(t * math.pi)
	return {
		density = lerp(airFrom.density, airTo.density, t),
		offset = lerp(airFrom.offset, airTo.offset, t),
		haze = lerp(airFrom.haze, airTo.haze, t),
		glare = lerp(airFrom.glare, airTo.glare, t),
	}
end

function ZoneLookController.area(): string?
	return current
end

function ZoneLookController.onChanged(cb: (string) -> ())
	table.insert(listeners, cb)
end

-- A single tween owns the fog even when the camera crosses a boundary mid-storm.
local weather: string? = nil
local function fog(area: string, info: TweenInfo)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		return
	end
	local overcast = weather == "thundershow"
	local sky = LightingData.THUNDER_SKY
	local look, air = LightingData.look(area), LightingData.air(area)
	TweenService:Create(atmosphere, info, {
		Color = if overcast then sky.fog else look.fog,
		Decay = if overcast then sky.decay else look.decay,
		Offset = if overcast
			then sky.offset
			elseif weather == "clear" and area == "hub" then LightingData.CLEAR_HUB_OFFSET
			else air.offset,
		Glare = if overcast then 0 else air.glare,
	}):Play()
end

local function transition(seconds: number): TweenInfo
	return TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
end

function ZoneLookController.setWeather(id: string, seconds: number)
	if id == weather then
		return
	end
	weather = id
	if current then
		fog(current, transition(seconds))
	end
end

local function blend(area: string, seconds: number)
	local look = LightingData.look(area)
	local info = transition(seconds)
	local cc = Lighting:FindFirstChild("ColorCorrection")
	if cc and cc:IsA("ColorCorrectionEffect") then
		TweenService:Create(cc, info, { TintColor = look.tint }):Play()
	end
	local air = LightingData.air(area)
	airFrom, airTo, airStart, airSeconds = ZoneLookController.air(), air, os.clock(), seconds
	if weather ~= "thundershow" then
		fog(area, info)
	end
end

local function check(seconds: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local area = LightingData.areaAt(camera.CFrame.Position.Z)
	if area ~= current then
		-- (into or out of an area with its own look, e.g. the sanctum's golden air: a slower blend)
		local s = if seconds > 0 then LightingData.blendTime(current, area) else 0
		current = area
		blend(area, s)
		for _, cb in listeners do
			task.spawn(cb, area)
		end
	end
end

function ZoneLookController.init() end

function ZoneLookController.start(_snapshot: { [string]: any })
	check(0)
	task.spawn(function()
		while true do
			task.wait(0.25)
			check(LightingData.BLEND)
		end
	end)
end

return ZoneLookController
