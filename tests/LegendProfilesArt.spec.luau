--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("aurora crests, temple eaves and unicorn plume keep distinct profiles through evolution", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local sky = PetBuilder.build("aurora_leviathan", variant, options)
				local temple = PetBuilder.build("templeback", variant, options)
				local horse = PetBuilder.build("halo_unicorn", variant, options)
				-- The ribbon rises again near the tail and sways to both sides.
				local front, low, crest = part(sky, "AuroraFin"), part(sky, "AuroraFin3"), part(sky, "AuroraFin4")
				t.expect(crest.Size.Y > low.Size.Y and front.Size.Y > low.Size.Y).toBe(true)
				t.expect(front.CFrame.UpVector.X * crest.CFrame.UpVector.X < 0).toBe(true)
				-- Both slopes overhang the tier just above the plinth.
				for _, suffix in { "", "2" } do
					local eave = part(temple, "TempleRoof" .. suffix)
					t.expect(eave.Size.X > part(temple, "TempleStep2").Size.X).toBe(true)
				end
				local tail = part(horse, "TailTip")
				t.expect(tail.CFrame.Position.Y < part(horse, "Body").CFrame.Position.Y).toBe(true)
				t.expect(
					tail.CFrame.Position.Y - tail.Size.Y / 2
						> part(horse, "Leg").CFrame.Position.Y - part(horse, "Leg").Size.Y / 2
				).toBe(true)
				sky:Destroy()
				temple:Destroy()
				horse:Destroy()
			end
		end
	end)
end
