--!strict
-- Face-to-face trading on the client (GAME_SPEC R11, §8 Trade window; TRD-01, QLT-03). The client
-- shows server state and sends intent only:
-- * a Trade prompt (ProximityPrompt, local) on every other player within 10 studs whose `TradeOpen`
--   attribute is on and who is not `Trading`; none while this player's own requests are Off, while
--   it trades, or in Thaw focus. Triggered: TradeInvite(userId).
-- * the request card (popup tier): "<name> wants to trade", a 15 s bar, Accept / Decline. Never over
--   Thaw focus or a chase (Codex audit 2026-12-04 #5): a request that arrives then, or a card open when
--   focus begins, waits (its bar keeps running) and shows once the player is free again; the server
--   re-checks both players at accept.
-- * the trade window (the HUD panel card, Logic/TradeLayout): your offer and theirs as 6 cells each
--   (the pet model with its stars, the Spark grade on every card (rev 45 owner call, QLT-03), the
--   name when the cell is large), Ready and Confirm, a status line (the tapped pet, the countdown).
--   Your cells open the picker (your unlocked, unbound pets; a tap adds or removes, the whole offer
--   goes to the server each time); partner cells show what they are in the status line. The close
--   button cancels the trade.
-- * the trade history (`openHistory`; opened from the Collection once that hook is added).
-- Nicknames: your own pets show your filtered nickname (PetsSync names); the partner's pets show
-- their species name (rev 50: a nickname does not travel).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local UiText = require(Shared.Config.UiText)
local PetsConfig = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local SparkLogic = require(Shared.Logic.SparkLogic)
local TradeLogic = require(Shared.Logic.TradeLogic)
local TradeLayout = require(Shared.Logic.TradeLayout)
local TradeView = require(Shared.Logic.TradeView)
local Vouchers = require(Shared.Config.Vouchers)
local HudLayout = require(Shared.Logic.HudLayout)
local UiSizes = require(Shared.Logic.UiSizes)
local PetDisplay = require(Shared.PetDisplay)

local UI = script.Parent.Parent:WaitForChild("UI")
local Kit = require(UI.Kit)
local Dialog = require(UI.Dialog)
local SparkBadge = require(UI.SparkBadge)
local TradeVouchers = require(UI.TradeVouchers)

local ProfileController = require(script.Parent.ProfileController)
local HudController = require(script.Parent.HudController)
local CatchController = require(script.Parent.CatchController)

local TradeController = {}
TradeController.order = 60

local T = UiText.trade
local P = Theme.palette
local LOCAL = Players.LocalPlayer

type Cell = { button: TextButton, key: string?, content: Frame? }

-- state -------------------------------------------------------------------------------------------
local view: any = nil -- the server's session view (TradeSync "session")
local info: string? = nil -- the tapped pet's line
local inspectedVoucher: { key: string, mine: boolean }? = nil
local picking = false
local pickTab = "Pets"
local pendingOffer: { pets: string, vouchers: { [string]: number } }? = nil
-- audit M1: the partner changed the offer: Ready and Confirm wait READY_HOLD s, the new cards are marked
local holdUntil = 0
local changedIds: { [string]: boolean } = {}
local lastTheirs: { string } = {}
local lastTheirVouchers: { [string]: number } = {}
local changedVouchers: { [string]: boolean } = {}
-- audit L5: requests from users this player blocked are declined without a card
local blocked: { [number]: boolean } = {}
local host: Dialog.Host = nil :: any
local reqHost: Dialog.Host = nil :: any
local card: Frame? = nil
local L: TradeLayout.Layout? = nil
local mineCells: { Cell } = {}
local theirCells: { Cell } = {}
local headerMine: TextLabel? = nil
local headerTheirs: TextLabel? = nil
local statusLabel: TextLabel? = nil
local statusScroll: ScrollingFrame? = nil
local giftLabel: TextLabel? = nil
local noteScroll: ScrollingFrame? = nil
local noteSignature = ""
local readyButton: TextButton? = nil
local confirmButton: TextButton? = nil
local pickerCount: TextLabel? = nil
local picker: ScrollingFrame? = nil
local tabs: { TextButton } = {}
local renderedTab = ""
local pickCells: { [string]: TextButton } = {}
local historyCard: Frame? = nil

type Request = { id: string, from: number, name: string, user: string, at: number, ttl: number }
local request: Request? = nil
local heldRequest: Request? = nil -- held back while thawing or chasing (TradeLogic.requestStep)
local requestCard: Frame? = nil

-- helpers -------------------------------------------------------------------------------------------

local function species(rec: any): any
	return PetsConfig.byId[rec.sp]
end

local function speciesName(rec: any): string
	local s = species(rec)
	return if s then s.name else "?"
end

local function ownName(rec: any): string
	return ProfileController.names[rec.id] or speciesName(rec)
end

local function rarityOf(rec: any): any
	local s = species(rec)
	return if s then Rarities.get(s.rarity) else nil
end

-- "Sunpatch Lynx, Epic, Spark C+" (the status line of a tapped pet)
local function describe(rec: any, name: string): string
	local r = rarityOf(rec)
	return `{name}, {if r then r.name else "?"}, Spark {SparkLogic.letter(rec.sk)}`
end

local function setButton(b: TextButton?, text: string, enabled: boolean, color: Color3)
	if not b then
		return
	end
	b.Text = text
	b.BackgroundColor3 = if enabled then color else P.buttonDisabled
	b.AutoButtonColor = false
	b:SetAttribute("Enabled", enabled)
end

local function enabled(b: GuiButton): boolean
	return b:GetAttribute("Enabled") ~= false
end

-- A pet in a cell: its model with the star badge (PetDisplay.tradePreview), the Spark plate at the
-- top right, the rarity rim and, on large cells, the name at the bottom.
local function fill(cell: Cell, rec: any?, name: string?)
	local key = if rec then `pet:{rec.id}:{name or ""}` else nil
	if cell.key == key and (rec == nil) == (cell.content == nil) then
		return
	end
	cell.key = key
	if cell.content then
		cell.content:Destroy()
		cell.content = nil
	end
	local stroke = cell.button:FindFirstChild("Rim") :: UIStroke?
	if not rec then
		if stroke then
			stroke.Color = Kit.ICE_RIM
		end
		return
	end
	local size = cell.button.AbsoluteSize.X > 0 and cell.button.Size.X.Offset or 64
	local content = Kit.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = cell.button,
	})
	local showName = L ~= nil and L.names and name ~= nil
	local nameH = if showName then (L :: TradeLayout.Layout).textSize + 4 else 0
	local compact = size < 90
	local foot = if compact then 16 else 0
	local vp = PetDisplay.tradePreview(rec, size / math.max(1, size - nameH - foot))
	if vp then
		vp.Size = UDim2.new(1, 0, 1, -nameH - foot)
		vp.Parent = content
	end
	local stars = if vp then vp:FindFirstChild("Stars") :: Frame? else nil
	if compact then
		if stars then
			stars.Visible = false
		end
		Kit.label({
			Name = "Grade",
			Position = UDim2.new(0, 0, 1, -nameH - foot),
			Size = UDim2.new(1, 0, 0, foot),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = string.format("\u{2605}%d | %s", rec.stars or 1, SparkLogic.letter(rec.sk)),
			ZIndex = 4,
			Parent = content,
		})
	else
		local plate =
			SparkBadge.new({ height = TradeLayout.SPARK_H, textSize = 18, body = true, parent = content, zIndex = 4 })
		local w = SparkBadge.set(plate, rec.sk)
		-- the star badge (beside the viewport, PetDisplay.dress) and the Spark plate never overlap
		local marks = TradeLayout.marks(size, if stars then stars.Size.X.Offset else 0, w)
		plate.frame.Position = UDim2.fromOffset(marks.spark.x, marks.spark.y)
		if stars then
			stars.Position = UDim2.fromOffset(marks.star.x, marks.star.y)
		end
	end
	if showName then
		Kit.label({
			Name = "Name",
			Position = UDim2.new(0, 4, 1, -nameH),
			Size = UDim2.new(1, -8, 0, nameH),
			TextSize = (L :: TradeLayout.Layout).textSize,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = name,
			Parent = content,
		})
	end
	local r = rarityOf(rec)
	if stroke and r then
		stroke.Color = r.color
	end
	cell.content = content
end

local function fillVoucher(cell: Cell, stack: TradeView.Stack, note: boolean)
	local key = `voucher:{stack.key}:{stack.count}:{note}`
	if cell.key == key then
		return
	end
	if cell.content then
		cell.content:Destroy()
	end
	cell.key = key
	local content = Kit.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = cell.button,
	})
	TradeVouchers.cell(content, stack.key, stack.count, cell.button.Size.X.Offset, L ~= nil and L.names, note)
	local rim = cell.button:FindFirstChild("Rim") :: UIStroke?
	if rim then
		rim.Color = P.buttonWarm
	end
	cell.content = content
end

-- window ----------------------------------------------------------------------------------------------

local function closeHistory()
	if historyCard then
		historyCard:Destroy()
		historyCard = nil
	end
end

local function destroyWindow()
	if card then
		card:Destroy()
		card = nil
	end
	picker = nil
	table.clear(tabs)
	renderedTab = ""
	table.clear(pickCells)
	table.clear(mineCells)
	table.clear(theirCells)
	headerMine, headerTheirs, statusLabel, readyButton, confirmButton = nil, nil, nil, nil, nil
	statusScroll, noteScroll, giftLabel = nil, nil, nil
	pickerCount = nil
	noteSignature = ""
	L = nil
	HudController.holdTouchControls("trade", false)
	HudController.holdRail("trade", false)
end

local update: () -> ()
local buildPicker: () -> ()

local function sendOffer(list: { string }, vouchers: { [string]: number })
	local submitted = { pets = table.concat(list, ","), vouchers = vouchers }
	pendingOffer = submitted
	if next(vouchers) then
		Net.event("TradeSetOffer"):FireServer(list, vouchers)
	else
		Net.event("TradeSetOffer"):FireServer(list)
	end
	update()
	task.delay(3, function()
		if pendingOffer == submitted then
			pendingOffer = nil
			update()
		end
	end)
end

local function togglePick(uid: string)
	if not view or pendingOffer or view.state == "committing" then
		return
	end
	local list = table.clone(view.me.offer)
	local vouchers = view.me.vouchers or {}
	local i = table.find(list, uid)
	if i then
		table.remove(list, i)
	elseif TradeView.size(list, vouchers) >= TradeLayout.CELLS then
		HudController.toast(UiText.reason["offer full"], "bad")
		return
	else
		table.insert(list, uid)
	end
	sendOffer(list, vouchers)
end

local function changeVoucher(key: string, delta: number)
	if not view or pendingOffer or view.state == "committing" then
		return
	end
	local me = view.me
	local vouchers, reason = TradeView.step(key, delta, me.offer, me.vouchers or {}, me.voucherAvailable)
	if vouchers then
		sendOffer(me.offer, vouchers)
	elseif reason then
		HudController.toast(UiText.reason[reason], "bad")
	end
end

local function newCell(parent: Instance, name: string, r: UiSizes.Rect): Cell
	local b = Kit.new("TextButton", {
		Name = name,
		Position = UDim2.fromOffset(r.x, r.y),
		Size = UDim2.fromOffset(r.w, r.h),
		BackgroundColor3 = P.panelLight,
		BackgroundTransparency = 0.35,
		AutoButtonColor = false,
		Text = "",
		Selectable = true,
		Parent = parent,
	})
	Kit.corner(b, UDim.new(0, UiSizes.CORNER_SMALL))
	Kit.new("UIStroke", {
		Name = "Rim",
		Color = Kit.ICE_RIM,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = b,
	})
	Kit.press(b)
	return { button = b, key = nil, content = nil }
end

local function build()
	destroyWindow()
	if not view then
		return
	end
	local layout = HudController.currentLayout()
	local fw, fh, _, compact = Dialog.fit(host, layout)
	local cw, ch
	if layout then
		cw, ch = HudLayout.card(layout)
		local cover = HudLayout.panelCover(layout)
		HudController.holdTouchControls("trade", cover.touch)
		HudController.holdRail("trade", cover.rail)
	else
		cw, ch = math.min(fw - 24, 600), math.min(fh - 16, 420)
	end
	local lay = TradeLayout.compute(cw, ch, compact)
	L = lay
	local c = Dialog.card(host.root, "TradeWindow", { x = 0, y = 0, w = cw, h = ch }, true)
	card = c
	Dialog.title(
		c,
		lay.title,
		lay.titleSize,
		string.format(T.title, string.format(T.handle, view.them.name, tostring(view.them.user or "?")))
	)
	Dialog.close(c, lay.close, function()
		Net.event("TradeCancel"):FireServer()
	end)
	local function header(r: UiSizes.Rect, nm: string): TextLabel
		return Kit.label({
			Name = nm,
			Position = UDim2.fromOffset(r.x, r.y),
			Size = UDim2.fromOffset(r.w, r.h),
			TextSize = lay.textSize,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = c,
		})
	end
	headerMine = header(lay.mine.header, "HeaderMine")
	headerTheirs = header(lay.theirs.header, "HeaderTheirs")
	for i, r in lay.mine.cells do
		local cell = newCell(c, `Mine{i}`, r)
		cell.button.Activated:Connect(function()
			if view and view.state ~= "committing" then
				local stack = TradeView.stacks(view.me.vouchers)[i - #view.me.offer]
				if stack then
					inspectedVoucher = { key = stack.key, mine = true }
					info = nil
					pickTab = "Vouchers"
				else
					inspectedVoucher = nil
					pickTab = "Pets"
				end
				picking = true
				buildPicker()
				update()
			end
		end)
		mineCells[i] = cell
	end
	local section = lay.theirs.area
	local top = lay.theirs.cells[1].y
	local theirGrid = Kit.new("ScrollingFrame", {
		Name = "TheirOffer",
		Position = UDim2.fromOffset(section.x, top),
		Size = UDim2.fromOffset(section.w, section.y + section.h - top),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollingEnabled = false,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		CanvasSize = UDim2.new(),
		Parent = c,
	})
	noteScroll = theirGrid
	for i, r in lay.theirs.cells do
		local cell = newCell(theirGrid, `Theirs{i}`, { x = r.x - section.x, y = r.y - top, w = r.w, h = r.h })
		cell.button.Activated:Connect(function()
			if not view then
				return
			end
			local rec = view.them.offer[i]
			local stack = TradeView.stacks(view.them.vouchers)[i - #view.them.offer]
			inspectedVoucher = if stack then { key = stack.key, mine = false } else nil
			info = if rec then describe(rec, speciesName(rec)) else nil
			update()
		end)
		theirCells[i] = cell
	end
	local status = Kit.new("ScrollingFrame", {
		Name = "Status",
		Position = UDim2.fromOffset(lay.status.x, lay.status.y),
		Size = UDim2.fromOffset(lay.status.w, lay.status.h),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		CanvasSize = UDim2.new(),
		Parent = c,
	})
	statusScroll = status
	statusLabel = Kit.label({
		Name = "Text",
		Size = UDim2.new(1, -4, 1, 0),
		TextSize = lay.textSize,
		TextWrapped = true,
		TextXAlignment = if lay.actions == "right" then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
		TextYAlignment = if lay.actions == "right" then Enum.TextYAlignment.Bottom else Enum.TextYAlignment.Center,
		Parent = status,
	})
	local gift = TradeLayout.giftWarning(lay)
	giftLabel = Kit.label({
		Name = "GiftWarning",
		Position = UDim2.fromOffset(gift.x, gift.y),
		Size = UDim2.fromOffset(gift.w, gift.h),
		TextSize = lay.textSize,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = P.buttonWarm,
		Text = "You get nothing back.",
		BackgroundColor3 = P.panel,
		BackgroundTransparency = 0,
		Visible = false,
		Parent = c,
	})
	local rb = Kit.textButton("Ready", T.ready, lay.ready.w, lay.ready.h)
	rb.Position = UDim2.fromOffset(lay.ready.x, lay.ready.y)
	rb.TextSize = lay.buttonText
	rb.Parent = c
	rb.Activated:Connect(function()
		if not enabled(rb) or not view then
			return
		end
		if picking then
			picking = false
			buildPicker()
			update()
			return
		end
		if not view.me.ready then
			table.clear(changedIds) -- this player looked at the offer and accepts it as it is
			table.clear(changedVouchers)
		end
		Net.event("TradeReady"):FireServer(not view.me.ready, view.offer)
	end)
	readyButton = rb
	local cb = Kit.textButton("Confirm", T.confirm, lay.confirm.w, lay.confirm.h)
	cb.Position = UDim2.fromOffset(lay.confirm.x, lay.confirm.y)
	cb.TextSize = lay.buttonText
	cb.Parent = c
	cb.Activated:Connect(function()
		if enabled(cb) and view and not picking then
			Net.event("TradeConfirm"):FireServer(view.offer)
		end
	end)
	confirmButton = cb
	-- Done occupies Ready while picking. Use the vacant Confirm slot for the
	-- count, so inspecting an item never pushes it below a short status bar.
	pickerCount = Kit.label({
		Name = "PickerCount",
		Position = cb.Position,
		Size = cb.Size,
		Text = "",
		TextSize = lay.textSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = c,
	})
	if picking then
		buildPicker()
	end
	update()
end

-- Tradeable pets in a scrolling grid. Build models lazily.
buildPicker = function()
	local saved = if picker and renderedTab == pickTab then picker.CanvasPosition else Vector2.zero
	local selected = GuiService.SelectedObject
	local rowName: string? = nil
	local buttonName: string? = nil
	if selected and picker and selected:IsDescendantOf(picker) then
		rowName = if selected.Parent == picker then nil else selected.Parent and selected.Parent.Name
		buttonName = selected.Name
	end
	if picker then
		picker:Destroy()
		picker = nil
	end
	for _, b in tabs do
		b:Destroy()
	end
	table.clear(tabs)
	table.clear(pickCells)
	local lay = L
	if not picking or not card or not lay then
		if picking == false and readyButton and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = readyButton
		end
		return
	end
	renderedTab = pickTab
	local sections = TradeLayout.pickerTabs(lay.sections)
	local area = sections.body
	local activeTab: TextButton? = nil
	for i, name in { "Pets", "Vouchers" } do
		local r = if i == 1 then sections.pets else sections.vouchers
		local tab = Kit.textButton(name .. "Tab", name, r.w, r.h, if pickTab == name then P.button else P.panelLight)
		tab.Position = UDim2.fromOffset(r.x, r.y)
		tab.TextSize = lay.buttonText
		tab.ZIndex = 6
		tab.Parent = card
		if name == pickTab then
			activeTab = tab
		end
		tab.Activated:Connect(function()
			if pickTab ~= name then
				pickTab = name
				inspectedVoucher = nil
				info = nil
				buildPicker()
				update()
			end
		end)
		table.insert(tabs, tab)
	end
	local ids: { string } = {}
	local voucherKeys: { string } = {}
	local me = view.me
	local offeredVouchers = me.vouchers or {}
	if pickTab == "Vouchers" then
		voucherKeys = TradeView.picker(me.voucherAvailable, offeredVouchers)
	else
		for id, rec in ProfileController.pets do
			if (rec.fz or TradeLogic.offerBlock({ pets = ProfileController.pets }, id) == nil) and species(rec) then
				table.insert(ids, id)
			end
		end
		table.sort(ids, function(a: string, b: string): boolean
			local ra, rb = ProfileController.pets[a], ProfileController.pets[b]
			local ta, tb = (rarityOf(ra) or { tier = 0 }).tier, (rarityOf(rb) or { tier = 0 }).tier
			if ta ~= tb then
				return ta > tb
			end
			if (ra.sk or 0) ~= (rb.sk or 0) then
				return (ra.sk or 0) > (rb.sk or 0)
			end
			return a < b
		end)
	end
	local PK = TradeLayout.picker(area, #ids)
	local cell = PK.cell
	local voucherRows, voucherH = TradeLayout.voucherRows(area.w - 8, #voucherKeys)
	local canvasH = if pickTab == "Vouchers" then voucherH else PK.h
	local sf = Kit.new("ScrollingFrame", {
		Name = "Picker",
		Position = UDim2.fromOffset(area.x, area.y),
		Size = UDim2.fromOffset(area.w, area.h),
		BackgroundColor3 = P.panel,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, canvasH),
		ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 5,
		Parent = card,
	})
	picker = sf
	local function focus()
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
			return
		end
		local parent = if rowName then sf:FindFirstChild(rowName) else sf
		local target = if parent and buttonName then parent:FindFirstChild(buttonName) else nil
		GuiService.SelectedObject = if target
				and target:IsA("GuiButton")
				and target.Selectable
			then target
			else activeTab
	end
	sf.CanvasPosition = Vector2.new(0, math.min(saved.Y, math.max(0, canvasH - area.h)))
	if #voucherKeys > 0 then
		local available = me.voucherAvailable or {}
		for i, key in voucherKeys do
			local have = available[key] or 0
			local offered = offeredVouchers[key] or 0
			local room = offered > 0 or TradeView.size(me.offer, offeredVouchers) < TradeLayout.CELLS
			TradeVouchers.pickerRow(
				sf,
				voucherRows[i],
				key,
				have,
				offered,
				have > 0 and offered < Vouchers.TRADE_MAX and room,
				offered > 0,
				function(delta)
					changeVoucher(key, delta)
				end
			)
		end
		focus()
		return
	end
	if PK.none then
		local r = PK.none :: UiSizes.Rect
		Kit.label({
			Name = "None",
			Position = UDim2.fromOffset(r.x, r.y),
			Size = UDim2.fromOffset(r.w, r.h),
			TextSize = lay.textSize,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = if pickTab == "Vouchers" then "No paid vouchers available to offer." else T.none,
			TextWrapped = true,
			ZIndex = 6,
			Parent = sf,
		})
		focus()
		return
	end
	local cellsById: { [string]: Cell } = {}
	local positions: { [string]: number } = {}
	for i, id in ids do
		local r = PK.pets[i]
		local entry = newCell(sf, `Pick_{id}`, r)
		entry.button.ZIndex = 6
		if ProfileController.pets[id].fz then
			entry.button.Interactable = false
			local veil = Kit.new("Frame", {
				Name = "UnderReview",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.fromRGB(64, 72, 86),
				BackgroundTransparency = 0.38,
				ZIndex = 10,
				Parent = entry.button,
			})
			Kit.corner(veil, UDim.new(0, 8))
			local loop = Kit.new("Frame", {
				Position = UDim2.fromOffset(8, 6),
				Size = UDim2.fromOffset(10, 11),
				BackgroundTransparency = 1,
				ZIndex = 11,
				Parent = veil,
			})
			Kit.corner(loop, UDim.new(0.5, 0))
			Kit.new("UIStroke", { Color = P.text, Thickness = 2, Parent = loop })
			local body = Kit.new("Frame", {
				Position = UDim2.fromOffset(5, 12),
				Size = UDim2.fromOffset(16, 11),
				BackgroundColor3 = P.text,
				ZIndex = 11,
				Parent = veil,
			})
			Kit.corner(body, UDim.new(0, 2))
		else
			entry.button.Activated:Connect(function()
				local current = ProfileController.pets[id]
				if current and not current.fz then
					togglePick(id)
				end
			end)
			pickCells[id] = entry.button
		end
		cellsById[id] = entry
		positions[id] = r.y
	end
	-- build the models of the rows in view (and one row around); scrolling builds more
	local function lazy()
		local top = sf.CanvasPosition.Y - cell
		local bottom = sf.CanvasPosition.Y + area.h + cell
		for id, y in positions do
			if y + cell >= top and y <= bottom then
				local rec = ProfileController.pets[id]
				if rec then
					fill(cellsById[id], rec, ownName(rec))
				end
			end
		end
	end
	sf:GetPropertyChangedSignal("CanvasPosition"):Connect(lazy)
	lazy()
	focus()
end

local function stateText(side: any): string
	if side.confirmed then
		return T.confirmed
	elseif side.ready then
		return T.isReady
	end
	return T.waiting
end

local function drawStatus(line: string, gift: boolean)
	local label, scroll, layout = statusLabel, statusScroll, L
	if not label or not scroll or not layout then
		return
	end
	if giftLabel then
		giftLabel.Visible = gift
	end
	local status = table.clone(layout.status)
	if gift then
		local warning = TradeLayout.giftWarning(layout)
		if layout.actions == "right" then
			status.h = math.max(18, warning.y - status.y)
		elseif HudLayout.overlaps(status, warning) then
			status.y = warning.y - status.h
		end
	end
	local pos = UDim2.fromOffset(status.x, status.y)
	local size = UDim2.fromOffset(status.w, status.h)
	if label.Text == line and scroll.Position == pos and scroll.Size == size then
		return
	end
	scroll.Position = pos
	scroll.Size = size
	local h = math.max(status.h, Dialog.measure(line, layout.textSize, status.w - 4, false) + 2)
	label.Text = line
	label.Size = UDim2.new(1, -4, 0, h)
	scroll.CanvasSize = UDim2.fromOffset(0, h)
	scroll.ScrollingEnabled = h > status.h
	scroll.CanvasPosition = Vector2.zero
end

local function selectionLine(): string
	local selected = inspectedVoucher
	if not selected then
		return info or ""
	end
	local side = if selected.mine then view.me else view.them
	local count = if side.vouchers then side.vouchers[selected.key] else nil
	if not count then
		return ""
	end
	local description = TradeView.describe(selected.key, count)
	local note = if selected.mine then nil else TradeView.note(view.me.incomingVoucherNotes, selected.key)
	return if note then `{note}\n{description}` else description
end

local function drawPrivateNotes(stacks: { TradeView.Stack }, notes: any, slots: number)
	local scroll, layout = noteScroll, L
	if not scroll or not layout then
		return
	end
	local lines: { string } = {}
	for _, stack in stacks do
		local detail = TradeView.note(notes, stack.key)
		if detail then
			table.insert(lines, `{Vouchers.byKey[stack.key].name}: {detail}`)
		end
	end
	local signature = if #lines > 0 then `{slots}:{table.concat(lines, "\n")}` else ""
	if signature == noteSignature then
		return
	end
	noteSignature = signature
	local previous = scroll:FindFirstChild("PrivateNotes")
	if previous then
		previous:Destroy()
	end
	local y = TradeLayout.incomingNoteTop(layout.theirs, slots)
	for i, cell in theirCells do
		cell.button.Visible = i <= slots or #lines == 0 or cell.button.Position.Y.Offset < y
	end
	local height = scroll.Size.Y.Offset
	if #lines > 0 then
		local width = layout.theirs.area.w - 8
		local holder = Kit.new("Frame", {
			Name = "PrivateNotes",
			Size = UDim2.new(1, -8, 0, 0),
			Position = UDim2.fromOffset(4, y),
			BackgroundTransparency = 1,
			Parent = scroll,
		})
		local total = 0
		for _, line in lines do
			local h = Dialog.measure(line, layout.textSize, width, false)
			Kit.label({
				Name = "VoucherNote",
				Position = UDim2.fromOffset(0, total),
				Size = UDim2.fromOffset(width, h),
				Text = line,
				TextWrapped = true,
				TextSize = layout.textSize,
				TextColor3 = P.buttonWarm,
				Parent = holder,
			})
			total += h + 4
		end
		holder.Size = UDim2.fromOffset(width, total)
		height = math.max(height, y + total)
	end
	scroll.CanvasSize = UDim2.fromOffset(0, height)
	scroll.ScrollingEnabled = height > scroll.Size.Y.Offset
end

update = function()
	if not view or not card or not L then
		return
	end
	local me, them = view.me, view.them
	local mine, theirs = TradeView.stacks(me.vouchers), TradeView.stacks(them.vouchers)
	local gift = not picking
		and view.state ~= "committing"
		and TradeView.gift(me.offer, me.vouchers, them.offer, them.vouchers)
	if headerMine then
		headerMine.Text = `{T.you}   {stateText(me)}`
		headerMine.Visible = not picking
	end
	if headerTheirs then
		headerTheirs.Text = `{them.name}   {stateText(them)}`
		headerTheirs.Visible = not picking
	end
	if noteScroll then
		noteScroll.Visible = not picking and not gift
	end
	for i, cell in mineCells do
		local uid = me.offer[i]
		local rec = uid and ProfileController.pets[uid]
		local stack = mine[i - #me.offer]
		if stack then
			fillVoucher(cell, stack, false)
		else
			fill(cell, rec, if rec then ownName(rec) else nil)
		end
		cell.button.Visible = not picking
		cell.button.Text = if uid or stack then "" else "+"
		cell.button.TextSize = 32
		cell.button.TextColor3 = P.text
		cell.button.FontFace = Theme.font.display
	end
	for i, cell in theirCells do
		local rec = them.offer[i]
		local stack = theirs[i - #them.offer]
		if stack then
			fillVoucher(cell, stack, TradeView.note(me.incomingVoucherNotes, stack.key) ~= nil)
		else
			fill(cell, rec, if rec then speciesName(rec) else nil)
		end
		cell.button.BackgroundTransparency = if rec or stack then 0.35 else 0.7
		cell.button.Selectable = rec ~= nil or stack ~= nil
		local rim = cell.button:FindFirstChild("Rim") :: UIStroke?
		if rim then
			local hot = (rec ~= nil and changedIds[rec.id] == true) or (stack and changedVouchers[stack.key] == true)
			local r = if rec then rarityOf(rec) else nil
			rim.Thickness = if hot then 4 else 2
			rim.Color = if hot or stack then P.buttonWarm elseif r then r.color else Kit.ICE_RIM
		end
	end
	drawPrivateNotes(theirs, me.incomingVoucherNotes, #them.offer + #theirs)
	-- the picker's selection marks
	local offered: { [string]: boolean } = {}
	for _, uid in me.offer do
		offered[uid] = true
	end
	for id, b in pickCells do
		local rim = b:FindFirstChild("Rim") :: UIStroke?
		if rim then
			rim.Thickness = if offered[id] then 4 else 2
			if offered[id] then
				rim.Color = P.good
			end
		end
		b.BackgroundTransparency = if offered[id] then 0.05 else 0.35
	end
	local committing = view.state == "committing"
	local counting = view.state == "countdown"
	if pickerCount then
		pickerCount.Visible = picking
		pickerCount.Text = `{#me.offer + #mine} / {TradeLayout.CELLS}`
	end
	if picking then
		setButton(readyButton, T.done, true, P.button)
		if confirmButton then
			confirmButton.Visible = false
		end
		drawStatus(selectionLine(), false)
		return
	end
	if confirmButton then
		confirmButton.Visible = true
	end
	local held = os.clock() < holdUntil
	setButton(
		readyButton,
		if me.ready then T.unready else T.ready,
		not committing and not pendingOffer and not (held and not me.ready),
		P.button
	)
	local canConfirm = me.ready
		and them.ready
		and not me.confirmed
		and not counting
		and not committing
		and not held
		and not pendingOffer
	setButton(confirmButton, if me.confirmed then T.confirmed else T.confirm, canConfirm, P.good)
	local line = selectionLine()
	if committing then
		line = T.committing
	elseif counting then
		local left = math.max(0, (view.endsAt or 0) - os.clock())
		line = string.format(T.countdown, math.ceil(left))
	elseif held then
		line = T.theyChanged
	end
	drawStatus(line, gift)
end

-- request card -----------------------------------------------------------------------------------------

-- Thawing (Thaw focus) or chasing the player's own runner: no request card over it (audit #5).
local function busy(): boolean
	return HudController.mode() == "focus" or CatchController.chasing()
end

local function closeRequest()
	if requestCard then
		requestCard:Destroy()
		requestCard = nil
	end
	request = nil
end

local function showRequest(req: Request)
	closeRequest()
	request = req
	local layout = HudController.currentLayout()
	local fw, fh, _, compact = Dialog.fit(reqHost, layout)
	local R = TradeLayout.request(fw, compact)
	local r = if layout
		then HudLayout.popupRect(layout, R.w, R.h)
		else { x = (fw - R.w) / 2, y = (fh - R.h) / 2, w = R.w, h = R.h }
	local c = Dialog.card(reqHost.root, "TradeRequest", r)
	requestCard = c
	Kit.label({
		Name = "Title",
		Position = UDim2.fromOffset(R.title.x, R.title.y),
		Size = UDim2.fromOffset(R.title.w, R.title.h),
		FontFace = Theme.font.display,
		TextSize = R.textSize,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = string.format(T.request, string.format(T.handle, req.name, req.user)),
		Parent = c,
	})
	local barBack = Kit.new("Frame", {
		Name = "Bar",
		Position = UDim2.fromOffset(R.bar.x, R.bar.y),
		Size = UDim2.fromOffset(R.bar.w, R.bar.h),
		BackgroundColor3 = P.stroke,
		Parent = c,
	})
	Kit.corner(barBack, UDim.new(0, 3))
	local bar = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = P.frost,
		Parent = barBack,
	})
	Kit.corner(bar, UDim.new(0, 3))
	local accept = Kit.textButton("Accept", T.accept, R.accept.w, R.accept.h, P.good)
	accept.Position = UDim2.fromOffset(R.accept.x, R.accept.y)
	accept.Parent = c
	local decline = Kit.textButton("Decline", T.decline, R.decline.w, R.decline.h, P.panelLight)
	decline.Position = UDim2.fromOffset(R.decline.x, R.decline.y)
	decline.Parent = c
	accept.Activated:Connect(function()
		Net.event("TradeRespond"):FireServer(req.id, true)
		closeRequest()
	end)
	decline.Activated:Connect(function()
		Net.event("TradeRespond"):FireServer(req.id, false)
		closeRequest()
	end)
	task.spawn(function()
		while requestCard == c do
			local left = math.max(0, req.ttl - (os.clock() - req.at))
			bar.Size = UDim2.fromScale(left / req.ttl, 1)
			if left <= 0 then
				closeRequest()
				return
			end
			task.wait(0.1)
		end
	end)
end

-- history ---------------------------------------------------------------------------------------------

local function historyLine(list: any, vouchers: any): string
	local parts: { string } = {}
	if type(list) == "table" then
		for _, p in list do
			local s = PetsConfig.byId[p.sp]
			table.insert(parts, `{if s then s.name else "?"} {SparkLogic.letter(p.sk)}`)
		end
	end
	for _, line in TradeView.history(vouchers) do
		table.insert(parts, line)
	end
	return if #parts > 0 then table.concat(parts, ", ") else "-"
end

-- The trade history (last 20, newest first): partner, date, what went each way with Spark grades.
function TradeController.openHistory()
	closeHistory()
	HudController.close()
	local layout = HudController.currentLayout()
	local fw, fh, _, compact = Dialog.fit(host, layout)
	local cw, ch = math.min(fw - 24, 600), math.min(fh - 16, 420)
	if layout then
		cw, ch = HudLayout.card(layout)
	end
	local c = Dialog.card(host.root, "TradeHistory", { x = 0, y = 0, w = cw, h = ch }, true)
	historyCard = c
	local text = UiSizes.text(compact)
	Dialog.title(c, UiSizes.titleRect(cw), text.title, T.history)
	Dialog.close(c, UiSizes.closeRect(cw), closeHistory)
	local list = Kit.new("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(UiSizes.PAD, UiSizes.HEADER),
		Size = UDim2.fromOffset(cw - 2 * UiSizes.PAD, ch - UiSizes.HEADER - UiSizes.PAD),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 6,
		Parent = c,
	})
	Kit.new(
		"UIListLayout",
		{ Padding = UDim.new(0, UiSizes.GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list }
	)
	local entries = ProfileController.state.tradeHistory
	if type(entries) ~= "table" or #entries == 0 then
		Kit.label({
			Name = "Empty",
			Size = UDim2.new(1, 0, 0, 40),
			TextSize = text.body,
			Text = T.historyEmpty,
			Parent = list,
		})
		return
	end
	for i, e in entries do
		if type(e) ~= "table" then
			continue
		end
		local when = if type(e.at) == "number" then os.date("%Y-%m-%d", e.at) else ""
		Kit.label({
			Name = `Entry{i}`,
			LayoutOrder = i,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextSize = text.caption,
			TextWrapped = true,
			Text = `{tostring(e.name or "?")}  {when}\n{T.gave}: {historyLine(e.gave, e.gaveVouchers)}\n{T.got}: {historyLine(
				e.got,
				e.gotVouchers
			)}`,
			Parent = list,
		})
	end
end

function TradeController.isOpen(): boolean
	return card ~= nil
end

-- prompts ---------------------------------------------------------------------------------------------

local prompts: { [Player]: ProximityPrompt } = {}
local lastTrigger = 0

local function attach(other: Player, character: Model)
	local old = prompts[other]
	if old then
		old:Destroy()
	end
	local rootPart = character:WaitForChild("HumanoidRootPart", 10)
	if not rootPart or other.Parent ~= Players then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TradePrompt"
	prompt.ActionText = T.prompt
	prompt.ObjectText = other.DisplayName
	prompt.MaxActivationDistance = TradeLogic.PROMPT_RANGE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.T
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.Enabled = false
	prompt.Triggered:Connect(function()
		if os.clock() - lastTrigger < 1 then
			return
		end
		lastTrigger = os.clock()
		Net.event("TradeInvite"):FireServer(other.UserId)
	end)
	prompt.Parent = rootPart
	prompts[other] = prompt
end

local function track(other: Player)
	if other == LOCAL then
		return
	end
	other.CharacterAdded:Connect(function(character)
		attach(other, character)
	end)
	if other.Character then
		task.spawn(attach, other, other.Character)
	end
end

-- Holds an open request card back when focus or a chase begins, and shows a held one when it ends.
local function stepRequest()
	local open = request
	if open and requestCard and busy() then
		closeRequest()
		heldRequest = open
	end
	local held = heldRequest
	if held then
		local step = TradeLogic.requestStep(os.clock() - held.at, held.ttl, busy() or card ~= nil)
		if step ~= "hold" then
			heldRequest = nil
		end
		if step == "show" then
			showRequest(held)
		end
	end
end

local function refreshPrompts()
	local mine = LOCAL:GetAttribute("TradeOpen") == true
		and LOCAL:GetAttribute("Trading") ~= true
		and not busy()
		and card == nil
	for other, prompt in prompts do
		if other.Parent ~= Players or not prompt.Parent then
			prompts[other] = nil
			continue
		end
		prompt.Enabled = mine and other:GetAttribute("TradeOpen") == true and other:GetAttribute("Trading") ~= true
	end
end

-- events ------------------------------------------------------------------------------------------------

local function onSync(kind: any, payload: any)
	if type(payload) ~= "table" then
		return
	end
	if kind == "invite" then
		if card or type(payload.id) ~= "string" then
			return
		end
		if blocked[tonumber(payload.from) or 0] then
			Net.event("TradeRespond"):FireServer(payload.id, false) -- a blocked user: declined, no card (audit L5)
			return
		end
		local req: Request = {
			id = payload.id,
			from = tonumber(payload.from) or 0,
			name = tostring(payload.name or "?"),
			user = tostring(payload.user or "?"),
			at = os.clock(),
			ttl = tonumber(payload.ttl) or TradeLogic.INVITE_TTL,
		}
		if busy() then
			heldRequest = req -- shown once the thaw or chase ends (stepRequest)
		else
			showRequest(req)
		end
	elseif kind == "inviteGone" then
		local held = heldRequest
		if held and held.id == payload.id then
			heldRequest = nil
		elseif request and request.id == payload.id then
			closeRequest()
		elseif payload.name and payload.reason == "declined" then
			HudController.toast(string.format(T.declined, tostring(payload.name)), "info")
		elseif payload.name and payload.reason == "expired" then
			HudController.toast(string.format(T.expired, tostring(payload.name)), "info")
		end
	elseif kind == "sent" then
		HudController.toast(string.format(T.sent, tostring(payload.name or "?")), "info")
	elseif kind == "session" then
		local first = view == nil or view.id ~= payload.id
		local theirs: { string } = {}
		local theirVouchers = payload.them.vouchers or {}
		if type(payload.them) == "table" and type(payload.them.offer) == "table" then
			for _, rec in payload.them.offer do
				table.insert(theirs, tostring(rec.id))
			end
		end
		if first then
			holdUntil = 0
			table.clear(changedIds)
			table.clear(changedVouchers)
			pendingOffer = nil
		elseif
			table.concat(theirs, ",") ~= table.concat(lastTheirs, ",")
			or TradeView.voucherChanged(lastTheirVouchers, theirVouchers)
		then
			-- the partner changed the offer (audit M1): hold Ready and Confirm, mark the new cards
			holdUntil = os.clock() + TradeLogic.READY_HOLD
			local before: { [string]: boolean } = {}
			for _, id in lastTheirs do
				before[id] = true
			end
			for _, id in theirs do
				if not before[id] then
					changedIds[id] = true
				end
			end
			for _, stack in TradeView.stacks(theirVouchers) do
				if lastTheirVouchers[stack.key] ~= stack.count then
					changedVouchers[stack.key] = true
				end
			end
		end
		lastTheirs = theirs
		lastTheirVouchers = theirVouchers
		view = payload
		local pending = pendingOffer
		if
			pending
			and pending.pets == table.concat(payload.me.offer, ",")
			and not TradeView.voucherChanged(pending.vouchers, payload.me.vouchers)
		then
			pendingOffer = nil
		end
		view.endsAt = if type(payload.endsIn) == "number" then os.clock() + payload.endsIn else nil
		if first then
			closeRequest()
			closeHistory()
			HudController.close()
			picking = false
			info = nil
			inspectedVoucher = nil
			build()
		else
			if picking then
				buildPicker() -- selection marks follow the server's offer
			end
			update()
		end
	elseif kind == "closed" or kind == "done" then
		view = nil
		picking = false
		info = nil
		inspectedVoucher = nil
		pendingOffer = nil
		destroyWindow()
		if kind == "done" then
			HudController.toast(T.tradedToast, "good")
		else
			local reason = tostring(payload.reason or "default")
			local text = T.closed[reason] or T.closed.default
			if reason == "left" then
				text = string.format(text, tostring(payload.name or "?"))
			end
			if reason ~= "cancelled" or payload.name ~= nil then
				HudController.toast(text, if reason == "checking" then "info" else "bad")
			end
		end
	end
end

function TradeController.init()
	host = Dialog.host("Trade", 12)
	reqHost = Dialog.host("TradeRequest", 13)
	Net.event("TradeSync").OnClientEvent:Connect(onSync)
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if kind == "reject" and type(payload) == "table" and payload.remote == "TradeSetOffer" then
			pendingOffer = nil
			update()
		end
	end)
	-- Thaw focus closes the HUD's windows: hide an open request card at once, not on the next tick
	HudController.onClose(stepRequest)
	host.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if card then
			build()
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function()
		if card then
			build()
		end
	end)
end

-- The users this player blocked (audit L5): StarterGui GetCore "GetBlockedUserIds" (a list of UserIds),
-- kept current by the core PlayerBlockedEvent / PlayerUnblockedEvent. GetCore can fail while the core
-- scripts load, so each is tried a few times.
local function trackBlocked()
	local function core(name: string): any
		for _ = 1, 10 do
			local ok, value = pcall(function(): any
				return StarterGui:GetCore(name)
			end)
			if ok and value ~= nil then
				return value
			end
			task.wait(1)
		end
		return nil
	end
	local function idOf(who: any): number?
		if typeof(who) == "Instance" and who:IsA("Player") then
			return who.UserId
		end
		return tonumber(who)
	end
	task.spawn(function()
		local list = core("GetBlockedUserIds")
		if type(list) == "table" then
			for _, id in list do
				local n = tonumber(id)
				if n then
					blocked[n] = true
				end
			end
		end
	end)
	local events: { { name: string, on: boolean } } =
		{ { name = "PlayerBlockedEvent", on = true }, { name = "PlayerUnblockedEvent", on = false } }
	for _, e in events do
		local on = e.on
		task.spawn(function()
			local event = core(e.name)
			if typeof(event) == "Instance" and event:IsA("BindableEvent") then
				event.Event:Connect(function(who: any)
					local id = idOf(who)
					if id then
						blocked[id] = on
					end
				end)
			end
		end)
	end
end

function TradeController.start(_snapshot: { [string]: any })
	trackBlocked()
	for _, p in Players:GetPlayers() do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(p)
		local prompt = prompts[p]
		if prompt then
			prompt:Destroy()
		end
		prompts[p] = nil
	end)
	ProfileController.onChanged(function(what)
		if what == "pets" and card then
			if picking then
				buildPicker()
			end
			update()
		end
	end)
	-- prompts and the countdown line at 5 Hz (cheap: one attribute read per player)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		refreshPrompts()
		stepRequest()
		local holding = holdUntil > 0 and os.clock() < holdUntil + 0.3 -- one more update re-enables the buttons
		if card and view and (view.state == "countdown" or holding) then
			update()
		end
	end)
end

return TradeController
