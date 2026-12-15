--!strict
local Logic = game:GetService("ReplicatedStorage").Shared.Logic
local Hearts = require(Logic.HeartLogic)
local Hazard = require(Logic.HazardLogic)

return function(t: any)
	t.test("CAT-07 a telegraphed third charge prevents a mid-rush heal", function()
		local s = Hearts.new()
		for _, hit in { 3.737, 11.620, 19.802 } do
			Hearts.danger(s, hit - 1.1)
			Hearts.recover(s, hit - 0.1)
			t.expect(Hearts.hit(s, hit)).toBe(true)
		end
		t.expect(s.count).toBe(0)
	end)

	t.test("HP-01 immunity covers a burst, recovery waits for safety and stops at three", function()
		local s = Hearts.new()
		t.expect(s.count).toBe(3)
		t.expect(Hearts.hit(s, 0)).toBe(true)
		t.expect(Hearts.hit(s, 1.24)).toBe(false)
		t.expect(s.count).toBe(2)
		t.expect(Hearts.hit(s, 1.25)).toBe(true)
		Hearts.danger(s, 9)
		Hearts.recover(s, 16.99)
		t.expect(s.count).toBe(1)
		Hearts.recover(s, 17)
		t.expect(s.count).toBe(2)
		Hearts.recover(s, 20.99)
		t.expect(s.count).toBe(2)
		Hearts.recover(s, 21)
		Hearts.recover(s, 100)
		t.expect(s.count).toBe(3)
	end)

	t.test("HP-01 pool takes the first heart just after the warning and cannot revive a dead character", function()
		local pool, s = Hazard.newState(), Hearts.new()
		t.expect(Hazard.step(pool, true, 1)).toBe(0)
		for i = 1, 20 do
			local damage = Hazard.step(pool, true, 0.25)
			local now = i * 0.25
			Hearts.danger(s, now)
			if Hazard.burnHit(pool, damage, Hearts.MAX) then
				t.expect(Hearts.hit(s, now)).toBe(true)
			end
			t.expect(s.count).toBe(if i <= 2 then 3 elseif i <= 10 then 2 elseif i <= 19 then 1 else 0)
		end
		Hearts.recover(s, 100)
		t.expect(Hearts.hit(s, 101)).toBe(false)
		t.expect(s.count).toBe(0)
		t.expect(Hearts.new().count).toBe(3)
	end)

	t.test("HP-01 a short hop retains fractional burn, leaving clears it", function()
		local pool = Hazard.newState()
		Hazard.step(pool, true, 0)
		Hazard.burnHit(pool, Hazard.step(pool, true, 1), Hearts.MAX)
		Hazard.step(pool, false, 0.5)
		t.expect(pool.burn > 0).toBe(true)
		t.expect(pool.started).toBe(true)
		Hazard.step(pool, false, 0.5)
		t.expect(pool.burn).toBe(0)
		t.expect(pool.started).toBe(false)
		t.expect(Hazard.step(pool, true, 0.7)).toBe(0)
		t.expect(Hazard.burnHit(pool, Hazard.step(pool, true, 0.5), Hearts.MAX)).toBe(false)
		t.expect(Hazard.burnHit(pool, Hazard.step(pool, true, 0.25), Hearts.MAX)).toBe(true)
	end)
end
