--!strict
-- Shows the player which pen is theirs: a "YOUR PEN" label above their own base, seen only by them.
-- The server assigns the base (player attribute BaseIndex) and writes owner names on the nameplates;
-- this controller is cosmetic. The anchor is a local part at a HubLayout position, so streaming
-- never removes the label.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)

local GuideLogic = require(ReplicatedStorage.Shared.Logic.GuideLogic)
local ProfileController = require(script.Parent.ProfileController)

local BaseController = {}
BaseController.order = 10

local player = Players.LocalPlayer
local anchor: Part? = nil
local hint: BillboardGui? = nil

local function refresh()
	if hint then
		hint.Enabled = GuideLogic.showPen(ProfileController.state.stats)
	end
end

local function clear()
	if anchor then
		anchor:Destroy()
		anchor = nil
		hint = nil
	end
end

local function show(index: any)
	clear()
	if type(index) ~= "number" or index < 1 or index > HubLayout.BASE_COUNT then
		return
	end
	local layout = HubLayout.base(index)
	local part = Instance.new("Part")
	part.Name = "YourPenAnchor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.CFrame = layout.cframe * CFrame.new(0, 19, 2)

	local gui = Instance.new("BillboardGui")
	gui.Name = "YourPen"
	gui.Size = UDim2.fromOffset(220, 64)
	-- not AlwaysOnTop: it hangs 19 studs up, so walls rarely hide it, and Studio screen captures
	-- (our visual QA) do not draw AlwaysOnTop billboards at all (LESSONS 2026-12-03)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 320
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Theme.palette.panel
	label.BackgroundTransparency = 0.15
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.font.display
	label.Text = UiText.yourPen
	label.TextSize = 30
	label.TextColor3 = Theme.palette.coins
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.size.corner)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = Theme.size.stroke
	stroke.Color = Theme.palette.stroke
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	hint = gui
	refresh()
	gui.Parent = part
	part.Parent = Workspace
	anchor = part
end

function BaseController.init()
	ProfileController.onChanged(function(what)
		if what == "state" then
			refresh()
		end
	end)
	player:GetAttributeChangedSignal("BaseIndex"):Connect(function()
		show(player:GetAttribute("BaseIndex"))
	end)
end

function BaseController.start(_snapshot: { [string]: any })
	show(player:GetAttribute("BaseIndex"))
end

return BaseController
