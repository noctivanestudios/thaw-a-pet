--!strict
-- Shared window chrome (GAME_SPEC §8, spec rev 53: one size system for every window). A host is a
-- ScreenGui on the HUD's safe frame (CoreUISafeInsets) with a root scaled by the HUD UIScale, so a
-- logical px is the same in every window; cards, titles and close buttons take their sizes from
-- Logic/UiSizes. `message` builds a whole titled popup (the Away card) from UiSizes.message.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared.Theme)
local HudLayout = require(Shared.Logic.HudLayout)
local UiSizes = require(Shared.Logic.UiSizes)
local FocusGate = require(Shared.Logic.FocusGate)
local Kit = require(script.Parent.Kit)

local Dialog = {}

local P = Theme.palette
-- the Enum fonts of Theme.font.display / Theme.font.bodyBold, for TextService:GetTextSize
local DISPLAY_FONT = Enum.Font.FredokaOne
local BODY_FONT = Enum.Font.BuilderSansBold

export type Host = { gui: ScreenGui, root: Frame, scale: UIScale }

-- A ScreenGui on the HUD's safe frame with a scaled root (the HUD's own pattern, HudController).
function Dialog.host(name: string, order: number): Host
	local gui = Kit.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		DisplayOrder = order,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local root = Kit.new("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	local scale = Kit.new("UIScale", { Parent = root })
	return { gui = gui, root = root, scale = scale }
end

-- Scales the host's root like the HUD and returns the logical safe frame: width, height, scale and
-- whether it is phone-sized. `layout` is HudController.currentLayout() (nil before the first HUD
-- layout: the gui's size at scale 1).
function Dialog.fit(host: Host, layout: HudLayout.Layout?): (number, number, number, boolean)
	local w: number, h: number, s: number, compact: boolean
	if layout then
		w, h, s, compact = layout.w, layout.h, layout.scale, layout.compact
	else
		local size = host.gui.AbsoluteSize
		w, h, s, compact = size.X, size.Y, 1, size.Y < 500 or size.X < 600
	end
	host.scale.Scale = s
	host.root.Size = UDim2.fromScale(1 / s, 1 / s)
	return w, h, s, compact
end

-- A window plate: navy frost, the window corner (UiSizes.CORNER), placed at `r` (logical px) or
-- centred when `r` is only a size. A window takes the input over it; a `notice` (Logic/FocusGate: the
-- Away and huddle cards) does not, so a tap on a block behind it reaches the world (its buttons still
-- take their own taps).
function Dialog.card(parent: Instance, name: string, r: UiSizes.Rect, centred: boolean?, notice: boolean?): Frame
	local c = Kit.new("Frame", {
		Name = name,
		AnchorPoint = if centred then Vector2.new(0.5, 0.5) else Vector2.zero,
		Position = if centred then UDim2.fromScale(0.5, 0.5) else UDim2.fromOffset(r.x, r.y),
		Size = UDim2.fromOffset(r.w, r.h),
		BackgroundColor3 = P.panel,
		Active = if notice then FocusGate.NOTICE_TAKES_WORLD_INPUT else true,
		Parent = parent,
	})
	Kit.corner(c, UDim.new(0, UiSizes.CORNER))
	Kit.frost(c, P.frost, true)
	return c
end

-- The window title (display font, centred on the title row's height).
function Dialog.title(card: Instance, r: UiSizes.Rect, size: number, text: string): TextLabel
	return Kit.label({
		Name = "Title",
		Position = UDim2.fromOffset(r.x, r.y),
		Size = UDim2.fromOffset(r.w, r.h),
		FontFace = Theme.font.display,
		TextSize = size,
		TextWrapped = true,
		Text = text,
		Parent = card,
	})
end

-- The close button (UiSizes.CLOSE, CLOSE_INSET from the top right).
function Dialog.close(card: Instance, r: UiSizes.Rect, onClose: () -> ()): TextButton
	local x = Kit.iconButton("Close", r.w, "Close", P.panelLight)
	x.Position = UDim2.fromOffset(r.x, r.y)
	x.Parent = card
	x.Activated:Connect(onClose)
	return x
end

-- UiSizes.Measure on the real fonts.
function Dialog.measure(text: string, size: number, width: number, display: boolean): number
	local bounds = TextService:GetTextSize(
		text,
		size,
		if display then DISPLAY_FONT else BODY_FONT,
		Vector2.new(math.max(1, width), 1e5)
	)
	return bounds.Y
end

export type MessageLine = { name: string, text: string, role: "body" | "caption", color: Color3? }

-- A titled popup with a close button and a column of lines (UiSizes.message on the `tier`), placed
-- by HudLayout.popupRect clear of the rail and the touch controls; a notice (`Dialog.card`): never
-- modal over the world. Returns the card.
function Dialog.message(
	host: Host,
	layout: HudLayout.Layout?,
	name: string,
	tier: string,
	title: string,
	lines: { MessageLine },
	onClose: () -> ()
): Frame
	local fw, fh, _, compact = Dialog.fit(host, layout)
	local spec: { UiSizes.Line } = {}
	for i, line in lines do
		spec[i] = { text = line.text, role = line.role }
	end
	local L = UiSizes.message(fw, fh, compact, tier, title, spec, Dialog.measure)
	local r = if layout
		then HudLayout.popupRect(layout, L.w, L.h)
		else { x = (fw - L.w) / 2, y = (fh - L.h) / 2, w = L.w, h = L.h }
	local c = Dialog.card(host.root, name, r, false, true)
	Dialog.title(c, L.title, L.titleSize, title)
	Dialog.close(c, L.close, onClose)
	for i, line in lines do
		local lr = L.lines[i]
		Kit.label({
			Name = line.name,
			Position = UDim2.fromOffset(lr.x, lr.y),
			Size = UDim2.fromOffset(lr.w, lr.h),
			TextSize = L.sizes[i],
			TextColor3 = line.color or P.text,
			TextWrapped = true,
			Text = line.text,
			Parent = c,
		})
	end
	return c
end

return Dialog
