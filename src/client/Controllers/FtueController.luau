--!strict
-- First minute guidance (GAME_SPEC §9 steps 1-4, ICE-05; spec rev 19: no starter blocks at the pen).
-- Until the first pet is freed the player is led to the nearest block in the first zone they can
-- thaw now: a guide trail (GuideController, key "ftue") from the pen through the gate to that block
-- with the chip "Follow the arrows to a frozen pet"; within beam reach the chip reads "Trace the
-- crack" and an animated hand marks the block's first seam start (it stays during Thaw focus until
-- the first progress). Once reached, the hand stays until the player walks 12 studs past beam
-- reach (chip "Walk up to the frozen pet"), then the trail comes back. With no thawable block known
-- in the zone the player stands in, the chip reads "Explore Birch Backwater to find a frozen pet".
-- The chip never claims arrows that are not shown (Codex review 2026-12-04). The block glows only
-- while the trail leads to it (spec rev 26, owner 2026-12-04: no outline once the arrows are gone),
-- so the glow ends with the trail: on arrival within beam reach, on the first trace and while
-- chasing. The nearest eligible surface wins each scan. During a thaw the player's choice wins.
-- No modal windows: nothing here blocks input. Chip, hand, trail and glow give way
-- while the player's own runner is out, and a Home guide the player opened is never replaced (the
-- chip hides under it).
--
-- Rev 63 (§9 steps 3 and 5, FTU-01): the guidance runs until the second pet (GUIDED_PETS 2). The first
-- caught pet follows (the server set it at the catch); its follower is held back from before the
-- catch (audit B5: an instant release has no chase), through the chase and the reveal card
-- (FollowerController.holdOwn) and appears beside the player when the card closes,
-- with the chip "Nice! Your pet follows you. Catch another!" for 4 s; then the trail leads to the next
-- thawable zone 1 block. After the second pet's card the chip reads "Your 2nd pet earns Coins at your
-- base" for 6 s and the guidance ends: no trail home, no prompt, nothing blocks input. The chips show
-- only for catches seen live in this session (BlockCracked), never again after a rejoin.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local PetDisplay = require(Shared.PetDisplay)
local PetLook = require(Shared.Logic.PetLook)
local Theme = require(Shared.Theme)
local Biomes = require(Shared.Config.Biomes)
local IceLogic = require(Shared.Logic.IceLogic)
local CoreIceLogic = require(Shared.Logic.CoreIceLogic)
local HeatLogic = require(Shared.Logic.HeatLogic)
local ZoneLogic = require(Shared.Logic.ZoneLogic)
local BeamLogic = require(Shared.Logic.BeamLogic)
local GuideLogic = require(Shared.Logic.GuideLogic)
local GuideTarget = require(Shared.Logic.GuideTarget)
local MenuTour = require(script.Parent.Parent.UI.MenuTour)
local TrailGoals = require(script.Parent.Parent.UI.TrailGoals)
local updateGoals: (boolean, boolean) -> ()
local UiSizes = require(Shared.Logic.UiSizes)
local ProfileController = require(script.Parent.ProfileController)
local BeamController = require(script.Parent.BeamController)
local IceController = require(script.Parent.IceController)
local CatchController = require(script.Parent.CatchController)
local HudController = require(script.Parent.HudController)
local GuideController = require(script.Parent.GuideController)
local RevealController = require(script.Parent.RevealController)
local FollowerController = require(script.Parent.FollowerController)

local FtueController = {}
FtueController.order = 55
FtueController.GUIDED_PETS = 2 -- trail, glow, chip and hand lead to a block until this many pets (§9 rev 63)
-- the catch chips' seconds and the follower hold: GuideLogic.PRAISE, PRAISE_WAIT, HOLD_GRACE
-- Distances to the target block's surface (IceLogic.surfaceDistance), as the thaw reach measures them.
FtueController.NEAR = IceLogic.REACH -- tappable: the trail ends, the chip says tap/click, the hand shows
FtueController.REGUIDE = 8 -- once reached, the trail comes back only this far beyond NEAR (chip: walk up)
FtueController.GUIDE_COOLDOWN = 3 -- seconds between two "a frozen pet is waiting" toasts
FtueController.SCAN_EVERY = 0.25 -- seconds between target scans (every block in the world)
FtueController.GUIDE_KEY = "ftue"
FtueController.CHIP_GAP = 12 -- logical px from the top band (Coins pill, boost chips) to the chip

-- The chip always says what is on screen (Codex review 2026-12-04): "follow the arrows" only while
-- the ftue trail shows, the trace or walk-up line while the hand marks the reached block, and the
-- explore line when no thawable block is known in the zone the player stands in.
local TEXT = {
	walk = "Follow the arrows to a frozen pet",
	trace = "Hold and trace the crack slowly",
	tap = "Tap the ice to start thawing",
	click = "Click the ice to start thawing",
	closer = "Walk up to the frozen pet",
	explore = `Explore {Biomes.starter.name} to find a frozen pet`,
	guide = `A frozen pet is waiting in {Biomes.starter.name}.`, -- the toast when the trail starts
	firstPet = "Nice! Your pet follows you. Catch another!", -- rev 63, after the first card
	secondPet = "Your 2nd pet earns Coins at base over time",
	bothPets = "1st pet follows | 2nd earns Coins at base",
}
FtueController.TEXT = TEXT

-- After any first catch (including after a rejoin), never repeat the
-- first objective. Retain the device-specific verb and the ice preview.
local SECOND: { [string]: string } = {
	walk = "Follow the arrows to your 2nd pet",
	trace = "Trace the crack to free your 2nd pet",
	tap = "Tap the ice for your 2nd pet",
	click = "Click the ice for your 2nd pet",
	closer = "Walk up to your 2nd pet",
	explore = "Find your 2nd pet in " .. Biomes.starter.name,
}

local player = Players.LocalPlayer
local gui: ScreenGui
local tour: typeof(MenuTour.new(gui, {}))? = nil
local chipRoot: Frame -- the chip's root, scaled like the HUD (spec rev 53); the hand stays in screen px
local chipScale: UIScale
local chip: TextLabel
local chipPad: UIPadding
local preview: ViewportFrame? = nil
local previewOf: Instance? = nil
local PREVIEW_SIZE = 68 -- logical px, part of the prompt's measured width and toast reserve
local chipMax: UISizeConstraint -- the chip's width: at most the frame minus its margins
local hand: Frame
local ring: Frame
local finger: TextLabel
local dot: Frame
local link: Frame
local glow: Highlight? = nil -- the glow on the block the ftue trail leads to
local glowFor: BasePart? = nil
local suggested: BasePart? = nil
local lastFocus: string? = nil
local lastCount = -1
local guideFor: string? = nil -- what the running "ftue" trail leads to: a block id, or "zone"
local reachedId: string? = nil -- the target block the player came within NEAR of (until NEAR + REGUIDE)
local lastToast = -math.huge
local sinceScan = math.huge
-- rev 63: catches seen live in this session (BlockCracked); Codex audit #2: counted once per pet by
-- the server's ordinal, whichever of BlockCracked and the throttled state sync comes first
local count = GuideLogic.newCount()
local praise: GuideLogic.Praise? = nil -- the catch chip waiting for its card or showing
local lastChaseAt = -math.huge
local holding = false -- FollowerController.holdOwn is on

local function freed(): number
	local stats = ProfileController.state.stats
	local n = if type(stats) == "table" then stats.freed else nil
	return if type(n) == "number" then n else 0
end

-- Pets caught as far as this client knows: the saved count, or the live catches when they are ahead.
local function syncedFreed(): number
	local n = freed()
	if count.lastFreed and n < count.lastFreed then
		praise = nil
		lastChaseAt = -math.huge
		if tour then
			tour.destroy()
			tour = nil
		end
	end
	return n
end

-- A catch seen live (BlockCracked(blockId, record, coins, isNew, reveal)): the first and second
-- catches queue their chip for after the card. A repeated pet id counts nothing.
local function onCatch(_blockId: any, record: any, _coins: any, _isNew: any, reveal: any)
	local petId = if type(record) == "table" and type(record.id) == "string" then record.id else nil
	local n = if type(reveal) == "table" then reveal.n else nil
	local ordinal = if type(n) == "number" and n >= 1 and n == math.floor(n) then n else nil
	local before = GuideLogic.countCatch(count, syncedFreed(), petId, ordinal)
	if before ~= nil then
		praise = GuideLogic.praiseFor(before, os.clock(), praise) or praise
		if before == 1 and not tour then
			tour = MenuTour.new(gui, HudController.buttons())
		end
	end
end

-- Nothing caught and nothing following in the synced state (loaded): the next catch is the first and
-- the server makes it follow (rev 63). False before the first state arrives.
local function fresh(): boolean
	local state = ProfileController.state
	local followers = state.followers
	return type(state.stats) == "table" and type(followers) == "table" and #followers == 0
end

-- FTU-01: the first pet's follower waits for its card (GuideLogic.holdFollower). Audit B5: the hold
-- is on from before the first catch, so an instant release (no chase) cannot draw it under the card.
local function updateHold(n: number, chasing: boolean)
	local now = os.clock()
	if chasing then
		lastChaseAt = now
	end
	local want = GuideLogic.holdFollower(n, now - lastChaseAt, praise, fresh(), now)
	if want ~= holding then
		holding = want
		FollowerController.holdOwn(want, not want and n == 1)
	end
end

-- The catch chip (GuideLogic.stepPraise): shows once the card has closed and no chase runs, for its
-- seconds. Returns its text while it shows, and true while one waits or shows (no guidance then).
local function updatePraise(chasing: boolean, focused: boolean): (string?, boolean)
	local key
	-- The chase has a timeout. A queued or sliding card still owns the screen
	-- even after that timeout releases the first follower.
	praise, key = GuideLogic.stepPraise(praise, os.clock(), chasing, focused or RevealController.pending())
	return if key then TEXT[key] else nil, praise ~= nil
end

local function playerHeat(): number
	return HeatLogic.fromState(ProfileController.state) -- rev 90: the server's Heat (R18)
end

local function rootPart(): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function visualOf(part: BasePart): Instance?
	local folder = Workspace:FindFirstChild("IceVisuals")
	local id = part:GetAttribute("BlockId")
	return folder and type(id) == "string" and folder:FindFirstChild("IceVisual_" .. id) or nil
end

-- The glow on `part` (nil: none). Called every frame: does nothing while the right glow stands; a
-- visual that has not streamed in yet is looked for again next frame.
local function setGlow(part: BasePart?)
	local h = glow
	if part == glowFor and h and h.Adornee and h.Adornee.Parent then
		return
	end
	if part == nil and h == nil then
		return
	end
	if h then
		h:Destroy()
	end
	glow, glowFor = nil, nil
	local visual = if part and part.Parent then visualOf(part) else nil
	if part and visual then
		local new = Instance.new("Highlight")
		new.Name = "FtueGlow"
		new.Adornee = visual
		new.FillColor = Theme.palette.heat
		new.FillTransparency = 0.8
		new.OutlineColor = Theme.palette.heat
		new.OutlineTransparency = 0.1
		new.DepthMode = Enum.HighlightDepthMode.Occluded
		new.Parent = gui
		glow, glowFor = new, part
	end
end

local function stopGuide()
	if GuideController.activeKey() == FtueController.GUIDE_KEY then
		GuideController.stop()
	end
	guideFor = nil
end

-- Keeps the "ftue" trail leading to `target` (a block) or, while no block is known, into the first
-- zone. `reached`: the player came within NEAR of the target (the hand marks it then). Never
-- replaces a trail the player opened themselves.
local function guideTo(target: BasePart?, root: BasePart, reached: boolean, caught: number)
	local active = GuideController.activeKey()
	if active ~= nil and active ~= FtueController.GUIDE_KEY then
		guideFor = nil
		return
	end
	local biome = target and target:GetAttribute("Biome")
	local zone = if type(biome) == "string" then Biomes.byId[biome] or Biomes.starter else Biomes.starter
	local id = target and target:GetAttribute("BlockId")
	local want = if type(id) == "string" then id else "zone"
	if reached or (not target and ZoneLogic.areaAt(root.Position) == zone.id) then
		stopGuide()
		return
	end
	if active == FtueController.GUIDE_KEY then
		if guideFor == want then
			return
		end
		GuideController.stop() -- the target changed: lead to the new one at once (no gap)
	end
	local goal: ZoneLogic.Target
	if target then
		goal = {
			pos = Vector3.new(target.Position.X, ZoneLogic.GUIDE_Y, target.Position.Z),
			radius = GuideLogic.blockRadius(target.Size, FtueController.NEAR),
			zone = nil,
			box = nil,
		}
	else
		local into = ZoneLogic.zoneTarget(zone.id, { [zone.id] = true })
		if not into then
			return
		end
		goal = into
	end
	-- already there: no trail, and no "already here" toast every frame from GuideController.toggle;
	-- the zone trail also stays off within REGUIDE studs beyond its arrival radius, so stepping in
	-- and out at the zone entry does not restart it (and its arrival toast) every few steps
	local wide = if target then 0 else FtueController.REGUIDE
	if ZoneLogic.arrived(root.Position, goal) or flatDistance(root.Position, goal.pos) <= goal.radius + wide then
		guideFor = nil
		return
	end
	-- the toast at most every GUIDE_COOLDOWN seconds, and only from outside the zone it names (the
	-- trail to the second block starts in that zone: chip 1 and the arrows say enough, FTU-01);
	-- the trail itself starts at once
	local toast: string? = nil
	if
		caught == 0
		and os.clock() - lastToast >= FtueController.GUIDE_COOLDOWN
		and ZoneLogic.areaAt(root.Position) ~= zone.id
	then
		toast = if zone == Biomes.starter then TEXT.guide else `A frozen pet is waiting in {zone.name}.`
		lastToast = os.clock()
	end
	if GuideController.toggle(FtueController.GUIDE_KEY, goal, toast) then
		guideFor = want
	else
		guideFor = nil
	end
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Ftue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Parent = player:WaitForChild("PlayerGui")

	-- the prompt is a HUD chip (spec rev 53): HUD text size and chip height under the HUD's UIScale,
	-- so it matches the Coins pill and toasts on every screen (it was 20 px in screen px)
	chipRoot = Instance.new("Frame")
	chipRoot.Name = "ChipRoot"
	chipRoot.BackgroundTransparency = 1
	chipRoot.Size = UDim2.fromScale(1, 1)
	chipRoot.Parent = gui
	chipScale = Instance.new("UIScale")
	chipScale.Parent = chipRoot

	chip = Instance.new("TextLabel")
	chip.Name = "Prompt"
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, 10)
	-- one line as wide as its text; on a frame narrower than the text (portrait phones; the rev 63
	-- catch chips are the longest lines) it wraps inside the frame's margins and grows down
	chip.AutomaticSize = Enum.AutomaticSize.XY
	chip.Size = UDim2.fromOffset(0, 38)
	chip.TextWrapped = true
	chip.BackgroundColor3 = Theme.palette.panel
	chip.BackgroundTransparency = 0.1
	chip.FontFace = Theme.font.display
	chip.TextSize = UiSizes.TEXT.regular.hud
	chip.TextColor3 = Theme.ICE_WHITE
	chip.Text = TEXT.trace
	chip.Visible = false
	local pad = Instance.new("UIPadding")
	chipPad = pad
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = chip
	chipMax = Instance.new("UISizeConstraint")
	chipMax.Parent = chip
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = chip
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.palette.stroke
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = chip
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Theme.palette.stroke
	textStroke.Thickness = 1.5
	textStroke.Parent = chip
	chip.Parent = chipRoot

	-- the hand: a pulsing ring on the seam start with a pointing finger just below it
	hand = Instance.new("Frame")
	hand.Name = "Hand"
	hand.AnchorPoint = Vector2.new(0.5, 0.5)
	hand.Size = UDim2.fromOffset(34, 34)
	hand.BackgroundTransparency = 1
	hand.Visible = false
	ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(1, 1)
	ring.BackgroundTransparency = 1
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0.5, 0)
	rc.Parent = ring
	local rs = Instance.new("UIStroke")
	rs.Color = Theme.palette.heat
	rs.Thickness = 3
	rs.Parent = ring
	ring.Parent = hand
	link = Instance.new("Frame")
	link.Name = "AimOffset"
	link.AnchorPoint = Vector2.new(0.5, 0)
	link.BackgroundColor3 = Theme.palette.heat
	link.BackgroundTransparency = 0.25
	link.BorderSizePixel = 0
	link.Visible = false
	link.Parent = hand
	dot = Instance.new("Frame")
	dot.Name = "TouchHere"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(12, 12)
	dot.BackgroundColor3 = Theme.palette.heat
	dot.Visible = false
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = dot
	local edge = Instance.new("UIStroke")
	edge.Color = Theme.palette.stroke
	edge.Thickness = 2
	edge.Parent = dot
	dot.Parent = hand
	finger = Instance.new("TextLabel")
	finger.Name = "Finger"
	finger.AnchorPoint = Vector2.new(0.5, 0)
	finger.Position = UDim2.new(0.5, 6, 0.5, 4)
	finger.Size = UDim2.fromOffset(40, 40)
	finger.BackgroundTransparency = 1
	finger.Text = "\u{1F446}"
	finger.TextSize = 34
	finger.Parent = hand
	hand.Parent = gui
end

-- At spawn a real pet inside Birch projects to as little as 1.5 px on a phone. Magnify
-- only the guide's own frozen model next to the arrows prompt. The guide can change
-- while the block streams in. Never show a placeholder, a stale target or a thawed pet.
local function setPreview(source: BasePart?)
	if previewOf == source then
		return
	end
	if preview then
		preview:Destroy()
		preview, previewOf = nil, nil
	end
	if not source then
		return
	end
	local sp = source:GetAttribute("Species")
	if type(sp) ~= "string" then
		return
	end
	local look = PetLook.describe(
		{ sp = sp, sz = source:GetAttribute("Size"), va = source:GetAttribute("Variant"), stars = 1 },
		"card"
	)
	if not look then
		return
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "FrozenTarget"
	vp.Size = UDim2.fromOffset(PREVIEW_SIZE, PREVIEW_SIZE)
	vp.AnchorPoint = Vector2.new(0, 0.5)
	vp.Ambient = Color3.fromRGB(180, 195, 215)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.45, -1, 0.65)
	vp.ZIndex = chip.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = vp
	local border = Instance.new("UIStroke")
	border.Color = Theme.palette.heat
	border.Thickness = 2
	border.Parent = vp
	-- IcePet is deliberately tinted black in the field. The card uses the same
	-- species and variant in colour. Fit this one shell around its occupant so
	-- even the smallest pet is legible and no streamed visual is required.
	local model = Instance.new("Model")
	model.Name = "FrozenBlock"
	local pet = PetDisplay.model(look)
	pet.Name = "Pet"
	pet.Parent = model
	local bounds, size = pet:GetBoundingBox()
	local span = math.max(size.X, size.Y, size.Z)
	local blockSize = Vector3.new(math.max(size.X, span * 0.75), math.max(size.Y, span * 0.74), size.Z) * 1.1
	local ice = Instance.new("Part")
	ice.Name = "Ice"
	ice.Anchored = true
	ice.Size = blockSize
	ice.CFrame = bounds
	ice.Color = Color3.fromHex("#42BCFF")
	ice.Material = Enum.Material.SmoothPlastic
	ice.Transparency = 0.67
	ice.Parent = model
	local cap = Instance.new("Part")
	cap.Name = "FrostCap"
	cap.Anchored = true
	cap.Size = Vector3.new(blockSize.X * 1.02, span * 0.055, blockSize.Z * 1.02)
	cap.CFrame = bounds * CFrame.new(0, blockSize.Y / 2, 0)
	cap.Color = Theme.ICE_WHITE
	cap.Parent = model
	vp.BackgroundColor3 = Theme.palette.panel
	model.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 20
	PetDisplay.frame(cam, model, Vector3.new(0.52, 0.26, -1), 1)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = chipRoot
	preview, previewOf = vp, source
end

local t0 = os.clock()
local function step(dt: number)
	local n = GuideLogic.syncCount(count, syncedFreed())
	local chasing = CatchController.chasing()
	local root = rootPart()
	-- rev 63: the first pet's follower waits for its card; the catch chips wait for theirs
	updateHold(n, chasing)
	local focused = BeamController.current()
	local praiseText, praising = updatePraise(chasing, focused ~= nil or HudController.isOpen() ~= nil)
	sinceScan += dt
	if n ~= lastCount or focused ~= lastFocus then
		reachedId = nil
		sinceScan = math.huge
		lastCount, lastFocus = n, focused
	end
	if n >= FtueController.GUIDED_PETS or not root or praising or chasing then
		suggested = nil
		sinceScan = math.huge
	elseif
		sinceScan >= FtueController.SCAN_EVERY
		or (
			suggested
			and (
				not GuideTarget.available(suggested, player.UserId, playerHeat())
				or BeamController.cooldownLeft(suggested)
			)
		)
	then
		sinceScan = 0
		suggested = GuideTarget.pick(
			CollectionService:GetTagged("IceBlock"),
			root.Position,
			player.UserId,
			playerHeat(),
			focused,
			BeamController.cooldownLeft,
			ProfileController.state.zones,
			ProfileController.state.areas,
			BeamController.guideSight
		)
	end
	local target = suggested
	-- reached: the player came within NEAR of this target; it stays reached until they walk NEAR +
	-- REGUIDE away (no flicker at the edge), then the trail comes back
	local d = if target and root then IceLogic.surfaceDistance(target.CFrame, target.Size, root.Position) else math.huge
	local id = target and target:GetAttribute("BlockId")
	reachedId = GuideLogic.reached(
		reachedId,
		if type(id) == "string" then id else nil,
		d,
		FtueController.NEAR,
		FtueController.REGUIDE
	)
	local reached = reachedId ~= nil
	-- before the second pet (rev 63): the trail, the chip and the hand (all hidden while chasing a
	-- runner, which they would point away from, and while a catch chip waits for its card or shows)
	local guiding = n < FtueController.GUIDED_PETS
		and not chasing
		and root ~= nil
		and not praising
		and (focused == nil or target ~= nil)
	if guiding and focused == nil then
		guideTo(target, root :: BasePart, reached, n)
	elseif guideFor ~= nil or GuideController.activeKey() == FtueController.GUIDE_KEY then
		stopGuide()
	end
	-- the target glows only together with the trail that leads to it (rev 26): it goes when the
	-- trail ends on arrival, when tracing starts (the trail stops then) and while chasing
	local trailTo = if GuideController.activeKey() == FtueController.GUIDE_KEY then guideFor else nil
	local glowing = target ~= nil and not chasing and trailTo ~= nil and trailTo == target:GetAttribute("BlockId")
	setGlow(if glowing then target else nil)
	-- Prior work belongs to the ice, not this attempt. A re-entry needs the next cold tip.
	local started = BeamController.tracedHere()
	local retry = started and n == 0 and focused ~= nil
	-- the chip says what is on screen: the hand at the reached block, the ftue trail, or (no trail
	-- of any kind and no block known here) explore the zone; hidden under a trail the player opened
	local prompt = GuideLogic.prompt(
		reached,
		d,
		FtueController.NEAR,
		GuideController.activeKey(),
		FtueController.GUIDE_KEY,
		target ~= nil,
		focused ~= nil,
		GuideController.hasArrows()
	)
	-- a catch chip (rev 63) replaces the guidance line while it shows
	local panelOpen = HudController.isOpen() ~= nil
	local active = tour
	if active then
		local clear = not panelOpen
			and not praising
			and not chasing
			and focused == nil
			and root ~= nil
			and not RevealController.pending()
			and GuideController.activeKey() == nil
			and HudController.mode() == "idle"
		if not active.step(dt, clear) then
			active.destroy()
			tour = nil
		end
	end
	updateGoals(
		not panelOpen
			and not praising
			and not chasing
			and focused == nil
			and root ~= nil
			and not RevealController.pending()
			and HudController.mode() == "idle",
		n >= FtueController.GUIDED_PETS and tour == nil
	)
	local shatter = focused ~= nil and BeamController.shatterReady()
	local cam = Workspace.CurrentCamera
	if guiding and prompt == "tap" and target and not IceController.visualFor(target) then
		prompt = nil
	end
	local tapPoint = if guiding
			and prompt == "tap"
			and not panelOpen
			and target
			and cam
		then BeamController.guideTapPoint(target, cam)
		else nil
	local part = BeamController.focusPart()
	-- If a weather warning takes the only status slot, place a compact clock above Exit.
	local deadline = if part then part:GetAttribute("ThawEndsAt") else nil
	local timer = if type(deadline) == "number" and not HudController.chipVisible("coreIce")
		then CoreIceLogic.countdown(deadline - Workspace:GetServerTimeNow())
		else nil
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	-- outside Thaw focus the hand marks the block itself, only while it can be tapped (within NEAR of
	-- its surface); in focus, where the camera faces the block's front, the first seam's start
	local mark = if not panelOpen
			and not shatter
			and guiding
			and target
		then GuideLogic.hand(
			reached,
			d,
			FtueController.NEAR,
			if focused == nil then "none" elseif focused == target:GetAttribute("BlockId") then "this" else "other",
			started and not retry
		)
		else nil
	local aim = tapPoint
	local stroke: Vector2? = nil
	if mark == "seam" and target and cam then
		local at, ahead = BeamController.seamStart(target, retry)
		if at then
			local point, visible = cam:WorldToViewportPoint(at)
			aim = if visible then Vector2.new(point.X, point.Y) else nil
			if ahead and visible and not pad then
				local tip, onScreen = cam:WorldToViewportPoint(ahead)
				stroke = if onScreen then Vector2.new(tip.X, tip.Y) else nil
			end
		end
	end
	-- The trace chip and the fingertip share this frame's projection.
	-- While waiting for the fitted layer there is no touch dot to press.
	if prompt == "trace" and (mark ~= "seam" or not aim) then
		prompt = nil
	end
	chip.Visible = not panelOpen
		and (
			timer ~= nil
			or shatter
			or praiseText ~= nil
			or (guiding and (not started or (retry and aim ~= nil and mark == "seam")) and prompt ~= nil)
		)
	local key = if prompt == "tap" and not touch and not pad then "click" else prompt
	local prompts = if n == 1 then SECOND else TEXT
	chip.Text = if timer
		then timer
		elseif shatter then "Press anywhere on the ice"
		elseif retry and key == "trace" and touch then "Drag from the dot over the gap"
		elseif retry and key == "trace" and pad then "Hold R2 over the gap"
		elseif retry and key == "trace" then "Hold and trace the gap"
		elseif not praiseText and key == "trace" and touch then "Touch the dot and drag slowly"
		elseif not praiseText and key == "trace" and pad then "Hold R2 and trace slowly"
		elseif not praiseText and prompt == "tap" and not tapPoint then "Move the camera to see the ice"
		elseif not praiseText and key == "tap" and pad then "Select the ice"
		else praiseText or (if key then prompts[key] else "")
	-- Keep the target on both guided walks, right up to the tap prompt.
	local walking = key == "walk" or key == "closer"
	setPreview(if walking and chip.Visible and not praiseText and not shatter and not timer then target else nil)
	local l = HudController.currentLayout()
	local s = if l then l.scale else 1
	if chip.Visible then
		-- the HUD's scale and chip height; under the Coins pill and boost chips (they share the top
		-- centre), CHIP_GAP below them, in the root's logical px
		chipScale.Scale = s
		chipRoot.Size = UDim2.fromScale(1 / s, 1 / s)
		if l then
			chip.Size = UDim2.fromOffset(0, if preview then math.max(PREVIEW_SIZE, l.chipHeight) else l.chipHeight)
			local maxW = GuideLogic.chipWidth(l.w, l.centreMinLeft, l.centreMaxRight, UiSizes.MARGIN)
			chipMax.MaxSize = Vector2.new(math.max(l.chipHeight, maxW), math.huge)
		end
		chipPad.PaddingLeft = UDim.new(0, if preview then PREVIEW_SIZE + 10 else 16)
		local below = (HudController.topBandBottom() - gui.AbsolutePosition.Y) / s
		if timer and l then
			chip.Position = UDim2.fromOffset(l.exit.x + l.exit.w / 2, math.max(0, l.exit.y - l.chipHeight - 8))
		else
			chip.Position = UDim2.new(0.5, 0, 0, math.max(10, below + FtueController.CHIP_GAP))
		end
		local vp = preview
		if vp then
			local size = chip.AbsoluteSize / s
			vp.Position = chip.Position + UDim2.fromOffset(-size.X / 2, size.Y / 2)
		end
	end
	-- toasts stack under the prompt while it shows (they share the top centre; screen px)
	HudController.setTopReserve(
		if chip.Visible and not timer then chip.AbsoluteSize.Y + FtueController.CHIP_GAP * s else 0
	)
	BeamController.setMarkedBlock(nil)
	if not mark or not target then
		hand.Visible = false
		return
	end
	if not cam then
		hand.Visible = false
		return
	end
	hand.Visible = aim ~= nil
	if aim then
		if mark == "block" then
			BeamController.setMarkedBlock(target)
		end
		-- WorldToViewportPoint starts at the device safe area. The HUD starts
		-- at the core safe area. A side cutout moves both, exactly once.
		local origin = BeamController.viewportOrigin() - gui.AbsolutePosition
		local traceTouch = touch and mark == "seam"
		local press = if traceTouch then BeamLogic.touchForAim(aim, cam.ViewportSize.Y) else aim
		local dy = press.Y - aim.Y
		hand.Position = UDim2.fromOffset(aim.X + origin.X, aim.Y + origin.Y)
		local pulse = if GuiService.ReducedMotionEnabled then 1 else 1 + 0.12 * math.sin((os.clock() - t0) * 5)
		ring.Size = UDim2.fromScale(pulse, pulse)
		dot.Visible = traceTouch
		dot.Position = UDim2.new(0.5, 0, 0.5, dy)
		link.Visible = dy > 26
		link.Position = UDim2.new(0.5, 0, 0.5, 19)
		link.Size = UDim2.fromOffset(2, math.max(0, dy - 24))
		-- Leave the fingertip fixed. Near the lower edge approach from
		-- the side so the glyph covers neither the crack nor the dot.
		local covered = if mark == "block" and not pad
			then function(point: Vector2): boolean
				local ray = cam:ViewportPointToRay(point.X, point.Y)
				return BeamController.guideCovered(ray, (target.Position - ray.Origin).Magnitude)
					or HudController.coversGuideTap(point + BeamController.viewportOrigin())
			end
			else nil
		if stroke then
			local start, finish = aim, stroke
			covered = function(point: Vector2): boolean
				return GuideTarget.coversStroke(point, start, finish)
					or HudController.coversGuideTap(point + BeamController.viewportOrigin())
			end
		end
		local side = GuideTarget.handSide(press, cam.ViewportSize, covered)
		local dir = side or 0
		finger.Visible = not pad and side ~= nil
		finger.AnchorPoint = Vector2.new(0.5, 0.5)
		finger.Rotation = -90 * dir
		finger.Position = UDim2.new(0.5, 24 * dir, 0.5, dy + (if dir == 0 then 24 else 0))
	end
end

-- For checks (Studio): what the first-minute guidance shows now.
function FtueController.state(): { [string]: any }
	local target = suggested
	local p = praise
	return {
		freed = freed(),
		caught = count.caught,
		target = if target then target:GetAttribute("BlockId") else nil,
		chip = if chip.Visible then chip.Text else nil,
		chipSize = if chip.Visible then { chip.AbsoluteSize.X, chip.AbsoluteSize.Y } else nil,
		hand = hand.Visible,
		guideAim = if hand.Visible then { hand.Position.X.Offset, hand.Position.Y.Offset } else nil,
		guideTouchOffset = if hand.Visible and dot.Visible then dot.Position.Y.Offset else nil,
		reached = reachedId,
		guide = GuideController.activeKey() == FtueController.GUIDE_KEY,
		glow = glow ~= nil,
		preview = if previewOf then previewOf.Name else nil,
		praise = if p then p.key else nil,
		touring = tour ~= nil and tour.card.Visible,
		praiseShown = if p and p.shownAt then os.clock() - p.shownAt else nil,
		holding = holding,
	}
end

function FtueController.init()
	build()
	updateGoals = TrailGoals.new(gui)
	if RunService:IsStudio() then
		-- Studio-only hook: execute_luau on the client runs in its own Lua state (LESSONS CORE-08)
		local qa = Instance.new("BindableFunction")
		qa.Name = "FtueQA"
		qa.OnInvoke = function(cmd: string): any
			if cmd == "state" then
				return FtueController.state()
			end
			return nil
		end
		qa.Parent = player:WaitForChild("PlayerScripts")
	end
end

function FtueController.start(_snapshot: { [string]: any })
	Net.event("BlockCracked").OnClientEvent:Connect(onCatch)
	-- Input can enter focus after this frame's guide pass. Retire the walk/tap
	-- prompt immediately, before the first focused frame has a fitted seam.
	HudController.onMode(function(mode)
		if mode == "focus" and lastFocus == nil then
			hand.Visible = false
			chip.Visible = false
			setPreview(nil)
			setGlow(nil)
			BeamController.setMarkedBlock(nil)
			HudController.setTopReserve(0)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return FtueController
