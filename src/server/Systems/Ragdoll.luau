--!strict
-- HP-01. The caller sets BreakJointsOnDeath=false at spawn. All transient state belongs to this rig.
local Ragdoll = {}
local MARKER = "HP01Ragdoll"
type Joint = Motor6D | AnimationConstraint

local function parts(joint: Joint): (BasePart?, BasePart?)
	if joint:IsA("Motor6D") then
		return joint.Part0, joint.Part1
	end
	local first, second = joint.Attachment0, joint.Attachment1
	local a, b = first and first.Parent, second and second.Parent
	if a and a:IsA("BasePart") and b and b:IsA("BasePart") then
		return a, b
	end
	return nil, nil
end

-- Luau requires narrowing the union before writing a shared property.
local function setEnabled(joint: Joint, enabled: boolean)
	if joint:IsA("Motor6D") then
		joint.Enabled = enabled
		return
	end
	joint.Enabled = enabled
end

local function attachment(part: BasePart, offset: CFrame): Attachment
	local point = Instance.new("Attachment")
	point.Name = MARKER
	point.CFrame = offset
	point.Parent = part
	return point
end

local function link(folder: Folder, joint: Joint, a: BasePart, b: BasePart, points: { Attachment })
	local socket = Instance.new("BallSocketConstraint")
	if joint:IsA("AnimationConstraint") then
		socket.Attachment0 = joint.Attachment0
		socket.Attachment1 = joint.Attachment1
	else
		local first = attachment(a, joint.C0)
		local second = attachment(b, joint.C1)
		table.insert(points, first)
		table.insert(points, second)
		socket.Attachment0 = first
		socket.Attachment1 = second
	end
	socket.LimitsEnabled = true
	socket.UpperAngle = if joint.Name == "Neck" then 30 else 70
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -40
	socket.TwistUpperAngle = 40
	socket.Parent = folder

	local ignore = Instance.new("NoCollisionConstraint")
	ignore.Part0 = a
	ignore.Part1 = b
	ignore.Parent = folder
end

function Ragdoll.fall(character: Model, duration: number, lethal: boolean)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or (humanoid.Health <= 0 and not lethal) then
		return
	end
	local active = character:FindFirstChild(MARKER)
	if active then
		if lethal then
			active:SetAttribute("Lethal", true)
		end
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = MARKER
	folder.Parent = character
	local platform, rotate, neck = humanoid.PlatformStand, humanoid.AutoRotate, humanoid.RequiresNeck
	humanoid.RequiresNeck = false
	humanoid.AutoRotate = false
	humanoid.PlatformStand = true

	local joints: { Joint } = {}
	local points: { Attachment } = {}
	local collisions: { [BasePart]: boolean } = {}
	local sockets: { [Instance]: Instance } = {}
	local descendants = character:GetDescendants()
	for _, item in descendants do
		if item:IsA("BallSocketConstraint") and item.Enabled then
			local first, second = item.Attachment0, item.Attachment1
			if first and second and first.Parent and second.Parent then
				sockets[second.Parent] = first.Parent
			end
		end
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	for _, joint in descendants do
		if not (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) or not joint.Enabled then
			continue
		end
		local a, b = parts(joint)
		-- Leave the root, equipment, pets and cross-character links intact.
		if not a or not b or a == root or b == root or a.Parent ~= character or b.Parent ~= character then
			continue
		end
		if sockets[b] ~= a and sockets[a] ~= b then
			link(folder, joint, a, b, points)
		end
		table.insert(joints, joint)
		setEnabled(joint, false)
		if collisions[b] == nil then
			collisions[b] = b.CanCollide
			b.CanCollide = true
		end
	end

	if lethal then
		return
	end
	task.delay(if duration ~= duration then 1 else math.clamp(duration, 0.1, 5), function()
		if
			folder.Parent ~= character
			or folder:GetAttribute("Lethal")
			or humanoid.Parent ~= character
			or humanoid.Health <= 0
		then
			return
		end
		for _, joint in joints do
			if joint:IsDescendantOf(character) then
				setEnabled(joint, true)
			end
		end
		for part, previous in collisions do
			if part.Parent == character then
				part.CanCollide = previous
			end
		end
		folder:Destroy()
		for _, point in points do
			point:Destroy()
		end
		humanoid.RequiresNeck = neck
		humanoid.AutoRotate = rotate
		humanoid.PlatformStand = platform
		if not platform then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

return Ragdoll
