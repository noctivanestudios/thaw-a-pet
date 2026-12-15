--!strict
-- Exhibits on every pen (GAME_SPEC §4 Exhibit, R7, R8, §11 "exhibits visible to everyone"; EXH-01).
-- Every client draws every player's exhibit from the owner's replicated Player attributes (Exhibit,
-- ExhibitSlots, ExhibitBought, IncomeMult, CollectorStored, IncomePerSec, CollectorCap; written by
-- Systems/Exhibit). Nothing here decides an outcome: the client only draws and sends intent.
--
-- * Pets: the canonical PetBuilder model (Shared/PetDisplay, CNT-02) at the runner's look and its real
--   relative size (spec rev 130: Config/ExhibitSize.baseScale of its world size, capped only by its
--   slot's room, ExhibitLogic.slotRoom), on HubLayout's pedestal tops
--   facing the plaza, with a slow look left and right (ExhibitLogic.idlePivot; only near the camera; the
--   pivot never lifts: the idle bob is PetAnim's per family, ANM-01-AC4).
-- * Tags: a compact two-line tag (name, income/s) over each pet, sized in studs, shown within
--   TAG_RANGE of the camera and fading out from TAG_FADE_FROM; the back row's tags sit higher. One
--   large card in pixels goes over the pet nearest the local character (readable on a phone). Rev 50:
--   a nicknamed pet's tag and card show the owner's nickname (attribute ExhibitNames, filtered by
--   the server), the card's info line then starts with the species.
-- * Locked pedestals carry a frost cube with their price (Coin slots), "Exhibit Pass" or "VIP slot"
--   written on its front face (SurfaceGui, no floating label); empty active pedestals say "Empty" on
--   the pedestal's front face. On the local player's own pen the next Coin slot has a Buy slot
--   prompt (ExhibitAction "buySlot"); the collector has a live counter for everyone and a Collect
--   prompt (C / ButtonX, also the Collect input action) for its owner.
-- * Never overlapping (owner review 2026-12-04): every 0.1 s the labels are projected to the screen
--   and ExhibitLogic.declutter hides any label that would overlap a nearer one (the focus card and
--   the collector boards are pinned).
-- * Streaming-safe: everything is client-local at HubLayout positions and shows only while the pen's
--   pedestal / collector parts are streamed in; bases far from the camera are not built at all.
-- * Phone budget: pens within 130 studs of the camera only (kept to 170), at most 6 of them, the
--   nearest (spec rev 112, 16 pens: Logic/CrowdBudget.exhibitPens), no pet shadows, a pen is
--   redrawn only when its attributes change, and only the ANIM_MAX nearest pets move (30 Hz).

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyLogic = require(Shared.Logic.EconomyLogic)
local ExhibitLogic = require(Shared.Logic.ExhibitLogic)
local CrowdBudget = require(Shared.Logic.CrowdBudget)
local FeedbackLogic = require(Shared.Logic.FeedbackLogic)
local PetNameLogic = require(Shared.Logic.PetNameLogic)
local ShopLogic = require(Shared.Logic.ShopLogic)
local PetLook = require(Shared.Logic.PetLook)
local PetsConfig = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local UiText = require(Shared.Config.UiText)
local HubLayout = require(Shared.HubLayout)
local Theme = require(Shared.Theme)
local Format = require(Shared.Format)
local Net = require(Shared.Net)
local PetDisplay = require(Shared.PetDisplay)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local SparkDisplay = require(Shared.Config.SparkDisplay)
local PetAnim = require(Shared.Logic.PetAnim)
local PetAnimController = require(script.Parent.PetAnimController)
local PetVisibility = require(Shared.Logic.PetVisibility)
local exhibitView = PetVisibility.new()
local SettingsController = require(script.Parent.SettingsController)
local GlintController = require(script.Parent.GlintController)
local HudController = require(script.Parent.HudController)
local InputController = require(script.Parent.InputController)
local ProfileController = require(script.Parent.ProfileController)

local ExhibitController = {}
ExhibitController.order = 45

local T = UiText.exhibit
local P = Theme.palette

-- which pens build their exhibit: CrowdBudget.exhibitPens (EXHIBIT_BUILD 130 studs from the camera to a
-- pen's centre, kept to EXHIBIT_DROP 170 for memory on phones, at most EXHIBIT_PENS 6; pens are 52 apart)
local ANIM_DIST = 60 -- pets closer than this to the camera bob and turn ...
local ANIM_MAX = 12 -- ... the nearest ones only
local ANIM_STEP = 1 / 30
local FOCUS_RANGE = 11 -- the pet nearest the character within this range gets the large card
local SYNC_EVERY = 0.25
local TEXT_EVERY = 0.1
-- pet tag size in studs (2 lines; 4.67 studs between pedestals); its height bounds a slot's room
local TAG_W, TAG_H = 3.6, ExhibitLogic.TAG_H
local TAG_NAME_ROW = 0.56 -- the name row's share of the tag height (the income line below)
local TAG_PLATE_GAP = 0.12 -- studs between the name and the Spark plate
local LABEL_RANGE = 45 -- face labels (prices, Empty) show within this many studs
local LABEL_PAD = 4 -- pixels kept free round every shown label
local FOCUS_UP = 1 -- the focus card sits this far above a pet's tag position
local FOCUS_W, FOCUS_H = 250, 100 -- the focus card's size (px)
local BOARD_MAX = 90
local BOARD_W, BOARD_H, BOARD_UP = 6.5, 2.4, 3.6
local FACE_CORNERS = { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) }
local PROMPT_RANGE = 10 -- below the server's ExhibitLogic.COLLECT_RANGE
local COLLECT_DEBOUNCE = 0.6
local ICE = Theme.world.iceDefault

type SlotView = {
	slot: number,
	top: CFrame, -- pedestal top centre, facing the plaza
	key: string, -- what is drawn ("" = nothing yet)
	desc: ExhibitLogic.Desc?,
	mult: number,
	anchor: Part?, -- the pet tag's centre
	model: Model?,
	tag: BillboardGui?,
	tagName: TextLabel?,
	tagLine: TextLabel?,
	tagPlate: Frame?, -- the Spark grade's plate right of the name (QLT-02; nil without a grade)
	nick: string?, -- rev 50: the owner's nickname for this pet, filtered by the server (ExhibitNames)
	fade: number, -- the tag's current text transparency
	lock: Part?,
	plaque: Part?, -- "Empty" on the pedestal's front face
	label: SurfaceGui?, -- the price / pass / VIP / Empty text on `lock` or `plaque`
	prompt: ProximityPrompt?,
	height: number,
	idleRadius: number,
	phase: number,
	present: boolean,
}

type BaseView = {
	index: number,
	player: Player,
	slots: { [number]: SlotView },
	built: boolean,
	board: Part?,
	amount: TextLabel?,
	rate: TextLabel?,
	collectPrompt: ProximityPrompt?,
	burst: ParticleEmitter?,
	storedAt: number,
	sig: string, -- the attributes last drawn ("" = draw again)
}

local localPlayer = Players.LocalPlayer
local folder: Folder = nil :: any
local watched: { [Player]: { RBXScriptConnection } } = {}
local views: { [Player]: BaseView } = {}
local animated: { SlotView } = {}
local animAcc = 0
local focusGui: BillboardGui = nil :: any
local focusName: TextLabel = nil :: any
local focusInfo: TextLabel = nil :: any
local focusRate: TextLabel = nil :: any
local focusPlate: SparkBadge.Badge = nil :: any -- QLT-02: the focused pet's Spark grade
local focused: SlotView? = nil
local lastCollect = 0

local function num(v: any, default: number): number
	return if type(v) == "number" and v == v then v else default
end

local function cameraPos(): Vector3
	local cam = Workspace.CurrentCamera
	return if cam then cam.CFrame.Position else Vector3.zero
end

local function flat(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- The pen's streamed-in parts (nil while streamed out).
local function baseParts(index: number): Instance?
	local world = Workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local bases = hub and hub:FindFirstChild("Bases")
	return bases and bases:FindFirstChild(`Base{index}`)
end

local function anchorPart(name: string, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.4, 0.4, 0.4)
	p.CFrame = cf
	return p
end

local function textLabel(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.TextScaled = true
	l.FontFace = Theme.font.bodyBold
	l.TextColor3 = P.text
	l.TextStrokeColor3 = P.stroke
	l.TextStrokeTransparency = 0.35
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

-- A billboard sized in studs (it shrinks with distance like the world, so tags never overlap).
local function studsBoard(
	parent: Instance,
	name: string,
	w: number,
	h: number,
	up: number,
	maxDist: number
): BillboardGui
	local g = Instance.new("BillboardGui")
	g.Name = name
	g.Size = UDim2.fromScale(w, h)
	g.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	g.MaxDistance = maxDist
	g.LightInfluence = 0
	-- not AlwaysOnTop: Studio captures (visual QA) skip AlwaysOnTop billboards (LESSONS 2026-12-03)
	g.AlwaysOnTop = false
	g.Parent = parent
	return g
end

local function variantName(va: string): string
	return string.upper(string.sub(va, 1, 1)) .. string.sub(va, 2)
end

local function rarityOf(sp: string): Rarities.Rarity
	local species = PetsConfig.byId[sp]
	return (species and Rarities.byId[species.rarity]) or Rarities.list[1]
end

local function petIncome(desc: ExhibitLogic.Desc, mult: number): number
	local species = PetsConfig.byId[desc.sp]
	if not species then
		return 0
	end
	return EconomyLogic.petIncome(desc :: any, species) * mult
end

-- Slots -------------------------------------------------------------------------------------------

local function clearSlot(sv: SlotView)
	if focused == sv then
		focused = nil
		focusGui.Adornee = nil :: any
		focusGui.Enabled = false
	end
	GlintController.remove(sv.model)
	for _, inst in { sv.model, sv.anchor, sv.lock, sv.plaque } :: { Instance? } do
		if inst then
			inst:Destroy()
		end
	end
	sv.model, sv.anchor, sv.lock, sv.plaque, sv.prompt = nil, nil, nil, nil, nil
	sv.tag, sv.tagName, sv.tagLine, sv.label = nil, nil, nil, nil
	sv.tagPlate = nil
	sv.fade = 0
	sv.desc = nil
	sv.key = ""
end

local function setPresent(sv: SlotView, present: boolean)
	sv.present = present
	local parent = if present then folder else nil
	for _, inst in { sv.model, sv.anchor, sv.lock, sv.plaque } :: { Instance? } do
		if inst and inst.Parent ~= parent then
			inst.Parent = parent
		end
	end
end

local function petTagText(sv: SlotView): string
	local desc = sv.desc
	if not desc then
		return ""
	end
	return string.format(T.rate, ExhibitLogic.incomeText(petIncome(desc, sv.mult)))
end

local function buildPet(sv: SlotView, descText: string, mult: number)
	local desc = ExhibitLogic.parseDescriptor(descText)
	local species = desc and PetsConfig.byId[desc.sp]
	if not desc or not species then
		return
	end
	-- its real relative size, capped by this slot's room (spec rev 130), through Logic/PetLook like every
	-- pet view (CNT-02)
	local look = PetLook.describe({ sp = desc.sp, sz = desc.sz, va = desc.va, stars = desc.stars }, "exhibit", sv.slot)
	if not look then
		return
	end
	local model = PetDisplay.model(look)
	model.Name = `ExhibitPet{sv.slot}`
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false -- up to 14 pets a pen: shadows are the costliest part on phones
		end
	end
	model:PivotTo(sv.top)
	local h = model:GetAttribute("Height")
	sv.height = if type(h) == "number" then h * model:GetScale() else 3
	-- Bound the whole slot, including the sway, once per model change.
	local room = ExhibitLogic.slotRoom(sv.slot)
	sv.idleRadius = Vector3.new(room.halfWidth, sv.height / 2, room.halfLength).Magnitude + 0.25
	sv.model = model
	sv.desc = desc
	sv.mult = mult
	-- the anchor is the tag's centre, above the head (layoutTags lifts the back row clear of the front)
	local up = sv.height + ExhibitLogic.TAG_GAP + TAG_H / 2
	local anchor = anchorPart(`Tag{sv.slot}`, sv.top + Vector3.new(0, up, 0))
	local tag = studsBoard(anchor, "Tag", TAG_W, TAG_H, 0, ExhibitLogic.TAG_RANGE)
	local rarity = rarityOf(desc.sp)
	-- "Name  [B]": the grade on its neutral plate right of the name (QLT-02; none without a grade;
	-- rev 45, owner: off, the grade shows only in the Pets panel)
	local plate = if SparkDisplay.SHOW_IN_WORLD then SparkBadge.world(tag, desc.sk) else nil
	local nameShare = 1
	if plate then
		local plateH = TAG_NAME_ROW * TAG_H * SparkDisplay.WORLD_ROW
		local w = plateH * SparkDisplay.WORLD_ASPECT
		plate.Size = UDim2.fromScale(w / TAG_W, plateH / TAG_H)
		plate.Position = UDim2.fromScale(1 - w / TAG_W, (TAG_NAME_ROW - plateH / TAG_H) / 2)
		nameShare = 1 - (w + TAG_PLATE_GAP) / TAG_W
	end
	sv.tagPlate = plate
	sv.tagName = textLabel(tag, "PetName", {
		Size = UDim2.fromScale(nameShare, TAG_NAME_ROW),
		FontFace = Theme.font.display,
		TextColor3 = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color,
		Text = species.name,
	})
	sv.tagLine = textLabel(tag, "Income", {
		Position = UDim2.fromScale(0, 0.58),
		Size = UDim2.fromScale(1, 0.42),
		TextColor3 = P.coins,
		Text = petTagText(sv),
	})
	sv.tag = tag
	sv.fade = 0
	sv.anchor = anchor
	GlintController.add(model, desc.sk) -- S and S+ glint (QLT-02 AC5)
	-- no star badge on the pedestal and no star count on the tag or the focus card: spec rev 87 (owner
	-- 2026-12-05: no evolution number next to a pet's name in the world; stars show in the Pets panel)
end

-- Text written on a part's front face (the side facing the plaza): no floating label to overlap.
local function faceLabel(sv: SlotView, part: BasePart, line1: string, color: Color3, line2: string?)
	local g = Instance.new("SurfaceGui")
	g.Name = "Label"
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.LightInfluence = 0
	g.MaxDistance = LABEL_RANGE
	g.AlwaysOnTop = false
	textLabel(g, "Line1", {
		Position = UDim2.fromScale(0.05, if line2 then 0.1 else 0.08),
		Size = UDim2.fromScale(0.9, if line2 then 0.46 else 0.84),
		FontFace = Theme.font.display,
		TextColor3 = color,
		Text = line1,
	})
	if line2 then
		textLabel(g, "Line2", {
			Position = UDim2.fromScale(0.05, 0.58),
			Size = UDim2.fromScale(0.9, 0.32),
			Text = line2,
		})
	end
	g.Parent = part
	sv.label = g
end

-- "Empty": a thin invisible plate on the pedestal's front face (pedestals are 3.2 x 0.8 x 3.2).
local function buildPlaque(sv: SlotView)
	local plate = anchorPart(`Plaque{sv.slot}`, sv.top * CFrame.new(0, -0.4, -1.63))
	plate.Size = Vector3.new(3, 0.66, 0.05)
	sv.plaque = plate
	faceLabel(sv, plate, T.empty, P.textMuted, nil)
end

local function buildLock(sv: SlotView)
	local cube = Instance.new("Part")
	cube.Name = `Frost{sv.slot}`
	cube.Anchored = true
	cube.CanCollide = false
	cube.CanQuery = false
	cube.CanTouch = false
	cube.CastShadow = false
	cube.Material = Enum.Material.Ice
	cube.Color = ICE
	cube.Transparency = 0.3
	cube.Size = Vector3.new(2.7, 2, 2.7)
	cube.CFrame = sv.top * CFrame.new(0, 1.02, 0)
	sv.lock = cube
end

local function requestBuySlot(level: number, price: number)
	local coins = num(ProfileController.state.coins, 0)
	if coins < price then
		HudController.toast(string.format(UiText.upgrades.needMore, Format.coins(price - coins)), "bad")
		return
	end
	Net.event("ExhibitAction"):FireServer("buySlot", nil, level)
end

local function buildSlot(
	view: BaseView,
	sv: SlotView,
	key: string,
	info: ExhibitLogic.SlotInfo,
	descText: string?,
	mult: number
)
	clearSlot(sv)
	sv.key = key
	sv.mult = mult
	if descText then
		buildPet(sv, descText, mult)
	elseif info.state == "open" then
		buildPlaque(sv)
	else
		buildLock(sv)
		local cube = sv.lock :: Part
		local mine = view.player == localPlayer
		if info.state == "buy" then
			local price = info.price or 0
			local canBuy = mine and info.next == true
			local priceText = string.format(T.price, Format.coins(price))
			faceLabel(sv, cube, priceText, P.coins, if canBuy then T.buySlot else T.locked)
			if canBuy and sv.lock and info.level then
				local level = info.level
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "BuySlot"
				prompt.ActionText = T.buySlot
				prompt.ObjectText = string.format(T.price, Format.coins(price))
				prompt.HoldDuration = 0.4
				prompt.MaxActivationDistance = 9
				prompt.RequiresLineOfSight = false
				prompt.Parent = sv.lock
				prompt.Triggered:Connect(function()
					requestBuySlot(level, price)
				end)
				sv.prompt = prompt
			end
		elseif info.state == "pass" or info.state == "vip" then
			local isVip = info.state == "vip"
			faceLabel(sv, cube, if isVip then T.vipSlot else T.passSlot, if isVip then P.coins else P.frost, T.locked)
			local offerKey = ShopLogic.LOCK_OFFER[info.state]
			if mine and offerKey then
				-- SHP-02: offers next to the locked slots; the Shop card has the price and the buy button
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "ShopPrompt"
				prompt.ActionText = UiText.shop.kioskAction
				prompt.ObjectText = if isVip then T.vipSlot else T.passSlot
				prompt.HoldDuration = 0
				prompt.MaxActivationDistance = 9
				prompt.RequiresLineOfSight = false
				prompt.Parent = cube
				prompt.Triggered:Connect(function()
					local state = ProfileController.state
					local paid = if type(state.vouchers) == "table" then state.vouchers[offerKey] else nil
					local earned = if type(state.earnedItems) == "table" then state.earnedItems[offerKey] else nil
					if (type(paid) == "number" and paid > 0) or (type(earned) == "number" and earned > 0) then
						local Items = require(script.Parent.VouchersController)
						Items.open(offerKey)
					else
						local Shop = require(script.Parent.ShopController)
						Shop.open(offerKey)
					end
				end)
			end
		else
			faceLabel(sv, cube, T.locked, P.textMuted, nil)
		end
	end
	sv.present = false
	setPresent(sv, true)
end

-- Collector board --------------------------------------------------------------------------------

local function collectorPos(index: number): Vector3
	return HubLayout.base(index).collector.Position + Vector3.new(0, 1.1, 0)
end

local function requestCollect()
	local now = os.clock()
	if now - lastCollect < COLLECT_DEBOUNCE then
		return
	end
	local view = views[localPlayer]
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not view or not (root and root:IsA("BasePart")) then
		return
	end
	if not ExhibitLogic.atCollector(root.Position, HubLayout.base(view.index).collector.Position) then
		return -- C / ButtonX away from the pen does nothing
	end
	lastCollect = now
	if num(localPlayer:GetAttribute("CollectorStored"), 0) < 1 then
		HudController.toast(T.nothing, "info")
		return
	end
	Net.event("ExhibitAction"):FireServer("collect")
end

local function buildBoard(view: BaseView)
	local board = anchorPart("Collector", CFrame.new(collectorPos(view.index)))
	local g = studsBoard(board, "Board", BOARD_W, BOARD_H, BOARD_UP, BOARD_MAX)
	view.amount = textLabel(g, "Amount", {
		Size = UDim2.fromScale(1, 0.58),
		FontFace = Theme.font.display,
		TextColor3 = P.coins,
		Text = "",
	})
	view.rate = textLabel(g, "Rate", {
		Position = UDim2.fromScale(0, 0.6),
		Size = UDim2.fromScale(1, 0.4),
		Text = "",
	})
	if view.player == localPlayer then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Collect"
		prompt.ActionText = T.collect
		prompt.HoldDuration = 0
		prompt.KeyboardKeyCode = Enum.KeyCode.C
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.MaxActivationDistance = PROMPT_RANGE
		prompt.RequiresLineOfSight = false
		prompt.Parent = board
		prompt.Triggered:Connect(requestCollect)
		view.collectPrompt = prompt
		local burst = Instance.new("ParticleEmitter")
		burst.Name = "Coins"
		burst.Enabled = false
		burst.Color = ColorSequence.new(P.coins)
		burst.LightEmission = 0.6
		burst.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		burst.Lifetime = NumberRange.new(0.6, 1)
		burst.Speed = NumberRange.new(8, 14)
		burst.SpreadAngle = Vector2.new(35, 35)
		burst.EmissionDirection = Enum.NormalId.Top
		burst.Acceleration = Vector3.new(0, -25, 0)
		burst.Parent = board
		view.burst = burst
	end
	view.board = board
end

local function updateBoard(view: BaseView)
	local amount, rate = view.amount, view.rate
	if not (amount and rate) then
		return
	end
	local p = view.player
	local stored = num(p:GetAttribute("CollectorStored"), 0)
	local ips = num(p:GetAttribute("IncomePerSec"), 0)
	local cap = num(p:GetAttribute("CollectorCap"), 0)
	local shown = ExhibitLogic.shownStored(stored, ips, os.clock() - view.storedAt, cap) -- rev 55: bonus cap
	amount.Text = string.format(T.coins, Format.coins(shown))
	if cap > 0 and shown >= cap then
		rate.Text = T.full
		rate.TextColor3 = P.heat
	else
		rate.Text = string.format(T.rateCap, ExhibitLogic.incomeText(ips), Format.coins(cap))
		rate.TextColor3 = P.text
	end
	local prompt = view.collectPrompt
	if prompt then
		prompt.ObjectText = string.format(T.coins, Format.coins(shown))
	end
end

-- Bases -------------------------------------------------------------------------------------------

local function clearBase(view: BaseView)
	for _, sv in view.slots do
		clearSlot(sv)
	end
	table.clear(view.slots)
	if view.board then
		view.board:Destroy()
	end
	view.board, view.amount, view.rate, view.collectPrompt, view.burst = nil, nil, nil, nil, nil
	view.built = false
	view.sig = ""
end

-- Tag heights for the whole pen (ExhibitLogic.tagHeights): a back-row tag goes ROW_GAP above the
-- front-row tag of its column, below the awning.
local function layoutTags(view: BaseView)
	local ground = HubLayout.base(view.index).cframe.Position.Y
	local heads: { [number]: number } = {}
	for slot, sv in view.slots do
		if sv.model and sv.anchor then
			heads[slot] = sv.top.Position.Y - ground + sv.height
		end
	end
	for slot, y in ExhibitLogic.tagHeights(heads, TAG_H) do
		local sv = view.slots[slot]
		local anchor = sv and sv.anchor
		if anchor then
			local at = sv.top.Position
			anchor.CFrame = CFrame.new(at.X, ground + y, at.Z)
		end
	end
end

-- Only called for pens selected by CrowdBudget.exhibitPens.
local function syncBase(view: BaseView)
	local layout = HubLayout.base(view.index)
	view.built = true
	local p = view.player
	local text = p:GetAttribute("Exhibit")
	local active = num(p:GetAttribute("ExhibitSlots"), 0)
	local bought = num(p:GetAttribute("ExhibitBought"), 0)
	local mult = num(p:GetAttribute("IncomeMult"), 1)
	local namesText = p:GetAttribute("ExhibitNames") -- rev 50
	local namesSig = if type(namesText) == "string" then namesText else ""
	local sig = `{if type(text) == "string" then text else ""}|{active}|{bought}|{mult}|{namesSig}`
	if sig ~= view.sig then
		-- the owner's exhibit, slots, income or nicknames changed: redraw what differs
		view.sig = sig
		local show = ExhibitLogic.decodeShow(text)
		local names = PetNameLogic.decodeShow(namesText)
		local plan = ExhibitLogic.slotPlan(active, bought)
		local mine = p == localPlayer
		for slot = 1, ExhibitLogic.MAX_SLOTS do
			local info = plan[slot]
			local descText = if info.state == "open" then show[slot] else nil
			local key = if descText
				then `pet:{descText}`
				elseif info.state == "buy" then `buy:{info.level}:{info.next == true and mine}`
				else info.state
			local sv = view.slots[slot]
			if not sv then
				sv = {
					slot = slot,
					top = layout.pedestals[slot],
					key = "",
					desc = nil,
					mult = mult,
					anchor = nil,
					model = nil,
					tag = nil,
					tagName = nil,
					tagLine = nil,
					tagPlate = nil,
					nick = nil,
					fade = 0,
					lock = nil,
					plaque = nil,
					label = nil,
					prompt = nil,
					height = 0,
					idleRadius = 0,
					phase = ExhibitLogic.phase(view.index, slot),
					present = false,
				}
				view.slots[slot] = sv
			end
			if sv.key ~= key then
				buildSlot(view, sv, key, info, descText, mult)
			elseif sv.desc and sv.mult ~= mult then
				sv.mult = mult -- Income Rush, a pass or the album bonus changed the income: retext only
				if sv.tagLine then
					sv.tagLine.Text = petTagText(sv)
				end
			end
			-- rev 50: the nickname replaces the species name on the tag (and the focus card)
			local desc = sv.desc
			sv.nick = if desc then names[slot] else nil
			local species = desc and PetsConfig.byId[desc.sp]
			if sv.tagName and species then
				sv.tagName.AutoLocalize = false
				sv.tagName.Text = PetNameLogic.title(sv.nick, species.name)
			end
		end
		layoutTags(view)
	end
	-- streaming: show a pedestal's drawing only while its part is streamed in
	local parts = baseParts(view.index)
	local pedestals = parts and parts:FindFirstChild("Pedestals")
	for slot, sv in view.slots do
		local present = pedestals ~= nil and pedestals:FindFirstChild(`P{slot}`) ~= nil
		if present ~= sv.present then
			setPresent(sv, present)
		end
	end
	if not view.board then
		buildBoard(view)
	end
	local board = view.board :: Part
	local padIn = parts ~= nil and parts:FindFirstChild("Collector") ~= nil
	local boardParent = if padIn then folder else nil
	if board.Parent ~= boardParent then
		board.Parent = boardParent
	end
end

local function unbind(player: Player)
	local view = views[player]
	if view then
		clearBase(view)
		views[player] = nil
	end
end

local function bind(player: Player)
	unbind(player)
	local index = player:GetAttribute("BaseIndex")
	if type(index) ~= "number" or index < 1 or index > HubLayout.BASE_COUNT or index ~= math.floor(index) then
		return
	end
	views[player] = {
		index = index,
		player = player,
		slots = {},
		built = false,
		board = nil,
		amount = nil,
		rate = nil,
		collectPrompt = nil,
		burst = nil,
		storedAt = os.clock(),
		sig = "",
	}
end

local function watch(player: Player)
	if watched[player] then
		return
	end
	local conns = {}
	watched[player] = conns
	table.insert(
		conns,
		player:GetAttributeChangedSignal("BaseIndex"):Connect(function()
			bind(player)
		end)
	)
	table.insert(
		conns,
		player:GetAttributeChangedSignal("CollectorStored"):Connect(function()
			local view = views[player]
			if view then
				view.storedAt = os.clock()
			end
		end)
	)
	bind(player)
end

local function unwatch(player: Player)
	local conns = watched[player]
	if conns then
		for _, c in conns do
			c:Disconnect()
		end
	end
	watched[player] = nil
	unbind(player)
end

-- Frame and timers ----------------------------------------------------------------------------------

local function canAnimate(): boolean
	local camera = Workspace.CurrentCamera
	if not camera or GuiService.ReducedMotionEnabled or SettingsController.shown("lowFx") == true then
		return false
	end
	local size = camera.ViewportSize
	PetVisibility.refresh(exhibitView, camera.CFrame, size.X, size.Y, camera.FieldOfView)
	return exhibitView.valid
end

local function inView(sv: SlotView): boolean
	local center = sv.top.Position + Vector3.new(0, sv.height / 2, 0)
	return (PetVisibility.test(exhibitView, center, sv.idleRadius, ANIM_DIST))
end

-- Rank only visible slots so nearer pets behind the camera cannot take the budget.
local function rebuildAnimated(cam: Vector3)
	table.clear(animated)
	if not canAnimate() then
		return
	end
	local dist: { [SlotView]: number } = {}
	for _, view in views do
		if view.built then
			for _, sv in view.slots do
				if sv.model and sv.present then
					local d = (sv.top.Position - cam).Magnitude
					if d < ANIM_DIST and inView(sv) then
						dist[sv] = d
						table.insert(animated, sv)
					end
				end
			end
		end
	end
	if #animated > ANIM_MAX then
		table.sort(animated, function(a, b)
			return dist[a] < dist[b]
		end)
		for i = #animated, ANIM_MAX + 1, -1 do
			animated[i] = nil
		end
	end
end

local function animate(dt: number, previous: number, now: number)
	animAcc += dt
	local fullDue = animAcc >= ANIM_STEP
	if fullDue then
		-- Carry the fractional frame, discarding whole missed steps after a hitch.
		animAcc = math.min(ANIM_STEP, animAcc - ANIM_STEP)
	end
	if #animated == 0 or not canAnimate() then
		return
	end
	local t = os.clock()
	for _, sv in animated do
		local model = sv.model
		if not model or not sv.present or not inView(sv) then
			continue
		end
		-- Share the rig's full-rate slot. A slow rig also turns at 10 Hz at most.
		local tier, stagger = PetAnimController.tier(model)
		if (tier == 2 and fullDue) or (tier == 1 and PetAnim.slowDue(previous, now, stagger)) then
			model:PivotTo(sv.top * ExhibitLogic.idlePivot(t, sv.phase))
		end
	end
end

-- The large card goes over the pet nearest the character (within FOCUS_RANGE); its small tag hides.
local function updateFocus()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local best: SlotView? = nil
	local bestDist = FOCUS_RANGE
	if root and root:IsA("BasePart") then
		local at = root.Position
		for _, view in views do
			if view.built then
				for _, sv in view.slots do
					if sv.model and sv.present and sv.anchor then
						local d = flat(at, sv.top.Position)
						if d < bestDist then
							best, bestDist = sv, d
						end
					end
				end
			end
		end
	end
	focused = best -- its small tag is hidden by placeLabels
	local sv = focused
	local desc = sv and sv.desc
	if not (sv and desc and sv.anchor) then
		focusGui.Enabled = false
		focusGui.Adornee = nil :: any
		return
	end
	local species = PetsConfig.byId[desc.sp]
	local rarity = rarityOf(desc.sp)
	local info = { rarity.name }
	if sv.nick and species then
		table.insert(info, 1, species.name) -- rev 50: a nicknamed pet keeps its species in view
	end
	if desc.va ~= "normal" then
		table.insert(info, variantName(desc.va))
	end
	focusName.AutoLocalize = false
	focusName.Text = PetNameLogic.title(sv.nick, if species then species.name else desc.sp)
	focusName.TextColor3 = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color
	focusInfo.Text = table.concat(info, "  ")
	focusRate.Text = string.format(T.petRate, ExhibitLogic.incomeText(petIncome(desc, sv.mult)))
	local plateW = SparkBadge.set(focusPlate, if SparkDisplay.SHOW_IN_WORLD then desc.sk else nil) -- rev 45
	focusRate.Size = UDim2.new(1, -(20 + (if plateW > 0 then plateW + 12 else 0)), 0, 26)
	focusGui.Adornee = sv.anchor
	focusGui.Enabled = true
end

-- Labels on screen --------------------------------------------------------------------------------

local function setFade(sv: SlotView, t: number)
	if math.abs(t - sv.fade) < 0.02 and not (t == 0 and sv.fade ~= 0) then
		return
	end
	sv.fade = t
	for _, l in { sv.tagName, sv.tagLine } :: { TextLabel? } do
		if l then
			l.TextTransparency = t
			l.TextStrokeTransparency = 0.35 + 0.65 * t
		end
	end
	SparkBadge.fadeWorld(sv.tagPlate, t)
end

-- Every label that may show is projected to the screen; ExhibitLogic.declutter keeps the focus card
-- and the collector boards, then the nearest labels, and hides any that would overlap one kept.
local function placeLabels()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local f = cam.ViewportSize.Y / (2 * math.tan(math.rad(cam.FieldOfView) / 2))
	local rects: { ExhibitLogic.Rect } = {}
	local guis: { LayerCollector? } = {} -- parallel to rects; nil slots are pinned (never hidden)
	local count = 0

	local function billboard(
		center: Vector3,
		w: number,
		h: number,
		wPx: number,
		hPx: number,
		pinned: boolean
	): ExhibitLogic.Rect?
		local p = cam:WorldToViewportPoint(center)
		if p.Z <= 0.1 then
			return nil
		end
		local r: ExhibitLogic.Rect =
			{ x = p.X, y = p.Y, w = w * f / p.Z + wPx, h = h * f / p.Z + hPx, depth = p.Z, pinned = pinned }
		return r
	end

	-- the front face of `part` as seen from the camera (nil when behind it or facing away)
	local function face(part: BasePart): ExhibitLogic.Rect?
		local cf, size = part.CFrame, part.Size
		if (camPos - cf.Position):Dot(cf.LookVector) <= 0 then
			return nil
		end
		local x0, y0, x1, y1, depth = math.huge, math.huge, -math.huge, -math.huge, math.huge
		for _, c in FACE_CORNERS do
			local corner = cf:PointToWorldSpace(Vector3.new(c.X * size.X / 2, c.Y * size.Y / 2, -size.Z / 2))
			local p = cam:WorldToViewportPoint(corner)
			if p.Z <= 0.1 then
				return nil
			end
			x0, y0 = math.min(x0, p.X), math.min(y0, p.Y)
			x1, y1 = math.max(x1, p.X), math.max(y1, p.Y)
			depth = math.min(depth, p.Z)
		end
		return { x = (x0 + x1) / 2, y = (y0 + y1) / 2, w = x1 - x0, h = y1 - y0, depth = depth }
	end

	local function add(r: ExhibitLogic.Rect?, gui: LayerCollector?)
		if r then
			count += 1
			rects[count] = r
			guis[count] = gui
		elseif gui then
			gui.Enabled = false
		end
	end

	local card = focused
	if focusGui.Enabled and card and card.anchor then
		local r = billboard(card.anchor.Position + Vector3.new(0, FOCUS_UP, 0), 0, 0, FOCUS_W, FOCUS_H, true)
		-- B68 D8 (the phone audit: the card sat behind the HUD chips): it moves down under the HUD band
		-- (BillboardGui.SizeOffset: + is up, in card heights; FocusFrame.boardBox)
		local drop = 0
		if r then
			local band = HudController.topBandBottom()
			local bandVp = if band > 0 then band + GuiService:GetGuiInset().Y else 0
			drop = ExhibitLogic.cardDrop(r.y - r.h / 2, r.h, bandVp, cam.ViewportSize.Y)
			r.y += drop
		end
		local so = Vector2.new(0, -drop / FOCUS_H)
		if focusGui.SizeOffset ~= so then
			focusGui.SizeOffset = so
		end
		add(r, nil)
	end
	for _, view in views do
		if not view.built then
			continue
		end
		local board = view.board
		if board and board.Parent and (board.Position - camPos).Magnitude <= BOARD_MAX then
			add(billboard(board.Position + Vector3.new(0, BOARD_UP, 0), BOARD_W, BOARD_H, 0, 0, true), nil)
		end
		for _, sv in view.slots do
			local tag, anchor = sv.tag, sv.anchor
			if tag and anchor then
				local d = (anchor.Position - camPos).Magnitude
				if sv == focused or not sv.present or d > ExhibitLogic.TAG_RANGE then
					tag.Enabled = false
				else
					setFade(sv, ExhibitLogic.tagFade(d))
					add(billboard(anchor.Position, TAG_W, TAG_H, 0, 0, false), tag)
				end
			end
			local label = sv.label
			local host = sv.lock or sv.plaque
			if label and host then
				if not sv.present or (host.Position - camPos).Magnitude > LABEL_RANGE then
					label.Enabled = false
				else
					add(face(host), label)
				end
			end
		end
	end
	local shown = ExhibitLogic.declutter(rects, LABEL_PAD)
	for i = 1, count do
		local gui = guis[i]
		if gui and gui.Enabled ~= shown[i] then
			gui.Enabled = shown[i]
		end
	end
end

local function buildFocusCard()
	local g = Instance.new("BillboardGui")
	g.Name = "ExhibitFocus"
	g.Size = UDim2.fromOffset(FOCUS_W, FOCUS_H)
	g.StudsOffsetWorldSpace = Vector3.new(0, FOCUS_UP, 0)
	g.LightInfluence = 0
	g.AlwaysOnTop = false
	g.ResetOnSpawn = false
	g.Enabled = false
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = P.panel
	plate.BackgroundTransparency = 0.12
	plate.Parent = g
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.size.corner)
	corner.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.Color = P.frost
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	stroke.Parent = plate
	local function line(name: string, y: number, h: number, size: number, font: Font, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(10, y)
		l.Size = UDim2.new(1, -20, 0, h)
		l.FontFace = font
		l.TextSize = size
		l.TextColor3 = color
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.Text = ""
		l.Parent = plate
		return l
	end
	focusName = line("PetName", 6, 30, 24, Theme.font.display, P.text)
	focusInfo = line("Info", 38, 24, Theme.size.textMin, Theme.font.bodyBold, P.text)
	focusRate = line("Rate", 66, 26, Theme.size.textBody, Theme.font.display, P.coins)
	-- the grade at the right of the rate line (QLT-02): the focused pet's small tag is hidden
	focusPlate = SparkBadge.new({ name = "Spark", height = 24, textSize = Theme.size.textMin, parent = plate })
	focusPlate.frame.AnchorPoint = Vector2.new(1, 0)
	focusPlate.frame.Position = UDim2.new(1, -10, 0, 67)
	g.Parent = localPlayer:WaitForChild("PlayerGui")
	focusGui = g
end

function ExhibitController.init()
	folder = Instance.new("Folder")
	folder.Name = "Exhibits"
	folder.Parent = Workspace
	buildFocusCard()
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(unwatch)
end

function ExhibitController.start(_snapshot: { [string]: any })
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	InputController.on("Collect", requestCollect)
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		if kind ~= "collected" or type(payload) ~= "table" then
			return
		end
		local amount = num(payload.amount, 0)
		if FeedbackLogic.collectToast(payload) then -- Magnet pays with the coin fly only (SKL-01-AC6)
			HudController.toast(string.format(T.collected, Format.coins(amount)), "good")
		end
		local view = views[localPlayer]
		if view and view.burst then
			view.burst:Emit(math.clamp(math.floor(amount ^ 0.35) + 8, 8, 30))
		end
	end)
	local syncAcc, textAcc = SYNC_EVERY, 0
	RunService.Heartbeat:Connect(function(dt: number)
		syncAcc += dt
		textAcc += dt
		if syncAcc >= SYNC_EVERY then
			syncAcc = 0
			local cam = cameraPos()
			local pens: { CrowdBudget.Pen } = {}
			for _, view in views do
				local dist = flat(cam, HubLayout.base(view.index).cframe.Position)
				table.insert(pens, { key = view, dist = dist, built = view.built })
			end
			local chosen = CrowdBudget.exhibitPens(pens)
			-- Free departing pens before constructing incoming pens, even on a teleport.
			for _, view in views do
				if view.built and not chosen[view] then
					clearBase(view)
				end
			end
			for _, view in views do
				if chosen[view] then
					syncBase(view)
				end
			end
			rebuildAnimated(cam)
		end
		if textAcc >= TEXT_EVERY then
			textAcc = 0
			for _, view in views do
				if view.built then
					updateBoard(view)
				end
			end
			updateFocus()
			placeLabels()
		end
	end)
	PetAnimController.bindExhibits(animate)
end

-- For checks (Studio): what this client draws on a player's pen.
function ExhibitController.debugState(player: Player?): { [string]: any }?
	local view = views[player or localPlayer]
	if not view then
		return nil
	end
	local slots = {}
	for slot, sv in view.slots do
		slots[slot] = {
			key = sv.key,
			present = sv.present,
			model = if sv.model then sv.model.Name else nil,
			scale = if sv.model then sv.model:GetScale() else nil,
			prompt = sv.prompt ~= nil,
		}
	end
	return {
		index = view.index,
		built = view.built,
		slots = slots,
		board = if view.amount then view.amount.Text else nil,
		rate = if view.rate then view.rate.Text else nil,
		focus = if focused then focused.slot else nil,
		animated = #animated,
	}
end

return ExhibitController
