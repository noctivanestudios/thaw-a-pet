--!strict
-- HP-01. Three fixed sockets, with a hollow centre for each lost heart. No font,
-- asset fetch, animation or predicted damage. Only the local character owns the readout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Kit = require(script.Parent.Kit)

local HeartHud = {}
local P = Theme.palette
local COUNT = require(ReplicatedStorage.Shared.Logic.HeartLogic).MAX

function HeartHud.visible(count: any): boolean
	return typeof(count) == "number" and count >= 0 and count < COUNT
end

-- A rounded diamond and its two lobes. Draw a smaller copy over the pale silhouette
-- to keep a continuous outline even where the parts meet.
local function shape(parent: Frame, color: Color3)
	local function part(x: number, y: number, side: number, rotation: number, radius: number)
		local piece = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(side, side),
			Rotation = rotation,
			BorderSizePixel = 0,
			BackgroundColor3 = color,
			Parent = parent,
		})
		Kit.corner(piece, UDim.new(radius, 0))
	end
	part(0.5, 0.55, 0.58, 45, 0.12)
	part(0.295, 0.345, 0.58, 0, 0.5)
	part(0.705, 0.345, 0.58, 0, 0.5)
end

local function layer(parent: Frame, name: string, size: number): Frame
	return Kit.new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
end

local function hideHealth()
	for _ = 1, 5 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end) then
			return
		end
		task.wait(0.25)
	end
	warn("HeartHud could not hide the default health bar")
end

function HeartHud.mount(root: Frame, player: Player): Frame
	local pill: Frame = Kit.new("Frame", {
		Name = "Hearts",
		Visible = false,
		BackgroundColor3 = P.panel,
		Parent = root,
	})
	Kit.corner(pill, UDim.new(0.5, 0))
	Kit.frost(pill, P.frost)
	local fills: { Frame } = {}
	for i = 1, COUNT do
		local socket = layer(pill, "Heart" .. i, 1)
		socket.Size = UDim2.fromScale(0.25, 0.75)
		socket.Position = UDim2.fromScale(0.5 + (i - 2) * 0.29, 0.5)
		shape(socket, P.frost)
		shape(layer(socket, "Empty", 0.74), P.stroke)
		local fill = layer(socket, "Filled", 0.88)
		shape(fill, P.bad)
		local glint = layer(fill, "Glint", 0.17)
		glint.Position = UDim2.fromScale(0.24, 0.28)
		glint.BackgroundTransparency = 0
		glint.BackgroundColor3 = P.text
		glint.BorderSizePixel = 0
		Kit.corner(glint, UDim.new(0.5, 0))
		fills[i] = fill
	end

	local changed: RBXScriptConnection? = nil
	local function bind()
		if changed then
			changed:Disconnect()
			changed = nil
		end
		local character = player.Character
		if not character then
			pill.Visible = false
			return
		end
		local function refresh()
			if player.Character ~= character then
				return
			end
			local value = character:GetAttribute("Hearts")
			local count = if typeof(value) == "number" then value else COUNT
			for i, fill in fills do
				fill.Visible = i <= count
			end
			pill.Visible = HeartHud.visible(value)
		end
		changed = character:GetAttributeChangedSignal("Hearts"):Connect(refresh)
		refresh()
	end
	player:GetPropertyChangedSignal("Character"):Connect(bind)
	bind()
	task.spawn(hideHealth)
	return pill
end

-- Extend the existing row before the boost chips are placed. Prefer the Coins line,
-- then share the lower Heat line, then reserve a separate compact line.
function HeartHud.place(l: HudLayout.Layout, st: HudLayout.Stats): HudLayout.Rect
	local gap = HudLayout.STAT_GAP
	local column = l.centreMaxRight - l.centreMinLeft
	local left: (HudLayout.Layout, number) -> number = if l.infoRight then HudLayout.infoLeft else HudLayout.centredLeft
	local coins, heat = st.coins, st.heat
	local row = coins
	local width = coins.w
	if heat and st.heatLine == "coins" then
		width += gap + heat.w
	end
	local h = math.min(coins.h, 40)
	if width + gap + h * 3 > column then
		h = HudLayout.COMPACT_COINS
	end
	local w = h * 3
	if width + gap + w > column and heat and st.heatLine == "boost" then
		row, width = heat, heat.w
	end
	if width + gap + w <= column then
		local x = left(l, width + gap + w)
		local shift = x - row.x
		row.x = x
		if heat and st.heatLine == "coins" then
			heat.x += shift
		end
		return { x = x + width + gap, y = row.y + (row.h - h) / 2, w = w, h = h }
	end
	local y = if heat then heat.y + heat.h + gap else coins.y + coins.h + gap
	st.boostTop = y + h + gap
	st.bottom = math.max(st.bottom, y + h)
	return { x = left(l, w), y = y, w = w, h = h }
end

return HeartHud
