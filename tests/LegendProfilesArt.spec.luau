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
	t.test("aurora crests, temple eaves and unicorn plume keep distinct profiles through evolution", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local sky = PetBuilder.build("aurora_leviathan", variant, options)
				local temple = PetBuilder.build("templeback", variant, options)
				local horse = PetBuilder.build("halo_unicorn", variant, options)
				if stars == 0 then
					-- The ribbon rises again near the tail and sways to both sides.
					local front, low, crest = part(sky, "AuroraFin"), part(sky, "AuroraFin3"), part(sky, "AuroraFin4")
					t.expect(crest.Size.Y > low.Size.Y and front.Size.Y > low.Size.Y).toBe(true)
					t.expect(front.CFrame.UpVector.X * crest.CFrame.UpVector.X < 0).toBe(true)
				elseif drawn("aurora_leviathan", stars) then
					-- The five-star scene raises the ribbon into a sail of plates along the spine, higher
					-- than the body from neck to tail.
					local body = part(sky, "Body")
					local top = body.CFrame.Position.Y + body.Size.Y / 2
					local plates = 0
					for _, p in sky:GetChildren() do
						if p:IsA("BasePart") and string.match(p.Name, "^AuroraSail%d*$") then
							plates += 1
							t.expect(p.CFrame.Position.Y > top).toBe(true)
						end
					end
					t.expect(plates >= 3).toBe(true)
				else
					-- At five stars the veil splits into a rear fan (AscendedApex, 907b1e80): the ribbon is
					-- retired, the streams rise over the back from behind the body, as many on each side.
					local body = part(sky, "Body")
					local top = body.CFrame.Position.Y + body.Size.Y / 2
					local sides, peak = { [-1] = 0, [1] = 0 }, -math.huge
					for _, p in sky:GetChildren() do
						if p:IsA("BasePart") then
							t.expect(string.match(p.Name, "^AuroraFin") == nil).toBe(true)
							if string.match(p.Name, "^Stream%d*$") then
								local at = p.CFrame.Position
								t.expect(at.Z > body.CFrame.Position.Z).toBe(true)
								local side = if at.X < 0 then -1 else 1
								sides[side] += 1
								peak = math.max(peak, at.Y)
							end
						end
					end
					t.expect(sides[-1] >= 3 and sides[-1] == sides[1]).toBe(true)
					t.expect(peak > top).toBe(true)
				end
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
