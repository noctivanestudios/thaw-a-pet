--!strict
-- Small UI building kit (GAME_SPEC §8): instances from Theme tokens and the HUD icon set. Icons are
-- drawn from frames (no image uploads, no emoji glyphs); every icon part uses Scale so it fits any
-- button size.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)

local Kit = {}

local P = Theme.palette

function Kit.new(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Kit.corner(parent: Instance, radius: UDim?): UICorner
	return Kit.new("UICorner", { CornerRadius = radius or UDim.new(0, Theme.size.corner), Parent = parent })
end

function Kit.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	return Kit.new("UIStroke", {
		Color = color or P.stroke,
		Thickness = thickness or Theme.size.stroke,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = parent,
	})
end

-- Frosted plate (art direction: cold, icy): the base colour shaded from the top down and an ice
-- rim that reads against both white snow and the dark sky. `soft` shades less (plates with text).
Kit.ICE_RIM = Color3.fromHex("#CFE8FA")

function Kit.frost(obj: GuiObject, rim: Color3?, soft: boolean?)
	-- a light frost band at the top fading into deeper ice (multiplies the plate colour)
	local color = if soft
		then ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#C9D4E0"))
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.18, Color3.fromHex("#F0F4F8")),
			ColorSequenceKeypoint.new(0.55, Color3.fromHex("#B7C6D4")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#95A6B8")),
		})
	Kit.new("UIGradient", { Rotation = 90, Color = color, Parent = obj })
	Kit.new("UIStroke", {
		Color = rim or Kit.ICE_RIM,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = obj,
	})
end

function Kit.label(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		FontFace = Theme.font.bodyBold,
		TextColor3 = P.text,
		TextSize = Theme.size.textBody,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in props do
		defaults[k] = v
	end
	local l = Kit.new("TextLabel", defaults)
	Kit.new("UIStroke", {
		Color = P.stroke,
		Thickness = 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = l,
	})
	return l
end

type PartOpts = { round: boolean?, rot: number?, z: number?, radius: number? }

-- A shape part of an icon, in Scale units of the icon box (centre anchored).
local function part(
	parent: Instance,
	cx: number,
	cy: number,
	w: number,
	h: number,
	color: Color3,
	opts: PartOpts?
): Frame
	local o: PartOpts = opts or {}
	local f = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(cx, cy),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Rotation = o.rot or 0,
		ZIndex = o.z or 2,
		Parent = parent,
	})
	if o.round then
		Kit.corner(f, UDim.new(0.5, 0))
	elseif o.radius then
		Kit.corner(f, UDim.new(o.radius, 0))
	end
	return f
end

-- Data-driven icon parts (Config/PowerIcons; spec rev 157): each { cx, cy, w, h, rot, radius, color
-- (hex), z } a box in Scale units of `box`, drawn at ZIndex z.
export type IconPart = {
	cx: number,
	cy: number,
	w: number,
	h: number,
	rot: number,
	radius: number,
	color: string,
	z: number,
}

function Kit.drawParts(box: Frame, parts: { IconPart })
	for _, p in parts do
		part(box, p.cx, p.cy, p.w, p.h, Color3.fromHex(p.color), { rot = p.rot, radius = p.radius, z = p.z })
	end
end

-- Icons: fg = shape colour, bg = button colour (for holes and details).
Kit.icons = {} :: { [string]: (box: Frame, fg: Color3, bg: Color3) -> () }

Kit.icons.Collection = function(box, fg, _bg) -- paw print
	part(box, 0.5, 0.64, 0.46, 0.36, fg, { round = true })
	part(box, 0.22, 0.4, 0.17, 0.2, fg, { round = true, rot = -20 })
	part(box, 0.4, 0.25, 0.17, 0.2, fg, { round = true, rot = -8 })
	part(box, 0.6, 0.25, 0.17, 0.2, fg, { round = true, rot = 8 })
	part(box, 0.78, 0.4, 0.17, 0.2, fg, { round = true, rot = 20 })
end

Kit.icons.Album = function(box, fg, bg) -- open book
	part(box, 0.33, 0.52, 0.3, 0.5, fg, { radius = 0.12, rot = -4 })
	part(box, 0.67, 0.52, 0.3, 0.5, fg, { radius = 0.12, rot = 4 })
	for i = 0, 2 do
		local y = 0.42 + i * 0.1
		part(box, 0.34, y, 0.18, 0.04, bg, { z = 3, rot = -4 })
		part(box, 0.66, y, 0.18, 0.04, bg, { z = 3, rot = 4 })
	end
end

-- Upgrades: three rising bars on one baseline, centred in the box (x 0.14-0.86, y 0.14-0.84). No
-- arrow or chevron over them (owner, 2026-12-04: the arrow read as a strange mark).
Kit.icons.Upgrades = function(box, fg, _bg)
	part(box, 0.24, 0.69, 0.2, 0.3, fg, { radius = 0.25 })
	part(box, 0.5, 0.59, 0.2, 0.5, fg, { radius = 0.25 })
	part(box, 0.76, 0.49, 0.2, 0.7, fg, { radius = 0.25 })
end

Kit.icons.Shop = function(box, fg, bg) -- storefront: awning with scallops over a counter
	part(box, 0.5, 0.26, 0.84, 0.16, fg, { radius = 0.4 })
	for i = 0, 2 do
		part(box, 0.24 + i * 0.26, 0.34, 0.27, 0.22, fg, { round = true })
	end
	part(box, 0.5, 0.68, 0.64, 0.38, fg, { radius = 0.1 })
	part(box, 0.5, 0.75, 0.18, 0.24, bg, { radius = 0.2, z = 3 })
end

-- Achievements (rev 111, ACH-02; was rev 85's Field Notes clipboard): a trophy cup with two handles on a
-- stem and a base (no glyphs).
Kit.icons.Achievements = function(box, fg, bg)
	for _, x in { 0.2, 0.8 } do
		part(box, x, 0.33, 0.22, 0.26, fg, { round = true })
		part(box, x, 0.33, 0.1, 0.13, bg, { round = true, z = 3 })
	end
	part(box, 0.5, 0.17, 0.66, 0.1, fg, { radius = 0.3, z = 4 })
	part(box, 0.5, 0.36, 0.56, 0.42, fg, { radius = 0.4, z = 4 })
	part(box, 0.5, 0.64, 0.14, 0.2, fg, { z = 4 })
	part(box, 0.5, 0.82, 0.52, 0.12, fg, { radius = 0.3, z = 4 })
	part(box, 0.5, 0.34, 0.14, 0.14, bg, { round = true, z = 5 })
end

Kit.icons.Home = function(box, fg, bg) -- house
	part(box, 0.5, 0.48, 0.44, 0.44, fg, { rot = 45, radius = 0.1 })
	part(box, 0.5, 0.66, 0.5, 0.38, fg, { radius = 0.08, z = 3 })
	part(box, 0.5, 0.74, 0.14, 0.22, bg, { radius = 0.3, z = 4 })
end

Kit.icons.Settings = function(box, fg, bg) -- gear
	for i = 0, 2 do
		part(box, 0.5, 0.5, 0.74, 0.18, fg, { rot = i * 60, radius = 0.3 })
	end
	part(box, 0.5, 0.5, 0.56, 0.56, fg, { round = true, z = 3 })
	part(box, 0.5, 0.5, 0.22, 0.22, bg, { round = true, z = 4 })
end

-- Gift box: bow, lid and box with a ribbon down the middle. The VIP Shop card's badge (ShopLogic.ICON);
-- the top-bar Daily button that also drew it went with the daily reward (spec rev 168).
Kit.icons.Daily = function(box, fg, bg)
	part(box, 0.37, 0.21, 0.22, 0.15, fg, { round = true, rot = -25 })
	part(box, 0.63, 0.21, 0.22, 0.15, fg, { round = true, rot = 25 })
	part(box, 0.5, 0.37, 0.8, 0.15, fg, { radius = 0.3 })
	part(box, 0.5, 0.67, 0.66, 0.4, fg, { radius = 0.12 })
	part(box, 0.5, 0.6, 0.12, 0.56, bg, { z = 3 })
end

-- More (Codex audit 2026-12-05c #7): three dots in a row, the top-bar buttons folded on short frames.
Kit.icons.More = function(box, fg, _bg)
	for i = 0, 2 do
		part(box, 0.2 + i * 0.3, 0.5, 0.2, 0.2, fg, { round = true })
	end
end

Kit.icons.Close = function(box, fg, _bg) -- cross
	part(box, 0.5, 0.5, 0.62, 0.14, fg, { rot = 45, radius = 0.5 })
	part(box, 0.5, 0.5, 0.62, 0.14, fg, { rot = -45, radius = 0.5 })
end

Kit.icons.Snow = function(box, fg, _bg) -- snowflake (weather)
	for i = 0, 2 do
		part(box, 0.5, 0.5, 0.9, 0.14, fg, { rot = i * 60, radius = 0.5 })
	end
	part(box, 0.5, 0.5, 0.3, 0.3, fg, { round = true, z = 3 })
end

-- Weather icons (R22 chip, rev 13): one per weather, drawn from shapes.
Kit.icons.Sun = function(box, _fg, _bg) -- Clear Skies: a pale winter sun with short rays
	for i = 0, 3 do
		part(box, 0.5, 0.5, 0.94, 0.1, P.coins, { rot = i * 45, radius = 0.5 })
	end
	part(box, 0.5, 0.5, 0.56, 0.56, Theme.GLOW.coinsGlow, { round = true, z = 3 })
end

Kit.icons.Moon = function(box, _fg, _bg) -- Clear Skies at night: a crescent moon and two stars
	part(box, 0.46, 0.52, 0.66, 0.66, Color3.fromHex("#E8EEFF"), { round = true })
	part(box, 0.62, 0.42, 0.56, 0.56, P.panelLight, { round = true, z = 3 })
	part(box, 0.8, 0.74, 0.14, 0.14, Color3.fromHex("#E8EEFF"), { rot = 45, radius = 0.2, z = 4 })
	part(box, 0.86, 0.2, 0.1, 0.1, Color3.fromHex("#E8EEFF"), { rot = 45, radius = 0.2, z = 4 })
end

Kit.icons.WarmFront = function(box, _fg, _bg) -- Warm Front: a warm sun over a melting drop
	for i = 0, 3 do
		part(box, 0.38, 0.38, 0.7, 0.09, P.heat, { rot = i * 45, radius = 0.5 })
	end
	part(box, 0.38, 0.38, 0.42, 0.42, P.coins, { round = true, z = 3 })
	part(box, 0.72, 0.76, 0.3, 0.3, P.frost, { round = true, z = 4 })
	part(box, 0.72, 0.62, 0.2, 0.2, P.frost, { rot = 45, radius = 0.1, z = 4 })
end

Kit.icons.Thundershow = function(box, _fg, _bg)
	local cloud = Color3.fromHex("#BCD5FF")
	part(box, 0.5, 0.32, 0.49, 0.49, cloud, { round = true })
	part(box, 0.5, 0.43, 0.89, 0.35, cloud, { radius = 0.5 })
	part(box, 0.73, 0.38, 0.36, 0.36, cloud, { round = true })
	part(box, 0.49, 0.54, 0.15, 0.37, P.coins, { rot = 33, z = 3 })
	part(box, 0.51, 0.66, 0.34, 0.13, P.coins, { z = 3 })
	part(box, 0.52, 0.79, 0.14, 0.35, P.coins, { rot = 32, z = 3 })
end

Kit.icons.Blizzard = function(box, fg, _bg) -- Blizzard: wind lines with a flake
	part(box, 0.42, 0.3, 0.7, 0.1, fg, { radius = 0.5 })
	part(box, 0.5, 0.52, 0.86, 0.1, fg, { radius = 0.5 })
	part(box, 0.38, 0.74, 0.62, 0.1, fg, { radius = 0.5 })
	for i = 0, 2 do
		part(box, 0.8, 0.26, 0.34, 0.07, Color3.new(1, 1, 1), { rot = i * 60, radius = 0.5, z = 3 })
	end
end

Kit.icons.Aurora = function(box, _fg, _bg) -- Aurora Night: a moon under green and violet bands
	part(box, 0.3, 0.68, 0.36, 0.36, Color3.fromHex("#E8EEFF"), { round = true })
	part(box, 0.38, 0.62, 0.3, 0.3, P.panelLight, { round = true, z = 3 })
	part(box, 0.6, 0.3, 0.8, 0.14, Color3.fromHex("#5CFFB0"), { rot = -14, radius = 0.5, z = 4 })
	part(box, 0.66, 0.5, 0.62, 0.12, Color3.fromHex("#A98BFF"), { rot = -14, radius = 0.5, z = 4 })
end

Kit.icons.Crystal = function(box, fg, _bg) -- ice crystal (Core Ice)
	part(box, 0.5, 0.5, 0.56, 0.56, fg, { rot = 45, radius = 0.12 })
	part(box, 0.42, 0.42, 0.14, 0.14, Color3.new(1, 1, 1), { rot = 45, z = 3 })
end

-- Flame (the player's Heat, the HUD counter; Heat shop products). Owner 2026-12-08: the old drop had
-- "shoulders" (its turned square was wider than the circle). Each tongue is a tangent teardrop: a circle
-- of radius R and a turned square of side R with one corner on the circle's centre, so its sides meet the
-- circle at tangents; the tip leans a little right. The core is a second, smaller tongue, not a dot.
Kit.icons.Heat = function(box, _fg, _bg)
	part(box, 0.5, 0.63, 0.66, 0.66, P.heat, { round = true })
	part(box, 0.5405, 0.4002, 0.33, 0.33, P.heat, { rot = 55, radius = 0.12 })
	part(box, 0.5, 0.71, 0.34, 0.34, P.coins, { round = true, z = 3 })
	part(box, 0.5126, 0.5905, 0.17, 0.17, P.coins, { rot = 51, radius = 0.12, z = 3 })
end

-- Two stacked up-chevrons: a timed boost (the boost chips under the Coins pill). Spec rev 91: the flame
-- marks the Heat counter, so the boost chips (Heat Rush and Income Rush, x2 for a time, and the
-- Festival) no longer draw it.
Kit.icons.Boost = function(box, fg, _bg)
	for _, cy in { 0.36, 0.68 } do
		part(box, 0.37, cy, 0.46, 0.15, fg, { rot = -45, radius = 0.5 })
		part(box, 0.63, cy, 0.46, 0.15, fg, { rot = 45, radius = 0.5 })
	end
end

Kit.icons.Coin = function(box, _fg, _bg)
	part(box, 0.5, 0.5, 0.9, 0.9, P.coins, { round = true })
	part(box, 0.5, 0.5, 0.6, 0.6, Theme.GLOW.coinsGlow, { round = true, z = 3 })
	part(box, 0.5, 0.5, 0.16, 0.36, P.coins, { radius = 0.4, z = 4 })
end

-- A square icon button: a transparent hit area of `size` px with the plate and icon inside.
function Kit.iconButton(name: string, size: number, icon: string, color: Color3?): TextButton
	local bg = color or P.panelLight
	local button = Kit.new("TextButton", {
		Name = name,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = bg,
		AutoButtonColor = false,
		Text = "",
		Selectable = true,
	})
	Kit.corner(button)
	Kit.frost(button)
	local box = Kit.new("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		BackgroundTransparency = 1,
		Parent = button,
	})
	local draw = Kit.icons[icon]
	if draw then
		draw(box, P.text, bg)
	end
	Kit.press(button)
	return button
end

-- Press and hover feedback through a UIScale (never Size tweens; roblox-ui-layout §4).
function Kit.press(button: GuiButton)
	local scale = Kit.new("UIScale", { Name = "PressScale", Parent = button })
	local info = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function to(v: number)
		TweenService:Create(scale, info, { Scale = v }):Play()
	end
	button.MouseButton1Down:Connect(function()
		to(0.92)
	end)
	button.MouseButton1Up:Connect(function()
		to(1)
	end)
	button.MouseLeave:Connect(function()
		to(1)
	end)
end

-- A text button (panel actions, toggles).
function Kit.textButton(name: string, text: string, w: number, h: number, color: Color3?): TextButton
	local button = Kit.new("TextButton", {
		Name = name,
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color or P.button,
		AutoButtonColor = false,
		Text = text,
		FontFace = Theme.font.bodyBold,
		TextSize = Theme.size.textBody,
		TextColor3 = P.text,
		Selectable = true,
	})
	Kit.corner(button)
	Kit.frost(button, nil, true)
	Kit.press(button)
	return button
end

return Kit
