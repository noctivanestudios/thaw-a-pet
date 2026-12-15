--!strict
-- The giant tree's golden aura (owner 2026-12-09; world/Heartwood builds it): its ParticleEmitters carry
-- HeartwoodLayout.AURA_TAG and the numbers BaseRate and LowRate. Under the Low effects setting or the
-- player's Reduced Motion they run at LowRate (fewer, calmer particles), else at BaseRate. Checked once a
-- second, as HallowFloatController does.
-- Studio QA 2026-12-09 (R2, P01/E06 FAIL: from the Polar Expanse the tree is a faint blue ghost in the cold
-- air): one local Highlight over the tree (HeartwoodLayout.TREE_TAG), gold fill and outline, DepthMode
-- Occluded, its strength LightingData.farGlow(the air now, the camera's distance to the trunk), checked ten
-- times a second; disabled at strength 0 (no cost, Highlight docs). Not tied to Low effects: it is how the
-- zone's goal reads from afar, and it is off everywhere near the tree.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HeartwoodLayout = require(Shared:WaitForChild("HeartwoodLayout"))
local LightingData = require(Shared:WaitForChild("Config"):WaitForChild("LightingData"))
local SettingsController = require(script.Parent.SettingsController)
local ZoneLookController = require(script.Parent.ZoneLookController)

local TreeAuraController = {}

TreeAuraController.POLL = 1 -- seconds between Low effects checks
TreeAuraController.FAR_POLL = 0.1 -- seconds between far glow updates

local low = false
local glow: Highlight? = nil
local strength = 0

local function lowFx(): boolean
	local ok, v = pcall(SettingsController.shown, "lowFx")
	return (ok and v == true) or GuiService.ReducedMotionEnabled
end

local function apply(inst: Instance)
	if inst:IsA("ParticleEmitter") then
		local base, reduced = inst:GetAttribute("BaseRate"), inst:GetAttribute("LowRate")
		if type(base) == "number" and type(reduced) == "number" then
			inst.Rate = math.max(0, if low then reduced else base)
		end
	end
end

local function applyAll()
	for _, inst in CollectionService:GetTagged(HeartwoodLayout.AURA_TAG) do
		apply(inst)
	end
end

-- The far glow's Highlight (made once; again if the camera that held it was replaced).
local function ensureGlow(): Highlight
	local h = glow
	if h and h.Parent then
		return h
	end
	local g = LightingData.FAR_GLOW
	local made = Instance.new("Highlight")
	made.Name = "HeartwoodFarGlow"
	made.FillColor = g.fill
	made.OutlineColor = g.outline
	made.FillTransparency = 1
	made.OutlineTransparency = 1
	made.DepthMode = Enum.HighlightDepthMode.Occluded
	made.Enabled = false
	made.Parent = Workspace.CurrentCamera
	glow = made
	return made
end

local function farTick()
	local camera = Workspace.CurrentCamera
	local tree = CollectionService:GetTagged(HeartwoodLayout.TREE_TAG)[1]
	local s = 0
	-- owner 2026-12-09: the flat gold silhouette over Polar's view is rejected; the far glow stays off
	if camera and tree and LightingData.FAR_GLOW_ON then
		local p = camera.CFrame.Position
		local dist = Vector2.new(p.X - HeartwoodLayout.TREE.X, p.Z - HeartwoodLayout.TREE.Z).Magnitude
		s = LightingData.farGlow(ZoneLookController.air(), dist)
	end
	if s <= 0.01 then
		strength = 0
		local h = glow
		if h and h.Enabled then
			h.Enabled = false
		end
		return
	end
	local h = ensureGlow()
	if h.Adornee ~= tree then
		h.Adornee = tree
	end
	-- (property writes are cheap, Highlight docs; skip the tiny ones anyway)
	if math.abs(s - strength) > 0.005 or not h.Enabled then
		local g = LightingData.FAR_GLOW
		h.FillTransparency = 1 - s * (1 - g.fillTransparency)
		h.OutlineTransparency = 1 - s * (1 - g.outlineTransparency)
		strength = s
	end
	if not h.Enabled then
		h.Enabled = true
	end
end

function TreeAuraController.init() end

function TreeAuraController.start(_snapshot: { [string]: any })
	low = lowFx()
	CollectionService:GetInstanceAddedSignal(HeartwoodLayout.AURA_TAG):Connect(apply)
	applyAll()
	task.spawn(function()
		while true do
			task.wait(TreeAuraController.POLL)
			local now = lowFx()
			if now ~= low then
				low = now
				applyAll()
			end
		end
	end)
	task.spawn(function()
		while true do
			farTick()
			task.wait(TreeAuraController.FAR_POLL)
		end
	end)
end

-- For tests and QA: whether the aura runs at its low rate.
function TreeAuraController.isLow(): boolean
	return low
end

-- For QA: the far glow's strength now (0: off) and its Highlight (nil until first shown).
function TreeAuraController.farGlow(): (number, Highlight?)
	return strength, glow
end

return TreeAuraController
