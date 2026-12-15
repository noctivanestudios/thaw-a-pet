--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Pets = require(Shared.Config.Pets)
local Archetypes = require(Shared.Config.Archetypes)
local Encounter = require(Shared.Logic.EncounterLogic)
local CatchLogic = require(Shared.Logic.CatchLogic)

return function(t: any)
	t.test("CAT-07-AC1 every species uses the physical size tiers, never the value of a roll", function()
		local expected: { [string]: string } =
			{ tiny = "dodge", small = "dodge", medium = "shove", large = "tumble", huge = "charge" }
		local kinds: { [string]: boolean } = {}
		for id, sp in Pets.byId do
			local m = Encounter.move(id, 1, Archetypes.forSpecies(sp) or "runner")
			local kind = if m then m.kind else "dodge"
			t.expect(id .. kind).toBe(id .. expected[sp.sizeClass])
			kinds[kind] = true
		end
		for _, kind in expected do
			t.expect(kinds[kind]).toBe(true)
		end
	end)
	t.test("CAT-07-AC1 one mammoth roll crosses tiers, the species style tunes commitment", function()
		local huge = assert(Encounter.move("star_mammoth", 1, "heavy"))
		local large = assert(Encounter.move("star_mammoth", 0.8, "heavy"))
		local med = assert(Encounter.move("star_mammoth", 0.5, "heavy"))
		t.expect(huge.impulse > large.impulse and large.impulse > med.impulse).toBe(true)
		t.expect(med.fall).toBe(0)
		t.expect(huge.fall).toBe(3.4)
		t.expect(large.fall).toBe(3.1)
		t.expect(assert(Encounter.move("fernfox", 1, "runner")).fall).toBe(3)
		t.expect(assert(Encounter.move("star_mammoth", 1.5, "runner")).fall).toBe(4)
		t.expect(assert(Encounter.move("star_mammoth", 3, "heavy")).fall).toBe(5)
		t.expect(huge.delay < assert(Encounter.move("star_mammoth", 1, "runner")).delay).toBe(true)
	end)
	t.test("CAT-07-AC2 locked sweep catches a crowd, excludes sidesteps, jumps and the unmarked ends", function()
		local move = assert(Encounter.move("star_mammoth", 1, "heavy"))
		local lane = assert(Encounter.lane(move, Vector3.zero, Vector3.new(8, 0, 0), Vector3.zAxis, 24, 4))
		t.expect(lane.untilTime).toBe(4 + Encounter.TELL)
		t.expect(lane.phase).toBe("rushTell")
		t.expect(lane.direction).toBe(Vector3.xAxis)
		lane.travelled = 7
		for _, z in { -1.8, 0, 1.8 } do
			t.expect(Encounter.contact(lane, 3, Vector3.new(5, 0, z), 0)).toBe(true)
		end
		for _, p in { Vector3.new(4, 0, 2.1), Vector3.new(5, 4, 0), Vector3.new(1, 0, 0), Vector3.new(9, 0, 0) } do
			t.expect(Encounter.contact(lane, 3, p, 0)).toBe(false)
		end
		t.expect(Encounter.lane(move, Vector3.zero, Vector3.new(16, 0, 0), Vector3.zAxis, 24, 4)).toBe(nil)
	end)
	t.test("CAT-07 a committed charge stops at a wall or edge without sliding, a rest holds position", function()
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.xAxis)
		local w: CatchLogic.World =
			{ owner = Vector3.zero, home = Vector3.zero, boundsCentre = Vector3.zero, boundsHalf = Vector2.new(12, 12) }
		t.expect(CatchLogic.rushStep(r, w, 0.1, Vector3.xAxis, 2)).toBe(true)
		t.expect(CatchLogic.rushStep(r, w, 0.1, Vector3.xAxis, 0)).toBe(true)
		t.expect(CatchLogic.rushStep(r, w, 0.1, Vector3.xAxis, 14)).toBe(false)
		w.probe = function()
			return 1, Vector3.zAxis
		end
		t.expect(CatchLogic.rushStep(r, w, 0.1, Vector3.xAxis, 2)).toBe(false)
		t.expect(r.pos).toBe(Vector3.new(2, 0, 0))
		t.expect(r.speed).toBe(0)
	end)
	t.test("CAT-07 a ready flyer gets the first decision, a miss permits a rush", function()
		local r = CatchLogic.newRunner(Vector3.zero, Vector3.xAxis)
		local w: CatchLogic.World = {
			owner = Vector3.xAxis * 5,
			home = Vector3.zero,
			boundsCentre = Vector3.zero,
			boundsHalf = Vector2.new(80, 80),
			twist = "flight",
			ray = function()
				return nil
			end,
		}
		local move = assert(Encounter.move("star_mammoth", 1, "heavy"))
		r.age, r.twistCd, r.flyLook = 2, 0, 0
		t.expect(Encounter.ready(move, 0, 0, r, w, 2, 0.05)).toBe(false)
		r.flyLook = 0.5
		t.expect(Encounter.ready(move, 0, 0, r, w, 2, 0.05)).toBe(true)
		t.expect(Encounter.ready(move, 3, 0, r, w, 2, 0.05)).toBe(false)
		t.expect(Encounter.ready(move, 0, 2.5, r, w, 2, 0.05)).toBe(false)
		local planned, nextAt = Encounter.plan(move, r, w, "heavy", w.owner, 2)
		local lane = assert(planned, "expected an unobstructed rush")
		t.expect(nextAt).toBe(2 + 7 + move.delay)
		t.expect(Encounter.advance(lane, r, w, 0.05, 2.89)).toBe(nil)
		t.expect(r.pos).toBe(Vector3.zero)
		for k = 0, 40 do
			local now = 2.9 + k * 0.05
			local start = Encounter.advance(lane, r, w, 0.05, now)
			if lane.phase == "rushRest" then
				t.expect(
					Encounter.contact(lane, assert(start, "missing last swept segment"), Vector3.xAxis * lane.length, 0)
				)
					.toBe(true)
				t.expect(lane.untilTime).toBe(now + Encounter.REST)
				t.expect(Encounter.advance(lane, r, w, 0.05, now + 0.05)).toBe(nil)
				return
			end
		end
		error("missing recovery")
	end)
end
