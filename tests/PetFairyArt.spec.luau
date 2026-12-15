--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local SIGNATURES: { [string]: { string } } = {
	cloud_courier = {
		"HairBun",
		"HairBun2",
		"HairPostCap",
		"HairVisor",
		"Satchel",
		"SatchelStrap",
		"SatchelShoulder",
		"SatchelBack",
		"SatchelHip",
	},
	sir_briar = { "Brow", "Brow2", "Beard", "BeardTip", "Moustache", "Moustache2", "Bow", "Bow2", "Knot", "Petticoat" },
	moon_maid = { "Headband", "Apron", "Ruffle", "Ruffle2", "Petticoat" },
	aurora_princess = { "CrownGem", "CrownPoint", "CrownPoint2", "Overskirt", "Waistband", "CoatHem", "BraidTie" },
}

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

-- Half the box extent along a world axis, including the tilt of hands and lashes.
local function radius(piece: BasePart, axis: Vector3): number
	local dir = piece.CFrame:VectorToObjectSpace(axis)
	return (math.abs(dir.X) * piece.Size.X + math.abs(dir.Y) * piece.Size.Y + math.abs(dir.Z) * piece.Size.Z) / 2
end

return function(t: any)
	t.test("the courier's full wing stroke stays smooth at the low update rate", function()
		local Tests = script.Parent or game:GetService("ServerStorage"):WaitForChild("Tests")
		local Audit = require(Tests:WaitForChild("PetAnimAudit")) :: any
		local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
		local courier = Audit.pet(Pets.byId.cloud_courier)
		local result = Audit.run(courier, Audit.STATE.celebrateWalk, 10, { geometry = false, shapes = false })
		t.expect(result.pops).toBe(0)
	end)

	t.test("Princess Boris keeps the beard clear of the bow and both moustache tips upturned", function()
		for _, stars in { 0, 5 } do
			local model = PetBuilder.build("sir_briar", "normal", { stars = stars, sparkle = false })
			local tip = part(model, "BeardTip")
			local bottom = tip.CFrame.Position.Y - radius(tip, Vector3.yAxis)
			for _, name in { "Bow", "Bow2", "Knot" } do
				local piece = part(model, name)
				assert(
					bottom > piece.CFrame.Position.Y + radius(piece, Vector3.yAxis),
					`{stars} stars: beard touches {name}`
				)
			end
			local beard = part(model, "Beard")
			for _, name in { "Moustache", "Moustache2" } do
				local half = part(model, name)
				local side = math.sign(half.CFrame.Position.X - beard.CFrame.Position.X)
				assert(side * half.CFrame.RightVector.Y > 0, `{stars} stars: {name} does not turn up`)
				local reach = math.abs(half.CFrame.Position.X - beard.CFrame.Position.X) + radius(half, Vector3.xAxis)
				assert(reach > radius(beard, Vector3.xAxis), `{stars} stars: {name} hidden in beard`)
			end
			model:Destroy()
		end
	end)

	t.test("the fairy pets keep their outfits, wings and expressions in every variant", function()
		for id, signature in SIGNATURES do
			for _, variant in PetBuilder.VARIANTS do
				local model = PetBuilder.build(id, variant, { sparkle = false })
				t.expect(model:GetAttribute("PartCount") <= PetBuilder.MAX_PARTS).toBe(true)
				for _, name in signature do
					t.expect(part(model, name).Transparency).toBe(0)
				end
				for _, group in { "WingL", "WingR" } do
					local pivot = model:GetAttribute(PetBuilder.RIG_PIVOT .. group)
					t.expect(typeof(pivot)).toBe("Vector3")
					local facets, sparks = 0, 0
					for _, child in model:GetChildren() do
						if child:IsA("BasePart") and child:GetAttribute(PetBuilder.RIG) == group then
							if string.match(child.Name, "^FairyWingSpark") then
								t.expect(id).toBe("sir_briar")
								sparks += 1
								continue
							end
							facets += 1
							t.expect(child:IsA("Part") and child.Shape == Enum.PartType.Wedge).toBe(true)
							t.expect(child.Transparency).toBe(0)
						end
					end
					t.expect(facets).toBe(2)
					t.expect(sparks).toBe(if id == "sir_briar" then 1 else 0)
				end
				local body = part(model, "Body")
				local head = part(model, "Head")
				local skirt = part(model, "Skirt")
				t.expect(body.CFrame.Position.Y + body.Size.Y / 2 > head.CFrame.Position.Y - head.Size.Y / 2).toBe(true)
				for _, suffix in { "", "2" } do
					local eye = part(model, "Eye" .. suffix)
					local lock = part(model, "HairLock" .. suffix)
					local hand = part(model, "Hand" .. suffix)
					t.expect(math.abs(hand.CFrame.Position.X) - radius(hand, Vector3.xAxis) > skirt.Size.X / 2)
						.toBe(true)
					local back = part(model, "HairBack")
					t.expect(lock.CFrame.Position.Z + lock.Size.Z / 2 > back.CFrame.Position.Z - back.Size.Z / 2)
						.toBe(true)
					t.expect(back.Size.X > head.Size.X).toBe(true)
					if id == "cloud_courier" then
						local strap = part(model, "SatchelBack")
						t.expect(strap.CFrame.Position.Z > body.CFrame.Position.Z + body.Size.Z / 2).toBe(true)
						t.expect(math.abs(strap.CFrame.UpVector.X) > 0.5).toBe(true)
					end
					t.expect(lock.CFrame.Position.Z - lock.Size.Z / 2 < head.CFrame.Position.Z - head.Size.Z / 2 - 0.05)
						.toBe(true)
					if id == "sir_briar" then
						t.expect(part(model, "Moustache" .. suffix).Color).toBe(part(model, "Beard").Color)
						local brow = part(model, "Brow" .. suffix)
						t.expect(brow.CFrame.RightVector.Y * brow.CFrame.Position.X > 0).toBe(true)
						t.expect(
							brow.CFrame.Position.Y - radius(brow, Vector3.yAxis)
								> eye.CFrame.Position.Y + eye.Size.Y / 2
						)
							.toBe(true)
						t.expect(part(model, "BeardTip").CFrame.Position.Y < part(model, "Beard").CFrame.Position.Y)
							.toBe(true)
						continue
					end
					if id == "aurora_princess" then
						t.expect(model:FindFirstChild("EyeShine") == nil).toBe(true)
						t.expect(
							part(model, "Smile" .. suffix).CFrame.Position.Y > part(model, "Mouth").CFrame.Position.Y
						)
							.toBe(true)
						continue
					end
					t.expect(part(model, "Lash" .. suffix).Size.X > eye.Size.X).toBe(true)
					t.expect(part(model, "Sclera" .. suffix).Size.X > eye.Size.X).toBe(true)
					local shine = part(model, "EyeShine" .. suffix)
					local lash = part(model, "Lash" .. suffix)
					local up = lash.CFrame.UpVector
					local gap = (lash.CFrame.Position - shine.CFrame.Position):Dot(up)
						- lash.Size.Y / 2
						- radius(shine, up)
					t.expect(gap > 0.01).toBe(true)
					local shineFront = shine.CFrame.Position + shine.CFrame.LookVector * (shine.Size.Z / 2)
					local at = eye.CFrame:PointToObjectSpace(shineFront)
					t.expect(at.Z < -eye.Size.Z / 2 - 0.015).toBe(true)
				end
				model:Destroy()
			end
		end
	end)
end
