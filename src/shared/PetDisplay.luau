--!strict
-- The shared entry point that draws a pet's variant presentation (CNT-02, GAME_SPEC §3 Variants) in
-- every view: the ice block, the runner, the follower, the exhibit, the Pets cards and detail, the
-- Bestiary preview and the trade preview (TRD-01 not built yet: `tradePreview`). Logic/PetLook says
-- what a view shows (scale, palette or ice tint, sparkle, star badge); this module builds it, so the
-- five AC1 views cannot drift apart.
--
-- * `model`: the PetBuilder model at the view's scale with the variant palette (or the ice tint);
--   world views get the variant sparkle (tagged TAG_SPARKLE: Controllers/PetFxController enables the
--   nearest Variants.FX.sparkleMax and none with Low effects).
-- * `viewport`: a ViewportFrame framed to the model. A ViewportFrame renders no particles, so the
--   sparkle is a UI twinkle, and it does not render GuiObjects nested in it (Roblox docs: "Nested
--   GuiObjects aren't supported"; Studio 2026-12-05 showed the trade badge inside the viewport as an
--   empty gold plate), so the twinkle and the star badge go beside it, over it, in the box it fills:
--   `twinkleBeside` (Pets cards, Pets detail, Bestiary preview) and `dress` (twinkle + badge, the trade
--   preview `tradePreview`). `uiSparkle` refuses a ViewportFrame parent (integration pass 3: the
--   cards and both previews drew their twinkle inside, where it never showed).
-- * Star badge, drawn and never a glyph (Ui.spec lint): `starBadge`, a UI plate for the Pets panel and
--   the trade preview. Never in the world: spec rev 87 (owner 2026-12-05: no evolution number next to a
--   pet's name in the world) removed the badge billboard over followers and the one on exhibit
--   pedestals.
-- Instances only (Theme, PetBuilder, Instance tags); one Heartbeat loop animates the UI twinkles on
-- clients, still with Low effects (`setLow`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Pets = require(Shared.Config.Pets)
local Variants = require(Shared.Config.Variants)
local PetLook = require(Shared.Logic.PetLook)
local PetBuilder = require(Shared.PetBuilder)
local Theme = require(Shared.Theme)

local PetDisplay = {}

PetDisplay.TAG_SPARKLE = "PetSparkle"
PetDisplay.TAG_AURORA = "PetAurora"
-- UI twinkle (ViewportFrames): marks per pet, cycle, the share of the art's shorter side a mark spans
PetDisplay.TWINKLES =
	{ Vector2.new(0.2, 0.28), Vector2.new(0.78, 0.2), Vector2.new(0.72, 0.74), Vector2.new(0.26, 0.7) }
PetDisplay.TWINKLE_PERIOD = 1.6
PetDisplay.TWINKLE_SIZE = 0.12
PetDisplay.TWINKLE_HZ = 20
PetDisplay.TWINKLE_MAX = 16 -- overlays animated at once (the rest hold still)

type Look = PetLook.Look

export type BuildOptions = {
	cframe: CFrame?,
	name: string?,
	parent: Instance?,
	castShadow: boolean?,
}

export type StarBadge = { frame: Frame, icon: Frame, count: TextLabel, height: number }

-- The star of every star badge (G2 judge 2026-12-10: the old eight-point star, two rounded squares, read
-- as a dark cog or blob at badge size): a four-point star with concave sides, a filled square in `color`
-- whose corners are cut away by four discs in `bg` (the colour behind it), so four sharp points stand at
-- the middle of each edge. The box clips the discs; it should be square. Returns the filled piece (the
-- caller recolours it; the cuts keep `bg`).
PetDisplay.STAR_CUT = 0.9 -- each disc's diameter in box sides (1: needle tips; less: firmer points)
function PetDisplay.drawStar(box: GuiObject, color: Color3, bg: Color3): Frame
	box.ClipsDescendants = true
	local fill = Instance.new("Frame")
	fill.Name = "StarFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color
	fill.ZIndex = box.ZIndex
	fill.Parent = box
	for i, at in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local cut = Instance.new("Frame")
		cut.Name = `StarCut{i}`
		cut.AnchorPoint = Vector2.new(0.5, 0.5)
		cut.Position = UDim2.fromScale(at.X, at.Y)
		cut.Size = UDim2.fromScale(PetDisplay.STAR_CUT, PetDisplay.STAR_CUT)
		cut.BorderSizePixel = 0
		cut.BackgroundColor3 = bg
		cut.ZIndex = box.ZIndex + 1
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = cut
		cut.Parent = box
	end
	return fill
end

-- Models ---------------------------------------------------------------------------------------------

-- One glint channel per model. Normal coats start with a small, sparse glint at
-- two stars. Special coats keep their own hue and rate, with larger glints at
-- each stage. UI previews and world particles share the same progression.
local function glint(look: Look): (Color3?, number)
	local s = look.sparkle
	if look.tint or look.stars < 2 then
		return if s then s.color else nil, 1
	end
	local step = look.stars - 1
	if s then
		return s.color, 1 + step * 0.12
	end
	local accent = Color3.fromHex(Pets.byId[look.sp].c[3])
	return accent:Lerp(Color3.new(1, 1, 1), 0.24), 0.56 + step * 0.19
end

function PetDisplay.sparkle(body: BasePart, look: Look): ParticleEmitter?
	local color, size = glint(look)
	if not color then
		return nil
	end
	local s = look.sparkle
	local e = if s
		then PetBuilder.sparkle(body, look.variant, size * s.size / Variants.SPARKLE_SIZE)
		else PetBuilder.evolutionSparkle(
			body,
			color,
			look.stars,
			size * look.scale * PetBuilder.speciesScale(look.sp)
		)
	if e and look.world then
		e:AddTag(PetDisplay.TAG_SPARKLE)
	end
	return e
end

-- Both ribbons ride the upper wedges' outer edges. The two trails are
-- budgeted as a pair on the torso, independently of any variant sparkle.
local function auroraWings(model: Model, body: BasePart)
	for _, name in { "FairyWing", "FairyWing2" } do
		local wing = model:FindFirstChild(name)
		if not wing or not wing:IsA("BasePart") then
			continue
		end
		local tip = Instance.new("Attachment")
		tip.Name = "AuroraTip"
		tip.Position = Vector3.new(0, 0.49 * wing.Size.Y, 0.5 * wing.Size.Z)
		tip.Parent = wing
		local edge = Instance.new("Attachment")
		edge.Name = "AuroraEdge"
		edge.Position = Vector3.new(0, 0.33 * wing.Size.Y, 0.5 * wing.Size.Z)
		edge.Parent = wing
		local ribbon = Instance.new("Trail")
		ribbon.Name = "Aurora" .. name
		ribbon.Enabled = false
		ribbon.Attachment0 = tip
		ribbon.Attachment1 = edge
		ribbon.FaceCamera = true
		ribbon.Color = ColorSequence.new(Color3.fromRGB(112, 255, 208), Color3.fromRGB(182, 129, 255))
		ribbon.Transparency = NumberSequence.new(0.18, 1)
		ribbon.WidthScale = NumberSequence.new(1, 0)
		ribbon.LightEmission = 0.5
		ribbon.LightInfluence = 0
		ribbon.MinLength = 0.02
		ribbon.MaxLength = math.clamp(wing.Size.Y * 0.8, 0.4, 3)
		ribbon.Lifetime = 0.16
		ribbon.Parent = body
	end
	body:AddTag(PetDisplay.TAG_AURORA)
end

-- The model of a look: PetBuilder at `look.scale`, the palette (or the ice tint), inert, pivot at
-- `opts.cframe`; world views get the sparkle. Attributes: LookView, Stars, Variant (PetBuilder's).
function PetDisplay.model(look: Look, opts: BuildOptions?): Model
	local o: BuildOptions = opts or {}
	-- The variant chooses inlay geometry even under the flat ice tint.
	local m = PetBuilder.build(look.sp, look.variant, {
		scale = look.scale,
		stars = look.stars,
		fitExhibit = look.view == "exhibit",
		cframe = o.cframe,
		name = o.name,
		tint = look.tint,
		sparkle = false,
		castShadow = o.castShadow,
	})
	if look.world then
		local body = m.PrimaryPart
		if body then
			PetDisplay.sparkle(body, look)
			if look.sp == "aurora_princess" and not look.tint and look.view ~= "ice" then
				auroraWings(m, body)
			end
		end
	end
	m:SetAttribute("LookView", look.view)
	m:SetAttribute("Stars", look.stars)
	m:SetAttribute("Variant", look.variant)
	if o.parent then
		m.Parent = o.parent
	end
	return m
end

-- Places `cam` on the line `dir` from the model so every corner of its box fits the view (aspect =
-- width / height), with a small margin (the Pets cards' tight fit; UI/PetModel.frame calls this).
function PetDisplay.frame(cam: Camera, m: Model, dir: Vector3, aspect: number, focus: Vector3?)
	local box, extents = m:GetBoundingBox()
	local at = focus or box.Position
	local d = dir.Unit
	local look = CFrame.lookAt(at + d, at)
	local right, up = look.RightVector, look.UpVector
	local tanV = math.tan(math.rad(cam.FieldOfView / 2))
	local tanH = tanV * math.max(aspect, 0.1)
	local need = 0
	local h = extents / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local o = (box * CFrame.new(h.X * sx, h.Y * sy, h.Z * sz)).Position - at
				local depth = o:Dot(d)
				need = math.max(need, depth + math.abs(o:Dot(up)) / tanV, depth + math.abs(o:Dot(right)) / tanH)
			end
		end
	end
	cam.CFrame = CFrame.lookAt(at + d * need * 1.08, at)
end

-- UI twinkle -------------------------------------------------------------------------------------------

-- live overlays and their marks (an overlay whose pet view was destroyed drops out: Parent nil)
local twinkles: { [Frame]: { Frame } } = {}
local loop: RBXScriptConnection? = nil
local low = false
local since = 0

local function markScale(t: number, phase: number): number
	local x = ((t / PetDisplay.TWINKLE_PERIOD) + phase) % 1
	-- swell and fade over the first 60 % of the cycle, rest
	if x > 0.6 then
		return 0
	end
	return math.sin(x / 0.6 * math.pi)
end

local function stepTwinkles(dt: number)
	since += dt
	if since < 1 / PetDisplay.TWINKLE_HZ then
		return
	end
	since = 0
	local t = os.clock()
	local n = 0
	for overlay, marks in twinkles do
		if not overlay.Parent then
			twinkles[overlay] = nil
			continue
		end
		n += 1
		local moving = not low and n <= PetDisplay.TWINKLE_MAX and overlay.AbsoluteSize.X > 0
		for i, mark in marks do
			local k = if moving then markScale(t, (i - 1) / #marks) else 0.6
			local scale = mark:FindFirstChildOfClass("UIScale")
			if scale then
				scale.Scale = k
			end
		end
	end
	if next(twinkles) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- Low effects: the twinkles hold still (shown at a fixed size).
function PetDisplay.setLow(value: boolean)
	low = value
end

-- A twinkle filling `parent` (the box a pet's ViewportFrame fills, never the ViewportFrame itself: it
-- draws no nested GuiObjects): thin four-point marks in the sparkle colour that swell and fade in
-- turn, at `z` (default parent.ZIndex + 1). nil for a look without a sparkle.
function PetDisplay.uiSparkle(parent: GuiObject, look: Look, z: number?): Frame?
	if parent:IsA("ViewportFrame") then
		error("PetDisplay.uiSparkle: a ViewportFrame draws no nested UI; use twinkleBeside", 2)
	end
	local color, sizeFactor = glint(look)
	if not color then
		return nil
	end
	local overlay = Instance.new("Frame")
	overlay.Name = "Sparkle"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundTransparency = 1
	overlay.Active = false
	overlay.ZIndex = z or parent.ZIndex + 1
	local marks: { Frame } = {}
	for i, at in PetDisplay.TWINKLES do
		local mark = Instance.new("Frame")
		mark.Name = `Twinkle{i}`
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Position = UDim2.fromScale(at.X, at.Y)
		local side = PetDisplay.TWINKLE_SIZE * sizeFactor
		mark.Size = UDim2.fromScale(side, side)
		mark.BackgroundTransparency = 1
		mark.ZIndex = overlay.ZIndex
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = 1
		ratio.Parent = mark
		local scale = Instance.new("UIScale")
		scale.Scale = 0.6
		scale.Parent = mark
		-- a thin cross: one tall and one wide bar (never the Spark diamond)
		for _, size in { UDim2.fromScale(0.18, 1), UDim2.fromScale(1, 0.18) } do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = size
			bar.BorderSizePixel = 0
			bar.BackgroundColor3 = color
			bar.ZIndex = overlay.ZIndex
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = bar
			bar.Parent = mark
		end
		mark.Parent = overlay
		table.insert(marks, mark)
	end
	overlay.Parent = parent
	twinkles[overlay] = marks
	if not loop and RunService:IsClient() then
		loop = RunService.Heartbeat:Connect(stepTwinkles)
	end
	return overlay
end

-- Star badge --------------------------------------------------------------------------------------------

-- A UI star plate `height` px tall: gold, the drawn star and the count (display font). Hidden while
-- the look has no badge (★1); `setStars` updates it.
function PetDisplay.starBadge(parent: Instance, height: number, textSize: number?, name: string?): StarBadge
	local S = Variants.STAR
	local frame = Instance.new("Frame")
	frame.Name = name or "Stars"
	frame.BackgroundColor3 = S.plate
	frame.BorderSizePixel = 0
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = S.ink
	stroke.Thickness = 1.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	local iconSide = PetLook.starIcon(height)
	local icon = Instance.new("Frame")
	icon.Name = "Star"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, S.pad, 0.5, 0)
	icon.Size = UDim2.fromOffset(iconSide, iconSide)
	icon.BackgroundTransparency = 1
	icon.Parent = frame
	PetDisplay.drawStar(icon, S.ink, S.plate)
	local size = textSize or Theme.size.textMin
	local count = Instance.new("TextLabel")
	count.Name = "Count"
	count.BackgroundTransparency = 1
	count.Position = UDim2.fromOffset(S.pad + iconSide + S.gap, 0)
	count.Size = UDim2.new(1, -(S.pad + iconSide + S.gap), 1, 0)
	count.FontFace = Theme.font.display
	count.TextSize = size
	count.TextColor3 = S.ink
	count.TextXAlignment = Enum.TextXAlignment.Left
	count.Text = ""
	count.Parent = frame
	frame.Size = UDim2.fromOffset(PetLook.starWidth(height, math.ceil(size * 0.6)), height)
	local badge: StarBadge = { frame = frame, icon = icon, count = count, height = height }
	PetDisplay.setBadgeZ(badge, frame.ZIndex)
	frame.Parent = parent
	return badge
end

-- Puts the plate at `z`, its star and count above it and the star's corner cuts above the star, so
-- they draw in that order under either ZIndexBehavior (Sibling draws children over their parent anyway;
-- Global needs the numbers).
function PetDisplay.setBadgeZ(badge: StarBadge, z: number)
	badge.frame.ZIndex = z
	badge.icon.ZIndex = z + 1
	for _, piece in badge.icon:GetChildren() do
		if piece:IsA("GuiObject") then
			piece.ZIndex = if piece.Name == "StarFill" then z + 1 else z + 2
		end
	end
	badge.count.ZIndex = z + 1
end

-- Shows the badge for `stars` (hidden below ★2); returns its width in px (0 when hidden).
function PetDisplay.setStars(badge: StarBadge, stars: any): number
	local n = PetLook.badge(stars)
	badge.frame.Visible = n > 0
	if n == 0 then
		return 0
	end
	badge.count.Text = tostring(n)
	return badge.frame.Size.X.Offset
end

-- Viewports ------------------------------------------------------------------------------------------

export type ViewportOptions = {
	dir: Vector3?, -- camera direction from the pet (default: front three-quarter, a little above)
	fov: number?,
}

-- A ViewportFrame showing a look's model framed to fit (`aspect` = width / height); nothing else goes
-- inside it. Size and parent are the caller's; the twinkle is `twinkleBeside` (or `dress`).
function PetDisplay.viewport(look: Look, aspect: number?, opts: ViewportOptions?): ViewportFrame
	local o: ViewportOptions = opts or {}
	local m = PetDisplay.model(look)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Pet"
	vp.BackgroundTransparency = 1
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	vp.Ambient = Color3.fromRGB(170, 180, 200)
	local cam = Instance.new("Camera")
	cam.FieldOfView = o.fov or 40
	PetDisplay.frame(cam, m, o.dir or Vector3.new(0.65, 0.45, -1), aspect or 1)
	cam.Parent = vp
	vp.CurrentCamera = cam
	m.Parent = vp
	return vp
end

-- The twinkle of the pet in `vp`, drawn beside the viewport in `holder` (the box `vp` fills), over it.
-- nil for a look without a sparkle. The caller destroys it with the viewport.
function PetDisplay.twinkleBeside(holder: GuiObject, vp: GuiObject, look: Look): Frame?
	return PetDisplay.uiSparkle(holder, look, vp.ZIndex + 1)
end

-- The UI marks of a pet view drawn beside its viewport `vp` in `holder` (the same box), above it: the
-- twinkle and, from ★2, the star badge at the top left. Nothing goes inside the ViewportFrame.
-- Returns the badge (nil below ★2).
function PetDisplay.dress(holder: GuiObject, vp: GuiObject, look: Look, badgeHeight: number?): StarBadge?
	PetDisplay.twinkleBeside(holder, vp, look)
	if look.badge <= 0 then
		return nil
	end
	local b = PetDisplay.starBadge(holder, badgeHeight or 24)
	b.frame.Position = UDim2.fromOffset(4, 4)
	PetDisplay.setBadgeZ(b, vp.ZIndex + 2)
	PetDisplay.setStars(b, look.stars)
	return b
end

-- The trade preview (TRD-01): a pet record { sp, sz, va, stars } as the trade window shows it, with
-- the same scale, palette, sparkle and star badge as every other view: a holder Frame "TradePet"
-- (the caller sizes and parents it) with the viewport "Pet" filling it and the twinkle and star badge
-- beside the viewport, above it (`dress`). nil for an unknown species.
function PetDisplay.tradePreview(rec: PetLook.Record, aspect: number?): Frame?
	local look = PetLook.describe(rec, "trade")
	if not look then
		return nil
	end
	local holder = Instance.new("Frame")
	holder.Name = "TradePet"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	local vp = PetDisplay.viewport(look, aspect)
	vp.Size = UDim2.fromScale(1, 1)
	vp.Parent = holder
	PetDisplay.dress(holder, vp, look)
	return holder
end

return PetDisplay
