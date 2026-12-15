--!strict
-- The rig of a built pet (ANM-01, GAME_SPEC §7 Pet animation, "Rig"): which group every part moves
-- with and where each group turns. Pure: it reads part descriptors (name, rest CFrame in the model's
-- pivot space, size, the builder's `Rig` attribute) and never touches an Instance, so the same code runs
-- in the client animator (Controllers/PetAnimController), the specs and the cost probe.
--
-- PetBuilder already marks the wings (`Rig` = "WingL" / "WingR", shoulder pivots on the model as
-- `RigWingL` / `RigWingR`). Every other group is read from the part names the plans give (Body, Head,
-- Leg, Foot, Tail, Seg, Fin, Arm ...) and the rest attach to the group of the part they sit on:
--   1. seeds by name: body (Body, BodyCore, Belly, Thorax, Neck), each Head, the builder's wings, legs
--      (Leg/Foot/Thigh/Shin/Haunch, a thigh-shin-foot chain is one limb), arms (Arm, Tentacle), paired
--      fins (Fin, Flipper, RearFlipper), tail links (Tail, TailStalk, TailFin, Fluke, TailFeather(s),
--      TailPlume, TailFlame; seeds whose roots meet form one link), snake segments (Seg, Body, TailTip)
--   2. every other part joins the group of the seeded or joined part it overlaps most (deepest first;
--      a tie goes to the body), so eyes ride on the head, claws on the arm, spots on the body.
-- Which seeds a family uses (no legs for a slime or a swimmer, a chain for a snake) is set by the
-- family. Lengths are in rig units: the model's height is 1 (cached per form, any size reuses it).

local PetRig = {}

export type Kind = "body" | "head" | "leg" | "arm" | "wing" | "fin" | "tail" | "seg"

export type Part = {
	name: string,
	cf: CFrame, -- rest, in the model's pivot space (bottom centre, facing -Z)
	size: Vector3,
	rig: string?, -- PetBuilder's `Rig` attribute (wings)
	-- PetBuilder's `RigSet` attribute: the motion group a hand-made form's scene puts the part in
	-- (PetParts/FiveStarForms). A part with a set only joins parts of the same set in step 2.
	set: string?,
}

export type Group = {
	id: string,
	kind: Kind,
	pivot: Vector3, -- rig units, pivot space
	side: number, -- -1 left, 0 centre, 1 right
	phase: number, -- gait phase offset in radians (legs, arms)
	rank: number, -- legs: front to back on its side (0 first); chains: link index (1 nearest the body)
	parent: number, -- chains: the group this link hangs from (0: none)
	axis: Vector3, -- swing axis (unit, pivot space)
	reach: number, -- farthest part corner from the pivot
	length: number, -- legs: pivot height over the limb's lowest point; links: pivot to far end
	mode: string, -- legs: "swing" (a bar under a hip) or "lift" (a flat foot); others ""
	elev: number, -- wings and fins: rest elevation of the group's centre seen from the pivot (radians)
	lift: { number }, -- swinging legs: rise per sampled angle that keeps the foot off the floor
	rise: { number }, -- ... and how far the foot comes up off the floor at that angle (lift taken in)
	lo: number, -- the motion range PetAnim.fit leaves (radians; a flat foot: 0 and its share 0..1)
	hi: number,
	parts: { number },
}

export type Rig = {
	species: string,
	plan: string,
	family: string,
	parts: { Part }, -- rest, rig units
	index: { [string]: number },
	partGroup: { number },
	groups: { Group },
	byKind: { [string]: { number } },
	body: number, -- the body group (a snake: the link holding "Body")
	bodyPart: number, -- the part named "Body"
	height: number, -- 1
	length: number,
	width: number,
	mid: number, -- the body's centre line (x, rig units): left and right are either side of it
	legReach: number, -- longest swinging leg (rig units), 0 without
	fitted: boolean, -- PetAnim.fit has set each group's lo / hi ...
	dip: number, -- ... and how far a heavy body may dip onto its legs (rig units) ...
	sway: number, -- ... and the share of its sway it may roll over them (0..1)
}

-- swinging legs are sampled every LIFT_STEP radians over +-LIFT_RANGE
PetRig.LIFT_RANGE = math.rad(48)
PetRig.LIFT_SAMPLES = 25
-- two seed parts touch when their boxes are this close (rig units: share of the height)
PetRig.TOUCH = 0.02
-- a wing or fin whose centre hangs further below its pivot than this (radians) is folded on the flank
PetRig.FOLDED = -0.6
-- tails side by side on one root (a fan): each sways this far (radians of the wag's phase) behind
-- its left neighbour
PetRig.TAIL_FAN = 0.35

local BODY_SEED: { [string]: boolean } = { Body = true, BodyCore = true, Belly = true, Thorax = true, Neck = true }
local LEG_SEED: { [string]: boolean } = { Leg = true, Foot = true, Thigh = true, Shin = true, Haunch = true }
local ARM_SEED: { [string]: boolean } = { Arm = true, Tentacle = true }
local FIN_SEED: { [string]: boolean } = { Fin = true, Flipper = true, RearFlipper = true }
local TAIL_SEED: { [string]: boolean } = {
	Tail = true,
	TailStalk = true,
	TailFin = true,
	Fluke = true,
	TailFeather = true,
	TailFeathers = true,
	TailPlume = true,
	TailFlame = true,
}
local TAIL_BAR: { [string]: boolean } = { Tail = true, TailStalk = true }
local SNAKE_SEED: { [string]: boolean } = { Seg = true, Body = true, TailTip = true }
-- parts of a face: on a head they touch, they ride it (the deepest overlap left a muzzle or ears on the
-- body under a nodding head; audit 2026-12-05)
local HEAD_FEATURE: { [string]: boolean } = {
	Ear = true,
	EarInner = true,
	EarTip = true,
	EarTuft = true,
	Eye = true,
	EyeShine = true,
	EyeRim = true,
	Snout = true,
	Muzzle = true,
	Nose = true,
	Nostril = true,
	Mouth = true,
	-- The lower teeth can reach the head only through the jaw and open maw.
	Maw = true,
	Jaw = true,
	Tooth = true,
	Fang = true,
	Beak = true,
	BeakLow = true,
	Bill = true,
	BillLow = true,
	Whisker = true,
	Tusk = true,
}
-- worn round the neck or body: never carried by a limb they touch (a scarf on a leg, a chest core on
-- an arm; audit 2026-12-05)
local BODY_WEAR: { [string]: boolean } = {
	Scarf = true,
	ScarfEnd = true,
	ScarfStripe = true,
	Collar = true,
	CollarCore = true,
	Saddle = true,
	Bell = true,
	Bib = true,
	Core = true,
	CoreRim = true,
}
local LIMB_KIND: { [string]: boolean } = { leg = true, arm = true, wing = true, fin = true, tail = true }

-- which seeds a family uses
local LEGGED: { [string]: boolean } = { quadruped = true, bird = true, flyer = true, heavy = true }
local ARMED: { [string]: boolean } = { quadruped = true, heavy = true, swimmer = true }
local FINNED: { [string]: boolean } = { quadruped = true, bird = true, flyer = true, heavy = true, swimmer = true }
local TAILED: { [string]: boolean } = { quadruped = true, bird = true, flyer = true, heavy = true, swimmer = true }
-- a tail beats up and down for these plans (flukes), side to side otherwise
local TAIL_PITCH: { [string]: boolean } = { whale = true, seal = true }

local function baseName(name: string): string
	return (string.gsub(name, "%d+$", ""))
end

-- Box helpers -------------------------------------------------------------------------------------

local function axesOf(cf: CFrame): (Vector3, Vector3, Vector3)
	return cf.RightVector, cf.UpVector, -cf.LookVector
end

-- Separating-axis gap between two boxes: > 0 a lower bound of the distance between them, <= 0 they
-- overlap by that depth (the smallest overlap over the 15 axes).
function PetRig.gap(ca: CFrame, sa: Vector3, cb: CFrame, sb: Vector3): number
	local a1, a2, a3 = axesOf(ca)
	local b1, b2, b3 = axesOf(cb)
	local ha, hb = sa / 2, sb / 2
	local d = cb.Position - ca.Position
	local best = -math.huge
	local function test(n: Vector3)
		local len = n.Magnitude
		if len < 1e-6 then
			return
		end
		local u = n / len
		local ra = ha.X * math.abs(a1:Dot(u)) + ha.Y * math.abs(a2:Dot(u)) + ha.Z * math.abs(a3:Dot(u))
		local rb = hb.X * math.abs(b1:Dot(u)) + hb.Y * math.abs(b2:Dot(u)) + hb.Z * math.abs(b3:Dot(u))
		local g = math.abs(d:Dot(u)) - ra - rb
		if g > best then
			best = g
		end
	end
	for _, a in { a1, a2, a3 } do
		test(a)
	end
	for _, b in { b1, b2, b3 } do
		test(b)
	end
	for _, a in { a1, a2, a3 } do
		for _, b in { b1, b2, b3 } do
			test(a:Cross(b))
		end
	end
	return best
end

-- The point of a box nearest to `p`.
function PetRig.closest(cf: CFrame, size: Vector3, p: Vector3): Vector3
	local q = cf:PointToObjectSpace(p)
	local h = size / 2
	return cf:PointToWorldSpace(
		Vector3.new(math.clamp(q.X, -h.X, h.X), math.clamp(q.Y, -h.Y, h.Y), math.clamp(q.Z, -h.Z, h.Z))
	)
end

-- The eight corners of a box.
function PetRig.corners(cf: CFrame, size: Vector3): { Vector3 }
	local h = size / 2
	local out = table.create(8)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(out, cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)))
			end
		end
	end
	return out
end

-- Crossing between two moving boxes ---------------------------------------------------------------------

local SIGNS = {
	Vector3.new(-1, -1, -1),
	Vector3.new(-1, -1, 1),
	Vector3.new(-1, 1, -1),
	Vector3.new(-1, 1, 1),
	Vector3.new(1, -1, -1),
	Vector3.new(1, -1, 1),
	Vector3.new(1, 1, -1),
	Vector3.new(1, 1, 1),
}

-- How deep point `p` lies inside the box (> 0 inside: the distance to its nearest face).
local function depthIn(p: Vector3, cf: CFrame, size: Vector3): number
	local l = cf:PointToObjectSpace(p)
	return math.min(size.X / 2 - math.abs(l.X), size.Y / 2 - math.abs(l.Y), size.Z / 2 - math.abs(l.Z))
end

-- Bit k-1 set for each corner k of box A that lies outside box B (at rest).
function PetRig.outside(ca: CFrame, sa: Vector3, cb: CFrame, sb: Vector3): number
	local mask = 0
	for k, sign in SIGNS do
		if depthIn(ca:PointToWorldSpace(sign * sa / 2), cb, sb) <= 0 then
			mask = bit32.bor(mask, bit32.lshift(1, k - 1))
		end
	end
	return mask
end

-- How far two parts cross into each other now beyond their rest (0 when they do not). `rest` is their
-- rest gap, `maskA` / `maskB` their PetRig.outside masks at rest. Boxes apart at rest: how deep they
-- overlap now. Boxes overlapping at rest (a limb rooted in the body, a wing on the flank): how deep a
-- corner that was outside the other box has gone into it, so the hidden root turning inside the body
-- is free but nothing that showed may sink in.
function PetRig.cross(
	ca: CFrame,
	sa: Vector3,
	cb: CFrame,
	sb: Vector3,
	rest: number,
	maskA: number,
	maskB: number
): number
	if rest > 0 then
		if (ca.Position - cb.Position).Magnitude > (sa.Magnitude + sb.Magnitude) / 2 then
			return 0
		end
		return math.max(0, -PetRig.gap(ca, sa, cb, sb))
	end
	local worst = 0
	for k, sign in SIGNS do
		local bit = bit32.lshift(1, k - 1)
		if bit32.btest(maskA, bit) then
			worst = math.max(worst, depthIn(ca:PointToWorldSpace(sign * sa / 2), cb, sb))
		end
		if bit32.btest(maskB, bit) then
			worst = math.max(worst, depthIn(cb:PointToWorldSpace(sign * sb / 2), ca, sa))
		end
	end
	return worst
end

-- Building -----------------------------------------------------------------------------------------

local function newGroup(rig: Rig, id: string, kind: Kind): number
	table.insert(rig.groups, {
		id = id,
		kind = kind,
		pivot = Vector3.zero,
		side = 0,
		phase = 0,
		rank = 0,
		parent = 0,
		axis = Vector3.xAxis,
		reach = 0,
		length = 0,
		mode = "",
		elev = 0,
		lift = {},
		rise = {},
		lo = 0,
		hi = 0,
		parts = {},
	})
	return #rig.groups
end

-- The point of a group's parts nearest to `p` (its root as seen from `p`).
local function rootOf(rig: Rig, list: { number }, p: Vector3): Vector3
	local best, bestD = p, math.huge
	for _, i in list do
		local part = rig.parts[i]
		local c = PetRig.closest(part.cf, part.size, p)
		local d = (c - p).Magnitude
		if d < bestD then
			best, bestD = c, d
		end
	end
	return best
end

local function centreOf(rig: Rig, list: { number }): Vector3
	local sum, w = Vector3.zero, 0
	for _, i in list do
		local part = rig.parts[i]
		local v = part.size.X * part.size.Y * part.size.Z
		sum += part.cf.Position * v
		w += v
	end
	return if w > 0 then sum / w else Vector3.zero
end

-- min/max of a list of parts' corners along Y and their horizontal extent
local function spanOf(rig: Rig, list: { number }): (number, number, number)
	local lo, hi = math.huge, -math.huge
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, i in list do
		local part = rig.parts[i]
		for _, c in PetRig.corners(part.cf, part.size) do
			lo, hi = math.min(lo, c.Y), math.max(hi, c.Y)
			minX, maxX = math.min(minX, c.X), math.max(maxX, c.X)
			minZ, maxZ = math.min(minZ, c.Z), math.max(maxZ, c.Z)
		end
	end
	return lo, hi, math.max(maxX - minX, maxZ - minZ)
end

-- Union-find over seed parts: `link(i, j)` decides whether two seeds are one piece (only touching
-- ones are asked unless `anyGap`).
local function cluster(
	seeds: { number },
	gaps: { { number } },
	link: (number, number) -> boolean,
	anyGap: boolean?
): { { number } }
	local root: { [number]: number } = {}
	for _, i in seeds do
		root[i] = i
	end
	local function find(i: number): number
		while root[i] ~= i do
			root[i] = root[root[i]]
			i = root[i]
		end
		return i
	end
	for a = 1, #seeds do
		for b = a + 1, #seeds do
			local i, j = seeds[a], seeds[b]
			if (anyGap or gaps[i][j] <= PetRig.TOUCH) and link(i, j) then
				root[find(i)] = find(j)
			end
		end
	end
	local byRoot: { [number]: { number } } = {}
	local out: { { number } } = {}
	for _, i in seeds do
		local r = find(i)
		local list = byRoot[r]
		if not list then
			local fresh: { number } = {}
			byRoot[r] = fresh
			table.insert(out, fresh)
			list = fresh
		end
		table.insert(list :: { number }, i)
	end
	return out
end

export type Options = {
	species: string,
	plan: string,
	family: string,
	pivots: { [string]: Vector3 }?, -- the builder's group pivots (RigWingL, RigWingR) in the same space as the parts
	height: number?, -- the model's height in the parts' units (default: their bounds)
	pause: (() -> ())?, -- called between rows of the pairwise pass (a caller in a coroutine may yield)
}

-- Reads a rig from a built pet's parts (any size: everything is divided by the model's height).
function PetRig.build(parts: { Part }, opts: Options): Rig
	local family = opts.family
	-- normalise to height 1
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in parts do
		for _, c in PetRig.corners(p.cf, p.size) do
			lo, hi = lo:Min(c), hi:Max(c)
		end
	end
	local height = opts.height or (hi.Y - lo.Y)
	if not (height > 1e-6) then
		height = 1
	end
	local u = 1 / height
	local rig: Rig = {
		species = opts.species,
		plan = opts.plan,
		family = family,
		parts = table.create(#parts),
		index = {},
		partGroup = table.create(#parts, 0),
		groups = {},
		byKind = {},
		body = 0,
		bodyPart = 0,
		height = (hi.Y - lo.Y) * u,
		length = (hi.Z - lo.Z) * u,
		width = (hi.X - lo.X) * u,
		mid = 0,
		legReach = 0,
		fitted = false,
		dip = 0,
		sway = 1,
	}
	for i, p in parts do
		rig.parts[i] = {
			name = p.name,
			cf = CFrame.new(p.cf.Position * u) * p.cf.Rotation,
			size = p.size * u,
			rig = p.rig,
			set = p.set,
		}
		rig.index[p.name] = i
		if p.name == "Body" then
			rig.bodyPart = i
		end
	end
	local n = #rig.parts
	local bases = table.create(n, "")
	for i, p in rig.parts do
		bases[i] = baseName(p.name)
	end
	-- pairwise gaps (once per species)
	local gaps: { { number } } = {}
	for i = 1, n do
		gaps[i] = table.create(n, 0)
	end
	local pause = opts.pause
	for i = 1, n do
		if pause then
			pause()
		end
		local a = rig.parts[i]
		for j = i + 1, n do
			local b = rig.parts[j]
			local g = PetRig.gap(a.cf, a.size, b.cf, b.size)
			gaps[i][j] = g
			gaps[j][i] = g
		end
	end
	-- Flying serpents keep the articulated spine while using the flyer hover.
	local snake = family == "snake" or opts.plan == "serpent"
	local bodyCentre = if rig.bodyPart > 0 then rig.parts[rig.bodyPart].cf.Position else Vector3.new(0, 0.5, 0)
	-- left and right of the body's centre line (a prop off to one side moves the model's pivot; a
	-- snake's body is one bend of its curve, so it keeps the pivot's)
	local mid = if snake then 0 else bodyCentre.X
	rig.mid = mid

	-- 1. seeds -------------------------------------------------------------------------------------
	local partGroup = rig.partGroup
	if snake then
		-- every segment is a link of one chain, head end first (the head faces -Z)
		local links = {}
		for i, b in bases do
			if SNAKE_SEED[b] then
				table.insert(links, i)
			end
		end
		table.sort(links, function(a, b)
			return rig.parts[a].cf.Position.Z < rig.parts[b].cf.Position.Z
		end)
		for k, i in links do
			local g = newGroup(rig, `Seg{k}`, "seg")
			partGroup[i] = g
			rig.groups[g].rank = k
			rig.groups[g].pivot = rig.parts[i].cf.Position
			if rig.parts[i].name == "Body" then
				rig.body = g
			end
		end
		if rig.body == 0 and #links > 0 then
			rig.body = partGroup[links[1]]
		end
	end
	if rig.body == 0 then
		rig.body = newGroup(rig, "Body", "body")
		for i, b in bases do
			-- The seal's single comet fans out between both rear flippers. Letting
			-- either paddle carry it also pulls that paddle's hinge to the midline.
			if BODY_SEED[b] or (rig.plan == "seal" and (b == "CometTrail" or b == "CometStar")) then
				partGroup[i] = rig.body
			end
		end
	end
	-- heads (a hydra has three)
	for i, b in bases do
		if b == "Head" and partGroup[i] == 0 then
			partGroup[i] = newGroup(rig, rig.parts[i].name, "head")
		end
	end
	-- Fairy clothes touch the wings and legs. Keep skirts and every
	-- segment of the satchel on the torso. Only marked facets can flap.
	if rig.plan == "heroine" then
		local sleeves: { [number]: number } = {}
		for i, b in bases do
			if b == "Arm" or b == "Hand" or b == "SleeveCuff" then
				local side = if rig.parts[i].cf.Position.X < mid then -1 else 1
				sleeves[side] = sleeves[side] or newGroup(rig, if side < 0 then "ArmL" else "ArmR", "arm")
				partGroup[i] = sleeves[side]
			end
		end
		for i, b in bases do
			if b == "Head" then
				for j, name in bases do
					if
						string.sub(name, 1, 4) == "Hair"
						or string.sub(name, 1, 5) == "Crown"
						or string.sub(name, 1, 3) == "Eye"
						or name == "Bangs"
						or name == "Brow"
						or name == "Beard"
						or name == "BeardTip"
						or name == "Moustache"
						or name == "Nose"
						or name == "Lash"
						or name == "Sclera"
						or name == "Smile"
						or name == "Mouth"
						or name == "Headband"
						or name == "Ruffle"
						or name == "Braid"
						or name == "BraidTie"
						or name == "Ribbon"
					then
						partGroup[j] = partGroup[i]
					elseif partGroup[j] == 0 and not rig.parts[j].rig and not LEG_SEED[name] then
						partGroup[j] = rig.body
					end
				end
				break
			end
		end
	end
	-- the builder's wings
	local wingIds: { [string]: number } = {}
	for i, p in rig.parts do
		local r = p.rig
		if r and partGroup[i] == 0 then
			local g = wingIds[r]
			if not g then
				g = newGroup(rig, r, "wing")
				wingIds[r] = g
			end
			partGroup[i] = g
		end
	end
	-- unmarked wings (the ray's wing fins): one group a side
	if not snake then
		for i, b in bases do
			if b == "Wing" and partGroup[i] == 0 then
				local x = rig.parts[i].cf.Position.X - mid
				if math.abs(x) > PetRig.TOUCH then
					local id = if x < 0 then "WingL" else "WingR"
					local g = wingIds[id]
					if not g then
						g = newGroup(rig, id, "wing")
						wingIds[id] = g
					end
					partGroup[i] = g
				end
			end
		end
	end
	-- legs: touching seeds of different kinds (thigh, shin, foot) are one limb
	if LEGGED[family] then
		local limbs = 0
		local seeds = {}
		for i, b in bases do
			if LEG_SEED[b] and partGroup[i] == 0 then
				table.insert(seeds, i)
			end
		end
		for _, limb in
			cluster(seeds, gaps, function(i: number, j: number): boolean
				return bases[i] ~= bases[j]
			end)
		do
			limbs += 1
			local g = newGroup(rig, `Leg{limbs}`, "leg")
			-- a limb of flat feet only (sitters, owls, penguins) lifts; one with a leg bar swings
			local feetOnly = true
			for _, i in limb do
				partGroup[i] = g
				if bases[i] ~= "Foot" then
					feetOnly = false
				end
			end
			rig.groups[g].mode = if feetOnly then "lift" else "swing"
		end
	end
	if rig.plan == "octopus" then
		-- The mantle pulses above the face. Its underside carries a muscular
		-- crown of eight roots that steer together. Each free tip curls on
		-- its own, taking its sucker with it.
		local mantle = newGroup(rig, "Mantle", "seg")
		local crown = newGroup(rig, "ArmCrown", "seg")
		rig.groups[mantle].rank = 1
		rig.groups[crown].rank = 2
		for _, gi in { mantle, crown } do
			rig.groups[gi].parent = rig.body
			rig.groups[gi].pivot = bodyCentre
		end
		for i, b in bases do
			if b == "BodyCore" then
				partGroup[i] = mantle
			elseif b == "Arm" then
				partGroup[i] = crown
			elseif b == "ArmTip" then
				local gi = newGroup(rig, rig.parts[i].name, "arm")
				rig.groups[gi].parent = crown
				partGroup[i] = gi
			end
		end
	elseif ARMED[family] then
		for i, b in bases do
			if ARM_SEED[b] and partGroup[i] == 0 then
				partGroup[i] = newGroup(rig, rig.parts[i].name, "arm")
			end
		end
	end
	if FINNED[family] then
		local finIds: { [string]: number } = {}
		for i, b in bases do
			if FIN_SEED[b] and partGroup[i] == 0 then
				local x = rig.parts[i].cf.Position.X - mid
				if math.abs(x) > PetRig.TOUCH then
					local id = `{b}{if x < 0 then "L" else "R"}`
					local g = finIds[id]
					if not g then
						g = newGroup(rig, id, "fin")
						finIds[id] = g
					end
					partGroup[i] = g
				end
			end
		end
	end
	if TAILED[family] then
		local seeds = {}
		local bars = false
		for i, b in bases do
			if TAIL_SEED[b] and partGroup[i] == 0 then
				table.insert(seeds, i)
				bars = bars or TAIL_BAR[b] == true
			end
		end
		if bars then
			-- a tail of bars: a fin, plume or flame on it rides on its bar (a fluke stays a link)
			for idx = #seeds, 1, -1 do
				local b = bases[seeds[idx]]
				if not TAIL_BAR[b] and b ~= "Fluke" then
					table.remove(seeds, idx)
				end
			end
		end
		if #seeds > 0 then
			-- each seed's root: its point nearest the body
			local roots: { [number]: Vector3 } = {}
			for _, i in seeds do
				roots[i] = PetRig.closest(rig.parts[i].cf, rig.parts[i].size, bodyCentre)
			end
			-- Fish beat the upper and lower lobes of a forked tail slightly out of phase.
			-- Other flukes, feather fans and flames of one name are one link; the bars of a tail chain
			-- (Kit.chain names them all "Tail") are one link each
			local links = cluster(seeds, gaps, function(i: number, j: number): boolean
				return bases[i] == bases[j]
					and bases[i] ~= "Tail"
					and not (rig.plan == "fish" and bases[i] == "TailFin")
			end, true)
			-- order: the link nearest the body first, then each next the one touching the last
			local function rootDist(link: { number }): number
				local best = math.huge
				for _, i in link do
					best = math.min(best, (roots[i] - bodyCentre).Magnitude)
				end
				return best
			end
			local function linkGap(a: { number }, b: { number }): number
				local best = math.huge
				for _, i in a do
					for _, j in b do
						best = math.min(best, gaps[i][j])
					end
				end
				return best
			end
			-- how deep a link sinks into the body (negative: inside it)
			local function bodyGap(link: { number }): number
				local best = math.huge
				for _, i in link do
					for j = 1, n do
						if partGroup[j] == rig.body then
							best = math.min(best, gaps[i][j])
						end
					end
				end
				return best
			end
			-- a link's root (its seed point nearest the body) and its reach from a point
			local function rootPoint(link: { number }): Vector3
				local best, bestD = bodyCentre, math.huge
				for _, i in link do
					local d = (roots[i] - bodyCentre).Magnitude
					if d < bestD then
						best, bestD = roots[i], d
					end
				end
				return best
			end
			local function reachFrom(link: { number }, p: Vector3): number
				local far = 0
				for _, i in link do
					for _, c in PetRig.corners(rig.parts[i].cf, rig.parts[i].size) do
						far = math.max(far, (c - p).Magnitude)
					end
				end
				return far
			end
			local left = table.clone(links)
			local order: { { number } } = {}
			local parentOf: { [{ number }]: { number } } = {}
			local last: { number }? = nil
			while #left > 0 do
				local pick, pickScore = 1, math.huge
				for idx, link in left do
					local score
					if last and linkGap(last, link) <= 3 * PetRig.TOUCH then
						score = -1 + linkGap(last, link) -- touching the last link wins
					else
						score = rootDist(link)
					end
					if score < pickScore then
						pick, pickScore = idx, score
					end
				end
				local link = table.remove(left, pick) :: { number }
				-- it hangs from the last link it touches, unless it is set into the body itself and starts
				-- where that link starts (within half its reach): then it is a tail of its own beside it
				-- (five tails fanned from one base; owner 2026-12-05: the kitsune's tails swung one from
				-- the next)
				if last and pickScore < 0 and not (rig.plan == "fish" and bases[link[1]] == "TailFin") then
					local base = rootPoint(last)
					local beside = bodyGap(link) < -PetRig.TOUCH
						and (rootPoint(link) - base).Magnitude < 0.5 * reachFrom(last, base)
					if not beside then
						parentOf[link] = last
					end
				end
				table.insert(order, link)
				last = link
			end
			local groupOfLink: { [{ number }]: number } = {}
			for k, link in order do
				local g = newGroup(rig, `Tail{k}`, "tail")
				groupOfLink[link] = g
				local parent = parentOf[link]
				rig.groups[g].parent = if parent then groupOfLink[parent] else 0
				-- rank: the link's place in its own chain (1 on the body)
				rig.groups[g].rank = if parent then rig.groups[groupOfLink[parent]].rank + 1 else 1
				for _, i in link do
					partGroup[i] = g
				end
			end
			-- side-by-side links on one parent (a fan) sway together, each a little behind its left
			-- neighbour; the links further out on a chain keep their root's offset
			local byParent: { [number]: { { number } } } = {}
			for _, link in order do
				local p = rig.groups[groupOfLink[link]].parent
				local list = byParent[p]
				if not list then
					list = {}
					byParent[p] = list
				end
				table.insert(list :: { { number } }, link)
			end
			local fanOf: { [number]: number } = {}
			for _, sibs in byParent do
				if #sibs > 1 then
					table.sort(sibs, function(a: { number }, b: { number }): boolean
						if rig.plan == "fish" then
							return centreOf(rig, a).Y > centreOf(rig, b).Y
						end
						return centreOf(rig, a).X < centreOf(rig, b).X
					end)
					for j, link in sibs do
						fanOf[groupOfLink[link]] = PetRig.TAIL_FAN * (j - (#sibs + 1) / 2)
					end
				end
			end
			for _, link in order do
				local gi = groupOfLink[link]
				local g = rig.groups[gi]
				g.phase = (fanOf[gi] or 0) + (if g.parent > 0 then rig.groups[g.parent].phase else 0)
			end
		end
	end

	-- 2. everything else joins the part it overlaps most (deepest first, ties to the body) -----------
	-- A part of a hand-made form joins only parts its scene put in the same motion group.
	local function sameSet(i: number, j: number): boolean
		local set = rig.parts[i].set
		return set == nil or set == rig.parts[j].set
	end
	local best = table.create(n, math.huge)
	local from = table.create(n, 0)
	local function offer(j: number)
		for i = 1, n do
			if partGroup[i] == 0 and sameSet(i, j) then
				local g = gaps[i][j]
				local cur = from[i]
				if
					g < best[i] - 1e-4
					or (
						math.abs(g - best[i]) <= 1e-4
						and cur > 0
						and partGroup[j] == rig.body
						and partGroup[cur] ~= rig.body
					)
				then
					best[i] = g
					from[i] = j
				end
			end
		end
	end
	for j = 1, n do
		if partGroup[j] ~= 0 then
			offer(j)
		end
	end
	while true do
		local pick, pickGap = 0, math.huge
		for i = 1, n do
			if partGroup[i] == 0 and from[i] > 0 and best[i] < pickGap then
				pick, pickGap = i, best[i]
			end
		end
		if pick == 0 then
			break
		end
		partGroup[pick] = partGroup[from[pick]]
		offer(pick)
	end
	for i = 1, n do
		if partGroup[i] == 0 then
			partGroup[i] = rig.body
		end
	end
	-- face parts on a head they touch, worn parts on the body rather than a limb (each pass can carry
	-- what touches a moved part along: an eye's shine)
	local moved = true
	while moved do
		moved = false
		for i, b in bases do
			local own = rig.groups[partGroup[i]]
			local want: Kind? = nil
			if HEAD_FEATURE[b] and own.kind ~= "head" then
				want = "head"
			elseif BODY_WEAR[b] and LIMB_KIND[own.kind] then
				want = "body"
			end
			if want then
				local pick, pickGap = 0, PetRig.TOUCH
				for j = 1, n do
					local gj = partGroup[j]
					if j ~= i and rig.groups[gj].kind == want and gaps[i][j] <= pickGap and sameSet(i, j) then
						pick, pickGap = gj, gaps[i][j]
					end
				end
				if pick ~= 0 then
					partGroup[i] = pick
					moved = true
				end
			end
		end
	end
	for i, g in partGroup do
		table.insert(rig.groups[g].parts, i)
	end
	-- an arm's own parts (what it holds rides along but does not set its swing)
	local function armOf(list: { number }): { number }
		local own = {}
		for _, i in list do
			if ARM_SEED[bases[i]] or (rig.plan == "octopus" and bases[i] == "ArmTip") then
				table.insert(own, i)
			end
		end
		return if #own > 0 then own else list
	end

	-- 3. pivots, axes, ranks ---------------------------------------------------------------------
	for gi, g in rig.groups do
		local kinds = rig.byKind[g.kind]
		if not kinds then
			kinds = {}
			rig.byKind[g.kind] = kinds
		end
		table.insert(kinds, gi)
		local centre = centreOf(rig, g.parts)
		local cx = centre.X - mid
		g.side = if cx < -PetRig.TOUCH then -1 elseif cx > PetRig.TOUCH then 1 else 0
		if g.kind == "body" then
			g.pivot = Vector3.zero
		elseif g.kind == "head" then
			-- where the head meets the body or neck, a quarter of the way into the head
			local seed = rig.parts[g.parts[1]]
			for _, i in g.parts do
				if bases[i] == "Head" then
					seed = rig.parts[i]
				end
			end
			local toward = if snake and rig.byKind.seg then rig.groups[rig.byKind.seg[1]].pivot else bodyCentre
			local at = PetRig.closest(seed.cf, seed.size, toward)
			g.pivot = at:Lerp(seed.cf.Position, 0.25)
		elseif g.kind == "wing" then
			local given = opts.pivots and opts.pivots[g.id]
			g.pivot = if given then given * u else rootOf(rig, g.parts, Vector3.new(mid, centre.Y, centre.Z))
			g.axis = Vector3.zAxis
		elseif g.kind == "fin" then
			g.pivot = rootOf(rig, g.parts, Vector3.new(mid, centre.Y, centre.Z))
			g.axis = Vector3.zAxis
		elseif g.kind == "leg" or g.kind == "tail" then
			-- tails are chained below
			g.pivot = rootOf(rig, g.parts, bodyCentre)
		elseif g.kind == "arm" then
			-- from the arm itself, not what it holds (an acorn in one paw turned that arm's swing)
			g.pivot = rootOf(rig, armOf(g.parts), bodyCentre)
		end
		if rig.plan == "heroine" and (g.kind == "arm" or g.kind == "leg") then
			-- Shoulder is inset 0.29 along the 0.81 sleeve. Long dresses
			-- expose only a boot, hinged at its top under the hem.
			for _, i in g.parts do
				local part = rig.parts[i]
				if bases[i] == "Arm" then
					g.pivot = part.cf.Position + part.cf.UpVector * (part.size.Y * (0.29 / 0.81))
				elseif bases[i] == "Leg" or (g.mode == "lift" and bases[i] == "Foot") then
					g.pivot = part.cf.Position + part.cf.UpVector * (part.size.Y / 2)
				end
			end
		end
		if g.kind == "wing" or g.kind == "fin" then
			local v = centre - g.pivot
			g.elev = if v.Magnitude > 1e-6 then math.asin(math.clamp(v.Unit.Y, -1, 1)) else 0
			if g.elev < PetRig.FOLDED then
				-- a wing folded on the flank opens from its top edge: turning about a hinge partway down
				-- would swing the part above it in, through the body or head
				local _, top = spanOf(rig, g.parts)
				g.pivot = Vector3.new(g.pivot.X, math.max(g.pivot.Y, top), g.pivot.Z)
			end
		end
		if g.kind == "arm" then
			local v = centreOf(rig, armOf(g.parts)) - g.pivot
			local flat = Vector3.new(v.X, 0, v.Z)
			g.axis = if flat.Magnitude > 1e-3 then flat.Unit:Cross(Vector3.yAxis).Unit else Vector3.xAxis
		end
		local reach = 0
		for _, i in g.parts do
			local part = rig.parts[i]
			for _, c in PetRig.corners(part.cf, part.size) do
				reach = math.max(reach, (c - g.pivot).Magnitude)
			end
		end
		g.reach = reach
	end
	-- tail links hang one from the next
	local tails = rig.byKind.tail
	if tails then
		table.sort(tails, function(a, b)
			return rig.groups[a].rank < rig.groups[b].rank
		end)
		for _, gi in tails do
			local g = rig.groups[gi]
			-- the root: nearest the link it hangs from (the body for the first)
			local anchor = if g.parent > 0 then centreOf(rig, rig.groups[g.parent].parts) else bodyCentre
			g.pivot = rootOf(rig, g.parts, anchor)
			local dir = centreOf(rig, g.parts) - g.pivot
			g.length = dir.Magnitude * 2
			-- a tail wags sideways: a lying link about the vertical (no point changes height, so it
			-- never digs into the floor), a raised or hanging one about its own sideways axis; flukes
			-- beat up and down
			local side = dir:Cross(Vector3.xAxis)
			if TAIL_PITCH[rig.plan] or side.Magnitude < 1e-3 then
				g.axis = Vector3.xAxis
			elseif math.abs(dir.Y) < 0.7 * dir.Magnitude then
				g.axis = Vector3.yAxis
			else
				g.axis = side.Unit
			end
		end
	end
	-- arms swing in turn (phase 0 left, pi right), but two arms holding one thing (it rides on one
	-- and touches the other's paw) swing together so it stays held (owner 2026-12-05: the squirrel's
	-- acorn)
	local arms = rig.byKind.arm
	if arms then
		for _, gi in arms do
			local g = rig.groups[gi]
			g.phase = if g.side > 0 then math.pi else 0
		end
		for _, gi in arms do
			for _, gj in arms do
				if gi ~= gj then
					for _, i in rig.groups[gi].parts do
						if not ARM_SEED[bases[i]] then
							for _, j in armOf(rig.groups[gj].parts) do
								if gaps[i][j] <= PetRig.TOUCH then
									rig.groups[gi].phase = 0
									rig.groups[gj].phase = 0
								end
							end
						end
					end
				end
			end
		end
	end
	-- snake links: centre pivots, head first
	local segs = rig.byKind.seg
	if segs then
		table.sort(segs, function(a, b)
			return rig.groups[a].rank < rig.groups[b].rank
		end)
	end
	-- legs: gait phase (diagonal pairs, tripods), swing or lift, and the lift table
	local legs = rig.byKind.leg
	if legs then
		local left, right = {}, {}
		for _, gi in legs do
			local g = rig.groups[gi]
			table.insert(if g.side < 0 then left else right, gi)
		end
		for sideIdx, list in { left, right } do
			table.sort(list, function(a, b)
				return centreOf(rig, rig.groups[a].parts).Z < centreOf(rig, rig.groups[b].parts).Z
			end)
			for r, gi in list do
				local g = rig.groups[gi]
				g.rank = r - 1
				g.phase = math.pi * ((sideIdx - 1 + r - 1) % 2)
			end
		end
		for _, gi in legs do
			local g = rig.groups[gi]
			local minY, _, flat = spanOf(rig, g.parts)
			g.length = g.pivot.Y - minY
			if g.length <= 0.04 * flat then
				g.mode = "lift" -- no height to swing about
			end
			if g.mode == "swing" then
				rig.legReach = math.max(rig.legReach, g.length)
				-- the rise that keeps the lowest corner on its rest height at each swing angle
				local samples = PetRig.LIFT_SAMPLES
				for s = 1, samples do
					local a = -PetRig.LIFT_RANGE + 2 * PetRig.LIFT_RANGE * (s - 1) / (samples - 1)
					local turn = CFrame.new(g.pivot) * CFrame.Angles(a, 0, 0) * CFrame.new(-g.pivot)
					local low = math.huge
					for _, i in g.parts do
						local part = rig.parts[i]
						for _, c in PetRig.corners(turn * part.cf, part.size) do
							low = math.min(low, c.Y)
						end
					end
					g.lift[s] = math.max(0, minY - low)
					g.rise[s] = math.max(0, low - minY)
				end
			end
		end
	end
	return rig
end

local function sampled(lift: { number }, a: number): number
	local n = #lift
	if n == 0 then
		return 0
	end
	local x = (math.clamp(a, -PetRig.LIFT_RANGE, PetRig.LIFT_RANGE) + PetRig.LIFT_RANGE)
		/ (2 * PetRig.LIFT_RANGE)
		* (n - 1)
	local i = math.floor(x)
	local f = x - i
	local a0 = lift[math.clamp(i + 1, 1, n)]
	local a1 = lift[math.clamp(i + 2, 1, n)]
	return a0 + (a1 - a0) * f
end

-- The rise of a swinging leg at angle `a` (rig units), from its lift table.
function PetRig.liftAt(g: Group, a: number): number
	return sampled(g.lift, a)
end

-- How far a swinging leg's foot is off the floor at angle `a` once lifted (rig units).
function PetRig.riseAt(g: Group, a: number): number
	return sampled(g.rise, a)
end

-- Reading a model ---------------------------------------------------------------------------------------

export type Described = {
	parts: { Part }, -- rest, pivot space, studs at model scale 1
	instances: { BasePart }, -- the same order
	pivots: { [string]: Vector3 }, -- the builder's group pivots (RigWingL, RigWingR) at model scale 1
	height: number, -- studs at model scale 1
	species: string,
	plan: string,
}

PetRig.BUILDER_GROUPS = { "WingL", "WingR" }

-- Reads a PetBuilder model as it stands now (read-only): its parts in child order, each part's CFrame
-- in the model's pivot space and its size, divided by `scale` (the model's Model:GetScale(); 1 when it
-- was never rescaled), so the result is at model scale 1. The pivot is the PrimaryPart's (Body) pivot
-- offset, PetBuilder's contract. nil for a model that is not a built pet.
function PetRig.describe(model: Model, scale: number?): Described?
	local body = model.PrimaryPart
	local species = model:GetAttribute("Species")
	local plan = model:GetAttribute("Plan")
	if not body or type(species) ~= "string" or type(plan) ~= "string" then
		return nil
	end
	local s = if scale and scale > 0 then scale else 1
	local pivot = body.CFrame * body.PivotOffset
	local parts: { Part } = {}
	local instances: { BasePart } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local cf = pivot:ToObjectSpace(child.CFrame)
			local rig = child:GetAttribute("Rig")
			local set = child:GetAttribute("RigSet")
			table.insert(parts, {
				name = child.Name,
				cf = CFrame.new(cf.Position / s) * cf.Rotation,
				size = child.Size / s,
				rig = if type(rig) == "string" then rig else nil,
				set = if type(set) == "string" then set else nil,
			})
			table.insert(instances, child)
		end
	end
	local pivots: { [string]: Vector3 } = {}
	for _, group in PetRig.BUILDER_GROUPS do
		local at = model:GetAttribute("Rig" .. group)
		if typeof(at) == "Vector3" then
			pivots[group] = at
		end
	end
	local h = model:GetAttribute("Height")
	local height = if type(h) == "number" and h > 0 then h else 0
	if height <= 0 then
		local lo, hi = math.huge, -math.huge
		for _, p in parts do
			for _, c in PetRig.corners(p.cf, p.size) do
				lo, hi = math.min(lo, c.Y), math.max(hi, c.Y)
			end
		end
		height = math.max(hi - lo, 1e-3)
	end
	return {
		parts = parts,
		instances = instances,
		pivots = pivots,
		height = height,
		species = species,
		plan = plan,
	}
end

-- Evolution grows selected parts without changing their names. Compare dimensions in
-- rig units so a rescaled copy keeps its cached pivots, but a new form gets its own fit.
-- Sizes are independent of world position, unlike CFrames rounded far from the origin.
function PetRig.fits(rig: Rig, d: Described): boolean
	if rig.species ~= d.species or rig.plan ~= d.plan or #rig.parts ~= #d.parts then
		return false
	end
	local u = 1 / d.height
	for i, p in d.parts do
		local known = rig.parts[i]
		if
			known.name ~= p.name
			or known.rig ~= p.rig
			or known.set ~= p.set
			or (known.size - p.size * u).Magnitude > 1e-4
		then
			return false
		end
	end
	return true
end

-- The groups of one kind (empty when there are none).
function PetRig.of(rig: Rig, kind: Kind): { number }
	return rig.byKind[kind] or {}
end

return PetRig
