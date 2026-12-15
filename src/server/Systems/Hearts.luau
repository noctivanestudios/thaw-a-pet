--!strict
-- A fresh state per character. No profile, perks, client-supplied damage or remote.
local HeartLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.HeartLogic)
local Ragdoll = require(script.Parent.Ragdoll)
local Hearts = {}
local lives: { [Model]: HeartLogic.State } = {}

local function sync(character: Model, humanoid: Humanoid, state: HeartLogic.State, now: number)
	local shield = now < state.immuneUntil
	if character:GetAttribute("Invulnerable") ~= shield then
		character:SetAttribute("Invulnerable", shield)
	end
	if character:GetAttribute("Hearts") ~= state.count then
		character:SetAttribute("Hearts", state.count)
	end
	if humanoid.Health > 0 and humanoid.Health ~= state.count then
		humanoid.Health = state.count
	end
end

function Hearts.start()
	-- Roblox inserts its own continuous regen unless a Health script is present before spawn.
	local scripts = game:GetService("StarterPlayer"):WaitForChild("StarterCharacterScripts")
	if not scripts:FindFirstChild("Health") then
		local health = Instance.new("Script")
		health.Name = "Health"
		health.Parent = scripts
	end
end

function Hearts.remove(character: Model)
	lives[character] = nil
end

local function fall(character: Model, duration: number, lethal: boolean)
	local ok = pcall(Ragdoll.fall, character, duration, lethal)
	if not ok then
		warn("[Hearts] fall failed for", character.Name)
	end
end

function Hearts.bind(character: Model, humanoid: Humanoid)
	local state = HeartLogic.new()
	lives[character] = state
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = HeartLogic.MAX
	sync(character, humanoid, state, os.clock())
	humanoid.Died:Once(function()
		if lives[character] == state then
			-- Reset and other direct deaths bypass hit(). A normal lethal hit already started its fall.
			if state.count > 0 then
				fall(character, 0, true)
			end
			state.count = 0
			state.immuneUntil = 0
			sync(character, humanoid, state, os.clock())
			Hearts.remove(character)
		end
	end)
end

-- The hazards service samples all players, including those outside every hazard.
function Hearts.step(character: Model, humanoid: Humanoid, danger: boolean)
	local state = lives[character]
	if not state or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if danger then
		HeartLogic.danger(state, now)
	else
		HeartLogic.recover(state, now)
	end
	sync(character, humanoid, state, now)
end

-- An announced, damaging rush counts as danger even between successive hits.
function Hearts.danger(character: Model)
	local state = lives[character]
	if state and state.count > 0 then
		HeartLogic.danger(state, os.clock())
	end
end

function Hearts.hit(character: Model, knockdown: number?): boolean
	local state = lives[character]
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid or humanoid.Health <= 0 or character:FindFirstChildOfClass("ForceField") then
		return false
	end
	local now = os.clock()
	if not HeartLogic.hit(state, now) then
		return false
	end
	local lethal = state.count == 0
	if lethal or knockdown then
		fall(character, knockdown or 1, lethal)
	end
	sync(character, humanoid, state, now)
	return true
end

return Hearts
