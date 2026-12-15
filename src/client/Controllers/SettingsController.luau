--!strict
-- Settings panel (GAME_SPEC §8, CORE-11): Music, SFX and menu-sound volume in 10 % steps with
-- minus / plus buttons, Low effects and Trade requests (rev 11) On / Off. Every change goes to the
-- server (SettingSet), which validates and saves it; the panel shows the saved value once the next
-- state arrives. Volume changes are heard at once through AudioController.preview.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Kit = require(script.Parent.Parent.UI.Kit)
local AudioController = require(script.Parent.AudioController)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local SettingsController = {}
SettingsController.order = 20

local P = Theme.palette
local ROW = 48
local GAP = 12
local SEND_DELAY = 0.25

local VOLUMES = { "music", "sfx", "ui" }
local TOGGLES = { "lowFx", "cameraShake", "tradeRequests" }
table.insert(TOGGLES, "helpers") -- ZON-07 (R31): Helpers on my blocks

-- What the panel shows: the player's latest choice until the server state catches up.
local local_: { [string]: any } = {}
local pending: { [string]: number } = {}
local refreshers: { () -> () } = {}

local function saved(key: string): any
	local settings = ProfileController.state.settings
	return if type(settings) == "table" then settings[key] else nil
end

local function current(key: string): any
	local v = local_[key]
	if v == nil then
		v = saved(key)
	end
	return v
end

local function refreshAll()
	for _, fn in refreshers do
		fn()
	end
end

local function send(key: string, value: any, now: boolean?)
	local_[key] = value
	if now then
		pending[key] = nil
		Net.event("SettingSet"):FireServer(key, value)
		refreshAll()
		return
	end
	local stamp = os.clock()
	pending[key] = stamp
	task.delay(SEND_DELAY, function()
		if pending[key] ~= stamp then
			return -- a newer change replaced this one
		end
		pending[key] = nil
		Net.event("SettingSet"):FireServer(key, value)
	end)
	refreshAll()
end

local function row(body: Instance, order: number, labelText: string): Frame
	local r = Kit.new("Frame", {
		Name = labelText,
		Size = UDim2.new(1, -8, 0, ROW),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = body,
	})
	Kit.label({
		Name = "Label",
		Size = UDim2.fromScale(0.42, 1),
		TextSize = Theme.size.textBody,
		Text = labelText,
		Parent = r,
	})
	return r
end

local function volumeRow(body: Instance, order: number, key: string)
	local r = row(body, order, UiText.settings[key])
	r.Name = key
	local controls = Kit.new("Frame", {
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.58, 1),
		BackgroundTransparency = 1,
		Parent = r,
	})
	local minus = Kit.textButton("Minus", "-", ROW, ROW, P.panelLight)
	minus.FontFace = Theme.font.display
	minus.TextSize = 26
	minus.Parent = controls
	local plus = Kit.textButton("Plus", "+", ROW, ROW, P.panelLight)
	plus.FontFace = Theme.font.display
	plus.TextSize = 26
	plus.AnchorPoint = Vector2.new(1, 0)
	plus.Position = UDim2.fromScale(1, 0)
	plus.Parent = controls
	local bar = Kit.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, ROW + GAP, 0.5, 0),
		Size = UDim2.new(1, -2 * (ROW + GAP) - 60, 0, 10),
		BackgroundColor3 = P.panelLight,
		Parent = controls,
	})
	Kit.corner(bar, UDim.new(0.5, 0))
	local fill = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = P.frost,
		Parent = bar,
	})
	Kit.corner(fill, UDim.new(0.5, 0))
	local value = Kit.label({
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(ROW + GAP), 0, 0),
		Size = UDim2.new(0, 56, 1, 0),
		TextSize = Theme.size.textMin,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = controls,
	})
	local function refresh()
		local v = current(key)
		if type(v) ~= "number" then
			return
		end
		fill.Size = UDim2.fromScale(v, 1)
		value.Text = `{math.round(v * 100)}%`
		minus.AutoButtonColor = false
		minus.BackgroundColor3 = if v <= 0 then P.buttonDisabled else P.panelLight
		plus.BackgroundColor3 = if v >= 1 then P.buttonDisabled else P.panelLight
	end
	table.insert(refreshers, refresh)
	local function step(d: number)
		local v = current(key)
		if type(v) ~= "number" then
			return
		end
		local nextValue = math.clamp(math.round(v * 10 + d) / 10, 0, 1)
		if nextValue ~= v then
			AudioController.preview(key, nextValue)
			send(key, nextValue)
		end
	end
	minus.Activated:Connect(function()
		step(-1)
	end)
	plus.Activated:Connect(function()
		step(1)
	end)
	refresh()
end

local function toggleRow(body: Instance, order: number, key: string)
	local r = row(body, order, UiText.settings[key])
	r.Name = key
	local button = Kit.textButton("Toggle", "", 112, ROW)
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.fromScale(1, 0)
	button.Parent = r
	local function refresh()
		local on = current(key) == true
		button.Text = if on then UiText.settings.on else UiText.settings.off
		button.BackgroundColor3 = if on then P.good else P.buttonDisabled
	end
	table.insert(refreshers, refresh)
	button.Activated:Connect(function()
		send(key, not (current(key) == true), true)
	end)
	refresh()
end

local function build(body: ScrollingFrame)
	Kit.new("UIListLayout", {
		Padding = UDim.new(0, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = body,
	})
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 4), Parent = body })
	for i, key in VOLUMES do
		volumeRow(body, i, key)
	end
	for i, key in TOGGLES do
		toggleRow(body, #VOLUMES + i, key)
	end
end

function SettingsController.init()
	HudController.registerPanel("Settings", build)
end

function SettingsController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what ~= "state" then
			return
		end
		-- the server's value wins once nothing is waiting to be sent
		for key in local_ do
			if pending[key] == nil and saved(key) == local_[key] then
				local_[key] = nil
			end
		end
		refreshAll()
	end)
end

-- For checks: the value the panel shows for a key.
function SettingsController.shown(key: string): any
	return current(key)
end

return SettingsController
