--!strict
-- Gamepad glyph hints and menu discoverability (GAME_SPEC §8 Input map, rev 120; PAD-02). The rules are
-- Logic/PadHints (pure, tests/PadHints.spec); this controller draws them and wires the presses.
--
-- Glyphs (UI/PadGlyph: the pad's own button art), only while UserInputService.PreferredInput is Gamepad:
-- * ButtonY in the first rail button's top-left corner (idle, rail shown, no panel, nothing selected).
-- * ButtonB at the EXIT button's left end in Thaw focus (a UIPadding moves the word right of it), and on
--   the panel card's Close button in place of its X while a panel is open.
-- * ButtonR2 + ButtonA beside the gamepad cursor (PlayerGui.BeamCursor.Cursor, BeamController.init) in
--   Thaw focus while Thaw is not held; parented to the cursor dot, so it shows only with it, and kept
--   inside the screen margin (the TV-safe share on a TV) by flipping to the dot's left.
-- * L1 / R1 on the power mode control: Controllers/PowerController (PowerLayout.glyphs + PadGlyph).
--
-- Menu presses: ButtonY stays the Menu action (HudController.selectRail toggles). The D-pad and L1 / R1
-- (Config/InputMap.MENU_OPEN) are watched, never bound, so Roblox's selection navigation keeps them: a
-- press that began and ends in idle with nothing selected and no panel open puts the selection on the
-- first rail button (on release, so Roblox does not also move it on the same press). In Thaw focus L1 /
-- R1 stay the power steps. The Exit press (B) with the selection on the HUD and no panel open only takes
-- the selection off (HudController.claimExit, registered after the other views' claims).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PadHints = require(Shared.Logic.PadHints)
local UiText = require(Shared.Config.UiText)
local PadGlyph = require(script.Parent.Parent.UI.PadGlyph)
local HudController = require(script.Parent.HudController)
local InputController = require(script.Parent.InputController)

local PadHintsController = {}
-- after the HUD (5), the beam's cursor (40), the tool cluster (45) and every view that claims the Exit
-- press before it (Huddles 32, the reveal card 50: claims run in registration order, each in start)
PadHintsController.order = 60

local player = Players.LocalPlayer

type Made = { plate: Frame, key: Enum.KeyCode }
local made: { Made } = {} -- every glyph drawn here (the art is re-read when another pad connects)
local menuGlyph: Frame = nil :: any
local exitGlyph: Frame = nil :: any
local closeGlyph: Frame = nil :: any
local thawPair: Frame = nil :: any
local thawR2: Frame = nil :: any
local thawA: Frame = nil :: any
local exitPad: UIPadding? = nil
local cursorDot: GuiObject? = nil
local cursorScreen: ScreenGui? = nil -- the dot's ScreenGui (BeamCursor), found once
local watched: { [Instance]: boolean } = {}
local thawHeld = false
local armed: { [string]: boolean? } = {} -- menu-open keys pressed while they could open the rail

local function glyph(key: Enum.KeyCode, name: string): Frame
	local plate = PadGlyph.new(key, name)
	plate.Visible = false
	table.insert(made, { plate = plate, key = key })
	return plate
end

local function railButton(): GuiButton?
	return HudController.buttons()[UiText.RAIL_ORDER[1]]
end

local function railShown(): boolean
	local b = railButton()
	local rail = if b then b.Parent else nil
	return b ~= nil and b.Visible and rail ~= nil and rail:IsA("GuiObject") and rail.Visible
end

local function state(): PadHints.State
	local dot = cursorDot
	return {
		input = PadHints.input(UserInputService.PreferredInput.Name),
		mode = HudController.mode(),
		panel = HudController.isOpen() ~= nil,
		selected = GuiService.SelectedObject ~= nil,
		railShown = railShown(),
		thawHeld = thawHeld,
		cursor = dot ~= nil and dot.Visible,
	}
end

-- The Roblox emotes menu counts as a Roblox menu: a D-pad press there is its own.
local function emotesOpen(): boolean
	local ok, open = pcall(function(): any
		return GuiService:GetEmotesMenuOpen()
	end)
	return ok and open == true
end

local function press(key: string): PadHints.Press
	return {
		key = key,
		mode = HudController.mode(),
		panel = HudController.isOpen() ~= nil,
		selected = GuiService.SelectedObject ~= nil,
		typing = UserInputService:GetFocusedTextBox() ~= nil,
		robloxMenu = GuiService.MenuIsOpen or emotesOpen(),
		railShown = railShown(),
	}
end

-- The pair's two glyphs side by side in its box (their widths follow the art).
local function layoutPair()
	local w1, w2 = PadGlyph.width(thawR2), PadGlyph.width(thawA)
	local w, h = PadHints.pairSize(w1, w2)
	thawPair.Size = UDim2.fromOffset(w, h)
	thawR2.Position = UDim2.fromOffset(0, 0)
	thawA.Position = UDim2.fromOffset(w1 + PadHints.PAIR_GAP, 0)
end

-- Places the pair beside the cursor dot (its parent), inside the screen margin.
local function placePair()
	local dot = cursorDot
	if not dot or not thawPair.Visible then
		return
	end
	local screen = cursorScreen
	if not screen then
		return
	end
	local view = screen.AbsoluteSize
	local at, size = dot.AbsolutePosition - screen.AbsolutePosition, dot.AbsoluteSize
	local pw, ph = thawPair.Size.X.Offset, thawPair.Size.Y.Offset
	local margin = PadHints.margin(view.X, view.Y, GuiService.ViewportDisplaySize == Enum.DisplaySize.Large)
	local r = PadHints.thawRect(at.X + size.X / 2, at.Y + size.Y / 2, size.X, pw, ph, view.X, view.Y, margin)
	thawPair.Position = UDim2.fromOffset(r.x - at.X, r.y - at.Y)
end

local function watchVisible(obj: Instance?, fn: () -> ())
	if obj and obj:IsA("GuiObject") and not watched[obj] then
		watched[obj] = true
		obj:GetPropertyChangedSignal("Visible"):Connect(fn)
	end
end

local refresh: () -> ()

refresh = function()
	local s = PadHints.shown(state())
	-- Y: the first rail button's top-left corner
	local first = railButton()
	if first then
		if menuGlyph.Parent ~= first then
			menuGlyph.Parent = first
			watchVisible(first.Parent, refresh)
		end
		local r = PadHints.corner(0, 0, PadGlyph.width(menuGlyph))
		menuGlyph.Position = UDim2.fromOffset(r.x, r.y)
	end
	menuGlyph.Visible = s.menu and first ~= nil
	-- B: EXIT's left end; the word moves right of it while it shows
	local exit = HudController.buttons().Exit
	if exit then
		if exitGlyph.Parent ~= exit then
			exitGlyph.Parent = exit
			local pad = Instance.new("UIPadding")
			pad.Name = "PadHintPadding"
			pad.Parent = exit
			exitPad = pad
		end
		local _, padLeft = PadHints.exitGlyph(0, 0, PadGlyph.width(exitGlyph))
		local on = s.exit
		exitGlyph.Visible = on
		-- the UIPadding moves the glyph too: offset it back to EXIT_INSET from the button's edge
		exitGlyph.AnchorPoint = Vector2.new(0, 0.5)
		exitGlyph.Position = UDim2.new(0, PadHints.EXIT_INSET - padLeft, 0.5, 0)
		if exitPad then
			exitPad.PaddingLeft = UDim.new(0, if on then padLeft else 0)
		end
	end
	-- B: the panel card's Close button shows the B art in place of its X while the pad is the input
	local close = HudController.cardClose()
	if close then
		if closeGlyph.Parent ~= close then
			closeGlyph.Parent = close
			closeGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
			closeGlyph.Position = UDim2.fromScale(0.5, 0.5)
		end
		local icon = close:FindFirstChild("Icon")
		if icon and icon:IsA("GuiObject") then
			icon.Visible = not s.close
		end
	end
	closeGlyph.Visible = s.close and close ~= nil
	-- R2 + A: beside the gamepad cursor while Thaw is not held
	thawPair.Visible = s.thaw and cursorDot ~= nil
	placePair()
end

-- Another pad (Xbox / PlayStation art) or the first pad input: re-read every glyph's art.
local function refreshArt()
	for _, m in made do
		PadGlyph.refresh(m.plate, m.key)
	end
	layoutPair()
	refresh()
end

local function bindCursor(dot: GuiObject)
	cursorDot = dot
	cursorScreen = dot:FindFirstAncestorWhichIsA("ScreenGui")
	thawPair.Parent = dot
	dot:GetPropertyChangedSignal("Visible"):Connect(refresh)
	dot:GetPropertyChangedSignal("AbsolutePosition"):Connect(placePair)
	refresh()
end

function PadHintsController.init()
	menuGlyph = glyph(Enum.KeyCode.ButtonY, "PadMenu")
	exitGlyph = glyph(Enum.KeyCode.ButtonB, "PadExit")
	closeGlyph = glyph(Enum.KeyCode.ButtonB, "PadClose")
	thawR2 = glyph(Enum.KeyCode.ButtonR2, "PadThawR2")
	thawA = glyph(Enum.KeyCode.ButtonA, "PadThawA")
	thawR2.Visible, thawA.Visible = true, true
	thawPair = Instance.new("Frame")
	thawPair.Name = "PadThaw"
	thawPair.BackgroundTransparency = 1
	thawPair.BorderSizePixel = 0
	thawPair.Active = false
	thawPair.Visible = false
	thawPair.ZIndex = 6
	thawR2.Parent = thawPair
	thawA.Parent = thawPair
	layoutPair()

	-- the beam's cursor dot (BeamController.init runs first, order 40)
	task.spawn(function()
		local gui = player:WaitForChild("PlayerGui"):WaitForChild("BeamCursor", 30)
		local dot = if gui then gui:WaitForChild("Cursor", 10) else nil
		if dot and dot:IsA("GuiObject") then
			bindCursor(dot)
		else
			warn("[PadHints] no beam cursor: the R2 / A pair stays hidden")
		end
	end)

	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			refreshArt()
		else
			refresh()
		end
	end)
	UserInputService.GamepadConnected:Connect(refreshArt)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(refresh)
	GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(placePair)
	HudController.onMode(function()
		thawHeld = false -- A's Focus context goes off with focus: its release may never come
		task.defer(refresh)
	end)
	HudController.onOpen(function()
		task.defer(refresh)
	end)
	HudController.onClose(function()
		task.defer(refresh) -- close listeners run before the panel is marked closed
	end)

	InputController.on("Thaw", function()
		thawHeld = true
		refresh()
	end)
	InputController.onReleased("Thaw", function()
		thawHeld = false
		refresh()
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		thawHeld = false
		refresh()
	end)

	-- D-pad, L1, R1: armed on the press, the rail selected on the release (PadHints.opensRail)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType.Name:sub(1, 7) ~= "Gamepad" then
			return
		end
		local key = input.KeyCode.Name
		if PadHints.isMenuKey(key) then
			armed[key] = if PadHints.opensRail(press(key)) then true else nil
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local key = input.KeyCode.Name
		if armed[key] then
			armed[key] = nil
			if PadHints.opensRail(press(key)) then
				HudController.selectRail(true)
			end
		end
	end)

	-- Studio checks (docs/notes/PAD-HINTS.md): the hint state and what is drawn
	if RunService:IsStudio() then
		local qa = Instance.new("BindableFunction")
		qa.Name = "PadQA"
		qa.OnInvoke = function(cmd: string): any
			if cmd == "state" then
				local s = state()
				local selected = GuiService.SelectedObject
				return {
					input = s.input,
					mode = s.mode,
					panel = s.panel,
					selected = if selected then selected:GetFullName() else nil,
					shown = PadHints.shown(s),
					drawn = {
						menu = menuGlyph.Visible,
						exit = exitGlyph.Visible,
						close = closeGlyph.Visible,
						thaw = thawPair.Visible,
					},
					art = PadGlyph.width(menuGlyph),
				}
			elseif cmd == "open" then
				HudController.selectRail(true)
			end
			return true
		end
		qa.Parent = player:WaitForChild("PlayerGui"):WaitForChild("Hud") -- the HUD gui survives respawns
	end

	task.defer(refresh)
end

function PadHintsController.start(_snapshot: { [string]: any })
	-- B (Exit) with the selection on the HUD and no panel open: the selection comes off the HUD. Claims
	-- run in registration order; the views over the HUD (the reveal card, Huddles) register theirs in
	-- their start, which runs before this one (order), so they keep B first.
	HudController.claimExit(function(): boolean
		local panel = HudController.isOpen() ~= nil
		if PadHints.backsOut(HudController.mode(), panel, HudController.onHud(GuiService.SelectedObject)) then
			GuiService.SelectedObject = nil
			return true
		end
		return false
	end)
end

return PadHintsController
