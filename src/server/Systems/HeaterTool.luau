--!strict
-- The held heater (GAME_SPEC §4 Upgrades, UPG-01-AC3): the server puts a Tool built from the player's
-- heater tier (shared/HeaterModels) in the character's right hand on every spawn and after every
-- heater purchase, so every player sees it. The Tool cannot be dropped, never activates on clicks
-- (the beam has its own input) and goes straight back to the hand if anything unequips it. Clients
-- hide the backpack hotbar (Controllers/UpgradesController): the heater is the only Tool.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeaterModels = require(ReplicatedStorage.Shared.HeaterModels)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)

local HeaterTool = {}

HeaterTool.NAME = "Heater"
HeaterTool.WAIT = 5 -- seconds to wait for the Humanoid and the hand of a new character
HeaterTool.RESEATS = 5 -- times a grip weld is put back on the attachment after something moves it

local function tierOf(player: Player): number
	local profile = PlayerData.get(player)
	return if profile then profile.heater else 1
end

-- Every heater Tool the character holds or the backpack keeps, the held one first.
local function heaters(player: Player): { Tool }
	local holders: { Instance } = {}
	if player.Character then
		table.insert(holders, player.Character)
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		table.insert(holders, backpack)
	end
	local list: { Tool } = {}
	for _, holder in holders do
		for _, child in holder:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("HeaterTier") ~= nil then
				table.insert(list, child)
			end
		end
	end
	return list
end

-- The heater Tool the character holds (or the backpack keeps), if any.
function HeaterTool.find(player: Player): Tool?
	return heaters(player)[1]
end

local function hand(character: Model): BasePart?
	local h = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if h and h:IsA("BasePart") then h else nil
end

-- Puts the heater's grip weld on the hand's RightGripAttachment, the point HeaterModels fits the grip
-- post and the guard to. Seen in Studio 2026-12-04: a heater equipped at spawn often got a legacy
-- weld offset C0 (0, -0.2, 0) instead, 0.12 studs sideways and 0.14 back in the owner's mesh hand,
-- which showed the post below the fingers and left the guard in front of them. Returns true when the
-- weld sits on the attachment (false without a weld or an attachment, e.g. an R6 arm).
function HeaterTool.seat(character: Model, tool: Tool): boolean
	local h = hand(character)
	local handle = tool:FindFirstChild("Handle")
	local att = h and h:FindFirstChild("RightGripAttachment")
	if not h or not handle or not att or not att:IsA("Attachment") then
		return false
	end
	for _, child in h:GetChildren() do
		if child:IsA("Weld") and child.Name == "RightGrip" and child.Part1 == handle then
			if child.C0 ~= att.CFrame then
				child.C0 = att.CFrame
			end
			return true
		end
	end
	return false
end

-- Seats every grip weld the character gets while it holds the heater (the weld appears a moment
-- after the Tool is parented, and again after each re-equip); a weld moved again is put back a few
-- times at most, so this never fights the engine in a loop.
local function watchGrip(player: Player, character: Model)
	local function seatNow()
		local tool = HeaterTool.find(player)
		if tool and tool.Parent == character then
			HeaterTool.seat(character, tool)
		end
	end
	character.DescendantAdded:Connect(function(d)
		if d.Name ~= "RightGrip" or not d:IsA("Weld") then
			return
		end
		task.defer(seatNow)
		local left = HeaterTool.RESEATS
		local conn
		conn = d:GetPropertyChangedSignal("C0"):Connect(function()
			left -= 1
			if left < 0 then
				conn:Disconnect()
				return
			end
			task.defer(seatNow)
		end)
	end)
end

-- Builds the Tool for a tier (not parented).
function HeaterTool.make(tier: number): Tool
	local tool = Instance.new("Tool")
	tool.Name = HeaterTool.NAME
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true
	tool.RequiresHandle = true
	HeaterModels.build(tier, tool)
	tool.ToolTip = tool:GetAttribute("HeaterName") :: string? or HeaterTool.NAME
	return tool
end

-- Puts the heater of the player's current tier in the character's hand, replacing an older one.
-- Returns the Tool, or nil when there is no living character with a hand.
function HeaterTool.equip(player: Player): Tool?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or not hand(character) then
		return nil
	end
	local tier = tierOf(player)
	local all = heaters(player)
	local old = all[1]
	local keep = old and old:GetAttribute("HeaterTier") == tier and old.Parent == character
	for i, extra in all do
		if i > 1 or not keep then
			extra:Destroy() -- an older tier, or a stray second heater
		end
	end
	if keep then
		return old
	end
	local tool = HeaterTool.make(tier)
	-- anything that unequips the heater (a script, a hotkey) puts it straight back in the hand. Only
	-- from the Backpack: a heater left in an old character after a respawn must not move into the new
	-- one, where it and the new heater unequipped each other in a loop (Studio 2026-12-04: "Maximum
	-- event re-entrancy depth exceeded", and a second heater left in the Backpack).
	tool.Unequipped:Connect(function()
		task.defer(function()
			local c = player.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			local backpack = player:FindFirstChildOfClass("Backpack")
			if backpack and tool.Parent == backpack and c and h and h.Health > 0 then
				h:EquipTool(tool)
			end
		end)
	end)
	tool.Parent = character -- a Tool parented to the character is equipped
	HeaterTool.seat(character, tool) -- if the weld is already there; watchGrip seats a later one
	return tool
end

local function onCharacter(player: Player, character: Model)
	watchGrip(player, character)
	task.spawn(function()
		local deadline = os.clock() + HeaterTool.WAIT
		while
			player.Character == character
			and (not character:FindFirstChildOfClass("Humanoid") or not hand(character))
			and os.clock() < deadline
		do
			task.wait(0.1)
		end
		if player.Character == character then
			HeaterTool.equip(player)
		end
	end)
end

function HeaterTool.start()
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	Players.PlayerAdded:Connect(hook)
	-- a profile that loads after the character spawned: show its real tier
	PlayerData.onLoaded(function(player: Player)
		HeaterTool.equip(player)
	end)
end

return HeaterTool
