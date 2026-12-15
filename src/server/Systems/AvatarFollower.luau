--!strict
-- Ephemeral, server-local display. The live assembly has no link to the character.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Art = require(script.Parent.Parent.Art.HeartwoodAvatar)
local Kill = require(script.Parent.KillSwitch)
local Staff = require(script.Parent.StaffAccess)

local AvatarFollower = {}
local active: { player: Player, stop: () -> () }? = nil
local INTERVAL = 1 / 12

local signal = Instance.new("BindableEvent")

function AvatarFollower.changed(callback: () -> ()): () -> ()
	local subscription = signal.Event:Connect(callback)
	return function()
		subscription:Disconnect()
	end
end

function AvatarFollower.active(): boolean
	return active ~= nil
end

function AvatarFollower.isFollowing(player: Player): boolean
	local current = active
	return current ~= nil and current.player == player
end

local function allowed(player: Player): boolean
	if player.Parent ~= Players or Kill.isOn("staffInGame") then
		return false
	end
	local role = Staff.role(player.UserId)
	return role == "Owner"
end

function AvatarFollower.preview(player: Player): Model?
	return if allowed(player) then Art.build() else nil
end

local TRAIL = Vector3.new(12, 0, 14)
local function goal(
	root: BasePart,
	params: RaycastParams,
	previous: CFrame?,
	dt: number,
	radius: number
): (CFrame, number)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local dir = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	local facing = CFrame.lookAlong(root.Position, dir)
	if previous then
		-- Smooth the bearing, never the chord through the player. Limit
		-- the angular gap even on a hitch so client easing stays outside.
		local localDir = previous:VectorToObjectSpace(dir)
		local turn = math.atan2(-localDir.X, -localDir.Z)
		local cap = math.rad(math.min(30, 300 * dt))
		local alpha = 1 - math.exp(-7 * dt)
		facing = CFrame.new(root.Position)
			* previous.Rotation
			* CFrame.Angles(0, math.clamp(turn * alpha, -cap, cap), 0)
		radius += (TRAIL.Magnitude - radius) * alpha
	end
	-- Keep the centre clear of a trailing camera. If hemmed in, rise above
	-- the character instead of bringing the skirt directly into the camera.
	local offset = facing:VectorToWorldSpace(TRAIL)
	local hit = Workspace:Raycast(root.Position, offset, params)
	local distance = if hit then math.clamp(hit.Distance - 4, 0, radius) else radius
	local lift = 1.75 + math.max(0, 10 - distance)
	return facing + offset.Unit * distance + Vector3.yAxis * lift, distance
end

-- Motion coefficients are sent only with this live assembly. The client
-- knows how to play generic joint curves, never which sculpture they drive.
local v = Vector3.new
local rad = math.pi / 180
local function curve(motor: Motor6D, id: number)
	local n, side = math.abs(id), math.sign(id)
	local phase, frequency, heave = 0, 2.25, 0
	local bias, sine, cosine = Vector3.zero, Vector3.zero, Vector3.zero
	if n == 0 then
		phase, heave = -1.23, 0.48
		sine = v(0.85, 0, 0)
		cosine = v(0, 0.62, 0)
	elseif n <= 3 then
		-- Stagger the fans. The rising stroke lifts and opens the leading
		-- edges, then rolls them back on the return stroke.
		phase = -(n - 1) * 0.28
		bias = v(0, -side * 1.5, 0)
		sine = v(0, 0, side * (6.4 - n * 0.8))
		cosine = v(0, -side * (7.8 - n * 0.55), 0)
	elseif n == 7 then
		phase = -2.1
		sine = v(1.4, 0, 0)
		cosine = v(0, 1.6, 0)
	else
		-- A quiet reach travels from shoulder to elbow and finally fingers.
		frequency = 1.125
		phase = -0.51 * (n - 4) + side * 0.23
		if n == 4 then
			sine = v(3.6, 0, 2.7 * side)
			cosine = v(0, 1.3 * side, 0)
		elseif n == 5 then
			bias = v(4, 0, 0)
			sine = v(5.3, -1.6 * side, 0)
		else
			sine = v(4.2, 0, -3.1 * side)
			cosine = v(0, 3.5 * side, 0)
		end
	end
	motor:SetAttribute("Cycle", v(frequency, phase, heave))
	motor:SetAttribute("Offset", bias * rad)
	motor:SetAttribute("Sine", sine * rad)
	motor:SetAttribute("Cosine", cosine * rad)
end

local function assembly(): Model
	local ids: { [BasePart]: number } = {}
	local pivots: { [number]: Vector3 } = { [0] = v(0, 10, 0) }
	local model = Art.build(function(id, pivot, part)
		ids[part], pivots[id] = id, pivot
	end)
	local anchor = assert(model.PrimaryPart, "missing pivot")
	local hubs: { [number]: BasePart } = {}
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") or part == anchor then
			continue
		end
		local id = ids[part] or 0
		local hub = hubs[id]
		if hub then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = hub, part
			weld.Parent = part
		else
			hubs[id] = part
		end
		part.Anchored = false
	end
	-- Joint frames share model-local axes at rest. Chain each elbow to its
	-- shoulder and each wrist to its elbow, not directly to the torso.
	for id, hub in hubs do
		local parent = if id == 0
			then anchor
			elseif math.abs(id) == 5 or math.abs(id) == 6 then hubs[id - math.sign(id)]
			else hubs[0]
		local joint = Instance.new("Motor6D")
		local pivot = CFrame.new(pivots[id])
		joint.C0 = parent.CFrame:ToObjectSpace(pivot)
		joint.C1 = hub.CFrame:ToObjectSpace(pivot)
		joint.Part0, joint.Part1 = parent, hub
		curve(joint, id)
		joint.Parent = hub
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(model, "JointMotion")
	return model
end

function AvatarFollower.toggle(player: Player): (boolean, string?)
	if not allowed(player) then
		return false, "unavailable"
	end
	local current = active
	if current then
		if current.player ~= player then
			return false, "unavailable"
		end
		current.stop()
		return true, nil
	end
	local character = player.Character
	if not character or not character:IsDescendantOf(Workspace) then
		return false, "unavailable"
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return false, "unavailable"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true

	local model = assembly()
	local anchor = assert(model.PrimaryPart, "missing pivot")
	local initial, radius = goal(root, params, nil, 0, TRAIL.Magnitude)
	model:PivotTo(initial)
	local lastPosition = root.Position
	local pending = 0
	local connection: RBXScriptConnection?
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		active = nil
		model:Destroy()
		signal:Fire()
	end
	active = { player = player, stop = stop }
	model.Parent = Workspace
	connection = RunService.Heartbeat:Connect(function(dt: number)
		pending += dt
		if pending < INTERVAL then
			return
		end
		local step = pending
		pending = 0
		if
			not allowed(player)
			or player.Character ~= character
			or not character:IsDescendantOf(Workspace)
			or humanoid.Parent ~= character
			or humanoid.Health <= 0
			or root.Parent ~= character
			or model.Parent ~= Workspace
			or anchor.Parent ~= model
		then
			stop()
			return
		end
		local jump = (root.Position - lastPosition).Magnitude > 42
		lastPosition = root.Position
		local nextFrame, reach =
			goal(root, params, if jump then nil else anchor.CFrame, step, if jump then TRAIL.Magnitude else radius)
		radius = reach
		anchor.CFrame = nextFrame
	end)
	signal:Fire()
	return true, nil
end
return AvatarFollower
