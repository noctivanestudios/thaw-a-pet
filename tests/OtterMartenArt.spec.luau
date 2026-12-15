--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("the otter keeps its whisker pads, visible clam and low rudder opposite the marten's high brush", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local otter = PetBuilder.build("ripple_otter", variant, options)
				local marten = PetBuilder.build("pine_marten", variant, options)
				local muzzle = part(otter, "Muzzle")
				for _, suffix in { "", "2" } do
					local cheek = part(otter, "Cheek" .. suffix)
					local eye = part(otter, "Eye" .. suffix)
					t.expect(cheek.CFrame.Position.Y + cheek.Size.Y / 2 < eye.CFrame.Position.Y - eye.Size.Y / 2)
						.toBe(true)
					t.expect(math.abs(cheek.CFrame.Position.X) > muzzle.Size.X / 2).toBe(true)
				end
				local clam = part(otter, "Clam")
				t.expect(clam.CFrame.Position.Y < muzzle.CFrame.Position.Y - muzzle.Size.Y / 2).toBe(true)
				t.expect(clam.CFrame.Position.Z < part(otter, "Head").CFrame.Position.Z).toBe(true)
				local rudder = part(otter, "Tail3")
				t.expect(rudder.Size.X < part(otter, "Tail").Size.X).toBe(true)
				t.expect(rudder.CFrame.Position.Y < part(otter, "Body").CFrame.Position.Y).toBe(true)
				local body = part(marten, "Body")
				t.expect(part(marten, "Tail2").CFrame.Position.Y > body.CFrame.Position.Y + body.Size.Y / 2).toBe(true)
				otter:Destroy()
				marten:Destroy()
			end
		end
	end)
end
