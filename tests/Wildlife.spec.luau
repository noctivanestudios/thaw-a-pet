--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Crossing = require(Shared.Logic.WildCrossing)
local Spotlight = require(Shared.Logic.WildlifeSpotlight)
local Formation = require(Shared.Logic.FollowFormation)
local HubLayout = require(Shared.HubLayout)
local Encounter = require(Shared.Logic.EncounterLogic)
local Catch = require(Shared.Logic.CatchLogic)
local Pets = require(Shared.Config.Pets)
local Types = require(Shared.Config.PetTypes)
local Rarities = require(Shared.Config.Rarities)
local function room(): Catch.World
	return {
		owner = Vector3.zero,
		home = Vector3.zero,
		boundsCentre = Vector3.zero,
		boundsHalf = Vector2.new(60, 60),
		floorY = 0,
	}
end
return function(t: any)
	t.test("Spotlight keeps even a turning follower's corners off the deck", function()
		local stand = {
			p = HubLayout.SPOTLIGHT_CENTER,
			r = Vector3.xAxis,
			f = Vector3.zAxis,
			hw = HubLayout.SPOTLIGHT_SIZE.X / 2,
			hl = HubLayout.SPOTLIGHT_SIZE.Z / 2,
		}
		for deg = 0, 345, 15 do
			local rot = CFrame.Angles(0, math.rad(deg), 0)
			local box =
				{ p = stand.p + rot.LookVector * 4, r = rot.RightVector, f = rot.LookVector, hw = 1.4, hl = 2.8 }
			Formation.separate({ box }, stand.p + rot.LookVector * 12, 0.15, stand)
			t.expect(Formation.overlap(stand, box, 0.35)).toBe(nil)
			t.expect(stand.p).toBe(HubLayout.SPOTLIGHT_CENTER)
		end
	end)
	t.test("Crossing caps the initial prediction before steering", function()
		local w = room()
		local move = assert(Encounter.move("fernfox", 1, "runner"))
		local lane = assert(Crossing.plan(move, Vector3.zero, Vector3.xAxis * 11, w, 0, Vector3.xAxis * 16))
		local center = lane.from + lane.direction * 8
		t.expect(center.X > 20 and center.X < 22 and math.abs(center.Z) < 0.01).toBe(true)
		local max = assert(Crossing.plan(move, Vector3.zero, Vector3.xAxis * 11, w, 0, Vector3.xAxis * 1e5))
		t.expect((max.from - lane.from).Magnitude < 0.01).toBe(true)
	end)
	t.test("Spotlight rotates the full curated catalogue in sync, without special species", function()
		local n = #Spotlight.pool
		t.expect(n > 0).toBe(true)
		local visited: { [string]: boolean } = {}
		for i = 0, n - 1 do
			local sp, phase = Spotlight.at(i * 36)
			local pet = assert(sp, "Spotlight must contain a listed species")
			t.expect(phase).toBe(0)
			t.expect(Rarities.byId[pet.rarity].tier >= 5).toBe(true)
			t.expect(Pets.listed(pet.id) == pet).toBe(true)
			t.expect(visited[pet.id]).toBe(nil)
			visited[pet.id] = true
			t.expect(Types.has(pet.id, "Fairy")).toBe(false)
			t.expect(pet.conditions).toBe(nil)
			t.expect(Spotlight.at(i * 36 + 35.9) == sp).toBe(true)
			t.expect(Spotlight.at((i + n) * 36) == sp).toBe(true)
		end
		for _, id in
			{
				"sir_briar",
				"moon_maid",
				"aurora_princess",
				"cloud_courier",
				"aurora_reindeer",
				"lumenbark_bear",
				"moss_bun",
			}
		do
			t.expect(visited[id]).toBe(nil)
		end
		t.expect(visited.elderbark_bear and visited.templeback).toBe(true)
	end)
	t.test("Visitor is local to the first two zones after the tutorial and expires at ten minutes", function()
		for _, zone in { "birch", "amber" } do
			t.expect(Crossing.species(zone, "thaw", 1, 90)).toBe(nil)
			t.expect(Crossing.species(zone, "thaw", 7, 600)).toBe(nil)
			t.expect(Crossing.species(zone, "core", 3, 210)).toBe(nil)
			t.expect(Crossing.species(zone, "comet", 3, 210)).toBe(nil)
			local id = assert(Crossing.species(zone, "thaw", 2, 599))
			t.expect(Pets.byId[id].biome).toBe(zone)
			t.expect(assert(Encounter.move(id, 1, "runner")).kind).toBe("tumble")
		end
		t.expect(Crossing.species("coral", "thaw", 4, 270)).toBe(nil)
	end)
	t.test("Both local animals turn at a bounded rate, then commit at launch", function()
		local w = room()
		for _, id in { "fernfox", "rollshell" } do
			t.expect(Crossing.tracks(id)).toBe(true)
			local move = assert(Encounter.move(id, 1, "runner"))
			local lane = assert(Crossing.plan(move, Vector3.zero, Vector3.xAxis * 7, w, 0))
			local original = lane.direction
			local side = Vector3.new(-original.Z, 0, original.X)
			local goal = lane.from + side * 7
			local first = assert(Crossing.aim(lane, goal, w, 0.1, 0.1))
			t.expect(math.abs(first:Dot(original) - math.cos(math.rad(8))) < 1e-5).toBe(true)
			lane.direction = first
			local nextDir = assert(Crossing.aim(lane, goal, w, 0.1, 0.2))
			t.expect(nextDir:Dot(side) > first:Dot(side)).toBe(true)
			t.expect(assert(Crossing.aim(lane, Vector3.zero, w, 0.1, 0.3)):Dot(original) > 0.9999).toBe(true)
			t.expect(Crossing.aim(lane, lane.from, w, 0.1, 0.4)).toBe(nil)
			t.expect(Crossing.aim(lane, goal, w, 0.1, lane.untilTime)).toBe(nil)
			local r = Catch.newRunner(lane.from, first)
			Encounter.advance(lane, r, w, 0.1, lane.untilTime)
			t.expect(lane.phase).toBe("rush")
			t.expect(Crossing.aim(lane, goal, w, 0.1, lane.untilTime + 0.1)).toBe(nil)
			t.expect((r.pos - lane.from).Unit:Dot(first) > 0.9999).toBe(true)
		end
		t.expect(Crossing.tracks("star_mammoth")).toBe(false)
	end)
	t.test("A blocked turn keeps the last announced direction", function()
		local w = room()
		local move = assert(Encounter.move("fernfox", 1, "runner"))
		local lane = assert(Crossing.plan(move, Vector3.zero, Vector3.xAxis * 7, w, 0))
		local dir = lane.direction
		w.probe = function()
			return 1, nil
		end
		t.expect(Crossing.aim(lane, Vector3.zAxis * 8, w, 0.1, 0.3)).toBe(nil)
		w.probe = nil
		w.floor = function()
			return nil
		end
		t.expect(Crossing.aim(lane, Vector3.zAxis * 8, w, 0.1, 0.4)).toBe(nil)
		t.expect(lane.direction).toBe(dir)
	end)
	t.test("The crossing telegraphs before moving and misses a sidestep after launch", function()
		local w = room()
		local move = assert(Encounter.move("fernfox", 1, "runner"))
		local lane = assert(Crossing.plan(move, Vector3.zero, Vector3.xAxis * 7, w, 0))
		local r = Catch.newRunner(lane.from, lane.direction)
		local dodge = Vector3.new(lane.direction.Z, 0, -lane.direction.X) * 4
		local hit = false
		for i = 1, 22 do
			local start = Encounter.advance(lane, r, w, 0.1, i * 0.1)
			if i <= 10 then
				t.expect(start).toBe(nil)
				t.expect(r.pos).toBe(lane.from)
			end
			if start then
				hit = hit or Encounter.contact(lane, start, Vector3.zero, 0)
				t.expect(Encounter.contact(lane, start, dodge, 0)).toBe(false)
			end
		end
		t.expect(hit).toBe(true)
	end)
	t.test("Crossing refuses a blocked path, edge or gap and can use the opposite side", function()
		local w = room()
		local m = assert(Encounter.move("rollshell", 1, "runner"))
		local function plan()
			return Crossing.plan(m, Vector3.zero, Vector3.xAxis * 9, w, 0)
		end
		local a = assert(plan())
		w.probe = function(p, _, range)
			return if p.Z > 0 then 2 else range, nil
		end
		local b = assert(plan())
		t.expect(a.from.Z * b.from.Z < 0).toBe(true)
		w.probe = function()
			return 2, nil
		end
		t.expect(plan()).toBe(nil)
		w.probe = nil
		w.floor = function()
			return nil
		end
		t.expect(plan()).toBe(nil)
		w.floor = nil
		w.boundsHalf = Vector2.new(4, 4)
		t.expect(plan()).toBe(nil)
	end)
end
