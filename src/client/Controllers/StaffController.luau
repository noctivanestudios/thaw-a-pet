--!strict
-- No UI or role list on join. A private response to /staff creates this panel.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local Kit = require(script.Parent.Parent.UI.Kit)
local P = Theme.palette
local me = Players.LocalPlayer
local Controller = {}
local function send(cmd: string, target: number, args: any, reason: string)
	Net.event("StaffCommand"):FireServer(cmd, target, args, reason)
end
local function panel()
	local gui = Kit.new(
		"ScreenGui",
		{ Name = "Staff", ResetOnSpawn = false, DisplayOrder = 52, Parent = me:WaitForChild("PlayerGui") }
	)
	local root = Kit.new("Frame", {
		Name = "Console",
		Size = UDim2.fromOffset(576, 456),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = P.panel,
		Parent = gui,
	})
	Kit.corner(root)
	Kit.stroke(root, Kit.ICE_RIM)
	local scale = Kit.new("UIScale", { Parent = root })
	local function resize()
		scale.Scale = math.min(1, (gui.AbsoluteSize.X - 24) / 576, (gui.AbsoluteSize.Y - 24) / 456)
	end
	resize()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	local function button(
		name: string,
		x: number,
		y: number,
		w: number,
		text: string,
		fn: () -> (),
		color: Color3?
	): TextButton
		local b = Kit.textButton(name, text, w, 40, color)
		b.Position = UDim2.fromOffset(x, y)
		b.Parent = root
		b.Activated:Connect(fn)
		return b
	end
	local function field(name: string, x: number, y: number, w: number, hint: string): TextBox
		local box = Kit.new("TextBox", {
			Name = name,
			Parent = root,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, 42),
			PlaceholderText = hint,
			Text = "",
			FontFace = Theme.font.bodyBold,
			TextSize = 16,
			TextColor3 = P.text,
			PlaceholderColor3 = Kit.ICE_RIM,
			ClearTextOnFocus = false,
			BackgroundColor3 = P.panelLight,
		})
		Kit.corner(box)
		return box
	end
	local watching = false
	local function restore()
		if not watching then
			return
		end
		local character = me.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		local camera = workspace.CurrentCamera
		root.Position = UDim2.fromScale(0.5, 0.5)
		root.AnchorPoint = Vector2.new(0.5, 0.5)
		if camera and human then
			camera.CameraSubject = human
		end
		watching = false
	end
	local pending: any = nil
	local options: { any } = {}
	local idx = 1
	local selected = me
	local action: TextButton
	local target: TextButton
	local submit: TextButton
	local value = field("Argument", 16, 120, 544, "")
	local reason = field("Reason", 16, 174, 544, "Reason | 5-200 characters")
	local log = Kit.new("ScrollingFrame", {
		Name = "Activity",
		Parent = root,
		Position = UDim2.fromOffset(16, 228),
		Size = UDim2.fromOffset(544, 158),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 5,
	})
	local status = Kit.label({
		Parent = log,
		Size = UDim2.new(1, -12, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 17,
		Text = "",
	})
	Kit.label({
		Parent = root,
		Text = "Staff | This server",
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.fromOffset(390, 40),
		TextSize = 22,
	})
	local function reset()
		pending = nil
		local opt = options[idx]
		submit.Text = if opt and (opt.id == "summary" or opt.id == "events" or opt.id == "spectate")
			then "View"
			else "Preview"
		submit.BackgroundColor3 = P.button
		if not opt then
			return
		end
		action.Text = opt.id
		target.Text = if opt.global then "Server action" else selected.Name
		value.PlaceholderText = opt.hint or "No argument needed"
		value.TextEditable = opt.hint ~= nil
		reason.TextEditable = submit.Text ~= "View"
		reason.PlaceholderText = if reason.TextEditable then "Reason | 5-200 characters" else "Read only"
	end
	button("Close", 480, 14, 80, "Close", function()
		restore()
		gui.Enabled = false
		reset()
	end, P.panelLight)
	target = button("Player", 16, 66, 266, me.Name, function()
		local list = Players:GetPlayers()
		table.sort(list, function(a, b)
			return a.UserId < b.UserId
		end)
		selected = list[(table.find(list, selected) or 0) % #list + 1]
		reset()
	end)
	action = button("Command", 294, 66, 266, "Command", function()
		if #options > 0 then
			idx = idx % #options + 1
		end
		value.Text = ""
		reason.Text = ""
		status.Text = ""
		reset()
	end)
	button("Cancel", 16, 400, 160, "Reset", function()
		restore()
		value.Text = ""
		reason.Text = ""
		status.Text = ""
		reset()
	end, P.panelLight)
	submit = button("Submit", 188, 400, 372, "Preview", function()
		if pending then
			send("confirm", pending.target, { value = pending.token }, "")
			reset()
		elseif options[idx] then
			local cmd = options[idx].id
			send(cmd, selected.UserId, if value.Text == "" then {} else { value = value.Text }, reason.Text)
		else
			send("open", me.UserId, {}, "")
		end
	end)
	for _, box in { value, reason } do
		box:GetPropertyChangedSignal("Text"):Connect(reset)
	end
	return function(reply: any)
		gui.Enabled = true
		log.CanvasPosition = Vector2.zero
		if reply.commands then
			options = reply.commands
			idx = 1
			value.Text = ""
			reason.Text = ""
			status.Text = "Select a player and command above."
			reset()
		elseif reply.token then
			pending = reply
			local name = Players:GetPlayerByUserId(reply.target)
			local who = if reply.global
				then (if reply.cmd == "kill" then "All servers" else "This server")
				elseif name then name.Name
				else tostring(reply.target)
			status.Text = `{reply.cmd} | {who} | {reply.value or ""}\n{reply.reason}`
			submit.Text = "Confirm | " .. reply.cmd
			submit.BackgroundColor3 = P.buttonWarm
		else
			reset()
			status.Text = reply.error or reply.text or ""
			if reply.watch then
				local player = Players:GetPlayerByUserId(reply.watch)
				local character = player and player.Character
				local hum = character and character:FindFirstChildOfClass("Humanoid")
				local camera = workspace.CurrentCamera
				if hum and camera then
					camera.CameraSubject = hum
					watching = true
					root.AnchorPoint = Vector2.new(0, 0)
					root.Position = UDim2.fromOffset(12, 12)
				end
			end
		end
	end
end
function Controller.init()
	local show: ((any) -> ())? = nil
	Net.event("StaffCommand").OnClientEvent:Connect(function(reply)
		if not show then
			show = panel()
		end
		if show then
			show(reply)
		end
	end)
end
return Controller
