--!strict
-- Non-modal hints follow the measured HUD rail, including its two-column phone layout.
local Shared = game:GetService("ReplicatedStorage").Shared
local UiText = require(Shared.Config.UiText)
local Theme = require(Shared.Theme)
local GuideLogic = require(Shared.Logic.GuideLogic)
local Kit = require(script.Parent.Kit)

local MenuTour = {}
local descriptions: { [string]: string } = {
	Collection = "Choose who follows you or earns Coins at home.",
	Album = "Find habitats and check your catch records.",
	Upgrades = "Boost Heat to thaw tougher ice.",
	Shop = "Browse optional passes and boosts.",
	Items = "Use saved boosts and change your style.",
	Achievements = "Track goals and claim rewards.",
}

function MenuTour.new(gui: ScreenGui, buttons: { [string]: GuiButton })
	local ring: Frame =
		Kit.new("Frame", { Name = "TourHighlight", BackgroundTransparency = 1, Visible = false, Parent = gui })
	Kit.corner(ring, UDim.new(0, 13))
	Kit.stroke(ring, Theme.palette.heat, 3)
	local card: Frame =
		Kit.new("Frame", { Name = "MenuTour", Visible = false, BackgroundColor3 = Theme.palette.panel, Parent = gui })
	Kit.corner(card, UDim.new(0, 12))
	Kit.stroke(card, Theme.palette.heat, 2)
	local title = Kit.label({
		Name = "Menu",
		Text = "",
		TextSize = 17,
		TextColor3 = Color3.fromRGB(255, 221, 121),
		Position = UDim2.fromOffset(12, 5),
		Size = UDim2.new(1, -80, 0, 21),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	local body = Kit.label({
		Name = "Tip",
		Text = "",
		TextWrapped = true,
		FontFace = Theme.font.bodyBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(12, 28),
		Size = UDim2.new(1, -80, 1, -31),
		Parent = card,
	})
	local skip: TextButton = Kit.new("TextButton", {
		Name = "Skip",
		Text = "Skip",
		FontFace = Theme.font.display,
		TextSize = 16,
		TextColor3 = Theme.ICE_WHITE,
		BackgroundColor3 = Color3.fromRGB(52, 98, 138),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(52, 48),
		Parent = card,
	})
	Kit.corner(skip, UDim.new(0, 10))
	local state = { index = 1, elapsed = 0 }
	local function hide()
		ring.Visible = false
		card.Visible = false
	end
	skip.Activated:Connect(function()
		state.index = #UiText.RAIL_ORDER + 1
		hide()
	end)
	local function step(dt: number, clear: boolean): boolean
		local key = UiText.RAIL_ORDER[state.index]
		if not key then
			return false
		end
		local b = buttons[key]
		if not clear or not b.Visible or not (b.Parent :: Frame).Visible then
			hide()
			return true
		end
		local pos = b.AbsolutePosition - gui.AbsolutePosition
		local size = b.AbsoluteSize
		local right = 0
		for _, name in UiText.RAIL_ORDER do
			local button = buttons[name]
			right = math.max(right, button.AbsolutePosition.X + button.AbsoluteSize.X - gui.AbsolutePosition.X)
		end
		local screen = gui.AbsoluteSize
		local width = math.min(308, screen.X - right - 20)
		if width < 202 then
			width = math.min(308, screen.X - 16)
			right = screen.X - width - 20
		end
		local h = if width < 262 then 98 else 78
		-- On landscape phones keep the callout over the first row. Only the
		-- ring moves, so the avatar, movement controls and Skip stay in place.
		local anchor = if screen.Y <= 480 then buttons[UiText.RAIL_ORDER[1]] else b
		local top = anchor.AbsolutePosition.Y - gui.AbsolutePosition.Y
		local y = math.clamp(top + (anchor.AbsoluteSize.Y - h) / 2, 6, math.max(6, screen.Y - h - 6))
		ring.Position = UDim2.fromOffset(pos.X - 3, pos.Y - 3)
		ring.Size = UDim2.fromOffset(size.X + 6, size.Y + 6)
		card.Position = UDim2.fromOffset(right + 12, y)
		card.Size = UDim2.fromOffset(width, h)
		title.Text = `{UiText.rail[key]} | {state.index}/{#UiText.RAIL_ORDER}`
		body.Text = descriptions[key]
		card.Visible = true
		ring.Visible = true
		GuideLogic.advanceTour(state, dt, #UiText.RAIL_ORDER)
		if state.index > #UiText.RAIL_ORDER then
			hide()
			return false
		end
		return true
	end
	return {
		step = step,
		card = card,
		destroy = function()
			card:Destroy()
			ring:Destroy()
		end,
	}
end

return MenuTour
