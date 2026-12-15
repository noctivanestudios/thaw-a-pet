--!strict
-- This registry lives solely in the game server. No catalogue IDs or grant
-- flags in profiles, player attributes, global content tables or shared code.
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local Staff = require(script.Parent.StaffAccess)
local Kill = require(script.Parent.KillSwitch)
local Avatar = require(script.Parent.AvatarFollower)
local Effects = require(script.Parent.Parent.Data.CompanionEffects)
local Sync = require(script.Parent.Sync)
local Private = {}

type Definition = {
	title: string,
	summary: string,
	effect: Effects.Effect,
	driver: typeof(Avatar),
}
local definitions: { Definition } = {
	{ title = "Avatar of Heartwood", summary = "Server | Thaw x1.5", effect = Effects.heartwood, driver = Avatar },
}
type Session = { folder: Folder, entries: { [string]: Definition }, removed: RBXScriptConnection }
local sessions: { [Player]: Session } = {}

local function eligible(player: Player): boolean
	return player.Parent == Players and Staff.role(player.UserId) == "Owner" and not Kill.isOn("staffInGame")
end

local function clear(player: Player)
	local old = sessions[player]
	if old then
		sessions[player] = nil
		old.removed:Disconnect()
		old.folder:Destroy()
	end
end

local function refresh(player: Player)
	if not eligible(player) then
		clear(player)
		return
	end
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if not gui then
		return
	end
	local old = sessions[player]
	if old and old.folder.Parent == gui then
		for token, entry in old.entries do
			local preview = old.folder:FindFirstChild(token)
			if preview then
				preview:SetAttribute("Active", entry.driver.isFollowing(player))
			end
		end
		return
	end
	clear(player)
	local folder = Instance.new("Folder")
	folder.Name = "PrivateCards"
	local entries: { [string]: Definition } = {}
	for _, entry in definitions do
		local model = entry.driver.preview(player)
		if not model then
			continue
		end
		local token = Http:GenerateGUID(false)
		model.Name = token
		model:SetAttribute("Title", entry.title)
		model:SetAttribute("Detail", entry.summary)
		model:SetAttribute("Active", entry.driver.isFollowing(player))
		model.Parent = folder
		entries[token] = entry
	end
	if not next(entries) then
		folder:Destroy()
		return
	end
	-- ResetOnSpawn can clear the GUI after CharacterAdded. Replace the
	-- lost card with a fresh session handle, never reuse the old one.
	local removed = gui.ChildRemoved:Connect(function(child)
		if child == folder and sessions[player] and sessions[player].folder == folder then
			clear(player)
			task.defer(refresh, player)
		end
	end)
	sessions[player] = { folder = folder, entries = entries, removed = removed }
	folder.Parent = gui
end

function Private.toggle(player: Player, token: string): (boolean, string?)
	local session = sessions[player]
	local entry = if session then session.entries[token] else nil
	if
		not session
		or not entry
		or not eligible(player)
		or session.folder.Parent ~= player:FindFirstChildOfClass("PlayerGui")
	then
		return false, "unavailable"
	end
	for _, other in definitions do
		if other ~= entry and other.driver.active() then
			return false, "unavailable"
		end
	end
	return entry.driver.toggle(player)
end

local function sync()
	local effect: Effects.Effect? = nil
	for _, entry in definitions do
		if entry.driver.active() then
			effect = entry.effect
			break
		end
	end
	if Effects.select(effect) then
		Sync.markAllDirty()
	end
	for _, player in Players:GetPlayers() do
		refresh(player)
	end
end

local function joined(player: Player)
	if Staff.role(player.UserId) ~= "Owner" then
		return
	end
	player.CharacterAdded:Connect(function()
		task.defer(refresh, player)
	end)
	player.ChildAdded:Connect(function(child)
		if child:IsA("PlayerGui") then
			task.defer(refresh, player)
		end
	end)
	refresh(player)
end

function Private.start()
	Sync.addProvider(function(_player: Player, state: { [string]: any })
		Effects.publish(state)
	end)
	for _, entry in definitions do
		entry.driver.changed(sync)
	end
	Players.PlayerRemoving:Connect(clear)
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	Kill.onChanged(function(id)
		if id == "staffInGame" then
			sync()
		end
	end)
end
return Private
