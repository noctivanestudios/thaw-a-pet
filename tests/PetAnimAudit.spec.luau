--!strict
-- Pet animation audit (owner 2026-12-05: "check the animation of every pet"; the night kitsune's
-- tails). Every species through the real rig and pose code (tests/PetAnimAudit; offline, no engine):
--   AUD-1  rig: every named limb, face part and worn part is in the right kind of group; mirrored
--          groups (legs, arms, wings, fins, heads, tails fanned from one base) mirror each other in
--          pivot, range and parts. No limb, feather or tail root pokes out of the body or head.
--   AUD-2  motion: every species in the main states (idle, walk, run, celebrate) and the transitions
--          (start/stop after minutes on screen, the celebrate walk, the runner's thaw-free, slide and
--          hold) at 30 Hz: no NaN, nothing flies off, sinks, floats, detaches, tears out, crosses
--          into the body or head, tangles with another moving group, pokes out of the body, drops what
--          it holds, or pops (a jump 3x the updates around it); mirrored groups move alike
--   AUD-3  update rates: no drawn motion strobes at the 10 Hz tier (0.4 cycles per update), and the
--          clocks never jump when a blend runs late in a pet's life (the old wag, float and flap clocks
--          multiplied a blended rate by the time since the pet was first seen)
--   AUD-4  the night kitsune: its five tails are fanned from one base (each hangs from the body),
--          mirror in pivot and range and sway alike; the 2026-12-04 rig (each tail hung from the one
--          before, Tail5 swinging 88 degrees) fails the same checks
--   AUD-5  a penguin's waddle leans to both sides; the belly slide eases in and out
--   AUD-6  insect wings touch the body only at their seat: clear of the body
--          and head at rest and over the whole flap range (owner report 2026-12-09, the Honey Queen)

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
local PetAnim = require(Shared:WaitForChild("Logic"):WaitForChild("PetAnim")) :: any
local PetRig = require(Shared:WaitForChild("Logic"):WaitForChild("PetRig")) :: any
local Tests = script.Parent or ServerStorage:WaitForChild("Tests")
local Audit = require(Tests:WaitForChild("PetAnimAudit")) :: any

local FPS = 30
-- the motion states every species runs here (the full matrix with 60 Hz and the 10 Hz tier is
-- tools/pet-audit/anim_audit.luau)
local MOTION = { "idle", "walk", "run", "celebrate", "celebrateWalk", "startstop", "thawFree", "slide", "hold" }

-- AUD-6 (owner report 2026-12-09: the Honey Queen's wings cut into its body): an insect's wings touch
-- the body only at their seat. No wing part's box goes more than WING_SEAT into the box of a body or
-- head part (the abdomen, its stripes, the thorax or ruff, the head and what it wears), at rest or
-- anywhere in the flap range the fit leaves (PetAnim.pose keeps every wing pose between g.lo and g.hi).
local WING_SEAT = 0.03 -- studs at scale 1: how deep a wing's root may sit in the body
local WING_STEPS = 12 -- flap angles tested across lo..hi (both ends included) besides rest

-- The worst crossings of `pet`'s wing groups into its body and head, with every wing part's rest
-- moved by `shift` (rig units; the spec's own check) first: "<group> <part>~<part> <studs> at <deg>".
local function wingClashes(pet: any, shift: Vector3?): { string }
	local rig = pet.rig
	local solid: { number } = {}
	for i in rig.parts do
		local kind = rig.groups[rig.partGroup[i]].kind
		if kind == "body" or kind == "head" then
			table.insert(solid, i)
		end
	end
	local out = {}
	for _, gi in PetRig.of(rig, "wing") do
		local g = rig.groups[gi]
		local worst, at, where = 0, 0, ""
		for k = 0, WING_STEPS + 1 do
			local a = if k == 0 then 0 else g.lo + (g.hi - g.lo) * (k - 1) / WING_STEPS
			local turn = CFrame.Angles(0, 0, g.side * a)
			local t = (turn + (g.pivot - turn * g.pivot)) * CFrame.new(shift or Vector3.zero)
			for _, i in g.parts do
				local p = rig.parts[i]
				local cf = t * p.cf
				for _, j in solid do
					local q = rig.parts[j]
					local depth = -PetRig.gap(cf, p.size, q.cf, q.size) * pet.height
					if depth > worst then
						worst, at, where = depth, a, `{p.name}~{q.name}`
					end
				end
			end
		end
		if worst > WING_SEAT then
			table.insert(
				out,
				`{g.id} {where} {string.format("%.3f", worst)} at {string.format("%.0f", math.deg(at))} deg`
			)
		end
	end
	return out
end

-- a breath between species: a Studio run must not hold the server thread for a minute (Lune without
-- the DOM shim has no task library)
local function breathe()
	pcall(function()
		task.wait()
	end)
end

local cache: { [string]: any } = {}
local function petOf(sp: any): any
	local pet = cache[sp.id]
	if not pet then
		pet = Audit.pet(sp)
		cache[sp.id] = pet
	end
	return pet
end

-- the 2026-12-04 rig's tails: each link hung from the one before it
local function chainedTails(parts: any, opts: any): any
	local rig = PetRig.build(parts, opts)
	local tails = table.clone(PetRig.of(rig, "tail"))
	table.sort(tails, function(a: number, b: number): boolean
		return rig.groups[a].id < rig.groups[b].id
	end)
	local function centreOf(list: { number }): Vector3
		local sum, w = Vector3.zero, 0
		for _, i in list do
			local p = rig.parts[i]
			local v = p.size.X * p.size.Y * p.size.Z
			sum += p.cf.Position * v
			w += v
		end
		return sum / math.max(w, 1e-9)
	end
	for k, gi in tails do
		local g = rig.groups[gi]
		g.parent = if k > 1 then tails[k - 1] else 0
		g.rank = k
		g.phase = 0
		if k > 1 then
			-- the root: the link's point nearest the link it hangs from
			local anchor = centreOf(rig.groups[g.parent].parts)
			local best, bestD = g.pivot, math.huge
			for _, i in g.parts do
				local q = PetRig.closest(rig.parts[i].cf, rig.parts[i].size, anchor)
				local d = (q - anchor).Magnitude
				if d < bestD then
					best, bestD = q, d
				end
			end
			g.pivot = best
		end
	end
	return rig
end

return function(t: any)
	t.test("root ends use real wedge ridges, triangular faces and full box faces", function()
		local half = { 1, 3, 6 }
		local function check(axis: number, sign: number, wedge: boolean, count: number, expected: Vector3)
			local corners, center = Audit.rootFace(half, axis, sign, wedge)
			t.expect(#corners).toBe(count)
			t.expect(center).toBe(expected)
		end
		check(3, -1, true, 2, Vector3.new(0, -3, -6))
		check(2, 1, true, 2, Vector3.new(0, 3, 6))
		check(1, -1, true, 3, Vector3.new(-1, -1, 2))
		check(3, 1, true, 4, Vector3.new(0, 0, 6))
		check(3, -1, false, 4, Vector3.new(0, 0, -6))
	end)

	t.test("AUD-1 rig kinds, mirrored groups and root ends for every species", function()
		local problems = {}
		local seen = 0
		for _, sp in Pets.list do
			local pet = petOf(sp)
			for _, k in Audit.kinds(pet) do
				table.insert(problems, `{sp.id}: {k.part} in a {k.kind} group, wants {k.want} ({k.why})`)
			end
			for _, p in Audit.pairIssues(pet) do
				table.insert(problems, `{sp.id}: {p.what} {p.a}/{p.b} {p.value}`)
			end
			for _, p in Audit.pierce(pet) do
				local i = pet.rig.index[p.part]
				local kind = pet.rig.groups[pet.rig.partGroup[i]].kind
				table.insert(problems, `{sp.id}: {p.part} ({kind}) pokes out of the body by {p.value}`)
			end
			seen += 1
			breathe()
		end
		t.expect(seen).toBe(#Pets.NUMBERED)
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("Abyss Lantern keeps its lower teeth and jaw with the nodding head", function()
		for _, stars in { 0, 5 } do
			local rig = Audit.pet(Pets.byId.abyss_lantern, nil, stars).rig
			local head = rig.partGroup[rig.index.Head]
			t.expect(rig.groups[head].kind).toBe("head")
			for _, part in { "Maw", "Jaw", "Tooth", "Tooth2", "Tooth3", "Tooth4" } do
				t.expect(rig.partGroup[rig.index[part]]).toBe(head)
			end
		end
	end)

	t.test("Comet Seal's shared trail stays centred between independently paddling rear flippers", function()
		local function paddling(parts: any, opts: any): any
			opts.family = "heavy"
			return PetRig.build(parts, opts)
		end
		for _, stars in { 0, 5 } do
			local pet = Audit.pet(Pets.byId.comet_seal, paddling, stars)
			local rig = pet.rig
			for _, name in { "CometTrail", "CometTrail2", "CometTrail3", "CometStar" } do
				t.expect(rig.partGroup[rig.index[name]]).toBe(rig.body)
			end
			for name, side in { RearFlipper = -1, RearFlipper2 = 1 } do
				local group = rig.groups[rig.partGroup[rig.index[name]]]
				t.expect(group.kind).toBe("fin")
				t.expect(group.side).toBe(side)
			end
			t.expect(#Audit.pairIssues(pet)).toBe(0)
		end
	end)

	t.test("AUD-2 every species in the main states and transitions at 30 Hz", function()
		local problems = {}
		local runs = 0
		for _, sp in Pets.list do
			local pet = petOf(sp)
			local prepared = Audit.prepare(pet, 1)
			for _, id in MOTION do
				local state = Audit.STATE[id]
				local r = Audit.run(pet, state, FPS, { every = 2 }, prepared)
				runs += 1
				for _, d in Audit.defects(r) do
					if d.code ~= "alias" then
						table.insert(problems, `{sp.id} {id}: {d.code} {d.value} {d.where}`)
					end
				end
				for _, d in Audit.motionIssues(pet, r) do
					table.insert(problems, `{sp.id} {id}: {d.code} {d.value} {d.where}`)
				end
			end
			breathe()
		end
		print(`[PetAnimAudit] {runs} runs at {FPS} Hz`)
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("the fairy audit measures the actual beat, double kick and wing gather", function()
		local function check(id: string, state: string, hz: number)
			local pet = petOf(Pets.byId[id])
			local result = Audit.run(pet, Audit.STATE[state], 10, { geometry = false, shapes = false })
			t.expect(math.abs(result.alias * 10 - hz) < 0.001).toBe(true)
		end
		check("cloud_courier", "idle", PetAnim.RATE.flyer.idle * 1.32)
		check("cloud_courier", "celebrate", 2)
		check("aurora_princess", "celebrate", 2.5)
		check("sir_briar", "celebrate", 2.5)
		check("moon_maid", "sprint", 2)
	end)

	t.test("AUD-3 nothing strobes at the 10 Hz tier; clocks run smoothly late in a pet's life", function()
		local problems = {}
		for _, sp in Pets.list do
			local pet = petOf(sp)
			for _, id in { "walk", "run", "sprint", "celebrate" } do
				local r = Audit.run(pet, Audit.STATE[id], 10, { geometry = false, shapes = false })
				if r.alias > Audit.LIMITS.alias then
					table.insert(problems, `{sp.id} {id}: {r.alias} cycles per update at 10 Hz`)
				end
			end
			breathe()
		end
		-- the clocks: a pet on screen for 10 minutes speeding up and stopping moves each clock by no
		-- more than its own top rate allows per update
		local sp = Pets.byId.birch_fawn
		local pet = petOf(sp)
		local rt = PetAnim.newRuntime(pet.rig, pet.rest0, pet.size0, pet.height, "follower", 0.37)
		rt.st.t = 600
		local dt = 1 / 60
		local tau = 2 * math.pi
		local W = PetAnim.WAG_HZ
		local wagMax = (W.move + W.happy / PetAnim.HAPPY_TIME) * tau * dt + 1e-6
		local last = rt.st.wag
		for f = 1, 360 do
			local speed = if f < 120 then 0 elseif f < 240 then 16 else 0
			if f == 200 then
				PetAnim.react(rt)
			end
			PetAnim.step(rt, dt, speed, "move")
			local d = (rt.st.wag - last) % tau
			if d > wagMax then
				table.insert(problems, `wag jumped {d} rad in one update at frame {f}`)
			end
			last = rt.st.wag
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("AUD-4 the night kitsune's tails fan from one base; the old chained rig fails", function()
		local sp = Pets.byId.nightveil_kitsune
		local pet = petOf(sp)
		local tails = PetRig.of(pet.rig, "tail")
		t.expect(#tails).toBe(5)
		for _, gi in tails do
			local g = pet.rig.groups[gi]
			t.expect(g.parent).toBe(0)
			t.expect(g.rank).toBe(1)
		end
		t.expect(#Audit.pairIssues(pet)).toBe(0)
		local walk = Audit.run(pet, Audit.STATE.walk, 60)
		t.expect(#Audit.motionIssues(pet, walk)).toBe(0)
		t.expect(#Audit.defects(walk)).toBe(0)

		-- the old rig: the outer tails hung off different links, so their pivots and ranges no longer
		-- mirrored (Tail5 reached 88 degrees on top of four links)
		local old = Audit.pet(sp, chainedTails)
		local issues = Audit.pairIssues(old)
		local what = {}
		for _, p in issues do
			table.insert(what, `{p.what} {p.a}/{p.b}`)
		end
		print(`[PetAnimAudit] chained kitsune tails: {table.concat(what, "; ")}`)
		assert(#issues > 0, "the chained tails should fail the mirror checks")
	end)

	t.test("AUD-4 Nightveil Kitsune keeps five distinct tail tips at rest and while running", function()
		-- The general tangle audit measures change from rest. Tips already
		-- intersecting at rest can move together and pass it.
		for _, stars in { 0, 5 } do
			local pet = Audit.pet(Pets.byId.nightveil_kitsune, nil, stars)
			local rig = pet.rig
			local tips: { number } = {}
			for i, part in rig.parts do
				if string.match(part.name, "^TailTip%d*$") then
					table.insert(tips, i)
				end
			end
			t.expect(#tips).toBe(5)
			local function check(pose: { CFrame }, size: { Vector3 }, time: number)
				for n, i in tips do
					for k = n + 1, #tips do
						local j = tips[k]
						local gap = PetRig.gap(pose[i], size[i], pose[j], size[j])
						if not (gap > 0) then
							error(`{stars} stars at {time}s: {rig.parts[i].name}/{rig.parts[j].name} gap {gap}`)
						end
					end
				end
			end
			check(pet.rest0, pet.size0, 0)
			-- A large evolved tip used to bind to the neighbouring tail, leaving
			-- one stalk bare and two tips moving as a single rigid piece.
			for _, i in tips do
				local name = rig.parts[i].name
				local stalk = rig.index[string.gsub(name, "Tip", "")]
				assert(stalk and rig.partGroup[i] == rig.partGroup[stalk], `{stars} stars: {name} on wrong tail`)
			end
			Audit.run(pet, Audit.STATE.run, 60, {
				geometry = false,
				shapes = false,
				record = function(rt: any, time: number)
					check(rt.pose, rt.size, time)
				end,
			})
			breathe()
		end
	end)

	t.test("AUD-6 insect wings sit on the body, clear of it at rest and over the whole flap range", function()
		local problems = {}
		local winged = {}
		for _, sp in Pets.list do
			if sp.plan ~= "insect" then
				continue
			end
			local pet = petOf(sp)
			if #PetRig.of(pet.rig, "wing") == 0 then
				continue
			end
			table.insert(winged, sp.id)
			-- a flap that cannot open is no flap: the fit must leave the wings room both ways
			for _, gi in PetRig.of(pet.rig, "wing") do
				local g = pet.rig.groups[gi]
				if g.hi < math.rad(20) or g.lo > -math.rad(3) then
					table.insert(
						problems,
						`{sp.id} {g.id}: flap range {math.floor(math.deg(g.lo))}..{math.floor(math.deg(g.hi))} deg`
					)
				end
			end
			for _, c in wingClashes(pet) do
				table.insert(problems, `{sp.id} {c}`)
			end
			if sp.id == "sundial_mantis" or sp.id == "auric_scarab" then
				for _, c in wingClashes(Audit.pet(sp, nil, 5)) do
					table.insert(problems, `{sp.id} 5-star {c}`)
				end
			end
			breathe()
		end
		-- A missing wing rig must fail even though the sweep skips wingless insects.
		t.expect(table.concat(winged, ",")).toBe("night_moth,starlight_moth,honey_queen,sundial_mantis,auric_scarab")
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
		-- the check itself: the queen's wings sunk 0.12 studs (her 2026-12-08 roots sat that deep under
		-- the abdomen's top) cut into the body, both of them
		local queen = petOf(Pets.byId.honey_queen)
		t.expect(#wingClashes(queen, Vector3.new(0, -0.12 / queen.height, 0))).toBe(2)
	end)

	t.test("AUD-5 a penguin waddles to both sides; the belly slide eases in and out", function()
		local pet = petOf(Pets.byId.snow_penguin)
		local rt = PetAnim.newRuntime(pet.rig, pet.rest0, pet.size0, pet.height, "follower", 0.37)
		local left, right = 0, 0
		for _ = 1, 180 do
			PetAnim.update(rt, 1 / 60, 8, "move", false, 1, CFrame.identity)
			local _, _, roll = rt.upper:ToEulerAnglesXYZ()
			if roll > 0.02 then
				left += 1
			elseif roll < -0.02 then
				right += 1
			end
		end
		assert(left > 10 and right > 10, `the waddle leans one way only ({left} left, {right} right)`)

		-- the slide's blend has no corner: its first and last updates move it least
		local st = PetAnim.newState(0.37)
		local fawn = petOf(Pets.byId.birch_fawn)
		local frt = PetAnim.newRuntime(fawn.rig, fawn.rest0, fawn.size0, fawn.height, "runner", 0.37)
		frt.st = st
		local steps = {}
		local last = 0
		for f = 1, 30 do
			PetAnim.step(frt, 1 / 60, 14, if f <= 15 then "slide" else "move")
			local sl = st.slide * st.slide * (3 - 2 * st.slide)
			table.insert(steps, math.abs(sl - last))
			last = sl
		end
		t.expect(steps[1] < steps[6]).toBe(true)
		t.expect(steps[16] < steps[21]).toBe(true)
	end)
end
