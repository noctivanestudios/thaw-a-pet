--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("quartz fan, tapir bubbles, raised puma tail and cheek pouches keep their profiles", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local quartz = PetBuilder.build("shardling", variant, options)
				local tapir = PetBuilder.build("dream_tapir", variant, options)
				local puma = PetBuilder.build("midnight_puma", variant, options)
				local gopher = PetBuilder.build("cheeky_gopher", variant, options)
				t.expect(part(quartz, "Crystal").CFrame.Position.X * part(quartz, "Crystal3").CFrame.Position.X < 0)
					.toBe(true)
				t.expect(part(puma, "Tail3").CFrame.Position.Y > part(puma, "Body").CFrame.Position.Y).toBe(true)
				local head = part(tapir, "Head")
				local bubble = head.CFrame:PointToObjectSpace(part(tapir, "Bubble3").CFrame.Position)
				t.expect(bubble.Z > head.Size.Z / 2).toBe(true)
				t.expect(bubble.Y > head.Size.Y / 2).toBe(true)
				for _, suffix in { "", "2" } do
					local cheek = part(gopher, "CheekPouchCore" .. suffix)
					local eye = part(gopher, "Eye" .. suffix)
					t.expect(cheek.CFrame.Position.Y + cheek.Size.Y / 2 < eye.CFrame.Position.Y - eye.Size.Y / 2)
						.toBe(true)
					t.expect(cheek.Size.Y > part(gopher, "Head").Size.Y * 0.7).toBe(true)
				end
				quartz:Destroy()
				tapir:Destroy()
				puma:Destroy()
				gopher:Destroy()
			end
		end
	end)
end
