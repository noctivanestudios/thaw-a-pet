--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("the forge pup listens with both steel ears tilted forward", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local pup = PetBuilder.build("forge_golem_pup", variant, { stars = stars, sparkle = false })
				for _, name in { "Ear", "Ear2" } do
					local ear = part(pup, name)
					t.expect(ear.CFrame.UpVector.Z > 0.6).toBe(true)
					t.expect(ear.Size.Y > ear.Size.Z * 2).toBe(true)
				end
				pup:Destroy()
			end
		end
	end)
	t.test("the snow penguin has broad cheeks and webbed feet below the white bib", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local bird = PetBuilder.build("snow_penguin", variant, { stars = stars, sparkle = false })
				local belly = part(bird, "Belly")
				t.expect(part(bird, "Head").Size.X > part(bird, "Body").Size.X * 1.3).toBe(true)
				for _, name in { "Foot", "Foot2" } do
					local foot = part(bird, name)
					t.expect(foot.Size.X > 0.6).toBe(true)
					t.expect(foot.CFrame.Y + foot.Size.Y / 2 < belly.CFrame.Y - belly.Size.Y / 2).toBe(true)
				end
				bird:Destroy()
			end
		end
	end)
end
