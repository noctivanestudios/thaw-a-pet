--!strict
-- Footsteps on snow, ice, wood and stone (AUD-01; Config/FeedbackBank.steps). The local character and
-- the nearest few other characters within range get a step sound when they have walked one stride
-- (Logic/FeedbackLogic.stride, by horizontal speed) on a floor (Humanoid.FloorMaterial ->
-- FeedbackLogic.surface). One step at most per frame; nothing while airborne or in water. Other
-- players' steps are quieter and 3D. Until a step role is proven in Studio (`verified`) the default
-- Roblox running sound plays as before; once proven, that sound is muted on characters this client
-- hears, so the two never double. Local and cosmetic only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FeedbackBank = require(Shared.Config.FeedbackBank)
local FeedbackLogic = require(Shared.Logic.FeedbackLogic)

local FeedbackAudio = require(script.Parent.Parent.Effects.FeedbackAudio)

local FeedbackStepsController = {}
FeedbackStepsController.order = 93

local S = FeedbackBank.steps
local player = Players.LocalPlayer

type Walker = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	acc: number,
	own: boolean,
}

local walkers: { Walker } = {} -- the local character first, then the nearest others
local byCharacter: { [Model]: Walker } = {}
local anyReady = false

local function ready(): boolean
	for _, role in S.roles do
		if FeedbackAudio.ready(role) then
			return true
		end
	end
	return false
end

-- Mutes the default running sound on a character once our steps are proven (never before).
local function muteDefault(character: Model)
	if not anyReady then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local running = root and root:FindFirstChild("Running")
	if running and running:IsA("Sound") then
		running.Volume = 0
	end
end

local function walkerFor(character: Model?, own: boolean): Walker?
	if not character then
		return nil
	end
	local existing = byCharacter[character]
	if existing and existing.root.Parent then
		existing.own = own
		return existing
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid then
		return nil
	end
	local w: Walker = { character = character, root = root, humanoid = humanoid, acc = 0, own = own }
	byCharacter[character] = w
	muteDefault(character)
	return w
end

-- Rebuilds the list: the local character plus the nearest others within range (2 Hz, not per frame).
local function pick()
	anyReady = ready()
	table.clear(walkers)
	local mine = walkerFor(player.Character, true)
	if mine then
		table.insert(walkers, mine)
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local origin = cam.CFrame.Position
	local near: { { w: Walker, d: number } } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local w = walkerFor(other.Character, false)
			if w then
				local d = (w.root.Position - origin).Magnitude
				if d <= S.othersRange then
					table.insert(near, { w = w, d = d })
				end
			end
		end
	end
	table.sort(near, function(a, b)
		return a.d < b.d
	end)
	for i = 1, math.min(#near, S.othersMax) do
		table.insert(walkers, near[i].w)
	end
	-- forget characters that are gone
	for character in byCharacter do
		if not character.Parent then
			byCharacter[character] = nil
		end
	end
end

local function step(dt: number)
	if not anyReady then
		return
	end
	for _, w in walkers do
		local root, humanoid = w.root, w.humanoid
		if not root.Parent or humanoid.Health <= 0 then
			continue
		end
		local surface = FeedbackLogic.surface(humanoid.FloorMaterial.Name)
		local v = root.AssemblyLinearVelocity
		local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
		local stride = if surface then FeedbackLogic.stride(speed) else nil
		local fired
		w.acc, fired = FeedbackLogic.stepAdvance(w.acc, speed * dt, stride)
		if fired and surface then
			local role = S.roles[surface]
			if role then
				FeedbackAudio.play(role, {
					group = "SFX",
					volume = if w.own then S.volume else S.othersVolume,
					pitchVary = S.pitchVary,
					at = if w.own then nil else root.Position,
					range = S.othersRange + 10,
				})
			end
		end
	end
end

function FeedbackStepsController.start(_snapshot: { [string]: any })
	pick()
	RunService.Heartbeat:Connect(step)
	task.spawn(function()
		while true do
			task.wait(0.5)
			pick()
		end
	end)
	-- a respawned character gets its default running sound back: mute it again once proven
	local function onCharacter(character: Model)
		task.delay(1, function()
			muteDefault(character)
		end)
	end
	for _, p in Players:GetPlayers() do
		p.CharacterAdded:Connect(onCharacter)
	end
	Players.PlayerAdded:Connect(function(p: Player)
		p.CharacterAdded:Connect(onCharacter)
	end)
end

return FeedbackStepsController
