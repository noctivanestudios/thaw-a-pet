--!strict
-- HUD shell (GAME_SPEC §8, CORE-08): Coins pill top-centre with the Heat counter beside it (rev 91;
-- under it on narrow frames, HudLayout.stats; shown in Thaw focus like the Coins), boost chips under
-- them, toasts, the left rail (Collection, Album, Upgrades, Shop, Achievements (rev 111, in the place
-- of rev 85's Field Notes; no count badge since rev 107); no Trade since rev 11, no Zones since
-- 2026-12-04: zones unlock at their frost barrier), Home and Settings in the top-bar strip beside
-- Roblox's buttons (rev 22-167 also the Daily reward; spec rev 168 removed it), Core Ice and weather
-- chips at the strip's right end, the Thaw-focus EXIT button and a centred panel host. Positions come from Logic/HudLayout (safe areas, reserved zones, the gap rule);
-- sizes are logical px under one UIScale per ScreenGui.
--
-- API for later features: registerPanel/open/close, onClose, onHome, onTopButton, setBadge,
-- onExitFocus, setMode, setChip, setBoostChips, toast, selectRail,
-- setTabs (TTL-01: panels shown as tabs of one card, e.g. Pets | Style, in place of the card title;
-- Logic/TitlesLayout.tabs), setRailTarget (ACH-02: the panel a rail button opens, e.g. the segment
-- last used), layoutState (rev 131, JOIN-01: laid out for the real frame, for the join cover).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Format = require(ReplicatedStorage.Shared.Format)
local HeatLogic = require(ReplicatedStorage.Shared.Logic.HeatLogic)
local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)
local VouchersLayout = require(ReplicatedStorage.Shared.Logic.VouchersLayout)
local RewardQueue = require(ReplicatedStorage.Shared.Logic.RewardQueue)
local ItemIcons = require(script.Parent.Parent.UI.ItemIcons)
local ChipTip = require(ReplicatedStorage.Shared.Logic.ChipTip)
local FocusGate = require(ReplicatedStorage.Shared.Logic.FocusGate)
local HuddlesLayout = require(ReplicatedStorage.Shared.Logic.HuddlesLayout)
local JoinRules = require(ReplicatedFirst:WaitForChild("JoinRules"))
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(ReplicatedStorage.Shared.Theme)
local TouchHold = require(ReplicatedStorage.Shared.Logic.TouchHold)
local TitlesLayout = require(ReplicatedStorage.Shared.Logic.TitlesLayout)
local UiSizes = require(ReplicatedStorage.Shared.Logic.UiSizes)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local RailIcons = require(ReplicatedStorage.Shared.Config.RailIcons)
local HeartHud = require(script.Parent.Parent.UI.HeartHud)
local Kit = require(script.Parent.Parent.UI.Kit)
local InputController = require(script.Parent.InputController)
local ProfileController = require(script.Parent.ProfileController)

local HudController = {}
HudController.order = 5

local P = Theme.palette
local player = Players.LocalPlayer

type PanelBuilder = (body: ScrollingFrame) -> ()

local gui: ScreenGui = nil :: any -- safe-frame HUD
local top: ScreenGui = nil :: any -- top-bar strip
local dimGui: ScreenGui = nil :: any
local panelGui: ScreenGui = nil :: any
local root: Frame = nil :: any
local rootScale: UIScale = nil :: any
local panelRoot: Frame = nil :: any
local panelScale: UIScale = nil :: any

local railFrame: Frame = nil :: any
local railButtons: { [string]: TextButton } = {}
local topButtons: { [string]: TextButton } = {}
local moreButton: TextButton? = nil -- folds the top buttons on frames where none fits (audit 05c #7)
local topMenuOpen = false -- More's menu shows the buttons folded into it
local heartsPill: Frame = nil :: any
local heartBottom = 0
local coinsPill: Frame = nil :: any
local coinsLabel: TextLabel = nil :: any
-- spec rev 91: the Heat counter beside the Coins pill (or under it; HudLayout.stats)
local heatPill: Frame = nil :: any
local heatLabel: TextLabel = nil :: any
local heatPop: UIScale = nil :: any
local heatShown: number? = nil -- the Heat the counter shows (nil before the first update)
local stats: HudLayout.Stats? = nil -- the stats row as last placed
-- the boost chips' container (full frame; each chip placed by HudLayout.boostRow) and their bounding box
-- as last placed (logical px; nil while no chip shows)
local chipsRow: Frame = nil :: any
local boostBox: HudLayout.Rect? = nil
-- B68 phones: the "+N" chip for the boost chips that fit nowhere (HudLayout.boostRow); its tip lists them
local MORE_ID = "__more"
local boostMore: Frame? = nil
local toastsFrame: Frame = nil :: any
local exitButton: TextButton = nil :: any
local tooltip: TextLabel = nil :: any
local tooltipHover: GuiObject? = nil -- the rail button whose tooltip the mouse shows (not the gamepad's)
-- spec rev 158: the boost chips' one-line tip (Logic/ChipTip), the chips by id and their tip texts
local boostTip: TextLabel? = nil
local boostTipMax: UISizeConstraint? = nil
local boostChipsById: { [string]: Frame? } = {}
local boostTips: { [string]: string? } = {}
local tipState: ChipTip.State? = nil
local tipToken = 0
local topChips: { [string]: Frame } = {}
local topChipRow: Frame = nil :: any
local stripFrame: Frame = nil :: any -- holds Home, Settings, More and the status chips
-- Spec rev 131 (JOIN-01): the top strip is laid out only on Roblox's real top bar (JoinRules.stripReal);
-- `layoutState` tells the client bootstrap when the HUD has been laid out for the real frame.
local stripReal = false
local stripRetry = false -- a re-check is queued for when JoinRules.stripShown stops waiting
local stripWarned = false
local initAt = 0 -- os.clock() at init
local resizedAt = 0 -- os.clock() of the last frame-size change (JoinRules.hudSettled)

local layout: HudLayout.Layout? = nil
local mode: "idle" | "focus" = "idle"

type PanelRectProvider = (HudLayout.Layout, number?) -> HudLayout.Rect
local panels: { [string]: { build: PanelBuilder, built: boolean, body: ScrollingFrame?, rectProvider: PanelRectProvider? } } =
	{}
local card: Frame = nil :: any
local customHeading: Frame? = nil
local cardTitle: TextLabel = nil :: any
local cardBody: Frame = nil :: any
local openName: string? = nil
local openedFrom: GuiObject? = nil
-- TTL-01: tab groups (panel name -> the group's panel names) and the card header's tab buttons
local tabGroups: { [string]: { string } } = {}
local tabButtons: { TextButton } = {}
local openListeners: { (string) -> () } = {} -- TTL-01: a panel refreshes when it opens
-- ACH-02: the panel a rail button opens instead of its own key (nil: its own)
local railTargets: { [string]: () -> string? } = {}
-- the only writer of GuiService.TouchControlsEnabled: windows hold keys, the controls are on when none is
local touchHold = TouchHold.new(function(): boolean
	return GuiService.TouchControlsEnabled
end, function(enabled: boolean)
	GuiService.TouchControlsEnabled = enabled
end)

local homeListeners: { () -> () } = {}
local exitListeners: { () -> () } = {}
local exitClaims: { () -> boolean } = {} -- JUI-01: views that use the Exit press first (reveal skip)
local closeListeners: { () -> () } = {}
local modeListeners: { (string) -> () } = {}
local topListeners: { [string]: { () -> () } } = {}
local strip: HudLayout.TopStrip? = nil

local function emit(list: { () -> () })
	for _, fn in list do
		task.spawn(fn)
	end
end

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function screenGui(name: string, insets: Enum.ScreenInsets, order: number): ScreenGui
	return Kit.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = insets,
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		DisplayOrder = order,
		Parent = player:WaitForChild("PlayerGui"),
	})
end

local function scaledRoot(parent: ScreenGui): (Frame, UIScale)
	local f = Kit.new("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	})
	local s = Kit.new("UIScale", { Parent = f })
	return f, s
end

local function place(obj: GuiObject, r: HudLayout.Rect)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

local function showTooltip(button: GuiObject, text: string, hover: boolean?)
	local l = layout
	if not l then
		return
	end
	tooltipHover = if hover then button else nil
	tooltip.Text = text
	local pos = button.AbsolutePosition - root.AbsolutePosition
	local size = button.AbsoluteSize
	local s = l.scale
	tooltip.Position = UDim2.fromOffset((pos.X + size.X) / s + 8, (pos.Y + size.Y / 2) / s)
	tooltip.Visible = true
end

local function hideTooltip()
	tooltipHover = nil
	tooltip.Visible = false
end

-- What the open panel card covers (HudLayout.panelCover): the touch controls are held hidden while it
-- covers their keep boxes and the rail hides while the card covers or nearly touches it (phones).
-- Runs on open, close, relayout (size or input type changed) and mode changes, so every path ends in
-- the state that matches what is open.
-- Windows that cover the rail on small screens (the reveal card) hold it hidden under their own key.
local railHolds: { [string]: boolean } = {}
local function panelRect(l: HudLayout.Layout): HudLayout.Rect
	-- Tabs share their first panel's frame. Changing the body must not move
	-- the tab strip or the close button out from under the pointer.
	local group = if openName then tabGroups[openName] else nil
	local active = if group then panels[group[1]] elseif openName then panels[openName] else nil
	if active and active.rectProvider then
		local topLeft, bottomRight = GuiService:GetGuiInset()
		return active.rectProvider(l, (bottomRight.Y - topLeft.Y) / (2 * l.scale))
	end
	if openName == VouchersLayout.NAME then
		return VouchersLayout.panelRect(l)
	end
	local r = HudLayout.cardRect(l)
	if openName == "Album" then
		r.w = math.min(1160, l.w - 24)
		r.x = (l.w - r.w) / 2
	end
	return r
end

local function applyCover()
	local l = layout
	local cover = if openName ~= nil and l then HudLayout.panelCover(l, panelRect(l)) else nil
	touchHold.set("panel", cover ~= nil and cover.touch)
	if railFrame then
		railFrame.Visible = mode == "idle" and not (cover ~= nil and cover.rail) and next(railHolds) == nil
	end
end

local topChipSize = 48
local fitTopChips: () -> ()
-- px (absolute) another top-centre element (the FTUE prompt) takes under the band; toasts go below it
local topReserve = 0
-- spec rev 121: the logical y the phone toasts stack up from while a bottom-centre control sits under
-- their line (the Thaw focus tool cluster, PowerController); nil: their own line
local toastFloor: number? = nil
-- Windows over the boost row's spot (the reveal card on a short phone, audit B7) hide it while open.
local boostHolds: { [string]: boolean } = {}
-- Windows over the toasts' spot (the reveal card, audit B7) hold new toasts back until they close.
type HeldToast = { text: string, kind: ("info" | "good" | "bad")?, preview: ((ViewportFrame) -> ())? }
local toastHolds: { [string]: boolean } = {}
local heldToasts: { HeldToast } = {}
local rewards = RewardQueue.new()
local unseen = rewards.unseen
local showingReward = false

-- HUD text: 20 px (above the 18 px phone floor; plates sized to match; UiSizes.TEXT hud)
local function textSize(): number
	return UiSizes.TEXT.regular.hud
end

local function chipHeight(): number
	local l = layout
	return if l then l.chipHeight else 36
end

-- B68 (owner 2026-12-10, image 48: "they are not buttons to tap"): a chip's look for its height. Chips
-- under COMPACT_CHIP (the phones' boost chips, a portrait frame's status chips) are compact info chips:
-- a 16 px icon, thinner padding, a 1 px rim and 18 px text (the phone floor); the rest keep the look.
local function styleChip(c: Frame, height: number, compact: boolean)
	c.Size = UDim2.fromOffset(0, height)
	local pad = c:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingLeft = UDim.new(0, if compact then 6 else 8)
		pad.PaddingRight = UDim.new(0, if compact then 10 else 14)
	end
	local list = c:FindFirstChildOfClass("UIListLayout")
	if list then
		list.Padding = UDim.new(0, if compact then 4 else 6)
	end
	local icon = c:FindFirstChild("Icon") :: Frame?
	if icon then
		local side = if compact then 16 else 22
		icon.Size = UDim2.fromOffset(side, side)
	end
	local rim = c:FindFirstChildOfClass("UIStroke")
	if rim then
		rim.Thickness = if compact then HudLayout.COMPACT_RIM else 2
	end
	local text = c:FindFirstChild("Text", true) :: TextLabel?
	if text then
		text.TextSize = if compact then HudLayout.COMPACT_TEXT else textSize()
	end
end

local relayoutTop: () -> ()
local stripBand: number? = nil -- the band bottom the top strip was last laid out under (stripRoom)

-- Coins pill, Heat counter, chips and toasts sit centred, right of the rail and the chat window.
-- B68 phones: shows or hides the "+N" chip (defined with the boost chips' tips, below)
local syncMore: (at: HudLayout.Rect?, folded: { string }, s: number) -> ()

local function placeCentred()
	local l = layout
	if not l or not heatPill or not chipsRow then
		return
	end
	local s = l.scale
	-- the boost row under the pills; an empty row takes no space
	local used = false
	for _, c in chipsRow:GetChildren() do
		if c:IsA("Frame") and c ~= boostMore then
			used = true
			break
		end
	end
	local group = if openName then tabGroups[openName] else nil
	local host = if group then group[1] else openName
	local window = if host == "Collection" or host == VouchersLayout.NAME then panelRect(l) else nil
	local held = next(boostHolds) ~= nil or (window ~= nil and window.y < HudLayout.cardTop(l))
	local covered = window ~= nil and window.y < l.coinsTop + l.coinsHeight + UiSizes.GAP
	coinsPill.Visible = not covered and coinsLabel.Text ~= ""
	local boosts = used and not held
	-- spec rev 91: the Coins pill and the Heat counter (HudLayout.stats; the counter's width without its
	-- pop, so the row stays put while it pops)
	local coinsW = coinsPill.AbsoluteSize.X / s
	local heatW = heatPill.AbsoluteSize.X / (s * math.max(heatPop.Scale, 1e-3))
	local st = HudLayout.stats(l, coinsW, heatW, boosts)
	heartBottom = 0
	if heartsPill.Visible then
		local hearts = HeartHud.place(l, st)
		place(heartsPill, hearts)
		heartBottom = hearts.y + hearts.h
	end
	stats = st
	coinsPill.Position = UDim2.fromOffset(st.coins.x, st.coins.y)
	local heat = st.heat
	-- a window over the boost line (holdBoostRow) hides the counter too while it sits there
	local heatVisible = heat ~= nil and heatShown ~= nil and not (held and st.heatLine == "boost")
	heatPill.Visible = heatVisible and not covered
	if heat then
		heatPill.Position = UDim2.fromOffset(heat.x + heat.w / 2, heat.y + heat.h / 2)
	end
	chipsRow.Visible = boosts
	if not boosts then
		syncMore(nil, {}, s)
	end
	local y = math.max(l.chipsTop, heartBottom + HudLayout.STAT_GAP)
	local tipShown = false
	boostBox = nil
	if boosts then
		-- B68: the chips placed one by one (HudLayout.boostRow): a centred row on larger screens, a stack
		-- at the top right on phones
		local list: { Frame } = {}
		for _, c in chipsRow:GetChildren() do
			if c:IsA("Frame") and c ~= boostMore then
				table.insert(list, c)
			end
		end
		table.sort(list, function(a: Frame, b: Frame): boolean
			return a.LayoutOrder < b.LayoutOrder
		end)
		local widths: { number } = {}
		for i, c in list do
			widths[i] = c.AbsoluteSize.X / s
		end
		local row = HudLayout.boostRow(l, widths, st.boostTop)
		local folded: { string } = {}
		for i, c in list do
			local r = row.rects[i]
			c.Visible = r ~= nil
			if r then
				c.Position = UDim2.fromOffset(r.x, r.y)
			else
				local label = c:FindFirstChild("Text", true) :: TextLabel?
				table.insert(folded, if label then label.Text else c.Name)
			end
		end
		syncMore(row.more, folded, s)
		boostBox = row.box
		local rowBottom = row.box.y + row.box.h
		y = rowBottom + 12
		-- spec rev 158: the tip under its chip, inside the centre column; what sits under the band (toasts
		-- on large screens, the FTUE prompt, the rare-find banner) moves under the tip while it shows.
		-- B68: under a phone's stack where it keeps clear of the touch controls, else beside its chip
		local state = tipState
		local tipChip = if state then boostChipsById[state.id] else nil
		local tip, tipMax = boostTip, boostTipMax
		local at = if tipChip then table.find(list, tipChip) else nil
		local chipRect = if at then row.rects[at] else nil
		if state and state.id == MORE_ID then
			chipRect = row.more
		end
		if tip and tipMax and chipRect and tip.Text ~= "" then
			-- the width the tip keeps to: the centre column's, or (B68, beside a phone's stack) the room
			-- left of the stack; a change re-measures the tip and places it again (its AbsoluteSize)
			local tipSize = tip.AbsoluteSize / s
			local tx, ty, room = ChipTip.placeIn(l, chipRect, row.box, tipSize.X, tipSize.Y)
			local cap = math.min(ChipTip.maxWidth(l), room or math.huge)
			if math.abs(tipMax.MaxSize.X - cap) > 0.5 then
				tipMax.MaxSize = Vector2.new(cap, math.huge)
			end
			tip.Position = UDim2.fromOffset(tx, ty)
			tipShown = true
			y = math.max(rowBottom, ty + tipSize.Y) + 12
		end
	elseif heatVisible and st.heatLine == "boost" then
		y = st.bottom + 12
	end
	local shownTip = boostTip
	if shownTip then
		shownTip.Visible = tipShown
	end
	-- the top strip's overflow column keeps below the band (HudLayout.stripRoom): re-lay it out when the
	-- band reaches below the boost line (a boost row under the counter, B68: a phone's boost stack) or
	-- comes back
	local bandBottom = st.bottom
	local box = boostBox
	if box then
		bandBottom = math.max(bandBottom, box.y + box.h)
	end
	-- B68 portrait: the band as drawn, the boost tip included, so the stacked status chips sit right
	-- under it and never under the tip
	if l.portrait and tipShown then
		bandBottom = math.max(bandBottom, y - 12)
	end
	local band = if l.portrait or bandBottom > l.chipsTop + l.chipHeight + 1e-6 then bandBottom else nil
	if band ~= stripBand then
		stripBand = band
		if top then
			task.defer(relayoutTop)
		end
	end
	-- toasts: under the rows, stacking down (large screens), or at the bottom centre stacking up
	-- (phones), each centred on the screen inside the toast column
	local list: { GuiObject } = {}
	for _, t in toastsFrame:GetChildren() do
		if t:IsA("GuiObject") then
			table.insert(list, t)
		end
	end
	if l.toastBottom then
		local bottom = if toastFloor then math.min(l.toastBottom, toastFloor) else l.toastBottom
		for i = #list, 1, -1 do
			local size = list[i].AbsoluteSize / s
			list[i].Position = UDim2.fromOffset(HudLayout.toastLeft(l, size.X), bottom - size.Y)
			bottom -= size.Y + 10
		end
	else
		y = math.max(y, l.chipsTop) + topReserve / s
		for _, t in list do
			local size = t.AbsoluteSize / s
			t.Position = UDim2.fromOffset(HudLayout.toastLeft(l, size.X), y)
			y += size.Y + 10
		end
	end
end

local function layoutCard()
	local l = layout
	if not l then
		return
	end
	-- HudLayout.cardRect: centred, kept under the boost row's line on larger screens (G2 judge 2026-12-10)
	local r = panelRect(l)
	local full = customHeading ~= nil and (r.h < 440 or l.w < 510)
	if full then
		r.w, r.h = l.w - 8, l.h - 8
		r.x, r.y = 4, 4
	end
	local pad = if full then 8 else UiSizes.PAD
	local bodyTop = if full then 60 else UiSizes.HEADER
	cardBody.Position = UDim2.fromOffset(pad, bodyTop)
	cardBody.Size = UDim2.new(1, -2 * pad, 1, -(bodyTop + pad))
	card.Size = UDim2.fromOffset(r.w, r.h)
	card.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
	cardTitle.TextSize = UiSizes.text(l.compact).title -- the window title size (spec rev 53)
	HudController.layoutTabs()
end

-- A rail button's icon in its box (HudLayout.iconBox; rev 107: no count badge moves it any more).
local function placeIcon(b: GuiObject, name: string)
	local l = layout
	local icon = b:FindFirstChild("Icon") :: Frame?
	if not l or not icon or railButtons[name] ~= b then
		return
	end
	local box = HudLayout.iconBox(l.button, l.captions)
	icon.Size = UDim2.fromScale(box.w / l.button, box.h / l.button)
	icon.Position = UDim2.fromScale((box.x + box.w / 2) / l.button, (box.y + box.h / 2) / l.button)
end

local function relayout()
	local size = gui.AbsoluteSize
	if size.X < 2 or size.Y < 2 then
		return
	end
	local touch = isTouch()
	-- placement follows the screen (TouchEnabled), not the active input: switching between WASD and
	-- touch must not move the HUD (HudLayout header)
	local capable = touch or UserInputService.TouchEnabled
	local large = GuiService.ViewportDisplaySize == Enum.DisplaySize.Large
	local scale = HudLayout.scaleFor(size.X, size.Y, capable, large)
	local chatWidth = HudLayout.chatWidthScaleFor(size.X, size.Y, capable)
	local chatConfig = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chatConfig then
		chatConfig.WidthScale = chatWidth
		chatConfig.HeightScale = HudLayout.chatHeightScaleFor(size.Y, capable, large)
	end
	-- B68 portrait: the top-strip buttons that miss Roblox's bar top the rail column (HudLayout.leadCount;
	-- only once the strip is the real bar, JoinRules.stripReal)
	local o = gui.AbsolutePosition - top.AbsolutePosition
	local barReal = JoinRules.stripReal(top.AbsoluteSize.Y, o.Y, size.Y)
	local _, stripOverlap = HudLayout.stripHeight(barReal, top.AbsoluteSize.Y, o.Y)
	local l = HudLayout.compute({
		stripOverlap = stripOverlap,
		w = size.X,
		h = size.Y,
		scale = scale,
		touch = touch,
		touchCapable = capable,
		chatWidthScale = chatWidth,
		tvSafe = large, -- rev 120: the TV-safe margin on a TV-class display (HudLayout.marginFor)
		lead = if barReal then HudLayout.leadCount(top.AbsoluteSize.X) else 0,
	})
	layout = l
	rootScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
	panelScale.Scale = scale
	panelRoot.Size = UDim2.fromScale(1 / scale, 1 / scale)
	for name, r in l.rail do
		local b = railButtons[name]
		if b then
			place(b, r)
			local caption = b:FindFirstChild("Caption") :: TextLabel?
			local icon = b:FindFirstChild("Icon") :: Frame?
			if caption and icon then
				caption.Visible = l.captions
				placeIcon(b, name)
			end
		end
	end
	place(exitButton, l.exit)
	exitButton.TextSize = if l.compact then Theme.size.textBody else 24
	-- the stats row's pills (HudLayout.statSize: the sizes its placement assumes; B68: compact on phones)
	local function sizePill(pill: Frame, label: TextLabel, kind: HudLayout.StatKind)
		local stat = HudLayout.statSize(kind, l)
		pill.Size = UDim2.fromOffset(0, stat.h)
		label.TextSize = stat.text
		local icon = pill:FindFirstChild("Icon") :: Frame?
		if icon then
			icon.Size = UDim2.fromOffset(stat.icon, stat.icon)
		end
		local pad = pill:FindFirstChildOfClass("UIPadding")
		if pad then
			pad.PaddingLeft = UDim.new(0, stat.padLeft)
			pad.PaddingRight = UDim.new(0, stat.padRight)
		end
		local list = pill:FindFirstChildOfClass("UIListLayout")
		if list then
			list.Padding = UDim.new(0, stat.inner)
		end
		local rim = pill:FindFirstChildOfClass("UIStroke")
		if rim then
			rim.Thickness = if l.infoRight then HudLayout.COMPACT_RIM else 2
		end
	end
	sizePill(coinsPill, coinsLabel, "coins")
	sizePill(heatPill, heatLabel, "heat")
	for _, holder in { chipsRow, topChipRow } do
		for _, c in holder:GetChildren() do
			if c:IsA("Frame") and c:GetAttribute("HudChip") then
				local h = if holder == topChipRow then topChipSize else l.chipHeight
				styleChip(c, h, h < HudLayout.COMPACT_CHIP)
			end
		end
	end
	exitButton.Visible = mode == "focus"
	placeCentred()
	layoutCard()
	applyCover()
	hideTooltip()
end

local function stormChip(c: Frame): boolean
	local box = c:FindFirstChild("Icon")
	return box ~= nil and box:GetAttribute("IconName") == "Thundershow"
end

-- Status chips' second lines show only while the row fits between the last top-strip button and the
-- strip's right edge (HudLayout.topStrip), and never on compact chips (chipLines, audit C4); `wideRow`
-- is the row's width with them shown.
local wideRow: number? = nil
fitTopChips = function()
	if not topChipRow then
		return
	end
	task.defer(function()
		local s = strip
		if not s then
			return
		end
		local available = s.chipsRight - s.chipsLeft
		local subs: { TextLabel } = {}
		for _, d in topChipRow:GetDescendants() do
			if d:IsA("TextLabel") and d.Name == "Sub" and d.Text ~= "" then
				table.insert(subs, d)
			end
		end
		local shown = #subs > 0 and subs[1].Visible
		if shown then
			wideRow = topChipRow.AbsoluteSize.X
		end
		local show = s.chipLines and (wideRow == nil or wideRow <= available)
		for _, l in subs do
			local parent = l.Parent
			local holder = if parent then parent.Parent else nil
			local danger = holder and holder:IsA("Frame") and stormChip(holder)
			l.Visible = show or danger == true
			l.TextColor3 = if danger then P.coins else P.text
		end
	end)
end

-- A small dot on a HUD button's top-right corner (setBadge; More mirrors its folded buttons' dots).
local function setDot(b: GuiObject, on: boolean)
	local dot = b:FindFirstChild("Badge") :: Frame?
	if on and not dot then
		local d = Kit.new("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -7, 0, 7),
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = P.bad,
			ZIndex = 6,
			Parent = b,
		})
		Kit.corner(d, UDim.new(0.5, 0))
		Kit.stroke(d, P.stroke, 2)
	elseif not on and dot then
		dot:Destroy()
	end
end

-- Which top buttons show (Codex audit 2026-12-05c #7): Thaw focus's rule (FocusGate), and a button
-- folded into More only while its menu is open. More shows while it holds a button and carries the
-- dot of any it holds.
local function applyTop()
	local s = strip
	local folded: { [string]: boolean } = {}
	local names: { string } = if s and s.folded then s.folded :: { string } else {}
	for _, name in names do
		folded[name] = true
	end
	local dot = false
	for name, b in topButtons do
		b.Visible = FocusGate.topVisible(name, mode) and (not folded[name] or topMenuOpen)
		if folded[name] and b:FindFirstChild("Badge") then
			dot = true
		end
	end
	local more = moreButton
	if more then
		more.Visible = s ~= nil and s.more ~= nil
		setDot(more, dot)
	end
end

-- Top-bar strip: Home and Settings at its left (HudLayout.topStrip), status chips at its right.
-- The status chips' look for the strip as last laid out (styleChip at its chip height); B68 portrait:
-- in the stack only the first `chipsFit` show, Core Ice (the shared event) before the weather.
local function applyStatusChips()
	local s = strip
	local list: { Frame } = {}
	for _, c in topChipRow:GetChildren() do
		if c:IsA("Frame") and c:GetAttribute("HudChip") then
			styleChip(c, topChipSize, topChipSize < HudLayout.COMPACT_CHIP)
			table.insert(list, c)
		end
	end
	table.sort(list, function(a: Frame, b: Frame): boolean
		if stormChip(a) ~= stormChip(b) then
			return stormChip(a)
		end
		local pa, pb = if a.Name == "coreIce" then 0 else 1, if b.Name == "coreIce" then 0 else 1
		if pa ~= pb then
			return pa < pb
		end
		return a.LayoutOrder < b.LayoutOrder
	end)
	local fit = if s and s.chipsStack then s.chipsFit or 0 else #list
	if s and list[1] and stormChip(list[1]) and (s.chipsStack or s.chipsRight - s.chipsLeft < 380) then
		-- On narrow screens give the warning both lines within the reserved area.
		fit = math.min(1, fit)
	end
	for rank, c in list do
		c.Visible = rank <= fit
	end
end

relayoutTop = function()
	local size = top.AbsoluteSize
	local l = layout
	-- narrow strips put what does not fit in a column below the bar, clear of the main HUD; where
	-- nothing fits, the buttons fold into More (audit 05c #7). Only the buttons shown now count.
	local o = gui.AbsolutePosition - top.AbsolutePosition
	-- Spec rev 131 (JOIN-01): until Roblox's top bar has measured itself this TopbarSafeInsets ScreenGui
	-- spans the whole screen, and a layout on it put Home / Settings / Daily mid-screen over the rail
	-- (owner screenshot 2026-12-06). The strip stays hidden until it is the real bar (or, as a fallback,
	-- until JoinRules.TIMEOUT has passed since init, so the buttons never stay hidden for good).
	stripReal = JoinRules.stripReal(size.Y, o.Y, gui.AbsoluteSize.Y)
	local waited = os.clock() - initAt
	if not JoinRules.stripShown(stripReal, waited) then
		stripFrame.Visible = false
		if not stripRetry then
			stripRetry = true
			if RunService:IsStudio() then
				-- the JOIN-LOADING checklist reads this line: the provisional frame the strip waited out
				print(`[Hud] top strip waits: {size.X} x {size.Y} strip, frame {gui.AbsoluteSize.Y} px at +{o.Y}`)
			end
			task.delay(JoinRules.TIMEOUT - waited + 0.05, function()
				stripRetry = false
				relayoutTop()
			end)
		end
		return
	end
	if not stripReal and not stripWarned then
		stripWarned = true
		warn(`[Hud] top strip laid out on a provisional {size.X} x {size.Y} frame (JoinRules.stripReal)`)
	end
	stripFrame.Visible = true
	local shown: { [string]: boolean } = {}
	for _, name in HudLayout.TOP_ORDER do
		shown[name] = FocusGate.topVisible(name, mode)
	end
	local room = if l then HudLayout.stripRoom(l, o.X, o.Y, stripBand) else nil
	local height = HudLayout.stripHeight(stripReal, size.Y, o.Y)
	local s = HudLayout.topStrip(size.X, height, room, shown)
	local weather = topChips.weather
	if room and weather and stormChip(weather) then
		HudLayout.stormStrip(s, room)
	end
	strip = s
	for name, r in s.buttons do
		local b = topButtons[name]
		if b then
			place(b, r)
		end
	end
	local more = moreButton
	if more and s.more then
		place(more, s.more)
	end
	if not s.folded then
		topMenuOpen = false
	end
	applyTop()
	-- status chips as tall as Home / Settings so the strip's tops and bottoms line up; under a short
	-- frame's overflow they may be compact (one line) or hidden (Codex audit 2026-12-05 C4)
	local chipSize = s.chipHeight
	topChipSize = chipSize
	-- B68 portrait: the status chips stack small at the right edge (HudLayout.topStrip chipsStack)
	local stack = s.chipsStack == true
	local list = topChipRow:FindFirstChildOfClass("UIListLayout")
	if list then
		list.FillDirection = if stack then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
	end
	topChipRow.AnchorPoint = if stack then Vector2.new(1, 0) else Vector2.new(1, 0.5)
	topChipRow.AutomaticSize = if stack then Enum.AutomaticSize.XY else Enum.AutomaticSize.X
	topChipRow.Position = UDim2.fromOffset(s.chipsRight, if stack then s.chipsY - chipSize / 2 else s.chipsY)
	topChipRow.Size = UDim2.fromOffset(0, if stack then 0 else chipSize)
	topChipRow.Visible = s.chipsShown
	applyStatusChips()
	fitTopChips()
end

local function buildRail()
	railFrame = Kit.new("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		-- rev 120 (PAD-02): the D-pad prefers the next rail button (the phone grid too) before leaving it
		SelectionGroup = true,
		Parent = root,
	})
	Kit.icons.Items = ItemIcons.bag
	for _, name in HudLayout.RAIL_ORDER do
		local b = Kit.iconButton(name, 48, "")
		Kit.drawParts(b:FindFirstChild("Icon") :: Frame, RailIcons[name])
		b:SetAttribute("HudRole", "rail")
		-- a short caption under the icon where the screen is large enough (not on phones: 18 px rule)
		Kit.label({
			Name = "Caption",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			-- spec rev 158: the whole button width ("Upgrades", "Trophies": the rail's one name per button)
			Size = UDim2.new(1, 0, 0, 18),
			TextSize = HudLayout.CAPTION_SIZE,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = UiText.railShort[name] or "",
			Visible = false,
			ZIndex = 5,
			Parent = b,
		})
		b.Parent = railFrame
		railButtons[name] = b
		local text = UiText.rail[name]
		b.Activated:Connect(function()
			hideTooltip()
			local pick = railTargets[name]
			HudController.open(if pick then pick() or name else name, b)
		end)
		b.MouseEnter:Connect(function()
			if not isTouch() then
				showTooltip(b, text, true)
			end
		end)
		b.MouseLeave:Connect(hideTooltip)
		b.SelectionGained:Connect(function()
			showTooltip(b, text)
		end)
		b.SelectionLost:Connect(hideTooltip)
	end
end

local function buildCoins()
	-- hidden, with no number, until the first snapshot gives the real one (spec rev 131: never a "0")
	coinsPill = Kit.new("Frame", {
		Name = "Coins",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = P.panelLight,
		Visible = false,
		Parent = root,
	})
	Kit.corner(coinsPill, UDim.new(0.5, 0))
	Kit.frost(coinsPill, P.coins)
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, HudLayout.STAT_PAD_LEFT),
		PaddingRight = UDim.new(0, HudLayout.STAT_PAD_RIGHT),
		Parent = coinsPill,
	})
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, HudLayout.STAT_INNER),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = coinsPill,
	})
	local icon = Kit.new("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(30, 30),
		LayoutOrder = 1,
		Parent = coinsPill,
	})
	Kit.icons.Coin(icon, P.coins, P.panel)
	coinsLabel = Kit.label({
		Name = "Amount",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		FontFace = Theme.font.display,
		TextSize = 22,
		TextColor3 = P.coins,
		Text = "",
		LayoutOrder = 2,
		Parent = coinsPill,
	})
	coinsPill:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)

	-- spec rev 91: the Heat counter, styled like the Coins pill (a flame of frames, the number in the
	-- display font, no label); centre-anchored so its pop grows evenly (HudLayout.stats places it)
	heatPill = Kit.new("Frame", {
		Name = "Heat",
		AnchorPoint = Vector2.new(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		BackgroundColor3 = P.panelLight,
		Parent = root,
	})
	Kit.corner(heatPill, UDim.new(0.5, 0))
	Kit.frost(heatPill, P.heat)
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, HudLayout.STAT_PAD_LEFT),
		PaddingRight = UDim.new(0, HudLayout.STAT_PAD_RIGHT),
		Parent = heatPill,
	})
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, HudLayout.STAT_INNER),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = heatPill,
	})
	local flame = Kit.new("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(24, 24),
		LayoutOrder = 1,
		Parent = heatPill,
	})
	Kit.icons.Heat(flame, P.heat, P.panel)
	heatLabel = Kit.label({
		Name = "Amount",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		FontFace = Theme.font.display,
		TextSize = 22,
		TextColor3 = P.heat,
		Text = "",
		LayoutOrder = 2,
		Parent = heatPill,
	})
	heatPop = Kit.new("UIScale", { Name = "Pop", Parent = heatPill })
	heatPill:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)

	-- B68: a full-frame holder; placeCentred places each chip (HudLayout.boostRow: a centred row on
	-- larger screens, a stack at the top right on phones)
	chipsRow = Kit.new("Frame", {
		Name = "BoostChips",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = root,
	})

	toastsFrame = Kit.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	})

	-- spec rev 158: the boost chips' one-line tip (the rail tooltip's look; 18 px, the phone floor)
	local tip = Kit.label({
		Name = "BoostTip",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		Position = UDim2.fromOffset(-10000, -10000),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = P.panel,
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	Kit.corner(tip, UDim.new(0, 8))
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		Parent = tip,
	})
	boostTipMax = Kit.new("UISizeConstraint", { MaxSize = Vector2.new(ChipTip.MAX_WIDTH, math.huge), Parent = tip })
	boostTip = tip
	tip:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)
end

-- A status or boost chip: icon + text on a frosted plate; `rim` marks its kind next to the icon.
local function chip(name: string, text: string, icon: string, rim: Color3?, height: number, subText: string?): Frame
	local c = Kit.new("Frame", {
		Name = name,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = P.panelLight,
	})
	c:SetAttribute("HudChip", true)
	Kit.corner(c, UDim.new(0.5, 0))
	Kit.frost(c, rim)
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 14), Parent = c })
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = c,
	})
	local box = Kit.new("Frame", {
		Name = "Icon",
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = c,
	})
	local draw = Kit.icons[icon]
	if draw then
		draw(box, P.frost, P.panelLight)
	end
	-- one line, or two (a status chip's effect line under its name and time)
	local lines = Kit.new("Frame", {
		Name = "Lines",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = c,
	})
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = lines,
	})
	local label = Kit.label({
		Name = "Text",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		TextSize = textSize(),
		Text = text,
		LayoutOrder = 1,
		Parent = lines,
	})
	-- B68 D9 (the phone audit: the timer text's bounds 4 px past its box): the label's box keeps its
	-- 1.5 px text stroke and a timer tick's width change inside it
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2), Parent = label })
	Kit.label({
		Name = "Sub",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		FontFace = Theme.font.body,
		TextSize = 18, -- the touch text floor
		Text = subText or "",
		Visible = subText ~= nil and subText ~= "",
		LayoutOrder = 2,
		Parent = lines,
	})
	return c
end

local function buildTop()
	-- hidden until the strip is Roblox's real top bar (relayoutTop, spec rev 131)
	stripFrame = Kit.new("Frame", {
		Name = "Strip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = top,
	})
	-- More (audit 05c #7): only on frames where no arrangement fits; opens and closes its menu
	local more = Kit.iconButton("More", HudLayout.TOP_BUTTON, "More")
	more:SetAttribute("HudRole", "topMore")
	more.Visible = false
	more.Parent = stripFrame
	moreButton = more
	more.Activated:Connect(function()
		topMenuOpen = not topMenuOpen
		applyTop()
	end)
	for _, name in HudLayout.TOP_ORDER do
		local b = Kit.iconButton(name, HudLayout.TOP_BUTTON, name)
		b:SetAttribute("HudRole", "top")
		b.Parent = stripFrame
		topButtons[name] = b
		-- a choice from More's menu closes it
		b.Activated:Connect(function()
			if topMenuOpen then
				topMenuOpen = false
				applyTop()
			end
		end)
		if name == "Home" then
			b.Activated:Connect(function()
				HudController.close()
				emit(homeListeners)
			end)
		elseif name == "Settings" then
			b.Activated:Connect(function()
				HudController.open("Settings", b)
			end)
		else
			b.Activated:Connect(function()
				emit(topListeners[name] or {})
			end)
		end
	end
	topChipRow = Kit.new("Frame", {
		Name = "StatusChips",
		AnchorPoint = Vector2.new(1, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 32),
		BackgroundTransparency = 1,
		Parent = stripFrame,
	})
	topChipRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fitTopChips()
	end)
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 12),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = topChipRow,
	})
end

local function buildExit()
	exitButton = Kit.textButton("Exit", UiText.exit, 96, 48, P.buttonWarm)
	exitButton.FontFace = Theme.font.display
	exitButton.Visible = false
	exitButton.Parent = root
	InputController.bindButton("Exit", exitButton)
end

local function buildTooltip()
	tooltip = Kit.label({
		Name = "Tooltip",
		AnchorPoint = Vector2.new(0, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = P.panel,
		TextSize = Theme.size.textMin,
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	tooltip:SetAttribute("KitTransient", true)
	Kit.corner(tooltip, UDim.new(0, 8))
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = tooltip })
end

local function buildPanelHost()
	dimGui = screenGui("HudDim", Enum.ScreenInsets.None, 9)
	dimGui.Enabled = false
	local dim = Kit.new("TextButton", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromHex("#0B1220"),
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Parent = dimGui,
	})
	dim.Activated:Connect(function()
		HudController.close()
	end)

	panelGui = screenGui("HudPanel", Enum.ScreenInsets.CoreUISafeInsets, 10)
	panelGui.Enabled = false
	panelRoot, panelScale = scaledRoot(panelGui)
	card = Kit.new("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 400),
		BackgroundColor3 = P.panel,
		Active = true,
		Parent = panelRoot,
	})
	-- the window chrome (Logic/UiSizes, spec rev 53): corner, the title row beside a close button
	-- CLOSE_INSET from the corner, the body PAD in and HEADER down
	local U = UiSizes
	Kit.corner(card, UDim.new(0, U.CORNER))
	Kit.frost(card, P.frost, true)
	cardTitle = Kit.label({
		Name = "Title",
		Position = UDim2.fromOffset(U.PAD, U.CLOSE_INSET),
		Size = UDim2.new(1, -(U.PAD + U.GAP + U.CLOSE + U.CLOSE_INSET), 0, U.CLOSE),
		FontFace = Theme.font.display,
		TextSize = U.TEXT.regular.title,
		Text = "",
		Parent = card,
	})
	local close = Kit.iconButton("Close", U.CLOSE, "Close", P.panelLight)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -U.CLOSE_INSET, 0, U.CLOSE_INSET)
	close.Parent = card
	close.Activated:Connect(function()
		HudController.close()
	end)
	cardBody = Kit.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(U.PAD, U.HEADER),
		Size = UDim2.new(1, -2 * U.PAD, 1, -(U.HEADER + U.PAD)),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = card,
	})
end

-- Panels -------------------------------------------------------------------------------------------

function HudController.registerPanel(name: string, build: PanelBuilder, rectProvider: PanelRectProvider?)
	panels[name] = { build = build, built = false, body = nil, rectProvider = rectProvider }
end

function HudController.refreshPanelLayout()
	if openName then
		layoutCard()
		applyCover()
	end
end

function HudController.isOpen(): string?
	return openName
end

local function firstSelectable(container: Instance): GuiObject?
	for _, d in container:GetDescendants() do
		if d:IsA("GuiButton") and d.Selectable then
			local ancestor: Instance? = d
			while ancestor and ancestor ~= container do
				if ancestor:IsA("GuiObject") and not ancestor.Visible then
					break
				end
				ancestor = ancestor.Parent
			end
			if ancestor == container then
				return d
			end
		end
	end
	return nil
end

local sentPanelOpen = false
local panelReportPending = false
local lastPanelReport = -math.huge
local function reportPanel()
	if panelReportPending then
		return
	end
	panelReportPending = true
	task.delay(math.max(0, 0.26 - (os.clock() - lastPanelReport)), function()
		panelReportPending = false
		local open = openName ~= nil
		if open ~= sentPanelOpen then
			sentPanelOpen = open
			lastPanelReport = os.clock()
			Net.event("PanelState"):FireServer(open)
		end
	end)
end

function HudController.open(name: string, from: GuiObject?)
	-- Codex audit 2026-12-04 #6: no window over a live trace (Logic/FocusGate)
	if not FocusGate.canOpen(mode) then
		return
	end
	-- G2 D3: a display name ("Bestiary") opens its rail key ("Album"); an unknown name opens nothing (it
	-- used to build an empty stub panel)
	local key = HudLayout.panelKey(name, panels, UiText.rail)
	if not key then
		warn(`[Hud] no panel "{name}"`)
		return
	end
	name = key
	if openName == name then
		HudController.close()
		return
	end
	HudController.close()
	local entry = panels[name]
	if not entry then
		return
	end
	if not entry.built then
		local body = Kit.new("ScrollingFrame", {
			Name = name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			ElasticBehavior = Enum.ElasticBehavior.Never,
			Parent = cardBody,
		})
		entry.build(body)
		entry.body = body
		entry.built = true
	end
	for _, other in panels do
		if other.body then
			other.body.Visible = other == entry
		end
	end
	cardTitle.Text = UiText.panel[name] or name
	openName = name
	reportPanel()
	openedFrom = from
	layoutCard()
	placeCentred()
	dimGui.Enabled = true
	panelGui.Enabled = true
	-- after the gui is enabled, so a listener measures a laid-out body
	for _, fn in openListeners do
		task.spawn(fn, name)
	end
	hideTooltip()
	applyCover()
	if GuiService.SelectedObject ~= nil or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = (entry.body and firstSelectable(entry.body)) or card:FindFirstChild("Close") :: any
	end
end

function HudController.close()
	-- overlays outside the panel host close with the panels (onClose): on a panel opening,
	-- Home, Thaw focus, the dim layer and Exit
	for _, fn in closeListeners do
		task.spawn(fn)
	end
	if not openName then
		return
	end
	-- Removing the heading resizes the body. Its size listener can synchronously
	-- attach the Bestiary title again while the outgoing panel still reads as open.
	openName = nil
	HudController.setPanelHeading(nil)
	reportPanel()
	dimGui.Enabled = false
	panelGui.Enabled = false
	placeCentred()
	applyCover()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(panelGui) then
		GuiService.SelectedObject = if openedFrom and openedFrom.Visible then openedFrom else nil
	end
	openedFrom = nil
end

-- Tabs (TTL-01) ------------------------------------------------------------------------------------

-- Called with the panel's name each time a panel opens (after it is built and shown).
function HudController.onOpen(fn: (string) -> ())
	table.insert(openListeners, fn)
end

-- Declares panels shown as tabs of one card (e.g. { "Collection", "Style" }): while one of them is
-- open, the card header shows a 48 px button per panel (UiText.panel) instead of the title; the open
-- one is highlighted, the others open their panel in the same card.
function HudController.setTabs(names: { string })
	for _, name in names do
		tabGroups[name] = names
	end
	HudController.layoutTabs()
end

-- ACH-02: the panel the rail button `name` opens (e.g. the segment of its tab group last used this
-- session); `pick` returns a registered panel name or nil for the button's own panel. Pressing the
-- button while that panel is open closes it, as for any rail panel.
function HudController.setRailTarget(name: string, pick: () -> string?)
	railTargets[name] = pick
end

-- A focused detail page can use the shared title slot without covering Close.
function HudController.setPanelHeading(heading: Frame?)
	if customHeading == heading then
		return
	end
	if customHeading then
		customHeading.Visible = false
	end
	customHeading = heading
	if heading then
		heading.Parent = card
		heading.Position = cardTitle.Position
		heading.Size = cardTitle.Size
		heading.Visible = true
	end
	cardTitle.Visible = heading == nil
	layoutCard()
end

-- NEW belongs to the destination. Opening Items alone does not acknowledge a new beam or title.
local function newTag(button: GuiObject, on: boolean)
	local old = button:FindFirstChild("NewReward")
	if old then
		if not on then
			old:Destroy()
		end
	elseif on then
		local tag = Kit.new("TextLabel", {
			Name = "NewReward",
			FontFace = Theme.font.display,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0, 3),
			Size = UDim2.fromOffset(46, 20),
			BackgroundTransparency = 0,
			BackgroundColor3 = P.coins,
			TextColor3 = P.stroke,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 18,
			Text = "NEW",
			ZIndex = 8,
			Parent = button,
		})
		Kit.corner(tag, UDim.new(0, 7))
	end
end

local function refreshNew()
	if railButtons.Items then
		newTag(railButtons.Items, next(unseen) ~= nil)
	end
	for _, button in tabButtons do
		local panel = button:GetAttribute("Panel")
		local styleNew = panel == "Style" and RewardQueue.styleNew(rewards)
		newTag(button, styleNew or (panel == "Items" and unseen.items == true))
	end
end

function HudController.seenReward(section: string)
	if unseen[section] then
		RewardQueue.seen(rewards, section)
		refreshNew()
	end
end

function HudController.rewardSection(button: GuiObject, section: string)
	setDot(button, unseen[section] == true)
end

function HudController.layoutTabs()
	if not card then
		return
	end
	local group = if openName then tabGroups[openName] else nil
	cardTitle.Visible = group == nil and customHeading == nil
	-- HDL-02: three tabs (Pets | Style | Huddles; Zones | General | Secrets) fit the 320 px phone as tabs as wide as their labels
	-- at 18-22 px (Logic/HuddlesLayout.tabs); two tabs keep TitlesLayout.tabs exactly
	local labels: { string } = {}
	if group then
		for i, name in group do
			labels[i] = UiText.panel[name] or name
		end
	end
	local rects, tabText = HuddlesLayout.tabs(card.Size.X.Offset, labels)
	for i, r in rects do
		local name = (group :: { string })[i]
		local b = tabButtons[i]
		if not b then
			local button = Kit.textButton(`Tab{i}`, "", r.w, r.h, P.panelLight)
			button.FontFace = Theme.font.display
			button.TextSize = TitlesLayout.TAB_TEXT
			button.Parent = card
			button.Activated:Connect(function()
				local target = button:GetAttribute("Panel")
				if type(target) == "string" and target ~= openName then
					HudController.open(target, openedFrom)
				end
			end)
			tabButtons[i] = button
			b = button
		end
		b.Text = UiText.panel[name] or name
		b.TextSize = tabText
		b:SetAttribute("Panel", name)
		b.Position = UDim2.fromOffset(r.x, r.y)
		b.Size = UDim2.fromOffset(r.w, r.h)
		b.BackgroundColor3 = if name == openName then P.button else P.panelLight
		b.Visible = true
	end
	for i = #rects + 1, #tabButtons do
		tabButtons[i].Visible = false
	end
	refreshNew()
end

-- Mode, chips, toasts ------------------------------------------------------------------------------

-- Screen y (px, full-screen space) just under the Coins pill, the Heat counter (rev 91) and the boost
-- row: other top-centre prompts (the FTUE chip) sit below this so they never cover the balance.
function HudController.topBandBottom(): number
	local bottom = 0
	local parts: { GuiObject? } = { coinsPill, heatPill, heartsPill, boostTip }
	-- B68 portrait: the status chips stack under the info band at the right edge
	local st = strip
	if st and st.chipsStack and topChipRow and topChipRow.Visible then
		table.insert(parts, topChipRow)
	end
	if chipsRow and chipsRow.Visible then
		for _, c in chipsRow:GetChildren() do
			if c:IsA("GuiObject") then
				table.insert(parts, c)
			end
		end
	end
	for _, f in parts do
		if f and f.Visible and f.AbsoluteSize.Y > 0 then
			local h = f.AbsoluteSize.Y
			local edge = f.AbsolutePosition.Y + h
			if f == heatPill and heatPop then
				-- the counter's resting bottom: its pop must not move what sits under the band
				edge = f.AbsolutePosition.Y + h / 2 + h / (2 * math.max(heatPop.Scale, 1e-3))
			end
			bottom = math.max(bottom, edge)
		end
	end
	return bottom
end

-- The top band's bottom in logical px (HudLayout units, the reveal card's frame): the Coins pill, the
-- boost row while it shows and the top-centre elements under them (setTopReserve). The reveal card
-- keeps one gap under it (RevealLayout.place, audit B7). nil before the first layout.
function HudController.topBandLogical(): number?
	local l = layout
	if not l then
		return nil
	end
	local bottom = math.max(l.coinsTop + l.coinsHeight, heartBottom)
	local st = stats
	-- rev 91: the Heat counter's line while it shows (the boost line on narrow frames)
	local heat = if st then st.heat else nil
	if heat and heatPill and heatPill.Visible then
		bottom = math.max(bottom, heat.y + heat.h)
	end
	local box = boostBox
	if chipsRow and chipsRow.Visible and box then
		-- B68: the boost row's (phones: the stack's) bounding box as last placed
		bottom = math.max(bottom, box.y + box.h)
	end
	-- spec rev 158: the boost chip's tip while it shows
	local tip = boostTip
	if tip and tip.Visible then
		bottom = math.max(bottom, tip.Position.Y.Offset + tip.AbsoluteSize.Y / l.scale)
	end
	-- B68 portrait: the stacked status chips (in the strip's ScreenGui; screen px to logical)
	local sp = strip
	if sp and sp.chipsStack and topChipRow and topChipRow.Visible and gui then
		local edge = topChipRow.AbsolutePosition.Y + topChipRow.AbsoluteSize.Y - gui.AbsolutePosition.Y
		bottom = math.max(bottom, edge / l.scale)
	end
	return bottom + topReserve / l.scale
end

-- A window placed over the boost row's spot hides the row under `key` while open (audit B7).
function HudController.holdBoostRow(key: string, on: boolean)
	if on then
		boostHolds[key] = true
	else
		boostHolds[key] = nil
	end
	if chipsRow then
		placeCentred()
	end
end

-- A window placed over the toasts' spot holds them under `key` while open (audit B7: the reveal card
-- covered the milestone toast): the shown ones hide, new ones wait (the last three, a repeat replacing
-- its older copy) and show when no window holds them.
function HudController.holdToasts(key: string, on: boolean)
	if on then
		toastHolds[key] = true
	else
		toastHolds[key] = nil
	end
	local held = next(toastHolds) ~= nil
	if toastsFrame then
		toastsFrame.Visible = not held
	end
	if not held and #heldToasts > 0 then
		local list = heldToasts
		heldToasts = {}
		for _, item in list do
			HudController.toast(item.text, item.kind, item.preview)
		end
	end
end

-- Toasts waiting for a window to close (debug and Studio checks).
function HudController.heldToasts(): { string }
	local out = {}
	for _, item in heldToasts do
		table.insert(out, item.text)
	end
	return out
end

-- Spec rev 121: a bottom-centre control under the phone toasts' line (the Thaw focus tool cluster,
-- Logic/PowerLayout.toastFloor) lifts them: they stack up from `y` (logical px in the safe frame)
-- instead; nil puts them back on their line.
function HudController.setToastFloor(y: number?)
	if y == toastFloor then
		return
	end
	toastFloor = y
	placeCentred()
end

-- Space (absolute px) a top-centre element outside this HUD takes right under the band, so toasts
-- stack below it instead of under it. 0 releases it. `key` (JUI-01) lets several elements reserve at
-- once (the FTUE chip, the rare-find banner); the toasts go under all of them.
local topReserves: { [string]: number } = {}
function HudController.setTopReserve(px: number, key: string?)
	px = math.max(0, math.floor(px + 0.5))
	local k = key or "default"
	if (topReserves[k] or 0) == px then
		return
	end
	if px > 0 then
		topReserves[k] = px
	else
		topReserves[k] = nil
	end
	local total = 0
	for _, v in topReserves do
		total += v
	end
	topReserve = total
	placeCentred()
end

-- The reserves of every element but `key` (absolute px): an element placing itself under the others.
function HudController.topReserveExcept(key: string): number
	local total = 0
	for k, v in topReserves do
		if k ~= key then
			total += v
		end
	end
	return total
end

-- Thaw focus (Codex audit 2026-12-04 #6, Logic/FocusGate): Settings hides and no panel
-- opens, so nothing covers the live trace and Exit always leaves the thaw.
function HudController.setMode(m: "idle" | "focus")
	mode = m
	InputController.setFocus(m == "focus")
	exitButton.Visible = m == "focus"
	-- the strip re-lays out for the buttons shown now (focus: Home alone needs no More, audit 05c #7)
	topMenuOpen = false
	if top then
		relayoutTop()
	else
		applyTop()
	end
	if m == "focus" then
		HudController.close()
		hideTooltip()
	end
	applyCover()
	for _, fn in modeListeners do
		task.spawn(fn, m)
	end
end

-- fn(mode) runs whenever setMode switches between "idle" and Thaw "focus" (the Away card hides in focus).
function HudController.onMode(fn: (string) -> ())
	table.insert(modeListeners, fn)
end

-- Another window (the reveal or huddle card) that covers the touch keep boxes holds the controls hidden
-- under its own key and releases it on close; the controls come back when no window holds them.
function HudController.holdTouchControls(key: string, on: boolean)
	touchHold.set(key, on)
end

-- A window placed over the rail (no clear spot on a small phone) hides it under `key` while open.
function HudController.holdRail(key: string, on: boolean)
	if on then
		railHolds[key] = true
	else
		railHolds[key] = nil
	end
	applyCover()
end

-- Debug and Studio checks: the keys holding the touch controls hidden right now.
function HudController.touchHolds(): { string }
	return touchHold.keys()
end

function HudController.mode(): string
	return mode
end

function HudController.onHome(fn: () -> ())
	table.insert(homeListeners, fn)
end

-- Called whenever the HUD closes its panels (see close()).
function HudController.onClose(fn: () -> ())
	table.insert(closeListeners, fn)
end

-- A top-strip button other than Home and Settings (HudLayout.TOP_ORDER; none since spec rev 168).
function HudController.onTopButton(name: string, fn: () -> ())
	local list = topListeners[name]
	if not list then
		list = {}
		topListeners[name] = list
	end
	table.insert(list, fn)
end

-- A small dot on a HUD button's top-right corner (e.g. a claimable VIP reward on Shop). Shape, not colour
-- alone, carries the meaning: the dot is there or not.
function HudController.setBadge(name: string, on: boolean)
	local b = topButtons[name] or railButtons[name]
	if not b then
		return
	end
	setDot(b, on)
	if topButtons[name] then
		applyTop() -- More mirrors a folded button's dot
	end
end

function HudController.badge(name: string): boolean
	local b: TextButton? = topButtons[name] or railButtons[name]
	return if b then b:FindFirstChild("Badge") ~= nil else false
end

function HudController.onExitFocus(fn: () -> ())
	table.insert(exitListeners, fn)
end

-- A view on top of the HUD (the reveal card) gets the Exit press (Q, gamepad B) first: `fn` returns
-- true when it used it, and then focus mode and panels stay as they are.
function HudController.claimExit(fn: () -> boolean)
	table.insert(exitClaims, fn)
end

-- Status chip in the top-bar strip ("coreIce" | "weather"); nil text hides it. `subText` is an
-- optional second line (the weather's effect), dropped when the strip is too narrow for it; `icon`
-- names a Kit icon (default: Crystal for Core Ice, Snow otherwise).
function HudController.chipVisible(id: string): boolean
	local c = topChips[id]
	return if c then c.Visible and topChipRow.Visible else false
end

function HudController.setChip(id: string, text: string?, subText: string?, icon: string?)
	local existing = topChips[id]
	if not text then
		if existing then
			existing:Destroy()
			topChips[id] = nil
			wideRow = nil
			relayoutTop()
		end
		return
	end
	if existing then
		local label = existing:FindFirstChild("Text", true) :: TextLabel?
		if label then
			label.Text = text
		end
		local subLabel = existing:FindFirstChild("Sub", true) :: TextLabel?
		if subLabel and subLabel.Text ~= (subText or "") then
			subLabel.Text = subText or ""
			subLabel.Visible = subText ~= nil and subText ~= ""
			wideRow = nil
			fitTopChips()
		end
		local box = existing:FindFirstChild("Icon") :: Frame?
		if box and icon and box:GetAttribute("IconName") ~= icon then
			box:ClearAllChildren()
			local draw = Kit.icons[icon]
			if draw then
				draw(box, P.frost, P.panelLight)
			end
			box:SetAttribute("IconName", icon)
			relayoutTop()
		end
		return
	end
	local iconName = icon or (if id == "coreIce" then "Crystal" else "Snow")
	local c = chip(id, text, iconName, nil, topChipSize, subText)
	local iconBox = c:FindFirstChild("Icon")
	if iconBox then
		iconBox:SetAttribute("IconName", iconName)
	end
	c.LayoutOrder = if id == "coreIce" then 2 else 1
	c.Parent = topChipRow
	topChips[id] = c
	wideRow = nil
	relayoutTop()
end

-- COR-02 (spec rev 147, §8): a thin upright fill bar at the right end of a status chip (Core Ice: the
-- block's shared melt while it stands; no number). `fill` 0..1; nil removes it. The bar is the chip's
-- last item in its own row layout with a fixed pixel size, so the chip widens by a known amount and
-- the strip re-fits once when the bar appears or goes.
HudController.CHIP_FILL = Vector2.new(6, 26)
function HudController.setChipFill(id: string, fill: number?)
	local c = topChips[id]
	if not c then
		return
	end
	local track = c:FindFirstChild("Fill")
	if fill == nil or fill ~= fill then
		if track then
			track:Destroy()
			wideRow = nil
			fitTopChips()
		end
		return
	end
	if not track then
		local made = Kit.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromOffset(HudController.CHIP_FILL.X, HudController.CHIP_FILL.Y),
			BackgroundColor3 = P.panel,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			LayoutOrder = 3,
			Parent = c,
		})
		Kit.corner(made, UDim.new(0.5, 0))
		local bar = Kit.new("Frame", {
			Name = "Bar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = P.frost,
			BorderSizePixel = 0,
			Parent = made,
		})
		Kit.corner(bar, UDim.new(0.5, 0))
		track = made
		wideRow = nil
		fitTopChips()
	end
	local bar = (track :: Instance):FindFirstChild("Bar")
	if bar and bar:IsA("Frame") then
		bar.Size = UDim2.fromScale(1, math.clamp(fill :: number, 0, 1))
	end
end

-- Spec rev 158: shows the tip ChipTip.step leaves (its text from the chip's `tip`), or hides it.
local function applyTip()
	local tip = boostTip
	if not tip then
		return
	end
	local state = tipState
	local text = if state then boostTips[state.id] else nil
	local more = boostMore
	local onMore = state ~= nil and state.id == MORE_ID and more ~= nil and more.Visible
	if state and (text == nil or (boostChipsById[state.id] == nil and not onMore)) then
		tipState = nil
		text = nil
	end
	tip.Text = text or ""
	placeCentred()
end

-- One tip input (Logic/ChipTip.step): "enter" / "leave", "tap", "select" / "deselect", "tick", "gone".
local function tipEvent(event: string, id: string?)
	local before = tipState
	tipState = ChipTip.step(tipState, event, id, os.clock())
	local now = tipState
	if now and now ~= before and now.via == "tap" then
		-- a tapped tip hides by itself
		tipToken += 1
		local token = tipToken
		task.delay(ChipTip.TAP_SECONDS + 0.05, function()
			if token == tipToken then
				tipEvent("tick", nil)
			end
		end)
	end
	applyTip()
end

-- A boost chip answers the mouse (hover), a touch tap and the gamepad selection with its tip.
local function wireTip(c: Frame, id: string)
	c.Selectable = true
	c.Active = true -- a tap on the chip stays on the HUD (no camera drag or block press under it)
	c.MouseEnter:Connect(function()
		if not isTouch() then
			tipEvent("enter", id)
		end
	end)
	c.MouseLeave:Connect(function()
		tipEvent("leave", id)
	end)
	c.SelectionGained:Connect(function()
		tipEvent("select", id)
	end)
	c.SelectionLost:Connect(function()
		tipEvent("deselect", id)
	end)
	c.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			tipEvent("tap", id)
		end
	end)
end

-- B68 phones: shows the "+N" chip at `at` (logical px; right-aligned in it) for the chips `folded`
-- (their texts make its tip), or hides it.
syncMore = function(at: HudLayout.Rect?, folded: { string }, s: number)
	local more = boostMore
	if not at or #folded == 0 then
		if more then
			more.Visible = false
		end
		boostTips[MORE_ID] = nil
		return
	end
	if not more then
		local h = chipHeight()
		local made = chip("BoostMore", "", "Boost", P.heat, h)
		styleChip(made, h, h < HudLayout.COMPACT_CHIP)
		wireTip(made, MORE_ID)
		made:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)
		made.Parent = chipsRow
		boostMore = made
		more = made
	end
	local m = more :: Frame
	local label = m:FindFirstChild("Text", true) :: TextLabel?
	local text = `+{#folded}`
	if label and label.Text ~= text then
		label.Text = text
	end
	local tipText = table.concat(folded, ", ")
	boostTips[MORE_ID] = tipText
	local state = tipState
	if state and state.id == MORE_ID and boostTip and boostTip.Text ~= tipText then
		boostTip.Text = tipText
	end
	m.Visible = true
	m.Position = UDim2.fromOffset(at.x + at.w - m.AbsoluteSize.X / s, at.y)
end

-- G2 judge 2026-12-10 (D2, image 27): a hover tip or rail tooltip stayed on screen after the pointer had
-- left (MouseLeave missed: a fast move, or the chips re-laid out under a still pointer). While one shows
-- from the mouse, every mouse move re-checks what the pointer is over (Logic/ChipTip.pointer); a
-- gamepad-selected or tapped tip stays as it is.
local function pointerOver(obj: GuiObject, p: Vector2): boolean
	local a, size = obj.AbsolutePosition, obj.AbsoluteSize
	return obj.Visible and ChipTip.over(p.X, p.Y, a.X, a.Y, size.X, size.Y)
end

local function checkPointer()
	local state = tipState
	local hoverTip = state ~= nil and state.via == "hover"
	local rail = tooltipHover
	if not hoverTip and rail == nil then
		return
	end
	-- GetMouseLocation counts the top bar inset; AbsolutePosition does not
	local p = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	if rail and not (tooltip.Visible and pointerOver(rail, p)) then
		hideTooltip()
	end
	if hoverTip then
		local over: string? = nil
		for id, c in boostChipsById do
			if c and pointerOver(c, p) then
				over = id
				break
			end
		end
		local more = boostMore
		if not over and more and pointerOver(more, p) then
			over = MORE_ID
		end
		local after = ChipTip.pointer(state, over)
		if after ~= state then
			tipState = after
			applyTip()
		end
	end
end

-- Boost chips under the Coins pill: list of { id, text, tip? } (ShopLogic.boostChips). Spec rev 158: a
-- chip stays the same frame while its text ticks (its hover, tap or selection keeps its tip); a chip that
-- goes takes its tip with it.
function HudController.setBoostChips(list: { { id: string, text: string, tip: string? } })
	local keep: { [string]: boolean } = {}
	for i, item in list do
		keep[item.id] = true
		local c: Frame? = boostChipsById[item.id]
		if c and c.Parent == chipsRow then
			local lines = c:FindFirstChild("Lines")
			local label = if lines then lines:FindFirstChild("Text") else nil
			if label and label:IsA("TextLabel") and label.Text ~= item.text then
				label.Text = item.text
			end
		else
			-- spec rev 91: a boost icon; the flame marks the Heat counter (the player's Heat)
			local made = chip(item.id, item.text, "Boost", P.heat, chipHeight())
			local h = chipHeight()
			styleChip(made, h, h < HudLayout.COMPACT_CHIP)
			wireTip(made, item.id)
			-- B68: each chip is placed by placeCentred, which re-runs when its width changes (a timer tick)
			made:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)
			made.Parent = chipsRow
			boostChipsById[item.id] = made
			c = made
		end
		local frame = c :: Frame
		frame.LayoutOrder = i
		boostTips[item.id] = item.tip
	end
	for id, c in boostChipsById do
		if not keep[id] then
			boostChipsById[id] = nil
			boostTips[id] = nil
			tipState = ChipTip.step(tipState, "gone", id, os.clock())
			if c then
				c:Destroy()
			end
		end
	end
	for _, c in chipsRow:GetChildren() do
		if c:IsA("Frame") and c ~= boostMore and boostChipsById[c.Name] ~= c then
			c:Destroy()
		end
	end
	applyTip()
end

-- Spec rev 158 (Studio checks): a tip input as the chip would send it ("enter", "tap", "select", ...),
-- then the tip shown: its chip id, cause, text and logical rect (nil fields when none shows).
function HudController.boostTipEvent(event: string?, id: string?): { [string]: any }
	if event then
		tipEvent(event, id)
	end
	local state = tipState
	local l = layout
	local s = if l then l.scale else 1
	local tip = boostTip
	return {
		id = if state then state.id else nil,
		via = if state then state.via else nil,
		text = if tip then tip.Text else nil,
		visible = if tip then tip.Visible else false,
		x = if tip then tip.Position.X.Offset else nil,
		y = if tip then tip.Position.Y.Offset else nil,
		w = if tip then tip.AbsoluteSize.X / s else nil,
		h = if tip then tip.AbsoluteSize.Y / s else nil,
	}
end

-- A toast: a badge ("!" refused, "i" info, "+" good: kind never by colour alone) and one line.
local function drawToast(
	text: string,
	kind: ("info" | "good" | "bad")?,
	icon: string?,
	preview: ((ViewportFrame) -> ())?
): Frame?
	if next(toastHolds) ~= nil then
		for i = #heldToasts, 1, -1 do
			if heldToasts[i].text == text then
				table.remove(heldToasts, i)
			end
		end
		table.insert(heldToasts, { text = text, kind = kind, preview = preview })
		while #heldToasts > 3 do
			table.remove(heldToasts, 1)
		end
		return nil
	end
	local l = layout
	-- one toast at a time on phones (bottom centre, between the touch controls), up to three elsewhere
	local maxCount = if l and l.compact then 1 else 3
	-- a repeated message replaces its older copy, and fading toasts give up their slot at once
	for _, c in toastsFrame:GetChildren() do
		if c:IsA("Frame") and (c:GetAttribute("Fading") or c:GetAttribute("ToastText") == text) then
			c:Destroy()
		end
	end
	local existing: { Frame } = {}
	for _, c in toastsFrame:GetChildren() do
		if c:IsA("Frame") then
			table.insert(existing, c)
		end
	end
	while #existing >= maxCount do
		local oldest = table.remove(existing, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	local color = if kind == "bad" then P.bad elseif kind == "good" then P.good else P.frost
	local mark = if kind == "bad" then "!" elseif kind == "good" then "+" else "i"
	local size = textSize()
	local t = Kit.new("Frame", {
		Name = "Toast",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		-- off screen until placeCentred places it: its size is known only after the first layout
		-- pass, and at (0, 0) it flashed in the top-left corner for a frame (owner 2026-12-04)
		Position = UDim2.fromOffset(-10000, -10000),
		BackgroundColor3 = P.panelLight,
		Parent = toastsFrame,
	})
	t:SetAttribute("KitTransient", true)
	t:SetAttribute("ToastText", text)
	Kit.corner(t, UDim.new(0, 12))
	Kit.frost(t, color)
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		Parent = t,
	})
	Kit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = t,
	})
	local badge = Kit.new("TextLabel", {
		Name = "Badge",
		Size = UDim2.fromOffset(size + 6, size + 6),
		BackgroundColor3 = color,
		FontFace = Theme.font.display,
		TextSize = size,
		TextColor3 = P.stroke,
		Text = mark,
		LayoutOrder = 1,
		Parent = t,
	})
	Kit.corner(badge, UDim.new(0.5, 0))
	if icon and Kit.icons[icon] then
		badge.Text = ""
		badge.BackgroundColor3 = P.panel
		local box = Kit.new("Frame", {
			Name = "RewardIcon",
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 1, -4),
			BackgroundTransparency = 1,
			Parent = badge,
		})
		Kit.icons[icon](box, P.coins, P.panel)
	end
	local iconSize = size + 6
	if preview then
		badge.Visible = false
		iconSize = if l and l.compact then 44 else 60
		local vp: ViewportFrame = Kit.new("ViewportFrame", {
			Name = "Preview",
			LayoutOrder = 1,
			Size = UDim2.fromOffset(iconSize, iconSize),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(190, 196, 210),
			LightColor = Color3.new(1, 1, 1),
			Parent = t,
		})
		preview(vp)
	end
	local label = Kit.label({
		Name = "Text",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		TextSize = size,
		TextWrapped = true,
		Text = text,
		LayoutOrder = 2,
		Parent = t,
	})
	local maxText = (l and l.toastMaxWidth or 400) - iconSize - 30
	Kit.new("UISizeConstraint", { MaxSize = Vector2.new(maxText, math.huge), Parent = label })
	t:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCentred)
	t.Destroying:Connect(function()
		task.defer(placeCentred)
	end)
	task.delay(3, function()
		if t.Parent then
			t:SetAttribute("Fading", true)
			local info = TweenInfo.new(0.4)
			for _, d in t:GetDescendants() do
				if d:IsA("UIStroke") then
					TweenService:Create(d, info, { Transparency = 1 }):Play()
				elseif d:IsA("TextLabel") then
					TweenService:Create(d, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
				elseif d:IsA("ViewportFrame") then
					TweenService:Create(d, info, { ImageTransparency = 1 }):Play()
				elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
					TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play()
				end
			end
			TweenService:Create(t, info, { BackgroundTransparency = 1 }):Play()
			task.wait(0.45)
			t:Destroy()
		end
	end)
	return t
end

function HudController.toast(text: string, kind: ("info" | "good" | "bad")?, preview: ((ViewportFrame) -> ())?)
	drawToast(text, kind, nil, preview)
end

local function rewardBlocked(): boolean
	return next(toastHolds) ~= nil or openName ~= nil or HudController.mode() == "focus"
end

-- Never evict a warning for a reward. Retry if an urgent message or a reveal interrupted it.
function HudController.reward(text: string, icon: string, section: string?)
	RewardQueue.push(rewards, text, icon, section)
	if section then
		refreshNew()
	end
	if showingReward then
		return
	end
	showingReward = true
	task.defer(function()
		local deadline = os.clock() + JoinRules.TIMEOUT + JoinRules.FADE
		while not player:GetAttribute(JoinRules.LIFTED_ATTRIBUTE) and os.clock() < deadline do
			task.wait(0.15)
		end
		while #rewards.pending > 0 do
			if rewardBlocked() or toastsFrame:FindFirstChild("Toast") then
				task.wait(0.15)
				continue
			end
			local notice = rewards.pending[1]
			local frame = drawToast(notice.text, "good", notice.icon)
			if frame then
				local start = os.clock()
				while frame.Parent and not rewardBlocked() do
					if RewardQueue.finish(rewards, notice, os.clock() - start) then
						break
					end
					task.wait(0.1)
				end
				if frame.Parent and rewardBlocked() then
					frame:Destroy()
				end
			end
		end
		showingReward = false
	end)
end

-- Gamepad: move the selection onto the rail's first button (Menu action: M / ButtonY), or off the HUD
-- again. Rev 120 (PAD-02): `onlyOpen` (the D-pad and L1 / R1 in idle, PadHintsController) never takes
-- it off; a selection on the top strip counts as on the HUD; a hidden rail is never selected.
function HudController.selectRail(onlyOpen: boolean?)
	if openName then
		return
	end
	local selected = GuiService.SelectedObject
	if selected and (selected:IsDescendantOf(gui) or selected:IsDescendantOf(top)) then
		if not onlyOpen then
			GuiService.SelectedObject = nil
		end
	elseif mode == "idle" and railFrame.Visible then
		GuiService.SelectedObject = railButtons[UiText.RAIL_ORDER[1]]
	end
end

-- Rev 120 (PAD-02): whether `obj` is a HUD button (the rail or the top strip), for the Exit glyph and
-- the B press that takes the selection off the HUD.
function HudController.onHud(obj: Instance?): boolean
	return obj ~= nil and (obj:IsDescendantOf(gui) or obj:IsDescendantOf(top))
end

-- Rev 120 (PAD-02): the panel card's Close button (the B glyph sits in its corner while a panel is open).
function HudController.cardClose(): GuiButton?
	return if card then card:FindFirstChild("Close") :: GuiButton? else nil
end

-- Absolute GUI coordinates. A visible control wins input over the ice
-- beneath it, including a button in the expanded top strip.
function HudController.coversGuideTap(point: Vector2): boolean
	local function covers(button: GuiButton): boolean
		if not button.Visible or not button.Active then
			return false
		end
		local delta, size = point - button.AbsolutePosition, button.AbsoluteSize
		return delta.X >= 0 and delta.Y >= 0 and delta.X < size.X and delta.Y < size.Y
	end
	if gui.Enabled and railFrame.Visible then
		for _, button in railButtons do
			if covers(button) then
				return true
			end
		end
	end
	if top.Enabled then
		for _, button in topButtons do
			if covers(button) then
				return true
			end
		end
		local more = moreButton
		if more and covers(more) then
			return true
		end
	end
	return false
end

-- Read-only view for checks: every HUD button by name.
function HudController.buttons(): { [string]: GuiButton }
	local out: { [string]: GuiButton } = table.clone(railButtons) :: any
	for name, b in topButtons do
		out[name] = b
	end
	out.Exit = exitButton
	if moreButton then
		out.More = moreButton
	end
	return out
end

-- Spec rev 131 (JOIN-01): whether the HUD is laid out for the real frame (the safe frame measured and
-- the top strip on Roblox's real top bar, JoinRules.stripReal) and the seconds since either frame last
-- changed size. The client bootstrap's join readiness waits for JoinRules.hudSettled on these.
function HudController.layoutState(): (boolean, number)
	return layout ~= nil and stripReal, os.clock() - resizedAt
end

function HudController.currentLayout(): HudLayout.Layout?
	return layout
end

-- Lifecycle ----------------------------------------------------------------------------------------

-- The pill shows once a real number is known (JoinRules.coinsKnown; spec rev 131).
local function updateCoins()
	local coins = ProfileController.state.coins
	if JoinRules.coinsKnown(coins) then
		local first = coinsLabel.Text == ""
		coinsLabel.Text = Format.coins(coins)
		if first then
			placeCentred() -- Later snapshots must respect panel coverage, even when the amount stays the same.
		end
	end
end

-- spec rev 91: the Heat counter follows the snapshot's `heat` (the server's Heat, HeatLogic.fromState,
-- the number the block badges compare with); a rise gets a short, calm pop (no toast; none with
-- Reduced Motion).
local function updateHeat()
	local first = heatShown == nil
	local value, text, pop = HeatLogic.hudStep(heatShown, ProfileController.state)
	heatShown = value
	heatLabel.Text = text
	if first then
		placeCentred() -- the counter shows once it has a number
	end
	if pop and not GuiService.ReducedMotionEnabled then
		heatPop.Scale = 1
		local info = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
		TweenService:Create(heatPop, info, { Scale = 1.08 }):Play()
	end
end

function HudController.init()
	initAt = os.clock()
	resizedAt = initAt
	gui = screenGui("Hud", Enum.ScreenInsets.CoreUISafeInsets, 5)
	root, rootScale = scaledRoot(gui)
	top = screenGui("HudTop", Enum.ScreenInsets.TopbarSafeInsets, 5)
	buildRail()
	heartsPill = HeartHud.mount(root, player)
	heartsPill:GetPropertyChangedSignal("Visible"):Connect(placeCentred)
	buildCoins()
	buildExit()
	buildTooltip()
	buildTop()
	buildPanelHost()

	-- the top strip's overflow column (portrait) follows the main layout, so both re-run together
	local function relayoutAll()
		relayout()
		relayoutTop()
	end
	-- a frame-size change restarts the settle clock the join cover waits on (layoutState)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(relayoutAll)
	top:GetPropertyChangedSignal("AbsolutePosition"):Connect(relayoutAll)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		resizedAt = os.clock()
		relayoutAll()
	end)
	top:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		resizedAt = os.clock()
		-- B68 portrait: the strip's width sets how many of its buttons top the rail (HudLayout.leadCount)
		relayoutAll()
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			checkPointer()
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(relayoutAll)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(relayoutAll)
	GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(relayoutAll)
	relayoutAll()
	-- the panels survive a respawn (ResetOnSpawn off); the new character's controls get the state that
	-- matches what is open: hidden under an open window, on with none
	player.CharacterAdded:Connect(function()
		task.defer(touchHold.sync)
	end)

	InputController.on("Exit", function()
		for _, claim in exitClaims do
			if claim() then
				return
			end
		end
		-- closes the open panel, or with none open an overlay (onClose listeners); in Thaw focus
		-- (where no panel opens) Exit always leaves the thaw too (Logic/FocusGate, audit #6)
		HudController.close()
		if FocusGate.exit(mode) == "leave" then
			emit(exitListeners)
		end
	end)
	InputController.on("Menu", HudController.selectRail)

	-- Studio-only hook for the device checks (execute_luau runs in another Lua state, so it drives
	-- the HUD through a BindableFunction instead of requiring this module a second time).
	if RunService:IsStudio() then
		local qa = Instance.new("BindableFunction")
		qa.Name = "HudQA"
		qa.OnInvoke = function(cmd: string, a: any, b: any, c: any, d: any): any
			if cmd == "mode" then
				HudController.setMode(a)
			elseif cmd == "chip" then
				HudController.setChip(a, b, c, d)
			elseif cmd == "boosts" then
				HudController.setBoostChips(a)
			elseif cmd == "tip" then
				return HudController.boostTipEvent(a, b) -- spec rev 158: the boost chip tip
			elseif cmd == "toast" then
				HudController.toast(a, b)
			elseif cmd == "open" then
				HudController.open(a)
			elseif cmd == "close" then
				HudController.close()
			elseif cmd == "badge" then
				return HudController.badge(a)
			elseif cmd == "top" then
				local s = strip
				return s
					and {
						buttons = s.buttons,
						chipsLeft = s.chipsLeft,
						chipsRight = s.chipsRight,
						chipsShown = s.chipsShown,
						chipHeight = s.chipHeight,
						fits = s.fits,
						more = s.more,
						folded = s.folded,
						menuOpen = topMenuOpen,
					}
			elseif cmd == "layout" then
				local l = layout
				return l and { scale = l.scale, rows = l.railRows, cols = l.railCols, button = l.button }
			elseif cmd == "join" then
				-- spec rev 131 (docs/notes/JOIN-LOADING.md): what the join readiness sees
				local real, since = HudController.layoutState()
				local inset = GuiService.TopbarInset
				return {
					real = real,
					since = since,
					strip = { top.AbsoluteSize.X, top.AbsoluteSize.Y },
					offsetY = (gui.AbsolutePosition - top.AbsolutePosition).Y,
					frame = { gui.AbsoluteSize.X, gui.AbsoluteSize.Y },
					topbarInset = { inset.Width, inset.Height },
					stripShown = stripFrame.Visible,
					coins = if coinsPill.Visible then coinsLabel.Text else nil,
				}
			elseif cmd == "heat" then
				-- spec rev 91: the Heat counter as drawn (Studio device checks)
				local st = stats
				return {
					text = heatLabel.Text,
					visible = heatPill.Visible,
					line = if st then st.heatLine else nil,
					rect = if st then st.heat else nil,
					coins = if st then st.coins else nil,
				}
			elseif cmd == "touch" then
				return {
					enabled = GuiService.TouchControlsEnabled,
					holds = touchHold.keys(),
					rail = railFrame.Visible,
					open = openName,
				}
			end
			return true
		end
		qa.Parent = gui
	end

	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		-- spec rev 160: a quiet refusal (Guard.tellQuiet: a TraceBegin's `face`, `cooldown`...) only ends the
		-- unconfirmed Thaw focus (BeamController); no toast
		if kind == "reject" and type(payload) == "table" and payload.quiet ~= true then
			local reason = payload.reason
			-- ICE-06 (R5, spec rev 138): a thaw refused because another player holds the block shows on
			-- the block (its name ring pulses, BeamController.refuseReserved), not as a toast
			if reason == "reserved" and (payload.remote == "TraceBegin" or payload.remote == "TraceUpdate") then
				return
			end
			local texts = if payload.remote == "PetFollow"
				then UiText.followReason
				elseif payload.remote == "HuddleFollow" then UiText.huddleReason -- rev 60 (R37)
				elseif payload.remote == "HuddleBase" then UiText.huddleBaseReason -- rev 129 (Put on base)
				else UiText.reason
			local text = if type(reason) == "string"
				then (if payload.remote == "VoucherAction" then VouchersLayout.reason(reason) else texts[reason])
				else nil
			-- spec rev 166 (SAFE-05): a kill switch names the mechanic where the remote tells it
			if reason == "paused" and type(payload.remote) == "string" and payload.remote ~= "VoucherAction" then
				text = UiText.paused.remote[payload.remote] or UiText.reason.paused
			end
			HudController.toast(text or UiText.reason.default, "bad")
		elseif kind == "paused" and type(payload) == "table" and payload.what == "income" then
			-- spec rev 166 (SAFE-05): once per pause, when a Coin reward was withheld
			HudController.toast(UiText.paused.income, "info")
		end
	end)
end

function HudController.start(_snapshot: { [string]: any })
	updateCoins()
	updateHeat()
	ProfileController.onChanged(function(what)
		if what == "state" then
			updateCoins()
			updateHeat()
		end
	end)
end

return HudController
