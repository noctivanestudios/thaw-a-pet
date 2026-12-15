--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): Part
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("Part"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("monkey, fox, possum and griffin keep their identifying anatomy across coats and growth", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local monkey = PetBuilder.build("golden_monkey", variant, options)
				local fox = PetBuilder.build("arctic_kit", variant, options)
				local possum = PetBuilder.build("gorge_possum", variant, options)
				local griffin = PetBuilder.build("cinder_griffin", variant, options)
				local head = part(monkey, "Head")
				local tail = part(monkey, "Tail3").CFrame.Position
				t.expect(tail.X > head.CFrame.Position.X + head.Size.X / 2).toBe(true)
				t.expect(part(monkey, "Tail5").CFrame.Position.X < tail.X).toBe(true)
				t.expect(part(monkey, "Ear2").CFrame.Position.Z < head.CFrame.Position.Z).toBe(true)
				t.expect(part(fox, "TailTip").CFrame.Position.Y > part(fox, "Head").CFrame.Position.Y).toBe(true)
				t.expect(part(griffin, "BeakLow").CFrame.Position.Y < part(griffin, "Beak").CFrame.Position.Y)
					.toBe(true)
				for _, suffix in { "", "2" } do
					t.expect(part(fox, "Ear" .. suffix).Shape == Enum.PartType.Wedge).toBe(true)
					t.expect(part(griffin, "Foot" .. suffix).Shape == Enum.PartType.Wedge).toBe(true)
					t.expect(part(possum, "EyePatch" .. suffix).Size.X > part(possum, "Eye" .. suffix).Size.X)
						.toBe(true)
				end
				monkey:Destroy()
				fox:Destroy()
				possum:Destroy()
				griffin:Destroy()
			end
		end
	end)
end
