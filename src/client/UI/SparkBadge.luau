--!strict
-- The Spark grade plate (QLT-02; GAME_SPEC §8 Spark, R26): the one look every view uses (block chip,
-- reveal card, Pets cards and detail chip, Bestiary rows). A neutral plate (Config/SparkDisplay: a
-- dark slate fill, never a rarity colour, never a star) with ice-white text and, from C up, a diamond
-- mark drawn from a frame: F-C- plain, C-B a small mark, A and S a bright mark on a soft halo and a thicker
-- rim, S+ a bigger mark, the thickest rim, a diagonal sheen on the fill and a white-frost gradient
-- sweeping over the rim and the mark (Config/SparkDisplay: each tier steps up in cues a still shows). One Heartbeat loop moves every live S+
-- gradient; with Low effects they stand still (setLow).
-- Text is measured with TextService:GetTextSize, so the plate is exactly as wide as its contents
-- (Logic/SparkView.plateWidth); the caller places it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkView = require(ReplicatedStorage.Shared.Logic.SparkView)
local Theme = require(ReplicatedStorage.Shared.Theme)

local SparkBadge = {}

export type Badge = {
	frame: Frame,
	label: TextLabel,
	mark: Frame,
	halo: Frame, -- the bright tiers' soft diamond behind the mark (G2 judge 2026-12-10)
	sheen: Frame, -- S+: the static diagonal sheen over the fill (under the halo, mark and text)
	fillGradient: UIGradient,
	rim: UIStroke,
	rimGradient: UIGradient,
	markGradient: UIGradient,
	height: number,
	textSize: number,
	font: Enum.Font,
	width: number, -- after `set`
	contentW: number, -- the mark, its gap and the text (after `set`)
	markPx: number, -- the mark's span (after `set`; 0: none)
}

export type Props = {
	name: string?,
	height: number,
	textSize: number,
	body: boolean?, -- the 18 px body font (Pets chips, measured by CollectionLayout); else the display font
	parent: Instance?,
	zIndex: number?,
}

local SWEEP_SECONDS = 1.6 -- one pass of the S+ sweep
local live: { [UIGradient]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local loop: RBXScriptConnection? = nil
local low = false

local function sweepColors(): ColorSequence
	local c = SparkDisplay.colors.shimmer
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, c[1]),
		ColorSequenceKeypoint.new(0.5, c[2]),
		ColorSequenceKeypoint.new(1, c[3]),
	})
end

local function step()
	local offset = ((os.clock() / SWEEP_SECONDS) % 2) - 1
	local any = false
	for g in live do
		if g.Parent == nil or not g.Enabled then
			live[g] = nil
		else
			any = true
			g.Offset = Vector2.new(offset, 0)
		end
	end
	if not any and loop then
		loop:Disconnect()
		loop = nil
	end
end

-- The sweep runs only while some S+ gradient is live and Low effects is off.
local function ensureLoop()
	if not loop and not low and next(live) ~= nil then
		loop = RunService.Heartbeat:Connect(step)
	end
end

local function shimmer(g: UIGradient, on: boolean)
	g.Enabled = on
	g.Offset = Vector2.zero
	if on then
		live[g] = true
		ensureLoop()
	else
		live[g] = nil
	end
end

-- Low effects: the S+ sweep stands still (the plate keeps its gradient colours) and the loop stops.
function SparkBadge.setLow(on: boolean)
	low = on
	if on then
		if loop then
			loop:Disconnect()
			loop = nil
		end
		for g in live do
			g.Offset = Vector2.zero
		end
	else
		ensureLoop()
	end
end

function SparkBadge.new(props: Props): Badge
	local z = props.zIndex or 1
	local frame = Instance.new("Frame")
	frame.Name = props.name or "Spark"
	frame.BackgroundColor3 = SparkDisplay.colors.fill
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(props.height, props.height)
	frame.ZIndex = z
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = frame
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	rim.Thickness = 2
	rim.Color = SparkDisplay.colors.rim.plain
	rim.Parent = frame
	local rimGradient = Instance.new("UIGradient")
	rimGradient.Color = sweepColors()
	rimGradient.Enabled = false
	rimGradient.Parent = rim
	-- S+: the fill's diagonal sheen, its own white frame under a gradient (a gradient on the plate itself
	-- could tint its rim too), the plate's shape, drawn over the fill and under the halo, mark and text
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BorderSizePixel = 0
	sheen.ZIndex = z
	sheen.Visible = false
	local sheenCorner = Instance.new("UICorner")
	sheenCorner.CornerRadius = corner.CornerRadius
	sheenCorner.Parent = sheen
	local fillGradient = Instance.new("UIGradient")
	fillGradient.Rotation = 35
	fillGradient.Parent = sheen
	sheen.Parent = frame
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Rotation = 45
	halo.BorderSizePixel = 0
	halo.BackgroundColor3 = SparkDisplay.colors.halo
	halo.BackgroundTransparency = SparkDisplay.HALO_ALPHA
	halo.ZIndex = z + 1
	halo.Visible = false
	halo.Parent = frame
	local mark = Instance.new("Frame")
	mark.Name = "Mark"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Rotation = 45 -- a diamond (never a star: ★ is evolution)
	mark.BorderSizePixel = 0
	mark.ZIndex = z + 2
	mark.Visible = false
	mark.Parent = frame
	local markGradient = Instance.new("UIGradient")
	markGradient.Color = sweepColors()
	markGradient.Enabled = false
	markGradient.Parent = mark
	local label = Instance.new("TextLabel")
	label.Name = "Grade"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, SparkDisplay.PAD, 0.5, 0)
	label.Size = UDim2.fromScale(0, 1)
	label.FontFace = if props.body then Theme.font.bodyBold else Theme.font.display
	label.TextSize = props.textSize
	label.TextColor3 = SparkDisplay.colors.text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.ZIndex = z + 2
	label.Text = ""
	label.Parent = frame
	frame.ClipsDescendants = true -- a plate placed narrower than its text never spills (fit)
	if props.parent then
		frame.Parent = props.parent
	end
	return {
		frame = frame,
		label = label,
		mark = mark,
		halo = halo,
		sheen = sheen,
		fillGradient = fillGradient,
		rim = rim,
		rimGradient = rimGradient,
		markGradient = markGradient,
		height = props.height,
		textSize = props.textSize,
		font = if props.body then Enum.Font.BuilderSansBold else Enum.Font.FredokaOne,
		width = props.height,
		contentW = 0,
		markPx = 0,
	}
end

-- Places the mark and the text of a set plate in `left` px from its left edge, the text `textW` wide.
local function arrange(b: Badge, left: number, textW: number)
	if b.markPx > 0 then
		b.mark.Position = UDim2.new(0, left + b.markPx / 2, 0.5, 0)
		b.halo.Position = b.mark.Position
	end
	local extra = if b.markPx > 0 then b.markPx + SparkDisplay.MARK_GAP else 0
	b.label.Position = UDim2.new(0, left + extra, 0.5, 0)
	b.label.Size = UDim2.new(0, math.max(0, textW), 1, 0)
end

-- The width of a plate showing `text` (default: the grade's letter) for grade `sk`.
function SparkBadge.measure(b: Badge, sk: any, text: string?): number
	local shown = text or SparkView.letter(sk) or ""
	local size = TextService:GetTextSize(shown, b.textSize, b.font, Vector2.new(1e5, 1e5))
	return SparkView.plateWidth(sk, size.X, b.height)
end

-- Shows grade `sk` with `text` (default: the letter); hides the plate without a grade. Returns the
-- plate's width (0 when hidden).
function SparkBadge.set(b: Badge, sk: any, text: string?): number
	if not SparkLogic.isGrade(sk) then
		b.frame.Visible = false
		shimmer(b.rimGradient, false)
		shimmer(b.markGradient, false)
		b.width = 0
		return 0
	end
	local style = SparkView.style(sk)
	local shown = text or SparkView.letter(sk) or ""
	local size = TextService:GetTextSize(shown, b.textSize, b.font, Vector2.new(1e5, 1e5))
	local markPx = SparkView.markSize(sk, b.height)
	local extra = SparkView.markExtra(sk, b.height)
	local width = SparkView.plateWidth(sk, size.X, b.height)
	b.rim.Color = style.rim
	b.rim.Thickness = style.rimThickness
	b.mark.Visible = markPx > 0
	if markPx > 0 then
		-- a rotated square spans its diagonal: draw it at 1/sqrt(2) so the diamond fits markPx
		local side = math.max(4, math.floor(markPx / math.sqrt(2) + 0.5))
		b.mark.Size = UDim2.fromOffset(side, side)
		b.mark.BackgroundColor3 = style.mark or SparkDisplay.colors.text
	end
	-- the bright tiers' halo behind the mark, and S+'s sheen on the fill (G2 judge 2026-12-10)
	local haloPx = math.floor(b.height * style.haloShare + 0.5)
	b.halo.Visible = markPx > 0 and haloPx > 0
	if b.halo.Visible then
		local side = math.max(4, math.floor(haloPx / math.sqrt(2) + 0.5))
		b.halo.Size = UDim2.fromOffset(side, side)
	end
	local fill2 = style.fill2
	b.frame.BackgroundColor3 = style.fill
	b.sheen.Visible = fill2 ~= nil
	if fill2 then
		b.fillGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, style.fill),
			ColorSequenceKeypoint.new(0.5, fill2),
			ColorSequenceKeypoint.new(1, style.fill),
		})
	end
	shimmer(b.rimGradient, style.shimmer)
	shimmer(b.markGradient, style.shimmer)
	b.label.Text = shown
	b.markPx = markPx
	b.contentW = extra + math.ceil(size.X) + 1
	arrange(b, SparkDisplay.PAD, math.ceil(size.X) + 1)
	b.frame.Size = UDim2.fromOffset(width, b.height)
	b.frame.Visible = true
	b.width = width
	return width
end

-- A layout gave a set plate `width` px (e.g. the Pets detail chips, padded by CollectionLayout):
-- the contents stay centred, and the text is cut short rather than spill when it is too narrow.
function SparkBadge.fit(b: Badge, width: number)
	if not b.frame.Visible then
		return
	end
	b.frame.Size = UDim2.fromOffset(width, b.height)
	local left = math.max(2, math.floor((width - b.contentW) / 2))
	local textW = b.contentW - (if b.markPx > 0 then b.markPx + SparkDisplay.MARK_GAP else 0)
	arrange(b, left, math.min(textW, width - left - 2 - (b.contentW - textW)))
end

-- A plate for a world tag (a BillboardGui sized in studs, so it shrinks with distance like the pet):
-- every size in scale, the letter TextScaled. The caller sizes and places the frame (aspect
-- SparkDisplay.WORLD_ASPECT). nil without a grade.
function SparkBadge.world(parent: Instance, sk: any, zIndex: number?): Frame?
	if not SparkLogic.isGrade(sk) then
		return nil
	end
	local style = SparkView.style(sk)
	local z = zIndex or 1
	local frame = Instance.new("Frame")
	frame.Name = "Spark"
	frame.BackgroundColor3 = style.fill
	frame.BorderSizePixel = 0
	frame.ZIndex = z
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = frame
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	rim.Thickness = style.rimThickness
	rim.Color = style.rim
	rim.Parent = frame
	local textX = 0.08
	if style.markShare > 0 then
		local side = style.markShare / math.sqrt(2) -- a rotated square spans its diagonal
		local mark = Instance.new("Frame")
		mark.Name = "Mark"
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = 45
		mark.BorderSizePixel = 0
		mark.BackgroundColor3 = style.mark or style.text
		mark.Size = UDim2.fromScale(side, side)
		mark.SizeConstraint = Enum.SizeConstraint.RelativeYY
		-- the mark's centre half a mark plus the padding in from the left (in plate widths)
		local markW = style.markShare / SparkDisplay.WORLD_ASPECT
		mark.Position = UDim2.fromScale(0.08 + markW / 2, 0.5)
		mark.ZIndex = z + 1
		mark.Parent = frame
		textX = 0.08 + markW + 0.04
		if style.shimmer then
			local g = Instance.new("UIGradient")
			g.Color = sweepColors()
			g.Parent = mark
			shimmer(g, true)
		end
	end
	if style.shimmer then
		local g = Instance.new("UIGradient")
		g.Color = sweepColors()
		g.Parent = rim
		shimmer(g, true)
	end
	local label = Instance.new("TextLabel")
	label.Name = "Grade"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(textX, 0.1)
	label.Size = UDim2.fromScale(0.92 - textX, 0.8)
	label.FontFace = Theme.font.display
	label.TextScaled = true
	label.TextColor3 = style.text
	label.Text = SparkView.letter(sk) or ""
	label.ZIndex = z + 1
	label.Parent = frame
	frame.Parent = parent
	return frame
end

-- Fades a world plate with its tag's text (0 shown .. 1 gone).
function SparkBadge.fadeWorld(frame: Frame?, t: number)
	if not frame then
		return
	end
	frame.BackgroundTransparency = t
	local rim = frame:FindFirstChildOfClass("UIStroke")
	if rim then
		rim.Transparency = t
	end
	local mark = frame:FindFirstChild("Mark") :: Frame?
	if mark then
		mark.BackgroundTransparency = t
	end
	local label = frame:FindFirstChild("Grade") :: TextLabel?
	if label then
		label.TextTransparency = t
	end
end

return SparkBadge
