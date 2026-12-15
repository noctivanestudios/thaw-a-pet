--!strict
-- Achievements on the client (ACH-02; GAME_SPEC R28, §8 "Achievements panel" and "Achievement toast";
-- spec rev 111, rev 117). Replaces NotesController (rev 85's Field Notes panel). The server owns every
-- achievement (Systems/Achievements, no remote); this controller only draws the `achievements` view of
-- the state snapshot (Logic/AchievementLogic.View: a locked zone sends only its row count, a secret row
-- or an unfound secret only its place) and shows the merged toast.
-- * Panel: opened by the Achievements rail button (trophy, caption "Trophies", no count badge, owner rev
--   107); nothing opens by itself. Its segments Zones | General | Secrets are the card's header tabs
--   (HudController.setTabs; Secrets only while a secret is listed); the rail button opens the segment
--   last used this session (HudController.setRailTarget). Zones opens on the zone the player stands in
--   (in the hub: the newest unlocked zone). Rects and texts: Logic/AchievementsLayout.
-- * Rows are selectable for the gamepad (segments -> chips -> rows) and do nothing when pressed.
-- * Toast: one per Notify("achievement") payload; several completions of one server frame arrive
--   together and merge into "N trophies" (spec rev 158); a Studio test fixture's payload shows nothing.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local Biomes = require(Shared.Config.Biomes)
local TitleLogic = require(Shared.Logic.TitleLogic)
local Style = require(Shared.Config.Style)
local Titles = require(Shared.Config.Titles)
local UiText = require(Shared.Config.UiText)
local AchievementLogic = require(Shared.Logic.AchievementLogic)
local AchievementsLayout = require(Shared.Logic.AchievementsLayout)
local ZoneLogic = require(Shared.Logic.ZoneLogic)
local Kit = require(script.Parent.Parent.UI.Kit)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local AchievementsController = {}
AchievementsController.order = 33 -- after HudController (5), which builds the rail and its button

local P = Theme.palette
local A = UiText.achievements
local L = AchievementsLayout
local SEG = AchievementsLayout.SEGMENTS
local ZONES, GENERAL, SECRETS = SEG[1], SEG[2], SEG[3]
local player = Players.LocalPlayer

-- the labels' faces (Theme.font); TextService:GetTextBoundsAsync measures exactly these
local DISPLAY_FACE = Theme.font.display
local BODY_FACE = Theme.font.bodyBold
-- the same families as Enum fonts, only for GetTextSize when GetTextBoundsAsync fails
local DISPLAY_ENUM = Enum.Font.FredokaOne
local BODY_ENUM = Enum.Font.BuilderSansBold

-- Text measure for AchievementsLayout (logical px), with the labels' own FontFace. GetTextBoundsAsync
-- yields (the font may load), so a panel lays out in its own thread (refresh); results are cached.
local measured: { [string]: Vector2 } = {}
local function measure(text: string, width: number, size: number, display: boolean): (number, number)
	local w = if width == math.huge then 0 else math.max(1, width)
	local key = `{if display then "d" else "b"}|{size}|{w}|{text}`
	local hit = measured[key]
	if hit then
		return hit.X, hit.Y
	end
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.Font = if display then DISPLAY_FACE else BODY_FACE
	params.Size = size
	params.Width = w
	local ok, bounds = pcall(function(): Vector2
		return TextService:GetTextBoundsAsync(params)
	end)
	params:Destroy()
	if ok then
		measured[key] = bounds
		return bounds.X, bounds.Y
	end
	local v = TextService:GetTextSize(
		text,
		size,
		if display then DISPLAY_ENUM else BODY_ENUM,
		Vector2.new(if w > 0 then w else 100000, 100000)
	)
	return v.X, v.Y
end

local function place(gui: GuiObject, r: AchievementsLayout.Rect)
	gui.Position = UDim2.fromOffset(r.x, r.y)
	gui.Size = UDim2.fromOffset(r.w, r.h)
end

local function label(parent: Instance, name: string, size: number, display: boolean?): TextLabel
	return Kit.label({
		Name = name,
		FontFace = if display then DISPLAY_FACE else BODY_FACE,
		TextSize = size,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = parent,
	})
end

-- A shape in an icon box (Scale units, centre anchored), as UI/Kit's icons draw.
local function shape(parent: Instance, cx: number, cy: number, w: number, h: number, color: Color3, round: number?)
	local f = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(cx, cy),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = parent,
	})
	if round then
		Kit.corner(f, UDim.new(round, 0))
	end
	return f
end

-- A drawn tick box (no glyphs): a filled box with a check.
local function tick(parent: Instance): Frame
	local box = Kit.new("Frame", { Name = "Tick", BackgroundColor3 = P.good, Parent = parent })
	Kit.corner(box, UDim.new(0.25, 0))
	Kit.stroke(box, P.stroke, 2)
	for _, leg in { { x = 0.36, y = 0.6, w = 0.34, rot = 45 }, { x = 0.6, y = 0.47, w = 0.6, rot = -50 } } do
		Kit.new("Frame", {
			Name = "Check",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(leg.x, leg.y),
			Size = UDim2.fromScale(leg.w, 0.14),
			Rotation = leg.rot,
			BackgroundColor3 = Theme.ICE_WHITE,
			BorderSizePixel = 0,
			Parent = box,
		})
	end
	return box
end

-- The reward tile (§8): a coin with the amount, a two-colour beam swatch with its style mark, the decor
-- icon, the Income Rush chevrons with the minutes, a rosette in the title's rarity colour; a
-- frosted plain tile for a locked row, "?" for a hidden one. `size`: 48 (rows) or 72 (secrets).
local function rewardTile(
	parent: Instance,
	r: AchievementsLayout.Rect,
	reward: AchievementLogic.RewardView?,
	hidden: boolean?
): Frame
	local tile = Kit.new("Frame", { Name = "Reward", BackgroundColor3 = P.panel, Parent = parent })
	place(tile, r)
	Kit.corner(tile)
	local text = if r.w >= 64 then 22 else 18
	local function icon(box: number, y: number): Frame
		return Kit.new("Frame", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromScale(box, box),
			BackgroundTransparency = 1,
			Parent = tile,
		})
	end
	local function caption(s: string)
		local c = Kit.label({
			Name = "Amount",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -1),
			Size = UDim2.new(1, -2, 0, text + 2),
			TextSize = text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = s,
			ZIndex = 4,
			Parent = tile,
		})
		c.TextScaled = false
	end
	local k = if reward and not hidden then reward.kind else nil
	if k == nil then
		Kit.frost(tile, Kit.ICE_RIM, true)
		if hidden then
			local q = label(tile, "Hidden", math.floor(r.h * 0.5), true)
			q.Size = UDim2.fromScale(1, 1)
			q.TextXAlignment = Enum.TextXAlignment.Center
			q.TextYAlignment = Enum.TextYAlignment.Center
			q.Text = A.hidden
		end
		return tile
	end
	Kit.stroke(tile, Kit.ICE_RIM, 2)
	local rv = reward :: AchievementLogic.RewardView
	if k == "coins" then
		Kit.icons.Coin(icon(0.5, 0.34), P.coins, P.panel)
		caption(AchievementsLayout.coinText(rv))
	elseif k == "beam" then
		local look = if rv.id then Style.lookById[rv.id] else nil
		tile.BackgroundColor3 = Color3.new(1, 1, 1)
		if look then
			Kit.new("UIGradient", {
				Color = ColorSequence.new(look.core, look.edge),
				Rotation = 0,
				Parent = tile,
			})
			-- the style mark: pulse two bars, sparkle three dots, solid none
			local box = icon(0.6, 0.5)
			if look.style == "pulse" then
				shape(box, 0.5, 0.35, 0.8, 0.12, Theme.ICE_WHITE, 0.5)
				shape(box, 0.5, 0.65, 0.8, 0.12, Theme.ICE_WHITE, 0.5)
			elseif look.style == "sparkle" then
				shape(box, 0.25, 0.3, 0.18, 0.18, Theme.ICE_WHITE, 0.5)
				shape(box, 0.7, 0.45, 0.18, 0.18, Theme.ICE_WHITE, 0.5)
				shape(box, 0.4, 0.75, 0.18, 0.18, Theme.ICE_WHITE, 0.5)
			end
		end
	elseif k == "decor" then
		-- a small prop on a mound (the item models come with world/PenDecor, STY-01 part B)
		local box = icon(0.72, 0.5)
		shape(box, 0.5, 0.82, 0.9, 0.26, Color3.fromHex("#6FAE5B"), 0.5)
		shape(box, 0.5, 0.52, 0.42, 0.5, Color3.fromHex("#B98A5A"), 0.2)
		shape(box, 0.5, 0.3, 0.5, 0.12, Color3.fromHex("#E8D2B0"), 0.5)
	elseif k == "boost" then
		Kit.icons.Boost(icon(0.46, 0.32), P.coins, P.panel)
		caption(AchievementsLayout.boostText(rv))
	elseif k == "title" then
		local t = if rv.id then Titles.byId[rv.id] else nil
		local color = if t then TitleLogic.color(t) else P.coins
		local box = icon(0.7, 0.46)
		shape(box, 0.36, 0.78, 0.22, 0.4, color, 0.2).Rotation = 15
		shape(box, 0.64, 0.78, 0.22, 0.4, color, 0.2).Rotation = -15
		shape(box, 0.5, 0.4, 0.66, 0.66, color, 0.5)
		shape(box, 0.5, 0.4, 0.34, 0.34, Theme.ICE_WHITE, 0.5)
	end
	return tile
end

local function compact(): boolean
	local l = HudController.currentLayout()
	return l ~= nil and l.compact
end

local function view(): AchievementLogic.View?
	local v = ProfileController.state.achievements
	return if type(v) == "table" and type(v.zones) == "table" then v :: AchievementLogic.View else nil
end

-- Panels ---------------------------------------------------------------------------------------------

type Host = { body: ScrollingFrame, probe: Frame, content: Frame, key: string }
local hosts: { [string]: Host } = {}
local chosenZone: string? = nil
local lastSegment = ZONES
local tabCount = 0

local function uiScale(h: Host): number
	local s = h.probe.AbsoluteSize.X / 100
	return if s > 0 then s else 1
end

-- Draws the rows of a list into `holder`.
local function drawRows(holder: Frame, list: AchievementsLayout.List, texts: { AchievementsLayout.RowText })
	for i, rr in list.rows do
		local rt = texts[i]
		local frame = Kit.new("Frame", {
			Name = `Row{i}`,
			BackgroundColor3 = P.panelLight,
			Selectable = true, -- gamepad: segments -> chips -> rows (the list scrolls with the selection)
			Parent = holder,
		})
		place(frame, rr.frame)
		Kit.corner(frame)
		Kit.frost(frame, Kit.ICE_RIM, true)
		local function local_(r: AchievementsLayout.Rect): AchievementsLayout.Rect
			return { x = r.x - rr.frame.x, y = r.y - rr.frame.y, w = r.w, h = r.h }
		end
		rewardTile(frame, local_(rr.tile), rt.reward, rt.hidden)
		local s = AchievementsLayout.sizes(compact())
		local name = label(frame, "Name", s.name, true)
		name.Text = rt.name
		name.TextColor3 = if rt.how == nil then P.textMuted else P.text
		place(name, local_(rr.name))
		if rr.how and rt.how then
			local how = label(frame, "How", s.how)
			how.Text = rt.how
			how.TextColor3 = if rt.done then P.textMuted else P.text
			place(how, local_(rr.how))
		end
		if rr.progress and rt.progress then
			local pr = label(frame, "Progress", s.how)
			pr.Text = rt.progress
			pr.TextXAlignment = Enum.TextXAlignment.Right
			place(pr, local_(rr.progress))
		end
		if rr.tick then
			place(tick(frame), local_(rr.tick))
		end
		local pips = rt.pips
		if rr.pips and pips then
			for j, pr in rr.pips do
				local pip = Kit.new("Frame", {
					Name = `Pip{j}`,
					BackgroundColor3 = if pips[j] then P.good else P.panel,
					Parent = frame,
				})
				place(pip, local_(pr))
				Kit.corner(pip, UDim.new(0.5, 0))
				Kit.stroke(pip, P.stroke, 1)
			end
		end
	end
end

local function zoneRows(z: AchievementLogic.ZoneView): { AchievementsLayout.RowText }
	local out: { AchievementsLayout.RowText } = {}
	if not z.open or not z.rows then
		for i = 1, z.count do
			out[i] = AchievementsLayout.rowText(nil)
		end
		return out
	end
	for i, row in z.rows do
		out[i] = AchievementsLayout.rowText(row)
	end
	return out
end

local function drawZones(h: Host, w: number, hgt: number, v: AchievementLogic.View)
	local zone = chosenZone or AchievementsLayout.startZone(v, nil)
	local zv: AchievementLogic.ZoneView? = nil
	for _, z in v.zones do
		if z.zone == zone then
			zv = z
		end
	end
	local z = zv or v.zones[1]
	if not z then
		return
	end
	local c = compact()
	local key = `{math.floor(w)}|{math.floor(hgt)}|{c}|{z.zone}|{HttpService:JSONEncode(v.zones)}`
	if key == h.key then
		return
	end
	local b = Biomes.byId[z.zone]
	local texts = zoneRows(z)
	local lay = AchievementsLayout.zones(w, hgt, #v.zones, if b then b.name else z.zone, texts, c, measure)
	h.key = key
	local holder = h.content
	holder:ClearAllChildren()
	for i, zz in v.zones do
		local zb = Biomes.byId[zz.zone]
		local chip = Kit.textButton(
			`Zone{i}`,
			tostring(i),
			L.CHIP,
			L.CHIP,
			if zz.open and zb then zb.palette.accent else P.buttonDisabled
		)
		chip.FontFace = DISPLAY_FACE
		chip.TextSize = 22
		chip.TextColor3 = if zz.open then P.text else P.textMuted
		place(chip, lay.chips[i])
		chip.Parent = holder
		if zz.zone == z.zone then
			Kit.stroke(chip, Theme.ICE_WHITE, 3)
		end
		if not zz.open then
			-- a small drawn lock in the chip's corner (no glyph)
			local box = Kit.new("Frame", {
				Name = "Lock",
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -3, 1, -3),
				Size = UDim2.fromOffset(16, 16),
				BackgroundTransparency = 1,
				Parent = chip,
			})
			shape(box, 0.5, 0.68, 0.9, 0.6, P.textMuted, 0.2)
			local hoop = shape(box, 0.5, 0.3, 0.6, 0.6, P.textMuted, 0.5)
			hoop.BackgroundTransparency = 1
			Kit.stroke(hoop, P.textMuted, 2)
		end
		local id = zz.zone
		chip.Activated:Connect(function()
			chosenZone = id
			task.spawn(AchievementsController.refresh)
		end)
	end
	if lay.name and b then
		local name = label(holder, "ZoneName", AchievementsLayout.sizes(c).name, true)
		name.Text = b.name
		name.TextYAlignment = Enum.TextYAlignment.Center -- wraps under the chips on narrow bodies
		place(name, lay.name)
	end
	drawRows(holder, lay.list, texts)
	holder.Size = UDim2.fromOffset(lay.list.w, lay.height)
end

local function drawGeneral(h: Host, w: number, v: AchievementLogic.View)
	local c = compact()
	local key = `{math.floor(w)}|{c}|{HttpService:JSONEncode(v.general)}`
	if key == h.key then
		return
	end
	local texts: { AchievementsLayout.RowText } = {}
	for i, row in v.general do
		texts[i] = AchievementsLayout.rowText(row)
	end
	local list = AchievementsLayout.list(w, 0, texts, c, measure)
	h.key = key
	h.content:ClearAllChildren()
	drawRows(h.content, list, texts)
	h.content.Size = UDim2.fromOffset(list.w, list.height)
end

local function drawSecrets(h: Host, w: number, v: AchievementLogic.View)
	local key = `{math.floor(w)}|{HttpService:JSONEncode(v.secrets)}`
	if key == h.key then
		return
	end
	local grid = AchievementsLayout.secrets(w, #v.secrets)
	h.key = key
	h.content:ClearAllChildren()
	for i, s in v.secrets do
		local cell = grid.cells[i]
		local tile = rewardTile(h.content, cell.tile, if s.found then s.reward else nil, not s.found)
		tile.Name = `Secret{i}`
		tile.Selectable = true
		if s.found and s.name then
			local name = label(h.content, `SecretName{i}`, L.SECRET_TEXT)
			name.Text = s.name
			name.TextXAlignment = Enum.TextXAlignment.Center
			name.TextTruncate = Enum.TextTruncate.AtEnd
			place(name, cell.name)
		end
	end
	h.content.Size = UDim2.fromOffset(math.max(0, w - L.SCROLLBAR_GAP), grid.height)
end

local function draw(name: string)
	local h = hosts[name]
	local v = view()
	if not h or not v then
		return
	end
	local s = uiScale(h)
	local w, hgt = h.body.AbsoluteSize.X / s, h.body.AbsoluteSize.Y / s
	if w < 2 then
		return
	end
	if name == ZONES then
		drawZones(h, w, hgt, v)
	elseif name == GENERAL then
		drawGeneral(h, w, v)
	elseif name == SECRETS then
		drawSecrets(h, w, v)
	end
end

-- The Secrets tab only while a secret is listed.
local function syncTabs()
	local v = view()
	local n = if v then #v.secrets else 0
	local segs = AchievementsLayout.segments(n)
	if #segs ~= tabCount then
		tabCount = #segs
		HudController.setTabs(segs)
	end
end

-- One refresh at a time (draw may yield while measuring); a call meanwhile runs it once more after.
local refreshing = false
local refreshAgain = false
function AchievementsController.refresh()
	if refreshing then
		refreshAgain = true
		return
	end
	refreshing = true
	repeat
		refreshAgain = false
		local open = HudController.isOpen()
		if open and hosts[open] then
			xpcall(draw, function(err: unknown)
				warn(`[achievements] panel: {err}`)
			end, open)
		end
	until not refreshAgain
	refreshing = false
end

local function builder(name: string): (ScrollingFrame) -> ()
	return function(body: ScrollingFrame)
		local probe = Kit.new("Frame", {
			Name = "ScaleProbe",
			Size = UDim2.fromOffset(100, 100),
			BackgroundTransparency = 1,
			Parent = body,
		})
		local content = Kit.new("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(0, 0),
			Parent = body,
		})
		hosts[name] = { body = body, probe = probe, content = content, key = "" }
		body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			local h = hosts[name]
			if h then
				h.key = ""
			end
			task.spawn(AchievementsController.refresh)
		end)
	end
end

-- Toast ----------------------------------------------------------------------------------------------

local function onNotify(kind: any, payload: any)
	if kind ~= "achievement" then
		return
	end
	local text = AchievementsLayout.toastText(payload)
	if text then
		HudController.toast(text, "good")
	end
end

-- Lifecycle ------------------------------------------------------------------------------------------

function AchievementsController.init()
	for _, name in SEG do
		HudController.registerPanel(name, builder(name))
	end
	syncTabs()
	-- the rail button opens the segment last used this session (§8)
	HudController.setRailTarget(ZONES, function(): string?
		return if lastSegment == SECRETS and tabCount < 3 then ZONES else lastSegment
	end)
	Net.event("Notify").OnClientEvent:Connect(onNotify)
end

function AchievementsController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what)
		if what ~= "state" then
			return
		end
		syncTabs()
		local open = HudController.isOpen()
		if open and hosts[open] then
			task.spawn(AchievementsController.refresh)
		end
	end)
	HudController.onOpen(function(name)
		if not table.find(SEG, name) then
			return
		end
		if name == ZONES and lastSegment ~= ZONES or chosenZone == nil then
			-- opening on Zones: the zone the player stands in (the hub: the newest unlocked zone)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local at = if root and root:IsA("BasePart") then ZoneLogic.areaAt(root.Position) else nil
			chosenZone = AchievementsLayout.startZone(view(), at)
		end
		lastSegment = name
		task.spawn(AchievementsController.refresh)
	end)
end

-- For checks (Studio): what the panel shows now.
function AchievementsController.debugState(): { [string]: any }
	local v = view()
	local zones = {}
	if v then
		for _, z in v.zones do
			table.insert(zones, { zone = z.zone, open = z.open, count = z.count, done = z.done })
		end
	end
	return {
		open = HudController.isOpen(),
		segment = lastSegment,
		zone = chosenZone,
		tabs = tabCount,
		zones = zones,
		general = if v then #v.general else 0,
		secrets = if v then #v.secrets else 0,
	}
end

return AchievementsController
