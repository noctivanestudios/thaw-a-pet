--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

local function reach(p: BasePart): number
	return (math.abs(p.CFrame.RightVector.Y) * p.Size.X + math.abs(p.CFrame.UpVector.Y) * p.Size.Y) / 2
end

return function(t: any)
	t.test("Crowned Slime keeps three raised peaks and two low valleys above its band", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local slime = PetBuilder.build("crowned_slime", variant, { stars = stars, sparkle = false })
				local band = part(slime, "CrownBand")
				local rim = band.CFrame.Position.Y + band.Size.Y / 2
				for i = 1, 8 do
					local point = part(slime, if i == 1 then "CrownPoint" else "CrownPoint" .. i)
					local half = reach(point)
					local rise = point.CFrame.Position.Y + half - rim
					t.expect(point.CFrame.Position.Y - half < rim).toBe(true)
					if i == 2 or i == 3 then
						t.expect(rise > 0 and rise < band.Size.Y / 2).toBe(true)
					else
						t.expect(rise > band.Size.Y).toBe(true)
					end
				end
				slime:Destroy()
			end
		end
	end)
end
