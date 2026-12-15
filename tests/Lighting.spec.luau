--!strict
-- CORE-07-AC1: the place's Lighting has the §7 values after the server applied them (playtest;
-- an Edit-mode run applies them first), at most three post effects, and every area has a look.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local LightingData =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("LightingData"))
local SkyData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("SkyData"))
local Biomes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Biomes"))

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-3
end

return function(t: any)
	if not RunService:IsRunning() then
		local builder = ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("Lighting")
		local LightingBuilder = require(builder) :: any
		LightingBuilder.apply()
	end

	t.test("Lighting values match §7", function()
		t.expect(near(Lighting.Brightness, 2.2)).toBe(true)
		t.expect(near(Lighting.ExposureCompensation, -0.2)).toBe(true)
		t.expect(near(Lighting.ClockTime, 14.5)).toBe(true)
		t.expect(Lighting.GlobalShadows).toBe(true)
		t.expect(Lighting.LightingStyle.Name).toBe(LightingData.STYLE)
		t.expect(Lighting.PrioritizeLightingQuality).toBe(LightingData.PRIORITIZE_QUALITY)
		local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
		t.expect(bloom ~= nil).toBe(true)
		t.expect(near((bloom :: BloomEffect).Threshold, 1.5)).toBe(true)
		t.expect(near((bloom :: BloomEffect).Intensity, 0.2)).toBe(true)
		local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
		t.expect(atmosphere ~= nil).toBe(true)
		t.expect(near((atmosphere :: Atmosphere).Density, 0.46)).toBe(true)
		t.expect(near((atmosphere :: Atmosphere).Haze, 2.4)).toBe(true)
		t.expect(near((atmosphere :: Atmosphere).Glare, 0)).toBe(true)
	end)

	t.test("base lighting supplies visible square celestial bodies even in an empty place", function()
		local sky = Lighting:FindFirstChildOfClass("Sky")
		assert(sky, "no Sky in Lighting")
		t.expect(sky.CelestialBodiesShown).toBe(true)
		t.expect(sky.SunTextureId).toBe(SkyData.BODY_TEXTURE)
		t.expect(sky.MoonTextureId).toBe(SkyData.BODY_TEXTURE)
		t.expect(near(sky.SunAngularSize, SkyData.SUN.size)).toBe(true)
		t.expect(near(sky.MoonAngularSize, SkyData.MOON.size)).toBe(true)
	end)

	t.test("pale clouds cover the sky (spec rev 10)", function()
		local clouds = game:GetService("Workspace").Terrain:FindFirstChildOfClass("Clouds")
		t.expect(clouds ~= nil).toBe(true)
		t.expect((clouds :: Clouds).Enabled).toBe(true)
		t.expect(near((clouds :: Clouds).Cover, LightingData.CLOUDS.Cover)).toBe(true)
		t.expect(near((clouds :: Clouds).Density, LightingData.CLOUDS.Density)).toBe(true)
		t.expect((clouds :: Clouds).Color).toBe(LightingData.CLOUDS.Color)
		local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") :: Atmosphere
		t.expect(near(atmosphere.Offset, LightingData.ATMOSPHERE.Offset)).toBe(true)
	end)

	t.test("at most three post effects in Lighting", function()
		local n = 0
		for _, child in Lighting:GetChildren() do
			if child:IsA("PostEffect") then
				n += 1
			end
		end
		t.expect(n <= 3).toBe(true)
		t.expect(Lighting:FindFirstChildOfClass("DepthOfFieldEffect")).toBe(nil)
	end)

	t.test("every area has its own look and the border midpoints split the areas", function()
		t.expect(LightingData.areaAt(0)).toBe("hub")
		for _, b in Biomes.list do
			local mid = (Biomes.entryZ(b) + Biomes.exitZ(b)) / 2
			t.expect(LightingData.areaAt(mid)).toBe(b.id)
			-- each zone keeps its own hue, blended towards the cold grade (spec rev 11); owner 2026-12-09:
			-- the Scar and the Heartwood have their own golden look (LightingData.AREA_LOOK)
			local k = LightingData.ZONE_COLD_BLEND
			local own = LightingData.AREA_LOOK[b.id]
			t.expect(LightingData.look(b.id).tint)
				.toBe(if own then own.tint else b.palette.tint:Lerp(LightingData.COLD_LOOK.tint, k))
			t.expect(LightingData.look(b.id).fog)
				.toBe(if own then own.fog else b.palette.fog:Lerp(LightingData.COLD_LOOK.fog, k))
		end
		t.expect(LightingData.areaAt(Biomes.exitZ(Biomes.list[#Biomes.list]) - 500)).toBe(Biomes.list[#Biomes.list].id)
	end)

	t.test("the grade is cold in every area but the golden sanctum (spec rev 11)", function()
		local areas = { "hub" }
		for _, b in Biomes.list do
			table.insert(areas, b.id)
		end
		for _, area in areas do
			local look = LightingData.look(area)
			-- cold = the tint and fog lean blue, never red; owner 2026-12-09: the Scar and its Heartwood
			-- are golden (AREA_LOOK: a warm tint and golden air)
			if LightingData.AREA_LOOK[area] then
				t.expect(look.tint.R > look.tint.B and look.fog.R > look.fog.B).toBe(true)
			else
				t.expect(look.tint.B >= look.tint.R).toBe(true)
				t.expect(look.fog.B >= look.fog.R).toBe(true)
			end
		end
		local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") :: ColorCorrectionEffect
		t.expect(cc.Saturation <= -0.1).toBe(true)
	end)
end
