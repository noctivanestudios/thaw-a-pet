--!strict
-- Follower pets read the ground at most 10 times a second while they move and once a second while
-- they stand (Codex audit 3.3, Logic/GroundSample), instead of every render frame. Pure: runs
-- offline in Lune (`lune run tools/sim/run_specs.luau GroundSample.spec`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GroundSample =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("GroundSample"))

-- Raycasts one follower makes in `seconds` at `fps`, moving at `speed` studs/s, the way
-- FollowerController.groundUnder asks.
local function rays(fps: number, speed: number, seconds: number): number
	local dt = 1 / fps
	local x, at, age = 0, nil :: number?, 0
	local n = 0
	for _ = 1, math.floor(seconds * fps) do
		x += speed * dt
		age += dt
		local moved = if at then math.abs(x - at) else 0
		if GroundSample.due(at ~= nil, age, moved) then
			n += 1
			at, age = x, 0
		end
	end
	return n
end

return function(t: any)
	t.test("a pet never read reads at once", function()
		t.expect(GroundSample.due(false, 0, 0)).toBe(true)
	end)

	t.test("a walking pet reads about 10 times a second at any frame rate", function()
		for _, fps in { 30, 60, 144, 240 } do
			local perSecond = rays(fps, 16, 10) / 10
			t.expect(perSecond <= GroundSample.RATE + 0.1).toBe(true)
			t.expect(perSecond >= GroundSample.RATE * 0.75).toBe(true)
		end
	end)

	t.test("a standing or creeping pet reads once a second", function()
		t.expect(rays(60, 0, 10)).toBe(10)
		-- creeping: less than MOVE studs per second
		t.expect(rays(60, 0.2, 10) <= 11).toBe(true)
		-- slow walking: a read every MOVE studs (0.5 studs/s = 2 a second)
		t.expect(rays(60, 0.5, 10) <= 21).toBe(true)
	end)

	t.test("10 followers at 60 FPS: at most 100 reads a second (was 600)", function()
		local before = 10 * 60
		local after = 10 * rays(60, 16, 10) / 10
		t.expect(before).toBe(600)
		t.expect(after <= 100).toBe(true)
	end)

	-- Codex audit 2026-12-04 #12: a follower rose with a jumping owner (a ray from the jumping root missed
	-- and fell back to the feet; a lower hit was clamped to 2 studs under those feet). FollowerController
	-- now stands followers on the owner's ground (GroundSample.support) and eases with GroundSample.ease.
	t.test("audit 2026-12-04 #12: a follower stays on the ground while its owner jumps", function()
		local STAND, GROUND = 3, 10
		local rootY0 = GROUND + STAND
		-- the owner's ground read through a 7.2-stud jump: the ray reaches JUMP_REACH under the feet
		local support: number? = nil
		local y: number? = nil
		local highest = -math.huge
		for i = 0, 60 do
			local k = i / 60
			local rootY = rootY0 + 7.2 * 4 * k * (1 - k)
			local feet = rootY - STAND
			local hit = if feet - GROUND <= GroundSample.JUMP_REACH then GROUND else nil
			if i % 3 == 0 then
				hit = nil -- a transient miss now and then
			end
			support = GroundSample.support(hit, support, feet)
			-- the pet's own ray misses every other frame too (off a ledge's edge for a moment)
			local under = if i % 2 == 0 then GROUND else nil
			y = GroundSample.ease(y, GroundSample.followY(under, support :: number), 1 / 60, 12)
			highest = math.max(highest, y :: number)
		end
		t.expect(math.abs(highest - GROUND) < 1e-6).toBe(true) -- never rose (was up to 5.2 studs)
		-- the old rule for comparison: clamp(ground or feet, feet - 2, feet + 2) at the jump's top
		local feetTop = rootY0 + 7.2 - STAND
		t.expect(math.clamp(GROUND, feetTop - 2, feetTop + 2) > GROUND + 5).toBe(true)
	end)

	t.test("audit 2026-12-04 #12: a lower ground under the pet, a miss and a landing on another level", function()
		-- the owner stands on ground 10; the pet's ground is 1 lower (a step): it stands there
		t.expect(GroundSample.followY(9, 10)).toBe(9)
		-- far lower (a pit beside the owner) or higher (a wall top): within STEP of the owner's ground
		t.expect(GroundSample.followY(-5, 10)).toBe(10 - GroundSample.STEP)
		t.expect(GroundSample.followY(30, 10)).toBe(10 + GroundSample.STEP)
		-- a miss stands on the owner's ground, not on its feet
		t.expect(GroundSample.followY(nil, 10)).toBe(10)
		-- the owner's ground: a hit wins, then the last reading, then the feet before any reading
		t.expect(GroundSample.support(4, 10, 20)).toBe(4)
		t.expect(GroundSample.support(nil, 10, 20)).toBe(10)
		t.expect(GroundSample.support(nil, nil, 20)).toBe(20)
		-- a landing 12 studs lower (jumped off a ledge): put there at once, not glided through the air
		t.expect(GroundSample.ease(10, -2, 1 / 60, 12)).toBe(-2)
		-- a small step eases
		local eased = GroundSample.ease(10, 9, 1 / 60, 12)
		t.expect(eased < 10 and eased > 9).toBe(true)
		t.expect(GroundSample.ease(nil, 3, 1 / 60, 12)).toBe(3)
	end)
end
