--!strict
-- Titles on the client (GAME_SPEC R23, §4 Titles; TTL-01). The server owns every title
-- (Systems/Titles); this controller only shows them.
-- * Rev 111 (STY-01): the Collection card's Titles tab is the Style wardrobe's Titles part
--   (StyleController: earned titles with Wear / Take off).
-- * "Title unlocked: Name" toast on the server's "title" Notify (sent once per grant, never on a
--   rejoin).
-- * Overhead tag on every character whose player wears a title (Player attribute `Title`): name and
--   title in the rarity colour, 60 studs max, rebuilt on respawn and when the head streams back in;
--   the engine's own name is hidden while the tag shows.
-- * Chat prefix: "[Title]" in the rarity colour before the speaker's name (TextChatService
--   OnIncomingMessage; the title name is rich-text escaped). This is the only OnIncomingMessage
--   callback in the game: a later chat feature must extend this one, not replace it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Titles = require(ReplicatedStorage.Shared.Config.Titles)
local TitleLogic = require(ReplicatedStorage.Shared.Logic.TitleLogic)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)

local TitleController = {}
TitleController.order = 31

local P = Theme.palette
local T = UiText.titles
local TAG_MAX_DISTANCE = 60 -- studs (§4 Titles)
local TAG_SIZE = UDim2.fromScale(8, 1.7) -- studs: neighbours' tags stay apart, readable up close
local TAG_OFFSET = Vector3.new(0, 2.3, 0)
local ATTRIBUTE = "Title"

-- Overhead tags ------------------------------------------------------------------------------------

local tagConns: { [Player]: { RBXScriptConnection } } = {} -- attribute and CharacterAdded
local charConns: { [Player]: RBXScriptConnection } = {} -- the current character's ChildAdded
-- humanoids whose default name display the tag turned off (weak: a removed character drops out)
local hidName: { [Humanoid]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function tagLine(parent: Instance, name: string, y: number, h: number, font: Font): TextLabel
	return Kit.new("TextLabel", {
		Name = name,
		Position = UDim2.fromScale(0, y),
		Size = UDim2.fromScale(1, h),
		BackgroundTransparency = 1,
		FontFace = font,
		TextScaled = true,
		TextColor3 = P.text,
		TextStrokeColor3 = P.stroke,
		TextStrokeTransparency = 0.2,
		RichText = false,
		Parent = parent,
	})
end

-- Builds (or removes) the tag over `player`'s character from their Title attribute.
local function updateTag(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local head = character:FindFirstChild("Head")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local old = if head then head:FindFirstChild("TitleTag") else nil
	if old then
		old:Destroy()
	end
	local id = player:GetAttribute(ATTRIBUTE)
	local t = if type(id) == "string" then Titles.byId[id] else nil
	if not t or not head or not head:IsA("BasePart") then
		-- give the default name back only where the tag took it away
		if humanoid and hidName[humanoid] then
			hidName[humanoid] = nil
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		end
		return
	end
	local gui = Kit.new("BillboardGui", {
		Name = "TitleTag",
		Size = TAG_SIZE,
		StudsOffsetWorldSpace = TAG_OFFSET,
		MaxDistance = TAG_MAX_DISTANCE,
		LightInfluence = 0,
		AlwaysOnTop = false,
		Adornee = head,
	})
	local nameLine = tagLine(gui, "PlayerName", 0, 0.54, Theme.font.display)
	nameLine.Text = player.DisplayName
	local titleLine = tagLine(gui, "Title", 0.56, 0.44, Theme.font.bodyBold)
	titleLine.Text = t.name
	titleLine.TextColor3 = TitleLogic.color(t)
	gui.Parent = head
	if humanoid then
		hidName[humanoid] = true
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- the tag carries the name
	end
end

-- One watcher per character: the head and humanoid may arrive after the model (and the head again
-- after streaming out and back in); the previous character's watcher is dropped on respawn.
local function watchCharacter(player: Player, character: Model)
	local old = charConns[player]
	if old then
		old:Disconnect()
	end
	charConns[player] = character.ChildAdded:Connect(function(child)
		if (child.Name == "Head" or child:IsA("Humanoid")) and player.Character == character then
			updateTag(player)
		end
	end)
	updateTag(player)
end

local function watchPlayer(player: Player)
	if tagConns[player] then
		return
	end
	tagConns[player] = {
		player:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
			updateTag(player)
		end),
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end),
	}
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

local function unwatchPlayer(player: Player)
	local conns: { RBXScriptConnection } = tagConns[player] or {}
	for _, c in conns do
		c:Disconnect()
	end
	tagConns[player] = nil
	local c = charConns[player]
	if c then
		c:Disconnect()
	end
	charConns[player] = nil
end

-- Chat ---------------------------------------------------------------------------------------------

local function onIncomingMessage(message: TextChatMessage): TextChatMessageProperties?
	local source = message.TextSource
	local speaker = if source then Players:GetPlayerByUserId(source.UserId) else nil
	if not speaker then
		return nil
	end
	local prefix = TitleLogic.chatPrefix(speaker:GetAttribute(ATTRIBUTE), message.PrefixText)
	if not prefix then
		return nil
	end
	local props = Instance.new("TextChatMessageProperties")
	props.PrefixText = prefix
	return props
end

-- Lifecycle ----------------------------------------------------------------------------------------

function TitleController.init()
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if kind ~= "title" or type(payload) ~= "table" or type(payload.ids) ~= "table" then
			return
		end
		local names: { string } = {}
		for _, id in payload.ids do
			local t = if type(id) == "string" then Titles.byId[id] else nil
			if t then
				table.insert(names, t.name)
			end
		end
		if #names == 1 then
			HudController.toast(string.format(T.unlocked, names[1]), "good")
		elseif #names > 1 then
			HudController.toast(string.format(T.unlockedMany, #names), "good")
		end
	end)
end

function TitleController.start(_snapshot: { [string]: any })
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(unwatchPlayer)
	TextChatService.OnIncomingMessage = onIncomingMessage
end

return TitleController
