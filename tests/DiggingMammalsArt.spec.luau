--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("a beaver shows a raised paddle and split incisors, a mole leads with two digging fans", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local beaver = PetBuilder.build("dambuilder", variant, options)
				local hinge, blade = part(beaver, "Tail"), part(beaver, "Tail2")
				t.expect(blade.Size.X > 3 * blade.Size.Z and hinge.Size.X < blade.Size.X / 2).toBe(true)
				t.expect(blade.CFrame.Position.Y > hinge.CFrame.Position.Y + blade.Size.Y / 4).toBe(true)
				local left, right = part(beaver, "Tooth"), part(beaver, "Tooth2")
				t.expect(math.abs(right.CFrame.Position.X - left.CFrame.Position.X) > left.Size.X).toBe(true)
				beaver:Destroy()
				local mole = PetBuilder.build("dusty_mole", variant, options)
				for _, suffix in { "", "2" } do
					local hand = part(mole, "Paw" .. suffix)
					local leg = part(mole, "Leg" .. suffix)
					t.expect(hand.CFrame.Position.Z < leg.CFrame.Position.Z - leg.Size.Z / 2).toBe(true)
					t.expect(hand.Size.X > 2 * hand.Size.Y).toBe(true)
				end
				for _, name in { "Claw", "Claw2", "Claw3", "Claw4", "Claw5", "Claw6" } do
					t.expect(part(mole, name).CFrame.Position.Z < part(mole, "Paw").CFrame.Position.Z).toBe(true)
				end
				mole:Destroy()
			end
		end
	end)
end
