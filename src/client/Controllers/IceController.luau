--!strict
-- Ice block visuals (GAME_SPEC R2, §4 Ice client, ICE-01). The server replicates one invisible
-- hitbox part per block (tag "IceBlock") with the prize in attributes; every client builds the ice
-- around it locally: a translucent block in the zone's ice look with a frost cap, the pet silhouette
-- inside at its world size (spec rev 48) and variant tint, and a chip with rarity (icon, word, colour), the name
-- or ??? and the class with a heat badge (green "Thawable"; red "Needs N Heat", spec rev 90, HeatLogic.badge).
--
-- Built over several frames (Codex audit 3.2, Logic/IceLodLogic): a block that streams in waits in a
-- queue and the queue is built nearest the camera first within a per-frame part budget, so a zone
-- arriving with 30 blocks no longer builds them all in one frame. Spec rev 127 (owner 2026-12-06: the
-- pet's silhouette in the ice changed as he ran up from far away): the pet is the species' own shape
-- at every distance, built with its block in one job and never swapped (rev 48 swapped a generic
-- body-plan silhouette for it at 90 studs).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes)
local Rarities = require(Shared.Config.Rarities)
local PetsConfig = require(Shared.Config.Pets)
local IceLogic = require(Shared.Logic.IceLogic)
local HeatLogic = require(Shared.Logic.HeatLogic)
local IceLodLogic = require(Shared.Logic.IceLodLogic)
local ReserveLogic = require(Shared.Logic.ReserveLogic) -- ICE-06: the name ring's text
local EventIceLogic = require(Shared.Logic.EventIceLogic) -- SCAR-06: Core Ice and the Great Ice
local EventIceContents = require(script.Parent.Parent.Effects.EventIceContents)
local IcePet = require(Shared.IcePet)
local Theme = require(Shared.Theme)
local SparkDisplay = require(Shared.Config.SparkDisplay)
local UiText = require(Shared.Config.UiText)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local Kit = require(script.Parent.Parent.UI.Kit) -- ZON-06: the warm block's flame mark (Kit.icons.Heat)
local ThawShell = require(script.Parent.Parent.Effects.ThawShell)
local IceBreak = require(script.Parent.Parent.Effects.IceBreak)
local ProfileController = require(script.Parent.ProfileController)
local SettingsController = require(script.Parent.SettingsController)

local IceController = {}
IceController.order = 20

IceController.CHIP_DISTANCE = 70
IceController.CHIP_W = 240 -- px: icon, "Transcendent" at 20 px, a 12 px gap and the widest plate
IceController.CHIP_H = 70 -- px
IceController.CHIP_LIFT = 0.8 -- studs from the block's top to the chip's bottom edge
IceController.PLATE_GAP = 12 -- between the rarity word and the Spark plate (§8 gap rule)
IceController.MARK_W = 64 -- px: a block mark tag ("Shell", "Rite" at 18 px bold + padding; R2)
local CLASS_NAMES = { small = "Small", medium = "Medium", large = "Large", titan = "Titan", core = "Core" }
local FROST_CAP = Color3.fromHex("#EEF5FC")
-- ICE-06 (R5, spec rev 138): the name ring, the badge's outline while another player holds the block,
-- in the beam's heat orange; a press on the block pulses it (no toast, as the overheat cooldown ring)
IceController.RING = 2.5 -- px: the name ring's outline
IceController.RING_PULSE = 5 -- px at the start of a pulse, easing back to RING
IceController.PULSE_TIME = 0.3 -- s
local BADGE_STROKE = 1.5

type Visual = {
	model: Model,
	chip: BillboardGui,
	badge: Frame,
	badgeText: TextLabel,
	ring: UIStroke, -- the badge's outline: the name ring while someone else holds the block
	name: TextLabel,
	pet: Model?,
}

local visuals: { [BasePart]: Visual } = {}
local conns: { [BasePart]: { RBXScriptConnection } } = {}
local folder: Folder
-- blocks waiting for their build
local pending: { [BasePart]: boolean } = {}
-- PetBuilder part count per species and variant. Crystal can use separate translucent inlays.
local fullParts: { [string]: number } = {}
local sinceRefresh = 0
-- the backlog ranked nearest first and the next job to run; ranked again only when it changes (a
-- block arrives, every REFRESH while blocks wait), not every frame (Codex audit B9)
local ranked: { IceLodLogic.Job } = {}
local head = 1
local rankAgain = false
-- counters for IceController.stats (QA, perf checks)
local counters = { builds = 0, peakParts = 0, peakSeconds = 0, seconds = 0 }

local function attr(part: BasePart, name: string, default: any): any
	local v = part:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end

local function playerHeat(): number
	return HeatLogic.fromState(ProfileController.state) -- rev 90: the server's Heat (R18)
end

local function discovered(sp: string): boolean
	local album = ProfileController.state.album
	local entry = if type(album) == "table" then album[sp] else nil
	return type(entry) == "table" and entry.d == true
end

local function newPart(m: Model, name: string, size: Vector3, cf: CFrame, color: Color3, props: { [string]: any }?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = m
	return p
end

local function label(parent: Instance, text: string, size: number, color: Color3, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, size + 2)
	l.FontFace = Theme.font.bodyBold
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.LayoutOrder = order
	l.TextXAlignment = Enum.TextXAlignment.Center
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.palette.stroke
	stroke.Thickness = 1.5
	stroke.Parent = l
	l.Parent = parent
	return l
end

-- A single server deadline survives stepping away and coming back. The event name stays
-- visible alongside the remaining time even if the status strip has no room for two lines.
function IceController.eventLabel(part: BasePart): string?
	local kind = part:GetAttribute("Kind")
	if not EventIceLogic.isEventKind(kind) then
		return nil
	end
	local name = if kind == "great" then UiText.greatIce.name else UiText.coreIce.name
	local deadline = part:GetAttribute("ThawEndsAt")
	if type(deadline) ~= "number" then
		return name
	end
	local s = math.max(0, math.ceil(deadline - Workspace:GetServerTimeNow()))
	return string.format("%s | %d:%02d", name, s // 60, s % 60)
end

function IceController.refreshEventLabel(part: BasePart)
	local v = visuals[part]
	if v then
		local text = IceController.eventLabel(part)
		if text and text ~= v.name.Text then
			v.name.Text = text
		end
	end
end

local function updateBadge(part: BasePart, v: Visual)
	local need = attr(part, "Heat", 1) :: number
	local heat = playerHeat()
	local ok = heat >= need
	v.badge.BackgroundColor3 = if ok then Theme.palette.good else Theme.palette.bad
	local cls = CLASS_NAMES[attr(part, "Class", "small")] or "Small"
	local holder = attr(part, "ReservedBy", 0)
	local holderName = attr(part, "ReservedName", "")
	local helpers = attr(part, "HelperNames", "")
	-- rev 93 / SCAR-06: a shared event block (Core Ice, the Great Ice) names itself, holds no pet
	local kind = attr(part, "Kind", "")
	local core = EventIceLogic.isEventKind(kind)
	if kind == "great" then
		cls = UiText.greatIce.name
	end
	-- ICE-06 (R5): the name ring. Someone else holds the block: "<Class>: <Name> is thawing" in an orange
	-- outline; rev 93 (R31, R12): helpers' names after the reserver's (everyone sees them; a crowded Core
	-- Ice block names two and counts the rest)
	local me = Players.LocalPlayer.UserId
	local ring = ReserveLogic.ring({
		cls = cls,
		holder = if type(holder) == "number" then holder else 0,
		name = if type(holderName) == "string" then holderName else "",
		me = me,
		helpers = if type(helpers) == "string" then helpers else "",
	})
	if ring then
		v.badge.BackgroundColor3 = Theme.palette.panel
		v.badgeText.Text = ring
	else
		v.badgeText.Text = HeatLogic.badge(cls, need, heat) -- rev 90: "Thawable" or "Needs 15 Heat"
	end
	local held = type(holder) == "number" and holder ~= 0 and holder ~= me
	v.ring.Color = if held then Theme.palette.heat else Theme.palette.stroke
	v.ring.Thickness = if held then IceController.RING else BADGE_STROKE
	local sp = attr(part, "Species", "") :: string
	local species = PetsConfig.byId[sp]
	v.name.Text = if core
		then IceController.eventLabel(part) or ""
		elseif species and discovered(sp) then species.name
		else UiText.bestiary.unknownName
	v.name.TextColor3 = if v.name.Text == UiText.bestiary.unknownName then Theme.palette.coins else Theme.palette.text
end

-- The block's mark on its chip (R2): Shell (R29, attribute Shell) or Rite (R34, a Sanctuary Large,
-- Titan or Core block); nil for a plain block.
local function markOf(part: BasePart): string?
	if part:GetAttribute("Shell") == true then
		return UiText.seams.shell
	end
	local biome, cls = part:GetAttribute("Biome"), part:GetAttribute("Class")
	if type(biome) == "string" and type(cls) == "string" and IceLogic.isRite(biome, cls) then
		return UiText.seams.rite
	end
	return nil
end

local function buildChip(part: BasePart, rarity: any): (BillboardGui, Frame, TextLabel, TextLabel, Frame, UIStroke)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Chip"
	gui:SetAttribute("IceBlockChip", true)
	gui.Adornee = part
	-- wide enough for the longest rarity word ("Transcendent") and the Spark plate 12 px beside it
	gui.Size = UDim2.fromOffset(IceController.CHIP_W, IceController.CHIP_H)
	-- the chip's bottom edge sits CHIP_LIFT studs over the block's top at any distance (owner rev 45:
	-- centred on that point, a far chip's pixel height reached down into the block, which hid it)
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + IceController.CHIP_LIFT, 0)
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.MaxDistance = IceController.CHIP_DISTANCE
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 2)
	list.Parent = gui

	-- rarity: icon (a rounded swatch, square for even tiers) + word, in the rarity colour; the Spark
	-- plate (QLT-02, R2) one 12 px gap to its right
	local line = Instance.new("Frame")
	line.Name = "RarityLine"
	line.BackgroundTransparency = 1
	line.Size = UDim2.new(1, 0, 0, 22)
	line.LayoutOrder = 1
	-- rev 93: a Core Ice block holds no prize of its own (each contributor's is rolled at the crack)
	line.Visible = not EventIceLogic.isEventKind(part:GetAttribute("Kind")) -- SCAR-06: the Great Ice too
	line.Parent = gui
	local lineList = Instance.new("UIListLayout")
	lineList.FillDirection = Enum.FillDirection.Horizontal
	lineList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lineList.VerticalAlignment = Enum.VerticalAlignment.Center
	lineList.Padding = UDim.new(0, IceController.PLATE_GAP)
	lineList.SortOrder = Enum.SortOrder.LayoutOrder
	lineList.Parent = line
	local row = Instance.new("Frame")
	row.Name = "Rarity"
	row.BackgroundTransparency = 1
	row.AutomaticSize = Enum.AutomaticSize.X
	row.Size = UDim2.fromOffset(0, 22)
	row.LayoutOrder = 1
	row.Parent = line
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.Padding = UDim.new(0, 6)
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Parent = row
	local icon = Instance.new("Frame")
	icon.Size = UDim2.fromOffset(14, 14)
	icon.BackgroundColor3 = rarity.color
	icon.Rotation = if rarity.tier % 2 == 0 then 45 else 0
	icon.LayoutOrder = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(if rarity.tier % 2 == 1 then 0.5 else 0.15, 0)
	corner.Parent = icon
	local iconStroke = Instance.new("UIStroke")
	iconStroke.Color = Theme.palette.stroke
	iconStroke.Thickness = 1.5
	iconStroke.Parent = icon
	icon.Parent = row
	local word = Instance.new("TextLabel")
	word.BackgroundTransparency = 1
	word.AutomaticSize = Enum.AutomaticSize.X
	word.Size = UDim2.fromOffset(0, 22)
	word.FontFace = Theme.font.display
	word.TextSize = 20
	word.TextColor3 = rarity.color
	word.Text = rarity.name
	word.LayoutOrder = 2
	local wordStroke = Instance.new("UIStroke")
	wordStroke.Color = Theme.palette.stroke
	wordStroke.Thickness = 2
	wordStroke.Parent = word
	word.Parent = row

	-- the grade before any thaw (Config/SparkDisplay.SHOW_ON_BLOCK: the server sets `Spark` only then)
	local plate = SparkBadge.new({ name = "Spark", height = 22, textSize = 18, parent = line })
	plate.frame.LayoutOrder = 2
	SparkBadge.set(plate, if SparkDisplay.SHOW_ON_BLOCK then part:GetAttribute("Spark") else nil)

	-- ZON-06 (R30, R2): a warm block (near a Forge vent; the server sets `Warm` once at placement) carries
	-- a flame mark one 12 px gap after the rarity line's last item
	if part:GetAttribute("Warm") == true then
		local flame = Instance.new("Frame")
		flame.Name = "Warm"
		flame.BackgroundTransparency = 1
		flame.Size = UDim2.fromOffset(22, 22)
		flame.LayoutOrder = 3
		flame.Parent = line
		Kit.icons.Heat(flame, Theme.palette.text, Theme.palette.panel)
	end

	local name = label(gui, "???", 16, Theme.palette.text, 2)

	local badge = Instance.new("Frame")
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.Size = UDim2.fromOffset(0, 20)
	badge.LayoutOrder = 3
	badge.BackgroundColor3 = Theme.palette.good
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = badge
	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Name = "Ring" -- ICE-06: the name ring while someone else holds the block (updateBadge)
	badgeStroke.Color = Theme.palette.stroke
	badgeStroke.Thickness = BADGE_STROKE
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeStroke.Parent = badge
	local badgeText = Instance.new("TextLabel")
	badgeText.BackgroundTransparency = 1
	badgeText.AutomaticSize = Enum.AutomaticSize.X
	badgeText.Size = UDim2.fromOffset(0, 20)
	badgeText.FontFace = Theme.font.bodyBold
	badgeText.TextSize = 14
	badgeText.TextColor3 = Theme.ICE_WHITE
	badgeText.Parent = badge
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Theme.palette.stroke
	textStroke.Thickness = 1
	textStroke.Parent = badgeText
	local mark = markOf(part)
	if mark then
		-- R2/R29/R34: the block's mark next to the class badge, one gap apart; the chip widens to hold it.
		-- Fixed at spawn (Shell, Biome and Class never change on a block).
		gui.Size = UDim2.fromOffset(
			IceController.CHIP_W + IceController.MARK_W + IceController.PLATE_GAP,
			IceController.CHIP_H
		)
		local badgeRow = Instance.new("Frame")
		badgeRow.Name = "BadgeRow"
		badgeRow.BackgroundTransparency = 1
		badgeRow.Size = UDim2.new(1, 0, 0, 22)
		badgeRow.LayoutOrder = 3
		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.Padding = UDim.new(0, IceController.PLATE_GAP)
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Parent = badgeRow
		badge.LayoutOrder = 1
		badge.Parent = badgeRow
		local tag = Instance.new("TextLabel")
		tag.Name = "Mark"
		tag.Size = UDim2.fromOffset(IceController.MARK_W, 22)
		tag.BackgroundColor3 = Theme.chipMark.fill -- Theme.contrast >= 4.5 (tests/SeamMechanics.spec)
		tag.FontFace = Theme.font.bodyBold
		tag.TextSize = 18
		tag.TextColor3 = Theme.chipMark.text
		tag.Text = mark
		tag.LayoutOrder = 2
		local tagCorner = Instance.new("UICorner")
		tagCorner.CornerRadius = UDim.new(0.5, 0)
		tagCorner.Parent = tag
		local tagStroke = Instance.new("UIStroke")
		tagStroke.Color = Theme.palette.stroke
		tagStroke.Thickness = 1.5
		tagStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		tagStroke.Parent = tag
		tag.Parent = badgeRow
		badgeRow.Parent = gui
	else
		badge.Parent = gui
	end
	return gui, badge, badgeText, name, plate.frame, badgeStroke
end

local function partCountKey(sp: string, part: BasePart): string
	return `{sp}/{attr(part, "Variant", "normal")}`
end

-- The pet inside a block, parented to `m`, and its part count: Shared/IcePet, the species' own shape
-- in the ice tint at its world size, the same model at every distance (spec rev 127; nothing here
-- reads the camera). The server's block grows to hold it (IceLogic.blockFor, spec rev 48).
local function buildPet(m: Model, part: BasePart, species: any): (Model?, number)
	local pet, n = IcePet.build(part.CFrame, part.Size, {
		sp = species.id,
		sz = part:GetAttribute("Size"),
		va = part:GetAttribute("Variant"),
	})
	if not pet then
		return nil, 0
	end
	fullParts[partCountKey(species.id, part)] = n
	pet.Parent = m
	return pet, n
end

-- Builds a block's visual, its shell and its pet in one go; returns the parts it added.
local function build(part: BasePart): number
	if visuals[part] or part:GetAttribute("Cracked") == true then
		return 0
	end
	local biome = Biomes.byId[attr(part, "Biome", "")] or Biomes.starter
	local rarity = Rarities.byId[attr(part, "Rarity", "common")] or Rarities.list[1]
	local species = PetsConfig.byId[attr(part, "Species", "")]
	local size = part.Size

	local m = Instance.new("Model")
	m:SetAttribute("Biome", biome.id)
	m.Name = "IceVisual_" .. tostring(attr(part, "BlockId", part.Name))

	-- the ice: one translucent body in the zone's look, a frost cap, two chipped corners
	local ice = biome.ice
	newPart(m, "Ice", size, part.CFrame, ice.color, {
		Material = Enum.Material.Glacier,
		MaterialVariant = "TP_Glacier",
		Transparency = if part:GetAttribute("Kind") == "great"
			then 0.68
			else math.clamp(ice.transparency + 0.12, 0.3, 0.6),
		CastShadow = true,
		Reflectance = 0.05,
	})
	newPart(
		m,
		"FrostCap",
		Vector3.new(size.X * 1.02, math.max(0.25, size.Y * 0.07), size.Z * 1.02),
		part.CFrame * CFrame.new(0, size.Y / 2, 0),
		FROST_CAP,
		{ Material = Enum.Material.Snow, CastShadow = false }
	)
	newPart(
		m,
		"ChipA",
		Vector3.new(size.X * 0.22, size.Y * 0.3, size.Z * 0.3),
		part.CFrame * CFrame.new(size.X * 0.42, -size.Y * 0.36, size.Z * 0.38) * CFrame.Angles(0, math.rad(35), 0),
		ice.accent,
		{ Material = Enum.Material.Glacier, MaterialVariant = "TP_Glacier", Transparency = 0.25 }
	)
	newPart(
		m,
		"ChipB",
		Vector3.new(size.X * 0.18, size.Y * 0.22, size.Z * 0.26),
		part.CFrame * CFrame.new(-size.X * 0.44, -size.Y * 0.4, -size.Z * 0.36) * CFrame.Angles(0, math.rad(-20), 0),
		ice.accent,
		{ Material = Enum.Material.Glacier, MaterialVariant = "TP_Glacier", Transparency = 0.25 }
	)

	-- the pet (GAME_SPEC R2): the species' own shape at every distance (spec rev 127)
	local n = IceLodLogic.SHELL_PARTS
	local pet: Model? = nil
	if species then
		local k
		pet, k = buildPet(m, part, species)
		n += k
	elseif EventIceLogic.isEventKind(attr(part, "Kind", "")) then
		n += EventIceContents.build(m, part)
	end

	-- (5th: the Spark plate, set once: R26 fixed; 6th: the badge's outline, the ICE-06 name ring)
	local gui, badge, badgeText, name, _, ring = buildChip(part, rarity)
	gui.Parent = m
	m.Parent = folder
	local v: Visual =
		{ model = m, chip = gui, badge = badge, badgeText = badgeText, ring = ring, name = name, pet = pet }
	visuals[part] = v
	updateBadge(part, v)
	counters.builds += 1
	return n
end

local function cameraPosition(): Vector3
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

-- Cover a crowded zone even at maximum zoom. Distance only prioritises
-- detail and warm-up. Keep a margin for faces partly outside the viewport.
local MAX_FROST = 36
local targets: { ThawShell.Target } = {}
local detailed: { [Model]: boolean } = {}
local elapsed = 0.15
local function frost(dt: number, budget: number): number
	local quiet = SettingsController.shown("lowFx") == true or GuiService.ReducedMotionEnabled
	-- Spend only unused build capacity, enough for one extra distant face per frame.
	local spare = math.min(20, budget)
	elapsed += dt
	local camera = Workspace.CurrentCamera
	if not camera or elapsed < 0.15 then
		return ThawShell.warm(quiet, spare, #targets)
	end
	elapsed = 0
	local eye, viewport = camera.CFrame.Position, camera.ViewportSize
	local focal = viewport.Y / (2 * math.tan(math.rad(camera.FieldOfView / 2)))
	table.clear(targets)
	for part, v in visuals do
		local p = camera:WorldToViewportPoint(part.Position)
		if p.Z <= 0 then
			continue
		end
		local pad = 24 + focal * part.Size.Magnitude * 0.5 / p.Z
		if p.X < -pad or p.Y < -pad or p.X > viewport.X + pad or p.Y > viewport.Y + pad then
			continue
		end
		local distance = (part.Position - eye).Magnitude - (if detailed[v.model] then 3 else 0)
		table.insert(targets, { model = v.model, part = part, distance = distance })
	end
	table.sort(targets, function(a, b)
		return a.distance < b.distance
	end)
	while #targets > MAX_FROST do
		table.remove(targets)
	end
	table.clear(detailed)
	for i = 1, math.min(#targets, ThawShell.detailCount(quiet)) do
		detailed[targets[i].model] = true
	end
	local added = ThawShell.warm(quiet, spare, #targets)
	ThawShell.nearby(targets, eye, quiet)
	return added
end

-- Ranks the backlog nearest the camera first; drops blocks gone, cracked or already built.
local function rank(from: Vector3)
	table.clear(ranked)
	head = 1
	for part in pending do
		if not part.Parent or part:GetAttribute("Cracked") == true or visuals[part] then
			pending[part] = nil
			continue
		end
		local dist = IceLogic.surfaceDistance(part.CFrame, part.Size, from)
		local sp = attr(part, "Species", "") :: string
		table.insert(ranked, { key = part, dist = dist, cost = IceLodLogic.cost(fullParts[partCountKey(sp, part)]) })
	end
	IceLodLogic.rank(ranked)
end

-- Every frame while blocks wait: ranks the backlog when it changed (a block arrived, the batch ran
-- out, or every REFRESH seconds as the camera moves), then builds the next ranked blocks within
-- IceLodLogic.FRAME_BUDGET parts. Only the pooled frost changes after a block is built. The whole
-- pump is timed (stats peakFrameMs; Codex audit B9: the selection was outside the timer).
local function pump(dt: number)
	local t0 = os.clock()
	local parts = 0
	if next(pending) == nil then
		sinceRefresh = 0
	else
		sinceRefresh += dt
		if sinceRefresh >= IceLodLogic.REFRESH or rankAgain or head > #ranked then
			sinceRefresh = 0
			rankAgain = false
			rank(cameraPosition())
		end
		local count = IceLodLogic.batch(ranked, head)
		for i = head, head + count - 1 do
			local part = ranked[i].key :: BasePart
			if pending[part] and part.Parent and part:GetAttribute("Cracked") ~= true then
				pending[part] = nil
				parts += build(part)
			end
		end
		head += count
	end
	parts += frost(dt, IceLodLogic.FRAME_BUDGET - parts)
	local spent = os.clock() - t0
	counters.seconds += spent
	counters.peakSeconds = math.max(counters.peakSeconds, spent)
	counters.peakParts = math.max(counters.peakParts, parts)
end

local function drop(part: BasePart)
	IceBreak.forget(part)
	pending[part] = nil
	local v = visuals[part]
	if v then
		ThawShell.forget(v.model)
		v.model:Destroy()
		visuals[part] = nil
	end
	local list = conns[part]
	if list then
		for _, c in list do
			c:Disconnect()
		end
		conns[part] = nil
	end
end

local function track(inst: Instance)
	if not inst:IsA("BasePart") or conns[inst] then
		return
	end
	local part = inst :: BasePart
	conns[part] = {
		part:GetAttributeChangedSignal("ReservedBy"):Connect(function()
			local v = visuals[part]
			if v then
				updateBadge(part, v)
			end
		end),
		-- ICE-06: the holder's name on the ring (the server sets it first; this covers a late arrival)
		part:GetAttributeChangedSignal("ReservedName"):Connect(function()
			local v = visuals[part]
			if v then
				updateBadge(part, v)
			end
		end),
		-- rev 93 (R31): helpers joining or leaving change the names on the ring
		part:GetAttributeChangedSignal("HelperNames"):Connect(function()
			local v = visuals[part]
			if v then
				updateBadge(part, v)
			end
		end),
		part:GetAttributeChangedSignal("Cracked"):Connect(function()
			if part:GetAttribute("Cracked") == true then
				pending[part] = nil
				local v = visuals[part]
				if v then
					-- rev 66: the ice breaks open in a burst of shards (cosmetic, pcall-isolated); rev 162b: for
					-- its class's shard flight (Config/Breakout), which the server's runner waits out
					local biome = Biomes.byId[attr(part, "Biome", "")] or Biomes.starter
					local cls = part:GetAttribute("Class")
					pcall(
						IceBreak.play,
						part.CFrame,
						part.Size,
						biome.ice.color,
						biome.ice.accent,
						if type(cls) == "string" then cls else nil,
						part,
						SettingsController.shown("lowFx") == true
					)
					ThawShell.forget(v.model)
					v.model:Destroy()
					visuals[part] = nil
				else
					IceBreak.forget(part)
				end
			end
		end),
	}
	-- built by the next pump, nearest first (a zone streaming in no longer builds in one frame)
	pending[part] = true
	rankAgain = true
end

-- ICE-06 (R5, spec rev 138): the refusal cue when this player presses a block someone else holds (the
-- client's own check, or the server's `reserved`): the name ring pulses, wider for PULSE_TIME and back
-- (Reduced Motion: it flashes white instead). No toast; the caller plays the reject sound. Returns
-- whether a ring was there to pulse (a block not built yet has none).
function IceController.refuse(part: BasePart): boolean
	local v = visuals[part]
	if not v then
		return false
	end
	local ring = v.ring
	local holder = part:GetAttribute("ReservedBy")
	local held = type(holder) == "number" and holder ~= 0 and holder ~= Players.LocalPlayer.UserId
	local rest = if held then Theme.palette.heat else Theme.palette.stroke
	local width = if held then IceController.RING else BADGE_STROKE
	-- review 2026-12-08 low 7: when the pulse ends the ring is drawn again from the block's attributes, so
	-- a reservation released or taken during the pulse is not painted over with the colours it began with
	local function settle()
		if visuals[part] == v then
			updateBadge(part, v)
		end
	end
	if GuiService.ReducedMotionEnabled then
		ring.Color = Theme.ICE_WHITE
		task.delay(IceController.PULSE_TIME, settle)
		return true
	end
	ring.Color = rest
	ring.Thickness = IceController.RING_PULSE
	local info = TweenInfo.new(IceController.PULSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(ring, info, { Thickness = width })
	tween.Completed:Once(settle)
	tween:Play()
	return true
end

-- Number of blocks drawn now (tests and QA).
function IceController.count(): number
	local n = 0
	for _ in visuals do
		n += 1
	end
	return n
end

-- Build counters for QA and perf checks (Codex audit 3.2, spec rev 127): blocks drawn and waiting,
-- blocks with a pet, parts in all block visuals now and in their pets, builds so far, the most parts
-- one frame built, and the longest and total time of the whole pump (ranking and builds; Codex audit
-- B9).
function IceController.stats(): { [string]: number }
	local drawn, waiting, pets, parts, petParts = 0, 0, 0, 0, 0
	for _, v in visuals do
		drawn += 1
		local pet = v.pet
		if pet then
			pets += 1
			for _, d in pet:GetDescendants() do
				if d:IsA("BasePart") then
					petParts += 1
				end
			end
		end
		for _, d in v.model:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
			end
		end
	end
	for _ in pending do
		waiting += 1
	end
	return {
		drawn = drawn,
		waiting = waiting,
		pets = pets,
		parts = parts,
		petParts = petParts,
		builds = counters.builds,
		peakFrameParts = counters.peakParts,
		peakFrameMs = counters.peakSeconds * 1000,
		buildMs = counters.seconds * 1000,
	}
end

function IceController.visualFor(part: BasePart): Model?
	local v = visuals[part]
	return v and v.model
end

function IceController.init()
	folder = Instance.new("Folder")
	folder.Name = "IceVisuals"
	folder.Parent = Workspace
end

function IceController.start(_snapshot: { [string]: any })
	CollectionService:GetInstanceAddedSignal("IceBlock"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("IceBlock"):Connect(function(inst)
		if inst:IsA("BasePart") then
			drop(inst)
		end
	end)
	for _, inst in CollectionService:GetTagged("IceBlock") do
		track(inst)
	end
	RunService.Heartbeat:Connect(pump)
	-- heater or album changes recolour badges and reveal names
	ProfileController.onChanged(function(what: string)
		if what == "state" then
			for part, v in visuals do
				updateBadge(part, v)
			end
		end
	end)
	IceController.qaHook()
end

-- Studio QA hook (QA fixes 2026-12-05: a `require` from the Studio bridge gets a fresh copy of this
-- module with nothing drawn, so `stats()` there read drawn = 0 and no peakFrameMs). Like FollowerQA
-- and BeamQA: a BindableFunction `IceQA` in PlayerScripts, Studio only. `stats`: IceController.stats()
-- of the live module; `reset`: zero the build counters (builds, peaks, total time) so a check
-- measures one walk, then returns the stats before the reset. ICE-06: `badge` (with a block id) reads
-- that block's chip badge: its text and the name ring's colour and width.
function IceController.qaHook(): BindableFunction?
	if not RunService:IsStudio() then
		return nil
	end
	local ps = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerScripts")
	if not ps then
		return nil
	end
	local old = ps:FindFirstChild("IceQA")
	if old then
		old:Destroy()
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "IceQA"
	qa.OnInvoke = function(cmd: string, arg: any): any
		if cmd == "stats" then
			return IceController.stats()
		elseif cmd == "badge" then
			for part, v in visuals do
				if part:GetAttribute("BlockId") == arg then
					return {
						text = v.badgeText.Text,
						ring = v.ring.Color:ToHex(),
						width = v.ring.Thickness,
						held = v.ring.Color == Theme.palette.heat,
					}
				end
			end
			return nil
		elseif cmd == "reset" then
			local before = IceController.stats()
			counters.builds, counters.peakParts = 0, 0
			counters.peakSeconds, counters.seconds = 0, 0
			return before
		end
		return nil
	end
	qa.Parent = ps -- PlayerGui is cleared on respawn
	return qa
end

return IceController
