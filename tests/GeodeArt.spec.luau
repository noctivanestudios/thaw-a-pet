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
	t.test("Geode Tortoise keeps a swept crystal fan wider than the shell rim in every coat", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local model = PetBuilder.build("geode_tortoise", variant, { stars = stars, sparkle = false })
				-- (the five-star scene grows an amethyst crown in place of the crystal fan)
				if not drawn("geode_tortoise", stars) then
					local rim = part(model, "Rim")
					local shell = part(model, "BodyCore")
					local top = shell.CFrame.Position.Y + shell.Size.Y / 2
					local spire = part(model, "Crystal")
					local peak = spire.CFrame * Vector3.new(0, spire.Size.Y / 2, 0)
					t.expect(peak.Z > spire.CFrame.Position.Z).toBe(true)
					t.expect(peak.Y > top + shell.Size.Y / 2).toBe(true)
					for sign, name in { [-1] = "Crystal2", [1] = "Crystal3" } do
						local gem = part(model, name)
						local tip = gem.CFrame * Vector3.new(0, gem.Size.Y / 2, 0)
						local root = gem.CFrame * Vector3.new(0, -gem.Size.Y / 2, 0)
						t.expect(sign * tip.X > rim.Size.X / 2).toBe(true)
						t.expect(root.Y < top and top < tip.Y and tip.Y < peak.Y).toBe(true)
					end
					t.expect(part(model, "Crystal4").CFrame.Position.Z < shell.CFrame.Position.Z).toBe(true)
				end
				-- the wild (frozen) form keeps its 23-part budget; the five-star form (the
				-- AscendedWild forks on the shell, a3b6fa6f) is held to the builder's ceiling
				local budget = if stars == 0 then 23 else PetBuilder.MAX_PARTS
				t.expect(model:GetAttribute("PartCount") <= budget).toBe(true)
				model:Destroy()
			end
		end
	end)
end
