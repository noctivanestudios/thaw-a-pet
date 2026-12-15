--!strict
-- The reveal card (GAME_SPEC R6, ICE-04): when a pet is granted (sleepy starter at the crack, any
-- other pet at the catch) the server fires BlockCracked(id, record, coins, isNew) and this card
-- shows the pet, its name, rarity (icon, word, colour), New! for a first discovery and the Coins.
-- QLT-02 hides the grade plate and Best yet! on the reveal. A personal record can still
-- show the previous and new Spark. RevealLayout uses the HUD safe frame.
-- JUI-01: the card plays the rarity's beats from Logic/RevealTiming (pop, charge, hold, burst, show,
-- out; Common 1.5 s ... Divine 3.45 s): from Rare up the pet is a dark shape while the rim pulses in
-- the rarity colour, then a flash, a ring and rays (escalating with the tier), the pet in colour and
-- the text in; from Legendary the rarity line stamps in, from Mythic the screen dims behind it. Low
-- effects (or the system's reduced motion) keeps the timing, the ring and the stamp and drops the
-- flash, rays, dim and jitter. A species caught before can be skipped (tap or click on the card, Q,
-- gamepad B): before the show it jumps to the show, in the show it closes. The first pet of a
-- species plays in full. Skipping is presentation only; the server granted the pet already.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local PetsConfig = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Variants = require(Shared.Config.Variants)
local EconomyLogic = require(Shared.Logic.EconomyLogic)
local PetBuilder = require(Shared.PetBuilder)
local PetLogic = require(Shared.Logic.PetLogic)
local Goals = require(Shared.Logic.TrailGoals)
local Profile = require(script.Parent.ProfileController)
local Kit = require(script.Parent.Parent.UI.Kit)
local PetModel = require(script.Parent.Parent.UI.PetModel)
local SpecimenSize = require(Shared.Logic.SpecimenSize)
local SparkLogic = require(Shared.Logic.SparkLogic)
local SparkView = require(Shared.Logic.SparkView)
local SparkDisplay = require(Shared.Config.SparkDisplay)
local UiText = require(Shared.Config.UiText)
local Theme = require(Shared.Theme)
local Format = require(Shared.Format)
local RevealLayout = require(Shared.Logic.RevealLayout)
local RevealTiming = require(Shared.Logic.RevealTiming)
local SparkBadge = require(script.Parent.Parent.UI.SparkBadge)
local HudController = require(script.Parent.HudController)
local SettingsController = require(script.Parent.SettingsController)

local RevealController = {}
RevealController.order = 50
RevealController.TURN_SPEED = 0.45 -- rad/s: a slow idle turn, as the Pets detail and the Bestiary

local player = Players.LocalPlayer
local gui: ScreenGui
local root: Frame
local rootScale: UIScale
local card: GuiObject? = nil
local closingUntil = 0 -- os.clock() when the last closed card has slid away (RevealController.drawn)

-- The card that plays now (JUI-01): its clock, beats and the parts the beats animate.
type Play = {
	card: GuiObject,
	home: UDim2, -- where the card rests (RevealLayout.place); shakes and skips return here
	tier: number,
	marks: RevealTiming.Marks,
	fx: RevealTiming.Fx,
	skippable: boolean,
	skipped: boolean,
	elapsed: number,
	startedAt: number, -- os.clock(), for the measured length
	color: Color3,
	stroke: UIStroke,
	viewport: ViewportFrame,
	veiledFairy: Model?,
	veiled: { GuiObject }, -- hidden until the burst (name, rarity, Coins, badges)
	radiant: boolean,
	stamp: UIScale?, -- the rarity line's stamp (Legendary and rarer)
	modelRect: RevealLayout.Rect,
	extras: { Instance }, -- outside the card (dim, rays): destroyed with it
	dim: Frame?,
	charging: { Tween }, -- the charge's tweens (a skip cancels them)
	entered: { [string]: boolean },
}

local play: Play? = nil
local waiting: { () -> () } = {}
local sliding = false

-- A catch followed by a shared award can deliver two cards during one trace.
-- Drain in grant order, only after the visible card has left the screen.
local function pump()
	if card or sliding or HudController.mode() == "focus" then
		return
	end
	local show = table.remove(waiting, 1)
	if show then
		show()
	end
end

-- The card starts closing: the dim and rays go, presses no longer reach it.
local function endPlay(p: Play)
	for _, e in p.extras do
		e:Destroy()
	end
	table.clear(p.extras)
	if play == p then
		play = nil
	end
end

-- The card is gone: its measured length for Studio checks (JUI-01-AC1), on the Reveal ScreenGui.
local function recordPlay(p: Play)
	gui:SetAttribute("LastTier", p.tier)
	gui:SetAttribute("LastSeconds", math.floor((os.clock() - p.startedAt) * 100 + 0.5) / 100)
	gui:SetAttribute("LastSkippable", p.skippable)
	gui:SetAttribute("LastSkipped", p.skipped)
end

-- Slides the card away over `seconds` and destroys it.
local function close(seconds: number?)
	local c = card
	if not c then
		return
	end
	card = nil
	HudController.holdRail("reveal", false)
	HudController.holdTouchControls("reveal", false)
	HudController.holdBoostRow("reveal", false)
	local p = play
	if p and p.card == c then
		endPlay(p)
	end
	local s = seconds or 0.18
	sliding = true
	closingUntil = os.clock() + s
	local t = TweenService:Create(c, TweenInfo.new(s), { Position = c.Position + UDim2.fromOffset(0, 20) })
	t:Play()
	task.delay(s, function()
		c:Destroy()
		sliding = false
		pump()
		-- toasts come back once the card has slid away, never under it (Studio round 4, 2026-12-05);
		-- a card opened meanwhile keeps holding them
		if card == nil then
			HudController.holdToasts("reveal", false)
		end
	end)
end

-- Low effects (Settings) or the system's reduced motion: no flash, rays, dim or jitter.
local function lowEffects(): boolean
	return SettingsController.shown("lowFx") == true or GuiService.ReducedMotionEnabled
end

local function fadeText(label: GuiObject, transparency: number, seconds: number)
	if label:IsA("TextLabel") then
		if seconds <= 0 then
			label.TextTransparency = transparency
		else
			TweenService:Create(label, TweenInfo.new(seconds), { TextTransparency = transparency }):Play()
		end
	end
	for _, d in label:GetChildren() do
		if d:IsA("UIStroke") and d.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			if seconds <= 0 then
				d.Transparency = transparency
			else
				TweenService:Create(d, TweenInfo.new(seconds), { Transparency = transparency }):Play()
			end
		end
	end
end

-- The charge (anticipation): the rim pulses twice in the rarity colour, the screen dims (Mythic+).
local function enterCharge(p: Play)
	local b = RevealTiming.beats(p.tier)
	if b.charge <= 0 then
		return
	end
	local pulse = TweenInfo.new(b.charge / 4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true)
	local rim = TweenService:Create(p.stroke, pulse, { Color = p.color })
	rim:Play()
	table.insert(p.charging, rim)
	local dim = p.dim
	if dim then
		local fade = TweenService:Create(dim, TweenInfo.new(b.charge), { BackgroundTransparency = 1 - p.fx.dim })
		fade:Play()
		table.insert(p.charging, fade)
	end
end

-- The burst: the pet in colour and the text in; with `instant` (a skip) without flash, ring or rays.
local function enterBurst(p: Play, instant: boolean)
	local b = RevealTiming.beats(p.tier)
	local c = p.card
	for _, t in p.charging do
		t:Cancel()
	end
	table.clear(p.charging)
	p.stroke.Color = p.color
	local textIn = if instant then 0 else 0.2
	for _, g in p.veiled do
		g.Visible = true
		fadeText(g, 0, textIn)
	end
	local fairy = p.veiledFairy
	if instant then
		p.viewport.ImageColor3 = Color3.new(1, 1, 1)
		if fairy then
			fairy:SetAttribute("RevealReady", true)
		end
	else
		local unveil = TweenService:Create(p.viewport, TweenInfo.new(0.15), { ImageColor3 = Color3.new(1, 1, 1) })
		if fairy then
			unveil.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and play == p and fairy.Parent then
					fairy:SetAttribute("RevealReady", true)
				end
			end)
		end
		unveil:Play()
	end
	local stamp = p.stamp
	if stamp then
		if instant then
			stamp.Scale = 1
		else
			-- The wider Great Ice row stamps from inside its own bounds.
			stamp.Scale = if p.radiant then 0.8 else 1.8
			local info = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			TweenService:Create(stamp, info, { Scale = 1 }):Play()
		end
	end
	if instant then
		return
	end
	local life = math.max(0.25, b.burst + 0.15)
	if p.fx.flash > 0 then
		-- one white flash over the card only (never a full-screen strobe)
		local flash = Instance.new("Frame")
		flash.Name = "Flash"
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = Color3.new(1, 1, 1)
		flash.BackgroundTransparency = 1 - p.fx.flash
		flash.ZIndex = 10
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(0, RevealLayout.CORNER)
		fc.Parent = flash
		flash.Parent = c
		TweenService:Create(flash, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
		task.delay(0.25, function()
			flash:Destroy()
		end)
	end
	if p.fx.ring then
		local r = p.modelRect
		local side = math.min(r.w, r.h)
		local ring = Instance.new("Frame")
		ring.Name = "Ring"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
		ring.Size = UDim2.fromOffset(side * 0.5, side * 0.5)
		ring.BackgroundTransparency = 1
		ring.ZIndex = 9
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0.5, 0)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = p.color
		rs.Thickness = 4
		rs.Parent = ring
		ring.Parent = c
		local info = TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(ring, info, { Size = UDim2.fromOffset(side * 1.3, side * 1.3) }):Play()
		TweenService:Create(rs, info, { Transparency = 1 }):Play()
		task.delay(life, function()
			ring:Destroy()
		end)
	end
	if p.fx.rays > 0 then
		-- spokes through the card's centre, behind it: only their outer ends show
		local reach = math.max(c.AbsoluteSize.X, c.AbsoluteSize.Y) / math.max(rootScale.Scale, 0.01) * 0.8
		local rays = Instance.new("Frame")
		rays.Name = "Rays"
		rays.AnchorPoint = Vector2.new(0.5, 0.5)
		rays.Position = c.Position -- the card's centre (the card may sit off the frame's centre)
		rays.Size = UDim2.fromOffset(0, 0)
		rays.BackgroundTransparency = 1
		rays.ZIndex = 2
		rays.Parent = root
		table.insert(p.extras, rays)
		local spokes = math.max(1, p.fx.rays // 2)
		for i = 1, spokes do
			local ray = Instance.new("Frame")
			ray.AnchorPoint = Vector2.new(0.5, 0.5)
			ray.Size = UDim2.fromOffset(8, reach * 2)
			ray.Rotation = (i - 1) * 180 / spokes
			ray.BackgroundColor3 = p.color
			ray.BackgroundTransparency = 0.3
			ray.BorderSizePixel = 0
			ray.ZIndex = 2
			ray.Parent = rays
			local info = TweenInfo.new(life + 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(ray, info, { BackgroundTransparency = 1, Rotation = ray.Rotation + 20 }):Play()
		end
	end
end

-- The show: the dim lifts.
local function enterShow(p: Play)
	local dim = p.dim
	if dim then
		TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	end
end

-- Runs the beats the clock has reached (each once).
local function advance(p: Play, dt: number)
	if card ~= p.card then
		return -- closing (its out beat) or replaced by a newer card
	end
	p.elapsed += dt
	local m, e = p.marks, p.elapsed
	if not p.entered.charge and e >= m.charge then
		p.entered.charge = true
		enterCharge(p)
	end
	if p.entered.charge and not p.entered.burst and e < m.hold and p.fx.shake > 0 then
		-- the card trembles harder as the charge builds
		local k = math.clamp((e - m.charge) / math.max(m.hold - m.charge, 0.01), 0, 1)
		local a = p.fx.shake * k
		p.card.Position = p.home + UDim2.fromOffset(math.random(-100, 100) / 100 * a, math.random(-100, 100) / 100 * a)
	elseif not p.entered.hold and e >= m.hold then
		p.entered.hold = true
		p.card.Position = p.home
	end
	if not p.entered.burst and e >= m.burst then
		p.entered.burst = true
		p.card.Position = p.home
		enterBurst(p, false)
	end
	if not p.entered.show and e >= m.show then
		p.entered.show = true
		enterShow(p)
	end
	if not p.entered.out and e >= m.out then
		p.entered.out = true
		if card == p.card then
			close(RevealTiming.beats(p.tier).out)
		end
	end
end

-- A tap, click, Q or gamepad B on an open card: skip when this species was caught before.
local function press()
	local p = play
	if not p or card ~= p.card or p.entered.out then
		return
	end
	local to = if p.skippable and p.elapsed >= p.marks.show
		then p.marks.out
		else RevealTiming.skip(p.tier, p.elapsed, p.skippable)
	if to <= p.elapsed then
		return
	end
	p.skipped = true
	local m = p.marks
	if not p.entered.burst then
		p.entered.charge, p.entered.hold, p.entered.burst = true, true, true
		p.card.Position = p.home
		enterBurst(p, true)
	end
	if not p.entered.show then
		p.entered.show = true
		local dim = p.dim
		if dim then
			dim.BackgroundTransparency = 1
		end
	end
	p.elapsed = to
	if to >= m.out then
		p.entered.out = true
		close(RevealTiming.beats(p.tier).out)
	end
end

-- Whether a reveal card is open (a closing card that still slides away is not).
function RevealController.isOpen(): boolean
	return card ~= nil
end

-- Whether a reveal card is still drawn: open, or sliding away after a close. What must never draw
-- under it waits for this (Studio round 4, 2026-12-05: the rare-find banner faded in behind the
-- closing card on the 667x375 phone for about 0.2 s).
function RevealController.drawn(): boolean
	return card ~= nil or os.clock() < closingUntil
end

-- FTUE also waits for grants queued during a trace and for the transition
-- between cards. The closing tween can finish a frame before pump() runs.
function RevealController.pending(): boolean
	return card ~= nil or sliding or #waiting > 0
end

-- The HUD's logical safe frame (Logic/HudLayout), so the card scales exactly like the HUD.
local function frame(): (number, number, number, boolean)
	local l = HudController.currentLayout()
	if l then
		return l.w, l.h, l.scale, l.compact
	end
	local size = gui.AbsoluteSize
	return size.X, size.Y, 1, size.Y < 500 or size.X < 600
end

local function text(
	parent: Instance,
	value: string,
	size: number,
	color: Color3,
	font: Font,
	r: RevealLayout.Rect
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(r.x, r.y)
	l.Size = UDim2.fromOffset(r.w, r.h)
	l.FontFace = font
	l.TextSize = size
	l.TextColor3 = color
	l.Text = value
	l.TextScaled = false
	l.TextWrapped = true
	local s = Instance.new("UIStroke")
	s.Color = Theme.palette.stroke
	s.Thickness = 2
	s.Parent = l
	l.Parent = parent
	return l
end

-- A pill badge in a card's top corner ("New!" right, "Best yet!" left).
local function cornerBadge(
	parent: Instance,
	caption: string,
	right: boolean,
	L: RevealLayout.Card,
	fill: Color3,
	rim: Color3
): TextLabel
	local badge = Instance.new("TextLabel")
	badge.Name = if right then "NewBadge" else "BestBadge"
	badge.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
	local inset = L.badgeInset
	badge.Position = if right then UDim2.new(1, -inset, 0, inset) else UDim2.fromOffset(inset, inset)
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.Size = UDim2.fromOffset(0, L.badgeHeight)
	badge.BackgroundColor3 = fill
	badge.FontFace = Theme.font.display
	badge.TextSize = L.badgeTextSize
	local bp = Instance.new("UIPadding")
	bp.PaddingLeft = UDim.new(0, 12)
	bp.PaddingRight = UDim.new(0, 12)
	bp.Parent = badge
	badge.TextColor3 = Theme.ICE_WHITE
	badge.Text = caption
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0.5, 0)
	bc.Parent = badge
	local bs = Instance.new("UIStroke")
	bs.Color = rim
	bs.Thickness = 2
	bs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bs.Parent = badge
	badge.Parent = parent
	return badge
end

local taught: { [string]: boolean } = {}

local function evolutionBand(
	c: GuiObject,
	r: RevealLayout.Rect,
	height: number,
	id: string,
	name: string,
	variant: string
): Frame
	local band: Frame = Kit.new("Frame", {
		Name = "EvolutionHint",
		Size = UDim2.fromOffset(r.w, height),
		Position = UDim2.fromOffset(r.x, r.y + r.h - height),
		BackgroundColor3 = Color3.fromRGB(47, 68, 107),
		BorderSizePixel = 0,
		Parent = c,
	})
	Kit.corner(band, UDim.new(0, 9))
	local silhouette: ViewportFrame = Kit.new("ViewportFrame", {
		Name = "FinalForm",
		Size = UDim2.fromOffset(height, height),
		BackgroundTransparency = 1,
		ImageColor3 = Color3.fromRGB(14, 19, 44),
		Parent = band,
	})
	local final = PetBuilder.build(id, variant, { stars = PetLogic.MAX_STAR, sparkle = false })
	final.Parent = silhouette
	local camera = Instance.new("Camera")
	camera.Parent = silhouette
	silhouette.CurrentCamera = camera
	PetModel.frame(camera, final, Vector3.new(0.7, 0.38, -1).Unit, 1)
	local left = height + 2
	local space = r.w - left - 4
	local missing = PetLogic.EVOLVE_INPUTS - 2
	local title = if space < 112 then "Evolve" else "Evolution"
	local goal = if space >= (#name + 14) * 7 then `Catch {missing} more {name}!` else `Catch {missing} more!`
	for i, copy in { `{title} 2/{PetLogic.EVOLVE_INPUTS}`, goal } do
		local line = Kit.label({
			Text = copy,
			TextScaled = true,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = if i == 1 then Theme.font.display else Theme.font.bodyBold,
			TextColor3 = if i == 1 then Color3.fromRGB(211, 190, 255) else Theme.ICE_WHITE,
			Position = UDim2.fromOffset(left, 2 + (i - 1) * (height - 4) / 2),
			Size = UDim2.fromOffset(space, (height - 4) / 2),
			Parent = band,
		})
		Kit.new("UITextSizeConstraint", { MaxTextSize = if i == 1 then 19 else 16, Parent = line })
	end
	return band
end

function RevealController.show(record: any, coins: number?, isNew: boolean?, reveal: any?)
	if type(record) ~= "table" then
		return
	end
	local sp = PetsConfig.byId[record.sp]
	if not sp then
		return
	end
	close()
	local rarity = Rarities.byId[sp.rarity] or Rarities.list[1]
	-- JUI-01: the rarity's beats and effects (Logic/RevealTiming)
	local tier = rarity.tier
	local beats = RevealTiming.beats(tier)
	local fx = RevealTiming.fx(tier, lowEffects())
	local veil = beats.charge > 0 -- the pet a dark shape and the text hidden until the burst
	local best = type(reveal) == "table" and reveal.best == true
	-- The standard grade plate and the personal record line are separate.
	local graded = SparkDisplay.SHOW_ON_REVEAL and SparkLogic.isGrade(record.sk)
	-- the card scales like the HUD (its logical safe frame), laid out by Logic/RevealLayout
	local fw, fh, scale, compact = frame()
	rootScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
	local L = RevealLayout.card(fw, fh, compact, graded)
	local hud = HudController.currentLayout()
	local placed: RevealLayout.Rect? = nil
	if hud then
		-- one gap under the top band (Coins, the boost row; audit B7), clear of the rail and the touch
		-- controls where the frame allows (Studio QA 2026-12-04: on a phone the centred card almost
		-- touched the rail); same rule as the Away card (HudLayout.popupRect). Where no clear spot
		-- exists (Galaxy A06: a 572 px card on a 706 px frame beside a two-column rail, Studio QA
		-- 2026-12-04) the rail and touch controls hide while it shows, as under a panel
		-- (HudLayout.panelCover); the card is re-laid for the frame under the band, and where it
		-- reaches the boost row's spot the row hides too. Toasts wait for the card (milestone toast).
		local clear, coversBoost
		L, placed, clear, coversBoost = RevealLayout.place(hud, graded, HudController.topBandLogical())
		HudController.holdRail("reveal", not clear)
		HudController.holdTouchControls("reveal", not clear)
		HudController.holdBoostRow("reveal", coversBoost)
		HudController.holdToasts("reveal", true)
	end
	local c = Instance.new("TextButton")
	c.Name = "RevealCard"
	c.AutoButtonColor = false
	c.Text = ""
	c.AnchorPoint = Vector2.new(0.5, 0.5)
	c.Position = UDim2.fromScale(0.5, 0.5)
	if placed then
		c.Position = UDim2.fromOffset(placed.x + L.w / 2, placed.y + L.h / 2)
	end
	c.Size = UDim2.fromOffset(L.w, L.h)
	c.BackgroundColor3 = Theme.palette.panel
	c.Selectable = false
	c.ZIndex = 3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, RevealLayout.CORNER)
	corner.Parent = c
	local stroke = Instance.new("UIStroke")
	-- a veiled card starts with a plain rim that pulses into the rarity colour in the charge
	stroke.Color = if veil then Theme.palette.stroke else rarity.color
	stroke.Thickness = 4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	stroke.Parent = c

	-- the pet in a viewport, turning slowly about its own centre (as the Pets detail and Bestiary)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Pet"
	vp.BackgroundTransparency = 1
	vp.Position = UDim2.fromOffset(L.model.x, L.model.y)
	local pair = not isNew and Goals.firstPair(record, Profile.pets, Profile.state.tradeLocked, taught)
	local hint = if pair then math.clamp(math.floor(L.model.h * 0.27), 36, 54) else 0
	local viewHeight = L.model.h - hint
	vp.Size = UDim2.fromOffset(L.model.w, viewHeight)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.Ambient = Color3.fromRGB(170, 180, 200)
	vp.ImageColor3 = if veil then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
	local world = Instance.new("WorldModel")
	world.Parent = vp
	local variant = if type(record.va) == "string" and table.find(PetBuilder.VARIANTS, record.va)
		then record.va
		else "normal"
	-- the canonical pet (ViewportFrames draw no particles, so no sparkle emitter)
	local model = PetBuilder.build(sp.id, variant, { sparkle = false })
	local veiledFairy = if veil and sp.plan == "heroine" then model else nil
	if veiledFairy then
		veiledFairy:SetAttribute("RevealReady", false)
	end
	model.Parent = world
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	-- the model turns about its box centre: frame its turning cylinder, not just today's box
	local box, extents = model:GetBoundingBox()
	local center, pivot0 = box.Position, model:GetPivot()
	-- the turning cylinder's radius is the box's half diagonal; the holder is a box of that width
	-- turned square to the view, so framing its corners frames the cylinder (an axis-aligned holder
	-- seen from the diagonal framed ~1.4x too wide: Studio QA 2026-12-04, "the pet is small")
	local reach = math.sqrt(extents.X * extents.X + extents.Z * extents.Z) / 2
	local viewDir = Vector3.new(0.7, 0.45, -0.7)
	local viewYaw = math.atan2(-viewDir.X, -viewDir.Z)
	local holder = Instance.new("Part")
	holder.Size = Vector3.new(reach * 2, extents.Y, reach * 2)
	holder.CFrame = CFrame.new(center) * CFrame.Angles(0, viewYaw, 0)
	local probe = Instance.new("Model")
	holder.Parent = probe
	probe.PrimaryPart = holder -- the bounding box takes the holder's turned orientation
	PetModel.frame(cam, probe, viewDir, L.model.w / viewHeight)
	probe:Destroy()
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = c

	local veiled: { GuiObject } = {}
	if hint > 0 then
		table.insert(veiled, evolutionBand(c, L.model, hint, sp.id, sp.name, variant))
	end
	local name = text(c, sp.name, L.nameSize, Theme.ICE_WHITE, Theme.font.display, L.name)
	table.insert(veiled, name)
	name.TextWrapped = false
	name.TextScaled = true -- a long name shrinks to the column instead of clipping
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = L.nameSize
	cap.MinTextSize = 18
	cap.Parent = name
	local rarityLine: GuiObject
	if variant == "radiant" then
		local rank, dot, look = RevealLayout.radiant(L)
		local row = Instance.new("Frame")
		row.Name = "GreatIceReward"
		row.Size = UDim2.fromOffset(L.rarity.w, L.rarity.h)
		row.Position = UDim2.fromOffset(L.rarity.x, L.rarity.y)
		row.BackgroundTransparency = 1
		row.Parent = c
		rarityLine = row
		local v = Variants.byId.radiant
		local gold = v.swatch or Theme.palette.coins
		local pearl = v.highlight or Theme.ICE_WHITE
		local swatch = Instance.new("Frame")
		swatch.Name = "RadiantSwatch"
		swatch.BackgroundColor3 = Color3.new(1, 1, 1)
		swatch.Size = UDim2.fromOffset(dot.w, dot.h)
		swatch.Position = UDim2.fromOffset(dot.x, dot.y)
		swatch.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = swatch
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(pearl, gold)
		gradient.Rotation = 65
		gradient.Parent = swatch
		swatch.Parent = row
		table.insert(veiled, swatch)
		for i, slot in { rank, look } do
			local word = if i == 1 then rarity.name else UiText.bestiary.looks.radiant
			local label =
				text(row, word, L.raritySize, if i == 1 then rarity.color else pearl, Theme.font.display, slot)
			label.TextXAlignment = if i == 1 then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
			label.TextWrapped = false
			label.TextScaled = true
			local limit = Instance.new("UITextSizeConstraint")
			limit.MinTextSize = 18
			limit.MaxTextSize = L.raritySize
			limit.Parent = label
			table.insert(veiled, label)
		end
	else
		rarityLine = text(c, rarity.name, L.raritySize, rarity.color, Theme.font.display, L.rarity)
		table.insert(veiled, rarityLine)
	end
	local stamp: UIScale? = nil
	if fx.stamp then
		-- Legendary and rarer: the rarity line stamps in about its own centre at the burst
		rarityLine.AnchorPoint = Vector2.new(0.5, 0.5)
		rarityLine.Position = UDim2.fromOffset(L.rarity.x + L.rarity.w / 2, L.rarity.y + L.rarity.h / 2)
		local s = Instance.new("UIScale")
		s.Parent = rarityLine
		stamp = s
	end
	local sparkRow = L.spark
	if graded and sparkRow then
		-- "Spark B, +7% income" on the neutral grade plate (its own line, Spark's modifier only)
		local plate = SparkBadge.new({
			name = "Spark",
			height = L.sparkHeight,
			textSize = L.sparkTextSize,
			body = true,
			parent = c,
		})
		SparkBadge.set(plate, record.sk, SparkView.line(record.sk, EconomyLogic.earnsPetIncome(sp.id)))
		plate.frame.AnchorPoint = Vector2.new(0.5, 0)
		plate.frame.Position = UDim2.fromOffset(sparkRow.x + sparkRow.w / 2, sparkRow.y)
	end
	local T = UiText.bestiary
	local promotion = type(reveal) == "table" and reveal.mastery
	if promotion and T.mastery[promotion.level] then
		local heading = string.format(T.masteryUp, sp.name, T.mastery[promotion.level])
		local detail = if promotion.level == 1
			then T.masteryStarted
			elseif promotion.remaining then string.format(
				T.masteryAdvanced,
				promotion.remaining,
				T.mastery[promotion.level + 1]
			)
			else T.masteryCompleted
		HudController.reward(heading .. "\n" .. detail, "Album")
	end
	local coinsText = if coins and coins > 0 then `+{Format.short(coins)} Coins` else ""
	local specimen: string? = nil
	if isNew then
		table.insert(veiled, cornerBadge(c, "New!", true, L, Theme.palette.good, Theme.palette.stroke))
	elseif type(reveal) == "table" and reveal.personal then
		local r = reveal.personal
		local caption = if r.kind == "spark"
			then string.format(T.recordSparkUp, SparkLogic.letter(r.before), SparkLogic.letter(r.after))
			elseif r.kind == "largest" then T.recordLargest
			else T.recordSmallest
		if r.kind == "largest" or r.kind == "smallest" then
			-- Keep the specimen band separate from the record relative to previous catches.
			specimen = string.format(T.recordSpecimen, SpecimenSize.label(r.after))
		end
		local badge = cornerBadge(c, caption, true, L, Theme.palette.good, Theme.palette.stroke)
		badge.Name = "PersonalRecord"
		badge.TextColor3 = Theme.palette.stroke
		table.insert(veiled, badge)
	end
	local function footer(value: string, color: Color3, rect: RevealLayout.Rect)
		local label = text(c, value, L.coinsSize, color, Theme.font.bodyBold, rect)
		label.TextWrapped = false
		label.TextScaled = true
		local limit = cap:Clone()
		limit.MaxTextSize = L.coinsSize
		limit.Parent = label
		table.insert(veiled, label)
		return label
	end
	local coinsRect = L.coins
	if specimen then
		local sizeRect = table.clone(L.coins)
		if coinsText ~= "" then
			sizeRect.w = math.floor((L.coins.w - L.gap) / 2)
			coinsRect = table.clone(sizeRect)
			coinsRect.x += sizeRect.w + L.gap
		end
		footer(specimen, Theme.palette.frost, sizeRect).Name = "SpecimenSize"
	end
	if coinsText ~= "" then
		footer(coinsText, Theme.palette.coins, coinsRect)
	end
	if best and graded then
		cornerBadge(c, UiText.spark.bestYet, false, L, SparkDisplay.colors.fill, SparkDisplay.colors.rim.bright)
	end
	if veil then
		for _, g in veiled do
			g.Visible = false
			fadeText(g, 1, 0)
		end
	end
	-- Mythic and rarer: the screen dims behind the card in the charge (not with Low effects)
	local dim: Frame? = nil
	if fx.dim > 0 then
		local d = Instance.new("Frame")
		d.Name = "Dim"
		d.Size = UDim2.fromScale(1, 1)
		d.BackgroundColor3 = Color3.new(0, 0, 0)
		d.BackgroundTransparency = 1
		d.BorderSizePixel = 0
		d.ZIndex = 1
		d.Active = false
		d.Parent = root
		dim = d
	end
	local marks = RevealTiming.marks(tier)
	if hint > 0 then
		marks.out += 1
		marks.total += 1
	end
	local p: Play = {
		card = c,
		home = c.Position,
		tier = tier,
		marks = marks,
		fx = fx,
		skippable = RevealTiming.skippable(isNew == true),
		skipped = false,
		elapsed = 0,
		startedAt = os.clock(),
		color = rarity.color,
		stroke = stroke,
		viewport = vp,
		veiledFairy = veiledFairy,
		veiled = if veil then veiled else {},
		stamp = stamp,
		radiant = variant == "radiant",
		modelRect = { x = L.model.x, y = L.model.y, w = L.model.w, h = viewHeight },
		extras = if dim then { dim } else {},
		dim = dim,
		charging = {},
		entered = {},
	}
	if not veil then
		-- nothing to unveil: the burst only adds its effects
		p.stamp = nil
	end
	local yaw = 0
	local spin = RunService.RenderStepped:Connect(function(dt: number)
		-- Pause an existing discovery during a new thaw, including its measured clock.
		if not gui.Enabled then
			p.startedAt += dt
			return
		end
		-- rev 123: the pet stands still until the card has fully appeared, then eases into its turn
		local turn = RevealTiming.turnFactor(tier, p.elapsed)
		if model.Parent and turn > 0 then
			yaw = (yaw + dt * RevealController.TURN_SPEED * turn) % (2 * math.pi)
			model:PivotTo(CFrame.new(center) * CFrame.Angles(0, yaw, 0) * CFrame.new(-center) * pivot0)
		end
		advance(p, dt)
	end)
	c.Destroying:Connect(function()
		spin:Disconnect()
		endPlay(p)
		recordPlay(p)
	end)
	local pop = Instance.new("UIScale")
	pop.Scale = 0.6
	pop.Parent = c
	c.Parent = root
	local popInfo = TweenInfo.new(beats.pop, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(pop, popInfo, { Scale = 1 }):Play()
	c.Activated:Connect(press)
	card = c
	play = p
end

function RevealController.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "Reveal"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	-- children draw over their parent (the card's model and text over its plate); with Global the
	-- card's ZIndex 3 hid its ZIndex 1 content (Studio QA 2026-12-04: a blank card)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- the HUD's safe frame (HudController)
	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	rootScale = Instance.new("UIScale")
	rootScale.Parent = root
	gui.Parent = player:WaitForChild("PlayerGui")
end

function RevealController.start(_snapshot: { [string]: any })
	-- An earlier runner can enter the net during another thaw. Never cover the
	-- trace with its card. Empty crack notifications must not clear the pending catch.
	HudController.onMode(function()
		gui.Enabled = HudController.mode() ~= "focus"
		if gui.Enabled then
			pump()
		end
	end)
	Net.event("BlockCracked").OnClientEvent:Connect(function(_id, record, coins, isNew, reveal)
		if type(record) ~= "table" or not PetsConfig.byId[record.sp] then
			return
		end
		table.insert(waiting, function()
			RevealController.show(record, if type(coins) == "number" then coins else nil, isNew == true, reveal)
		end)
		pump()
	end)
	-- keyboard Q and gamepad B skip too (a tap or click on the card is its Activated); while the card
	-- is up the press is the card's only, so it never also leaves focus mode or closes a panel
	HudController.claimExit(function(): boolean
		if card == nil or not gui.Enabled then
			return false
		end
		press()
		return true
	end)
end

return RevealController
