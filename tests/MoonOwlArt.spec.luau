--!strict
-- At card size the tips should read on both sides of the face, even before evolution.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

return function(t: any)
	t.test("Moon Owl has a wide crescent silhouette and both upturned tips move with their wings", function()
		for _, variant in PetBuilder.VARIANTS do
			local wild = 0
			for _, stars in { 0, 5 } do
				local model = PetBuilder.build("moon_owl", variant, { stars = stars, sparkle = false })
				local width = model:GetAttribute("Width") :: number
				local height = model:GetAttribute("Height") :: number
				t.expect(width > height * 1.45).toBe(true)
				-- the wild form keeps its card width; the five-star covert plumes (AscendedWild, a3b6fa6f)
				-- only widen the crescent (the exhibit fits the evolved outline, PetBuilder fitExhibit)
				if stars == 0 then
					t.expect(width <= 6.5).toBe(true)
					wild = width
				else
					t.expect(width >= wild).toBe(true)
				end
				t.expect((model:GetAttribute("PartCount") :: number) <= 40).toBe(true)
				local head = model:FindFirstChild("Head") :: BasePart
				-- A tip turns up over the face's centre line. The five-star stroke (AscendedWild plumes,
				-- bd8175b2) opens each whole wing 39 degrees about its shoulder, so there a tip turns up
				-- over its own wing's covert instead.
				local floor: { [string]: number } = { WingL = 0, WingR = 0 }
				if stars > 0 then
					floor = { WingL = math.huge, WingR = math.huge }
					for _, part in model:GetChildren() do
						local group = part:GetAttribute(PetBuilder.RIG)
						if
							part:IsA("BasePart")
							and part.Name:match("^WingCovert%d*$")
							and type(group) == "string"
							and floor[group]
						then
							floor[group] = head.CFrame:PointToObjectSpace(part.CFrame.Position).Y
						end
					end
				end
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
						if at.Y > floor[group] and math.abs(at.X) > 0.9 * head.Size.X then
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
