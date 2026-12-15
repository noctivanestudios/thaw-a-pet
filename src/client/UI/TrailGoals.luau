--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Workspace = game:GetService("Workspace")
local Hub = require(Shared.HubLayout)
local Theme = require(Shared.Theme)
local Format = require(Shared.Format)
local Biomes = require(Shared.Config.Biomes)
local ZoneLogic = require(Shared.Logic.ZoneLogic)
local Goals = require(Shared.Logic.TrailGoals)
local Kit = require(script.Parent.Kit)
local Guide = require(script.Parent.Parent.Controllers.GuideController)
local Hud = require(script.Parent.Parent.Controllers.HudController)
local Profile = require(script.Parent.Parent.Controllers.ProfileController)

local TrailGoals = {}
local white = Theme.ICE_WHITE
local sky = Color3.fromRGB(148, 223, 255)
local gold = Color3.fromRGB(255, 209, 90)
local mint = Color3.fromRGB(118, 247, 181)
local ink = Color3.fromRGB(20, 44, 69)
local CORE = "trail-core"

local function box(parent: Instance, name: string, color: Color3, radius: number): Frame
	local frame: Frame =
		Kit.new("Frame", { Name = name, BackgroundColor3 = color, BorderSizePixel = 0, Parent = parent })
	Kit.corner(frame, UDim.new(0, radius))
	return frame
end

local function action(parent: Instance, name: string, rim: Color3): TextButton
	local b: TextButton = Kit.new(
		"TextButton",
		{ Name = name, Text = "", BackgroundColor3 = ink, BorderSizePixel = 0, Visible = false, Parent = parent }
	)
	Kit.corner(b, UDim.new(0, 13))
	Kit.stroke(b, rim, 2)
	return b
end

local function label(parent: GuiObject, name: string, color: Color3, bold: boolean): TextLabel
	local line = Kit.label({
		Name = name,
		Text = "",
		TextScaled = true,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = if bold then Theme.font.display else Theme.font.bodyBold,
		TextColor3 = color,
		Parent = parent,
	})
	Kit.new("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = if bold then 18 else 16, Parent = line })
	return line
end

-- A tiny landscape cut from the zone's own sky, ground and accent palette.
local function postcard(frame: Frame, b: Biomes.Biome)
	for _, child in frame:GetChildren() do
		if child:IsA("Frame") or child:IsA("UIGradient") then
			child:Destroy()
		end
	end
	local p = b.palette
	Kit.new("UIGradient", { Color = ColorSequence.new(p.wall, p.fog), Rotation = 90, Parent = frame })
	local function layer(x: number, y: number, w: number, h: number, color: Color3, round: number, tilt: number?)
		local f = box(frame, "Landscape", color, round)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.Rotation = tilt or 0
	end
	layer(0.63, 0.11, 0.22, 0.22, white, 20)
	for i, y in { 0.51, 0.38, 0.59 } do
		local x = 0.06 + 0.29 * (i - 1)
		local c = if i == 2 then p.accent else p.wall:Lerp(p.accent, 0.35)
		if b.id == "grotto" then
			layer(x + 0.09, y, 0.09, 0.85 - y, p.ground, 1)
			layer(x - 0.02, y - 0.1, 0.34, 0.2, c, 8)
		elseif b.id == "polar" then
			layer(x, y, 0.28, 0.87 - y, c, 2)
			if i == 2 then
				layer(x - 0.03, y - 0.16, 0.34, 0.25, white, 12)
			end
		elseif b.id == "forge" then
			layer(x, y - 0.05, 0.22, 0.9 - y, p.wall, 2)
			layer(x + 0.04, y, 0.14, 0.12, c, 1)
		elseif b.id == "pine" then
			layer(x + 0.09, y, 0.07, 0.84 - y, p.wall, 1)
			layer(x, y - 0.11, 0.25, 0.25, c, 2, 45)
			layer(x + 0.04, y - 0.2, 0.17, 0.17, white, 1, 45)
		elseif b.id == "coral" then
			layer(x + 0.08, y - 0.1, 0.1, 0.98 - y, c, 6)
			layer(x - 0.01, y + 0.06, 0.24, 0.08, c, 4)
			layer(x - 0.01, y - 0.03, 0.07, 0.17, c, 4)
		elseif b.id == "sanctum" then
			layer(x + 0.03, y - 0.1, 0.18, 0.95 - y, c, 2, if i == 2 then 0 else (i - 2) * 17)
		else
			layer(x, y, 0.3, 0.91 - y, c, 2)
			layer(x, y, 0.3, 0.07, p.ground, 1)
		end
	end
	layer(0.02, 0.78, 0.96, 0.2, p.ground, 4)
end

function TrailGoals.new(gui: ScreenGui)
	local zone = action(gui, "NextZone", sky)
	local picture = box(zone, "Biome", Color3.new(1, 1, 1), 8)
	local title = label(zone, "Destination", white, true)
	local species = label(zone, "Species", sky, false)
	local coins = label(zone, "Coins", gold, false)
	local track = box(zone, "Progress", Color3.fromRGB(46, 79, 107), 4)
	local fill = box(track, "Fill", mint, 4)
	local core = action(gui, "CoreRoute", gold)
	local event = label(core, "CoreIce", gold, true)
	local reward = label(core, "Reward", white, false)
	local route = label(core, "Route", mint, false)
	local lastZone = ""
	local dirty = true
	local nextDraw = 0
	local card: ZoneLogic.Card? = nil
	Profile.onChanged(function(what)
		if what == "state" then
			dirty = true
		end
	end)
	zone.Activated:Connect(function()
		local s = Profile.state
		local current = Goals.next(s)
		if not current or not current.affordable then
			return
		end
		local target = ZoneLogic.zoneTarget(current.id, s.zones)
		if target then
			Guide.toggle("gate-" .. current.id, target)
		end
	end)
	core.Activated:Connect(function()
		if Workspace:GetAttribute("CoreIceLive") == true then
			Guide.toggle(CORE, { pos = Hub.CORE_CENTER, radius = Hub.CORE_RADIUS })
		end
	end)
	local function position(line: TextLabel, x: number, y: number, h: number)
		line.Position = UDim2.fromOffset(x, y)
		line.Size = UDim2.new(1, -x - 8, 0, h)
	end
	return function(clear: boolean, unlocked: boolean)
		local live = Workspace:GetAttribute("CoreIceLive") == true
		local key = Guide.activeKey()
		if key == CORE and not live then
			Guide.stop()
		end
		if not clear or not unlocked then
			zone.Visible = false
			core.Visible = false
			nextDraw = 0
			return
		end
		if os.clock() < nextDraw and not dirty then
			return
		end
		nextDraw = os.clock() + 0.2
		local s = Profile.state
		if dirty then
			card = Goals.next(s)
			dirty = false
		end
		local goal = card
		local screen = gui.AbsoluteSize
		local w, h, eh, y, stack =
			Goals.layout(screen.X, screen.Y, Hud.topBandBottom() - gui.AbsolutePosition.Y, live and goal ~= nil)
		local x = screen.X - w - 10
		local small = h < 80
		core.Visible = live
		zone.Visible = goal ~= nil and (not live or stack)
		if live then
			core.Size = UDim2.fromOffset(w, eh)
			core.Position = UDim2.fromOffset(x, y)
			local n = Workspace:GetAttribute("CoreIceParticipants") or 0
			event.Text = "Core Ice | " .. tostring(n) .. (if n == 1 then " player" else " players")
			reward.Text = "Help thaw for a pet + Coins"
			route.Text = if key == CORE then "Stop trail" else "Guide me →"
			local row = (eh - 8) / 3
			position(event, 10, 4, row)
			position(reward, 10, 4 + row, row)
			position(route, 10, 4 + 2 * row, row)
			y += eh + 6
		end
		if not goal or not zone.Visible then
			return
		end
		if goal.id ~= lastZone then
			postcard(picture, Biomes.get(goal.id))
			lastZone = goal.id
		end
		zone.Position = UDim2.fromOffset(x, y)
		zone.Size = UDim2.fromOffset(w, h)
		local side = if small then 42 else 59
		picture.Size = UDim2.fromOffset(side, side)
		picture.Position = UDim2.fromOffset(8, 7)
		local start = side + 15
		local line = (h - 16) / 3
		position(title, start, 3, line)
		position(species, start, 3 + line, line)
		position(coins, start, 3 + 2 * line, line)
		title.Text = if small then goal.name else "Unlock " .. goal.name
		local gate = goal.gate
		local count = if gate then math.min(gate.need, gate.found) else 0
		local cost = goal.price
		local have = math.min(cost, s.coins or 0)
		local enough = not gate or gate.met
		species.Text = if gate then `Species  {count}/{gate.need}` else "Species ready"
		species.TextColor3 = if enough then mint else sky
		coins.TextColor3 = if have >= cost then mint else gold
		local function fmt(n: number): string
			return if cost < 10000 then Format.coins(n) else Format.short(n)
		end
		coins.Text = `Coins  {fmt(have)}/{fmt(cost)}`
		zone.Selectable = goal.affordable
		zone.AutoButtonColor = goal.affordable
		if goal.affordable then
			species.Text = `Ready | {fmt(cost)} Coins`
			coins.Text = if key == "gate-" .. goal.id then "Stop trail" else "Guide me →"
		end
		track.Position = UDim2.new(0, 9, 1, -10)
		track.Size = UDim2.new(1, -18, 0, 5)
		local payment = if cost > 0 then have / cost else 1
		fill.Size = UDim2.fromScale(if gate then (count / gate.need + payment) / 2 else payment, 1)
	end
end

return TrailGoals
