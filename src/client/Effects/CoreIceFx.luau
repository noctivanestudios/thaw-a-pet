--!strict
-- Core Ice in the world, on every client (GAME_SPEC R12 rev 147 (a), (c), (d), §7, §13; COR-02). It reads
-- the Workspace attributes Systems/CoreIce publishes; the server decides everything.
--
-- * Announcement (CoreIceSoon, 20 s): the crater's ice glows (a pale disc with one light, pulsing) and
--   cracks (thin glowing cracks grow from the centre until the rise). Gone at the rise.
-- * Court ring (CoreIceProgress): RING_SEGMENTS flat segments of light round the crater at RING_RADIUS,
--   lit in order as the block's shared melt grows, while one stands. Evenly spaced on purpose: an event
--   stage (attribute Architectural), like the crater's octagonal rim.
-- * Phase bursts (CoreIcePhase): when the phase steps up, the block throws its shell chunks
--   (Effects/IceBreak; the crack itself is IceController's burst) and the Heat Tower's coil glows step up
--   one stage each (CoilGlow1..3 brighten in turn, all three at the crack), back to their colour
--   RESTORE seconds after the event.
-- Low effects: no light and no pulse; the ring and the bursts stay (they carry the progress). Every
-- part is local, anchored, never collides, queries or touches, casts no shadow; budget (§13): the ring
-- 24 parts, the announcement 1 disc + CRACKS parts + 1 light.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HubLayout = require(Shared.HubLayout)
local Theme = require(Shared.Theme)
local IceBreak = require(script.Parent.IceBreak)

local CoreIceFx = {}

CoreIceFx.RING_SEGMENTS = 24
CoreIceFx.RING_RADIUS = 22 -- studs: outside the crater rim's corner stones (about 20), inside the court (28)
CoreIceFx.SEGMENT = Vector3.new(4.4, 0.16, 0.9) -- length along the ring, height, width
CoreIceFx.CRACKS = 7
CoreIceFx.GLOW_RADIUS = 11 -- the announcement's glow disc on the crater ice (the rim is at 16)
CoreIceFx.RESTORE = 4 -- seconds the tower's coils stay lit after the event ends
CoreIceFx.STAGES = 3

local RING_OFF = Color3.fromRGB(196, 214, 228)
local RING_ON = Theme.world.iceDefault
local COIL_LIT = Theme.GLOW.coinsGlow

local folder: Folder? = nil
local ring: { BasePart } = {}
local soonParts: { Instance } = {}
local soonConn: RBXScriptConnection? = nil
local coils: { [BasePart]: Color3 } = {} -- the tower's coil glows lit now -> their own colour
local stage = 0
local lowFx: () -> boolean = function()
	return false
end

local function root(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	local made = Instance.new("Folder")
	made.Name = "CoreIceFx"
	made.Parent = Workspace
	folder = made
	return made
end

local function plain(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

-- The ground's height under a point near the crater (the hub's ground layers), or the centre's.
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local function groundAt(x: number, z: number): number
	local world = Workspace:FindFirstChild("World")
	if world then
		params.FilterDescendantsInstances = { world }
		local hit = Workspace:Raycast(Vector3.new(x, HubLayout.CORE_CENTER.Y + 30, z), Vector3.new(0, -60, 0), params)
		if hit then
			return hit.Position.Y
		end
	end
	return HubLayout.CORE_CENTER.Y
end

-- The court ring (built at the rise, gone at the end).
local function buildRing()
	if #ring > 0 then
		return
	end
	local parent = root()
	local c = HubLayout.CORE_CENTER
	local n = CoreIceFx.RING_SEGMENTS
	for i = 1, n do
		-- clockwise from the north (-Z), so the ring fills like a clock hand from the gate side
		local a = (i - 0.5) / n * 2 * math.pi
		local x, z = c.X + math.sin(a) * CoreIceFx.RING_RADIUS, c.Z - math.cos(a) * CoreIceFx.RING_RADIUS
		local p = Instance.new("Part")
		p.Name = `Ring{i}`
		plain(p)
		p.Size = CoreIceFx.SEGMENT
		p.Material = Enum.Material.SmoothPlastic
		p.Color = RING_OFF
		p.Transparency = 0.45
		local y = groundAt(x, z) + CoreIceFx.SEGMENT.Y / 2 + 0.02
		-- the segment's length runs along the ring (tangent)
		p.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, -a, 0)
		p:SetAttribute("Architectural", "event ring")
		p.Parent = parent
		ring[i] = p
	end
end

local function clearRing()
	for _, p in ring do
		p:Destroy()
	end
	table.clear(ring)
end

-- Lights the ring's first floor(progress x segments) segments.
local function fillRing(progress: number)
	local lit = math.floor(math.clamp(progress, 0, 1) * #ring + 1e-6)
	for i, p in ring do
		local on = i <= lit
		p.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = if on then RING_ON else RING_OFF
		p.Transparency = if on then 0 else 0.45
	end
end

local function clearSoon()
	local conn = soonConn
	if conn then
		conn:Disconnect()
		soonConn = nil
	end
	for _, inst in soonParts do
		inst:Destroy()
	end
	table.clear(soonParts)
end

-- The announcement: the crater ice glows and cracks until `riseAt` (server time).
local function buildSoon(riseAt: number)
	clearSoon()
	local parent = root()
	local c = HubLayout.CORE_CENTER
	local floorY = groundAt(c.X, c.Z)
	local low = lowFx()
	local disc = Instance.new("Part")
	disc.Name = "SoonGlow"
	plain(disc)
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(0.12, CoreIceFx.GLOW_RADIUS * 2, CoreIceFx.GLOW_RADIUS * 2)
	disc.CFrame = CFrame.new(c.X, floorY + 0.08, c.Z) * CFrame.Angles(0, 0, math.rad(90))
	disc.Material = Enum.Material.Neon
	disc.Color = RING_ON
	disc.Transparency = 0.7
	disc.Parent = parent
	table.insert(soonParts, disc)
	if not low then
		local light = Instance.new("PointLight")
		light.Color = RING_ON
		light.Range = 24
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = disc
	end
	-- cracks: thin glowing lines from near the centre outwards at uneven angles and lengths
	local rng = Random.new(math.floor(riseAt))
	local cracks: { { part: BasePart, dir: Vector3, from: Vector3, length: number } } = {}
	for k = 1, CoreIceFx.CRACKS do
		local a = (k + rng:NextNumber() * 0.7) / CoreIceFx.CRACKS * 2 * math.pi
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local p = Instance.new("Part")
		p.Name = `SoonCrack{k}`
		plain(p)
		p.Material = Enum.Material.Neon
		p.Color = Theme.world.frost
		p.Size = Vector3.new(0.18, 0.06, 0.1)
		local from = Vector3.new(c.X, floorY + 0.16, c.Z) + dir * (0.8 + rng:NextNumber() * 1.5)
		p.CFrame = CFrame.lookAt(from, from + dir)
		p.Parent = parent
		table.insert(soonParts, p)
		table.insert(cracks, { part = p :: BasePart, dir = dir, from = from, length = 5 + rng:NextNumber() * 6 })
	end
	local startAt = Workspace:GetServerTimeNow()
	local span = math.max(1, riseAt - startAt)
	soonConn = RunService.Heartbeat:Connect(function()
		local t = math.clamp((Workspace:GetServerTimeNow() - startAt) / span, 0, 1)
		for _, ck in cracks do
			local len = math.max(0.1, ck.length * t)
			ck.part.Size = Vector3.new(0.18, 0.06, len)
			ck.part.CFrame = CFrame.lookAt(ck.from + ck.dir * (len / 2), ck.from + ck.dir * len)
		end
		if not low then
			disc.Transparency = 0.55 + 0.2 * math.cos(os.clock() * (2 + 4 * t))
		end
	end)
end

-- The Heat Tower's coil glows (world/Hub HeatTower CoilGlow1..3), found when needed.
local function coil(k: number): BasePart?
	local world = Workspace:FindFirstChild("World")
	local tower = world and world:FindFirstChild("HeatTower", true)
	local part = tower and tower:FindFirstChild(`CoilGlow{k}`)
	return if part and part:IsA("BasePart") then part else nil
end

-- Steps the tower's glow to `to` stages lit (0: every coil back to its colour).
local function setStage(to: number)
	to = math.clamp(to, 0, CoreIceFx.STAGES)
	if to == 0 then
		for part, color in coils do
			if part.Parent then
				part.Color = color
			end
		end
		table.clear(coils)
	else
		for k = 1, to do
			local part = coil(k)
			if part and not coils[part] then
				coils[part] = part.Color
				part.Color = COIL_LIT
			end
		end
	end
	stage = to
end

-- The live Core Ice block's hitbox (the IceBlock of Kind "core" not yet cracked), or nil.
local function corePart(): BasePart?
	for _, inst in CollectionService:GetTagged("IceBlock") do
		if inst:IsA("BasePart") and inst:GetAttribute("Kind") == "core" and inst:GetAttribute("Cracked") ~= true then
			return inst
		end
	end
	return nil
end

local shownSoon: number? = nil
local lastPhase = 0
local wasLive = false

-- One pass over the attributes (on every change and on the controller's tick).
local signal: Folder? = nil
local initialized = false

local function beacon(rising: boolean)
	local center = HubLayout.CORE_CENTER
	local at = Vector3.new(center.X, groundAt(center.X, center.Z) + 0.3, center.Z)
	local quiet = lowFx() or GuiService.ReducedMotionEnabled
	local group = Instance.new("Folder")
	group.Name = "CoreBeacon"
	group.Parent = root()
	signal = group
	local function column(height: number): Attachment
		local a = Instance.new("Attachment")
		a.Parent = ring[1]
		a.WorldPosition = at + Vector3.yAxis * height
		return a
	end
	local foot, sky = column(2), column(158)
	for i = 1, if quiet then 1 else 2 do
		local outer = i == 2
		local b = Instance.new("Beam")
		b.Attachment0 = foot
		b.Attachment1 = sky
		b.FaceCamera = true
		b.LightEmission = 0.85
		b.LightInfluence = 0
		b.Width0 = if outer then 15 else 5
		b.Width1 = if outer then 32 else 1.5
		b.Color = ColorSequence.new(Color3.fromRGB(214, 254, 255), Color3.fromRGB(71, 169, 255))
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.08, if outer then 0.76 else 0.23),
			NumberSequenceKeypoint.new(0.64, if outer then 0.89 else 0.51),
			NumberSequenceKeypoint.new(1, 1),
		})
		b.Segments = 12
		b.Parent = group
	end
	if not rising or quiet then
		return
	end
	-- Two fast, fading fronts on the crater floor. No collision, sound or change to aiming.
	for i = 1, 2 do
		task.delay((i - 1) * 0.18, function()
			if signal ~= group then
				return
			end
			local pulse = Instance.new("Part")
			plain(pulse)
			pulse.Name = "RiseWave"
			pulse.Shape = Enum.PartType.Cylinder
			pulse.Material = Enum.Material.Neon
			pulse.Color = if i == 1 then RING_ON else Color3.fromRGB(187, 246, 255)
			pulse.Size = Vector3.new(0.16, 8, 8)
			pulse.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
			pulse.Transparency = 0.58
			pulse.Parent = group
			local wave = TweenService:Create(
				pulse,
				TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.16, 127, 127), Transparency = 1 }
			)
			wave.Completed:Once(function()
				pulse:Destroy()
			end)
			wave:Play()
		end)
	end
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local power = 0.14 * math.clamp(1 - (cam.CFrame.Position - at).Magnitude / 220, 0, 1)
	if power <= 0 then
		return
	end
	local start = os.clock()
	RunService:BindToRenderStep("CoreIceLift", Enum.RenderPriority.Camera.Value + 1, function()
		local t = (os.clock() - start) / 0.38
		if t >= 1 or signal ~= group or Workspace.CurrentCamera ~= cam or cam.CameraType ~= Enum.CameraType.Custom then
			RunService:UnbindFromRenderStep("CoreIceLift")
			return
		end
		cam.CFrame += Vector3.yAxis * (power * math.sin(t * math.pi * 4) * (1 - t) ^ 2)
	end)
end

function CoreIceFx.update()
	local isLive = Workspace:GetAttribute("CoreIceLive") == true
	local soon = Workspace:GetAttribute("CoreIceSoon")
	local now = Workspace:GetServerTimeNow()
	-- the announcement
	if not isLive and type(soon) == "number" and soon > now then
		if shownSoon ~= soon then
			shownSoon = soon
			buildSoon(soon)
		end
	elseif shownSoon ~= nil then
		shownSoon = nil
		clearSoon()
	end
	-- the ring and the phases
	if isLive then
		local phase = Workspace:GetAttribute("CoreIcePhase")
		if not wasLive then
			-- a player who joins mid-event sees the phase it is in, without the bursts already past
			wasLive = true
			lastPhase = if type(phase) == "number" then phase else 1
			setStage(lastPhase - 1)
			buildRing()
			beacon(initialized)
		end
		local progress = Workspace:GetAttribute("CoreIceProgress")
		fillRing(if type(progress) == "number" then progress else 0)
		if type(phase) == "number" and phase > lastPhase then
			local part = corePart()
			for _ = lastPhase + 1, phase do
				if part then
					pcall(IceBreak.play, part.CFrame, part.Size, Theme.world.iceDefault, Theme.world.frost)
				end
			end
			lastPhase = phase
			setStage(phase - 1)
		end
	elseif wasLive then
		wasLive = false
		if signal then
			signal:Destroy()
			signal = nil
		end
		local progress = Workspace:GetAttribute("CoreIceProgress")
		-- cracked: the last stage lights and the full ring shows for a moment; faded: back at once
		local cracked = type(progress) == "number" and progress >= 1
		if cracked or stage > 0 then
			setStage(if cracked then CoreIceFx.STAGES else stage)
			fillRing(if cracked then 1 else 0)
		end
		local endedAt = os.clock()
		task.delay(CoreIceFx.RESTORE, function()
			if not wasLive and os.clock() - endedAt >= CoreIceFx.RESTORE - 0.05 then
				setStage(0)
				clearRing()
			end
		end)
	end
end

-- What is shown now (Studio checks).
function CoreIceFx.state(): { ring: number, lit: number, soon: number, stage: number }
	local lit = 0
	for _, p in ring do
		if p.Material == Enum.Material.Neon then
			lit += 1
		end
	end
	return { ring = #ring, lit = lit, soon = #soonParts, stage = stage }
end

-- `isLowFx`: whether the Low effects setting is on (Controllers/SettingsController).
function CoreIceFx.start(isLowFx: () -> boolean)
	lowFx = isLowFx
	for _, name in { "CoreIceLive", "CoreIceSoon", "CoreIceProgress", "CoreIcePhase" } do
		Workspace:GetAttributeChangedSignal(name):Connect(function()
			local ok, err = pcall(function()
				CoreIceFx.update()
			end)
			if not ok then
				warn(`[coreIceFx] {err}`)
			end
		end)
	end
	CoreIceFx.update()
	initialized = true
end

return CoreIceFx
