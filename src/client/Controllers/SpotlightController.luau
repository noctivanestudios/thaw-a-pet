--!strict
-- The hub's physical display supplies the mounted exhibit and its SurfaceGui labels.
-- Without a mount there is no display. Never fall back to a HUD card on the tower.
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Spotlight = require(Shared.Logic.WildlifeSpotlight)
local Biomes = require(Shared.Config.Biomes)
local Rarities = require(Shared.Config.Rarities)
local Settings = require(script.Parent.SettingsController)
local PetBuilder = require(Shared.PetBuilder)
local PetLogic = require(Shared.Logic.PetLogic)
local Players = game:GetService("Players")
local Controller = { order = 67 }

-- Apply only to a dedicated display copy. Preserve facial contrast in the blue tint.
local function hologram(model: Model)
	local blue = Color3.fromRGB(16, 63, 152)
	local cyan = Color3.fromRGB(105, 231, 255)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local c = part.Color
			local light = 0.21 * c.R + 0.72 * c.G + 0.07 * c.B
			part.Color = blue:Lerp(cyan, light)
			part.Material = Enum.Material.SmoothPlastic
			part.Reflectance = 0
			part.Transparency = 0
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end

	-- Blend one veil over the visible silhouette. Every surface writes depth so
	-- the far side and the internal joins stay hidden as the exhibit rotates.
	local glow = Instance.new("Highlight")
	glow.Name = "Projection"
	glow.Adornee = model
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.FillColor = cyan
	glow.FillTransparency = 0.82
	glow.OutlineColor = Color3.fromRGB(134, 246, 255)
	glow.OutlineTransparency = 0.32
	glow.Parent = model
end

local function project(id: string, emitter: BasePart): Model
	local copy = PetBuilder.build(id, "normal", {
		scale = PetLogic.worldScale(id, 1),
		castShadow = false,
		sparkle = false,
	})
	hologram(copy)
	local bounds, extent = copy:GetBoundingBox()
	local bottom = bounds * CFrame.new(0, -extent.Y / 2, 0)
	local mount = emitter.CFrame * CFrame.Angles(0, -math.pi / 4, 0) * CFrame.new(0, 0.76, 0)
	copy:PivotTo(mount * bottom:ToObjectSpace(copy:GetPivot()))
	copy.Parent = Workspace
	return copy
end

function Controller.start()
	local current = ""
	local model: Model? = nil
	local origin = CFrame.identity
	local draw, check = 0, 0
	local emitter: BasePart? = nil
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now < draw then
			return
		end
		if now >= check then
			check = now + 0.4
			local world = Workspace:FindFirstChild("World")
			local hub = world and world:FindFirstChild("Hub")
			local stand = hub and hub:FindFirstChild("WildlifeSpotlight")
			local lens = stand and stand:FindFirstChild("Emitter")
			local character = Players.LocalPlayer.Character
			local near = if lens
					and lens:IsA("BasePart")
					and character
					and (character:GetPivot().Position - lens.Position).Magnitude < 165
				then lens
				else nil
			if near ~= emitter then
				if model then
					model:Destroy()
					model = nil
				end
				emitter = near
			end
		end
		local lens = emitter
		if not lens or not lens.Parent then
			draw = check
			return
		end
		local quiet = Settings.shown("lowFx") == true or GuiService.ReducedMotionEnabled
		draw = if quiet then now + 0.2 else now
		local sp, phase = Spotlight.at(Workspace:GetServerTimeNow())
		if not sp then
			return
		end
		if current ~= sp.id or not model or not model.Parent then
			local copy = project(sp.id, lens)
			if model then
				model:Destroy()
			end
			origin = copy:GetPivot()
			model = copy
			current = sp.id
			local rarity = Rarities.byId[sp.rarity]
			for _, item in lens.Parent:GetDescendants() do
				if item:IsA("TextLabel") then
					if item.Name == "Species" then
						item.Text = sp.name
					elseif item.Name == "Habitat" then
						item.Text = rarity.name .. " | " .. Biomes.get(sp.biome).name
						item.TextColor3 = rarity.color:Lerp(Color3.new(1, 1, 1), 0.26)
					end
				end
			end
		end
		local display = model
		if display then
			if not quiet then
				local angle = phase * math.pi * 4
				display:PivotTo(origin * CFrame.new(0, 0.14 * math.sin(4 * angle), 0) * CFrame.Angles(0, angle, 0))
			elseif display:GetPivot() ~= origin then
				display:PivotTo(origin)
			end
		end
	end)
end

return Controller
