--!strict
-- Join loading cover (GAME_SPEC §8 Join cover, spec rev 131, JOIN-01). Owner 2026-12-06: "при заході в
-- гру таке. Виглядає некрасиво і треба поправити. Це буквально пару секунд, коли нічого ще не
-- прогрузилось" (blank sky, Coins "0", Home / Settings / Daily over the rail while joining).
--
-- Runs from ReplicatedFirst before anything else has replicated. On its first frame a full-screen frost
-- cover (the game's title in the display font and a small turning snowflake, no other text; the flake
-- stands still with Reduced Motion) replaces Roblox's default loading screen. It fades out over
-- JoinRules.FADE once the client bootstrap sets the LocalPlayer's `JoinReady` attribute (profile
-- snapshot, character, spawn area streamed, HUD laid out for the real frame; src/client/init.client), or
-- after JoinRules.TIMEOUT whatever happens. The rules live in ReplicatedFirst/JoinRules.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")

local JoinRules = require(ReplicatedFirst:WaitForChild("JoinRules"))

local player = Players.LocalPlayer
local started = 0
local C = JoinRules.colors

local function color(hex: string): Color3
	return Color3.fromHex(hex)
end

local gui = Instance.new("ScreenGui")
gui.Name = "JoinCover"
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None -- the whole screen, notch and top bar area included
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.ResetOnSpawn = false -- the character spawns under the cover
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = JoinRules.DISPLAY_ORDER

-- the sky: glacier blue deepening downwards; Active so presses under it do not reach the game
local back = Instance.new("Frame")
back.Name = "Back"
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = Color3.new(1, 1, 1)
back.BorderSizePixel = 0
back.Active = true
back.Parent = gui
local gradient = Instance.new("UIGradient")
gradient.Rotation = 90
gradient.Color = ColorSequence.new(color(C.top), color(C.bottom))
gradient.Parent = back

local title = Instance.new("TextLabel")
title.Name = "Title"
title.AnchorPoint = Vector2.new(0.5, 0)
title.BackgroundTransparency = 1
title.FontFace = Font.new(JoinRules.FONT)
title.Text = JoinRules.TITLE
title.TextColor3 = color(C.title)
title.TextXAlignment = Enum.TextXAlignment.Center
title.TextYAlignment = Enum.TextYAlignment.Center
title.Parent = back
local outline = Instance.new("UIStroke")
outline.Color = color(C.outline)
outline.Transparency = 0.25
outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
outline.Parent = title

-- the snowflake: every bar placed by its own centre and turned on its own (JoinRules.flake)
local flakeBox = Instance.new("Frame")
flakeBox.Name = "Flake"
flakeBox.AnchorPoint = Vector2.new(0.5, 0.5)
flakeBox.BackgroundTransparency = 1
flakeBox.Parent = back
local bars: { Frame } = {}
for i, _ in JoinRules.flake(0, 1) do
	local f = Instance.new("Frame")
	f.Name = `Bar{i}`
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color(if i == 16 then C.core else C.flake)
	f.ZIndex = if i == 16 then 3 else 2
	f.Parent = flakeBox
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(if i == 16 then 0.25 else 0.5, 0)
	corner.Parent = f
	bars[i] = f
end

-- the title and the flake show from the first frame the screen's size is known (the sky before it)
title.Visible = false
flakeBox.Visible = false

local flakeSize = 0
local drawn: number? = nil -- the angle and size last drawn (Reduced Motion: drawn once)
local drawnSize = 0
local function drawFlake(angle: number)
	if angle == drawn and flakeSize == drawnSize then
		return
	end
	drawn, drawnSize = angle, flakeSize
	for i, b in JoinRules.flake(angle, flakeSize) do
		local f = bars[i]
		f.Position = UDim2.new(0.5, b.x, 0.5, b.y)
		f.Size = UDim2.fromOffset(b.w, b.h)
		f.Rotation = b.rot
	end
end

local function relayout()
	local size = gui.AbsoluteSize
	if size.X < 2 or size.Y < 2 then
		return
	end
	local l = JoinRules.layout(size.X, size.Y)
	title.TextSize = l.titleSize
	title.Size = UDim2.new(1, -24, 0, l.titleHeight)
	title.Position = UDim2.new(0.5, 0, 0, l.top)
	outline.Thickness = math.max(2, l.titleSize / 14)
	flakeSize = l.flake
	flakeBox.Size = UDim2.fromOffset(l.flake, l.flake)
	flakeBox.Position = UDim2.new(0.5, 0, 0, l.flakeY)
	drawFlake(JoinRules.spin(os.clock() - started, GuiService.ReducedMotionEnabled))
	title.Visible = true
	flakeBox.Visible = true
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

local playerGui = player:WaitForChild("PlayerGui")
started = os.clock() -- waiting for PlayerGui is not part of the visible cover
gui.Parent = playerGui
relayout()
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- Lift: everything fades together; the presses go through from the fade's first frame.
local liftedAt: number? = nil
local spin: RBXScriptConnection? = nil
local function lift(reason: string)
	if liftedAt then
		return
	end
	liftedAt = os.clock()
	back.Active = false
	local elapsed = os.clock() - started
	player:SetAttribute(JoinRules.LIFTED_ATTRIBUTE, reason)
	print(`[JoinCover] lifted ({reason}) after {string.format("%.2f", elapsed)} s`)
end

local function signalled(): boolean
	return player:GetAttribute(JoinRules.ATTRIBUTE) == true
end

-- the ready signal lifts on the next Heartbeat through JoinRules.step (at least MIN_SHOW after the first frame)

spin = RunService.Heartbeat:Connect(function()
	local t = os.clock() - started
	if flakeSize > 0 then
		drawFlake(JoinRules.spin(t, GuiService.ReducedMotionEnabled))
	end
	-- A loaded frame may have started before the lift. Count only time since it,
	-- even when the previous Heartbeat took longer than the whole fade.
	local at = liftedAt
	if at then
		local alpha = JoinRules.fade(os.clock() - at)
		back.BackgroundTransparency = alpha
		title.TextTransparency = alpha
		outline.Transparency = 0.25 + 0.75 * alpha
		for _, f in bars do
			f.BackgroundTransparency = alpha
		end
		if alpha >= 1 then
			local c = spin
			if c then
				c:Disconnect()
			end
			gui:Destroy()
		end
	else
		local s = JoinRules.step(signalled(), t)
		if s ~= "wait" then
			lift(s)
		end
	end
end)
