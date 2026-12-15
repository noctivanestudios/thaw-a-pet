--!strict
-- Catch chase on the client (GAME_SPEC §4 Catch client, R19, CAT-01). Every runner root part
-- (tag "PetRunner") gets the species' PetBuilder model at the pet's world size (PetLogic.worldScale,
-- the size it keeps as a follower; rev 65, 67: at most the Large class size while its owner moves). The server moves the root at 10 Hz and sends each pose
-- with its clock stamp in one attribute (Pose, SnapshotLogic.encode); the client buffers the stamped
-- poses and draws the pet a fixed delay behind the newest one (SnapshotLogic), so it runs at frame
-- rate along the server's own path and turns with yaw damping. Where the runner IS (catching, range)
-- stays the server's. CAT-03-AC8 (2026-12-05): the owner's own runner is never drawn further behind
-- the server clock than CatchLogic.drawLagMax(ping, trip), the lag the server's look-back covers (trip: the
-- pose trip it measures; QA 2026-12-05 eve), so on a jittery connection or while the owner hops the
-- pet the owner sees in the net counts; every drawn pet (Workspace.Runners,
-- client only) carries its runner's PrizeId attribute (QA pairs it with the server's runner part).
-- For the owner: the catch ring over the pet (fill, warmer while in range; the
-- words "Stay close!" only on the first chase, audit 2026-12-04: minimal player text) and a net-radius
-- disc on the ground under the character (a throttled probe, the server's standing convention).
-- Other players' runners near the camera move every frame, further ones less often (drawEvery).
-- Rev 27 (owner: "it does not freeze again, it just disappears"): a pet that gets away stops and
-- ice grows round it (State "freezing", FreezeCFrame/FreezeSize: exactly the block that follows),
-- then fades into the real block; the owner's re-frozen blocks get a marker with the countdown
-- (rev 45, owner: no off-screen arrow to it).
-- Rev 73 (escape styles): every trick reads on a phone from the runner's State, TrickTo and TrickDur.
-- A sprint (State "burst", spec rev 167) kicks up a puff where it takes off.
-- A vault is the server's arc itself, with a puff at take-off and landing; a cut is told by a lean
-- only (rev 123, owner: the yellow ground chevron "looks disgusting" and reads as nothing, removed); a blink by a shimmer and a glowing mark on the spot
-- it will reappear on, a puff where it goes and where it comes back; a dig by a dirt puff, a mound
-- moving above it and a puff where it pops up; a slide by the pet flat on its belly, a streak of scuffed
-- frost behind it and ice chips kicked out of its flanks (Studio G4 D3, Logic/SlideFx). Rev 167 (owner
-- decision 2026-12-10): the blink mark is a square plate and a tall square post, readable from the chase
-- camera on a phone 18-24 studs off; the dig mound is blocky earth that follows the pet's path underground
-- (its pop-up is never shown ahead); puffs are blocks (no round shapes). No off-screen
-- arrow to the runner (owner, rev 45 and again 2026-12-04: "я просив прибрати стрілочку").
-- Spec rev 173 (CAT-05, R27 Flight): a flight's tell is a crouch (the wings keep beating: PetAnim "move")
-- and a blocky dust puff, and its square shadow appears; in the air the pet stays level on the server's arc
-- and its shadow, one flat dark Block on the first surface below, shrinks and fades as it climbs
-- (CatchLogic.flyShadow); at touch-down a puff, the wings fold (PetAnim "land" = slide) and the shadow goes.
-- No landing mark, no text.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local PetsConfig = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local PetLogic = require(Shared.Logic.PetLogic)
local PetLook = require(Shared.Logic.PetLook)
local IceLogic = require(Shared.Logic.IceLogic)
local IceLodLogic = require(Shared.Logic.IceLodLogic)
local PetDisplay = require(Shared.PetDisplay)
local SnapshotLogic = require(Shared.Logic.SnapshotLogic)
local Silhouette = require(Shared.Silhouette)
local Theme = require(Shared.Theme)
local CatchLogic = require(Shared.Logic.CatchLogic)
local StunLogic = require(Shared.Logic.StunLogic)
local EncounterLogic = require(Shared.Logic.EncounterLogic)
local Crossing = require(Shared.Logic.WildCrossing)
local MarkerLogic = require(Shared.Logic.MarkerLogic)
local GroundSample = require(Shared.Logic.GroundSample)
local SkillFxLogic = require(Shared.Logic.SkillFxLogic)
local SlideFx = require(Shared.Logic.SlideFx)
local HudController = require(script.Parent.HudController)
local ProfileController = require(script.Parent.ProfileController)
local IceController = require(script.Parent.IceController)
local SettingsController = require(script.Parent.SettingsController)

local CatchController = {}
CatchController.order = 45

local player = Players.LocalPlayer

local DRAW_SMOOTH = 25 -- 1/s: light smoothing of the drawn position (rounds the 10 Hz corners)
local TURN_RATE = 12 -- 1/s: yaw damping of the drawn pet

type View = {
	part: BasePart,
	model: Model,
	parts: { BasePart },
	track: SnapshotLogic.Track,
	pose: string?, -- the Pose attribute last read (decoded only when it changes)
	acc: number, -- s since it was last drawn (other players' runners: drawEvery)
	drawPos: Vector3?,
	coilPitch: number?, -- only Kilncoil banks through a flight
	yaw: number,
	vanished: boolean, -- drawn look
	pendingVanish: boolean, -- replicated state, applied once the drawn pose catches up with it
	pendingAt: number,
	ring: Frame?,
	hint: TextLabel?,
	gui: BillboardGui?,
	shell: BasePart?, -- the ice growing round a pet that got away
	frozenRatio: number?, -- giants alone grow on thaw and shrink on refreeze
	thawAt: number?,
	freezeAt: number?, -- local clock when it started
	fadeAt: number?, -- local clock when its runner part went (the block took over)
	-- rev 73: the trick being drawn
	state: string, -- the last State seen
	stateAt: number, -- local clock it arrived
	trickTo: Vector3?, -- its TrickTo then (mark, landing, pop-up, cut line)
	length: number, -- studs from nose to tail (the belly-slide pose)
	tell: { BasePart }, -- tell parts: the blink mark, the dig mound
	hidden: number, -- LocalTransparencyModifier applied now
	slideFrom: Vector3?, -- G4 D3: where the streak's last piece ends while it slides
	chipAcc: number?, -- s since its last burst of ice chips
	shadow: BasePart?, -- rev 173: the square shadow under a flight (from its tell to touch-down)
	stunColor: Color3?,
	shadowUntil: number?, -- local clock it goes (the drawn pet lands SnapshotLogic.DELAY after the state)
}

-- The owner's re-frozen blocks: a marker over each.
type Marker = {
	part: BasePart,
	gui: BillboardGui,
	label: TextLabel,
}

local views: { [BasePart]: View } = {}
local fading: { View } = {}
local markers: { [BasePart]: Marker } = {}
local FADE = 0.35 -- s: the frozen pet and its growing ice fade into the real block
local folder: Folder
local netRing: BasePart? = nil
local netRim: CylinderHandleAdornment? = nil -- Wide net (R38): a brighter rim on the disc's edge
local clock = 0 -- local frame clock (s) for the snapshot buffers
-- CAT-03-AC8 (QA 2026-12-05 eve): the trip a pose takes to this client (SnapshotLogic.tripStep), from
-- every runner's new poses (the same stream), kept across chases so a new chase starts with it; and the
-- own runner's last draw cap (CatchLogic.drawLagMax), for the Studio QA hook
local poseTrip: number? = nil
local lastCap = 0
-- the net disc's ground (audit #14): read under the owner when GroundSample says so
local netGround = { y = nil :: number?, at = nil :: Vector3?, age = 0 }
local netRay = RaycastParams.new()
netRay.FilterType = Enum.RaycastFilterType.Exclude
netRay.RespectCanCollide = true
-- "Stay close!" over the pet on every chase until the first catch of the session, then never (audit
-- P3: one short cue, then fill and colour; Studio QA 2026-12-05: a chase that got away used up the
-- only cue). The server distinguishes a caught runner from an instant reward.
local caughtThisSession = false

local function isMine(part: BasePart): boolean
	return part:GetAttribute("Owner") == player.UserId
end

-- `adornee`: a part of the drawn pet (it moves smoothly); `above`: studs from it to above the pet.
local function buildRingGui(adornee: BasePart, above: number): (BillboardGui, Frame, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "CatchRing"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(150, 46)
	gui.StudsOffsetWorldSpace = Vector3.new(0, above, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Size = UDim2.new(1, 0, 0, 22)
	hint.FontFace = Theme.font.display
	hint.TextSize = 18
	hint.TextColor3 = Theme.ICE_WHITE
	hint.Text = "Stay close!"
	hint.Visible = false
	local hs = Instance.new("UIStroke")
	hs.Color = Theme.palette.stroke
	hs.Thickness = 2
	hs.Parent = hint
	hint.Parent = gui
	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(15, 26)
	track.Size = UDim2.new(1, -30, 0, 14)
	track.BackgroundColor3 = Theme.palette.panel
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0.5, 0)
	tc.Parent = track
	local ts = Instance.new("UIStroke")
	ts.Color = Theme.palette.stroke
	ts.Thickness = 2
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ts.Parent = track
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Theme.palette.heat
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0.5, 0)
	fc.Parent = fill
	fill.Parent = track
	track.Parent = gui
	return gui, fill, hint
end

local function ensureNetRing(): BasePart
	if netRing then
		return netRing
	end
	local p = Instance.new("Part")
	p.Name = "NetRadius"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Theme.palette.heat
	p.Transparency = 0.75
	p.Parent = folder
	netRing = p
	return p
end

-- Wide net's cue (SKL-01, Studio QA 2026-12-05: nothing showed the skill): a thin, brighter rim on the
-- net disc's edge while the skill counts (SkillFxLogic.netRim); no text.
local function ensureNetRim(): CylinderHandleAdornment
	if netRim then
		return netRim
	end
	local rim = Instance.new("CylinderHandleAdornment")
	rim.Name = "WideNetRim"
	rim.Adornee = Workspace.Terrain -- world-space CFrame
	rim.Color3 = Theme.palette.heat
	rim.Transparency = SkillFxLogic.NET_RIM_ALPHA
	rim.Height = 0.06
	rim.Visible = false
	rim.Parent = folder
	netRim = rim
	return rim
end

-- The species model at its world size, pivot (bottom centre) at `cf`; the plain silhouette when
-- the species is unknown or the builder fails, so a runner is always drawn.
local function buildPet(part: BasePart, cf: CFrame): Model
	local sp = PetsConfig.byId[part:GetAttribute("Species") :: any]
	-- A tamed pet regains the runner size when its owner stands still.
	local scale = PetLogic.worldScale(if sp then sp.id else nil, part:GetAttribute("Size"))
	if sp then
		local rec = { sp = sp.id, sz = part:GetAttribute("Size"), va = part:GetAttribute("Variant"), stars = 1 }
		local look = PetLook.describe(rec, "runner")
		if look then
			local opts: PetDisplay.BuildOptions = { cframe = cf, parent = folder, name = "Runner" }
			local ok, built = pcall(PetDisplay.model, look, opts)
			if ok then
				built:SetAttribute("PrizeId", part:GetAttribute("PrizeId"))
				return built
			end
			warn(`[catch] PetDisplay failed for {sp.id}: {built}`)
		end
	end
	local color = if sp then Color3.fromHex(sp.c[1]) else Theme.world.silhouette
	local model = Silhouette.build(folder, "Runner", if sp then sp.plan else "quad", cf, 0.55 * scale, color)
	model:SetAttribute("Height", 4.5 * 0.55 * scale)
	model:SetAttribute("PrizeId", part:GetAttribute("PrizeId"))
	return model
end

local function track(inst: Instance)
	if not inst:IsA("BasePart") or views[inst] then
		return
	end
	local part = inst :: BasePart
	local start = part.CFrame
	local model = buildPet(part, start)
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	local snapshots = SnapshotLogic.new()
	local raw = part:GetAttribute("Pose")
	local stamp, posed, cuts = SnapshotLogic.decode(raw)
	if stamp and posed then
		SnapshotLogic.push(snapshots, stamp, posed, clock, cuts)
	end
	local extent = model:GetExtentsSize()
	local view: View = {
		part = part,
		model = model,
		parts = parts,
		track = snapshots,
		pose = if type(raw) == "string" then raw else nil,
		acc = 0,
		drawPos = nil,
		coilPitch = if part:GetAttribute("Species") == "kilncoil" then 0 else nil,
		yaw = PetLogic.yawOf(start.LookVector),
		vanished = false,
		pendingVanish = false,
		pendingAt = 0,
		state = "running",
		stateAt = clock,
		trickTo = nil,
		length = math.max(extent.X, extent.Z),
		tell = {},
		hidden = 0,
	}
	local species = part:GetAttribute("Species")
	if type(species) == "string" and PetLogic.isGiant(species) then
		local size = part:GetAttribute("Size")
		local ratio = PetLogic.iceScale(species, size) / PetLogic.worldScale(species, size)
		view.frozenRatio = ratio
		view.thawAt = clock
		model:ScaleTo(ratio)
	end
	local body = model:FindFirstChild("Body")
	if isMine(part) and body and body:IsA("BasePart") then
		local height = model:GetAttribute("Height")
		local top = if type(height) == "number" then height else 2.5
		-- Keep the interaction cue near eye level on tall giants. Anchor to the runner
		-- root so scaling the model cannot resize or displace the prompt.
		local gui, fill, hint
		if view.frozenRatio then
			gui, fill, hint = buildRingGui(part, math.min(top + 1, 6))
		else
			gui, fill, hint = buildRingGui(body, top - (body.CFrame.Position.Y - start.Position.Y) + 1)
		end
		gui.Parent = if view.frozenRatio then part else model
		view.gui, view.ring, view.hint = gui, fill, hint
		if not caughtThisSession then
			hint.Visible = true -- until it first comes in range on this chase
		end
	end
	-- rarity glow for Epic and above so a valuable runner reads from afar
	local rarity = Rarities.byId[part:GetAttribute("Rarity") :: any]
	if rarity and rarity.tier >= 4 and body and body:IsA("BasePart") then
		local light = Instance.new("PointLight")
		light.Color = rarity.color
		light.Range = 8
		light.Brightness = 1.2
		light.Parent = body
	end
	views[part] = view
end

local function clearTell(view: View)
	for _, p in view.tell do
		p:Destroy()
	end
	table.clear(view.tell)
end

local function dropShadow(view: View)
	if view.shadow then
		view.shadow:Destroy()
	end
	view.shadow = nil
	view.shadowUntil = nil
end

local function drop(inst: Instance)
	local view = views[inst :: BasePart]
	if view then
		views[inst :: BasePart] = nil
		clearTell(view)
		dropShadow(view)
		if view.gui and view.frozenRatio then
			view.gui:Destroy()
			view.gui = nil
		end
		if view.shell then
			-- it froze: keep the pet and the ice a moment while the real block appears over them
			view.fadeAt = clock
			table.insert(fading, view)
			return
		end
		view.model:Destroy()
	end
end

-- Ice growing round a pet that got away (rev 27). A block further than FREEZE_GLIDE studs from the pet
-- (the zone-wide search after repeated misses, audit 2026-12-05 N1) grows round it where it stands:
-- the pet is drawn there at once instead of shooting across the zone.
local FREEZE_GLIDE = 20
local function startFreeze(view: View)
	local target = view.part:GetAttribute("FreezeCFrame")
	if typeof(target) == "CFrame" and view.drawPos and (target.Position - view.drawPos).Magnitude > FREEZE_GLIDE then
		view.drawPos = target.Position
	end
	local shell = Instance.new("Part")
	shell.Name = "FreezeShell"
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.Ice
	shell.Color = Theme.world.iceDefault
	shell.Transparency = 0.3
	shell.Size = Vector3.one * 0.4
	shell.CFrame = CFrame.new(view.drawPos or view.part.Position)
	shell.Parent = folder
	view.shell = shell
	view.freezeAt = clock
	for _, d in view.parts do
		d.LocalTransparencyModifier = 0
	end
	view.vanished = false
	view.hidden = 0
	if view.gui then
		view.gui.Enabled = false
	end
end

-- The server found the spot taken when the ice was due (audit #3: no block on a spot that fails its
-- check): the pet runs on with its prize, so the growing ice goes.
local function stopFreeze(view: View)
	if view.shell then
		view.shell:Destroy()
	end
	view.shell = nil
	view.freezeAt = nil
	if view.frozenRatio then
		view.model:ScaleTo(1)
		view.thawAt = nil
	end
	if view.gui then
		view.gui.Enabled = true
	end
end

-- The growing ice: from the pet to exactly the block's box over CatchLogic.FREEZE, the pet gliding
-- and turning into the pose it has inside a block (IceLodLogic.face, as IceController draws it). Spec
-- rev 48: finish at the frozen size the block will draw.
local function drawFreeze(view: View)
	local shell = view.shell :: BasePart
	local cf = view.part:GetAttribute("FreezeCFrame")
	local size = view.part:GetAttribute("FreezeSize")
	if typeof(cf) ~= "CFrame" or typeof(size) ~= "Vector3" then
		return
	end
	local k = math.clamp((clock - (view.freezeAt or clock)) / CatchLogic.FREEZE, 0, 1)
	local e = 1 - (1 - k) ^ 3 -- ease out
	local from = view.drawPos or view.part.Position
	local start = CFrame.new(from) * CFrame.Angles(0, view.yaw, 0)
	-- (the same lift as the block's pet: a moth rises to the block's middle, IceLogic.MIDAIR)
	local species = view.part:GetAttribute("Species")
	local lift =
		IceLogic.petLift(if type(species) == "string" then species else nil, view.part:GetAttribute("Size"), size)
	local pose = start:Lerp(IceLodLogic.face(cf, size, lift), e)
	if view.frozenRatio then
		view.model:ScaleTo(1 + (view.frozenRatio - 1) * e)
	end
	view.model:PivotTo(pose)
	shell.Size = (Vector3.one * 0.4):Lerp(size, e)
	shell.CFrame = CFrame.new(from:Lerp(cf.Position, e)) * cf.Rotation
end

local function fade(view: View): boolean
	local k = math.clamp((clock - (view.fadeAt or clock)) / FADE, 0, 1)
	if view.shell then
		view.shell.Transparency = 0.3 + 0.7 * k
	end
	for _, d in view.parts do
		if d.Parent then
			d.LocalTransparencyModifier = k
		end
	end
	if k >= 1 then
		view.model:Destroy()
		if view.shell then
			view.shell:Destroy()
		end
		return true
	end
	return false
end

-- Marker over one of the owner's re-frozen blocks: "Your pet  1:23", always on top (rev 45: no
-- off-screen edge arrow).
local function isMyRefrozen(part: BasePart): boolean
	return part:GetAttribute("Kind") == "refrozen" and part:GetAttribute("OwnerId") == player.UserId
end

local function unmark(inst: Instance)
	local m = markers[inst :: BasePart]
	if m then
		markers[inst :: BasePart] = nil
		m.gui:Destroy()
	end
end

local function mark(inst: Instance)
	if not inst:IsA("BasePart") or markers[inst] or not isMyRefrozen(inst) then
		return
	end
	local part = inst :: BasePart
	local gui = Instance.new("BillboardGui")
	gui.Name = "RefrozenMarker"
	gui.Adornee = part
	gui.Size = UDim2.fromOffset(170, 40)
	-- same anchor as the block's chip (IceController: its bottom edge CHIP_LIFT studs over the top,
	-- CHIP_H px tall), lifted so the marker sits 6 px above the chip, never over it
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + IceController.CHIP_LIFT, 0)
	gui.SizeOffset = Vector2.new(0, 0.5 + (IceController.CHIP_H + 6) / 40)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 600
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Theme.palette.panel
	label.BackgroundTransparency = 0.15
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.font.display
	label.TextSize = Theme.size.textMin
	label.TextColor3 = Theme.ICE_WHITE
	label.Text = "Your pet"
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.palette.frost
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = folder
	markers[part] = { part = part, gui = gui, label = label }
end

local function drawMarkers()
	local now = Workspace:GetServerTimeNow()
	for part, m in markers do
		if not part.Parent or part:GetAttribute("Cracked") == true then
			unmark(part)
			continue
		end
		local at = part:GetAttribute("ExpiresAt")
		local left = if type(at) == "number" then at - now else nil
		if left and left <= 0 then
			unmark(part)
			continue
		end
		m.label.Text = if left then `Your pet  {MarkerLogic.countdown(left)}` else "Your pet"
	end
end

-- Tells, marks and puffs (rev 73) -------------------------------------------------------------------
-- Tells (the blink mark, the dig mound) are gameplay and always drawn; puffs are
-- cosmetic and skipped with Low effects. A puff starts SnapshotLogic.DELAY late, as the drawn pet.
local PUFF_TIME = 0.4
local MARK_PULSE = 9 -- 1/s
local LEAN = math.rad(20) -- a cut's tell: the pet leans into the cut
local BELLY = math.rad(35) -- a slide: the pet tips forward onto its belly
local COLOR = {
	blink = Theme.palette.frost,
	dirt = Color3.fromHex("#8A6A48"),
	snow = Theme.ICE_WHITE,
	dust = Color3.fromHex("#D9D2C3"), -- rev 173: a flight's take-off and touch-down
	shadow = Color3.fromHex("#1B2230"), -- rev 173: the square shadow under a flight
}
local CROUCH = 0.3 -- studs a flight's tell crouches ...
local CROUCH_TILT = math.rad(12) -- ... its nose up, gathering to spring (rev 173)
type Puff = { pos: Vector3, color: Color3, size: number, start: number, part: BasePart? }
local puffs: { Puff } = {}

local function fxPart(name: string, shape: Enum.PartType, color: Color3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Parent = folder
	return p
end

local function puff(at: Vector3, color: Color3, size: number, delay: number)
	if SettingsController.shown("lowFx") == true then
		return
	end
	table.insert(puffs, { pos = at, color = color, size = size, start = clock + delay, part = nil })
end

local function drawPuffs()
	for i = #puffs, 1, -1 do
		local f = puffs[i]
		if clock >= f.start then
			local part: BasePart
			if f.part then
				part = f.part
			else
				part = fxPart("Puff", Enum.PartType.Block, f.color) -- rev 167: blocky, no round shapes
				part.Material = Enum.Material.SmoothPlastic
				f.part = part
			end
			local k = math.clamp((clock - f.start) / PUFF_TIME, 0, 1)
			local s = f.size * (0.35 + 0.65 * (1 - (1 - k) ^ 2))
			part.Size = Vector3.one * s
			part.CFrame = CFrame.new(f.pos + Vector3.new(0, s * 0.15, 0))
			part.Transparency = 0.3 + 0.7 * k
			if k >= 1 then
				part:Destroy()
				table.remove(puffs, i)
			end
		end
	end
end

-- The belly slide (Studio G4 D3, Logic/SlideFx): a streak of scuffed frost laid behind the pet as it
-- slides (drawn with Low effects too: it is how a slide reads at the chase camera) and ice chips out of
-- its flanks (cosmetic: not with Low effects). Flat bars and cubes; they fade and go by themselves.
local SLIDE_TRAIL = Color3.fromHex("#EAF4FC")
local SLIDE_CHIPS = { Theme.ICE_WHITE, Color3.fromHex("#BFE6F7") }
type Streak = { part: BasePart, born: number }
type FlyingChip = { part: BasePart, chip: SlideFx.Chip, born: number }
local streaks: { Streak } = {}
local chips: { FlyingChip } = {}
local chipRng = Random.new()

local function slideFx(view: View, drawn: Vector3, dt: number)
	if view.state ~= "slide" or view.vanished then
		view.slideFrom = nil
		view.chipAcc = nil
		return
	end
	local from = view.slideFrom
	if not from then
		view.slideFrom = drawn
		view.chipAcc = SlideFx.CHIP_EVERY -- a burst on the first frame
		return
	end
	local flat = Vector3.new(drawn.X - from.X, 0, drawn.Z - from.Z)
	if flat.Magnitude >= SlideFx.TRAIL_STEP then
		local cf, size = SlideFx.segment(from, drawn, SlideFx.width(view.length))
		if cf and size then
			if #streaks >= SlideFx.MAX_TRAIL then
				local oldest = table.remove(streaks, 1)
				if oldest then
					oldest.part:Destroy()
				end
			end
			local p = fxPart("SlideTrail", Enum.PartType.Block, SLIDE_TRAIL)
			p.Material = Enum.Material.SmoothPlastic
			p.Size = size
			p.CFrame = cf
			p.Transparency = SlideFx.TRAIL_ALPHA
			table.insert(streaks, { part = p, born = clock })
		end
		view.slideFrom = drawn
	end
	if SettingsController.shown("lowFx") == true then
		return
	end
	local acc = (view.chipAcc or 0) + dt
	if acc >= SlideFx.CHIP_EVERY then
		acc = 0
		local dir = if flat.Magnitude > 1e-3 then flat else view.model:GetPivot().LookVector
		local speed = flat.Magnitude / math.max(dt, 1e-3)
		if #chips + 2 <= SlideFx.MAX_CHIPS then
			for k, c in SlideFx.burst(drawn, dir, view.length, math.min(speed, 60), chipRng) do
				local p = fxPart("SlideChip", Enum.PartType.Block, SLIDE_CHIPS[k] or SLIDE_CHIPS[1])
				p.Material = Enum.Material.SmoothPlastic
				p.Size = Vector3.one * c.size
				p.CFrame = CFrame.new(c.pos)
				table.insert(chips, { part = p, chip = c, born = clock })
			end
		end
	end
	view.chipAcc = acc
end

local function drawSlideFx()
	for i = #streaks, 1, -1 do
		local s = streaks[i]
		local alpha = SlideFx.trailAlpha(clock - s.born)
		if alpha >= 1 then
			s.part:Destroy()
			table.remove(streaks, i)
		else
			s.part.Transparency = alpha
		end
	end
	for i = #chips, 1, -1 do
		local c = chips[i]
		local cf, alpha = SlideFx.chipAt(c.chip, clock - c.born)
		if alpha >= 1 then
			c.part:Destroy()
			table.remove(chips, i)
		else
			c.part.CFrame = cf
			c.part.Transparency = alpha
		end
	end
end

-- The spot a blink will land on (rev 167, owner decision 2026-12-10: far and predictable, the chaser runs
-- there ahead): a glowing square plate on the ground and a tall square post seen over props from the
-- chase camera (was a 3-stud disc and a 6-stud pillar).
local function blinkMark(view: View, at: Vector3)
	local plate = fxPart("BlinkMark", Enum.PartType.Block, COLOR.blink)
	plate.Size = Vector3.new(4.5, 0.2, 4.5)
	plate.CFrame = CFrame.new(at + Vector3.new(0, 0.1, 0))
	local post = fxPart("BlinkPillar", Enum.PartType.Block, COLOR.blink)
	post.Size = Vector3.new(0.5, 10, 0.5)
	post.CFrame = CFrame.new(at + Vector3.new(0, 5, 0))
	post.Transparency = 0.45
	table.insert(view.tell, plate)
	table.insert(view.tell, post)
end

-- The mound above a digging pet (rev 167, owner decision 2026-12-10: blocky earth, visible the whole time
-- it is underground, so the chaser follows it): a low block, a smaller one on top and a clod behind,
-- each a "DigMound" part with its offset from the pet (turned with it) in the "Offset" attribute.
local DIG_MOUND = {
	{ size = Vector3.new(2.6, 1.4, 2.2), offset = Vector3.new(0, -0.6, 0) },
	{ size = Vector3.new(1.6, 0.6, 1.4), offset = Vector3.new(0.2, 0.3, 0.1) },
	{ size = Vector3.new(0.8, 0.5, 0.8), offset = Vector3.new(-0.7, -0.35, 1.5) },
}
local function digMound(view: View, at: Vector3)
	for _, b in DIG_MOUND do
		local p = fxPart("DigMound", Enum.PartType.Block, COLOR.dirt)
		p.Material = Enum.Material.Ground
		p.Size = b.size
		p:SetAttribute("Offset", b.offset)
		p.CFrame = CFrame.new(at) * CFrame.Angles(0, view.yaw, 0) * CFrame.new(b.offset)
		table.insert(view.tell, p)
	end
end

-- The square shadow under a flight (rev 173): one flat dark Block on the first surface below the drawn
-- pet, footprint-sized, smaller and fainter the higher it flies (CatchLogic.flyShadow). Drawn with Low
-- effects too: it is how a flight reads.
local shadowRay = RaycastParams.new()
shadowRay.FilterType = Enum.RaycastFilterType.Exclude
shadowRay.RespectCanCollide = true
local SHADOW_REACH = 40 -- studs it looks down for a surface
local function drawShadow(view: View, drawn: Vector3)
	local shadow = view.shadow
	if not shadow then
		return
	end
	local ignore: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	shadowRay.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(drawn, Vector3.new(0, -SHADOW_REACH, 0), shadowRay)
	if not hit then
		shadow.Transparency = 1
		return
	end
	local side, alpha = CatchLogic.flyShadow(view.length, drawn.Y - hit.Position.Y)
	shadow.Size = Vector3.new(side, 0.1, side)
	shadow.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, view.yaw, 0)
	shadow.Transparency = alpha
end

local function orientTiles(view: View, from: Vector3, span: Vector3)
	local frame = CFrame.lookAlong(from, span, Vector3.yAxis)
	for i, tile in view.tell do
		local offset = math.floor((i - 1) / 2) * 2
		local length = math.min(2, span.Magnitude - offset)
		tile.CFrame = frame * CFrame.new(if i % 2 == 1 then -1 else 1, 0.09, -(offset + length / 2))
	end
end

local function stunTiles(view: View, target: Vector3, rush: boolean?)
	local from = view.part:GetAttribute("TrickOrigin")
	if typeof(from) ~= "Vector3" then
		return
	end
	local span = target - from
	if span.Magnitude <= 1e-3 then
		return
	end
	local sp = PetsConfig.byId[tostring(view.part:GetAttribute("Species"))]
	local color = if rush then Color3.fromRGB(255, 105, 35) elseif sp then Color3.fromHex(sp.c[1]) else COLOR.blink
	view.stunColor = color:Lerp(Color3.new(1, 1, 1), 0.18)
	for step = 0, math.min(11, math.ceil(span.Magnitude / 2) - 1) do
		local length = math.min(2, span.Magnitude - step * 2)
		for _ = 1, 2 do
			local tile = fxPart("StunTile", Enum.PartType.Block, color)
			tile.Size = Vector3.new(1.9, 0.07, math.max(0.045, length - 0.1))
			tile.Transparency = 0.62
			table.insert(view.tell, tile)
		end
	end
	orientTiles(view, from, span)
end

-- Smooth the server's moving endpoint without restarting the warning or
-- recreating its tiles. Never use the local player's position to aim.
local function followTell(view: View, dt: number): Vector3?
	local from = view.part:GetAttribute("TrickOrigin")
	local to = view.part:GetAttribute("TrickTo")
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" or (to - from).Magnitude < 0.01 then
		return nil
	end
	local last = view.trickTo
	if not last or #view.tell == 0 then
		stunTiles(view, to, true)
		view.trickTo = to
	elseif last ~= to then
		local span = last:Lerp(to, 1 - math.exp(-26 * dt)) - from
		local endpoint = if (last - to).Magnitude < 0.01 or span.Magnitude < 0.01
			then to
			else from + span.Unit * (to - from).Magnitude
		orientTiles(view, from, endpoint - from)
		view.trickTo = endpoint
	end
	return to - from
end

local function fillStunTiles(view: View)
	local color = view.stunColor
	if not color then
		return
	end
	local duration = if view.part:GetAttribute("Crossing")
		then Crossing.TELL
		elseif view.state == "rushTell" then EncounterLogic.TELL
		else StunLogic.TELL
	local elapsed = clock - view.stateAt
	-- The owner sees a single local endpoint. Replication of the judgement can arrive much later.
	if view.state == "stunTell" and elapsed >= duration then
		puff(view.trickTo or view.part.Position, color, 2.2, 0)
		clearTell(view)
		view.stunColor = nil
		return
	end
	local filled = math.ceil(math.clamp(elapsed / duration, 0, 1) * #view.tell / 2)
	for i, tile in view.tell do
		local lit = math.ceil(i / 2) <= filled
		tile.Transparency = if elapsed < 0 then 1 elseif lit then 0.24 else 0.61
		tile.Color = if lit then color else color:Lerp(Color3.new(0, 0, 0), 0.45)
	end
end

type StunStars = { gui: BillboardGui, stars: { TextLabel }, visible: boolean }
local stunStars: { [Player]: StunStars } = {}
local stunTint: ColorCorrectionEffect? = nil
local tintStrength = 0

local function starsFor(p: Player, head: BasePart): StunStars
	local current = stunStars[p]
	if current then
		if current.gui.Adornee ~= head then
			current.gui.Adornee = head
		end
		return current
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "StunStars"
	gui.Adornee = head
	gui.StudsOffsetWorldSpace = Vector3.yAxis * 1.65
	gui.Size = UDim2.fromOffset(90, 44)
	gui.LightInfluence = 0
	gui.MaxDistance = 80
	local stars: { TextLabel } = {}
	for i = 1, 3 do
		local star = Instance.new("TextLabel")
		star.BackgroundTransparency = 1
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Size = UDim2.fromOffset(28, 28)
		star.FontFace = Theme.font.display
		star.Text = "★"
		star.TextSize = if i == 1 then 24 else 20
		star.TextColor3 = Color3.fromRGB(255, 224, 66)
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.fromRGB(96, 53, 13)
		outline.Thickness = 1.5
		outline.Parent = star
		star.Parent = gui
		table.insert(stars, star)
	end
	gui.Parent = folder
	local fresh = { gui = gui, stars = stars, visible = true }
	stunStars[p] = fresh
	return fresh
end

local function drawStunned(dt: number, now: number)
	local tintOn = false
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local untilAt = character and character:GetAttribute("StunUntil")
		if not character or type(untilAt) ~= "number" or untilAt <= now then
			continue
		end
		local head = character:FindFirstChild("Head")
		local hum = character:FindFirstChildOfClass("Humanoid")
		if not head or not head:IsA("BasePart") or not hum or hum.Health <= 0 then
			continue
		end
		tintOn = tintOn or p == player
		local display = starsFor(p, head)
		display.visible = true
		local phase = if GuiService.ReducedMotionEnabled then 0 else clock * 4
		for i, star in display.stars do
			local a = phase + i * 2 * math.pi / 3
			star.Position = UDim2.new(0.5, math.sin(a) * 29, 0.5, math.cos(a) * 8)
		end
	end
	for p, display in stunStars do
		if display.visible then
			display.visible = false
		else
			display.gui:Destroy()
			stunStars[p] = nil
		end
	end
	if tintOn and not stunTint then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "ChaseStunTint"
		effect.Parent = Lighting
		stunTint = effect
	end
	local tint = stunTint
	if tint then
		tintStrength = math.clamp(tintStrength + (if tintOn then dt / 0.10 else -dt / 0.25), 0, 1)
		tint.Saturation = -0.3 * tintStrength
		if tintStrength == 0 and not tintOn then
			tint:Destroy()
			stunTint = nil
		end
	end
end

-- The State changed: puffs where a trick leaves and lands, tells for the ones the chaser must read.
local function onState(view: View, old: string, new: string)
	local at = view.drawPos or view.part.Position
	local sent = view.part:GetAttribute("TrickTo")
	local to = if typeof(sent) == "Vector3" then sent else nil
	local delay = SnapshotLogic.DELAY
	if old == "stunTell" and isMine(view.part) then
		if view.stunColor and clock - view.stateAt >= StunLogic.TELL - 0.12 then
			puff(view.trickTo or at, view.stunColor or COLOR.blink, 2.2, 0)
		end
		view.stunColor = nil
	elseif old == "vault" then
		puff(view.trickTo or at, COLOR.snow, 3.2, delay)
	elseif old == "dig" then
		-- rev 167: the pop-up is not sent ahead; the server's runner stands on it now
		puff(view.part.Position, COLOR.dirt, 3.4, delay)
	elseif old == "vanished" then
		puff(view.trickTo or at, COLOR.blink, 3.2, delay)
	end
	-- the blink mark stays while the pet is gone; every other tell ends with its state
	if not (old == "blinkTell" and new == "vanished") then
		clearTell(view)
	end
	-- rev 173: the flight's shadow from its tell to touch-down (as the drawn pet lands, DELAY later)
	if new == "flyTell" or new == "fly" then
		if not view.shadow then
			local shadow = fxPart("FlightShadow", Enum.PartType.Block, COLOR.shadow)
			shadow.Material = Enum.Material.SmoothPlastic
			shadow.Transparency = 1
			view.shadow = shadow
		end
		view.shadowUntil = nil
	elseif view.shadow and not view.shadowUntil then
		view.shadowUntil = clock + delay
	end
	if new == "vault" then
		puff(at, COLOR.snow, 2.6, delay)
	elseif new == "dig" then
		puff(at, COLOR.dirt, 3, delay)
		digMound(view, at)
	elseif new == "vanished" then
		puff(at, COLOR.blink, 3, delay)
	elseif new == "rushTell" and to then
		stunTiles(view, to, true)
		if view.part:GetAttribute("Crossing") then
			puff(at, COLOR.snow, 3.1, 0)
		end
		if view.part:GetAttribute("Crossing") == player.UserId then
			local sp = PetsConfig.byId[tostring(view.part:GetAttribute("Species"))]
			HudController.toast((if sp then sp.name else "Wild pet") .. " crossing! Sidestep!", "info")
		end
	elseif new == "rush" then
		puff(at, COLOR.dust, 3.2, 0)
	elseif new == "stunTell" and to and isMine(view.part) then
		stunTiles(view, to)
	elseif new == "blinkTell" and to then
		blinkMark(view, to)
	elseif new == "slide" then
		puff(at, COLOR.snow, 2.4, 0)
	elseif new == "burst" and old ~= "burst" then
		puff(at, COLOR.snow, 2.2, delay) -- spec rev 167: a sprint or a charge kicks off (it now outruns the walk)
	elseif new == "flyTell" then
		puff(at, COLOR.dust, 2.6, delay) -- rev 173: it crouches to spring
	elseif new == "fly" then
		puff(at, COLOR.dust, 3, delay) -- the take-off
	elseif new == "land" then
		puff(view.trickTo or view.part.Position, COLOR.dust, 3.2, delay) -- the touch-down (the landing)
	end
	view.trickTo = to
	view.state = new
	view.stateAt = clock
	if new == "stunTell" and isMine(view.part) then
		local drawAt = view.part:GetAttribute("TrickAt")
		if typeof(drawAt) == "number" then
			view.stateAt += drawAt - Workspace:GetServerTimeNow()
		end
	end
end

-- How see-through the pet is drawn: out of sight (blink) faint, underground (dig) gone, shimmering
-- before a blink, else solid.
local function hiddenFor(view: View): number
	if view.vanished then
		return if view.state == "dig" then 1 else 0.85
	elseif view.state == "blinkTell" then
		return 0.3 + 0.3 * math.sin(clock * 25)
	end
	return 0
end

-- The pose for the trick: a lean into a coming cut, flat on its belly in a slide, a crouch before a
-- flight (Kilncoil winds up for its climb instead).
local function trickPose(view: View, base: CFrame, drawn: Vector3): CFrame
	local since = clock - view.stateAt
	if (view.state == "stunTell" and since < StunLogic.TELL) or view.state == "rushTell" then
		local k = math.clamp(since / 0.12, 0, 1)
		return base * CFrame.Angles(math.rad(12) * k, 0, 0)
	elseif view.state == "flyTell" and view.coilPitch == nil then
		local k = math.clamp(since / 0.15, 0, 1)
		return base * CFrame.new(0, -CROUCH * k, 0) * CFrame.Angles(CROUCH_TILT * k, 0, 0)
	elseif view.state == "cutTell" and view.trickTo then
		local side = if ((view.trickTo :: Vector3) - drawn):Dot(base.RightVector) >= 0 then 1 else -1
		return base * CFrame.Angles(0, 0, -side * LEAN * math.clamp(since / 0.12, 0, 1))
	elseif view.state == "slide" or view.state == "rise" then
		local k = if view.state == "slide" then math.clamp(since / 0.15, 0, 1) else 1 - math.clamp(since / 0.3, 0, 1)
		return base * CFrame.new(0, view.length * 0.3 * k, 0) * CFrame.Angles(-BELLY * k, 0, 0)
	end
	return base
end

local function step(dt: number)
	clock += dt
	local mineActive: BasePart? = nil
	drawPuffs()
	drawSlideFx()
	local smooth = 1 - math.exp(-DRAW_SMOOTH * math.min(dt, 0.5))
	for i = #fading, 1, -1 do
		if fade(fading[i]) then
			table.remove(fading, i)
		end
	end
	drawMarkers()
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else nil
	-- CAT-03-AC8: the own runner is never drawn further behind the server clock than the server's
	-- look-back covers (CatchLogic.drawLagMax, with the pose trip measured so far); other players'
	-- runners keep the buffer's own time
	local serverNow = Workspace:GetServerTimeNow()
	drawStunned(dt, serverNow)
	lastCap = CatchLogic.drawLagMax(player:GetNetworkPing(), poseTrip)
	local mineFloor = serverNow - lastCap
	for part, view in views do
		if not part.Parent then
			drop(part)
			continue
		end
		-- a new pose (stamp, CFrame and blink count in one attribute; ignored when not newer)
		local raw = part:GetAttribute("Pose")
		if type(raw) == "string" and raw ~= view.pose then
			view.pose = raw
			local stamp, posed, cuts = SnapshotLogic.decode(raw)
			if stamp and posed and SnapshotLogic.push(view.track, stamp, posed, clock, cuts) then
				poseTrip = SnapshotLogic.tripStep(poseTrip, serverNow - stamp)
			end
		end
		-- Codex audit 2026-12-05 N4: state transitions every frame, whatever the draw budget, so a short
		-- vanish (a 0.25 s blink) is never lost between two throttled draws; only the pose is throttled.
		-- Out of sight (blink, dig): the state arrives with the stamp, the drawn pose shows it DELAY later.
		local state = part:GetAttribute("State")
		if state ~= "freezing" and type(state) == "string" and state ~= view.state then
			onState(view, view.state, state)
		end
		local aiming: Vector3? = nil
		if (state == "rushTell" or state == "rush") and Crossing.tracks(tostring(part:GetAttribute("Species"))) then
			if state == "rushTell" then
				aiming = followTell(view, dt)
			else
				-- Do not turn back to a buffered pre-launch pose as the charge starts.
				local from = part:GetAttribute("TrickOrigin")
				local to = view.trickTo
				if typeof(from) == "Vector3" and to then
					aiming = to - from
				end
			end
		end
		if state == "stunTell" or state == "rushTell" then
			fillStunTiles(view)
		end
		local shownChanged =
			SnapshotLogic.vanishStep(view, state == "vanished" or state == "dig", clock, view.track.lead)
		local hidden = hiddenFor(view)
		if state == "rushTell" and part:GetAttribute("Crossing") then
			hidden = math.max(hidden, 1 - math.clamp((clock - view.stateAt) / 0.18, 0, 1))
		elseif state == "rushRest" and part:GetAttribute("Crossing") then
			hidden = math.max(hidden, math.clamp((clock - view.stateAt - 0.18) / 0.55, 0, 1))
		end
		if hidden ~= view.hidden then
			view.hidden = hidden
			for _, d in view.parts do
				d.LocalTransparencyModifier = hidden
			end
		end
		-- the drawing budget (audit P3, crowded chases): the own runner every frame; another player's
		-- every frame near the camera, less often further away (one step over the time since); every
		-- frame while it is hidden and on the frame it hides or shows, so its jump is drawn unseen
		local frameDt = dt
		if not isMine(part) then
			local at = view.drawPos or part.Position
			view.acc += dt
			local every = if camPos then SnapshotLogic.drawEvery((at - camPos).Magnitude) else 0
			if not SnapshotLogic.drawDue(view.acc, every, view.vanished or shownChanged) then
				continue
			end
			frameDt = view.acc
		end
		view.acc = 0
		if view.shell then
			if state == "freezing" then
				drawFreeze(view)
				continue
			end
			stopFreeze(view)
		end
		if state == "freezing" then
			clearTell(view)
			dropShadow(view)
			startFreeze(view)
			drawFreeze(view)
			continue
		end
		if view.thawAt and view.frozenRatio then
			local t = math.clamp((clock - view.thawAt) / 0.42, 0, 1)
			view.model:ScaleTo(1 - (1 - view.frozenRatio) * (1 - t) ^ 3)
			if t == 1 then
				view.thawAt = nil
			end
		end
		local sampled, jumped =
			SnapshotLogic.sample(view.track, clock, if isMine(part) then mineFloor else nil, poseTrip)
		local cf = sampled or part.CFrame
		local pos = cf.Position
		-- first frame or across a cut (any blink, audit #11): jump, do not glide
		local drawn = pos
		local last = view.drawPos
		if last and not jumped and (pos - last).Magnitude <= SnapshotLogic.CUT then
			drawn =
				last:Lerp(pos, if frameDt == dt then smooth else 1 - math.exp(-DRAW_SMOOTH * math.min(frameDt, 0.5)))
		else
			last = nil -- do not turn a snapshot cut into a dive
		end
		view.drawPos = drawn
		view.yaw = PetLogic.dampYaw(
			view.yaw,
			PetLogic.yawOf(aiming or cf.LookVector),
			if aiming then 26 else TURN_RATE,
			frameDt
		)
		local pose = trickPose(view, CFrame.new(drawn) * CFrame.Angles(0, view.yaw, 0), drawn)
		if view.coilPitch ~= nil then
			local pitch, lift = PetLogic.coilBank(
				if last then view.coilPitch else 0,
				view.state,
				clock - view.stateAt,
				if last then drawn.Y - last.Y else 0,
				frameDt,
				view.length
			)
			view.coilPitch = pitch
			if pitch ~= 0 then
				pose *= CFrame.new(0, lift, 0) * CFrame.Angles(pitch, 0, 0)
			end
		end
		view.model:PivotTo(pose)
		slideFx(view, drawn, frameDt)
		if view.shadow then
			if view.shadowUntil and clock >= view.shadowUntil then
				dropShadow(view)
			else
				drawShadow(view, drawn)
			end
		end
		-- tells that follow the pet: the dig mound above it, the blink mark's pulse
		for _, tp in view.tell do
			if tp.Name == "DigMound" then
				local off = tp:GetAttribute("Offset")
				tp.CFrame = CFrame.new(drawn)
					* CFrame.Angles(0, view.yaw, 0)
					* CFrame.new(if typeof(off) == "Vector3" then off else Vector3.zero)
			elseif tp.Name == "BlinkMark" then
				tp.Transparency = 0.2 + 0.25 * (0.5 + 0.5 * math.sin(clock * MARK_PULSE))
			end
		end
		if view.ring and view.hint then
			local ring = part:GetAttribute("Ring")
			view.ring.Size = UDim2.fromScale(math.clamp(if type(ring) == "number" then ring else 0, 0, 1), 1)
			local near = part:GetAttribute("InRange") == true
			view.ring.BackgroundColor3 = if near then Theme.palette.good else Theme.palette.heat
			if near then
				view.hint.Visible = false -- the first-chase cue has done its job: fill and colour from here
			end
			mineActive = part
		end
	end
	-- the owner's net radius on the ground while a chase runs
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if mineActive and root and root:IsA("BasePart") then
		local r = mineActive:GetAttribute("NetRadius")
		local radius = if type(r) == "number" then r else 7
		local ring = ensureNetRing()
		ring.Size = Vector3.new(0.1, radius * 2, radius * 2)
		local at = root.Position
		-- audit #14: on the ground under the owner, read by a throttled probe (GroundSample: at most 10
		-- times a second while the root moves, also up and down), placed by the server's own standing
		-- rule (CatchLogic.standing: a jump keeps the ground; no ground within a jump counts from the root)
		netGround.age += dt
		local seen = netGround.at
		local moved = if seen then (at - seen).Magnitude else 0
		if GroundSample.due(seen ~= nil, netGround.age, moved) then
			local ignore: { Instance } = { folder }
			for _, p in Players:GetPlayers() do
				if p.Character then
					table.insert(ignore, p.Character)
				end
			end
			netRay.FilterDescendantsInstances = ignore
			local hit = Workspace:Raycast(at, Vector3.new(0, -(CatchLogic.STAND + CatchLogic.JUMP_REACH), 0), netRay)
			netGround.y = if hit then hit.Position.Y else nil
			netGround.at = at
			netGround.age = 0
		end
		local feetY = CatchLogic.standing(at, netGround.y).Y - CatchLogic.STAND
		ring.CFrame = CFrame.new(at.X, feetY + 0.06, at.Z) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.8
		local outer, inner = SkillFxLogic.netRim(radius, SkillFxLogic.active(ProfileController.bonus, "wideNet"))
		if outer and inner then
			local rim = ensureNetRim()
			rim.Radius = outer
			rim.InnerRadius = inner
			-- a handle cylinder's axis is its CFrame's Z: turned up, it lies on the disc's top face
			rim.CFrame = CFrame.new(at.X, feetY + 0.14, at.Z) * CFrame.Angles(math.rad(90), 0, 0)
			rim.Visible = true
		elseif netRim then
			netRim.Visible = false
		end
	else
		netGround.at = nil
		if netRing then
			netRing.Transparency = 1
		end
		if netRim then
			netRim.Visible = false
		end
	end
end

-- True while the local player's own runner is out (the FTUE hides its starter-block hint then).
function CatchController.chasing(): boolean
	for part in views do
		if part.Parent and isMine(part) then
			return true
		end
	end
	return false
end

-- The drawn pet of the local player's own runner while it runs (R41 chase: followers keep behind
-- the owner and fade off the camera-to-runner line); nil when there is none or it is freezing.
function CatchController.myRunner(): Model?
	for part, view in views do
		if part.Parent and isMine(part) and not view.shell and part:GetAttribute("State") ~= "freezing" then
			return view.model
		end
	end
	return nil
end

function CatchController.count(): number
	local n = 0
	for _ in views do
		n += 1
	end
	return n
end

-- The drawn pet of a runner part (JUI-01: the rare-chase beacon rides on it); nil before it is
-- built and after the part went.
function CatchController.modelOf(part: BasePart): Model?
	local view = views[part]
	return if view then view.model else nil
end

function CatchController.init()
	folder = Instance.new("Folder")
	folder.Name = "Runners"
	folder.Parent = Workspace
end

-- Studio-only QA hook (CAT-03-AC8 re-check, QA 2026-12-05 eve): `CatchQA` in PlayerScripts.
-- Invoke("draw") -> { ping, rewind, trip (measured pose trip, nil before a pose), cap (the own runner's
-- draw cap last frame), lead (s its last draw was moved ahead of the snapshot buffer; nil: no chase) }.
local function qaHook()
	if not RunService:IsStudio() then
		return
	end
	local ps = player:FindFirstChild("PlayerScripts")
	if not ps then
		return
	end
	local old = ps:FindFirstChild("CatchQA")
	if old then
		old:Destroy()
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "CatchQA"
	qa.OnInvoke = function(cmd: string): any
		if cmd ~= "draw" then
			return nil
		end
		local ping = player:GetNetworkPing()
		local lead: number? = nil
		for part, view in views do
			if isMine(part) then
				lead = view.track.lead
			end
		end
		return { ping = ping, rewind = CatchLogic.rewind(ping), trip = poseTrip, cap = lastCap, lead = lead }
	end
	qa.Parent = ps
end

function CatchController.start(_snapshot: { [string]: any })
	CollectionService:GetInstanceAddedSignal("PetRunner"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("PetRunner"):Connect(drop)
	for _, inst in CollectionService:GetTagged("PetRunner") do
		track(inst)
	end
	-- the owner's re-frozen blocks (rev 27)
	CollectionService:GetInstanceAddedSignal("IceBlock"):Connect(mark)
	CollectionService:GetInstanceRemovedSignal("IceBlock"):Connect(unmark)
	for _, inst in CollectionService:GetTagged("IceBlock") do
		mark(inst)
	end
	RunService.RenderStepped:Connect(step)
	qaHook()
	-- The runner may have streamed out before its reveal. Keep no history of prize ids.
	Net.event("BlockCracked").OnClientEvent:Connect(function(_id, _record, _coins, _isNew, reveal)
		if type(reveal) == "table" and reveal.chased == true then
			caughtThisSession = true
		end
	end)
	Net.event("Notify").OnClientEvent:Connect(function(kind, payload)
		-- no toast when it runs off (audit P3: it competed with the ring's first-chase cue)
		if kind == "catch" and type(payload) == "table" then
			if payload.state == "refrozen" then
				HudController.toast("It froze again! Thaw it before it fades.", "bad")
			elseif payload.state == "lost" then
				HudController.toast("It got away.", "bad")
			end
		end
	end)
end

return CatchController
