--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Vouchers = require(Shared.Config.Vouchers)
local Theme = require(Shared.Theme)
local TradeLayout = require(Shared.Logic.TradeLayout)
local UiSizes = require(Shared.Logic.UiSizes)
local Kit = require(script.Parent.Kit)
local ItemIcons = require(script.Parent.ItemIcons)

local TradeVouchers = {}
local P = Theme.palette

local function ticket(parent: Instance, x: number, y: number, size: number)
	local icon = Kit.new("Frame", {
		Name = "Ticket",
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	ItemIcons.ticket(icon, P.text, P.panel)
end

function TradeVouchers.cell(content: Frame, key: string, count: number, size: number, showName: boolean, note: boolean)
	local iconSize = math.min(58, size - (if showName then 48 else 20))
	ticket(content, (size - iconSize) / 2, 2, iconSize)
	Kit.label({
		Name = "VoucherCount",
		Position = UDim2.new(0, 4, 1, if showName then -44 else -22),
		Size = UDim2.new(1, -8, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 18,
		Text = `×{count}`,
		Parent = content,
	})
	if showName then
		Kit.label({
			Name = "VoucherName",
			Position = UDim2.new(0, 4, 1, -22),
			Size = UDim2.new(1, -8, 0, 22),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 18,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = Vouchers.byKey[key].name,
			Parent = content,
		})
	end
	if note then
		Kit.label({
			Name = "PrivateNoteMarker",
			Position = UDim2.new(1, -20, 0, 2),
			Size = UDim2.fromOffset(18, 22),
			TextSize = 18,
			TextColor3 = P.buttonWarm,
			Text = "!",
			ZIndex = 6,
			Parent = content,
		})
	end
end

local function button(parent: Instance, name: string, symbol: string, r: UiSizes.Rect, active: boolean, call: () -> ())
	local b = Kit.textButton(name, symbol, r.w, r.h, if active then P.button else P.buttonDisabled)
	b.Position = UDim2.fromOffset(r.x, r.y)
	b.Selectable = active
	b.TextSize = 22
	b.Parent = parent
	b.Activated:Connect(function()
		if active then
			call()
		end
	end)
end

function TradeVouchers.pickerRow(
	parent: Instance,
	r: TradeLayout.VoucherRow,
	key: string,
	available: number,
	offered: number,
	canAdd: boolean,
	canRemove: boolean,
	change: (number) -> ()
)
	local row = Kit.new("Frame", {
		Name = key,
		Position = UDim2.fromOffset(r.box.x, r.box.y),
		Size = UDim2.fromOffset(r.box.w, r.box.h),
		BackgroundColor3 = P.panelLight,
		Parent = parent,
	})
	Kit.corner(row, UDim.new(0, UiSizes.CORNER_SMALL))
	ticket(row, 8, 6, 40)
	Kit.label({
		Name = "VoucherName",
		Position = UDim2.fromOffset(r.title.x, r.title.y),
		Size = UDim2.fromOffset(r.title.w, r.title.h),
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = Vouchers.byKey[key].name,
		Parent = row,
	})
	Kit.label({
		Name = "Available",
		Position = UDim2.fromOffset(r.available.x, r.available.y),
		Size = UDim2.fromOffset(r.available.w, r.available.h),
		TextSize = 18,
		Text = `You have {available}`,
		Parent = row,
	})
	Kit.label({
		Name = "Offered",
		Position = UDim2.fromOffset(r.offered.x, r.offered.y),
		Size = UDim2.fromOffset(r.offered.w, r.offered.h),
		TextSize = 18,
		TextWrapped = true,
		Text = `Offered: {offered}`,
		Parent = row,
	})
	button(row, "Remove", "-", r.minus, canRemove, function()
		change(-1)
	end)
	button(row, "Add", "+", r.plus, canAdd, function()
		change(1)
	end)
end

return TradeVouchers
