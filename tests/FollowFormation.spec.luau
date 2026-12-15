--!strict
-- FOL-03-AC1 (GAME_SPEC R41, owner in capitals: followers must absolutely not block the view while
-- thawing): Logic/FollowFormation.focusSpots puts every follower behind the plane of the block's front
-- face. Over the faces of every block class at their smallest and largest sizes (and blocks grown by
-- IceLogic.blockFor to hold the biggest pets), both sides of the face, two block yaws and 1 to 5
-- followers from every size class at sizes 0.8 and 2.6 (five huge pets at 2.6 too), with free floor,
-- with the character's side blocked by a prop and with both sides and the back blocked: every placed
-- box is at least 0.5 studs behind the plane, no two overlap, no sight line from the focus camera (to
-- the 3 x 3 face grid, every seam point, the beam and the character) touches one, none shows on the
-- focus camera's screen over the block (through the ice), the beam or the character (desktop and phone
-- aspects), the character's side is tried first, and a pet with no free spot comes back hidden. The
-- route round the block and the seam sampling are checked too. FOL-01-AC5: the walking formation
-- (FollowFormation.layout) for 1 to 5 followers of every size class at 0.8, 1.0 and 2.6. FOL-04 (spec
-- rev 65 and 67, owner: "a huge pet should shrink only while moving. When stopped, it should quickly
-- animate back to its original size"): the walking formation is checked with the moving boxes
-- (PetLogic.followBox: at most the Large class size) and with the full ones (PetLogic.worldBox, the
-- stopped layout); the thaw focus, where the owner stands, with the full boxes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowFormation = require(Shared.Logic.FollowFormation) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Pets = require(Shared.Config.Pets) :: any
local PetLook = require(Shared.Logic.PetLook) :: any

local FOV = 70
local EPS = 1e-6

-- the largest species (by follower footprint) of each size class: the hardest pets to place
local function biggestOf(class: string): string
	local best, bestArea = nil, -1
	for _, sp in Pets.list do
		if sp.sizeClass == class then
			local b = PetLogic.followBox(sp.id, 2.6)
			if b and b.X * b.Z > bestArea then
				best, bestArea = sp.id, b.X * b.Z
			end
		end
	end
	return best :: string
end

local CLASSES = { "tiny", "small", "medium", "large", "huge" }

-- a follower from a species at a size: footprint w (across) by l (along), height h; its moving box
-- (rev 65: at most the Large class size), or its full world box with `full` (rev 67: the owner stopped)
local function petOf(sp: string, sz: number, full: boolean?): any
	local b = if full then PetLogic.worldBox(sp, sz) else PetLogic.followBox(sp, sz) -- (length, height, width)
	return { w = b.Z, l = b.X, h = b.Y }
end

-- 1 to 5 followers from every size class at 0.8 and 2.6, and five huge pets at 2.6
local function petSets(): { { any } }
	local big: { [string]: string } = {}
	for _, c in CLASSES do
		big[c] = biggestOf(c)
	end
	local sets: { { any } } = {}
	for n = 1, 5 do
		for _, sz in { 0.8, 2.6 } do
			local set = {}
			for i = 1, n do
				table.insert(set, petOf(big[CLASSES[(i + n) % 5 + 1]], sz, true))
			end
			table.insert(sets, set)
		end
	end
	local huge = {}
	for _ = 1, 5 do
		table.insert(huge, petOf(big.huge, 2.6, true))
	end
	table.insert(sets, huge)
	return sets
end

-- The walking formation's rules (FOL-01-AC5) for one set of followers; `needRoom`: every nearest
-- edge within EDGE too. Errors name the set and the pets.
local function checkLayout(pets: { any }, label: string, needRoom: boolean)
	local slots = FollowFormation.layout(pets)
	for i, s in slots do
		local p = pets[i]
		if s.pos.Y < 0 or s.crowded or s.edge > FollowFormation.EDGE_MAX + EPS then
			error(`{label}: pet {i} ({p.w} by {p.l}) ahead or crowded (edge {s.edge})`)
		end
		if FollowFormation.edgeOf(s.pos, p.w, p.l) < FollowFormation.ARMS + FollowFormation.GAP - EPS then
			error(`{label}: pet {i} in the arms band`)
		end
		if needRoom and not s.room then
			error(`{label}: pet {i} ({p.w} by {p.l}) has no room (edge {s.edge})`)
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
	return slots
end

-- block sizes: each class at its smallest and largest scale in the zone whose shape is biggest and
-- smallest there, and blocks grown to hold the biggest pet of the class's minimum size class
local function blockSizes(): { Vector3 }
	local out: { Vector3 } = {}
	for _, cls in IceClasses.list do
		for _, sz in cls.size do
			local lo, hi = nil :: Vector3?, nil :: Vector3?
			for _, biome in Biomes.list do
				local s = IceLogic.blockSize(biome.id, sz)
				if not lo or s.X * s.Y < lo.X * lo.Y then
					lo = s
				end
				if not hi or s.X * s.Y > hi.X * hi.Y then
					hi = s
				end
			end
			table.insert(out, lo :: Vector3)
			table.insert(out, hi :: Vector3)
		end
	end
	for _, c in CLASSES do
		table.insert(out, IceLogic.blockFor(Biomes.starter.id, { sp = biggestOf(c), sz = 2.6 }))
	end
	return out
end

local function flat(d: Vector3): Vector3
	return Vector3.new(d.X, 0, d.Z).Unit
end

-- a prop in the face frame: a box from a0..a1 across and b0..b1 out of the face (studs)
type Prop = { a0: number, a1: number, b0: number, b1: number }

local function freeWith(face: any, props: { Prop }): (CFrame, Vector3) -> boolean
	local fu, fn = flat(face.u), flat(face.n)
	return function(cf: CFrame, size: Vector3): boolean
		local d = cf.Position - face.centre
		local a, b = d:Dot(fu), d:Dot(fn)
		for _, p in props do
			if a + size.X / 2 > p.a0 and a - size.X / 2 < p.a1 and b + size.Z / 2 > p.b0 and b - size.Z / 2 < p.b1 then
				return false
			end
		end
		return true
	end
end

-- every sight line the view must keep: the camera to the face grid, the seams, the beam and the
-- character's head, torso and heater hand
local function sightTargets(face: any, root: Vector3, seams: { { Vector2 } }): { Vector3 }
	local pts = FocusFrame.viewPoints(face)
	for _, p in FollowFormation.seamPoints(face, seams) do
		table.insert(pts, p)
	end
	local toFace = flat(face.centre - root)
	local hand = root + toFace * 1.2 + Vector3.new(0, 0.3, 0)
	for _, p in FollowFormation.beamPoints(face, hand) do
		table.insert(pts, p)
	end
	table.insert(pts, root + Vector3.new(0, 1.6, 0)) -- head
	table.insert(pts, root + Vector3.new(0, 0.5, 0)) -- torso
	table.insert(pts, hand)
	return pts
end

local function seamLines(cls: string): { { Vector2 } }
	local out = {}
	for _, seam in IceLogic.layout("legendary", 7, cls) do
		table.insert(out, seam.points)
	end
	return out
end

return function(t: any)
	t.test("camera turns keep the clear members of a five-pet pack on their own spots", function()
		local pets = {
			{ w = 2.5, l = 3.5, key = "a" },
			{ w = 2, l = 3, key = "b" },
			{ w = 2, l = 2, key = "c" },
			{ w = 3, l = 4, key = "d" },
			{ w = 2, l = 2.5, key = "e" },
		}
		local before = FollowFormation.layout(pets, FollowFormation.strip(20))
		local strip = FollowFormation.strip(25)
		local job = FollowFormation.layoutJob(pets, strip, before)
		while not FollowFormation.stepJob(job, 0.001) do
			assert(job.slices < 1000, "rest solver did not complete")
		end
		assert(not job.err, tostring(job.err))
		for i, pet in pets do
			local slot = job.slots[i]
			assert(slot.clear and not slot.crowded and slot.edge <= FollowFormation.EDGE_MAX, `invalid slot {i}`)
			if not FollowFormation.onStrip(before[i].pos, pet.w, pet.l, strip) then
				t.expect(slot.pos).toBe(before[i].pos)
			end
			for j = 1, i - 1 do
				local q = pets[j]
				local gap = FollowFormation.gapOf(slot.pos, pet.w, pet.l, job.slots[j].pos, q.w, q.l)
				assert(gap >= FollowFormation.GAP - EPS, `pets {i} and {j} overlap`)
			end
		end
	end)

	t.test("FOL-03-AC1 every follower behind the face plane, apart, off every sight line and the thaw view", function()
		local sets = petSets()
		local sizes = blockSizes()
		local calls, placed, hiddenFree, freePets = 0, 0, 0, 0
		local hiddenBySet: { [number]: number } = {}
		for bi, size in sizes do
			local cls = IceClasses.list[math.min(math.floor((bi - 1) / 4) + 1, #IceClasses.list)].id
			local seams = seamLines(cls)
			for _, yaw in { 0, 0.45 } do
				local cf = CFrame.new(20, size.Y / 2, -30) * CFrame.Angles(0, yaw, 0)
				local face = FocusFrame.face(cf, size)
				-- a desktop frame, and a landscape phone (Galaxy A06, 706 x 339)
				local aspect = if yaw == 0 then 16 / 9 else 706 / 339
				for _, side in { -1, 1 } do
					local root = FocusFrame.spot(face, side, 3) -- floor at 0, the root 3 studs up
					local cam = FocusFrame.camera(face, side, root, FOV, aspect)
					local view = { cam = cam, fovY = FOV, aspect = aspect }
					local keepLo, keepHi = FollowFormation.keepRect(face, view, root)
					t.expect(keepLo ~= nil and keepHi ~= nil).toBe(true)
					local eye = cam.Position
					local targets = sightTargets(face, root, seams)
					local fu = flat(face.u)
					local s = side
					-- a prop filling the character's side beside the block; and props round all of it
					local sideProp: Prop = { a0 = 0, a1 = 0, b0 = -(size.Z + 30), b1 = 0.2 }
					if s > 0 then
						sideProp.a0, sideProp.a1 = face.hw, face.hw + 40
					else
						sideProp.a0, sideProp.a1 = -(face.hw + 40), -face.hw
					end
					local walled: { Prop } = {
						{ a0 = -(face.hw + 40), a1 = face.hw + 40, b0 = -(size.Z + 60), b1 = 0.2 },
					}
					for scenario, props in { {}, { sideProp }, walled } do
						-- blocked floors with one pet, three, and five huge ones; free floor with every set
						local list: { { any } } = if scenario == 1 then sets else { sets[1], sets[6], sets[#sets] }
						for si, set in list do
							calls += 1
							local spots =
								FollowFormation.focusSpots(face, side, root, 0, set, freeWith(face, props), view)
							t.expect(#spots).toBe(#set)
							local boxes = {}
							for i, spot in spots do
								if scenario == 1 then
									freePets += 1
								end
								if spot.hidden then
									if scenario == 1 then
										hiddenFree += 1
										hiddenBySet[si] = (hiddenBySet[si] or 0) + 1
									end
									continue
								end
								placed += 1
								-- off the screen area the thaw view keeps (the block, the beam, the character)
								if FollowFormation.boxInRect(view, spot.cf, spot.size, keepLo, keepHi, 0) then
									error(
										`pet {i} shows over the thaw view (block {bi}, side {side}, scenario {scenario})`
									)
								end
								t.expect(scenario ~= 3).toBe(true) -- nothing is free when walled in
								-- wholly behind the plane by 0.5 studs
								local reach = FollowFormation.planeReach(face, spot.cf, spot.size)
								if reach > -FollowFormation.BEHIND + EPS then
									error(`box reaches {reach} studs from the face plane (pet {i}, block {bi})`)
								end
								-- the size is the pet's
								t.expect(
									math.abs(spot.size.X - set[i].w) < EPS and math.abs(spot.size.Z - set[i].l) < EPS
								)
									.toBe(true)
								-- never on the character's side when a prop fills it
								if scenario == 2 then
									t.expect(spot.zone ~= "side").toBe(true)
									local d = spot.cf.Position - face.centre
									local a = d:Dot(fu)
									local outside = if s > 0
										then a + spot.size.X / 2 <= sideProp.a0 + EPS
										else a - spot.size.X / 2 >= sideProp.a1 - EPS
									t.expect(outside or d:Dot(flat(face.n)) - spot.size.Z / 2 >= sideProp.b1).toBe(true)
								end
								-- off every sight line
								local half = spot.size / 2
								for _, pt in targets do
									if FocusFrame.segmentHitsBox(eye, pt, spot.cf, half) then
										error(
											`a sight line crosses pet {i} (block {bi}, side {side}, scenario {scenario})`
										)
									end
								end
								table.insert(boxes, spot)
							end
							-- no two boxes overlap (same facing: compare in the face frame)
							for i = 1, #boxes do
								for j = i + 1, #boxes do
									local a, b = boxes[i], boxes[j]
									local d = b.cf.Position - a.cf.Position
									local da = math.abs(d:Dot(fu))
									local dn = math.abs(d:Dot(flat(face.n)))
									local apart = da >= (a.size.X + b.size.X) / 2 + FollowFormation.GAP - EPS
										or dn >= (a.size.Z + b.size.Z) / 2 + FollowFormation.GAP - EPS
									if not apart then
										error(
											`two follower boxes overlap (block {bi}, side {side}, scenario {scenario}, set {si}, `
												.. `pets {i} {j}: across {da} of {(a.size.X + b.size.X) / 2 + FollowFormation.GAP}, `
												.. `out {dn} of {(a.size.Z + b.size.Z) / 2 + FollowFormation.GAP})`
										)
									end
								end
							end
							if scenario == 3 then
								for _, spot in spots do
									t.expect(spot.hidden).toBe(true)
								end
							end
						end
					end
				end
			end
		end
		t.expect(calls > 1000).toBe(true)
		t.expect(placed > 2000).toBe(true)
		print(`[FOL-03-AC1] calls {calls}, placed {placed}, free floor hidden {hiddenFree} of {freePets}`)
		-- free floor: a single follower, and any number of followers at size 0.8, always finds a spot off
		-- the view (sets 1, 3, 5, 7, 9 are at 0.8; 2 is one pet at 2.6); crowds of big pets may not
		for si = 1, 9, 2 do
			t.expect(hiddenBySet[si] or 0).toBe(0)
		end
		t.expect(hiddenBySet[2] or 0).toBe(0)
	end)

	t.test("FOL-03-AC1 the character's side is tried first; the view moves a pet off it", function()
		local size = Vector3.new(9.6, 6.3, 5.2)
		local face = FocusFrame.face(CFrame.new(0, size.Y / 2, 0), size)
		for _, side in { -1, 1 } do
			local root = FocusFrame.spot(face, side, 3)
			local pets = { { w = 2, l = 2, h = 2 }, { w = 4, l = 5, h = 3 } }
			-- no camera given: the biggest pet stands beside the block on the character's side
			local plain = FollowFormation.focusSpots(face, side, root, 0, pets)
			t.expect(plain[2].zone).toBe("side")
			-- with the focus camera: wherever they stand, neither shows over the thaw view
			local view = { cam = FocusFrame.camera(face, side, root, FOV, 16 / 9), fovY = FOV, aspect = 16 / 9 }
			local lo, hi = FollowFormation.keepRect(face, view, root)
			for _, spot in FollowFormation.focusSpots(face, side, root, 0, pets, nil, view) do
				t.expect(spot.hidden).toBe(false)
				t.expect(FollowFormation.boxInRect(view, spot.cf, spot.size, lo, hi, 0)).toBe(false)
			end
		end
	end)

	t.test("FOL-03-AC1 a follower with no free spot is hidden; the query budget is bounded", function()
		local size = Vector3.new(9.6, 6.3, 5.2)
		local face = FocusFrame.face(CFrame.new(0, size.Y / 2, 0), size)
		local root = FocusFrame.spot(face, 1, 3)
		local queries = 0
		local spots = FollowFormation.focusSpots(
			face,
			1,
			root,
			0,
			{ { w = 2, l = 2, h = 2 }, { w = 3, l = 3, h = 3 } },
			function()
				queries += 1
				return false
			end
		)
		t.expect(spots[1].hidden and spots[2].hidden).toBe(true)
		t.expect(queries <= FollowFormation.MAX_QUERIES).toBe(true)
		-- a single free spot goes to the biggest pet; the other stays hidden
		local first = true
		local spots2 = FollowFormation.focusSpots(
			face,
			1,
			root,
			0,
			{ { w = 2, l = 2, h = 2 }, { w = 3, l = 3, h = 3 } },
			function()
				local ok = first
				first = false
				return ok
			end
		)
		t.expect(spots2[2].hidden).toBe(false)
		t.expect(spots2[1].hidden).toBe(true)
	end)

	t.test("FOL-03 the walk to a spot and back goes round the block, never through it", function()
		local size = Vector3.new(12, 8, 6)
		local face = FocusFrame.face(CFrame.new(0, 4, 0) * CFrame.Angles(0, 0.3, 0), size)
		local fu, fn = flat(face.u), flat(face.n)
		local function at(a: number, b: number): Vector3
			return Vector3.new(face.centre.X, 0, face.centre.Z) + fu * a + fn * b
		end
		local radius = 1.5
		local function inside(p: Vector3): boolean
			local d = p - face.centre
			local a, b = d:Dot(fu), d:Dot(fn)
			return math.abs(a) < face.hw + radius - 1e-3 and b > -(face.depth + radius) + 1e-3 and b < radius - 1e-3
		end
		local cases = {
			{ at(9, 3), at(-9, -2) }, -- front right to the other side
			{ at(9, 3), at(0, -9) }, -- to behind
			{ at(-2, 4), at(8, -3) }, -- in front of the face to beside it
			{ at(0, -9), at(9, 4) }, -- back again
			{ at(9, 3), at(9, -2) }, -- straight: beside it already
		}
		for k, case in cases do
			local path = FollowFormation.route(face, case[1], case[2], radius)
			t.expect((path[#path] - case[2]).Magnitude < 1e-6).toBe(true)
			local prev = case[1]
			for _, p in path do
				for s = 0, 40 do
					local q = prev:Lerp(p, s / 40)
					if inside(q) then
						error(`route {k} passes through the block`)
					end
				end
				prev = p
			end
		end
		-- a straight line when nothing is in the way
		t.expect(#FollowFormation.route(face, cases[5][1], cases[5][2], radius)).toBe(1)
	end)

	t.test("FOL-03 seam points every 0.25 face units, ends included", function()
		local face = FocusFrame.face(CFrame.new(), Vector3.new(4, 4, 2)) -- 1 stud per face unit
		local pts =
			FollowFormation.seamPoints(face, { { Vector2.new(-1, 0), Vector2.new(1, 0), Vector2.new(1, 1) } }, 0.25, 0)
		-- 3 face units long: the start, 12 steps, the end (the last step lands on it)
		t.expect(#pts).toBe(14)
		for k = 2, #pts - 1 do
			local d = (pts[k] - pts[k - 1]).Magnitude
			t.expect(d <= 0.25 + 1e-6).toBe(true)
		end
	end)

	t.test(
		"FOL-01-AC5 the guarantee holds for any footprint the size classes allow, not only today's species",
		function()
			-- 2026-12-04: the wing merge made the biggest small species (Inky Octopus) 0.09 studs shorter and
			-- five of them at 2.6 lost room; the old layout kept the first try that avoided EDGE_MAX and
			-- missed EDGE for 31 of the 441 grid sets below. The follower footprint ranges per class at
			-- sizes 0.8..2.6 (rev 65 follower boxes: tiny up to 4.2, small 6.3, medium 6.3 by 8.8, large
			-- and huge up to 12 by 12) are covered here as boxes, so a later model change cannot break
			-- the guarantee unseen.
			-- five identical tiny or small pets, every footprint on a 0.3-stud grid up to 6.3 by 6.3
			local sets = 0
			for w10 = 3, 63, 3 do
				for l10 = 3, 63, 3 do
					local pets = {}
					for i = 1, 5 do
						table.insert(pets, { w = w10 / 10, l = l10 / 10, key = `grid-{w10}-{l10}-{i}` })
					end
					checkLayout(pets, `five {w10 / 10} by {l10 / 10}`, true)
					sets += 1
				end
			end
			-- random mixes: five small-or-tiny pets (room), one or two pets of any class (room: FOL-04-AC2)
			-- and 3-5 pets of any class (apart, within EDGE_MAX)
			local rng = Random.new(20261204)
			for trial = 1, 150 do
				local pets = {}
				for i = 1, 5 do
					table.insert(
						pets,
						{ w = rng:NextNumber(0.35, 6.3), l = rng:NextNumber(0.6, 6.3), key = `s{trial}-{i}` }
					)
				end
				checkLayout(pets, `small mix {trial}`, true)
				local few, any = {}, {}
				for i = 1, rng:NextInteger(1, 2) do
					table.insert(
						few,
						{ w = rng:NextNumber(0.35, 12), l = rng:NextNumber(0.6, 12), key = `p{trial}-{i}` }
					)
				end
				checkLayout(few, `pair {trial}`, true)
				for i = 1, rng:NextInteger(3, 5) do
					table.insert(
						any,
						{ w = rng:NextNumber(0.35, 12), l = rng:NextNumber(0.6, 12), key = `a{trial}-{i}` }
					)
				end
				checkLayout(any, `mix {trial}`, false)
			end
			t.expect(sets).toBe(441)
		end
	)

	t.test("FOL-04-AC1 a follower is drawn at most at the Large class size (rev 65), elsewhere at full size", function()
		t.expect(Pets.FOLLOW_CLASS).toBe("large")
		local cap = Pets.sizeClassById.large.target * PetLogic.WORLD_SCALE
		local ratio = Pets.sizeClassById.large.target / Pets.sizeClassById.huge.target
		local checked, shrunk = 0, 0
		for _, sp in Pets.list do
			for _, sz in { 0.8, 1, 1.25, 1.6, 2.1, 2.6 } do
				local ws, fs = PetLogic.worldScale(sp.id, sz), PetLogic.followScale(sp.id, sz)
				local frozen = PetLogic.iceScale(sp.id, sz)
				if sp.sizeClass == "huge" then
					if math.abs(fs / frozen - ratio) > 1e-9 then
						error(`{sp.id} at {sz}: follower scale {fs} is not {ratio} of {frozen}`)
					end
					shrunk += 1
				elseif math.abs(fs - frozen) > 1e-12 then
					error(`{sp.id} ({sp.sizeClass}) at {sz}: follower scale {fs} differs from ice scale {frozen}`)
				end
				local b = PetLogic.followBox(sp.id, sz)
				-- Vector3 components are floats. Allow two rounding steps at the upper end.
				if math.max(b.X, b.Y, b.Z) > cap * sz + 3e-6 then
					error(`{sp.id} at {sz}: follower box {b} is longer than {cap * sz} studs`)
				end
				-- Frozen and moving models remain confined. The runner expands to full size.
				local rec = { sp = sp.id, sz = sz }
				local follower, runner, ice =
					PetLook.describe(rec, "follower"), PetLook.describe(rec, "runner"), PetLook.describe(rec, "ice")
				if
					math.abs(follower.scale - fs) > 1e-12
					or math.abs(runner.scale - ws) > 1e-12
					or math.abs(ice.scale - frozen) > 1e-12
				then
					error(
						`{sp.id} at {sz}: PetLook scales follower {follower.scale}, runner {runner.scale}, ice {ice.scale}`
					)
				end
				for _, view in { "card", "trade", "exhibit" } do
					local look = PetLook.describe(rec, view)
					if
						math.abs(look.scale - PetLook.scaleFor(view, sp.id, sz)) > 1e-12
						or (view ~= "exhibit" and math.abs(look.scale - ws) > 1e-12)
					then
						error(`{sp.id} at {sz}: {view} scale {look.scale}`)
					end
				end
				checked += 1
			end
		end
		-- unknown species fall back as worldScale does
		t.expect(PetLogic.followScale(nil, 1.6)).toBe(PetLogic.worldScale(nil, 1.6))
		t.expect(PetLogic.followScale("no_such_pet", 1.6)).toBe(PetLogic.worldScale("no_such_pet", 1.6))
		t.expect(PetLogic.followBox("no_such_pet", 1) == nil).toBe(true)
		t.expect(PetLogic.followClassTarget("no_such_pet") == nil).toBe(true)
		t.expect(checked).toBe(#Pets.list * 6)
		-- Thirteen guardians join the 17 existing Huge species.
		t.expect(shrunk).toBe(30 * 6)
		local beluga, follow = PetLogic.worldBox(biggestOf("huge"), 2.6), PetLogic.followBox(biggestOf("huge"), 2.6)
		print(
			string.format(
				"[FOL-04-AC1] %d species x sizes; huge shrunk x%.3f; biggest huge at 2.6 %.2f x %.2f -> %.2f x %.2f",
				checked,
				ratio,
				beluga.Z,
				beluga.X,
				follow.Z,
				follow.X
			)
		)
	end)

	t.test(
		"FOL-04-AC2 the formation at both sizes: one or two followers always have room, every set keeps the rules",
		function()
			local sets, roomy, pets = 0, 0, 0
			local moved, worstShift = 0, 0
			for _, class in CLASSES do
				for _, sz in { 0.8, 1.0, 2.6 } do
					-- the moving layout (capped boxes) and the stopped one (full boxes), same keys
					local layouts = {}
					for _, full in { false, true } do
						local five = {}
						for i = 1, 5 do
							local p = petOf(biggestOf(class), sz, full)
							p.key = `five-{class}-{sz}-{i}`
							table.insert(five, p)
						end
						local label = `five {class} at {sz} ({if full then "stopped" else "moving"})`
						local slots = checkLayout(five, label, class == "tiny" or class == "small")
						for _, s in slots do
							pets += 1
							if s.room then
								roomy += 1
							end
						end
						table.insert(layouts, slots)
						sets += 1
					end
					-- A Huge pet or a top-tier pet changes size.
					for i, s in layouts[1] do
						local shift = (layouts[2][i].pos - s.pos).Magnitude
						local id = biggestOf(class)
						if
							math.abs(PetLogic.worldScale(id, sz) - PetLogic.followScale(id, sz)) < EPS
							and shift > EPS
						then
							error(`five {class} at {sz}: pet {i} moved {shift} studs between the layouts`)
						end
						if shift > EPS then
							moved += 1
						end
						worstShift = math.max(worstShift, shift)
					end
				end
			end
			-- any pair of the biggest pets of two classes at 2.6, moving and stopped
			local pairShift = 0
			for _, a in CLASSES do
				for _, b in CLASSES do
					local got = {}
					for _, full in { false, true } do
						local pa, pb = petOf(biggestOf(a), 2.6, full), petOf(biggestOf(b), 2.6, full)
						pa.key, pb.key = `pair-{a}-{b}-1`, `pair-{a}-{b}-2`
						local tag = if full then "stopped" else "moving"
						checkLayout({ pa }, `one {a} ({tag})`, true)
						table.insert(got, checkLayout({ pa, pb }, `{a} with {b} ({tag})`, true))
						sets += 2
					end
					for i, s in got[1] do
						pairShift = math.max(pairShift, (got[2][i].pos - s.pos).Magnitude)
					end
				end
			end
			t.expect(sets).toBe(130)
			print(
				`[FOL-04-AC2] {sets} sets; five of each class: {roomy} of {pets} pets within EDGE; `
					.. `{moved} huge slots move between the layouts, at most {string.format("%.2f", worstShift)} `
					.. `studs (five huge), {string.format("%.2f", pairShift)} studs (one or two pets)`
			)
		end
	)

	t.test("FOL-01-AC5 the formation: apart, out of the arms band, near, never ahead, uneven, stable", function()
		local sizes = { 0.8, 1.0, 2.6 }
		local calls, roomy, small = 0, 0, 0
		for n = 1, 5 do
			for _, sz in sizes do
				for shift = 0, 4 do
					local pets: { any } = {}
					for i = 1, n do
						local p = petOf(biggestOf(CLASSES[(i + shift) % 5 + 1]), sz)
						p.key = `uid-{n}-{shift}-{i}`
						table.insert(pets, p)
					end
					calls += 1
					local slots = FollowFormation.layout(pets)
					t.expect(#slots).toBe(n)
					for i, s in slots do
						local p = pets[i]
						-- never ahead of the walking direction, out of the arms band, within EDGE_MAX
						t.expect(s.pos.Y >= 0).toBe(true)
						t.expect(
							FollowFormation.edgeOf(s.pos, p.w, p.l) >= FollowFormation.ARMS + FollowFormation.GAP - EPS
						)
							.toBe(true)
						t.expect(s.edge <= FollowFormation.EDGE_MAX + EPS).toBe(true)
						if s.room then
							roomy += 1
							t.expect(s.edge <= FollowFormation.EDGE + EPS).toBe(true)
						end
						t.expect(s.crowded).toBe(false)
						for j = i + 1, n do
							local o, q = slots[j], pets[j]
							t.expect(
								FollowFormation.gapOf(s.pos, p.w, p.l, o.pos, q.w, q.l) >= FollowFormation.GAP - EPS
							)
								.toBe(true)
							t.expect(FollowFormation.mirrored(s.pos, o.pos)).toBe(false)
							for k = j + 1, n do
								t.expect(
									FollowFormation.lineness(s.pos, o.pos, slots[k].pos) >= FollowFormation.LINE - EPS
								)
									.toBe(true)
							end
						end
					end
					-- the same input gives the same slots and lags (stable from each pet's uid)
					local again = FollowFormation.layout(pets)
					for i, s in slots do
						t.expect((again[i].pos - s.pos).Magnitude < EPS and again[i].lag == s.lag).toBe(true)
					end
				end
			end
		end
		-- five tiny or small pets at any size always fit within EDGE
		for _, class in { "tiny", "small" } do
			for _, sz in sizes do
				local pets: { any } = {}
				for i = 1, 5 do
					local p = petOf(biggestOf(class), sz)
					p.key = `small-{class}-{sz}-{i}`
					table.insert(pets, p)
				end
				for i, s in FollowFormation.layout(pets) do
					small += 1
					if not s.room then
						error(
							`five {class} pets ({biggestOf(class)}, {pets[i].w} by {pets[i].l} studs) at size {sz}: `
								.. `pet {i} has no room (edge {s.edge})`
						)
					end
				end
			end
		end
		t.expect(calls).toBe(75)
		t.expect(roomy > 0 and small == 30).toBe(true)
		-- a pet's offset and lag come from its uid alone
		local a1, d1, l1 = FollowFormation.jitter("pet-uid-1")
		local a2, d2, l2 = FollowFormation.jitter("pet-uid-1")
		t.expect(a1 == a2 and d1 == d2 and l1 == l2).toBe(true)
		t.expect(l1 >= FollowFormation.LAG_MIN and l1 <= FollowFormation.LAG_MAX).toBe(true)
	end)

	t.test("FOL-01-AC7 (Codex B8) no follower's spot is further than OWNER_REACH from its owner", function()
		-- FollowerController steps another owner's followers while the owner is within the cull distance
		-- plus OWNER_REACH and culls each follower at its own spot: the margin must hold every slot centre
		-- plus the follow leash's 1.5 studs of slack, at both sizes and with the rest strip (rev 72)
		local worst, sets = 0, 0
		local function measure(pets: { any }, strip: any)
			for _, s in FollowFormation.layout(pets, strip) do
				worst = math.max(worst, s.pos.Magnitude + 1.5)
			end
			sets += 1
		end
		for _, class in CLASSES do
			for _, sz in { 0.8, 1.0, 2.6 } do
				for _, full in { false, true } do
					local five = {}
					for i = 1, 5 do
						local p = petOf(biggestOf(class), sz, full)
						p.key = `reach-{class}-{sz}-{i}`
						table.insert(five, p)
					end
					measure(five, nil)
					if full then
						for a = -180, 150, 30 do
							measure(five, FollowFormation.strip(a))
						end
					end
				end
			end
		end
		local rng = Random.new(808)
		for trial = 1, 60 do
			local pets = {}
			for i = 1, rng:NextInteger(1, 5) do
				table.insert(
					pets,
					{ w = rng:NextNumber(0.35, 14.3), l = rng:NextNumber(0.6, 15.6), key = `b8-{trial}-{i}` }
				)
			end
			measure(pets, if trial % 2 == 0 then FollowFormation.strip(rng:NextNumber(-180, 180)) else nil)
		end
		print(`[FOL-01-AC7 B8] {sets} sets: the furthest spot from its owner is {string.format("%.1f", worst)} studs`)
		t.expect(worst <= FollowFormation.OWNER_REACH).toBe(true)
	end)
end
