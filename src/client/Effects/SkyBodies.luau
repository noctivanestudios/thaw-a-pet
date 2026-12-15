--!strict
-- Square sun and moon (Config/SkyData SUN / MOON; owner 2026-12-04 "квадратні хмари і сонце"). The engine
-- draws both: the Sky's sun and moon textures become a plain white rectangle (SkyData.BODY_TEXTURE), so
-- each body is a square, at SUN.size / MOON.size degrees. The frosty haze does not fog the engine's bodies
-- (gate 7), and the atmosphere's glow is the halo.

local Lighting = game:GetService("Lighting")
local SkyData = require(game:GetService("ReplicatedStorage").Shared.Config.SkyData)

local SkyBodies = {}

local applied: Sky? = nil
local hidden = false

-- Turns the Sky's round sun and moon into squares (the stars stay).
function SkyBodies.apply(sky: Sky?)
	if not sky or not SkyData.REPLACE_BODIES then
		applied = nil
		return
	end
	sky.CelestialBodiesShown = true
	sky.SunTextureId = SkyData.BODY_TEXTURE
	sky.MoonTextureId = SkyData.BODY_TEXTURE
	sky.SunAngularSize = if hidden then 0 else SkyData.SUN.size
	sky.MoonAngularSize = if hidden then 0 else SkyData.MOON.size
	applied = sky
end

-- 10 Hz: the engine draws the bodies at full brightness whatever the weather (gate 8), so thick air
-- (Atmosphere density from BODY_HIDE_DENSITY, a blizzard) hides them.
function SkyBodies.setLook(density: number)
	local want = density >= SkyData.BODY_HIDE_DENSITY
	-- Lighting can replicate after controller startup or replace its Sky during
	-- a weather blend. Apply the current density to the live instance on arrival.
	local sky = applied
	if not sky or sky.Parent ~= Lighting then
		sky = Lighting:FindFirstChildOfClass("Sky")
	end
	if want ~= hidden or sky ~= applied or (sky and not sky.CelestialBodiesShown) then
		hidden = want
		SkyBodies.apply(sky)
	end
end

-- For checks: what the Sky shows.
function SkyBodies.state(): { [string]: any }
	local sky = applied
	if not sky then
		return { applied = false }
	end
	return {
		applied = true,
		shown = sky.CelestialBodiesShown,
		hidden = hidden,
		sun = { texture = sky.SunTextureId, size = sky.SunAngularSize },
		moon = { texture = sky.MoonTextureId, size = sky.MoonAngularSize },
	}
end

return SkyBodies
