--!strict
-- Runner eyes at night (GAME_SPEC R33, ZON-04-AC3): from half dark at dusk to half light at dawn
-- every runner's eyes glow (Neon in SpeciesConditions.EYES.color), so the chase stays readable on a
-- dark night. Without Low effects the nearest few runners also carry a small light at the eyes.
-- Cosmetic and local: it reads the server's day clock (Workspace `DayEpoch`) and draws on the runner
-- models CatchController builds (CatchController.modelOf, tag "PetRunner"), as the rare-chase beacon
-- does (RareFindController); it never edits CatchController. A rebuilt runner model is picked up on
-- the next tick. Eye parts are the builder's eye boxes (PetParts/Features.eye), every one of them:
-- "Eye", "Eye2", ... (SpeciesConditions.isEyePart; Studio 2026-12-05 found only "Eye" glowing).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpeciesConditions = require(Shared.Logic.SpeciesConditions)
local SettingsController = require(script.Parent.SettingsController)
local CatchController = require(script.Parent.CatchController)

local NightEyesController = {}
NightEyesController.order = 56 -- after CatchController (45)

local TICK = 0.5
local EYES = SpeciesConditions.EYES

type Lit = {
	model: Model,
	eyes: { BasePart },
	saved: { [BasePart]: { color: Color3, material: Enum.Material } },
	light: PointLight?,
}

local runners: { [BasePart]: boolean } = {}
local lit: { [BasePart]: Lit } = {}
local glowing = false

local function eyesOf(model: Model): { BasePart }
	local out: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and SpeciesConditions.isEyePart(d.Name) then
			table.insert(out, d)
		end
	end
	return out
end

local function unlight(part: BasePart)
	local l = lit[part]
	if not l then
		return
	end
	lit[part] = nil
	for eye, s in l.saved do
		if eye.Parent then
			eye.Color = s.color
			eye.Material = s.material
		end
	end
	if l.light then
		l.light:Destroy()
	end
end

local function light(part: BasePart, model: Model): Lit
	local eyes = eyesOf(model)
	local saved = {}
	for _, eye in eyes do
		saved[eye] = { color = eye.Color, material = eye.Material }
		eye.Color = EYES.color
		eye.Material = Enum.Material.Neon
	end
	local l: Lit = { model = model, eyes = eyes, saved = saved, light = nil }
	lit[part] = l
	return l
end

local function setLight(l: Lit, on: boolean)
	if on and not l.light and l.eyes[1] then
		local p = Instance.new("PointLight")
		p.Name = "NightEyeLight"
		p.Color = EYES.color
		p.Range = EYES.lightRange
		p.Brightness = EYES.lightBrightness
		p.Shadows = false
		p.Parent = l.eyes[1]
		l.light = p
	elseif not on and l.light then
		l.light:Destroy()
		l.light = nil
	end
end

local function step()
	local darkness = SpeciesConditions.darkness(Workspace:GetServerTimeNow(), Workspace:GetAttribute("DayEpoch"))
	glowing = SpeciesConditions.eyesGlow(darkness)
	local low = SettingsController.shown("lowFx") == true
	local camera = Workspace.CurrentCamera
	local from = if camera then camera.CFrame.Position else Vector3.zero
	local order: { { part: BasePart, d: number } } = {}
	for part in runners do
		local model = CatchController.modelOf(part)
		if not glowing or not model or not part.Parent then
			unlight(part)
		else
			local l: Lit? = lit[part]
			if l and l.model ~= model then
				unlight(part) -- the runner was redrawn: light the new model
				l = nil
			end
			if not l then
				light(part, model)
			end
			table.insert(order, { part = part, d = (part.Position - from).Magnitude })
		end
	end
	table.sort(order, function(a, b)
		return a.d < b.d
	end)
	for i, o in order do
		local l = lit[o.part]
		if l then
			setLight(l, not low and i <= EYES.lights)
		end
	end
end

local function track(inst: Instance)
	if inst:IsA("BasePart") then
		runners[inst] = true
	end
end

local function untrack(inst: Instance)
	if inst:IsA("BasePart") then
		runners[inst] = nil
		unlight(inst)
	end
end

-- For checks (Studio): whether eyes glow now and how many runners are lit / carry a light.
function NightEyesController.debugState(): { [string]: any }
	local n, lights = 0, 0
	for _, l in lit do
		n += 1
		if l.light then
			lights += 1
		end
	end
	return { glowing = glowing, lit = n, lights = lights }
end

function NightEyesController.start(_snapshot: { [string]: any })
	CollectionService:GetInstanceAddedSignal("PetRunner"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("PetRunner"):Connect(untrack)
	for _, inst in CollectionService:GetTagged("PetRunner") do
		track(inst)
	end
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		wait += dt
		if wait >= TICK then
			wait = 0
			step()
		end
	end)
end

return NightEyesController
