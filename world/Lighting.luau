--!strict
-- Applies the base lighting of GAME_SPEC §7 (Config/LightingData) to the Lighting service: service
-- properties, one Atmosphere, and exactly the post effects listed in LightingData.POST_EFFECTS
-- (anything else, such as the template's DepthOfField, is removed). Runs on the server at start, so
-- every client gets the same base; the per-area tint and fog are blended on the client.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LightingData = require(ReplicatedStorage.Shared.Config.LightingData)
local SkyData = require(ReplicatedStorage.Shared.Config.SkyData)

local LightingBuilder = {}

local function ensure<T>(className: string, name: string): T
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName ~= className then
		existing:Destroy()
		existing = nil
	end
	if not existing then
		local inst = Instance.new(className :: any)
		inst.Name = name
		inst.Parent = Lighting
		existing = inst
	end
	return existing :: any
end

local function assign(inst: Instance, props: { [string]: any })
	for key, value in props do
		(inst :: any)[key] = value
	end
end

function LightingBuilder.apply()
	assign(Lighting, LightingData.LIGHTING)
	-- LightingStyle and PrioritizeLightingQuality are place settings: game scripts may not write
	-- them (capability PluginOrOpenCloud). They are set in Studio (`LightingBuilder.applyPlace` from
	-- execute_luau in Edit) and saved with the place; the server only reports a mismatch.
	if
		Lighting.LightingStyle.Name ~= LightingData.STYLE
		or Lighting.PrioritizeLightingQuality ~= LightingData.PRIORITIZE_QUALITY
	then
		warn(
			`[Lighting] place settings differ from LightingData: LightingStyle {Lighting.LightingStyle.Name}, PrioritizeLightingQuality {Lighting.PrioritizeLightingQuality}`
		)
	end

	-- A fresh Rojo place can have no Sky. Preserve any authored skybox and
	-- its name. Configure a new one before clients see its default round sun.
	if SkyData.REPLACE_BODIES then
		local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
		sky.CelestialBodiesShown = true
		sky.SunTextureId = SkyData.BODY_TEXTURE
		sky.MoonTextureId = SkyData.BODY_TEXTURE
		sky.SunAngularSize = SkyData.SUN.size
		sky.MoonAngularSize = SkyData.MOON.size
		if not sky.Parent then
			sky.Parent = Lighting
		end
	end

	local hub = LightingData.HUB_LOOK
	local atmosphere = ensure("Atmosphere", "Atmosphere") :: Atmosphere
	assign(atmosphere, LightingData.ATMOSPHERE)
	atmosphere.Color = hub.fog
	atmosphere.Decay = hub.decay

	assign(ensure("BloomEffect", "Bloom"), LightingData.BLOOM)
	local cc = ensure("ColorCorrectionEffect", "ColorCorrection") :: ColorCorrectionEffect
	assign(cc, LightingData.COLOR_CORRECTION)
	cc.TintColor = hub.tint
	assign(ensure("SunRaysEffect", "SunRays"), LightingData.SUN_RAYS)

	-- clouds live under Terrain, not Lighting
	local terrain = Workspace.Terrain
	local clouds = terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds");
		(clouds :: Clouds).Parent = terrain
	end
	assign(clouds :: Clouds, LightingData.CLOUDS);
	(clouds :: Clouds).Enabled = true

	-- only the listed post effects stay (Studio Edit and the server both run this)
	for _, child in Lighting:GetChildren() do
		if child:IsA("PostEffect") and not table.find(LightingData.POST_EFFECTS, child.Name) then
			child:Destroy()
		end
	end
end

-- Studio Edit only (plugin context): the place settings a game script cannot write.
function LightingBuilder.applyPlace()
	Lighting.LightingStyle = (Enum.LightingStyle :: any)[LightingData.STYLE]
	Lighting.PrioritizeLightingQuality = LightingData.PRIORITIZE_QUALITY
	LightingBuilder.apply()
end

return LightingBuilder
