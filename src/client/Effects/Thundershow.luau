--!strict
-- Server supplies the impact point. No client hit tests, camera motion or global flashes.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WeatherData = require(Shared.Config.WeatherData)
local SkyData = require(Shared.Config.SkyData)

local Thundershow = {}
local active: { [Vector3]: Folder } = {}
local orange = Color3.fromHex("#FF781B")
local blue = Color3.fromHex("#81BFFF")
local white = Color3.fromHex("#F4FAFF")

local function begin(target: Vector3, name: string, seconds: number): Folder
	local old = active[target]
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	active[target] = folder
	folder.Parent = workspace
	task.delay(seconds, function()
		if active[target] == folder then
			active[target] = nil
			folder:Destroy()
		end
	end)
	return folder
end

local function bar(folder: Folder, cf: CFrame, size: Vector3, color: Color3, alpha: number): Part
	local p = Instance.new("Part")
	p.Name = "Arc"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = alpha
	p.CFrame = cf
	p.Size = size
	p.Parent = folder
	return p
end

function Thundershow.warn(target: Vector3, seconds: number, reduced: boolean?, tower: boolean?)
	local folder = begin(target, "ThunderWarning", seconds + 0.25)
	local still = reduced or GuiService.ReducedMotionEnabled
	if tower then
		-- Corona at the conductor. Never show a damage marker on a safe hub strike.
		local violet = Color3.fromHex("#998BFF")
		local core = bar(folder, CFrame.new(target), Vector3.one * 2.4, blue, 0.28)
		if still then
			return
		end
		local charge = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(core, charge, { Size = Vector3.one * 4, Color = white }):Play()
		for i = 1, 3 do
			local pose = CFrame.new(target)
				* CFrame.Angles(0, i * math.pi * 2 / 3, 0)
				* CFrame.Angles(0.38 + 0.12 * i, 0, 0)
			local height = 4 + i
			local streamer =
				bar(folder, pose * CFrame.new(0, height / 2, 0), Vector3.new(0.4, height, 0.4), violet, 0.64)
			TweenService:Create(streamer, charge, { Color = blue, Transparency = 0.12 }):Play()
		end
		return
	end
	local radius = WeatherData.THUNDER.radius
	-- Eight broken bars at the damage boundary. Keep them visible through the countdown.
	for i = 0, 7 do
		local cf = CFrame.new(target) * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0.18, -radius)
		bar(folder, cf, Vector3.new(radius * 0.69, 0.18, 0.38), orange, 0.12)
	end
	-- The two pieces read as an exclamation mark from any ground direction.
	local dot = CFrame.new(target + Vector3.yAxis * 1.2)
	bar(folder, dot, Vector3.new(0.85, 0.85, 0.85), orange, 0.1)
	local stem = bar(folder, dot * CFrame.new(0, 2.3, 0), Vector3.new(0.75, 2.8, 0.75), orange, 0.1)
	if not still then
		TweenService
			:Create(stem, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Color = Color3.fromHex("#FF6338") })
			:Play()
	end
end

function Thundershow.strike(target: Vector3, reduced: boolean?, tower: boolean?, heavy: boolean?)
	local still = reduced or GuiService.ReducedMotionEnabled
	local conductor = tower and not still
	local life = if still then 0.68 elseif conductor then (if heavy then 0.92 else 0.82) elseif heavy then 0.62 else 0.5
	local folder = begin(target, "ThunderStrike", life + 0.05)
	-- One sustained strike through dense fog, then one smooth decay. Field arcs keep their short falloff.
	local fade = TweenInfo.new(
		life,
		if conductor then Enum.EasingStyle.Quart else Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	local width = (if heavy then 3.8 elseif tower then 3.1 else 2.5) * (if still then 0.65 else 1)
	-- One invisible anchor at the conductor holds the entire luminous spine and the local light.
	-- Two camera-facing quads per span. Tower spans overlap to close wedges on the outside of bends.
	local anchor: Part? = nil
	if not still then
		anchor = bar(folder, CFrame.new(target), Vector3.one * 0.1, white, 1)
	end
	local function joint(at: Vector3): Attachment
		local a = Instance.new("Attachment")
		a.Position = at - target
		a.Parent = anchor
		return a
	end
	local function glow(a: Attachment, b: Attachment, w: number, halo: boolean)
		local beam = Instance.new("Beam")
		beam.Attachment0 = a
		beam.Attachment1 = b
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0 = if halo then w * 1.85 else w
		beam.Width1 = beam.Width0
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = if conductor then (if halo then 6 else 26) elseif halo then 1.8 else 7
		beam.Transparency = NumberSequence.new(if halo then (if conductor then 0.62 else 0.78) else 0.04)
		beam.Color = ColorSequence.new(if halo then Color3.fromHex("#458EFF") else white)
		beam.Parent = anchor
		TweenService:Create(beam, fade, { Brightness = 0 }):Play()
	end
	local function segment(a: Vector3, b: Vector3, w: number, color: Color3, spine: boolean?)
		local p = bar(
			folder,
			CFrame.lookAt((a + b) * 0.5, b),
			Vector3.new(w, w, (b - a).Magnitude + w * 0.55),
			color,
			if still then 0.58 elseif spine then 0.42 else 0.045
		)
		TweenService:Create(p, fade, { Transparency = 1 }):Play()
	end

	-- Branch out and down, tapering to ice-blue tips well above the players. Only the trunk
	-- contacts the ground. One decay per strike, with no repeated flashes or full-screen tint.
	local rng = Random.new()
	local angle = rng:NextNumber(0, 2 * math.pi)
	local function fork(start: Vector3)
		angle += rng:NextNumber(1.9, 2.9)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local span = math.min(55, (start.Y - target.Y) * 0.7)
		local elbow = start + (dir * 0.4 - Vector3.yAxis * 0.16) * span
		local bend = elbow + (dir * 0.11 - Vector3.yAxis * 0.43 + side * 0.16) * span
		local tip = bend + (dir * 0.48 - Vector3.yAxis * 0.31 - side * 0.16) * span
		segment(start, elbow, width * 0.48, white)
		segment(elbow, bend, width * 0.34, blue)
		segment(bend, tip, width * 0.18, blue)
	end
	local sky = math.max(SkyData.LAYERS[1].altitude[1] + SkyData.THICK, target.Y + 185)
	local steps = if still then 8 else 13
	local last = target
	local previous = if anchor then joint(target) else nil
	for i = 1, steps do
		local t = i / steps
		local h = (sky - target.Y) * t ^ 1.75
		local spread = math.min(h * 0.38, 21)
		local nextPoint = target + Vector3.new(rng:NextNumber(-spread, spread), h, rng:NextNumber(-spread, spread))
		local w = width * (0.92 + t * 0.27)
		if previous then
			local overlap = if conductor then (nextPoint - last).Unit * w * 0.7 else Vector3.zero
			local start = if conductor and i > 1 then joint(last - overlap) else previous
			local nextJoint = joint(nextPoint + overlap)
			glow(start, nextJoint, w, true)
			glow(start, nextJoint, w, false)
			-- A narrow solid centre keeps the spine readable from below, where a camera-facing
			-- ribbon can be almost edge-on or lost in fog. Only the single tower needs this.
			if conductor then
				segment(last, nextPoint, w * 0.64, white, true)
			end
			previous = nextJoint
		else
			segment(last, nextPoint, w, blue)
		end
		if not still and (i == 4 or i == 6 or i == 9 or (heavy and i == 11)) then
			fork(nextPoint)
		end
		last = nextPoint
	end
	if anchor then
		-- A single soft, stationary flare. Never expand solid geometry over the rod or player.
		local flare = Instance.new("ParticleEmitter")
		flare.Enabled = false
		flare.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		flare.LightEmission = 1
		flare.LightInfluence = 0
		flare.Brightness = 5
		flare.Color = ColorSequence.new(white, blue)
		flare.Lifetime = NumberRange.new(life)
		flare.Speed = NumberRange.new(0)
		flare.Size = NumberSequence.new(width * 4, width * 6)
		flare.Transparency = NumberSequence.new(0, 1)
		flare.Parent = anchor
		flare:Emit(1)
		local light = Instance.new("PointLight")
		light.Shadows = false
		light.Color = blue
		light.Brightness = if heavy then 4.5 else 3.5
		light.Range = if heavy then 36 else 27
		light.Parent = anchor
		local decay = TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(light, decay, { Brightness = 0 }):Play()
	end
end

function Thundershow.clear()
	for _, folder in active do
		folder:Destroy()
	end
	table.clear(active)
end
return Thundershow
