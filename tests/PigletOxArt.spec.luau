--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("the piglet keeps folded ears and a broad nose, the ox a low head framed by hooked horns", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local pig = PetBuilder.build("coal_piglet", variant, options)
				local ox = PetBuilder.build("musk_ox", variant, options)
				local pad = part(pig, "Snout2")
				t.expect(pad.Size.X > part(pig, "Head").Size.X / 2).toBe(true)
				for _, name in { "Nostril", "Nostril2" } do
					local hole = part(pig, name)
					t.expect(hole.CFrame.Position.Z < pad.CFrame.Position.Z).toBe(true)
					t.expect(hole.Color ~= pad.Color).toBe(true)
				end
				for _, name in { "Ear2", "Ear4" } do
					t.expect(part(pig, name).CFrame.Position.Y > part(pig, "Eye").CFrame.Position.Y).toBe(true)
				end
				local boss = part(ox, "HornBoss")
				local hump = part(ox, "Hump")
				t.expect(hump.CFrame.Position.Y + hump.Size.Y / 2 > boss.CFrame.Position.Y).toBe(true)
				for _, name in { "Horn4", "Horn8" } do
					local tip = part(ox, name).CFrame.Position
					t.expect(tip.Y > boss.CFrame.Position.Y and math.abs(tip.X) > boss.Size.X / 2).toBe(true)
				end
				pig:Destroy()
				ox:Destroy()
			end
		end
	end)
end
