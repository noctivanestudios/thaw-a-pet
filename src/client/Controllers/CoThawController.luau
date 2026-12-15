--!strict
-- Co-thaw and Core Ice on the client (GAME_SPEC R31, R12, §8; spec rev 93, 147; ZON-07, COR-01, COR-02).
--
-- * The Core Ice chip in the top-bar strip (HudController.setChip "coreIce"): "Core Ice" with the
--   time until the next one, "Soon" during the 20 s announcement, or "Now" with a fill bar of the
--   block's shared melt while one stands in the crater (Workspace attributes CoreIceNext, CoreIceSoon,
--   CoreIceLive, CoreIceProgress; Systems/CoreIce). One "Core Ice rising" toast per announcement.
-- * The crater's announcement glow, the court ring and the phase bursts: Effects/CoreIceFx.
-- * The Grotto glow (R31): Grotto blocks glow in their rarity colour, faint up to Rare and bright from
--   Epic; with Low effects only Epic and above, at most the 12 nearest (CoThawLogic.glow). One
--   PointLight per lit block in its ice model (IceController.visualFor), gone with the model. Rarity is
--   still shown by word and icon on the chip, never by colour alone.
-- * The toasts for a helper's reward and a Core Ice reward (Notify "coThaw" / "coreIce"; rev 156: and
--   "coreIceRest", a tracer on the per-account cooldown); after a Core
--   Ice reward, the Core Ice titles' counter ("Core Warden 26/100", rev 147).
-- Helper names on the reservation ring are IceController's (the block's HelperNames attribute).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rarities = require(Shared.Config.Rarities)
local UiText = require(Shared.Config.UiText)
local Format = require(Shared.Format)
local CoThawLogic = require(Shared.Logic.CoThawLogic)
local CoreIceLogic = require(Shared.Logic.CoreIceLogic)
local HudController = require(script.Parent.HudController)
local IceController = require(script.Parent.IceController)
local BeamController = require(script.Parent.BeamController)
local SettingsController = require(script.Parent.SettingsController)
local CoreIceFx = require(script.Parent.Parent.Effects.CoreIceFx)

local CoThawController = {}
CoThawController.order = 70

CoThawController.TICK = 0.5 -- seconds between glow picks and chip updates
CoThawController.RANGE = 160 -- studs: Grotto blocks farther from the camera than this never glow
-- PointLight looks (placeholders; polish later): faint up to Rare, bright from Epic
CoThawController.LOOK = {
	faint = { brightness = 0.6, range = 8 },
	bright = { brightness = 1.6, range = 14 },
} :: { [string]: { brightness: number, range: number } }
local LIGHT = "RarityGlow"

-- the blocks lit last tick, so a block that stops glowing loses its light
local lit: { [BasePart]: PointLight } = {}
-- the announcement (CoreIceSoon's value) the "Core Ice rising" toast was shown for
local toastedSoon: number? = nil

local completion = { seen = false, untilAt = 0 }

local function chip()
	local live = Workspace:GetAttribute("CoreIceLive") == true
	local nextAt = Workspace:GetAttribute("CoreIceNext")
	-- Announce independently of the slot. It can be showing the Great Ice countdown
	-- or still waiting for CoreIceNext to replicate for the whole announcement.
	local at = Workspace:GetAttribute("CoreIceSoon")
	local soon = not live and type(at) == "number" and at > Workspace:GetServerTimeNow()
	if soon and at ~= toastedSoon then
		toastedSoon = at
		HudController.toast(UiText.coreIceSoon, "info")
	end
	local progress = Workspace:GetAttribute("CoreIceProgress")
	local completed = CoreIceLogic.completedChip(completion, os.clock(), live, soon, progress)
	-- While tracing, dedicate the existing event slot to this ice. The countdown occupies
	-- the primary line so a compact status strip can hide the name without hiding the clock.
	local part = BeamController.focusPart()
	local kind = if part then part:GetAttribute("Kind") else nil
	if part and (kind == "great" or (kind == "core" and not completed)) then
		local endsAt = part:GetAttribute("ThawEndsAt")
		local name = if kind == "great" then UiText.greatIce.name else UiText.coreIce.name
		if type(endsAt) == "number" then
			HudController.setChip("coreIce", CoreIceLogic.countdown(endsAt - Workspace:GetServerTimeNow()), name)
		else
			HudController.setChip("coreIce", name, UiText.coreIce.live)
		end
		local fraction = part:GetAttribute("Progress")
		HudController.setChipFill("coreIce", if type(fraction) == "number" then math.clamp(fraction, 0, 1) else 0)
		return
	end
	if completed then
		HudController.setChip("coreIce", UiText.coreIce.name, UiText.coreIce.complete)
		HudController.setChipFill("coreIce", 1)
		return
	end
	if not live and not soon and type(nextAt) ~= "number" then
		HudController.setChip("coreIce", nil)
		return
	end
	local sub = if live
		then UiText.coreIce.live
		elseif soon then UiText.coreIce.soon
		else CoreIceLogic.countdown((nextAt :: number) - Workspace:GetServerTimeNow())
	HudController.setChip("coreIce", UiText.coreIce.name, sub)
	HudController.setChipFill(
		"coreIce",
		if live then (if type(progress) == "number" then math.clamp(progress, 0, 1) else 0) else nil
	)
end

local function unlight(part: BasePart)
	local light = lit[part]
	if light then
		light:Destroy()
		lit[part] = nil
	end
end

local function glow()
	local camera = Workspace.CurrentCamera
	local from = if camera then camera.CFrame.Position else Vector3.zero
	local parts: { BasePart } = {}
	local items: { CoThawLogic.GlowItem } = {}
	for _, inst in CollectionService:GetTagged("IceBlock") do
		if not inst:IsA("BasePart") then
			continue
		end
		local part = inst :: BasePart
		if part:GetAttribute("ThawEndsAt") ~= nil then
			IceController.refreshEventLabel(part)
		end
		local biome = part:GetAttribute("Biome")
		if type(biome) ~= "string" or not CoThawLogic.zoneGlows(biome) or part:GetAttribute("Cracked") == true then
			continue
		end
		local dist = (part.Position - from).Magnitude
		local rarity = Rarities.byId[part:GetAttribute("Rarity") :: any]
		if dist <= CoThawController.RANGE and rarity then
			table.insert(parts, part)
			table.insert(items, { dist = dist, tier = rarity.tier })
		end
	end
	local pick = CoThawLogic.glow(items, SettingsController.shown("lowFx") == true)
	local keep: { [BasePart]: boolean } = {}
	for i, part in parts do
		local how = pick[i]
		local model = how and IceController.visualFor(part)
		local ice = model and model:FindFirstChild("Ice")
		if how and ice and ice:IsA("BasePart") then
			keep[part] = true
			local light = lit[part]
			if not light or light.Parent ~= ice then
				if light then
					light:Destroy()
				end
				local made = Instance.new("PointLight")
				made.Name = LIGHT
				made.Shadows = false
				made.Parent = ice
				light = made
				lit[part] = made
			end
			local look = CoThawController.LOOK[how]
			local rarity = Rarities.byId[part:GetAttribute("Rarity") :: any]
			local l = light :: PointLight
			l.Color = if rarity then rarity.color else Color3.new(1, 1, 1)
			l.Brightness = look.brightness
			l.Range = look.range
		end
	end
	for part in lit do
		if not keep[part] then
			unlight(part)
		end
	end
end

-- How many Grotto blocks glow now (Studio checks: Low effects caps it at CoThawLogic.LOW_MAX).
function CoThawController.lit(): number
	local n = 0
	for _ in lit do
		n += 1
	end
	return n
end

function CoThawController.init()
	Net.event("Notify").OnClientEvent:Connect(function(kind: any, payload: any)
		if type(payload) ~= "table" then
			return
		end
		if kind == "coThaw" then
			local coins = if type(payload.coins) == "number" then payload.coins else 0
			if coins > 0 then
				HudController.toast(`+{Format.coins(coins)}`, "good")
			end
		elseif kind == "coreIce" then
			local coins = if type(payload.coins) == "number" then payload.coins else 0
			if coins > 0 then
				HudController.toast(string.format(UiText.coreIce.rewarded, Format.coins(coins)), "good")
			end
			if payload.full == true then
				HudController.toast(UiText.coreIce.full, "info")
			end
			-- rev 147: the Core Ice titles' counter (none once every Core Ice title is earned)
			local title, cores, goal = payload.title, payload.cores, payload.goal
			if type(title) == "string" and type(cores) == "number" and type(goal) == "number" then
				local name = UiText.titleName[title] or title
				HudController.toast(string.format(UiText.coreIce.count, name, math.min(cores, goal), goal), "info")
			end
		elseif kind == "coreIceRest" then
			-- spec rev 156: on the per-account cooldown this event pays nothing (one toast, sent once)
			HudController.toast(UiText.coreIce.rested, "info")
		end
	end)
end

function CoThawController.start(_snapshot: { [string]: any })
	for _, name in { "CoreIceLive", "CoreIceNext", "CoreIceSoon", "CoreIceProgress" } do
		Workspace:GetAttributeChangedSignal(name):Connect(chip)
	end
	CoreIceFx.start(function(): boolean
		return SettingsController.shown("lowFx") == true
	end)
	task.spawn(function()
		while true do
			chip()
			local ok, err = pcall(function()
				glow()
			end)
			if not ok then
				warn(`[coThaw] glow: {err}`)
			end
			task.wait(CoThawController.TICK)
		end
	end)
end

return CoThawController
