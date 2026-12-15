--!strict
-- Spec rev 153 (GAME_SPEC §4 Hazards): the warning while the local player wades in the Radiant Scar's
-- molten pool. The server alone deals the damage (Systems/Hazards); this only plays the cue: the thaw
-- sizzle as a loop at the feet and a few sparks off the legs (no sparks under Low effects). Reads the same
-- boxes and the same feet as the server (Logic/HazardLogic), ten times a second.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HazardLogic = require(ReplicatedStorage:WaitForChild("Shared").Logic.HazardLogic)
local Sfx = require(script.Parent.Parent.Effects.Sfx)
local SettingsController = require(script.Parent.SettingsController)

local HazardController = {}

HazardController.POLL = 0.1 -- seconds between checks
HazardController.SOUND = "thaw_sizzle"

local player = Players.LocalPlayer
local sizzle: Sound? = nil
local sparks: ParticleEmitter? = nil

local function lowFx(): boolean
	local ok, v = pcall(SettingsController.shown, "lowFx")
	return (ok and v == true) or GuiService.ReducedMotionEnabled
end

local function inHazard(feet: Vector3): boolean
	for _, inst in CollectionService:GetTagged(HazardLogic.TAG) do
		-- The rim is above the pool. Skip the streamed bank scan when outside the pit.
		if inst:IsA("BasePart") and feet.Y <= inst.Position.Y + inst.Size.Y / 2 + 1 then
			if HazardLogic.inAny(HazardLogic.burnAreas(inst), feet) then
				return true
			end
		end
	end
	return false
end

local function stopCue()
	Sfx.stop(sizzle)
	sizzle = nil
	if sparks then
		sparks:Destroy()
		sparks = nil
	end
end

local function startCue(root: BasePart)
	if not sizzle then
		sizzle = Sfx.play(HazardController.SOUND, root, 0.05, 1.6)
	end
	if not sparks and not lowFx() then
		local e = Instance.new("ParticleEmitter")
		e.Name = "HazardSparks"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromHex("#FFE08A"), Color3.fromHex("#FF8A1E"))
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Lifetime = NumberRange.new(0.4, 0.8)
		e.Rate = 14
		e.Speed = NumberRange.new(3, 6)
		e.SpreadAngle = Vector2.new(35, 35)
		e.Acceleration = Vector3.new(0, -6, 0)
		e.EmissionDirection = Enum.NormalId.Top
		e.Parent = root
		sparks = e
	end
end

-- One check (exposed for QA): true when the local player's feet are in the pool.
function HazardController.check(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		stopCue()
		return false
	end
	local hip = if humanoid.RigType == Enum.HumanoidRigType.R6 then HazardLogic.R6_HIP else humanoid.HipHeight
	local inside = inHazard(HazardLogic.feet(root.Position, root.Size.Y, hip))
	if inside then
		startCue(root)
	else
		stopCue()
	end
	return inside
end

function HazardController.init() end

function HazardController.start(_snapshot: { [string]: any })
	player.CharacterRemoving:Connect(stopCue)
	task.spawn(function()
		while true do
			task.wait(HazardController.POLL)
			-- no box here (or streamed out): nothing to check
			if #CollectionService:GetTagged(HazardLogic.TAG) > 0 then
				HazardController.check()
			elseif sizzle or sparks then
				stopCue()
			end
		end
	end)
end

return HazardController
