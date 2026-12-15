--!strict
-- A comet's fall and impact on the client (GAME_SPEC §11 comet blocks, rev 110; owner 2026-12-05:
-- "the comet has to be seen falling, with a characteristic BOOM and an effect as it falls"). The
-- numbers and the path are Logic/CometFallLogic; Controllers/CometController calls `play` for the
-- server's "falling" announcement.
--
-- * Fall: a bright neon head (a cube, corner first) with a glowing trail (Trail, FaceCamera), a few
--   sparks and one light, moved every frame along the server's path from the server's clock
--   (Workspace:GetServerTimeNow), so every client lands it at the same moment. The whoosh
--   (`comet_whoosh`) starts shortly before.
-- * Impact: a flash (a neon cube on a corner and a light), a shockwave ring on the ground (a square
--   frame of four flat bars), a burst of snow and ice chunks and a snow smoke puff, the BOOM
--   (`comet_impact`, 3D at the impact, heard across the zone) and, only near the impact and never with
--   Reduced Motion or the Camera shake setting off, a short small camera shake.
-- * Low effects: no head sparks or lights, fewer chunks and smoke; the same timing and sound.
-- * Cleanup: one comet's instances live in one Folder, destroyed FX.clear seconds after the impact or
--   when a newer comet starts; the shake unbinds itself. Sounds are pooled by Effects/FeedbackAudio and
--   play only once their bank entry is verified in Studio.
-- * Shapes (closing fix 2026-12-10, B1 F5; owner 2026-12-08: no balls, circles or ovals): every part
--   comes from shared/CometParts (blocks only; tests/RoundShapes.spec lints them and this file).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometFallLogic = require(Shared.Logic.CometFallLogic)
local CometParts = require(Shared.CometParts)
local FeedbackAudio = require(script.Parent.FeedbackAudio)

local CometFall = {}

local FX = CometFallLogic.FX
local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEX = "rbxasset://textures/particles/smoke_main.dds"
local SHAKE_NAME = "CometShake"

local current: Folder? = nil
local stepper: RBXScriptConnection? = nil
local shaking = false

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new(a, b)
end

local function clear()
	if stepper then
		stepper:Disconnect()
		stepper = nil
	end
	if current then
		-- the whoosh is a pooled FeedbackAudio Sound parented to the head: hand it back first, or
		-- Destroy would lock it and the pool would keep a dead Sound
		for _, d in current:GetDescendants() do
			if d:IsA("Sound") then
				d:Stop()
				d.Parent = SoundService
			end
		end
		current:Destroy()
		current = nil
	end
end

-- The short shake near the impact (CometFallLogic.shake): an offset on top of whatever camera is set
-- this frame, after the camera scripts (RenderPriority.Camera + 1). When nothing rewrote the camera
-- since the last frame, the last offset is taken off first, so it never accumulates.
local function shake(at: Vector3)
	if shaking or GuiService.ReducedMotionEnabled then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local from = if root and root:IsA("BasePart") then root.Position else camera.CFrame.Position
	local distance = (from - at).Magnitude
	if CometFallLogic.shake(distance, 0, false) <= 0 then
		return
	end
	shaking = true
	local start = os.clock()
	local base: CFrame? = nil
	local applied: CFrame? = nil
	RunService:BindToRenderStep(SHAKE_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		local since = os.clock() - start
		local k = CometFallLogic.shake(distance, since, GuiService.ReducedMotionEnabled)
		local cur = camera.CFrame
		if applied and base and cur == applied then
			cur = base
		end
		if k <= 0 then
			camera.CFrame = cur
			RunService:UnbindFromRenderStep(SHAKE_NAME)
			shaking = false
			return
		end
		local x, y, roll = CometFallLogic.offset(since, k)
		base = cur
		applied = cur * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, roll)
		camera.CFrame = applied :: CFrame
	end)
end

local function impact(folder: Folder, at: Vector3, face: Vector3, low: boolean, shakeOn: boolean)
	local counts = CometFallLogic.counts(low)
	-- flash: a neon cube on a corner swelling and fading, and (not Low effects) a light
	local flash = CometParts.flash(folder, at)
	local info = TweenInfo.new(FX.flash.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(flash, info, { Size = Vector3.one * FX.flash.size, Transparency = 1 }):Play()
	if not low then
		local light = Instance.new("PointLight")
		light.Color = FX.glow
		light.Brightness = FX.flash.brightness
		light.Range = FX.flash.range
		light.Shadows = false
		light.Parent = flash
		TweenService:Create(light, info, { Brightness = 0 }):Play()
	end
	-- shockwave: a flat square frame of four neon bars growing over the ground and fading (one TweenInfo
	-- for all four: their sizes and places are linear in the frame's size, so they butt the whole way)
	local frame = CometParts.ringFrame(at, face)
	local ringInfo = TweenInfo.new(FX.ring.seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	local targets = CometParts.ringTargets(frame)
	for i, bar in CometParts.ring(folder, frame) do
		local goal = targets[i]
		TweenService:Create(bar, ringInfo, { Size = goal.size, CFrame = goal.cframe, Transparency = 1 }):Play()
	end
	-- snow and ice chunks thrown up and out, then a snow smoke puff
	local holder = CometParts.burst(folder, at)
	local att = Instance.new("Attachment")
	att.Parent = holder
	local debris = Instance.new("ParticleEmitter")
	debris.Texture = SPARKLE_TEX
	debris.Rate = 0
	debris.EmissionDirection = Enum.NormalId.Top
	debris.SpreadAngle = Vector2.new(65, 65)
	debris.Speed = NumberRange.new(38, 72)
	debris.Acceleration = Vector3.new(0, -110, 0)
	debris.Lifetime = NumberRange.new(0.9, 1.5)
	debris.Size = seq(1.6, 0.5)
	debris.Rotation = NumberRange.new(0, 360)
	debris.RotSpeed = NumberRange.new(-260, 260)
	debris.Color = ColorSequence.new(Color3.new(1, 1, 1), FX.ring.color)
	debris.LightEmission = 0.35
	debris.Transparency = seq(0, 0.9)
	debris.Parent = att
	debris:Emit(counts.debris)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE_TEX
	smoke.Rate = 0
	smoke.SpreadAngle = Vector2.new(180, 25)
	smoke.Speed = NumberRange.new(10, 20)
	smoke.Drag = 2.5
	smoke.Lifetime = NumberRange.new(1.2, 2)
	smoke.Size = seq(6, 15)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
	smoke.Transparency = seq(0.3, 1)
	smoke.Parent = att
	smoke:Emit(counts.smoke)
	FeedbackAudio.play("comet_impact", { group = "SFX", at = at, range = FX.soundRange })
	if shakeOn then
		shake(at)
	end
end

-- Plays a comet's fall from `from` to `to` that hits at server time `at` (Workspace:GetServerTimeNow).
-- A fall already over (a late message) plays only the impact, and nothing once the impact is long past.
-- `low`: the Low effects setting. `shakeOn`: the Camera shake setting (off: no shake at all).
function CometFall.play(from: Vector3, to: Vector3, at: number, low: boolean, shakeOn: boolean)
	clear()
	local now = Workspace:GetServerTimeNow()
	if now > at + 1 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "CometFx"
	folder.Parent = Workspace
	current = folder
	local counts = CometFallLogic.counts(low)

	local head = CometParts.head(folder)
	-- the trail's ends sideways of the fall (the head itself is turned corner first)
	local a0 = Instance.new("Attachment")
	a0.Position = CometParts.headLocal(Vector3.new(-FX.trailWidth / 2, 0, 0))
	a0.Parent = head
	local a1 = Instance.new("Attachment")
	a1.Position = CometParts.headLocal(Vector3.new(FX.trailWidth / 2, 0, 0))
	a1.Parent = head
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.FaceCamera = true
	trail.Lifetime = FX.trailLife
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(FX.headColor, FX.glow)
	trail.Transparency = seq(0, 1)
	trail.WidthScale = seq(1, 0.15)
	trail.Parent = head
	if counts.sparks > 0 then
		local core = Instance.new("Attachment")
		core.Parent = head
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = SPARKLE_TEX
		sparks.Rate = counts.sparks
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Speed = NumberRange.new(4, 10)
		sparks.Lifetime = NumberRange.new(0.35, 0.7)
		sparks.Size = seq(1.4, 0)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(FX.glow)
		sparks.Parent = core
		local light = Instance.new("PointLight")
		light.Color = FX.glow
		light.Brightness = FX.light.brightness
		light.Range = FX.light.range
		light.Shadows = false
		light.Parent = head
	end
	local dir = to - from
	local face = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis * -1
	local function place(t: number)
		head.CFrame = CometParts.headFrame(CometFallLogic.position(from, to, t), face)
	end
	place(CometFallLogic.progress(now, at))

	local whooshed = false
	stepper = RunService.RenderStepped:Connect(function()
		local t = Workspace:GetServerTimeNow()
		if not whooshed and t >= at - FX.whooshLead then
			whooshed = true
			FeedbackAudio.play("comet_whoosh", { group = "SFX", part = head :: BasePart, range = FX.soundRange })
		end
		local k = CometFallLogic.progress(t, at)
		place(k)
		if k >= 1 then
			if stepper then
				stepper:Disconnect()
				stepper = nil
			end
			head.Transparency = 1
			for _, d in head:GetDescendants() do
				if d:IsA("ParticleEmitter") or d:IsA("PointLight") then
					(d :: any).Enabled = false
				end
			end
			impact(folder, to, face, low, shakeOn)
			task.delay(CometFallLogic.clearDelay(Workspace:GetServerTimeNow(), at), function()
				if current == folder then
					clear()
				end
			end)
		end
	end)
end

-- Stops and removes the comet effects now (a new comet calls it too).
function CometFall.stop()
	clear()
end

return CometFall
