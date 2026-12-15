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
	t.test("jarling, magma slime and blowfish retain their profiles through evolution", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local jar = PetBuilder.build("jarling", variant, options)
				local slime = PetBuilder.build("magma_slime", variant, options)
				local fish = PetBuilder.build("puff_blowfish", variant, options)
				-- The flared lip overhangs a slim shoulder while the jar keeps its two amber beads.
				t.expect(part(jar, "Lip").Size.X > part(jar, "Shoulder").Size.X).toBe(true)
				-- (the five-star scene lifts the lid over the beads)
				local beads: { string } = if drawn("jarling", stars) then {} else { "", "2" }
				for _, suffix in beads do
					t.expect(part(jar, "Bead" .. suffix).CFrame.Position.Y > part(jar, "Lid").CFrame.Position.Y)
						.toBe(true)
				end
				t.expect(part(slime, "Dome").Size.X > part(slime, "Base").Size.X).toBe(true)
				-- The two side spines point apart instead of standing in a straight comb.
				local left = part(fish, "Spike2").CFrame.UpVector
				local right = part(fish, "Spike3").CFrame.UpVector
				t.expect(left.X * right.X < 0 and left.Y > 0 and right.Y > 0).toBe(true)
				jar:Destroy()
				slime:Destroy()
				fish:Destroy()
			end
		end
	end)
end
