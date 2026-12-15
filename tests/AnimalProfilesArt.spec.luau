--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetBuilder = require(Shared:WaitForChild("PetBuilder"))

local function part(model: Model, name: string): BasePart
	local found = model:FindFirstChild(name)
	assert(found and found:IsA("BasePart"), `{model.Name}: missing {name}`)
	return found
end

return function(t: any)
	t.test("bear paws and birch, grub legs and puffin bill stay legible at both evolution levels", function()
		for _, variant in PetBuilder.VARIANTS do
			for _, stars in { 0, 5 } do
				local options = { stars = stars, sparkle = false }
				local bear = PetBuilder.build("elderbark_bear", variant, options)
				local grub = PetBuilder.build("wiggle_grub", variant, options)
				local puffin = PetBuilder.build("puffin_scout", variant, options)
				t.expect(part(bear, "LeavesCore").CFrame.Position.Y > part(bear, "Ear").CFrame.Position.Y).toBe(true)
				t.expect(part(grub, "Seg").Size.X < part(grub, "Head").Size.X * 0.7).toBe(true)
				local stripe = part(puffin, "BeakStripe")
				local top = stripe.CFrame.Position.Y + stripe.Size.Y / 2
				for _, suffix in { "", "2" } do
					local paw = part(bear, "Hand" .. suffix)
					local foot = part(bear, "Foot" .. suffix)
					t.expect(math.abs(paw.CFrame.Position.X - foot.CFrame.Position.X) < foot.Size.X / 2).toBe(true)
					t.expect(paw.CFrame.Position.Y > foot.CFrame.Position.Y).toBe(true)
					local leg = part(grub, "Leg" .. suffix)
					t.expect(math.abs(leg.CFrame.Position.X) > part(grub, "Seg").Size.X / 2).toBe(true)
					local eye = part(puffin, "Eye" .. suffix)
					t.expect(top < eye.CFrame.Position.Y - eye.Size.Y / 2).toBe(true)
					t.expect(part(puffin, "Foot" .. suffix).Size.X > stripe.Size.X).toBe(true)
				end
				bear:Destroy()
				grub:Destroy()
				puffin:Destroy()
			end
		end
	end)
	t.test("bear paws stop smoothly and grub legs stay seated through a walking hop", function()
		local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any
		local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
		local bear = Audit.pet(Pets.byId.elderbark_bear)
		local grub = Audit.pet(Pets.byId.wiggle_grub)
		local stop = Audit.run(bear, Audit.STATE.startstop, 10, { geometry = false, shapes = false })
		local hop = Audit.run(grub, Audit.STATE.celebrateWalk, 30)
		t.expect(stop.pops).toBe(0)
		t.expect(hop.tear <= Audit.LIMITS.tear).toBe(true)
	end)
end
