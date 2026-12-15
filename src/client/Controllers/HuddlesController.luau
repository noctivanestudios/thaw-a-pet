--!strict
-- Huddles on the client (GAME_SPEC R37, §8 "Huddles tab.", "Huddle card."; HDL-02; spec rev 115: the
-- player sees them as Synergy, UiText.huddles). The server owns
-- every huddle (Systems/Bonuses): the client gets only the revealed ones' views in the synced state
-- (`ProfileController.state.huddles`, Logic/HuddleLogic.View) and one Notify "huddle" per completion.
-- Rects, texts and the card queue: Logic/HuddlesLayout (tests/Huddles.spec).
-- * Synergies begins with the first revealed plate: the name, the member
--   tiles (a found member's model, dimmed while none is owned; a member never found is the plain "?"
--   tile at the same size), the effect, the place icon (spec rev 129: a paw for a follow synergy, a
--   house for a base one) before "Active", "n/m following" or "n/m on base", and the action (Follow
--   them, or Put on base for a base synergy) while every member is owned and the huddle is not
--   active. Models load for the plates in view only.
-- * "Synergy unlocked!" card (UI/Dialog chrome; "Synergy active!" when every member already follows):
--   each completion once, one at a time, drawn from the completion the server sent (never a "?"
--   member, HuddlesLayout.cardView) with one plain line on what to do. Rev 115 (owner 2026-12-06: it
--   came long after the catch): it shows HuddlesLayout.SETTLE (0.25 s) after the catch reveal card has
--   slid away, over an open HUD panel too; it still waits for Thaw focus (never over an active thaw),
--   the player's chase, the Away card and a blocker added with addBlocker (rev 168: the Daily card is
--   gone), and steps aside
--   (back to the front of the queue) when one of them comes up while it shows. Follow them sends
--   HuddleFollow (refusals toast in HudController, UiText.huddleReason), Put on base sends HuddleBase
--   (rev 129; UiText.huddleBaseReason), and either closes it; Close, Q or
--   gamepad B close it. While it shows, toasts wait and whatever it covers (rail, touch controls,
--   boost row) hides, as under the reveal card.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Theme = require(Shared.Theme)
local PetsConfig = require(Shared.Config.Pets)
local UiText = require(Shared.Config.UiText)
local BonusText = require(Shared.Logic.BonusText)
local HuddleLogic = require(Shared.Logic.HuddleLogic)
local HuddlesLayout = require(Shared.Logic.HuddlesLayout)
local Kit = require(script.Parent.Parent.UI.Kit)
local Dialog = require(script.Parent.Parent.UI.Dialog)
local PetModel = require(script.Parent.Parent.UI.PetModel)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)
local RevealController = require(script.Parent.RevealController)
local CatchController = require(script.Parent.CatchController)
local AwayController = require(script.Parent.AwayController)
local TradeController = require(script.Parent.TradeController)

local HuddlesController = {}
HuddlesController.order = 32 -- after StyleController (31), which declares the Pets | Style tabs

type View = HuddleLogic.View
type Rect = HuddlesLayout.Rect

local P = Theme.palette
local T = UiText.huddles
local PANEL = "Huddles"
local KEY = "huddle" -- HudController hold key while the card shows
-- Owner 2026-12-06 ("Треба анімацію появи цього вікна"): the card pops in from CARD_FROM scale with a
-- slight overshoot and shrinks away on Close / Follow them (no scale with Reduced Motion).
local CARD_FROM = 0.6
local CARD_IN = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CARD_OUT = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local DISPLAY_FONT = Enum.Font.FredokaOne -- Theme.font.display, for TextService:GetTextSize
local BODY_FONT = Enum.Font.BuilderSansBold -- Theme.font.bodyBold
local LIVE_MAX = 24 -- member models alive in the tab at once (the plates in view and a margin)
local BUILDS_PER_FRAME = 2
local DIM_COLOR = Color3.fromRGB(120, 130, 146) -- a found member the player owns none of
local DIM_ALPHA = 0.4
local UNKNOWN_SHARE = 0.58 -- the "?" on a tile: 28 px on a 48 px tile (the Bestiary's)
local FOLLOW_COOLDOWN = 1 -- s between Follow them presses for one huddle (the server allows 1/s)

-- Views -------------------------------------------------------------------------------------------

-- A server view, checked field by field (a malformed one is dropped; an unknown member is a "?").
local function parseView(v: any): View?
	if
		type(v) ~= "table"
		or type(v.id) ~= "string"
		or type(v.name) ~= "string"
		or type(v.kind) ~= "string"
		or type(v.value) ~= "number"
		or type(v.members) ~= "table"
	then
		return nil
	end
	local members: { HuddleLogic.Member } = {}
	for _, m in ipairs(v.members) do
		if #members >= HuddlesLayout.MAX_MEMBERS then
			break
		end
		if type(m) == "table" and type(m.id) == "string" and PetsConfig.byId[m.id] then
			table.insert(members, { id = m.id, owned = m.owned == true })
		else
			table.insert(members, {})
		end
	end
	local placed = if type(v.placed) == "number" and v.placed == v.placed then v.placed else 0
	return {
		id = v.id,
		name = v.name,
		kind = v.kind,
		value = v.value,
		members = members,
		place = if v.place == "base" then "base" else "follow", -- rev 129
		active = v.active == true,
		complete = v.complete == true,
		placed = placed,
		canPlace = v.canPlace == true,
	}
end

-- The revealed huddles now (catalogue order, as the server sends them).
local function views(): { View }
	local raw = ProfileController.state.huddles
	local out: { View } = {}
	if type(raw) == "table" then
		for _, v in ipairs(raw) do
			local view = parseView(v)
			if view then
				table.insert(out, view)
			end
		end
	end
	return out
end

-- Text measure for HuddlesLayout (logical px; the windows' UIScale scales text and frames alike).
local function measure(text: string, width: number, size: number, display: boolean): (number, number)
	local v = TextService:GetTextSize(
		text,
		size,
		if display then DISPLAY_FONT else BODY_FONT,
		Vector2.new(math.clamp(width, 1, 1e5), 1e5)
	)
	return v.X, v.Y
end

local function place(gui: GuiObject, r: Rect)
	gui.Position = UDim2.fromOffset(r.x, r.y)
	gui.Size = UDim2.fromOffset(r.w, r.h)
end

-- The action of a view: Follow them (HuddleFollow) or, rev 129, Put on base (HuddleBase). The server
-- checks the place again and refuses the other remote.
local lastAction: { [string]: number } = {}
local refusals: { [string]: string } = {}
local refusalTime: { [string]: number } = {}
local function sendAction(view: View)
	local now = os.clock()
	if now - (lastAction[view.id] or -math.huge) < FOLLOW_COOLDOWN then
		return
	end
	lastAction[view.id] = now
	refusals[view.id] = nil
	Net.event(HuddlesLayout.actionRemote(view)):FireServer(view.id)
end

-- The place icon (rev 129): a paw for a follow synergy, a house for a base one (UI/Kit icons).
local function drawKind(box: Frame, view: View, bg: Color3)
	local icon = HuddlesLayout.kindIcon(view)
	if box:GetAttribute("Icon") == icon then
		return
	end
	box:ClearAllChildren()
	box:SetAttribute("Icon", icon)
	local draw = Kit.icons[icon]
	if draw then
		draw(box, P.textMuted, bg) -- bg: the plate or card colour (the house's door)
	end
end

-- Member tiles ------------------------------------------------------------------------------------

type Tile = {
	frame: Frame,
	unknown: TextLabel,
	vp: ViewportFrame?,
	species: string?,
	dim: boolean,
	counted: boolean, -- a tab tile (its model counts towards LIVE_MAX)
}

local live = 0 -- tab models alive

-- A plain tile: the dark plate the Bestiary uses, a "?" until a found member's model is attached
-- (every member keeps the dark plate, owner 2026-12-06).
local function makeTile(parent: Instance, name: string, counted: boolean): Tile
	local frame = Kit.new("Frame", {
		Name = name,
		BackgroundColor3 = P.panel,
		Parent = parent,
	})
	Kit.corner(frame, UDim.new(0, 8))
	local unknown = Kit.label({
		Name = "Unknown",
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.display,
		TextSize = math.floor(HuddlesLayout.ICON * UNKNOWN_SHARE),
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = T.unknown,
		Parent = frame,
	})
	return { frame = frame, unknown = unknown, vp = nil, species = nil, dim = false, counted = counted }
end

local function applyDim(tile: Tile)
	local vp = tile.vp
	if vp then
		vp.ImageColor3 = if tile.dim then DIM_COLOR else Color3.new(1, 1, 1)
		vp.ImageTransparency = if tile.dim then DIM_ALPHA else 0
	end
end

local function dropModel(tile: Tile)
	local vp = tile.vp
	if vp then
		vp:Destroy()
		tile.vp = nil
		if tile.counted then
			live -= 1
		end
	end
end

local function attachModel(tile: Tile): boolean
	local sp = tile.species
	if not sp or tile.vp then
		return false
	end
	local vp = PetModel.viewport(sp, "normal", 1)
	if not vp then
		return false
	end
	vp.Size = UDim2.fromScale(1, 1)
	vp.Parent = tile.frame
	tile.vp = vp
	if tile.counted then
		live += 1
	end
	applyDim(tile)
	return true
end

-- A slot (HuddlesLayout.slots): a found member's species, dimmed while none is owned, or "?".
local function setSlot(tile: Tile, slot: HuddlesLayout.Slot?)
	local sp = if slot and slot.kind == "pet" then slot.id else nil
	if sp ~= tile.species then
		dropModel(tile)
		tile.species = sp
	end
	tile.dim = slot ~= nil and slot.dim
	tile.unknown.Visible = sp == nil
	-- a dark species on the light plate, the rest on the dark one (Studio QA 2026-12-05: Manta Glider)
	tile.frame.BackgroundColor3 = HuddlesLayout.tileColor(sp)
	applyDim(tile)
end

-- Huddles tab -------------------------------------------------------------------------------------

type Plate = {
	frame: Frame,
	name: TextLabel,
	nameFit: UITextSizeConstraint, -- screen px: scaled with the panel (HuddlesLayout.nameTextRange)
	effect: TextLabel,
	kind: Frame, -- rev 129: the place icon before the state
	state: TextLabel,
	follow: TextButton, -- the action: Follow them or Put on base
	tiles: { Tile },
	rect: Rect?,
	view: View?, -- the view the plate shows now (the action reads its place)
}

local built = false
local host: ScrollingFrame = nil :: any
local probe: Frame = nil :: any -- 100 x 100 logical px: AbsoluteSize / 100 = the panel's UI scale
local content: Frame = nil :: any
local plates: { [string]: Plate } = {}
local shownPlates: { Plate } = {} -- top to bottom
local shownIds: { string } = {}
local rows: HuddlesLayout.Rows? = nil
local rowsKey = ""
local tabsShown = false
local loadQueued = false
local queueLoad: () -> ()

local function uiScale(): number
	local s = if probe then probe.AbsoluteSize.X / 100 else 1
	return if s > 0 then s else 1
end

local function makePlate(id: string): Plate
	local frame = Kit.new("Frame", {
		Name = id,
		BackgroundColor3 = P.panelLight,
		Parent = content,
	})
	Kit.corner(frame)
	Kit.frost(frame, Kit.ICE_RIM, true)
	local name = Kit.label({
		Name = "HuddleName",
		FontFace = Theme.font.display,
		TextSize = HuddlesLayout.NAME_TEXT,
		TextScaled = true, -- a name longer than the layout's reference shrinks instead of clipping
		Parent = frame,
	})
	-- screen px, so `refresh` scales both ends with the panel (HuddlesLayout.nameTextRange)
	local minText, maxText = HuddlesLayout.nameTextRange(uiScale())
	local nameFit = Kit.new("UITextSizeConstraint", {
		MaxTextSize = maxText,
		MinTextSize = minText,
		Parent = name,
	}) :: UITextSizeConstraint
	local effect = Kit.label({
		Name = "Effect",
		TextSize = HuddlesLayout.TEXT,
		TextWrapped = true,
		Parent = frame,
	})
	local kind = Kit.new("Frame", {
		Name = "Place",
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local state = Kit.label({
		Name = "State",
		TextSize = HuddlesLayout.TEXT,
		Parent = frame,
	})
	local follow = Kit.textButton("FollowThem", T.followThem, HuddlesLayout.BUTTON, HuddlesLayout.BUTTON, P.button)
	follow.TextSize = HuddlesLayout.BUTTON_TEXT
	follow.TextWrapped = true
	follow.Parent = frame
	local tiles: { Tile } = {}
	for k = 1, HuddlesLayout.MAX_MEMBERS do
		tiles[k] = makeTile(frame, `Member{k}`, true)
	end
	local plate: Plate = {
		frame = frame,
		name = name,
		nameFit = nameFit,
		effect = effect,
		kind = kind,
		state = state,
		follow = follow,
		tiles = tiles,
		rect = nil,
		view = nil,
	}
	follow.Activated:Connect(function()
		local v = plate.view
		if v and HuddlesLayout.showAction(v) then
			sendAction(v)
		end
	end)
	plates[id] = plate
	return plate
end

local function dropAllModels()
	for _, plate in plates do
		for _, tile in plate.tiles do
			dropModel(tile)
		end
	end
end

-- Builds member models for the plates in view, then half a window around them: BUILDS_PER_FRAME a
-- frame, at most LIVE_MAX alive; plates farther away drop theirs first.
local function loadVisible()
	loadQueued = false
	if not built or HudController.isOpen() ~= PANEL then
		return
	end
	local s = uiScale()
	local top = host.CanvasPosition.Y / s
	local window = math.max(1, host.AbsoluteWindowSize.Y / s)
	local lo, hi = top - window / 2, top + window * 1.5
	for _, plate in shownPlates do
		local r = plate.rect
		if not r or r.y + r.h < lo or r.y > hi then
			for _, tile in plate.tiles do
				dropModel(tile)
			end
		end
	end
	local made = 0
	for pass = 1, 2 do
		for _, plate in shownPlates do
			local r = plate.rect
			if not r then
				continue
			end
			local inView = r.y + r.h >= top and r.y <= top + window
			local near = r.y + r.h >= lo and r.y <= hi
			if (pass == 1 and inView) or (pass == 2 and near and not inView) then
				for _, tile in plate.tiles do
					if tile.species and not tile.vp and tile.frame.Visible then
						if live >= LIVE_MAX then
							return
						end
						if made >= BUILDS_PER_FRAME then
							queueLoad()
							return
						end
						if attachModel(tile) then
							made += 1
						end
					end
				end
			end
		end
	end
end

queueLoad = function()
	if not loadQueued then
		loadQueued = true
		RunService.Heartbeat:Once(loadVisible)
	end
end

-- Places and fills every plate for the body's size and the current views (cheap: at most 18).
local function refresh()
	if not built then
		return
	end
	local s = uiScale()
	local w, h = host.AbsoluteSize.X / s, host.AbsoluteSize.Y / s
	if w < 2 or h < 2 then
		return
	end
	local key = `{math.floor(w * 10)}|{math.floor(h * 10)}`
	if key ~= rowsKey or not rows then
		rowsKey = key
		rows = HuddlesLayout.rows(w, h, measure)
	end
	local g = rows :: HuddlesLayout.Rows
	local list = views()
	local follows: { boolean } = {}
	local reasons: { [number]: string? } = {}
	for i, v in list do
		local slots = if v.place == "base" then ProfileController.state.slots else ProfileController.state.followSlots
		if v.active then
			refusals[v.id] = nil
		end
		reasons[i] = HuddlesLayout.blocked(v, if type(slots) == "number" then slots else nil, refusals[v.id])
		follows[i] = not v.active
	end
	local rects, total = HuddlesLayout.stack(g, follows)
	local minText, maxText = HuddlesLayout.nameTextRange(s)
	local used: { [string]: boolean } = {}
	table.clear(shownPlates)
	table.clear(shownIds)
	for i, v in list do
		used[v.id] = true
		local plate = plates[v.id] or makePlate(v.id)
		plate.view = v
		plate.frame.Visible = true
		plate.rect = rects[i]
		place(plate.frame, rects[i])
		plate.name.Text = v.name
		place(plate.name, if follows[i] then g.name else g.nameFull)
		if plate.nameFit.MaxTextSize ~= maxText or plate.nameFit.MinTextSize ~= minText then
			-- Min first when shrinking would leave Max < Min for a moment (the engine requires Min <= Max)
			if maxText < plate.nameFit.MinTextSize then
				plate.nameFit.MinTextSize = minText
				plate.nameFit.MaxTextSize = maxText
			else
				plate.nameFit.MaxTextSize = maxText
				plate.nameFit.MinTextSize = minText
			end
		end
		plate.effect.Text = BonusText.effect(v.kind, v.value)
		place(plate.effect, g.effect)
		drawKind(plate.kind, v, plate.frame.BackgroundColor3)
		place(plate.kind, g.kind)
		plate.state.Text = HuddlesLayout.stateText(v)
		plate.state.TextColor3 = if v.active then P.good else P.text
		place(plate.state, g.state)
		plate.follow.Visible = follows[i]
		local reason = reasons[i]
		plate.follow.Text = reason or HuddlesLayout.actionText(v)
		plate.follow.TextSize = if reason then Theme.size.textMin else HuddlesLayout.BUTTON_TEXT
		plate.follow.BackgroundColor3 = if reason then P.panel else P.button
		plate.follow.TextColor3 = if reason then P.frost else P.text
		plate.follow.Selectable = HuddlesLayout.showAction(v) and not reason
		plate.follow.Active = plate.follow.Selectable
		place(plate.follow, g.follow)
		local slots = HuddlesLayout.slots(v)
		for k, tile in plate.tiles do
			local slot = slots[k]
			tile.frame.Visible = slot ~= nil
			place(tile.frame, g.icons[k])
			tile.unknown.TextSize = math.floor(g.icon * UNKNOWN_SHARE)
			setSlot(tile, slot)
		end
		table.insert(shownPlates, plate)
		table.insert(shownIds, v.id)
	end
	for id, plate in plates do
		if not used[id] then
			plate.frame.Visible = false
			plate.rect = nil
			for _, tile in plate.tiles do
				dropModel(tile)
			end
		end
	end
	content.Size = UDim2.fromOffset(g.rowW, total)
	queueLoad()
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
		Name = "Huddles",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Parent = body,
	})
	built = true
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	body:GetPropertyChangedSignal("CanvasPosition"):Connect(queueLoad)
	refresh()
end

-- The header gets the Huddles tab once a huddle is revealed (R37: never before).
local function syncTabs(count: number)
	local want = count > 0
	if want == tabsShown then
		return
	end
	tabsShown = want
	if not want and HudController.isOpen() == PANEL then
		HudController.open("Collection")
	end
	HudController.setTabs(HuddlesLayout.tabNames(count))
end

-- Card --------------------------------------------------------------------------------------------

local dialogHost: Dialog.Host = nil :: any
local queue = HuddlesLayout.newQueue()
local cardFrame: Frame? = nil
local cardView: View? = nil
local cardPayload: View? = nil -- the completion the shown card was drawn from (a resize redraws it)
local blockers: { () -> boolean } = {}

-- Anything that must not be covered, or that the card must not follow too closely. Rev 115: the
-- reveal card counts until it has slid away (RevealController.drawn); a HUD panel no longer holds the
-- card back (it draws over the panel, Close returns to it).
local function busy(): boolean
	if
		HudController.currentLayout() == nil
		or HudController.isOpen() == "Items"
		or RevealController.drawn()
		or HudController.mode() == "focus"
		or CatchController.chasing()
		or AwayController.isOpen()
	then
		return true
	end
	for _, fn in blockers do
		if fn() then
			return true
		end
	end
	return false
end

local function destroyCard(animate: boolean?)
	local c = cardFrame
	if c then
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(c) then
			GuiService.SelectedObject = nil
		end
		cardFrame = nil
		local scale = c:FindFirstChild("PopScale")
		if animate and scale and scale:IsA("UIScale") and not GuiService.ReducedMotionEnabled then
			-- the leaving card no longer takes input; it shrinks away, then goes
			for _, d in c:GetDescendants() do
				if d:IsA("GuiButton") then
					d.Active = false
					d.AutoButtonColor = false
				end
			end
			local tween = TweenService:Create(scale, CARD_OUT, { Scale = 0 })
			tween.Completed:Once(function()
				c:Destroy()
			end)
			tween:Play()
		else
			c:Destroy()
		end
	end
	cardView = nil
	cardPayload = nil
	HudController.holdRail(KEY, false)
	HudController.holdTouchControls(KEY, false)
	HudController.holdBoostRow(KEY, false)
	HudController.holdToasts(KEY, false)
end

-- The card is done (Close, Follow them, Q / gamepad B): the next one waits SETTLE.
local function closeCard()
	destroyCard(true)
	HuddlesLayout.close(queue)
end

local function textLabel(
	parent: Instance,
	name: string,
	r: Rect,
	size: number,
	text: string,
	centre: boolean
): TextLabel
	return Kit.label({
		Name = name,
		Position = UDim2.fromOffset(r.x, r.y),
		Size = UDim2.fromOffset(r.w, r.h),
		TextSize = size,
		TextWrapped = true,
		TextXAlignment = if centre then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
end

-- Draws the card for the completion `v`; false when there is no HUD layout to place it in yet.
local function buildCard(v: View, animateIn: boolean?): boolean
	local layout = HudController.currentLayout()
	if not layout then
		return false
	end
	-- the completion's members, the synced view's follow state when it has this huddle (rev 115)
	local synced: View? = nil
	for _, cur in views() do
		if cur.id == v.id then
			synced = cur
			break
		end
	end
	local view: View = HuddlesLayout.cardView(v, synced)
	Dialog.fit(dialogHost, layout)
	-- HDL-02-AC1: the action on every card that is not active (the server re-checks the members); the
	-- completion's members at full colour (G2 judge 2026-12-10, image 26)
	local follow = HuddlesLayout.cardAction(view)
	local effectText = BonusText.effect(view.kind, view.value)
	local slots = HuddlesLayout.cardSlots(view)
	local titleText = HuddlesLayout.cardTitle(view)
	local aboutText = HuddlesLayout.cardAbout(view) -- rev 129: where its pets must be
	local L = HuddlesLayout.card(layout, HudController.topBandLogical(), {
		name = view.name,
		effect = effectText,
		members = #slots,
		follow = follow,
		title = titleText,
		about = aboutText,
	}, measure)
	local centre = L.form == "tall"
	local c = Dialog.card(dialogHost.root, "HuddleCard", L.rect, false, true) -- a notice: never eats world taps
	-- scale about the card's centre (the pop grows out of the middle, not the top-left corner)
	c.AnchorPoint = Vector2.new(0.5, 0.5)
	c.Position = UDim2.fromOffset(L.rect.x + L.rect.w / 2, L.rect.y + L.rect.h / 2)
	local pop = Kit.new("UIScale", { Name = "PopScale", Parent = c }) :: UIScale
	local title = Dialog.title(c, L.title, L.titleSize, titleText)
	title.TextXAlignment = if centre then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	local name = textLabel(c, "HuddleName", L.name, L.nameSize, view.name, centre)
	name.FontFace = Theme.font.display
	name.TextColor3 = P.frost
	for k, slot in slots do
		local tile = makeTile(c, `Member{k}`, false)
		place(tile.frame, L.icons[k])
		tile.unknown.TextSize = math.floor(L.icon * UNKNOWN_SHARE)
		-- the card is the tiles' own dark plate colour: a frost rim keeps each tile apart from it
		Kit.new("UIStroke", {
			Name = "TileRim",
			Color = P.frost,
			Thickness = 1.5,
			Transparency = 0.35,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = tile.frame,
		})
		setSlot(tile, slot)
		attachModel(tile)
	end
	local kindBox = Kit.new("Frame", { Name = "Place", BackgroundTransparency = 1, Parent = c }) :: Frame
	place(kindBox, L.kind)
	drawKind(kindBox, view, c.BackgroundColor3)
	textLabel(c, "Effect", L.effect, L.effectSize, effectText, centre)
	textLabel(c, "About", L.about, L.aboutSize, aboutText, centre).TextColor3 = P.textMuted
	local first: GuiObject? = nil
	local fr = L.follow
	if fr then
		local b = Kit.textButton("FollowThem", HuddlesLayout.actionText(view), fr.w, fr.h, P.button)
		b.Position = UDim2.fromOffset(fr.x, fr.y)
		b.TextSize = L.buttonSize
		b.Parent = c
		b.Activated:Connect(function()
			sendAction(view)
			closeCard()
		end)
		first = b
	end
	local cr = L.close
	local close = Kit.textButton("Close", T.close, cr.w, cr.h, P.panelLight)
	close.Position = UDim2.fromOffset(cr.x, cr.y)
	close.TextSize = L.buttonSize
	close.Parent = c
	close.Activated:Connect(closeCard)
	cardFrame = c
	cardView = view
	cardPayload = v
	if animateIn and not GuiService.ReducedMotionEnabled then
		pop.Scale = CARD_FROM
		TweenService:Create(pop, CARD_IN, { Scale = 1 }):Play()
	end
	HudController.holdToasts(KEY, true)
	HudController.holdRail(KEY, L.coversRail)
	HudController.holdTouchControls(KEY, L.coversTouch)
	HudController.holdBoostRow(KEY, L.coversBoost)
	if GuiService.SelectedObject ~= nil or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first or close
	end
	return true
end

local function stepCard(dt: number)
	if queue.shown == nil and #queue.items == 0 then
		return
	end
	local what, item = HuddlesLayout.step(queue, dt, busy())
	if what == "show" and item ~= nil then
		if not buildCard(item :: View, true) then
			HuddlesLayout.back(queue) -- no HUD layout yet: it shows on a later step, never spent unseen
		end
	elseif what == "aside" then
		destroyCard()
	end
end

local function onNotify(kind: any, payload: any)
	if kind == "reject" and type(payload) == "table" and HudController.isOpen() == PANEL then
		local id = payload.huddleId
		local row = if type(id) == "string" then plates[id] else nil
		if row and row.view and payload.remote == HuddlesLayout.actionRemote(row.view) then
			local stamp = os.clock()
			refusalTime[id] = stamp
			refusals[id] = payload.reason
			refresh()
			task.delay(4, function()
				if refusalTime[id] == stamp then
					refusals[id] = nil
					if HudController.isOpen() == PANEL then
						refresh()
					end
				end
			end)
		end
		return
	end
	if kind ~= "huddle" then
		return
	end
	local view = parseView(payload)
	if view then
		HuddlesLayout.push(queue, view)
	end
end

-- Lifecycle ---------------------------------------------------------------------------------------

-- A window outside the HUD (the trade window) holds the card back while `fn()` is true.
function HuddlesController.addBlocker(fn: () -> boolean)
	if not table.find(blockers, fn) then
		table.insert(blockers, fn)
	end
end

function HuddlesController.init()
	HudController.registerPanel(PANEL, build)
	dialogHost = Dialog.host("HuddleCard", 13) -- over the Away card (12), under the reveal card (20)
	HuddlesController.addBlocker(TradeController.isOpen) -- the trade window holds the card back (PET-META hook)
	Net.event("Notify").OnClientEvent:Connect(onNotify)
	-- a resize or rotation rebuilds a shown card for the new frame (after the HUD has relaid out)
	dialogHost.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(function()
			local v = cardPayload
			if cardFrame and v then
				destroyCard()
				buildCard(v)
			end
		end)
	end)
end

function HuddlesController.start(_snapshot: { [string]: any })
	syncTabs(#views())
	ProfileController.onChanged(function(what)
		if what ~= "state" then
			return
		end
		syncTabs(#views())
		if HudController.isOpen() == PANEL then
			refresh()
		end
	end)
	HudController.onOpen(function(name)
		if name == PANEL then
			refresh()
		else
			dropAllModels()
		end
	end)
	HudController.onClose(function()
		task.defer(function()
			if HudController.isOpen() ~= PANEL then
				dropAllModels()
			end
		end)
	end)
	HudController.claimExit(function(): boolean
		if cardFrame == nil then
			return false
		end
		closeCard()
		return true
	end)
	RunService.Heartbeat:Connect(stepCard)
end

-- For checks (Studio): the tab's plates and the card queue.
function HuddlesController.debugState(): { [string]: any }
	local list = {}
	for i, v in views() do
		local slots = {}
		for k, s in HuddlesLayout.slots(v) do
			slots[k] = if s.kind == "pet" then `{s.id}{if s.dim then " (dim)" else ""}` else T.unknown
		end
		list[i] = {
			id = v.id,
			state = HuddlesLayout.stateText(v),
			place = v.place, -- rev 129
			follow = HuddlesLayout.showAction(v),
			action = HuddlesLayout.actionText(v),
			slots = slots,
		}
	end
	local waiting = {}
	for i, item in queue.items do
		waiting[i] = item.id
	end
	return {
		tab = tabsShown,
		built = built,
		plates = list,
		shown = table.clone(shownIds),
		models = live,
		card = if cardView then cardView.id else nil,
		queue = waiting,
		wide = if rows then rows.wide else nil,
	}
end

return HuddlesController
