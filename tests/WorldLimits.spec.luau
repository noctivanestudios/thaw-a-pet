--!strict
-- R13 rev 141 (out of the world): Logic/WorldLimits (the walled world as boxes: the lobby, the eight
-- zones, the gate passage through every border wall) and the presence decision's outside case in
-- Logic/ZoneLogic (back to the last safe spot after OUTSIDE_GRACE; a locked zone stays immediate).
-- Pure: runs offline (lune run tools/sim/run_specs.luau WorldLimits.spec) and in Studio. Every spot the
-- shared data places a player at or leads them to (spawns, pens, arrivals, gates, barrier prompts, the
-- crater and the tower) is inside; tests/World.spec checks the built world's walkways, secret
-- anchors, landmarks and boundary walls against the same boxes. The live 1 Hz loop is tests/Zones.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local HubLayout = require(Shared.HubLayout) :: any
local WorldLimits = require(Shared.Logic.WorldLimits) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any

local ROOT = 3 -- a standing character's root above the ground

local function same(a: Vector3?, b: Vector3?): boolean
	return a ~= nil and b ~= nil and (a - b).Magnitude < 1e-6
end

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

return function(t: any)
	local hub = WorldLimits.hubRect()
	local birch, amber = Biomes.list[1], Biomes.list[2]
	local last = Biomes.list[#Biomes.list]
	local S = WorldLimits.SLACK

	local function expectIn(label: string, pos: Vector3)
		t.expect(`{label} {pos}: {WorldLimits.inWorld(pos)}`).toBe(`{label} {pos}: true`)
	end
	local function expectOut(label: string, pos: Vector3)
		t.expect(`{label} {pos}: {WorldLimits.inWorld(pos)}`).toBe(`{label} {pos}: false`)
	end

	t.test("rev 141 world boxes: the lobby, eight zones and a passage through every border wall", function()
		-- rev 147 (R46, SCAR-04): + the Heartwood and its gate passage, 19 (tests/Heartwood.spec)
		t.expect(#WorldLimits.BOXES).toBe(1 + 2 * #Biomes.list + 2)
		t.expect(#WorldLimits.BOXES).toBe(19)
		-- the lobby: X +-200, from the border wall's face (-173) to the south wall (197)
		t.expect(hub.minX).toBe(-HubLayout.LOBBY_HALF_X)
		t.expect(hub.maxX).toBe(HubLayout.LOBBY_HALF_X)
		t.expect(hub.maxZ).toBe(HubLayout.LOBBY_MAX_Z)
		t.expect(hub.minZ).toBe(HubLayout.LOBBY_MIN_Z - Biomes.BORDER / 2 + WorldLimits.ZONE_WALL_THICK / 2)
		-- the walkable lobby (ZoneLogic.inLobby) and every zone footprint lie inside their walls
		t.expect(hub.minZ <= HubLayout.LOBBY_MIN_Z).toBe(true)
		for _, b in Biomes.list do
			local r = WorldLimits.zoneRect(b)
			t.expect(r.minX <= b.origin.X - b.size.X / 2 and r.maxX >= b.origin.X + b.size.X / 2).toBe(true)
			t.expect(r.minZ <= Biomes.exitZ(b) and r.maxZ >= Biomes.entryZ(b)).toBe(true)
		end
		-- each passage spans its border wall exactly (no gap, no overlap with an area) at the gate's width
		for i, b in Biomes.list do
			local p = WorldLimits.passage(i)
			local prev = if i == 1 then hub else WorldLimits.zoneRect(Biomes.list[i - 1])
			t.expect(p.maxZ).toBe(prev.minZ)
			t.expect(p.minZ).toBe(WorldLimits.zoneRect(b).maxZ)
			t.expect(p.maxZ - p.minZ).toBe(WorldLimits.ZONE_WALL_THICK)
			t.expect(p.maxX - p.minX).toBe(HubLayout.GATE_WIDTH)
			t.expect(p.top).toBe(WorldLimits.GATE_TOP)
			-- the gate's centre line (where the frost barrier stands) is in it
			local gz = ZoneLogic.gateZ(i)
			t.expect(gz > p.minZ and gz < p.maxZ).toBe(true)
		end
		-- the last zone has no zone beyond it: rev 147, only the Heartwood's gate passage at its axis
		local beyondLast = WorldLimits.zoneRect(last).minZ - S - 1
		t.expect(WorldLimits.boxAt(v(0, ROOT, beyondLast))).toBe("gate_inner")
		t.expect(WorldLimits.boxAt(v(HubLayout.GATE_WIDTH / 2 + S + 1, ROOT, beyondLast))).toBe(nil)
		t.expect(WorldLimits.CEILING > WorldLimits.WALL_TOP).toBe(true)
		t.expect(WorldLimits.FLOOR < 0).toBe(true)
	end)

	t.test("rev 141 inWorld: the lobby, its pens and spawns, the crater and the tower", function()
		expectIn("lobby centre", v(0, ROOT, 0))
		expectIn("lobby spawn pad", v(0, 0.5 + ROOT, 0))
		expectIn("centre spawn", HubLayout.CENTER_SPAWN.Position)
		expectIn("tower", HubLayout.TOWER_CENTER + v(0, ROOT, 0))
		expectIn("core crater", HubLayout.CORE_CENTER + v(0, ROOT, 0))
		expectIn("zone 1 gate (lobby side)", HubLayout.ZONE_GATE.Position + v(0, ROOT, 1))
		for i = 1, HubLayout.BASE_COUNT do
			local L = HubLayout.base(i)
			expectIn(`pen {i} spawn`, L.spawn.Position)
			for _, c in { v(-1, 0, -1), v(1, 0, -1), v(-1, 0, 1), v(1, 0, 1) } do
				local corner = L.cframe
					* CFrame.new(c.X * HubLayout.BASE_WIDTH / 2, ROOT, c.Z * HubLayout.BASE_DEPTH / 2)
				expectIn(`pen {i} corner`, corner.Position)
			end
			for k, ped in L.pedestals do
				expectIn(`pen {i} pedestal {k}`, ped.Position + v(0, ROOT, 0))
			end
		end
		-- just inside every lobby wall face, and standing on a pen's back step
		expectIn("lobby west", v(hub.minX + 1, ROOT, 0))
		expectIn("lobby east", v(hub.maxX - 1, ROOT, 0))
		expectIn("lobby south", v(0, ROOT, hub.maxZ - 1))
		expectIn("lobby north-west corner", v(hub.minX + 1, ROOT, hub.minZ + 1))
		expectIn("lobby, a jump up", v(0, ROOT + 7.5, 0))
	end)

	t.test("rev 141 inWorld: every zone (arrival, centre, corners, barrier) and every passage", function()
		for i, b in Biomes.list do
			local r = WorldLimits.zoneRect(b)
			expectIn(`{b.id} arrival`, HubLayout.zoneArrival(b.id).Position)
			expectIn(`{b.id} centre`, b.origin + v(0, ROOT, 0))
			for _, c in
				{
					v(r.minX + 1, ROOT, r.minZ + 1),
					v(r.maxX - 1, ROOT, r.minZ + 1),
					v(r.minX + 1, ROOT, r.maxZ - 1),
					v(r.maxX - 1, ROOT, r.maxZ - 1),
				}
			do
				expectIn(`{b.id} corner`, c)
			end
			-- the walk through the gate into this zone: barrier front, prompt, gate line, both faces
			expectIn(`{b.id} barrier front`, ZoneLogic.barrierFront(i))
			expectIn(`{b.id} prompt`, ZoneLogic.promptPoint(i))
			expectIn(`{b.id} gate`, ZoneLogic.gatePoint(i))
			local p = WorldLimits.passage(i)
			local mid = (p.minZ + p.maxZ) / 2
			expectIn(`{b.id} passage middle`, v((p.minX + p.maxX) / 2, ROOT, mid))
			expectIn(`{b.id} passage west side`, v(p.minX + 1, ROOT, mid))
			expectIn(`{b.id} passage east side`, v(p.maxX - 1, ROOT, mid))
			expectIn(`{b.id} passage, a jump up`, v(0, 1 + ROOT + 7.5, mid))
			for z = p.minZ - 2, p.maxZ + 2, 1 do
				expectIn(`{b.id} walk through the gate`, v(0, ROOT, z))
			end
		end
	end)

	t.test("rev 141 outside: past the walls, in a border wall beside a gate, above, below, NaN", function()
		local out = S + 1
		expectOut("past the lobby's west wall", v(hub.minX - out, ROOT, 0))
		expectOut("past the lobby's east wall", v(hub.maxX + out, ROOT, 0))
		expectOut("past the lobby's south wall", v(0, ROOT, hub.maxZ + out))
		expectOut(
			"in the lobby's north wall beside the gate",
			v(HubLayout.GATE_WIDTH / 2 + out, ROOT, (hub.minZ + WorldLimits.zoneRect(birch).maxZ) / 2)
		)
		expectOut("in the lobby's north wall far from the gate", v(150, ROOT, hub.minZ - out))
		for i, b in Biomes.list do
			local r = WorldLimits.zoneRect(b)
			local p = WorldLimits.passage(i)
			local mid = (p.minZ + p.maxZ) / 2
			expectOut(`past {b.id}'s west wall`, v(r.minX - out, ROOT, b.origin.Z))
			expectOut(`past {b.id}'s east wall`, v(r.maxX + out, ROOT, b.origin.Z))
			expectOut(`in {b.id}'s entry wall beside the gate`, v(p.minX - out, ROOT, mid))
			expectOut(`in {b.id}'s entry wall beside the gate`, v(p.maxX + out, ROOT, mid))
			-- over the gate passage, above the boundary lid
			expectOut(`over {b.id}'s gate`, v(0, WorldLimits.GATE_TOP + 1, mid))
		end
		-- rev 147: the last zone's end wall opens only at its axis, into the Heartwood's gate passage
		expectOut(
			"in the last zone's end wall beside the Heartwood gate",
			v(HubLayout.GATE_WIDTH / 2 + out, ROOT, WorldLimits.zoneRect(last).minZ - out)
		)
		expectOut("beyond the Heartwood's far wall", v(0, ROOT, WorldLimits.heartwoodRect().minZ - out))
		-- the snow outside the walls (the "Outer" ground runs 700 studs past them)
		expectOut("on the outer snow beside Birch", v(400, ROOT, birch.origin.Z))
		-- the slack: pressed against a wall (and a little into it) is still inside
		expectIn("pressed against the lobby's west wall", v(hub.minX - S + 0.5, ROOT, 0))
		-- high above the map: up to the ceiling inside, above it outside
		expectIn("at the ceiling over the lobby", v(0, WorldLimits.CEILING, 0))
		expectOut("over the ceiling above the lobby", v(0, WorldLimits.CEILING + 1, 0))
		expectOut("high above Amber", v(amber.origin.X, 500, amber.origin.Z))
		-- under the ground
		expectIn("at the floor under the lobby", v(0, WorldLimits.FLOOR, 0))
		expectOut("under the lobby's ground", v(0, WorldLimits.FLOOR - 1, 0))
		expectOut("fallen far under Birch", v(0, -400, birch.origin.Z))
		-- not a number, far away
		expectOut("NaN", v(0 / 0, ROOT, 0))
		expectOut("NaN height", v(0, 0 / 0, 0))
		expectOut("far away", v(1e6, ROOT, 1e6))
		t.expect(WorldLimits.boxAt(v(0, ROOT, 0))).toBe("hub")
		t.expect(WorldLimits.boxAt(birch.origin + v(0, ROOT, 0))).toBe(birch.id)
		local p1 = WorldLimits.passage(1)
		t.expect(WorldLimits.boxAt(v(0, ROOT, (p1.minZ + p1.maxZ) / 2))).toBe(`gate_{birch.id}`)
	end)

	t.test("rev 141 presence: outside the world goes back to the last safe spot after the grace", function()
		local open = { [birch.id] = true }
		local inBirch = HubLayout.zoneArrival(birch.id).Position
		local lobby = v(0, ROOT, 40)
		local home = HubLayout.base(1).spawn.Position
		local beyond = v(WorldLimits.zoneRect(birch).maxX + 30, ROOT, birch.origin.Z) -- past Birch's east wall
		local above = v(0, WorldLimits.CEILING + 50, 40) -- flying over the lobby
		local under = v(0, WorldLimits.FLOOR - 10, 40)
		local grace = ZoneLogic.OUTSIDE_GRACE
		t.expect(grace >= 1 and grace <= 2).toBe(true)
		for _, pos in { beyond, above, under } do
			-- not timed yet, or still within the grace: left alone, the last safe spot kept
			local target, keep, why = ZoneLogic.presence(pos, open, inBirch, home)
			t.expect(target).toBe(nil)
			t.expect(why).toBe(nil)
			t.expect(same(keep, inBirch)).toBe(true)
			target, keep, why = ZoneLogic.presence(pos, open, inBirch, home, grace - 0.01)
			t.expect(target).toBe(nil)
			t.expect(why).toBe(nil)
			t.expect(same(keep, inBirch)).toBe(true)
			-- out for the grace: back to the last safe spot
			target, keep, why = ZoneLogic.presence(pos, open, inBirch, home, grace)
			t.expect(same(target, inBirch)).toBe(true)
			t.expect(same(keep, inBirch)).toBe(true)
			t.expect(why).toBe("outside")
			-- no safe spot yet: home (the pen)
			target, keep, why = ZoneLogic.presence(pos, open, nil, home, 10)
			t.expect(same(target, home)).toBe(true)
			t.expect(keep).toBe(nil)
			t.expect(why).toBe("outside")
			-- an outside point never becomes the last safe spot, and is never returned to
			t.expect(ZoneLogic.safe(pos, open)).toBe(false)
			target = ZoneLogic.presence(pos, open, pos, home, 10)
			t.expect(same(target, home)).toBe(true)
			-- NaN time is no time
			target = ZoneLogic.presence(pos, open, inBirch, home, 0 / 0)
			t.expect(target).toBe(nil)
		end
		-- a last safe spot above the ceiling (a flyer over the lobby) is not safe: home instead
		t.expect(ZoneLogic.safe(lobby, open)).toBe(true)
		local target = ZoneLogic.presence(beyond, open, above, home, 10)
		t.expect(same(target, home)).toBe(true)
		-- a locked zone stays immediate, at any height, with its own reason
		local inAmber = HubLayout.zoneArrival(amber.id).Position
		local keep, why
		target, keep, why = ZoneLogic.presence(inAmber, open, lobby, home)
		t.expect(same(target, lobby)).toBe(true)
		t.expect(why).toBe("zone")
		target, keep, why = ZoneLogic.presence(inAmber + v(0, 400, 0), open, lobby, home)
		t.expect(same(target, lobby)).toBe(true)
		t.expect(same(keep, lobby)).toBe(true)
		t.expect(why).toBe("zone")
		-- back inside: stays, and the spot is safe again (the caller's outside clock restarts)
		target, keep, why = ZoneLogic.presence(lobby, open, inBirch, home)
		t.expect(target).toBe(nil)
		t.expect(why).toBe(nil)
		t.expect(same(keep, lobby)).toBe(true)
		-- a gate passage is inside the world but never a spot to return to (as before rev 141)
		local p2 = WorldLimits.passage(2)
		local passage = v(0, ROOT, (p2.minZ + p2.maxZ) / 2)
		target, keep, why = ZoneLogic.presence(passage, open, inBirch, home, 10)
		t.expect(target).toBe(nil)
		t.expect(why).toBe(nil)
		t.expect(same(keep, inBirch)).toBe(true)
	end)

	t.test("rev 141 every return target is inside the world: pens, the centre spawn, zone arrivals", function()
		for i = 1, HubLayout.BASE_COUNT do
			local home = HubLayout.base(i).spawn.Position
			t.expect(ZoneLogic.safe(home, {})).toBe(true)
		end
		t.expect(ZoneLogic.safe(HubLayout.CENTER_SPAWN.Position, {})).toBe(true)
		local all: { [string]: boolean } = {}
		for _, b in Biomes.list do
			all[b.id] = true
		end
		for _, b in Biomes.list do
			t.expect(ZoneLogic.safe(HubLayout.zoneArrival(b.id).Position, all)).toBe(true)
		end
	end)
end
