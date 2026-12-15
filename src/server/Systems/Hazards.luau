--!strict
-- Spec rev 153 (GAME_SPEC §4 Hazards): the Radiant Scar's molten pool burns whoever wades in. Server
-- authoritative: every TICK the server reads each player's feet against the pool's boxes (world/Landmarks
-- tags them HazardLogic.TAG) and deals the damage through Hearts (a ForceField after a respawn
-- blocks it). No remote: the client only plays the warning (Controllers/HazardController). A player who
-- dies in it respawns as from any death (init.server: LoadCharacterAsync, then the hub base). Pets, runners
-- and ice blocks never take damage. QA allowlist players are not exempt; `hazard(userId, "immune")` makes
-- one immune in Studio only (QA.allowed).
--
-- Analytics: HazardDeath once per character the pool kills (value = seconds in the pool; field the
-- hazard's kind, the zone).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HazardLogic = require(ReplicatedStorage.Shared.Logic.HazardLogic)
local HeartLogic = require(ReplicatedStorage.Shared.Logic.HeartLogic)
local Hearts = require(script.Parent.Hearts)
local Analytics = require(script.Parent.Parent.Analytics)

local Hazards = {}

type Box = { part: BasePart, areas: { HazardLogic.Area }, kind: string, zone: string }

local boxes: { [BasePart]: Box } = {}
local states: { [Player]: HazardLogic.State } = {}
local reported: { [Model]: boolean } = {} -- characters whose death in the pool was logged
local immune: { [Player]: boolean } = {} -- QA only

local function zoneOf(part: Instance): string
	local a = part:FindFirstAncestorWhichIsA("Model")
	while a do
		local id = a:GetAttribute("Biome")
		if type(id) == "string" then
			return id
		end
		a = a:FindFirstAncestorWhichIsA("Model")
	end
	return "?"
end

local function add(inst: Instance)
	if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
		local kind = inst:GetAttribute("Hazard")
		boxes[inst] = {
			part = inst,
			areas = HazardLogic.burnAreas(inst),
			kind = if type(kind) == "string" then kind else "pool",
			zone = zoneOf(inst),
		}
	end
end

local function remove(inst: Instance)
	if inst:IsA("BasePart") then
		boxes[inst] = nil
	end
end

-- The hazard box a player's feet are in, nil when out (or no live character).
function Hazards.boxAt(player: Player): Box?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return nil
	end
	local hip = if humanoid.RigType == Enum.HumanoidRigType.R6 then HazardLogic.R6_HIP else humanoid.HipHeight
	local feet = HazardLogic.feet(root.Position, root.Size.Y, hip)
	for _, box in boxes do
		if HazardLogic.inAny(box.areas, feet) then
			return box
		end
	end
	return nil
end

-- One check of every player (`dt`: seconds since the last). Returns the players damaged (tests, QA).
function Hazards.tick(dt: number): { Player }
	local hurt: { Player } = {}
	for _, player in Players:GetPlayers() do
		local state = states[player]
		if not state then
			state = HazardLogic.newState()
			states[player] = state
		end
		local box = Hazards.boxAt(player)
		local damage = HazardLogic.step(state, box ~= nil, dt)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid then
			Hearts.step(character, humanoid, box ~= nil)
		end
		if
			box
			and character
			and humanoid
			and damage > 0
			and not immune[player]
			and HazardLogic.burnHit(state, damage, HeartLogic.MAX)
			and Hearts.hit(character)
		then
			table.insert(hurt, player)
			if humanoid.Health <= 0 and not reported[character] then
				reported[character] = true
				Analytics.custom(
					player,
					"HazardDeath",
					math.floor(state.inside * 10 + 0.5) / 10,
					{ box.kind, box.zone }
				)
			end
		end
	end
	return hurt
end

-- The player's time in the pool (tests, QA).
function Hazards.state(player: Player): { inside: number, away: number, inPool: boolean, immune: boolean }
	local s = states[player] or HazardLogic.newState()
	return { inside = s.inside, away = s.away, inPool = Hazards.boxAt(player) ~= nil, immune = immune[player] == true }
end

function Hazards.start()
	for _, inst in CollectionService:GetTagged(HazardLogic.TAG) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(HazardLogic.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(HazardLogic.TAG):Connect(remove)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		immune[player] = nil
		if player.Character then
			reported[player.Character] = nil
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterRemoving:Connect(function(character)
			reported[character] = nil
			states[player] = HazardLogic.newState()
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterRemoving:Connect(function(character)
			reported[character] = nil
			states[player] = HazardLogic.newState()
		end)
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= HazardLogic.TICK then
			local step = acc
			acc = 0
			Hazards.tick(step)
		end
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"hazard",
		"hazard(userId, 'immune'|'normal'|'state') a player immune to the molten pool or not, or their time in it (rev 153)",
		function(userId: any, action: any): any
			local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
			if not p or not QA.allowed(RunService:IsStudio(), p.UserId) then
				return nil
			end
			if action == "immune" then
				immune[p] = true
			elseif action == "normal" then
				immune[p] = nil
			end
			local boxCount = 0
			for _ in boxes do
				boxCount += 1
			end
			local s = Hazards.state(p)
			return { inside = s.inside, away = s.away, inPool = s.inPool, immune = s.immune, boxes = boxCount }
		end
	)
end

return Hazards
