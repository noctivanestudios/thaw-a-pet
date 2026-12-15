--!strict
-- The Items panel and the post-receipt Use/Keep decision (R48).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Vouchers = require(ReplicatedStorage.Shared.Config.Vouchers)
local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local Layout = require(ReplicatedStorage.Shared.Logic.VouchersLayout)
local Kit = require(script.Parent.Parent.UI.Kit)
local ItemCard = require(script.Parent.Parent.UI.ItemCard)
local ItemIcons = require(script.Parent.Parent.UI.ItemIcons)
local Hud = require(script.Parent.HudController)
local Profile = require(script.Parent.ProfileController)

local VouchersController = { order = 27 }
local P = Theme.palette
local GAP = Layout.GAP
local PAD = Layout.CARD_PAD
local CONFIRM_GAP = 8
local BUTTON_W = 106
local USE_TIMEOUT = 8
local BODY_GUTTER = Layout.GUTTER

type Decision = { key: string, purchase: boolean }
type PendingUse = { key: string, total: number, used: boolean }

local body: ScrollingFrame
local inventory: ScrollingFrame
local list: Frame
local empty: Frame
local emptyText: TextLabel
local shopButton: TextButton
local filterRow: Frame
local filterButtons: { TextButton } = {}
local cards: { [string]: ItemCard.Card } = {}
local confirmHolder: Frame
local confirm: Frame
local confirmTitle: TextLabel
local confirmDetail: TextLabel
local confirmState: TextLabel
local confirmUse: TextButton
local confirmCancel: TextButton
local filter = "All"
local tipKey: string? = nil
local hoveredTip: string? = nil
local view: Layout.View = "inventory"
local confirmationHeight: number? = nil
local decision: Decision? = nil
local pending: PendingUse? = nil
local purchaseQueue: { string } = {}
local displayedSeen: number? = nil
local savedScroll = Vector2.zero
local render: () -> ()
local showNextPurchase: () -> ()
local startDecision: (key: string, purchase: boolean) -> ()

local function panelRect(layout: HudLayout.Layout, centreOffset: number?): HudLayout.Rect
	-- Keep Items and Style on the same full frame even with an empty inventory.
	local confirming = Hud.isOpen() == Layout.NAME and view == "confirmation"
	return Layout.panelRect(
		layout,
		if confirming then "confirmation" else "inventory",
		confirmationHeight,
		centreOffset
	)
end

local function now(): number
	return math.floor(Workspace:GetServerTimeNow())
end

local function gamepadFocus(target: GuiObject?)
	if Hud.isOpen() == Layout.NAME and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = target or Hud.cardClose()
	end
end

local function label(parent: Instance, name: string, order: number, text: string, size: number?): TextLabel
	return Kit.label({
		Name = name,
		LayoutOrder = order,
		Text = text,
		TextSize = size or Layout.TEXT,
		TextWrapped = true,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = parent,
	})
end

local function flow(parent: Instance, gap: number)
	Kit.new("UIListLayout", {
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

local function content(parent: Instance, name: string, gap: number, plate: boolean): Frame
	local frame: Frame = Kit.new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = if plate then 0 else 1,
		BackgroundColor3 = P.panelLight,
		Parent = parent,
	})
	if plate then
		Kit.corner(frame)
		Kit.frost(frame, nil, true)
		Kit.new("UIPadding", {
			PaddingTop = UDim.new(0, PAD),
			PaddingBottom = UDim.new(0, PAD),
			PaddingLeft = UDim.new(0, PAD),
			PaddingRight = UDim.new(0, PAD),
			Parent = frame,
		})
	end
	flow(frame, gap)
	return frame
end

local function makeCard(card: Layout.Card): ItemCard.Card
	local key = card.key
	local ui = ItemCard.build(list, key, card.group)
	local function showTip(visible: boolean)
		hoveredTip = if visible then key else (if hoveredTip == key then nil else hoveredTip)
		ui.boundTip.Visible = ui.bound.Visible and (visible or tipKey == key)
	end
	ui.bound.MouseEnter:Connect(function()
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			showTip(true)
		end
	end)
	ui.bound.MouseLeave:Connect(function()
		showTip(false)
	end)
	ui.bound.SelectionGained:Connect(function()
		showTip(true)
	end)
	ui.bound.SelectionLost:Connect(function()
		showTip(false)
	end)
	ui.bound.Activated:Connect(function()
		if tipKey and cards[tipKey] then
			cards[tipKey].boundTip.Visible = hoveredTip == tipKey
		end
		tipKey = if tipKey == key then nil else key
		ui.boundTip.Visible = ui.bound.Visible and (hoveredTip == key or tipKey == key)
	end)
	ui.use.Activated:Connect(function()
		local current = Layout.card(Profile.state, key, now())
		if not decision and not pending and current and not current.blocked then
			startDecision(key, false)
		end
	end)
	return ui
end

local function fitCards(layout: HudLayout.Layout, width: number)
	local top = if filterRow.Visible then UiSizes.BUTTON + GAP else 0
	inventory.Position = UDim2.fromOffset(0, top)
	inventory.Size = UDim2.new(1, 0, 1, -top)
	for i, r in Layout.filterRects(width) do
		local button = filterButtons[i]
		button.Position = UDim2.fromOffset(r.x, r.y)
		button.Size = UDim2.fromOffset(r.w, r.h)
	end
	for _, ui in cards do
		if ui.root.Visible then
			ItemCard.layout(ui, width, layout.compact)
		end
	end
end

local function renderCards(layout: HudLayout.Layout)
	local visible, mixed = Layout.cards(Profile.state, now())
	view = if #visible == 0 then "empty" else "inventory"
	filterRow.Visible = mixed
	if not mixed then
		filter = "All"
	end
	for i, button in filterButtons do
		local active = Layout.FILTERS[i] == filter
		button.BackgroundColor3 = if active then P.button else P.panel
		button.TextColor3 = if active then P.text else P.frost
	end
	local shown: { [string]: boolean } = {}
	for order, card in visible do
		local key = card.key
		if filter ~= "All" and card.group ~= filter then
			continue
		end
		local ui = cards[key]
		if not ui then
			ui = makeCard(card)
			cards[key] = ui
		end
		shown[key] = true
		ui.root.LayoutOrder = order + 1
		ui.root.Visible = true
		ui.count.Text = `×{card.total}`
		ui.bound.Visible = card.earned > 0
		ui.boundTip.Visible = ui.bound.Visible and (hoveredTip == key or tipKey == key)
		ui.earned.Visible = ui.bound.Visible and card.paid > 0
		ui.earned.Text = tostring(card.earned)
		ui.lock.Visible = card.frozen > 0 or card.blocked == "Under review"
		ui.tradable.Visible = card.tradable ~= nil
		ui.tradable.Text = card.tradable or ""
		ui.state.Visible = card.blocked ~= nil
		ui.state.Text = card.blocked or ""
		ui.use.Visible = card.blocked == nil
		ui.use.Selectable = pending == nil
		ui.use.BackgroundColor3 = if pending then P.buttonDisabled else P.good
	end
	for key, ui in cards do
		ui.root.Visible = shown[key] == true
	end
	empty.Visible = next(shown) == nil
	emptyText.Text = if #visible == 0 then "No items yet." else "No items in this category."
	shopButton.Visible = #visible == 0
	fitCards(layout, panelRect(layout).w - 2 * UiSizes.PAD - BODY_GUTTER)
end

local function fitConfirmation(layout: HudLayout.Layout)
	local width = panelRect(layout).w - 2 * UiSizes.PAD - BODY_GUTTER - 2 * PAD
	local half = math.min(142, math.max(0, (width - GAP) / 2))
	local h = if layout.compact then UiSizes.BUTTON else 52
	confirmUse.Size = UDim2.fromOffset(half, h)
	confirmCancel.Size = UDim2.fromOffset(half, h)
	confirmCancel.Position = UDim2.new(1, if confirmUse.Visible then -half - GAP else 0, 0, 0)
	local actions = confirmUse.Parent :: Frame
	actions.Size = UDim2.new(1, 0, 0, h)
	local titleH = ItemCard.height(confirmTitle, width, Enum.Font.FredokaOne)
	local detailH = if confirmDetail.Visible then ItemCard.height(confirmDetail, width) + CONFIRM_GAP else 0
	local stateH = if confirmState.Visible then ItemCard.height(confirmState, width) + CONFIRM_GAP else 0
	confirmTitle.Size = UDim2.new(1, 0, 0, titleH)
	confirmDetail.Size = UDim2.new(1, 0, 0, math.max(0, detailH - CONFIRM_GAP))
	confirmState.Size = UDim2.new(1, 0, 0, math.max(0, stateH - CONFIRM_GAP))
	confirmationHeight = UiSizes.HEADER + UiSizes.PAD + 2 * PAD + titleH + detailH + stateH + CONFIRM_GAP + h
end

local function renderConfirmation(current: Decision, layout: HudLayout.Layout)
	local key = current.key
	local name = Vouchers.byKey[key].name
	local t = now()
	local card = Layout.card(Profile.state, key, t)
	local line, seen = Layout.preview(Profile.state, key, t, #Players:GetPlayers())
	local waiting = pending ~= nil
	local blocked = if card
		then card.blocked
		else (if current.purchase then "Waiting for Items…" else "Item unavailable.")
	if waiting then
		blocked = nil
	end
	displayedSeen = seen
	confirmTitle.Text = if current.purchase then `{name} voucher added. Use it now?` else `Use {name}?`
	confirmDetail.Text = line or ""
	confirmDetail.Visible = line ~= nil
	confirmState.Text = blocked or ""
	confirmState.Visible = blocked ~= nil
	confirmUse.Text = if waiting then "Using…" elseif current.purchase then "Use now" else "Use"
	confirmUse.Visible = blocked == nil
	confirmUse.Selectable = not waiting and blocked == nil
	confirmUse.BackgroundColor3 = if waiting then P.buttonDisabled else P.good
	confirmCancel.Text = if current.purchase then "Keep" else "Cancel"
	confirmCancel.Selectable = not waiting
	fitConfirmation(layout)
end

render = function()
	local layout = Hud.currentLayout()
	if Hud.isOpen() ~= Layout.NAME or not body or not layout then
		return
	end
	local current = decision
	local oldView, oldHeight = view, confirmationHeight
	inventory.Visible = current == nil
	confirmHolder.Visible = current ~= nil
	body.ScrollingEnabled = current ~= nil
	if current then
		view = "confirmation"
		filterRow.Visible = false
		renderConfirmation(current, layout)
		if GuiService.SelectedObject == confirmUse and not confirmUse.Selectable then
			gamepadFocus(if confirmCancel.Selectable then confirmCancel else nil)
		end
	else
		renderCards(layout)
		if filter == "All" then
			Hud.seenReward("items")
		end
	end
	if view ~= oldView or (view == "confirmation" and oldHeight ~= confirmationHeight) then
		Hud.refreshPanelLayout()
	end
end

startDecision = function(key: string, purchase: boolean)
	if Hud.isOpen() ~= Layout.NAME then
		Hud.open(Layout.NAME)
	end
	if Hud.isOpen() ~= Layout.NAME then
		return
	end
	savedScroll = inventory.CanvasPosition
	decision = { key = key, purchase = purchase }
	body.CanvasPosition = Vector2.zero
	render()
	gamepadFocus(if confirmUse.Selectable then confirmUse else confirmCancel)
end

local function finishDecision()
	local before = decision
	decision = nil
	displayedSeen = nil
	render()
	if Hud.isOpen() == Layout.NAME and before then
		local ui = cards[before.key]
		gamepadFocus(if ui and ui.root.Visible and ui.use.Visible and ui.use.Selectable then ui.use else nil)
		local saved = savedScroll
		task.defer(function()
			if not decision and Hud.isOpen() == Layout.NAME then
				inventory.CanvasPosition = saved
			end
		end)
	end
	task.defer(showNextPurchase)
end

showNextPurchase = function()
	if decision or pending or Hud.mode() ~= "idle" or #purchaseQueue == 0 then
		return
	end
	local key = table.remove(purchaseQueue, 1)
	if key then
		startDecision(key, true)
	end
end

local function confirmPressed()
	local current = decision
	if not current or pending or Hud.isOpen() ~= Layout.NAME or not confirmUse.Selectable then
		return
	end
	local key = current.key
	local fresh = Layout.card(Profile.state, key, now())
	if not fresh or fresh.blocked then
		render()
		return
	end
	if Vouchers.byKey[key].kind == "coins" and not displayedSeen then
		return
	end
	local request: PendingUse = { key = key, total = fresh.total, used = false }
	pending = request
	if displayedSeen ~= nil then
		Net.event("VoucherAction"):FireServer("use", key, displayedSeen)
	else
		Net.event("VoucherAction"):FireServer("use", key)
	end
	render()
	task.delay(USE_TIMEOUT, function()
		if pending == request then
			pending = nil
			if request.used then
				finishDecision()
			else
				render()
				task.defer(showNextPurchase)
			end
		end
	end)
end

local function settleUsed()
	local request = pending
	if request and request.used then
		local card = Layout.card(Profile.state, request.key, now())
		if not card or card.total < request.total then
			pending = nil
			finishDecision()
		end
	end
end

local function onNotify(kind: string, payload: any)
	if type(payload) ~= "table" then
		return
	end
	local key = if type(payload.key) == "string" then payload.key else nil
	local definition = if key then Vouchers.byKey[key] else nil
	if kind == "purchase" and key and definition then
		if payload.prompt == true then
			table.insert(purchaseQueue, key)
			showNextPurchase()
		else
			Hud.reward(`Voucher added: {definition.name}\nItems`, "Items", "items")
		end
	elseif kind == "itemUsed" and key and definition then
		Hud.toast(`Used {definition.name}`, "good")
		if pending and pending.key == key then
			pending.used = true
			settleUsed()
		end
	elseif kind == "reject" and payload.remote == "VoucherAction" then
		pending = nil
		render()
		task.defer(showNextPurchase)
	end
end

function VouchersController.open(key: string)
	if Hud.isOpen() ~= Layout.NAME then
		Hud.open(Layout.NAME)
	end
	if not decision then
		filter = "All"
		render()
	end
	task.defer(function()
		local ui = cards[key]
		local layout = Hud.currentLayout()
		if Hud.isOpen() == Layout.NAME and not decision and ui and ui.root.Visible and layout then
			local y = (ui.root.AbsolutePosition.Y - inventory.AbsolutePosition.Y) / layout.scale
				+ inventory.CanvasPosition.Y
			inventory.CanvasPosition = Vector2.new(0, math.max(0, y - GAP))
			gamepadFocus(if ui.use.Visible then ui.use else (if ui.bound.Visible then ui.bound else nil))
		end
	end)
end

local function build(parent: ScrollingFrame)
	body = parent
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollingEnabled = false

	filterRow = Kit.new("Frame", {
		Name = "Filters",
		Size = UDim2.new(1, -BODY_GUTTER, 0, UiSizes.BUTTON),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
	for i, name in Layout.FILTERS do
		local button = Kit.textButton(name, name, UiSizes.BUTTON, UiSizes.BUTTON, P.panel)
		button.TextSize = Layout.TEXT
		button.Parent = filterRow
		button.Activated:Connect(function()
			filter = name
			inventory.CanvasPosition = Vector2.zero
			render()
		end)
		filterButtons[i] = button
	end

	inventory = Kit.new("ScrollingFrame", {
		Name = "ItemsList",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = P.frost,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Parent = body,
	})
	list = content(inventory, "Inventory", GAP, false)
	list.Size = UDim2.new(1, -BODY_GUTTER, 0, 0)
	empty = content(list, "Empty", GAP, true)
	local emptyHeading: Frame = Kit.new("Frame", {
		Name = "Heading",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Parent = empty,
	})
	local bag: Frame = Kit.new("Frame", {
		Name = "Bag",
		Size = UDim2.fromOffset(36, 36),
		BackgroundTransparency = 1,
		Parent = emptyHeading,
	})
	ItemIcons.bag(bag, P.frost, P.panelLight)
	emptyText = label(emptyHeading, "Message", 1, "No items yet.", 22)
	emptyText.Position = UDim2.fromOffset(48, 0)
	emptyText.Size = UDim2.new(1, -48, 1, 0)
	emptyText.AutomaticSize = Enum.AutomaticSize.None
	shopButton = Kit.textButton("OpenShop", "Shop", BUTTON_W, UiSizes.BUTTON)
	shopButton.LayoutOrder = 2
	shopButton.Parent = empty
	shopButton.Activated:Connect(function()
		Hud.open("Shop")
	end)

	confirmHolder = Kit.new("Frame", {
		Name = "Confirmation",
		Size = UDim2.new(1, -BODY_GUTTER, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = body,
	})
	confirm = content(confirmHolder, "Decision", CONFIRM_GAP, true)
	confirmTitle = label(confirm, "Title", 1, "", 22)
	confirmTitle.FontFace = Theme.font.display
	confirmDetail = label(confirm, "Result", 2, "")
	confirmDetail.TextColor3 = P.frost
	confirmState = label(confirm, "State", 3, "")
	for _, text in { confirmTitle, confirmDetail, confirmState } do
		text.AutomaticSize = Enum.AutomaticSize.None
	end
	local actions: Frame = Kit.new("Frame", {
		Name = "Actions",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, UiSizes.BUTTON),
		BackgroundTransparency = 1,
		Parent = confirm,
	})
	confirmUse = Kit.textButton("ConfirmUse", "Use", BUTTON_W, UiSizes.BUTTON, P.good)
	confirmUse.AnchorPoint = Vector2.new(1, 0)
	confirmUse.Position = UDim2.fromScale(1, 0)
	confirmUse.Parent = actions
	confirmUse.Activated:Connect(confirmPressed)
	confirmCancel = Kit.textButton("CancelUse", "Cancel", BUTTON_W, UiSizes.BUTTON, P.panel)
	confirmCancel.AnchorPoint = Vector2.new(1, 0)
	confirmCancel.Parent = actions
	confirmCancel.Activated:Connect(function()
		if not pending then
			finishDecision()
		end
	end)
	confirmCancel.NextSelectionRight = confirmUse
	confirmUse.NextSelectionLeft = confirmCancel
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)
end

function VouchersController.init()
	Hud.registerPanel(Layout.NAME, build, panelRect)
	Hud.onOpen(function(name)
		if name == Layout.NAME then
			render()
		end
	end)
	Hud.onClose(function()
		task.defer(function()
			if Hud.isOpen() ~= Layout.NAME then
				filter = "All"
				local tipped = if tipKey then cards[tipKey] else nil
				if tipped then
					tipped.boundTip.Visible = false
				end
				tipKey = nil
				hoveredTip = nil
				decision = nil
				displayedSeen = nil
				view = "inventory"
				showNextPurchase()
			end
		end)
	end)
	Hud.onMode(function(mode)
		if mode == "idle" then
			task.defer(showNextPurchase)
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(onNotify)
end

function VouchersController.start(snapshot: { [string]: any })
	local count = snapshot.recoveredItems
	if type(count) == "number" and count > 0 then
		-- Skip the purchase prompt on recovery. Wait for the loading cover to lift.
		task.spawn(function()
			local join = require(game:GetService("ReplicatedFirst"):WaitForChild("JoinRules"))
			local deadline = os.clock() + join.TIMEOUT + join.FADE
			while not Players.LocalPlayer:GetAttribute(join.LIFTED_ATTRIBUTE) and os.clock() < deadline do
				task.wait(0.1)
			end
			if count == 1 then
				onNotify("purchase", { key = snapshot.recoveredKey })
			else
				Hud.reward(`{count} vouchers added to Items`, "Items", "items")
			end
		end)
	end
	Profile.onChanged(function(what)
		if what == "state" then
			settleUsed()
			render()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			render()
		end
	end)
end

return VouchersController
