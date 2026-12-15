--!strict
-- Pet animation audit (owner 2026-12-05: "check every pet's animation; some have problems, for
-- example the black kitsune's tail"). Runs a species through the real rig and pose code
-- (Logic/PetRig, Logic/PetAnim) in every state the game draws it in, at the client's update rates,
-- and measures what a player would see as broken. Used by tests/PetAnimAudit.spec (thresholds over
-- every species and state) and tools/pet-audit/anim_audit.luau (the full report and the render dump).
-- Pure: reads a built PetBuilder model once, then only numbers (no engine needed; Lune and Studio).
--
-- Per state and rate (every measure in the pet's own height H unless noted):
--   nan      a part's CFrame is not finite
--   flyoff   a part leaves its posed rest (the whole pet's hop, hover and bob taken out) by more than
--            half the pet's size
--   sink     the lowest corner goes under the floor (studs)
--   float    the lowest corner hovers over the lift the family means (hops, hover) on a walker
--   detach   a group's nearest contact with the group it hangs from (body, the link before it) opens
--   tear     a part that sat inside another group at rest comes out of it (a scarf on a leg, a trunk
--            that stays on the body while the head nods); wings and fins open by design and are left out
--   cross    a moving part goes deeper into the body or head core than at rest (PetRig.cross)
--   tangle   two moving groups go into each other deeper than at rest (legs crossing, tails through
--            tails, a tail through a leg)
--   drop     a thing held in two paws (it rides on one arm) comes away from the other paw
--   pierce   a limb bar set into the body or head (an arm, leg, wing, fin or tail whose root end sits
--            inside them) pokes a corner of that root end out of them away from where the limb leaves
--            (out of the side or back while the arm reaches forward): a shoulder standing out of the
--            body (owner 2026-12-05, the squirrel's arms); also measured at rest, a rig check
--   pop      one update's jump of a part is popRatio times each of the two updates before and after
--            it and over popFloor
--   alias    a periodic motion faster than 0.4 x the update rate (strobes at the 10 Hz tier)
-- Per rig (once per species):
--   kinds    a part whose name says what it is (Leg, TailTip, Fin, Ear, Scarf ...) in a group of another
--            kind, or no group
--   pairs    mirrored groups (wings, legs, fins, arms, side-by-side tails) whose ranges or motion
--            differ, or whose parts are not mirrored between them; a moving group with no partner
--   axis     a tail beating up and down that should wag sideways (or a fluke the other way round)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FollowRest = require(Shared:WaitForChild("Logic"):WaitForChild("FollowRest"))
local PetAnim = require(Shared:WaitForChild("Logic"):WaitForChild("PetAnim")) :: any
local PetRig = require(Shared:WaitForChild("Logic"):WaitForChild("PetRig")) :: any
local PetBuilder = require(Shared:WaitForChild("PetBuilder")) :: any

local PetAnimAudit = {}

PetAnimAudit.LIMITS = {
	sink = 0.1, -- studs (ANM-01-AC4)
	float = 0.05,
	detach = 0.04, -- GAME_SPEC §7 Rig: a group stays within 4 % of the height of its parent
	tear = 0.06,
	cross = 0.05, -- GAME_SPEC §7 Rig: at most 5 % of the height deeper than at rest
	tangle = 0.06,
	pierce = 0.02, -- (the fit allows a limb 0.02 into the body: FIT_ALLOW)
	drop = 0.03,
	flyoff = 0.5,
	popRatio = 3,
	popFloor = 0.04,
	alias = 0.4, -- share of the update rate a motion may cycle at
	mirror = 0.2, -- relative difference of mirrored groups' range or motion
	mirrorAbs = 0.03, -- ... ignored below this (radians or share of the height)
	axis = 0.6, -- a wagging tail's vertical over lateral motion (a fluke: lateral over vertical)
}

-- the rates PetAnimController updates at: RenderStepped on a 60 and a 30 FPS client, the 10 Hz tier
PetAnimAudit.RATES = { 60, 30, 10 }
PetAnimAudit.SEED = 0.37

export type Segment = { secs: number, speed: number, mode: string?, react: boolean?, low: boolean? }
export type State = {
	restAge: number?, -- FOL-07 owner inactivity at the first sample
	id: string,
	label: string,
	ctx: string,
	scale: number?,
	from: number, -- seconds before measuring starts (blends settle)
	age: number?, -- seconds the pet has been drawn before the state starts (default AGE by context)
	segments: { Segment },
	main: boolean?, -- in the contact sheets
}

-- Every state the game draws a pet in (PetAnimController contexts and PetAnim modes): followers (idle,
-- walking, running, starting and stopping, the happy reaction after a catch), the reveal card and the
-- Pets detail / Bestiary previews, exhibit pets (on show, the arrival reaction), runners (the chase, a
-- slide or vault, a dig or a re-freeze, the first second out of the ice), Low effects / Reduced Motion
-- and a huge follower at model scale 2.6.
PetAnimAudit.STATES = {
	{
		id = "idle",
		label = "follower idle",
		ctx = "follower",
		from = 0,
		main = true,
		segments = { { secs = 6, speed = 0 } },
	},
	{
		id = "walk",
		label = "follow walk (6 st/s)",
		ctx = "follower",
		from = 1,
		main = true,
		segments = { { secs = 4, speed = 6 } },
	},
	{
		id = "run",
		label = "follow run (16 st/s)",
		ctx = "follower",
		from = 1,
		main = true,
		segments = { { secs = 4, speed = 16 } },
	},
	{
		id = "sprint",
		label = "follow sprint (25 st/s)",
		ctx = "follower",
		from = 1,
		segments = { { secs = 3, speed = 25 } },
	},
	{
		id = "startstop",
		label = "start and stop",
		ctx = "follower",
		from = 0,
		segments = { { secs = 1, speed = 0 }, { secs = 2, speed = 10 }, { secs = 2, speed = 0 } },
	},
	{
		id = "celebrate",
		label = "celebrate (after a catch)",
		ctx = "follower",
		from = 0,
		main = true,
		segments = { { secs = 0.5, speed = 0 }, { secs = 1.5, speed = 0, react = true } },
	},
	{
		id = "celebrateWalk",
		label = "celebrate while walking",
		ctx = "follower",
		from = 0.5,
		segments = { { secs = 1, speed = 6 }, { secs = 1.5, speed = 6, react = true } },
	},
	{
		id = "reveal",
		label = "catch reveal card",
		ctx = "view",
		from = 0,
		segments = { { secs = 0.35, speed = 0 }, { secs = 1.65, speed = 0, react = true } },
	},
	{ id = "view", label = "Pets detail / Bestiary", ctx = "view", from = 0, segments = { { secs = 4, speed = 0 } } },
	{
		id = "show",
		label = "on show (exhibit)",
		ctx = "exhibit",
		from = 0,
		segments = { { secs = 0.35, speed = 0 }, { secs = 5.65, speed = 0, react = true } },
	},
	{
		id = "chase",
		label = "runner chase (14 st/s)",
		ctx = "runner",
		from = 0.5,
		segments = { { secs = 3, speed = 14 } },
	},
	{
		id = "thawFree",
		label = "out of the ice (runner start)",
		ctx = "runner",
		from = 0,
		age = 0,
		segments = { { secs = 1.5, speed = 14 } },
	},
	{
		id = "slide",
		label = "runner slide / vault",
		ctx = "runner",
		from = 0.5,
		segments = { { secs = 1, speed = 14 }, { secs = 1, speed = 14, mode = "slide" }, { secs = 1, speed = 14 } },
	},
	{
		id = "hold",
		label = "runner dig / re-freeze",
		ctx = "runner",
		from = 0.5,
		segments = { { secs = 1, speed = 14 }, { secs = 1.5, speed = 14, mode = "hold" }, { secs = 1, speed = 14 } },
	},
	{
		id = "low",
		label = "Low effects / Reduced Motion",
		ctx = "follower",
		from = 0,
		segments = { { secs = 3, speed = 6, low = true } },
	},
	{
		id = "runHuge",
		label = "huge follower run (x2.6)",
		ctx = "follower",
		scale = 2.6,
		from = 1,
		segments = { { secs = 3, speed = 16 } },
	},
	{
		id = "celebrateHuge",
		label = "huge follower celebrate (x2.6)",
		ctx = "follower",
		scale = 2.6,
		from = 0,
		segments = { { secs = 0.4, speed = 0 }, { secs = 1.4, speed = 0, react = true } },
	},
} :: { State }

-- How long a pet has usually been drawn when a state starts (seconds): a follower or an exhibit pet
-- for minutes, a runner for a chase, a preview just opened. Clocks that run on absolute time show
-- their faults only late (a rate times a large time).
PetAnimAudit.AGE = { follower = 300, exhibit = 300, runner = 20, view = 0 } :: { [string]: number }

PetAnimAudit.STATE = {} :: { [string]: State }
for _, s in PetAnimAudit.STATES do
	PetAnimAudit.STATE[s.id] = s
end

local function baseName(name: string): string
	return (string.gsub(name, "%d+$", ""))
end
PetAnimAudit.baseName = baseName

-- Reading a model ---------------------------------------------------------------------------------------

-- PetRig.describe, or (Lune's offline world DOM answers no PrimaryPart) the same read from the Body
-- part: PetBuilder's contract is PrimaryPart = Body.
local function describe(model: Model): any
	local d = PetRig.describe(model, 1)
	if d then
		return d
	end
	local body = model:FindFirstChild("Body") :: BasePart?
	local species, plan = model:GetAttribute("Species"), model:GetAttribute("Plan")
	if not body or type(species) ~= "string" or type(plan) ~= "string" then
		return nil
	end
	local pivot = body.CFrame * body.PivotOffset
	local parts, instances = {}, {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local rig = child:GetAttribute("Rig")
			local set = child:GetAttribute("RigSet")
			table.insert(parts, {
				name = child.Name,
				cf = pivot:ToObjectSpace(child.CFrame),
				size = child.Size,
				rig = if type(rig) == "string" then rig else nil,
				set = if type(set) == "string" then set else nil,
			})
			table.insert(instances, child)
		end
	end
	local pivots = {}
	for _, group in PetRig.BUILDER_GROUPS do
		local at = model:GetAttribute("Rig" .. group)
		if typeof(at) == "Vector3" then
			pivots[group] = at
		end
	end
	return {
		parts = parts,
		instances = instances,
		pivots = pivots,
		height = model:GetAttribute("Height"),
		species = species,
		plan = plan,
	}
end

export type Pet = {
	sp: any,
	family: string,
	rig: any,
	d: any,
	rest0: { CFrame },
	size0: { Vector3 },
	detached: { boolean },
	height: number, -- studs at scale 1
	size: number, -- the largest extent (studs at scale 1)
}

-- Builds a species (normal variant, scale 1) and its rig as PetAnimController does (rig units do not
-- depend on the scale). `rigOf(parts, opts)`: the rig builder (PetRig.build; a spec passes an old one
-- for a regression check).
function PetAnimAudit.pet(sp: any, rigOf: ((any, any) -> any)?, stars: number?): Pet
	local model = PetBuilder.build(sp.id, "normal", { stars = stars })
	local d = describe(model)
	assert(d, `{sp.id}: not a pet model`)
	local family = PetAnim.familyOf(sp)
	local opts = { species = sp.id, plan = sp.plan, family = family, pivots = d.pivots, height = d.height }
	local rig = if rigOf then rigOf(d.parts, opts) else PetRig.build(d.parts, opts)
	PetAnim.fit(rig)
	local rest0, size0, detached = {}, {}, {}
	for i, p in d.parts do
		rest0[i] = p.cf
		size0[i] = p.size
		detached[i] = d.instances[i]:GetAttribute(PetBuilder.DETACHED) == true
	end
	local w, l = model:GetAttribute("Width") :: number, model:GetAttribute("Length") :: number
	return {
		sp = sp,
		family = family,
		rig = rig,
		d = d,
		rest0 = rest0,
		size0 = size0,
		detached = detached,
		height = d.height,
		size = math.max(d.height, w, l),
	}
end

-- Box maths on numbers (Lune's CFrame is host userdata: one GetComponents per part and frame) ------------

-- frame buffers: position (3 per part), rotation columns (9: right, up, back), half size (3)
type Frame = { P: { number }, R: { number }, H: { number } }

local function newFrame(n: number): Frame
	return { P = table.create(3 * n, 0), R = table.create(9 * n, 0), H = table.create(3 * n, 0) }
end

local function load(f: Frame, i: number, cf: CFrame, size: Vector3)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local p, r, h = 3 * (i - 1), 9 * (i - 1), 3 * (i - 1)
	f.P[p + 1], f.P[p + 2], f.P[p + 3] = x, y, z
	-- columns: right (r00, r10, r20), up (r01, r11, r21), back (r02, r12, r22)
	f.R[r + 1], f.R[r + 2], f.R[r + 3] = r00, r10, r20
	f.R[r + 4], f.R[r + 5], f.R[r + 6] = r01, r11, r21
	f.R[r + 7], f.R[r + 8], f.R[r + 9] = r02, r12, r22
	f.H[h + 1], f.H[h + 2], f.H[h + 3] = size.X / 2, size.Y / 2, size.Z / 2
end

local function finite(f: Frame, i: number): boolean
	local p, r = 3 * (i - 1), 9 * (i - 1)
	for k = 1, 3 do
		local v = f.P[p + k]
		if v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	for k = 1, 9 do
		local v = f.R[r + k]
		if v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	return true
end

local function bottom(f: Frame, i: number): number
	local p, r, h = 3 * (i - 1), 9 * (i - 1), 3 * (i - 1)
	local R = f.R
	return f.P[p + 2]
		- (math.abs(R[r + 2]) * f.H[h + 1] + math.abs(R[r + 5]) * f.H[h + 2] + math.abs(R[r + 8]) * f.H[h + 3])
end

local function radius(f: Frame, i: number): number
	local h = 3 * (i - 1)
	local H = f.H
	return math.sqrt(H[h + 1] ^ 2 + H[h + 2] ^ 2 + H[h + 3] ^ 2)
end

-- the corner (+, +, +) of a box
local function corner(f: Frame, i: number): (number, number, number)
	local p, r, h = 3 * (i - 1), 9 * (i - 1), 3 * (i - 1)
	local R, H, P = f.R, f.H, f.P
	local hx, hy, hz = H[h + 1], H[h + 2], H[h + 3]
	return P[p + 1] + R[r + 1] * hx + R[r + 4] * hy + R[r + 7] * hz,
		P[p + 2] + R[r + 2] * hx + R[r + 5] * hy + R[r + 8] * hz,
		P[p + 3] + R[r + 3] * hx + R[r + 6] * hy + R[r + 9] * hz
end

-- Separating-axis gap between boxes a and b of frame f (PetRig.gap on numbers).
local function gap(f: Frame, a: number, b: number): number
	local P, R, H = f.P, f.R, f.H
	local pa, pb, ra, rb, ha, hb = 3 * (a - 1), 3 * (b - 1), 9 * (a - 1), 9 * (b - 1), 3 * (a - 1), 3 * (b - 1)
	local dx, dy, dz = P[pb + 1] - P[pa + 1], P[pb + 2] - P[pa + 2], P[pb + 3] - P[pa + 3]
	local ax1, ay1, az1 = R[ra + 1], R[ra + 2], R[ra + 3]
	local ax2, ay2, az2 = R[ra + 4], R[ra + 5], R[ra + 6]
	local ax3, ay3, az3 = R[ra + 7], R[ra + 8], R[ra + 9]
	local bx1, by1, bz1 = R[rb + 1], R[rb + 2], R[rb + 3]
	local bx2, by2, bz2 = R[rb + 4], R[rb + 5], R[rb + 6]
	local bx3, by3, bz3 = R[rb + 7], R[rb + 8], R[rb + 9]
	local hax, hay, haz = H[ha + 1], H[ha + 2], H[ha + 3]
	local hbx, hby, hbz = H[hb + 1], H[hb + 2], H[hb + 3]
	local best = -math.huge
	local function test(ux: number, uy: number, uz: number)
		local len = math.sqrt(ux * ux + uy * uy + uz * uz)
		if len < 1e-6 then
			return
		end
		ux, uy, uz = ux / len, uy / len, uz / len
		local rA = hax * math.abs(ax1 * ux + ay1 * uy + az1 * uz)
			+ hay * math.abs(ax2 * ux + ay2 * uy + az2 * uz)
			+ haz * math.abs(ax3 * ux + ay3 * uy + az3 * uz)
		local rB = hbx * math.abs(bx1 * ux + by1 * uy + bz1 * uz)
			+ hby * math.abs(bx2 * ux + by2 * uy + bz2 * uz)
			+ hbz * math.abs(bx3 * ux + by3 * uy + bz3 * uz)
		local g = math.abs(dx * ux + dy * uy + dz * uz) - rA - rB
		if g > best then
			best = g
		end
	end
	test(ax1, ay1, az1)
	test(ax2, ay2, az2)
	test(ax3, ay3, az3)
	test(bx1, by1, bz1)
	test(bx2, by2, bz2)
	test(bx3, by3, bz3)
	local A = { ax1, ay1, az1, ax2, ay2, az2, ax3, ay3, az3 }
	local B = { bx1, by1, bz1, bx2, by2, bz2, bx3, by3, bz3 }
	for i = 0, 2 do
		local x1, y1, z1 = A[3 * i + 1], A[3 * i + 2], A[3 * i + 3]
		for j = 0, 2 do
			local x2, y2, z2 = B[3 * j + 1], B[3 * j + 2], B[3 * j + 3]
			test(y1 * z2 - z1 * y2, z1 * x2 - x1 * z2, x1 * y2 - y1 * x2)
		end
	end
	return best
end
PetAnimAudit.gap = gap
PetAnimAudit.newFrame = newFrame
PetAnimAudit.load = load

-- how deep a point lies inside box b (> 0 inside)
local function depthIn(f: Frame, x: number, y: number, z: number, b: number): number
	local P, R, H = f.P, f.R, f.H
	local p, r, h = 3 * (b - 1), 9 * (b - 1), 3 * (b - 1)
	local dx, dy, dz = x - P[p + 1], y - P[p + 2], z - P[p + 3]
	local lx = dx * R[r + 1] + dy * R[r + 2] + dz * R[r + 3]
	local ly = dx * R[r + 4] + dy * R[r + 5] + dz * R[r + 6]
	local lz = dx * R[r + 7] + dy * R[r + 8] + dz * R[r + 9]
	return math.min(H[h + 1] - math.abs(lx), H[h + 2] - math.abs(ly), H[h + 3] - math.abs(lz))
end

local SIGNS = {
	{ -1, -1, -1 },
	{ -1, -1, 1 },
	{ -1, 1, -1 },
	{ -1, 1, 1 },
	{ 1, -1, -1 },
	{ 1, -1, 1 },
	{ 1, 1, -1 },
	{ 1, 1, 1 },
}

-- the deepest corner of box a (only those in `mask`, PetRig.outside order) inside box b
local function cornersIn(f: Frame, a: number, mask: number, b: number): number
	local P, R, H = f.P, f.R, f.H
	local p, r, h = 3 * (a - 1), 9 * (a - 1), 3 * (a - 1)
	local worst = 0
	for k, s in SIGNS do
		if bit32.btest(mask, bit32.lshift(1, k - 1)) then
			local hx, hy, hz = s[1] * H[h + 1], s[2] * H[h + 2], s[3] * H[h + 3]
			local x = P[p + 1] + R[r + 1] * hx + R[r + 4] * hy + R[r + 7] * hz
			local y = P[p + 2] + R[r + 2] * hx + R[r + 5] * hy + R[r + 8] * hz
			local z = P[p + 3] + R[r + 3] * hx + R[r + 6] * hy + R[r + 9] * hz
			local d = depthIn(f, x, y, z, b)
			if d > worst then
				worst = d
			end
		end
	end
	return worst
end

-- PetRig.cross on numbers: how far two parts cross into each other beyond their rest
local function cross(f: Frame, a: number, b: number, rest: number, maskA: number, maskB: number): number
	if rest > 0 then
		local pa, pb = 3 * (a - 1), 3 * (b - 1)
		local P = f.P
		local d = math.sqrt((P[pa + 1] - P[pb + 1]) ^ 2 + (P[pa + 2] - P[pb + 2]) ^ 2 + (P[pa + 3] - P[pb + 3]) ^ 2)
		if d > radius(f, a) + radius(f, b) then
			return 0
		end
		return math.max(0, -gap(f, a, b))
	end
	return math.max(cornersIn(f, a, maskA, b), cornersIn(f, b, maskB, a))
end
PetAnimAudit.cross = cross

-- Rig checks (once per species) --------------------------------------------------------------------------

local MOVER: { [string]: boolean } = { leg = true, arm = true, wing = true, fin = true, tail = true }

-- What a part's name says it is. Names not listed carry no claim (spots, stripes, eyes on a body ...).
local LIMB: { [string]: string } = {
	Leg = "leg",
	Foot = "leg",
	Thigh = "leg",
	Shin = "leg",
	Paw = "leg",
	Arm = "arm",
	ArmTip = "arm",
	Tentacle = "arm",
	Sucker = "arm",
	Pincer = "arm",
	Wing = "wing",
	WingArm = "wing",
	WingClaw = "wing",
	WingFinger = "wing",
	WingSkin = "wing",
	WingCovert = "wing",
	WingFeather = "wing",
	WingTip = "wing",
	WingLow = "wing",
	WingLowTip = "wing",
	Fin = "fin",
	Flipper = "fin",
	RearFlipper = "fin",
	Tail = "tail",
	TailTip = "tail",
	TailStalk = "tail",
	TailFin = "tail",
	Fluke = "tail",
	TailFeather = "tail",
	TailFeathers = "tail",
	TailPlume = "tail",
	TailFlame = "tail",
	TailCore = "tail",
	TailStripe = "tail",
	TailTuft = "tail",
	TailCrystal = "tail",
}
-- head features: they ride on a head when the pet has one
local HEAD_PART: { [string]: boolean } = {
	Head = true,
	HeadCore = true,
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
	Beak = true,
	BeakLow = true,
	Bill = true,
	BillLow = true,
	Horn = true,
	HornTip = true,
	Antler = true,
	AntlerTine = true,
	Antenna = true,
	AntennaTip = true,
	Tusk = true,
	TuskTip = true,
	Whisker = true,
	Tooth = true,
	Fang = true,
	Brow = true,
	Mouth = true,
}
-- worn on the neck or the body: never on a limb
local BODY_WEAR: { [string]: boolean } = {
	Scarf = true,
	ScarfEnd = true,
	ScarfStripe = true,
	Collar = true,
	CollarCore = true,
	Saddle = true,
	Bell = true,
	Bib = true,
}
-- the kinds each family animates (PetRig's seeds); a limb of another kind rides still on its body
local ANIMATES: { [string]: { [string]: boolean } } = {
	quadruped = { leg = true, arm = true, fin = true, tail = true, wing = true },
	heavy = { leg = true, arm = true, fin = true, tail = true, wing = true },
	bird = { leg = true, fin = true, tail = true, wing = true },
	flyer = { leg = true, fin = true, tail = true, wing = true },
	swimmer = { arm = true, fin = true, tail = true, wing = true },
	snake = { wing = true },
	slime = {},
}

export type KindIssue = { part: string, kind: string, want: string, why: string }

-- Parts whose name puts them in another kind of group than the rig gave them.
function PetAnimAudit.kinds(pet: Pet): { KindIssue }
	local rig = pet.rig
	local out: { KindIssue } = {}
	local headParts: { number } = {}
	for _, gi in PetRig.of(rig, "head") do
		for _, j in rig.groups[gi].parts do
			table.insert(headParts, j)
		end
	end
	local function touchesHead(i: number): boolean
		local p = rig.parts[i]
		for _, j in headParts do
			local q = rig.parts[j]
			if j ~= i and PetRig.gap(p.cf, p.size, q.cf, q.size) <= 0.02 then
				return true
			end
		end
		return false
	end
	local animates = ANIMATES[rig.family] or {}
	for i, p in rig.parts do
		local g = rig.groups[rig.partGroup[i]]
		if not g then
			table.insert(out, { part = p.name, kind = "none", want = "a group", why = "no group" } :: KindIssue)
			continue
		end
		local b = baseName(p.name)
		local kind = g.kind
		local want: string? = LIMB[b]
		if
			(rig.plan == "serpent" and (b == "Body" or b == "Seg" or b == "TailTip" or b == "Tail"))
			or (rig.plan == "octopus" and (b == "Arm" or b == "BodyCore"))
		then
			want = "seg"
		elseif (want == "fin" or want == "wing") and math.abs(p.cf.Position.X - (rig.mid or 0)) <= 0.02 then
			want = nil -- a fin on the centre line (a dorsal fin) rides the body
		end
		if want and want ~= "seg" and not animates[want] and not (rig.plan == "heroine" and want == "arm") then
			-- the family does not move that kind: it rides on the body (or a segment) as it sits
			if MOVER[kind] then
				table.insert(
					out,
					{ part = p.name, kind = kind, want = "body", why = "a still limb in a moving group" } :: KindIssue
				)
			end
		elseif want and kind ~= want then
			table.insert(
				out,
				{ part = p.name, kind = kind, want = want, why = "limb in another kind of group" } :: KindIssue
			)
		elseif not want and HEAD_PART[b] and kind ~= "head" and touchesHead(i) then
			table.insert(
				out,
				{ part = p.name, kind = kind, want = "head", why = "a head feature off the head" } :: KindIssue
			)
		elseif not want and BODY_WEAR[b] and MOVER[kind] then
			table.insert(
				out,
				{ part = p.name, kind = kind, want = "body", why = "worn on the body, moved by a limb" } :: KindIssue
			)
		end
	end
	return out
end

local function centreOf(rig: any, list: { number }): Vector3
	local sum, w = Vector3.zero, 0
	for _, i in list do
		local part = rig.parts[i]
		local v = part.size.X * part.size.Y * part.size.Z
		sum += part.cf.Position * v
		w += v
	end
	return if w > 0 then sum / w else Vector3.zero
end

-- The group each group hangs from: a tail link from its parent link (the body for a root link), a
-- snake segment from the one before (the head from the first), everything else from the body.
function PetAnimAudit.parentOf(rig: any, gi: number): number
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

export type Mirror = { a: number, b: number } -- group indices, a on the left

-- `v` mirrored across the body's centre line (PetRig: rig.mid)
local function mirrorV(rig: any, v: Vector3): Vector3
	return Vector3.new(2 * (rig.mid or 0) - v.X, v.Y, v.Z)
end

-- the parts that make a limb or a face (what it holds or wears is left out)
local function ownParts(rig: any, list: { number }): { number }
	local out = {}
	for _, i in list do
		local b = baseName(rig.parts[i].name)
		if (LIMB[b] or HEAD_PART[b]) and b ~= "EyeShine" then -- (a shine sits the same way on both eyes)
			table.insert(out, i)
		end
	end
	return out
end

-- Mirrored pairs of moving groups (side -1 and +1, the same kind, centres mirrored within 6 % of the
-- height) and the moving side groups without one.
function PetAnimAudit.mirrors(pet: Pet): ({ Mirror }, { number })
	local rig = pet.rig
	local pairs_: { Mirror } = {}
	local lone: { number } = {}
	local centres: { Vector3 } = {}
	for gi, g in rig.groups do
		centres[gi] = centreOf(rig, g.parts)
	end
	local used: { [number]: boolean } = {}
	for gi, g in rig.groups do
		if (MOVER[g.kind] or g.kind == "head") and g.side < 0 then
			local best, bestD = 0, 0.06
			for gj, h in rig.groups do
				if h.kind == g.kind and h.side > 0 and not used[gj] then
					local d = (mirrorV(rig, centres[gi]) - centres[gj]).Magnitude
					if d < bestD then
						best, bestD = gj, d
					end
				end
			end
			if best > 0 then
				used[best] = true
				used[gi] = true
				table.insert(pairs_, { a = gi, b = best })
			end
		end
	end
	for gi, g in rig.groups do
		if MOVER[g.kind] and g.side ~= 0 and not used[gi] then
			table.insert(lone, gi)
		end
	end
	return pairs_, lone
end

export type PairIssue = { what: string, a: string, b: string, value: number }

-- Rig-level symmetry of the mirrored pairs: pivots mirrored, ranges equal, every part of one side
-- mirrored by a part of the other; moving side groups (not tails: a tail may lie to one side on
-- purpose, PetSymmetry "tail_side") with no partner.
function PetAnimAudit.pairIssues(pet: Pet): { PairIssue }
	local rig = pet.rig
	local L = PetAnimAudit.LIMITS
	local out: { PairIssue } = {}
	local pairs_, lone = PetAnimAudit.mirrors(pet)
	for _, m in pairs_ do
		local g, h = rig.groups[m.a], rig.groups[m.b]
		local dp = (mirrorV(rig, g.pivot) - h.pivot).Magnitude
		if dp > 0.03 then
			table.insert(out, { what = "pivots not mirrored", a = g.id, b = h.id, value = dp })
		end
		for _, key in { "hi", "lo" } do
			local x, y = math.abs((g :: any)[key]), math.abs((h :: any)[key])
			local diff = math.abs(x - y)
			if diff > L.mirrorAbs and diff > L.mirror * math.max(x, y) then
				table.insert(out, { what = `range {key} differs`, a = g.id, b = h.id, value = diff })
			end
		end
		local mine, theirs = ownParts(rig, g.parts), ownParts(rig, h.parts)
		if #mine ~= #theirs then
			table.insert(out, { what = "part counts differ", a = g.id, b = h.id, value = #mine - #theirs })
		else
			for _, i in mine do
				local p = rig.parts[i]
				local want = mirrorV(rig, p.cf.Position)
				local found = false
				for _, j in theirs do
					local q = rig.parts[j]
					if (q.cf.Position - want).Magnitude < 0.02 and (q.size - p.size).Magnitude < 0.02 then
						found = true
						break
					end
				end
				if not found then
					table.insert(out, { what = `part {p.name} not mirrored`, a = g.id, b = h.id, value = 0 })
				end
			end
		end
	end
	for _, gi in lone do
		local g = rig.groups[gi]
		if g.kind ~= "tail" then
			table.insert(out, { what = "no mirrored partner", a = g.id, b = "", value = 0 })
		end
	end
	-- mirrored parts in groups that are not each other's mirror (the left ear on the head, the right
	-- one on a horn)
	local partner: { [number]: number } = {}
	for _, m in pairs_ do
		partner[m.a] = m.b
		partner[m.b] = m.a
	end
	for i, p in rig.parts do
		local x = p.cf.Position.X - (rig.mid or 0)
		if x < -0.02 then
			local want = mirrorV(rig, p.cf.Position)
			local b = baseName(p.name)
			for j, q in rig.parts do
				if
					j ~= i
					and baseName(q.name) == b
					and (q.cf.Position - want).Magnitude < 0.02
					and (q.size - p.size).Magnitude < 0.02
				then
					local gi, gj = rig.partGroup[i], rig.partGroup[j]
					local g = rig.groups[gi]
					local ok = gi == gj or partner[gi] == gj
					if not ok and g.kind == "tail" and rig.groups[gj].kind == "tail" then
						ok = true -- side-by-side tails of a fan: checked by their motion
					end
					if not ok then
						table.insert(out, {
							what = `{p.name}/{q.name} mirrored parts in unmirrored groups`,
							a = g.id,
							b = rig.groups[gj].id,
							value = 0,
						})
					end
					break
				end
			end
		end
	end
	return out
end

-- Pairs to watch (once per species and scale) ---------------------------------------------------------

type Pair = { a: number, b: number, rest: number, ma: number, mb: number }
type Prep = {
	pet: Pet,
	n: number,
	H: number, -- studs at the state's scale
	S: number,
	groupOf: { number },
	kindOf: { string },
	parentOf: { number },
	detachSets: { { g: number, pairs: { Pair }, rest: number } },
	tears: { { part: number, group: number, pairs: { Pair } } },
	crossPairs: { Pair },
	tanglePairs: { Pair },
	roots: { Root },
	holds: { Pair }, -- a held part (a) and the other paw it touches at rest (b)
	restFrame: Frame,
}

-- a limb's root end set into its host (the body and head masses): the end's four corners in the part's
-- own frame
-- `out`: the part's own axis from that end towards the far end
type Root = { part: number, corners: { Vector3 }, out: Vector3, host: { number } }

-- how far a point lies outside box b (0 inside), and the way out (world, not unit) from its nearest
-- point of the box
local function outsideOf(
	f: Frame,
	x: number,
	y: number,
	z: number,
	b: number,
	inset: number?
): (number, number, number, number)
	local P, R, H = f.P, f.R, f.H
	local k = inset or 0
	local p, r, h = 3 * (b - 1), 9 * (b - 1), 3 * (b - 1)
	local dx, dy, dz = x - P[p + 1], y - P[p + 2], z - P[p + 3]
	local ux, uy, uz =
		dx * R[r + 1] + dy * R[r + 2] + dz * R[r + 3],
		dx * R[r + 4] + dy * R[r + 5] + dz * R[r + 6],
		dx * R[r + 7] + dy * R[r + 8] + dz * R[r + 9]
	local lx = math.sign(ux) * math.max(0, math.abs(ux) - math.max(0, H[h + 1] - k))
	local ly = math.sign(uy) * math.max(0, math.abs(uy) - math.max(0, H[h + 2] - k))
	local lz = math.sign(uz) * math.max(0, math.abs(uz) - math.max(0, H[h + 3] - k))
	local wx = R[r + 1] * lx + R[r + 4] * ly + R[r + 7] * lz
	local wy = R[r + 2] * lx + R[r + 5] * ly + R[r + 8] * lz
	local wz = R[r + 3] * lx + R[r + 6] * ly + R[r + 9] * lz
	return math.sqrt(lx * lx + ly * ly + lz * lz), wx, wy, wz
end

-- A wedge has a ridge at -Z and +Y. Its box's two +Y/-Z corners are empty.
-- Use the same vertices to choose the embedded end and measure protrusion.
function PetAnimAudit.rootFace(half: { number }, long: number, sign: number, wedge: boolean): ({ Vector3 }, Vector3)
	local corners: { Vector3 } = {}
	local center = Vector3.zero
	local a, b = (long % 3) + 1, ((long + 1) % 3) + 1
	for _, sa in { -1, 1 } do
		for _, sb in { -1, 1 } do
			local c = { 0, 0, 0 }
			c[long], c[a], c[b] = sign * half[long], sa * half[a], sb * half[b]
			if not (wedge and c[2] > 0 and c[3] < 0) then
				local vertex = Vector3.new(c[1], c[2], c[3])
				table.insert(corners, vertex)
				center += vertex
			end
		end
	end
	return corners, center / #corners
end

-- how far the root end of a limb pokes out of its host in frame f away from where the limb leaves it
-- (studs): a corner out through a face the limb does not lean out of
local SIDEWAYS = 0.3 -- cosine: a way out further than this from the limb's own direction counts
local ROOT_DEPTH = 0.005 -- rig units a bar's root end must be set into the body or head
local function pierceOf(f: Frame, root: Root, inset: number?, resize: Vector3?): number
	local P, R = f.P, f.R
	local i = root.part
	local p, r = 3 * (i - 1), 9 * (i - 1)
	local o = root.out
	local ox = R[r + 1] * o.X + R[r + 4] * o.Y + R[r + 7] * o.Z
	local oy = R[r + 2] * o.X + R[r + 5] * o.Y + R[r + 8] * o.Z
	local oz = R[r + 3] * o.X + R[r + 6] * o.Y + R[r + 9] * o.Z
	local worst = 0
	-- Root corners are stored in the limb's unposed local space. Crouching
	-- changes the actual half extents, so test the same corner on the posed part.
	for _, restCorner in root.corners do
		local c = if resize then restCorner * resize else restCorner
		local x = P[p + 1] + R[r + 1] * c.X + R[r + 4] * c.Y + R[r + 7] * c.Z
		local y = P[p + 2] + R[r + 2] * c.X + R[r + 5] * c.Y + R[r + 8] * c.Z
		local z = P[p + 3] + R[r + 3] * c.X + R[r + 6] * c.Y + R[r + 9] * c.Z
		local out, wx, wy, wz = math.huge, 0, 0, 0
		for _, b in root.host do
			local d, ax, ay, az = outsideOf(f, x, y, z, b, inset)
			if d < out then
				out, wx, wy, wz = d, ax, ay, az
			end
			if out <= 0 then
				break
			end
		end
		if out > worst and (wx * ox + wy * oy + wz * oz) < SIDEWAYS * out then
			worst = out
		end
	end
	return worst
end

local TOUCH = 0.01 -- share of the height: boxes this close touch
local INSIDE = -0.02 -- ... this deep inside each other: a part sits in another
local SLACK = 0.6 -- pairs further apart at rest than this share of the height never meet

-- whether group a hangs from group b (directly or further up)
local function hangsFrom(parent: { number }, a: number, b: number): boolean
	local up = parent[a]
	local guard = 0
	while up and up > 0 and guard < 64 do
		if up == b then
			return true
		end
		up = parent[up]
		guard += 1
	end
	return false
end

local function prep(pet: Pet, scale: number): Prep
	local rig = pet.rig
	local n = #rig.parts
	local H = pet.height * scale
	local f = newFrame(n)
	for i = 1, n do
		local cf = pet.rest0[i]
		load(f, i, CFrame.new(cf.Position * scale) * cf.Rotation, pet.size0[i] * scale)
	end
	local groupOf, kindOf, parent = {}, {}, {}
	for i = 1, n do
		groupOf[i] = rig.partGroup[i]
		local g = rig.groups[groupOf[i]]
		-- Keep testing the crown roots against both pieces of the mantle.
		kindOf[i] = if g.id == "ArmCrown" then "arm" elseif g.id == "Mantle" then "body" else g.kind
	end
	for gi = 1, #rig.groups do
		parent[gi] = PetAnimAudit.parentOf(rig, gi)
	end
	local core: { [number]: boolean } = {}
	for i, p in rig.parts do
		core[i] = PetAnim.CORE[baseName(p.name)] == true
	end
	local detachBy: { [number]: { Pair } } = {}
	local tearBy: { [string]: { part: number, group: number, pairs: { Pair } } } = {}
	local tears: { { part: number, group: number, pairs: { Pair } } } = {}
	local crossPairs: { Pair }, tanglePairs: { Pair } = {}, {}
	local squash = PetAnim.FAMILIES and (pet.family == "slime")
	for i = 1, n do
		for j = 1, n do
			if j ~= i and groupOf[i] ~= groupOf[j] and not pet.detached[i] and not pet.detached[j] then
				local gi, gj = groupOf[i], groupOf[j]
				local ki, kj = kindOf[i], kindOf[j]
				local g = if j > i then gap(f, i, j) else nil
				-- ordered pass: i in the child group
				if parent[gi] == gj then
					local gg = g or gap(f, i, j)
					if gg <= TOUCH * H then
						local list = detachBy[gi]
						if not list then
							list = {}
							detachBy[gi] = list
						end
						table.insert(list, { a = i, b = j, rest = gg, ma = 0, mb = 0 })
					end
				end
				-- a part sitting inside another group (not a wing or fin: they open off the flank)
				if ki ~= "wing" and ki ~= "fin" and kj ~= "wing" and kj ~= "fin" and not squash then
					local gg = g or gap(f, i, j)
					if gg <= INSIDE * H then
						local key = `{i}:{gj}`
						local t = tearBy[key]
						if not t then
							local fresh = { part = i, group = gj, pairs = {} :: { Pair } }
							tearBy[key] = fresh
							table.insert(tears, fresh)
							t = fresh
						end
						table.insert((t :: any).pairs, { a = i, b = j, rest = gg, ma = 0, mb = 0 })
					end
				end
				if j > i and not squash then
					local gg = g :: number
					if gg <= SLACK * H then
						local fa = PetRig.outside(
							CFrame.new(f.P[3 * i - 2], f.P[3 * i - 1], f.P[3 * i]) * pet.rest0[i].Rotation,
							pet.size0[i] * scale,
							CFrame.new(f.P[3 * j - 2], f.P[3 * j - 1], f.P[3 * j]) * pet.rest0[j].Rotation,
							pet.size0[j] * scale
						)
						local fb = PetRig.outside(
							CFrame.new(f.P[3 * j - 2], f.P[3 * j - 1], f.P[3 * j]) * pet.rest0[j].Rotation,
							pet.size0[j] * scale,
							CFrame.new(f.P[3 * i - 2], f.P[3 * i - 1], f.P[3 * i]) * pet.rest0[i].Rotation,
							pet.size0[i] * scale
						)
						local mi, mj = MOVER[ki] or ki == "head", MOVER[kj] or kj == "head"
						if
							(MOVER[ki] and core[j])
							or (MOVER[kj] and core[i])
							or (ki == "head" and core[j] and kj ~= "head")
							or (kj == "head" and core[i] and ki ~= "head")
						then
							table.insert(crossPairs, { a = i, b = j, rest = gg, ma = fa, mb = fb })
						elseif
							mi
							and mj
							and not hangsFrom(parent, gi, gj)
							and not hangsFrom(parent, gj, gi)
							and not (ki == "head" and kj == "head")
						then
							table.insert(tanglePairs, { a = i, b = j, rest = gg, ma = fa, mb = fb })
						end
					end
				end
			end
		end
	end
	-- limb bars set into the body or head: their root end (the end of the long axis deeper in) and
	-- the masses it sits in
	local host: { number } = {}
	for i = 1, n do
		if (kindOf[i] == "body" or kindOf[i] == "head") and core[i] then
			table.insert(host, i)
		end
	end
	local roots: { Root } = {}
	for i = 1, n do
		local g = rig.groups[groupOf[i]]
		if MOVER[kindOf[i]] and g.mode ~= "lift" and not pet.detached[i] and #host > 0 then
			local h = 3 * (i - 1)
			local half = { f.H[h + 1], f.H[h + 2], f.H[h + 3] }
			local long, second = 1, 0
			for k = 2, 3 do
				if half[k] > half[long] then
					long = k
				end
			end
			for k = 1, 3 do
				if k ~= long then
					second = math.max(second, half[k])
				end
			end
			if half[long] >= 1.25 * second then
				-- the end deeper in the host, at least ROOT_DEPTH inside it (an end on its surface is a flap
				-- lying on it: float noise must not decide)
				local best, bestOut = 0, math.huge
				local part = pet.d.instances[i]
				local wedge = part:IsA("Part") and part.Shape == Enum.PartType.Wedge
				local corners: { Vector3 } = {}
				for _, sign in { -1, 1 } do
					local face, center = PetAnimAudit.rootFace(half, long, sign, wedge)
					local end_: Root = {
						part = i,
						corners = { center },
						out = Vector3.zero,
						host = host,
					}
					local out = pierceOf(f, end_, ROOT_DEPTH)
					if out < bestOut then
						best, bestOut, corners = sign, out, face
					end
				end
				if bestOut <= 0 then
					local axis = { 0, 0, 0 }
					axis[long] = -best
					table.insert(roots, {
						part = i,
						corners = corners,
						out = Vector3.new(axis[1], axis[2], axis[3]),
						host = host,
					})
				end
			end
		end
	end
	local holds: { Pair } = {}
	for i = 1, n do
		if kindOf[i] == "arm" and not LIMB[baseName(rig.parts[i].name)] then
			for j = 1, n do
				if kindOf[j] == "arm" and groupOf[j] ~= groupOf[i] and LIMB[baseName(rig.parts[j].name)] == "arm" then
					local gg = gap(f, i, j)
					if gg <= TOUCH * H then
						table.insert(holds, { a = i, b = j, rest = gg, ma = 0, mb = 0 })
					end
				end
			end
		end
	end
	local detachSets = {}
	for gi, list in detachBy do
		table.sort(list, function(x: Pair, y: Pair): boolean
			return x.rest < y.rest
		end)
		table.insert(detachSets, { g = gi, pairs = list, rest = math.max(0, list[1].rest) })
	end
	table.sort(detachSets, function(x, y): boolean
		return x.g < y.g
	end)
	return {
		pet = pet,
		n = n,
		H = H,
		S = pet.size * scale,
		groupOf = groupOf,
		kindOf = kindOf,
		parentOf = parent,
		detachSets = detachSets,
		tears = tears,
		crossPairs = crossPairs,
		tanglePairs = tanglePairs,
		roots = roots,
		holds = holds,
		restFrame = f,
	}
end

-- Running a state -------------------------------------------------------------------------------------------

export type Result = {
	state: string,
	fps: number,
	frames: number,
	nan: number, -- first frame not finite (0: none)
	flyoff: number,
	flyoffPart: string,
	sink: number, -- studs
	float: number,
	detach: number,
	detachGroup: string,
	tear: number,
	tearPart: string,
	cross: number,
	crossPair: string,
	tangle: number,
	tanglePair: string,
	pierce: number,
	piercePart: string,
	drop: number,
	dropPart: string,
	pops: number,
	pop: number, -- the largest jump that counted (share of H)
	popPart: string,
	popAt: number,
	stepMax: number, -- largest per-update move of any part (share of H)
	alias: number, -- fastest periodic motion over the update rate
	amp: { number }, -- per group: largest move of a part under the group's own offset (share of H)
	lateral: { number }, -- per tail group: sideways (X) part of its tip's swing ...
	vertical: { number }, -- ... and the up-and-down part (both share of H, summed over frames)
}

export type RunOpts = {
	geometry: boolean?, -- detach, tear, cross, tangle (default true)
	every: number?, -- run the geometry checks every n-th update (default 1)
	record: ((rt: any, t: number) -> ())?, -- called after each update (the render dump)
	shapes: boolean?, -- the per-group amplitude and tail axis sums (default true)
}

local function newResult(state: string, fps: number, groups: number): Result
	return {
		state = state,
		fps = fps,
		frames = 0,
		nan = 0,
		flyoff = 0,
		flyoffPart = "",
		sink = 0,
		float = 0,
		detach = 0,
		detachGroup = "",
		tear = 0,
		tearPart = "",
		cross = 0,
		crossPair = "",
		tangle = 0,
		tanglePair = "",
		pierce = 0,
		piercePart = "",
		drop = 0,
		dropPart = "",
		pops = 0,
		pop = 0,
		popPart = "",
		popAt = 0,
		stepMax = 0,
		alias = 0,
		amp = table.create(groups, 0),
		lateral = table.create(groups, 0),
		vertical = table.create(groups, 0),
	}
end

-- The fastest periodic motion PetAnim draws in a state (cycles per second) at ground `speed`. (The
-- fallbacks are the 2026-12-04 PetAnim's rates, for the before / after comparison.)
local OLD_WAG = { idle = 0.7, move = 1.6, happy = 3.5 }
local function fastest(rt: any, speed: number, happy: boolean, fps: number): number
	local Anim: any = PetAnim
	local fam = rt.family
	local dt = 1 / fps
	local cap = (Anim.CYCLE_CAP or math.huge) * fps
	local r = PetAnim.rate(fam, speed, rt.rig.length * rt.k)
	local idle = (PetAnim.RATE[fam] or PetAnim.RATE.quadruped).idle
	local moving = speed >= PetAnim.IDLE_SPEED and rt.ctx ~= "view" and rt.ctx ~= "exhibit"
	local f = math.min(if moving then r else idle, cap)
	local rig = rt.rig
	if rig.plan == "heroine" and rt.st.hz then
		-- Step has already blended the species cadence and applied the sampling cap.
		-- The courier kicks twice. Aurora gathers once in the first 40% of the rise.
		local hz = rt.st.hz
		if happy then
			local beats = if rig.species == "cloud_courier"
				then 2
				elseif rig.species == "aurora_princess" or rig.species == "sir_briar" then 2.5
				else 1
			hz = math.max(hz, beats / PetAnim.HAPPY_TIME)
		end
		return hz
	end
	local hasWings = #PetRig.of(rig, "wing") + #PetRig.of(rig, "fin") > 0
	-- a faster motion on top counts while the pose still draws it (PetAnim.keep)
	local function over(hz: number)
		if Anim.keep == nil or Anim.keep(hz, dt) > 0 then
			f = math.max(f, hz)
		end
	end
	if (fam == "quadruped" or fam == "heavy") and not PetAnim.NO_HEAD_BOB[rig.plan] then
		over(2 * f) -- the head nods twice per step
	end
	if hasWings and (fam == "bird" or fam == "quadruped") then
		over((Anim.FLAPS or 3) / (Anim.FLAP_TIME or 0.45)) -- a burst of flaps
	elseif hasWings and (fam == "swimmer" or fam == "heavy") then
		over(2 * f)
	end
	if hasWings and happy then
		over(5) -- the happy flutter
	end
	if #PetRig.of(rig, "tail") > 0 then
		local W = Anim.WAG_HZ or OLD_WAG
		local wag = if moving then W.move else W.idle
		if happy then
			wag += W.happy / PetAnim.HAPPY_TIME
		end
		f = math.max(f, math.min(wag, cap))
	end
	return f
end

-- Runs one state at `fps` on a fresh runtime and measures it. `prepared`: from PetAnimAudit.prepare.
function PetAnimAudit.run(pet: Pet, state: State, fps: number, opts: RunOpts?, prepared: Prep?): Result
	local o: RunOpts = opts or {}
	local geometry = o.geometry ~= false
	local shapes = o.shapes ~= false
	local every = o.every or 1
	local scale = state.scale or 1
	local P = prepared or prep(pet, scale)
	local rig = pet.rig
	local n = P.n
	local H, S = P.H, P.S
	local rt = PetAnim.newRuntime(rig, pet.rest0, pet.size0, pet.height, state.ctx, PetAnimAudit.SEED)
	rt.st.t = state.age or PetAnimAudit.AGE[state.ctx] or 0
	local companion = if state.restAge then FollowRest.new(PetAnimAudit.SEED) else nil
	if companion and state.restAge then
		FollowRest.step(companion, state.restAge, false)
		rt.companion = companion
	end
	local res = newResult(state.id, fps, #rig.groups)
	local dt = 1 / fps
	local cur, prev = newFrame(n), newFrame(n)
	-- each part's move in the last four updates (h2 is judged against the two before and after it: a
	-- fast motion drawn at a few updates per cycle is not a pop)
	local h1, h2, h3, h4 = table.create(n, 0), table.create(n, 0), table.create(n, 0), table.create(n, 0)
	local cx, cy, cz = table.create(n, 0), table.create(n, 0), table.create(n, 0) -- its corner last update
	local L = PetAnimAudit.LIMITS
	local floorH = L.popFloor * H
	local t = 0
	local frame = 0
	local first = true
	local happyAt = math.huge
	local maxFast = 0
	local restPose = rt.rest
	local groupParts: { { number } } = {}
	local tailTip: { number } = {}
	for gi, g in rig.groups do
		groupParts[gi] = g.parts
		if g.kind == "tail" then
			-- the part of the link furthest from its pivot
			local best, bestD = g.parts[1], -1
			for _, i in g.parts do
				local d = (rig.parts[i].cf.Position - g.pivot).Magnitude
				if d > bestD then
					best, bestD = i, d
				end
			end
			tailTip[gi] = best
		end
	end
	local elapsed = 0
	for _, seg in state.segments do
		local frames = math.floor(seg.secs * fps + 0.5)
		for s = 1, frames do
			if seg.react and s == 1 then
				PetAnim.react(rt)
				happyAt = t
			end
			if companion then
				FollowRest.step(companion, dt, seg.speed > 0)
			end
			PetAnim.update(rt, dt, seg.speed, seg.mode or "move", seg.low == true, scale, CFrame.identity)
			t += dt
			elapsed += dt
			frame += 1
			if o.record then
				o.record(rt, t)
			end
			cur, prev = prev, cur
			local squash = rt.squashing
			local crouching = (rt.crouch or 0) > 0
			for i = 1, n do
				load(cur, i, rt.pose[i], if squash or crouching then rt.outSize[i] else rt.size[i])
			end
			local measuring = elapsed >= state.from - 1e-9
			local happy = t >= happyAt and t - happyAt <= PetAnim.HAPPY_TIME
			local fast = fastest(rt, seg.speed, happy, fps)
			if measuring and seg.low ~= true then
				maxFast = math.max(maxFast, fast)
			end
			-- not finite
			for i = 1, n do
				if not finite(cur, i) then
					if res.nan == 0 then
						res.nan = frame
					end
				end
			end
			if res.nan > 0 then
				continue
			end
			-- floor and lift: the whole pet's intended lift is rt.base (hops, hover)
			local low = math.huge
			for i = 1, n do
				local b = bottom(cur, i)
				if b < low then
					low = b
				end
			end
			local baseY = rt.base.Position.Y
			if measuring then
				res.sink = math.max(res.sink, -low)
				local hover = (low - math.max(0, baseY)) / H
				if pet.family ~= "slime" then
					res.float = math.max(res.float, hover)
				end
				-- fly-off: each part off its rest carried by the whole pet's base and upper motion
				local carry = rt.base * rt.upper
				for i = 1, n do
					local want = carry * restPose[i].Position
					local p = 3 * (i - 1)
					local d = math.sqrt(
						(cur.P[p + 1] - want.X) ^ 2 + (cur.P[p + 2] - want.Y) ^ 2 + (cur.P[p + 3] - want.Z) ^ 2
					) / S
					if d > res.flyoff then
						res.flyoff = d
						res.flyoffPart = rig.parts[i].name
					end
				end
			end
			-- pops: judge the update two back by the two on each side of it
			for i = 1, n do
				local p = 3 * (i - 1)
				local x, y, z = corner(cur, i)
				local d
				if first then
					d = 0
				else
					local dc = math.sqrt(
						(cur.P[p + 1] - prev.P[p + 1]) ^ 2
							+ (cur.P[p + 2] - prev.P[p + 2]) ^ 2
							+ (cur.P[p + 3] - prev.P[p + 3]) ^ 2
					)
					local dk = math.sqrt((x - cx[i]) ^ 2 + (y - cy[i]) ^ 2 + (z - cz[i]) ^ 2)
					d = math.max(dc, dk)
				end
				cx[i], cy[i], cz[i] = x, y, z
				local d2 = h2[i]
				if measuring and frame >= 5 then
					res.stepMax = math.max(res.stepMax, d2 / H)
					if d2 > floorH and d2 > L.popRatio * math.max(h4[i], h3[i], h1[i], d) then
						res.pops += 1
						if d2 / H > res.pop then
							res.pop = d2 / H
							res.popPart = rig.parts[i].name
							res.popAt = t - 2 * dt
						end
					end
				end
				h4[i], h3[i], h2[i], h1[i] = h3[i], d2, h1[i], d
			end
			first = false
			-- the groups' own motion (mirror and axis checks)
			if measuring and shapes and not squash then
				for gi, g in rig.groups do
					local off = rt.offsets[gi]
					local amp = res.amp[gi]
					for _, i in groupParts[gi] do
						local r = rt.rest[i].Position
						local d = ((off * r) - r).Magnitude / H
						if d > amp then
							amp = d
						end
					end
					res.amp[gi] = amp
					local tip = tailTip[gi]
					if tip then
						-- the tip's swing against the link it hangs from (or the body)
						local par = g.parent
						local base = if par > 0 then rt.offsets[par] else CFrame.identity
						local r = rt.rest[tip].Position
						local v = base:PointToObjectSpace(off * r) - r
						res.lateral[gi] += math.abs(v.X) / H
						res.vertical[gi] += math.abs(v.Y) / H
					end
				end
			end
			-- geometry
			if measuring and geometry and not squash and frame % every == 0 then
				for _, set in P.detachSets do
					local near = math.huge
					for _, pr in set.pairs do
						local g = gap(cur, pr.a, pr.b)
						if g < near then
							near = g
						end
						if near <= set.rest + 1e-4 then
							break
						end
					end
					local open = (math.max(0, near) - set.rest) / H
					if open > res.detach then
						res.detach = open
						res.detachGroup = rig.groups[set.g].id
					end
				end
				for _, tr in P.tears do
					local near = math.huge
					for _, pr in tr.pairs do
						local g = gap(cur, pr.a, pr.b)
						if g < near then
							near = g
						end
						if near <= 0 then
							break
						end
					end
					local open = math.max(0, near) / H
					if open > res.tear then
						res.tear = open
						res.tearPart = `{rig.parts[tr.part].name} from {rig.groups[tr.group].id}`
					end
				end
				for _, pr in P.crossPairs do
					local c = cross(cur, pr.a, pr.b, pr.rest, pr.ma, pr.mb) / H
					if c > res.cross then
						res.cross = c
						res.crossPair = `{rig.parts[pr.a].name}/{rig.parts[pr.b].name}`
					end
				end
				for _, pr in P.holds do
					local c = (math.max(0, gap(cur, pr.a, pr.b)) - math.max(0, pr.rest)) / H
					if c > res.drop then
						res.drop = c
						res.dropPart = `{rig.parts[pr.a].name} from {rig.parts[pr.b].name}`
					end
				end
				for _, root in P.roots do
					local resize = if crouching then rt.outSize[root.part] / rt.size[root.part] else nil
					local c = pierceOf(cur, root, nil, resize) / H
					if c > res.pierce then
						res.pierce = c
						res.piercePart = rig.parts[root.part].name
					end
				end
				for _, pr in P.tanglePairs do
					local c = cross(cur, pr.a, pr.b, pr.rest, pr.ma, pr.mb) / H
					if c > res.tangle then
						res.tangle = c
						res.tanglePair = `{rig.parts[pr.a].name}/{rig.parts[pr.b].name}`
					end
				end
			end
			if measuring then
				res.frames += 1
			end
		end
	end
	res.alias = maxFast / fps
	return res
end

-- Limbs whose root end pokes out of the body or head at rest (share of the height), worst first.
export type Pierce = { part: string, value: number }
function PetAnimAudit.pierce(pet: Pet, prepared: Prep?): { Pierce }
	local P = prepared or prep(pet, 1)
	local out: { Pierce } = {}
	for _, root in P.roots do
		local v = pierceOf(P.restFrame, root) / P.H
		if v > PetAnimAudit.LIMITS.pierce then
			table.insert(out, { part = pet.rig.parts[root.part].name, value = v })
		end
	end
	table.sort(out, function(a: Pierce, b: Pierce): boolean
		return a.value > b.value
	end)
	return out
end

-- Prepared pairs for a pet at a scale (reuse across states of one scale).
function PetAnimAudit.prepare(pet: Pet, scale: number?): Prep
	return prep(pet, scale or 1)
end

export type Defect = { code: string, value: number, where: string }

-- The defects one result shows against LIMITS (empty when clean).
function PetAnimAudit.defects(r: Result): { Defect }
	local L = PetAnimAudit.LIMITS
	local out: { Defect } = {}
	local function add(code: string, value: number, where: string)
		table.insert(out, { code = code, value = value, where = where })
	end
	if r.nan > 0 then
		add("nan", r.nan, "frame")
	end
	if r.flyoff > L.flyoff then
		add("flyoff", r.flyoff, r.flyoffPart)
	end
	if r.sink > L.sink then
		add("sink", r.sink, "")
	end
	if r.float > L.float then
		add("float", r.float, "")
	end
	if r.detach > L.detach then
		add("detach", r.detach, r.detachGroup)
	end
	if r.tear > L.tear then
		add("tear", r.tear, r.tearPart)
	end
	if r.cross > L.cross then
		add("cross", r.cross, r.crossPair)
	end
	if r.tangle > L.tangle then
		add("tangle", r.tangle, r.tanglePair)
	end
	if r.pierce > L.pierce then
		add("pierce", r.pierce, r.piercePart)
	end
	if r.drop > L.drop then
		add("drop", r.drop, r.dropPart)
	end
	if r.pops > 0 then
		add("pop", r.pop, `{r.popPart} at {math.floor(r.popAt * 100 + 0.5) / 100} s`)
	end
	if r.alias > L.alias then
		add("alias", r.alias, "")
	end
	return out
end

-- Motion-level pair and axis issues of one result: mirrored groups that move differently, tails that
-- beat the wrong way (a wag sideways, a fluke up and down).
function PetAnimAudit.motionIssues(pet: Pet, r: Result): { Defect }
	local rig = pet.rig
	local L = PetAnimAudit.LIMITS
	local out: { Defect } = {}
	local pairs_ = PetAnimAudit.mirrors(pet)
	for _, m in pairs_ do
		local x, y = r.amp[m.a], r.amp[m.b]
		local diff = math.abs(x - y)
		if diff > L.mirrorAbs and diff > L.mirror * math.max(x, y) then
			table.insert(out, {
				code = "asym",
				value = diff,
				where = `{rig.groups[m.a].id} {math.floor(x * 1000) / 1000} vs {rig.groups[m.b].id} {math.floor(
					y * 1000
				) / 1000}`,
			})
		end
	end
	local pitch = rig.plan == "whale" or rig.plan == "seal"
	for gi, g in rig.groups do
		if g.kind == "tail" then
			local lat, ver = r.lateral[gi], r.vertical[gi]
			local total = lat + ver
			if total > 1e-3 * math.max(r.frames, 1) then
				local ratio = if pitch then lat / math.max(ver, 1e-9) else ver / math.max(lat, 1e-9)
				if ratio > L.axis then
					table.insert(out, {
						code = "axis",
						value = ratio,
						where = `{g.id} {if pitch then "sideways" else "up-down"}`,
					})
				end
			end
		end
	end
	return out
end

return PetAnimAudit
