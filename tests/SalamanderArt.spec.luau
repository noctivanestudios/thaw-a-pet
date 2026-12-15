--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("newt cheeks and blade, hellbender fans and salamander lantern stay distinct", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local newt = PetBuilder.build("glow_newt", variant, options)
				local hell = PetBuilder.build("gilled_hellbender", variant, options)
				local lamp = PetBuilder.build("lantern_salamander", variant, options)
				local head = part(newt, "Head").CFrame
				for i, suffix in { "", "2" } do
					local eye = part(newt, "Eye" .. suffix)
					local dot = part(newt, "GlowDot" .. tostring(i * 3))
					local top = head:PointToObjectSpace(dot.CFrame.Position).Y + dot.Size.Y / 2
					t.expect(top < head:PointToObjectSpace(eye.CFrame.Position).Y - eye.Size.Y / 2).toBe(true)
				end
				t.expect(math.abs(part(newt, "TailTip").CFrame.Position.X) > part(newt, "Body").Size.X / 2).toBe(true)
				for i, suffix in { "", "3" } do
					local fan = part(hell, "SkinFold" .. suffix)
					local fold = part(hell, "SkinFold" .. tostring(i * 2))
					t.expect(fan.CFrame.Position.Y > fold.CFrame.Position.Y).toBe(true)
				end
				local rod, light, cap = part(lamp, "LanternRod"), part(lamp, "Lantern"), part(lamp, "LanternCap")
				t.expect(rod.CFrame.Position.Y + rod.Size.Y / 2 >= light.CFrame.Position.Y - light.Size.Y / 2)
					.toBe(true)
				t.expect(cap.CFrame.Position.Y - cap.Size.Y / 2 <= light.CFrame.Position.Y + light.Size.Y / 2)
					.toBe(true)
				t.expect(light.Size.X > light.Size.Z).toBe(true)
				newt:Destroy()
				hell:Destroy()
				lamp:Destroy()
			end
		end
	end)

	t.test("evolved newt eases into a slide and hellbender carries its fin through a walking hop", function()
		local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any
		local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
		local newt = Audit.pet(Pets.byId.glow_newt, nil, 5)
		local hell = Audit.pet(Pets.byId.gilled_hellbender, nil, 5)
		local slide = Audit.run(newt, Audit.STATE.slide, 10, { geometry = false, shapes = false })
		local hop = Audit.run(hell, Audit.STATE.celebrateWalk, 30)
		t.expect(slide.pops).toBe(0)
		t.expect(hop.tear <= Audit.LIMITS.tear).toBe(true)
	end)
end
