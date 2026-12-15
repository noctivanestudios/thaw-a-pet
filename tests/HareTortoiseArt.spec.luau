--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))
local FiveStarForms = require(Shared:WaitForChild("PetParts"):WaitForChild("FiveStarForms"))

-- An imported five-star form (PetParts/FiveStarForms) is the owner-approved Blender scene, checked part
-- for part against it in FiveStarForms.spec; the profile below is the base and procedural one.
local function drawn(id: string, stars: number): boolean
	return stars == 5 and FiveStarForms.get(id) ~= nil
end

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("hares fold their paws while moon rabbits display their crescent beside the shoulder", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local hare = PetBuilder.build("snow_hare", variant, options)
				local rabbit = PetBuilder.build("moon_rabbit", variant, options)
				for _, suffix in { "", "2" } do
					local paw = part(hare, "Hand" .. suffix)
					t.expect(paw.CFrame.Position.Y > part(hare, "Foot" .. suffix).CFrame.Position.Y).toBe(true)
					t.expect(paw.CFrame.Position.Z < part(hare, "Body").CFrame.Position.Z).toBe(true)
				end
				-- (the five-star scene draws waxing arcs in place of the crescents)
				if not drawn("moon_rabbit", stars) then
					local head = part(rabbit, "Head")
					t.expect(part(rabbit, "Crescent2").CFrame.Position.X > head.CFrame.Position.X + head.Size.X / 2)
						.toBe(true)
				end
				hare:Destroy()
				rabbit:Destroy()
			end
		end
	end)
	t.test("river stones rise above a low face and three mushroom caps spread behind a lifted chin", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local river = PetBuilder.build("pebbleback", variant, options)
				local fungus = PetBuilder.build("fungus_tortoise", variant, options)
				t.expect(part(river, "Head").CFrame.Position.Y < part(river, "Body").CFrame.Position.Y).toBe(true)
				t.expect(part(river, "Pebble").Size.Y > part(river, "Rim").Size.Y).toBe(true)
				local rim = part(river, "Rim")
				local tail = part(river, "Tail")
				t.expect((rim.CFrame.Position.Y - rim.Size.Y / 2) - (tail.CFrame.Position.Y - tail.Size.Y / 2) > 0.02)
					.toBe(true)
				t.expect(
					part(fungus, "Head").CFrame.Position.Y
						> part(fungus, "Body").CFrame.Position.Y + part(fungus, "Body").Size.Y / 2
				).toBe(true)
				local cap = part(fungus, "MushroomCap")
				for _, suffix in { "2", "3" } do
					local side = part(fungus, "MushroomCap" .. suffix)
					t.expect(side.CFrame.Position.Z - cap.CFrame.Position.Z > (side.Size.Z + cap.Size.Z) / 2).toBe(true)
				end
				river:Destroy()
				fungus:Destroy()
			end
		end
	end)
end
