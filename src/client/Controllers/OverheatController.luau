--!strict
-- Overheat in the world (GAME_SPEC §8 Overheat and power, R42; spec rev 106; OVH-01). Placeholders:
-- shapes and colours are final in intent, art polish comes later. No text anywhere.
--
-- * Cooldown ring (this player only): a thin grey ring round the chip of each block this player waits
--   on (BeamController.cooldowns, from Notify "overheat"), draining over the 4 s; pressing the block
--   meanwhile pulses it (BeamController.onCooldownPress). Gone when the cooldown ends.
-- * Steam burst (everyone within RANGE): a player's attribute `Overheated` (server time) throws steam
--   from their heater (else their root) for 0.6 s.
-- * Frost re-forming (everyone within RANGE): a block's attribute `Restored` (server time) throws pale
--   frost over the block for 0.45 s with the refreeze crackle; the block's progress and name ring are
--   already gone (IceController follows `Progress` and `ReservedBy`).
-- With Low effects the bursts are smaller; attributes older than STALE seconds (a join) are ignored.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BeamController = require(script.Parent.BeamController)
local IceController = require(script.Parent.IceController)
local SettingsController = require(script.Parent.SettingsController)
local Sfx = require(script.Parent.Parent.Effects.Sfx)

local OverheatController = {}
OverheatController.order = 72

OverheatController.RANGE = 160 -- studs: others see the steam and frost within this
OverheatController.STALE = 1.5 -- s: an attribute older than this (seen on join) shows nothing
OverheatController.COOLDOWN = 4 -- s: the ring's full length (Config EconomyData overheat.cooldown)
OverheatController.RING_PAD = 6 -- px round the chip
OverheatController.STEAM = { count = 24, low = 8, life = 0.6 }
OverheatController.FROST = { count = 30, low = 10, life = 0.45 }

local player = Players.LocalPlayer

local RING = Color3.fromHex("#B9C2CC")
local STEAM = Color3.fromHex("#F2F4F6")
local FROST = Color3.fromHex("#DDF2FF")

type Ring = { gui: BillboardGui, stroke: UIStroke, gradient: UIGradient, part: BasePart }
local rings: { [string]: Ring } = {}

local function blockById(id: string): BasePart?
	for _, inst in CollectionService:GetTagged("IceBlock") do
		if inst:IsA("BasePart") and inst:GetAttribute("BlockId") == id then
			return inst
		end
	end
	return nil
end

local function near(at: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude <= OverheatController.RANGE
end

local function fresh(t: any): boolean
	return type(t) == "number" and Workspace:GetServerTimeNow() - t <= OverheatController.STALE
end

local function low(): boolean
	return SettingsController.shown("lowFx") == true
end

-- One burst of `n` particles from an attachment at `at` (removed after the particles live out).
local function burst(at: Vector3, color: Color3, n: number, life: number, speed: number, size: number)
	local holder = Instance.new("Part")
	holder.Name = "OverheatFx"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(at)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.2
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(1, size * 1.6),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = 0
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Parent = holder
	holder.Parent = Workspace
	e:Emit(n)
	task.delay(life + 0.2, function()
		holder:Destroy()
	end)
end

-- The steam burst on a player's heater (else their root), when their `Overheated` changes.
local function steamOn(p: Player)
	if not fresh(p:GetAttribute("Overheated")) then
		return
	end
	local c = p.Character
	local tip: Attachment? = nil
	if c then
		for _, d in c:GetDescendants() do
			if d:IsA("Attachment") and d.Name == "Tip" then
				tip = d
				break
			end
		end
	end
	local root = c and c:FindFirstChild("HumanoidRootPart")
	local at = if tip then tip.WorldPosition elseif root and root:IsA("BasePart") then root.Position else nil
	if not at or not near(at) then
		return
	end
	local s = OverheatController.STEAM
	burst(at, STEAM, if low() then s.low else s.count, s.life, 5, 0.6)
end

-- The frost re-forming on a block, when its `Restored` changes.
local function frostOn(part: BasePart)
	if not fresh(part:GetAttribute("Restored")) or not near(part.Position) then
		return
	end
	local f = OverheatController.FROST
	burst(part.Position, FROST, if low() then f.low else f.count, f.life, 2, math.max(0.4, part.Size.Y * 0.15))
	Sfx.play("refreeze", part, 0.05, 0.6)
end

local function watchPlayer(p: Player)
	p:GetAttributeChangedSignal("Overheated"):Connect(function()
		steamOn(p)
	end)
end

local function watchBlock(inst: Instance)
	if inst:IsA("BasePart") then
		local part = inst
		part:GetAttributeChangedSignal("Restored"):Connect(function()
			frostOn(part)
		end)
	end
end

-- The ring round a cooling block's chip (BillboardGui on the block, the chip's offset and size + pad).
local function newRing(part: BasePart): Ring
	local pad = OverheatController.RING_PAD
	local w, h = IceController.CHIP_W + 2 * pad, IceController.CHIP_H + 2 * pad
	local gui = Instance.new("BillboardGui")
	gui.Name = "CooldownRing"
	gui.Adornee = part
	gui.Size = UDim2.fromOffset(w, h)
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + IceController.CHIP_LIFT, 0)
	gui.SizeOffset = Vector2.new(0, (IceController.CHIP_H / 2) / h) -- centred on the chip
	gui.MaxDistance = IceController.CHIP_DISTANCE
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -4, 1, -4)
	frame.Position = UDim2.fromOffset(2, 2)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = RING
	stroke.Thickness = 2
	stroke.Parent = frame
	-- the drain: the stroke is solid up to the share left, clear after it
	local gradient = Instance.new("UIGradient")
	gradient.Parent = stroke
	gui.Parent = player:WaitForChild("PlayerGui")
	return { gui = gui, stroke = stroke, gradient = gradient, part = part }
end

local function drain(r: Ring, share: number)
	local s = math.clamp(share, 0.001, 0.998)
	r.gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(s, 0),
		NumberSequenceKeypoint.new(s + 0.001, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Each frame while rings show: one per block this player waits on, draining; gone when it ends.
local function tick()
	local now = Workspace:GetServerTimeNow()
	for id, untilAt in BeamController.cooldowns() do
		local left = untilAt - now
		local r = rings[id]
		if left > 0 and not r then
			local part = blockById(id)
			if part then
				r = newRing(part)
				rings[id] = r
			end
		end
		if r then
			if left <= 0 or not r.part.Parent then
				r.gui:Destroy()
				rings[id] = nil
			else
				drain(r, left / OverheatController.COOLDOWN)
			end
		end
	end
	for id, r in rings do
		if not BeamController.cooldowns()[id] then
			r.gui:Destroy()
			rings[id] = nil
		end
	end
end

-- A press on a cooling block pulses its ring (no toast, §8; Reduced Motion: a brighter stroke only).
local function pulse(part: BasePart, _left: number)
	local id = part:GetAttribute("BlockId")
	local r = if type(id) == "string" then rings[id] else nil
	if not r then
		return
	end
	if GuiService.ReducedMotionEnabled then
		r.stroke.Color = Color3.new(1, 1, 1)
		task.delay(0.3, function()
			r.stroke.Color = RING
		end)
		return
	end
	r.stroke.Thickness = 4
	TweenService:Create(r.stroke, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Thickness = 2,
	}):Play()
end

-- QA: the rings drawn now (block ids).
function OverheatController.rings(): { string }
	local out = {}
	for id in rings do
		table.insert(out, id)
	end
	return out
end

function OverheatController.start(_snapshot: { [string]: any })
	BeamController.onCooldownPress(pulse)
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	CollectionService:GetInstanceAddedSignal("IceBlock"):Connect(watchBlock)
	for _, inst in CollectionService:GetTagged("IceBlock") do
		watchBlock(inst)
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.05 then
			return
		end
		acc = 0
		if next(rings) ~= nil or next(BeamController.cooldowns()) ~= nil then
			tick()
		end
	end)
end

return OverheatController
