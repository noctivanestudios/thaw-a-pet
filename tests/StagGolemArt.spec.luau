--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("Cobble keeps its tall smiling face above a short stack of stones", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local golem = PetBuilder.build("cobble_golem", variant, { stars = stars, sparkle = false })
				local head = part(golem, "HeadCore")
				local body = part(golem, "BodyCore")
				t.expect(head.Size.Y > body.Size.Y * 1.4).toBe(true)
				local rim = part(golem, "EyeRim")
				local smile = part(golem, "Mouth2")
				t.expect(smile.CFrame.Y + smile.Size.Y / 2 < rim.CFrame.Y - rim.Size.Y / 2).toBe(true)
				golem:Destroy()
			end
		end
	end)
	t.test("Gildhorn splays its ears in front of its crystal antlers", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local stag = PetBuilder.build("gildhorn_stag", variant, { stars = stars, sparkle = false })
				local head = part(stag, "Head")
				for _, name in { "Ear", "Ear2" } do
					local ear = part(stag, name)
					t.expect(math.abs(ear.CFrame.UpVector.X) > 0.7).toBe(true)
					t.expect(ear.CFrame.Z < head.CFrame.Z - head.Size.Z * 0.2).toBe(true)
				end
				local fore = part(stag, "Leg")
				local hind = part(stag, "Leg3")
				t.expect(math.abs(hind.CFrame.Z - fore.CFrame.Z) > part(stag, "Body").Size.Z * 0.68).toBe(true)
				stag:Destroy()
			end
		end
	end)
end
