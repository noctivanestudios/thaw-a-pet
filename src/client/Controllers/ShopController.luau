--!strict
-- Shop panel and contextual offers (GAME_SPEC §8 Shop, §9, §10, R16; SHP-02; SHP-03 VIP daily).
--
-- * The Shop panel (HUD rail "Shop", HudController.registerPanel): one card per offer in
--   Logic/ShopLogic order with the exact effect text, a state line and one button. Prices are the
--   platform's live prices (MarketplaceService:GetProductInfoAsync on the client, R9), looked up when
--   a shop view opens and kept 5 minutes. A buy button only asks the server (ShopAction "buy", key):
--   the server checks the offer again and opens the Roblox prompt itself (Systems/Purchases.prompt);
--   goods arrive only through receipts. Restricted accounts (R16) see rate-boost offers as "Not
--   available for your account" with no button. The VIP card claims the VIP daily reward (ShopAction
--   "vipDaily"); the Shop button carries a dot while it is claimable.
-- * Contextual offers: never inside another panel (owner, 2026-12-04: no shop cards in Upgrades) and no
--   pop-up chip (spec rev 128 removed the Starter Pack chip with the Starter Pack); the only contextual
--   surfaces are:
--   - locked unlock / VIP pedestals: a "Shop" prompt opening the relevant card, in Items if held;
--   - festival kiosks: any world part or model tagged `FestivalKiosk` gets a "Shop" prompt that opens
--     the shop at the festival (the world builders place the kiosk).
-- * Spec rev 128 (owner: "we do not sell pets"): no card sells a pet or a pet outcome.
-- * Card geometry is Logic/UpgradesLayout's (the same card as the Upgrades panel); tests/Shop.spec
--   checks the shop texts on the HUD device frames.

local CollectionService = game:GetService("CollectionService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Format = require(ReplicatedStorage.Shared.Format)
local Products = require(ReplicatedStorage.Shared.Products)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local UpgradesLayout = require(ReplicatedStorage.Shared.Logic.UpgradesLayout)
local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local ShopController = {}
ShopController.order = 26

local P = Theme.palette
local S = UiText.shop
local L = UpgradesLayout
local T = UpgradesLayout.TEXT

local GAP, PAD, BADGE = L.GAP, L.PAD, L.BADGE
local BUTTON_W, BUTTON_H = L.BUTTON_W, L.BUTTON_H
local PRICE_TTL = 300 -- seconds a live price is kept
local PENDING_TIMEOUT = 8 -- a buy or claim with no answer frees its button after this
local KIOSK_TAG = "FestivalKiosk"

local player = Players.LocalPlayer

type CardUi = {
	key: string,
	frame: Frame,
	top: Frame,
	buyRow: Frame,
	text: Frame,
	title: TextLabel,
	line: TextLabel,
	note: TextLabel,
	button: TextButton,
	stacked: boolean?,
	card: ShopLogic.Card?,
}

-- Live prices and for-sale flags by offer key, and when each was looked up.
local prices: { [string]: number } = {}
local forSale: { [string]: boolean } = {}
local lookedUp: { [string]: number } = {}
-- Buttons waiting for the server (key -> os.clock() sent).
local pending: { [string]: number } = {}

-- The Shop panel's body and its rows.
local shopBody: ScrollingFrame? = nil
local shopCards: { [string]: CardUi } = {}
local shopHeaders: { [string]: TextLabel } = {}

-- Context ----------------------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function pendingFlags(): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local t = os.clock()
	for key, at in pending do
		if t - at < PENDING_TIMEOUT then
			out[key] = true
		else
			pending[key] = nil
		end
	end
	return out
end

-- What ShopLogic needs, from the synced state.
function ShopController.context(): ShopLogic.Context
	local s = ProfileController.state
	local policy = if type(s.policy) == "table" then s.policy else nil
	local vip = if type(s.vip) == "table" then s.vip else nil
	return {
		now = now(),
		-- R16: restricted until the server says otherwise (its default while the lookup is unknown)
		restricted = policy == nil or policy.restrictedRandom ~= false,
		perks = if type(s.perks) == "table" then s.perks else nil,
		oneTime = if type(s.oneTime) == "table" then s.oneTime else nil,
		boosts = if type(s.boosts) == "table" then s.boosts else nil,
		festivalUntil = if type(s.festivalUntil) == "number" then s.festivalUntil else nil,
		festivalBy = if type(s.festivalBy) == "string" then s.festivalBy else nil,
		vouchers = s.vouchers,
		coinPacks = if type(s.coinPacks) == "table" then s.coinPacks else nil,
		vipLast = if vip and type(vip.lastDaily) == "number" then vip.lastDaily else nil,
		vipDaily = if type(s.vipDaily) == "number" then s.vipDaily else nil,
		prices = prices,
		forSale = forSale,
		pending = pendingFlags(),
	}
end

-- Live prices (R9) ---------------------------------------------------------------------------------

-- Looks up the live price of every registered offer not looked up in the last PRICE_TTL seconds. The
-- calls run concurrently (GetProductInfoAsync batches them); each refreshes the cards when it lands.
local function refreshPrices(onDone: () -> ())
	local t = os.clock()
	for _, offer in Products.list do
		if offer.withdrawn or Products.isPlaceholder(offer) then
			continue
		end
		local last = lookedUp[offer.key]
		if last and t - last < PRICE_TTL then
			continue
		end
		lookedUp[offer.key] = t
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(offer.id, Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" then
				local price = info.PriceInRobux
				if type(price) == "number" and price == price and price >= 0 then
					prices[offer.key] = price
				end
				if type(info.IsForSale) == "boolean" then
					forSale[offer.key] = info.IsForSale
				end
			else
				lookedUp[offer.key] = nil -- try again at the next open
				warn(`[Shop] price lookup {offer.key} failed: {info}`)
			end
			onDone()
		end)
	end
end

-- Cards --------------------------------------------------------------------------------------------

local function stackedNow(): boolean
	local l = HudController.currentLayout()
	if not l then
		return false
	end
	local cardW = HudLayout.card(l)
	return L.stacked(L.cardWidth(cardW - 2 * UiSizes.PAD))
end

-- Button beside the text (top right) or under it (right-aligned), as the Upgrades cards.
local function arrange(ui: CardUi, stacked: boolean)
	if ui.stacked == stacked then
		return
	end
	ui.stacked = stacked
	ui.button.Parent = if stacked then ui.buyRow else ui.top
	ui.button.Position = UDim2.fromScale(1, 0)
	ui.text.Size = UDim2.new(1, -(if stacked then BADGE + GAP else BADGE + GAP + BUTTON_W + GAP), 0, 0)
	ui.title.TextWrapped = stacked
	ui.title.TextTruncate = if stacked then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd
end

local function label(parent: Instance, name: string, order: number, size: number, font: Font): TextLabel
	return Kit.label({
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextSize = size,
		FontFace = font,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Parent = parent,
	})
end

local function header(parent: Instance, name: string, text: string): TextLabel
	return Kit.label({
		Name = name,
		Size = UDim2.new(1, -GAP, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextSize = T.title,
		FontFace = Theme.font.display,
		Text = text,
		Parent = parent,
	})
end

local press: (key: string) -> ()

local function makeCard(parent: Instance, key: string): CardUi
	local frame = Kit.new("Frame", {
		Name = key,
		Size = UDim2.new(1, -GAP, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.panelLight,
		Parent = parent,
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
	Kit.new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
	local top = Kit.new("Frame", {
		Name = "Top",
		LayoutOrder = 1,
		Size = UDim2.fromScale(1, 0),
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
	-- left: the offer's icon
	local badge = Kit.new("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(BADGE, BADGE),
		BackgroundColor3 = P.panel,
		Parent = top,
	})
	Kit.corner(badge)
	local box = Kit.new("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		BackgroundTransparency = 1,
		Parent = badge,
	})
	local draw = Kit.icons[ShopLogic.ICON[key] or "Shop"]
	if draw then
		draw(box, P.frost, P.panel)
	end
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
	local title = label(text, "Title", 1, T.title, Theme.font.display)
	title.TextWrapped = false
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local line = label(text, "Line", 2, T.line, Theme.font.bodyBold)
	local noteLabel = label(text, "Note", 3, T.note, Theme.font.body)
	local button = Kit.textButton("Buy", "", BUTTON_W, BUTTON_H, P.button)
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.fromScale(1, 0)
	button.TextWrapped = true
	button.Parent = top
	button.Activated:Connect(function()
		press(key)
	end)
	return {
		key = key,
		frame = frame,
		top = top,
		buyRow = buyRow,
		text = text,
		title = title,
		line = line,
		note = noteLabel,
		button = button,
	}
end

local function drawCard(ui: CardUi, card: ShopLogic.Card, stacked: boolean)
	ui.card = card
	arrange(ui, stacked)
	ui.title.Text = card.title
	ui.line.Text = card.line
	ui.note.Text = card.note
	ui.note.Visible = card.note ~= ""
	ui.note.TextColor3 = if card.button == nil then P.textMuted else P.text
	local shown = card.button ~= nil
	ui.button.Visible = shown
	ui.buyRow.Visible = stacked and shown
	ui.button.Text = card.button or ""
	ui.button.Selectable = shown and card.enabled
	ui.button.BackgroundColor3 = if not card.enabled then P.buttonDisabled elseif card.paid then P.button else P.good
end

-- Shows `rows` in `parent`: cards and headers by key, ordered, the rest hidden.
local function drawRows(
	parent: Instance,
	rows: { ShopLogic.Row },
	cards: { [string]: CardUi },
	headers: { [string]: TextLabel },
	firstOrder: number
)
	local stacked = stackedNow()
	local used: { [string]: boolean } = {}
	for i, row in rows do
		local order = firstOrder + i
		if row.header then
			local h = headers[row.header]
			if not h then
				h = header(parent, `Header{row.header}`, row.header)
				headers[row.header] = h
			end
			h.LayoutOrder = order
			h.Visible = true
			used["h:" .. row.header] = true
		elseif row.card then
			local key = row.card.key
			local ui = cards[key]
			if not ui then
				ui = makeCard(parent, key)
				cards[key] = ui
			end
			ui.frame.LayoutOrder = order
			ui.frame.Visible = true
			drawCard(ui, row.card, stacked)
			used[key] = true
		end
	end
	for key, ui in cards do
		if not used[key] then
			ui.frame.Visible = false
		end
	end
	for text, h in headers do
		if not used["h:" .. text] then
			h.Visible = false
		end
	end
end

local function refreshShop()
	local body = shopBody
	if not body then
		return
	end
	drawRows(body, ShopLogic.rows(ShopController.context()), shopCards, shopHeaders, 0)
end

-- Redraws the Shop only while it is open (a state sync arrives often; it redraws when it opens).
local function refreshAll()
	if HudController.isOpen() == "Shop" then
		refreshShop()
	end
	local ctx = ShopController.context()
	local vip = Products.byKey.vip
	local vipCard = ShopLogic.card(vip, ctx)
	HudController.setBadge("Shop", vipCard.action == "vipDaily" and vipCard.enabled)
end

-- Buy / claim --------------------------------------------------------------------------------------

press = function(key: string)
	local offer = Products.byKey[key]
	if not offer then
		return
	end
	local card = ShopLogic.card(offer, ShopController.context())
	if card.button == nil or not card.enabled or card.action == nil then
		return -- restricted, owned, not yet on sale, waiting: no prompt is asked for
	end
	pending[key] = os.clock()
	if card.action == "vipDaily" then
		Net.event("ShopAction"):FireServer("vipDaily")
	else
		Net.event("ShopAction"):FireServer("buy", key)
	end
	refreshAll()
	task.delay(PENDING_TIMEOUT + 0.1, refreshAll)
end

local function clearPending(key: string?)
	if key then
		pending[key] = nil
	else
		table.clear(pending)
	end
	refreshAll()
end

-- Opening at an offer ------------------------------------------------------------------------------

-- Opens the Shop (or keeps it open) and scrolls to the offer's card when one is given.
function ShopController.open(key: string?)
	if HudController.isOpen() ~= "Shop" then
		HudController.open("Shop")
	end
	if not key then
		return
	end
	task.defer(function()
		local body = shopBody
		local ui = shopCards[key]
		local l = HudController.currentLayout()
		if not body or not ui or not ui.frame.Visible or not l then
			return
		end
		local y = (ui.frame.AbsolutePosition.Y - body.AbsolutePosition.Y) / l.scale + body.CanvasPosition.Y
		body.CanvasPosition = Vector2.new(0, math.max(0, y - GAP))
	end)
end

-- Festival kiosks ----------------------------------------------------------------------------------

local function kioskPart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function bindKiosk(inst: Instance)
	local part = kioskPart(inst)
	if not part then
		if inst:IsA("Model") then
			-- streaming can deliver the model before its parts: bind when the first part arrives
			local conn: RBXScriptConnection? = nil
			conn = inst.DescendantAdded:Connect(function(d: Instance)
				local c = conn
				if c and d:IsA("BasePart") then
					c:Disconnect()
					conn = nil
					bindKiosk(inst)
				end
			end)
		end
		return
	end
	if part:FindFirstChild("ShopPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = S.kioskAction
	prompt.ObjectText = S.kiosk
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function()
		ShopController.open("festival")
	end)
end

-- Notifications ------------------------------------------------------------------------------------

local function onNotify(kind: any, payload: any)
	if type(payload) ~= "table" then
		return
	end
	if kind == "purchase" and type(payload.key) == "string" then
		clearPending(payload.key) -- Items handles the receipt's player-facing decision or toast.
	elseif kind == "vipDaily" and type(payload.amount) == "number" then
		clearPending("vip")
		HudController.toast(string.format(S.vipClaimed, Format.coins(payload.amount)), "good")
	elseif kind == "reject" and (payload.remote == "ShopAction" or payload.remote == "Purchase") then
		clearPending(nil) -- the HUD shows the reason as a toast (HudController's reject handler)
	end
end

-- Studio checks --------------------------------------------------------------------------------------

local function qaHook()
	local qa = Instance.new("BindableFunction")
	qa.Name = "ShopQA"
	qa.OnInvoke = function(cmd: string, a: any): any
		if cmd == "cards" then
			local out = {}
			for _, row in ShopLogic.rows(ShopController.context()) do
				local c = row.card
				if c then
					local ui = shopCards[c.key]
					table.insert(out, {
						key = c.key,
						button = c.button,
						enabled = c.enabled,
						note = c.note,
						drawn = ui ~= nil and ui.button.Visible,
					})
				end
			end
			return out
		elseif cmd == "press" then
			press(a)
			return true
		elseif cmd == "open" then
			ShopController.open(a)
			return true
		end
		return nil
	end
	qa.Parent = player:WaitForChild("PlayerGui")
end

-- Start --------------------------------------------------------------------------------------------

local function build(body: ScrollingFrame)
	shopBody = body
	Kit.new("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = body })
	refreshShop()
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshShop)
end

function ShopController.init()
	HudController.registerPanel("Shop", build)
	HudController.onOpen(function(name: string)
		if name == "Shop" then
			refreshPrices(refreshAll)
			refreshShop()
			refreshAll()
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(onNotify)
	-- the prompt closed: free the button (a bought product still arrives through its receipt)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number)
		if userId ~= player.UserId then
			return
		end
		local offer = Products.offerForProduct(productId)
		if offer then
			clearPending(offer.key)
		end
	end)
	for _, inst in CollectionService:GetTagged(KIOSK_TAG) do
		bindKiosk(inst)
	end
	CollectionService:GetInstanceAddedSignal(KIOSK_TAG):Connect(bindKiosk)
	if RunService:IsStudio() then
		qaHook()
	end
end

function ShopController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what == "state" then
			refreshAll()
		end
	end)
	refreshAll()
	-- timers on the cards (boosts, festival, VIP reset)
	task.spawn(function()
		while true do
			task.wait(1)
			if HudController.isOpen() == "Shop" then
				refreshAll()
			end
		end
	end)
end

return ShopController
