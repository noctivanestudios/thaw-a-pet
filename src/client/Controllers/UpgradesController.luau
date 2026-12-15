--!strict
-- Upgrades panel (GAME_SPEC §8 Upgrades screen, UPG-01): one card per track (Heater, Thaw Speed
-- (rev 90, was Beam Width), Speed, Net, Exhibit Slots, Bestiary Research since ALB-01 rev 35, Follow Slots since FOL-02 rev 60,
-- and since rev 106 (OVH-03) the tool rows Cooling, Overheat Limit, hidden until Amber)
-- with the level, "before -> after", what the next level does, and a buy button with the price, greyed
-- out with the reason when the player cannot buy it. A follow slot whose zone is locked reads "Opens in
-- <zone>" and shows no button (no price). The texts come from Logic/UpgradeLogic.card, the same rules
-- the server checks; the server decides every purchase (BuyUpgrade) and the card refreshes from the
-- next state sync. Geometry: Logic/UpgradesLayout (on narrow portrait frames the button goes under the
-- text). Opened from the HUD rail's Upgrades button (HudController.registerPanel). Also hides the
-- backpack hotbar: the held heater is the only Tool and must never be unequipped from a hotbar slot
-- (Systems/HeaterTool).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Format = require(ReplicatedStorage.Shared.Format)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local UpgradeLogic = require(ReplicatedStorage.Shared.Logic.UpgradeLogic)
local UpgradesLayout = require(ReplicatedStorage.Shared.Logic.UpgradesLayout)
local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local HeaterModels = require(ReplicatedStorage.Shared.HeaterModels)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local UpgradesController = {}
UpgradesController.order = 25

local P = Theme.palette
local T = UiText.upgrades
local L = UpgradesLayout
local S = UpgradesLayout.TEXT

local GAP = L.GAP -- between cards and between a card's columns (gap rule: max(12, 0.2 x 56))
local PAD = L.PAD
local BADGE = L.BADGE
local BUTTON_W, BUTTON_H = L.BUTTON_W, L.BUTTON_H
local PENDING_TIMEOUT = 3

type CardUi = {
	frame: Frame,
	top: Frame, -- badge, text and (side by side) the button
	buyRow: Frame, -- the button under the text (stacked)
	text: Frame,
	title: TextLabel,
	line: TextLabel,
	note: TextLabel,
	button: TextButton,
	price: TextLabel,
	coin: Frame,
	need: TextLabel,
	level: TextLabel?,
	viewport: ViewportFrame?,
	shownTier: number?,
	stacked: boolean?,
}

local cards: { [string]: CardUi } = {}
local pending: { [string]: { level: number, at: number } } = {}
local shown: { [string]: UpgradeLogic.Card } = {}

local function profileView(): { [string]: any }
	return ProfileController.state
end

local function perks(): any
	local p = ProfileController.state.perks
	return if type(p) == "table" then p else nil
end

-- Shows the heater of `tier` in the card's ViewportFrame (the next heater, or the last one at max).
local function renderHeater(vp: ViewportFrame, tier: number)
	vp:ClearAllChildren()
	local model = Instance.new("Model")
	HeaterModels.build(tier, model, nil, true)
	model.Parent = vp
	local cf, size = model:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local distance = size.Magnitude / (2 * math.tan(math.rad(cam.FieldOfView / 2))) * 1.05
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(1, 0.35, -0.25).Unit * distance, cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
end

local function showHeater(ui: CardUi, tier: number)
	local vp = ui.viewport
	if not vp or ui.shownTier == tier then
		return
	end
	ui.shownTier = tier
	renderHeater(vp, tier)
end

-- Whether the panel's cards are too narrow for the button beside the text (UpgradesLayout).
local function stackedNow(): boolean
	local l = HudController.currentLayout()
	if not l then
		return false
	end
	local cardW = HudLayout.card(l)
	return L.stacked(L.cardWidth(cardW - 2 * UiSizes.PAD))
end

-- Puts the button beside the text (top right) or under it (right-aligned), the shortfall under the
-- button either way.
local function arrange(ui: CardUi, stacked: boolean)
	if ui.stacked == stacked then
		return
	end
	ui.stacked = stacked
	local holder = if stacked then ui.buyRow else ui.top
	ui.button.Parent = holder
	ui.button.Position = UDim2.fromScale(1, 0)
	ui.need.Parent = holder
	ui.need.Position = UDim2.new(1, 0, 0, BUTTON_H + L.NEED_GAP)
	ui.buyRow.Visible = stacked and ui.button.Visible
	ui.text.Size = UDim2.new(1, -(if stacked then BADGE + GAP else BADGE + GAP + BUTTON_W + GAP), 0, 0)
	ui.title.TextWrapped = stacked
	ui.title.TextTruncate = if stacked then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd
end

local function refreshCard(kind: UpgradeLogic.Kind)
	local ui = cards[kind]
	if not ui then
		return
	end
	local card = UpgradeLogic.card(profileView(), kind, perks())
	shown[kind] = card
	-- rev 106 (OVH-03-AC5): the tool rows stay out of the list until Amber opens
	ui.frame.Visible = not card.hidden
	local wait: { level: number, at: number }? = pending[kind]
	if wait and (card.level >= wait.level or os.clock() - wait.at > PENDING_TIMEOUT) then
		pending[kind] = nil
		wait = nil
	end
	arrange(ui, stackedNow())
	ui.title.Text = card.title
	ui.line.Text = card.line
	ui.note.Text = card.note
	-- an empty note (heater, Thaw Speed, the tool rows: rev 90, rev 123, rev 118) takes no line or gap
	ui.note.Visible = card.note ~= ""
	ui.need.Text = card.need or ""
	ui.need.Visible = card.need ~= nil and not card.locked
	if ui.level then
		ui.level.Text = `{card.level}/{card.max}`
	end
	if kind == "heater" then
		showHeater(ui, if card.maxed then card.level else card.level + 1)
	end
	-- a follow slot whose zone is locked: the line names the zone, no button and no price (§8 rev 60)
	ui.button.Visible = not card.locked
	ui.buyRow.Visible = ui.stacked == true and not card.locked
	-- Reserve the fixed controls even before offscreen text has been measured.
	-- AutomaticSize can still grow the card for wrapped lines.
	local buyHeight = BUTTON_H + (if ui.need.Visible then L.NEED_GAP + L.NEED_H else 0)
	local topHeight = if ui.stacked or card.locked then BADGE else math.max(BADGE, buyHeight)
	local extraHeight = if ui.buyRow.Visible then GAP + buyHeight else 0
	ui.buyRow.Size = UDim2.new(1, 0, 0, buyHeight)
	ui.top.Size = UDim2.new(1, 0, 0, topHeight)
	ui.frame.Size = UDim2.new(1, -GAP, 0, 2 * PAD + topHeight + extraHeight)
	local canBuy = card.affordable and wait == nil
	ui.button.BackgroundColor3 = if canBuy then P.good else P.buttonDisabled
	ui.button.AutoButtonColor = false
	if card.maxed then
		ui.price.Text = T.max
		ui.coin.Visible = false
	elseif wait then
		ui.price.Text = "..."
		ui.coin.Visible = false
	else
		ui.price.Text = Format.coins(card.price or 0)
		ui.coin.Visible = true
	end
end

local function refreshAll()
	for _, kind in UpgradeLogic.KINDS do
		refreshCard(kind :: UpgradeLogic.Kind)
	end
end

local function buy(kind: UpgradeLogic.Kind)
	local card = shown[kind]
	if not card or pending[kind] then
		return
	end
	if not card.affordable then
		local text = if card.reason then UiText.reason[card.reason] else nil
		HudController.toast(text or UiText.reason.default, "bad")
		return
	end
	pending[kind] = { level = card.level + 1, at = os.clock() }
	Net.event("BuyUpgrade"):FireServer(kind, card.level + 1)
	refreshCard(kind)
	task.delay(PENDING_TIMEOUT + 0.1, function()
		refreshCard(kind)
	end)
end

local function label(parent: Instance, name: string, order: number, size: number, font: Font, wrap: boolean): TextLabel
	return Kit.label({
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = wrap,
		TextSize = size,
		FontFace = font,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Parent = parent,
	})
end

local function makeCard(body: Instance, kind: UpgradeLogic.Kind, order: number): CardUi
	local frame = Kit.new("Frame", {
		Name = kind,
		LayoutOrder = order,
		Size = UDim2.new(1, -GAP, 0, 2 * PAD + BADGE),
		AutomaticSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true,
		BackgroundColor3 = P.panelLight,
		Parent = body,
	})
	Kit.corner(frame)
	Kit.frost(frame, nil, true)
	Kit.new("UIPadding", {
		PaddingTop = UDim.new(0, PAD),
		PaddingBottom = UDim.new(0, PAD),
		PaddingLeft = UDim.new(0, PAD),
		PaddingRight = UDim.new(0, PAD),
		Parent = frame,
	})
	-- the top row (badge, text, button beside the text) and, on narrow cards, the button row under it
	Kit.new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	local top = Kit.new("Frame", {
		Name = "Top",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, BADGE),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local buyRow = Kit.new("Frame", {
		Name = "BuyRow",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, BUTTON_H),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = frame,
	})

	-- left: the next heater's model, or the level plate
	local badge = Kit.new("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(BADGE, BADGE),
		BackgroundColor3 = P.panel,
		Parent = top,
	})
	Kit.corner(badge)
	local ui: CardUi = {
		frame = frame,
		top = top,
		buyRow = buyRow,
		text = nil :: any,
		title = nil :: any,
		line = nil :: any,
		note = nil :: any,
		button = nil :: any,
		price = nil :: any,
		coin = nil :: any,
		need = nil :: any,
	}
	if kind == "heater" then
		ui.viewport = Kit.new("ViewportFrame", {
			Name = "Model",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(190, 196, 210),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1, -0.5),
			Parent = badge,
		})
	else
		ui.level = Kit.label({
			Name = "Level",
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = Theme.font.display,
			TextSize = S.level,
			Text = "",
			Parent = badge,
		})
	end

	-- middle: title, before -> after, what it does or why not
	local text = Kit.new("Frame", {
		Name = "Text",
		Position = UDim2.fromOffset(BADGE + GAP, 0),
		Size = UDim2.new(1, -(BADGE + GAP + BUTTON_W + GAP), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = top,
	})
	Kit.new(
		"UIListLayout",
		{ Padding = UDim.new(0, L.LINE_GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = text }
	)
	ui.text = text
	ui.title = label(text, "Title", 1, S.title, Theme.font.display, false)
	ui.title.TextTruncate = Enum.TextTruncate.AtEnd
	ui.line = label(text, "Line", 2, S.line, Theme.font.bodyBold, true)
	ui.note = label(text, "Note", 3, S.note, Theme.font.body, true)

	-- right: the buy button (price with a coin, MAX, or ... while the server answers)
	local button = Kit.textButton("Buy", "", BUTTON_W, BUTTON_H, P.good)
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.fromScale(1, 0)
	button.Parent = top
	local coin = Kit.new("Frame", {
		Name = "Coin",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		Parent = button,
	})
	Kit.icons.Coin(coin, P.coins, P.panel)
	local price = Kit.label({
		Name = "Price",
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -44, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.font.bodyBold,
		TextSize = S.price,
		Text = "",
		Parent = button,
	})
	coin:GetPropertyChangedSignal("Visible"):Connect(function()
		price.Position = UDim2.fromOffset(if coin.Visible then 38 else 6, 0)
		price.Size = UDim2.new(1, if coin.Visible then -44 else -12, 1, 0)
	end)
	button.Activated:Connect(function()
		buy(kind)
	end)
	-- the shortfall under the button, in the Coins colour
	ui.need = Kit.label({
		Name = "Need",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, BUTTON_H + L.NEED_GAP),
		Size = UDim2.fromOffset(BUTTON_W, L.NEED_H),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = P.coins,
		FontFace = Theme.font.bodyBold,
		TextSize = S.need,
		Text = "",
		Visible = false,
		Parent = top,
	})
	ui.button = button
	ui.price = price
	ui.coin = coin
	return ui
end

local function build(body: ScrollingFrame)
	Kit.new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = body })
	for i, kind in UpgradeLogic.KINDS do
		cards[kind] = makeCard(body, kind :: UpgradeLogic.Kind, L.cardOrder(i))
	end
	refreshAll()
	-- a resize (rotation, window) can switch the cards between side by side and stacked
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshAll)
end

function UpgradesController.init()
	HudController.registerPanel("Upgrades", build)
	-- the heater is the only Tool: no hotbar (it would sit bottom-centre and allow unequipping)
	local ok, err = pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	if not ok then
		warn(`[Upgrades] could not hide the backpack: {err}`)
	end
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if type(payload) ~= "table" then
			return
		end
		if kind == "upgrade" and UpgradeLogic.isKind(payload.kind) then
			local k: UpgradeLogic.Kind = payload.kind
			local text = if k == "heater" and type(payload.level) == "number"
				then string.format(T.equipped, EconomyLogic.heater(payload.level).name)
				else string.format(T.bought, T.title[k])
			if k == "heater" and payload.level == 2 then
				local first, nextTier = EconomyLogic.heater(1), EconomyLogic.heater(2)
				HudController.toast(
					text .. string.format("\nHeat %d → %d", first.heat, nextTier.heat),
					"good",
					function(vp)
						renderHeater(vp, 2)
					end
				)
			else
				HudController.toast(text, "good")
			end
		elseif kind == "reject" and payload.remote == "BuyUpgrade" then
			table.clear(pending)
			refreshAll()
		end
	end)
end

function UpgradesController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what == "state" then
			refreshAll()
		end
	end)
	refreshAll()
end

-- For checks (Studio): what a card shows now, and whether the cards are stacked.
function UpgradesController.shown(kind: string): UpgradeLogic.Card?
	return shown[kind]
end

function UpgradesController.stacked(): boolean
	return stackedNow()
end

return UpgradesController
