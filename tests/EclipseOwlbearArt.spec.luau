--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

local function halfWidth(p: BasePart): number
	local cf, size = p.CFrame, p.Size
	return (math.abs(cf.RightVector.X) * size.X + math.abs(cf.UpVector.X) * size.Y + math.abs(cf.LookVector.X) * size.Z)
		/ 2
end

return function(t: any)
	t.test("eclipse owl tufts remain separate and inside the bear's stance at full growth", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local bear = PetBuilder.build("eclipse_owlbear", variant, { stars = stars, sparkle = false })
				local head = part(bear, "Head")
				for _, suffix in { "", "2" } do
					local ear = part(bear, "Ear" .. suffix)
					local foot = part(bear, "Foot" .. suffix)
					local cheek = part(bear, "FaceDisc" .. suffix)
					local dx = math.abs(ear.CFrame.Position.X - head.CFrame.Position.X)
					t.expect(ear:IsA("Part") and ear.Shape == Enum.PartType.Wedge).toBe(true)
					t.expect(ear.CFrame.Position.Z < head.CFrame.Position.Z).toBe(true)
					t.expect(dx > halfWidth(ear)).toBe(true)
					t.expect(
						dx + halfWidth(ear)
							<= math.abs(foot.CFrame.Position.X - head.CFrame.Position.X) + halfWidth(foot)
					)
						.toBe(true)
					t.expect(cheek.CFrame.RightVector.Y * (cheek.CFrame.Position.X - head.CFrame.Position.X) < 0)
						.toBe(true)
				end
				bear:Destroy()
			end
		end
	end)
end
