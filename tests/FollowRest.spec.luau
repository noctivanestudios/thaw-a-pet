--!strict
-- FOL-04 spec rev 72 (owner chose "Ставати збоку", stand to the side, for "huge pet at rest stands
-- between camera and player and turns translucent; how is better?"): the local player's stopped
-- formation keeps every footprint off the strip from the owner toward the local camera
-- (FollowFormation.strip, VIEW_HALF either side) while there is room within EDGE_MAX, and keeps every
-- FOL-01-AC5 rule. Checked for camera directions all round the owner (every 15 degrees), 1 to 5
-- followers of every size class at 0.8, 1.0 and 2.6 at their full (standing) size, five huge pets at
-- 2.6 and random mixes; the strip test itself, the pruned search and the sliced job with a strip, and
-- the cost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowFormation = require(Shared.Logic.FollowFormation) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local Pets = require(Shared.Config.Pets) :: any

local EPS = 1e-6
local CLASSES = { "tiny", "small", "medium", "large", "huge" }

local function biggestOf(class: string): string
	local best, bestArea = nil, -1
	for _, sp in Pets.list do
		-- Keep the original class matrix independent of giants' separate growth curve.
		if sp.sizeClass == class and not PetLogic.isGiant(sp.id) then
			local b = PetLogic.worldBox(sp.id, 2.6)
			if b and b.X * b.Z > bestArea then
				best, bestArea = sp.id, b.X * b.Z
			end
		end
	end
	return best :: string
end

-- a follower at its full (standing) size: footprint w (across) by l (along)
local function petOf(sp: string, sz: number, key: string): any
	local b = PetLogic.worldBox(sp, sz) -- (length, height, width)
	return { w = b.Z, l = b.X, key = key }
end

local ANGLES: { number } = {}
for a = -180, 165, 15 do
	table.insert(ANGLES, a)
end

-- FOL-01-AC5's rules for one layout, and the strip flag checked against the strip test
local function check(pets: { any }, slots: { any }, strip: any, label: string)
	for i, s in slots do
		local p = pets[i]
		if s.pos.Y < 0 or s.crowded or s.edge > FollowFormation.EDGE_MAX + EPS then
			error(`{label}: pet {i} ({p.w} by {p.l}) ahead or crowded (edge {s.edge})`)
		end
		if FollowFormation.edgeOf(s.pos, p.w, p.l) < FollowFormation.ARMS + FollowFormation.GAP - EPS then
			error(`{label}: pet {i} in the arms band`)
		end
		if s.clear == FollowFormation.onStrip(s.pos, p.w, p.l, strip) then
			error(`{label}: pet {i} clear flag is wrong`)
		end
		for j = i + 1, #slots do
			local q = pets[j]
			if FollowFormation.gapOf(s.pos, p.w, p.l, slots[j].pos, q.w, q.l) < FollowFormation.GAP - EPS then
				error(`{label}: pets {i} and {j} closer than GAP`)
			end
			if FollowFormation.mirrored(s.pos, slots[j].pos) then
				error(`{label}: pets {i} and {j} mirrored`)
			end
			for k = j + 1, #slots do
				if FollowFormation.lineness(s.pos, slots[j].pos, slots[k].pos) < FollowFormation.LINE - EPS then
					error(`{label}: pets {i}, {j} and {k} in a row`)
				end
			end
		end
	end
end

type Tally = { sets: number, pets: number, onStrip: number, setsOn: number, noRoom: number }

local function tally(): Tally
	return { sets = 0, pets = 0, onStrip = 0, setsOn = 0, noRoom = 0 }
end

local function count(tl: Tally, slots: { any })
	tl.sets += 1
	local on = 0
	for _, s in slots do
		tl.pets += 1
		if not s.clear then
			on += 1
		end
		if not s.room then
			tl.noRoom += 1
		end
	end
	tl.onStrip += on
	if on > 0 then
		tl.setsOn += 1
	end
end

local function show(name: string, tl: Tally): string
	return `{name}: {tl.sets} sets, {tl.onStrip} of {tl.pets} pets on the strip ({tl.setsOn} sets), {tl.noRoom} beyond EDGE`
end

return function(t: any)
	t.test("FOL-04 a displaced mammoth converges to its clear slot after a turn", function()
		local root = Vector3.new(-11.608, 3, -1208.778)
		local angle = math.rad(171.38)
		local heading = Vector3.new(math.sin(angle), 0, math.cos(angle))
		local shape = { slot = Vector3.new(7.256, 0, 0) }
		local target = PetLogic.followTarget(root, heading, shape)
		for _, hz in { 20, 30, 60, 120 } do
			local f = PetLogic.followNew(root, Vector3.xAxis, shape)
			f.pos = Vector3.new(-5.26, 3, -1216.46)
			for _ = 1, math.floor(0.6 * hz) do
				local before = f.pos
				f = PetLogic.settleSlot(f, root, heading, shape, 1 / hz)
				t.expect((f.pos - before).Magnitude <= 36 / hz + 0.001).toBe(true)
			end
			t.expect((target - f.pos).Magnitude < 0.05).toBe(true)
			t.expect(CFrame.Angles(0, f.yaw, 0).LookVector:Dot(heading) > 0.999).toBe(true)
		end
	end)

	t.test("FOL-04 rev 72 the strip test: on the camera line, beside it, behind the owner, touching", function()
		local behind = FollowFormation.strip(0) -- the camera straight behind the owner
		t.expect(FollowFormation.VIEW_HALF).toBe(FollowFormation.ARMS + FollowFormation.GAP)
		-- a pet straight behind, near and far: on it
		t.expect(FollowFormation.onStrip(Vector2.new(0, 5), 4, 4, behind)).toBe(true)
		t.expect(FollowFormation.onStrip(Vector2.new(0, 40), 4, 4, behind)).toBe(true)
		-- beside, its edge exactly at the strip's side (touching): off it; a hair closer: on it
		local h = FollowFormation.VIEW_HALF
		t.expect(FollowFormation.onStrip(Vector2.new(h + 2, 5), 4, 4, behind)).toBe(false)
		t.expect(FollowFormation.onStrip(Vector2.new(h + 2 - 0.01, 5), 4, 4, behind)).toBe(true)
		t.expect(FollowFormation.onStrip(Vector2.new(-(h + 2), 5), 4, 4, behind)).toBe(false)
		-- the strip starts at the owner: a box wholly on the far side from the camera is off it
		local ahead = FollowFormation.strip(180) -- the camera in front (the player walked toward it)
		t.expect(FollowFormation.onStrip(Vector2.new(0, 5), 4, 4, ahead)).toBe(false)
		t.expect(FollowFormation.onStrip(Vector2.new(0, 1.9), 4, 4, ahead)).toBe(true)
		-- a diagonal camera (behind and to the right): a pet beside the owner on that side is on it
		local diag = FollowFormation.strip(45)
		t.expect(FollowFormation.onStrip(Vector2.new(9, 0), 12, 15, diag)).toBe(true)
		t.expect(FollowFormation.onStrip(Vector2.new(-9, 0), 12, 15, diag)).toBe(false)
		-- the same on every side: a box mirrored with the strip gives the same answer
		for _, a in ANGLES do
			local s = FollowFormation.strip(a)
			local m = FollowFormation.strip(-a)
			for _, c in { Vector2.new(3, 4), Vector2.new(-6, 1), Vector2.new(0.5, 9) } do
				t.expect(FollowFormation.onStrip(c, 3, 5, s))
					.toBe(FollowFormation.onStrip(Vector2.new(-c.X, c.Y), 3, 5, m))
			end
		end
	end)

	t.test("FOL-04 rev 72 the camera's direction is in the slots' walking space (PetLogic.followTarget)", function()
		-- a camera standing exactly where followTarget puts a slot at angle a has direction a, for any
		-- heading and owner position: so the strip lies where the slots are drawn, not mirrored
		local rng = Random.new(720)
		for trial = 1, 200 do
			local yaw = rng:NextNumber(-math.pi, math.pi)
			local heading = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
			local root = Vector3.new(rng:NextNumber(-500, 500), rng:NextNumber(0, 40), rng:NextNumber(-3000, 0))
			local a = rng:NextNumber(-179, 179)
			local r = rng:NextNumber(2, 30)
			local slot = Vector3.new(math.sin(math.rad(a)) * r, 0, math.cos(math.rad(a)) * r) -- along(a, r)
			local cam = PetLogic.followTarget(root, heading, { slot = slot } :: any) + Vector3.new(0, 9, 0)
			local got = FollowFormation.cameraAngle(heading, root, cam) :: number
			local diff = (got - a + 540) % 360 - 180
			if math.abs(diff) > 0.01 then -- Vector3 is single precision (about 1e-3 degrees at 3000 studs)
				error(`trial {trial}: a camera at slot angle {a} reads {got}`)
			end
		end
		-- the default camera behind a player walking along -Z: straight behind (0); on its right: 90
		local root = Vector3.new(10, 3, -400)
		local north = Vector3.new(0, 0, -1)
		t.expect(math.abs(FollowFormation.cameraAngle(north, root, root + Vector3.new(0, 8, 12)) :: number) < 1e-6)
			.toBe(true)
		t.expect(
			math.abs((FollowFormation.cameraAngle(north, root, root + Vector3.new(12, 8, 0)) :: number) - 90) < 1e-6
		)
			.toBe(true)
		-- first person (the camera over the root): none
		t.expect(FollowFormation.cameraAngle(north, root, root + Vector3.new(0.3, 1.5, 0.2))).toBe(nil)
	end)

	t.test("Giants at rest clear the player, other pets and the camera at every angle", function()
		local giants = {}
		for _, sp in Pets.list do
			if PetLogic.isGiant(sp.id) then
				table.insert(giants, sp.id)
			end
		end
		t.expect(#giants).toBe(25)
		local few = tally()
		for i, id in giants do
			for _, sz in { 1, 2.6 } do
				for _, a in ANGLES do
					local strip = FollowFormation.strip(a)
					local pair = { petOf(id, sz, "first"), petOf(giants[i % #giants + 1], sz, "second") }
					local slots = FollowFormation.layout(pair, strip)
					check(pair, slots, strip, `{id} at {sz}, camera at {a}`)
					count(few, slots)
				end
				local pack = {}
				for j = 1, 5 do
					pack[j] = petOf(id, sz, `giant-{j}`)
				end
				local strip = FollowFormation.strip(0)
				check(pack, FollowFormation.layout(pack, strip), strip, `five {id} at {sz}`)
			end
		end
		t.expect(few.onStrip).toBe(0)
	end)

	t.test("FOL-04 rev 72 rest slots keep off the camera strip and every formation rule, all round", function()
		local big: { [string]: string } = {}
		for _, c in CLASSES do
			big[c] = biggestOf(c)
		end
		local few, five, smallFive, hugeFive, mixes = tally(), tally(), tally(), tally(), tally()
		local rng = Random.new(72)
		for _, a in ANGLES do
			local strip = FollowFormation.strip(a)
			for n = 1, 5 do
				for _, sz in { 0.8, 1.0, 2.6 } do
					for shift = 0, 4 do
						local pets = {}
						for i = 1, n do
							table.insert(pets, petOf(big[CLASSES[(i + shift) % 5 + 1]], sz, `r{n}-{shift}-{i}`))
						end
						local slots = FollowFormation.layout(pets, strip)
						check(pets, slots, strip, `{n} pets at {sz} (shift {shift}), camera at {a}`)
						count(if n <= 2 then few else five, slots)
					end
				end
			end
			for _, class in { "tiny", "small" } do
				for _, sz in { 0.8, 1.0, 2.6 } do
					local pets = {}
					for i = 1, 5 do
						table.insert(pets, petOf(big[class], sz, `s{class}-{i}`))
					end
					local slots = FollowFormation.layout(pets, strip)
					check(pets, slots, strip, `five {class} at {sz}, camera at {a}`)
					count(smallFive, slots)
				end
			end
			local huge = {}
			for i = 1, 5 do
				table.insert(huge, petOf(big.huge, 2.6, `h{i}`))
			end
			local hs = FollowFormation.layout(huge, strip)
			check(huge, hs, strip, `five huge at 2.6, camera at {a}`)
			count(hugeFive, hs)
			for trial = 1, 6 do
				local pets = {}
				for i = 1, rng:NextInteger(1, 5) do
					table.insert(
						pets,
						{ w = rng:NextNumber(0.35, 14.3), l = rng:NextNumber(0.6, 15.6), key = `m{trial}-{i}` }
					)
				end
				local slots = FollowFormation.layout(pets, strip)
				check(pets, slots, strip, `mix {trial}, camera at {a}`)
				count(mixes, slots)
			end
		end
		print(`[FOL-04 rev 72] {show("one or two pets", few)}`)
		print(`[FOL-04 rev 72] {show("three to five pets", five)}`)
		print(`[FOL-04 rev 72] {show("five tiny or small", smallFive)}`)
		print(`[FOL-04 rev 72] {show("five huge at 2.6", hugeFive)}`)
		print(`[FOL-04 rev 72] {show("random mixes", mixes)}`)
		-- one or two pets of any size and five tiny or small ones are always off the strip; the rest of
		-- the sets as measured (2026-12-04: 150 of 4320, 8 of 419, five huge 31 of 120), as a guard;
		-- 2026-12-05: 168 of 4320, since the seraph owl's halo rests on its crown instead of hovering
		-- over it, the owl's height no longer sets its size and it is the medium class's widest pet;
		-- likeness round 4 (2026-12-05): 146 of 4320 with its six reshaped species (the seraph owl lost
		-- its halo), the guard left as it was
		t.expect(few.onStrip).toBe(0)
		t.expect(smallFive.onStrip).toBe(0)
		t.expect(five.onStrip <= 178 and mixes.onStrip <= 10 and hugeFive.onStrip <= 32).toBe(true)
		-- off the strip comes before within EDGE: a few pairs of big pets stand further out
		t.expect(few.noRoom <= 12).toBe(true)
		t.expect(few.sets == 720 and five.sets == 1080 and smallFive.sets == 144 and hugeFive.sets == 24).toBe(true)
	end)

	t.test("FOL-04 rev 72 with a strip: the pruned search is the plain scan, the sliced job is the layout", function()
		local rng = Random.new(7272)
		local checked = 0
		for trial = 1, 90 do
			local a = ANGLES[(trial - 1) % #ANGLES + 1] + rng:NextNumber(-7, 7)
			local strip = FollowFormation.strip(a)
			local pets = {}
			local nh = trial % 4
			for i = 1, 5 do
				local w, l
				if i <= nh then
					w, l = rng:NextNumber(10, 14.3), rng:NextNumber(11, 15.6)
				else
					w, l = rng:NextNumber(0.35, 8), rng:NextNumber(0.6, 9)
				end
				pets[i] = { w = w, l = l, key = `p{trial}-{i}` }
			end
			local fast = FollowFormation.layout(pets, strip)
			FollowFormation.PRUNE = false
			local ok, plain = pcall(FollowFormation.layout, pets, strip)
			FollowFormation.PRUNE = true
			t.expect(ok).toBe(true)
			local job = FollowFormation.layoutJob(pets, strip)
			local steps = 0
			while not FollowFormation.stepJob(job, 0.0002) do
				steps += 1
				t.expect(steps < 100000).toBe(true)
			end
			t.expect(job.err).toBe(nil)
			for i, s in fast do
				local p, j = plain[i], (job.slots :: any)[i]
				if s.pos ~= p.pos or s.clear ~= p.clear or s.room ~= p.room or s.angle ~= p.angle then
					error(`trial {trial} (camera at {a}): pet {i}: the pruned layout differs from the plain scan`)
				end
				if s.pos ~= j.pos or s.clear ~= j.clear then
					error(`trial {trial}: pet {i}: the sliced job differs from the layout`)
				end
			end
			checked += 1
		end
		t.expect(checked).toBe(90)
	end)

	t.test("FOL-04 rev 72 rest layout cost: worst sets all round within the slice budget", function()
		local BUDGET, FRAME_MAX, WORK_MAX = 0.002, 0.004, 0.06 -- FollowerController.LAYOUT_BUDGET; FollowLayout.spec
		local huge: { string } = {}
		for _, sp in Pets.list do
			local fb, wb = PetLogic.followBox(sp.id, 2.6), PetLogic.worldBox(sp.id, 2.6)
			if fb and wb and math.abs(wb.X - fb.X) > 1e-6 then
				table.insert(huge, sp.id)
			end
		end
		local times: { number } = {}
		local worst, worstLabel, maxSlice, maxSlices, maxLines, maxFits = 0, "", 0, 0, 0, 0
		for _, a in ANGLES do
			local strip = FollowFormation.strip(a)
			for _, id in huge do
				local pets = {}
				for i = 1, 5 do
					pets[i] = petOf(id, 2.6, `five-{id}-{i}`)
				end
				FollowFormation.work.lines, FollowFormation.work.fits = 0, 0
				local t0 = os.clock()
				FollowFormation.layout(pets, strip)
				local total = os.clock() - t0
				table.insert(times, total)
				maxLines = math.max(maxLines, FollowFormation.work.lines)
				maxFits = math.max(maxFits, FollowFormation.work.fits)
				if total > worst then
					worst, worstLabel = total, `five {id}, camera at {a}`
				end
				local job = FollowFormation.layoutJob(pets, strip)
				local frames = 1
				while not FollowFormation.stepJob(job, BUDGET) do
					frames += 1
				end
				t.expect(frames).toBe(job.slices)
				maxSlice = math.max(maxSlice, job.maxSlice)
				maxSlices = math.max(maxSlices, job.slices)
			end
		end
		table.sort(times)
		print(
			`[FOL-04 rev 72 cost] {#times} layouts of five huge pets: median {string.format(
				"%.2f",
				times[math.ceil(#times / 2)] * 1000
			)} ms, `
				.. `worst {string.format("%.2f", worst * 1000)} ms ({worstLabel}); sliced at 2 ms: longest slice `
				.. `{string.format("%.2f", maxSlice * 1000)} ms, at most {maxSlices} frames; at most {maxLines} line searches `
				.. `and {maxFits} fit checks`
		)
		t.expect(maxSlice <= FRAME_MAX).toBe(true)
		t.expect(worst <= WORK_MAX).toBe(true)
	end)

	-- Studio 2026-12-05 (FOL-04 risk 4): FollowerQA set wyrm 2.6 + fawn + stag + mouse, standing still while
	-- the camera turned (yaw -17 to -130): the huge wyrm in a clear rest slot (slot.clear true) kept
	-- FocusClear's 0.6 big-on-screen walk fade for up to 6.8 s. Rev 72: standing, the own followers stand
	-- beside the player off the camera line at full size and visible. The decision is
	-- FollowFormation.walkFade with FollowFormation.restsClear; FocusClear and FollowerController use them.
	t.test(
		"FOL-04 rev 72 Studio 2026-12-05: a follower standing in a clear rest slot is never faded for its size",
		function()
			local set = {
				petOf("amberheart_wyrm", 2.6, "wyrm"),
				petOf("birch_fawn", 1.0, "fawn"),
				petOf("silverbirch_stag", 1.0, "stag"),
				petOf("temple_mouse", 1.0, "mouse"),
			}
			local clear, onStrip = 0, 0
			for yaw = -130, -15, 5 do -- the Studio turn, in the controller's 5-degree rest steps
				local strip = FollowFormation.strip(yaw)
				local slots = FollowFormation.layout(set, strip)
				check(set, slots, strip, `wyrm set, camera at {yaw}`)
				for i, s in slots do
					-- standing on its own rest slot: no big-on-screen fade when the slot is clear
					local resting = FollowFormation.restsClear(true, yaw, true, true, s, s)
					t.expect(resting).toBe(s.clear)
					if s.clear then
						clear += 1
						t.expect(FollowFormation.walkFade(false, false, true, resting)).toBe(nil)
					else
						onStrip += 1
						t.expect(FollowFormation.walkFade(false, false, true, resting)).toBe("big")
					end
					if i == 1 then
						t.expect(s.clear).toBe(true) -- one huge pet always finds room off the strip (AC5)
					end
				end
			end
			t.expect(clear > 0).toBe(true)
			-- the old rule faded every big pet whatever its slot; the line and the camera inside still win
			t.expect(FollowFormation.walkFade(false, false, true, false)).toBe("big")
			t.expect(FollowFormation.walkFade(false, true, true, true)).toBe("fade")
			t.expect(FollowFormation.walkFade(true, false, true, true)).toBe("hide")
			t.expect(FollowFormation.walkFade(false, false, false, false)).toBe(nil)
			-- not resting: moving, no strip, the rest layout not in place, on a focus or return way, another
			-- slot in use (the moving one while the rest layout is computed), or the slot on the strip
			local slot = FollowFormation.layout({ set[1] }, FollowFormation.strip(-40))[1]
			t.expect(slot.clear).toBe(true)
			t.expect(FollowFormation.restsClear(true, -40, true, true, slot, slot)).toBe(true)
			t.expect(FollowFormation.restsClear(false, -40, true, true, slot, slot)).toBe(false)
			t.expect(FollowFormation.restsClear(true, nil, true, true, slot, slot)).toBe(false)
			t.expect(FollowFormation.restsClear(true, -40, false, true, slot, slot)).toBe(false)
			t.expect(FollowFormation.restsClear(true, -40, true, false, slot, slot)).toBe(false)
			local moving = FollowFormation.layout({ set[1] })[1]
			t.expect(FollowFormation.restsClear(true, -40, true, true, moving, slot)).toBe(false)
			t.expect(FollowFormation.restsClear(true, -40, true, true, slot, nil)).toBe(false)
			local onIt = table.clone(slot)
			onIt.clear = false
			t.expect(FollowFormation.restsClear(true, -40, true, true, onIt, onIt)).toBe(false)
			print(`FOL-04 wyrm set, camera -130..-15: {clear} pets standing clear, {onStrip} on the strip`)

			-- the wiring: FocusClear's walk pass decides with walkFade and the resting hook, and the follower
			-- controller gives it restsClear (Studio: the ModuleScripts' Source; offline: the files)
			local function source(path: { string }, file: string): string?
				local okStudio, fromStudio = pcall(function()
					local node: any = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
					for _, name in path do
						node = node and node:FindFirstChild(name)
					end
					return if node then node.Source else nil
				end)
				if okStudio and type(fromStudio) == "string" then
					return fromStudio
				end
				local okFile, fromFile = pcall(function()
					return (require :: any)("@lune/fs").readFile(file)
				end)
				return if okFile and type(fromFile) == "string" then fromFile else nil
			end
			local clearSrc = source({ "Client", "UI", "FocusClear" }, "src/client/UI/FocusClear.luau")
			local followSrc = source(
				{ "Client", "Controllers", "FollowerController" },
				"src/client/Controllers/FollowerController.luau"
			)
			if not clearSrc or not followSrc then
				t.skip("needs the client sources (Studio plugin context or the offline runner)")
			end
			local function code(s: string): string
				return (string.gsub(s, "%-%-[^\n]*", ""))
			end
			local fc, fl = code(clearSrc :: string), code(followSrc :: string)
			t.expect(string.find(fc, "FollowFormation.walkFade(", 1, true) ~= nil).toBe(true)
			t.expect(string.find(fc, "restingFn(m)", 1, true) ~= nil).toBe(true)
			-- WALK_BIG is set only from walkFade's "big"
			local _, bigs = string.gsub(fc, "= FocusClear.WALK_BIG", "")
			t.expect(bigs).toBe(1)
			t.expect(string.find(fc, 'kind == "big" then\n%s*now%[m%] = FocusClear.WALK_BIG') ~= nil).toBe(true)
			t.expect(string.find(fl, "FocusClear.resting(restingClear)", 1, true) ~= nil).toBe(true)
			t.expect(string.find(fl, "FollowFormation.restsClear(", 1, true) ~= nil).toBe(true)
		end
	)
end
