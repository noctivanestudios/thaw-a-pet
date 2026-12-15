--!strict
-- Follower skill visuals (GAME_SPEC §8 "Skill visuals", R38; SKL-01). Draws only what the server
-- publishes; nothing here changes a rule. Colours, timing, sizes and placement: Logic/SkillFxLogic.
-- * Keen nose (owner only; the target arrives on the KeenNose remote, sent to the owner alone): the
--   block gets a slowly pulsing pink outline and faint tint (a local Highlight on the block's drawn ice,
--   IceController.visualFor: the block part is an invisible hitbox, B68-1 D2) and, since spec rev 89
--   (owner 2026-12-05: "let it be above the block, just don't stuff it into the UI"), a small blocky
--   pink arrow of 4 parts over it (shared/KeenMarker, SkillFxLogic.keenMarkerFrame): over the block's
--   rarity chip while that shows, facing the camera, bobbing and swaying on the 2 s pulse, sized by
--   distance bands. Never a GUI: rev 87 removed the iteration 3 screen pin. Both hide during the
--   player's own Thaw focus and are back on the first frame after it (SkillFxLogic.keenFrame), and go
--   when the server sends "" (the follower stored). Low effects: a steady outline and a still arrow.
-- * Hearth (everyone sees it): a warm glow under the Hearth follower of every player whose `Hearth`
--   attribute is set, and a faint ground ring at the skill's true reach (EconomyData.skills.hearth.radius,
--   20 studs) round that player, for the nearest SkillFxLogic.ZONE_MAX owners (none during the local
--   player's Thaw focus). The follower is the Hearth species in the owner's `Followers` list with the
--   highest strength (rarity units x star factor), the earliest on a tie, as the server picks it
--   (Logic/BonusLogic). Low effects: both flat and steady. Codex P3: the follower is picked again only
--   when the owner's `Followers` or `Hearth` attribute changes, its model looked up only when a
--   follower model comes or goes, and measured once (SkillFxLogic.hearthEntry; counters in
--   debugState); glows out of SkillFxLogic.glowSeen (range, view cone) are hidden and not updated.
-- * Frost aura (rev 106, R38, OVH-03; everyone sees it): the same glow and reach ring as Hearth, in a
--   cold blue (SkillFxLogic.FROST_COLOR), from the owner's `Frost` attribute, at the server's reach
--   (EconomyData.skills.frostAura.radius). Both run through one Aura record each (`auras`).
-- * Sure-foot (owner only; iteration 3: the blue puff at the feet was not visible on Pine snow):
--   footprints. On each footstep (the footstep sounds' stride) a navy-rimmed frost print lies flat on
--   the ground under that foot (a raycast), stays SkillFxLogic.PRINT_LIFE s and fades; a landing from
--   a jump leaves both feet and a small two-ring burst. A fixed pool of PRINT_CAP prints (two
--   BoxHandleAdornments each, made once; the oldest is reused) and one burst; nothing is allocated
--   per frame. None in Thaw focus. Low effects: the prints stay (static, no fade), no burst.
-- * Wide net: the net disc's rim (Controllers/CatchController, SkillFxLogic.netRim). Magnet: the
--   existing coin fly and counter tick, no toast (SKL-01-AC6: no text).
-- Follower models are read from Workspace.Followers (OwnerId, FollowKey attributes), never changed.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Net = require(ReplicatedStorage.Shared.Net)
local BonusLogic = require(ReplicatedStorage.Shared.Logic.BonusLogic)
local GuideTarget = require(ReplicatedStorage.Shared.Logic.GuideTarget)
local HeatLogic = require(ReplicatedStorage.Shared.Logic.HeatLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local FollowFormation = require(ReplicatedStorage.Shared.Logic.FollowFormation)
local SkillFxLogic = require(ReplicatedStorage.Shared.Logic.SkillFxLogic)
local KeenMarker = require(ReplicatedStorage.Shared.KeenMarker)
local BeamController = require(script.Parent.BeamController)
local IceController = require(script.Parent.IceController)
local ProfileController = require(script.Parent.ProfileController)
local SettingsController = require(script.Parent.SettingsController)

local SkillFxController = {}
SkillFxController.order = 61

local RING_HEIGHT = 0.12
local RING_MIN = 4 -- studs across, at least (the glow under the follower)
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder part's axis is X: turned up, it lies flat

type Glow = { part: BasePart, across: number, shown: boolean }
type Reach = { ring: CylinderHandleAdornment, groundY: number? }
type Print = { rim: BoxHandleAdornment, core: BoxHandleAdornment }
type Burst = { outer: CylinderHandleAdornment, inner: CylinderHandleAdornment, born: number }

-- An aura skill everyone sees (Hearth; rev 106 Frost aura): the glow under the follower whose skill
-- applies and the faint reach ring round its owner, from the owner's attribute (`attr`, the strength).
type Aura = {
	skill: string, -- Config/Abilities id
	attr: string, -- player attribute the server publishes (Systems/Bonuses)
	name: string, -- instance name prefix
	color: Color3,
	zone: (number, boolean) -> SkillFxLogic.Zone,
	cache: SkillFxLogic.HearthCache<Player, Model>,
	io: SkillFxLogic.HearthIo<Player, Model>,
	glows: { [Player]: Glow },
	reaches: { [Player]: Reach },
	owners: { { key: Player, dist: number } }, -- reused every frame
	reached: { [Player]: boolean },
}

local folder: Folder? = nil
local followers: Instance? = nil -- Workspace.Followers (FollowerController makes it in init)
local auras: { Aura } = {} -- Hearth, then Frost aura (made below, after the helpers)

-- Keen nose state
local senseId = "" -- the block the server named ("" none), from the KeenNose remote
local tracker = SkillFxLogic.newKeenTracker()
local highlight: Highlight? = nil
local iceEdge: SelectionBox? = nil
local keenPart: BasePart? = nil -- the marked block while the mark shows
-- the marker: 4 parts made once (KeenMarker.build), parented to the SkillFx folder only while shown
local marker = SkillFxLogic.newKeenMarker()
local markerModel: Model? = nil
local markerParts: { BasePart } = {}
local markerShown = false
-- the block's rarity chip as IceController draws it (the marker sits over it while it shows)
local CHIP: SkillFxLogic.KeenChip =
	{ lift = IceController.CHIP_LIFT, px = IceController.CHIP_H, range = IceController.CHIP_DISTANCE }

-- Sure-foot state
local prints: { Print } = {}
local pool = SkillFxLogic.newPrintPool()
local burst: Burst? = nil
local stepAcc = 0 -- studs walked since the last print
local airSince: number? = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local filterChar: Model? = nil

local function low(): boolean
	return SettingsController.shown("lowFx") == true
end

local function blockPart(id: string): BasePart?
	for _, inst in CollectionService:GetTagged("IceBlock") do
		if inst:IsA("BasePart") and inst:GetAttribute("BlockId") == id then
			return inst
		end
	end
	return nil
end

-- Keen nose: the outline ---------------------------------------------------------------------------

-- Made once, and again if the camera that held it was replaced (its Highlight went with it; as
-- TreeAuraController's far glow).
local function ensureHighlight(): Highlight
	local h = highlight
	if h and h.Parent then
		return h
	end
	local color = SkillFxLogic.KEEN_COLOR
	local made = Instance.new("Highlight")
	made.Name = "KeenNose"
	made.OutlineColor = color
	made.FillColor = color
	made.FillTransparency = 1
	made.DepthMode = Enum.HighlightDepthMode.Occluded
	made.Enabled = false
	made.Parent = Workspace.CurrentCamera
	highlight = made
	return made
end

-- Keen nose: the marker over the block ---------------------------------------------------------------

-- The pool: made once, the first time a mark shows (KeenMarker.build: SkillFxLogic.KEEN_PARTS parts).
local function ensureMarker(): Model
	local m = markerModel
	if m then
		return m
	end
	local made, parts = KeenMarker.build()
	markerModel = made
	markerParts = parts
	return made
end

local function hideMarker()
	if not markerShown then
		return
	end
	markerShown = false
	local m = markerModel
	if m then
		m.Parent = nil
	end
end

-- One frame of the marker over `part`: CFrames every frame (one BulkMoveTo), Size on a band change.
local function placeMarker(part: BasePart, now: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		hideMarker()
		return
	end
	local m = ensureMarker()
	local resized = SkillFxLogic.keenMarkerFrame(
		marker,
		part.CFrame,
		part.Size,
		cam.CFrame,
		cam.ViewportSize.Y,
		cam.FieldOfView,
		now,
		low(),
		CHIP,
		cam.Focus.Position -- B68 D3: the chip's range may be judged from the focus
	)
	if resized then
		for i, p in markerParts do
			p.Size = marker.sizes[i]
		end
	end
	if not markerShown then
		-- into the world first (BulkMoveTo moves parts of this WorldRoot); both land before the render
		markerShown = true
		m.Parent = folder
	end
	Workspace:BulkMoveTo(markerParts, marker.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Looks the mark up again: the named block's part, unless in Thaw focus. The outline and the marker
-- show together (`keenPart`).
local function unavailable(part: BasePart): boolean
	return not GuideTarget.available(part, Players.LocalPlayer.UserId, HeatLogic.fromState(ProfileController.state))
		or (BeamController.cooldowns()[senseId] ~= nil and BeamController.cooldownLeft(part) ~= nil)
end

local function updateSense()
	local part = if SkillFxLogic.keenShown(senseId, BeamController.current()) then blockPart(senseId) else nil
	-- Focus can close before the next server scan. Do not flash the old mark on cooling ice.
	if part and unavailable(part) then
		part = nil
	end
	keenPart = part
	if not part then
		if iceEdge then
			iceEdge.Adornee = nil
		end
		local h = highlight
		if h then
			h.Adornee = nil
			h.Enabled = false
		end
		hideMarker()
		return
	end
	ensureHighlight()
end

-- The outline on the block's drawn ice (SkillFxLogic.keenAdornee; B68-1 D2: on the invisible hitbox it
-- drew nothing). Looked up every frame (one table read): the visual may be built after the mark or
-- rebuilt while it shows.
local function adornKeen(h: Highlight, part: BasePart)
	local target =
		SkillFxLogic.keenAdornee(part :: Instance, part.Transparency, IceController.visualFor(part) :: Instance?)
	if h.Adornee ~= target then
		h.Adornee = target
	end
	local on = target ~= nil
	if h.Enabled ~= on then
		h.Enabled = on
	end
end

-- Highlight catches the cap and pet, but misses the translucent Glacier faces.
-- Reuse one world outline on the rendered shell. No geometry on the hitbox.
local function ensureEdge(): SelectionBox
	local existing = iceEdge
	if existing then
		return existing
	end
	local edge = Instance.new("SelectionBox")
	edge.Name = "KeenIceEdge"
	edge.Color3 = SkillFxLogic.KEEN_COLOR
	edge.SurfaceTransparency = 1
	edge.Parent = folder
	iceEdge = edge
	return edge
end

local function outlineIce(h: Highlight, alpha: number)
	local target = h.Adornee
	local shell = target and target:FindFirstChild("Ice")
	local band = marker.band
	if not markerShown or not band or not shell or not shell:IsA("BasePart") then
		if iceEdge then
			iceEdge.Adornee = nil
		end
		return
	end
	local edge = ensureEdge()
	if edge.Adornee ~= shell then
		edge.Adornee = shell
	end
	edge.Transparency = alpha
	local width = SkillFxLogic.keenEdgeWidth(band)
	if math.abs(edge.LineThickness - width) > 1e-5 then
		edge.LineThickness = width
	end
end

local function stepKeen(now: number, dt: number)
	if SkillFxLogic.keenFrame(tracker, senseId, BeamController.current(), dt, keenPart ~= nil) then
		updateSense()
	end
	local part = keenPart
	if part and unavailable(part) then
		updateSense() -- the block streamed out or cracked
		part = keenPart
	end
	local h = if part then ensureHighlight() else highlight
	if not part or not h then
		hideMarker()
		return
	end
	adornKeen(h, part)
	local look = SkillFxLogic.keenPulse(now, low())
	h.OutlineTransparency = look.outline
	h.FillTransparency = look.fill
	placeMarker(part, now)
	outlineIce(h, look.outline)
end

-- Hearth and Frost aura --------------------------------------------------------------------------------

-- The key of the follower whose `skill` applies (the strongest; the earliest on a tie), or nil. Decodes
-- the Followers list: only through the aura's io, after the attributes changed
-- (SkillFxLogic.hearthEntry).
local function skillKey(player: Player, skill: string): number?
	local best: number? = nil
	local bestS = 0
	for _, e in FollowFormation.decode(player:GetAttribute("Followers")) do
		local d = ExhibitLogic.parseDescriptor(e.desc)
		local ability = d and Abilities.pet[d.sp]
		if d and ability and ability.id == skill then
			local sp = PetsConfig.byId[d.sp]
			local s = BonusLogic.units(sp and sp.rarity)
			if s > bestS then
				best, bestS = e.key, s
			end
		end
	end
	return best
end

-- That follower's model on this client. Scans Workspace.Followers: only through `hearthIo`, after a
-- follower model came or went.
local function followerModel(player: Player, key: number): Model?
	local f = followers
	if not f then
		return nil
	end
	for _, m in f:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("OwnerId") == player.UserId and m:GetAttribute("FollowKey") == key then
			return m
		end
	end
	return nil
end

local function dropGlow(aura: Aura, player: Player)
	local g = aura.glows[player]
	if g then
		g.part:Destroy()
		aura.glows[player] = nil
	end
end

local function dropReach(aura: Aura, player: Player)
	local r = aura.reaches[player]
	if r then
		r.ring:Destroy()
		aura.reaches[player] = nil
	end
end

local function hasAttr(player: Player, attr: string): boolean
	local strength = player:GetAttribute(attr)
	return type(strength) == "number" and strength > 0
end

-- The glow's width, the model's bounding-box bottom centre in its pivot's space, and the model's scale:
-- measured once per model (through `hearthIo`); the frame places the glow from the pivot (the follower
-- moves) and Model:GetScale() scales the measure (a huge pet grows while its owner stands, rev 67).
local function measure(model: Model): (number, Vector3, number)
	local cf, size = model:GetBoundingBox()
	local across = math.max(RING_MIN, math.max(size.X, size.Z) * 1.1)
	local bottom = model:GetPivot():PointToObjectSpace(cf.Position - Vector3.new(0, size.Y / 2, 0))
	return across, bottom, model:GetScale()
end

local function newAura(
	skill: string,
	attr: string,
	name: string,
	color: Color3,
	zone: (number, boolean) -> SkillFxLogic.Zone
): Aura
	return {
		skill = skill,
		attr = attr,
		name = name,
		color = color,
		zone = zone,
		cache = SkillFxLogic.newHearthCache(),
		io = {
			on = function(player: Player): boolean
				return hasAttr(player, attr)
			end,
			pick = function(player: Player): number?
				return skillKey(player, skill)
			end,
			find = followerModel,
			measure = measure,
		},
		glows = {},
		reaches = {},
		owners = {},
		reached = {},
	}
end

-- Hearth (a warm glow, the reach of EconomyData.skills.hearth) and, rev 106 (OVH-03), Frost aura (a
-- cold blue glow, the reach of EconomyData.skills.frostAura; §8 Skill visuals).
local hearthAura = newAura("hearth", "Hearth", "Hearth", SkillFxLogic.HEARTH_COLOR, SkillFxLogic.hearthZone)
local frostAura = newAura("frostAura", "Frost", "Frost", SkillFxLogic.FROST_COLOR, SkillFxLogic.frostZone)
auras = { hearthAura, frostAura }

-- The glow under the aura's follower (the source; spec §8 "a warm glow ring under the follower", rev
-- 106 "a cold blue ring under the follower"). `e`: the owner's cached entry. Out of
-- SkillFxLogic.glowSeen (range, view cone) the glow is hidden and not updated; in view: one CFrame and
-- one Transparency write, Size only when the width changes.
local function updateGlow(
	aura: Aura,
	player: Player,
	e: SkillFxLogic.HearthEntry<Model>,
	cam: Camera?,
	now: number,
	lowFx: boolean
)
	local model = e.model
	if not e.on or not e.key or not model then
		dropGlow(aura, player)
		return
	end
	local g = aura.glows[player]
	if not g then
		local p = Instance.new("Part")
		p.Name = `{aura.name}_{player.UserId}`
		p.Shape = Enum.PartType.Cylinder
		p.Material = Enum.Material.Neon
		p.Color = aura.color
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Parent = folder
		g = { part = p, across = 0, shown = false }
		aura.glows[player] = g
	end
	local glow = g :: Glow
	local ring = glow.part
	local pivot = model:GetPivot()
	if not cam or not SkillFxLogic.glowSeen(cam.CFrame, pivot.Position) then
		if glow.shown then
			glow.shown = false
			ring.Transparency = 1
		end
		return
	end
	glow.shown = true
	local k = if e.scale > 0 then model:GetScale() / e.scale else 1
	local across = e.across * k
	if math.abs(across - glow.across) > 1e-3 then
		glow.across = across
		ring.Size = Vector3.new(RING_HEIGHT, across, across)
	end
	ring.Transparency = SkillFxLogic.glowAlpha(now, lowFx)
	local bottom = pivot:PointToWorldSpace(e.bottom * k)
	ring.CFrame = CFrame.new(bottom.X, bottom.Y + RING_HEIGHT / 2, bottom.Z) * FLAT
end

-- The faint ground ring at the aura's true reach round its owner (`zone`: the aura's zone, e.g.
-- SkillFxLogic.hearthZone).
local function drawReach(aura: Aura, player: Player, root: BasePart, humanoid: Humanoid?, zone: SkillFxLogic.Zone)
	local r = aura.reaches[player]
	if not r then
		local ring = Instance.new("CylinderHandleAdornment")
		ring.Name = `{aura.name}Reach_{player.UserId}`
		ring.Adornee = Workspace.Terrain -- world-space CFrame
		ring.Color3 = aura.color
		ring.Height = SkillFxLogic.ZONE_HEIGHT
		ring.Parent = folder
		r = { ring = ring, groundY = nil }
		aura.reaches[player] = r
	end
	local reach = r :: Reach
	-- the feet's ground: kept through a jump (Humanoid.FloorMaterial Air) so the ring stays down
	local feet = root.Position.Y - root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
	if reach.groundY == nil or (humanoid and humanoid.FloorMaterial ~= Enum.Material.Air) then
		reach.groundY = feet
	end
	local y = (reach.groundY :: number) + SkillFxLogic.ZONE_HEIGHT / 2 + 0.05
	reach.ring.Radius = zone.radius
	reach.ring.InnerRadius = zone.inner
	reach.ring.Transparency = zone.transparency
	-- a handle cylinder's axis is its CFrame's Z: turned to point up, it lies flat on the ground
	reach.ring.CFrame = CFrame.new(root.Position.X, y, root.Position.Z) * CFrame.Angles(math.rad(90), 0, 0)
	reach.ring.Visible = true
end

local function updateAura(aura: Aura, now: number)
	local me = Players.LocalPlayer.Character
	local myRoot = me and me:FindFirstChild("HumanoidRootPart")
	local focus = BeamController.current() ~= nil
	local cam = Workspace.CurrentCamera
	local lowFx = low()
	local cache = aura.cache
	local owners = aura.owners
	table.clear(owners)
	for player in cache.entries do
		local e = SkillFxLogic.hearthEntry(cache, player, aura.io)
		local model = e and e.model
		if e and model and model.Parent ~= followers then
			-- left the folder: look it up again (the ChildRemoved already marked it; this is a guard)
			SkillFxLogic.hearthModels(cache, player)
			e = SkillFxLogic.hearthEntry(cache, player, aura.io)
		end
		if e then
			updateGlow(aura, player, e, cam, now, lowFx)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if e.on and root and root:IsA("BasePart") and myRoot and myRoot:IsA("BasePart") and not focus then
				table.insert(owners, { key = player, dist = (root.Position - myRoot.Position).Magnitude })
			end
		end
	end
	local reached = aura.reached
	table.clear(reached)
	local zone = aura.zone(now, lowFx)
	for _, player in SkillFxLogic.zoneOwners(owners) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			drawReach(aura, player, root, (char :: Model):FindFirstChildOfClass("Humanoid"), zone)
			reached[player] = true
		end
	end
	for player, r in aura.reaches do
		if not reached[player] then
			r.ring.Visible = false
			r.groundY = nil
		end
	end
end

-- Aura bookkeeping: a player's attributes and the follower models only mark the caches; the next frame
-- resolves what changed (SkillFxLogic.hearthEntry).
local function trackAuras(player: Player)
	for _, aura in auras do
		SkillFxLogic.hearthRoster(aura.cache, player)
		for _, attr in { "Followers", aura.attr } do
			player:GetAttributeChangedSignal(attr):Connect(function()
				SkillFxLogic.hearthRoster(aura.cache, player)
			end)
		end
	end
end

local function watchFollowers(f: Instance)
	followers = f
	local function changed()
		for _, aura in auras do
			SkillFxLogic.hearthModels(aura.cache)
		end
	end
	f.ChildAdded:Connect(changed)
	f.ChildRemoved:Connect(changed)
	changed()
end

-- Sure-foot -------------------------------------------------------------------------------------------

local function box(name: string, color: Color3): BoxHandleAdornment
	local b = Instance.new("BoxHandleAdornment")
	b.Name = name
	b.Adornee = Workspace.Terrain -- world-space CFrame
	b.Color3 = color
	b.AlwaysOnTop = false
	b.ZIndex = 0
	b.Visible = false
	b.Parent = folder
	return b
end

local function ring(name: string, color: Color3): CylinderHandleAdornment
	local r = Instance.new("CylinderHandleAdornment")
	r.Name = name
	r.Adornee = Workspace.Terrain
	r.Color3 = color
	r.Height = SkillFxLogic.PRINT_THICK
	r.AlwaysOnTop = false
	r.Visible = false
	r.Parent = folder
	return r
end

-- The pool, made once (PRINT_CAP prints of two adornments, one burst of two rings).
local function ensurePrints()
	if #prints > 0 then
		return
	end
	local w, l, t = SkillFxLogic.PRINT_W, SkillFxLogic.PRINT_L, SkillFxLogic.PRINT_THICK
	for i = 1, pool.cap do
		local rim = box(`SureFootPrint{i}`, SkillFxLogic.PRINT_RIM)
		rim.Size = Vector3.new(w, t, l)
		local core = box(`SureFootCore{i}`, SkillFxLogic.PRINT_CORE)
		core.Size = Vector3.new(SkillFxLogic.CORE_W, t, SkillFxLogic.CORE_L)
		prints[i] = { rim = rim, core = core }
	end
	burst = {
		outer = ring("SureFootBurst", SkillFxLogic.PRINT_RIM),
		inner = ring("SureFootBurstCore", SkillFxLogic.PRINT_CORE),
		born = -math.huge,
	}
end

local function setFilter(char: Model)
	if filterChar == char then
		return
	end
	filterChar = char
	local list: { Instance } = { char }
	if folder then
		table.insert(list, folder)
	end
	local f = followers or Workspace:FindFirstChild("Followers")
	if f then
		table.insert(list, f)
	end
	rayParams.FilterDescendantsInstances = list
end

-- The ground under `origin` (a raycast down `depth` studs): its point and normal, or nil (none, or a
-- slope steeper than 60 degrees).
local function ground(origin: Vector3, depth: number): (Vector3?, Vector3?)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -depth, 0), rayParams)
	if not hit or hit.Normal.Y < 0.5 then
		return nil, nil
	end
	return hit.Position, hit.Normal
end

-- One print under a foot of a walk along `fwd` (horizontal, unit): the pool's next slot and side (-1
-- left, 1 right). A foot over no ground (a ledge) leaves its slot hidden.
local function stamp(root: BasePart, depth: number, fwd: Vector3, now: number)
	local i, side = SkillFxLogic.takePrint(pool, now)
	local pr = prints[i]
	pr.rim.Visible = false
	pr.core.Visible = false
	local right = fwd:Cross(Vector3.yAxis)
	local at, normal = ground(root.Position + right * (side * SkillFxLogic.PRINT_SIDE), depth)
	if not at or not normal then
		return
	end
	local along = fwd - normal * fwd:Dot(normal)
	if along.Magnitude < 1e-3 then
		return
	end
	along = along.Unit
	local cf = CFrame.fromMatrix(at + normal * SkillFxLogic.PRINT_LIFT, along:Cross(normal), normal)
	local a = SkillFxLogic.PRINT_ALPHA
	pr.rim.CFrame = cf
	pr.core.CFrame = cf * CFrame.new(0, SkillFxLogic.PRINT_THICK * 0.5, 0)
	pr.rim.Transparency = a.rim
	pr.core.Transparency = a.core
	pr.rim.Visible = true
	pr.core.Visible = true
end

local function startBurst(at: Vector3, now: number)
	local b = burst
	if not b then
		return
	end
	-- a handle cylinder's axis is its CFrame's Z: turned up, it lies flat
	local cf = CFrame.new(at + Vector3.new(0, SkillFxLogic.PRINT_LIFT, 0)) * CFrame.Angles(math.rad(90), 0, 0)
	b.outer.CFrame = cf
	b.inner.CFrame = cf * CFrame.new(0, 0, -0.01)
	b.born = now
end

local function fadePrints(now: number)
	local lowFx = low()
	local a = SkillFxLogic.PRINT_ALPHA
	for i, pr in prints do
		if pr.rim.Visible then
			local k = SkillFxLogic.printFade(now - pool.born[i], lowFx)
			if k == nil then
				pr.rim.Visible = false
				pr.core.Visible = false
			elseif k > 0 then
				pr.rim.Transparency = SkillFxLogic.printAlpha(a.rim, k)
				pr.core.Transparency = SkillFxLogic.printAlpha(a.core, k)
			end
		end
	end
	local b = burst
	if b and (b.outer.Visible or now - b.born < SkillFxLogic.BURST_LIFE) then
		local r, alpha = SkillFxLogic.burst(now - b.born)
		if r and alpha then
			local width = SkillFxLogic.BURST_WIDTH
			b.outer.Radius = r
			b.outer.InnerRadius = math.max(0, r - width)
			b.inner.Radius = math.max(0, r - width)
			b.inner.InnerRadius = math.max(0, r - 2 * width)
			b.outer.Transparency = alpha
			b.inner.Transparency = alpha
			b.outer.Visible = true
			b.inner.Visible = true
		else
			b.outer.Visible = false
			b.inner.Visible = false
		end
	end
end

local function stepSureFoot(dt: number, now: number)
	fadePrints(now)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not root:IsA("BasePart") or not humanoid then
		airSince = nil
		return
	end
	if not SkillFxLogic.active(ProfileController.bonus, "sureFoot") then
		stepAcc, airSince = 0, nil
		return
	end
	ensurePrints()
	setFilter(char)
	local focus = BeamController.current() ~= nil
	local inAir = humanoid.FloorMaterial == Enum.Material.Air
	local depth = root.Size.Y / 2 + humanoid.HipHeight + 3
	local v = root.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)
	local speed = flat.Magnitude
	if inAir then
		airSince = airSince or now
		stepAcc = 0
		return
	end
	local since = airSince
	airSince = nil
	if since and not focus then
		local feet, ringOn = SkillFxLogic.landing(now - since, low())
		if feet then
			local look = root.CFrame.LookVector
			local fwd = if speed > 1 then flat.Unit else Vector3.new(look.X, 0, look.Z)
			if fwd.Magnitude > 1e-3 then
				fwd = fwd.Unit
				stamp(root, depth, fwd, now) -- both feet: the pool alternates the side
				stamp(root, depth, fwd, now)
			end
			if ringOn then
				local at = ground(root.Position, depth)
				if at then
					startBurst(at, now)
				end
			end
		end
	end
	local step, acc = SkillFxLogic.footstep(stepAcc, speed * dt, speed, not focus)
	stepAcc = acc
	if step and speed > 1e-3 then
		stamp(root, depth, flat.Unit, now)
	end
end

-- Read-only state for Studio checks (the phone checklist in docs/notes/PET-META.md).
function SkillFxController.debugState(): { [string]: any }
	local live = SkillFxLogic.livePrints(pool, os.clock())
	local shownGlows, frostGlows = 0, 0
	for _, g in hearthAura.glows do
		if g.shown then
			shownGlows += 1
		end
	end
	for _, g in frostAura.glows do
		if g.shown then
			frostGlows += 1
		end
	end
	local frostRings = 0
	for _, r in frostAura.reaches do
		if r.ring.Visible then
			frostRings += 1
		end
	end
	return {
		sense = senseId,
		outline = highlight ~= nil and highlight.Enabled,
		-- what the outline adorns (B68-1 D2): "IceVisual_<id>" (the drawn ice), never the hitbox "Ice_<id>"
		outlineOn = if highlight and highlight.Adornee then highlight.Adornee.Name else "",
		-- the Keen nose marker: shown, parts made (the pool, at most SkillFxLogic.KEEN_PARTS), its height
		-- in studs and size band, and how often its Size was written
		marker = markerShown,
		markerParts = #markerParts,
		markerHeight = marker.height,
		markerBand = marker.band,
		markerResizes = marker.resizes,
		prints = live,
		pool = #prints,
		-- Hearth (Codex P3): decodes, scans and measures since start (flat while nothing changes), glows
		-- made and updated this frame
		hearthPicks = hearthAura.cache.picks,
		hearthFinds = hearthAura.cache.finds,
		hearthMeasures = hearthAura.cache.measures,
		glows = shownGlows,
		-- Frost aura (rev 106, OVH-03-AC4): glows shown and reach rings drawn this frame, and the same
		-- counters as Hearth
		frostGlows = frostGlows,
		frostRings = frostRings,
		frostPicks = frostAura.cache.picks,
		frostFinds = frostAura.cache.finds,
	}
end

function SkillFxController.init() end

function SkillFxController.start(_snapshot: { [string]: any })
	local f = Instance.new("Folder")
	f.Name = "SkillFx"
	f.Parent = Workspace
	folder = f
	-- owner only: the server sends this player's target to this player alone (SKL-01-AC5)
	Net.event("KeenNose").OnClientEvent:Connect(function(id: any)
		senseId = BonusLogic.senseId(id)
		updateSense()
	end)
	-- Hearth and Frost aura: the caches are marked by these events and resolved by the frame
	for _, player in Players:GetPlayers() do
		trackAuras(player)
	end
	Players.PlayerAdded:Connect(trackAuras)
	local fol = Workspace:FindFirstChild("Followers")
	if fol then
		watchFollowers(fol)
	else
		local conn: RBXScriptConnection? = nil
		conn = Workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == "Followers" and not followers then
				watchFollowers(child)
				if conn then
					conn:Disconnect()
				end
			end
		end)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		stepKeen(now, dt)
		for _, aura in auras do
			updateAura(aura, now)
		end
		stepSureFoot(dt, now)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, aura in auras do
			dropGlow(aura, player)
			dropReach(aura, player)
			SkillFxLogic.hearthDrop(aura.cache, player)
		end
	end)
end

return SkillFxController
