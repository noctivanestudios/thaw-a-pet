--!strict
-- 16 players per server (GAME_SPEC rev 112; SRV-01-AC1, AC3): the 16-pen hub layout, the nearest-gate
-- pen order, the pen hand-out and the crowd slots. Pure: runs offline
-- (`lune run tools/sim/run_specs.luau Players16.spec`); the built hub is checked in World.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HubLayout = require(Shared.HubLayout) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any

-- The rev 7 pens 1-10 (two columns of 5 at x -158 / 158, facing the plaza): they must not move.
local REV7 = {
	Vector3.new(-158, 0, -104),
	Vector3.new(-158, 0, -52),
	Vector3.new(-158, 0, 0),
	Vector3.new(-158, 0, 52),
	Vector3.new(-158, 0, 104),
	Vector3.new(158, 0, -104),
	Vector3.new(158, 0, -52),
	Vector3.new(158, 0, 0),
	Vector3.new(158, 0, 52),
	Vector3.new(158, 0, 104),
}
local WALK_GAP = 12 -- studs kept free between two pens' kerbs (a walk between them)
local BACK_ROOM = 20 -- studs between a pen's back wall and the lobby edge (edge trees, flags)

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- A pen's kerb as an axis-aligned rect (every pen faces along X or Z).
local function kerb(i: number): { minX: number, maxX: number, minZ: number, maxZ: number }
	local cf = HubLayout.base(i).cframe
	local look = cf.LookVector
	local w, d = HubLayout.BASE_WIDTH + 2, HubLayout.BASE_DEPTH + 2
	local hx, hz = if math.abs(look.X) > 0.5 then d / 2 else w / 2, if math.abs(look.X) > 0.5 then w / 2 else d / 2
	local p = cf.Position
	return { minX = p.X - hx, maxX = p.X + hx, minZ = p.Z - hz, maxZ = p.Z + hz }
end

local function gateDist(i: number): number
	return flat(HubLayout.base(i).spawn.Position, HubLayout.ZONE_GATE.Position)
end

return function(t: any)
	t.test("SRV-01-AC1 16 pens; pens 1-10 at their rev 7 places, facing the plaza", function()
		t.expect(HubLayout.BASE_COUNT).toBe(16)
		for i, p in REV7 do
			local cf = HubLayout.base(i).cframe
			t.expect((cf.Position - p).Magnitude < 1e-6).toBe(true)
			t.expect(cf.LookVector.X * p.X < 0).toBe(true) -- towards the middle
		end
		-- pens 11-16 run west to east south of the Heat Tower (rev 142): 11 and 16 are the columns' sixth
		-- pens, 52 studs on from pens 5 and 10 and facing the plaza like them; 12-15 are the south row,
		-- facing north at the Heat Tower and the gate
		local lastX = -math.huge
		for i = 11, 16 do
			local cf = HubLayout.base(i).cframe
			if i == 11 or i == 16 then
				local fifth = HubLayout.base(i - 6).cframe -- pen 5 or 10
				t.expect((cf.Position - (fifth.Position + Vector3.new(0, 0, 52))).Magnitude < 1e-6).toBe(true)
				t.expect(cf.LookVector:Dot(fifth.LookVector) > 0.999).toBe(true)
			else
				t.expect(cf.LookVector.Z < -0.99).toBe(true)
			end
			t.expect(cf.Position.X > lastX).toBe(true)
			t.expect(cf.Position.Z > HubLayout.TOWER_CENTER.Z).toBe(true)
			lastX = cf.Position.X
		end
		t.expect(function()
			HubLayout.base(17)
		end).toThrow()
	end)

	t.test("SRV-01-AC1 pens keep a walk between them and room behind them inside the lobby", function()
		local n = HubLayout.BASE_COUNT
		for i = 1, n do
			local a = kerb(i)
			-- inside the lobby, with room behind the back wall
			t.expect(a.minX >= -HubLayout.LOBBY_HALF_X and a.maxX <= HubLayout.LOBBY_HALF_X).toBe(true)
			t.expect(a.minZ >= HubLayout.LOBBY_MIN_Z and a.maxZ <= HubLayout.LOBBY_MAX_Z).toBe(true)
			local cf = HubLayout.base(i).cframe
			local back = cf.Position - cf.LookVector * (HubLayout.BASE_DEPTH / 2)
			local room = if math.abs(cf.LookVector.X) > 0.5
				then HubLayout.LOBBY_HALF_X - math.abs(back.X)
				else HubLayout.LOBBY_MAX_Z - back.Z
			t.expect(`pen {i} room behind {room >= BACK_ROOM}`).toBe(`pen {i} room behind true`)
			for j = i + 1, n do
				local b = kerb(j)
				local gapX = math.max(b.minX - a.maxX, a.minX - b.maxX)
				local gapZ = math.max(b.minZ - a.maxZ, a.minZ - b.maxZ)
				t.expect(`pens {i},{j} gap {math.max(gapX, gapZ) >= WALK_GAP}`).toBe(`pens {i},{j} gap true`)
			end
		end
		-- the Core Ice court, the Heat Tower plaza and the gate apron stay clear of every pen
		for i = 1, n do
			local p = HubLayout.base(i).cframe.Position
			t.expect(flat(p, HubLayout.CORE_CENTER) > 28 + 30).toBe(true)
			t.expect(flat(p, HubLayout.TOWER_CENTER) > 45 + 30).toBe(true)
			t.expect(flat(p, HubLayout.ZONE_GATE.Position) > 60).toBe(true)
		end
	end)

	t.test("SRV-01-AC1 every spawn stands at its pen's front and faces the zone 1 gate", function()
		for i = 1, HubLayout.BASE_COUNT do
			local L = HubLayout.base(i)
			local front = L.cframe.Position + L.cframe.LookVector * (HubLayout.BASE_DEPTH / 2)
			t.expect(flat(L.spawn.Position, front) < 1e-4).toBe(true)
			local toGate = (HubLayout.ZONE_GATE.Position - L.spawn.Position) * Vector3.new(1, 0, 1)
			t.expect(L.spawn.LookVector:Dot(toGate.Unit) > 0.999).toBe(true)
		end
	end)

	t.test("SRV-01-AC1 CLAIM_ORDER: every pen once, nearest the gate first; the walk stays close to rev 7", function()
		local order = HubLayout.CLAIM_ORDER
		t.expect(#order).toBe(HubLayout.BASE_COUNT)
		local seen = {}
		for k, i in order do
			t.expect(seen[i]).toBe(nil)
			seen[i] = true
			if k > 1 then
				local prev = order[k - 1]
				local dp, di = gateDist(prev), gateDist(i)
				t.expect(dp < di - 1e-6 or (math.abs(dp - di) <= 1e-6 and prev < i)).toBe(true)
			end
		end
		t.expect(order[1]).toBe(1)
		-- rev 7: the ten pens were 155-308 studs from the gate; they come first, so a server of up to 10
		-- players uses exactly them and no first walk is longer than before
		local nearestTen = 0
		for k = 1, 10 do
			nearestTen = math.max(nearestTen, gateDist(order[k]))
			t.expect(order[k] <= 10).toBe(true)
		end
		t.expect(gateDist(order[1]) >= 154 and gateDist(order[1]) <= 156).toBe(true)
		t.expect(nearestTen <= 308).toBe(true)
		-- rev 142: the columns' sixth pens are the farthest (355 studs; the rev 112 south row's ends 333)
		t.expect(gateDist(order[#order]) <= 355).toBe(true)
	end)

	t.test("SRV-01-AC1 claimBase hands out pens in CLAIM_ORDER and reuses a freed pen", function()
		local owners: { [number]: any } = {}
		local order = HubLayout.CLAIM_ORDER
		for k = 1, 16 do
			t.expect(ExhibitLogic.claimBase(owners, `p{k}`, HubLayout.BASE_COUNT, order)).toBe(order[k])
		end
		t.expect(ExhibitLogic.claimBase(owners, "p17", HubLayout.BASE_COUNT, order)).toBe(nil)
		t.expect(ExhibitLogic.claimBase(owners, "p3", HubLayout.BASE_COUNT, order)).toBe(order[3])
		-- the 12th player's pen frees up; the next joiner takes the nearest free one: that pen
		ExhibitLogic.freeBase(owners, "p12")
		ExhibitLogic.freeBase(owners, "p15")
		t.expect(ExhibitLogic.claimBase(owners, "p18", HubLayout.BASE_COUNT, order)).toBe(order[12])
		t.expect(ExhibitLogic.claimBase(owners, "p19", HubLayout.BASE_COUNT, order)).toBe(order[15])
		-- without an order: the lowest free index, as before
		local plain: { [number]: any } = {}
		t.expect(ExhibitLogic.claimBase(plain, "a", 16)).toBe(1)
		t.expect(ExhibitLogic.claimBase(plain, "b", 16)).toBe(2)
	end)

	t.test("SRV-01-AC3 crowd slots: 30 up to 10 players in a zone, +1 per player above, at most 36", function()
		t.expect(IceSpawnLogic.slotsFor(0)).toBe(IceSpawnLogic.PER_ZONE)
		t.expect(IceSpawnLogic.slotsFor(10)).toBe(IceSpawnLogic.PER_ZONE)
		t.expect(IceSpawnLogic.slotsFor(11)).toBe(IceSpawnLogic.PER_ZONE + 1)
		t.expect(IceSpawnLogic.slotsFor(16)).toBe(IceSpawnLogic.PER_ZONE + 6)
		t.expect(IceSpawnLogic.slotsFor(20)).toBe(IceSpawnLogic.PER_ZONE + 6)
		t.expect(IceSpawnLogic.slotsFor(0 / 0)).toBe(IceSpawnLogic.PER_ZONE)
		t.expect(IceSpawnLogic.slotsFor(-3)).toBe(IceSpawnLogic.PER_ZONE)
		t.expect(IceSpawnLogic.PER_ZONE).toBe(30)
	end)
end
