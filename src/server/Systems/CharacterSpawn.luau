--!strict
-- LoadCharacterAsync fires CharacterAdded before it moves the avatar to
-- LobbySpawn. Only the caller knows when that last engine move is over.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local HubLayout = require(game:GetService("ReplicatedStorage").Shared.HubLayout)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Exhibit = require(script.Parent.Exhibit)
local Movement = require(script.Parent.Movement)

local SpawnAttempts = require(script.Parent.Parent.Logic.SpawnAttempts)
local CharacterSpawn = {}
local loading: { [Player]: boolean } = {}

local function loadAndPlace(player: Player): boolean
	player:LoadCharacterAsync()
	local character = player.Character
	if not character or player.Parent ~= Players then
		return false
	end
	local deadline = os.clock() + 10
	while not Exhibit.baseIndex(player) and os.clock() < deadline and player.Parent == Players do
		task.wait(0.05)
	end
	local root = character:WaitForChild("HumanoidRootPart", 5)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if
		player.Parent ~= Players
		or player.Character ~= character
		or not PlayerData.isLoaded(player)
		or not root
		or not root:IsA("BasePart")
		or not character:IsDescendantOf(Workspace)
		or not humanoid
		or humanoid.Health <= 0
	then
		return false
	end
	local index = Exhibit.baseIndex(player)
	local target = if index then HubLayout.base(index).spawn else HubLayout.CENTER_SPAWN
	character:PivotTo(target)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	player:SetAttribute("Location", "hub")
	Movement.apply(player)
	Movement.reset(player)
	if player:GetAttribute("HandoffAt") == nil then
		player:SetAttribute("HandoffAt", Workspace:GetServerTimeNow())
	end
	return true
end

function CharacterSpawn.busy(player: Player): boolean
	return loading[player] == true
end

function CharacterSpawn.load(player: Player): boolean
	if loading[player] or player.Parent ~= Players or not PlayerData.isLoaded(player) then
		return false
	end
	loading[player] = true
	local ok, placed = pcall(SpawnAttempts.run, function()
		return loadAndPlace(player)
	end, function()
		if player.Parent ~= Players or not PlayerData.isLoaded(player) then
			return false
		end
		local c = player.Character
		local h = if c then c:FindFirstChildOfClass("Humanoid") else nil
		return not c
			or not c:IsDescendantOf(Workspace)
			or not c:FindFirstChild("HumanoidRootPart")
			or not h
			or h.Health <= 0
	end, function(seconds)
		task.wait(seconds)
	end, function(message)
		warn(`[spawn] load failed for {player.UserId}: {message}`)
	end, function()
		-- All attempts failed and the same connected session still has no
		-- usable avatar. PlayerRemoving handles the regular session release.
		player:Kick("Your character could not be loaded. Please rejoin in a moment.")
	end)
	loading[player] = nil
	if not ok then
		warn(`[spawn] load failed for {player.UserId}: {placed}`)
		return false
	end
	return placed
end

return CharacterSpawn
