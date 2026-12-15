--!strict
-- Generic client-side procedural joints. Coefficients live only on tagged
-- atomic assemblies. A streamed-out model owns no lingering animation loop.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TAG = "JointMotion"
local active: { [Instance]: RBXScriptConnection } = {}

local function remove(instance: Instance)
	local link = active[instance]
	if link then
		link:Disconnect()
		active[instance] = nil
	end
end

local function bind(instance: Instance): boolean
	if active[instance] or not instance:IsA("Model") or not instance:IsDescendantOf(Workspace) then
		return true
	end
	local root = instance.PrimaryPart
	if not root then
		return false
	end
	local curves = {}
	local base: Motor6D? = nil
	for _, joint in instance:GetDescendants() do
		if not joint:IsA("Motor6D") then
			continue
		end
		local cycle = joint:GetAttribute("Cycle")
		local offset = joint:GetAttribute("Offset")
		local sine = joint:GetAttribute("Sine")
		local cosine = joint:GetAttribute("Cosine")
		if not joint.Part0 or not joint.Part1 or not cycle or not offset or not sine or not cosine then
			return false
		end
		if joint.Part0 == root then
			base = joint
		end
		table.insert(curves, {
			joint = joint,
			cycle = cycle :: Vector3,
			offset = offset :: Vector3,
			sine = sine :: Vector3,
			cosine = cosine :: Vector3,
		})
	end
	if not base then
		return false
	end
	local rootJoint = base
	local smooth, bank, culled = root.CFrame, 0, false
	active[instance] = RunService.PreSimulation:Connect(function(dt)
		if root.Parent ~= instance or not instance:IsDescendantOf(Workspace) then
			remove(instance)
			return
		end
		local target = root.CFrame
		local camera = Workspace.CurrentCamera
		if not camera or (camera.CFrame.Position - target.Position).Magnitude > 350 then
			if not culled then
				rootJoint.Transform = CFrame.identity
				culled = true
			end
			return
		end
		if culled or (target.Position - smooth.Position).Magnitude > 32 then
			culled = false
			smooth, bank = target, 0
		end
		-- Ease the sparse network samples in world space. The corrective
		-- displacement belongs to the first joint, never the replicated root.
		smooth = smooth:Lerp(target, 1 - math.exp(-13 * dt))
		local drift = smooth:ToObjectSpace(target)
		local lean = math.clamp(-0.04 * drift.X + 0.2 * drift.LookVector.X, -0.095, 0.095)
		bank += (lean - bank) * (1 - math.exp(-5 * dt))
		local t = Workspace:GetServerTimeNow()
		for _, c in curves do
			local phase = t * c.cycle.X + c.cycle.Y
			local a = math.sin(phase)
			local r = c.offset + c.sine * a + c.cosine * math.cos(phase)
			local joint = c.joint
			if joint == rootJoint then
				local origin = joint.C0
				joint.Transform = origin:Inverse()
					* drift:Inverse()
					* CFrame.new(0, c.cycle.Z * a, 0)
					* origin
					* CFrame.Angles(r.X, r.Y, r.Z + bank)
			else
				joint.Transform = CFrame.Angles(r.X, r.Y, r.Z)
			end
		end
	end)
	return true
end

local function add(instance: Instance)
	if not bind(instance) then
		-- One retry for a tag arriving ahead of references or attributes.
		task.delay(0.25, function()
			if instance:HasTag(TAG) then
				bind(instance)
			end
		end)
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
for _, instance in CollectionService:GetTagged(TAG) do
	add(instance)
end
