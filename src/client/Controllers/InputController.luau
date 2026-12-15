--!strict
-- Input actions for every platform (GAME_SPEC §8 input map, CORE-09), on the Input Action System.
-- Gameplay code listens to actions, never to keys. The map (which key drives which action in which
-- context) is Config/InputMap:
--   Play (always on): Thaw (LMB / F / R2), Exit (Q / B / EXIT), Collect (C / X), Menu (M / Y)
--   Focus (Thaw focus only, sinks its keys so A does not reach Play): FocusThaw (gamepad A)
--   Power (rev 106, OVH-02; on in Thaw focus while the mode control shows, PowerController): keyboard
--     1 / 2 / 3 and gamepad L1 / R1 for the power modes. F only thaws and ButtonY stays the Menu (no
--     focus action), so no key does two things; the mode keys are ignored while a TextBox has focus.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local InputMap = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("InputMap"))

local InputController = {}
InputController.order = 1

type ActionSpec = InputMap.ActionSpec

local ALIAS = InputMap.ALIAS

local LOG = RunService:IsStudio()

local folder: Folder? = nil
local actions: { [string]: InputAction } = {}
local focusContext: InputContext? = nil
local powerContext: InputContext? = nil
local pressed: { [string]: { () -> () } } = {}
local released: { [string]: { () -> () } } = {}

local function build(parent: Instance, contextName: string, priority: number, sink: boolean, list: { ActionSpec })
	local context = Instance.new("InputContext")
	context.Name = contextName
	context.Priority = priority
	context.Sink = sink
	for _, spec in list do
		local action = Instance.new("InputAction")
		action.Name = spec.name
		action.DisplayName = spec.display
		action.Type = Enum.InputActionType.Bool
		for _, key in spec.keys do
			local binding = Instance.new("InputBinding")
			binding.Name = key.Name
			binding.KeyCode = key
			binding.Parent = action
		end
		action.Parent = context
		actions[spec.name] = action
		local id = ALIAS[spec.name] or spec.name
		local typed = spec.name:sub(1, 5) == "Power" -- mode keys: not while typing
		action.Pressed:Connect(function()
			if typed and UserInputService:GetFocusedTextBox() then
				return
			end
			if LOG then
				print(`[input] {id}`)
			end
			local fns: { () -> () } = pressed[id] or {}
			for _, fn in fns do
				task.spawn(fn)
			end
		end)
		action.Released:Connect(function()
			local fns: { () -> () } = released[id] or {}
			for _, fn in fns do
				task.spawn(fn)
			end
		end)
	end
	context.Parent = parent
	return context
end

-- fn runs when the action is pressed (Bool actions); returns a disconnect function.
function InputController.on(name: string, fn: () -> ()): () -> ()
	local list = pressed[name] or {}
	pressed[name] = list
	table.insert(list, fn)
	return function()
		local i = table.find(list, fn)
		if i then
			table.remove(list, i)
		end
	end
end

function InputController.onReleased(name: string, fn: () -> ()): () -> ()
	local list = released[name] or {}
	released[name] = list
	table.insert(list, fn)
	return function()
		local i = table.find(list, fn)
		if i then
			table.remove(list, i)
		end
	end
end

function InputController.action(name: string): InputAction?
	return actions[name]
end

-- Thaw focus on/off: enables the Focus context (gamepad A thaws instead of jumping to the action).
function InputController.setFocus(on: boolean)
	if focusContext then
		focusContext.Enabled = on
	end
end

-- OVH-02: the power mode keys (1 / 2 / 3, L1 / R1) on while the mode control shows in Thaw focus.
function InputController.setPower(on: boolean)
	if powerContext then
		powerContext.Enabled = on
	end
end

-- A touch button that drives an action (InputBinding.UIButton), e.g. the HUD EXIT button.
function InputController.bindButton(name: string, button: GuiButton)
	local action = actions[name]
	if not action then
		return
	end
	local binding = Instance.new("InputBinding")
	binding.Name = `Button_{button.Name}`
	binding.UIButton = button
	binding.Parent = action
end

function InputController.init()
	local f = Instance.new("Folder")
	f.Name = "Inputs"
	local P, F, W = InputMap.PLAY, InputMap.FOCUS, InputMap.POWER
	build(f, P.name, P.priority, P.sink, P.actions)
	local focus = build(f, F.name, F.priority, F.sink, F.actions)
	focus.Enabled = false
	focusContext = focus
	local power = build(f, W.name, W.priority, W.sink, W.actions)
	power.Enabled = false
	powerContext = power
	f.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	folder = f
end

function InputController.folder(): Folder?
	return folder
end

return InputController
