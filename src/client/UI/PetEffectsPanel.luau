--!strict
-- One effects list, beside the card where space permits and on demand on narrow screens.
local Shared = game:GetService("ReplicatedStorage").Shared
local TextService = game:GetService("TextService")
local Theme = require(Shared.Theme)
local Kit = require(script.Parent.Kit)
local Layout = require(Shared.Logic.CollectionLayout)
local P = Theme.palette
local T = require(Shared.Config.UiText).collection
local Panel = {}

local card: Frame? = nil
local petsBody: ScrollingFrame? = nil
local window: Frame = nil :: any
local shade: TextButton = nil :: any
local open: TextButton = nil :: any
local close: GuiButton = nil :: any
local heading: TextLabel = nil :: any
local list: ScrollingFrame = nil :: any
local rows: { TextLabel } = {}
local current: { string } = {}
local previews: { [string]: { string }? } = {}
local chosen: string? = nil
local petsTab = false
local expanded = false
local signature = ""

local function place(obj: GuiObject, box: Layout.Rect)
	obj.Position = UDim2.fromOffset(box.x, box.y)
	obj.Size = UDim2.fromOffset(box.w, box.h)
end

local function draw()
	local host = card
	if not host then
		return
	end
	local root = host.Parent :: Frame
	local w, h = host.Size.X.Offset, host.Size.Y.Offset
	if w <= 0 or h <= 0 or host.AbsoluteSize.X <= 0 then
		return
	end
	local l = Layout.effectPanel(root.AbsoluteSize.X * w / host.AbsoluteSize.X, w, h)
	local body = petsBody
	if body then
		local offset = l.reserve
		body.Position = UDim2.fromOffset(0, offset)
		body.Size = UDim2.new(1, 0, 1, -offset)
	end
	place(open, l.open)
	open.Visible = petsTab and not l.dock
	local preview = if chosen then previews[chosen] else nil
	local show = (petsTab and (l.dock or expanded)) or preview ~= nil
	window.Visible = show
	shade.Visible = show and not l.dock
	if not show then
		return
	end
	local box = l.list
	place(window, box)
	close.Visible = not l.dock or preview ~= nil
	local pad = if close.Visible then 76 else 20
	heading.Size = UDim2.new(1, -pad, 0, 48)
	heading.Text = chosen or T.activeEffects
	local lines = preview or current
	local key = `{box.w}|{box.h}|{heading.Text}|{table.concat(lines, "|")}`
	if signature == key then
		return
	end
	signature = key
	local y = 0
	local width = box.w - 28
	for i = 1, math.max(1, #lines) do
		if not rows[i] then
			local label = Kit.label({
				Name = "Effect",
				TextSize = Theme.size.textMin,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0.36,
				BackgroundColor3 = P.panelLight,
				ZIndex = 53,
				Parent = list,
			})
			Kit.corner(label)
			rows[i] = label
		end
		local row = rows[i]
		local text = lines[i] or T.noEffects
		local bounds =
			TextService:GetTextSize(text, Theme.size.textMin, Enum.Font.BuilderSansBold, Vector2.new(width - 14, 1000))
		local height = math.max(42, bounds.Y + 16)
		row.Visible = true
		row.Text = text
		row.TextColor3 = if lines[i] then P.text else P.textMuted
		row.Size = UDim2.fromOffset(width, height)
		row.Position = UDim2.fromOffset(0, y)
		y += height + 8
	end
	for i = math.max(1, #lines) + 1, #rows do
		rows[i].Visible = false
	end
	list.CanvasSize = UDim2.fromOffset(0, y - 8)
end

function Panel.hide()
	petsTab, expanded, chosen = false, false, nil
	if card then
		window.Visible, shade.Visible, open.Visible = false, false, false
	end
end

function Panel.active(lines: { string })
	current = lines
	if not petsTab then
		list.CanvasPosition = Vector2.zero
	end
	petsTab = true
	draw()
end

function Panel.preview(name: string, lines: { string }?)
	previews[name] = lines
	if chosen == name then
		if not lines then
			chosen = nil
		end
		draw()
	end
end

function Panel.select(name: string)
	if previews[name] then
		chosen = name
		list.CanvasPosition = Vector2.zero
		draw()
	end
end

function Panel.mount(body: ScrollingFrame, pets: boolean)
	if pets then
		petsBody = body
	end
	if card then
		draw()
		return
	end
	-- Body scrollers clip their children. The effects panel shares the tab frame's scale.
	local host = (body.Parent :: Frame).Parent :: Frame
	card = host
	open = Kit.textButton("OpenEffects", T.effects, 104, 48, P.panelLight)
	open.Visible, open.ZIndex, open.Parent = false, 49, card
	shade = Kit.new("TextButton", {
		Name = "DismissEffects",
		Text = "",
		BackgroundColor3 = P.stroke,
		BackgroundTransparency = 0.32,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Selectable = false,
		ZIndex = 50,
		Parent = card,
	})
	Kit.corner(shade)
	window = Kit.new("Frame", {
		Name = "PetEffects",
		Active = true,
		Visible = false,
		BackgroundColor3 = P.panel,
		ZIndex = 51,
		Parent = card,
	})
	Kit.corner(window)
	Kit.frost(window, P.frost, true)
	heading = Kit.label({
		Name = "Heading",
		Text = "",
		TextWrapped = true,
		FontFace = Theme.font.display,
		TextSize = 20,
		TextColor3 = P.coins,
		Position = UDim2.fromOffset(10, 6),
		ZIndex = 52,
		Parent = window,
	})
	close = Kit.iconButton("CloseEffects", 48, "Close", P.panelLight)
	close.Position = UDim2.new(1, -54, 0, 6)
	close.ZIndex, close.Parent = 52, window
	list = Kit.new("ScrollingFrame", {
		Name = "EffectList",
		ScrollingDirection = Enum.ScrollingDirection.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		Position = UDim2.fromOffset(10, 62),
		Size = UDim2.new(1, -20, 1, -72),
		ZIndex = 52,
		Parent = window,
	})
	local function dismiss()
		chosen, expanded = nil, false
		draw()
	end
	close.Activated:Connect(dismiss)
	shade.Activated:Connect(dismiss)
	open.Activated:Connect(function()
		expanded = true
		list.CanvasPosition = Vector2.zero
		draw()
	end)
	host:GetPropertyChangedSignal("Size"):Connect(draw)
	host:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	local root = host.Parent :: Frame
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	draw()
end

return Panel
