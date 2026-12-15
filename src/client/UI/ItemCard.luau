--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Vouchers = require(ReplicatedStorage.Shared.Config.Vouchers)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local Layout = require(ReplicatedStorage.Shared.Logic.VouchersLayout)
local Kit = require(script.Parent.Kit)
local ItemIcons = require(script.Parent.ItemIcons)

local ItemCard = {}
local P = Theme.palette
local CAPTION, TITLE = 18, 22
local PAD, TICKET, GAP = Layout.CARD_PAD, Layout.TICKET, UiSizes.GAP
local CHIP_HEIGHT = 28
local ART_SIZE = UDim2.fromOffset(TICKET, TICKET)

export type Card = {
	root: Frame,
	title: TextLabel,
	effect: TextLabel,
	count: TextLabel,
	bound: TextButton,
	link: Frame,
	earned: TextLabel,
	lock: Frame,
	boundTip: TextLabel,
	tradable: TextLabel,
	state: TextLabel,
	use: TextButton,
}

local function label(parent: Instance, name: string, value: string, size: number, color: Color3?): TextLabel
	return Kit.label({
		Name = name,
		Parent = parent,
		Text = value,
		TextColor3 = color or P.text,
		TextSize = size,
		TextWrapped = true,
	})
end

local function iconBox(parent: Instance, size: UDim2): Frame
	return Kit.new("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		BackgroundTransparency = 1,
		Parent = parent,
	})
end

local function chip(parent: Instance, name: string): Frame
	local frame: Frame = Kit.new("Frame", { Name = name, BackgroundColor3 = P.panel, Parent = parent })
	Kit.corner(frame, UDim.new(0, 8))
	return frame
end

local function center(text: TextLabel)
	text.TextXAlignment = Enum.TextXAlignment.Center
end

function ItemCard.build(parent: Instance, key: string, group: string): Card
	local definition = Vouchers.byKey[key]
	local accent = if group == "Coins" then P.coins elseif group == "Boosts" then P.heat else P.frost
	local root: Frame = Kit.new("Frame", {
		Name = key,
		BackgroundColor3 = P.panel:Lerp(P.panelLight, 0.5),
		Parent = parent,
	})
	Kit.corner(root)
	Kit.stroke(root, P.frost:Lerp(P.panel, 0.6), 1)

	local art = chip(root, "Ticket")
	art.Position = UDim2.fromOffset(PAD, PAD + (UiSizes.BUTTON - TICKET) / 2)
	art.Size = ART_SIZE
	ItemIcons.ticket(iconBox(art, UDim2.fromScale(0.82, 0.82)), accent, P.panel)
	local shopIcon = iconBox(art, UDim2.fromScale(0.38, 0.38))
	local icon = ShopLogic.ICON[if definition.earnedOnly then "incomeRush" else key] or "Shop"
	Kit.icons[icon](shopIcon, accent, P.panel)
	for _, part in shopIcon:GetChildren() do
		if part:IsA("GuiObject") then
			part.ZIndex += 6
		end
	end

	local title = label(root, "Name", definition.name, TITLE)
	title.FontFace = Theme.font.display
	local effect = label(root, "Effect", definition.effect, CAPTION)
	effect.FontFace = Theme.font.body
	effect.TextYAlignment = Enum.TextYAlignment.Top

	local count = label(root, "Count", "", CAPTION)
	count.BackgroundTransparency = 0
	count.BackgroundColor3 = P.panel
	center(count)
	Kit.corner(count, UDim.new(0, 8))

	-- The icon is small but the full 48 px cell is selectable and tappable.
	local bound = Kit.textButton("Bound", "", UiSizes.BUTTON, UiSizes.BUTTON, P.panel)
	bound.BackgroundTransparency = 1
	for _, decoration in bound:GetChildren() do
		if decoration:IsA("UIStroke") then
			decoration.Transparency = 1
		end
	end
	bound.Parent = root
	local link = chip(bound, "Link")
	link.AnchorPoint = Vector2.new(0.5, 0.5)
	link.Position = UDim2.fromScale(0.5, 0.5)
	link.Size = UDim2.fromOffset(CHIP_HEIGHT, CHIP_HEIGHT)
	ItemIcons.link(iconBox(link, UDim2.fromOffset(20, 20)), P.frost, P.panel)
	local earned = label(bound, "Earned", "", CAPTION)
	earned.TextWrapped = false
	local lock = chip(root, "Frozen")
	ItemIcons.lock(iconBox(lock, UDim2.fromOffset(21, 21)), P.frost, P.panel)

	local boundTip = label(root, "BoundTip", Layout.BOUND, CAPTION, P.frost)
	local tradable = label(root, "Tradable", "", CAPTION, P.frost)
	local state = label(root, "State", "", CAPTION, P.frost)
	local use = Kit.textButton("Use", "Use", 104, UiSizes.BUTTON, P.good)
	use.Parent = root
	return {
		root = root,
		title = title,
		effect = effect,
		count = count,
		bound = bound,
		link = link,
		earned = earned,
		lock = lock,
		boundTip = boundTip,
		tradable = tradable,
		state = state,
		use = use,
	}
end

local function measure(text: string, size: number, font: Enum.Font, width: number): Vector2
	return TextService:GetTextSize(text, size, font, Vector2.new(math.max(1, width - UiSizes.WRAP_SLACK), 1e4))
end

function ItemCard.height(text: TextLabel, width: number, font: Enum.Font?): number
	return measure(text.Text, text.TextSize, font or Enum.Font.BuilderSansBold, width).Y + UiSizes.LINE_PAD
end

local function place(gui: GuiObject, x: number, y: number, width: number, height: number)
	gui.Position = UDim2.fromOffset(x, y)
	gui.Size = UDim2.fromOffset(width, height)
end

function ItemCard.layout(ui: Card, width: number, compact: boolean)
	local right = width - PAD
	local inline = Layout.inlineAction(width)
	local besideTitle = width >= 440 and ui.use.Visible
	local actionW = if inline then 104 else 96
	local actionH = if compact then UiSizes.BUTTON else 52
	local actionArea = actionW + GAP + (if ui.lock.Visible then CHIP_HEIGHT + GAP else 0)
	local headingRight = right - (if besideTitle then actionArea else 0)
	local boundW = if ui.bound.Visible
		then math.max(
			UiSizes.BUTTON,
			if ui.earned.Visible then 36 + measure(ui.earned.Text, CAPTION, Enum.Font.BuilderSansBold, 1000).X else 0
		)
		else 0
	local countW = math.max(34, measure(ui.count.Text, CAPTION, Enum.Font.BuilderSansBold, 1000).X + 12)
	local titleX = PAD + TICKET + GAP
	local titleW = math.max(1, headingRight - titleX - UiSizes.WRAP_SLACK - boundW - countW)
	local headerH = math.max(UiSizes.BUTTON, ItemCard.height(ui.title, titleW, Enum.Font.FredokaOne))
	place(ui.title, titleX, PAD, titleW, headerH)
	place(ui.count, headingRight - boundW - countW, PAD + (UiSizes.BUTTON - CHIP_HEIGHT) / 2, countW, CHIP_HEIGHT)
	if ui.bound.Visible then
		place(ui.bound, headingRight - boundW, PAD, boundW, UiSizes.BUTTON)
		ui.link.Position = if ui.earned.Visible then UDim2.new(0, 19, 0.5, 0) else UDim2.fromScale(0.5, 0.5)
		place(ui.earned, 36, (UiSizes.BUTTON - CHIP_HEIGHT) / 2, math.max(0, boundW - 36), CHIP_HEIGHT)
	end

	local textX = if inline then titleX else PAD
	local textW = right - textX - (if inline and ui.use.Visible then actionArea else 0)
	local y = PAD + headerH + 2
	local effectY = y
	local effectH = ItemCard.height(ui.effect, textW, Enum.Font.BuilderSans)
	place(ui.effect, textX, y, textW, effectH)
	y += effectH

	for _, detail in { ui.boundTip, ui.tradable, ui.state } do
		-- Reserve one wrapped hint only for stacks containing earned items.
		if detail.Visible or (detail == ui.boundTip and ui.bound.Visible) then
			y += 4
			local locked = detail == ui.state and ui.lock.Visible
			local indent = if locked then CHIP_HEIGHT + 6 else 0
			local h = math.max(if locked then CHIP_HEIGHT else 0, ItemCard.height(detail, textW - indent))
			place(detail, textX + indent, y, textW - indent, h)
			if locked then
				place(ui.lock, textX, y, CHIP_HEIGHT, CHIP_HEIGHT)
			end
			y += h
		end
	end

	if ui.use.Visible then
		local actionTop = if besideTitle then PAD else effectY
		local buttonY = if inline then math.max(actionTop, (actionTop + y - actionH) / 2) else y + 6
		place(ui.use, right - actionW, buttonY, actionW, actionH)
		if ui.lock.Visible then
			place(
				ui.lock,
				right - actionW - GAP - CHIP_HEIGHT,
				buttonY + (actionH - CHIP_HEIGHT) / 2,
				CHIP_HEIGHT,
				CHIP_HEIGHT
			)
		end
		y = math.max(y, buttonY + actionH)
	end
	ui.root.Size = UDim2.fromOffset(width, y + PAD)
end

return ItemCard
