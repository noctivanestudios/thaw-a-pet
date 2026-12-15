--!strict
-- Spark glints (QLT-02 AC5; GAME_SPEC §8 Spark, §11, §13). Pets of grade S and S+
-- (Config/SparkDisplay.GLINT_FROM) on exhibits and following players carry a slow, bright glint that
-- every player sees: one star flash on the head every second or so, white, nothing like the variant
-- sparkle's drifting motes. At most GLINT_MAX are drawn, the nearest to the camera within GLINT_RANGE
-- (Logic/SparkView.glints, the same set every tick), and none with Low effects. The pens and the
-- follower view register their models here; the emitter is made the first time a model glints and
-- dies with the model. The same tick applies Low effects to the S+ plate sweep (UI/SparkBadge).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkView = require(ReplicatedStorage.Shared.Logic.SparkView)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local SettingsController = require(script.Parent.SettingsController)

local GlintController = {}
GlintController.order = 60

local TICK = 0.25 -- seconds between picks (glints change only when pets or the camera move)
local TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

type Entry = { key: string, sk: number, emitter: ParticleEmitter? }

-- weak keys: a destroyed model that nothing else holds drops out by itself
local models: { [Model]: Entry } = setmetatable({}, { __mode = "k" }) :: any
local serial = 0
local lit = 0
local low = false

local function bodyOf(model: Model): BasePart?
	local p = model.PrimaryPart or model:FindFirstChild("Body", true)
	if p and p:IsA("BasePart") then
		return p
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function rate(sk: number): number
	return if sk >= 9 then 1.2 else 0.8
end

local function emitterFor(model: Model, e: Entry): ParticleEmitter?
	if e.emitter and e.emitter.Parent then
		return e.emitter
	end
	local body = bodyOf(model)
	if not body then
		return nil
	end
	local _, size = model:GetBoundingBox()
	local at = Instance.new("Attachment")
	at.Name = "SparkGlint"
	at.Position = Vector3.new(0, body.Size.Y * 0.5, 0)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Glint"
	pe.Texture = TEXTURE
	pe.Color = ColorSequence.new(SparkDisplay.colors.glint, SparkDisplay.colors.glintTop)
	pe.LightEmission = 1
	pe.Rate = rate(e.sk)
	pe.Lifetime = NumberRange.new(0.35, 0.5)
	pe.Speed = NumberRange.new(0, 0)
	pe.Rotation = NumberRange.new(0, 90)
	pe.LockedToPart = true
	pe.Drag = 0
	-- one star that swells and fades, sized to the pet (a flash, not a cloud of motes)
	local s = math.clamp(math.max(size.X, size.Y, size.Z) * 0.45, 0.6, 2.4)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.35, s),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.6, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Enabled = false
	pe.Parent = at
	at.Parent = body
	e.emitter = pe
	return pe
end

-- A pet model that may glint: its grade decides (below GLINT_FROM, or no grade: never).
function GlintController.add(model: Model, sk: any)
	if not SparkLogic.isGrade(sk) or sk < SparkDisplay.GLINT_FROM then
		GlintController.remove(model)
		return
	end
	local existing = models[model]
	if existing then
		if existing.sk ~= sk then
			existing.sk = sk
			if existing.emitter then
				existing.emitter.Rate = rate(sk)
			end
		end
		return
	end
	serial += 1
	models[model] = { key = string.format("%09d", serial), sk = sk, emitter = nil }
end

function GlintController.remove(model: Model?)
	if not model then
		return
	end
	local e = models[model]
	if e and e.emitter then
		local at = e.emitter.Parent
		if at then
			at:Destroy()
		end
	end
	models[model] = nil
end

-- Picks the glints for a camera at `from`: the models in the world, the GLINT_MAX nearest S / S+
-- within range, none when `lowFx`. Returns how many glint now.
function GlintController.update(from: Vector3, lowFx: boolean): number
	local list: { SparkView.GlintCandidate } = {}
	for model, e in models do
		if not lowFx and model.Parent ~= nil then -- off-stage pets skip
			table.insert(list, { key = e.key, pos = model:GetPivot().Position, sk = e.sk })
		end
	end
	local on = SparkView.glints(list, from, lowFx)
	local n = 0
	for model, e in models do
		if on[e.key] and model.Parent ~= nil then
			local pe = emitterFor(model, e)
			if pe then
				pe.Enabled = true
				n += 1
			end
		elseif e.emitter and e.emitter.Enabled then
			e.emitter.Enabled = false
			-- A previous selection can live for two more ticks, exceeding
			-- the cap during camera moves or lingering after switching to Low.
			e.emitter:Clear()
		end
	end
	lit = n
	return n
end

-- Glints drawn after the last pick (QA and the frame-budget check read it).
function GlintController.count(): number
	return lit
end

function GlintController.start(_snapshot: { [string]: any })
	low = SettingsController.shown("lowFx") == true
	SparkBadge.setLow(low)
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local now = SettingsController.shown("lowFx") == true
		if now ~= low then
			low = now
			SparkBadge.setLow(low)
		end
		-- Stop particles on the first frame even during a camera swap.
		local cam = Workspace.CurrentCamera
		if low or not cam then
			if lit > 0 then
				GlintController.update(Vector3.zero, true)
			end
			wait = TICK
			return
		end
		wait += dt
		if wait >= TICK then
			wait = 0
			GlintController.update(cam.CFrame.Position, false)
		end
	end)
end

return GlintController
