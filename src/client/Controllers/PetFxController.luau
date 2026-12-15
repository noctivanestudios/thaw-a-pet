--!strict
-- Variant sparkles in the world (CNT-02; GAME_SPEC §3 Variants, §13 budget).
-- Shared/PetDisplay tags every world sparkle emitter (PetSparkle: the pet in an ice block, the runner,
-- the follower, the exhibit). Every Variants.FX.tick seconds this picks the nearest to the camera
-- (Logic/PetLook.fxPick): at most FX.sparkleMax sparkles within FX.sparkleRange; the rest are switched
-- off. Low effects: no sparkles, the UI twinkles hold still. No star badge is drawn in the world
-- (spec rev 87), so none is budgeted here.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local PetLook = require(ReplicatedStorage.Shared.Logic.PetLook)
local PetDisplay = require(ReplicatedStorage.Shared.PetDisplay)
local SettingsController = require(script.Parent.SettingsController)

local PetFxController = {}
PetFxController.order = 61

local entries: { [Instance]: string } = {} -- sparkle emitter or Aurora torso -> its key
local serial = 0
local low = false
local lit = 0

local function ribbons(body: BasePart, on: boolean)
	for _, name in { "AuroraFairyWing", "AuroraFairyWing2" } do
		local trail = body:FindFirstChild(name)
		if trail and trail:IsA("Trail") and trail.Enabled ~= on then
			trail.Enabled = on
			if not on then
				trail:Clear()
			end
		end
	end
end

local function add(inst: Instance)
	if entries[inst] then
		return
	end
	serial += 1
	entries[inst] = string.format("%09d", serial)
	-- off until the next pick decides (a zone streaming in never lights every emitter at once)
	if inst:IsA("ParticleEmitter") then
		inst.Enabled = false
	elseif inst:IsA("BasePart") then
		ribbons(inst, false)
	end
end

local function worldPosition(inst: Instance): Vector3?
	local host = inst.Parent
	if host and host:IsA("BasePart") then
		return host.CFrame.Position
	elseif host and host:IsA("Attachment") then
		return host.WorldPosition
	end
	return nil
end

-- Picks the sparkles for a camera at `from`; returns how many are on.
function PetFxController.update(from: Vector3, lowFx: boolean): number
	local list: { PetLook.FxCandidate } = {}
	local auroras: { PetLook.FxCandidate } = {}
	local camera = Workspace.CurrentCamera
	local byKey: { [string]: Instance } = {}
	for inst, key in entries do
		if not inst:IsDescendantOf(Workspace) then
			if inst:IsA("BasePart") then
				ribbons(inst, false)
			end
			if inst.Parent == nil then
				entries[inst] = nil
			end
			continue
		end
		if inst:IsA("BasePart") then
			if camera and inst.Transparency < 1 and inst.LocalTransparencyModifier == 0 then
				local pos = inst.Position
				local _, visible = camera:WorldToViewportPoint(pos)
				if visible then
					table.insert(auroras, { key = key, pos = pos })
				end
			end
			byKey[key] = inst
			continue
		end
		local pos = worldPosition(inst)
		if pos then
			table.insert(list, { key = key, pos = pos })
			byKey[key] = inst
		end
	end
	local sparkles = PetLook.fxPick(list, from, lowFx)
	local picks = PetLook.auroraPick(auroras, from, lowFx or GuiService.ReducedMotionEnabled)
	local n = 0
	for key, inst in byKey do
		if inst:IsA("ParticleEmitter") then
			local on = sparkles[key] == true
			if inst.Enabled ~= on then
				inst.Enabled = on
			end
			n += if on then 1 else 0
		elseif inst:IsA("BasePart") then
			ribbons(inst, picks[key] == true)
		end
	end
	lit = n
	return n
end

-- Sparkles drawn after the last pick (QA and the frame-budget check).
function PetFxController.count(): { sparkles: number }
	return { sparkles = lit }
end

function PetFxController.start(_snapshot: { [string]: any })
	for _, tag in { PetDisplay.TAG_SPARKLE, PetDisplay.TAG_AURORA } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst: Instance)
			if inst:IsA("BasePart") then
				ribbons(inst, false)
			end
			entries[inst] = nil
		end)
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
	end
	low = SettingsController.shown("lowFx") == true
	PetDisplay.setLow(low)
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		wait += dt
		if wait < Variants.FX.tick then
			return
		end
		wait = 0
		local now = SettingsController.shown("lowFx") == true
		if now ~= low then
			low = now
			PetDisplay.setLow(low)
		end
		local cam = Workspace.CurrentCamera
		if cam then
			PetFxController.update(cam.CFrame.Position, low)
		end
	end)
end

return PetFxController
