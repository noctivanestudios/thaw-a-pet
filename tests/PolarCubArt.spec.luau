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
	t.test("the cub keeps its ears apart and its striped scarf clear of the hind paws", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local cub = PetBuilder.build("polar_cub", variant, { stars = stars, sparkle = false })
				local left, right = part(cub, "Ear"), part(cub, "Ear2")
				t.expect(
					math.abs(right.CFrame.Position.X - left.CFrame.Position.X) > halfWidth(left) + halfWidth(right)
				)
					.toBe(true)
				local stripe = part(cub, "ScarfStripe")
				local band = part(cub, "Scarf")
				t.expect(stripe.CFrame.Position.Z > band.CFrame.Position.Z + band.Size.Z / 2).toBe(true)
				t.expect(stripe.CFrame.Position.Y > band.CFrame.Position.Y + band.Size.Y / 2).toBe(true)
				local nose = part(cub, "Nose")
				t.expect(nose.Size.X > 1.6 * nose.Size.Y).toBe(true)
				cub:Destroy()
			end
		end
	end)
end
