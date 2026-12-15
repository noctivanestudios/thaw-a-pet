--!strict
-- Northern lights (WTH-01; the owner's design of 2026-12-04: lines of tall square pillars in one high
-- layer above the clouds, chessboard steps, each pillar emerald at the bottom fading to blue-violet and
-- flickering on its own). Config/AuroraData, Logic/AuroraLogic, checked offline by tests/Aurora.spec.luau;
-- reasoning: docs/notes/AURORA.md.
--
-- A pillar is drawn as untextured beams on its faces: the two side faces that face the player (the rig
-- follows the camera, so the player is always near its centre) and, when near enough to be seen from below,
-- its bottom face, an emerald square. A side face is one beam from the face's bottom edge to its top edge,
-- as wide as the cell: colour and transparency run up it (emerald, ~75 % opaque, to blue-violet, faded
-- out). Flicker: one loop at 10 Hz updates 1/SLICES of the pillars each tick from precomputed periods and
-- phases (no allocation). Low effects draws fewer lines (spread over the whole sky).
-- Phones (Codex audit 2026-12-04 #13): no pillar is built in one frame with the rest; while the aurora
-- shows, each 10 Hz tick builds at most BUILD_PER_TICK of the pillars the current setting draws, and each
-- pillar is built once: switching Low effects only enables or disables built beams (the missing ones of
-- the fuller set are built over the next ticks).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AuroraData = require(ReplicatedStorage.Shared.Config.AuroraData)
local AuroraLogic = require(ReplicatedStorage.Shared.Logic.AuroraLogic)

local Aurora = {}

type Built = {
	pillar: AuroraLogic.Pillar,
	beams: { Beam },
	on: boolean, -- its beams are enabled
}

local BUILD_PER_TICK = 60

local built: { Built } = {}
local rigPart: BasePart = nil :: any
local shown = false
local lowFx = false
local slice = 0
local lastFade = -1
local made: { [number]: boolean } = {} -- pillar index -> built
local cursor = 1 -- the next pillar index to consider building

local UP = Vector3.yAxis

local COLOR = (function()
	local points = {}
	for _, k in AuroraData.COLORS do
		table.insert(points, ColorSequenceKeypoint.new(k.t, k.color))
	end
	return ColorSequence.new(points)
end)()
local ALPHA = (function()
	local points = {}
	for _, k in AuroraData.ALPHA do
		table.insert(points, NumberSequenceKeypoint.new(k.t, k.a))
	end
	return NumberSequence.new(points)
end)()
local BOTTOM_COLOR = ColorSequence.new(AuroraData.COLORS[1].color)
local BOTTOM_ALPHA = NumberSequence.new(AuroraData.BOTTOM_FACE_ALPHA)

local function attach(pos: Vector3, along: Vector3, across: Vector3): Attachment
	local a = Instance.new("Attachment")
	-- a beam runs along the attachments' X axis; its width runs along their Y axis
	a.CFrame = CFrame.fromMatrix(pos, along, across)
	a.Parent = rigPart
	return a
end

local function beam(a0: Attachment, a1: Attachment, width: number, color: ColorSequence, alpha: NumberSequence): Beam
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.FaceCamera = false
	b.Segments = 1
	b.Width0 = width
	b.Width1 = width
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Brightness = 0
	b.Color = color
	b.Transparency = alpha
	b.Enabled = false
	b.Parent = rigPart
	return b
end

local function buildPillar(p: AuroraLogic.Pillar): Built
	local beams = {}
	local cell = p.size
	local half = cell / 2
	local top = UP * p.height
	local drawX, drawZ = AuroraLogic.faces(p)
	-- the X side face (normal along X) spans Z; the Z side face spans X
	if drawX then
		local fx = p.base + Vector3.new(p.faceX * half, 0, 0)
		local b1 = beam(attach(fx, UP, Vector3.zAxis), attach(fx + top, UP, Vector3.zAxis), cell, COLOR, ALPHA)
		b1.Name = `Aurora_{p.line}_x`
		table.insert(beams, b1)
	end
	if drawZ then
		local fz = p.base + Vector3.new(0, 0, p.faceZ * half)
		local b2 = beam(attach(fz, UP, Vector3.xAxis), attach(fz + top, UP, Vector3.xAxis), cell, COLOR, ALPHA)
		b2.Name = `Aurora_{p.line}_z`
		table.insert(beams, b2)
	end
	if p.bottom then
		local b3 = beam(
			attach(p.base - Vector3.new(half, 0, 0), Vector3.xAxis, Vector3.zAxis),
			attach(p.base + Vector3.new(half, 0, 0), Vector3.xAxis, Vector3.zAxis),
			cell,
			BOTTOM_COLOR,
			BOTTOM_ALPHA
		)
		b3.Name = `Aurora_{p.line}_bottom`
		table.insert(beams, b3)
	end
	return { pillar = p, beams = beams, on = false }
end

local function setOn(b: Built)
	local on = shown and AuroraLogic.drawn(b.pillar, lowFx)
	if on ~= b.on then
		b.on = on
		for _, x in b.beams do
			x.Enabled = on
		end
	end
end

-- Builds up to BUILD_PER_TICK more of the pillars the current setting draws.
local function grow()
	local list = AuroraLogic.pillars()
	local count = 0
	while cursor <= #list and count < BUILD_PER_TICK do
		local i = cursor
		cursor += 1
		local p = list[i]
		if not made[i] and AuroraLogic.drawn(p, lowFx) then
			made[i] = true
			local b = buildPillar(p)
			table.insert(built, b)
			setOn(b)
			count += 1
		end
	end
	if count > 0 then
		lastFade = -1 -- the new pillars take their brightness this tick
	end
end

function Aurora.build(rig: BasePart)
	rigPart = rig
end

function Aurora.show(on: boolean)
	shown = on
	for _, b in built do
		setOn(b)
	end
end

function Aurora.setLow(low: boolean)
	if low == lowFx then
		return
	end
	lowFx = low
	cursor = 1 -- a fuller set builds its missing pillars over the next ticks
	for _, b in built do
		setOn(b)
	end
end

-- For checks: pillars still to build for the current setting.
function Aurora.pending(): number
	local n = 0
	for i, p in AuroraLogic.pillars() do
		n += if not made[i] and AuroraLogic.drawn(p, lowFx) then 1 else 0
	end
	return n
end

-- For checks: enabled beams.
function Aurora.beamCount(): number
	local n = 0
	for _, b in built do
		for _, x in b.beams do
			n += if x.Enabled then 1 else 0
		end
	end
	return n
end

-- 10 Hz while shown. `fade` is 0..1 (weather x night). Updates one slice of the pillars per tick; when the
-- fade itself changes (dusk, dawn, a weather blend) every pillar follows at once. Owner 2026-12-10: a pillar
-- that would stand in a tall landmark or show in front of it from the camera fades out
-- (AuroraLogic.keepClear, Config/SkyData.KEEP_CLEAR: the Heartwood's tree).
function Aurora.update(fade: number)
	if not shown then
		return
	end
	grow()
	local t = os.clock()
	local all = math.abs(fade - lastFade) > 0.01
	if all then
		lastFade = fade
	end
	slice = (slice + 1) % AuroraData.SLICES
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	local rig = rigPart.Position
	for i, b in built do
		if b.on and (all or i % AuroraData.SLICES == slice) then
			local p = b.pillar
			local v = AuroraLogic.brightness(p, t, fade)
			if eye then
				v *= AuroraLogic.keepClear(rig + p.base, p.size, eye)
			end
			for _, x in b.beams do
				x.Brightness = v
			end
		end
	end
end

return Aurora
