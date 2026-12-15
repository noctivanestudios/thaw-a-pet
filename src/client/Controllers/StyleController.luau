--!strict
-- Style wardrobe on the client (STY-01, TTL-01 rev 111; GAME_SPEC §8 "Style wardrobe"). The Collection
-- card's Titles tab became "Style" (tabs Pets | Style | Huddles): three 48 px segments, Titles | Beams |
-- Decor. The server owns every title, look and item (Systems/Titles, Systems/Style); this controller only
-- draws the owned ones from the state snapshot (`titles`, `style`) and sends intent:
-- * Titles: earned titles only (TTL-01-AC4 rev 111): name in its rarity colour and Wear / Take off
--   (TitleEquip), "Wearing" beside Take off on the worn one; no how-to line and no "Earned" label (G2
--   judge 2026-12-10, minimal player text). Rects: Logic/TitlesLayout (wardrobe) under the segments.
-- * Beams: the heater's own look first, then every owned look: a 72 px two-colour swatch, the name and
--   "Wearing" on the worn one (ringed). Pressing a card wears it (StyleEquip("beam", id)).
-- * Decor: every owned item: its icon, the name and "In your pen" on a shown one (ringed, with a tick).
--   Pressing a card shows it (hiding its slot-mate) or hides it (StyleEquip("decor", id, on)).
-- Unowned looks and items are not listed (the Achievements panel shows where they come from). No
-- ViewportFrame is used (the decor models come with world/PenDecor, STY-01 part B).
-- TitleController keeps the overhead tags and the chat prefix.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Net = require(ReplicatedStorage.Shared.Net)

local Theme = require(ReplicatedStorage.Shared.Theme)
local Style = require(ReplicatedStorage.Shared.Config.Style)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local BeamLogic = require(ReplicatedStorage.Shared.Logic.BeamLogic)
local StyleLayout = require(ReplicatedStorage.Shared.Logic.StyleLayout)
local StyleLogic = require(ReplicatedStorage.Shared.Logic.StyleLogic)
local TitleLogic = require(ReplicatedStorage.Shared.Logic.TitleLogic)
local TitlesLayout = require(ReplicatedStorage.Shared.Logic.TitlesLayout)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local StyleController = {}
StyleController.order = 31 -- after CollectionController (30): its panel exists when the tabs are set

local P = Theme.palette
local T = UiText.titles
local S = UiText.style
local PANEL = "Style"
local DISPLAY_FONT = Enum.Font.FredokaOne -- Theme.font.display, for TextService:GetTextSize
local BODY_FONT = Enum.Font.BuilderSansBold -- Theme.font.bodyBold

local function measure(text: string, width: number, size: number, display: boolean): (number, number)
	local v = TextService:GetTextSize(
		text,
		size,
		if display then DISPLAY_FONT else BODY_FONT,
		Vector2.new(if width == math.huge then 100000 else math.max(1, width), 100000)
	)
	return v.X, v.Y
end

local function place(gui: GuiObject, r: StyleLayout.Rect, dy: number?)
	gui.Position = UDim2.fromOffset(r.x, r.y + (dy or 0))
	gui.Size = UDim2.fromOffset(r.w, r.h)
end

local built = false
local host: ScrollingFrame = nil :: any
local probe: Frame = nil :: any -- 100 x 100 logical px: AbsoluteSize / 100 = the panel's UI scale
local content: Frame = nil :: any
local segButtons: { TextButton } = {}
local part = "titles"
local drawnKey = ""

-- Earned titles only (TTL-01-AC4 rev 111), in TitleLogic.view's order (earned first).
local function earnedTitles(): { TitleLogic.Card }
	local out: { TitleLogic.Card } = {}
	for _, c in TitleLogic.view(ProfileController.state) do
		if c.earned then
			table.insert(out, c)
		end
	end
	return out
end

local function uiScale(): number
	local s = if probe then probe.AbsoluteSize.X / 100 else 1
	return if s > 0 then s else 1
end

-- Titles -------------------------------------------------------------------------------------------

local function titleCard(parent: Instance, c: TitleLogic.Card, g: TitlesLayout.Grid, r: StyleLayout.Rect)
	local t = c.title
	local frame = Kit.new("Frame", { Name = t.id, BackgroundColor3 = P.panelLight, Parent = parent })
	place(frame, r)
	Kit.corner(frame)
	Kit.frost(frame, Kit.ICE_RIM, true)
	local rim = frame:FindFirstChildOfClass("UIStroke") :: UIStroke
	rim.Thickness = 3
	local color = TitleLogic.color(t)
	rim.Color = color
	local name = Kit.label({
		Name = "TitleName",
		FontFace = Theme.font.display,
		TextSize = TitlesLayout.NAME_TEXT,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = t.name,
		TextColor3 = color,
		Parent = frame,
	})
	place(name, g.name)
	-- only the worn title says so (every listed title is earned: no "Earned" label, no how-to line)
	if c.equipped then
		local status = Kit.label({
			Name = "Status",
			TextSize = TitlesLayout.TEXT,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = T.wearing,
			TextColor3 = P.good,
			Parent = frame,
		})
		place(status, g.status)
	end
	local action = Kit.textButton(
		"Action",
		if c.equipped then T.takeOff else T.wear,
		TitlesLayout.ACTION_W,
		TitlesLayout.BUTTON,
		if c.equipped then P.panel else P.button
	)
	action.TextSize = TitlesLayout.TEXT
	action.Parent = frame
	place(action, g.action)
	local id = t.id
	local equipped = c.equipped
	action.Activated:Connect(function()
		Net.event("TitleEquip"):FireServer(if equipped then "" else id)
	end)
end

local function emptyShelf(message: string): number
	Kit.label({
		Name = "Empty",
		Text = message,
		TextSize = StyleLayout.TEXT,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, StyleLayout.TOP),
		Size = UDim2.new(1, 0, 0, 60),
		Parent = content,
	})
	return StyleLayout.TOP + 60
end

local function drawTitles(w: number, h: number): number
	local g = TitlesLayout.grid(w, math.max(0, h - StyleLayout.TOP), measure, true)
	local cards = earnedTitles()
	if #cards == 0 then
		return emptyShelf(S.noTitles)
	end
	local holder = Kit.new("Frame", {
		Name = "Titles",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, StyleLayout.TOP - g.gridTop),
		Size = UDim2.fromOffset(g.gridW, TitlesLayout.height(g, #cards)),
		Parent = content,
	})
	for i, c in cards do
		titleCard(holder, c, g, TitlesLayout.card(g, i))
	end
	return StyleLayout.TOP - g.gridTop + TitlesLayout.height(g, #cards)
end

-- Beams and Decor -----------------------------------------------------------------------------------

local function swatch(tile: Frame, core: Color3, edge: Color3)
	tile.BackgroundColor3 = Color3.new(1, 1, 1)
	Kit.new("UIGradient", { Color = ColorSequence.new(core, edge), Parent = tile })
end

local function decorIcon(tile: Frame)
	tile.BackgroundColor3 = P.panel
	local box = Kit.new("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.72, 0.72),
		BackgroundTransparency = 1,
		Parent = tile,
	})
	for _, s in
		{
			{ 0.5, 0.82, 0.9, 0.26, "#6FAE5B", 0.5 },
			{ 0.5, 0.52, 0.42, 0.5, "#B98A5A", 0.2 },
			{ 0.5, 0.3, 0.5, 0.12, "#E8D2B0", 0.5 },
		} :: { { any } }
	do
		local f = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(s[1], s[2]),
			Size = UDim2.fromScale(s[3], s[4]),
			BackgroundColor3 = Color3.fromHex(s[5]),
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = box,
		})
		Kit.corner(f, UDim.new(s[6], 0))
	end
end

local function tileCard(
	g: StyleLayout.Tiles,
	i: number,
	name: string,
	on: boolean,
	stateText: string,
	paint: (Frame) -> (),
	onPress: () -> ()
)
	local button = Kit.textButton(`Item{i}`, "", g.cardW, g.cardH, P.panelLight)
	place(button, StyleLayout.card(g, i))
	button.Parent = content
	local tile = Kit.new("Frame", { Name = "Tile", BackgroundColor3 = P.panel, Parent = button })
	place(tile, g.tile)
	Kit.corner(tile)
	paint(tile)
	Kit.stroke(tile, if on then P.good else Kit.ICE_RIM, if on then 4 else 2)
	if on then
		local mark = Kit.new("Frame", {
			Name = "On",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 4, 0, -4),
			Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = P.good,
			ZIndex = 4,
			Parent = tile,
		})
		Kit.corner(mark, UDim.new(0.5, 0))
		Kit.stroke(mark, P.stroke, 2)
	end
	local label = Kit.label({
		Name = "Name",
		FontFace = Theme.font.display,
		TextSize = StyleLayout.NAME_TEXT,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = name,
		Parent = button,
	})
	place(label, g.name)
	if stateText ~= "" then
		local state = Kit.label({
			Name = "State",
			TextSize = StyleLayout.TEXT,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = stateText,
			TextColor3 = P.good,
			Parent = button,
		})
		place(state, g.state)
	end
	button.Activated:Connect(onPress)
end

local function drawBeams(w: number): number
	local g = StyleLayout.tiles(w, measure)
	local list = StyleLogic.wardrobe(ProfileController.state.style).looks
	for i, entry in list do
		local look = Style.lookById[entry.id]
		local id = entry.id
		tileCard(
			g,
			i,
			if look then look.name else S.heater,
			entry.on,
			if entry.on then S.wearing else "",
			function(tile)
				if look then
					swatch(tile, look.core, look.edge)
				else
					swatch(tile, BeamLogic.DEFAULT_CORE, BeamLogic.DEFAULT_COLOR)
				end
			end,
			function()
				Net.event("StyleEquip"):FireServer("beam", id)
			end
		)
	end
	return StyleLayout.height(g, #list)
end

local function drawDecor(w: number): number
	local g = StyleLayout.tiles(w, measure)
	local list = StyleLogic.wardrobe(ProfileController.state.style).items
	if #list == 0 then
		return emptyShelf(S.noDecor)
	end
	for i, entry in list do
		local item = Style.itemById[entry.id]
		local id, on = entry.id, entry.on
		tileCard(g, i, if item then item.name else id, on, if on then S.shown else "", decorIcon, function()
			Net.event("StyleEquip"):FireServer("decor", id, not on)
		end)
	end
	return StyleLayout.height(g, #list)
end

-- Panel ---------------------------------------------------------------------------------------------

local function refresh()
	if not built then
		return
	end
	local s = uiScale()
	local w, h = host.AbsoluteSize.X / s, host.AbsoluteSize.Y / s
	if w < 2 or h < 2 then
		return
	end
	local state = ProfileController.state
	if HudController.isOpen() == PANEL then
		HudController.seenReward(part)
		for i, b in segButtons do
			HudController.rewardSection(b, StyleLayout.PARTS[i])
		end
	end
	local key = table.concat({
		part,
		tostring(math.floor(w)),
		tostring(math.floor(h)),
		HttpService:JSONEncode({ state.style, state.titles }),
	}, "|")
	if key == drawnKey then
		return
	end
	drawnKey = key
	for _, child in content:GetChildren() do
		if child.Name ~= "Segments" then
			child:Destroy()
		end
	end
	local segs = StyleLayout.segments(w)
	for i, b in segButtons do
		place(b, segs[i])
		b.BackgroundColor3 = if StyleLayout.PARTS[i] == part then P.button else P.panelLight
	end
	local height = if part == "beams" then drawBeams(w) elseif part == "decor" then drawDecor(w) else drawTitles(w, h)
	content.Size = UDim2.fromOffset(math.max(0, w - StyleLayout.GAP), height)
end

local function build(body: ScrollingFrame)
	host = body
	probe = Kit.new("Frame", {
		Name = "ScaleProbe",
		Size = UDim2.fromOffset(100, 100),
		BackgroundTransparency = 1,
		Parent = body,
	})
	content = Kit.new("Frame", {
		Name = "Style",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Parent = body,
	})
	local segHolder = Kit.new("Frame", {
		Name = "Segments",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = content,
	})
	for i, key in StyleLayout.PARTS do
		local b = Kit.textButton(`Segment{i}`, S[key], 120, StyleLayout.BUTTON, P.panelLight)
		b.FontFace = Theme.font.display
		b.TextSize = StyleLayout.SEGMENT_TEXT
		b.Parent = segHolder
		b.Activated:Connect(function()
			if part ~= key then
				part = key
				drawnKey = ""
				refresh()
			end
		end)
		segButtons[i] = b
	end
	built = true
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		drawnKey = ""
		refresh()
	end)
	refresh()
end

-- Lifecycle ------------------------------------------------------------------------------------------

function StyleController.init()
	HudController.registerPanel(PANEL, build)
	HudController.setTabs({ "Items", PANEL })
end

function StyleController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what == "state" and HudController.isOpen() == PANEL then
			refresh()
		end
	end)
	HudController.onOpen(function(name)
		if name == PANEL then
			refresh()
		end
	end)
end

-- For checks (Studio): what the wardrobe shows now.
function StyleController.debugState(): { [string]: any }
	local w = StyleLogic.wardrobe(ProfileController.state.style)
	local titles = earnedTitles()
	local ids = {}
	for _, c in titles do
		table.insert(ids, c.title.id)
	end
	return { built = built, part = part, looks = w.looks, items = w.items, titles = ids }
end

return StyleController
