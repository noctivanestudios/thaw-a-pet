--!strict
-- FOL-07 / ANM-01. At the distant tier Glintfox landed its last celebrating
-- hop in the same frame as a forward nod. The shine marked the largest jump.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any

return function(t: any)
	t.test("Glintfox lands two clear hops without snapping its head or shifting its eyes", function()
		local pet = Audit.pet(Pets.byId.glintfox)
		local state = table.clone(Audit.STATE.celebrateWalk)
		state.restAge = 0 -- attach the same companion state as FollowerController
		local prepared = Audit.prepare(pet, 1)
		local eye, shine = pet.rig.index.Eye2, pet.rig.index.EyeShine2
		local rest = pet.rest0[eye]:ToObjectSpace(pet.rest0[shine]).Position
		for _, fps in { 10, 30, 60 } do
			local peaks = { 0, 0 }
			local drift = 0
			local function record(rt: any, time: number)
				local offset = rt.pose[eye]:ToObjectSpace(rt.pose[shine]).Position
				drift = math.max(drift, (offset - rest).Magnitude)
				local hop = if time < 1.5 then 1 else 2
				peaks[hop] = math.max(peaks[hop], rt.base.Y)
			end
			local result = Audit.run(pet, state, fps, { geometry = false, shapes = false, record = record }, prepared)
			t.expect(result.pops).toBe(0)
			t.expect(drift < 0.0001).toBe(true)
			for _, peak in peaks do
				t.expect(peak > (if fps == 10 then 0.45 else 0.49)).toBe(true)
			end
		end
	end)
end
