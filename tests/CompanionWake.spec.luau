--!strict
-- FOL-07. FollowRest runs on the owner clock even when a distant pose is
-- sampled at 10 Hz. The first four samples must unfold without a leg snap.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rest = require(shared.Logic.FollowRest)
local Pets = require(shared.Config.Pets)
local PetLogic = require(shared.Logic.PetLogic)
local Audit = require(game:GetService("ServerStorage").Tests.PetAnimAudit) :: any

return function(t: any)
	t.test("FOL-07 a partial or full seat eases into a stride over the same 0.4 seconds", function()
		for _, age in { "sitting", "falling asleep", "asleep" } do
			for _, hz in { 10, 30, 60 } do
				local s = Rest.new(0.5)
				local start = if age == "sitting"
					then s.sitAt + 0.48
					elseif age == "falling asleep" then s.sleepAt + 0.9
					else s.sleepAt + 2
				Rest.step(s, start, false)
				local sit, sleep = s.sit, s.sleep
				assert(sit > 0 and (age == "sitting" or sleep > 0), "invalid starting pose")
				for n = 1, hz * 0.4 do
					-- A single step wakes the pet. It finishes unfolding if the owner stops.
					Rest.step(s, 1 / hz, n == 1)
					if n == hz * 0.2 then
						assert(
							math.abs(s.sit - sit / 2) < 1e-6 and math.abs(s.sleep - sleep / 2) < 1e-6,
							"interrupted seat snapped"
						)
					end
					if n == hz * 0.3 then
						assert(s.sit > 0 and s.sit < 0.2 * sit, "hard stop on the last sample")
					end
				end
				assert(s.sit == 0 and s.sleep == 0 and s.phase == "wake", "incorrect release duration")
			end
		end
	end)

	t.test("FOL-07 distant beaver and owlbear release the hind legs without a frame spike", function()
		for _, id in { "dambuilder", "eclipse_owlbear" } do
			local pet = Audit.pet(Pets.byId[id])
			for _, smooth in { false, true } do
				local segments = { { secs = 5.6, speed = 0 } }
				for i = 1, 10 do
					table.insert(segments, { secs = 0.1, speed = if smooth then 16 * (1 - math.exp(-i)) else 16 })
				end
				local result = Audit.run(pet, {
					id = "wake",
					ctx = "follower",
					scale = PetLogic.worldScale(id, 2.6),
					from = 0,
					restAge = Rest.new(Audit.SEED).sleepAt - 3.3,
					segments = segments,
				}, 10)
				assert(result.frames == 66, "missing wake frames")
				for _, defect in Audit.defects(result) do
					error(`{id} {defect.code} {defect.where} {defect.value}`)
				end
			end
		end
	end)
end
