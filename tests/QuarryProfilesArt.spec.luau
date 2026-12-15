--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("the aardvark noses down while the whiskered shrew lifts its snout and tail", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local aardvark = PetBuilder.build("longsnout", variant, options)
				local shrew = PetBuilder.build("quarry_shrew", variant, options)
				local tube = part(aardvark, "Snout")
				local nose = part(aardvark, "Nose")
				t.expect(nose.CFrame.Position.Y < tube.CFrame.Position.Y - tube.Size.X / 2).toBe(true)
				t.expect(part(aardvark, "Nostril").CFrame.Position.X < part(aardvark, "Nostril2").CFrame.Position.X)
					.toBe(true)
				t.expect(part(aardvark, "Tail2").CFrame.Position.Y < part(aardvark, "Tail").CFrame.Position.Y)
					.toBe(true)
				local pad = part(shrew, "Snout")
				t.expect(part(shrew, "Nose").CFrame.Position.Y > pad.CFrame.Position.Y).toBe(true)
				for _, name in { "Whisker", "Whisker2", "Whisker3", "Whisker4" } do
					t.expect(math.abs(part(shrew, name).CFrame.Position.X - pad.CFrame.Position.X) > pad.Size.X / 2)
						.toBe(true)
				end
				t.expect(
					part(shrew, "Tail3").CFrame.Position.Y
						> part(shrew, "Body").CFrame.Position.Y + part(shrew, "Body").Size.Y / 2
				).toBe(true)
				aardvark:Destroy()
				shrew:Destroy()
			end
		end
	end)
end
