--!strict
-- At card size the tips should read on both sides of the face, even before evolution.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

return function(t: any)
	t.test("Moon Owl has a wide crescent silhouette and both upturned tips move with their wings", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local model = PetBuilder.build("moon_owl", variant, { stars = stars, sparkle = false })
				local width = model:GetAttribute("Width") :: number
				local height = model:GetAttribute("Height") :: number
				t.expect(width > height * 1.45 and width <= 6.5).toBe(true)
				t.expect((model:GetAttribute("PartCount") :: number) <= 40).toBe(true)
				local head = model:FindFirstChild("Head") :: BasePart
				local left, right, moon = false, false, 0
				for _, part in model:GetChildren() do
					if not part:IsA("BasePart") then
						continue
					end
					if part.Name:match("^MoonMark%d*$") then
						moon += 1
					elseif part.Name:match("^WingTip%d*$") then
						local at = head.CFrame:PointToObjectSpace(part.CFrame.Position)
						local group = if at.X < 0 then "WingL" else "WingR"
						t.expect(part:GetAttribute(PetBuilder.RIG)).toBe(group)
						if at.Y > 0 and math.abs(at.X) > 0.9 * head.Size.X then
							if at.X < 0 then
								left = true
							else
								right = true
							end
						end
					end
				end
				t.expect(moon).toBe(3)
				t.expect(left and right).toBe(true)
				model:Destroy()
			end
		end
	end)
end
