--!strict
-- Bestiary panel (GAME_SPEC §4 Bestiary, §8 Screens; ALB-01 rev 35), opened from the rail's Bestiary
-- button (HudController panel "Album"). Select an entry for its notes and look swatches.
-- * Header: "N / 151 found" (spec rev 159), a thin completion bar, the milestones' bonus text and the
--   next milestone (AlbumLogic.nextLine; spec rev 151, owner: the Ember mechanic is removed, so no Ember
--   chips under the bar).
-- * A numbered list of all 151 entries (spec rev 159): "#001", a small turning-free model icon (or a dark "?" tile),
--   the name (or "???"), the rarity as a dot and a word, and a caught mark.
-- * The selected entry: a slowly turning model (drag to rotate) on a panel tinted by its zone, number
--   and name, a rarity chip, "Owned x N", the look swatches ("?" for a look not caught) and the lines
--   the research level reveals; locked lines are not shown (owner 2026-12-04: no Upgrades hints).
-- The list stays beside the entry, reducing to a strip of tiles on phones. The panel draws
-- only the server's view
-- (GetBestiary, Logic/AlbumLogic.view): an undiscovered entry arrives as its number alone at research
-- level 0. Rev 81: a found entry carries every line at once; from level 1 an unfound entry carries
-- `sil` (drawn as a flat dark silhouette, Logic/BestiaryLayout.silhouetteLook, in its row tile and the
-- turning preview, on a light zone-tinted panel) and the lines the level reveals; at level 4 every
-- swatch shows its variant's chance under it.
--
-- Performance: the 120 rows are plain frames; 3D icons exist only for found or silhouette rows near
-- the visible window (at most LIST_VIEWPORTS, built two per frame), plus the one preview.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local AlbumLogic = require(ReplicatedStorage.Shared.Logic.AlbumLogic)
local BestiaryLayout = require(ReplicatedStorage.Shared.Logic.BestiaryLayout)
local PetTypes = require(ReplicatedStorage.Shared.Config.PetTypes)
local PetLook = require(ReplicatedStorage.Shared.Logic.PetLook)
local PetInfo = require(ReplicatedStorage.Shared.Logic.PetInfo)
local PetDisplay = require(ReplicatedStorage.Shared.PetDisplay)
local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local SpecimenSize = require(ReplicatedStorage.Shared.Logic.SpecimenSize)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkView = require(ReplicatedStorage.Shared.Logic.SparkView)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Format = require(ReplicatedStorage.Shared.Format)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Kit = require(script.Parent.Parent.UI.Kit)
local PetModel = require(script.Parent.Parent.UI.PetModel)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)

local BestiaryController = {}
BestiaryController.order = 32

local P = Theme.palette
local T = UiText.bestiary
local PANEL = "Album" -- the rail key (HudLayout.RAIL_ORDER); shown as "Bestiary"

local TEXT = Theme.size.textMin -- 18 px, the phone floor
local BONUS_FONT = Enum.Font.BuilderSansBold -- Theme.font.bodyBold (the header's bonus text), for GetTextSize
local GAP = 12 -- gap rule: max(12, 0.2 x 60 px rows)
local ROW_H = 60
local ROW_PITCH = ROW_H + GAP
local ICON = 48
local MARK = 22
local PLATE_RIGHT = 10 -- the row's Spark plate ends where the caught tick does (it replaces it)
-- panel rects come from the pure Logic/BestiaryLayout (tests/Cnt02.spec pins them on the HUD frames)
local SCROLLBAR = BestiaryLayout.SCROLLBAR

local FADE = 24 -- scroll cue height
local LIST_VIEWPORTS = 11 -- live row icons (+ the preview: about 12 in all)
local BUILDS_PER_FRAME = 2
local TURN_SPEED = 0.45 -- rad/s: the preview's idle turn
local DRAG_RATE = 0.012 -- rad per px dragged
local DRAG_REST = 1.5 -- s after a drag before the idle turn resumes
local POLL = 0.25

type Row = {
	n: number,
	button: TextButton,
	tile: Frame,
	unknown: TextLabel,
	name: TextLabel,
	number: TextLabel,
	dot: Frame,
	rarity: TextLabel,
	mark: Frame,
	plate: SparkBadge.Badge, -- QLT-02: the best Spark grade caught, left of the caught mark
	stroke: UIStroke,
	id: string?, -- species shown (nil: locked)
	silId: string?, -- rev 81: an unfound species drawn as a silhouette (research level 1+)
	viewport: ViewportFrame?,
}

local built = false

local view: { [string]: any }? = nil
local fetching = false
local wantFetch = false
local lastSig = ""
local sinceSig = 0

local wide = true
local selected = 0 -- the entry shown (0: none yet; the first found one once the view arrives)

local rows: { [number]: Row } = {}
local liveViewports = 0
local loadQueued = false
local loadVisible: () -> ()

local body: ScrollingFrame = nil :: any
local probe: Frame = nil :: any -- 100 x 100 logical px: AbsoluteSize / 100 = the panel's UI scale
local header: Frame = nil :: any
local countLabel: TextLabel = nil :: any
local bonusLabel: TextLabel = nil :: any
local nextLabel: TextLabel = nil :: any -- the next milestone (ALB-01-AC8)
local barFill: Frame = nil :: any
local bar: Frame = nil :: any
local list: ScrollingFrame = nil :: any
local loadingLabel: TextLabel = nil :: any

local detail: Frame = nil :: any
local previewHolder: Frame = nil :: any
local previewGradient: UIGradient = nil :: any
local previewUnknown: TextLabel = nil :: any
local pageScale: UIScale = nil :: any
local titleRow: Frame = nil :: any
local headerScale: UIScale = nil :: any
local entryHost: Frame = nil :: any
local titleLabel: TextLabel = nil :: any
local chipRow: Frame = nil :: any
local chip: Frame = nil :: any
local chipLabel: TextLabel = nil :: any
local chipStroke: UIStroke = nil :: any
local ownedLabel: TextLabel = nil :: any
local swatchRow: Frame = nil :: any
-- takes no input. Rev 81: at L4 each carries its variant's chance under it.
type SwatchView = {
	corner: UICorner,
	rimCorner: UICorner,
	button: TextButton,
	ring: Frame,
	q: TextLabel,
	metal: UIGradient,
	chance: TextLabel,
}
local swatches: { [string]: SwatchView } = {}
local swatchLabelled = false -- the shown entry has variant chances (L4)
local shownLook = "normal" -- the look the preview shows
local shownFor = "" -- ... for this species (another species opens with PetLook.defaultLook)
local caughtLooks: { string } = {}
local lines: Frame = nil :: any

-- scroll cues beside a scroller (see makeFades)
type Fades = { top: Frame, bottom: Frame, scroller: ScrollingFrame }
local listFades: Fades = nil :: any

-- preview state
local preview = {
	vp = nil :: ViewportFrame?,
	twinkle = nil :: Frame?, -- CNT-02: beside the viewport, in previewHolder (PetDisplay.twinkleBeside)
	model = nil :: Model?,
	center = Vector3.zero,
	pivot0 = CFrame.identity,
	yaw = -0.5,
	key = "",
	dragging = false,
	dragInput = nil :: InputObject?,
	lastX = 0,
	lastDrag = -math.huge,
}

local function isOpen(): boolean
	return HudController.isOpen() == PANEL
end

local function rarityOf(id: any): Rarities.Rarity
	return (type(id) == "string" and Rarities.byId[id]) or Rarities.list[1]
end

local function rarityColor(r: Rarities.Rarity): Color3
	return if r.id == "divine" then Rarities.DIVINE_RIM else r.color
end

local function zoneName(id: any): string
	local b = if type(id) == "string" then Biomes.byId[id] else nil
	return if b then b.name else ""
end

local function uiScale(): number
	local s = if probe then probe.AbsoluteSize.X / 100 else 1
	return if s > 0 then s else 1
end

local function entry(n: number): { [string]: any }?
	local v = view
	local e = v and v.entries[n]
	return if type(e) == "table" then e else nil
end

local function found(e: { [string]: any }?): boolean
	return e ~= nil and type(e.id) == "string"
end

-- Rev 81: the species an unfound entry's silhouette shows (research level 1+), from its number
-- (Pets.NUMBERED, replicated config); nil for a found entry or below level 1.
local function silhouetteOf(e: { [string]: any }?): string?
	if not e or found(e) or e.sil ~= true then
		return nil
	end
	local id = PetsConfig.NUMBERED[tonumber(e.n) or 0]
	return if type(id) == "string" and PetsConfig.byId[id] then id else nil
end

-- The zone an entry's lines name (the first of `zones`), nil when not revealed.
local function zoneOf(e: { [string]: any }?): string?
	local z = e and e.zones
	local first = if type(z) == "table" then z[1] else nil
	return if type(first) == "table" and type(first.id) == "string" then first.id else nil
end

-- A flat dark silhouette in a ViewportFrame (rev 81): the tinted model lit by ambient only, so every
-- face is the one colour (BestiaryLayout.SILHOUETTE); returns the frame and the model.
local function silhouetteFrame(speciesId: string): (ViewportFrame?, Model?)
	local look = BestiaryLayout.silhouetteLook(speciesId)
	if not look then
		return nil, nil
	end
	local SIL = BestiaryLayout.SILHOUETTE
	local m = PetDisplay.model(look)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Silhouette"
	vp.BackgroundTransparency = 1
	vp.LightColor = SIL.light
	vp.Ambient = SIL.ambient
	vp.ImageColor3 = Color3.new(1, 1, 1)
	return vp, m
end

-- the first found entry (lowest number), else #1
local function defaultSelection(): number
	local v = view
	if v then
		for n = 1, AlbumLogic.TOTAL do
			if found(entry(n)) then
				return n
			end
		end
	end
	return 1
end

local function pct(x: number): string
	return tostring(math.round(x * 100))
end

local function clearChildren(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function textLine(parent: Instance, name: string, order: number, text: string, color: Color3?): TextLabel
	return Kit.label({
		Name = name,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		FontFace = Theme.font.body,
		TextSize = TEXT,
		TextWrapped = true,
		TextColor3 = color or P.text,
		Text = text,
		LayoutOrder = order,
		Parent = parent,
	})
end

-- Data -----------------------------------------------------------------------------------------------

-- What the cached view depends on (refetched when it changes while the panel is open).
local function signature(): string
	local s = ProfileController.state
	local foundCount, keys, bests = 0, 0, 0
	if type(s.album) == "table" then
		for _, e in s.album do
			if type(e) == "table" and e.d == true then
				foundCount += 1
				if type(e.v) == "table" then
					for _ in e.v do
						keys += 1
					end
				end
				-- best Spark grades (QLT-02): a better catch refreshes the row plate and entry line
				bests += if SparkLogic.isGrade(e.b) then e.b else 0
			end
		end
	end
	-- owned counts: how many pets and which species (a 1-for-1 trade keeps the count)
	local pets, speciesSum = 0, 0
	for _, rec in ProfileController.pets do
		pets += 1
		local sp = if type(rec) == "table" and type(rec.sp) == "string" then PetsConfig.byId[rec.sp] else nil
		speciesSum += if sp then sp.number else 0
	end
	local ms = 0
	if type(s.milestones) == "table" then
		for _ in s.milestones do
			ms += 1
		end
	end
	return `{foundCount}:{keys}:{bests}:{pets}:{speciesSum}:{ms}:{tostring(s.bestiaryLevel)}:{if s.stats
		then s.stats.freed
		else 0}:{if s.stats then s.stats.star5 else 0}`
end

local render: () -> ()

local function fetch()
	if fetching then
		wantFetch = true
		return
	end
	fetching = true
	lastSig = signature()
	task.spawn(function()
		local ok, result = pcall(function()
			return Net.func("GetBestiary"):InvokeServer()
		end)
		fetching = false
		if ok and type(result) == "table" and type(result.entries) == "table" then
			view = result
			if selected == 0 then
				selected = defaultSelection()
			end
			render()
		else
			lastSig = "" -- refused (rate) or failed: the next poll asks again
		end
		if wantFetch then
			wantFetch = false
			fetch()
		end
	end)
end

-- Header -------------------------------------------------------------------------------------------

-- Layout -------------------------------------------------------------------------------------------

-- Scroll cues. Phones draw no scroll bar, so a fade over the top edge shows while content is hidden
-- above and one over the bottom edge while content waits below the fold. They are painted in the
-- card's own colour at their height, so lines and swatches leaving the window fade out instead of
-- ending in hard clipped arcs. They sit beside the scroller (not in its canvas) and take no input.
local function makeFades(scroller: ScrollingFrame): Fades
	local function one(edge: string, rotation: number): Frame
		local f = Kit.new("Frame", {
			Name = scroller.Name .. edge .. "Fade",
			BackgroundColor3 = P.panel,
			BorderSizePixel = 0,
			Active = false,
			Visible = false,
			ZIndex = 5,
			Parent = scroller.Parent,
		})
		-- opaque at the scroller's edge, clear towards its middle
		Kit.new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(0, 1), Parent = f })
		return f
	end
	return { top = one("Top", 90), bottom = one("Bottom", 270), scroller = scroller }
end

-- The card's colour at screen height y: its BackgroundColor3 times its vertical gradient (Kit.frost).
local function cardColorAt(y: number): Color3
	local ancestor = body:FindFirstAncestor("Card")
	if not (ancestor and ancestor:IsA("GuiObject")) then
		return P.panel
	end
	local card = ancestor :: GuiObject
	local base = card.BackgroundColor3
	local gradient = card:FindFirstChildOfClass("UIGradient")
	if not gradient or card.AbsoluteSize.Y <= 0 then
		return base
	end
	local t = math.clamp((y - card.AbsolutePosition.Y) / card.AbsoluteSize.Y, 0, 1)
	local kps = gradient.Color.Keypoints
	local m = kps[#kps].Value
	for i = 1, #kps - 1 do
		local a, b = kps[i], kps[i + 1]
		if t <= b.Time then
			m = a.Value:Lerp(b.Value, if b.Time > a.Time then (t - a.Time) / (b.Time - a.Time) else 0)
			break
		end
	end
	return Color3.new(base.R * m.R, base.G * m.G, base.B * m.B)
end

-- Shows each fade while there is content past its edge (screen px, as loadVisible reads the canvas).
local function updateFades(f: Fades?)
	if not f then
		return
	end
	local sf = f.scroller
	local above, below = false, false
	if built and sf.Visible and sf.AbsoluteWindowSize.Y > 0 then
		local y = sf.CanvasPosition.Y
		above = y > 1
		below = y < sf.AbsoluteCanvasSize.Y - sf.AbsoluteWindowSize.Y - 1
	end
	f.top.Visible = above
	f.bottom.Visible = below
	if above then
		f.top.BackgroundColor3 = cardColorAt(f.top.AbsolutePosition.Y + f.top.AbsoluteSize.Y / 2)
	end
	if below then
		f.bottom.BackgroundColor3 = cardColorAt(f.bottom.AbsolutePosition.Y + f.bottom.AbsoluteSize.Y / 2)
	end
end

local function watchFades(f: Fades)
	for _, prop in { "CanvasPosition", "AbsoluteCanvasSize", "AbsoluteWindowSize", "Visible" } do
		f.scroller:GetPropertyChangedSignal(prop):Connect(function()
			updateFades(f)
		end)
	end
end

-- Places a scroller and its fades (the fades stop short of the scroll bar's gutter).
local function placeScroller(f: Fades, pos: UDim2, size: UDim2)
	f.scroller.Position = pos
	f.scroller.Size = size
	local w = UDim.new(size.X.Scale, size.X.Offset - (SCROLLBAR + 2))
	f.top.Position = pos
	f.top.Size = UDim2.new(w, UDim.new(0, FADE))
	f.bottom.Position = UDim2.new(pos.X, UDim.new(pos.Y.Scale + size.Y.Scale, pos.Y.Offset + size.Y.Offset - FADE))
	f.bottom.Size = UDim2.new(w, UDim.new(0, FADE))
end

local function place(gui: GuiObject, r: BestiaryLayout.Rect)
	gui.Position = UDim2.fromOffset(r.x, r.y)
	gui.Size = UDim2.fromOffset(r.w, r.h)
end

local swatchScale: UIScale = nil :: any
local swatchContent = 0 -- the lines' width the swatches were last placed in
local compactPage = false
local portraitPage = false
local function layoutSwatches(content: number)
	swatchContent = content
	if compactPage then
		local cols = if content < 510 or portraitPage then 3 else 6
		local width = math.floor((content + 4) / cols) - 12
		local start = math.floor((content - (width + 12) * cols + 12) / 2)
		for i, id in Variants.ids do
			local sw = swatches[id]
			local x = start + ((i - 1) % cols) * (width + 12)
			local y = 4 + ((i - 1) // cols) * 60
			place(sw.button, { x = x, y = y, w = width, h = 48 })
			sw.corner.CornerRadius = UDim.new(0, 10)
			sw.rimCorner.CornerRadius = UDim.new(0, 13)
			sw.q.Size = UDim2.fromScale(1, if swatchLabelled then 0.51 else 1)
			sw.chance.Visible = swatchLabelled
			sw.chance.TextSize = if width < 80 then 15 else TEXT
			sw.chance.BackgroundColor3 = P.panel
			sw.chance.BackgroundTransparency = 0.08
			place(sw.chance, { x = x + 2, y = y + 24, w = width - 4, h = 22 })
		end
		return
	end
	local S = BestiaryLayout.swatches(content, #Variants.ids, swatchLabelled)
	local shift = math.floor(
		(
			content
			- (if S.labels
				then S.labels[#S.labels].x + S.labels[#S.labels].w
				else S.rects[#S.rects].x + S.rects[#S.rects].w)
			- BestiaryLayout.RING
		) / 2
	)
	for i, id in Variants.ids do
		local sw = swatches[id]
		if sw then
			sw.corner.CornerRadius = UDim.new(0.5, 0)
			sw.rimCorner.CornerRadius = UDim.new(0.5, 0)
			sw.q.Size = UDim2.fromScale(1, 1)
			sw.chance.TextSize = TEXT
			sw.chance.BackgroundTransparency = 1
			S.rects[i].x += shift
			place(sw.button, S.rects[i])
			local label = S.labels and S.labels[i]
			sw.chance.Visible = label ~= nil
			if label then
				label.x += shift
				place(sw.chance, label)
			end
		end
	end
end

local function section(name: string, title: string, accent: Color3): Frame
	local group = Kit.new("Frame", {
		Name = name,
		BackgroundColor3 = P.panel:Lerp(accent, 0.13),
		Parent = lines,
	})
	Kit.corner(group, UDim.new(0, 10))
	local stripe = Kit.new("Frame", {
		Name = "Accent",
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 7),
		Size = UDim2.new(0, 3, 1, -14),
		Parent = group,
	})
	Kit.corner(stripe, UDim.new(1, 0))
	local caption = textLine(group, "Heading", 0, title, accent)
	caption.FontFace = Theme.font.bodyBold
	return group
end

local pageText = TEXT
local function fitSection(key: string, width: number, apply: boolean): number
	local group = lines:FindFirstChild(key) :: Frame?
	if not group then
		return 0
	end
	local pad = if compactPage then 2 else 8
	local y = pad
	local gap = if compactPage then 0 else 3
	local labels: { TextLabel } = {}
	for _, child in group:GetChildren() do
		if child:IsA("TextLabel") then
			local show = child.Name ~= "Heading" or not compactPage
			if apply then
				child.Visible = show
			end
			if show then
				table.insert(labels, child)
			end
		end
	end
	table.sort(labels, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local inner = width - 20
	for _, line in labels do
		local plain = line:GetAttribute("MeasureText") or line.Text
		local bounds = TextService:GetTextSize(plain, pageText, BONUS_FONT, Vector2.new(inner - 5, 10000))
		local lh = math.max(pageText, bounds.Y) + (if compactPage then 0 else 2)
		if apply then
			line.TextSize = pageText
			local stroke = line:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Thickness = if compactPage then 0.7 else 1
			end
			line.AutomaticSize = Enum.AutomaticSize.None
			line.Position = UDim2.fromOffset(11, y)
			line.Size = UDim2.fromOffset(inner, lh)
		end
		y += lh + gap
	end
	return y + pad - gap
end

local function pageLayout(w: number, h: number)
	if w < 1 or h < 1 then
		return
	end
	portraitPage = w < h * 0.88
	compactPage = h < 410 or w < 610 or portraitPage
	local function calculate()
		return BestiaryLayout.page(
			w,
			h,
			if swatchRow.Visible then #Variants.ids else 0,
			swatchLabelled,
			chipRow.Visible,
			function(key, width)
				return fitSection(key, width, false)
			end,
			compactPage and pageText > 13
		)
	end
	pageText = TEXT
	local page = calculate()
	while page.scale < 1 and pageText > 13 and compactPage do
		pageText -= 1
		page = calculate()
	end
	pageScale.Scale = page.scale
	detail.Size = UDim2.fromOffset(page.w, page.h)
	place(previewHolder, page.preview)
	place(chipRow, page.chip)
	local chipScale = math.min(1, page.chip.w / 208)
	chipRow.Size = UDim2.fromOffset(page.chip.w / chipScale, page.chip.h)
	local resize = chipRow:FindFirstChildOfClass("UIScale") :: UIScale
	resize.Scale = chipScale
	chipLabel.TextSize = TEXT
	ownedLabel.TextSize = TEXT
	-- The entry may shrink for long text. Portrait taps stay 48 px high with 12 px gaps.
	place(swatchRow, page.looks)
	swatchScale.Scale = if portraitPage then 1 / page.scale else 1
	if swatchRow.Visible then
		local looksWidth = if portraitPage then w else page.looks.w
		if portraitPage then
			swatchRow.Size = UDim2.fromOffset(w, 116)
		end
		layoutSwatches(looksWidth)
	end
	local rects: { [string]: BestiaryLayout.Rect } =
		{ Notes = page.notes, Collection = page.records, Habitat = page.habitat, Size = page.sizes }
	for key, r in rects do
		local group = lines:FindFirstChild(key)
		if group and group:IsA("Frame") then
			place(group, r)
			fitSection(key, r.w, true)
		end
	end
end

local function styleRow(row: Row)
	row.name.Visible = wide
	row.number.Visible = wide
	row.rarity.Visible = wide
	row.dot.Visible = wide and row.id ~= nil
	row.mark.Visible = wide and row.id ~= nil and not row.plate.frame.Visible
	row.unknown.Text = if wide then "?" else string.format(T.number, row.n)
	row.unknown.TextSize = if wide then 28 else 16
end

local function layout()
	if not built then
		return
	end
	if isOpen() then
		HudController.setPanelHeading(if selected > 0 then titleRow else nil)
	end
	local s = uiScale()
	local w, h = body.AbsoluteSize.X / s, body.AbsoluteSize.Y / s
	-- the bonus text's width decides where the bar goes on narrow bodies (BestiaryLayout.headerParts)
	local bonusW = if bonusLabel.Text ~= ""
		then TextService:GetTextSize(bonusLabel.Text, TEXT, BONUS_FONT, Vector2.new(1e4, 100)).X
		else 0
	local nextW = if nextLabel.Text ~= ""
		then TextService:GetTextSize(nextLabel.Text, TEXT, BONUS_FONT, Vector2.new(1e4, 100)).X
		else 0
	local L = BestiaryLayout.compute(w, h, bonusW, nextW)
	local resized = wide ~= L.wide
	wide = L.wide
	header.Parent = if L.inline then titleRow else body
	headerScale.Scale = L.headerScale
	header.AnchorPoint = if L.inline then Vector2.new(1, 0.5) else Vector2.zero
	header.Position = if L.inline then UDim2.fromScale(1, 0.5) else UDim2.fromOffset(0, 0)
	header.Size = UDim2.fromOffset(L.headerWidth, L.header)
	local room = if L.inline then math.ceil(L.headerWidth * L.headerScale) + GAP else 0
	titleLabel.Size = UDim2.new(1, -room, 1, 0)
	local H = L.head
	place(countLabel, H.count)
	place(bonusLabel, H.bonus)
	place(bar, H.bar)
	place(nextLabel, H.next)
	nextLabel.Visible = H.next.h > 0
	if resized then
		for _, row in rows do
			styleRow(row)
		end
	end
	placeScroller(listFades, UDim2.fromOffset(L.list.x, L.list.y), UDim2.fromOffset(L.list.w, L.list.h))
	place(entryHost, L.detail)
	entryHost.Visible = selected > 0
	if selected > 0 then
		pageLayout(L.detail.w, L.detail.h)
	end
	updateFades(listFades)
end

-- Rows ---------------------------------------------------------------------------------------------

local selectEntry: (n: number) -> ()

local function checkMark(parent: Instance): Frame
	local mark = Kit.new("Frame", {
		Name = "Caught",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(MARK, MARK),
		BackgroundColor3 = P.good,
		Parent = parent,
	})
	Kit.corner(mark, UDim.new(0.5, 0))
	-- a tick drawn from two bars (no glyphs)
	Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.36, 0.56),
		Size = UDim2.fromOffset(7, 3),
		Rotation = 45,
		BackgroundColor3 = P.stroke,
		BorderSizePixel = 0,
		Parent = mark,
	})
	Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.58, 0.48),
		Size = UDim2.fromOffset(12, 3),
		Rotation = -50,
		BackgroundColor3 = P.stroke,
		BorderSizePixel = 0,
		Parent = mark,
	})
	return mark
end

local function makeRow(n: number): Row
	local button = Kit.new("TextButton", {
		Name = `Entry{n}`,
		Position = UDim2.fromOffset(0, (n - 1) * ROW_PITCH),
		Size = UDim2.new(1, -(SCROLLBAR + 4), 0, ROW_H),
		BackgroundColor3 = P.panelLight,
		AutoButtonColor = false,
		Text = "",
		Selectable = true,
		Parent = list,
	})
	Kit.corner(button)
	Kit.frost(button, P.stroke, true)
	local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
	local tile = Kit.new("Frame", {
		Name = "Tile",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.fromOffset(ICON, ICON),
		BackgroundColor3 = P.panel,
		Parent = button,
	})
	Kit.corner(tile, UDim.new(0, 8))
	local unknown = Kit.label({
		Name = "Unknown",
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.display,
		TextSize = 28,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "?",
		Parent = tile,
	})
	local x = 6 + ICON + 10
	local name = Kit.label({
		Name = "PetName",
		Position = UDim2.fromOffset(x, 6),
		Size = UDim2.new(1, -(x + MARK + 20), 0, 24),
		FontFace = Theme.font.bodyBold,
		TextSize = TEXT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = button,
	})
	local number = Kit.label({
		Name = "Number",
		Position = UDim2.fromOffset(x, 31),
		Size = UDim2.fromOffset(50, 22),
		FontFace = Theme.font.body,
		TextSize = TEXT,
		TextColor3 = P.textMuted,
		Text = string.format(T.number, n),
		Parent = button,
	})
	local dot = Kit.new("Frame", {
		Name = "RarityDot",
		Position = UDim2.fromOffset(x + 54, 37),
		Size = UDim2.fromOffset(10, 10),
		BackgroundColor3 = P.textMuted,
		Visible = false,
		Parent = button,
	})
	Kit.corner(dot, UDim.new(0.5, 0))
	local rarity = Kit.label({
		Name = "Rarity",
		Position = UDim2.fromOffset(x + 70, 31),
		Size = UDim2.new(1, -(x + 70 + MARK + 20), 0, 22),
		FontFace = Theme.font.body,
		TextSize = TEXT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = button,
	})
	local mark = checkMark(button)
	-- the best grade at the right of the second line, in the caught tick's place (fillRow: the tick
	-- hides and the rarity word ends one GAP before the plate)
	local plate = SparkBadge.new({ name = "BestSpark", height = 22, textSize = TEXT, body = true, parent = button })
	plate.frame.AnchorPoint = Vector2.new(1, 0)
	plate.frame.Position = UDim2.new(1, -PLATE_RIGHT, 0, 31)
	local row: Row = {
		n = n,
		button = button,
		tile = tile,
		unknown = unknown,
		name = name,
		number = number,
		dot = dot,
		rarity = rarity,
		mark = mark,
		plate = plate,
		stroke = stroke,
		id = nil,
		viewport = nil,
	}
	button.Activated:Connect(function()
		selectEntry(n)
	end)
	return row
end

local function dropViewport(row: Row)
	if row.viewport then
		row.viewport:Destroy()
		row.viewport = nil
		liveViewports -= 1
	end
end

local function fillRow(row: Row)
	local e = entry(row.n)
	local isFound = found(e)
	local id = if isFound and e then e.id :: string else nil
	local silId = silhouetteOf(e)
	if row.id ~= id or row.silId ~= silId then
		dropViewport(row)
	end
	row.id = id
	row.silId = silId
	if e and isFound then
		local r = rarityOf(e.rarity)
		row.name.Text = tostring(e.name)
		row.name.TextColor3 = P.text
		row.rarity.Text = r.name
		row.rarity.TextColor3 = rarityColor(r)
		row.dot.BackgroundColor3 = rarityColor(r)
		row.dot.Visible = true
		-- the best grade's plate takes the caught tick's place on the second line (a best means
		-- caught), so the name keeps the row's width and the rarity word only gives up the plate
		local plateW = SparkBadge.set(row.plate, if SparkDisplay.SHOW_IN_BESTIARY then e.best else nil) -- rev 45
		row.mark.Visible = plateW == 0
		local nameX, rarityX = 6 + ICON + 10, 6 + ICON + 10 + 70
		row.name.Size = UDim2.new(1, -(nameX + (if plateW > 0 then PLATE_RIGHT else MARK + 20)), 0, 24)
		local right = if plateW > 0 then PLATE_RIGHT + plateW + GAP else MARK + 20
		row.rarity.Size = UDim2.new(1, -(rarityX + right), 0, 22)
		row.unknown.Visible = false
		local sp = PetsConfig.byId[id :: string]
		local b = sp and Biomes.byId[sp.biome]
		row.tile.BackgroundColor3 = if b then P.panel:Lerp(b.palette.ground, 0.35) else P.panel
	else
		row.name.Text = T.unknownName
		row.name.TextColor3 = P.textMuted
		row.rarity.Text = ""
		row.dot.Visible = false
		row.mark.Visible = false
		SparkBadge.set(row.plate, nil)
		row.name.Size = UDim2.new(1, -(6 + ICON + 10 + MARK + 20), 0, 24)
		-- rev 81: from research level 1 the silhouette on a light tile tinted by its zone; below, the
		-- dark "?" tile with no zone tint
		row.unknown.Visible = silId == nil
		row.tile.BackgroundColor3 = if silId then BestiaryLayout.silhouetteBackdrop(zoneOf(e)) else P.stroke
	end
	styleRow(row)
	row.stroke.Color = if row.n == selected then P.frost else P.stroke
	row.stroke.Thickness = if row.n == selected then 3 else 2
end

local function queueLoad()
	if not loadQueued then
		loadQueued = true
		RunService.Heartbeat:Once(loadVisible)
	end
end

-- A row's silhouette icon (rev 81): from the side, a little in front, where a shape reads best
-- (UI/PetModel.silhouette).
local silhouetteIcon = PetModel.silhouette

-- Builds 3D icons for the found and silhouette rows in view (then one row beyond each edge), two per
-- frame and at most LIST_VIEWPORTS at once; icons of rows outside that range are dropped first.
loadVisible = function()
	loadQueued = false
	if not built or not isOpen() or not list.Visible then
		return
	end
	local s = uiScale()
	local top = list.CanvasPosition.Y / s
	local window = math.max(1, list.AbsoluteWindowSize.Y / s)
	local first = math.max(1, math.floor(top / ROW_PITCH) + 1)
	local last = math.min(AlbumLogic.TOTAL, math.ceil((top + window) / ROW_PITCH))
	local lo, hi = math.max(1, first - 1), math.min(AlbumLogic.TOTAL, last + 1)
	for n, row in rows do
		if row.viewport and (n < lo or n > hi) then
			dropViewport(row)
		end
	end
	-- in view first, then the margin rows
	local order: { number } = {}
	for n = first, last do
		table.insert(order, n)
	end
	if lo < first then
		table.insert(order, lo)
	end
	if hi > last then
		table.insert(order, hi)
	end
	local made = 0
	for _, n in order do
		local row = rows[n]
		if row and (row.id or row.silId) and not row.viewport then
			if liveViewports >= LIST_VIEWPORTS then
				return -- the budget is full: wait for the next scroll
			end
			if made >= BUILDS_PER_FRAME then
				queueLoad() -- more to build next frame
				return
			end
			local vp = if row.id then PetModel.viewport(row.id, "normal", 1) else silhouetteIcon(row.silId :: string)
			if vp then
				vp.Size = UDim2.fromScale(1, 1)
				vp.Parent = row.tile
				row.viewport = vp
				liveViewports += 1
				made += 1
			end
		end
	end
end

-- Entry --------------------------------------------------------------------------------------------

local function turnPreview()
	local m = preview.model
	if m then
		local c = preview.center
		m:PivotTo(CFrame.new(c) * CFrame.Angles(0, preview.yaw, 0) * CFrame.new(-c) * preview.pivot0)
	end
end

local function clearPreview()
	if preview.vp then
		preview.vp:Destroy()
	end
	if preview.twinkle then
		preview.twinkle:Destroy()
	end
	preview.vp, preview.twinkle, preview.model, preview.key = nil, nil, nil, ""
	preview.dragging = false
end

-- The turning preview: the species in a caught look (CNT-02), or (rev 81, `silhouette`) an unfound
-- species' flat dark silhouette, framed so its bounding sphere fits at every angle; the turn carries
-- over when only the look changes.
local function buildPreview(speciesId: string, variant: string, silhouette: boolean?)
	local key = if silhouette then `{speciesId}|silhouette` else `{speciesId}|{variant}`
	if preview.key == key and preview.vp then
		return
	end
	clearPreview()
	preview.key = key
	local vp: ViewportFrame, m: Model
	local look: PetLook.Look? = nil
	if silhouette then
		local sv, sm = silhouetteFrame(speciesId)
		if not (sv and sm) then
			return
		end
		vp, m = sv, sm
	else
		look = PetLook.describe({ sp = speciesId, sz = 1, va = variant, stars = 1 }, "bestiary")
		if not look then
			return
		end
		m = PetDisplay.model(look)
		vp = Instance.new("ViewportFrame")
		vp.BackgroundTransparency = 1
		vp.LightColor = Color3.new(1, 1, 1)
		vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
		vp.Ambient = Color3.fromRGB(170, 180, 200)
	end
	vp.Name = "Preview"
	vp.Size = UDim2.fromScale(1, 1)
	vp.ZIndex = 2
	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	local box, extents = m:GetBoundingBox()
	local radius = extents.Magnitude / 2
	local dist = radius / math.sin(math.rad(cam.FieldOfView / 2))
	local dir = Vector3.new(0, 0.3, -1).Unit -- in front of the pet (it faces -Z), a little above
	cam.CFrame = CFrame.lookAt(box.Position + dir * dist, box.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	m.Parent = vp
	vp.Parent = previewHolder
	if look then
		-- beside the viewport, never inside it; never on a silhouette (no variant shows)
		preview.twinkle = PetDisplay.twinkleBeside(previewHolder, vp, look)
	end
	preview.vp, preview.model = vp, m
	preview.center, preview.pivot0 = box.Position, m:GetPivot()
	turnPreview()
end

local function lookColor(look: string, speciesId: string): Color3
	local v = Variants.byId[look]
	local swatch = v and v.swatch
	if swatch then
		return swatch
	end
	local sp = PetsConfig.byId[speciesId]
	return if sp then Color3.fromHex(sp.c[1]) else P.panelLight
end

-- The chances (hundredths) of the shown entry's variants by look (rev 81, L4); nil below. The view
-- sends them in AlbumLogic.LOOKS order, a look id only for a caught look.
local shownChances: { [string]: number }? = nil

local function chancesOf(e: { [string]: any }): { [string]: number }?
	if type(e.variants) ~= "table" then
		return nil
	end
	local out: { [string]: number } = {}
	for i, look in AlbumLogic.LOOKS do
		local item = e.variants[i]
		local h = if type(item) == "table" then tonumber(item.h) else nil
		if h then
			out[look] = h
		end
	end
	return out
end

-- Draws the swatches of the shown entry: caught looks in colour and selectable, the shown one ringed;
-- uncaught ones "?" with no colour, no name and no input. At L4 each shows its chance under it.
local function paintSwatches(speciesId: string)
	local states = PetLook.swatches(caughtLooks, shownLook)
	for _, st in states do
		local sw = swatches[st.id]
		if not sw then
			continue
		end
		local h = shownChances and shownChances[st.id]
		-- rev 110: a comet-only look (Starfall) shows its source ("Comets") in place of a chance
		sw.chance.Text = if h then AlbumLogic.lookLabel(st.id, h) else ""
		-- a two-tone metal look (golden): its highlight fades into the swatch colour, so it reads gold,
		-- not the flat Coins yellow (QA 2026-12-04)
		local v = Variants.byId[st.id]
		local hi = if st.caught and v then v.highlight else nil
		local base = if st.caught then lookColor(st.id, speciesId) else P.buttonDisabled
		sw.metal.Enabled = hi ~= nil
		if hi then
			sw.metal.Color = ColorSequence.new(hi, base)
		end
		sw.button.BackgroundColor3 = if hi then Color3.new(1, 1, 1) else base
		sw.button.Active = st.caught
		sw.button.Selectable = st.caught
		sw.button.AutoButtonColor = st.caught
		sw.q.Visible = not st.caught
		sw.ring.Visible = st.selected
		sw.button:SetAttribute("Selected", st.selected)
	end
end

-- A tap on a look's swatch: a caught look turns the preview into it (the turn angle stays).
local function showLook(look: string)
	if not table.find(caughtLooks, look) or shownFor == "" or look == shownLook then
		return
	end
	shownLook = look
	buildPreview(shownFor, shownLook)
	paintSwatches(shownFor)
end

local conditionText = AlbumLogic.whenText -- "Any time", "Night only", "Aurora Night only" (rev 81)

-- The lines research and discovery reveal, in order (rev 81: a found entry carries all of them at
-- once, an unfound one what the level reveals); a line the view does not carry is not shown (owner
-- 2026-12-04: no Upgrades hints in an entry; the Upgrades row says what the next level reveals).
local function addRevealedLines(e: { [string]: any }, add: (text: string, color: Color3?, zone: boolean?) -> ())
	local names: { string } = {}
	if type(e.zones) == "table" then
		for _, z in e.zones do
			table.insert(names, tostring(z.name))
		end
	end
	local habitat = table.concat(names, ", ")
	if e.cond ~= nil then
		habitat ..= (if habitat ~= "" then " | " else "") .. conditionText(e.cond)
	end
	if habitat ~= "" then
		add(habitat, P.text, true)
	end
	if type(e.chance) == "table" then
		local rates, rest, hasComet = {}, nil, false
		for _, c in e.chance do
			if #names > 1 then
				add(AlbumLogic.chanceLine(c, e.cond))
			else
				local template = if c.great then T.greatRate elseif c.comet then T.cometRate else T.blockRate
				table.insert(rates, string.format(template, AlbumLogic.formatPct(c.h, c.tiny)))
				hasComet = hasComet or c.comet == true
				if c.comet and type(c.cometLook) == "number" then
					table.insert(rates, string.format(T.starfallChance, AlbumLogic.formatPct(c.cometLook)))
				end
				rest = rest or c.rest
			end
		end
		if #rates > 0 then
			add(table.concat(rates, "  "))
		end
		if rest then
			add((if hasComet then "Blocks & comets" else "Blocks") .. " | " .. rest, P.textMuted)
		end
	end
	if type(e.abilities) == "table" then
		local skill = if #e.abilities > 0
			then string.format(T.abilities, table.concat(e.abilities, ", "))
			else T.noAbilities
		local tags = if found(e) then PetTypes.label(e.id) else ""
		add(if tags ~= "" then tags .. " | " .. skill else skill, P.frost)
	end
end

-- Shows or hides the variant chances under the swatches (rev 81, L4) and re-places the swatch row.
local function setSwatchChances(chances: { [string]: number }?)
	shownChances = chances
	local labelled = chances ~= nil
	if labelled ~= swatchLabelled then
		swatchLabelled = labelled
		layoutSwatches(swatchContent)
	end
end

local function renderDetail()
	if not built then
		return
	end
	local n = selected
	local e = entry(n)
	clearChildren(lines)
	local order = 0
	local group: Frame? = nil
	local function add(text: string, color: Color3?, zone: boolean?)
		if not group then
			group = section("Habitat", T.habitatTitle, P.good)
		end
		order += 1
		local line = textLine(group :: Frame, `Line{order}`, order, text, color)
		if zone then
			line:SetAttribute("ZoneChip", true)
			line.FontFace = Theme.font.bodyBold
		end
		return line
	end
	if not e or not found(e) then
		titleLabel.Text = `{string.format(T.number, n)} {T.unknownName}`
		-- no rarity chip or owned count for an unfound species
		chipRow.Visible = false
		ownedLabel.Text = ""
		shownFor, caughtLooks = "", {}
		local silId = silhouetteOf(e)
		if not (e and silId) then
			-- research level 0: its number only, a dark panel with "?" (ALB-01-AC5: no hint line; G2 judge
			-- 2026-12-10 found "Not found yet. Thaw blocks to discover it." here)
			clearPreview()
			previewHolder.BackgroundColor3 = P.stroke
			previewGradient.Enabled = false
			previewUnknown.Visible = true
			swatchRow.Visible = false
			setSwatchChances(nil)
			layout()
			return
		end
		-- rev 81, level 1+: the flat dark silhouette turning on a light panel tinted by its zone, then
		-- what the level reveals; at L4 the variant row, every look a "?" with its chance
		previewHolder.BackgroundColor3 = BestiaryLayout.silhouetteBackdrop(zoneOf(e))
		previewGradient.Enabled = false
		previewUnknown.Visible = false
		buildPreview(silId, "normal", true)
		local chances = chancesOf(e)
		setSwatchChances(chances)
		swatchRow.Visible = chances ~= nil
		if chances then
			paintSwatches("")
		end
		addRevealedLines(e, add)
		layout()
		return
	end
	local id = e.id :: string
	local r = rarityOf(e.rarity)
	local sp = PetsConfig.byId[id]
	local b = sp and Biomes.byId[sp.biome]
	previewHolder.BackgroundColor3 = if b then P.panel:Lerp(b.palette.ground, 0.45) else P.panel
	previewGradient.Enabled = true
	previewUnknown.Visible = false
	-- looks (CNT-02): the preview shows a caught look, the one chosen on the swatches while the entry
	-- stays; another species opens with its default look
	caughtLooks = if type(e.looks) == "table" then e.looks else { "normal" }
	local _, pick = PetLook.swatches(caughtLooks, if shownFor == id then shownLook else nil)
	shownLook, shownFor = pick, id
	buildPreview(id, shownLook)
	titleLabel.Text = `{string.format(T.number, n)} {tostring(e.name)}`
	chipRow.Visible = true
	chipLabel.Text = r.name
	chipLabel.TextColor3 = rarityColor(r)
	chipStroke.Color = rarityColor(r)
	ownedLabel.Text = string.format(T.owned, tonumber(e.owned) or 0)
	-- looks: caught ones in colour (buttons), the rest "?" with no colour and no name; at L4 each
	-- with its chance (rev 81)
	setSwatchChances(chancesOf(e))
	swatchRow.Visible = true
	paintSwatches(id)
	local records = e.records
	if sp then
		group = section("Size", T.sizeTitle, P.frost)
		add(string.format(T.speciesSize, PetInfo.speciesSize(id) or UiText.collection.sizeFallback))
		if records and records.min and records.max then
			add(string.format(T.recordSize, SpecimenSize.range(records.min, records.max)))
		end
	end
	if records then
		group = section("Collection", T.recordTitle, P.coins)
		local rank = if records.level == 0
			then T.firstCatch
			elseif records.target then string.format(
				T.masteryNext,
				T.mastery[records.level],
				records.count,
				records.target
			)
			else string.format(T.masteryMax, records.count)
		local heading = add(rank, P.coins)
		heading.FontFace = Theme.font.bodyBold
		-- Only trusted grade letters, counts and fixed captions enter the markup.
		-- Measure the same line without tags for compact screens.
		local facts, colored = {}, {}
		local function fact(value: string, tint: string)
			table.insert(facts, value)
			table.insert(colored, string.format('<font color="%s">%s</font>', tint, value))
		end
		if records.spark then
			fact(string.format(T.recordSpark, SparkLogic.letter(records.spark)), "#DFC0FF")
		end
		if records.count > 0 then
			fact(string.format(T.recordColors, records.colors, records.total), "#92F4CE")
		end
		if records.evolved then
			fact(T.evolved, "#FFBDCE")
		end
		if #facts > 0 then
			local line = add(table.concat(facts, " | "))
			line:SetAttribute("MeasureText", line.Text)
			line.RichText = true
			line.Text = table.concat(colored, " | ")
		end
	end
	-- the dex entry: how the animal lives, shown as soon as it is found (rev 42, no research)
	if type(e.dex) == "string" and e.dex ~= "" then
		group = section("Notes", T.notesTitle, P.frost)
		add(e.dex)
		if type(e.lore) == "string" then
			add(e.lore)
		end
	end
	if type(e.desc) == "string" then
		if not group then
			group = section("Notes", T.notesTitle, P.frost)
		end
		add(string.format(T.desc, e.desc), P.textMuted)
	end
	-- the best Spark grade caught of this species (QLT-02; every research level)
	if SparkDisplay.SHOW_IN_BESTIARY and SparkLogic.isGrade(e.best) then -- rev 45: off
		add(SparkView.best(e.best))
	end
	group = nil
	addRevealedLines(e, add)
	layout()
end

selectEntry = function(n: number)
	local previous = rows[selected]
	selected = n
	if previous then
		fillRow(previous)
	end
	local row = rows[n]
	if row then
		fillRow(row)
	end
	preview.yaw = -0.5
	renderDetail()
end

-- Whole panel ------------------------------------------------------------------------------------------

render = function()
	if not built then
		return
	end
	local v = view
	loadingLabel.Visible = v == nil
	if not v then
		return
	end
	local total = tonumber(v.total) or AlbumLogic.TOTAL
	local count = tonumber(v.found) or 0
	countLabel.Text = string.format(T.found, count, total)
	bonusLabel.Text = AlbumLogic.headerBonus(tonumber(v.bonus), v.level) -- rev 90: + research's Heat
	nextLabel.Text = AlbumLogic.nextLine(AlbumLogic.nextMilestone(v.milestones)) -- §4: the next milestone
	barFill.Size = UDim2.fromScale(math.clamp(count / math.max(1, total), 0, 1), 1)
	for n = 1, AlbumLogic.TOTAL do
		local row = rows[n]
		if not row then
			row = makeRow(n)
			rows[n] = row
		end
		fillRow(row)
	end
	list.CanvasSize = UDim2.fromOffset(0, AlbumLogic.TOTAL * ROW_PITCH - GAP)
	layout()
	if selected > 0 then
		renderDetail()
	end
	queueLoad()
end

local function build(panelBody: ScrollingFrame)
	body = panelBody
	-- the host's ScrollingFrame stays still: only the species list scrolls
	body.ScrollingEnabled = false
	body.AutomaticCanvasSize = Enum.AutomaticSize.None
	body.CanvasSize = UDim2.new()
	body.ScrollBarThickness = 0

	probe = Kit.new("Frame", {
		Name = "ScaleProbe",
		Size = UDim2.fromOffset(100, 100),
		BackgroundTransparency = 1,
		Parent = body,
	})

	-- header: count, bar and the milestones' bonus (rev 151: no Ember chips)
	header = Kit.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundTransparency = 1,
		Parent = body,
	})
	headerScale = Kit.new("UIScale", { Parent = header })
	countLabel = Kit.label({
		Name = "Found",
		Size = UDim2.fromOffset(170, 26),
		FontFace = Theme.font.display,
		TextSize = 22,
		Text = "",
		Parent = header,
	})
	-- rev 90: income and research's Heat share the row right of the count (scaled down, never clipped);
	-- placed by layout() from BestiaryLayout.headerParts, clear of the bar
	bonusLabel = Kit.label({
		Name = "Bonus",
		Position = UDim2.fromOffset(176, 0),
		Size = UDim2.new(1, -176, 0, 26),
		TextScaled = true,
		FontFace = Theme.font.bodyBold,
		TextSize = TEXT,
		TextColor3 = P.good,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = header,
	})
	Kit.new("UITextSizeConstraint", { MaxTextSize = TEXT, Parent = bonusLabel })
	-- §4 Bestiary header (ALB-01-AC8): the next milestone under the count, bar and bonus, placed by layout()
	nextLabel = Kit.label({
		Name = "Next",
		FontFace = Theme.font.bodyBold,
		TextSize = TEXT,
		TextWrapped = true,
		TextColor3 = P.frost,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Visible = false,
		Parent = header,
	})
	bar = Kit.new("Frame", {
		Name = "Bar",
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = P.stroke,
		Parent = header,
	})
	Kit.corner(bar, UDim.new(0.5, 0))
	barFill = Kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = P.frost,
		Parent = bar,
	})
	Kit.corner(barFill, UDim.new(0.5, 0))

	-- the numbered list (rows are placed by number, no layout object)
	list = Kit.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = SCROLLBAR,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.fromOffset(0, AlbumLogic.TOTAL * ROW_PITCH - GAP),
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Selectable = false,
		Parent = body,
	})
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(queueLoad)
	list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(queueLoad)
	listFades = makeFades(list)
	watchFades(listFades)
	loadingLabel = Kit.label({
		Name = "Loading",
		Size = UDim2.new(1, 0, 0, 30),
		TextSize = TEXT,
		TextColor3 = P.textMuted,
		Text = T.loading,
		ZIndex = 5,
		Parent = list,
	})

	-- the selected entry
	entryHost = Kit.new("Frame", { Name = "DetailPane", BackgroundTransparency = 1, Parent = body })
	detail = Kit.new("Frame", {
		Name = "Entry",
		BackgroundTransparency = 1,
		Parent = entryHost,
	})
	previewHolder = Kit.new("Frame", {
		Name = "PreviewHolder",
		BackgroundColor3 = P.panel,
		Active = true,
		ClipsDescendants = true,
		Parent = detail,
	})
	Kit.corner(previewHolder)
	previewGradient = Kit.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#8FA3B8")),
		Parent = previewHolder,
	})
	Kit.new("UIStroke", {
		Color = P.stroke,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = previewHolder,
	})
	previewUnknown = Kit.label({
		Name = "Unknown",
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.display,
		TextSize = 72,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "?",
		Visible = false,
		Parent = previewHolder,
	})
	pageScale = Kit.new("UIScale", { Parent = detail })
	titleRow = Kit.new("Frame", {
		Name = "TitleRow",
		Visible = false,
		BackgroundTransparency = 1,
		Parent = detail,
	})
	titleLabel = Kit.label({
		Name = "Title",
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.display,
		TextSize = 24,
		TextScaled = true,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
		Parent = titleRow,
	})
	Kit.new("UITextSizeConstraint", { MaxTextSize = 24, Parent = titleLabel })
	-- rarity chip and owned count
	chipRow = Kit.new("Frame", {
		Name = "ChipRow",
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = detail,
	})
	Kit.new("UIScale", { Parent = chipRow })
	chip = Kit.new("Frame", {
		Name = "Rarity",
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = P.panel,
		Parent = chipRow,
	})
	Kit.corner(chip, UDim.new(0.5, 0))
	chipStroke = Kit.new("UIStroke", {
		Color = P.textMuted,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = chip,
	})
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = chip })
	chipLabel = Kit.label({
		Name = "Text",
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.font.display,
		TextSize = TEXT,
		Text = "",
		Parent = chip,
	})
	ownedLabel = Kit.label({
		Name = "Owned",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.5, 1),
		FontFace = Theme.font.bodyBold,
		TextSize = TEXT,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = chipRow,
	})
	-- look swatches (CNT-02): a caught look is a button that switches the preview (touch target 48 px,
	-- 12 px apart, a ring on the shown one, gamepad selectable); "?" for a look not caught takes no
	-- input. Placed by layoutSwatches (BestiaryLayout.swatches).
	swatchRow = Kit.new("Frame", {
		Name = "Looks",
		Size = UDim2.new(1, 0, 0, BestiaryLayout.SWATCH + 2 * BestiaryLayout.RING),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = detail,
	})
	swatchScale = Kit.new("UIScale", { Parent = swatchRow })
	for _, look in Variants.ids do
		local button = Kit.new("TextButton", {
			Name = `Look_{look}`,
			Size = UDim2.fromOffset(BestiaryLayout.SWATCH, BestiaryLayout.SWATCH),
			BackgroundColor3 = P.buttonDisabled,
			AutoButtonColor = false,
			Active = false,
			Selectable = false,
			Text = "",
			Parent = swatchRow,
		})
		local corner = Kit.corner(button, UDim.new(0.5, 0))
		Kit.new("UIStroke", {
			Color = P.stroke,
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Parent = button,
		})
		-- the selected ring: RING px outside the swatch, ice white
		local ring = Kit.new("Frame", {
			Name = "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 2 * BestiaryLayout.RING, 1, 2 * BestiaryLayout.RING),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = button,
		})
		local rimCorner = Kit.corner(ring, UDim.new(0.5, 0))
		Kit.new("UIStroke", {
			Color = Theme.ICE_WHITE,
			Thickness = 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Parent = ring,
		})
		local metal = Kit.new("UIGradient", {
			Name = "Metal",
			Rotation = 60, -- bright at the top left
			Enabled = false,
			Parent = button,
		})
		local q = Kit.label({
			Name = "Q",
			Size = UDim2.fromScale(1, 1),
			FontFace = Theme.font.display,
			TextSize = 22,
			TextColor3 = P.text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = T.lookUnknown,
			Parent = button,
		})
		button.Activated:Connect(function()
			showLook(look)
		end)
		-- rev 81 (L4): the variant's chance under the swatch, placed by layoutSwatches
		local chance = Kit.label({
			Name = `Chance_{look}`,
			Size = UDim2.fromOffset(BestiaryLayout.CELL_W, BestiaryLayout.LABEL_H),
			FontFace = Theme.font.bodyBold,
			TextSize = BestiaryLayout.TEXT,
			TextColor3 = P.text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = "",
			Visible = false,
			Parent = swatchRow,
		})
		swatches[look] = {
			corner = corner,
			rimCorner = rimCorner,
			button = button,
			ring = ring,
			q = q,
			metal = metal,
			chance = chance,
		}
	end
	lines = Kit.new("Frame", {
		Name = "Lines",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = detail,
	})

	-- preview: drag to rotate (mouse or touch), idle turn otherwise
	previewHolder.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			preview.dragging = true
			preview.dragInput = input
			preview.lastX = input.Position.X
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not preview.dragging then
			return
		end
		if input == preview.dragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
			local dx = input.Position.X - preview.lastX
			preview.lastX = input.Position.X
			preview.yaw += dx * DRAG_RATE
			preview.lastDrag = os.clock()
			turnPreview()
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			preview.dragging
			and (input == preview.dragInput or input.UserInputType == Enum.UserInputType.MouseButton1)
		then
			preview.dragging = false
			preview.dragInput = nil
			preview.lastDrag = os.clock()
		end
	end)
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layout()
		queueLoad()
	end)

	built = true
	layout()
	render()
end

-- Notifications ------------------------------------------------------------------------------------------

local function milestoneText(item: { [string]: any }): string
	local what: string
	if item.kind == "zone" then
		what = string.format(T.milestoneZone, zoneName(item.biome), tonumber(item.at) or 0)
	else
		what = string.format(T.milestoneFound, tonumber(item.at) or 0)
	end
	local rewards: { string } = {}
	if (tonumber(item.bonus) or 0) > 0 then
		table.insert(rewards, string.format(T.toastIncome, pct(item.bonus)))
	end
	if (tonumber(item.coins) or 0) > 0 then
		table.insert(rewards, string.format(T.toastCoins, Format.coins(item.coins)))
	end
	if (tonumber(item.rush) or 0) > 0 then
		table.insert(rewards, string.format(T.toastBoost, tonumber(item.rush) :: number))
	end
	return string.format(T.milestone, what) .. (if #rewards > 0 then ", " .. table.concat(rewards, ", ") else "")
end

function BestiaryController.init()
	HudController.registerPanel(PANEL, build)
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if type(payload) ~= "table" then
			return
		end
		if kind == "milestone" and type(payload.items) == "table" then
			for _, item in payload.items do
				if type(item) == "table" then
					local destination = if (tonumber(item.rush) or 0) > 0 then "items" else nil
					HudController.reward(milestoneText(item), "Album", destination)
				end
			end
		end
	end)
end

function BestiaryController.start(_snapshot: { [string]: any })
	HudController.onClose(function()
		if built and isOpen() then
			clearPreview()
			for _, row in rows do
				dropViewport(row)
			end
		end
	end)
	HudController.onOpen(function(name: string)
		if name == PANEL and built then
			if selected > 0 then
				renderDetail()
			else
				layout()
			end
			queueLoad()
			fetch()
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local open = isOpen()
		if open and built and preview.model and detail.Visible then
			if not preview.dragging and os.clock() - preview.lastDrag > DRAG_REST then
				preview.yaw += dt * TURN_SPEED
				turnPreview()
			end
		end
		acc += dt
		if acc < POLL then
			return
		end
		acc = 0
		if open and built then
			sinceSig += POLL
			if sinceSig >= 0.5 and signature() ~= lastSig then
				sinceSig = 0
				fetch()
			end
		end
	end)
end

-- For checks (Studio): what the panel shows.
function BestiaryController.debugState(): { [string]: any }
	local v = view
	local foundRows, lockedRows, silhouetteRows = 0, 0, 0
	for _, row in rows do
		if row.id then
			foundRows += 1
		else
			lockedRows += 1
			silhouetteRows += if row.silId then 1 else 0
		end
	end
	local shownLines = 0
	if lines then
		for _, c in lines:GetDescendants() do
			shownLines += if c:IsA("TextLabel") and c.Name ~= "Heading" then 1 else 0
		end
	end
	local chances: { string } = {}
	for _, look in Variants.ids do
		local sw = swatches[look]
		if sw and sw.chance.Visible then
			table.insert(chances, sw.chance.Text)
		end
	end
	return {
		built = built,
		open = isOpen(),
		wide = wide,
		detailOpen = entryHost.Visible,
		selected = selected,
		level = if v then v.level else nil,
		found = if v then v.found else nil,
		rows = foundRows + lockedRows,
		lockedRows = lockedRows,
		silhouetteRows = silhouetteRows, -- rev 81: unfound rows drawn as a silhouette (level 1+)
		liveViewports = liveViewports,
		previewTurning = preview.model ~= nil,
		previewSilhouette = string.find(preview.key, "|silhouette", 1, true) ~= nil,
		variantChances = table.concat(chances, " "), -- rev 81: the chances under the swatches (L4)
		nextMilestone = if nextLabel then nextLabel.Text else nil, -- ALB-01-AC8: the header's next milestone
		entryLines = shownLines, -- ALB-01-AC5: 0 for an L0 unfound entry (no hint line)
	}
end

return BestiaryController
