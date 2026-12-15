--!strict
-- The Pets panel's rename step (GAME_SPEC rev 50): a title, the name box, Cancel and Save, and a hint
-- line, covering the panel body like the release / evolve confirm step. Rects come from the pure
-- Logic/RenameLayout (tests/Rename.spec pins them on the HUD device frames, with a phone keyboard up).
--
-- * Typing: the box keeps its text on focus, holds at most PetNameLogic.MAX_CHARS characters and checks
--   the name as it is typed with the server's own rules (PetNameLogic.sanitize): the hint shows the
--   count, or why the name cannot be used. Spaces only mean "no name" (sent as "").
-- * Keys: Enter (or the phone keyboard's return key) saves, Escape cancels. Gamepad: the box is selected
--   on open (A opens the keyboard), Cancel and Save are buttons in the selection.
-- * Phones (roblox-ui-layout §6): while the on-screen keyboard is up, the block moves into the part of
--   the body above it (UserInputService.OnScreenKeyboardVisible / Size / Position).
-- * The client never decides the name: Save sends intent (PetRename); the step waits for the server's
--   answer (`done` or `fail`), which shows the filtered name.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local RenameLayout = require(ReplicatedStorage.Shared.Logic.RenameLayout)
local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Kit = require(script.Parent.Kit)

local P = Theme.palette
local T = UiText.rename
local WAIT_SECONDS = 8 -- Save comes back on if the server never answers

local RenameStep = {}

export type Options = {
	parent: GuiObject, -- the panel body the step covers
	scale: () -> number, -- the body's UI scale (pixels per logical px)
	submit: (name: string) -> (), -- a sanitized name, "" to clear
	closed: () -> (), -- after Cancel, Escape or the server's yes
}

export type Step = {
	frame: Frame,
	box: TextBox,
	open: (title: string, current: string, placeholder: string) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	done: () -> (),
	fail: (text: string) -> (),
}

local function place(gui: GuiObject, r: RenameLayout.Rect?)
	gui.Visible = r ~= nil
	if r then
		gui.Position = UDim2.fromOffset(r.x, r.y)
		gui.Size = UDim2.fromOffset(r.w, r.h)
	end
end

-- The on-screen keyboard's top edge in the frame's logical px, nil without one. Assumes the keyboard
-- rises from the bottom of the viewport (so a viewport that stops above the screen's bottom inset puts
-- the edge higher than it is: the step moves up a little more, never less). 0 when it is up but not
-- measured.
local function keyboardTop(frame: GuiObject, scale: number): number?
	if not UserInputService.OnScreenKeyboardVisible then
		return nil
	end
	local size = UserInputService.OnScreenKeyboardSize
	local camera = Workspace.CurrentCamera
	if size.Y <= 0 or not camera then
		return 0
	end
	local inset = GuiService:GetGuiInset() -- AbsolutePosition counts from under the top bar
	local top = camera.ViewportSize.Y - inset.Y - size.Y
	local at = UserInputService.OnScreenKeyboardPosition
	if at.Y > 0 then
		top = math.min(top, at.Y - inset.Y)
	end
	return (top - frame.AbsolutePosition.Y) / math.max(scale, 1e-3)
end

-- A pencil drawn from frames (no glyphs, as Kit's icons): a yellow body with a pink eraser and a
-- sharpened tip, at 45 degrees, filling `box`.
function RenameStep.pencil(box: GuiObject)
	local holder = Kit.new("Frame", {
		Name = "Pencil",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Rotation = -45,
		Parent = box,
	})
	local function bar(cx: number, w: number, h: number, color: Color3, rot: number?, z: number?)
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(cx, 0.5),
			Size = UDim2.fromScale(w, h),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Rotation = rot or 0,
			ZIndex = z or 2,
			Parent = holder,
		})
	end
	bar(0.3, 0.2, 0.2, Color3.fromHex("#E8C9A0"), 45, 2) -- the sharpened wood (its widest at the body)
	bar(0.17, 0.07, 0.07, P.stroke, 45, 3) -- the lead
	bar(0.55, 0.5, 0.28, P.coins, nil, 3) -- the body
	bar(0.84, 0.12, 0.28, Color3.fromHex("#B8C4D0"), nil, 3) -- the metal band
	bar(0.94, 0.1, 0.28, Color3.fromHex("#F49AB4"), nil, 3) -- the eraser
end

function RenameStep.new(opts: Options): Step
	local frame: Frame = Kit.new("Frame", {
		Name = "Rename",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = P.panel,
		BackgroundTransparency = 0.04,
		Active = true, -- takes every tap until answered
		Visible = false,
		ZIndex = 20,
		Parent = opts.parent,
	})
	Kit.corner(frame)
	local title: TextLabel = Kit.label({
		Name = "Title",
		FontFace = Theme.font.display,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false, -- names a pet, maybe by its nickname
		Text = "",
		ZIndex = 22,
		Parent = frame,
	})
	local box: TextBox = Kit.new("TextBox", {
		Name = "NameBox",
		BackgroundColor3 = P.panelLight,
		ClearTextOnFocus = false,
		MultiLine = false,
		TextEditable = true,
		FontFace = Theme.font.bodyBold,
		TextSize = Theme.size.textMin,
		TextColor3 = P.text,
		PlaceholderColor3 = P.textMuted,
		PlaceholderText = "",
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		ClipsDescendants = true,
		AutoLocalize = false,
		Selectable = true,
		ZIndex = 22,
		Parent = frame,
	})
	Kit.corner(box)
	Kit.stroke(box, P.frost, 2)
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = box })
	local hint: TextLabel = Kit.label({
		Name = "Hint",
		TextSize = Theme.size.textMin,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		ZIndex = 22,
		Parent = frame,
	})
	local cancel = Kit.textButton("RenameCancel", T.cancel, RenameLayout.BUTTON_W, RenameLayout.BUTTON, P.panelLight)
	cancel.TextSize = Theme.size.textMin
	cancel.ZIndex = 22
	cancel.Parent = frame
	local save = Kit.textButton("RenameSave", T.save, RenameLayout.BUTTON_W, RenameLayout.BUTTON, P.good)
	save.TextSize = Theme.size.textMin
	save.ZIndex = 22
	save.Parent = frame

	local current = "" -- the shown (filtered) name, "" for none
	local waiting: number? = nil -- os.clock() of the request in flight

	local function relayout()
		if not frame.Visible then
			return
		end
		local s = opts.scale()
		local w, h = frame.AbsoluteSize.X / s, frame.AbsoluteSize.Y / s
		if w < 2 or h < 2 then
			return
		end
		local L = RenameLayout.step(w, h, keyboardTop(frame, s))
		place(title, L.title)
		place(box, L.box)
		place(cancel, L.cancel)
		place(save, L.save)
		place(hint, L.hint)
	end

	-- the count, or why the typed name cannot be used (the server's own rules)
	local function check(): (string?, string?)
		local clean, why = PetNameLogic.sanitize(box.Text)
		if why == PetNameLogic.BLANK then
			return "", nil -- spaces only: no name
		end
		return clean, why
	end

	local function showHint()
		if waiting then
			hint.Text = T.saving
			hint.TextColor3 = P.textMuted
			return
		end
		local _, why = check()
		if why then
			hint.Text = UiText.reason[why] or UiText.reason.default
			hint.TextColor3 = P.heat
		else
			hint.Text = string.format(T.count, utf8.len(box.Text) or 0, PetNameLogic.MAX_CHARS)
			hint.TextColor3 = P.textMuted
		end
	end

	local function setWaiting(stamp: number?)
		waiting = stamp
		save.BackgroundColor3 = if stamp then P.buttonDisabled else P.good
		box.TextEditable = stamp == nil
		showHint()
	end

	local function close()
		if not frame.Visible then
			return
		end
		frame.Visible = false
		setWaiting(nil)
		if box:IsFocused() then
			box:ReleaseFocus()
		end
		opts.closed()
	end

	local function submit()
		if not frame.Visible or waiting then
			return
		end
		local clean = check()
		if clean == nil then
			showHint() -- says why
			return
		end
		if clean == current then
			close() -- unchanged: nothing to send
			return
		end
		local stamp = os.clock()
		setWaiting(stamp)
		opts.submit(clean)
		task.delay(WAIT_SECONDS, function()
			if waiting == stamp then
				setWaiting(nil)
			end
		end)
	end

	box:GetPropertyChangedSignal("Text"):Connect(function()
		local text = box.Text
		local n = utf8.len(text)
		if n and n > PetNameLogic.MAX_CHARS then
			local cut = utf8.offset(text, PetNameLogic.MAX_CHARS + 1)
			box.Text = string.sub(text, 1, (cut or (#text + 1)) - 1) -- fires again with the cut text
			box.CursorPosition = #box.Text + 1
			return
		end
		showHint()
	end)
	box.FocusLost:Connect(function(enter: boolean, input: InputObject?)
		if enter then
			submit()
		elseif input and input.KeyCode == Enum.KeyCode.Escape then
			close()
		end
	end)
	box.ReturnPressedFromOnScreenKeyboard:Connect(submit)
	cancel.Activated:Connect(close)
	save.Activated:Connect(submit)
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	for _, prop in { "OnScreenKeyboardVisible", "OnScreenKeyboardSize", "OnScreenKeyboardPosition" } do
		UserInputService:GetPropertyChangedSignal(prop):Connect(relayout)
	end

	local step: Step = {
		frame = frame,
		box = box,
		open = function(titleText: string, shown: string, placeholder: string)
			current = shown
			title.Text = titleText
			box.PlaceholderText = placeholder
			box.Text = shown
			frame.Visible = true
			setWaiting(nil)
			relayout()
			if GuiService.SelectedObject ~= nil then
				GuiService.SelectedObject = box -- gamepad: A on the box opens the keyboard
			else
				box:CaptureFocus()
				box.CursorPosition = #box.Text + 1
			end
		end,
		close = close,
		isOpen = function(): boolean
			return frame.Visible
		end,
		done = close,
		fail = function(text: string)
			if not frame.Visible then
				return
			end
			setWaiting(nil)
			hint.Text = text
			hint.TextColor3 = P.heat
		end,
	}
	return step
end

return RenameStep
