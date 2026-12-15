--!strict
-- Follower pets (GAME_SPEC §4 Pets, R40, R41, §11; PET-01, FOL-03, FOL-01). The server records the
-- followers in the profile and replicates what they look like as the player attribute `Followers`
-- ("key=species:size:variant:stars::grade;..." in follow order, Logic/FollowFormation.encode; the
-- single `Follower` descriptor of saves before rev 60 is still read). Every client draws every
-- player's followers locally: anchored, non-colliding models moved each frame, so there is no physics
-- or network ownership involved.
--
-- Walking and standing: each pet trails its formation slot (Logic/FollowFormation.layout: an uneven
-- fan beside and behind the owner, the biggest pets on the rear lines, nearest edges within 6 studs
-- while there is room, never beyond 12) by PetLogic.followStep along the owner's walking direction, at
-- its own lag; a separation pass keeps the boxes apart and out of the owner's arms band.
--
-- Size (rev 65 and rev 67, owner: "a huge pet should shrink only while moving. When stopped, it should
-- quickly animate back to its original size"): each pet is built at its moving size (PetLogic.
-- followScale through PetLook: at most the Large class size). Per owner, Logic/FollowSize tells moving
-- from stopped (smoothed speed, hysteresis, debounce; the Thaw focus holds the own owner stopped).
-- While stopped a pet whose full world size is bigger (only huge pets) grows back to it with a quick
-- tween with a small overshoot; when the owner moves it shrinks back as quickly; a turn mid-way starts
-- from where it is. Model:ScaleTo runs only on a pet whose size changes, only during that tween, and
-- the tags move with the head. The formation has two layouts, one for the moving boxes and one for the
-- full ones (FollowFormation.layout); the stopped one is used while stopped, and the pets glide to it
-- over the same time. Every other class never changes size. Layouts are computed over several frames
-- (at most LAYOUT_BUDGET a frame for all owners) with the provisional formation meanwhile.
--
-- Rest slots (rev 72; the owner chose "Ставати збоку", stand to the side, for a huge pet at rest that
-- stood between the camera and the player and turned translucent): the local player's stopped layout
-- keeps every footprint off the strip from the player toward the camera (FollowFormation.strip at
-- the camera's direction in walking space, in REST_STEP steps; memoised). When the player stops, the
-- pets glide to it (over the grow's time, longer for a longer step: REST_SPEED, at most
-- REST_MAX_TIME) as soon as it is known; while the player stands, a follower the walk fade
-- (UI/FocusClear) keeps faded for REST_DWELL makes the layout follow the camera again. Walking
-- layouts and other players' formations are as before.
--
-- Thaw focus (R41, owner in capitals: followers must absolutely not block the view while thawing):
-- BeamController calls `focusOn`; every own follower walks round the block to a spot behind the plane
-- of its front face (FollowFormation.focusSpots: beside the block on the character's side, then the
-- other side, then behind it; each spot on walkable floor with an empty box, an engine query here, and
-- off the focus camera's screen area of the block, beam and character, FollowFormation.keepRect). A
-- follower with no free spot is hidden until the focus ends (UI/FocusClear.forceHide). `focusOff`
-- walks them back to their formation slots. FocusClear hides anything still on a sight line or on that
-- screen area, and every follower tag for the whole focus.
--
-- Chase (R41): while the player's own runner is out, own followers keep to the rear (their whole body
-- behind the owner, never ahead of the walking direction) and FocusClear fades any follower on the
-- camera-to-runner line.
--
-- Drawing budget (§13, FOL-01-AC7): own followers are full models; of other players' followers within
-- 120 studs the nearest FULL_MAX (FULL_MAX_LOW with Low effects) are full models and the rest 6-9-part
-- silhouettes (Shared/Silhouette in the species' body colour) up to CrowdBudget.FOLLOW_DRAWN drawn in
-- all (spec rev 112, 16 players: the rest are not drawn); none beyond 120 studs; an owner beyond
-- 60 studs has its followers moved at 10 Hz. `budget` reports the counts and the frame time (LAUNCH-02).
--
-- Cleaned on respawn and leave; other players' followers are hidden beyond 120 studs (§13). The
-- ground under a pet is read at most 10 times a second while it moves and once a second while it
-- stands (Logic/GroundSample). QLT-02: a tag "Name" within ExhibitLogic.TAG_RANGE (rev 50: the owner's
-- filtered nickname, attribute `FollowerNames`) and the S / S+ glint. No star badge over the tag: spec
-- rev 87 (owner 2026-12-05: "why do you show the pet's evolution number next to its name?"); stars
-- show in the Pets panel only. Tags that would cover a nearer follower's tag rise above it on screen
-- (Logic/TagStack, 2026-12-05).

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PetLogic = require(ReplicatedStorage.Shared.Logic.PetLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local FollowFormation = require(ReplicatedStorage.Shared.Logic.FollowFormation)
local HubLayout = require(ReplicatedStorage.Shared.HubLayout)
local CrowdBudget = require(ReplicatedStorage.Shared.Logic.CrowdBudget)
local FollowRest = require(ReplicatedStorage.Shared.Logic.FollowRest)
local SleepLetters = require(script.Parent.Parent.Effects.SleepLetters)
local FeedbackAudio = require(script.Parent.Parent.Effects.FeedbackAudio)
local FollowSize = require(ReplicatedStorage.Shared.Logic.FollowSize)
local FocusFrame = require(ReplicatedStorage.Shared.Logic.FocusFrame)
local GroundSample = require(ReplicatedStorage.Shared.Logic.GroundSample)
local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local TagStack = require(ReplicatedStorage.Shared.Logic.TagStack)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local Theme = require(ReplicatedStorage.Shared.Theme)
local PetLook = require(ReplicatedStorage.Shared.Logic.PetLook)
local PetDisplay = require(ReplicatedStorage.Shared.PetDisplay)
local Silhouette = require(ReplicatedStorage.Shared.Silhouette)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local FocusClear = require(script.Parent.Parent.UI.FocusClear)
local BandClear = require(script.Parent.Parent.UI.BandClear)
local HudController = require(script.Parent.HudController)
local GlintController = require(script.Parent.GlintController)
local CatchController = require(script.Parent.CatchController)
local SettingsController = require(script.Parent.SettingsController)

local FollowerController = {}
local companions: { [Model]: FollowRest.State } = {}

function FollowerController.companion(model: Model): FollowRest.State?
	return companions[model]
end

local lastCue: { [string]: number } = {}
local fallback: { [string]: string } = { sleep = "pet_store", wake = "pet_show", happy = "pet_follow" }

local function playCue(model: Model, cue: string)
	local now = os.clock()
	if now - (lastCue[cue] or -math.huge) < 16 then
		return -- one cue for the pack, even when five pets settle several seconds apart
	end
	lastCue[cue] = now
	local role = "pet_" .. cue
	FeedbackAudio.play(if FeedbackAudio.ready(role) then role else fallback[cue], {
		part = model.PrimaryPart,
		range = 42,
		volume = if cue == "sleep" then 0.32 else 0.24,
		pitch = if cue == "sleep" then 0.76 else 1.08,
	})
end

FollowerController.order = 40

local CULL_DISTANCE = 120
local HOP_HEIGHT = 0.3
local HOP_RATE = 11
local OWNER_VEL_RATE = 12 -- 1/s smoothing of the owner's measured walking velocity
local TAG_W, TAG_H = 3.4, 0.64 -- the tag in studs: one row, as tall as a pen tag's name row
local TAG_GAP = 0.3 -- between the head and the tag (ExhibitLogic.TAG_GAP)
local TAG_PLATE_GAP = 0.12 -- studs between the name and the Spark plate
FollowerController.FOCUS_SPEED = 18 -- studs/s to the spot behind the face (R41)
FollowerController.RETURN_SPEED = 16 -- studs/s back to the formation after the focus (more while the owner walks)
FollowerController.RETURN_TIME = 1.3 -- seconds: a longer way back is walked faster (FOL-03-AC2: back within 2 s)
FollowerController.FOCUS_TIME = 1.2 -- seconds: a longer way to the spot is walked faster (there as the camera settles)
FollowerController.SEPARATE_GAP = 0.15 -- studs the separation pass keeps between boxes while moving
FollowerController.CHASE_BACK = 0.5 -- studs a follower's front stays behind its owner's root in a chase
FollowerController.ARRIVE = 0.3 -- studs: a returning follower is back on its slot
-- the drawing budget (§13 rev 60): other players' followers drawn as full models, the rest silhouettes
-- (rev 112: up to CrowdBudget.FOLLOW_DRAWN drawn in all; the caps live in Logic/CrowdBudget)
FollowerController.FULL_MAX = CrowdBudget.FOLLOW_FULL
FollowerController.FULL_MAX_LOW = CrowdBudget.FOLLOW_FULL_LOW -- with Low effects
FollowerController.SLOW_DISTANCE = 60 -- owners further than this from the camera: followers at 10 Hz
FollowerController.SLOW_DT = 0.1
FollowerController.RANK_EVERY = 0.25 -- seconds between picks of the nearest full models
FollowerController.FRAME_SAMPLES = 600 -- step times kept for `budget` (about 10 s at 60 FPS)
-- rev 72 rest slots off the camera line (own followers)
FollowerController.REST_STEP = 5 -- degrees: the camera direction a rest layout is asked for, stepped
FollowerController.REST_DWELL = 0.65 -- let short camera pans pass without moving the pack
FollowerController.REST_SPEED = 40 -- studs/s: a longer step to a rest slot takes longer than the grow
FollowerController.REST_MAX_TIME = 0.45 -- seconds: the longest glide to the rest slots

type Mode = "follow" | "focus" | "return"
type Lod = CrowdBudget.Lod -- "full" | "sil" | "off" (rev 112: beyond the drawn cap, not drawn)

type Pet = {
	companion: FollowRest.State,
	key: number,
	desc: string,
	sp: string,
	model: Model?,
	sil: Model?, -- the silhouette (other players' followers beyond the full-model budget), built on demand
	lod: Lod, -- what is drawn: own followers are always "full"
	parts: number, -- parts in `model` (the budget's part count)
	w: number, -- footprint across (X) as drawn now
	l: number, -- footprint along its facing (Z)
	h: number, -- height
	capW: number, -- footprint and height at the moving size (rev 65: at most the Large class size)
	capL: number,
	capH: number,
	ratio: number, -- full world size over the moving size (1 for every class up to large; rev 67)
	size: FollowSize.Tween?, -- the size tween (nil: it never changes size)
	k: number, -- the scale factor drawn now (FollowSize.scale(ratio, size.x))
	modelK: number, -- the scale `model` was last set to
	silK: number, -- ... and `sil`
	boards: { { g: BillboardGui, base: Vector3, size: UDim2 } }, -- the tags at scale 1
	rise: number, -- the head's height over the body at scale 1 (the tags follow it)
	slotCap: FollowFormation.Slot?, -- the slot for the moving boxes
	slotFull: FollowFormation.Slot?, -- ... and for the full ones (the same unless it grows)
	blendFrom: Vector3?, -- where it was when its owner stopped (it glides to its stopped slot)
	slot: FollowFormation.Slot?,
	shape: PetLogic.FollowShape,
	follow: PetLogic.Follow?,
	beforeMove: PetLogic.Follow?,
	y: number?, -- smoothed ground height under the pet
	hop: number,
	groundY: number?, -- the ground height last read under the pet (nil: nothing hit)
	groundAt: Vector3?, -- where (X, Z) it was read; nil: read it next frame
	groundAge: number, -- seconds since that read
	mode: Mode,
	path: { Vector3 }, -- focus or return waypoints (ground points)
	leg: number,
	spotYaw: number?, -- facing at the focus spot
	hidden: boolean, -- no focus spot: hidden until the focus ends
	offAt: number?, -- os.clock() when its return started (checks)
	pace: number, -- studs/s along the current focus or return way
	backAt: number?, -- os.clock() when it was back in its formation slot (checks)
}

type View = {
	player: Player?, -- nil: a Studio test owner (`bot`, FOL-01-AC7)
	bot: Model?,
	botEntries: { FollowFormation.Entry }?,
	label: string, -- for model names: the player's UserId or the test owner's name
	acc: number, -- seconds since this owner's followers last moved (10 Hz beyond SLOW_DISTANCE)
	pets: { Pet },
	ownerPrev: Vector3?, -- the owner's root position last frame
	ownerVel: Vector3, -- the owner's smoothed horizontal velocity, measured from root positions
	heading: Vector3, -- the owner's smoothed walking direction
	motion: FollowSize.Motion, -- moving or stopped (rev 67; rev 71: the own owner from intent)
	motionSpeed: number, -- a replicated owner's speed smoothed at FollowSize.SPEED_RATE (rev 71)
	growers: boolean, -- some pet changes size (a huge one)
	blend: FollowSize.Tween, -- the glide to the stopped slots (progress 0..1)
	layoutGen: number, -- bumped on every relayout: a layout job for an older set is not applied
	restWant: string?, -- rev 72 (own owner): the rest layout asked for ("@<degrees>", "@-": no strip)
	restAngle: number?, -- ... its camera direction (degrees, walking space)
	restOk: boolean, -- pet.slotFull holds that rest layout
	restGlide: boolean, -- it arrived while the owner stands: glide to it next step
	restFaded: number, -- seconds a standing follower has been faded by the walk fade
	conns: { RBXScriptConnection },
	ray: RaycastParams, -- excludes the followers and this owner's character
	rayFor: Model?, -- the character `ray` excludes now
	ground: { y: number?, at: Vector3?, age: number }, -- the owner's ground last read (audit #12)
}

local localPlayer = Players.LocalPlayer
local views: { [any]: View } = {} -- by Player, or by a Studio test owner's model
local rankWait = 0
local folder: Folder = nil :: any
local raysCast = 0 -- ground reads since start (FollowerController.rayCount)
local testEntries: { [Player]: { FollowFormation.Entry } } = {} -- Studio test hook (FOL-03-AC3)
-- FTU-01 (§9 rev 63): the first pet appears beside its owner once its reveal card closes, so the FTUE
-- holds rebuilds of the local player's followers through the first chase and card (`holdOwn`)
local ownHeld = false
local curiousAt = -math.huge
local ownPending = false
local focusFace: FocusFrame.Face? = nil
local chasing = false
local testBlocked = false -- Studio checks: every focus spot taken (FOL-03-AC4)
local chaseSample: ((number) -> ())? = nil -- Studio checks: the chase probe, run after each draw (FOL-03-AC5)
local formationSample: (() -> ())? = nil -- Studio checks: the formation probe, after each draw (FOL-01-AC6)
local spotMs = 0 -- Studio checks: how long the last focus spot search took (ms)
-- Studio checks: why focus spots were refused (floor misses, boxes and their first blocking part)
local spotStats: { ground: number, queries: number, by: { [string]: number } }? = nil

-- Horizontal footprint (width X, length Z) and height of a built model: PetBuilder's measured extents
-- times any ScaleTo since; the bounding box when the model does not carry them.
local function extents(model: Model): (number, number, number)
	local w, l, h = model:GetAttribute("Width"), model:GetAttribute("Length"), model:GetAttribute("Height")
	local k = model:GetScale()
	local _, size = model:GetBoundingBox()
	return if type(w) == "number" then w * k else size.X,
		if type(l) == "number" then l * k else size.Z,
		if type(h) == "number" then h * k else size.Y
end

-- The follower's tag (GAME_SPEC §8 Spark, QLT-02): "Name  [B]" in studs above the head, like a pen
-- tag's name row, the grade on its neutral plate; the name alone without a grade. Rev 50: `nick`, the
-- server-filtered nickname, replaces the species name.
local function addTag(model: Model, sp: string, sk: any, nick: string?)
	local species = PetsConfig.byId[sp]
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not species or not body then
		return
	end
	local box, size = model:GetBoundingBox()
	local top = box.Position.Y + size.Y / 2
	local g = Instance.new("BillboardGui")
	g.Name = "Tag"
	g.Adornee = body
	g.Size = UDim2.fromScale(TAG_W, TAG_H)
	g.StudsOffsetWorldSpace = Vector3.new(0, top - body.Position.Y + TAG_GAP + TAG_H / 2, 0)
	g.MaxDistance = ExhibitLogic.TAG_RANGE
	g.LightInfluence = 0
	g.AlwaysOnTop = false -- Studio captures skip AlwaysOnTop billboards (LESSONS 2026-12-03)
	local plate = if SparkDisplay.SHOW_IN_WORLD then SparkBadge.world(g, sk) else nil -- rev 45
	local nameShare = 1
	if plate then
		local plateH = TAG_H * SparkDisplay.WORLD_ROW
		local w = plateH * SparkDisplay.WORLD_ASPECT
		plate.Size = UDim2.fromScale(w / TAG_W, plateH / TAG_H)
		plate.Position = UDim2.fromScale(1 - w / TAG_W, (1 - plateH / TAG_H) / 2)
		nameShare = 1 - (w + TAG_PLATE_GAP) / TAG_W
	end
	local rarity = Rarities.byId[species.rarity] or Rarities.list[1]
	local name = Instance.new("TextLabel")
	name.Name = "PetName"
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromScale(nameShare, 1)
	name.TextScaled = true
	name.FontFace = Theme.font.display
	name.TextColor3 = if rarity.id == "divine" then Rarities.DIVINE_RIM else rarity.color
	name.TextStrokeColor3 = Theme.palette.stroke
	name.TextStrokeTransparency = 0.35
	name.AutoLocalize = false -- may be a player's nickname (rev 50)
	name.Text = PetNameLogic.title(nick, species.name)
	name.Parent = g
	g.Parent = model
end

-- Rev 50 / rev 60: the owner's nickname for follower `index` (filtered by the server; nil = species).
local function nickOf(player: Player, index: number): string?
	local names = player:GetAttribute("FollowerNames")
	if type(names) == "string" then
		local nick = PetNameLogic.decodeShow(names)[index]
		return if type(nick) == "string" and nick ~= "" then nick else nil
	end
	local one = player:GetAttribute("FollowerName") -- saves published before rev 60
	return if index == 1 and type(one) == "string" and one ~= "" then one else nil
end

-- The followers a player has now, in follow order: the Studio test hook, else `Followers`, else the
-- single `Follower` of a server that has not published `Followers`.
local function entriesOf(player: Player): { FollowFormation.Entry }
	local test = testEntries[player]
	if test then
		return test
	end
	local list = player:GetAttribute("Followers")
	if type(list) == "string" then
		return FollowFormation.decode(list)
	end
	local one = player:GetAttribute("Follower")
	if type(one) == "string" and one ~= "" then
		return { { key = FollowFormation.seed(one), desc = one } }
	end
	return {}
end

local function destroyPet(pet: Pet)
	local model = pet.model
	if model then
		companions[model] = nil
		GlintController.remove(model)
		FocusClear.forceHide(model, false)
		model:Destroy()
		pet.model = nil
	end
	local sil = pet.sil
	if sil then
		FocusClear.forceHide(sil, false)
		sil:Destroy()
		pet.sil = nil
	end
end

local function partCount(model: Model): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

-- The silhouette of an other player's follower (6-9 parts, Shared/Silhouette by body plan, the
-- species' body colour, about the pet's length), built the first time the budget asks for it.
local function silOf(pet: Pet): Model?
	if pet.sil then
		return pet.sil
	end
	local sp = PetsConfig.byId[pet.sp]
	if not sp then
		return nil
	end
	local color = if type(sp.c) == "table" and type(sp.c[1]) == "string" then Color3.fromHex(sp.c[1]) else nil
	-- built at the moving size, then scaled like the model (rev 67)
	local m =
		Silhouette.build(folder, `Silhouette_{pet.key}`, sp.plan, CFrame.new(), math.max(pet.capL, pet.capW) / 4, color)
	m.Parent = nil
	pet.silK = 1
	m:SetAttribute("FollowKey", pet.key)
	m:SetAttribute("Silhouette", true)
	pet.sil = m
	return m
end

-- The character a view's followers trail: the player's, or the Studio test owner.
local function characterOf(view: View): Model?
	local player = view.player
	return if player then player.Character else view.bot
end

-- A pet for one entry (nil when the descriptor is not a known species).
local function newPet(view: View, entry: FollowFormation.Entry, index: number): Pet?
	local player = view.player
	local d = ExhibitLogic.parseDescriptor(entry.desc) -- "sp:sz:va:stars::grade", the exhibit's descriptor
	if not d then
		return nil
	end
	-- built at the moving size (Logic/PetLook "follower": the runner's size, at most the Large class's, rev 65);
	-- a huge pet is scaled up to its world size while its owner stands (rev 67)
	local look = PetLook.describe({ sp = d.sp, sz = d.sz, va = d.va, stars = d.stars }, "follower")
	if not look then
		return nil
	end
	local model = PetDisplay.model(look)
	model.Name = `Follower_{view.label}_{index}`
	model:SetAttribute("OwnerId", if player then player.UserId else 0)
	model:SetAttribute("FollowKey", entry.key)
	addTag(model, d.sp, d.sk, if player then nickOf(player, index) else nil)
	GlintController.add(model, d.sk) -- S and S+ glint (QLT-02 AC5)
	local w, l, h = extents(model)
	-- rev 67: the full world size over the moving size; only a huge pet has more than 1
	local follow = PetLogic.followScale(d.sp, d.sz)
	local ratio = if follow > 0 then PetLogic.worldScale(d.sp, d.sz) / follow else 1
	local grows = ratio > 1 + 1e-6
	local boards = {}
	local rise = 0
	if grows then
		for _, g in model:GetDescendants() do
			if g:IsA("BillboardGui") then
				table.insert(boards, { g = g, base = g.StudsOffsetWorldSpace, size = g.Size })
			end
		end
		local body = model.PrimaryPart
		if body then
			local box, extent = model:GetBoundingBox()
			rise = box.Position.Y + extent.Y / 2 - body.Position.Y
		end
	end
	local companion = FollowRest.new((FollowFormation.seed(entry.key) * 0.618033989) % 1)
	companions[model] = companion
	return {
		companion = companion,
		key = entry.key,
		desc = entry.desc,
		sp = d.sp,
		model = model, -- parented by the step once the owner's root is known
		sil = nil,
		-- A new remote pet has no draw slot until it participates in a ranking.
		lod = if player ~= nil and player == localPlayer then "full" else "off",
		parts = partCount(model),
		w = w,
		l = l,
		h = h,
		capW = w,
		capL = l,
		capH = h,
		ratio = if grows then ratio else 1,
		size = if grows then FollowSize.tween(FollowSize.target(view.motion.moving)) else nil,
		k = 1,
		modelK = 1,
		silK = 1,
		boards = boards,
		rise = rise,
		slotCap = nil,
		slotFull = nil,
		blendFrom = nil,
		slot = nil,
		shape = PetLogic.followShape(w, l),
		follow = nil,
		y = nil,
		hop = 0,
		groundY = nil,
		groundAt = nil,
		groundAge = 0,
		mode = "follow",
		path = {},
		leg = 1,
		spotYaw = nil,
		hidden = false,
		offAt = nil,
		backAt = nil,
		pace = FollowerController.FOCUS_SPEED,
	}
end

-- The farthest of a pet's slots at its two sizes (rev 67): the leashes allow it, so switching from one
-- layout to the other never pulls a pet in at once; it walks or glides there.
local function slotReach(pet: Pet, slot: FollowFormation.Slot?): number
	local cap, full = pet.slotCap, pet.slotFull
	return math.max(
		if slot then slot.pos.Magnitude else 0,
		if cap then cap.pos.Magnitude else 0,
		if full then full.pos.Magnitude else 0
	)
end

-- The walking shape of a pet on its formation slot: it trails the slot at its own lag and, while the
-- owner stands, keeps within a band round the slot's distance.
local function shapeFor(pet: Pet, slot: FollowFormation.Slot, full: boolean): PetLogic.FollowShape
	local dist = slot.pos.Magnitude
	local k = if full then pet.ratio else 1
	local reach = math.min(pet.capW, pet.capL) * k / 2
	return {
		near = math.max(dist - 0.5, 0.1),
		far = dist + 1,
		rest = dist,
		slot = Vector3.new(slot.pos.X, 0, slot.pos.Y),
		reach = reach,
		leash = slotReach(pet, slot) + 1.5,
		sharp = 1 / slot.lag,
	}
end

-- The drawn size from the size tween: the scale factor and the footprint.
local function setK(pet: Pet)
	local tw = pet.size
	local k = if tw then FollowSize.scale(pet.ratio, tw.x) else 1
	pet.k = k
	pet.w, pet.l, pet.h = pet.capW * k, pet.capL * k, pet.capH * k
end

local scaleCalls = 0 -- Model:ScaleTo calls since start (Studio checks, rev 67: only while a size changes)

-- Sets a drawn model to the pet's scale factor when it differs (Model:ScaleTo about the bottom-centre
-- pivot, so the feet stay on the ground); the tags keep their size and stay over the head.
local function syncScale(pet: Pet, m: Model?, isSil: boolean)
	if not m then
		return
	end
	local cur = if isSil then pet.silK else pet.modelK
	if math.abs(cur - pet.k) < 1e-4 then
		return
	end
	m:ScaleTo(pet.k)
	scaleCalls += 1
	if isSil then
		pet.silK = pet.k
	else
		pet.modelK = pet.k
		for _, b in pet.boards do
			b.g.StudsOffsetWorldSpace = b.base + Vector3.new(0, (pet.k - 1) * pet.rise, 0)
			b.g.Size = b.size
		end
	end
end

-- Layouts (rev 67 performance): FollowFormation.layout runs as a job spread over frames, at most
-- LAYOUT_BUDGET seconds of layout work per frame for every owner together (the own owner's first, and
-- of its two layouts the one its motion state uses first); until a job ends its pets use the cheap
-- provisional formation (FollowFormation.provisional: the packed shape, rules kept). Results are
-- memoised by the keys and boxes, so a respawn, a rejoin or the same set again costs nothing. (Not by
-- the boxes alone: each pet's slot carries its own offset from its uid.) Slots are never written after
-- the layout, so sharing them is safe.
FollowerController.LAYOUT_BUDGET = 0.002
local LAYOUT_MEMO_MAX = 256 -- rev 72: rest layouts are memoised per camera direction too
local layoutMemo: { [string]: { FollowFormation.Slot } } = {}
local layoutMemoCount = 0

type LayoutTask = {
	view: View,
	full: boolean, -- the full boxes' layout (else the moving boxes')
	both: boolean, -- no follower changes size: the one layout serves both
	rest: string?, -- rev 72: the own owner's rest layout (its restWant)
	id: string,
	gen: number,
	job: FollowFormation.Job,
}
local layoutQueue: { LayoutTask } = {}
-- Studio checks: jobs finished, the longest slice, the most layout time in one frame (ms), the most
-- work and frames one job took, and failures (a failed job falls back to the provisional formation)
local layoutStats = { jobs = 0, maxSliceMs = 0, maxFrameMs = 0, maxWorkMs = 0, maxFrames = 0, failed = 0 }
-- Studio checks (rev 72): rest layouts asked for, memo hits, glides started, and asks after a fade
local restStats = { asked = 0, memo = 0, glides = 0, refade = 0 }

local function layoutId(list: { FollowFormation.Pet }): string
	local sig = table.create(#list)
	for i, p in list do
		sig[i] = string.format("%s:%.3f:%.3f", tostring(p.key), p.w, p.l)
	end
	return table.concat(sig, "|")
end

local function remember(id: string, slots: { FollowFormation.Slot })
	if layoutMemoCount >= LAYOUT_MEMO_MAX then
		table.clear(layoutMemo)
		layoutMemoCount = 0
	end
	layoutMemo[id] = slots
	layoutMemoCount += 1
end

local function dropLayouts(view: View)
	for i = #layoutQueue, 1, -1 do
		if layoutQueue[i].view == view then
			table.remove(layoutQueue, i)
		end
	end
	view.restWant, view.restOk = nil, false -- a rest job dropped here is asked for again
end

-- The slots for `list` now: the memoised layout, or the provisional formation while a job (queued
-- here) computes the real one. Returns whether it is provisional.
local function layoutFor(
	view: View,
	list: { FollowFormation.Pet },
	full: boolean,
	both: boolean
): ({ FollowFormation.Slot }, boolean)
	if #list == 0 then
		return {}, false
	end
	local id = layoutId(list)
	local hit = layoutMemo[id]
	if hit then
		return hit, false
	end
	local task: LayoutTask = {
		view = view,
		full = full,
		both = both,
		id = id,
		gen = view.layoutGen,
		job = FollowFormation.layoutJob(list),
	}
	-- the own owner's layouts go before every other owner's
	local at = #layoutQueue + 1
	if view.player ~= nil and view.player == localPlayer then
		at = 1
		while at <= #layoutQueue and layoutQueue[at].view.player == localPlayer do
			at += 1
		end
	end
	table.insert(layoutQueue, at, task)
	return FollowFormation.provisional(list), true
end

-- Each pet's slot and walking shape for its owner's motion state: the full boxes' layout while
-- stopped, the moving boxes' while moving (rev 67). Rev 72: while the own owner's rest layout is being
-- computed, the moving slot stands in (the pets stay where they are until it is known).
local function useSlots(view: View)
	local full = not view.motion.moving
	for _, pet in view.pets do
		local slot = if full then pet.slotFull or pet.slotCap else pet.slotCap
		pet.slot = slot
		if slot then
			pet.shape = shapeFor(pet, slot, full)
		end
	end
end

local function isOwn(view: View): boolean
	return view.player ~= nil and view.player == localPlayer
end

-- Where a new own-owner job goes: `first` at the front, else after the own owner's other jobs.
local function ownSlot(first: boolean): number
	if first then
		return 1
	end
	local at = 1
	while at <= #layoutQueue and layoutQueue[at].view.player == localPlayer do
		at += 1
	end
	return at
end

-- Rev 72: the camera's direction from the owner in walking space (FollowFormation.cameraAngle).
local function cameraAngle(view: View, rootPos: Vector3, camPos: Vector3): number?
	return FollowFormation.cameraAngle(view.heading, rootPos, camPos)
end

local function cameraAngleNow(view: View): number?
	local character = characterOf(view)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	if not (root and root:IsA("BasePart") and camera) then
		return nil
	end
	return cameraAngle(view, root.Position, camera.CFrame.Position)
end

-- Rev 72: asks for the own owner's rest layout (full boxes, the strip toward the camera at `angle` in
-- REST_STEP steps). Returns whether pet.slotFull holds it now (memoised or already there), and whether
-- the ask changed it. While the job runs keep the current slots, including on a camera pan.
local function askRest(view: View, angle: number?, first: boolean): (boolean, boolean)
	local step = FollowerController.REST_STEP
	local stepped = if angle then math.round(angle / step) * step else nil
	local want = if stepped then `@{stepped}` else "@-"
	if want == view.restWant then
		return view.restOk, false
	end
	restStats.asked += 1
	view.restWant, view.restAngle, view.restOk = want, stepped, false
	for i = #layoutQueue, 1, -1 do
		local q = layoutQueue[i]
		if q.view == view and q.rest then
			table.remove(layoutQueue, i) -- an older direction
		end
	end
	local list: { FollowFormation.Pet } = {}
	local previous: { FollowFormation.Slot } = {}
	local anchors: { string } = {}
	for i, pet in view.pets do
		list[i] = { w = pet.capW * pet.ratio, l = pet.capL * pet.ratio, key = pet.key }
		local slot = pet.slot or pet.slotCap
		if slot then
			table.insert(previous, slot)
			table.insert(anchors, string.format("%.4f,%.4f", slot.pos.X, slot.pos.Y))
		end
	end
	local id = layoutId(list) .. want .. "/" .. table.concat(anchors, "|")
	local hit = if #list == 0 then {} else layoutMemo[id]
	if hit then
		restStats.memo += 1
		for i, pet in view.pets do
			pet.slotFull = hit[i]
		end
		view.restOk = true
		return true, true
	end
	for _, pet in view.pets do
		pet.slotFull = pet.slot
	end
	local task: LayoutTask = {
		view = view,
		full = true,
		both = false,
		rest = want,
		id = id,
		gen = view.layoutGen,
		job = FollowFormation.layoutJob(list, if stepped then FollowFormation.strip(stepped) else nil, previous),
	}
	table.insert(layoutQueue, ownSlot(first), task)
	return false, true
end

local function relayout(view: View)
	view.layoutGen += 1
	dropLayouts(view)
	local cap: { FollowFormation.Pet } = {}
	local full: { FollowFormation.Pet } = {}
	local growers = false
	for i, pet in view.pets do
		cap[i] = { w = pet.capW, l = pet.capL, key = pet.key }
		full[i] = { w = pet.capW * pet.ratio, l = pet.capL * pet.ratio, key = pet.key }
		growers = growers or pet.size ~= nil
	end
	view.growers = growers
	if isOwn(view) then
		-- rev 72: the moving layout and the rest layout (the one in use first in line)
		view.restWant, view.restOk = nil, false
		local stopped = not view.motion.moving
		local angle = cameraAngleNow(view)
		local slotsCap = layoutFor(view, cap, false, false)
		for i, pet in view.pets do
			pet.slotCap = slotsCap[i]
			pet.slot = slotsCap[i]
			setK(pet)
		end
		askRest(view, angle, stopped)
		view.restGlide = stopped and view.restOk
		useSlots(view)
		return
	end
	local slotsCap, slotsFull
	if not growers then
		slotsCap = layoutFor(view, cap, false, true)
		slotsFull = slotsCap
	elseif view.motion.moving then
		slotsCap = layoutFor(view, cap, false, false)
		slotsFull = layoutFor(view, full, true, false)
	else
		-- the layout in use first (queued in front of the other one)
		slotsFull = layoutFor(view, full, true, false)
		slotsCap = layoutFor(view, cap, false, false)
	end
	for i, pet in view.pets do
		pet.slotCap, pet.slotFull = slotsCap[i], slotsFull[i]
		setK(pet)
	end
	useSlots(view)
end

-- A finished job: memoise it and, when its set is still the owner's, put the pets on its slots.
local function finishLayout(task: LayoutTask)
	local job = task.job
	local slots = job.slots :: { FollowFormation.Slot }
	layoutStats.jobs += 1
	layoutStats.maxWorkMs = math.max(layoutStats.maxWorkMs, job.work * 1000)
	layoutStats.maxFrames = math.max(layoutStats.maxFrames, job.slices)
	layoutStats.maxSliceMs = math.max(layoutStats.maxSliceMs, job.maxSlice * 1000)
	if job.err then
		layoutStats.failed += 1
		warn(`[followers] layout failed, provisional formation kept: {job.err}`)
	else
		remember(task.id, slots)
	end
	local view = task.view
	if task.gen ~= view.layoutGen then
		return
	end
	if task.rest then
		-- rev 72: the rest layout still asked for: the pets glide to it if the owner stands
		if task.rest == view.restWant then
			for i, pet in view.pets do
				pet.slotFull = slots[i]
			end
			view.restOk = true
			view.restGlide = not view.motion.moving
			useSlots(view)
		end
		return
	end
	for i, pet in view.pets do
		if task.full or task.both then
			pet.slotFull = slots[i]
		end
		if not task.full then
			pet.slotCap = slots[i]
		end
	end
	useSlots(view)
end

-- Runs the queued layout jobs for at most LAYOUT_BUDGET seconds this frame.
local function stepLayouts()
	if #layoutQueue == 0 then
		return
	end
	local t0 = os.clock()
	while #layoutQueue > 0 do
		local left = FollowerController.LAYOUT_BUDGET - (os.clock() - t0)
		if left <= 0 then
			break
		end
		local task = layoutQueue[1]
		if FollowFormation.stepJob(task.job, left) then
			table.remove(layoutQueue, 1)
			finishLayout(task)
		end
	end
	layoutStats.maxFrameMs = math.max(layoutStats.maxFrameMs, (os.clock() - t0) * 1000)
end

local function clear(view: View)
	dropLayouts(view)
	for _, pet in view.pets do
		destroyPet(pet)
	end
	table.clear(view.pets)
	view.ownerPrev = nil
	view.ownerVel = Vector3.zero
	view.motionSpeed = 0
end

-- Rebuilds the pets that changed (same key and descriptor: the model and its motion stay).
local function rebuild(view: View)
	local player = view.player
	if ownHeld and player == localPlayer then
		ownPending = true -- drawn when the hold ends (FollowerController.holdOwn)
		return
	end
	local entries: { FollowFormation.Entry } = if not characterOf(view)
		then {}
		elseif player then entriesOf(player)
		else view.botEntries or {}
	local old: { [string]: { Pet } } = {}
	for _, pet in view.pets do
		local id = `{pet.key}|{pet.desc}`
		old[id] = old[id] or {}
		table.insert(old[id], pet)
	end
	local pets: { Pet } = {}
	for i, entry in entries do
		local id = `{entry.key}|{entry.desc}`
		local reuse = old[id] and table.remove(old[id], 1)
		local pet = reuse or newPet(view, entry, i)
		if pet then
			if not reuse and not isOwn(view) then
				rankWait = 0 -- rank the new pets together before the next draw
			end
			table.insert(pets, pet)
		end
	end
	for _, list in old do
		for _, pet in list do
			destroyPet(pet)
		end
	end
	view.pets = pets
	relayout(view)
end

-- Rev 50: a rename retexts the tags; the models stay.
local function retag(view: View)
	local player = view.player
	if not player then
		return
	end
	for i, pet in view.pets do
		local tag = pet.model and pet.model:FindFirstChild("Tag")
		local label = tag and tag:FindFirstChild("PetName")
		local species = PetsConfig.byId[pet.sp]
		if label and label:IsA("TextLabel") and species then
			label.Text = PetNameLogic.title(nickOf(player, i), species.name)
		end
	end
end

local function newView(player: Player?, bot: Model?, label: string): View
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.RespectCanCollide = true
	return {
		player = player,
		bot = bot,
		botEntries = nil,
		label = label,
		acc = 0,
		pets = {},
		ownerPrev = nil,
		ownerVel = Vector3.zero,
		heading = Vector3.new(0, 0, -1),
		motion = FollowSize.motion(false),
		motionSpeed = 0,
		growers = false,
		blend = FollowSize.tween(1),
		layoutGen = 0,
		restWant = nil,
		restAngle = nil,
		restOk = false,
		restGlide = false,
		restFaded = 0,
		conns = {},
		ray = ray,
		rayFor = nil,
		ground = { y = nil, at = nil, age = 0 },
	}
end

local function watch(player: Player)
	if views[player] then
		return
	end
	local view = newView(player, nil, tostring(player.UserId))
	views[player] = view
	for _, attr in { "Followers", "Follower" } do
		table.insert(
			view.conns,
			player:GetAttributeChangedSignal(attr):Connect(function()
				rebuild(view)
			end)
		)
	end
	for _, attr in { "FollowerNames", "FollowerName" } do
		table.insert(
			view.conns,
			player:GetAttributeChangedSignal(attr):Connect(function()
				retag(view)
			end)
		)
	end
	table.insert(
		view.conns,
		player.CharacterAdded:Connect(function()
			clear(view)
			rebuild(view)
		end)
	)
	table.insert(
		view.conns,
		player.CharacterRemoving:Connect(function()
			clear(view)
		end)
	)
	rebuild(view)
end

local function unwatch(player: any)
	local view = views[player]
	if not view then
		return
	end
	views[player] = nil
	testEntries[player] = nil
	for _, c in view.conns do
		c:Disconnect()
	end
	clear(view)
end

local function rayFor(view: View, character: Model)
	if view.rayFor ~= character then
		view.ray.FilterDescendantsInstances = { folder, character }
		view.rayFor = character
	end
end

-- The owner's ground (Codex audit 2026-12-04 #12, GroundSample.support): the surface under the root
-- within a jump's reach below the feet, read when GroundSample says so (or at once after a long move
-- or a drop below it); through a jump or a miss the last reading holds, so followers never rise with a
-- jumping owner.
local function ownerGround(view: View, character: Model, rootPos: Vector3, standUp: number, dt: number): number
	rayFor(view, character)
	local g = view.ground
	local feet = rootPos.Y - standUp
	g.age += dt
	local at = g.at
	local moved = if at then Vector3.new(rootPos.X - at.X, 0, rootPos.Z - at.Z).Magnitude else 0
	local below = g.y ~= nil and feet < (g.y :: number) - GroundSample.STEP and g.age >= 1 / GroundSample.RATE
	if GroundSample.due(at ~= nil, g.age, moved) or moved > GroundSample.FAR_MOVE or below then
		local reach = standUp + GroundSample.JUMP_REACH
		local hit = Workspace:Raycast(rootPos, Vector3.new(0, -reach, 0), view.ray)
		g.y = GroundSample.support(if hit then hit.Position.Y else nil, g.y, feet)
		g.at = rootPos
		g.age = 0
		raysCast += 1
	end
	return GroundSample.support(nil, g.y, feet)
end

-- The ground height under the pet at `pos` (nil: nothing within 10 studs below `fromY`), read again
-- only when GroundSample says so; otherwise the last reading.
local function groundUnder(view: View, pet: Pet, character: Model, pos: Vector3, fromY: number, dt: number): number?
	rayFor(view, character)
	pet.groundAge += dt
	local at = pet.groundAt
	local moved = if at then Vector3.new(pos.X - at.X, 0, pos.Z - at.Z).Magnitude else 0
	if GroundSample.due(at ~= nil, pet.groundAge, moved) then
		local hit = Workspace:Raycast(Vector3.new(pos.X, fromY, pos.Z), Vector3.new(0, -10, 0), view.ray)
		pet.groundY = if hit then hit.Position.Y else nil
		pet.groundAt = Vector3.new(pos.X, 0, pos.Z)
		pet.groundAge = 0
		raysCast += 1
	end
	return pet.groundY
end

-- Hidden until the owner is back (no root, culled): the next frame starts afresh at the slot.
local function park(view: View)
	for _, pet in view.pets do
		if pet.model then
			pet.model.Parent = nil
		end
		if pet.sil then
			pet.sil.Parent = nil
		end
		pet.follow = nil
		pet.y = nil
		pet.groundAt = nil
		if pet.mode ~= "focus" then
			pet.mode = "follow"
		end
	end
	view.ground.at = nil
	view.ground.y = nil
	view.ownerPrev = nil
	view.ownerVel = Vector3.zero
	view.motionSpeed = 0
end

local function flatUnit(v: Vector3): Vector3?
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else nil
end

type Box2 = FollowFormation.Box2
local overlap = FollowFormation.overlap
local projector: Box2 = {
	p = HubLayout.SPOTLIGHT_CENTER,
	r = Vector3.xAxis,
	f = Vector3.zAxis,
	hw = HubLayout.SPOTLIGHT_SIZE.X / 2,
	hl = HubLayout.SPOTLIGHT_SIZE.Z / 2,
}

local function box2(pet: Pet): Box2?
	local f = pet.follow
	if not f then
		return nil
	end
	local cf = CFrame.Angles(0, f.yaw, 0)
	return {
		p = Vector3.new(f.pos.X, 0, f.pos.Z),
		r = cf.RightVector,
		f = cf.LookVector,
		hw = pet.w / 2,
		hl = pet.l / 2,
	}
end

-- Keeps the walking followers apart and out of the owner's arms band (a few relaxation rounds).
local function separate(view: View, rootPos: Vector3, turnDt: number?)
	local boxes: { Box2 } = {}
	local pets: { Pet } = {}
	for _, pet in view.pets do
		-- only pets on their slots: a pet walking to a focus spot or back keeps to its way (its box faces
		-- its walking direction, which the slots are not laid out for, so a push could hold it off its slot)
		local b = if pet.mode == "follow" then box2(pet) else nil
		if b then
			table.insert(boxes, b)
			table.insert(pets, pet)
		end
	end
	local gap = FollowerController.SEPARATE_GAP
	local obstacle = if (rootPos - projector.p).Magnitude < 40 then projector else nil
	FollowFormation.separate(boxes, rootPos, gap, obstacle)
	local turned = false
	for i, b in boxes do
		local pet = pets[i]
		local f = pet.follow :: PetLogic.Follow
		local prev = pet.beforeMove
		if turnDt and prev then
			local yaw = PetLogic.travelYaw(prev, f, b.p, turnDt)
			if math.abs(yaw - f.yaw) > 1e-4 then
				f.yaw = yaw
				local cf = CFrame.Angles(0, yaw, 0)
				b.r, b.f = cf.RightVector, cf.LookVector
				turned = true
			end
		end
	end
	-- Freeze the corrected facing before the final clearance pass. The
	-- back corners of long pets can swing inward when they turn apart.
	if turned then
		FollowFormation.separate(boxes, rootPos, gap, obstacle)
	end
	for i, b in boxes do
		local f = pets[i].follow :: PetLogic.Follow
		pets[i].follow = {
			pos = Vector3.new(b.p.X, f.pos.Y, b.p.Z),
			yaw = f.yaw,
			heading = f.heading,
			settling = f.settling,
			speed = f.speed,
		}
	end
end

-- Moves `pet` along its waypoints by up to `speed` * dt; the last waypoint may be replaced by `live`
-- (a moving target). Returns whether it arrived.
local function walkPath(pet: Pet, dt: number, speed: number, live: Vector3?): boolean
	local f = pet.follow
	if not f then
		return true
	end
	local pos = f.pos
	local budget = speed * dt
	local arrived = false
	while budget > 0 do
		local goal = if pet.leg >= #pet.path and live then live else pet.path[pet.leg]
		if not goal then
			arrived = true
			break
		end
		local d = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
		local m = d.Magnitude
		if m <= budget then
			pos = Vector3.new(goal.X, pos.Y, goal.Z)
			budget -= m
			if pet.leg >= #pet.path then
				arrived = true
				break
			end
			pet.leg += 1
		else
			pos += d / m * budget
			budget = 0
		end
	end
	local moved = Vector3.new(pos.X - f.pos.X, 0, pos.Z - f.pos.Z)
	local petSpeed = if dt > 0 then moved.Magnitude / dt else 0
	local yaw = f.yaw
	if petSpeed > 0.5 then
		yaw = PetLogic.dampYaw(yaw, PetLogic.yawOf(moved), PetLogic.FOLLOW_TURN_RATE, dt)
	elseif pet.spotYaw then
		yaw = PetLogic.dampYaw(yaw, pet.spotYaw, PetLogic.FOLLOW_TURN_RATE, dt)
	end
	pet.follow = { pos = pos, yaw = yaw, heading = f.heading, settling = false, speed = petSpeed }
	return arrived
end

-- The pet's walking shape in a chase: its whole body behind the owner (R41).
local function chaseShape(pet: Pet): PetLogic.FollowShape
	local sh = table.clone(pet.shape)
	local back = pet.l / 2 + FollowerController.CHASE_BACK
	if sh.slot.Z < back then
		sh.slot = Vector3.new(sh.slot.X, 0, back)
		local dist = sh.slot.Magnitude
		sh.near, sh.far, sh.rest, sh.leash = math.max(dist - 0.5, 0.1), dist + 1, dist, dist + 1.5
	end
	return sh
end

-- Rev 67: the owner stopped; the pet glides from where it was to its stopped slot (the full boxes'
-- layout) over the size tween's time, so a grown pet never stands where its bigger box overlaps.
local function blendStep(pet: Pet, f: PetLogic.Follow, rootPos: Vector3, view: View, dt: number): PetLogic.Follow
	local from = pet.blendFrom :: Vector3
	local target = PetLogic.followTarget(rootPos, view.heading, pet.shape)
	local u = FollowSize.progress(view.blend)
	local pos = Vector3.new(from.X + (target.X - from.X) * u, f.pos.Y, from.Z + (target.Z - from.Z) * u)
	local moved = Vector3.new(pos.X - f.pos.X, 0, pos.Z - f.pos.Z)
	local speed = if dt > 0 then moved.Magnitude / dt else 0
	local yaw = PetLogic.dampYaw(f.yaw, PetLogic.yawOf(view.heading), PetLogic.FOLLOW_TURN_RATE, dt)
	return { pos = pos, yaw = yaw, heading = view.heading, settling = false, speed = speed }
end

-- Rev 72: every own follower on its slot glides from where it is to its (rest) slot, over the grow's
-- time or, for a longer step, at REST_SPEED (at most REST_MAX_TIME).
local function startGlide(view: View, rootPos: Vector3)
	local far = 0
	for _, pet in view.pets do
		local f = pet.follow
		if f and pet.mode == "follow" then
			pet.blendFrom = f.pos
			local to = PetLogic.followTarget(rootPos, view.heading, pet.shape)
			far = math.max(far, Vector3.new(to.X - f.pos.X, 0, to.Z - f.pos.Z).Magnitude)
		else
			pet.blendFrom = nil
		end
	end
	view.blend = FollowSize.tween(0)
	FollowSize.retarget(view.blend, 1)
	view.blend.dur = math.clamp(far / FollowerController.REST_SPEED, view.blend.dur, FollowerController.REST_MAX_TIME)
	restStats.glides += 1
end

-- Rev 67: the owner's motion state (always kept, so a pet that starts following gets the right size
-- at once), then the size tweens and the glide for owners with a pet that changes size. Scales
-- nothing itself: the draw does, for the pets whose size changed. Rev 71: the own owner's state comes
-- from intent (`intent`: the Humanoid's MoveDirection length), every other owner's from its replicated
-- speed (`view.motionSpeed`). Rev 72: the own owner's stop asks for the rest layout toward the camera
-- (`angle`); the glide starts once it is known (`restGlide`).
local function stepSize(view: View, intent: number?, dt: number, own: boolean, angle: number?)
	local changed = if intent
		then FollowSize.stepIntent(view.motion, intent, dt, own and focusFace ~= nil)
		else FollowSize.stepMotion(view.motion, view.motionSpeed, dt, false)
	if not (view.growers or own) then
		return
	end
	if changed then
		local moving = view.motion.moving
		for _, pet in view.pets do
			if pet.size then
				FollowSize.retarget(pet.size, FollowSize.target(moving))
			end
		end
		if own then
			view.blend = FollowSize.tween(1)
			for _, pet in view.pets do
				pet.blendFrom = nil
			end
			view.restGlide = false
			if not moving then
				view.restGlide = askRest(view, angle, true)
			end
			useSlots(view)
		else
			useSlots(view)
			view.blend = FollowSize.tween(if moving then 1 else 0)
			FollowSize.retarget(view.blend, 1)
			for _, pet in view.pets do
				local f = pet.follow
				pet.blendFrom = if not moving and f and pet.mode == "follow" then f.pos else nil
			end
		end
	end
	FollowSize.stepTween(view.blend, dt)
	for _, pet in view.pets do
		local tw = pet.size
		if tw and FollowSize.stepTween(tw, dt) then
			setK(pet)
		end
	end
end

local function stepView(view: View, dt: number, camPos: Vector3)
	local player = view.player
	if #view.pets == 0 then
		return
	end
	local character = characterOf(view)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart")) or not humanoid then
		park(view)
		return
	end
	local rootPos = root.Position
	local own = player ~= nil and player == localPlayer
	local away = (rootPos - camPos).Magnitude
	-- Codex B8: an owner whose followers can still be within CULL_DISTANCE (none is further than
	-- OWNER_REACH from it) is stepped; each follower is then drawn by its own distance
	if not own and away > CULL_DISTANCE + FollowFormation.OWNER_REACH then
		park(view)
		return
	end
	-- an owner beyond SLOW_DISTANCE: its followers move at 10 Hz (one step over the time since)
	if not own and away > FollowerController.SLOW_DISTANCE then
		view.acc += dt
		if view.acc < FollowerController.SLOW_DT then
			return
		end
		dt = view.acc
	end
	view.acc = 0
	-- the owner's walking velocity from its root positions (turning in place does not move the root,
	-- so it reads as standing; works the same for every player's character)
	local prevRoot = view.ownerPrev
	view.ownerPrev = rootPos
	local rawSpeed = 0
	if prevRoot and dt > 0 then
		local raw = (rootPos - prevRoot) / dt
		view.ownerVel =
			view.ownerVel:Lerp(Vector3.new(raw.X, 0, raw.Z), 1 - math.exp(-OWNER_VEL_RATE * math.min(dt, 0.5)))
		rawSpeed = Vector3.new(raw.X, 0, raw.Z).Magnitude
		view.motionSpeed = FollowSize.smooth(view.motionSpeed, rawSpeed, dt)
	end
	local speed = view.ownerVel.Magnitude
	local camAngle = if own then cameraAngle(view, rootPos, camPos) else nil
	stepSize(
		view,
		if own then FollowSize.intentOf(humanoid.MoveDirection.Magnitude, rawSpeed) else nil,
		dt,
		own,
		camAngle
	)
	if own and not view.motion.moving then
		-- rev 72: a follower the walk fade keeps faded for REST_DWELL: the rest layout follows the camera
		local faded = false
		if focusFace == nil and not chasing and not FollowSize.active(view.blend) then
			for _, pet in view.pets do
				local m = pet.model
				if m and pet.mode == "follow" and select(2, FocusClear.state(m)) >= FocusClear.FADE then
					faded = true
					break
				end
			end
		end
		view.restFaded = if faded then view.restFaded + dt else 0
		if view.restFaded >= FollowerController.REST_DWELL then
			view.restFaded = 0
			local ready, changed = askRest(view, camAngle, true)
			if changed then
				restStats.refade += 1
				view.restGlide = ready
				useSlots(view)
			end
		end
		if view.restGlide then
			view.restGlide = false
			startGlide(view, rootPos)
		end
	else
		view.restFaded = 0
	end
	if speed > PetLogic.FOLLOW_WALK then
		local dir = view.ownerVel / speed
		view.heading = flatUnit(view.heading:Lerp(dir, 1 - math.exp(-PetLogic.FOLLOW_HEADING_RATE * math.min(dt, 0.5))))
			or dir
	end
	local inChase = own and chasing
	-- Slot changes and camera pans are not owner movement. Respond to input on
	-- the first frame, including a jump, before the size tween's hysteresis.
	local active = not prevRoot
		or rawSpeed > FollowSize.STOP_SPEED
		or (own and humanoid.MoveDirection.Magnitude > FollowSize.INTENT_MIN)
		or math.abs(rootPos.Y - prevRoot.Y) > dt * 3
	for _, pet in view.pets do
		local cue = FollowRest.step(pet.companion, dt, active or inChase or pet.mode ~= "follow")
		local model = pet.model
		if own and cue and model and model.Parent and not pet.hidden and not inChase and pet.mode == "follow" then
			playCue(model, cue)
		end
		local shape = if inChase then chaseShape(pet) else pet.shape
		local prev = pet.follow
		pet.beforeMove = prev
		if not prev then
			pet.follow = PetLogic.followNew(rootPos, view.heading, shape)
			pet.mode = if pet.mode == "focus" then "focus" else "follow"
		elseif pet.mode == "focus" then
			walkPath(pet, dt, pet.pace, nil)
		elseif pet.mode == "return" then
			local live = PetLogic.followTarget(rootPos, view.heading, shape)
			if walkPath(pet, dt, math.max(pet.pace, speed + 10), live) then
				local f = pet.follow :: PetLogic.Follow
				local d = Vector3.new(f.pos.X - live.X, 0, f.pos.Z - live.Z).Magnitude
				if d <= FollowerController.ARRIVE then
					pet.mode = "follow"
					pet.path = {}
					pet.backAt = os.clock()
					pet.follow = { pos = f.pos, yaw = f.yaw, heading = view.heading, settling = false, speed = 0 }
				end
			end
		elseif pet.blendFrom and FollowSize.active(view.blend) and not inChase then
			pet.follow = blendStep(pet, prev, rootPos, view, dt)
		elseif
			own
			and not inChase
			and not view.motion.moving
			and speed <= PetLogic.FOLLOW_WALK
			and view.restOk
			and pet.slotFull
			and pet.slot == pet.slotFull
		then
			pet.blendFrom = nil
			pet.follow = PetLogic.settleSlot(prev, rootPos, view.heading, shape, dt)
		else
			pet.blendFrom = nil
			pet.follow = PetLogic.followStep(prev, rootPos, view.ownerVel, dt, shape)
		end
	end
	-- the leash guard (the focus waives it, R41; a return walks back inside it), on the follow state
	-- before the separation so the separation has the last word (FOL-01-AC6: pulled in after it, lagging
	-- pets met on their way in), and measured from the owner standing on the pet's floor: the root's
	-- jump height does not count (a jump pulled every follower in under the owner, into its arms band)
	local standUp = humanoid.HipHeight + root.Size.Y / 2
	for _, pet in view.pets do
		local f = pet.follow
		if pet.mode == "follow" and f then
			local slot = pet.slot
			local reach = math.min(pet.w, pet.l) / 2
			local max = if slot then math.max(PetLogic.FOLLOW_MAX, slotReach(pet, slot) - reach + 1) else nil
			local held = PetLogic.leash(Vector3.new(f.pos.X, rootPos.Y - standUp, f.pos.Z), rootPos, reach, max)
			if held.X ~= f.pos.X or held.Z ~= f.pos.Z then
				pet.follow = {
					pos = Vector3.new(held.X, f.pos.Y, held.Z),
					yaw = f.yaw,
					heading = f.heading,
					settling = f.settling,
					speed = f.speed,
				}
			end
		end
	end
	separate(view, rootPos, if not inChase and speed > PetLogic.FOLLOW_WALK then dt else nil)
	local support = ownerGround(view, character :: Model, rootPos, standUp, dt)
	-- R41 chase: never ahead of the owner's walking direction (applied to the drawn spot below)
	local walk: Vector3? = nil
	if inChase then
		local vel = root.AssemblyLinearVelocity
		if Vector3.new(vel.X, 0, vel.Z).Magnitude > 1 then
			walk = flatUnit(vel)
		end
	end
	for _, pet in view.pets do
		local model = pet.model
		local f = pet.follow
		if not (model and f) then
			continue
		end
		if not own and (pet.lod == "off" or (f.pos - camPos).Magnitude > CULL_DISTANCE) then
			-- Codex B8: another player's follower beyond CULL_DISTANCE, measured at the pet (the same spot
			-- `rank` measures), is not drawn; nor one beyond the drawn cap (rev 112, `rank`)
			if model.Parent ~= nil then
				model.Parent = nil
			end
			local sil = pet.sil
			if sil and sil.Parent ~= nil then
				sil.Parent = nil
			end
			pet.y = nil -- back in range it stands on the ground at once
			continue
		end
		local pos = f.pos
		-- stand on the ground under the pet, near the owner's GROUND level (audit #12: never the feet of
		-- a jumping owner; a miss keeps the owner's last ground; a new level after a landing snaps)
		local ground = groundUnder(view, pet, character :: Model, pos, support + standUp + 1, dt)
		local y = GroundSample.ease(pet.y, GroundSample.followY(ground, support), dt, 12)
		pet.y = y
		-- a small hop while walking
		if f.speed > 1 then
			pet.hop += dt * HOP_RATE
		else
			pet.hop = 0
		end
		-- ANM-01: PetAnimController animates the gait (attribute "PetAnim"), so no extra hop there
		local hopHeight = if pet.model and pet.model:GetAttribute("PetAnim") then 0 else HOP_HEIGHT
		local at = Vector3.new(pos.X, y + math.abs(math.sin(pet.hop)) * hopHeight, pos.Z)
		if pet.mode == "follow" then
			if walk then
				-- the body's front along the walk (its box turned by its yaw) kept CHASE_BACK behind the root
				local cf = CFrame.Angles(0, f.yaw, 0)
				local front = pet.w / 2 * math.abs(cf.RightVector:Dot(walk))
					+ pet.l / 2 * math.abs(cf.LookVector:Dot(walk))
				local ahead = (at - rootPos):Dot(walk) + front + FollowerController.CHASE_BACK
				if ahead > 0 then
					at -= walk * ahead
					pet.follow = {
						pos = Vector3.new(at.X, f.pos.Y, at.Z),
						yaw = f.yaw,
						heading = f.heading,
						settling = f.settling,
						speed = f.speed,
					}
				end
			end
		end
		-- the drawing budget: a silhouette instead of the full model (other players' followers only)
		local drawn: Model = model
		local hide: Model? = pet.sil
		if pet.lod == "sil" and not own then
			local sil = silOf(pet)
			if sil then
				drawn, hide = sil, model
			end
		end
		if hide and hide.Parent ~= nil then
			hide.Parent = nil
		end
		syncScale(pet, drawn, drawn == pet.sil) -- rev 67: only when its size changed
		local facing = CFrame.Angles(0, f.yaw, 0)
		-- First meeting: cautiously size up the owner, then return to the normal gait.
		if own and curiousAt > -math.huge then
			local age = os.clock() - curiousAt
			if age >= 1.85 or (prevRoot and active) or inChase or GuiService.ReducedMotionEnabled then
				curiousAt = -math.huge
			else
				local toward = Vector3.new(rootPos.X - at.X, 0, rootPos.Z - at.Z)
				if toward.Magnitude > 0.1 then
					local blend = math.clamp(math.min(age / 0.48, (1.85 - age) / 0.56), 0, 1)
					local tilt = math.sin(math.pi * math.clamp((age - 0.42) / 0.94, 0, 1))
					local glance = CFrame.Angles(0, PetLogic.yawOf(toward), 0)
						* CFrame.Angles(0.09 * tilt, 0, 0.13 * tilt)
					facing = facing:Lerp(glance, blend * blend * (3 - 2 * blend))
				end
			end
		end
		drawn:PivotTo(CFrame.new(at) * facing)
		if drawn.Parent ~= folder then
			drawn.Parent = folder
		end
	end
end

-- The drawing budget (§13): of other players' followers within CULL_DISTANCE, the nearest FULL_MAX
-- (FULL_MAX_LOW with Low effects) are full models and the rest silhouettes. Picked every RANK_EVERY s.
local lowOverride: boolean? = nil -- Studio checks: Low effects forced on or off (nil: the setting)
-- Swaps what is drawn for one pet at once (the next draw moves it), so the full-model count never
-- runs over the budget while an owner beyond SLOW_DISTANCE waits for its 10 Hz step.
local function setLod(pet: Pet, lod: Lod)
	if pet.lod == lod then
		return
	end
	pet.lod = lod
	local model = pet.model
	if not model then
		return
	end
	if lod == "off" then
		-- beyond the drawn cap (rev 112): neither the model nor the silhouette, at once
		model.Parent = nil
		local sil = pet.sil
		if sil then
			sil.Parent = nil
		end
		pet.y = nil -- drawn again, it stands on the ground at once
	elseif lod == "sil" then
		local sil = silOf(pet)
		if sil and model.Parent ~= nil then
			syncScale(pet, sil, true)
			sil:PivotTo(model:GetPivot())
			sil.Parent = folder
			model.Parent = nil
		end
	else
		local sil = pet.sil
		if sil and sil.Parent ~= nil then
			syncScale(pet, model, false)
			model:PivotTo(sil:GetPivot())
			model.Parent = folder
			sil.Parent = nil
		end
	end
end

local function rank(camPos: Vector3, low: boolean)
	local list: { { pet: Pet, d: number } } = {}
	for _, view in views do
		if view.player == localPlayer then
			continue
		end
		local character = characterOf(view)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local rootPos = if root and root:IsA("BasePart") then root.Position else nil
		for _, pet in view.pets do
			local f = pet.follow
			local at = if f then f.pos elseif rootPos then rootPos else nil
			local d = if at then (at - camPos).Magnitude else math.huge
			if d <= CULL_DISTANCE then -- Codex B8: the drawn spot, as the draw culls it (was + 12)
				table.insert(list, { pet = pet, d = d })
			else
				-- Returning inside the cull range between rankings must not bypass the cap.
				setLod(pet, "off")
			end
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	-- demotions first, farthest first (not drawn, then silhouettes), so neither the full models nor
	-- the silhouettes exceed their caps between two draws (rev 112: Logic/CrowdBudget)
	for i = #list, 1, -1 do
		local lod: Lod = CrowdBudget.followerLod(i, low)
		if lod ~= "full" then
			setLod(list[i].pet, lod)
		end
	end
	for i = 1, #list do
		if CrowdBudget.followerLod(i, low) == "full" then
			setLod(list[i].pet, "full")
		end
	end
end

local rankedLow = false
local frameTimes: { number } = {} -- step times (ms), a ring of FRAME_SAMPLES
local frameAt = 0

local function step(dt: number)
	local t0 = os.clock()
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else Vector3.zero
	rankWait -= dt
	local low = if lowOverride ~= nil then lowOverride else SettingsController.shown("lowFx") == true
	if rankWait <= 0 or low ~= rankedLow then
		rankWait = FollowerController.RANK_EVERY
		rankedLow = low
		rank(camPos, low)
	end
	-- R41 chase: FocusClear fades followers on the camera-to-runner line while the own runner is out
	local runner = CatchController.myRunner()
	if (runner ~= nil) ~= chasing then
		chasing = runner ~= nil
		FocusClear.chase(if chasing then CatchController.myRunner else nil)
	end
	stepLayouts()
	for _, view in views do
		stepView(view, dt, camPos)
	end
	if chaseSample then
		chaseSample(dt)
	end
	if formationSample then
		formationSample()
	end
	frameAt = frameAt % FollowerController.FRAME_SAMPLES + 1
	frameTimes[frameAt] = (os.clock() - t0) * 1000
end

-- The drawing budget now (§13, FOL-01-AC7, LAUNCH-02): own followers drawn, other players' followers
-- drawn as full models and as silhouettes, the drawn follower parts, the furthest drawn owner, and the
-- FollowerController step time over the last FRAME_SAMPLES frames (median and P95, ms).
export type Budget = {
	own: number,
	full: number,
	sil: number,
	silPartsMin: number, -- parts of the smallest and largest drawn silhouette (6-9, §13)
	silPartsMax: number,
	parts: number,
	farthest: number, -- the furthest owner with a drawn follower (studs from the camera)
	farthestPet: number, -- the furthest drawn follower, at its spot (Codex B8: at most CULL_DISTANCE)
	medianMs: number,
	p95Ms: number,
	low: boolean,
}

function FollowerController.budget(): Budget
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else Vector3.zero
	local out: Budget = {
		own = 0,
		full = 0,
		sil = 0,
		silPartsMin = 0,
		silPartsMax = 0,
		parts = 0,
		farthest = 0,
		farthestPet = 0,
		medianMs = 0,
		p95Ms = 0,
		low = if lowOverride ~= nil then lowOverride else SettingsController.shown("lowFx") == true,
	}
	for _, view in views do
		local own = view.player == localPlayer
		local character = characterOf(view)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		for _, pet in view.pets do
			local m, sil = pet.model, pet.sil
			local drawn = false
			if m and m.Parent ~= nil then
				drawn = true
				out.parts += pet.parts
				if own then
					out.own += 1
				else
					out.full += 1
				end
			end
			if sil and sil.Parent ~= nil then
				drawn = true
				local n = #sil:GetChildren()
				out.parts += n
				out.silPartsMin = if out.sil == 0 then n else math.min(out.silPartsMin, n)
				out.silPartsMax = math.max(out.silPartsMax, n)
				out.sil += 1
			end
			if drawn and not own and root and root:IsA("BasePart") then
				out.farthest = math.max(out.farthest, (root.Position - camPos).Magnitude)
			end
			local f = pet.follow
			if drawn and not own and f then
				out.farthestPet = math.max(out.farthestPet, (f.pos - camPos).Magnitude)
			end
		end
	end
	local times = table.clone(frameTimes)
	table.sort(times)
	if #times > 0 then
		out.medianMs = times[math.max(1, math.ceil(#times * 0.5))]
		out.p95Ms = times[math.max(1, math.ceil(#times * 0.95))]
	end
	return out
end

-- The engine check a focus spot must pass: walkable floor under the box (at most 2.5 studs from the
-- character's floor, not too steep) and nothing that collides in it (props, walls, blocks; characters,
-- followers and runners do not count).
local function focusExclude(character: Model?): { Instance }
	local exclude: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, name in { "Runners", "ThawFocus" } do
		local inst = Workspace:FindFirstChild(name)
		if inst then
			table.insert(exclude, inst)
		end
	end
	if character then
		table.insert(exclude, character)
	end
	return exclude
end

local function floorRay(exclude: { Instance }): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = exclude
	rp.RespectCanCollide = true
	return rp
end

local function freeCheck(character: Model?): (CFrame, Vector3) -> boolean
	local exclude = focusExclude(character)
	local rp = floorRay(exclude)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local withTerrain = table.clone(exclude)
	table.insert(withTerrain, Workspace.Terrain)
	op.FilterDescendantsInstances = withTerrain
	op.RespectCanCollide = true
	return function(cf: CFrame, size: Vector3): boolean
		local pos = cf.Position
		local floor = pos.Y - size.Y / 2
		local hit = Workspace:Raycast(Vector3.new(pos.X, floor + 3, pos.Z), Vector3.new(0, -6, 0), rp)
		local st = spotStats
		if not hit or math.abs(hit.Position.Y - floor) > 2.5 or hit.Normal.Y < 0.7 then
			if st then
				st.ground += 1
			end
			return false
		end
		local lift = 0.4
		local h = math.max(size.Y - lift, 0.5)
		local box = CFrame.new(pos.X, hit.Position.Y + lift + h / 2, pos.Z) * cf.Rotation
		local parts = Workspace:GetPartBoundsInBox(box, Vector3.new(size.X, h, size.Z), op)
		if st then
			st.queries += 1
			if #parts > 0 then
				local key = parts[1]:GetFullName()
				st.by[key] = (st.by[key] or 0) + 1
			end
		end
		return #parts == 0
	end
end

-- Ground length of the way from `from` through `path`.
local function pathLength(from: Vector3, path: { Vector3 }): number
	local length, prev = 0, from
	for _, p in path do
		length += Vector3.new(p.X - prev.X, 0, p.Z - prev.Z).Magnitude
		prev = p
	end
	return length
end

-- Thaw focus on `face` (BeamController.enter): every own follower walks to its spot behind the face
-- plane and off the focus camera's kept screen area (`camView`, FollowFormation.keepRect); one with none
-- is hidden. `side`: the character's side of the face, `root` its thaw spot.
function FollowerController.focusOn(face: FocusFrame.Face, side: number, root: Vector3, camView: FollowFormation.View?)
	focusFace = face
	local view = views[localPlayer]
	if not view or #view.pets == 0 then
		return
	end
	local character = localPlayer.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local r = character and character:FindFirstChild("HumanoidRootPart")
	local low = if hum and r and r:IsA("BasePart") then hum.HipHeight + r.Size.Y / 2 else FocusFrame.BODY_LOW
	-- the floor under the thaw spot (the character may still stand on a rock or a step where it entered)
	local floor = root.Y - low
	local hit = Workspace:Raycast(
		root + Vector3.new(0, 3, 0),
		Vector3.new(0, -(low + 12), 0),
		floorRay(focusExclude(character))
	)
	if hit and hit.Normal.Y >= 0.7 then
		floor = hit.Position.Y
	end
	-- the owner is stopped in the focus (rev 67): every pet is placed at its full size
	local list: { FollowFormation.FocusPet } = {}
	for i, pet in view.pets do
		list[i] = { w = pet.capW * pet.ratio, l = pet.capL * pet.ratio, h = pet.capH * pet.ratio }
	end
	local free = if testBlocked
		then function(_: CFrame, _: Vector3): boolean
			return false
		end
		else freeCheck(character)
	local t0 = os.clock()
	local spots = FollowFormation.focusSpots(face, side, root, floor, list, free, camView)
	spotMs = (os.clock() - t0) * 1000
	for i, pet in view.pets do
		local spot = spots[i]
		pet.mode = "focus"
		pet.leg = 1
		pet.backAt = nil
		pet.offAt = nil
		local f = pet.follow
		if spot.hidden or not spot.pos then
			pet.hidden = true
			pet.path = {}
			pet.spotYaw = nil
			if pet.model then
				FocusClear.forceHide(pet.model, true)
			end
		else
			pet.hidden = false
			local from = if f then f.pos else spot.pos
			local fw, fl = pet.capW * pet.ratio, pet.capL * pet.ratio
			local radius = math.sqrt(fw * fw + fl * fl) / 2 + FollowFormation.GAP
			pet.path = FollowFormation.route(face, from, spot.pos, radius)
			pet.pace =
				math.max(FollowerController.FOCUS_SPEED, pathLength(from, pet.path) / FollowerController.FOCUS_TIME)
			pet.spotYaw = spot.yaw
		end
	end
end

-- The focus ended (BeamController.exit): back to the formation, round the block.
function FollowerController.focusOff()
	local face = focusFace
	focusFace = nil
	local view = views[localPlayer]
	if not view then
		return
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, pet in view.pets do
		if pet.model then
			FocusClear.forceHide(pet.model, false)
		end
		if pet.mode ~= "focus" then
			continue
		end
		pet.hidden = false
		pet.spotYaw = nil
		pet.offAt = os.clock()
		local f = pet.follow
		if not f or not (root and root:IsA("BasePart")) then
			pet.mode = "follow"
			pet.follow = nil
			continue
		end
		local target = PetLogic.followTarget(root.Position, view.heading, pet.shape)
		local radius = math.sqrt(pet.w * pet.w + pet.l * pet.l) / 2 + FollowFormation.GAP
		pet.path = if face then FollowFormation.route(face, f.pos, target, radius) else { target }
		pet.pace =
			math.max(FollowerController.RETURN_SPEED, pathLength(f.pos, pet.path) / FollowerController.RETURN_TIME)
		pet.leg = 1
		pet.mode = "return"
	end
end

function FollowerController.init()
	folder = Instance.new("Folder")
	folder.Name = "Followers"
	folder.Parent = Workspace
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(unwatch)
end

-- For checks (PET-01-AC1): the first follower model drawn on this client for a player, if any.
function FollowerController.modelFor(player: Player): Model?
	local view = views[player]
	local pet = view and view.pets[1]
	return if pet then pet.model else nil
end

-- Every follower model drawn on this client for a player, in follow order.
function FollowerController.modelsFor(player: Player): { Model }
	local out = {}
	local view = views[player]
	if view then
		for _, pet in view.pets do
			if pet.model then
				table.insert(out, pet.model)
			end
		end
	end
	return out
end

-- FTU-01: while held, changes to the local player's followers wait; releasing draws them at once.
function FollowerController.holdOwn(on: boolean, firstMeeting: boolean?)
	if firstMeeting then
		curiousAt = os.clock()
	end
	ownHeld = on
	if not on and ownPending then
		ownPending = false
		local view = views[localPlayer]
		if view then
			rebuild(view)
		end
	end
end

function FollowerController.ownHeld(): boolean
	return ownHeld
end

-- For perf checks (Codex audit 3.3): ground raycasts cast by all followers since start.
function FollowerController.rayCount(): number
	return raysCast
end

-- Studio QA hook (FOL-03 checks; a BindableFunction because a second `require` from the command bar
-- would get another copy of this module): "set" own test followers ({ descriptor } or nil),
-- "state" the own followers, "probe" / "probeRead" sight-line samples in focus, "chaseProbe" /
-- "chaseRead" the chase rule.
local probe: { [string]: any }? = nil
local chaseProbe: { [string]: any }? = nil
local ac4Result: { [string]: any }? = nil
local budgetResult: { [string]: any }? = nil
local formationResult: { [string]: any }? = nil
local botConn: RBXScriptConnection? = nil

local function v3(v: Vector3): { number }
	return { math.floor(v.X * 100 + 0.5) / 100, math.floor(v.Y * 100 + 0.5) / 100, math.floor(v.Z * 100 + 0.5) / 100 }
end

-- Rev 72 (FOL-04, Studio 2026-12-05: a huge wyrm at 2.6 standing in a clear rest slot kept the walk's
-- 0.6 big-on-screen fade for up to 6.8 s): whether `m` is one of the local player's followers standing
-- in its rest slot off the camera's strip (FollowFormation.restsClear). FocusClear asks it per pass.
local function restingClear(m: Model): boolean
	local view = views[localPlayer]
	if not view then
		return false
	end
	for _, pet in view.pets do
		if pet.model == m then
			return FollowFormation.restsClear(
				not view.motion.moving,
				view.restAngle,
				view.restOk,
				pet.mode == "follow" and not pet.hidden,
				pet.slot,
				pet.slotFull
			)
		end
	end
	return false
end

local function petState(pet: Pet, rootPos: Vector3?): { [string]: any }
	local model = pet.model
	local cf, size = nil, nil
	if model and model.Parent then
		cf, size = model:GetBoundingBox()
	end
	local face = focusFace
	local ltm, ltmTarget = 0, 0
	if model then
		ltm, ltmTarget = FocusClear.state(model)
	end
	return {
		key = pet.key,
		companion = table.clone(pet.companion),
		desc = pet.desc,
		mode = pet.mode,
		hidden = pet.hidden,
		ltm = ltm,
		ltmTarget = ltmTarget,
		resting = if model then restingClear(model) else false, -- rev 72: no big-on-screen fade
		pos = if cf then v3(cf.Position) else nil,
		size = if size then v3(size) else nil,
		footprint = { pet.w, pet.l, pet.h },
		grow = if pet.size then pet.size.x else nil, -- rev 67: 0 moving size, 1 full size
		scale = pet.k,
		slot = if pet.slot
			then {
				x = pet.slot.pos.X,
				z = pet.slot.pos.Y,
				edge = pet.slot.edge,
				room = pet.slot.room,
				clear = pet.slot.clear,
			}
			else nil,
		planeReach = if face and cf and size then FollowFormation.planeReach(face, cf, size) else nil,
		dist = if cf and rootPos
			then (Vector3.new(cf.Position.X, 0, cf.Position.Z) - Vector3.new(rootPos.X, 0, rootPos.Z)).Magnitude
			else nil,
		returnTime = if pet.offAt and pet.backAt then pet.backAt - pet.offAt else nil,
	}
end

-- Sight lines from the camera to the face grid, the seams, the beam and the character, against every
-- follower part still drawn (LocalTransparencyModifier below 1 and not fully transparent).
local function visibleCrossings(): (number, { string })
	local face = FocusClear.view()
	local camera = Workspace.CurrentCamera
	if not face or not camera then
		return 0, {}
	end
	local eye = camera.CFrame.Position
	local targets = FocusClear.sightTargets()
	local n, who = 0, {}
	for _, m in folder:GetChildren() do
		if not m:IsA("Model") then
			continue
		end
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 and d.Transparency < 1 then
				for _, pt in targets do
					if FocusFrame.segmentHitsBox(eye, pt, d.CFrame, d.Size / 2) then
						n += 1
						if #who < 5 then
							table.insert(who, `{m.Name}.{d.Name}`)
						end
						break
					end
				end
			end
		end
	end
	return n, who
end

-- Followers with a drawn part (modifier below 1) on the kept screen area (FocusClear.keep: the block
-- with its depth and the character), and follower billboards still shown, in focus.
local function visibleInKeep(): (number, { string }, number)
	local camera = Workspace.CurrentCamera
	local lo, hi = FocusClear.keep()
	if not camera or not lo or not hi then
		return 0, {}, 0
	end
	local vp = camera.ViewportSize
	local view = {
		cam = camera.CFrame,
		fovY = camera.FieldOfView,
		aspect = if vp.Y > 0 then vp.X / vp.Y else 16 / 9,
	}
	local n, who, tagsShown = 0, {}, 0
	for _, m in folder:GetChildren() do
		if not m:IsA("Model") then
			continue
		end
		local counted = false
		for _, d in m:GetDescendants() do
			if
				not counted
				and d:IsA("BasePart")
				and d.LocalTransparencyModifier < 1
				and d.Transparency < 1
				and FollowFormation.boxInRect(view, d.CFrame, d.Size, lo, hi, 0)
			then
				counted = true
				n += 1
				if #who < 5 then
					table.insert(who, `{m.Name}.{d.Name}`)
				end
			elseif d:IsA("BillboardGui") and d.Enabled and d.MaxDistance > 0.01 then
				tagsShown += 1
			end
		end
	end
	return n, who, tagsShown
end

-- The largest overlap between two own followers' boxes (studs along the best axis; 0 when apart).
local function worstOverlap(view: View): number
	local worst = 0
	for i = 1, #view.pets do
		for j = i + 1, #view.pets do
			local a, b = box2(view.pets[i]), box2(view.pets[j])
			if a and b then
				local o = overlap(a, b, 0)
				if o and o > worst then
					worst = o
				end
			end
		end
	end
	return worst
end

local function qaHook()
	if not RunService:IsStudio() then
		return
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "FollowerQA"
	qa.OnInvoke = function(cmd: string, a: any): any
		local view = views[localPlayer]
		if cmd == "set" then
			if type(a) == "table" then
				local list = {}
				for i, desc in a do
					if type(desc) == "string" then
						table.insert(list, { key = FollowFormation.seed(`{desc}#{i}`), desc = desc })
					end
				end
				testEntries[localPlayer] = list
			else
				testEntries[localPlayer] = nil
			end
			if view then
				rebuild(view)
			end
			return if view then #view.pets else 0
		elseif cmd == "state" then
			local character = localPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local rootPos = if root and root:IsA("BasePart") then root.Position else nil
			local out = {
				focus = focusFace ~= nil,
				chasing = chasing,
				pets = {},
				scaleCalls = scaleCalls,
				layoutQueued = #layoutQueue,
				layout = table.clone(layoutStats),
			}
			if view then
				out.moving = view.motion.moving
				-- rev 72: the rest layout asked for, whether it is in place, the camera direction now
				out.rest = {
					want = view.restWant,
					ok = view.restOk,
					angle = view.restAngle,
					camera = cameraAngleNow(view),
					gliding = FollowSize.active(view.blend),
					stats = table.clone(restStats),
				}
				for _, pet in view.pets do
					table.insert(out.pets, petState(pet, rootPos))
				end
				out.overlap = worstOverlap(view)
			end
			out.clear = FocusClear.stats()
			out.spotMs = spotMs
			return out
		elseif cmd == "probe" then
			-- 10 Hz samples for `a` seconds: visible follower parts on a sight line, own overlaps
			local p = {
				samples = 0,
				crossings = 0,
				worst = {},
				overlap = 0,
				keep = 0,
				keepWorst = {},
				tags = 0,
				until_ = os.clock() + (tonumber(a) or 10),
			}
			probe = p
			task.spawn(function()
				while probe == p and os.clock() < p.until_ do
					if FocusClear.view() then
						p.samples += 1
						local n, who = visibleCrossings()
						p.crossings += n
						if n > 0 and #p.worst < 5 then
							table.insert(p.worst, table.concat(who, ","))
						end
						local k, kwho, tagsShown = visibleInKeep()
						p.keep += k
						p.tags = math.max(p.tags, tagsShown)
						if k > 0 and #p.keepWorst < 5 then
							table.insert(p.keepWorst, table.concat(kwho, ","))
						end
						local v = views[localPlayer]
						if v then
							p.overlap = math.max(p.overlap, worstOverlap(v))
						end
					end
					task.wait(0.1)
				end
				p.done = true
			end)
			return true
		elseif cmd == "probeRead" then
			local p = probe
			return if p
				then {
					samples = p.samples,
					crossings = p.crossings,
					worst = p.worst,
					overlap = p.overlap,
					keep = p.keep,
					keepWorst = p.keepWorst,
					tags = p.tags,
					done = p.done,
				}
				else nil
		elseif cmd == "chaseProbe" then
			-- 10 Hz samples for `a` seconds while the own runner is out and the owner walks, taken in the
			-- frame the followers were drawn: how far any own follower's front gets ahead of the owner
			-- along the walking direction, and the samples with a follower faded
			local c = { samples = 0, worstAhead = -math.huge, faded = 0, untilAt = os.clock() + (tonumber(a) or 20) }
			local due = 0
			chaseProbe = c
			chaseSample = function(dt: number)
				if os.clock() >= c.untilAt then
					c.done = true
					chaseSample = nil
					return
				end
				due -= dt
				local v = views[localPlayer]
				local character = localPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if due > 0 or not (chasing and v and root and root:IsA("BasePart")) then
					return
				end
				local vel = root.AssemblyLinearVelocity
				local walk = flatUnit(vel)
				if not walk or Vector3.new(vel.X, 0, vel.Z).Magnitude <= 2 then
					return
				end
				due = 0.1
				c.samples += 1
				for _, pet in v.pets do
					local m = pet.model
					if m and m.Parent then
						-- the front of its bounding box along the walk
						local bcf, bsize = m:GetBoundingBox()
						local reach = bsize.X / 2 * math.abs(bcf.RightVector:Dot(walk))
							+ bsize.Z / 2 * math.abs(bcf.LookVector:Dot(walk))
						c.worstAhead = math.max(c.worstAhead, (bcf.Position - root.Position):Dot(walk) + reach)
						if FocusClear.state(m) > 0.5 then
							c.faded += 1
						end
					end
				end
			end
			return true
		elseif cmd == "spotStats" then
			-- true: count from the next focus; otherwise the counts so far (the 8 most frequent blockers)
			if a == true then
				spotStats = { ground = 0, queries = 0, by = {} }
				return true
			end
			local st = spotStats
			if not st then
				return nil
			end
			local list: { { name: string, n: number } } = {}
			for k, n in st.by do
				table.insert(list, { name = k, n = n })
			end
			table.sort(list, function(x, y)
				return x.n > y.n
			end)
			local top = {}
			for i = 1, math.min(8, #list) do
				table.insert(top, `{list[i].name}={list[i].n}`)
			end
			return { ground = st.ground, queries = st.queries, top = top }
		elseif cmd == "blockSpots" then
			testBlocked = a == true
			return testBlocked
		elseif cmd == "ac4" then
			-- a stand-in for another player's huge follower and one for their character on the sight
			-- line to the face centre: times until hidden / faded, then off the line until back
			local face = FocusClear.view()
			local camera = Workspace.CurrentCamera
			local character = localPlayer.Character
			if not face or not camera or not character then
				return nil
			end
			local r: { [string]: any } = {}
			local d = ExhibitLogic.parseDescriptor(if type(a) == "string" then a else "beluga:2.6:normal:1::5")
			local look = d and PetLook.describe({ sp = d.sp, sz = d.sz, va = d.va, stars = d.stars }, "follower")
			if not look then
				return nil
			end
			local pet = PetDisplay.model(look)
			pet.Name = "Follower_QA_other"
			pet:SetAttribute("OwnerId", 1)
			character.Archivable = true
			local other = character:Clone()
			character.Archivable = false
			other.Name = "QA_other_character"
			for _, x in other:GetDescendants() do
				if x:IsA("BaseScript") or x:IsA("Humanoid") then
					x:Destroy()
				elseif x:IsA("BasePart") then
					x.Anchored = true
					x.CanCollide = false
				end
			end
			local eye = camera.CFrame.Position
			pet:PivotTo(CFrame.new(eye:Lerp(face.centre, 0.55)))
			other:PivotTo(CFrame.new(eye:Lerp(face.centre, 0.35)))
			local function ltm(m: Model): number
				local part = m:FindFirstChildWhichIsA("BasePart", true)
				return if part then part.LocalTransparencyModifier else -1
			end
			task.spawn(function()
				pet.Parent = folder
				other.Parent = Workspace
				FocusClear.setTestOthers({ other })
				local t0 = os.clock()
				while os.clock() - t0 < 2 and (r.hide == nil or r.fade == nil) do
					RunService.RenderStepped:Wait()
					if r.hide == nil and ltm(pet) >= 1 then
						r.hide = os.clock() - t0
					end
					if r.fade == nil and math.abs(ltm(other) - FocusClear.FADE) < 1e-3 then
						r.fade = os.clock() - t0
					end
				end
				r.petLtm, r.otherLtm = ltm(pet), ltm(other)
				task.wait(1)
				r.heldPet, r.heldOther = ltm(pet), ltm(other)
				pet:PivotTo(pet:GetPivot() + Vector3.new(0, 80, 0))
				other:PivotTo(other:GetPivot() + Vector3.new(0, 80, 0))
				local t1 = os.clock()
				while os.clock() - t1 < 2 and (ltm(pet) > 0 or ltm(other) > 0) do
					RunService.RenderStepped:Wait()
				end
				r.back = os.clock() - t1
				r.backPet, r.backOther = ltm(pet), ltm(other)
				FocusClear.setTestOthers({})
				pet:Destroy()
				other:Destroy()
				r.done = true
			end)
			ac4Result = r
			return true
		elseif cmd == "ac4Read" then
			return ac4Result
		elseif cmd == "bots" then
			-- FOL-01-AC7: Studio test owners. a = { dists = { studs }, followers = { descriptor } } puts
			-- one client-side stand-in character per distance round the own character, each with those
			-- followers, walking an 8-stud circle at 8 studs/s; nil removes them
			if botConn then
				botConn:Disconnect()
				botConn = nil
			end
			for key, v in views do
				if v.bot then
					unwatch(key)
					v.bot:Destroy()
				end
			end
			local character = localPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if type(a) ~= "table" or not (root and root:IsA("BasePart")) then
				return 0
			end
			local origin = root.Position
			local ray = RaycastParams.new()
			ray.FilterType = Enum.RaycastFilterType.Exclude
			ray.FilterDescendantsInstances = { folder, character }
			local bots: { { m: Model, centre: Vector3, angle: number } } = {}
			for i, dist in a.dists do
				local dir = CFrame.Angles(0, i * 2.39996, 0).LookVector -- golden-angle spread
				local at = origin + dir * dist
				local hit = Workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), ray)
				local groundY = if hit then hit.Position.Y else origin.Y - 3
				local m = Instance.new("Model")
				m.Name = `QA_bot_{i}`
				local hrp = Instance.new("Part")
				hrp.Name = "HumanoidRootPart"
				hrp.Size = Vector3.new(2, 2, 1)
				hrp.Anchored = true
				hrp.CanCollide = false
				hrp.CanQuery = false
				hrp.Color = Color3.fromRGB(255, 120, 60)
				hrp.Parent = m
				local hum = Instance.new("Humanoid")
				hum.HipHeight = 2
				hum.Parent = m
				m.PrimaryPart = hrp
				local centre = Vector3.new(at.X, groundY + 3, at.Z)
				hrp.CFrame = CFrame.new(centre)
				m.Parent = Workspace
				local botView = newView(nil, m, `bot{i}`)
				local entries = {}
				for j, desc in a.followers do
					table.insert(entries, { key = FollowFormation.seed(`bot{i}#{j}`), desc = desc })
				end
				botView.botEntries = entries
				views[m] = botView
				rebuild(botView)
				table.insert(bots, { m = m, centre = centre, angle = i })
			end
			botConn = RunService.Heartbeat:Connect(function(dt: number)
				for _, b in bots do
					b.angle += 8 / 8 * dt
					local pos = b.centre + Vector3.new(math.cos(b.angle) * 8, 0, math.sin(b.angle) * 8)
					local look = Vector3.new(-math.sin(b.angle), 0, math.cos(b.angle))
					local r = b.m.PrimaryPart
					if r then
						r.CFrame = CFrame.lookAt(pos, pos + look)
					end
				end
			end)
			return #bots
		elseif cmd == "low" then
			lowOverride = if type(a) == "boolean" then a else nil
			rankWait = 0
			return lowOverride
		elseif cmd == "budget" then
			return FollowerController.budget()
		elseif cmd == "budgetProbe" then
			-- `a` seconds of 10 Hz budget samples: the largest counts, the furthest drawn owner, and how
			-- often the followers of owners beyond SLOW_DISTANCE moved (per second)
			local r: { [string]: any } = {
				samples = 0,
				own = 0,
				full = 0,
				sil = 0,
				silPartsMin = math.huge,
				silPartsMax = 0,
				parts = 0,
				farthest = 0,
				farthestPet = 0,
				slowMoves = 0,
				slowSeconds = 0,
				nearMoves = 0,
				nearSeconds = 0,
			}
			budgetResult = r
			task.spawn(function()
				local t0 = os.clock()
				local due = 0
				local last: { [Model]: Vector3 } = {}
				while os.clock() - t0 < (tonumber(a) or 60) do
					local dt = RunService.RenderStepped:Wait()
					local camera = Workspace.CurrentCamera
					local camPos = if camera then camera.CFrame.Position else Vector3.zero
					-- moves of the first drawn follower of each test owner, split at SLOW_DISTANCE; the
					-- seconds are counted per follower watched, so moves / seconds is each one's rate (Hz)
					for _, v in views do
						local root = v.bot and v.bot.PrimaryPart
						local pet = v.pets[1]
						local m = pet and (if pet.sil and pet.sil.Parent then pet.sil else pet.model)
						if root and m and m.Parent then
							local far = (root.Position - camPos).Magnitude > FollowerController.SLOW_DISTANCE
							local pos = m:GetPivot().Position
							local prev = last[m]
							if prev and (pos - prev).Magnitude > 1e-4 then
								if far then
									r.slowMoves += 1
								else
									r.nearMoves += 1
								end
							end
							if prev then
								if far then
									r.slowSeconds += dt
								else
									r.nearSeconds += dt
								end
							end
							last[m] = pos
						end
					end
					due -= dt
					if due <= 0 then
						due = 0.1
						local b = FollowerController.budget()
						r.samples += 1
						r.own = math.max(r.own, b.own)
						r.full = math.max(r.full, b.full)
						r.sil = math.max(r.sil, b.sil)
						if b.sil > 0 then
							r.silPartsMin = math.min(r.silPartsMin, b.silPartsMin)
							r.silPartsMax = math.max(r.silPartsMax, b.silPartsMax)
						end
						r.parts = math.max(r.parts, b.parts)
						r.farthest = math.max(r.farthest, b.farthest)
						r.farthestPet = math.max(r.farthestPet, b.farthestPet)
					end
				end
				local b = FollowerController.budget()
				r.medianMs, r.p95Ms, r.low = b.medianMs, b.p95Ms, b.low
				r.done = true
			end)
			return true
		elseif cmd == "budgetRead" then
			return budgetResult
		elseif cmd == "formationProbe" then
			-- FOL-01-AC6: every frame for a.seconds, taken right after the followers were drawn, the drawn
			-- followers of a.userId (nil: own) in follow mode: the worst box overlap, the nearest box edge
			-- to the owner's root (the arms band is FollowFormation.ARMS), the largest nearest edge, and
			-- the largest one of a pet whose slot reports room
			local args = if type(a) == "table" then a else {}
			local who = if type(args.userId) == "number" then Players:GetPlayerByUserId(args.userId) else localPlayer
			local r: { [string]: any } = {
				frames = 0,
				samples = 0,
				overlap = 0,
				armsMin = math.huge,
				edgeMax = 0,
				roomEdgeMax = 0,
				pets = 0,
			}
			formationResult = r
			local untilAt = os.clock() + (tonumber(args.seconds) or 30)
			formationSample = function()
				if os.clock() >= untilAt then
					r.done = true
					formationSample = nil
					return
				end
				local v = who and views[who]
				local character = v and characterOf(v)
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if not (v and root and root:IsA("BasePart")) then
					return
				end
				r.frames += 1
				r.pets = math.max(r.pets, #v.pets)
				local boxes: { Box2 } = {}
				for _, pet in v.pets do
					local m = if pet.sil and pet.sil.Parent then pet.sil else pet.model
					if pet.mode ~= "follow" or not (m and m.Parent) then
						continue
					end
					-- the drawn box: pivot at the footprint centre, turned by the pet's yaw
					local cf = m:GetPivot()
					local bx: Box2 = {
						p = Vector3.new(cf.Position.X, 0, cf.Position.Z),
						r = cf.RightVector,
						f = cf.LookVector,
						hw = pet.w / 2,
						hl = pet.l / 2,
					}
					table.insert(boxes, bx)
					r.samples += 1
					local d = Vector3.new(root.Position.X, 0, root.Position.Z) - bx.p
					local lx = math.max(math.abs(d:Dot(bx.r)) - bx.hw, 0)
					local lz = math.max(math.abs(d:Dot(bx.f)) - bx.hl, 0)
					local edge = math.sqrt(lx * lx + lz * lz)
					r.armsMin = math.min(r.armsMin, edge)
					r.edgeMax = math.max(r.edgeMax, edge)
					if pet.slot and pet.slot.room then
						r.roomEdgeMax = math.max(r.roomEdgeMax, edge)
					end
				end
				for i = 1, #boxes do
					for j = i + 1, #boxes do
						local o = overlap(boxes[i], boxes[j], 0)
						if o and o > r.overlap then
							r.overlap = o
						end
					end
				end
			end
			return true
		elseif cmd == "formationRead" then
			return formationResult
		elseif cmd == "chaseRead" then
			local c = chaseProbe
			return if c then { samples = c.samples, worstAhead = c.worstAhead, faded = c.faded, done = c.done } else nil
		end
		return nil
	end
	qa.Parent = localPlayer:WaitForChild("PlayerScripts")
end

-- Follower tags apart (Logic/TagStack; Studio QA 2026-12-05, petmeta-qa: with several followers the
-- name tags drew over each other). Every TagStack.EVERY s each owner's follower name tags are measured
-- on screen without their lift (FocusFrame.boardBox) and TagStack lifts the ones that would cover a
-- nearer tag; the lift in px is turned into studs at the tag's depth and drawn as
-- BillboardGui.StudsOffset (camera up, which nothing else sets on these tags), eased in every frame.
-- Fit sleep letters only after names are placed. A yawn must never push a name over the owner.
-- The owner's own name tag (TitleController's TitleTag: name and title over the head) is a fixed box
-- the tags keep clear of (re-check 2026-12-05); it never moves.
type TagLift = { want: number, now: number, drift: SleepLetters.Drift?, state: FollowRest.State?, offsetX: number }
local tagLifts: { [BillboardGui]: TagLift } = {}
local tagAcc = TagStack.EVERY

-- B68 D7 (the phone audit: a size-2.2 Golden follower's name tag ended under the top HUD): a follower
-- tag whose drawn box reaches above the HUD band is hidden for this player (TagStack.underBand), through
-- BillboardGui.PlayerToHideFrom like UI/BandClear, and only a tag this hid is shown again. In the thaw
-- focus BandClear owns the rule and nothing here changes.
local bandHidden: { [BillboardGui]: boolean } = {}

local function setBandHidden(tag: BillboardGui, hide: boolean)
	if hide then
		local by: Instance? = tag.PlayerToHideFrom -- nil when unset (the definitions type it as always set)
		if not bandHidden[tag] and by == nil then
			tag.PlayerToHideFrom = localPlayer
			bandHidden[tag] = true
		end
	elseif bandHidden[tag] then
		bandHidden[tag] = nil
		if tag.PlayerToHideFrom == localPlayer then
			tag.PlayerToHideFrom = nil :: any
		end
	end
end

-- The HUD band's bottom edge in viewport px (0: none), or nil in the thaw focus (BandClear's turn).
local function hudBand(): number?
	if BandClear.isActive() then
		return nil
	end
	local band = HudController.topBandBottom()
	return if band > 0 then band + GuiService:GetGuiInset().Y else 0
end

local function labelOf(pet: Pet): BillboardGui?
	local m = pet.model
	if not m or pet.lod ~= "full" or not m.Parent then
		return nil
	end
	local tag = m:FindFirstChild("Tag")
	if not tag or not tag:IsA("BillboardGui") or not tag.Enabled then
		return nil
	end
	return tag
end

-- A billboard's screen box without any lift (viewport px), or nil behind the camera.
local function labelBox(cam: Camera, g: BillboardGui): (Vector2?, Vector2?)
	local a = g.Adornee
	if not a or not a:IsA("BasePart") then
		return nil, nil
	end
	local at = a.Position + g.StudsOffsetWorldSpace
	return FocusFrame.boardBox(cam.CFrame, cam.FieldOfView, cam.ViewportSize, at, Vector3.zero, g.Size, g.SizeOffset)
end

-- The owner's own name tag as drawn now (TitleController parents "TitleTag", the name and title, to the
-- head): its screen box, or nil when none is worn, it is out of its MaxDistance, hidden from this
-- player (UI/BandClear) or behind the camera. The engine's own name (no title worn) is not measured:
-- Roblox does not expose where it draws it.
local function ownerTagBox(cam: Camera, view: View): (Vector2?, Vector2?)
	local owner = view.player
	local char = owner and owner.Character
	local head = char and char:FindFirstChild("Head")
	local tag = head and head:FindFirstChild("TitleTag")
	if not tag or not tag:IsA("BillboardGui") or not tag.Enabled or tag.PlayerToHideFrom == localPlayer then
		return nil, nil
	end
	local a = tag.Adornee
	if not a or not a:IsA("BasePart") or (a.Position - cam.CFrame.Position).Magnitude > tag.MaxDistance then
		return nil, nil
	end
	return labelBox(cam, tag)
end

local function measureTags(cam: Camera)
	local seen: { [BillboardGui]: boolean } = {}
	local band = hudBand()
	for _, view in views do
		local labels: { { tag: BillboardGui, perStud: number, state: FollowRest.State? } } = {}
		local boxes: { TagStack.Box } = {}
		local sleeping = false
		for _, pet in view.pets do
			local tag = labelOf(pet)
			local lo, hi = nil, nil
			if tag then
				lo, hi = labelBox(cam, tag)
			end
			if not tag or not lo or not hi or tag.Size.Y.Scale <= 0 then
				continue
			end
			local perStud = (hi.Y - lo.Y) / tag.Size.Y.Scale -- px per stud at the tag's depth
			local depth = -cam.CFrame:PointToObjectSpace((tag.Adornee :: BasePart).Position).Z
			local state = nil
			if
				FollowRest.drowsy(pet.companion)
				and hi.X > 0
				and lo.X < cam.ViewportSize.X
				and lo.Y < cam.ViewportSize.Y
				and ((tag.Adornee :: BasePart).Position - cam.CFrame.Position).Magnitude <= tag.MaxDistance
			then
				sleeping = true
				state = pet.companion
			end
			table.insert(labels, { tag = tag, perStud = perStud, state = state })
			table.insert(boxes, { lo = lo :: Vector2, hi = hi :: Vector2, depth = depth })
		end
		local fixed: { TagStack.Box } = {}
		if #boxes > 0 then
			local olo, ohi = ownerTagBox(cam, view)
			if olo and ohi then
				table.insert(fixed, { lo = olo, hi = ohi, depth = 0 })
			end
		end
		local lifts = TagStack.lifts(boxes, nil, fixed)
		local occupied = fixed
		local fixedCount = #fixed
		if sleeping then
			for i, box in boxes do
				local shift = Vector2.new(0, lifts[i])
				table.insert(occupied, { lo = box.lo - shift, hi = box.hi - shift, depth = box.depth })
			end
		end
		for i, l in labels do
			local e: TagLift = tagLifts[l.tag] or { want = 0, now = 0, offsetX = 0 }
			e.want = if l.perStud > 0 then lifts[i] / l.perStud else 0
			e.state = nil
			if l.state and l.perStud > 0 then
				local dx = TagStack.sleepOffset(
					occupied[fixedCount + i],
					l.perStud * SleepLetters.WIDTH,
					l.perStud * SleepLetters.HEIGHT,
					band or 0,
					cam.ViewportSize.X,
					occupied
				)
				if dx then
					e.state = l.state
					e.offsetX = dx / l.perStud
					e.drift = e.drift or SleepLetters.new(l.tag)
				end
			end
			tagLifts[l.tag] = e
			seen[l.tag] = true
			if band then
				setBandHidden(l.tag, TagStack.underBand(boxes[i].lo.Y - lifts[i], band, bandHidden[l.tag]))
			end
		end
	end
	for tag, e in tagLifts do
		if not seen[tag] then
			e.state = nil
			e.want = 0 -- not drawn now (hidden, out of range, rebuilt): back down
		end
	end
	if band then
		for tag in bandHidden do
			if not seen[tag] then
				setBandHidden(tag, false) -- not drawn now: shown again when it is
			end
		end
	end
end

local function easeTags(dt: number)
	local quiet = GuiService.ReducedMotionEnabled or SettingsController.shown("lowFx") == true
	local k = math.min(1, dt * 12)
	for tag, e in tagLifts do
		if tag.Parent == nil then
			tagLifts[tag] = nil
			bandHidden[tag] = nil
			continue
		end
		if math.abs(e.now - e.want) > 1e-3 then
			e.now += (e.want - e.now) * k
			tag.StudsOffset = Vector3.new(0, e.now, 0)
		end
		local drift = e.drift
		if drift then
			if e.state then
				SleepLetters.draw(drift, tag, e.state, quiet, e.offsetX)
			elseif drift.board.Enabled then
				drift.board.Enabled = false
			end
		end
	end
end

function FollowerController.start(_snapshot: { [string]: any })
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	RunService.RenderStepped:Connect(step)
	RunService.RenderStepped:Connect(function(dt: number)
		tagAcc += dt
		local cam = Workspace.CurrentCamera
		if cam and tagAcc >= TagStack.EVERY then
			tagAcc = 0
			measureTags(cam)
		end
		easeTags(dt)
	end)
	FocusClear.walk(true) -- followers between the camera and the character fade (a huge pet behind)
	FocusClear.resting(restingClear) -- rev 72: standing in a clear rest slot, never faded for its size
	qaHook()
end

return FollowerController
