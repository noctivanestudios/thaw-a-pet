--!strict
-- FeedbackFx (owner 2026-12-04: "more effects for different actions so they do not feel flat"): the
-- pooled, text-free effects the Feedback controllers draw. Cosmetic and local; every entry point is
-- pcall-isolated. Pools are built on first use and reused: no Instance per play, nothing per frame
-- (tweens and one-shot ParticleEmitter:Emit only).
--
-- World: sparkle (star burst), puff (soft frost smoke), shards (falling frost chips), ring (a flat
-- glow ring on the ground that grows and fades), pillar (a light column, the heavy one).
-- Screen: uiRing (a ring pulse over a HUD element or the screen centre), uiDots (round dots that burst
-- out, or fly to a HUD element such as the Coins chip and pulse it on arrival).
-- Counts and Low effects come from the caller (Logic/FeedbackLogic); reduced motion skips uiDots.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FeedbackFx = {}

local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"

local RIGS = 6
local RINGS = 4
local PILLARS = 2
local DOTS = 32
local UI_RINGS = 4

type Rig = { part: Part, sparkle: ParticleEmitter, puff: ParticleEmitter, shards: ParticleEmitter }

local folder: Folder? = nil
local rigs: { Rig } = {}
local rings: { Part } = {}
local pillars: { Part } = {}
local nextRig, nextRing, nextPillar = 1, 1, 1

local gui: ScreenGui? = nil
local dots: { Frame } = {}
local uiRings: { Frame } = {}
local nextDot, nextUiRing = 1, 1

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local function world(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "FeedbackFx"
	f.Parent = Workspace
	folder = f
	table.clear(rigs)
	table.clear(rings)
	table.clear(pillars)
	return f
end

local function plainPart(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = parent
	return p
end

local function emitter(name: string, parent: Attachment): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = 0
	e.Enabled = true
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = parent
	return e
end

local function rig(): Rig
	local f = world()
	local r: Rig? = rigs[nextRig]
	if not r or not r.part.Parent then
		local part = plainPart("FxRig", f)
		local att = Instance.new("Attachment")
		att.Parent = part
		local sparkle = emitter("Sparkle", att)
		sparkle.Texture = SPARKLE_TEX
		sparkle.LightEmission = 1
		sparkle.Lifetime = NumberRange.new(0.45, 0.85)
		sparkle.Speed = NumberRange.new(7, 13)
		sparkle.Drag = 4
		sparkle.Transparency = seq(0, 1)
		sparkle.ZOffset = 0.5
		local puff = emitter("Puff", att)
		puff.Texture = SMOKE_TEX
		puff.LightEmission = 0.15
		puff.Lifetime = NumberRange.new(0.6, 1)
		puff.Speed = NumberRange.new(2.5, 5.5)
		puff.Drag = 3
		puff.Rotation = NumberRange.new(0, 360)
		puff.RotSpeed = NumberRange.new(-40, 40)
		puff.Transparency = seq(0.35, 1)
		local shards = emitter("Shards", att)
		shards.Texture = SPARKLE_TEX
		shards.LightEmission = 0.4
		shards.Lifetime = NumberRange.new(0.5, 0.8)
		shards.Speed = NumberRange.new(10, 17)
		shards.Acceleration = Vector3.new(0, -32, 0)
		shards.Rotation = NumberRange.new(0, 360)
		shards.RotSpeed = NumberRange.new(-220, 220)
		shards.Transparency = seq(0, 0.9)
		local made: Rig = { part = part, sparkle = sparkle, puff = puff, shards = shards }
		r = made
		rigs[nextRig] = made
	end
	nextRig = nextRig % RIGS + 1
	return r :: Rig
end

local function pooledNeon(list: { Part }, index: number, name: string): Part
	local existing = list[index]
	if existing and existing.Parent then
		return existing
	end
	local p = plainPart(name, world())
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	list[index] = p
	return p
end

local function ring(at: Vector3, color: Color3, diameter: number)
	local p = pooledNeon(rings, nextRing, "FxRing")
	nextRing = nextRing % RINGS + 1
	-- a cylinder's axis is X: lying flat, its round face up
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Color = color
	p.Size = Vector3.new(0.12, diameter * 0.25, diameter * 0.25)
	p.Transparency = 0.45
	TweenService:Create(p, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, diameter, diameter),
		Transparency = 1,
	}):Play()
end

local function pillar(at: Vector3, color: Color3, height: number)
	local p = pooledNeon(pillars, nextPillar, "FxPillar")
	nextPillar = nextPillar % PILLARS + 1
	local w = math.clamp(height * 0.12, 1, 2.5)
	p.Color = color
	p.Size = Vector3.new(0.5, w, w)
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Transparency = 0.35
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(p, info, {
		Size = Vector3.new(height, w * 0.4, w * 0.4),
		CFrame = CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Transparency = 1,
	}):Play()
end

-- A world effect at `at` (the ground under a character, a barrier, a runner).
function FeedbackFx.world(kind: string, at: Vector3, color: Color3, count: number, size: number)
	pcall(function()
		if kind == "ring" then
			ring(at, color, size)
		elseif kind == "pillar" then
			pillar(at, color, size)
		elseif count > 0 then
			local r = rig()
			r.part.Position = at
			local cs = ColorSequence.new(color)
			if kind == "sparkle" then
				r.sparkle.Color = cs
				r.sparkle.Size = seq(size, 0)
				r.sparkle:Emit(count)
			elseif kind == "puff" then
				r.puff.Color = cs
				r.puff.Size = seq(size * 0.5, size)
				r.puff:Emit(count)
			elseif kind == "shards" then
				r.shards.Color = cs
				r.shards.Size = seq(size, size * 0.3)
				r.shards:Emit(count)
			end
		end
	end)
end

-- Screen ------------------------------------------------------------------------------------------

local function screen(): ScreenGui?
	if gui and gui.Parent then
		return gui
	end
	local player = Players.LocalPlayer
	local pg = player and player:FindFirstChild("PlayerGui")
	if not pg then
		return nil
	end
	local g = Instance.new("ScreenGui")
	g.Name = "FeedbackFx"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 30
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Parent = pg
	gui = g
	table.clear(dots)
	table.clear(uiRings)
	return g
end

local function dot(g: ScreenGui): Frame
	local d = dots[nextDot]
	if not d or not d.Parent then
		local f = Instance.new("Frame")
		f.Name = "Dot"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BorderSizePixel = 0
		f.Visible = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		f.Parent = g
		dots[nextDot] = f
		d = f
	end
	nextDot = nextDot % DOTS + 1
	return d :: Frame
end

local function uiRingFrame(g: ScreenGui): (Frame, UIStroke)
	local r = uiRings[nextUiRing]
	if not r or not r.Parent then
		local f = Instance.new("Frame")
		f.Name = "Ring"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundTransparency = 1
		f.Visible = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		local s = Instance.new("UIStroke")
		s.Thickness = 4
		s.Parent = f
		f.Parent = g
		uiRings[nextUiRing] = f
		r = f
	end
	nextUiRing = nextUiRing % UI_RINGS + 1
	local frame = r :: Frame
	return frame, frame:FindFirstChildOfClass("UIStroke") :: UIStroke
end

-- The centre of `target` in this gui's pixels (both measured in AbsolutePosition space), or the screen
-- centre.
local function centre(g: ScreenGui, target: GuiObject?): Vector2
	if target and target.Parent and target.AbsoluteSize.X > 0 then
		return target.AbsolutePosition + target.AbsoluteSize / 2 - g.AbsolutePosition
	end
	return g.AbsoluteSize / 2
end

local function pulse(g: ScreenGui, at: Vector2, color: Color3, size: number)
	local f, stroke = uiRingFrame(g)
	f.Position = UDim2.fromOffset(at.X, at.Y)
	f.Size = UDim2.fromOffset(size * 0.3, size * 0.3)
	stroke.Color = color
	stroke.Transparency = 0.1
	f.Visible = true
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(f, info, { Size = UDim2.fromOffset(size, size) }):Play()
	local t = TweenService:Create(stroke, info, { Transparency = 1 })
	t.Completed:Once(function()
		f.Visible = false
	end)
	t:Play()
end

-- A ring pulse over `target` (a HUD element) or the screen centre.
function FeedbackFx.uiRing(target: GuiObject?, color: Color3, size: number)
	pcall(function()
		local g = screen()
		if g then
			pulse(g, centre(g, target), color, size)
		end
	end)
end

-- `count` dots: flying from the screen centre to `target` (then a pulse there), or bursting out of
-- the centre when there is no target. Skipped with reduced motion.
function FeedbackFx.uiDots(target: GuiObject?, color: Color3, count: number, size: number)
	if GuiService.ReducedMotionEnabled or count <= 0 then
		return
	end
	pcall(function()
		local g = screen()
		if not g then
			return
		end
		local from = g.AbsoluteSize / 2
		local to = if target then centre(g, target) else nil
		local n = math.min(count, DOTS)
		for i = 1, n do
			local d = dot(g)
			local angle = math.random() * math.pi * 2
			local spread = 20 + math.random() * 40
			local start = from + Vector2.new(math.cos(angle), math.sin(angle)) * spread
			d.BackgroundColor3 = color
			d.BackgroundTransparency = 0
			d.Size = UDim2.fromOffset(size, size)
			d.Position = UDim2.fromOffset(start.X, start.Y)
			d.Visible = true
			local delay = (i - 1) * 0.025
			local goal: Vector2
			local info: TweenInfo
			if to then
				goal = to
				info = TweenInfo.new(
					0.45 + math.random() * 0.15,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In,
					0,
					false,
					delay
				)
			else
				local dist = 90 + math.random() * 90
				goal = from + Vector2.new(math.cos(angle), math.sin(angle)) * dist
				info = TweenInfo.new(
					0.5 + math.random() * 0.2,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out,
					0,
					false,
					delay
				)
			end
			local tw = TweenService:Create(d, info, {
				Position = UDim2.fromOffset(goal.X, goal.Y),
				Size = UDim2.fromOffset(size * 0.5, size * 0.5),
				BackgroundTransparency = if to then 0.2 else 1,
			})
			tw.Completed:Once(function()
				d.Visible = false
			end)
			tw:Play()
		end
		if to then
			task.delay(0.55 + n * 0.025, function()
				pcall(pulse, g, to, color, size * 4)
			end)
		end
	end)
end

-- The HUD element named `name` (the first descendant of that name in the Hud or HudTop ScreenGui,
-- HudController), or nil.
function FeedbackFx.hud(name: string): GuiObject?
	local player = Players.LocalPlayer
	local pg = player and player:FindFirstChild("PlayerGui")
	if not pg then
		return nil
	end
	for _, guiName in { "Hud", "HudTop" } do
		local host = pg:FindFirstChild(guiName)
		local found = host and host:FindFirstChild(name, true)
		if found and found:IsA("GuiObject") then
			return found
		end
	end
	return nil
end

return FeedbackFx
