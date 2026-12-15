--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))
local IceLogic = require(Shared.Logic.IceLogic)
local PetLogic = require(Shared.Logic.PetLogic)
local Pets = require(Shared.Config.Pets)
local Audit = require(script.Parent.PetAnimAudit)

local ID = "ember_salamander"

return function(t: any)
	t.test("Ember Salamander keeps its raised rudder and flame sail in every finish and evolution", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local model = PetBuilder.build(ID, variant, { stars = stars, sparkle = false })
				local head = model:FindFirstChild("Head") :: BasePart
				local tip = model:FindFirstChild("Tail4") :: BasePart
				local sail = model:FindFirstChild("Sail2") :: BasePart
				t.expect(tip.CFrame.Y > head.CFrame.Y + 0.5).toBe(true)
				t.expect(sail.CFrame.Y > head.CFrame.Y + 0.45).toBe(true)
				-- the wild (frozen) form keeps the Forge ice budget; the five-star form (the
				-- AscendedWild head fins, a3b6fa6f) is held to the builder's ceiling
				local budget = if stars == 0 then 23 else PetBuilder.MAX_PARTS
				t.expect((model:GetAttribute("PartCount") :: number) <= budget).toBe(true)
				model:Destroy()
			end
		end
	end)

	t.test("The raised sail fits Forge ice without changing the original horizontal size", function()
		local box = assert(PetLogic.speciesBox(ID))
		t.expect(math.abs(box.X - 5.8321) < 0.001 and math.abs(box.Z - 2.3667) < 0.001).toBe(true)
		for _, sz in { 0.8, 1, 1.6, 2.6 } do
			local block = IceLogic.blockFor("forge", { sp = ID, sz = sz })
			t.expect(IceLogic.fits(block, assert(PetLogic.worldBox(ID, sz)))).toBe(true)
		end
	end)

	t.test("Ember Salamander settles on its belly without jumping as a 10 Hz slide ends", function()
		local pet = Audit.pet(Pets.byId[ID])
		local result = Audit.run(pet, Audit.STATE.slide, 10)
		t.expect(result.pops).toBe(0)
		pet.d.instances[1].Parent:Destroy()
	end)
end
