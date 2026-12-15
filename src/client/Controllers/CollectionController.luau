--!strict
-- Pets panel (GAME_SPEC §8 Screens, R7, R9, R10, PET-01, PET-02, EXH-01), opened from the rail's Pets
-- button (HudController panel "Collection"). Rects come from the pure Logic/CollectionLayout (one
-- grid, one 12 px gap; tests/PetsPanel.spec pins it on the HUD device frames), the detail lines from
-- Logic/PetInfo. Owner review 2026-12-04: "the button layout here is skewed", "I can't see the stats
-- of caught pets".
-- Spec rev 152 (owner 2026-12-08: "the interface is beautiful, keep it and its style, but now it is
-- overloaded, everything is in a heap"; docs/notes/PETS-PANEL-DECLUTTER.md): the same look, fewer things
-- at once, grouped by what they act on.
-- * Top row: the Following strip's tiles, and Show best (EXH-01, ExhibitAction "auto";
--   Trades first once a trade is saved) right-aligned beside them; in release mode Keep best, Select
--   all, Cancel and Release N take their place. Where they do not fit there, they join the toolbar.
-- * Direct Sort control, Filter button (rarity, zone, variant and type),
--   one removable chip per active filter, the pet count ("85 / 500 pets") at
--   the right end. No count line: the strip's tiles show the follow slots, the base its own slots.
-- * A scrolling grid of smaller cards (3 columns at 1080p): 3D icon in the rarity rim, name, income/s
--   and the stars badge; one corner control at the top right: the follow toggle, lit while following,
--   the on-show mark while on the base, a dark paw only under the pointer (always on touch). Lock and
--   the Spark grade show on cards in release mode only, where they help pick; the detail shows both.
-- * Detail of the chosen pet: a side pane on wide bodies (desktop, tablet), a page with Back on
--   phones. The model turns slowly; name (a plain pencil beside it renames), rarity and Spark chips,
--   the variant chip only for a special variant, stars (no animal-size chip, rev 152); own income and the
--   income on show with bonuses, zone and date caught, evolve progress and state; then the place row
--   (rev 60, R40: Follow, Base, Store; the pet's current place highlighted and inert, the row disabled
--   for a pet offered in a trade; Follow sends PetFollow(uid, true), Base ExhibitAction "place" on the
--   slot ExhibitLogic.showTarget picks, Store PetFollow(uid, false) or ExhibitAction "remove") and
--   under it Lock, Evolve (a confirm step naming the result, then the exact three uids
--   PetLogic.evolvePicks proposed) and
--   Release (multi-select, protected pets dimmed with the reason, a confirm step that warns about Epic
--   and rarer pets and, QLT-02, Spark S and S+).
-- * Quick follow (rev 126, §8; owner 2026-12-06: "I have to scroll a long time to find the pets to
--   unfollow, to follow new ones"; decisions in Logic/QuickFollow): the Following strip pinned at the
--   top of the body (CollectionLayout.strip), one tile per owned follow slot with the follower's 3D icon
--   (tap = PetFollow(uid, false)) or a plain "+" for an empty slot; a follow toggle on every card
--   (paw follows or unfollows, pedestal stores from base; a pet in a trade is refused; shown while it
--   carries a state); with every slot taken: one slot swaps at once, more open swap mode (the
--   tiles pulse, a tile sends PetFollow(new, true, tile), anything else cancels). The strip's tiles
--   are the first selectable row. Following and base placement never change the grid order.
-- * Spark (QLT-02, §8): the grade plate at each card's top right in release mode (CollectionLayout.cardCorners), the
--   "Spark B" chip and the "Spark  B, +7% income" line in the detail; release mode's Keep best step
--   (K 1 / 3 / 6, up to a rarity, the S / S+ tick; PetLogic.keepBest) picks the pets beyond the K best
--   of each pet and variant, and Release N still asks to confirm.
-- * Builds (spec rev 133, FOL-06; owner 2026-12-08: "quick builds for the pets that follow you and the
--   ones on the base"; rules in Logic/LoadoutLogic): the Builds tab opens a panel
--   with three Follow and three Base cards. Inspecting a portrait never applies its build.
--   Apply, Save and Clear use PetLoadout. After Apply
--   the status line says which build is on and how many of its pets were left out.
-- The client only sends intent (PetAction, PetFollow, ExhibitAction, PetLoadout); every change shows when the
-- server's sync arrives. 3D icons exist only for cards near the visible window, plus the one turning preview.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Net = require(ReplicatedStorage.Shared.Net)
local CollectionLayout = require(ReplicatedStorage.Shared.Logic.CollectionLayout)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local PetSort = require(ReplicatedStorage.Shared.Logic.PetSort)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PetInfo = require(ReplicatedStorage.Shared.Logic.PetInfo)
local PetLogic = require(ReplicatedStorage.Shared.Logic.PetLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local LoadoutLogic = require(ReplicatedStorage.Shared.Logic.LoadoutLogic)
local QuickFollow = require(ReplicatedStorage.Shared.Logic.QuickFollow)
local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local PetLook = require(ReplicatedStorage.Shared.Logic.PetLook)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local SparkView = require(ReplicatedStorage.Shared.Logic.SparkView)
local Theme = require(ReplicatedStorage.Shared.Theme)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local PetTypes = require(ReplicatedStorage.Shared.Config.PetTypes)
local Kit = require(script.Parent.Parent.UI.Kit)
local BuildPreview = require(script.Parent.Parent.UI.BuildPreview)
local PrivateCard = require(script.Parent.Parent.UI.PrivateCard)
local EffectsPanel = require(script.Parent.Parent.UI.PetEffectsPanel)
local RosterEffects = require(ReplicatedStorage.Shared.Logic.RosterEffects)
local RenameStep = require(script.Parent.Parent.UI.RenameStep)
local PetDisplay = require(ReplicatedStorage.Shared.PetDisplay)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)
local TradeController = require(script.Parent.TradeController) -- TRD-01 hook: the Trades button

local CollectionController = {}
CollectionController.order = 30

local P = Theme.palette
local T = UiText.collection
local TX = UiText.exhibit
local PANEL = "Collection"

local GAP = CollectionLayout.GAP
local BUTTON = CollectionLayout.BUTTON
local ART_H = CollectionLayout.CARD_ART
local CARD_LINE = CollectionLayout.CARD_LINE
local STAT_FONT = Enum.Font.BuilderSansBold -- Theme.font.bodyBold (chips, stat lines) for GetTextSize
local TITLE_FONT = Enum.Font.FredokaOne -- Theme.font.display (the pet name)
local STATUS_SECONDS = 3
local RELEASE_TIMEOUT = 4
local LOAD_MARGIN = 1.5 -- windows above / below the visible one whose cards get a 3D icon
local UNLOAD_MARGIN = 4 -- icons farther than this many windows away are dropped
local CONFIRM_ARM = 0.35 -- s: the confirm buttons ignore taps this soon after opening (double taps)
local TURN_SPEED = 0.45 -- rad/s: the detail model's idle turn (as the Bestiary preview)
local EVOLVE_FILL = Color3.fromHex("#287B69") -- keep the rarity rim and the selection outline

type Card = {
	id: string,
	button: TextButton,
	rim: UIStroke,
	art: Frame,
	viewport: ViewportFrame?,
	twinkle: Frame?, -- CNT-02: the variant twinkle beside the viewport, in `art` (PetDisplay.twinkleBeside)
	nameLabel: TextLabel, -- rev 50: the nickname, else the species
	income: TextLabel,
	variantLabel: TextLabel,
	badges: Frame,
	starsText: TextLabel?, -- the stars badge's count, made the first time the pet has 2+ stars
	lockBadge: Frame, -- spec rev 152: release mode only
	plate: SparkBadge.Badge, -- QLT-02: the Spark grade at the card's top right; spec rev 152: release mode only
	check: Frame,
	dim: Frame,
	-- rev 126: the follow toggle (a 48 px touch area, the 32 px plate with a paw; lit while following,
	-- replacing the follower badge); spec rev 152: at the card's top right, the pedestal while on show
	-- (the on-show badge is gone), the dark paw at rest only without a mouse or under the pointer
	toggle: TextButton,
	togglePlate: Frame,
	toggleRim: UIStroke,
	togglePaw: Frame,
	toggleShow: Frame,
	state: string, -- the toggle's state: "follow", "swap", "trade", "show" or "" (none: hidden at rest)
	-- PET-03: the form its parts are laid out for: "row" (52 px row card), "column" (136 px card) or ""
	-- (not yet); a change drops the 3D icon so loadVisible frames it for the new box
	kind: string,
}

-- Rev 126: one Following strip tile (CollectionLayout.strip): the follower's 3D icon, or a "+" for an
-- empty owned slot; `glow` and the rim pulse in swap mode.
type Tile = {
	button: TextButton,
	rim: UIStroke,
	art: Frame,
	glow: Frame,
	plus: Frame,
	dim: Frame,
	viewport: ViewportFrame?,
	twinkle: Frame?,
	key: string, -- the shown pet and look ("" for none): the icon is rebuilt only when it changes
	id: string?,
}

type StatRow = { frame: Frame, label: TextLabel, value: TextLabel }

-- The panel's state (`st`) and its UI parts (`ui`) are fields of two tables, not module locals: Luau
-- allows 200 locals in one function, the module's main chunk counts every top-level local, and past the
-- limit the module does not compile, which stops the whole client (2026-12-08: "Out of local registers",
-- no HUD in Studio; tools/compile-check.luau now gates every file).
local st = {
	privateHeight = 0,
	cards = {} :: { [string]: Card },
	mode = "single" :: "single" | "multi",
	focusId = nil :: string?,
	pendingFocus = nil :: string?, -- the evolved pet: focused once its record arrives
	padFocus = false, -- a gamepad confirmed the evolution: its selection follows the result
	selected = {} :: { [string]: boolean },
	rarityFilter = nil :: string?,
	zoneFilter = nil :: string?,
	variantFilter = nil :: string?,
	typeFilter = nil :: string?,
	waitingSince = nil :: number?,
	confirmKind = "release" :: "release" | "evolve",
	evolveIds = nil :: { string }?,
	confirmAt = 0,
	dirty = true,
	loadQueued = false,
	statusStamp = 0,
	statusOn = false, -- B68 D11: the status line shows (the card scroller ends above it)
	detailBoxH = 0, -- B68 D1: the detail box's height (logical px) as last laid out
	wide = true, -- side pane (desktop, tablet); false: the detail is a page with Back (phones)
	pageOpen = false, -- narrow: the detail page is showing
	layoutKey = "",
	cellW = CollectionLayout.CELL_W,
	-- PET-03 (spec rev 171): row cards (landscape phones, the 320 px portrait phone), the Filter as a
	-- square on the strip's row and the pet count as the Filter popover's first line
	rowCards = false,
	filterBeside = false,
	popCount = false,
	statusList = { x = 0, y = 0, w = 0, h = 0 } :: CollectionLayout.Rect, -- under the cards
	statusPage = { x = 0, y = 0, w = 0, h = 0 } :: CollectionLayout.Rect, -- above the page's actions
	detailForm = nil :: CollectionLayout.Detail?, -- the detail's parts for the current size
	form = nil :: CollectionLayout.Form?, -- pane (and its card columns) or page, per body size
	formKey = "",
	reference = nil :: CollectionLayout.Reference?, -- PetInfo.reference(), built once
	shownRows = {} :: { StatRow }, -- the chosen pet's stat lines, in order
	shownLead = 0,
	detailId = nil :: string?,
	expanded = false,
	-- nested scrolling (Studio QA 2026-12-05: the mouse wheel over the stat lines scrolled the page): the
	-- page scrolls by wheel only while the pointer is not over stat lines that can scroll themselves
	detailScrolls = false,
	overInfo = false,
	built = false, -- the UI is built (on the first open)
	sortMode = PetSort.DEFAULT,
	-- the Keep best step (R26, R7): K per pet and variant, the highest rarity it picks, the S / S+ tick
	keepK = SparkDisplay.KEEP_DEFAULT,
	keepRarity = SparkDisplay.KEEP_RARITY,
	keepTop = false,
	renameId = nil :: string?, -- the pet the rename step is for
	focusSpark = nil :: number?, -- the chosen pet's grade (the Spark chip's text and mark)
	-- spec rev 152 (docs/notes/PETS-PANEL-DECLUTTER.md): the card under the pointer (its follow toggle
	-- shows), the Filter popover, the top row's actions beside the strip's tiles, and the Filter
	-- button's rect in body px (the popover's anchor)
	hoverId = nil :: string?,
	filterOpen = false,
	actionsBeside = false,
	toolsPinned = false,
	filterAnchor = { x = 0, y = 0, w = 0, h = 0 } :: CollectionLayout.Rect,
	bodyW = 0,
	bodyH = 0,
	swapId = nil :: string?, -- swap mode: the pet waiting for a follow slot (the tiles pulse)
	buildsAt = 0, -- os.clock() the Builds step opened: its buttons ignore taps for CONFIRM_ARM (a double tap)
}

-- the turning detail model
local preview = {
	vp = nil :: ViewportFrame?,
	twinkle = nil :: Frame?, -- CNT-02: beside the viewport, in previewHolder (PetDisplay.twinkleBeside)
	model = nil :: Model?,
	key = "",
	yaw = 0,
	center = Vector3.zero,
	pivot0 = CFrame.identity,
}

-- UI (built on the first open)
type Ui = {
	host: ScrollingFrame, -- the panel body the host gives
	probe: Frame, -- 100 x 100 logical px: AbsoluteSize / 100 = the panel's UI scale
	-- spec rev 152: the toolbar (Filter, the filter chips, the count; the actions where the top row has
	-- no room for them), fixed under the strip (wide) or scrolling with the cards (narrow)
	tools: Frame,
	filterButton: TextButton,
	filterPad: UIPadding, -- PET-03: the word's room (none on the strip row's square)
	filterMark: Frame, -- the drawn three-line mark: before the word, or centred in the square
	filterChips: { TextButton }, -- rarity, zone, variant, type, sort. Tap to clear.
	popover: Frame, -- the Filter popover: the rarity and zone buttons
	popoverCount: TextLabel, -- PET-03: the pet count atop them where the Filter sits on the strip row
	popoverCatcher: TextButton, -- a tap outside the popover closes it
	scroller: ScrollingFrame,
	grid: Frame,
	gridLayout: UIGridLayout,
	placePrivate: PrivateCard.Place,
	emptyLabel: TextLabel,
	countLabel: TextLabel, -- "85 / 500 pets" at the toolbar's right end (single mode)
	rarityButton: TextButton, -- in the popover
	zoneButton: TextButton,
	variantButton: TextButton,
	typeButton: TextButton,
	sortButton: TextButton, -- directly accessible in the strip or toolbar
	bestButton: TextButton, -- EXH-01: the strongest pets on show
	-- TRD-01 hook (rev 96): opens the trade history (TradeController.openHistory); single mode, shown once
	-- the player has a saved trade (an empty history needs no button)
	tradesButton: TextButton,
	selectAllButton: TextButton, -- release mode
	keepBestButton: TextButton, -- release mode (QLT-02): opens the Keep best step
	-- the Keep best step (R26, R7)
	keepStep: ScrollingFrame, -- scrolls only on a body too short and too narrow
	keepTitle: TextLabel,
	keepButtons: { TextButton }, -- Keep 1, 3, 6
	keepRarityButton: TextButton,
	keepTopButton: TextButton,
	keepTopCheck: Frame,
	keepPreview: TextLabel,
	keepCancel: TextButton,
	keepSelect: TextButton,
	cancelButton: TextButton,
	releaseSelButton: TextButton,
	detail: ScrollingFrame, -- scrolls on a short page (CollectionLayout.detail canvas)
	backButton: TextButton,
	titleLabel: TextLabel,
	renameButton: TextButton, -- rev 50: the pencil at the name (CollectionLayout.detail)
	renameStep: RenameStep.Step, -- rev 50: the name box, Cancel and Save over the body
	chips: Frame,
	speciesChip: TextLabel, -- rev 50: a nicknamed pet's species, the first chip
	rarityChip: TextLabel,
	variantChip: TextLabel,
	starsChip: TextLabel,
	sparkChip: SparkBadge.Badge, -- QLT-02: "Spark B" on the neutral grade plate
	info: ScrollingFrame,
	moreButton: TextButton,
	actionJump: TextButton,
	statRows: { [string]: StatRow },
	hintLabel: TextLabel,
	detailButtons: { TextButton }, -- Follow, Base, Store (the place row), Lock, Evolve, Release
	placeMarks: { [TextButton]: UIStroke }, -- the outline of the current place's button
	enabled: { [TextButton]: boolean },
	confirm: Frame,
	confirmTitle: TextLabel,
	confirmBody: TextLabel,
	confirmPrecious: TextLabel,
	confirmKeep: TextButton,
	confirmYes: TextButton,
	statusPlate: Frame,
	statusLabel: TextLabel,
	-- rev 126 quick follow: the Following strip and swap mode
	strip: Frame,
	tiles: { Tile }, -- PlaceLogic.MAX_SLOTS tiles, the owned ones shown
	catcher: TextButton, -- swap mode: a tap anywhere but the strip cancels it
	-- spec rev 133 (FOL-06) Builds: the dedicated tab, its parts per kind (1 Follow,
	-- 2 Base) and build (1..3)
	buildsStep: ScrollingFrame, -- scrolls only on a body too short and too narrow
	buildLabels: { TextLabel },
	buildCards: { { BuildPreview.Card } },
	resizeBuilds: () -> (),
	buildSets: { { TextButton } },
	buildSaves: { { TextButton } },
	buildClears: { { TextButton } },
	buildMarks: { [TextButton]: UIStroke }, -- the outline of the build in place now
}
local ui: Ui = {
	filterChips = {},
	keepButtons = {},
	statRows = {},
	detailButtons = {},
	placeMarks = {},
	enabled = {},
	tiles = {},
	buildLabels = {},
	buildCards = {},
	buildSets = {},
	buildSaves = {},
	buildClears = {},
	buildMarks = {},
} :: any -- the instances are set by build (the first open)
local previewHolder: Frame = nil :: any -- the detail model's frame (a local: tests/Cnt02.spec reads its twinkle call)
local PLACE_FOLLOW, PLACE_BASE, PLACE_STORE, ACT_LOCK, ACT_EVOLVE, ACT_RELEASE = 1, 2, 3, 4, 5, 6
local SWAP_PULSE = 1.25 -- Hz: the tiles' pulse in swap mode (a steady gold rim with Reduced Motion)

local function isOpen(): boolean
	return HudController.isOpen() == PANEL
end

-- Rev 50: pet uid -> the server-filtered nickname (the only nickname text this panel shows).
local function names(): { [string]: string }
	return ProfileController.names
end

local function pets(): { [string]: any }
	return ProfileController.pets
end

-- Rev 60: the pets offered in the player's open trade (the synced `tradeLocked` list).
local function tradeSet(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local list = ProfileController.state.tradeLocked
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" then
				set[id] = true
			end
		end
	end
	return set
end

local function guards(): PetLogic.Guards
	return PetLogic.guards(ProfileController.state, tradeSet())
end

-- Rev 60 (R40): the follow slots owned (1..5).
local function followSlots(): number
	return PlaceLogic.slots(ProfileController.state.followSlots)
end

-- Rev 126: the quick follow decisions' view of the synced state (Logic/QuickFollow).
local function stripCtx(): QuickFollow.Ctx
	local list = ProfileController.state.followers
	local followers: { string } = {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" then
				table.insert(followers, id)
			end
		end
	end
	return {
		followers = followers,
		slots = followSlots(),
		trade = tradeSet(),
		owned = function(id: string): boolean
			return pets()[id] ~= nil
		end,
	}
end

-- Exhibit view from the synced state (EXH-01): the slot map and the active slot count.
local function exhibitMap(): ExhibitLogic.Exhibit
	local e = ProfileController.state.exhibit
	return if type(e) == "table" then e else {}
end

local function activeSlots(): number
	local n = ProfileController.state.slots
	return if type(n) == "number" and n == n then n else 0
end

-- The builds' view of the synced state (Logic/LoadoutLogic reads a profile-shaped table).
local function buildView(): { [string]: any }
	local state = ProfileController.state
	return {
		pets = pets(),
		followers = state.followers,
		followSlots = state.followSlots,
		exhibit = exhibitMap(),
		loadouts = state.loadouts,
	}
end

local function incomeOf(rec: any): number
	local sp = PetsConfig.byId[rec.sp]
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

local function cardIncomeText(rec: any): string
	return if EconomyLogic.earnsPetIncome(rec.sp)
		then string.format(T.cardIncome, ExhibitLogic.incomeText(incomeOf(rec)))
		else T.noIncome
end

local function rarityOf(rec: any): Rarities.Rarity
	local sp = PetsConfig.byId[rec.sp]
	return (sp and Rarities.byId[sp.rarity]) or Rarities.list[1]
end

local function selectedIds(): { string }
	local ids = {}
	for id in st.selected do
		table.insert(ids, id)
	end
	PetLogic.sortIds(pets(), ids)
	return ids
end

local function selectedCount(): number
	local n = 0
	for _ in st.selected do
		n += 1
	end
	return n
end

local function status(text: string)
	if not st.built then
		return
	end
	ui.statusLabel.Text = text
	-- B68 D11: the card scroller makes room for it (CollectionLayout.panel `status`; the next refresh)
	st.statusOn = true
	st.dirty = true
	st.statusStamp += 1
	local mine = st.statusStamp
	task.delay(STATUS_SECONDS, function()
		if st.statusStamp == mine then
			ui.statusPlate.Visible = false
			st.statusOn = false
			st.dirty = true
		end
	end)
end

local function place(gui: GuiObject, r: CollectionLayout.Rect)
	gui.Position = UDim2.fromOffset(r.x, r.y)
	gui.Size = UDim2.fromOffset(r.w, r.h)
end

-- The date a pet was caught, in the player's time zone ("Dec 4, 2026").
local function dateText(at: number): string
	local ok, text = pcall(function()
		return DateTime.fromUnixTimestamp(math.floor(at)):FormatLocalTime("ll", "en-us")
	end)
	return if ok and type(text) == "string" then text else T.none
end

-- Small icons drawn from frames (no images, no glyphs), in Scale units of their box.
local function shape(
	parent: Instance,
	cx: number,
	cy: number,
	w: number,
	h: number,
	color: Color3,
	radius: number?,
	rot: number?
): Frame
	local f = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(cx, cy),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Rotation = rot or 0,
		Parent = parent,
	})
	if radius then
		Kit.corner(f, UDim.new(radius, 0))
	end
	return f
end

local ICONS: { [string]: (box: Frame, fg: Color3, bg: Color3) -> () } = {
	Lock = function(box, fg, _bg)
		local shackle = shape(box, 0.5, 0.36, 0.5, 0.56, fg, 0.5)
		shackle.BackgroundTransparency = 1
		Kit.new("UIStroke", { Color = fg, Thickness = 2, Parent = shackle })
		shape(box, 0.5, 0.68, 0.74, 0.5, fg, 0.18)
	end,
	Show = function(box, fg, _bg) -- exhibit pedestal
		shape(box, 0.5, 0.22, 0.84, 0.16, fg, 0.3)
		shape(box, 0.5, 0.5, 0.46, 0.44, fg)
		shape(box, 0.5, 0.82, 0.94, 0.2, fg, 0.3)
	end,
	Follow = function(box, fg, bg)
		Kit.icons.Collection(box, fg, bg)
	end,
	Check = function(box, fg, _bg)
		shape(box, 0.36, 0.58, 0.38, 0.16, fg, 0.5, 45)
		shape(box, 0.6, 0.48, 0.62, 0.16, fg, 0.5, -50)
	end,
	Star = function(box, fg, bg) -- four-point star: the star badge's look (Shared/PetDisplay, CNT-02)
		PetDisplay.drawStar(box, fg, bg)
	end,
}

local function badge(parent: Instance, name: string, icon: string, color: Color3, size: number, order: number): Frame
	local plate = Kit.new("Frame", {
		Name = name,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		LayoutOrder = order,
		Visible = false,
		Parent = parent,
	})
	Kit.corner(plate, UDim.new(0.3, 0))
	Kit.new("UIStroke", { Color = P.stroke, Thickness = 1.5, Parent = plate })
	local box = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.74, 0.74),
		BackgroundTransparency = 1,
		Parent = plate,
	})
	ICONS[icon](box, P.text, color)
	return plate
end

local function setEnabled(button: TextButton, on: boolean, color: Color3?)
	ui.enabled[button] = on
	button.BackgroundColor3 = if on then color or P.button else P.buttonDisabled
end

-- Filters --------------------------------------------------------------------------------------------

local function passes(rec: any): boolean
	local sp = PetsConfig.byId[rec.sp]
	if st.rarityFilter and not (sp and sp.rarity == st.rarityFilter) then
		return false
	end
	if st.zoneFilter and not (sp and sp.biome == st.zoneFilter) then
		return false
	end
	return PetSort.matches(rec, st.variantFilter, st.typeFilter)
end

local function shownIds(placement: PetLogic.Guards?): { string }
	local ids = {}
	for id, rec in pets() do
		if passes(rec) then
			table.insert(ids, id)
		end
	end
	if not placement and (st.sortMode == "follow" or st.sortMode == "base") then
		placement = guards()
	end
	PetSort.sort(pets(), ids, st.sortMode, incomeOf, placement)
	return ids
end

-- Next value in `options` after `current` (nil = all), skipping values no pet has.
local function cycle(current: string?, options: { string }, present: { [string]: boolean }): string?
	local start = if current then (table.find(options, current) or 0) else 0
	for i = start + 1, #options do
		if present[options[i]] then
			return options[i]
		end
	end
	return nil
end

local function zoneName(id: string?): string?
	for _, b in Biomes.list do
		if b.id == id then
			return b.name
		end
	end
	return nil
end

-- A sort gets its own removable chip so returning to the default view takes one tap.
local function activeChips(): { { chip: TextButton, text: string } }
	local out = {}
	local function add(index: number, text: string?)
		if text then
			table.insert(out, { chip = ui.filterChips[index], text = text })
		end
	end
	if st.sortMode ~= "off" then
		add(5, (string.gsub(T.sortBy[st.sortMode], "\n", " ")))
	end
	local rarity = st.rarityFilter and Rarities.byId[st.rarityFilter]
	add(1, if rarity then rarity.name else nil)
	add(2, zoneName(st.zoneFilter))
	add(3, st.variantFilter and T.variants[st.variantFilter])
	add(4, st.typeFilter)
	return out
end

local function refreshFilters()
	local rarity = st.rarityFilter and Rarities.byId[st.rarityFilter]
	ui.rarityButton.Text = if rarity then rarity.name else T.allRarities
	ui.rarityButton.TextColor3 = if rarity then rarity.color else P.text
	ui.zoneButton.Text = zoneName(st.zoneFilter) or T.allZones
	ui.variantButton.Text = if st.variantFilter then T.variants[st.variantFilter] else T.allVariants
	ui.typeButton.Text = st.typeFilter or T.allTypes
	ui.sortButton.Text = T.sortBy[st.sortMode]
	ui.sortButton.BackgroundColor3 = if st.sortMode == "off" then P.panel else P.button
	for _, c in ui.filterChips do
		c.Visible = false
	end
	ui.filterChips[1].TextColor3 = ui.rarityButton.TextColor3
	for _, a in activeChips() do
		a.chip.Text = a.text
		a.chip.Visible = true
	end
end

local function refiltered()
	if st.built then
		local id = st.focusId
		if id and pets()[id] and not passes(pets()[id]) then
			st.focusId = nil
		end
		ui.scroller.CanvasPosition = Vector2.zero
		CollectionController.refresh()
	end
end

function CollectionController.cycleSort()
	st.sortMode = PetSort.next(st.sortMode)
	refiltered()
end

function CollectionController.cycleRarity()
	local present: { [string]: boolean } = {}
	for _, rec in pets() do
		present[rarityOf(rec).id] = true
	end
	local options = {}
	for _, r in Rarities.list do
		table.insert(options, r.id)
	end
	st.rarityFilter = cycle(st.rarityFilter, options, present)
	refiltered()
end

function CollectionController.cycleZone()
	local present: { [string]: boolean } = {}
	for _, rec in pets() do
		local sp = PetsConfig.byId[rec.sp]
		if sp then
			present[sp.biome] = true
		end
	end
	local options = {}
	for _, b in Biomes.list do
		table.insert(options, b.id)
	end
	st.zoneFilter = cycle(st.zoneFilter, options, present)
	refiltered()
end

function CollectionController.cycleVariant()
	local present: { [string]: boolean } = {}
	local options = {}
	for _, rec in pets() do
		present[PetLook.variantOf(rec.va)] = true
	end
	for _, v in Variants.list do
		table.insert(options, v.id)
	end
	st.variantFilter = cycle(st.variantFilter, options, present)
	refiltered()
end

function CollectionController.cycleType()
	local present: { [string]: boolean } = {}
	for _, rec in pets() do
		for _, tag in ipairs(PetTypes.bySpecies[rec.sp] or {}) do
			present[tag] = true
		end
	end
	st.typeFilter = cycle(st.typeFilter, PetTypes.list, present)
	refiltered()
end

function CollectionController.clearFilter(k: number)
	if k == 1 then
		st.rarityFilter = nil
	elseif k == 2 then
		st.zoneFilter = nil
	elseif k == 3 then
		st.variantFilter = nil
	elseif k == 4 then
		st.typeFilter = nil
	elseif k == 5 then
		st.sortMode = "off"
	end
	if GuiService.SelectedObject == ui.filterChips[k] then
		GuiService.SelectedObject = ui.filterButton -- the chip hides
	end
	refiltered()
end

-- Cards ----------------------------------------------------------------------------------------------

local function makeCard(id: string, rec: any): Card
	local rarity = rarityOf(rec)
	local sp = PetsConfig.byId[rec.sp]
	local rimColor = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color
	local button = Kit.new("TextButton", {
		Name = "Card",
		BackgroundColor3 = P.panelLight,
		AutoButtonColor = false,
		Text = "",
		Selectable = true,
		Parent = ui.grid,
	})
	button:SetAttribute("PetId", id)
	Kit.corner(button)
	Kit.frost(button, rimColor, true)
	local rim = button:FindFirstChildOfClass("UIStroke") :: UIStroke
	rim.Thickness = 3
	Kit.press(button)
	local art = Kit.new("Frame", {
		Name = "Art",
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, ART_H),
		BackgroundTransparency = 1,
		Parent = button,
	})
	local nameLabel = Kit.label({
		Name = "PetName",
		Position = UDim2.fromOffset(8, ART_H + 4),
		Size = UDim2.new(1, -16, 0, CARD_LINE),
		TextSize = Theme.size.textMin,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false, -- may be a nickname (rev 50)
		Text = if sp then sp.name else rec.sp,
		Parent = button,
	})
	-- spec rev 152: no rarity line (the rim carries the rarity colour; the detail names it)
	local variantLabel = Kit.label({
		Name = "Variant",
		TextSize = Theme.size.textMin,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = button,
	})
	local income = Kit.label({
		Name = "Income",
		Position = UDim2.fromOffset(8, ART_H + 4 + 2 * CARD_LINE),
		Size = UDim2.new(1, -16, 0, CARD_LINE),
		TextSize = Theme.size.textMin,
		TextColor3 = P.coins,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = cardIncomeText(rec),
		Parent = button,
	})
	-- the state badges and the Spark plate are placed by CollectionLayout.cardCorners (updateCard)
	local badges = Kit.new("Frame", {
		Name = "Badges",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = button,
	})
	local plate = SparkBadge.new({
		name = "Spark",
		height = CollectionLayout.PLATE_H,
		textSize = Theme.size.textMin,
		parent = button,
		zIndex = 6,
	})
	local dim = Kit.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromHex("#0B1220"),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 5,
		Parent = button,
	})
	Kit.corner(dim)
	local check = badge(button, "Check", "Check", P.good, CollectionLayout.CHECK, 0)
	check.ZIndex = 7
	-- rev 126: the follow toggle; spec rev 152: at the card's top right (CollectionLayout.cardCorners)
	local toggle = Kit.new("TextButton", {
		Name = "FollowToggle",
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = true,
		ZIndex = 8,
		Parent = button,
	})
	local togglePlate = Kit.new("Frame", {
		Name = "Plate",
		Size = UDim2.fromOffset(CollectionLayout.TOGGLE, CollectionLayout.TOGGLE),
		BackgroundColor3 = P.panel,
		ZIndex = 8,
		Parent = toggle,
	})
	Kit.corner(togglePlate, UDim.new(0.5, 0))
	local toggleRim = Kit.new("UIStroke", {
		Color = P.frost,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = togglePlate,
	}) :: UIStroke
	local togglePaw = Kit.new("Frame", {
		Name = "Paw",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		BackgroundTransparency = 1,
		ZIndex = 9,
		Parent = togglePlate,
	})
	ICONS.Follow(togglePaw, P.frost, P.panel)
	-- spec rev 152: the on-show mark (the card's on-show badge is gone)
	local toggleShow = Kit.new("Frame", {
		Name = "OnShow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 9,
		Parent = togglePlate,
	})
	ICONS.Show(toggleShow, P.text, P.button)
	Kit.press(toggle)
	toggle.Activated:Connect(function()
		CollectionController.tapFollow(id)
	end)
	local card: Card = {
		id = id,
		button = button,
		rim = rim,
		art = art,
		viewport = nil,
		twinkle = nil,
		nameLabel = nameLabel,
		income = income,
		variantLabel = variantLabel,
		badges = badges,
		starsText = nil,
		lockBadge = badge(badges, "Locked", "Lock", P.heat, 24, 1),
		plate = plate,
		check = check,
		dim = dim,
		toggle = toggle,
		togglePlate = togglePlate,
		toggleRim = toggleRim,
		togglePaw = togglePaw,
		toggleShow = toggleShow,
		state = "",
		kind = "",
	}
	button.Activated:Connect(function()
		CollectionController.tap(id)
	end)
	-- spec rev 152: the follow toggle shows under the pointer (and the gamepad's selection)
	for _, gui in { button, toggle } :: { GuiObject } do
		gui.MouseEnter:Connect(function()
			st.hoverId = id
			CollectionController.syncToggle(id)
		end)
		gui.MouseLeave:Connect(function()
			if st.hoverId == id then
				st.hoverId = nil
			end
			CollectionController.syncToggle(id)
		end)
		gui.SelectionGained:Connect(function()
			CollectionController.syncToggle(id)
		end)
		gui.SelectionLost:Connect(function()
			CollectionController.syncToggle(id)
		end)
	end
	return card
end

-- Spec rev 152: whether a card's follow toggle shows: always while it carries a state (following,
-- waiting in swap mode, in a trade, on show) and without a mouse (touch, gamepad: nothing hovers);
-- else only while the pointer or the gamepad's selection is on the card.
function CollectionController.syncToggle(id: string)
	local card = st.cards[id]
	if not card then
		return
	end
	local sel = GuiService.SelectedObject
	card.togglePlate.Visible = card.state ~= ""
		or st.hoverId == id
		or sel == card.button
		or sel == card.toggle
		or UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse
end

-- Stars badge (PET-02; CNT-02 look: Shared/PetDisplay.starBadge, the same plate as every view): a
-- Show the star count from two stars, or at any rank with a ready evolution.
local function starsBadge(card: Card): TextLabel
	local b = PetDisplay.starBadge(card.badges, 24, Theme.size.textMin, "Stars")
	b.frame.LayoutOrder = 0
	b.frame.Visible = true
	card.starsText = b.count
	return b.count
end

local function updateCard(card: Card, rec: any, g: PetLogic.Guards, ready: boolean)
	local block = PetLogic.releaseBlock(rec, card.id, g)
	card.button.BackgroundColor3 = if ready then EVOLVE_FILL else P.panelLight
	card.button:SetAttribute("EvolveReady", ready)
	local stars = if type(rec.stars) == "number" then rec.stars else 1
	if ready or stars >= 2 or card.starsText then
		local count = card.starsText or starsBadge(card)
		count.Text = if ready then `{stars}+` else tostring(stars)
		local plate = count.Parent :: Frame
		local digits = math.ceil(Theme.size.textMin * 0.6) * (if ready then 2 else 1)
		plate.Size = UDim2.fromOffset(PetLook.starWidth(24, digits), 24)
		plate.Visible = ready or stars >= 2
	end
	-- spec rev 152 (owner: "overloaded"): the lock and the Spark grade show on cards in release mode
	-- only, where they help pick (the detail shows both always); the grade then holds the top right
	local multi = st.mode == "multi"
	card.lockBadge.Visible = rec.fz == true or (multi and rec.lk == true)
	local plateW = SparkBadge.set(card.plate, if multi then rec.sk else nil)
	local shown: { Frame } = {}
	local starsPlate = if card.starsText then card.starsText.Parent :: Frame else nil
	for _, b in { starsPlate, card.lockBadge } :: { Frame? } do
		if b and b.Visible then
			table.insert(shown, b)
		end
	end
	-- PET-03 (spec rev 171): a row card (CollectionLayout.rowCard: the icon at the left, the name over
	-- income/s, the toggle or the grade at the right end) or a 136 px card (cardCorners); a change of
	-- form drops the 3D icon, framed for the old box (loadVisible makes it again)
	local kind = if st.rowCards then "row" else "column"
	if card.kind ~= kind then
		card.kind = kind
		if card.viewport then
			card.viewport:Destroy()
			card.viewport = nil
		end
		if card.twinkle then
			card.twinkle:Destroy()
			card.twinkle = nil
		end
	end
	local variant = PetLook.variantOf(rec.va)
	local lookVariant = Variants.byId[variant]
	local variantName = T.variants[variant]
	card.variantLabel.TextColor3 = lookVariant.highlight or lookVariant.swatch or P.textMuted
	card.variantLabel.Text = variantName
	local t, ti
	if st.rowCards then
		local R = CollectionLayout.rowCard(
			st.cellW,
			plateW,
			if starsPlate and starsPlate.Visible then starsPlate.Size.X.Offset else 0,
			card.lockBadge.Visible,
			multi
		)
		place(card.art, R.art)
		place(card.nameLabel, R.name)
		local line = R.income
		-- Keep the income readable when the release controls also occupy this row.
		local short = line.w < 140
		local variantW = if short then 28 else 72
		if short then
			card.variantLabel.Text = string.sub(variantName, 1, 2)
		end
		card.variantLabel.Position = UDim2.fromOffset(line.x, line.y)
		card.variantLabel.Size = UDim2.fromOffset(variantW, line.h)
		card.income.Position = UDim2.fromOffset(line.x + variantW + 4, line.y)
		card.income.Size = UDim2.fromOffset(math.max(0, line.w - variantW - 4), line.h)
		card.plate.frame.Position = UDim2.fromOffset(R.plate.x, R.plate.y)
		card.lockBadge.Size = UDim2.fromOffset(CollectionLayout.ROW_LOCK, CollectionLayout.ROW_LOCK)
		if R.stars and starsPlate then
			starsPlate.Position = UDim2.fromOffset(R.stars.x, R.stars.y)
		end
		if R.lock then
			card.lockBadge.Position = UDim2.fromOffset(R.lock.x, R.lock.y)
		end
		card.check.Position = UDim2.fromOffset(R.check.x, R.check.y)
		t, ti = R.toggle, R.toggleIcon
	else
		card.art.Position = UDim2.fromOffset(6, 4)
		card.art.Size = UDim2.new(1, -12, 0, ART_H)
		card.nameLabel.Position = UDim2.fromOffset(8, ART_H + 4)
		card.nameLabel.Size = UDim2.new(1, -16, 0, CARD_LINE)
		card.variantLabel.Position = UDim2.fromOffset(8, ART_H + 4 + CARD_LINE)
		card.variantLabel.Size = UDim2.new(1, -16, 0, CARD_LINE)
		card.income.Position = UDim2.fromOffset(8, ART_H + 4 + 2 * CARD_LINE)
		card.income.Size = UDim2.new(1, -16, 0, CARD_LINE)
		card.lockBadge.Size = UDim2.fromOffset(CollectionLayout.BADGE_H, CollectionLayout.BADGE_H)
		local widths = {}
		for i, b in shown do
			widths[i] = b.Size.X.Offset
		end
		local corners = CollectionLayout.cardCorners(st.cellW, ART_H, plateW, widths, multi)
		card.plate.frame.Position = UDim2.fromOffset(corners.plate.x, corners.plate.y)
		for i, b in shown do
			b.Position = UDim2.fromOffset(corners.badges[i].x, corners.badges[i].y)
		end
		card.check.Position = UDim2.fromOffset(corners.check.x, corners.check.y)
		t, ti = corners.toggle, corners.toggleIcon
	end
	-- rev 126: the follow toggle (normal mode only; the grade takes its corner in release mode): lit
	-- green while following (the card's "Following" mark), gold while it waits in swap mode, grey for a
	-- pet in a trade, the pedestal on blue while on show (spec rev 152), else a dark plate with an ice
	-- rim that shows only under the pointer (syncToggle)
	card.toggle.Position = UDim2.fromOffset(t.x, t.y)
	card.toggle.Size = UDim2.fromOffset(t.w, t.h)
	card.togglePlate.Position = UDim2.fromOffset(ti.x - t.x, ti.y - t.y)
	card.toggle.Visible = not multi
	local following = g.followers[card.id] == true
	local offered = g.trade ~= nil and g.trade[card.id] == true
	local fill, fg, state = P.panel, P.frost, ""
	if st.swapId == card.id then
		fill, fg, state = P.coins, P.stroke, "swap"
	elseif offered then
		fill, fg, state = P.buttonDisabled, P.textMuted, "trade"
	elseif following then
		fill, fg, state = P.good, P.text, "follow"
	elseif g.exhibit[card.id] == true then
		fill, fg, state = P.button, P.text, "show"
	end
	card.state = state
	card.togglePlate.BackgroundColor3 = fill
	card.toggleRim.Color = if state == "follow" or state == "swap" or state == "show" then P.stroke else fg
	card.togglePaw.Visible = state ~= "show"
	card.toggleShow.Visible = state == "show"
	for _, part in card.togglePaw:GetChildren() do
		if part:IsA("Frame") then
			part.BackgroundColor3 = fg
		end
	end
	card.toggle:SetAttribute("Following", following)
	card.toggle:SetAttribute("State", state)
	CollectionController.syncToggle(card.id)
	card.income.Text = cardIncomeText(rec)
	local sp = PetsConfig.byId[rec.sp]
	card.nameLabel.Text = PetNameLogic.title(names()[card.id], if sp then sp.name else tostring(rec.sp))
	local marked = if st.mode == "multi" then st.selected[card.id] == true else st.focusId == card.id
	card.check.Visible = st.mode == "multi" and st.selected[card.id] == true
	card.dim.Visible = st.mode == "multi" and block ~= nil
	local rarity = rarityOf(rec)
	card.rim.Color = if marked
		then Theme.ICE_WHITE
		elseif rarity.id == "divine" then Rarities.DIVINE_RIM
		else rarity.color
	card.rim.Thickness = if marked then 4 else 3
end

-- Builds 3D icons for cards near the visible window and drops the far ones (memory on phones).
local function loadVisible()
	st.loadQueued = false
	if not st.built or not isOpen() or not ui.scroller.Visible then
		return
	end
	local top = ui.scroller.AbsolutePosition.Y
	local window = math.max(1, ui.scroller.AbsoluteWindowSize.Y)
	for id, card in st.cards do
		local b = card.button
		local y = b.AbsolutePosition.Y - top
		local near = b.Visible and y > -window * LOAD_MARGIN and y < window * (1 + LOAD_MARGIN)
		local far = not b.Visible or y < -window * UNLOAD_MARGIN or y > window * (1 + UNLOAD_MARGIN)
		if near and not card.viewport then
			local rec = pets()[id]
			local look = rec and PetLook.describe(rec, "card") -- CNT-02: the shared variant look
			-- PET-03: a row card's icon is square
			local vp = look and PetDisplay.viewport(look, if st.rowCards then 1 else (st.cellW - 12) / ART_H)
			if vp and look then
				vp.Size = UDim2.fromScale(1, 1)
				vp.Parent = card.art
				card.viewport = vp
				card.twinkle = PetDisplay.twinkleBeside(card.art, vp, look)
			end
		elseif far and card.viewport then
			card.viewport:Destroy()
			card.viewport = nil
			if card.twinkle then
				card.twinkle:Destroy()
				card.twinkle = nil
			end
		end
	end
end

local function queueLoad()
	if not st.loadQueued then
		st.loadQueued = true
		task.defer(loadVisible)
	end
end

-- Layout ---------------------------------------------------------------------------------------------

local function uiScale(): number
	local s = if ui.probe then ui.probe.AbsoluteSize.X / 100 else 1
	return if s > 0 then s else 1
end

-- The (width, height) of `text` wrapped at `width`: the chips / stat lines' font, or the pet name's
-- at `titleSize` (logical px: the panel's UIScale scales the drawn text and the frames alike).
local function measure(text: string, width: number, titleSize: number?): (number, number)
	local size = TextService:GetTextSize(
		text,
		titleSize or Theme.size.textMin,
		if titleSize then TITLE_FONT else STAT_FONT,
		Vector2.new(math.max(1, width), 100000)
	)
	return size.X, size.Y
end

-- The page's own scrolling: off while the pointer is over stat lines that can scroll (they get the
-- wheel), else as the layout needs (a short page scrolls).
local function syncDetailScroll()
	if not ui.detail or not ui.info then
		return
	end
	local inner = st.overInfo and ui.info.AbsoluteCanvasSize.Y > ui.info.AbsoluteWindowSize.Y + 1
	ui.detail.ScrollingEnabled = st.detailScrolls and not inner
end

-- Name, chips and stat lines from measured text (CollectionLayout.stats), re-run on every resize and
-- text change. Owner playtest 2026-12-04 (screenshot, Mossbun in the desktop pane): the chips wrapped
-- into a column beside the model (UIListLayout, AutomaticSize) and the third one, "Small animal", ran
-- below the model over the Size value, because the lines started at a fixed y under the model. Now the
-- lines start under the model or the chips, whichever is lower, and every height is set here.
local function layoutStats()
	local D = st.detailForm
	if not D then
		return
	end
	-- the chips in the order PetInfo.reference measures them: rarity, Spark, variant, stars (spec rev
	-- 152: no animal-size chip)
	local shownChips: { GuiObject } = {}
	local texts: { string } = {}
	local extra: { number } = {}
	local function addChip(gui: GuiObject, text: string, more: number)
		if gui.Visible then
			table.insert(shownChips, gui)
			table.insert(texts, text)
			table.insert(extra, more)
		end
	end
	addChip(ui.speciesChip, ui.speciesChip.Text, 0) -- rev 50: only for a nicknamed pet
	addChip(ui.rarityChip, ui.rarityChip.Text, 0)
	addChip(ui.sparkChip.frame, SparkView.chip(st.focusSpark), PetInfo.sparkChipExtra(st.focusSpark))
	addChip(ui.variantChip, ui.variantChip.Text, 0)
	addChip(ui.starsChip, ui.starsChip.Text, PetLook.starChipExtra())
	local values: { string } = {}
	for i, row in st.shownRows do
		row.frame.Visible = D.form ~= "row" or st.expanded or i <= st.shownLead
		if row.frame.Visible then
			values[i] = row.value.Text
		end
	end
	local S =
		CollectionLayout.stats(D, ui.titleLabel.Text, texts, values, measure, extra, st.shownLead, true, st.detailBoxH)
	place(ui.titleLabel, S.title)
	place(ui.renameButton, S.rename) -- in the pane one gap after the name's text
	-- the name wraps only where every word fits (at spaces, never inside a word: QA 2026-12-04
	-- "Elderbar / k Bear"); else one line ending in an ellipsis (TextTruncate, set at build)
	ui.titleLabel.TextSize = S.titleSize
	ui.titleLabel.TextWrapped = S.titleWrapped
	place(ui.info, S.info)
	ui.chips.Parent = if S.chipsInInfo then ui.info else ui.detail
	place(ui.chips, S.chipsBox)
	for i, c in shownChips do
		place(c, S.chips[i])
		if c == ui.sparkChip.frame then
			SparkBadge.fit(ui.sparkChip, S.chips[i].w) -- centred in the measured chip, cut if clamped
		end
	end
	for i, row in st.shownRows do
		if not row.frame.Visible then
			continue
		end
		local l, v = S.labels[i], S.values[i]
		row.frame.Position = UDim2.fromOffset(l.x, v.y)
		row.frame.Size = UDim2.fromOffset(v.x + v.w - l.x, v.h)
		local inset = if row.frame.Name == "bonus" then 10 else 0
		row.label.Position = UDim2.fromOffset(inset, 0)
		row.label.Size = UDim2.fromOffset(l.w - inset, l.h)
		row.value.Position = UDim2.fromOffset(v.x - l.x, 0)
		row.value.Size = UDim2.fromOffset(v.w, v.h)
	end
	ui.info.CanvasSize = UDim2.fromOffset(0, S.canvas)
	-- B68 D1: a landscape phone's page shows every line, the actions under them, and scrolls as one
	-- (CollectionLayout.unfold; any other detail comes back as laid out). Re-run on every text change,
	-- so the actions always follow the lines as they are now.
	local U, info = CollectionLayout.unfold(D, S)
	place(ui.info, info)
	for i, b in ui.detailButtons do
		place(b, U.actions[i])
	end
	-- A changed lock state can wrap the evolve explanation. Preserve the
	-- bottom row when it was already in view, including after a server sync.
	local oldEnd = ui.detail.CanvasSize.Y.Offset - st.detailBoxH
	local pinned = U.paired and oldEnd > 0 and ui.detail.CanvasPosition.Y >= oldEnd - 1
	ui.detail.CanvasSize = UDim2.fromOffset(0, U.canvas)
	if pinned and math.abs(U.canvas - st.detailBoxH - oldEnd) > 0.5 then
		ui.detail.CanvasPosition = Vector2.new(0, U.canvas - st.detailBoxH)
	end
	st.detailScrolls = U.canvas > st.detailBoxH + 0.5
	local inset = if U.paired then ui.detail.Position.Y.Offset else 0
	local modelBox, jump, details = CollectionLayout.actionJump(U, st.detailBoxH, inset)
	local more = details or S.more
	ui.moreButton.Parent = if details then ui.detail else ui.info
	ui.moreButton.Visible = more ~= nil and ui.info.Visible
	if more then
		place(ui.moreButton, more)
		ui.moreButton.Text = if st.expanded then T.lessStats else T.moreStats
	end
	place(previewHolder, modelBox)
	ui.actionJump.Visible = jump ~= nil and ui.info.Visible
	if jump then
		place(ui.actionJump, jump)
	end
	if not U.paired then
		local y = math.min(U.actions[1].y, st.detailBoxH) - GAP - BUTTON
		st.statusPage = { x = 0, y = y, w = U.width, h = BUTTON }
	end
	syncDetailScroll()
end

function CollectionController.toggleStats()
	st.expanded = not st.expanded
	layoutStats()
	-- Move the newly revealed lines into view. Keep Less reachable above them.
	local top = if ui.moreButton.Parent == ui.info then ui.info.Position.Y.Offset else 0
	local y = if st.expanded then top + ui.moreButton.Position.Y.Offset - GAP else 0
	ui.detail.CanvasPosition = Vector2.new(0, math.max(0, y))
end

function CollectionController.jumpToActions()
	ui.detail.CanvasPosition = Vector2.new(0, ui.detail.CanvasSize.Y.Offset - st.detailBoxH)
end

-- TRD-01 hook: whether the profile holds a saved trade (the Trades button shows)
local function hasTrades(): boolean
	local h = ProfileController.state.tradeHistory
	return type(h) == "table" and #h > 0
end

-- Spec rev 152: a filter chip's width past its measured text: 12 px padding, the text, 8 px, the
-- 16 px clear mark, 12 px padding.
CollectionController.CHIP_EXTRA = 48

-- The top row's actions in order (CollectionLayout.panel's `actions`): release mode's four, else
-- Show best (spec rev 133; Show best at the right end), after Trades once a trade is saved.
function CollectionController.topRow(trades: boolean): { TextButton }
	return if st.mode == "multi"
		then { ui.keepBestButton, ui.selectAllButton, ui.cancelButton, ui.releaseSelButton }
		elseif trades then { ui.tradesButton, ui.bestButton }
		else { ui.bestButton }
end

-- The Filter popover under (or over) the Filter button (CollectionLayout.popover).
-- PET-03: where the Filter sits on the strip's row the pet count is the popover's first line.
function CollectionController.placePopover()
	local Pp = CollectionLayout.popover(st.filterAnchor, st.bodyW, st.bodyH, st.popCount)
	place(ui.popover, Pp.box)
	for i, b in { ui.rarityButton, ui.zoneButton, ui.variantButton, ui.typeButton } do
		place(b, Pp.rows[i])
	end
	ui.popoverCount.Visible = Pp.count ~= nil
	if Pp.count then
		place(ui.popoverCount, Pp.count)
	end
end

-- Opens or closes the Filter popover; a narrow list scrolls to its top first (the toolbar scrolls
-- with the cards, and the popover hangs from the Filter button's place in the body).
function CollectionController.setFilterOpen(on: boolean)
	if not st.built or st.filterOpen == on then
		return
	end
	st.filterOpen = on
	if on and not st.toolsPinned then
		ui.scroller.CanvasPosition = Vector2.zero
	end
	if on then
		CollectionController.placePopover()
	end
	ui.popover.Visible = on
	ui.popoverCatcher.Visible = on
	local sel = GuiService.SelectedObject
	if on and sel ~= nil then
		GuiService.SelectedObject = ui.rarityButton
	elseif not on and sel ~= nil and sel:IsDescendantOf(ui.popover) then
		GuiService.SelectedObject = ui.filterButton
	end
end

-- Places every part for the body's logical size and the mode (CollectionLayout); cheap to call often.
local function applyLayout()
	if not st.built then
		return
	end
	local s = uiScale()
	local w, h = ui.host.AbsoluteSize.X / s, ui.host.AbsoluteSize.Y / s
	if w < 2 or h < 2 then
		return
	end
	local bodyKey = `{math.floor(w * 10)}|{math.floor(h * 10)}`
	local trades = hasTrades()
	local slots = followSlots()
	-- spec rev 152: the active filters' chips, measured (text, the padding and the drawn clear mark)
	local active = activeChips()
	local chipWs: { number } = {}
	local chipKey = ""
	for i, a in active do
		chipWs[i] = math.ceil((measure(a.text, 1e5))) + CollectionController.CHIP_EXTRA
		chipKey ..= `{a.text}|`
	end
	local key = `{bodyKey}|{st.mode}|{trades}|{slots}|{chipKey}|{st.statusOn}`
	if key == st.layoutKey then
		return
	end
	st.layoutKey = key
	local formFor = `{bodyKey}|{slots}`
	if formFor ~= st.formKey then
		-- pane or page: does the pane show the longest chips and three stat lines unscrolled?
		st.formKey = formFor
		st.reference = st.reference or PetInfo.reference()
		st.form = CollectionLayout.choose(w, h, st.reference :: CollectionLayout.Reference, measure, slots)
	end
	-- the widest pet count ("500 / 500 pets") at the toolbar's right end
	local countW = math.ceil((measure(string.format(T.count, Economy.COLLECTION_CAP, Economy.COLLECTION_CAP), 1e5)))
	local L = CollectionLayout.panel(w, h, {
		status = st.statusOn,
		multi = st.mode == "multi",
		trades = trades,
		slots = slots,
		form = st.form,
		countW = countW + 4,
		chips = chipWs,
	})
	st.wide = L.wide
	if st.wide then
		st.pageOpen = false
	end
	st.actionsBeside = L.actionsBeside
	st.toolsPinned = L.pinned
	st.bodyW, st.bodyH = w, h
	-- rev 126: the Following strip on top
	local S = L.strip
	place(ui.strip, S.rect)
	for i, tile in ui.tiles do
		local r = S.tiles[i]
		if r then
			place(tile.button, r)
		end
	end
	-- the toolbar: fixed under the strip (pinned: wide, or two card rows still show under it) or
	-- scrolling with the cards (phones); the actions sit beside the strip's tiles (fixed to the body)
	-- where they fit there, else on the toolbar
	ui.tools.Parent = if L.pinned then ui.host else ui.scroller
	place(ui.tools, L.tools)
	-- PET-03 (spec rev 171): on the landscape phones the Filter is a 48 px square with its mark (no
	-- word) on the strip's row before the actions, in body px; the pet count moves into its popover
	st.rowCards = L.rowCards
	st.filterBeside = L.filterBeside
	st.popCount = L.popCount
	ui.filterButton.Parent = if L.filterBeside then ui.host else ui.tools
	ui.filterButton.Text = if L.filterBeside then "" else T.filter
	ui.filterPad.PaddingLeft = UDim.new(0, if L.filterBeside then 0 else 40)
	ui.filterPad.PaddingRight = UDim.new(0, if L.filterBeside then 0 else 12)
	ui.filterMark.AnchorPoint = if L.filterBeside then Vector2.new(0.5, 0.5) else Vector2.new(0, 0.5)
	ui.filterMark.Position = if L.filterBeside then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, -28, 0.5, 0)
	place(ui.filterButton, L.filter)
	ui.sortButton.Parent = if L.sortBeside then ui.host else ui.tools
	place(ui.sortButton, L.sort)
	st.filterAnchor = if L.filterBeside
		then L.filter
		else {
			x = (if L.pinned then L.tools.x else L.list.x) + L.filter.x,
			y = (if L.pinned then L.tools.y else L.list.y + L.tools.y) + L.filter.y,
			w = L.filter.w,
			h = L.filter.h,
		}
	for i, a in active do
		place(a.chip, L.chips[i])
	end
	ui.countLabel.Visible = L.count ~= nil
	if L.count then
		place(ui.countLabel, L.count)
	end
	for i, b in CollectionController.topRow(trades) do
		b.Parent = if L.actionsBeside then ui.host else ui.tools
		place(b, L.actions[i])
	end
	place(ui.scroller, L.list)
	st.privateHeight = ui.placePrivate(L.grid, st.mode == "single")
	L.grid.y += st.privateHeight
	place(ui.grid, L.grid)
	ui.gridLayout.CellSize = UDim2.fromOffset(L.cellW, L.cellH)
	ui.gridLayout.CellPadding = UDim2.fromOffset(GAP, GAP)
	st.cellW = L.cellW
	place(ui.emptyLabel, { x = L.grid.x, y = L.grid.y, w = L.grid.w, h = 52 })
	st.statusList = L.status
	if st.filterOpen then
		CollectionController.placePopover()
	end

	-- detail: the pane, or the whole body as a page
	local box = L.pane or { x = 0, y = 0, w = w, h = h }
	local D = CollectionLayout.detail(box.w, box.h, not st.wide)
	local viewport, banner = CollectionLayout.pageViewport(D, box, st.statusOn)
	local offset = ui.detail.CanvasPosition.Y
	local shift = viewport.y - ui.detail.Position.Y.Offset
	local oldCanvas = ui.detail.CanvasSize.Y.Offset
	place(ui.detail, viewport)
	st.detailBoxH = viewport.h
	place(previewHolder, D.preview)
	if D.back then
		place(ui.backButton, D.back)
	end
	ui.backButton.Visible = D.back ~= nil
	place(ui.titleLabel, D.title)
	place(ui.renameButton, D.rename)
	st.detailForm = D
	place(ui.info, D.info)
	for i, b in ui.detailButtons do
		place(b, D.actions[i])
	end
	if banner then
		st.statusPage = banner
	end
	-- chips beside the model or atop the lines, every line as tall as its text (B68 D1: a landscape
	-- phone's page unfolds its lines and moves the actions under them)
	layoutStats()
	if D.paired and offset > 0 and shift ~= 0 then
		-- Keep the visible action rows stationary as their confirmation appears and expires.
		local canvas = ui.detail.CanvasSize.Y.Offset
		ui.detail.CanvasPosition =
			Vector2.new(0, math.clamp(offset + shift + canvas - oldCanvas, 0, canvas - viewport.h))
	end

	-- confirm step over the whole body (Codex audit 3.4: two 140 px buttons clipped a 264 px body)
	local C = CollectionLayout.confirm(w, h)
	place(ui.confirmTitle, C.title)
	place(ui.confirmBody, C.body)
	place(ui.confirmPrecious, C.note)
	place(ui.confirmKeep, C.keep)
	place(ui.confirmYes, C.yes)
	place(ui.hintLabel, { x = 0, y = 0, w = box.w, h = box.h - BUTTON - GAP })

	-- Keep best step over the whole body (CollectionLayout.keep: one column, or two when short)
	local K = CollectionLayout.keep(w, h)
	ui.keepStep.CanvasSize = UDim2.fromOffset(0, K.canvas)
	place(ui.keepTitle, K.title)
	for i, b in ui.keepButtons do
		place(b, K.keeps[i])
	end
	place(ui.keepRarityButton, K.rarity)
	place(ui.keepTopButton, K.top)
	place(ui.keepPreview, K.preview)
	place(ui.keepCancel, K.cancel)
	place(ui.keepSelect, K.select)
end

-- Detail ---------------------------------------------------------------------------------------------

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
end

-- The turning model of the chosen pet (its variant), framed so its bounding sphere fits every angle.
local function buildPreview(rec: any)
	local look = PetLook.describe(rec, "detail") -- CNT-02: the shared variant look
	if not look then
		clearPreview()
		return
	end
	local key = `{look.sp}|{look.variant}`
	if preview.key == key and preview.vp then
		return
	end
	clearPreview()
	preview.key = key
	local m = PetDisplay.model(look)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Preview"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	vp.Ambient = Color3.fromRGB(170, 180, 200)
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
	preview.twinkle = PetDisplay.twinkleBeside(previewHolder, vp, look)
	preview.vp, preview.model = vp, m
	preview.center, preview.pivot0 = box.Position, m:GetPivot()
	turnPreview()
end

local function statRow(key: string): StatRow
	local row = ui.statRows[key]
	if row then
		return row
	end
	-- sizes come from layoutStats (measured text), never from AutomaticSize
	local frame = Kit.new("Frame", {
		Name = key,
		BackgroundTransparency = 1,
		Parent = ui.info,
	})
	local label = Kit.label({
		Name = "Label",
		FontFace = Theme.font.display,
		TextSize = Theme.size.textMin,
		TextColor3 = P.frost,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = frame,
	})
	local value = Kit.label({
		Name = "Value",
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
		Parent = frame,
	})
	if key == "bonus" then
		Kit.corner(frame, UDim.new(0, 5))
		frame.BackgroundTransparency = 0
		label.TextColor3 = Color3.fromRGB(255, 225, 134)
		local edge = Kit.new("Frame", {
			Name = "AbilityAccent",
			BackgroundColor3 = label.TextColor3,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 4, 1, 0),
			Parent = frame,
		})
		Kit.corner(edge, UDim.new(0, 2))
	end
	local made: StatRow = { frame = frame, label = label, value = value }
	ui.statRows[key] = made
	return made
end

-- Header list actions and the detail's pet actions for the mode and the chosen pet.
local function refreshActions()
	local multi = st.mode == "multi"
	ui.bestButton.Visible = not multi
	ui.tradesButton.Visible = not multi and hasTrades()
	ui.keepBestButton.Visible = multi
	ui.selectAllButton.Visible = multi
	ui.cancelButton.Visible = multi
	ui.releaseSelButton.Visible = multi
	setEnabled(ui.bestButton, next(pets()) ~= nil and activeSlots() > 0, P.good)
	local n = selectedCount()
	ui.releaseSelButton.Text = string.format(T.releaseN, n)
	setEnabled(ui.releaseSelButton, n > 0 and st.waitingSince == nil, P.bad)
	setEnabled(ui.keepBestButton, next(pets()) ~= nil, P.button)
	setEnabled(ui.selectAllButton, true, P.panelLight)
	setEnabled(ui.cancelButton, true, P.panelLight)

	local b = ui.detailButtons
	local rec = st.focusId and pets()[st.focusId]
	-- the place row (rev 60, R40): the current place highlighted and inert, the others move the pet
	local id = st.focusId
	local g = guards()
	local row = PlaceLogic.control(g, id, rec ~= nil, activeSlots())
	local places: { { place: PlaceLogic.Place, text: string, can: boolean } } = {
		[PLACE_FOLLOW] = { place = "follow", text = T.follow, can = row.follow },
		[PLACE_BASE] = { place = "show", text = T.base, can = row.base },
		[PLACE_STORE] = { place = "stored", text = T.store, can = row.store },
	}
	for i, p in places do
		local button = b[i]
		button.Text = p.text
		local current = row.current == p.place
		setEnabled(button, p.can, P.button)
		-- the current place: a recessed slot with an ice outline, the same in every state (visual review
		-- 2026-12-04: action green read as "press to follow", disabled grey hid it in a trade)
		if current then
			button.BackgroundColor3 = P.panel
		end
		button.TextColor3 = if current then P.frost else P.text
		ui.placeMarks[button].Enabled = current
	end
	b[ACT_LOCK].Text = if rec and rec.lk then T.unlock else T.lock
	setEnabled(b[ACT_LOCK], rec ~= nil, P.button)
	local offer = if rec and id and not g.hold then PetLogic.evolvePicks(pets(), id, g.trade) else nil
	b[ACT_EVOLVE].Text = T.evolve
	setEnabled(b[ACT_EVOLVE], offer ~= nil and offer.ids ~= nil and st.waitingSince == nil, P.good)
	b[ACT_RELEASE].Text = T.release
	setEnabled(b[ACT_RELEASE], rec ~= nil and not rec.fz and st.waitingSince == nil, P.buttonWarm)
end

-- The pane / page: the chosen pet's model, chips and lines, or a hint when there is none.
local function refreshDetail()
	if st.detailId ~= st.focusId then
		st.detailId = st.focusId
		st.expanded = false
		ui.info.CanvasPosition = Vector2.zero
		ui.detail.CanvasPosition = Vector2.zero
	end
	local rec = if st.mode == "single" and st.focusId then pets()[st.focusId] else nil
	if not st.wide then
		if not rec and st.pendingFocus == nil then
			st.pageOpen = false -- (an evolution keeps the page open until the new pet arrives)
		end
		ui.detail.Visible = st.pageOpen
		ui.scroller.Visible = not st.pageOpen
	else
		ui.detail.Visible = true
		ui.scroller.Visible = true
	end
	-- rev 126: the Following strip (and, spec rev 152, the actions beside it) hides with the grid under a
	-- phone's page
	ui.strip.Visible = ui.scroller.Visible
	ui.sortButton.Visible = ui.scroller.Visible
	ui.filterButton.Visible = ui.scroller.Visible -- on narrow screens its parent is the host
	if not ui.scroller.Visible then
		CollectionController.setFilterOpen(false)
	end
	ui.tools.Visible = ui.scroller.Visible -- a pinned toolbar sits on the body, not in the scroller
	if st.actionsBeside and not ui.scroller.Visible then
		for _, b in CollectionController.topRow(hasTrades()) do
			b.Visible = false
		end
	end
	local showing = rec ~= nil and ui.detail.Visible
	place(ui.statusPlate, if ui.detail.Visible and not st.wide then st.statusPage else st.statusList)
	ui.statusPlate.Visible = st.statusOn
	ui.hintLabel.Visible = st.wide and rec == nil
	ui.hintLabel.Text = if st.mode == "multi" then T.releaseHint elseif next(pets()) then T.pickPet else T.empty
	previewHolder.Visible = showing
	ui.titleLabel.Visible = showing
	ui.renameButton.Visible = showing
	if ui.renameStep.isOpen() and (st.renameId ~= st.focusId or rec == nil or st.mode ~= "single") then
		ui.renameStep.close() -- its pet left (released, evolved, traded) or the view changed
	end
	ui.chips.Visible = showing
	ui.info.Visible = showing
	ui.moreButton.Visible = false
	ui.actionJump.Visible = false
	for _, b in ui.detailButtons do
		b.Visible = showing
	end
	if not showing or not st.focusId then
		if not ui.detail.Visible or rec == nil then
			clearPreview()
		end
		return
	end
	local player = Players.LocalPlayer
	local mult = player and player:GetAttribute("IncomeMult")
	local view = PetInfo.describe(st.focusId, {
		pets = pets(),
		exhibit = exhibitMap(),
		slots = activeSlots(),
		followers = guards().followers,
		trade = tradeSet(),
		incomeMult = if type(mult) == "number" then mult else 1,
		date = dateText,
		bonus = ProfileController.bonus, -- rev 55: the server's bonus lines (TAL-01, SKL-01)
	})
	if not view then
		return
	end
	-- rev 50: a nickname titles the pet and its species becomes the first chip
	local title, species = PetNameLogic.heading(names()[st.focusId], view.name)
	ui.titleLabel.Text = title
	ui.speciesChip.Text = species or ""
	ui.speciesChip.Visible = species ~= nil
	ui.rarityChip.Text = view.rarity
	ui.rarityChip.TextColor3 = view.rarityColor
	local stroke = ui.rarityChip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = view.rarityColor
	end
	st.focusSpark = view.spark
	SparkBadge.set(ui.sparkChip, view.spark, SparkView.chip(view.spark)) -- hidden without a grade
	ui.variantChip.Text = view.variant
	-- spec rev 152: the variant chip only for a special variant ("Normal" said nothing)
	ui.variantChip.Visible = view.variant ~= T.variants.normal
	ui.starsChip.Text = tostring(view.stars) -- the drawn star sits in the chip's left padding (CNT-02)
	ui.starsChip.Visible = view.stars >= 2
	local used: { [string]: boolean } = {}
	table.clear(st.shownRows)
	local details, lead = PetInfo.details(view)
	if rec.fz then
		table.insert(details, 1, { key = "review", label = "Status", value = "Under review" })
	end
	for i, line in details do
		local row = statRow(line.key)
		row.label.Text = line.label
		row.value.Text = line.value
		row.value.TextColor3 = if line.dim
			then P.textMuted
			elseif line.key == "bonus" then Color3.fromRGB(160, 255, 225)
			elseif line.key == "income" then P.coins
			elseif line.key == "types" then P.frost
			elseif line.key == "spark" then Color3.fromRGB(201, 179, 255)
			elseif line.key == "evolve" then Color3.fromRGB(137, 233, 196)
			else P.text
		if line.key == "bonus" then
			row.frame.BackgroundColor3 = if line.dim then Color3.fromRGB(29, 42, 70) else Color3.fromRGB(19, 83, 89)
		end
		row.frame.Visible = true
		st.shownRows[i] = row
		used[line.key] = true
	end
	for key, row in ui.statRows do
		if not used[key] then
			row.frame.Visible = false
		end
	end
	st.shownLead = lead
	layoutStats()
	if isOpen() then
		buildPreview(rec)
	end
end

local refreshKeep: () -> () -- the Keep best step's choices and preview (defined with the step's logic)

-- Rev 126: the Following strip's tiles from the synced followers (QuickFollow.tiles): each owned slot
-- shows its follower's 3D icon (built only when the pet or its look changes) in its rarity rim, or a
-- plain "+"; a follower offered in a trade, and every tile in release mode, is dimmed. The strip hides
-- with the grid while a phone's detail page covers the body. Swap mode's pulse runs on Heartbeat.
local function refreshStrip()
	if not st.built then
		return
	end
	local list = QuickFollow.tiles(stripCtx())
	for i, tile in ui.tiles do
		local entry = list[i]
		tile.button.Visible = entry ~= nil
		local rec = if entry and entry.id then pets()[entry.id] else nil
		local id = if rec then entry.id else nil
		tile.id = id
		tile.button:SetAttribute("PetId", id)
		local look = if rec then PetLook.describe(rec, "card") else nil
		local key = if look and id then `{id}|{look.sp}|{look.variant}` else ""
		if key ~= tile.key then
			tile.key = key
			if tile.viewport then
				tile.viewport:Destroy()
				tile.viewport = nil
			end
			if tile.twinkle then
				tile.twinkle:Destroy()
				tile.twinkle = nil
			end
			if look then
				local vp = PetDisplay.viewport(look, 1)
				vp.Size = UDim2.fromScale(1, 1)
				vp.Parent = tile.art
				tile.viewport = vp
				tile.twinkle = PetDisplay.twinkleBeside(tile.art, vp, look)
			end
		end
		tile.plus.Visible = entry ~= nil and rec == nil
		tile.button.Selectable = rec ~= nil
		tile.dim.Visible = rec ~= nil and (st.mode == "multi" or (entry ~= nil and entry.offered))
		local rarity = if rec then rarityOf(rec) else nil
		tile.rim.Color = if not rarity
			then P.frost
			elseif rarity.id == "divine" then Rarities.DIVINE_RIM
			else rarity.color
		tile.rim.Thickness = QuickFollow.RARITY_RIM
		tile.rim.Transparency = if rec then 0 else 0.5
		tile.glow.Visible = false -- swap mode lights it (Heartbeat)
	end
end

-- Rebuilds the grid from the client mirror: cards for new pets, none for removed ones, order and
-- filters, badges, selection that is still valid; then the header, count line and detail.
local function refresh()
	st.dirty = false
	if not st.built then
		return
	end
	applyLayout()
	-- rev 126: swap mode ends when its pet follows, leaves, enters a trade or a slot opened
	local stepOpen = ui.confirm.Visible or ui.keepStep.Visible or ui.renameStep.isOpen()
	if st.swapId and (st.mode ~= "single" or stepOpen or not QuickFollow.swapValid(stripCtx(), st.swapId)) then
		st.swapId = nil
	end
	ui.catcher.Visible = st.swapId ~= nil
	-- spec rev 152: a step over the body or a phone's detail page closes the Filter popover
	if st.filterOpen and (stepOpen or (not st.wide and st.pageOpen)) then
		CollectionController.setFilterOpen(false)
	end
	local all = pets()
	local g = guards()
	local ready = if st.mode == "single" then PetLogic.evolveReady(all, g) else {}
	for id, card in st.cards do
		if not all[id] then
			card.button:Destroy()
			st.cards[id] = nil
		end
	end
	for id in st.selected do
		local rec = all[id]
		if not rec or PetLogic.releaseBlock(rec, id, g) then
			st.selected[id] = nil
		end
	end
	if st.focusId and not all[st.focusId] then
		st.focusId = nil
	end
	local arrived: string? = nil
	if st.pendingFocus and all[st.pendingFocus] and st.mode == "single" then
		st.focusId = st.pendingFocus -- the evolved pet: chosen, ready for the next evolution
		arrived = st.pendingFocus
		st.pendingFocus = nil
	end
	local shown = shownIds(g)
	if st.wide and st.mode == "single" and st.focusId == nil and #shown > 0 then
		st.focusId = shown[1] -- the pane always shows a pet when there is one
	end
	local order: { [string]: number } = {}
	for i, id in shown do
		order[id] = i
	end
	for id, rec in all do
		local card = st.cards[id]
		if not card then
			card = makeCard(id, rec)
			st.cards[id] = card
		end
		card.button.LayoutOrder = order[id] or 0
		card.button.Visible = order[id] ~= nil
		updateCard(card, rec, g, ready[id] == true)
	end
	local total = 0
	for _ in all do
		total += 1
	end
	-- spec rev 152: the pet count only (the strip's tiles show the follow slots, the base its own)
	ui.countLabel.Text = string.format(T.count, total, Economy.COLLECTION_CAP)
	ui.popoverCount.Text = ui.countLabel.Text -- PET-03: the Filter popover's first line on landscape phones
	ui.emptyLabel.Text = if total == 0 then T.empty else T.noMatches
	ui.emptyLabel.Visible = #shown == 0 and (total > 0 or st.privateHeight == 0)
	refreshFilters()
	refreshActions()
	if ui.keepStep.Visible then
		refreshKeep()
	end
	refreshDetail()
	refreshStrip()
	queueLoad()
	if arrived and st.padFocus then
		st.padFocus = false
		local card = st.cards[arrived]
		if not st.wide and st.pageOpen then
			GuiService.SelectedObject = ui.detailButtons[ACT_EVOLVE]
		elseif card and card.button.Visible then
			GuiService.SelectedObject = card.button -- the input card it sat on is gone
		end
	end
end

CollectionController.refresh = refresh -- for the filter handlers defined above it

local function setMode(m: "single" | "multi")
	st.mode = m
	st.swapId = nil -- rev 126
	ui.confirm.Visible = false
	ui.keepStep.Visible = false
	ui.renameStep.close()
	if m == "single" then
		table.clear(st.selected)
	else
		st.pageOpen = false
	end
	refresh()
end

-- Confirm step ---------------------------------------------------------------------------------------

local function showConfirm(kind: "release" | "evolve")
	st.confirmKind = kind
	st.confirmAt = os.clock()
	ui.confirm.Visible = true
	if GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = ui.confirmKeep
	end
end

local function openConfirm()
	local ids = selectedIds()
	if #ids == 0 then
		return
	end
	ui.confirmTitle.Text = if #ids == 1 then T.confirmTitleOne else string.format(T.confirmTitle, #ids)
	ui.confirmBody.Text = T.confirmBody
	-- Epic and rarer, and Spark S and S+ (R7, QLT-02), get the same warning line
	local epic, spark, either = PetLogic.warnCounts(pets(), ids)
	ui.confirmPrecious.Text = if epic > 0 and spark > 0
		then string.format(T.confirmBoth, either)
		elseif spark > 0 then string.format(T.confirmSpark, spark)
		elseif epic > 0 then string.format(T.confirmPrecious, epic)
		else ""
	ui.confirmPrecious.TextColor3 = P.heat
	ui.confirmYes.Text = T.release
	ui.confirmYes.BackgroundColor3 = P.bad
	showConfirm("release")
end

-- Evolve confirm (PET-02): names the result; says when it takes an exhibit slot or the follower role.
local function checkedEvolution(ids: { string }): PetLogic.EvolvePlan?
	local plan, reason = PetLogic.planEvolve(buildView(), ids, tradeSet())
	if not plan then
		status((reason and (T.evolveBlocked[reason] or UiText.reason[reason])) or UiText.reason.default)
	end
	return plan
end

local function openEvolveConfirm(ids: { string })
	local plan = checkedEvolution(ids)
	if not plan then
		return
	end
	local rec = plan.result
	local sp = PetsConfig.byId[rec.sp]
	st.evolveIds = plan.ids
	ui.confirmTitle.Text = string.format(T.evolveTitle, rec.stars)
	local name = if sp then sp.name else rec.sp
	ui.confirmBody.Text = if EconomyLogic.earnsPetIncome(rec.sp)
		then string.format(T.evolveBody, #ids, name, tostring(Economy.STAR_INCOME))
		else string.format(T.evolveFairyBody, #ids, name)
	local note, warning = PetInfo.evolveNote(pets(), plan, activeSlots())
	ui.confirmPrecious.Text = note
	ui.confirmPrecious.TextColor3 = if warning then P.heat else P.frost
	ui.confirmYes.Text = T.evolve
	ui.confirmYes.BackgroundColor3 = P.good
	showConfirm("evolve")
end

local function sendEvolve()
	local ids = st.evolveIds
	st.evolveIds = nil
	st.padFocus = GuiService.SelectedObject ~= nil
	ui.confirm.Visible = false
	if not ids or st.waitingSince then
		return
	end
	if st.padFocus then
		-- off the hidden confirm until the result arrives
		local chosen = if st.focusId then st.cards[st.focusId] else nil
		GuiService.SelectedObject = if not st.wide
			then ui.detailButtons[ACT_EVOLVE]
			elseif chosen then chosen.button
			else nil
	end
	-- A trade can change while the confirm is open. Never substitute another copy here.
	if not checkedEvolution(ids) then
		refresh()
		return
	end
	local stamp = os.clock()
	st.waitingSince = stamp
	Net.event("PetAction"):FireServer("evolve", ids)
	refresh()
	task.delay(RELEASE_TIMEOUT, function()
		if st.waitingSince == stamp then
			st.waitingSince = nil
			refresh()
		end
	end)
end

local function sendRelease()
	local ids = selectedIds()
	ui.confirm.Visible = false
	if #ids == 0 or st.waitingSince then
		return
	end
	local stamp = os.clock()
	st.waitingSince = stamp
	Net.event("PetAction"):FireServer("release", ids)
	refreshActions()
	task.delay(RELEASE_TIMEOUT, function()
		if st.waitingSince == stamp then
			st.waitingSince = nil
			refreshActions()
		end
	end)
end

-- Input ------------------------------------------------------------------------------------------------

-- Evolve in the detail view: ready -> confirm step; otherwise say why in the status line.
function CollectionController.tapEvolve(id: string)
	if not st.built or ui.confirm.Visible or st.waitingSince or st.mode ~= "single" or st.focusId ~= id then
		return
	end
	local offer = PetLogic.evolvePicks(pets(), id, tradeSet())
	if offer.ids then
		openEvolveConfirm(offer.ids)
		return
	end
	local reason = offer.reason
	if reason == "need more" then
		if offer.lockedMatches > 0 and offer.have + offer.lockedMatches >= offer.need then
			status(string.format(T.evolveLocked, offer.lockedMatches))
		else
			status(string.format(T.evolveNeed, offer.need))
		end
	elseif reason then
		status(T.evolveBlocked[reason] or UiText.reason[reason] or UiText.reason.default)
	end
end

-- A card: choose it (single mode; on phones its page opens) or toggle it for release (multi mode).
function CollectionController.tap(id: string)
	local rec = pets()[id]
	if not rec or ui.confirm.Visible then
		return
	end
	if st.swapId then
		-- rev 126: a card (a gamepad reaches it under the catcher) cancels swap mode, nothing else
		st.swapId = nil
		refresh()
		return
	end
	if st.mode == "single" then
		st.focusId = id
		st.detailId = nil
		if not st.wide then
			st.pageOpen = true
			ui.detail.CanvasPosition = Vector2.zero -- a new pet's page starts at its top (audit B14)
		end
		refresh()
		if not st.wide and GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = ui.backButton
		end
		return
	end
	if st.selected[id] then
		st.selected[id] = nil
	else
		local block = PetLogic.releaseBlock(rec, id, guards())
		if block then
			status(if rec and rec.fz then "Under review" else T.blocked[block] or UiText.reason.default)
			return
		end
		if selectedCount() >= PetLogic.MAX_RELEASE then
			status(string.format(T.maxSelect, PetLogic.MAX_RELEASE))
			return
		end
		st.selected[id] = true
	end
	refresh()
end

-- Phones: back from the detail page to the list.
local function closePage()
	st.pageOpen = false
	st.overInfo = false -- the lines hide with the page; MouseLeave may not come
	refresh()
	local card = st.focusId and st.cards[st.focusId]
	if card and GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = card.button
	end
end

-- Show / Take off (EXH-01): the server checks ownership, the slot and trades.
-- Base: the slot ExhibitLogic.showTarget picks (a free active slot, else the lowest earner's); a
-- follower put on show stops following (the server's R40 move).
local function toBase(id: string)
	local target = ExhibitLogic.showTarget(exhibitMap(), pets(), activeSlots(), incomeOf)
	if target then
		Net.event("ExhibitAction"):FireServer("place", id, target)
	end
end

-- Store: off the exhibit slot (which stays empty) or out of the followers.
local function toStore(id: string)
	local slot = ExhibitLogic.slotOf(exhibitMap(), id)
	if slot then
		Net.event("ExhibitAction"):FireServer("remove", id, slot)
	elseif guards().followers[id] then
		Net.event("PetFollow"):FireServer(id, false)
	end
end

-- Release mode, with the chosen pet already selected when it may go (else the reason it stays).
local function startRelease()
	if st.mode ~= "single" or st.waitingSince then
		return
	end
	local id = st.focusId
	local rec = id and pets()[id]
	table.clear(st.selected)
	local block = if id and rec then PetLogic.releaseBlock(rec, id, guards()) else nil
	if id and rec and not block then
		st.selected[id] = true
	end
	setMode("multi")
	if block then
		status(if rec and rec.fz then "Under review" else T.blocked[block] or UiText.reason.default)
	end
end

-- Follow, Base, Store, Lock, Evolve, Release in the detail view (single mode, the chosen pet).
local function onDetail(index: number)
	local id = st.focusId
	local rec = id and pets()[id]
	if st.mode ~= "single" or not id or not rec or ui.confirm.Visible then
		return
	end
	if index == ACT_EVOLVE then
		CollectionController.tapEvolve(id)
		return
	elseif index == ACT_RELEASE then
		startRelease()
		return
	end
	if not ui.enabled[ui.detailButtons[index]] then
		if index <= PLACE_STORE then
			local g = guards()
			if g.trade and g.trade[id] then
				status(T.blocked.trade)
			end
			return -- the current place does nothing
		end
		status(UiText.reason.default)
		return
	end
	if index == PLACE_FOLLOW then
		Net.event("PetFollow"):FireServer(id, true)
	elseif index == PLACE_BASE then
		toBase(id)
	elseif index == PLACE_STORE then
		toStore(id)
	elseif index == ACT_LOCK then
		Net.event("PetAction"):FireServer("lock", id, not rec.lk)
	end
end

-- Quick follow (rev 126) -------------------------------------------------------------------------------

-- Taps on the strip and the card toggles act in the normal mode only, with no step open over the body.
local function quickReady(): boolean
	return st.built
		and st.mode == "single"
		and not ui.confirm.Visible
		and not ui.keepStep.Visible
		and not ui.renameStep.isOpen()
end

-- The first strip tile a gamepad can move to (a follower that can be swapped out in swap mode).
local function firstTile(): TextButton?
	local trade = tradeSet()
	for _, tile in ui.tiles do
		if tile.button.Visible and tile.id and not (st.swapId and trade[tile.id]) then
			return tile.button
		end
	end
	return nil
end

-- Sends a decision's intent (PetFollow; the server checks it all again) or changes swap mode.
local function quickApply(d: QuickFollow.Decision)
	local action, id = d.action, d.id
	if action == "pick" and id then
		st.swapId = id
		refresh()
		local tile = if GuiService.SelectedObject ~= nil then firstTile() else nil
		if tile then
			GuiService.SelectedObject = tile -- the gamepad picks the follower to swap out
		end
		return
	end
	local waited = st.swapId
	if action ~= "blocked" then
		st.swapId = nil
	end
	if action == "follow" and id then
		Net.event("PetFollow"):FireServer(id, true)
	elseif action == "unfollow" and id then
		Net.event("PetFollow"):FireServer(id, false)
	elseif action == "store" and id then
		toStore(id)
	elseif action == "swap" and id and d.replace then
		Net.event("PetFollow"):FireServer(id, true, d.replace)
	elseif action == "blocked" then
		local reason = d.reason
		status((reason and UiText.followReason[reason]) or UiText.reason.default)
	end
	refresh()
	if action == "cancel" and waited and GuiService.SelectedObject ~= nil then
		local card = st.cards[waited]
		if card and card.button.Visible then
			GuiService.SelectedObject = card.toggle -- back to the toggle that opened swap mode
		end
	end
end

-- Tap the pedestal to store from the base. Paw taps keep the usual follow and swap rules.
function CollectionController.tapFollow(id: string)
	if quickReady() then
		local onShow = ExhibitLogic.slotOf(exhibitMap(), id) ~= nil
		quickApply(QuickFollow.toggle(stripCtx(), id, st.swapId, onShow))
	end
end

-- A strip tile: unfollow its follower, or in swap mode swap the waiting pet in (QuickFollow.tapTile).
local function tapTile(index: number)
	if quickReady() then
		quickApply(QuickFollow.tapTile(stripCtx(), index, st.swapId))
	end
end

-- Swap mode's pulse (Heartbeat): the follower tiles' rims and glow swell in gold, clearly gold at every
-- point of the pulse (QuickFollow.swapCue); a steady gold rim with Reduced Motion.
local function pulseStrip()
	local s = if GuiService.ReducedMotionEnabled then 1 else 0.5 + 0.5 * math.sin(os.clock() * 2 * math.pi * SWAP_PULSE)
	local rim, glow = QuickFollow.swapCue(s)
	for _, tile in ui.tiles do
		if tile.button.Visible and tile.id and not tile.dim.Visible then -- a traded follower stays dimmed
			tile.rim.Color = P.coins
			tile.rim.Thickness = rim
			tile.glow.Visible = true
			tile.glow.BackgroundTransparency = glow
		end
	end
end

-- Rename (rev 50): the step over the body for the chosen pet. The box starts with the name shown now
-- (the server's filtered text), its placeholder is the species (an empty name shows the species).
local function openRename()
	local id = st.focusId
	local rec = id and pets()[id]
	if st.mode ~= "single" or not id or not rec or ui.confirm.Visible or ui.keepStep.Visible then
		return
	end
	local sp = PetsConfig.byId[rec.sp]
	local species = if sp then sp.name else tostring(rec.sp)
	local shown = names()[id] or ""
	st.renameId = id
	ui.renameStep.open(string.format(UiText.rename.title, PetNameLogic.title(shown, species)), shown, species)
end

-- Release mode: every shown pet that may go, up to the request cap.
local function selectAll()
	local g = guards()
	local n = selectedCount()
	for _, id in shownIds() do
		if not st.selected[id] and not PetLogic.releaseBlock(pets()[id], id, g) then
			if n >= PetLogic.MAX_RELEASE then
				status(string.format(T.maxSelect, PetLogic.MAX_RELEASE))
				break
			end
			st.selected[id] = true
			n += 1
		end
	end
	refresh()
end

-- Keep best (QLT-02, R26, R7): the pets PetLogic.keepBest picks among the shown cards with the step's
-- choices, lowest income first, up to the request cap.
local function keepSelection(): ({ string }, number)
	local within: { [string]: boolean } = {}
	for _, id in shownIds() do
		within[id] = true
	end
	local rarity = Rarities.byId[st.keepRarity] or Rarities.list[1]
	local ids =
		PetLogic.keepBest(pets(), guards(), { keep = st.keepK, upTo = rarity.tier, top = st.keepTop }, incomeOf, within)
	return ids, #ids
end

refreshKeep = function()
	if not st.built then
		return
	end
	for i, b in ui.keepButtons do
		local k = SparkDisplay.KEEP_CHOICES[i]
		b.Text = string.format(T.keepN, k)
		b.BackgroundColor3 = if k == st.keepK then P.good else P.panelLight
	end
	local rarity = Rarities.byId[st.keepRarity] or Rarities.list[1]
	ui.keepRarityButton.Text = string.format(T.keepUpTo, rarity.name)
	ui.keepRarityButton.TextColor3 = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color
	ui.keepTopCheck.Visible = st.keepTop
	ui.keepTopButton.BackgroundColor3 = if st.keepTop then P.buttonWarm else P.panelLight
	local _, n = keepSelection()
	ui.keepPreview.Text = if n > 0 then string.format(T.keepPreview, st.keepK, n) else T.keepNone
	setEnabled(ui.keepSelect, n > 0, P.bad)
end

local function openKeep()
	if st.mode ~= "multi" or ui.confirm.Visible or st.waitingSince then
		return
	end
	ui.keepStep.Visible = true
	st.confirmAt = os.clock()
	refreshKeep()
	if GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = ui.keepSelect
	end
end

-- Select: the Keep best pick replaces the selection (the player still confirms Release N).
local function applyKeep()
	if not ui.enabled[ui.keepSelect] or os.clock() - st.confirmAt < CONFIRM_ARM then
		return
	end
	local ids = keepSelection()
	table.clear(st.selected)
	for i, id in ids do
		if i > PetLogic.MAX_RELEASE then
			status(string.format(T.maxSelect, PetLogic.MAX_RELEASE))
			break
		end
		st.selected[id] = true
	end
	ui.keepStep.Visible = false
	refresh()
	if GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = ui.releaseSelButton
	end
end

-- Builds (spec rev 133, FOL-06) ---------------------------------------------------------------------------

local BUILD_KINDS = LoadoutLogic.KINDS -- 1 "follow", 2 "base"

local function showBuildModels()
	local body = if HudController.isOpen() == "Builds" then ui.buildsStep else nil
	for _, cards in ui.buildCards do
		for _, card in cards do
			BuildPreview.show(card, body)
		end
	end
end

local armedClear: TextButton? = nil
local clearDeadline = 0
local function cancelClear()
	local button = armedClear
	if button then
		button.Text = T.buildClear
		armedClear = nil
	end
end

local function refreshEffects()
	local config = RosterEffects.config(ProfileController.state.huddles, activeSlots(), tradeSet())
	EffectsPanel.active(RosterEffects.lines(buildView(), config))
end

local function refreshBuilds()
	if not ui.buildsStep then
		return
	end
	local view = buildView()
	local active = activeSlots()
	local trade = tradeSet()
	local ctx = { active = active, trade = trade, incomeOf = incomeOf }
	local config = RosterEffects.config(ProfileController.state.huddles, active, trade)
	for k, kind in BUILD_KINDS do
		local live = LoadoutLogic.snapshot(view, kind, active)
		for i = 1, LoadoutLogic.SETS do
			local set = LoadoutLogic.get(view, kind, i)
			local current = LoadoutLogic.isCurrent(view, kind, set, active)
			local b = ui.buildSets[k][i]
			local plan = LoadoutLogic.plan(view, kind :: any, set, ctx)
			local can = #plan.want > 0
			local lines = if can then RosterEffects.lines(view, config, plan) else nil
			BuildPreview.fill(ui.buildCards[k][i], set, view.pets, names(), LoadoutLogic.MAX[kind], lines)
			b.Text = if current
				then T.buildActive
				elseif #set == 0 then T.buildEmpty
				elseif can then T.buildApply
				else T.buildLocked
			setEnabled(b, can and not current, P.button)
			b.Selectable = can and not current
			if current then
				b.BackgroundColor3 = P.panel
			end
			b.TextColor3 = if current then P.frost else P.text
			ui.buildMarks[b].Enabled = current
			b:SetAttribute("Current", current)
			local save = ui.buildSaves[k][i]
			save.Text = if #set > 0 then T.buildReplace else T.buildSave
			setEnabled(save, #live > 0, if #set > 0 then P.panel else P.good)
			save.Selectable = #live > 0
			local clear = ui.buildClears[k][i]
			if #set == 0 and clear == armedClear then
				cancelClear()
			end
			setEnabled(clear, #set > 0, P.bad)
			clear.Selectable = #set > 0
			clear.Active = #set > 0
		end
	end
	ui.resizeBuilds()
end

local function closeBuilds()
	if HudController.isOpen() == "Builds" then
		HudController.open(PANEL)
	end
end

local function buildsReady(): boolean
	return HudController.isOpen() == "Builds" and os.clock() - st.buildsAt >= CONFIRM_ARM
end

-- Confirm on the same card. Clearing never changes which pets follow or earn.
function CollectionController.clearBuild(k: number, i: number)
	local kind = BUILD_KINDS[k]
	local button = ui.buildClears[k] and ui.buildClears[k][i]
	if not kind or not button or not buildsReady() or not ui.enabled[button] then
		return
	end
	if armedClear == button and os.clock() < clearDeadline then
		cancelClear()
		Net.event("PetLoadout"):FireServer("clear", kind, i)
		return
	end
	cancelClear()
	armedClear = button
	local deadline = os.clock() + 3
	clearDeadline = deadline
	button.Text = T.buildConfirm
	task.delay(3, function()
		if armedClear == button and clearDeadline == deadline then
			cancelClear()
		end
	end)
end

-- A build's number: the server puts it in place (PetLoadout "apply"); the step closes and the status line
-- reports when the server answers. An empty build or the one in place now does nothing.
function CollectionController.tapBuild(k: number, i: number)
	local kind = BUILD_KINDS[k]
	local b = ui.buildSets[k] and ui.buildSets[k][i]
	if not kind or not b or not buildsReady() or not ui.enabled[b] then
		return
	end
	Net.event("PetLoadout"):FireServer("apply", kind, i)
	closeBuilds()
end

-- Save under a build: the server copies what follows / is on show now into it (PetLoadout "save"); the
-- step stays open and the build shows as the one in place once the state arrives.
function CollectionController.saveBuild(k: number, i: number)
	local kind = BUILD_KINDS[k]
	local b = ui.buildSaves[k] and ui.buildSaves[k][i]
	if not kind or not b or not buildsReady() or not ui.enabled[b] then
		return
	end
	cancelClear()
	Net.event("PetLoadout"):FireServer("save", kind, i)
end

-- Build ------------------------------------------------------------------------------------------------

local function toolButton(name: string, text: string, color: Color3, parent: Instance?): TextButton
	local b = Kit.textButton(name, text, 0, BUTTON, color)
	b.TextSize = Theme.size.textMin
	b.TextWrapped = true
	b.Parent = parent or ui.tools
	return b
end

-- Spec rev 152: an active filter's chip on the toolbar: its value (the rarity in its colour) and a
-- drawn clear mark at the right; a tap clears that filter (the whole 48 px chip is the target).
local function filterChip(name: string, k: number): TextButton
	local c = toolButton(name, "", P.panelLight)
	c.TextWrapped = false
	c.TextTruncate = Enum.TextTruncate.AtEnd
	c.TextXAlignment = Enum.TextXAlignment.Left
	c.Visible = false
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, CollectionController.CHIP_EXTRA - 12),
		Parent = c,
	})
	-- the clear mark: 16 px, 12 px in from the right edge (the padding's box ends 36 px in)
	local x = Kit.new("Frame", {
		Name = "Clear",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, CollectionController.CHIP_EXTRA - 24, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Parent = c,
	})
	shape(x, 0.5, 0.5, 1.1, 0.2, P.text, 0.5, 45)
	shape(x, 0.5, 0.5, 1.1, 0.2, P.text, 0.5, -45)
	c.Activated:Connect(function()
		CollectionController.clearFilter(k)
	end)
	return c
end

local function chip(name: string, order: number, bg: Color3, fg: Color3): TextLabel
	local c = Kit.new("TextLabel", {
		Name = name,
		Size = UDim2.fromOffset(0, CollectionLayout.CHIP_H), -- the width: layoutStats (measured text)
		TextTruncate = Enum.TextTruncate.AtEnd,
		BackgroundColor3 = bg,
		FontFace = Theme.font.bodyBold,
		TextSize = Theme.size.textMin,
		TextColor3 = fg,
		Text = "",
		LayoutOrder = order,
		Parent = ui.chips,
	})
	Kit.corner(c, UDim.new(0.3, 0))
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = c })
	return c
end

-- The detail's stars chip (CNT-02): the drawn star (never a glyph: Ui.spec lint) in the chip's left
-- padding, the count as its text; layoutStats adds PetLook.starChipExtra to the measured width.
local function starsIcon(c: TextLabel)
	local S = Variants.STAR
	local pad = c:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingLeft = UDim.new(0, 8 + PetLook.starChipExtra())
	end
	local box = Kit.new("Frame", {
		Name = "Star",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(0, -S.chipGap, 0.5, 0),
		Size = UDim2.fromOffset(S.chipIcon, S.chipIcon),
		BackgroundTransparency = 1,
		Parent = c,
	})
	ICONS.Star(box, P.stroke, P.coins)
end

-- The Following strip's tiles and swap mode's catcher (rev 126).
local function buildStrip(body: ScrollingFrame)
	-- rev 126: the Following strip, built before the grid so its tiles are the first selectable row
	-- (HudController selects the panel's first selectable button on a gamepad); placed by applyLayout
	ui.strip = Kit.new("Frame", {
		Name = "Following",
		BackgroundTransparency = 1,
		ZIndex = 13, -- over swap mode's catcher (12)
		Parent = body,
	})
	for i = 1, PlaceLogic.MAX_SLOTS do
		local button = Kit.new("TextButton", {
			Name = `Tile{i}`,
			BackgroundColor3 = P.panelLight,
			AutoButtonColor = false,
			Text = "",
			Selectable = false,
			Visible = false,
			ZIndex = 13,
			Parent = ui.strip,
		})
		button:SetAttribute("Slot", i)
		Kit.corner(button)
		Kit.frost(button, P.frost, true)
		local rim = button:FindFirstChildOfClass("UIStroke") :: UIStroke
		rim.Thickness = 3
		Kit.press(button)
		local glow = Kit.new("Frame", {
			Name = "Glow",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = P.coins,
			BackgroundTransparency = 0.8,
			Visible = false,
			ZIndex = 13,
			Parent = button,
		})
		Kit.corner(glow)
		local art = Kit.new("Frame", {
			Name = "Art",
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
			BackgroundTransparency = 1,
			ZIndex = 14,
			Parent = button,
		})
		-- an empty owned slot: a plain "+" drawn from two bars (no text)
		local plus = Kit.new("Frame", {
			Name = "Plus",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.42, 0.42),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 14,
			Parent = button,
		})
		shape(plus, 0.5, 0.5, 1, 0.2, P.frost, 0.5).ZIndex = 14
		shape(plus, 0.5, 0.5, 0.2, 1, P.frost, 0.5).ZIndex = 14
		local dim = Kit.new("Frame", {
			Name = "Dim",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromHex("#0B1220"),
			BackgroundTransparency = 0.45,
			Visible = false,
			ZIndex = 15,
			Parent = button,
		})
		Kit.corner(dim)
		ui.tiles[i] = {
			button = button,
			rim = rim,
			art = art,
			glow = glow,
			plus = plus,
			dim = dim,
			viewport = nil,
			twinkle = nil,
			key = "",
			id = nil,
		}
		button.Activated:Connect(function()
			tapTile(i)
		end)
	end
	-- swap mode: a tap anywhere in the body but the strip cancels it (no text, nothing drawn)
	ui.catcher = Kit.new("TextButton", {
		Name = "SwapCancel",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Visible = false,
		ZIndex = 12,
		Parent = body,
	})
	ui.catcher.Activated:Connect(function()
		if st.swapId then
			quickApply({ action = "cancel" })
		end
	end)
end

-- The list: the toolbar (Filter, its chips and popover, the count), the top row's actions, the card
-- grid and its empty line.
local function buildList(body: ScrollingFrame)
	ui.scroller = Kit.new("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = CollectionLayout.SCROLLBAR,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Selectable = false,
		Parent = body,
	})
	ui.tools = Kit.new("Frame", { Name = "Toolbar", BackgroundTransparency = 1, Parent = ui.scroller })
	-- spec rev 152: one Filter button (a drawn three-line mark and the word) opens the popover with the
	-- old header's rarity and zone buttons
	ui.filterButton = toolButton("Filter", T.filter, P.panelLight)
	ui.filterPad = Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 40),
		PaddingRight = UDim.new(0, 12),
		Parent = ui.filterButton,
	}) :: UIPadding
	-- PET-03: applyLayout centres it in the strip row's square (no word there)
	local mark = Kit.new("Frame", {
		Name = "Mark",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -28, 0.5, 0),
		Size = UDim2.fromOffset(20, 16),
		BackgroundTransparency = 1,
		Parent = ui.filterButton,
	})
	shape(mark, 0.5, 0.12, 1, 0.22, P.text, 0.5)
	shape(mark, 0.5, 0.5, 0.66, 0.22, P.text, 0.5)
	shape(mark, 0.5, 0.88, 0.32, 0.22, P.text, 0.5)
	ui.filterMark = mark
	ui.filterButton.Activated:Connect(function()
		CollectionController.setFilterOpen(not st.filterOpen)
	end)
	ui.filterChips[1] = filterChip("RarityChip", 1)
	ui.filterChips[2] = filterChip("ZoneChip", 2)
	ui.filterChips[3] = filterChip("VariantChip", 3)
	ui.filterChips[4] = filterChip("TypeChip", 4)
	ui.filterChips[5] = filterChip("SortChip", 5)
	ui.filterChips[5].BackgroundColor3 = P.button
	-- the popover over the body (a tap outside it closes it; the catcher sits under it)
	ui.popoverCatcher = Kit.new("TextButton", {
		Name = "FilterClose",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Visible = false,
		ZIndex = 20,
		Parent = body,
	})
	ui.popoverCatcher.Activated:Connect(function()
		CollectionController.setFilterOpen(false)
	end)
	ui.popover = Kit.new("Frame", {
		Name = "FilterMenu",
		BackgroundColor3 = P.panel,
		Visible = false,
		ZIndex = 21,
		Parent = body,
	})
	Kit.corner(ui.popover)
	Kit.new("UIStroke", {
		Color = Kit.ICE_RIM,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = ui.popover,
	})
	-- PET-03: the pet count, the popover's first line where the Filter sits on the strip's row
	ui.popoverCount = Kit.label({
		Name = "Count",
		TextSize = Theme.size.textMin,
		TextColor3 = P.textMuted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Visible = false,
		ZIndex = 22,
		Parent = ui.popover,
	})
	ui.rarityButton = toolButton("RarityFilter", T.allRarities, P.panelLight, ui.popover)
	ui.zoneButton = toolButton("ZoneFilter", T.allZones, P.panelLight, ui.popover)
	ui.variantButton = toolButton("VariantFilter", T.allVariants, P.panelLight, ui.popover)
	ui.typeButton = toolButton("TypeFilter", T.allTypes, P.panelLight, ui.popover)
	ui.sortButton = toolButton("Sort", T.sortBy[st.sortMode], P.panel)
	ui.bestButton = toolButton("BestPets", TX.best, P.good)
	ui.tradesButton = toolButton("Trades", T.trades, P.panelLight)
	ui.tradesButton.Visible = false
	ui.keepBestButton = toolButton("KeepBest", T.keepBest, P.button)
	ui.selectAllButton = toolButton("SelectAll", T.selectAll, P.panelLight)
	ui.cancelButton = toolButton("Cancel", T.cancel, P.panelLight)
	ui.releaseSelButton = toolButton("ReleaseSelected", "", P.bad)
	ui.countLabel = Kit.label({
		Name = "Count",
		TextSize = Theme.size.textMin,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = ui.tools,
	})
	ui.tradesButton.Activated:Connect(function()
		if st.mode == "single" then
			TradeController.openHistory() -- closes this panel and opens the history card
		end
	end)
	ui.bestButton.Activated:Connect(function()
		if ui.enabled[ui.bestButton] and st.mode == "single" then
			Net.event("ExhibitAction"):FireServer("auto")
		end
	end)
	ui.keepBestButton.Activated:Connect(function()
		if ui.enabled[ui.keepBestButton] and not ui.keepStep.Visible then
			openKeep()
		end
	end)
	ui.selectAllButton.Activated:Connect(function()
		if st.mode == "multi" and not ui.confirm.Visible and not ui.keepStep.Visible then
			selectAll()
		end
	end)
	ui.cancelButton.Activated:Connect(function()
		if st.mode == "multi" and not ui.confirm.Visible and not ui.keepStep.Visible then
			setMode("single")
		end
	end)
	ui.releaseSelButton.Activated:Connect(function()
		if
			st.mode == "multi"
			and ui.enabled[ui.releaseSelButton]
			and not ui.confirm.Visible
			and not ui.keepStep.Visible
		then
			openConfirm()
		end
	end)
	ui.sortButton.Activated:Connect(CollectionController.cycleSort)
	ui.rarityButton.Activated:Connect(CollectionController.cycleRarity)
	ui.zoneButton.Activated:Connect(CollectionController.cycleZone)
	ui.variantButton.Activated:Connect(CollectionController.cycleVariant)
	ui.typeButton.Activated:Connect(CollectionController.cycleType)

	ui.grid = Kit.new("Frame", {
		Name = "Cards",
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = ui.scroller,
	})
	ui.gridLayout = Kit.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(CollectionLayout.CELL_W, CollectionLayout.CELL_H),
		CellPadding = UDim2.fromOffset(GAP, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = ui.grid,
	})
	ui.emptyLabel = Kit.label({
		Name = "Empty",
		TextSize = Theme.size.textBody,
		TextWrapped = true,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = T.empty,
		Visible = false,
		Parent = ui.scroller,
	})
	ui.scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(queueLoad)
	ui.scroller:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(queueLoad)
end

-- The chosen pet's detail: model, name, chips, stat lines, the place row and actions.
local function buildDetail(body: ScrollingFrame)
	-- detail of the chosen pet: pane (wide) or page (narrow)
	-- a short page (landscape phones) is laid out SHORT_H tall and scrolls (audit B14)
	ui.detail = Kit.new("ScrollingFrame", {
		Name = "Detail",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = CollectionLayout.SCROLLBAR,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Selectable = false,
		Parent = body,
	})
	previewHolder = Kit.new("Frame", {
		Name = "Model",
		BackgroundColor3 = P.panelLight,
		Parent = ui.detail,
	})
	Kit.corner(previewHolder)
	ui.backButton = Kit.textButton("Back", T.back, CollectionLayout.BACK_W, BUTTON, P.panelLight)
	ui.backButton.TextSize = Theme.size.textMin
	ui.backButton.Parent = ui.detail
	ui.backButton.Activated:Connect(closePage)
	ui.titleLabel = Kit.label({
		Name = "PetName",
		FontFace = Theme.font.display,
		TextSize = CollectionLayout.TITLE_TEXT, -- TextSize and TextWrapped: CollectionLayout.stats (layoutStats)
		TextScaled = false,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd, -- a word too wide even at 18 px: one line with an ellipsis
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutoLocalize = false, -- may be a nickname (rev 50)
		Text = "",
		Parent = ui.detail,
	})
	-- rev 50: Rename, a pencil at the name (48 px, the gap rule; CollectionLayout.detail places it);
	-- spec rev 152: a plain pencil without a plate (the name leads, the pencil stays a 48 px target)
	ui.renameButton = Kit.iconButton("Rename", BUTTON, "", P.panelLight)
	ui.renameButton.BackgroundTransparency = 1
	for _, part in ui.renameButton:GetChildren() do
		if part:IsA("UIStroke") or part:IsA("UIGradient") then
			part:Destroy()
		end
	end
	local pencil = ui.renameButton:FindFirstChild("Icon") :: Frame
	RenameStep.pencil(pencil)
	-- visual review 2026-12-08: the pencil at the button's left, so it reads one gap after the name
	-- (the 48 px target reaches right of it)
	pencil.AnchorPoint = Vector2.new(0, 0.5)
	pencil.Position = UDim2.fromScale(0, 0.5)
	ui.renameButton.Parent = ui.detail
	ui.renameButton.Activated:Connect(openRename)
	-- chips and stat lines are placed by layoutStats from measured text (no list layouts)
	ui.chips = Kit.new("Frame", { Name = "Chips", BackgroundTransparency = 1, Parent = ui.detail })
	ui.speciesChip = chip("Species", 0, P.panelLight, P.text)
	ui.speciesChip.AutoLocalize = false
	ui.speciesChip.Visible = false
	ui.rarityChip = chip("Rarity", 1, P.panel, P.text)
	Kit.new("UIStroke", {
		Color = P.text,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		-- inside the chip's measured rect, so the rim never eats into the 12 px gap to its neighbours
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Parent = ui.rarityChip,
	})
	ui.variantChip = chip("Variant", 2, P.panelLight, P.text)
	ui.starsChip = chip("Stars", 3, P.coins, P.stroke)
	starsIcon(ui.starsChip)
	ui.sparkChip = SparkBadge.new({
		name = "Spark",
		height = CollectionLayout.CHIP_H,
		textSize = Theme.size.textMin,
		body = true, -- the chips' measured font (STAT_FONT)
		parent = ui.chips,
	})
	ui.info = Kit.new("ScrollingFrame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = CollectionLayout.SCROLLBAR,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always, -- CollectionLayout.stats keeps the bar's width
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.None, -- CanvasSize: layoutStats
		CanvasSize = UDim2.new(),
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Selectable = false,
		Parent = ui.detail,
	})
	ui.moreButton = toolButton("MoreStats", T.moreStats, P.panelLight, ui.info)
	ui.moreButton.Activated:Connect(CollectionController.toggleStats)
	ui.actionJump = toolButton("ActionJump", T.actionJump, P.panelLight, ui.detail)
	ui.actionJump.Activated:Connect(CollectionController.jumpToActions)
	ui.info.MouseEnter:Connect(function()
		st.overInfo = true
		syncDetailScroll()
	end)
	ui.info.MouseLeave:Connect(function()
		st.overInfo = false
		syncDetailScroll()
	end)
	ui.info:GetPropertyChangedSignal("Visible"):Connect(function()
		if not ui.info.Visible then
			st.overInfo = false
			syncDetailScroll()
		end
	end)
	for i, name in { "Follow", "Base", "Store", "Lock", "Evolve", "Release" } do
		local b = Kit.textButton(name, "", 0, BUTTON)
		b.TextSize = Theme.size.textMin
		b.TextWrapped = true
		b.Parent = ui.detail
		ui.detailButtons[i] = b
		if i <= PLACE_STORE then
			-- the current place: highlighted (CollectionController.refreshActions) with this outline
			ui.placeMarks[b] = Kit.new("UIStroke", {
				Color = P.frost,
				Thickness = 3,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Enabled = false,
				Parent = b,
			}) :: UIStroke
		end
		b.Activated:Connect(function()
			onDetail(i)
		end)
	end
	ui.hintLabel = Kit.label({
		Name = "Hint",
		TextSize = Theme.size.textBody,
		TextWrapped = true,
		TextColor3 = P.textMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Visible = false,
		Parent = ui.detail,
	})
end

-- The in-panel status line.
local function buildStatus(body: ScrollingFrame)
	-- in-panel status line (toasts sit under the panel's dim)
	ui.statusPlate = Kit.new("Frame", {
		Name = "Status",
		BackgroundColor3 = P.panel,
		Visible = false,
		ZIndex = 15,
		Parent = body,
	})
	ui.statusPlate:SetAttribute("KitTransient", true)
	Kit.corner(ui.statusPlate)
	Kit.frost(ui.statusPlate, P.frost, true)
	ui.statusLabel = Kit.label({
		Name = "Text",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, 0),
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		ZIndex = 16,
		Parent = ui.statusPlate,
	})
end

-- The release / evolve confirm step.
local function buildConfirm(body: ScrollingFrame)
	-- confirm step: covers the body and takes every tap until answered
	ui.confirm = Kit.new("Frame", {
		Name = "Confirm",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = P.panel,
		BackgroundTransparency = 0, -- B68 D5: opaque, nothing under it ghosts through
		Active = true,
		Visible = false,
		ZIndex = 20,
		Parent = body,
	})
	-- B68 D5: square corners over the body (a rounded corner let a card's rim peek out)
	-- parts placed by applyLayout (CollectionLayout.confirm: sized to the body, stacked when narrow)
	ui.confirmTitle = Kit.label({
		Name = "Title",
		FontFace = Theme.font.display,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		ZIndex = 22,
		Parent = ui.confirm,
	})
	ui.confirmBody = Kit.label({
		Name = "Body",
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = T.confirmBody,
		ZIndex = 22,
		Parent = ui.confirm,
	})
	ui.confirmPrecious = Kit.label({
		Name = "Precious",
		TextSize = Theme.size.textMin,
		TextColor3 = P.heat,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		ZIndex = 22,
		Parent = ui.confirm,
	})
	ui.confirmKeep = Kit.textButton("Keep", T.keep, CollectionLayout.CONFIRM_W, BUTTON, P.panelLight)
	ui.confirmKeep.ZIndex = 22
	ui.confirmKeep.Parent = ui.confirm
	-- the "yes" button serves both steps (release / evolve); its text and colour follow the step
	ui.confirmYes = Kit.textButton("ConfirmRelease", T.release, CollectionLayout.CONFIRM_W, BUTTON, P.bad)
	ui.confirmYes.ZIndex = 22
	ui.confirmYes.Parent = ui.confirm
	ui.confirmKeep.Activated:Connect(function()
		ui.confirm.Visible = false
		st.evolveIds = nil
	end)
	ui.confirmYes.Activated:Connect(function()
		if os.clock() - st.confirmAt < CONFIRM_ARM then
			return -- a double tap on Evolve must not also confirm
		end
		if st.confirmKind == "evolve" then
			sendEvolve()
		else
			sendRelease()
		end
	end)
end

-- The rename step (rev 50).
local function buildRenameStep(body: ScrollingFrame)
	-- rename step (rev 50): covers the body like the confirm step (UI/RenameStep, Logic/RenameLayout)
	ui.renameStep = RenameStep.new({
		parent = body,
		scale = uiScale,
		submit = function(name: string)
			if st.renameId then
				Net.event("PetRename"):FireServer(st.renameId, name)
			end
		end,
		closed = function()
			st.renameId = nil
			local selectedNow = GuiService.SelectedObject
			if selectedNow and selectedNow:IsDescendantOf(ui.renameStep.frame) then
				GuiService.SelectedObject = if ui.renameButton.Visible then ui.renameButton else nil
			end
		end,
	})
end

-- The Keep best step (QLT-02).
local function buildKeepStep(body: ScrollingFrame)
	-- Keep best step (QLT-02): covers the body like the confirm step; parts placed by applyLayout
	ui.keepStep = Kit.new("ScrollingFrame", {
		Name = "KeepBest",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = P.panel,
		BackgroundTransparency = 0, -- B68 D5: opaque, nothing under it ghosts through
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = CollectionLayout.SCROLLBAR,
		CanvasSize = UDim2.new(),
		Active = true,
		Visible = false,
		ZIndex = 20,
		Parent = body,
	})
	-- B68 D5: square corners over the body (a rounded corner let a card's rim peek out)
	ui.keepTitle = Kit.label({
		Name = "Title",
		FontFace = Theme.font.display,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = T.keepTitle,
		ZIndex = 22,
		Parent = ui.keepStep,
	})
	local function stepButton(name: string, text: string, color: Color3): TextButton
		local b = Kit.textButton(name, text, 0, BUTTON, color)
		b.TextSize = Theme.size.textMin
		b.TextWrapped = true
		b.ZIndex = 22
		b.Parent = ui.keepStep
		return b
	end
	for i, k in SparkDisplay.KEEP_CHOICES do
		local b = stepButton(`Keep{k}`, string.format(T.keepN, k), P.panelLight)
		ui.keepButtons[i] = b
		b.Activated:Connect(function()
			st.keepK = k
			refreshKeep()
		end)
	end
	ui.keepRarityButton = stepButton("UpTo", "", P.panel)
	ui.keepRarityButton.Activated:Connect(function()
		-- the next rarity, wrapping (Keep best never selects above it)
		local at = 1
		for i, r in Rarities.list do
			if r.id == st.keepRarity then
				at = i
			end
		end
		st.keepRarity = Rarities.list[at % #Rarities.list + 1].id
		refreshKeep()
	end)
	ui.keepTopButton = stepButton("IncludeTop", T.keepTop, P.panelLight)
	-- the tick sits in the button's left padding; the text keeps clear of it
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 34), PaddingRight = UDim.new(0, 6), Parent = ui.keepTopButton })
	ui.keepTopCheck = badge(ui.keepTopButton, "Tick", "Check", P.good, 22, 0)
	ui.keepTopCheck.AnchorPoint = Vector2.new(0, 0.5)
	ui.keepTopCheck.Position = UDim2.new(0, -28, 0.5, 0)
	ui.keepTopCheck.ZIndex = 23
	ui.keepTopButton.Activated:Connect(function()
		st.keepTop = not st.keepTop
		refreshKeep()
	end)
	ui.keepPreview = Kit.label({
		Name = "Preview",
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		ZIndex = 22,
		Parent = ui.keepStep,
	})
	ui.keepCancel = stepButton("KeepCancel", T.cancel, P.panelLight)
	ui.keepSelect = stepButton("KeepSelect", T.keepSelect, P.bad)
	ui.keepCancel.Activated:Connect(function()
		ui.keepStep.Visible = false
		if GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = ui.keepBestButton
		end
	end)
	ui.keepSelect.Activated:Connect(applyKeep)
end

-- FOL-06 shares the tab frame with Pets. It can open first, before the pet grid exists.
local function buildBuildsStep(body: ScrollingFrame)
	ui.buildsStep = body
	EffectsPanel.mount(body, false)
	body.AutomaticCanvasSize = Enum.AutomaticSize.None
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollBarThickness = CollectionLayout.SCROLLBAR
	local function buildButton(name: string, text: string, color: Color3): TextButton
		local b = Kit.textButton(name, text, 0, BUTTON, color)
		b.TextSize = Theme.size.textMin
		b.TextWrapped = true
		b.ZIndex = 22
		b.Parent = ui.buildsStep
		return b
	end
	for k, kind in BUILD_KINDS do
		local word = if kind == "follow" then T.follow else T.base
		ui.buildLabels[k] = Kit.label({
			Name = `{word}Label`,
			TextSize = Theme.size.textMin,
			Text = word,
			ZIndex = 22,
			Parent = ui.buildsStep,
		})
		ui.buildCards[k] = {}
		ui.buildSets[k] = {}
		ui.buildSaves[k] = {}
		ui.buildClears[k] = {}
		for i = 1, LoadoutLogic.SETS do
			ui.buildCards[k][i] = BuildPreview.new(body, i, word)
			local b = buildButton(`{word}{i}`, T.buildEmpty, P.button)
			-- the build in place now: recessed with an ice outline (refreshBuilds), as the place row's mark
			ui.buildMarks[b] = Kit.new("UIStroke", {
				Color = P.frost,
				Thickness = 3,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Enabled = false,
				Parent = b,
			}) :: UIStroke
			b.Activated:Connect(function()
				CollectionController.tapBuild(k, i)
			end)
			ui.buildSets[k][i] = b
			local save = buildButton(`{word}Save{i}`, T.buildSave, P.panelLight)
			save.Activated:Connect(function()
				CollectionController.saveBuild(k, i)
			end)
			ui.buildSaves[k][i] = save
			local clear = buildButton(`{word}Clear{i}`, T.buildClear, P.bad)
			clear.Activated:Connect(function()
				CollectionController.clearBuild(k, i)
			end)
			ui.buildClears[k][i] = clear
		end
	end
	local probe = Kit.new("Frame", {
		Name = "ScaleProbe",
		Size = UDim2.fromOffset(100, 0),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local function resize()
		local scale = math.max(probe.AbsoluteSize.X / 100, 0.001)
		local w, h = body.AbsoluteSize.X / scale, body.AbsoluteSize.Y / scale
		if w < 2 or h < 2 then
			return
		end
		local Bd = CollectionLayout.builds(w, h)
		ui.buildsStep.CanvasSize = UDim2.fromOffset(0, Bd.canvas)
		for k = 1, 2 do
			place(ui.buildLabels[k], Bd.labels[k])
			for i = 1, LoadoutLogic.SETS do
				BuildPreview.layout(ui.buildCards[k][i], Bd.cards[k][i])
				place(ui.buildSets[k][i], Bd.sets[k][i])
				place(ui.buildSaves[k][i], Bd.saves[k][i])
				place(ui.buildClears[k][i], Bd.clears[k][i])
			end
		end
		task.defer(showBuildModels)
	end
	ui.resizeBuilds = resize
	body:GetPropertyChangedSignal("CanvasPosition"):Connect(showBuildModels)
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
end

local function build(body: ScrollingFrame)
	-- the panel host gives a ScrollingFrame; this panel places its own parts (CollectionLayout), so the
	-- host frame does not scroll: the cards, the detail lines and the narrow list scroll inside it
	ui.host = body
	EffectsPanel.mount(body, true)
	body.ScrollingEnabled = false
	body.AutomaticCanvasSize = Enum.AutomaticSize.None
	body.CanvasSize = UDim2.new()
	body.ScrollBarThickness = 0
	ui.probe = Kit.new("Frame", {
		Name = "ScaleProbe",
		Size = UDim2.fromOffset(100, 100),
		BackgroundTransparency = 1,
		Parent = body,
	})

	-- the parts, in this order (the strip's tiles are the panel's first selectable row)
	buildStrip(body)
	buildList(body)
	buildDetail(body)
	buildStatus(body)
	buildConfirm(body)
	buildRenameStep(body)
	buildKeepStep(body)

	local function relayout()
		st.layoutKey = ""
		refresh()
	end
	ui.placePrivate = PrivateCard.bind(ui.scroller, relayout, function()
		return isOpen()
			and st.mode == "single"
			and ui.scroller.Visible
			and not st.filterOpen
			and not st.swapId
			and not ui.confirm.Visible
			and not ui.keepStep.Visible
			and not ui.renameStep.isOpen()
	end)
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	ui.probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

	st.built = true
	refresh()
end

function CollectionController.init()
	HudController.registerPanel(PANEL, build, CollectionLayout.panelRect)
	HudController.registerPanel("Builds", buildBuildsStep)
	HudController.setTabs({ PANEL, "Builds" })
end

function CollectionController.start(_snapshot: { [string]: any })
	ProfileController.onChanged(function(what: string)
		if what == "pets" or what == "state" then
			st.dirty = true
			if HudController.isOpen() == "Builds" then
				refreshBuilds()
			elseif isOpen() then
				refreshEffects()
				refresh()
			end
		end
	end)
	-- rev 126: the strip's tiles are current before HudController picks the gamepad's first selectable
	-- button (listeners run before it), so a follower set while the panel was closed is the first stop
	HudController.onOpen(function(name: string)
		if name == "Builds" then
			st.buildsAt = os.clock()
			ui.buildsStep.CanvasPosition = Vector2.zero
			refreshBuilds()
		elseif name == PANEL and st.built then
			-- Reset before the first tap. Polling the open edge on Heartbeat could
			-- close the detail a player had already selected on a narrow screen.
			refreshEffects()
			st.mode = "single"
			st.swapId = nil -- rev 126
			table.clear(st.selected)
			ui.confirm.Visible = false
			ui.keepStep.Visible = false
			ui.renameStep.close()
			st.evolveIds = nil
			st.pageOpen = false
			st.layoutKey = ""
			CollectionController.setFilterOpen(false) -- spec rev 152
			st.hoverId = nil
			refresh()
		end
		if name ~= "Builds" then
			cancelClear()
			showBuildModels()
		end
	end)
	HudController.onClose(function()
		if isOpen() then
			clearPreview()
		end
		EffectsPanel.hide()
		cancelClear()
		task.defer(showBuildModels)
	end)
	local player = Players.LocalPlayer
	if player then
		-- the on-show line's bonus (Exhibit publishes IncomeMult on its 1 Hz tick)
		player:GetAttributeChangedSignal("IncomeMult"):Connect(function()
			if st.built and isOpen() then
				refreshDetail()
			end
		end)
	end
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if type(payload) ~= "table" then
			return
		end
		if kind == "petRelease" then
			st.waitingSince = nil
			local released = tonumber(payload.released) or 0
			local kept = tonumber(payload.kept) or 0
			if st.built then
				setMode("single")
				status(
					if kept > 0
						then string.format(T.released, released, kept)
						else string.format(T.releasedAll, released)
				)
			end
		elseif kind == "petEvolve" then
			-- PET-02: the server evolved; the new record arrives by PetsSync (before or after this)
			st.waitingSince = nil
			local stars = tonumber(payload.stars) or 0
			if st.built then
				st.pendingFocus = if type(payload.id) == "string" then payload.id else nil
				setMode("single")
				if isOpen() then
					status(string.format(T.evolved, stars))
				end
			end
			HudController.reward(string.format(T.evolved, stars), "Collection")
		elseif kind == "exhibit" then
			-- EXH-01: the server placed, took off or rearranged pets (the state sync follows)
			if st.built and isOpen() then
				local slot = tonumber(payload.slot) or 0
				local replaced = if type(payload.replaced) == "string" then pets()[payload.replaced] else nil
				local sp = replaced and PetsConfig.byId[replaced.sp]
				if payload.action == "place" then
					local shown = if sp and replaced then PetNameLogic.title(names()[replaced.id], sp.name) else nil
					status(if shown then string.format(TX.swapped, slot, shown) else string.format(TX.placed, slot))
				elseif payload.action == "remove" then
					status(TX.removed)
				elseif payload.action == "auto" then
					status(if payload.changed then TX.bestDone else TX.bestSame)
				end
			end
		elseif kind == "reject" and payload.remote == "ExhibitAction" then
			if st.built and isOpen() then
				local reason = payload.reason
				status((type(reason) == "string" and UiText.reason[reason]) or UiText.reason.default)
			end
		elseif kind == "petRename" then
			-- rev 50: the server saved the name; the names op carries the filtered text
			if st.built then
				ui.renameStep.done()
				local name = if type(payload.name) == "string" then payload.name else ""
				status(if name ~= "" then string.format(UiText.rename.renamed, name) else UiText.rename.cleared)
			end
		elseif kind == "reject" and payload.remote == "PetRename" then
			if st.built then
				local reason = payload.reason
				local text = (type(reason) == "string" and UiText.reason[reason]) or UiText.reason.default
				if ui.renameStep.isOpen() then
					ui.renameStep.fail(text)
				elseif isOpen() then
					status(text)
				end
			end
		elseif kind == "loadout" then
			-- spec rev 133: the server put a build in place (Save has no line: the build shows as in place)
			if st.built and isOpen() and payload.action == "apply" then
				local text = (T.buildDone :: any)[payload.kind]
				local index = tonumber(payload.index) or 0
				local left = tonumber(payload.left) or 0
				if type(text) == "string" then
					local line = string.format(text, index)
					status(if left > 0 then string.format(T.buildLeft, line, left) else line)
				end
			end
		elseif kind == "reject" and payload.remote == LoadoutLogic.REMOTE then
			closeBuilds()
			if st.built and isOpen() then
				local reason = payload.reason
				status((type(reason) == "string" and UiText.reason[reason]) or UiText.reason.default)
			end
		elseif kind == "reject" and payload.remote == "PetFollow" then
			if st.built and isOpen() then
				local reason = payload.reason
				status((type(reason) == "string" and UiText.followReason[reason]) or UiText.reason.default)
			end
		elseif kind == "reject" and payload.remote == "PetAction" then
			st.waitingSince = nil
			if st.built and isOpen() then
				local reason = payload.reason
				status((type(reason) == "string" and UiText.reason[reason]) or UiText.reason.default)
				refresh() -- re-enables the actions
			end
		end
	end)
	-- Batch mirror updates only. Opening and closing use the HUD callbacks above.
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if HudController.isOpen() == "Builds" then
			for _, cards in ui.buildCards do
				for _, card in cards do
					BuildPreview.step(card, dt)
				end
			end
		end
		if preview.model and st.built and ui.detail.Visible and previewHolder.Visible then
			preview.yaw = (preview.yaw + dt * TURN_SPEED) % (2 * math.pi)
			turnPreview()
		end
		if st.swapId and st.built and ui.strip.Visible and isOpen() then
			pulseStrip() -- rev 126: swap mode
		end
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		if st.dirty and isOpen() then
			refresh()
		end
	end)
	if RunService:IsStudio() then
		-- Studio-only hook (execute_luau on the client runs in its own Lua state, LESSONS CORE-08):
		-- "tap" a pet's card, "press" a detail button (1 Follow, 2 Base, 3 Store, 4 Lock, 5 Evolve,
		-- 6 Release), "state" the place row and the count (FOL-01-AC4); rev 126 (FOL-05): "follow" a card's
		-- toggle, "tile" a strip tile (1-5), "elsewhere" a tap outside the strip in swap mode; the reply adds
		-- strip, countBox, firstCards and debugState().swap. Spec rev 133 (FOL-06): "builds" opens
		-- the Builds step, "build" / "saveBuild" with { kind 1 | 2, build 1..3 } tap a build's number / its Save
		-- (the step ignores taps for 0.35 s after it opens), "closeBuilds"; the reply
		-- adds `builds` (each button's text, enabled, current mark and rect). Spec rev 152:
		-- "filter" opens / closes the Filter popover, "filterRow" 1..4 presses the selected filter
		-- button, "clearChip" 1 | 2 the rarity / zone chip, "release" enters release mode, "single"
		-- leaves it; the reply adds `toolbar` (the Filter button, chips, count, actions, the popover).
		-- PET-03: `toolbar` also carries rowCards, filterBeside, popCount (the popover's count line) and its
		-- box, the list's box and scroll; each of `firstCards` its form (`kind`), box, name and income boxes
		local qa = Instance.new("BindableFunction")
		qa.Name = "PetsQA"
		qa.OnInvoke = function(cmd: string, a: any): any
			if cmd == "tap" and type(a) == "string" then
				CollectionController.tap(a)
			elseif cmd == "press" and type(a) == "number" then
				onDetail(a)
			elseif cmd == "follow" and type(a) == "string" then
				CollectionController.tapFollow(a) -- rev 126: a card's follow toggle
			elseif cmd == "tile" and type(a) == "number" then
				tapTile(a) -- rev 126: a Following strip tile
			elseif cmd == "elsewhere" and ui.catcher and ui.catcher.Visible then
				quickApply({ action = "cancel" }) -- rev 126: a tap outside the strip in swap mode
			elseif cmd == "builds" and st.built then
				if HudController.isOpen() ~= "Builds" then
					HudController.open("Builds")
				end
			elseif cmd == "build" and type(a) == "table" then
				CollectionController.tapBuild(tonumber(a[1]) or 0, tonumber(a[2]) or 0)
			elseif cmd == "saveBuild" and type(a) == "table" then
				CollectionController.saveBuild(tonumber(a[1]) or 0, tonumber(a[2]) or 0)
			elseif cmd == "closeBuilds" and st.built then
				closeBuilds()
			elseif cmd == "moreStats" and st.built and ui.info.Visible and ui.moreButton.Visible then
				CollectionController.toggleStats()
			elseif cmd == "actionJump" and st.built and ui.info.Visible and ui.actionJump.Visible then
				CollectionController.jumpToActions()
			elseif cmd == "sort" and st.built then
				CollectionController.cycleSort()
			elseif cmd == "filter" and st.built then
				CollectionController.setFilterOpen(not st.filterOpen)
			elseif cmd == "filterRow" and type(a) == "number" and st.built and st.filterOpen then
				local press = ({
					CollectionController.cycleRarity,
					CollectionController.cycleZone,
					CollectionController.cycleVariant,
					CollectionController.cycleType,
				})[a]
				if press then
					press()
				end
			elseif cmd == "clearChip" and type(a) == "number" and st.built then
				if ui.filterChips[a] and ui.filterChips[a].Visible then
					CollectionController.clearFilter(a)
				end
			elseif cmd == "release" and st.built then
				startRelease()
			elseif cmd == "single" and st.built then
				setMode("single")
			end
			local out: { [string]: any } = CollectionController.debugState()
			if st.built then
				local row = {}
				for i, button in ui.detailButtons do
					local mark = ui.placeMarks[button] :: UIStroke?
					row[i] = {
						text = button.Text,
						on = ui.enabled[button] == true,
						current = if mark then mark.Enabled else false,
						x = button.AbsolutePosition.X,
						y = button.AbsolutePosition.Y,
						w = button.AbsoluteSize.X,
						h = button.AbsoluteSize.Y,
						textSize = button.TextSize,
						visible = button.Visible,
					}
				end
				out.row = row
				out.count = ui.countLabel.Text
				out.status = ui.statusLabel.Text
				out.statusShown = ui.statusPlate.Visible
				-- rev 126: the strip's tiles, the count line's place and the first cards in grid order
				local stripOut = {}
				for i, tile in ui.tiles do
					local b = tile.button
					stripOut[i] = {
						id = tile.id,
						visible = b.Visible and ui.strip.Visible,
						selectable = b.Selectable,
						pulse = tile.glow.Visible,
						x = b.AbsolutePosition.X,
						y = b.AbsolutePosition.Y,
						w = b.AbsoluteSize.X,
						h = b.AbsoluteSize.Y,
					}
				end
				out.strip = stripOut
				out.countBox = {
					x = ui.countLabel.AbsolutePosition.X,
					y = ui.countLabel.AbsolutePosition.Y,
					w = ui.countLabel.AbsoluteSize.X,
					h = ui.countLabel.AbsoluteSize.Y,
				}
				local order = shownIds()
				local first = {}
				-- PET-03: each card's form and its box, name and income boxes (screen px)
				local function abs(g: GuiObject?): { [string]: number }?
					return if g
						then {
							x = g.AbsolutePosition.X,
							y = g.AbsolutePosition.Y,
							w = g.AbsoluteSize.X,
							h = g.AbsoluteSize.Y,
						}
						else nil
				end
				for i = 1, math.min(8, #order) do
					local card = st.cards[order[i]]
					local t = card and card.toggle
					first[i] = {
						kind = if card then card.kind else nil,
						box = abs(card and card.button),
						name = abs(card and card.nameLabel),
						income = abs(card and card.income),
						nameSize = if card then card.nameLabel.TextSize else nil,
						incomeSize = if card then card.income.TextSize else nil,
						id = order[i],
						following = if t then t:GetAttribute("Following") == true else false,
						state = if t then t:GetAttribute("State") else nil, -- spec rev 152
						toggleShown = if card then card.toggle.Visible and card.togglePlate.Visible else false,
						toggle = if t
							then {
								x = t.AbsolutePosition.X,
								y = t.AbsolutePosition.Y,
								w = t.AbsoluteSize.X,
								h = t.AbsoluteSize.Y,
							}
							else nil,
					}
				end
				out.firstCards = first
				-- spec rev 133: the Builds step
				local function box(g: GuiObject): { [string]: any }
					return {
						x = g.AbsolutePosition.X,
						y = g.AbsolutePosition.Y,
						w = g.AbsoluteSize.X,
						h = g.AbsoluteSize.Y,
					}
				end
				local details: { [string]: any } = {}
				for key, stat in ui.statRows do
					if ui.info.Visible and stat.frame.Visible then
						details[key] = { text = stat.value.Text, box = box(stat.value), fits = stat.value.TextFits }
					end
				end
				out.details = details
				out.info = box(ui.info)
				out.actionJump = if ui.info.Visible and ui.actionJump.Visible then box(ui.actionJump) else nil
				out.moreStats = if ui.info.Visible and ui.moreButton.Visible then box(ui.moreButton) else nil
				if ui.buildsStep then
					local builds: { [string]: any } = {
						open = HudController.isOpen() == "Builds",
						sets = {},
						saves = {},
					}
					for k = 1, 2 do
						builds.sets[k] = {}
						builds.saves[k] = {}
						for i = 1, LoadoutLogic.SETS do
							local b, sv = ui.buildSets[k][i], ui.buildSaves[k][i]
							local r = box(b)
							r.text = b.Text
							r.on = ui.enabled[b] == true
							r.current = ui.buildMarks[b].Enabled
							builds.sets[k][i] = r
							local rs = box(sv)
							rs.on = ui.enabled[sv] == true
							builds.saves[k][i] = rs
						end
					end
					out.builds = builds
				end
				-- spec rev 152: the toolbar and the top row
				local chipsOut = {}
				for i, c in ui.filterChips do
					local r = box(c)
					r.text = c.Text
					r.visible = c.Visible
					chipsOut[i] = r
				end
				local actionsOut = {}
				for _, b in CollectionController.topRow(hasTrades()) do
					local r = box(b)
					r.name = b.Name
					r.text = b.Text
					r.visible = b.Visible
					table.insert(actionsOut, r)
				end
				local rows = {}
				for i, b in { ui.rarityButton, ui.zoneButton, ui.variantButton, ui.typeButton } do
					local r = box(b)
					r.text = b.Text
					rows[i] = r
				end
				out.toolbar = {
					filter = box(ui.filterButton),
					sort = box(ui.sortButton),
					sortMode = st.sortMode,
					sortText = ui.sortButton.Text,
					sortFits = ui.sortButton.TextFits,
					sortNext = PetSort.next(st.sortMode),
					chips = chipsOut,
					count = box(ui.countLabel),
					countShown = ui.countLabel.Visible,
					actions = actionsOut,
					beside = st.actionsBeside,
					pinned = st.toolsPinned,
					popover = if ui.popover.Visible then box(ui.popover) else nil,
					rows = rows,
					wide = st.wide,
					cellW = st.cellW,
					-- PET-03 (spec rev 171)
					rowCards = st.rowCards,
					filterBeside = st.filterBeside,
					popCount = if ui.popoverCount.Visible then ui.popoverCount.Text else nil,
					popCountBox = if ui.popoverCount.Visible then box(ui.popoverCount) else nil,
					list = box(ui.scroller),
					canvasY = ui.scroller.CanvasPosition.Y,
				}
			end
			return out
		end
		qa.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	end
end

-- For checks: what the panel shows.
function CollectionController.debugState(): { [string]: any }
	local count = 0
	for _ in st.cards do
		count += 1
	end
	local evolveText: string? = nil
	if st.built and ui.detail.Visible and ui.detailButtons[ACT_EVOLVE].Visible then
		evolveText = ui.detailButtons[ACT_EVOLVE].Text
	end
	return {
		built = st.built,
		mode = st.mode,
		focus = st.focusId,
		selected = selectedIds(),
		cards = count,
		confirm = if st.built and ui.confirm.Visible then st.confirmKind else nil,
		evolve = evolveText, -- the detail view's Evolve button text, nil when hidden
		evolveIds = st.evolveIds,
		wide = st.wide,
		page = st.pageOpen,
		rename = if st.built and ui.renameStep.isOpen() then st.renameId else nil, -- rev 50: the pet being renamed
		swap = st.swapId, -- rev 126: the pet swap mode waits for
	}
end

return CollectionController
