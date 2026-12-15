--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("the basilisk fans its crown over a broad face and carries a high spotted sail", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local pet = PetBuilder.build("myco_basilisk", variant, { stars = stars, sparkle = false })
				local sail = part(pet, "Sail")
				t.expect(sail.Size.Y > part(pet, "BodyCore").Size.Y).toBe(true)
				t.expect(part(pet, "Head").Size.X > part(pet, "Body").Size.X).toBe(true)
				t.expect(math.abs(part(pet, "Crown2").CFrame.UpVector.X) > 0.65).toBe(true)
				t.expect(math.abs(part(pet, "Crown3").CFrame.UpVector.X) > 0.65).toBe(true)
				pet:Destroy()
			end
		end
	end)
	t.test("the lantern salamander tucks its feet toward its belly and carries its light behind", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local pet = PetBuilder.build("lantern_salamander", variant, { stars = stars, sparkle = false })
				local body = part(pet, "Body")
				for _, name in { "Leg", "Leg2", "Leg3", "Leg4" } do
					local leg = part(pet, name)
					t.expect(math.abs(leg.CFrame.Z - body.CFrame.Z) < body.Size.Z * 0.27).toBe(true)
				end
				t.expect(part(pet, "Lantern").CFrame.Z > body.CFrame.Z + body.Size.Z / 2).toBe(true)
				pet:Destroy()
			end
		end
	end)
end
