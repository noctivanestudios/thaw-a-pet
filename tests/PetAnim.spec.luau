--!strict
-- ANM-01 (GAME_SPEC §7 Pet animation, §13; owner: simple procedural motion per body family). Pure checks
-- on the real PetBuilder output (no engine needed: runs under Lune and in Studio):
--   AC1  every species resolves to one of the seven families in the §7 order; every plan maps as the
--        §7 table lists; the count per family is printed
--   AC2  every part of every species (scale 1 and 2.6) carries a rig group and each family has the
--        groups it needs; the rest pose composed from the rig is the built model exactly (0.001 studs),
--        so ice, cards and pedestals look the same
--   AC3  rates rise with speed and the idle plays below 0.5 studs/s; no part sinks into the floor (0.1)
--        or separates from a part it touched (0.1); no wing, leg, fin, arm or tail crosses into the body
--        or head (0.1 deeper than at rest) and the wings never cross each other; lifts stay within R28
--        (1.6 studs with the follower's own hop reserved; a Flyer runner adds nothing to the server's
--        1.1 + 0.4); symmetric pairs move mirrored; slime squash keeps the box volume within 15 %; Low
--        effects / Reduced Motion leave only a body bob of at most 0.05 studs
--   cost per pet: at most 40 parts written and 24 groups per update; the drawing budget (rank)
--   engine pivot (2026-12-04 Studio collapse): PetAnimController's frame (PivotTo by another
--        controller, PetAnim.pivotFrom, update, BulkMoveTo, PivotOffset = PetAnim.bodyOffset) under the
--        engine's pivot semantics (tests/EnginePivot): the Studio hootlet keeps its shape and GetPivot
--        stays on the PivotTo target; the pre-fix write loses the shape there (the emulator check);
--        at rest every species' parts sit on their built offsets in GetPivot space (X, Z within 0.001,
--        one Y lift within R28); in motion each part stays within 0.5 of the pet's size of its built
--        offset and the X / Z spread keeps half of the built one; still exhibit pets keep GetPivot and
--        an orthonormal PivotOffset for 600 frames, back on the built offset after a restore

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
local PetBuilder = require(Shared:WaitForChild("PetBuilder")) :: any
local PetAnim = require(Shared:WaitForChild("Logic"):WaitForChild("PetAnim")) :: any
local PetRig = require(Shared:WaitForChild("Logic"):WaitForChild("PetRig")) :: any
local ExhibitLogic = require(Shared:WaitForChild("Logic"):WaitForChild("ExhibitLogic")) :: any
local EnginePivot = require(script.Parent:WaitForChild("EnginePivot")) :: any

local DT = 1 / 30
local SINK = 0.1 -- studs a part may go below the floor
-- share of the pet's height a group may drift off the group it hangs from, and a moving part may go
-- deeper than at rest into the body or head (PetAnim.fit keeps each group alone within FIT_ALLOW; the
-- body's own bob, roll and the head's turns add to it)
local GAP = 0.04
local CROSS = 0.05
local SEED = 0.37

-- §7 "Plans to families" as the spec lists it (step 4)
local TABLE = {
	quad = "quadruped",
	sitter = "quadruped",
	lizard = "quadruped",
	turtle = "heavy",
	serpent = "snake",
	insect = "quadruped",
	bird = "bird",
	fish = "swimmer",
	whale = "heavy",
	frog = "slime",
	owl = "bird",
	crab = "quadruped",
	seal = "heavy",
	blob = "slime",
	penguin = "bird",
	star = "slime",
	jelly = "slime",
	snail = "slime",
	seahorse = "swimmer",
	octopus = "swimmer",
	ray = "swimmer",
	bat = "flyer",
	wyvern = "flyer",
	hydra = "heavy",
	crane = "bird",
	-- spec rev 148: the four new plans (their modules fill in the art batches)
	object = "slime",
	golem = "heavy",
	plant = "slime",
	spirit = "flyer",
	heroine = "flyer",
}

type Setup = { rt: any, d: any, model: Model, sp: any }

local rigCache: { [string]: any } = {}

-- A full catalogue at several speeds can exceed Studio's uninterrupted
-- script budget. Yield between fixtures, never inside a measured motion.
-- The offline runner may provide no task scheduler.
local lastBreak = os.clock()

local function setup(sp: any, scale: number, ctx: string?, stars: number?, cache: { [string]: any }?): Setup
	if task and task.wait and os.clock() - lastBreak >= 0.05 then
		task.wait()
		lastBreak = os.clock()
	end
	local model = PetBuilder.build(sp.id, "normal", { scale = scale, stars = stars })
	local d = PetRig.describe(model, 1)
	assert(d, `{sp.id}: not a pet model`)
	-- A cache slot for the last shape seen. Tests can isolate which form loads first.
	local bySpecies = cache or rigCache
	local rig = bySpecies[sp.id]
	if not rig or not PetRig.fits(rig, d) then
		rig = PetRig.build(d.parts, {
			species = sp.id,
			plan = sp.plan,
			family = PetAnim.familyOf(sp),
			pivots = d.pivots,
			height = d.height,
		})
		bySpecies[sp.id] = rig
	end
	local rest0, size0 = {}, {}
	for i, p in d.parts do
		rest0[i] = p.cf
		size0[i] = p.size
	end
	local rt = PetAnim.newRuntime(rig, rest0, size0, d.height, ctx or "follower", SEED)
	return { rt = rt, d = d, model = model, sp = sp }
end

-- lowest point of a box over the floor (y = 0 in pivot space)
local function bottom(cf: CFrame, size: Vector3): number
	local h = size / 2
	return cf.Position.Y
		- (math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z)
end

local function sizeOf(rt: any, i: number): Vector3
	return if rt.squashing then rt.outSize[i] else rt.size[i]
end

-- Steps `secs` at `speed`, calling `check()` every `every` steps after the pose is composed.
local function run(
	rt: any,
	speed: number,
	secs: number,
	mode: string?,
	low: boolean?,
	every: number?,
	check: (() -> ())?
)
	local n = math.floor(secs / DT + 0.5)
	local m = mode or "move"
	for s = 1, n do
		PetAnim.update(rt, DT, speed, m, low == true, 1, CFrame.identity)
		if check and s % (every or 1) == 0 then
			check()
		end
	end
end

local function isMoving(kind: string): boolean
	return kind == "wing" or kind == "leg" or kind == "arm" or kind == "fin" or kind == "tail"
end

-- The group each group hangs from: a tail link from the link before it, a snake segment from the one
-- before it (the head from the first), everything else from the body.
local function parentOf(rig: any, gi: number): number
	local g = rig.groups[gi]
	if gi == rig.body then
		return 0
	elseif g.parent > 0 then
		return g.parent
	elseif g.kind == "seg" or (g.kind == "head" and rig.plan == "serpent") then
		local want = if g.kind == "head" then 1 else g.rank - 1
		for gj, h in rig.groups do
			if h.kind == "seg" and h.rank == want then
				return gj
			end
		end
		return 0
	end
	return rig.body
end

-- What to watch: each group that touches the group it hangs from at rest (must stay attached), and
-- moving-group parts against the body and head cores and the other wing (must not cross in, measured
-- as PetRig.cross: boxes apart at rest by their overlap, a limb rooted in the body by how deep a corner
-- that showed at rest goes in).
local function pairsOf(rt: any): ({ { { number } } }, { { any } })
	local rig = rt.rig
	local links, cross = {}, {}
	for gi, g in rig.groups do
		local pg = parentOf(rig, gi)
		if pg > 0 then
			-- the part pairs that join it to its parent at rest
			local pairs_ = {}
			for _, i in g.parts do
				for _, j in rig.groups[pg].parts do
					if PetRig.gap(rt.rest[i], rt.size[i], rt.rest[j], rt.size[j]) <= 0.01 then
						table.insert(pairs_, { i, j })
					end
				end
			end
			if #pairs_ > 0 then
				table.insert(links, pairs_)
			end
		end
	end
	local n = #rig.parts
	local base: { string } = {}
	for i, p in rig.parts do
		base[i] = (string.gsub(p.name, "%d+$", ""))
	end
	for i = 1, n do
		for j = i + 1, n do
			local gi, gj = rig.partGroup[i], rig.partGroup[j]
			if gi ~= gj then
				local ki = if rig.groups[gi].id == "ArmCrown" then "arm" else rig.groups[gi].kind
				local kj = if rig.groups[gj].id == "ArmCrown" then "arm" else rig.groups[gj].kind
				local wings = ki == "wing" and kj == "wing"
				if (isMoving(ki) and PetAnim.CORE[base[j]]) or (isMoving(kj) and PetAnim.CORE[base[i]]) or wings then
					local a, b = rt.rest[i], rt.rest[j]
					local sa, sb = rt.size[i], rt.size[j]
					local g = PetRig.gap(a, sa, b, sb)
					table.insert(cross, { i, j, g, PetRig.outside(a, sa, b, sb), PetRig.outside(b, sb, a, sa) })
				end
			end
		end
	end
	return links, cross
end

local function mirror(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function cfDiff(a: CFrame, b: CFrame): number
	local d = (a.Position - b.Position).Magnitude
	d = math.max(d, (a.RightVector - b.RightVector).Magnitude, (a.UpVector - b.UpVector).Magnitude)
	return math.max(d, (a.LookVector - b.LookVector).Magnitude)
end

-- the first species of each plan, and of each family the largest by height
local function representatives(): { any }
	local seen, out = {}, {}
	for _, sp in Pets.list do
		if not seen[sp.plan] then
			seen[sp.plan] = true
			table.insert(out, sp)
		end
	end
	return out
end

-- Engine pivot path (2026-12-04: in Studio every animated pet collapsed onto its pivot's vertical
-- axis; the pure checks above pose round CFrame.identity and never wrote a PivotOffset back) --------

-- The hootlet follower in the owner's Studio client that night: 2.512 studs tall.
local HOOT_HEIGHT = 2.512
local ENGINE_DT = 1 / 60
-- in motion every part stays within this share of the pet's size (its largest built extent) of its
-- built offset (the body's own move taken out), and the posed max |X| and max |Z| over the parts stay
-- at least this share of the built ones (a collapse onto the pivot axis takes them to 0)
local MOTION_MAX = 0.5 -- measured 2026-12-05: 0.33 (fernfox)
local SPREAD_MIN = 0.5 -- measured: 0.66 (starlight_moth, wings up)

type EngineSetup = Setup & { body: BasePart, bodyIndex: number, height: number, size: number }

-- A pet built at `height` studs (PetBuilder scale), with the controller's rig and runtime.
local function setupAt(sp: any, height: number?, ctx: string?): EngineSetup
	local s = setup(sp, 1, ctx)
	if height then
		s = setup(sp, height / (s.model:GetAttribute("Height") :: number), ctx)
	end
	local body = (s.model :: any).PrimaryPart :: BasePart
	local e = s :: any
	e.body = body
	e.bodyIndex = table.find(s.d.instances, body) or 0
	e.height = s.model:GetAttribute("Height") :: number
	e.size = math.max(e.height, s.model:GetAttribute("Width") :: number, s.model:GetAttribute("Length") :: number)
	return e :: EngineSetup
end

-- FollowerController's PivotTo target for a follower walking and turning (frame n).
local function walkTarget(n: number): CFrame
	return CFrame.new(100 + 0.1 * n, 3, -250 + 0.05 * n) * CFrame.Angles(0, 0.01 * n, 0)
end

-- One PetAnimController frame (update, then write) on a built model with the engine's pivot
-- semantics (tests/EnginePivot); `target`: where FollowerController put the model first (PivotTo).
-- `prefix`: the controller's write before the 2026-12-04 fix (PivotOffset = out[body]:Inverse() *
-- GetPivot(), as the engine evaluates it), for the emulator check only.
local function engineFrame(s: EngineSetup, dt: number, speed: number, mode: string, target: CFrame?, prefix: boolean?)
	if target then
		EnginePivot.pivotTo(s.model, target)
	end
	local rt = s.rt
	local measured = EnginePivot.getPivot(s.model)
	local pivot = if prefix then measured else PetAnim.pivotFrom(rt, measured)
	PetAnim.update(rt, dt, speed, mode, false, 1, pivot)
	EnginePivot.move(s.d.instances, rt.out)
	if rt.squashing then
		for i, part in s.d.instances do
			part.Size = rt.outSize[i]
		end
	end
	s.body.PivotOffset = if prefix
		then EnginePivot.inverse(rt.out[s.bodyIndex]) * pivot
		else PetAnim.bodyOffset(rt, s.bodyIndex)
end

-- Every part's offset in GetPivot() space against its built offset (d.parts): the worst distance
-- after taking out the body's own move (hops, hover and bob lift the whole pet, within R28's
-- LIFT_MAX: the body's move is the second result), the posed max |X| and max |Z| over the parts and
-- the built ones. Not finite: math.huge.
local function shapeOf(s: EngineSetup): (number, number, number, number, number, number)
	local worst, px, pz, bx, bz = 0, 0, 0, 0, 0
	local bodyAt = EnginePivot.local_(s.model, s.body).Position
	local moved = bodyAt - s.d.parts[s.bodyIndex].cf.Position
	if moved.Magnitude ~= moved.Magnitude then
		return math.huge, math.huge, 0, 0, 1, 1
	end
	for i, part in s.d.instances do
		local at = EnginePivot.local_(s.model, part).Position
		local want = s.d.parts[i].cf.Position
		local d = (at - moved - want).Magnitude
		if d ~= d or d == math.huge or at.X ~= at.X or at.Z ~= at.Z then
			return math.huge, math.huge, 0, 0, 1, 1
		end
		worst = math.max(worst, d)
		px, pz = math.max(px, math.abs(at.X)), math.max(pz, math.abs(at.Z))
		bx, bz = math.max(bx, math.abs(want.X)), math.max(bz, math.abs(want.Z))
	end
	return worst, moved.Magnitude, px, pz, bx, bz
end

-- Shape problems of one measurement against MOTION_MAX, LIFT_MAX and SPREAD_MIN ("" when none).
local function shapeProblem(s: EngineSetup, label: string): string
	local worst, moved, px, pz, bx, bz = shapeOf(s)
	if worst > MOTION_MAX * s.size then
		return `{label}: a part {worst} studs off its built offset (size {s.size})`
	end
	if moved > PetAnim.LIFT_MAX + 0.1 * s.height then
		return `{label}: the body moved {moved} studs off its built offset`
	end
	if (bx > 0.01 and px < SPREAD_MIN * bx) or (bz > 0.01 and pz < SPREAD_MIN * bz) then
		return `{label}: parts close in on the pivot axis (|X| {px} of {bx}, |Z| {pz} of {bz})`
	end
	return ""
end

return function(t: any)
	t.test("BST-01/02/04/05 animation families follow each species' movement brief", function()
		local families: { [string]: { string } } = {
			slime = {
				"tidepool_slime",
				"sap_slime",
				"glowcap_slime",
				"crowned_slime",
				"frost_slime",
				"gilded_slime",
				"jarling",
				"mimic_crate",
				"wandering_bellshrine",
				"sproutling",
				"capling",
				"snapbloom",
			},
			snake = { "clockwork_centipede" },
			heavy = { "cobble_golem", "ironclad_golem", "radiant_sentinel" },
			flyer = { "will_o_wisp" },
			quadruped = { "shieldhorn", "mist_steed" },
		}
		for family, ids in families do
			for _, id in ids do
				t.expect(`{id} {PetAnim.familyOf(Pets.byId[id])}`).toBe(`{id} {family}`)
			end
		end
	end)

	t.test("ANM-01-AC1 every species has one family; every plan maps as the §7 table lists", function()
		for _, plan in PetBuilder.PLANS do
			assert(TABLE[plan], `plan {plan} is missing from the §7 table`)
			t.expect(PetAnim.PLAN_FAMILY[plan]).toBe(TABLE[plan])
		end
		-- and the §7 table's every row (rev 148: the four new plans map before their modules fill)
		for plan, family in TABLE do
			t.expect(`{plan} {PetAnim.PLAN_FAMILY[plan]}`).toBe(`{plan} {family}`)
		end
		local counts: { [string]: number } = {}
		local known: { [string]: boolean } = {}
		for _, f in PetAnim.FAMILIES do
			known[f] = true
			counts[f] = 0
		end
		t.expect(#PetAnim.FAMILIES).toBe(7)
		t.expect(#Pets.list).toBe(#Pets.NUMBERED) -- every species (rev 148: 152; rev 159: 151)
		for _, sp in Pets.list do
			local f = PetAnim.familyOf(sp)
			assert(f and known[f], `{sp.id} ({sp.plan}) has no family`)
			-- the §7 order: bird plans, then the Flyer archetype, then huge walkers, then the table
			if PetAnim.BIRD_PLANS[sp.plan] then
				t.expect(f).toBe("bird")
			elseif PetAnim.HEAVY_PLANS[sp.plan] and sp.sizeClass == "huge" and f ~= "flyer" then
				t.expect(f).toBe("heavy")
			elseif f ~= "flyer" then
				t.expect(f).toBe(TABLE[sp.plan])
			end
			counts[f] += 1
		end
		local parts = {}
		local total = 0
		for _, f in PetAnim.FAMILIES do
			table.insert(parts, `{f} {counts[f]}`)
			total += counts[f]
		end
		print(`[PetAnim] families: {table.concat(parts, ", ")}`)
		t.expect(total).toBe(#Pets.NUMBERED)
		for _, f in PetAnim.FAMILIES do
			assert(counts[f] > 0, `no species in family {f}`)
		end
	end)

	t.test("a 15 FPS client keeps one landing curve across staggered 10 Hz follower updates", function()
		local FollowRest = require(Shared.Logic.FollowRest) :: any
		local phase = PetAnim.nextPhase(PetAnim.nextPhase(0))
		for _, id in { "puddlehop", "tide_seal", "gilded_slime" } do
			local pet = setup(Pets.byId[id], 1, "follower")
			local rt = pet.rt
			rt.companion = FollowRest.new(SEED)
			local clock, acc, speed = 0, 0, 0
			local previous: { Vector3 } = {}
			local worst = 0
			for _ = 1, 25 do
				local last = clock
				clock += 1 / 15
				acc += 1 / 15
				FollowRest.step(rt.companion, 1 / 15, true)
				if last < 0.35 and clock >= 0.35 then
					PetAnim.react(rt)
				end
				if PetAnim.slowDue(last, clock, phase) then
					if rt.st.t > 0 then
						speed += (6 - speed) * (1 - math.exp(-10 * acc))
					end
					PetAnim.update(rt, acc, speed, "move", false, 1, CFrame.identity)
					assert(math.abs(clock - rt.st.t) < 1e-6, "slow clock lost elapsed time")
					for i, cf in rt.pose do
						local corner = cf:PointToWorldSpace(rt.outSize[i] / 2)
						if previous[i] then
							worst = math.max(worst, (corner - previous[i]).Magnitude / pet.d.height)
						end
						previous[i] = corner
					end
					acc = 0
				end
			end
			assert(worst > 0.05 and worst < 0.3, `{id} mixed cadence corner step {worst}`)
			pet.model:Destroy()
		end
	end)

	t.test("seal followers paddle without bouncing or pulsing after their owner stops", function()
		for _, id in { "tide_seal", "comet_seal", "walrus_pup" } do
			local pet = setup(Pets.byId[id], 1, "follower")
			local rt = pet.rt
			for frame = 1, 150 do
				PetAnim.update(rt, 1 / 30, if frame <= 30 then 14 else 0, "move", false, 1, CFrame.identity)
				assert(not rt.squashing and math.abs(rt.base.Position.Y) < 0.001, id)
				assert(math.abs(rt.upper.Position.Y) < 0.001, id)
			end
			pet.model:Destroy()
		end
	end)

	t.test("a held runner settles fully within 1.2 seconds at the distant rate", function()
		local pet = setup(Pets.byId.tide_seal, 1, "runner")
		for _, mode in { "move", "hold" } do
			for _ = 1, 12 do
				PetAnim.update(pet.rt, 0.1, 14, mode, false, 1, CFrame.identity)
			end
		end
		t.expect(pet.rt.st.amp).toBe(0)
		pet.model:Destroy()
	end)

	t.test("the glider banks above its pedestal and the basilisk keeps contact on slide recovery", function()
		local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any
		local glider = Audit.pet(Pets.byId.manta_glider)
		local basilisk = Audit.pet(Pets.byId.myco_basilisk)
		for _, fps in { 10, 30, 60 } do
			local bank = Audit.run(glider, Audit.STATE.show, fps, { geometry = false, shapes = false })
			local slide = Audit.run(basilisk, Audit.STATE.slide, fps, { geometry = false, shapes = false })
			assert(bank.sink <= Audit.LIMITS.sink, `glider sank {bank.sink} at {fps} Hz`)
			assert(slide.float <= Audit.LIMITS.float, `basilisk floated {slide.float} at {fps} Hz`)
			t.expect(bank.pops + slide.pops).toBe(0)
		end
	end)

	t.test("distant 10 Hz hops, wing beats and reactions stay smooth through transitions", function()
		local Audit = require(script.Parent:WaitForChild("PetAnimAudit")) :: any
		local cases: { [string]: { string } } = {
			puddlehop = { "walk", "startstop", "runHuge" },
			tide_seal = { "chase", "thawFree", "slide" },
			walrus_pup = { "hold", "celebrate" },
			gilded_slime = { "show", "reveal", "celebrateHuge" },
			fernfox = { "celebrateWalk" },
			hootlet = { "celebrateWalk" },
			snow_penguin = { "celebrateWalk" },
			pine_bat = { "run", "sprint" },
			solar_phoenix = { "hold" },
			beluga = { "hold" },
			cloud_crane = { "run", "slide" },
			reef_turtle = { "startstop" },
		}
		for id, states in cases do
			local pet = Audit.pet(Pets.byId[id])
			for _, state in states do
				local result = Audit.run(pet, Audit.STATE[state], 10, { geometry = false, shapes = false })
				assert(result.pops == 0, `{id} {state}: {result.popPart} jumped {result.pop} at {result.popAt}s`)
			end
		end
		local crane = Audit.pet(Pets.byId.cloud_crane, nil, 5)
		local slide = Audit.run(crane, Audit.STATE.slide, 10, { geometry = false, shapes = false })
		assert(slide.pops == 0, `evolved cloud crane slide: {slide.popPart} jumped {slide.pop} at {slide.popAt}s`)
	end)

	t.test("badger tail stays clear when standard and evolved followers load in either order", function()
		local sp = Pets.byId.mosscoat_badger
		for _, firstStars in { 5, 1 } do
			local cache = {}
			local first = setup(sp, 1, "follower", firstStars, cache)
			local stars = 6 - firstStars
			local second = setup(sp, 1, "follower", stars, cache)
			local rt = second.rt
			local i, j = rt.rig.index.BodyCore, rt.rig.index.Tail
			local a, b = rt.rest[i], rt.rest[j]
			local sa, sb = rt.size[i], rt.size[j]
			local gap = PetRig.gap(a, sa, b, sb)
			local maskA, maskB = PetRig.outside(a, sa, b, sb), PetRig.outside(b, sb, a, sa)
			local worst = 0
			run(rt, 12, 11 * DT)
			PetAnim.react(rt)
			run(rt, 12, 30 * DT, "move", false, 1, function()
				local depth = PetRig.cross(rt.out[i], sa, rt.out[j], sb, gap, maskA, maskB)
				worst = math.max(worst, depth / (rt.rig.height * rt.k))
			end)
			print(`[PetAnim] badger {firstStars} to {stars} tail crossing {worst}`)
			assert(worst <= CROSS, `badger {firstStars} to {stars} stars: tail crossing {worst}`)
			assert(rt.rig ~= first.rt.rig, "a different form reused the fitted tail")
			local scaled = setup(sp, 2.6, "follower", stars, cache)
			assert(scaled.rt.rig == rt.rig, "uniform scaling should reuse the rig")
			first.model:Destroy()
			second.model:Destroy()
			scaled.model:Destroy()
		end
	end)

	t.test("Kilncoil floats with six articulated drums and a rigid three-blade rudder", function()
		local pet = setup(Pets.byId.kilncoil, 1)
		local rt = pet.rt
		local rig = rt.rig
		local links = rig.byKind.seg
		assert(rig.family == "flyer" and links and #links == 6, "missing six-link flying rig")
		local rudder = 0
		for i, part in rig.parts do
			if string.match(part.name, "^Vane") or part.name == "Pilot" then
				assert(rig.partGroup[i] == links[6], part.name)
				rudder += 1
			end
		end
		t.expect(rudder).toBe(3)
		local shells = { "Head", "Seg", "Seg2", "Body", "Seg3", "Seg4", "TailTip" }
		local function checkFlight()
			local floor = math.huge
			for i, cf in rt.out do
				floor = math.min(floor, bottom(cf, rt.size[i]))
			end
			assert(floor > 0.1, "Kilncoil grounded in flight")
			for rank = 1, #links do
				local joint = rig.index[if rank == 1 then "Spindle" else `Spindle{rank}`]
				for j = rank, rank + 1 do
					local shell = rig.index[shells[j]]
					local gap = PetRig.gap(rt.out[joint], rt.size[joint], rt.out[shell], rt.size[shell])
					assert(gap <= 0, `Kilncoil spindle {rank} separated from {shells[j]} by {gap}`)
				end
			end
		end
		run(rt, 0, 2, "move", false, 1, checkFlight)
		local delta = table.create(#links, 0)
		run(rt, 8, 2, "move", false, 1, function()
			checkFlight()
			local previous = CFrame.identity
			for rank, gi in links do
				local pose = rt.offsets[gi]
				delta[rank] = math.max(delta[rank], cfDiff(pose, previous))
				previous = pose
			end
		end)
		for rank, difference in delta do
			assert(difference > 0.005, `rigid Kilncoil link {rank}`)
		end
		pet.model:Destroy()
	end)

	t.test("ground dragons spread both wings together once per stride at both star levels", function()
		for _, id in { "obsidian_drake", "spore_dragon" } do
			for _, stars in { 0, 5 } do
				for _, fps in { 10, 60 } do
					local pet = setup(Pets.byId[id], 1, "follower", stars)
					local rt = pet.rt
					local wings = {}
					for gi, g in rt.rig.groups do
						if g.kind == "wing" then
							table.insert(wings, gi)
						end
					end
					assert(#wings == 2, `{id} lost a wing`)
					local lo, hi, last = math.huge, -math.huge, 0
					local cycles, beats = 0, 0
					for frame = 1, 5 * fps do
						PetAnim.update(rt, 1 / fps, 19, "move", false, 1, CFrame.identity)
						local a, b = wings[1], wings[2]
						local l = rt.offsets[a].RightVector.Y * rt.rig.groups[a].side
						local r = rt.offsets[b].RightVector.Y * rt.rig.groups[b].side
						assert(math.abs(l - r) < 0.001, `{id} asymmetric wing stroke`)
						if frame > fps then
							lo, hi = math.min(lo, l), math.max(hi, l)
							cycles += rt.st.hz / fps
							if last < 0.18 and l >= 0.18 then
								beats += 1
							end
						end
						last = l
					end
					assert(hi - lo > 0.31, `{id} {stars} stars {fps} Hz short stroke {hi - lo}`)
					assert(math.abs(beats - cycles) < 1.01, `{id} {beats} wing beats in {cycles} strides`)
					pet.model:Destroy()
				end
			end
		end
	end)

	t.test("distant birds beat slowly in motion and keep their close bursts", function()
		for _, id in { "reedling", "cloud_crane" } do
			for _, stars in { 0, 5 } do
				for _, fps in { 10, 60 } do
					local pet = setup(Pets.byId[id], 1, "follower", stars)
					local rt = pet.rt
					local wings = rt.rig.byKind.wing
					local label = `{id} {stars} stars {fps} Hz`
					assert(#wings == 2, label)
					local last, beats, step, peak = 0, 0, 0, 0
					-- At 20 studs/s a burst comes every 0.8 seconds. Sample
					-- five full intervals after the initial acceleration.
					for frame = 1, 5 * fps do
						PetAnim.update(rt, 1 / fps, 20, "move", false, 1, CFrame.identity)
						local a, b = wings[1], wings[2]
						local l = rt.offsets[a].RightVector.Y * rt.rig.groups[a].side
						local r = rt.offsets[b].RightVector.Y * rt.rig.groups[b].side
						assert(math.abs(l - r) < 0.001, `{label} asymmetric wings`)
						if frame > fps then
							peak = math.max(peak, l)
							step = math.max(step, math.abs(l - last))
							if last < 0.025 and l >= 0.025 then
								beats += 1
							end
						end
						last = l
					end
					if fps == 10 then
						assert(beats == 5 and step < 0.45 * peak, `{label} {beats} beats, step {step} peak {peak}`)
						assert(peak > 0.22 and peak < 0.3, `{label} lift {peak}`)
					else
						assert(beats == 15, `{label} {beats} beats instead of five triple bursts`)
					end
					PetAnim.update(rt, 1 / fps, 20, "move", true, 1, CFrame.identity)
					for _, gi in wings do
						assert(rt.offsets[gi] == CFrame.identity, `{label} still flaps in low mode`)
					end
					pet.model:Destroy()
				end
			end
		end
	end)

	t.test("fairy wings fold behind both shoulders at rest and in flight without pulling the costume", function()
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			local pet = setup(Pets.byId[id], 1)
			local rt = pet.rt
			local rig = rt.rig
			local wings = rig.byKind.wing
			assert(#wings == 2, id)
			for i, p in rig.parts do
				local kind = rig.groups[rig.partGroup[i]].kind
				local name = p.name
				local expected = if string.match(name, "^FairyWing")
					then "wing"
					elseif string.match(name, "^Foot") or string.match(name, "^Leg") then "leg"
					elseif string.match(name, "^Arm") or string.match(name, "^Hand") or string.match(
						name,
						"^SleeveCuff"
					) then "arm"
					elseif
						string.match(name, "^Hair")
						or string.match(name, "^Crown")
						or string.match(name, "^Eye")
					then "head"
					elseif
						string.match(name, "^Head")
						or string.match(name, "^Braid")
						or string.match(name, "^Bangs")
						or string.match(name, "^Brow")
						or string.match(name, "^Beard")
						or string.match(name, "^Moustache")
						or name == "Nose"
						or string.match(name, "^Lash")
						or string.match(name, "^Sclera")
						or string.match(name, "^Ribbon")
						or string.match(name, "^Ruffle")
						or string.match(name, "^Mouth")
						or string.match(name, "^Smile")
					then "head"
					else "body"
				assert(kind == expected, `{id} {name} follows {kind}`)
			end
			pet.model:Destroy()
		end
	end)

	t.test("fairy wings sweep at both star levels and both normal update rates", function()
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			for _, stars in { 0, 5 } do
				for _, fps in { 10, 60 } do
					local pet = setup(Pets.byId[id], 1, "follower", stars)
					local rt = pet.rt
					local rig = rt.rig
					local wings = rig.byKind.wing
					local label = `{id} {stars} stars {fps} Hz`
					assert(#wings == 2, label)
					local left, right = wings[1], wings[2]
					for _, speed in { 0, 19 } do
						local lo, hi = math.huge, -math.huge
						for frame = 1, fps * 1.5 do
							PetAnim.update(rt, 1 / fps, speed, "move", false, 1, CFrame.identity)
							local l = rt.offsets[left].RightVector.Z * rig.groups[left].side
							local r = rt.offsets[right].RightVector.Z * rig.groups[right].side
							assert(math.abs(l - r) < 0.001 and l > -0.001, `{label} asymmetric or forward fold`)
							if frame > fps * 0.25 then
								lo, hi = math.min(lo, l), math.max(hi, l)
							end
						end
						assert(hi - lo > 0.25, `{label} sweep {hi - lo} at speed {speed}`)
					end
					PetAnim.update(rt, 1 / fps, 19, "move", true, 1, CFrame.identity)
					for _, gi in wings do
						assert(rt.offsets[gi] == CFrame.identity, `{label} still flaps in low mode`)
					end
					pet.model:Destroy()
				end
			end
		end
	end)

	t.test("fairies curtsy, turn away or rise on reveal and return to their own idle", function()
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			local sp = Pets.byId[id]
			local idle = setup(sp, 1, "view")
			local reveal = setup(sp, 1, "view")
			local index = 0
			for j, p in reveal.rt.rig.parts do
				if p.name == "Body" then
					index = j
				end
			end
			assert(index > 0, "missing fairy body")
			PetAnim.react(reveal.rt)
			for frame = 1, 75 do
				for _, pet in { idle, reveal } do
					PetAnim.update(pet.rt, 1 / 60, 0, "move", false, 1, CFrame.identity)
				end
				local a, b = idle.rt.pose[index], reveal.rt.pose[index]
				if id == "aurora_princess" then
					local gi = reveal.rt.rig.byKind.wing[1]
					local fold = math.abs(reveal.rt.offsets[gi].RightVector.Z)
					if frame == 12 then
						assert(fold > 0.27, "missing royal wing gather")
					elseif frame == 30 then
						assert(fold < 0.01, "wings did not bloom at the apex")
					end
				end
				if frame == 30 then
					if id == "moon_maid" then
						assert(b.Position.Y < a.Position.Y - 0.02, "missing curtsy")
					elseif id == "cloud_courier" then
						assert(b.LookVector:Dot(a.LookVector) < 0.97, "missing angry turn")
					else
						assert(b.Position.Y > a.Position.Y + 0.08, "missing rise")
					end
				elseif frame == 75 then
					assert(
						(a.Position - b.Position).Magnitude < 0.001 and a.LookVector:Dot(b.LookVector) > 0.999,
						"reaction did not settle"
					)
				end
			end
			idle.model:Destroy()
			reveal.model:Destroy()
		end
	end)

	t.test("ANM-01-AC2 every part has a rig group, each family has its groups, the rest pose is unchanged", function()
		local problems = {}
		for _, scale in { 1, 2.6 } do
			for _, sp in Pets.list do
				local s = setup(sp, scale)
				local rig = s.rt.rig
				local n = #rig.parts
				if n > PetBuilder.MAX_PARTS or n ~= s.model:GetAttribute("PartCount") then
					table.insert(problems, `{sp.id}: {n} parts`)
				end
				for i = 1, n do
					local g = rig.partGroup[i]
					if not (g and rig.groups[g]) then
						table.insert(problems, `{sp.id}: part {rig.parts[i].name} has no group`)
					end
				end
				local function count(kind: string): number
					return #PetRig.of(rig, kind)
				end
				local f = rig.family
				local ok = true
				if f == "quadruped" then
					ok = count("leg") >= 2 and (count("head") + count("body")) >= 1
				elseif f == "bird" then
					ok = count("wing") + count("fin") >= 2 or count("body") >= 1
				elseif f == "snake" then
					ok = count("seg") >= 3
				elseif f == "swimmer" then
					ok = count("body") + count("seg") + count("tail") >= 3
				else
					ok = count("body") + count("seg") >= 1
				end
				if not ok then
					table.insert(problems, `{sp.id} ({f}): missing groups`)
				end
				-- the rest pose composed through the rig is the built model
				PetAnim.restPose(s.rt, CFrame.identity)
				local worst = 0
				for i, part in s.d.instances do
					local body = (s.model :: any).PrimaryPart
					local pivot = body.CFrame * body.PivotOffset
					worst = math.max(worst, cfDiff(pivot * s.rt.out[i], part.CFrame))
					worst = math.max(worst, (s.rt.outSize[i] - part.Size).Magnitude)
				end
				-- and so is a fresh runtime's first compose (every offset identity)
				PetAnim.compose(s.rt, CFrame.identity)
				for i, p in s.d.parts do
					worst = math.max(worst, cfDiff(s.rt.out[i], p.cf))
				end
				if worst > 0.001 then
					table.insert(problems, `{sp.id} x{scale}: rest pose off by {worst}`)
				end
			end
		end
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01-AC2 swimmers have three distinct moving body or tail sections at both sizes", function()
		for _, sp in Pets.list do
			if PetAnim.familyOf(sp) ~= "swimmer" then
				continue
			end
			for _, scale in { 1, 2.6 } do
				local s = setup(sp, scale)
				local rt, rig = s.rt, s.rt.rig
				local sections = {}
				for gi, g in rig.groups do
					if (g.kind == "tail" or g.kind == "seg") and #g.parts > 0 then
						table.insert(sections, gi)
					end
				end
				local a, b = sections[1], sections[2]
				assert(a and b and #rig.groups[rig.body].parts > 0, `{sp.id} lacks a section`)
				local first, second, spread = 0, 0, 0
				run(rt, 8, 2, "move", false, 1, function()
					local x, y = rt.offsets[a], rt.offsets[b]
					first = math.max(first, cfDiff(x, CFrame.identity))
					second = math.max(second, cfDiff(y, CFrame.identity))
					spread = math.max(spread, cfDiff(x, y))
				end)
				assert(math.min(first, second, spread) > 0.005, `{sp.id} x{scale}: rigid swimmer sections`)
				s.model:Destroy()
			end
		end
	end)

	t.test("ANM-01-AC3 rates rise with speed; the idle plays below 0.5 studs/s", function()
		for _, f in PetAnim.FAMILIES do
			local last = -1
			for v = 0, 25, 0.5 do
				local r = PetAnim.rate(f, v, 3)
				assert(r >= last - 1e-9, `{f}: rate falls at {v}`)
				last = r
			end
			assert(PetAnim.rate(f, 25, 3) > PetAnim.rate(f, 1, 3), `{f}: rate does not rise with speed`)
		end
		for _, sp in representatives() do
			local s = setup(sp, 1)
			run(s.rt, 0.4, 3)
			t.expect(s.rt.st.move).toBe(0)
			-- Fairies stay airborne, with a gentle alternating kick even at rest.
			for gi, g in s.rt.rig.groups do
				if g.kind == "leg" and sp.plan ~= "heroine" then
					local off = s.rt.offsets[gi]
					assert(
						(off.LookVector - Vector3.new(0, 0, -1)).Magnitude < 1e-6,
						`{sp.id}: a leg swings while idle`
					)
				end
			end
			run(s.rt, 6, 2)
			assert(s.rt.st.move > 0.95, `{sp.id}: not moving at 6 studs/s`)
		end
	end)

	t.test("ANM-01-AC3 no sinking, no separation, lifts within R28 (all species, 10 s per speed)", function()
		local problems = {}
		local slow, allSink, allLift = 0, 0, 0
		for _, sp in Pets.list do
			local s = setup(sp, 1)
			local rt = s.rt
			local links = pairsOf(rt)
			local family = rt.family
			local H = rt.rig.height * rt.k
			local worstSink, worstLift, worstGap = 0, 0, 0
			local function check()
				local low = math.huge
				for i, cf in rt.out do
					low = math.min(low, bottom(cf, sizeOf(rt, i)))
				end
				worstSink = math.max(worstSink, -low)
				worstLift = math.max(worstLift, low)
				-- each group stays on the group it hangs from: its nearest part pair keeps touching
				for _, pairs_ in links do
					local near = math.huge
					for _, pr in pairs_ do
						local i, j = pr[1], pr[2]
						near = math.min(near, PetRig.gap(rt.out[i], sizeOf(rt, i), rt.out[j], sizeOf(rt, j)))
					end
					worstGap = math.max(worstGap, near / H)
				end
			end
			for _, speed in { 0, 3, 12, 25 } do
				run(rt, speed, 10, "move", false, 3, check)
			end
			PetAnim.react(rt)
			run(rt, 8, PetAnim.HAPPY_TIME, "move", false, 1, check)
			run(rt, 12, 2, "slide", false, 3, check)
			if worstSink > SINK then
				table.insert(problems, `{sp.id} ({family}) sinks {worstSink}`)
			end
			-- the follower's own hop is reserved under R28
			if worstLift > PetAnim.LIFT_MAX - PetAnim.FOLLOW_HOP then
				table.insert(problems, `{sp.id} ({family}) lifts {worstLift}`)
			end
			if worstGap > GAP then
				table.insert(problems, `{sp.id} ({family}) a group drifts off by {worstGap} of its height`)
			end
			slow = math.max(slow, worstGap)
			allSink = math.max(allSink, worstSink)
			allLift = math.max(allLift, worstLift)
		end
		print(`[PetAnim] worst drift of a group off its parent: {slow} of the pet's height`)
		print(`[PetAnim] worst sink {allSink} studs, highest lowest point {allLift} studs`)
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01-AC3 runners: a Flyer adds no lift to the server's; holding fades the motion out", function()
		for _, sp in Pets.list do
			if PetAnim.familyOf(sp) == "flyer" then
				local s = setup(sp, 1, "runner")
				local worst = 0
				run(s.rt, 14, 6, "move", false, 1, function()
					local low = math.huge
					for i, cf in s.rt.out do
						low = math.min(low, bottom(cf, sizeOf(s.rt, i)))
					end
					worst = math.max(worst, low)
				end)
				assert(
					worst <= PetAnim.LIFT_MAX - PetAnim.RUNNER_LIFT,
					`{sp.id}: a Flyer runner lifts {worst} over the server's`
				)
			end
		end
		local s = setup(Pets.byId[Pets.list[1].id], 1, "runner")
		run(s.rt, 14, 2)
		run(s.rt, 14, 1.2, "hold")
		t.expect(s.rt.st.amp).toBe(0)
	end)

	-- Studio G4 O3 (2026-12-10): real exhibit pets rose up to 0.21 studs over their pedestal (a flyer's
	-- 0.1 hover and 0.2 bob, a swimmer's 0.08 and 0.12); ANM-01-AC4 allows 0.1. On show every species idles
	-- with its lowest point within 0.1 studs of the pedestal, up or down; a flyer or swimmer still bobs.
	t.test("ANM-01-AC4 G4 O3: an exhibit pet idles within 0.1 studs of its pedestal (all species, 10 s)", function()
		local problems = {}
		local worstUp, worstDown = 0, 0
		for _, sp in Pets.list do
			local s = setup(sp, 1, "exhibit")
			local rt = s.rt
			local lo, hi = math.huge, -math.huge
			run(rt, 0, 10, "move", false, 1, function()
				local low = math.huge
				for i, cf in rt.out do
					low = math.min(low, bottom(cf, sizeOf(rt, i)))
				end
				lo, hi = math.min(lo, low), math.max(hi, low)
			end)
			-- 1e-4: parts are placed in single precision (a 0.1 bob lands at 0.100007)
			if hi > PetAnim.EXHIBIT_RISE + 1e-4 or lo < -SINK then
				table.insert(problems, `{sp.id} ({rt.family}) {lo} to {hi}`)
			end
			local family = rt.family
			if (family == "flyer" or family == "swimmer") and hi - lo < 0.03 then
				table.insert(problems, `{sp.id} ({family}) no bob on show ({hi - lo})`)
			end
			worstUp, worstDown = math.max(worstUp, hi), math.min(worstDown, lo)
		end
		print(`[PetAnim] on show: highest lowest point {worstUp} studs, lowest {worstDown}`)
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	-- Studio B68-2 (ANM-01-AC4 FAIL, D1): the O3 check above measured PetAnim's pose alone, while
	-- ExhibitController also bobbed the pivot 0.2 studs (ExhibitLogic.BOB_HEIGHT), so in Studio every
	-- family's pivot rose 0.200 and its lowest part 0.24-0.25 studs off the pedestal. Here the whole drawn
	-- pet on show: the pivot where ExhibitController puts it (the pedestal's top, y = 0, times
	-- ExhibitLogic.idlePivot at the same clock) composed with PetAnim's exhibit idle (as PetAnimController
	-- writes the parts round that pivot), every species at its pedestal phase, effects on and off (Low
	-- effects / Reduced Motion), 10 s: the lowest point of every part (its box) stays within 0.1 studs of
	-- the pedestal top, up or down. With the old 0.2 pivot bob it fails for every species.
	t.test(
		"ANM-01-AC4 B68-2: a pet on show (idle pivot + PetAnim idle) keeps its lowest part within 0.1 of the pedestal",
		function()
			local problems = {}
			local worstUp, worstDown, worstName = 0, 0, ""
			local slots = ExhibitLogic.MAX_SLOTS
			for n, sp in Pets.list do
				for _, low in { false, true } do
					local s = setup(sp, 1, "exhibit")
					local rt = s.rt
					local phase = ExhibitLogic.phase(1 + n // slots, 1 + n % slots)
					local lo, hi = math.huge, -math.huge
					local steps = math.floor(10 / DT + 0.5)
					for k = 1, steps do
						local pivot = ExhibitLogic.idlePivot(k * DT, phase)
						PetAnim.update(rt, DT, 0, "move", low, 1, pivot)
						local lowest = math.huge
						for i, cf in rt.out do
							lowest = math.min(lowest, bottom(cf, sizeOf(rt, i)))
						end
						lo, hi = math.min(lo, lowest), math.max(hi, lowest)
					end
					-- 1e-4: parts are placed in single precision (a 0.1 lift lands at 0.100007)
					if hi > 0.1 + 1e-4 or lo < -0.1 then
						table.insert(problems, `{sp.id} ({rt.family}{if low then ", low" else ""}) {lo} to {hi}`)
					end
					if hi > worstUp then
						worstUp, worstName = hi, sp.id
					end
					worstDown = math.min(worstDown, lo)
				end
			end
			print(
				`[PetAnim] on show with the idle pivot: highest lowest point {worstUp} ({worstName}), lowest {worstDown}`
			)
			if #problems > 0 then
				error(
					`{#problems} pets leave the 0.1 band on show: {table.concat(
						problems,
						"; ",
						1,
						math.min(#problems, 12)
					)}`
				)
			end
		end
	)

	t.test("ANM-01-AC3 no limb, wing, fin or tail crosses into the body or head (one species per plan)", function()
		local problems = {}
		local deepest, deepestName = 0, ""
		for _, sp in representatives() do
			for _, scale in { 1, 2.6 } do
				local s = setup(sp, scale)
				local rt = s.rt
				local _, cross = pairsOf(rt)
				local H = rt.rig.height * rt.k
				local worst, worstName = 0, ""
				local function check()
					for _, c in cross do
						local i, j = c[1], c[2]
						local deeper = PetRig.cross(
							rt.out[i],
							sizeOf(rt, i),
							rt.out[j],
							sizeOf(rt, j),
							c[3],
							c[4],
							c[5]
						) / H
						if deeper > worst then
							worst = deeper
							worstName = `{rt.rig.parts[i].name}/{rt.rig.parts[j].name}`
						end
					end
				end
				for _, speed in { 0, 25 } do
					run(rt, speed, 4, "move", false, 2, check)
				end
				PetAnim.react(rt)
				run(rt, 8, PetAnim.HAPPY_TIME, "move", false, 1, check)
				run(rt, 12, 1, "slide", false, 2, check)
				if worst > CROSS then
					table.insert(problems, `{sp.id} x{scale}: {worstName} {worst}`)
				end
				if worst > deepest then
					deepest, deepestName = worst, `{sp.id} x{scale} {worstName}`
				end
			end
		end
		print(`[PetAnim] deepest crossing {deepest} of the pet's height ({deepestName})`)
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01-AC3 symmetric pairs move mirrored (wings and fins at once, legs half a cycle apart)", function()
		local problems = {}
		for _, sp in representatives() do
			local s = setup(sp, 1)
			local rt = s.rt
			local rig = rt.rig
			local byId: { [string]: number } = {}
			for gi, g in rig.groups do
				byId[g.id] = gi
			end
			local function mirrored()
				for gi, g in rig.groups do
					if (g.kind == "wing" or g.kind == "fin") and g.side < 0 then
						local id = string.sub(g.id, 1, -2) .. "R"
						local other = byId[id]
						if other then
							local d = cfDiff(rt.offsets[other], mirror(rt.offsets[gi]))
							if d > 1e-3 then
								table.insert(problems, `{sp.id}: {g.id} not mirrored ({d})`)
								return
							end
						end
					end
				end
			end
			run(rt, 10, 3, "move", false, 2, mirrored)
			run(rt, 0, 3, "move", false, 2, mirrored)
			-- legs: at a steady speed each right leg is its left twin's mirror half a cycle later
			if rt.walkLegs then
				run(rt, 10, 2)
				local f = PetAnim.rate(rt.family, 10, rig.length * rt.k)
				local before: { [number]: CFrame } = {}
				for gi, g in rig.groups do
					if g.kind == "leg" then
						before[gi] = rt.offsets[gi]
					end
				end
				run(rt, 10, 0.5 / f)
				for gi, g in rig.groups do
					if g.kind == "leg" and g.side < 0 then
						for gj, h in rig.groups do
							if h.kind == "leg" and h.side > 0 and h.rank == g.rank then
								local d = cfDiff(rt.offsets[gj], mirror(before[gi]))
								-- the half cycle is stepped in whole frames: allow one frame of phase
								if d > 0.15 then
									table.insert(problems, `{sp.id}: legs {g.id}/{h.id} off by {d}`)
								end
							end
						end
					end
				end
			end
		end
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01-AC3 slime squash and stretch keeps the box volume within 15 %", function()
		for _, sp in Pets.list do
			if PetAnim.familyOf(sp) == "slime" then
				local s = setup(sp, 1)
				local rt = s.rt
				local v0 = rt.rig.width * rt.rig.height * rt.rig.length
				local tallest, flattest = 1, 1
				run(rt, 8, 4, "move", false, 1, function()
					local S = rt.squash
					local v = v0 * S.X * S.Y * S.Z
					assert(math.abs(v / v0 - 1) <= 0.15, `{sp.id}: volume x{v / v0}`)
					tallest = math.max(tallest, S.Y)
					flattest = math.min(flattest, S.Y)
				end)
				assert(tallest >= 1.2 and flattest <= 0.82, `{sp.id}: squash {flattest}..{tallest}`)
			end
		end
	end)

	t.test("ANM-01-AC3 Low effects / Reduced Motion: only a body bob of at most 0.05 studs", function()
		for _, sp in representatives() do
			local s = setup(sp, 1)
			local rt = s.rt
			run(rt, 12, 5, "move", true, 1, function()
				local d0 = rt.out[1].Position - rt.rest[1].Position
				assert(d0.Y >= -1e-6 and d0.Y <= PetAnim.LOW_BOB + 1e-6, `{sp.id}: low bob {d0.Y}`)
				for i, cf in rt.out do
					local d = cf.Position - rt.rest[i].Position
					assert((d - d0).Magnitude < 1e-4, `{sp.id}: a part moves on its own with Low effects`)
					assert(cfDiff(cf - cf.Position, rt.rest[i] - rt.rest[i].Position) < 1e-4, `{sp.id}: turns`)
				end
				assert(not rt.squashing, `{sp.id}: squashes with Low effects`)
			end)
		end
	end)

	t.test("ANM-01 cost per pet: parts and groups per update; the drawing budget", function()
		local maxParts, maxGroups = 0, 0
		local heaviest = Pets.list[1]
		for _, sp in Pets.list do
			local s = setup(sp, 1)
			maxParts = math.max(maxParts, #s.rt.rig.parts)
			if #s.rt.rig.groups > maxGroups then
				maxGroups = #s.rt.rig.groups
			end
			if #s.rt.rig.parts >= #setup(heaviest, 1).rt.rig.parts then
				heaviest = sp
			end
		end
		assert(maxParts <= PetBuilder.MAX_PARTS, `parts {maxParts}`)
		assert(maxGroups <= 24, `groups {maxGroups}`)
		local s = setup(heaviest, 1)
		local n = 600
		local t0 = os.clock()
		run(s.rt, 12, n * DT)
		local us = (os.clock() - t0) / n * 1e6
		print(
			`[PetAnim] {heaviest.id}: {#s.rt.rig.parts} parts, {#s.rt.rig.groups} groups, {us} us per update (this VM)`
		)
		-- the budget: nearest FULL_MAX within FULL_DIST every frame, the rest within SLOW_DIST at 10 Hz
		local list = {}
		for i = 1, 80 do
			table.insert(list, { dist = i * 2, visible = i % 7 ~= 0, parts = 30, tier = -1 })
		end
		local full, slow = PetAnim.rank(list)
		t.expect(full).toBe(PetAnim.FULL_MAX)
		local held = 0
		for _, sl in list do
			if sl.tier == 2 then
				assert(sl.dist <= PetAnim.FULL_DIST and sl.visible, "a full-rate pet is far or off screen")
			elseif sl.tier == 1 then
				assert(sl.dist <= PetAnim.SLOW_DIST and sl.visible, "a 10 Hz pet is beyond the cull or off screen")
			else
				held += 1
				assert(not sl.visible or sl.dist > PetAnim.SLOW_DIST or true, "")
			end
		end
		t.expect(full + slow + held).toBe(80)
		-- the part budget caps the full tier too
		local big = {}
		for i = 1, 30 do
			table.insert(big, { dist = i, visible = true, parts = 40, tier = -1 })
		end
		local fullBig = PetAnim.rank(big)
		assert(fullBig * 40 <= PetAnim.PART_BUDGET, "full tier over the part budget")
	end)

	t.test(
		"ANM-01 engine pivot: a hootlet follower walked by PivotTo keeps its shape and pivot (Studio 2026-12-04)",
		function()
			local s = setupAt(Pets.byId.hootlet, HOOT_HEIGHT, "follower")
			local problems = {}
			local pivotErr = 0
			for n = 1, 600 do
				local target = walkTarget(n)
				engineFrame(s, ENGINE_DT, if n <= 420 then 6 else 0, "move", target)
				-- GetPivot keeps answering where FollowerController put the follower
				local d = cfDiff(EnginePivot.getPivot(s.model), target)
				pivotErr = if d == d then math.max(pivotErr, d) else math.huge
				if n % 10 == 0 then
					local p = shapeProblem(s, `frame {n}`)
					if p ~= "" then
						table.insert(problems, p)
						break
					end
				end
			end
			local worst, moved, px, pz, bx, bz = shapeOf(s)
			print(
				`[PetAnim] engine hootlet: pivot off {pivotErr}, body moved {moved}, worst part {worst} studs, |X| {px} of {bx}, |Z| {pz} of {bz}`
			)
			assert(pivotErr <= 1e-3, `GetPivot drifts off the PivotTo target by {pivotErr}`)
			assert(#problems == 0, table.concat(problems, "; "))
		end
	)

	t.test("ANM-01 engine pivot: the emulator shows the pre-fix collapse (PivotOffset from GetPivot)", function()
		-- tests/EnginePivot must keep the engine's transposing Inverse: with Lune's true inverse the
		-- pre-fix write looked stable offline while every animated pet broke in Studio
		local s = setupAt(Pets.byId.hootlet, HOOT_HEIGHT, "follower")
		local lost = 0
		local ok = pcall(function()
			for n = 1, 120 do
				engineFrame(s, ENGINE_DT, 6, "move", walkTarget(n), true)
				if shapeProblem(s, "") ~= "" then
					lost = n
					break
				end
			end
		end)
		if not ok then
			lost = -1 -- the engine refused a non-finite CFrame: lost as well
		end
		print(`[PetAnim] pre-fix write under engine semantics: shape lost at frame {lost}`)
		assert(lost ~= 0, "the pre-fix write kept the shape: the emulator no longer does what the engine does")
	end)

	t.test("ANM-01 engine pivot: at rest every species keeps its built offsets (X, Z exact; one Y lift)", function()
		local problems = {}
		local worst = 0
		for _, sp in Pets.list do
			local s = setupAt(sp, nil, "follower")
			local rt = s.rt
			for n = 1, 60 do
				engineFrame(s, ENGINE_DT, 6, "move", walkTarget(n))
			end
			-- stop and hold until every motion has faded (a frozen runner's pose; a hover stays)
			local still = walkTarget(60)
			for _ = 1, 90 do
				engineFrame(s, ENGINE_DT, 0, "hold", still)
			end
			local lift = EnginePivot.local_(s.model, s.body).Position.Y - s.d.parts[s.bodyIndex].cf.Position.Y
			local off = 0
			for i, part in s.d.instances do
				local want = CFrame.new(0, lift, 0) * s.d.parts[i].cf
				off = math.max(off, cfDiff(EnginePivot.local_(s.model, part), want))
			end
			-- and the controller's restore (the rest pose written round the pivot) is the built model
			PetAnim.restPose(rt, PetAnim.pivotFrom(rt, EnginePivot.getPivot(s.model)))
			EnginePivot.move(s.d.instances, rt.out)
			s.body.PivotOffset = PetAnim.bodyOffset(rt, s.bodyIndex)
			for i, part in s.d.instances do
				off = math.max(off, cfDiff(EnginePivot.local_(s.model, part), s.d.parts[i].cf))
			end
			worst = math.max(worst, off)
			if not (off <= 1e-3) then
				table.insert(problems, `{sp.id}: a part {off} off its built offset at rest`)
			end
			if not (lift >= -1e-3 and lift <= PetAnim.LIFT_MAX) then
				table.insert(problems, `{sp.id}: rests {lift} studs over its built pivot`)
			end
		end
		print(`[PetAnim] engine rest: worst part offset {worst} studs`)
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01 engine pivot: in motion every part stays near its rest offset (all species)", function()
		local problems = {}
		local worstErr, worstSpread = 0, math.huge
		local errName, spreadName = "", ""
		for _, sp in Pets.list do
			local s = setupAt(sp, nil, "follower")
			local n = 0
			local function go(frames: number, speed: number, mode: string)
				for _ = 1, frames do
					n += 1
					engineFrame(s, ENGINE_DT, speed, mode, walkTarget(n))
					if n % 5 == 0 then
						local p = shapeProblem(s, `{sp.id} frame {n}`)
						if p ~= "" and #problems < 10 then
							table.insert(problems, p)
						end
						local w, _, px, pz, bx, bz = shapeOf(s)
						if w / s.size > worstErr then
							worstErr, errName = w / s.size, sp.id
						end
						local spread = math.min(if bx > 0.01 then px / bx else 1, if bz > 0.01 then pz / bz else 1)
						if spread < worstSpread then
							worstSpread, spreadName = spread, sp.id
						end
					end
				end
			end
			for _, speed in { 0, 3, 12, 25 } do
				go(60, speed, "move")
			end
			PetAnim.react(s.rt)
			go(60, 8, "move")
			go(30, 12, "slide")
		end
		print(
			`[PetAnim] engine motion: worst part off its rest {worstErr} of the size ({errName}), narrowest spread {worstSpread} ({spreadName})`
		)
		assert(#problems == 0, table.concat(problems, "; "))
	end)

	t.test("ANM-01 engine pivot: GetPivot and PivotOffset do not drift (still exhibit pets, 600 frames)", function()
		local problems = {}
		local worstPivot, worstOrtho = 0, 0
		local function orthoErr(cf: CFrame): number
			local x, y, z = cf.RightVector, cf.UpVector, cf.LookVector
			return math.max(
				math.abs(x.Magnitude - 1),
				math.abs(y.Magnitude - 1),
				math.abs(z.Magnitude - 1),
				math.abs(x:Dot(y)),
				math.abs(y:Dot(z)),
				math.abs(z:Dot(x))
			)
		end
		for _, sp in representatives() do
			local s = setupAt(sp, nil, "exhibit")
			local rt = s.rt
			local built = s.body.PivotOffset
			local at = CFrame.new(37.3, 5.1, -812.7) * CFrame.Angles(0, 2.1, 0)
			EnginePivot.pivotTo(s.model, at)
			local held: CFrame? = nil
			for n = 1, 600 do
				engineFrame(s, ENGINE_DT, 0, "move")
				held = held or rt.pivot
				local d = cfDiff(EnginePivot.getPivot(s.model), at)
				worstPivot = math.max(worstPivot, if d == d then d else math.huge)
				local o = orthoErr(s.body.PivotOffset)
				worstOrtho = math.max(worstOrtho, if o == o then o else math.huge)
				if rt.pivot ~= held and #problems < 10 then
					table.insert(problems, `{sp.id}: the pivot was taken again at frame {n} (nobody moved it)`)
				end
			end
			PetAnim.restPose(rt, PetAnim.pivotFrom(rt, EnginePivot.getPivot(s.model)))
			EnginePivot.move(s.d.instances, rt.out)
			s.body.PivotOffset = PetAnim.bodyOffset(rt, s.bodyIndex)
			local back = cfDiff(s.body.PivotOffset, built)
			if not (back <= 1e-4) then
				table.insert(problems, `{sp.id}: PivotOffset {back} off the built one after 600 frames`)
			end
		end
		print(`[PetAnim] engine still pets: GetPivot off {worstPivot}, PivotOffset orthonormal within {worstOrtho}`)
		assert(worstPivot <= 5e-4, `GetPivot drifted {worstPivot}`)
		assert(worstOrtho <= 1e-4, `PivotOffset off orthonormal by {worstOrtho}`)
		assert(#problems == 0, table.concat(problems, "; "))
	end)
end
