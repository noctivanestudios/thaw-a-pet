--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rest = require(Shared.Logic.FollowRest)
local Pets = require(Shared.Config.Pets) :: any
local Anim = require(Shared.Logic.PetAnim) :: any
local Audit = require(game:GetService("ServerStorage").Tests.PetAnimAudit) :: any

return function(t: any)
	t.test("FOL-07 sleep letters start on the yawn and vanish on the first wake frame", function()
		for _, seed in { 0, 0.5, 0.91 } do
			for _, asleep in { false, true } do
				local s = Rest.new(seed)
				Rest.step(s, s.sleepAt - 4, false)
				t.expect(Rest.drowsy(s)).toBe(false)
				Rest.step(s, 2, false)
				t.expect(s.yawn > 0 and Rest.drowsy(s)).toBe(true)
				if asleep then
					Rest.step(s, 5, false)
					t.expect(s.phase == "sleep" and Rest.drowsy(s)).toBe(true)
				end
				Rest.step(s, 1 / 60, true)
				t.expect(Rest.drowsy(s)).toBe(false)
			end
		end
	end)

	t.test("FOL-07-AC1 idle windows use total owner time and movement interrupts once", function()
		for _, fps in { 10, 30, 60 } do
			local dt = 1 / fps
			for _, seed in { 0, 0.19, 0.53, 0.81, 1 } do
				local s = Rest.new(seed)
				local cues = {}
				local sit, sleep = nil, nil
				local look, stretch, yawn = 0, 0, 0
				for frame = 1, 58 * fps do
					local cue = Rest.step(s, dt, false)
					if cue then
						table.insert(cues, cue)
					end
					if s.phase == "sit" and not sit then
						sit = frame / fps
					elseif s.phase == "sleep" and not sleep then
						sleep = frame / fps
					end
					look = math.max(look, math.abs(s.look))
					stretch = math.max(stretch, s.stretch)
					yawn = math.max(yawn, s.yawn)
				end
				assert(sit and sit >= 10 and sit <= 15, "sit outside 10-15s")
				assert(sleep and sleep >= 40 and sleep <= 55, "sleep outside 40-55s")
				assert(look > 0.95 and stretch > 0.95 and yawn > 0.95, "missing gesture")
				assert(s.sleep == 1 and s.sit == 1, "did not settle")
				for frame = 1, 2 * fps do
					local cue = Rest.step(s, dt, true)
					if frame == 1 then
						assert(s.phase == "wake" and s.idle == 0 and s.sleep < 1, "did not wake on first frame")
					end
					if cue then
						table.insert(cues, cue)
					end
				end
				t.expect(table.concat(cues, ",")).toBe("sleep,wake,happy")
				t.expect(s.phase).toBe("alert")
				assert(s.sit == 0 and s.sleep == 0 and s.idle == 0, "stale rest after movement")
			end
		end
	end)

	t.test("FOL-07-AC1 one step wakes a half-seated pet and starts a fresh idle clock", function()
		local s = Rest.new(0)
		Rest.step(s, 10.5, false)
		local sit = s.sit
		assert(sit > 0 and sit < 1, "missing sit transition")
		t.expect(Rest.step(s, 1 / 60, true)).toBe("wake")
		assert(s.sit > 0 and s.sit < sit, "seat snapped")
		for _ = 1, 95 do
			Rest.step(s, 0.1, false)
		end
		t.expect(s.phase).toBe("alert")
		Rest.step(s, 0.6, false)
		t.expect(s.phase).toBe("sit")
	end)

	t.test("FOL-07-AC2 all seven families can sleep, wake into a run and use reduced motion", function()
		local families = {}
		local s = Rest.new(Audit.SEED)
		for _, sp in Pets.list do
			local family = Anim.familyOf(sp)
			if families[family] then
				continue
			end
			families[family] = true
			local pet = Audit.pet(sp)
			local result = Audit.run(pet, {
				id = "companion",
				ctx = "follower",
				restAge = s.sleepAt - 3.3,
				from = 0,
				segments = { { secs = 5.6, speed = 0 }, { secs = 1, speed = 14 } },
			}, 30, { every = 3 })
			for _, d in Audit.defects(result) do
				error(`{sp.id} {d.code} {d.where} {d.value}`)
			end
			local rt = Anim.newRuntime(pet.rig, pet.rest0, pet.size0, pet.height, "follower", 0.5)
			rt.companion = Rest.new(0.5)
			Rest.step(rt.companion, rt.companion.sleepAt + 2, false)
			Anim.update(rt, 0.1, 0, "move", false, 1, CFrame.identity)
			assert(rt.blink > 0.8, "missing blink")
			Anim.update(rt, 0.1, 0, "move", true, 1, CFrame.identity)
			assert(
				rt.blink == 0 and not rt.squashing and rt.base.Y <= Anim.LOW_BOB,
				"reduced motion retained full pose"
			)
		end
		for _, family in Anim.FAMILIES do
			assert(families[family], family)
		end
	end)
end
