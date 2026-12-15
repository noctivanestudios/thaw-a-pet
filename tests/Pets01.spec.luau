--!strict
-- PET-01: collection, lock, release and follower.
-- Unit (pure Shared/Logic/PetLogic, PlaceLogic): AC2 lock / follow argument checks (forged uid, another
-- player's uid, NaN), AC3 bulk release plan (only unlocked, unexhibited, non-following pets go; 101
-- uids, a foreign uid or a repeated request are rejected whole), the follower motion behind AC1
-- (leash, right-behind trailing, comfortable band, no motion when the owner turns in place, smooth
-- facing, size-aware band, the 6 studs measured to the pet's nearest edge, rev 18) and the world size
-- runner and follower share.
-- Engine (Play with a player, through QA runTests): AC2 / AC3 through Pets.handleAction, Pets.follow
-- (PetFollow, rev 60) and Pets.release on the live QA profile, one save per accepted release; the
-- profile is restored.

local QaTarget = require(script.Parent.QaTarget) :: any
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetLogic = require(Shared.Logic.PetLogic) :: any
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local NAN = 0 / 0
local guardians: { [string]: boolean } = {
	caldera_titan = true,
	ember_cerberus = true,
	abyss_lantern = true,
	solar_phoenix = true,
	star_mammoth = true,
	star_koi_dragon = true,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function angleDiff(a: number, b: number): number
	return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
end

local function speciesOf(rarity: string): string
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			return sp.id
		end
	end
	error(`no {rarity} species`)
end

local function rec(id: string, sp: string, locked: boolean?): any
	return { id = id, sp = sp, sz = 1, va = "normal", stars = 1, lk = locked == true, bd = false, src = "qa", at = 0 }
end

local function guid(): string
	return HttpService:GenerateGUID(false)
end

-- AC3 collection: a locked Epic, an exhibited Rare, a following Common and 5 unlocked Commons.
local function fixture(): ({ [string]: any }, { string }, any)
	local common, rare, epic = speciesOf("common"), speciesOf("rare"), speciesOf("epic")
	local pets: { [string]: any } = {}
	local ids = { "E", "R", "F", "C1", "C2", "C3", "C4", "C5" }
	pets.E = rec("E", epic, true)
	pets.R = rec("R", rare)
	pets.F = rec("F", common)
	for i = 1, 5 do
		pets[`C{i}`] = rec(`C{i}`, common)
	end
	local profile = { pets = pets, exhibit = { ["1"] = "R" }, followers = { "F" }, followSlots = 1 }
	return pets, ids, profile
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	t.test("Follow | preserve clearance after long pets turn away from one another", function()
		local formation = require(Shared.Logic.FollowFormation) :: any
		local boxes = {}
		for _, x in { -0.875, 0.875 } do
			table.insert(boxes, { p = Vector3.new(x, 0, 0), r = Vector3.xAxis, f = -Vector3.zAxis, hw = 1, hl = 2 })
		end
		local owner = Vector3.new(0, 0, -12)
		formation.separate(boxes, owner, 0.15)
		for i, box in boxes do
			local prev = { pos = Vector3.new(if i == 1 then -0.875 else 0.875, 0, 0.1), yaw = 0 }
			local yaw = PetLogic.travelYaw(prev, { speed = 6, yaw = 0 }, box.p, 1 / 60)
			local cf = CFrame.Angles(0, yaw, 0)
			box.r, box.f = cf.RightVector, cf.LookVector
		end
		t.expect(formation.overlap(boxes[1], boxes[2], 0) ~= nil).toBe(true)
		formation.separate(boxes, owner, 0.15)
		t.expect(formation.overlap(boxes[1], boxes[2], 0.149) == nil).toBe(true)
	end)

	t.test("Follow | face the final step after lateral formation correction", function()
		local prev = PetLogic.followNew(Vector3.zero, -Vector3.zAxis)
		local nextStep = table.clone(prev)
		nextStep.speed = 12
		nextStep.yaw = -math.pi / 4
		nextStep.pos = prev.pos + Vector3.new(0, 3, -0.2)
		t.expect(math.abs(PetLogic.travelYaw(prev, nextStep, nextStep.pos, 1 / 60)) < 1e-5).toBe(true)
		nextStep.pos = prev.pos + Vector3.new(-0.1, 0, -0.2)
		t.expect(PetLogic.travelYaw(prev, nextStep, nextStep.pos, 1 / 60) > 0).toBe(true)
		nextStep.pos = prev.pos + Vector3.new(80, 0, 0)
		t.expect(PetLogic.travelYaw(prev, nextStep, nextStep.pos, 1 / 60)).toBe(nextStep.yaw)
		nextStep.pos = prev.pos
		t.expect(PetLogic.travelYaw(prev, nextStep, nextStep.pos, 1 / 60)).toBe(nextStep.yaw)
	end)

	t.test("PET-01-AC3 unit: only the 5 unlocked Commons are planned; protected pets are kept", function()
		local pets, ids, profile = fixture()
		local plan, why = PetLogic.planRelease(pets, ids, PetLogic.guards(profile))
		t.expect(why).toBe(nil)
		t.expect(plan ~= nil).toBe(true)
		t.expect(table.concat(plan.ids, ",")).toBe("C1,C2,C3,C4,C5")
		t.expect(plan.kept).toBe(3)
		t.expect(plan.keptBy.locked).toBe(1)
		t.expect(plan.keptBy.exhibit).toBe(1)
		t.expect(plan.keptBy.follower).toBe(1)
		-- a pet offered in a trade is kept too
		local tradePlan = PetLogic.planRelease(pets, { "C1", "C2" }, PetLogic.guards(profile, { C2 = true }))
		t.expect(table.concat(tradePlan.ids, ",")).toBe("C1")
		t.expect(tradePlan.keptBy.trade).toBe(1)
	end)

	t.test("PET-01-AC3 unit: 101 uids, a foreign uid and a repeated request are rejected whole", function()
		local pets, ids, profile = fixture()
		local g = PetLogic.guards(profile)
		local many = table.clone(ids)
		while #many < 101 do
			table.insert(many, guid())
		end
		t.expect(select(2, PetLogic.planRelease(pets, many, g))).toBe("too many")
		-- exactly 100 passes the count check (and fails on ownership instead)
		table.remove(many)
		t.expect(select(2, PetLogic.planRelease(pets, many, g))).toBe("not owned")
		-- another player's uid next to releasable pets: nothing is planned
		local foreign = { "C1", "C2", guid() }
		local plan, why = PetLogic.planRelease(pets, foreign, g)
		t.expect(plan).toBe(nil)
		t.expect(why).toBe("not owned")
		-- repeat after the first release: the Commons are gone -> rejected
		local first = PetLogic.planRelease(pets, ids, g)
		for _, id in first.ids do
			pets[id] = nil
		end
		t.expect(select(2, PetLogic.planRelease(pets, ids, g))).toBe("not owned")
		-- only protected pets left in the request: nothing to release
		t.expect(select(2, PetLogic.planRelease(pets, { "E", "R", "F" }, g))).toBe("nothing to release")
		t.expect(count(pets)).toBe(3)
	end)

	t.test("PET-01-AC3 unit: malformed uid lists are rejected", function()
		local pets, _, profile = fixture()
		local g = PetLogic.guards(profile)
		local long = string.rep("a", PetLogic.UID_MAX + 1)
		local cases: { { any } } = {
			{ NAN, "args" },
			{ "C1", "args" },
			{ 5, "args" },
			{ {}, "args" },
			{ { NAN }, "args" },
			{ { "C1", NAN } :: { any }, "args" },
			{ { "C1", math.huge } :: { any }, "args" },
			{ { "C1", { "C2" } } :: { any }, "args" },
			{ { a = "C1" }, "args" },
			{ { [1] = "C1", [3] = "C2" }, "args" },
			{ { [0] = "C1" }, "args" },
			{ { [1.5] = "C1" }, "args" },
			{ { "" }, "args" },
			{ { long }, "args" },
			{ { "C1", "C1" }, "duplicate" },
		}
		for i, case in cases do
			local plan, why = PetLogic.planRelease(pets, case[1], g)
			if plan ~= nil or why ~= case[2] then
				error(`case {i}: expected {case[2]}, got {tostring(why)}`)
			end
		end
		t.expect(count(pets)).toBe(8)
	end)

	t.test("PET-01-AC2 unit: lock and follow reject forged, foreign and NaN uids", function()
		local pets, _, profile = fixture()
		local foreign = guid()
		for _, bad in { "forged", foreign, NAN, math.huge, 7, true, {}, string.rep("x", 65) } :: { any } do
			local okL = PetLogic.checkLock(pets, bad, true)
			t.expect(okL).toBe(false)
			local okF, whyF = PlaceLogic.follow(profile, bad)
			t.expect(okF).toBe(false)
			t.expect(whyF).toBe("owned")
		end
		t.expect(table.concat(profile.followers, ",")).toBe("F") -- nothing changed
		t.expect(select(2, PetLogic.checkLock(pets, foreign, true))).toBe("not owned")
		t.expect(select(2, PetLogic.checkLock(pets, NAN, true))).toBe("args")
		-- the lock value must be a boolean
		for _, bad in { NAN, 1, "true", {} } :: { any } do
			t.expect((PetLogic.checkLock(pets, "C1", bad))).toBe(false)
		end
		t.expect(select(2, PetLogic.checkLock(pets, "C1", true, { C1 = true }))).toBe("in trade")
		t.expect((PetLogic.checkLock(pets, "C1", true))).toBe(true)
		t.expect((PlaceLogic.follow(profile, "C1"))).toBe(true)
		t.expect(table.concat(profile.followers, ",")).toBe("C1") -- one slot: the old swap
	end)

	t.test("PET-01-AC1 unit: the follower stays on its leash, trails right-behind, settles in its band", function()
		local rng = Random.new(41)
		local owner = CFrame.new(0, 3, 0)
		local f = PetLogic.followNew(owner.Position, owner.LookVector)
		local worst = 0
		local function walk(dt: number, before: Vector3)
			f = PetLogic.followStep(f, owner.Position, (owner.Position - before) / dt, dt)
			worst = math.max(worst, flat(f.pos - owner.Position).Magnitude)
		end
		for frame = 1, 3000 do
			local dt = if frame % 3 == 0 then 1 / 20 else 1 / 60
			-- walk, sprint, turn, and now and then a server move
			local speed = if frame % 400 < 200 then 16 else 40
			local turn = rng:NextNumber(-0.08, 0.08)
			local before = owner.Position
			owner = owner * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, -speed * dt)
			if frame % 700 == 0 then
				owner = owner * CFrame.new(rng:NextNumber(-30, 30), 0, rng:NextNumber(-30, 30))
			end
			walk(dt, before)
		end
		-- walking straight for 3 s: it trails on the owner's right, behind, facing where it walks
		for _ = 1, 180 do
			local before = owner.Position
			owner = owner * CFrame.new(0, 0, -16 / 60)
			walk(1 / 60, before)
		end
		-- Vector3 is single precision: allow float rounding on the leash length
		if worst > PetLogic.FOLLOW_LEASH + 1e-3 then
			error(`follower drifted {worst} studs from its owner`)
		end
		local rel = flat(f.pos - owner.Position)
		t.expect(rel:Dot(owner.RightVector) > 1).toBe(true)
		t.expect(rel:Dot(owner.LookVector) < -1).toBe(true)
		t.expect(angleDiff(f.yaw, PetLogic.yawOf(owner.LookVector)) < 0.05).toBe(true)
		-- standing still for 2 s: it walks back into its comfortable band and stays there
		local shape = PetLogic.followShape(nil)
		for _ = 1, 120 do
			f = PetLogic.followStep(f, owner.Position, Vector3.zero, 1 / 60)
		end
		local d = flat(f.pos - owner.Position).Magnitude
		t.expect(d >= shape.near - 0.05 and d <= shape.far + 0.05).toBe(true)
		local rest = f.pos
		for _ = 1, 60 do
			f = PetLogic.followStep(f, owner.Position, Vector3.zero, 1 / 60)
		end
		t.expect((f.pos - rest).Magnitude < 1e-4).toBe(true)
		-- the final guard keeps any drawn point within 6 studs of the root (stairs, hops), NaN included
		local root = Vector3.new(0, 3, 0)
		for _, p in { Vector3.new(4.5, -6, 0), Vector3.new(4.5, 3, 4.5), Vector3.new(0, -3, 0), Vector3.new(NAN, 0, 0) } do
			t.expect((PetLogic.leash(p, root) - root).Magnitude <= 6).toBe(true)
		end
		-- NaN state snaps back to the slot; NaN velocity and dt change nothing
		local bad = table.clone(f)
		bad.pos = Vector3.new(NAN, 0, 0)
		bad.yaw = NAN
		local snapped = PetLogic.followStep(bad, owner.Position, Vector3.zero, 1 / 60)
		t.expect(snapped.pos.X == snapped.pos.X and snapped.yaw == snapped.yaw).toBe(true)
		local same = PetLogic.followStep(f, owner.Position, Vector3.new(NAN, 0, NAN), NAN)
		t.expect((same.pos - f.pos).Magnitude < 1e-4 and same.yaw == same.yaw).toBe(true)
		-- a teleport farther than FOLLOW_SNAP: it appears at its slot instead of running there
		local away = owner.Position + Vector3.new(500, 0, 0)
		local jumped = PetLogic.followStep(f, away, Vector3.zero, 1 / 60)
		t.expect(flat(jumped.pos - away).Magnitude <= PetLogic.FOLLOW_LEASH).toBe(true)
	end)

	t.test("PET-01-AC1 unit: turning 180 degrees in place moves neither the follower nor its facing", function()
		local owner = CFrame.new(10, 3, -4)
		local f = PetLogic.followNew(owner.Position, owner.LookVector)
		-- walk 1.5 s, stop, let it settle
		for _ = 1, 90 do
			local before = owner.Position
			owner = owner * CFrame.new(0, 0, -12 / 60)
			f = PetLogic.followStep(f, owner.Position, (owner.Position - before) * 60, 1 / 60)
		end
		for _ = 1, 300 do
			f = PetLogic.followStep(f, owner.Position, Vector3.zero, 1 / 60)
		end
		local settled, yaw = f.pos, f.yaw
		-- turn 180 degrees in 0.3 s; the root stays put, only physics noise well under walking speed
		for i = 1, 18 do
			owner = owner * CFrame.Angles(0, math.pi / 18, 0)
			local noise = Vector3.new(math.sin(i), 0, math.cos(i)) * 0.4
			f = PetLogic.followStep(f, owner.Position, noise, 1 / 60)
		end
		local moved = (f.pos - settled).Magnitude
		if moved >= 0.05 then
			error(`the follower moved {moved} studs while its owner turned in place`)
		end
		t.expect(angleDiff(f.yaw, yaw) < 0.05).toBe(true)
	end)

	t.test("PET-01-AC1 unit: facing turns smoothly; big pets keep their size and walk further out", function()
		-- yaw damping: a half turn takes several frames, the shorter way round, never a snap
		local y = PetLogic.dampYaw(0, math.pi * 0.99, 10, 1 / 60)
		t.expect(y > 0 and y < 0.5).toBe(true)
		local across = PetLogic.dampYaw(3.1, -3.1, 10, 1 / 60) -- 0.08 rad apart through +-pi
		t.expect(across > 3.1 or across < -3.1).toBe(true)
		t.expect(PetLogic.dampYaw(1, NAN, 10, 1 / 60)).toBe(1)
		t.expect(PetLogic.yawOf(Vector3.new(0, 0, -1))).toBe(0)
		-- a point-sized pet gets the old slot and band; every shape keeps near < rest < far < leash
		local base = PetLogic.followShape(nil, nil)
		t.expect(math.abs(base.near - PetLogic.FOLLOW_NEAR) < 1e-6).toBe(true)
		t.expect(math.abs(base.far - PetLogic.FOLLOW_FAR) < 1e-6).toBe(true)
		t.expect(math.abs(base.leash - PetLogic.FOLLOW_LEASH) < 1e-6).toBe(true)
		t.expect((base.slot - PetLogic.FOLLOW_OFFSET).Magnitude < 1e-3).toBe(true)
		local sizes = { { 0, 0 }, { 1, 1.4 }, { 2, 3.6 }, { 3.6, 2 }, { 4, 9.4 }, { 9.4, 5 }, { 9.4, 9.4 }, { NAN, 3 } }
		for _, wl in sizes do
			local s = PetLogic.followShape(wl[1], wl[2])
			t.expect(s.near < s.rest and s.rest < s.far and s.far < s.leash).toBe(true)
			t.expect(s.slot.Magnitude >= s.near - 1e-3 and s.slot.Magnitude <= s.far + 1e-3).toBe(true)
			t.expect(s.slot.X > 0 and s.slot.Z > 0).toBe(true) -- right and behind
			t.expect(math.abs(s.leash - (PetLogic.FOLLOW_LEASH + s.reach)) < 1e-6).toBe(true)
		end
		local big = PetLogic.followShape(4, 9.4)
		t.expect(big.near > base.near and big.leash > base.leash).toBe(true)
		t.expect(math.abs(big.reach - 2) < 1e-6).toBe(true)
		-- the 3D guard measures to the nearest edge; without a reach it is the old centre leash
		local root = Vector3.new(0, 3, 0)
		for _, p in { Vector3.new(9, 0, 0), Vector3.new(4, -8, 4), Vector3.new(1, 0, 0), Vector3.new(NAN, 0, 0) } do
			for _, reach in { 0, 2, 4.7 } do
				local at = PetLogic.leash(p, root, reach)
				t.expect(PetLogic.edgeDistance(at, root, reach) <= PetLogic.FOLLOW_MAX + 1e-3).toBe(true)
			end
		end
		t.expect((PetLogic.leash(Vector3.new(9, 0, 0), root, 0) - root).Magnitude <= PetLogic.FOLLOW_MAX + 1e-3)
			.toBe(true)
		t.expect((PetLogic.leash(Vector3.new(5, 0, 0), root, 2) - Vector3.new(5, 0, 0)).Magnitude < 1e-6).toBe(true)
		-- world size (rev 38): the rolled size times a per-species normaliser that brings the larger of
		-- the longest side and the height to the size class's target; runner and follower both use it
		t.expect(PetLogic.displayScale(1, 2)).toBe(1) -- no target: the pet's own size
		t.expect(math.abs(PetLogic.displayScale(1, 2, 1, 4) - 2) < 1e-6).toBe(true)
		t.expect(math.abs(PetLogic.displayScale(2.6, 4, 8, 2) - 0.65) < 1e-6).toBe(true) -- height decides
		t.expect(PetLogic.displayScale(9, nil)).toBe(3)
		t.expect(PetLogic.displayScale(NAN, NAN)).toBe(1)
		t.expect(PetLogic.displayScale(1, NAN, NAN, 3)).toBe(1)
		t.expect(PetLogic.displayScale(1, 2, 1, NAN)).toBe(1)
		t.expect(PetLogic.worldScale(nil, 1.6)).toBe(1.6)
		t.expect(PetLogic.worldScale("no_such_pet", 1.6)).toBe(1.6)
		t.expect(PetLogic.classTarget("no_such_pet")).toBe(nil)
		-- a big pet on a long walk with sharp turns: its centre stays on its leash and its nearest edge
		-- within 6 studs of the root (pet on the ground, root 3 studs up)
		-- (rev 38: also the biggest huge pet, a drake at size 2.6, 14.3 x 15.6 studs)
		for _, shape in { big, PetLogic.followShape(14.3, 15.6) } do
			local owner = CFrame.new(0, 3, 0)
			local f = PetLogic.followNew(owner.Position, owner.LookVector, shape)
			local worstCentre, worstEdge = 0, 0
			for frame = 1, 1200 do
				local before = owner.Position
				local turn = if frame % 120 == 0 then math.pi else 0.02
				owner = owner
					* CFrame.Angles(0, turn, 0)
					* CFrame.new(0, 0, -(if frame % 300 < 150 then 16 else 40) / 60)
				f = PetLogic.followStep(f, owner.Position, (owner.Position - before) * 60, 1 / 60, shape)
				worstCentre = math.max(worstCentre, flat(f.pos - owner.Position).Magnitude)
				local drawn = PetLogic.leash(Vector3.new(f.pos.X, 0, f.pos.Z), owner.Position, shape.reach)
				worstEdge = math.max(worstEdge, PetLogic.edgeDistance(drawn, owner.Position, shape.reach))
			end
			t.expect(worstCentre <= shape.leash + 1e-3).toBe(true)
			if worstEdge > 6 then
				error(`follower {shape.reach * 2} wide: nearest edge reached {worstEdge} studs from the root`)
			end
		end
	end)

	t.test(
		"PET-01 rev 38 size classes: every species has one, targets rise, every pet within 10 % of its target",
		function()
			local PetBuilder = require(Shared.PetBuilder) :: any
			local IceClasses = require(Shared.Config.IceClasses) :: any
			-- classes: tiny < small < medium < large < huge, each a real block class as its minimum
			local ids = {}
			local prevTarget, prevBlock = 0, 0
			for i, c in PetsConfig.SIZE_CLASSES do
				table.insert(ids, c.id)
				t.expect(c.order).toBe(i)
				t.expect(PetsConfig.sizeClassById[c.id]).toBe(c)
				if not (c.target > prevTarget) then
					error(`size class {c.id}: target {c.target} not above {prevTarget}`)
				end
				-- each class reads clearly apart from the one below (at least 25 % bigger)
				t.expect(prevTarget == 0 or c.target / prevTarget >= 1.25).toBe(true)
				local block = IceClasses.get(c.minBlock).order
				t.expect(block >= prevBlock).toBe(true)
				prevTarget, prevBlock = c.target, block
			end
			t.expect(table.concat(ids, ",")).toBe("tiny,small,medium,large,huge")
			-- every species: a valid class, and at size 1 its larger dimension within 10 % of the target
			local worst, worstId = 0, ""
			local perClass: { [string]: number } = {}
			for _, sp in PetsConfig.list do
				local c = PetsConfig.sizeClassById[sp.sizeClass]
				if not c then
					error(`{sp.id} has no valid size class ({tostring(sp.sizeClass)})`)
				end
				perClass[c.id] = (perClass[c.id] or 0) + 1
				t.expect(PetLogic.classTarget(sp.id)).toBe(c.target)
				local m = PetBuilder.build(sp.id, "normal", { scale = PetLogic.worldScale(sp.id, 1), sparkle = false })
				local side = math.max(m:GetAttribute("Width") :: number, m:GetAttribute("Length") :: number)
				local big = math.max(side, m:GetAttribute("Height") :: number)
				m:Destroy()
				local target = if sp.rarity == "divine"
					then 18
					elseif sp.rarity == "transcendent" then 14
					elseif guardians[sp.id] then 12
					else c.target * 1.5
				local dev = math.abs(big / target - 1)
				if dev > worst then
					worst, worstId = dev, sp.id
				end
				if dev > 0.1 then
					error(`{sp.id} ({c.id}) is {big} studs at size 1, target {target}`)
				end
				-- The top tiers taper on large rolls. All other species remain linear.
				local twice = PetLogic.worldScale(sp.id, 2)
				t.expect(twice > PetLogic.worldScale(sp.id, 1)).toBe(true)
				if not PetLogic.isGiant(sp.id) then
					t.expect(math.abs(twice - 2 * PetLogic.worldScale(sp.id, 1)) < 1e-9).toBe(true)
				end
			end
			for _, id in ids do
				t.expect((perClass[id] or 0) > 0).toBe(true)
			end
			t.expect(worst <= 0.1).toBe(true)
			t.expect(worstId ~= nil).toBe(true)
			t.expect(PetLogic.speciesLongest("no_such_pet")).toBe(nil)
		end
	)

	t.test("All giants taper above roll one while ice and moving models retain class sizes", function()
		local total = 0
		for _, sp in PetsConfig.list do
			local giant = sp.rarity == "divine" or sp.rarity == "transcendent" or guardians[sp.id] == true
			t.expect(PetLogic.isGiant(sp.id)).toBe(giant)
			if not giant then
				if sp.rarity == "celestial" then
					for _, sz in { 0.8, 1, 1.6, 2.6 } do
						t.expect(PetLogic.worldScale(sp.id, sz)).toBe(PetLogic.iceScale(sp.id, sz))
					end
				end
				continue
			end
			total += 1
			local prev = 0
			for _, sz in { 0.8, 1, 1.25, 1.6, 2.1, 2.6 } do
				local box = PetLogic.worldBox(sp.id, sz)
				local extent = math.max(box.X, box.Y, box.Z)
				local frozen = PetLogic.iceBox(sp.id, sz)
				local classStuds = PetsConfig.sizeClassById[sp.sizeClass].target * PetLogic.WORLD_SCALE * sz
				t.expect(math.abs(math.max(frozen.X, frozen.Y, frozen.Z) - classStuds) < 1e-5).toBe(true)
				t.expect(math.abs(extent - PetLogic.worldExtent(sp.id, sz)) < 1e-5).toBe(true)
				t.expect(extent > prev and extent >= classStuds - 1e-5).toBe(true)
				if guardians[sp.id] then
					t.expect(sp.rarity).toBe("celestial")
					local expected = if sz <= 1 then 12 * sz else 12 + 7.125 * (sz - 1)
					t.expect(math.abs(extent - expected) < 1e-5).toBe(true)
				else
					t.expect(extent > 9 * sz).toBe(true)
				end
				prev = extent
			end
			local limit = if sp.rarity == "divine" then 25.2 elseif sp.rarity == "transcendent" then 23.6 else 23.4
			t.expect(math.abs(prev - limit) < 1e-5).toBe(true)
		end
		t.expect(total).toBe(25)
	end)

	t.test("PET-01 rev 38: at every size it can roll no pet clips its owner at the slot or its pedestal", function()
		local PetBuilder = require(Shared.PetBuilder) :: any
		local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
		local ExhibitSize = require(Shared.Config.ExhibitSize) :: any
		local PetLook = require(Shared.Logic.PetLook) :: any
		-- every block class's size range (a tiny animal may come in a Core block: 0.8 .. 2.6)
		local sizes = { 0.8, 1, 1.25, 1.6, 2.1, 2.6 }
		local owner = PetLogic.FOLLOW_OWNER
		local bad: { string } = {}
		for _, sp in PetsConfig.list do
			local m = PetBuilder.build(sp.id, "normal", { sparkle = false })
			local w1, l1 = m:GetAttribute("Width") :: number, m:GetAttribute("Length") :: number
			m:Destroy()
			local longest = PetLogic.speciesLongest(sp.id) :: number
			local tallest = PetLogic.speciesTallest(sp.id) :: number
			for _, sz in sizes do
				-- the follower's sizes: moving (rev 65: at most the Large class size, PetLogic.followScale)
				-- and stopped (rev 67: back to its full world size)
				for _, k in { PetLogic.followScale(sp.id, sz), PetLogic.worldScale(sp.id, sz) } do
					local w, l = w1 * k, l1 * k
					local shape = PetLogic.followShape(w, l)
					-- walking pose at the slot (+X right, +Z behind): the footprint keeps off the owner's body.
					-- GRAZE (Studio batch 2026-12-09 F-2): the footprint is the pet's bounding box; a box whose
					-- front edge reaches under GRAZE past the owner's back plane only touches it at a corner.
					-- Measured: Radiant Sentinel at size 2.6 (x 2.405, 8.91 x 3.42 studs), its slot pulled in
					-- from behind (followShape: wider than the band) to z 2.145, reaches 0.065 studs past the
					-- owner's back with its inner side 1 stud from the owner's centre (not float noise; a
					-- deeper reach still fails here). EPS: float32 Vector3 noise on the side check.
					local GRAZE, EPS = 0.1, 1e-4
					local sx, sz2 = shape.slot.X, shape.slot.Z
					local besideOwner = owner.Z - (sz2 - l / 2) > GRAZE and (sz2 + l / 2) > -owner.Z
					if besideOwner and sx - w / 2 < owner.X - EPS then
						table.insert(bad, `{sp.id}@{sz}x{k} slot side {sx - w / 2} studs from the owner's centre`)
					end
					-- PET-01-AC1: its nearest edge within 6 studs of the root (pet on the ground, root 3 up)
					local edge = PetLogic.edgeDistance(Vector3.new(sx, 0, -sz2), Vector3.new(0, 3, 0), shape.reach)
					if edge > 6 then
						table.insert(bad, `{sp.id}@{sz}x{k} nearest edge {edge}`)
					end
				end
				-- on show (spec rev 130): never taller than its slot's room (the tightest of the 14), nor
				-- longer than the room allows (tests/ExhibitSize.spec checks every part in every slot)
				local room = ExhibitLogic.slotRoom(nil)
				local ps = PetLook.exhibitScale(sp.id, sz)
				local fw, fl = PetLogic.speciesFootprint(sp.id)
				-- never bigger than base x world, but a flyer's wingspan floor (Studio review 2, M01)
				local most = PetLogic.worldScale(sp.id, sz) * ExhibitSize.baseScale
				if PetLook.isFlyer(sp.id) then
					most = math.max(most, ExhibitSize.minFlyerSpan / math.max(fw, fl))
				end
				if
					ps * tallest > room.height + 1e-6
					or ExhibitLogic.footprintHalf(fw * ps, fl * ps) > math.max(room.halfWidth, room.halfLength) + 1e-6
					or ps > most + 1e-6
				then
					table.insert(bad, `{sp.id}@{sz} on show {ps * longest} x {ps * tallest}`)
				end
			end
			if #bad > 20 then
				break
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("PET-01 unit: Epic and rarer count for the confirm warning; every reason has text", function()
		local pets = fixture()
		t.expect(PetLogic.preciousCount(pets, { "E", "R", "C1" })).toBe(1)
		t.expect(PetLogic.preciousCount(pets, { "C1", "C2" })).toBe(0)
		for _, block in { "locked", "exhibit", "follower", "trade" } do
			t.expect(type(UiText.collection.blocked[block])).toBe("string")
		end
		for _, reason in { "not owned", "too many", "nothing to release", "in trade", "duplicate", "cooldown" } do
			t.expect(type(UiText.reason[reason])).toBe("string")
		end
		local ids = { "C2", "E", "R", "C1" }
		PetLogic.sortIds(pets, ids)
		t.expect(ids[1]).toBe("E") -- rarest first
		t.expect(ids[2]).toBe("R")
	end)

	t.test("PET-01-AC2/AC3 engine: lock, follow and bulk release through the server", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local RateLimit = require(Server.Net.RateLimit) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		RateLimit.clear(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
		}
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 9)).toBe(true)
			local function grant(rarity: string): any
				local r = Pets.grant(p, { sp = speciesOf(rarity), sz = 1, va = "normal" }, "qa")
				t.expect(r ~= nil).toBe(true)
				return r
			end
			local epic, rare, follow = grant("epic"), grant("rare"), grant("common")
			local commons = {}
			for i = 1, 5 do
				commons[i] = grant("common")
			end
			-- AC1 server half: lock A, B becomes the follower, the Rare goes on the exhibit
			t.expect((Pets.handleAction(p, "lock", epic.id, true))).toBe(true)
			t.expect(profile.pets[epic.id].lk).toBe(true)
			-- The QA player may already have a full three-pet squad. Keep this
			-- one-slot fixture consistent and restore the saved squad on exit.
			profile.followers = {}
			profile.followSlots = 1
			t.expect((Pets.follow(p, follow.id, true))).toBe(true)
			t.expect(table.concat(profile.followers, ",")).toBe(follow.id)
			profile.exhibit["1"] = rare.id

			-- AC2: forged, foreign and NaN uids change nothing
			local foreign = guid()
			for _, bad in { "forged", foreign, NAN, math.huge, {} } :: { any } do
				t.expect((Pets.handleAction(p, "lock", bad, false))).toBe(false)
				t.expect((Pets.follow(p, bad, true))).toBe(false)
			end
			t.expect((Pets.handleAction(p, "follow", follow.id))).toBe(false) -- left PetAction (rev 60)
			t.expect((Pets.handleAction(p, "lock", epic.id, NAN))).toBe(false)
			t.expect(profile.pets[epic.id].lk).toBe(true)
			t.expect(table.concat(profile.followers, ",")).toBe(follow.id)

			-- AC3: all eight -> only the 5 unlocked Commons go, one save
			local all8 = { epic.id, rare.id, follow.id }
			for _, c in commons do
				table.insert(all8, c.id)
			end
			local n0 = Pets.count(profile)
			local s0 = PlayerData.saveRequests(p)
			local okR, whyR, plan = Pets.release(p, all8)
			t.expect(okR).toBe(true)
			t.expect(whyR).toBe(nil)
			t.expect(#plan.ids).toBe(5)
			t.expect(plan.kept).toBe(3)
			t.expect(Pets.count(profile)).toBe(n0 - 5)
			for _, c in commons do
				t.expect(profile.pets[c.id]).toBe(nil)
			end
			t.expect(profile.pets[epic.id] ~= nil and profile.pets[rare.id] ~= nil).toBe(true)
			t.expect(profile.pets[follow.id] ~= nil).toBe(true)
			t.expect(table.concat(profile.followers, ",")).toBe(follow.id)
			t.expect(profile.exhibit["1"]).toBe(rare.id)
			t.expect(PlayerData.saveRequests(p)).toBe(s0 + 1)

			-- the same request again, 101 uids, a foreign uid: rejected, state unchanged, no save
			local extra = grant("common")
			local n1 = Pets.count(profile)
			local many = { epic.id, rare.id, follow.id, extra.id }
			while #many < 101 do
				table.insert(many, guid())
			end
			local requests: { { any } } = {
				{ all8, "not owned" },
				{ many, "too many" },
				{ { extra.id, foreign }, "not owned" },
				{ { extra.id, NAN }, "args" },
			}
			for _, case in requests do
				local okX, whyX = Pets.release(p, case[1])
				t.expect(okX).toBe(false)
				t.expect(whyX).toBe(case[2])
			end
			t.expect(Pets.count(profile)).toBe(n1)
			t.expect(profile.pets[extra.id] ~= nil).toBe(true)
			t.expect(PlayerData.saveRequests(p)).toBe(s0 + 1)
			-- through the remote handler: a forged payload is refused before anything changes
			t.expect((Pets.handleAction(p, "release", NAN))).toBe(false)
			t.expect((Pets.handleAction(p, "release", { extra.id }, "extra"))).toBe(false)
			t.expect(Pets.count(profile)).toBe(n1)
		end)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		RateLimit.clear(p)
		profile.album = saved.album
		profile.stats = saved.stats
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
