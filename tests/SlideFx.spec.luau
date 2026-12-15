--!strict
-- The belly slide's trail and spray (Studio G4 D3, 2026-12-10, ZON-08-AC4 "the belly slide reads
-- clearly"; Logic/SlideFx, drawn by Controllers/CatchController). Unit: the streak lies flat on the ground
-- behind the pet, piece to piece along its path, over a slick sheet's frost rim, half the pet's length
-- wide within its bounds, and fades out by its life; the longest slide a twist allows fits the piece cap;
-- chips are cubes thrown out of both flanks and up, never backwards or under the ground, and gone by
-- their life; nothing is round. Before G4 D3 a slide drew one puff at its start and nothing else.
-- Offline: lune run tools/sim/run_specs.luau SlideFx.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SlideFx = require(Shared.Logic.SlideFx) :: any
local SlickLogic = require(Shared.Logic.SlickLogic) :: any
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Biomes = require(Shared.Config.Biomes) :: any

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

return function(t: any)
	t.test("G4 D3 the streak: flat pieces end to end along the slide, over the rim, then gone", function()
		t.expect(SlideFx.width(0.5)).toBe(SlideFx.TRAIL_WIDTH[1])
		t.expect(SlideFx.width(100)).toBe(SlideFx.TRAIL_WIDTH[2])
		t.expect(near(SlideFx.width(2.4), 1.2)).toBe(true)
		t.expect(SlideFx.width(0 / 0)).toBe(SlideFx.TRAIL_WIDTH[1])
		-- too close to draw
		local none = SlideFx.segment(Vector3.new(1, 0.3, 1), Vector3.new(1.01, 0.3, 1.01), 1)
		t.expect(none).toBe(nil)
		-- a slide along a bending line, laid the way the controller lays it (every TRAIL_STEP studs)
		local ground = 0.3
		local from: Vector3? = nil
		local pieces: { { cf: CFrame, size: Vector3, a: Vector3, b: Vector3 } } = {}
		for k = 0, 120 do
			local s = k * 0.4
			local p = Vector3.new(s, ground, 0.004 * s * s)
			if not from then
				from = p
			else
				local a = from :: Vector3
				if Vector3.new(p.X - a.X, 0, p.Z - a.Z).Magnitude >= SlideFx.TRAIL_STEP then
					local cf, size = SlideFx.segment(a, p, 1)
					t.expect(cf ~= nil and size ~= nil).toBe(true)
					table.insert(pieces, { cf = cf :: CFrame, size = size :: Vector3, a = a, b = p })
					from = p
				end
			end
		end
		t.expect(#pieces >= 30).toBe(true)
		for i, pc in pieces do
			-- flat, a block of the width, from a to b in plan
			t.expect(near(pc.cf.UpVector.Y, 1, 1e-6)).toBe(true)
			t.expect(near(pc.size.X, 1) and near(pc.size.Y, SlideFx.TRAIL_THICK)).toBe(true)
			local ends = {
				pc.cf:PointToWorldSpace(Vector3.new(0, 0, -pc.size.Z / 2)),
				pc.cf:PointToWorldSpace(Vector3.new(0, 0, pc.size.Z / 2)),
			}
			local hitA, hitB = false, false
			for _, e in ends do
				hitA = hitA or (Vector2.new(e.X - pc.a.X, e.Z - pc.a.Z).Magnitude < 1e-4)
				hitB = hitB or (Vector2.new(e.X - pc.b.X, e.Z - pc.b.Z).Magnitude < 1e-4)
			end
			t.expect(hitA and hitB).toBe(true)
			-- its underside over the ground and over a slick sheet's frost rim
			local under = pc.cf.Position.Y - pc.size.Y / 2
			t.expect(near(under, ground + SlideFx.TRAIL_UP, 1e-5)).toBe(true)
			t.expect(under > ground + SlickLogic.RIM_UP).toBe(true)
			-- end to end: each piece starts where the last one ended
			if i > 1 then
				t.expect((pieces[i - 1].b - pc.a).Magnitude < 1e-9).toBe(true)
			end
		end
		-- fresh, then fading, gone at its life
		t.expect(SlideFx.trailAlpha(0)).toBe(SlideFx.TRAIL_ALPHA)
		local last = SlideFx.trailAlpha(0)
		for k = 1, 40 do
			local a = SlideFx.trailAlpha(k * SlideFx.TRAIL_LIFE / 40)
			t.expect(a >= last - 1e-9).toBe(true)
			last = a
		end
		t.expect(SlideFx.trailAlpha(SlideFx.TRAIL_LIFE)).toBe(1)
		-- the longest slide (a twist's slide on a sheet, at Polar's walk cap) fits the cap
		local tw = Archetypes.TWISTS.slide
		local longest = tw.slideFor * tw.slick * CatchLogic.speedCap(Biomes.byId.polar.rules.gear)
		t.expect(math.ceil(longest / SlideFx.TRAIL_STEP) <= SlideFx.MAX_TRAIL).toBe(true)
	end)

	t.test("G4 D3 the chips: cubes out of both flanks and up, never backwards or under the ground", function()
		local rng = Random.new(7)
		local ground = 0.3
		local at = Vector3.new(10, ground, -4)
		for _, dir in { Vector3.new(1, 0, 0), Vector3.new(-0.6, 0, 0.8), Vector3.new(0, 0, 0) } do
			for _ = 1, 20 do
				local burst = SlideFx.burst(at, dir, 2.4, 32, rng)
				t.expect(#burst).toBe(2)
				local d = if dir.Magnitude > 0 then dir.Unit else Vector3.new(0, 0, -1)
				local side = Vector3.new(-d.Z, 0, d.X)
				local sides = {}
				for _, c in burst do
					t.expect(c.size >= SlideFx.CHIP_SIZE[1] and c.size <= SlideFx.CHIP_SIZE[2]).toBe(true)
					t.expect(c.vel.Y >= SlideFx.CHIP_UP[1]).toBe(true)
					t.expect(c.vel:Dot(d) >= -1e-9).toBe(true) -- never back into the pet's path
					t.expect(near(c.ground, ground, 1e-5)).toBe(true)
					table.insert(sides, math.sign(c.vel:Dot(side)))
					-- its flight: on or over the ground, gone by its life
					for k = 0, 30 do
						local age = k * SlideFx.CHIP_LIFE / 30
						local cf, alpha = SlideFx.chipAt(c, age)
						t.expect(cf.Position.Y - c.size / 2 >= ground - 1e-5).toBe(true)
						t.expect(alpha >= 0 and alpha <= 1).toBe(true)
					end
					local _, gone = SlideFx.chipAt(c, SlideFx.CHIP_LIFE)
					t.expect(gone).toBe(1)
				end
				t.expect(sides[1] * sides[2]).toBe(-1) -- one out of each flank
			end
		end
		-- bad numbers never make NaN chips
		for _, c in SlideFx.burst(at, Vector3.new(1, 0, 0), 0 / 0, 0 / 0, rng) do
			local cf = SlideFx.chipAt(c, 0.2)
			t.expect(cf.Position == cf.Position).toBe(true)
		end
	end)
end
