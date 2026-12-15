--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local Ragdoll = require(ServerScriptService.Server.Systems.Ragdoll)

local function part(model: Model, name: string): Part
	local body = Instance.new("Part")
	body.Name = name
	body.CanCollide = false
	body.Parent = model
	return body
end

local function motor(a: Part, b: Part): Motor6D
	local joint = Instance.new("Motor6D")
	joint.Enabled = true
	joint.C0 = CFrame.identity
	joint.C1 = CFrame.identity
	joint.Part0 = a
	joint.Part1 = b
	joint.Parent = a
	return joint
end

local function rig()
	local model = Instance.new("Model")
	local humanoid = Instance.new("Humanoid")
	-- Set the initial state explicitly so the offline DOM and Studio start with the same rig.
	humanoid.Health = 100
	humanoid.RequiresNeck = true
	humanoid.PlatformStand = false
	humanoid.BreakJointsOnDeath = false
	humanoid.AutoRotate = false
	humanoid.Parent = model
	local root = part(model, "HumanoidRootPart")
	local torso = part(model, "Torso")
	local arm = part(model, "Left Arm")
	return model, humanoid, motor(root, torso), torso, arm
end

return function(t: any)
	t.test("HP-01 legacy fall preserves the root, reuses the timer and restores exact flags", function()
		local model, humanoid, root, torso, arm = rig()
		local shoulder = motor(torso, arm)
		local disabled = motor(torso, part(model, "Right Arm"))
		disabled.Enabled = false
		local before = #model:GetDescendants()
		Ragdoll.fall(model, 0.1, false)
		Ragdoll.fall(model, 3, false)
		t.expect(root.Enabled).toBe(true)
		t.expect(shoulder.Enabled).toBe(false)
		t.expect(humanoid.PlatformStand).toBe(true)
		t.expect(arm.CanCollide).toBe(true)
		local sockets = 0
		for _, item in model:GetDescendants() do
			if item:IsA("BallSocketConstraint") then
				sockets += 1
			end
		end
		t.expect(sockets).toBe(1)
		if game:GetService("Workspace"):GetAttribute("OfflineDom") then
			model:Destroy()
			t.skip("the offline DOM has no task.delay scheduler, verify recovery in Studio")
		end
		task.wait(0.2)
		t.expect(#model:GetDescendants()).toBe(before)
		t.expect(shoulder.Enabled).toBe(true)
		t.expect(disabled.Enabled).toBe(false)
		t.expect(arm.CanCollide).toBe(false)
		t.expect(humanoid.RequiresNeck).toBe(true)
		t.expect(humanoid.PlatformStand).toBe(false)
		t.expect(humanoid.AutoRotate).toBe(false)
		model:Destroy()
	end)

	t.test("HP-01 direct death accepts a single lethal fall on an already dead rig", function()
		local model, humanoid, root, torso, arm = rig()
		local shoulder = motor(torso, arm)
		humanoid.Health = 0
		Ragdoll.fall(model, 0, false)
		t.expect(shoulder.Enabled).toBe(true)
		Ragdoll.fall(model, 0, true)
		local after = #model:GetDescendants()
		Ragdoll.fall(model, 0, true)
		t.expect(#model:GetDescendants()).toBe(after)
		t.expect(root.Enabled).toBe(true)
		t.expect(shoulder.Enabled).toBe(false)
		t.expect(humanoid.PlatformStand).toBe(true)
		model:Destroy()
	end)

	t.test("HP-01 upgraded joint uses its socket and a lethal hit cancels recovery", function()
		local model, humanoid, root, torso, arm = rig()
		local drive = Instance.new("AnimationConstraint")
		local first = Instance.new("Attachment")
		first.Parent = torso
		drive.Enabled = true
		drive.Attachment0 = first
		local second = Instance.new("Attachment")
		second.Parent = arm
		drive.Attachment1 = second
		drive.Parent = arm
		local socket = Instance.new("BallSocketConstraint")
		socket.Enabled = true
		socket.Attachment0 = drive.Attachment0
		socket.Attachment1 = drive.Attachment1
		socket.Parent = arm
		local before = #model:GetDescendants()
		Ragdoll.fall(model, 0.1, false)
		Ragdoll.fall(model, 0, true)
		if game:GetService("Workspace"):GetAttribute("OfflineDom") then
			model:Destroy()
			t.skip("the offline DOM has no task.delay scheduler, verify recovery in Studio")
		end
		task.wait(0.2)
		t.expect(root.Enabled).toBe(true)
		t.expect(drive.Enabled).toBe(false)
		t.expect(socket.Enabled).toBe(true)
		t.expect(#model:GetDescendants()).toBe(before + 1)
		t.expect(humanoid.PlatformStand).toBe(true)
		model:Destroy()
	end)
end
