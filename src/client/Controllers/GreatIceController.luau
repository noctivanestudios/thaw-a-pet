--!strict
-- The Great Ice on the client (GAME_SPEC R47, §8, §13; spec rev 147, SCAR-06). It reads the view Systems/
-- GreatIce sends (WorldFx GreatIceConfig.FX: live, soon, phase, progress) and its two Notify kinds; the
-- server decides everything. No timer, no schedule, no chip: the clock never reaches the client (R47).
-- Spec rev 158: the view reaches only players who can reach the Heartwood (was the Workspace attributes
-- GreatIce*, which every client got); a player without it gets nothing, so its tree never reacts for them.
--
-- * Toasts: "The Great Ice is rising" once per announcement (Notify `greatIceSoon`, sent only to players
--   whose Heartwood is open); a reward toast (Notify `greatIce`: a full reward, Coins only, or a full
--   collection).
-- * Tree reactions (contract with SCAR-05, world/Heartwood): parts tagged `GreatTreeGlow` with attribute
--   `Stage` 1 (root veins), 2 (crown buds), 3 (crown blaze). During the announcement (`soon`) the root
--   veins pulse and the crown buds brighten a little; while the block stands, each burst lights one more
--   stage (`phase` p lights stages below p); at the crack (`progress` 1 with the block gone) every stage
--   blazes and the ParticleEmitters under the stage-3 parts emit once (the petals). Back to the world's
--   own colours when the server clears `progress` (Config/GreatIce.RESTORE s) or a sunk block clears it at
--   once. With no tagged parts nothing happens.
-- * The court block (Kind "great"): one warm PointLight and one slow gold-mote emitter on its hitbox
--   while it stands; its shell chunks fly at each burst (Effects/IceBreak, as Core Ice). The name chip is
--   IceController's ("Great Ice").
-- Low effects: no pulse, no light and no motes; the stage colours, the bursts and fewer petals stay.
-- Budget (§13): 1 light, 1 emitter, the tree's own emitters only at the crack.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local Format = require(Shared.Format)
local UiText = require(Shared.Config.UiText)
local GreatIceConfig = require(Shared.Config.GreatIce)
local HudController = require(script.Parent.HudController)
local SettingsController = require(script.Parent.SettingsController)
local IceBreak = require(script.Parent.Parent.Effects.IceBreak)

local GreatIceController = {}
GreatIceController.order = 72

GreatIceController.TICK = 0.5 -- seconds between the court checks (the block's light and motes)
GreatIceController.PULSE = 1.6 -- seconds per root-vein pulse during the announcement
GreatIceController.SOON_BUDS = 0.45 -- how far the crown buds brighten during the announcement
GreatIceController.PETALS = 24 -- particles each petal emitter throws at the crack (Low effects: a third)
-- Keep the amber court pool soft enough to see the blossom through the lit frost plates.
GreatIceController.LIGHT = { brightness = 0.45, range = 28 }

local LIT = Color3.fromRGB(255, 226, 150) -- warm gold-white (the Radiant highlight's family)
local MOTE = Color3.fromRGB(255, 236, 184)
local LIGHT_NAME = "GreatIceLight"
local MOTE_NAME = "GreatIceMotes"

type Orig = { color: Color3, material: Enum.Material, sap: Beam?, sapColor: ColorSequence? }
local originals: { [BasePart]: Orig } = {} -- every tree part changed now -> the world's own look
local stage = 0 -- the stages lit now (0..3)
local pulsing = false
local pulseConn: RBXScriptConnection? = nil
local lastPhase = 0
local wasLive = false
local restoreToken = 0
local court: BasePart? = nil -- the block the light and motes sit on
-- spec rev 158: the server's last view (empty until one arrives: nothing happens)
local view: { [string]: any } = {}
local started = false

-- A received view, checked field by field (anything else reads as absent).
local function readView(payload: any): { [string]: any }
	local out: { [string]: any } = {}
	if type(payload) ~= "table" then
		return out
	end
	local function num(v: any): number?
		return if type(v) == "number" and v == v and v > -math.huge and v < math.huge then v else nil
	end
	out.live = if payload.live == true then true else nil
	out.soon = num(payload.soon)
	out.phase = num(payload.phase)
	local p = num(payload.progress)
	out.progress = if p then math.clamp(p, 0, 1) else nil
	return out
end

local function lowFx(): boolean
	return SettingsController.shown("lowFx") == true
end

local function stageOf(part: Instance): number
	local s = part:GetAttribute("Stage")
	return if type(s) == "number" then s else 0
end

-- The tagged tree parts (SCAR-05), none before the tree exists.
local function treeParts(): { BasePart }
	local out: { BasePart } = {}
	for _, inst in CollectionService:GetTagged(GreatIceConfig.TAG) do
		if inst:IsA("BasePart") and stageOf(inst) >= 1 then
			table.insert(out, inst)
		end
	end
	return out
end

-- The inlays pulse together. Share one colour sequence across the entire root
-- system and keep the beam lookup out of the heartbeat loop.
local lastTint = LIT
local sapTint = ColorSequence.new(LIT)

-- One part at `k` (0 = its own look, 1 = fully lit; Neon from 1).
local function paint(part: BasePart, k: number)
	local o = originals[part]
	if k <= 0 then
		if o then
			part.Color = o.color
			part.Material = o.material
			if o.sap and o.sapColor then
				o.sap.Color = o.sapColor
			end
			originals[part] = nil
		end
		return
	end
	if not o then
		local child = part:FindFirstChild("Sap")
		local sap = if child and child:IsA("Beam") then child else nil
		o = { color = part.Color, material = part.Material, sap = sap, sapColor = if sap then sap.Color else nil }
		originals[part] = o
	end
	local own = o :: Orig
	local tint = own.color:Lerp(LIT, math.clamp(k, 0, 1))
	part.Color = tint
	if own.sap then
		if tint ~= lastTint then
			lastTint = tint
			sapTint = ColorSequence.new(tint)
		end
		own.sap.Color = sapTint
	end
	part.Material = if k >= 1 then Enum.Material.Neon else own.material
end

-- Lights the stages below and at `to` (0: the world's own look), the announcement's look aside.
local function setStage(to: number)
	stage = math.clamp(to, 0, GreatIceConfig.STAGES)
	for _, part in treeParts() do
		paint(part, if stageOf(part) <= stage then 1 else 0)
	end
end

local function stopPulse()
	pulsing = false
	local c = pulseConn
	pulseConn = nil
	if c then
		c:Disconnect()
	end
end

-- The announcement: the root veins pulse (Low effects: steady) and the crown buds brighten a little.
local function startPulse()
	if pulsing then
		return
	end
	pulsing = true
	local parts = treeParts() -- once per announcement (the tree is static)
	local function frame()
		local k = if lowFx()
			then 0.6
			else 0.35 + 0.65 * (0.5 + 0.5 * math.sin(os.clock() * 2 * math.pi / GreatIceController.PULSE))
		for _, part in parts do
			local s = stageOf(part)
			paint(part, if s == 1 then k elseif s == 2 then GreatIceController.SOON_BUDS else 0)
		end
	end
	frame()
	pulseConn = RunService.Heartbeat:Connect(function()
		local ok = pcall(frame)
		if not ok then
			stopPulse()
		end
	end)
end

-- The petals at the crack: every ParticleEmitter under a stage-3 part emits once.
local function petals()
	local count = if lowFx() then math.max(1, math.floor(GreatIceController.PETALS / 3)) else GreatIceController.PETALS
	for _, part in treeParts() do
		if stageOf(part) >= GreatIceConfig.STAGES then
			for _, d in part:GetDescendants() do
				if d:IsA("ParticleEmitter") then
					pcall(function()
						d:Emit(count)
					end)
				end
			end
		end
	end
end

-- The live Great Ice block's hitbox (the IceBlock of Kind "great" not yet cracked), or nil.
local function greatPart(): BasePart?
	for _, inst in CollectionService:GetTagged("IceBlock") do
		if
			inst:IsA("BasePart")
			and inst:GetAttribute("Kind") == GreatIceConfig.KIND
			and inst:GetAttribute("Cracked") ~= true
		then
			return inst
		end
	end
	return nil
end

local function clearCourt()
	local part = court
	court = nil
	if part then
		for _, name in { LIGHT_NAME, MOTE_NAME } do
			local x = part:FindFirstChild(name)
			if x then
				x:Destroy()
			end
		end
	end
end

-- The court block's light and motes (none with Low effects or no block).
local function courtView()
	local part = if view.live == true then greatPart() else nil
	if part ~= court or lowFx() then
		clearCourt()
	end
	if not part or lowFx() or court == part then
		return
	end
	court = part
	local light = Instance.new("PointLight")
	light.Name = LIGHT_NAME
	light.Color = LIT
	light.Brightness = GreatIceController.LIGHT.brightness
	light.Range = GreatIceController.LIGHT.range
	light.Shadows = false
	light.Parent = part
	local motes = Instance.new("ParticleEmitter")
	motes.Name = MOTE_NAME
	motes.Color = ColorSequence.new(MOTE)
	motes.LightEmission = 0.8
	motes.Rate = 6
	motes.Lifetime = NumberRange.new(2.5, 4)
	motes.Speed = NumberRange.new(1, 2.5)
	motes.SpreadAngle = Vector2.new(25, 25)
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Parent = part
end

-- One pass over the view (on every change).
function GreatIceController.update()
	local isLive = view.live == true
	local soon = view.soon
	local progress = view.progress
	-- the announcement
	if not isLive and type(soon) == "number" and soon > Workspace:GetServerTimeNow() then
		startPulse()
	elseif pulsing then
		stopPulse()
		setStage(if isLive then stage else 0)
	end
	if isLive then
		local phase = view.phase
		local p = if type(phase) == "number" then phase else 1
		if not wasLive then
			-- a player who joins mid-event sees the stage it is at, without the bursts already past
			wasLive = true
			lastPhase = p
			setStage(p - 1)
		end
		if p > lastPhase then
			local part = greatPart()
			for _ = lastPhase + 1, p do
				if part then
					pcall(IceBreak.play, part.CFrame, part.Size, Theme.world.iceDefault, LIT)
				end
			end
			lastPhase = p
			setStage(p - 1)
		end
	elseif wasLive then
		wasLive = false
		lastPhase = 0
		clearCourt()
		local cracked = type(progress) == "number" and progress >= 1
		if cracked then
			setStage(GreatIceConfig.STAGES)
			petals()
			-- the server clears `progress` after RESTORE s; this is the fallback
			restoreToken += 1
			local token = restoreToken
			task.delay(GreatIceConfig.RESTORE + 1, function()
				if token == restoreToken and not wasLive and not pulsing then
					setStage(0)
				end
			end)
		else
			setStage(0)
		end
	elseif stage > 0 and progress == nil and not pulsing then
		setStage(0)
	end
	courtView()
end

-- What is shown now (Studio checks; spec rev 158: `told`, a view has arrived).
function GreatIceController.state(): {
	stage: number,
	lit: number,
	tagged: number,
	pulsing: boolean,
	court: boolean,
	told: boolean,
}
	local lit = 0
	for _ in originals do
		lit += 1
	end
	return {
		stage = stage,
		lit = lit,
		tagged = #treeParts(),
		pulsing = pulsing,
		court = court ~= nil,
		told = next(view) ~= nil,
	}
end

function GreatIceController.init()
	-- spec rev 158: the view from the server (only players who can reach the Heartwood get one); connected
	-- in init with the other WorldFx listeners, drawn once the controller has started
	Net.event("WorldFx").OnClientEvent:Connect(function(kind: any, payload: any)
		if kind ~= GreatIceConfig.FX then
			return
		end
		view = readView(payload)
		if not started then
			return
		end
		local ok, err = pcall(function()
			GreatIceController.update()
		end)
		if not ok then
			warn(`[greatIce] {err}`)
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(function(kind: any, payload: any)
		if kind == GreatIceConfig.NOTIFY_SOON then
			HudController.toast(UiText.greatIce.soon, "info")
		elseif kind == GreatIceConfig.NOTIFY and type(payload) == "table" then
			local coins = if type(payload.coins) == "number" then payload.coins else 0
			if payload.kind == "full" then
				if coins > 0 then
					HudController.toast(string.format(UiText.greatIce.rewarded, Format.coins(coins)), "good")
				end
				if payload.full == true then
					HudController.toast(UiText.greatIce.full, "info")
				end
			elseif coins > 0 then
				HudController.toast(string.format(UiText.greatIce.coins, Format.coins(coins)), "good")
			end
		end
	end)
end

function GreatIceController.start(_snapshot: { [string]: any })
	started = true
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				GreatIceController.update()
			end)
			if not ok then
				warn(`[greatIce] {err}`)
			end
			task.wait(GreatIceController.TICK)
		end
	end)
end

return GreatIceController
