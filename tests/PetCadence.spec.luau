--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PetAnim = require(Shared.Logic.PetAnim)

local PetVisibility = require(Shared.Logic.PetVisibility)

return function(t: any)
	t.test("Camera changes gate each pose independently of the last crowd rank", function()
		local view = PetVisibility.new()
		local function visible(x: number, y: number, z: number, r: number): boolean
			return (PetVisibility.test(view, Vector3.new(x, y, z), r, PetAnim.SLOW_DIST))
		end
		t.expect(visible(0, 0, -10, 1)).toBe(false)
		PetVisibility.refresh(view, CFrame.identity, 800, 800, 90)
		t.expect(visible(0, 0, -120, 1)).toBe(true)
		t.expect(visible(0, 0, -120.1, 2)).toBe(false)
		t.expect(visible(0, 0, 3, 1)).toBe(false)
		t.expect(visible(12, 0, -10, 1)).toBe(false)
		t.expect(visible(-11, 0, -10, 1)).toBe(true)
		t.expect(visible(0, 11, -10, 1)).toBe(true)
		t.expect(visible(0, -12, -10, 1)).toBe(false)
		t.expect(visible(6, 0, 0.1, 1)).toBe(false)
		PetVisibility.refresh(view, CFrame.Angles(0, math.pi, 0), 1600, 800, 90)
		t.expect(visible(0, 0, -10, 1)).toBe(false)
		t.expect(visible(18, 0, 10, 1)).toBe(true)
		PetVisibility.refresh(view, CFrame.identity, 400, 800, 90)
		t.expect(visible(8, 0, -10, 1)).toBe(false)
		PetVisibility.refresh(view, CFrame.identity, 800, 0, 90)
		t.expect(visible(0, 0, -10, 1)).toBe(false)
	end)

	t.test("Slow pets retain individual phases after stalls and full-rate demotions", function()
		local phases, counts = {}, {}
		local phase = 0
		for i = 1, 36 do
			phase = PetAnim.nextPhase(phase)
			phases[i] = phase
			counts[i] = 0
			t.expect(PetAnim.slowDue(0, 0.35, phase)).toBe(true)
			t.expect(PetAnim.slowDue(0.35, 0.35, phase)).toBe(false)
		end
		for _, hz in { 30, 60, 120, 360 } do
			local peak = 0
			for frame = 1, 10 * hz do
				local moved = 0
				local prev, now = 0.35 + (frame - 1) / hz, 0.35 + frame / hz
				for i, p in phases do
					if PetAnim.slowDue(prev, now, p) then
						counts[i] += 1
						moved += 1
					end
				end
				peak = math.max(peak, moved)
			end
			for i, n in counts do
				t.expect(n).toBe(100)
				counts[i] = 0
			end
			print(`[PetCadence] 36 slow pets at {hz} Hz after stall, peak {peak} writes per frame`)
			t.expect(peak <= math.ceil(360 / hz) + 2).toBe(true)
		end
	end)
end
