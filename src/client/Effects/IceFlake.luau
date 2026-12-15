--!strict
-- Local feedback for an intermediate split. The focus model owns the entire effect.
local RunService = game:GetService("RunService")
local FocusFrame = require(game:GetService("ReplicatedStorage").Shared.Logic.FocusFrame)

local IceFlake = {}
local LIFE = 0.24
local CREVICE = Color3.fromRGB(18, 84, 139)
local WHITE = Color3.fromRGB(248, 255, 255)

local function wedge(holder: Folder, name: string, color: Color3): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Transparency = 1
	p.Parent = holder
	return p
end

function IceFlake.play(parent: Model, face: FocusFrame.Face, point: Vector3, tangent: Vector3, width: number)
	if not parent.Parent then
		return
	end
	local n = face.n
	local rel = point - face.centre
	local x, y = rel:Dot(face.u), rel:Dot(face.v)
	local dx, dy = face.hw - math.abs(x), face.hh - math.abs(y)
	local horizontal = dx <= dy
	local edge = if horizontal then face.u else face.v
	local along = if horizontal then face.v else face.u
	local coord = if horizontal then x else y
	local lateral = if horizontal then y else x
	local limit = if horizontal then face.hh else face.hw
	local out = edge * (if coord < 0 or (coord == 0 and tangent:Dot(edge) < 0) then -1 else 1)
	local scale = math.min(face.hw, face.hh)
	local run = math.max(0, math.min(dx, dy))
	local stroke = math.clamp(width * 0.43, scale * 0.031, scale * 0.058)
	local grain = if tangent:Dot(along) < 0 then -1 else 1
	-- Very near an edge, follow its grain for a short distance so the release still reads.
	local skim = math.max(0, scale * 0.25 - run)
	if limit - lateral * grain < run * 0.38 + skim then
		grain = -grain
	end
	-- Keep the crack behind the next layer's rim (0.05 studs). Bound both forks to the face.
	local start = point + n * 0.018
	local function at(t: number, bend: number): Vector3
		local offset = math.clamp(lateral + grain * (bend * run + skim * t), -limit, limit) - lateral
		return start + out * (run * t) + along * offset
	end
	local a, b, tip = at(0.31, 0.13), at(0.66, 0.04), at(1, 0.26)
	local holder = Instance.new("Folder")
	holder.Name = "IceFlake"
	local cuts = {}
	local function cut(from: Vector3, to: Vector3, weight: number, delay: number, duration: number)
		local delta = to - from
		if delta.Magnitude < 0.01 then
			return
		end
		local dir = delta.Unit
		-- The wedge's broad end (+Z) rests on the previous point, the tip (-Z) leads.
		table.insert(cuts, {
			part = wedge(holder, "Fissure", CREVICE),
			frame = CFrame.fromMatrix(from, n, n:Cross(dir)),
			length = delta.Magnitude,
			width = stroke * weight,
			delay = delay,
			duration = duration,
		})
	end
	cut(start, a, 1, 0, 0.032)
	cut(a, b, 0.78, 0.032, 0.036)
	cut(b, tip, 0.53, 0.068, 0.038)
	cut(a, at(0.52, 0.38) - out * (skim * 0.23), 0.51, 0.039, 0.042)
	cut(b, at(0.84, -0.15) - out * (skim * 0.14), 0.4, 0.074, 0.033)
	local glint = wedge(holder, "Glint", WHITE)
	glint.Material = Enum.Material.Neon
	-- A frosted lip and a saturated underside stay distinct against lit glacier ice.
	local near = wedge(holder, "Peel", WHITE)
	near.Material = Enum.Material.Neon
	local far = wedge(holder, "Facet", Color3.fromRGB(23, 126, 184))
	local size = math.clamp(width * 2.1, scale * 0.23, scale * 0.36)
	near.Size = Vector3.new(0.018, size * 0.46, size)
	far.Size = Vector3.new(0.018, size * 0.3, size * 0.74)
	local axis = (out + along * (0.66 * grain)).Unit
	local hinge = CFrame.fromMatrix(start, n, axis:Cross(n))
	holder.Parent = parent
	local born = os.clock()
	task.spawn(function()
		while holder.Parent and parent.Parent do
			local t = os.clock() - born
			if t >= LIFE then
				break
			end
			local fade = math.clamp((t - 0.1) / 0.078, 0, 1)
			glint.Transparency = 1
			for i, c in cuts do
				local progress = (t - c.delay) / c.duration
				if progress > 0 then
					local length = c.length * math.min(progress, 1)
					c.part.Size = Vector3.new(0.012, c.width, math.max(length, 0.005))
					c.part.CFrame = c.frame * CFrame.new(0, c.width / 2, -length / 2)
					c.part.Transparency = 0.16 + 0.84 * fade
					if i <= 3 and progress < 1 then
						local light = math.min(length, stroke * 3)
						glint.Size = Vector3.new(0.008, stroke * 1.25, math.max(light, 0.005))
						glint.CFrame = c.frame * CFrame.new(0.012, 0, -length + light / 2)
						glint.Transparency = 0.24 + 0.76 * fade
					end
				end
			end
			-- Peel off the cut, folding two unequal triangular faces along a shared spine.
			local p = math.clamp((t - 0.024) / (LIFE - 0.024), 0, 1)
			if p > 0 then
				local lift = 1 - (1 - p) ^ 2
				-- Carry the flake clear of the contact spark before it turns edge-on.
				local root = hinge * CFrame.new(size * p, 0, size * lift * 1.18) * CFrame.Angles(0, p * 1.48, 0)
				near.CFrame = root * CFrame.new(0, size * 0.23, size * 0.5)
				far.CFrame = root * CFrame.Angles(0, 0, math.pi - lift * 0.61) * CFrame.new(0, size * 0.15, size * 0.37)
				local opacity = math.min(1, p * 10, (1 - p) * 1.85)
				near.Transparency = 1 - 0.62 * opacity
				far.Transparency = 1 - 0.72 * opacity
			end
			RunService.Heartbeat:Wait()
		end
		holder:Destroy()
	end)
end

return IceFlake
