--!strict
-- The 25 body plans (rev 148: plus the plans the family modules add, see the end), built from blocks (owner 2026-12-04: cubes and rectangles, not ovals or balls).
-- Each builds the torso, head, limbs and plan-specific parts in pet space (feet on y = 0, facing -Z)
-- and fills the anatomy anchors used by ears, snouts, tails, eyes and fx. Bodies and heads are
-- stepped masses (Kit.mass: a box with every edge stepped in); limbs are square posts and bars;
-- fins, wings and flippers are flat plates. Proportions come from the recipe (`p`): bl/bh/bw body
-- length/height/width, hs head size, ll leg length, plus plan flags (neck, arms, feet, segs, finned,
-- fishTail, legs, flippers, headUp, round, big, wideHead, wings; serpent: belly, headPitch, headCap).

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local V, T, R = Kit.V, Kit.T, Kit.R
local box, mass, seg, plate, pair, post = Kit.box, Kit.mass, Kit.seg, Kit.plate, Kit.pair, Kit.post

local Plans = {}

local function num(v: any, d: number): number
	return if type(v) == "number" then v else d
end

local function setBody(A: Anatomy, cf: CFrame, size: Vector3)
	A.body = cf
	A.bodySize = size
	A.segs = { { cf = cf, size = size } }
end

local function setHead(A: Anatomy, cf: CFrame, size: Vector3)
	A.head = cf
	A.headSize = size
end

-- the lighter belly: a box standing a little out of the torso's front and underside (Kit.add keeps
-- its faces off the torso's, so they never z-fight)
-- the belly turns with its host, so their faces are parallel (never crossing at a sliver angle)
local function belly(ctx: Ctx, host: CFrame, hostSize: Vector3, cf: CFrame, size: Vector3)
	Kit.overlay(ctx, "Belly", "s", { cf = host, size = hostSize }, CFrame.new(cf.Position) * host.Rotation, size)
end

-- four square legs standing under a body; records the feet. `zf`: the forelegs' distance forwards
-- when it differs from the hind legs' `zs`
local function fourLegs(
	ctx: Ctx,
	A: Anatomy,
	xs: number,
	zs: number,
	top: number,
	d: number,
	paint: Kit.Paint,
	zf: number?
)
	for _, f in { 1, -1 } do
		pair(function(s: number)
			local x, z = s * xs, if f > 0 then zf or zs else -zs
			if ctx.speciesId == "cinder_griffin" and f > 0 then
				-- Golden forelegs end in dark, tapered talons. The hind paws keep the lion coat.
				post(ctx, "Leg", Kit.C.flameO, x, -z, 0.08, top, d * 0.86)
				Kit.wedge(ctx, "Foot", "a", T(x, 0.17, z + d * 0.24), Vector3.new(d * 0.92, 0.34, d * 1.29))
			else
				post(ctx, "Leg", paint, x, -z, 0, top, d)
			end
			table.insert(A.feet, T(x, 0, z))
		end)
	end
end

-- quad: four-legged mammals, dragons, deer ---------------------------------------------------------
function Plans.quad(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bl, bh, bw, hs, ll = num(p.bl, 1), num(p.bh, 1), num(p.bw, 1), num(p.hs, 1), num(p.ll, 1)
	local L, H, W = 2.3 * bl, 1.45 * bh, 1.55 * bw
	local legH = 0.9 * ll
	-- `legD`: the leg thickness when the default is too thin (a bear's thick short legs)
	local legD = num(p.legD, math.clamp(0.58 * math.sqrt(bw) * (if ll >= 1.3 then 0.85 else 1), 0.42, 0.8))
	-- `glide`: a sugar glider spread flat to glide (blind re-check 3, 2026-12-05: legs splayed under
	-- a raised body read as doing the splits): the belly just off the ground, the limbs straight out
	-- to the four corners of the membrane (fx glide_membrane), the paws on the ground at its corners
	local glide = p.glide == true
	local by = if glide then H * 0.5 + 0.18 else legH + H * 0.45
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	-- `belly = "none"`: one coat colour (blind re-check 3 round, 2026-12-05: a sugar glider's belly,
	-- a shade off its small body, showed from the side only as a white sliver at the chest and a
	-- white line under the body)
	if p.belly == "under" then
		-- `belly = "under"`: the light belly only under the body, its front and sides inside the
		-- body (blind re-check 2, 2026-12-04: a pangolin's pale chest panel beside its narrow head
		-- read as a plank pasted on the body)
		belly(ctx, body, size, T(0, by - H * 0.14, 0), Vector3.new(W * 0.76, H * 0.76, L * 0.8))
	elseif p.belly ~= "none" then
		belly(ctx, body, size, T(0, by - H * 0.14, L * 0.16), Vector3.new(W * 0.76, H * 0.76, L * 0.72))
	end
	local hump = num(p.hump, 0)
	local shoulder = num(p.shoulder, 0)
	if shoulder > 0 then
		-- `shoulder`: a bear's deep shoulder (blind re-check 3, 2026-12-05: a hump block on a level
		-- back read as a staircase from the head down to the rump): one wedge on the back, tall over
		-- the forelegs and sloping down to the rump, so the back runs from the shoulder to the tail in
		-- one line. Narrower than the body's top core, its foot sunk into it; its tall front face is
		-- inside the head
		local sz = Vector3.new(W - 2 * Kit.stepOf(size) - 0.1, H * shoulder, L * 0.8)
		local front = L * 0.36
		Kit.wedge(ctx, "Shoulder", "b", T(0, by + H * 0.5 + sz.Y / 2 - 0.05, front - sz.Z / 2) * R(0, 180, 0), sz)
	elseif hump > 0 then
		-- a raised shoulder hump over the forelegs (bears, big cats): the body reads heavy in front
		mass(ctx, "Hump", "b", T(0, by + H * 0.5, L * 0.2), Vector3.new(W * 0.86, H * hump, L * 0.42))
	end
	if glide then
		-- each limb a bar from inside the flank straight out to a paw on the ground at a corner of the
		-- membrane: the forelegs at its front edge, the hind legs at its back edge (named Leg and
		-- Foot, so the animator rigs them as the four legs of a quad)
		for _, f in { 1, -1 } do
			pair(function(s: number)
				local root = V(s * W * 0.3, by + H * 0.16, f * L * 0.38)
				local paw = V(s * (W * 0.5 + 0.95), 0.16, f * L * 0.42)
				seg(ctx, "Leg", "b", root, paw, if f > 0 then 0.32 else 0.36)
				box(ctx, "Foot", "b", T(paw.X + s * 0.04, 0.09, f * (L * 0.42 + 0.1)), Vector3.new(0.36, 0.18, 0.42))
				table.insert(A.feet, T(paw.X, 0, f * L * 0.42))
			end)
		end
	elseif p.lie then
		-- lying like a statue sphinx: the forelegs stretched forwards along the ground as two long
		-- paws, the hind legs folded into haunch blocks against the rear flanks. The forepaws are
		-- named Foot: flat paws lying on the ground lift a little as it moves (PetRig "lift"); as Leg
		-- bars they swung about a hip and their root ends poked out under the chest (pet animation
		-- audit 2026-12-05)
		pair(function(s: number)
			local x = s * W * 0.3
			local paw = Vector3.new(legD, legD * 0.8, L * 0.34 + 0.75)
			local f0 = L * 0.24
			box(ctx, "Foot", "b", T(x, paw.Y / 2, f0 + paw.Z / 2), paw)
			table.insert(A.feet, T(x, 0, f0 + paw.Z))
		end)
		pair(function(s: number)
			local hz = Vector3.new(W * 0.34, H * 0.86, L * 0.44)
			local at = T(s * W * 0.42, hz.Y * 0.5, -L * 0.24)
			mass(ctx, "Haunch", "b", at, hz)
			table.insert(A.feet, T(s * W * 0.42, 0, -L * 0.24))
		end)
	else
		-- `legF`: forelegs set further forwards (a short-legged gopher's stood behind the front of
		-- its belly, which hid them like a pane; likeness re-check 2026-12-04)
		-- Gildhorn's golden stockings echo the crystal tines above its white coat.
		local stockings = if ctx.speciesId == "gildhorn_stag" then "a" else "b"
		fourLegs(ctx, A, W * 0.3, L * 0.32, by - H * 0.2, legD, stockings, L * num(p.legF, 0.32))
	end
	local paws = num(p.paws, 0)
	if paws > 0 then
		-- broad paws: a flat block under each leg, reaching a little forwards
		for _, foot in A.feet do
			local d = legD * paws
			box(ctx, "Foot", "b", foot * T(0, 0.11, (d * 1.2 - legD) / 2), Vector3.new(d, 0.22, d * 1.2))
		end
	end
	local neck = num(p.neck, 0)
	-- a big blocky head (cute proportions): about as wide as the body; hw / hh / hl reshape it (a
	-- narrow, low or long head), hd lowers it (1: its centre at the body's middle height)
	local hl = num(p.hl, 1)
	local hsz = Vector3.new(1.5 * num(p.hw, 1), 1.34 * num(p.hh, 1), 1.36 * hl) * hs
	local hf = L * 0.46 + 0.2 * hs + neck * 0.35 + (hl - 1) * 0.68 * hs
	local hy = by + (H * 0.4 + 0.3 * hs) * (1 - num(p.hd, 0)) + neck * 1.05
	local head = T(0, hy, hf) * (if p.headUp then R(24, 0, 0) else CFrame.identity)
	if neck > 0 then
		seg(ctx, "Neck", "b", V(0, by + H * 0.15, L * 0.34), V(0, hy - hsz.Y * 0.2, hf - 0.12), 0.7 * math.sqrt(hs))
	end
	-- `paleHead`: the head in the light coat colour (an opossum's white face on a grey body)
	mass(ctx, "Head", if p.paleHead or ctx.speciesId == "cinder_griffin" then "s" else "b", head, hsz)
	setBody(A, body, size)
	setHead(A, head, hsz)
	-- The armoured tail bar is wider than the upper step of the rump.
	-- Its top corner has to seat inside the main slab instead.
	A.tailBase = if p.tail == "thick" then T(0, by + H * 0.07, -L * 0.46) else T(0, by + H * 0.2, -L * 0.5)
	A.tailScale = math.clamp((W + H) / 3.0, 0.75, 1.4)
	A.tailMode = "air"
	A.neck = CFrame.new(V(0, by + H * 0.3, L * 0.38):Lerp(head.Position - Vector3.new(0, hsz.Y * 0.3, 0), 0.5))
	A.neckR = hsz.X * 0.36
	A.hold = V(0, by - H * 0.05, L * 0.5 + 0.3)
	-- on the back near its side edges, so the wings do not widen the pet
	A.wingRoot = V(W * 0.38, by + H * 0.42, L * 0.1)
	A.wingScale = math.clamp(L / 2.3, 0.85, 1.4)
	A.size = L + hsz.Z
	A.eyeSpread = 0.5
	A.eyeY = 0.1
	A.defaults = { ears = "pointy", tail = "stub", snout = "short" }
end

-- sitter: upright pets (rabbits, bears, rodents, monkeys): a small body under a big head ----------
function Plans.sitter(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh, hs, ft = num(p.bw, 1), num(p.bh, 1), num(p.hs, 1), num(p.feet, 1)
	-- the body narrower and lower than the head (cute proportions)
	local W, H, D = 1.4 * bw, 1.55 * bh, 1.4 * math.sqrt(bw)
	local body = T(0, H * 0.5, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, H * 0.42, D * 0.12), Vector3.new(W * 0.66, H * 0.62, D * 0.8))
	local hsz = Vector3.new(1.8, 1.55, 1.5) * hs
	local head = T(0, H + hsz.Y * 0.34, D * 0.06)
	mass(ctx, "Head", "b", head, hsz)
	local footW = math.min(0.6 * ft, W * 0.54 - 0.1)
	pair(function(s: number)
		local c = T(s * W * 0.27, 0.15, D * 0.36 + 0.1 * ft)
		-- never wider than leaves a gap between the two (big feet met as one pedestal)
		box(ctx, "Foot", "s", c, Vector3.new(footW, 0.3, 0.9 * ft))
		table.insert(A.feet, c)
	end)
	if p.seat then
		-- `seat`: the belly fur reaching down to the ground in the gap between the feet, a shade
		-- darker than the belly and set back behind the toes (blind re-check 2, 2026-12-04: the
		-- body's lower step showed in that gap as a dark block poking out between the feet)
		local gap = W * 0.54 - footW
		local f1 = D * 0.36 + 0.1 * ft + 0.2 * ft
		local f0 = -D * 0.1
		box(ctx, "Seat", ctx.pal.s:Lerp(ctx.pal.b, 0.3), T(0, 0.12, (f0 + f1) / 2), Vector3.new(gap, 0.24, f1 - f0))
	end
	-- the shoulder sits inside the body's slab: an arm's root end never pokes out of the body (pet
	-- animation audit 2026-12-05, the squirrel's arms; Kit.seat)
	local slab, core = Kit.steps(size, Kit.stepOf(size))
	if ctx.speciesId == "snow_hare" then
		-- Little paws folded together beneath the chin, ready to spring.
		pair(function(s: number)
			local paw = V(s * W * 0.22, H * 0.52, D * 0.5 + 0.27)
			local root = Kit.seat(body, slab, V(s * W * 0.38, H * 0.78, D * 0.25), paw, 0.32, nil, core)
			seg(ctx, "Arm", "b", root, paw, 0.32)
			box(ctx, "Hand", "s", CFrame.new(paw + V(0, -0.04, 0.04)), Vector3.new(0.36, 0.34, 0.32))
		end)
		A.hold = V(0, H * 0.52, D * 0.5 + 0.27)
	elseif p.arms == "long" then
		-- a monkey's long arms (likeness review 2026-12-04: short tucked forearms read as a rodent's):
		-- from the front of the shoulders straight down to hands resting on the feet (likeness
		-- re-check 2026-12-04: arms reaching back to the ground crossed the flank as a slab). The
		-- shoulder sits in the front of the upper chest, inside the flank (pet animation audit
		-- 2026-12-05: a shoulder set back at the flank poked its corner out of the side), so the
		-- arm hangs in front of the chest over its whole length
		pair(function(s: number)
			local hand = V(s * W * 0.4, 0.42, D * 0.5 + 0.22)
			seg(ctx, "Arm", "b", Kit.seat(body, slab, V(s * W * 0.32, H * 0.8, D * 0.4), hand, 0.38), hand, 0.38)
			box(ctx, "Hand", "s", CFrame.new(hand + V(0, -0.06, 0.08)), Vector3.new(0.42, 0.24, 0.5))
		end)
		A.hold = V(0, H * 0.38, D * 0.5 + 0.28)
	elseif p.arms == "front" then
		-- forepaws held together in front of the chest (a raccoon washing its food). Blind re-check
		-- 2 (2026-12-04): arms rising out of the chest's middle and crossing read as a floating bow
		-- tie. Each arm now lies along the chest from the shoulder, just under the head, down and in
		-- to a light paw; the two paws end side by side just apart, never crossing
		local front = D * 0.52
		pair(function(s: number)
			-- the arm's back face stays sunk in the chest all the way down (no sliver of light
			-- between them from the side)
			local paw = V(s * 0.27, H * 0.42, front + 0.14)
			local arm = seg(ctx, "Arm", "b", V(s * W * 0.36, H * 0.86, front + 0.04), paw, 0.32)
			-- Keep the whole angled wrist inside its cuff, including the segment's end allowance.
			local cuff = arm.CFrame * CFrame.new(0, arm.Size.Y / 2 - 0.025, 0)
			-- named Hand: a forepaw held up rides its arm (the audit reads "Paw" as a foot on a leg)
			box(ctx, "Hand", "s", cuff, Vector3.new(0.4, 0.28, 0.4))
		end)
		A.hold = V(0, H * 0.45, D * 0.5 + 0.3)
	elseif p.arms then
		-- the paw out front where it holds things
		pair(function(s: number)
			-- The resting bear braces its heavy forepaws over its feet.
			local bear = ctx.speciesId == "elderbark_bear"
			local paw = if bear then V(s * W * 0.36, H * 0.39, D * 0.7) else V(s * W * 0.2, H * 0.4, D * 0.5)
			local root = Kit.seat(body, slab, V(s * W * 0.42, H * 0.7, D * 0.12), paw, 0.42, nil, core)
			seg(ctx, "Arm", "b", root, paw, 0.42)
			if bear then
				box(ctx, "Hand", "s", CFrame.new(paw), Vector3.new(0.54, 0.42, 0.46))
			end
		end)
		A.hold = V(0, H * 0.45, D * 0.5 + 0.3)
	else
		A.hold = V(0, H * 0.38, D * 0.5 + 0.28)
	end
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, H * 0.2, -D * 0.5)
	A.tailScale = math.clamp(W / 1.6, 0.8, 1.4)
	A.tailMode = "sitter"
	A.neck = T(0, H * 0.96, D * 0.02)
	A.neckR = W * 0.36
	A.wingRoot = V(W * 0.5, H * 0.72, -D * 0.22)
	A.wingScale = 0.9
	A.size = H + hsz.Y
	A.eyeScale = 1.1
	A.eyeSpread = 0.46
	A.eyeY = 0.08
	A.defaults = { ears = "round", tail = "stub", snout = "short" }
end

-- lizard: low sprawling body, long tail ----------------------------------------------------------------
function Plans.lizard(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bl, bh, bw, hs, ll = num(p.bl, 1), num(p.bh, 1), num(p.bw, 1), num(p.hs, 1), num(p.ll, 1)
	local L, H, W = 2.4 * bl, 0.8 * bh, 1.2 * bw
	local lantern = ctx.speciesId == "lantern_salamander"
	local basilisk = ctx.speciesId == "myco_basilisk"
	local legH = 0.4 * ll
	local by = legH + H * 0.4
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.16, L * 0.04), Vector3.new(W * 0.8, H * 0.74, L * 0.84))
	-- `hind`: hind legs this many times the forelegs' reach, bent at the knee (a basilisk's long
	-- running legs); `toes`: a splayed toe tab on every foot (newts)
	local hind = num(p.hind, 1)
	for _, f in { 1, -1 } do
		pair(function(s: number)
			local hip = V(s * W * 0.36, by - H * 0.12, f * L * 0.27)
			-- The basilisk reaches forward to run. The salamander tucks its feet in to swim.
			local stride = if basilisk and f > 0 then 0.62 elseif lantern then -0.12 else 0.12
			local foot = V(s * (W * 0.42 + 0.42 * ll + 0.1), 0.13, f * L * 0.27 + f * stride)
			local d = 0.3 * math.sqrt(bw)
			if f < 0 and hind > 1 then
				-- the knee out to the side and up, the foot set back behind the hip
				local reach = 0.42 * ll * hind
				-- the knee out to the side and below the belly (likeness re-check 2026-12-04: a knee
				-- over the spine read as a leg out of joint; blind re-check 2: a knee level with the
				-- back showed the thigh's end as a square on the flank from the side)
				local knee = V(s * (W * 0.5 + reach * 0.75), by - H * 0.45, -L * 0.27 + 0.1)
				foot = V(s * (W * 0.42 + reach * 0.6), 0.13, -L * 0.27 - reach * 0.55)
				seg(ctx, "Leg", "b", hip, knee, d * 1.15)
				seg(ctx, "Leg", if basilisk then "s" else "b", knee, foot, d)
			else
				seg(ctx, "Leg", if lantern then ctx.pal.s:Lerp(ctx.pal.a, 0.32) else "b", hip, foot, d)
			end
			if p.toes then
				local out = Vector3.new(s, 0, 0):Lerp(Vector3.new(0, 0, -f), 0.45).Unit
				box(
					ctx,
					"Toe",
					"b",
					CFrame.lookAt(foot + out * 0.16 - Vector3.new(0, 0.07, 0), foot + out),
					Vector3.new(0.34, 0.1, 0.3)
				)
			end
			table.insert(A.feet, CFrame.new(foot))
		end)
	end
	local hsz = if p.wideHead
		then Vector3.new(1.7, 0.9, 1.1) * hs
		else Vector3.new(if basilisk then 1.48 else 1.25, 0.92, 1.2) * hs
	-- `hd`: lowers the head by that share of the body height (a newt's head level with its back);
	-- below 0 it raises it (a basilisk holding its crowned head high over its sail)
	local head = T(0, by + H * (0.3 - num(p.hd, 0)), L * 0.5 + hsz.Z * 0.3) * R(8, 0, 0)
	if lantern then
		-- A warm stripe above the dark eye mask and below the chin echoes its tail light.
		local face, stripe = Kit.steps(hsz, Kit.stepOf(hsz))
		box(ctx, "Head", "b", head, face)
		box(ctx, "HeadCore", "a", head, stripe :: Vector3)
	else
		mass(ctx, "Head", "b", head, hsz)
	end
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, by, -L * 0.46)
	A.tailScale = math.clamp((W + L) / 3.6, 0.8, 1.5)
	A.tailMode = "ground"
	A.neck = T(0, by + H * 0.1, L * 0.47)
	A.neckR = hsz.X * 0.38
	A.hold = V(0, by, L * 0.5 + hsz.Z)
	A.wingRoot = V(W * 0.5, by + H * 0.4, L * 0.15)
	A.wingScale = 0.9
	A.size = L + hsz.Z
	A.eyeSpread = 0.5
	A.eyeY = 0.22
	A.eyeScale = 1.3
	A.defaults = { ears = "none", tail = "long", snout = "none" }
end

-- turtle: stepped shell on a rim, head on a neck -------------------------------------------------------
function Plans.turtle(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh, hs = num(p.bw, 1), num(p.bh, 1), num(p.hs, 1)
	local river = ctx.speciesId == "pebbleback"
	local fungus = ctx.speciesId == "fungus_tortoise"
	local Ws, Hs, Ls = 2.25 * bw, if river then 1.18 else 1.4 * bh, 2.5
	-- The river turtle carries its dome low, almost brushing the streambed.
	local c = if river then 0.7855 else 0.55 + Hs * 0.36
	local shell = T(0, c, 0)
	local size = Vector3.new(Ws, Hs, Ls)
	mass(ctx, "Body", "b", shell, size)
	belly(ctx, shell, size, T(0, c - Hs * 0.3, 0), Vector3.new(Ws * 0.9, Hs * 0.5, Ls * 0.92))
	box(ctx, "Rim", "a", T(0, c - Hs * 0.22, 0), Vector3.new(Ws * 1.08, 0.2, Ls * 1.07))
	if p.flippers then
		pair(function(s: number)
			plate(
				ctx,
				"Flipper",
				"s",
				V(s * Ws * 0.4, c - Hs * 0.3, Ls * 0.3),
				V(s * (Ws * 0.5 + 0.95), c - Hs * 0.36, Ls * 0.1),
				Vector3.yAxis,
				0.55,
				0.18
			)
			plate(
				ctx,
				"Flipper",
				"s",
				V(s * Ws * 0.36, c - Hs * 0.34, -Ls * 0.32),
				V(s * (Ws * 0.45 + 0.45), c - Hs * 0.38, -Ls * 0.5),
				Vector3.yAxis,
				0.42,
				0.16
			)
			table.insert(A.feet, T(s * (Ws * 0.5 + 0.6), c - Hs * 0.36, Ls * 0.15))
		end)
	else
		fourLegs(ctx, A, Ws * 0.33, Ls * 0.3, c - Hs * 0.2, if river then 0.63 else 0.55, "s")
	end
	local hsz = Vector3.new(1.05, 0.95, 1.05) * hs
	local head = T(0, c + 0.1, Ls * 0.5 + 0.45 * hs)
	if river then
		-- A broad little face just peeking out below the stacked river stones.
		hsz = Vector3.new(1.24, 0.89, 1.05) * hs
		head = T(0, c - 0.08, Ls * 0.5 + 0.45 * hs)
	elseif fungus then
		-- Peer up above the rim instead of hunkering down like the river turtle.
		head = T(0, c + 0.67, Ls * 0.5 + 0.45 * hs)
	end
	seg(ctx, "Neck", "s", V(0, c - Hs * 0.2, Ls * 0.3), head.Position + V(0, -0.1, -0.3 * hs), 0.55 * hs)
	mass(ctx, "Head", "s", head, hsz)
	setBody(A, shell, size)
	setHead(A, head, hsz)
	A.shell = shell
	A.shellSize = size
	-- Keep the stub at its original offset below the rim on the lower river shell.
	-- This preserves the 0.024 clearance between the bottom faces when the rim grows.
	local tailY = if river then c - Hs * 0.22 - 1.4 * 0.03 else c - Hs * 0.25
	A.tailBase = T(0, tailY, -Ls * 0.5)
	A.tailScale = 0.7
	A.tailMode = "air"
	A.neck = T(0, c - 0.1, Ls * 0.47)
	A.neckR = 0.32 * hs
	A.hold = V(0, c - 0.3, Ls * 0.5 + 0.8)
	A.wingRoot = V(Ws * 0.5, c + 0.3, 0)
	A.wingScale = 1
	A.size = Ls + 1
	A.eyeSpread = 0.46
	A.eyeY = 0.15
	ctx.flags.eyeBg = ctx.pal.s
	ctx.flags.mouth = 0.4
	A.defaults = { ears = "none", tail = "stub", snout = "none" }
end

-- serpent: a chain of cube segments in an S curve with a raised head (or a crawling grub) ------------

-- The raised head's lower jaw (spec rev 130): width, height and length as shares of the head, how far
-- its top runs into the head's slab and how far its front stays behind the head's front (studs at
-- recipe scale 1).
local JAW = { w = 0.92, h = 0.36, l = 0.72, sink = 0.03, back = 0.06 }
-- a scarab grub curled in a C (likeness review 2026-12-04: a straight banded body read as a sandworm;
-- blind re-check 2, 2026-12-04: a C lying flat ran sideways to the face and its hard bands read as an
-- armadillo or a pill bug). The C stands upright and opens forwards, so the side view shows the C and
-- the front view the face over the curled-under rear: the head capsule sits on top facing forwards,
-- the soft cream body runs back from it, down round the back and forwards again under it, its rings
-- swelling towards the rear; the lowest ring lies flat on the ground and a narrower tail tip tucks up
-- in front of it. Six splayed legs hang in the C's opening right behind the head. Symmetric.
local function grub(ctx: Ctx, A: Anatomy, n: number, hs: number)
	local Rc = 0.85
	-- the rings' angles round the C (0 = forwards, 90 = up): from the top (behind the head) back,
	-- down and forwards, one ring at 270 lying flat on the ground, the tail tip 30 degrees on
	local angles = {}
	for i = 1, n do
		angles[i] = if i < n then 90 + (i - 1) * 180 / (n - 2) else 270 + 30
	end
	local function thick(i: number): number
		return 0.66 + 0.32 * math.min(1, (i - 1) / (n - 2))
	end
	-- A slender neck and swelling abdomen leave the legs visible on either side.
	-- Each ring widens by at least 0.07 to keep adjacent faces apart.
	local function wide(i: number): number
		local widest = 0.86 + 0.07 * (n - 2)
		return if i < n then 0.62 + (widest - 0.62) * (i - 1) / (n - 2) else widest - 0.38
	end
	local ground = 0
	for i = 1, n do
		if angles[i] == 270 then
			ground = thick(i) / 2 + Rc
		end
	end
	local yc = if ground > 0 then ground else Rc + thick(n) / 2
	local segs = {}
	for i = 1, n do
		local a = math.rad(angles[i])
		local d = thick(i)
		local pos = Vector3.new(0, yc + Rc * math.sin(a), -Rc * math.cos(a))
		local out = Vector3.new(0, math.sin(a), -math.cos(a))
		-- a ring's length along the C closes the gaps on its outer side
		local step = Rc * math.rad(if i < n then 180 / (n - 2) else 30)
		local len = step * (1 + d / (2 * Rc)) + 0.04
		table.insert(segs, { cf = CFrame.fromMatrix(pos, Vector3.xAxis, out), size = Vector3.new(wide(i), d, len) })
	end
	local mid = math.ceil(n / 2)
	for i, sg in segs do
		box(ctx, if i == mid then "Body" else "Seg", "s", sg.cf, sg.size)
	end
	local s1 = segs[1]
	-- the head capsule in the accent, upright on the front of the top ring and facing forwards, a
	-- little wider than that ring
	local hsz = Vector3.new(0.94, 0.74, 0.64) * hs
	local head = CFrame.new(s1.cf.Position + Vector3.new(0, 0.01, -(s1.size.Z / 2 + hsz.Z * 0.25)))
	mass(ctx, "Head", "a", head, hsz)
	-- three pairs of legs from the underside of the top rings, spaced along the C and splayed out,
	-- hanging into its opening. The last pair at 155 degrees (pet animation audit 2026-12-05: at 150
	-- its root also sat deep in the ring in front, and the happy wiggle pulled it out of that ring)
	for _, deg in { 100, 125, 155 } do
		local a = math.rad(deg)
		local face = Rc - (0.66 + (deg - 90) / 30 * 0.32 / (n - 2)) / 2
		local function at(r: number): Vector3
			return Vector3.new(0, yc + r * math.sin(a), -r * math.cos(a))
		end
		pair(function(s: number)
			local root = at(face + 0.06) + Vector3.new(s * 0.2, 0, 0)
			local tip = at(face - 0.28) + Vector3.new(s * (if deg == 155 then 0.32 else 0.52), 0, -0.05)
			seg(ctx, "Leg", "a", root, tip, 0.13)
		end)
	end
	pair(function(s: number)
		table.insert(A.feet, CFrame.new(s * 0.3, 0, segs[n - 1].cf.Position.Z))
	end)
	ctx.flags.eyeBg = ctx.pal.a
	-- a face that reads at phone size (Codex pet review 2026-12-10, cuteness 2/5: dark eyes on the
	-- brown capsule at 3.4:1 and no mouth): cream frames round bigger eyes and a small smile
	ctx.flags.eyeRim = ctx.pal.s
	ctx.flags.eyeRimGrow = 0.3
	ctx.flags.mouth = ctx.flags.mouth or 0.2
	ctx.flags.mouthY = ctx.flags.mouthY or -0.74
	local last = segs[n]
	A.body = segs[mid].cf
	A.bodySize = segs[mid].size
	A.segs = segs
	setHead(A, head, hsz)
	A.tailBase = last.cf
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = last.cf.Position
	A.neck = CFrame.new(head.Position:Lerp(s1.cf.Position, 0.55))
	A.neckR = s1.size.X * 0.45
	A.hold = head.Position + V(0, -0.2, 0.4)
	A.wingRoot = s1.cf.Position + Vector3.new(s1.size.X * 0.5, 0.2, 0)
	A.wingScale = 0.9
	A.size = 2.4
	A.eyeSpread = 0.44
	A.eyeY = 0.16
	A.eyeScale = 1.2
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- an olm (likeness re-check 2026-12-04: the raised S of a snake read as stairs with the head perched
-- on top, the body off to one side of it): a long pale body of even thickness lying flat and centred
-- behind a flat head level with the back, the tail tapering off in a gentle curve to one side, four
-- tiny legs (small gills and a narrow snout come from the recipe)
local function olm(ctx: Ctx, A: Anatomy, hs: number)
	-- 2.2 long (2.6 before the Codex pet review 2026-12-10: at phone size the long body left the
	-- face 2.5 px eyes)
	local W, H, L = 0.92, 0.7, 2.2
	local lift = 0.24
	local by = lift + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.16, L * 0.02), Vector3.new(W * 0.8, H * 0.74, L * 0.9))
	local hsz = Vector3.new(1.12, 0.78, 1.0) * hs
	local head = T(0, by + 0.04, L / 2 + hsz.Z * 0.42)
	mass(ctx, "Head", "b", head, hsz)
	-- three tail links narrowing and sinking towards the ground, each turned a little further
	local segs = { { cf = body, size = size } }
	local at = V(0, by - 0.04, -L / 2 + 0.12)
	local links = { { w = 0.84, l = 0.8 }, { w = 0.67, l = 0.72 }, { w = 0.5, l = 0.64 } }
	local tail = {}
	for i, k in links do
		local yaw = math.rad(10 * i)
		local dir = Vector3.new(math.sin(yaw), -0.08, math.cos(yaw)).Unit
		local c = at + dir * (k.l / 2)
		local cf = CFrame.lookAt(c, c + dir)
		local sz = Vector3.new(W * k.w, H * k.w, k.l)
		table.insert(tail, box(ctx, if i == #links then "TailTip" else "Seg", "b", cf, sz))
		table.insert(segs, { cf = cf, size = sz })
		at = c + dir * (k.l / 2 - 0.14)
	end
	Kit.oneSided("winding_body", tail)
	-- four tiny legs, splayed a little, front pair under the shoulders and hind pair at the hips
	for _, f in { 1, -1 } do
		pair(function(s: number)
			local hip = V(s * W * 0.36, lift + 0.08, f * L * 0.33)
			local foot = V(s * (W * 0.5 + 0.18), 0.07, f * L * 0.33 + 0.06)
			seg(ctx, "Leg", "b", hip, foot, 0.17)
			table.insert(A.feet, CFrame.new(foot.X, 0, foot.Z))
		end)
	end
	A.body = body
	A.bodySize = size
	A.segs = segs
	setHead(A, head, hsz)
	A.tailBase = CFrame.new(at)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = at
	A.neck = CFrame.new(V(0, by, L / 2))
	A.neckR = W * 0.45
	A.hold = head.Position + V(0, -0.2, 0.7)
	A.wingRoot = V(W * 0.5, by + 0.2, L * 0.3)
	A.wingScale = 0.9
	A.size = L + hsz.Z + 1.6
	A.eyeSpread = 0.5
	A.eyeY = 0.2
	A.eyeScale = 1.05
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- a clockwork centipede (`p.centipede`, spec rev 148 batch B1, BST-02; docs/notes/BESTIARY-148.md §3):
-- a wind-up toy crawling low and straight. Its brass segments lie on the centre line (no winding in
-- the static pose, so every leg pair mirrors; the snake family's wave animates it), each a little
-- smaller towards the tail and set apart by a copper joint ring; one dark leg pair per segment,
-- splayed out to the ground; a round-faced head (a well-stepped mass) in front with big eyes and a
-- smile. The key and the gear plates on the middle segment and the antennae are fx (FxConstruct
-- wind_key, gear_plates; Fx antennae). Low and long on purpose (BST-00: a curled form made its Core
-- ice block too tall for the Forge seam metric, tests/SeamLayout.spec).
local function centipede(ctx: Ctx, A: Anatomy, n: number, hs: number)
	local lift = 0.22
	local gap = 0.12
	local segs = {}
	local f = 0 -- the front face of the next segment (forwards)
	for i = 1, n do
		local t = (i - 1) / (n - 1)
		local size = Vector3.new(1.12 - 0.24 * t, 0.8 - 0.16 * t, 0.8 - 0.12 * t)
		local c = f - size.Z / 2
		table.insert(segs, { cf = T(0, lift + size.Y / 2, c), size = size })
		f = c - size.Z / 2 - gap
	end
	local mid = math.ceil(n / 2)
	for i, sg in segs do
		box(ctx, if i == mid then "Body" else if i == n then "TailTip" else "Seg", "b", sg.cf, sg.size)
	end
	-- copper joint rings in the gaps, narrower than the segments and sunk into both
	for i = 1, n - 1 do
		local a, b = segs[i], segs[i + 1]
		-- pet z grows backwards: a's rear face, then b's front face behind it
		local aRear = a.cf.Position.Z + a.size.Z / 2
		local bFront = b.cf.Position.Z - b.size.Z / 2
		local at = CFrame.new(0, (a.cf.Position.Y + b.cf.Position.Y) / 2, (aRear + bFront) / 2)
		box(ctx, "Joint", "s", at, Vector3.new(b.size.X * 0.8, b.size.Y * 0.78, bFront - aRear + 0.2))
	end
	-- one leg pair per segment: from under the segment's flank out and down to the ground
	for _, sg in segs do
		local p = sg.cf.Position
		pair(function(s: number)
			local hip = Vector3.new(s * sg.size.X * 0.34, lift + 0.1, p.Z)
			local foot = Vector3.new(s * (sg.size.X / 2 + 0.32), 0.07, p.Z - 0.08)
			seg(ctx, "Leg", "a", hip, foot, 0.16)
			table.insert(A.feet, CFrame.new(foot.X, 0, foot.Z))
		end)
	end
	local s1 = segs[1]
	local hsz = Vector3.new(1.26, 1.04, 0.92) * hs
	local head = T(0, 0.14 + hsz.Y / 2, hsz.Z / 2 - 0.14)
	mass(ctx, "Head", "b", head, hsz, nil, 0.2)
	local last = segs[n]
	A.body = segs[mid].cf
	A.bodySize = segs[mid].size
	A.segs = segs
	setHead(A, head, hsz)
	A.tailBase = last.cf
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = last.cf.Position
	A.neck = CFrame.new(head.Position:Lerp(s1.cf.Position, 0.55))
	A.neckR = s1.size.X * 0.45
	A.hold = head.Position + V(0, -0.2, 0.6)
	A.wingRoot = s1.cf.Position + Vector3.new(s1.size.X * 0.5, 0.2, 0)
	A.wingScale = 0.9
	A.size = -f + hsz.Z
	-- eyes a little apart and a small smile between them (Codex blind eye review 2026-12-10: at 0.46
	-- and 0.36 the smile's ends met the eyes' lower inner corners)
	A.eyeSpread = 0.52
	A.eyeY = 0.12
	A.eyeScale = 1.45
	ctx.flags.mouth = ctx.flags.mouth or 0.25
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- A suspended train of six enamel drums. Each bright spindle extends under both shells
-- so the flyer can bank and flex without opening a seam. The tail rises above the visor
-- and bends across the card view, leaving daylight between the face and the rudder.
local function kilncoil(ctx: Ctx, A: Anatomy)
	local brass = Color3.fromRGB(246, 181, 74)
	local coal = Color3.fromRGB(39, 39, 60)
	local head = T(0, 1.42, 0)
	local hsz = Vector3.new(1.84, 1.54, 1.36)
	mass(ctx, "Head", "b", head, hsz, "shiny", 0.17)
	setHead(A, head, hsz)
	A.eyeScale, A.eyeSpread, A.eyeY = 1.04, 0.52, 0.125
	ctx.flags.eyeRim = ctx.pal.s
	ctx.flags.eyeFrameSnug = true
	box(ctx, "Firebox", coal, head * T(0, -0.34, 0.69), Vector3.new(1.01, 0.36, 0.18))
	box(ctx, "Hearth", "a", head * T(0, -0.34, 0.78), Vector3.new(0.8, 0.205, 0.09), "neon")
	pair(function(s: number)
		box(ctx, "Grille", brass, head * T(s * 0.146, -0.34, 0.82), Vector3.new(0.095, 0.29, 0.066), "shiny")
		local stack = head * T(s * 0.57, 0.93, -0.12) * R(-16, 0, -s * 13)
		box(ctx, "Stack", coal, stack, Vector3.new(0.38, 0.82, 0.42))
		box(ctx, "Lip", brass, stack * T(0, 0.3, 0), Vector3.new(0.48, 0.19, 0.52), "shiny")
	end)
	local path = {
		Vector3.new(0, 1.42, 0.44),
		Vector3.new(0.06, 1.02, 1.18),
		Vector3.new(0.36, 0.67, 2.05),
		Vector3.new(0.86, 0.78, 2.83),
		Vector3.new(1.24, 1.29, 3.46),
		Vector3.new(1.39, 1.96, 3.98),
		Vector3.new(1.23, 2.5, 4.54),
		Vector3.new(0.86, 2.8, 5.26),
	}
	local links = {}
	local first = #ctx.recs + 1
	for i = 1, 6 do
		local a, p, b = path[i], path[i + 1], path[i + 2]
		local r = 1.34 - i * 0.11
		local cf = CFrame.lookAt(p, p + a - b)
		local size = Vector3.new(r, r * 0.78, 0.72 - i * 0.035)
		table.insert(links, { cf = cf, size = size })
		box(ctx, if i == 3 then "Body" elseif i == 6 then "TailTip" else "Seg", "b", cf, size, "shiny")
		box(ctx, "Mantle", "s", cf, Vector3.new(0.77 * r, r, size.Z * 0.8))
		seg(ctx, "Spindle", "a", a:Lerp(p, 0.07), p:Lerp(a, 0.07), r * 0.57, "neon")
		if i % 2 == 1 then
			Kit.wedge(ctx, "Vent", brass, cf * T(0, r * 0.56, 0), Vector3.new(0.63 * r, 0.42 * r, 0.46), "shiny")
		end
	end
	local tail = links[6].cf
	for _, side in { -1, 1 } do
		local hinge = tail * R(0, side * 47, 0)
		Kit.wedge(ctx, "Vane", "s", hinge * T(0, 0, -0.72) * R(0, 180, side * 90), Vector3.new(0.31, 0.62, 1.33))
	end
	box(ctx, "Pilot", "a", tail * T(0, 0, -0.69), Vector3.new(0.28, 0.28, 1.29), "neon")
	for i = first, #ctx.recs do
		Kit.oneSided("winding_body", { ctx.recs[i].part })
	end
	A.segs = links
	A.body, A.bodySize = links[3].cf, links[3].size
	A.tailBase, A.tailTip = tail, (tail * T(0, 0, -1.335)).Position
	A.neck = CFrame.new(path[1])
	A.neckR = 0.36
	A.size = 6.4
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

function Plans.serpent(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	if p.kilncoil then
		kilncoil(ctx, A)
		return
	end
	if p.centipede then
		centipede(ctx, A, math.clamp(math.floor(num(p.segs, 5)), 4, 6), num(p.hs, 1))
		return
	end
	if p.curl then
		grub(ctx, A, math.clamp(math.floor(num(p.segs, 6)), 4, 8), num(p.hs, 1))
		return
	end
	if p.olm then
		olm(ctx, A, num(p.hs, 1))
		return
	end
	local n = math.clamp(math.floor(num(p.segs, 6)), 3, 12)
	local hs = num(p.hs, 1)
	local crawl = n <= 5
	local f = 0
	local segs = {}
	local prevD = 0
	for i = 1, n do
		local t = (i - 1) / (n - 1)
		local d = if crawl then 1.15 - 0.3 * t else 1.1 - 0.5 * t ^ 1.1
		if i > 1 then
			f -= (prevD + d) * 0.36
		end
		prevD = d
		local x = if crawl then 0.22 * math.sin(t * math.pi) else 0.55 * math.sin(t * math.pi * 1.7) * (1 - 0.3 * t)
		local y = d * 0.46
		if not crawl and i == 1 then
			y += 0.85
		elseif not crawl and i == 2 then
			y += 0.3
		end
		table.insert(segs, { cf = T(x, y, f), size = Vector3.new(d, d * 0.92, d * 1.05) })
	end
	local mid = math.ceil(n / 2)
	-- the body winds side to side behind the centred head (one-sided on purpose)
	for i, s in segs do
		Kit.oneSided("winding_body", { box(ctx, if i == mid then "Body" else "Seg", "b", s.cf, s.size) })
	end
	-- belly stripe under the raised neck so the underside reads lighter (`belly = "none"`: none, the
	-- Pearl Leviathan's plain teal neck, face round 3: a pale stripe under its closed face read as a bib
	-- from the front and as a pale block between head and neck from the side)
	local s1 = segs[1]
	if p.belly ~= "none" then
		belly(ctx, s1.cf, s1.size, s1.cf * T(0, -0.06, 0.2), s1.size * Vector3.new(0.76, 0.84, 0.72))
	end
	local last = segs[n]
	local tipPos = last.cf.Position + V(0, -last.size.Y * 0.12, -last.size.Z * 0.6)
	Kit.oneSided("winding_body", { seg(ctx, "TailTip", "b", last.cf.Position, tipPos, last.size.X * 0.55) })
	local hsz = Vector3.new(1.3, 1.05, 1.3) * hs
	local head = if crawl
		then T(segs[1].cf.Position.X, 0.55 * hs, 0.6 * hs)
		else T(0, s1.cf.Position.Y + 0.55, 0.42 + 0.1 * hs) * R(num(p.headPitch, -6), 0, 0)
	-- `headPitch`: the raised head's nose-down tilt in degrees (the Pearl Leviathan's is 0, face round 3:
	-- a tilted head over the square neck blocks read as a tilted stair from the side). `headCap`: the
	-- head is a slab with a cap stepped in on top and a flat underside, so no core passes through the
	-- slab (the Pearl Leviathan: no part of its head or neck passes through another)
	if p.headCap then
		local c = Kit.stepOf(hsz)
		box(ctx, "Head", "b", head * CFrame.new(0, -c / 2, 0), Vector3.new(hsz.X, hsz.Y - c, hsz.Z))
		local capH = c + 0.03
		box(
			ctx,
			"HeadCap",
			"b",
			head * CFrame.new(0, hsz.Y / 2 - capH / 2, 0),
			Vector3.new(hsz.X - 2 * c, capH, hsz.Z - 2 * c)
		)
	else
		mass(ctx, "Head", "b", head, hsz)
	end
	-- the lower jaw (owner 2026-12-06, Pearl Leviathan: "нижня щелепка завузька", the lower jaw is too
	-- narrow): under a raised head the pale part under the face was the neck's belly stripe (half the
	-- head's width) and, on the Pearl Leviathan, the pearl. A pale slab under the front of the head,
	-- JAW.w of its width, now reads as a jaw as wide as the head. Its top runs JAW.sink into the head's
	-- slab (no crevice under the bevel step), its sides and front stay inside the slab's (no shared
	-- plane), and its back half sinks into the first neck segment (it hangs on the body). An fx whose
	-- face has no separate jaw sets `noJaw` (cheek_fans: the Pearl Leviathan's closed face, snout and
	-- jaw one head shape; owner 2026-12-09, after its pearl and jaw failed two blind reviews: "remove
	-- that pearl altogether").
	if not crawl and not ctx.flags.noJaw then
		local step = Kit.stepOf(hsz)
		local jsz = Vector3.new(hsz.X * JAW.w, hsz.Y * JAW.h, hsz.Z * JAW.l)
		local top = -hsz.Y / 2 + step + JAW.sink
		local front = hsz.Z / 2 - JAW.back
		box(ctx, "Jaw", "s", head * T(0, top - jsz.Y / 2, front - jsz.Z / 2), jsz)
	end
	if p.finned then
		pair(function(s: number)
			local root = Kit.surf(head, hsz, V(s, 0.2, -0.3))
			plate(
				ctx,
				"HeadFin",
				"s",
				root - V(s * 0.06, 0, 0),
				root + V(s * 0.45, 0.5, -0.4),
				Vector3.new(s, 0, 0.3),
				0.48,
				0.1
			)
		end)
	end
	if p.fishTail then
		pair(function(s: number)
			Kit.oneSided("winding_body", {
				plate(ctx, "TailFin", "s", tipPos, tipPos + V(s * 0.7, 0.35, -0.55), Vector3.yAxis, 0.5, 0.12),
			})
		end)
	end
	if p.legs then
		for _, i in { 2, n - 1 } do
			local sg = segs[i]
			pair(function(s: number)
				local hip = sg.cf.Position + Vector3.new(s * sg.size.X * 0.35, -sg.size.Y * 0.15, 0)
				local foot = Vector3.new(hip.X + s * 0.35, 0.09, hip.Z - 0.12)
				Kit.oneSided("winding_body", { seg(ctx, "Leg", "b", hip, foot, 0.2) })
				table.insert(A.feet, CFrame.new(foot))
			end)
		end
	end
	A.body = segs[mid].cf
	A.bodySize = segs[mid].size
	A.segs = segs
	setHead(A, head, hsz)
	A.tailBase = CFrame.new(tipPos)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = tipPos
	A.neck = CFrame.new(head.Position:Lerp(s1.cf.Position, 0.55))
	A.neckR = s1.size.X * 0.45
	A.hold = head.Position + V(0, -0.85, 0.5)
	A.wingRoot = s1.cf.Position + Vector3.new(s1.size.X * 0.5, 0.2, 0)
	A.wingScale = 0.9
	A.size = -f + 2
	A.eyeSpread = 0.48
	A.eyeY = 0.12
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- insect anchors every form shares
local function insectAnchors(ctx: Ctx, A: Anatomy, body: CFrame, size: Vector3, head: CFrame, hsz: Vector3)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.8, -1.25)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.neck = T(0, 0.9, 1.05)
	A.neckR = 0.42
	A.hold = V(0, 0.6, 1.9)
	A.wingRoot = V(0.5, 1.3, 0.4)
	A.wingScale = 1
	A.size = 3
	A.eyeSpread = 0.56
	A.eyeY = 0.08
	A.eyeScale = 1.3
	ctx.flags.eyeBg = ctx.pal.a
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- A wing frame (Kit.wingFrame) placed by its seat (owner report 2026-12-09: the Honey Queen's wings
-- ran through its body). `seat` (the right side's; side `s` mirrors it) is where the wing's root
-- touches the body, a hair deep: the leading edge's inner end, on its face towards `toward` (the right
-- side's; default -X, in towards the body). Returns the frame and that seat, the hinge the flap
-- (PetAnim) turns the wing about: the seat stays put, and a wing hanging out and away from it never
-- swings into the body (tests/PetAnimAudit AUD-6).
local function seatedWing(
	seat: Vector3,
	s: number,
	along: Vector3,
	hang: Vector3,
	thick: number,
	toward: Vector3?
): (CFrame, Vector3)
	local m = Vector3.new(s, 1, 1)
	local half = Kit.wingFrame(Vector3.zero, s, along, hang).ZVector * thick / 2
	if half:Dot((toward or -Vector3.xAxis) * m) < 0 then
		half = -half
	end
	local at = Vector3.new(s * math.abs(seat.X), seat.Y, seat.Z)
	return Kit.wingFrame(at - half, s, along, hang), at
end

-- The luna moth's wing folds (degrees, see Plans.insect): the forewing's outer triangle and the hindwing
-- with its tail hang down this much off the inner forewing panel's plane, which hangs back LUNA_DROOP.
local LUNA_TIP, LUNA_HIND, LUNA_DROOP = 25, 25, 20

-- A wing frame (Kit.wingFrame, side `s`) bent along a fold line: turned `deg` about the line through
-- `at` (wing-frame coordinates) along `axis` (the frame's X or Y), so the part of the wing past the
-- line hangs down off the frame's plane (the underside, -Z on the right wing and +Z on the mirrored
-- left one; the mirror pair stays exact). The line runs along the underside face (`thick` across the
-- wing), so the two panels meet there and never overlap; the upper face opens a notch thick x
-- sin(deg) wide along the fold (0.016 studs on the Starlight Moth at its world size).
local function foldedWing(frame: CFrame, s: number, at: Vector3, axis: Vector3, deg: number, thick: number): CFrame
	local hinge = at + Vector3.new(0, 0, -s * thick / 2)
	return frame * CFrame.new(hinge) * CFrame.fromAxisAngle(axis, s * math.rad(deg)) * CFrame.new(-hinge)
end

-- `bee` (spec rev 148, BST-06: the Honey Queen): a plush bee, not a beetle. A round gold abdomen
-- (`b`) ringed by two dark stripes (`a`), a fluffy cream ruff (`s`, the thorax) between it and a big
-- round gold head with the face on its front, six short dark legs tucked under, and two clear
-- cream wings a side (`s`, glass) raised in a tall V over the back: a large forewing (a panel and a
-- rounded tip) and a smaller hindwing behind it, edge to edge in one plane, as the moth's are.
local function bee(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local hs = num(p.hs, 1)
	local body = T(0, 1.0, -0.5)
	local size = Vector3.new(1.55, 1.4, 1.5)
	mass(ctx, "Body", "b", body, size, nil, 0.09)
	-- the stripes: thin dark rings standing just proud of the abdomen's outline, one a third of the
	-- way back and one two thirds, so gold shows between them and at the tail
	for _, f in { -0.34, -0.82 } do
		box(ctx, "Stripe", "a", T(0, 1.0, f), Vector3.new(size.X + 0.09, size.Y + 0.09, 0.24))
	end
	-- the ruff: wider than the head, so it frames the face from the front and reads as fur, not a neck
	mass(ctx, "Thorax", "s", T(0, 1.02, 0.36), Vector3.new(1.62, 1.22, 0.56))
	local hsz = Vector3.new(1.42, 1.26, 1.05) * hs
	local head = T(0, 1.16, 1.0)
	mass(ctx, "Head", "b", head, hsz)
	-- six short legs under the ruff and the front of the abdomen, the feet just apart
	for _, f in { 0.42, 0.06, -0.3 } do
		pair(function(s: number)
			seg(ctx, "Leg", "a", V(s * 0.34, 0.52, f), V(s * 0.62, 0.07, f + 0.1), 0.15)
			table.insert(A.feet, T(s * 0.62, 0, f + 0.1))
		end)
	end
	-- the wings, seated on the shoulders (owner report 2026-12-09: rooted 0.12 under the abdomen's
	-- top at x 0.3, their inner panels ran through the abdomen and its stripes). Each wing's root sits
	-- on the abdomen's top step at its outer edge, 0.02 behind the ruff, and the wing hangs back, down
	-- and out from there past the stripes' sides, so it touches the body only at that seat
	-- (seatedWing: the seat is the hinge the flap turns it about)
	local raise, sweep, twist = 52, 14, 58
	local t = math.rad(twist)
	local thick = 0.1
	local slab = Kit.steps(size, Kit.stepOf(size, 0.09))
	local seat = V(slab.X / 2 - 0.01, 1.0 + slab.Y / 2 - 0.01, 0.36 - 0.56 / 2 - 0.02)
	-- big for a bee (the Epic's regal wings; the commons' moth wings are a little longer, never wider)
	local span, chord = 1.95, 1.05
	local inner = span * 0.58
	local hindSpan, hindChord = 1.25, 0.65
	pair(function(s: number)
		local along, hang = Kit.spread(raise, sweep), Vector3.new(0, -math.cos(t), math.sin(t))
		local frame, hinge = seatedWing(seat, s, along, hang, thick)
		local parts = {
			Kit.wingBox(ctx, "Wing", "s", frame, 0, inner, -chord, 0, thick, "glass"),
			Kit.wingTri(ctx, "WingTip", "s", frame, inner, 0, span - inner, -chord, thick, "glass"),
			Kit.wingBox(ctx, "WingLow", "s", frame, 0, hindSpan, -chord - hindChord, -chord, thick, "glass"),
		}
		Kit.rig(ctx, Kit.wingGroup(s), hinge, parts)
		local x, y = frame.XVector * s, frame.ZVector * s
		local centre = frame * Vector3.new(inner / 2, -chord / 2, 0)
		table.insert(
			A.wingFrames,
			{ cf = CFrame.fromMatrix(centre, x, y, x:Cross(y)), size = Vector3.new(inner, thick, chord) }
		)
	end)
	insectAnchors(ctx, A, body, size, head, hsz)
	-- the face is gold: plain dark eyes (no cream frame) and a small smile
	ctx.flags.eyeBg = ctx.pal.b
	ctx.flags.mouth = ctx.flags.mouth or 0.42
	A.eyeScale = 1.2
	A.eyeSpread = 0.5
	A.size = 2.8
end

-- insect: beetle (wing cases) or moth (big wings) ------------------------------------------------------
-- Rev 148 (BST-06) options, off by default (every earlier insect builds as before): `bee` (above);
-- `headLift` raises a beetle's head (studs); `ball` (the Glowball Scarab) is the side of a block the
-- beetle pushes: the block stands on the ground in front of it, the head lifts clear over its back
-- edge, a low prothorax leans into it, the forelegs reach down with their feet on its back face, and
-- the plan records it (`ctx.flags.ballAt`, `ballSize`) for the fx that builds it.
function Plans.insect(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	if p.bee then
		bee(ctx, A)
		return
	end
	local bw, hs = num(p.bw, 1), num(p.hs, 1)
	local ball = num(p.ball, 0)
	-- "moth": wings spread flat; "moth_up": raised in a tall V like a resting butterfly; "luna":
	-- broad soft wings spread almost flat on a fuzzy thorax (see below)
	local upright = p.wings == "moth_up"
	local luna = p.wings == "luna"
	local moth = p.wings == "moth" or upright or luna
	-- a luna's abdomen lies level, its front under the thorax, where the wings root on it
	local body = if luna then T(0, 0.85, -0.05) else T(0, 0.85, -0.3) * R(-6, 0, 0)
	-- (blind re-check 3, 2026-12-05: a long thin abdomen read as a dragonfly's) short and plump,
	-- tucked under the wings
	local size = if luna
		then Vector3.new(1.05, 0.95, 1.15)
		elseif moth then Vector3.new(1.1, 0.95, 1.9)
		else Vector3.new(1.7 * bw, 1.0, 1.9)
	mass(ctx, "Body", "b", body, size)
	-- `fluff`: a luna moth's furry pale thorax, broader than the head and standing out round it,
	-- the legs rooted under it (likeness re-check 2026-12-04: a thorax in the head's colour made
	-- the legs come out of the head, and the body hid under the wings). A stepped mass, so the fur
	-- reads round, standing in front of the wings' leading edges like a collar (blind re-check 2,
	-- 2026-12-04: a plain box under the raised wings stuck up through them as a white sliver)
	local fluff = p.fluff == true
	if fluff then
		-- its top well above the wings' leading edges, so no thin strip of fur shows over them
		mass(ctx, "Thorax", ctx.pal.s:Lerp(Color3.new(1, 1, 1), 0.78), T(0, 1.1, 0.86), Vector3.new(1.4, 1.2, 1.1))
	else
		box(ctx, "Thorax", "a", T(0, 0.82, 0.74), Vector3.new(1.0, 0.76, 0.72))
	end
	local hsz = Vector3.new(1.05, 0.9, 0.85) * hs
	local head = if luna then T(0, 1.25, 1.55) else T(0, 0.95 + num(p.headLift, 0), 1.3)
	mass(ctx, "Head", "a", head, hsz)
	-- the pushed block (`ball`): on the ground in front of the beetle, clear of the face (review round
	-- 1: a block tucked under the chin read as a yellow beak; round 2: one pressed against the face
	-- read as carried in the mouth), its back a little under the raised head, its top below the head
	-- with a gap. The beetle leans its chest into it: a low prothorax (a second Thorax, so a body part)
	-- runs from the thorax forwards under the head into the block's back, so the block rides the body
	-- in the rig (it overlaps nothing else as deeply; the forelegs only touch it)
	local ballF = 1.3 + hsz.Z / 2 + ball / 2 - 0.22
	if ball > 0 then
		ctx.flags.ballAt = T(0, ball / 2, ballF)
		ctx.flags.ballSize = ball
		local back = ballF - ball / 2
		-- (narrower than the forelegs' stance, so their inner faces never lie flush with its sides)
		box(ctx, "Thorax", "a", T(0, 0.58, (1.0 + back + 0.15) / 2), Vector3.new(0.54, 0.5, back + 0.15 - 1.0))
	end
	local legF: { number } = if fluff then { 1.12, 0.86, 0.6 } else { 0.95, 0.6, 0.25 }
	for i, f in legF do
		local footF = if fluff then ({ 1.32, 0.86, 0.42 })[i] else ({ 1.35, 0.4, -0.75 })[i]
		local root = if fluff then V(0.5, 0.72, f) else V(0.42, 0.66, f)
		-- a fluffy moth's legs short and tucked in under the thorax (blind re-check 2, 2026-12-04:
		-- long splayed legs read as a spider's; blind re-check 3, 2026-12-05: still too long). Their
		-- roots sit 0.1 deeper in the thorax (pet animation audit 2026-12-05: the hind legs' root
		-- ends swung out of its back while walking)
		local footX, footY = if fluff then 0.78 else 1.3, 0.07
		if ball > 0 and i == 1 then
			-- the forelegs push the block: reaching forwards and down from under the head, each foot
			-- on the block's back face low down, near its sides, just touching it (a deeper foot would
			-- carry the block in the rig)
			-- (angled in from the shoulder, so no leg face lies flush with the thorax's side)
			footX, footY, footF = ball * 0.3, ball * 0.3, ballF - ball / 2 - 0.035
		end
		pair(function(s: number)
			seg(ctx, "Leg", "a", V(s * root.X, root.Y, f), V(s * footX, footY, footF), 0.15)
			table.insert(A.feet, T(s * footX, 0, footF))
		end)
	end
	if luna then
		-- blind re-check 2 (2026-12-04: narrow pointed wings raised in a V read as a dragon's or a
		-- bat's; blind re-check 3, 2026-12-05: narrow wings spread flat, seen edge on from the front
		-- and the side, and stepped tips read as a dragonfly's slats): a luna moth's broad swept wings,
		-- raised a little and hanging back and down like a shallow tent, so their area shows from
		-- the front, the side and above. Each wing is a broad forewing (an inner panel and a swept
		-- triangle out to the apex), a rounded hindwing (a panel and a triangle) and (`tails`) one
		-- long tail off the hindwing, all edge to edge in one plane. Rooted just behind the furry
		-- thorax (which stands in front of the leading edges), the panels running down into the
		-- abdomen, so the roots are broad.
		-- (round 4 render: wings hanging back at 28 degrees showed from the side as a sail and a
		-- spike) raised 35 degrees and hanging back and down at 40, so they face the front more and
		-- the tails hang
		-- (owner report 2026-12-09, the Honey Queen's wings through its body: rooted at x 0.32 they hung
		-- 0.07 into the abdomen) each wing seated on the furry thorax's back face (forwards 0.86 - 1.1 / 2),
		-- its root's front edge a hair in, at x 0.42, so the panels hang out and down past the abdomen's
		-- sides (seatedWing)
		local c, hc = 1.1, 0.85
		local seat = V(0.42, 1.42, 0.86 - 1.1 / 2 + 0.01)
		local hind: Kit.Paint = if Kit.lum(ctx.pal.b) < 0.25 then ctx.pal.s:Lerp(ctx.pal.b, 0.2) else "b"
		local droop = math.rad(LUNA_DROOP)
		-- (Studio QA 2026-12-09: in the 3/4 and side views a wing seen edge on read as a stick across
		-- the head and body) each wing is bent like soft cloth, not one flat plate: a flat wing is edge
		-- on from every view in its plane, a whole ring of views (the front at 40 degrees up, the card's
		-- 3/4 view of the far wing, the side along the leading edge), a bent one only along its fold
		-- lines. The forewing's outer triangle folds down LUNA_TIP degrees along the inner panel's outer
		-- edge and the hindwing with its tail LUNA_HIND degrees along its seam with the forewing
		-- (tools/sim/wing_view_probe.luau: views under 15 % face 285 of 1,728 per wing -> 49). The
		-- inner forewing hangs back at LUNA_DROOP (was 40), so the hindwing hangs at 45 and its tail
		-- clears the ground by 0.28 studs at rest (was 0.17): the full 10 degree down flap never sinks it
		-- into the floor (at a 25 droop it cleared 0.05 and the fit cut the flap to 1 degree; at 40 a
		-- folded hindwing stood the pet on its tails).
		pair(function(s: number)
			local along, hang = Kit.spread(35, 0), Vector3.new(0, -math.sin(droop), math.cos(droop))
			local frame, hinge = seatedWing(seat, s, along, hang, 0.12, -Vector3.zAxis)
			local tipFrame = foldedWing(frame, s, Vector3.new(0.95, 0, 0), Vector3.yAxis, LUNA_TIP, 0.12)
			local hindFrame = foldedWing(frame, s, Vector3.new(0, -c, 0), Vector3.xAxis, LUNA_HIND, 0.12)
			local parts = {
				Kit.wingBox(ctx, "Wing", "s", frame, 0, 0.95, -c, 0, 0.12),
				Kit.wingTri(ctx, "WingTip", "s", tipFrame, 0.95, 0, 1.1, -c, 0.12),
				Kit.wingBox(ctx, "WingLow", hind, hindFrame, 0, 0.75, -c - hc, -c, 0.12),
				Kit.wingTri(ctx, "WingLowTip", hind, hindFrame, 0.75, -c, 0.45, -hc, 0.12),
			}
			if p.tails then
				table.insert(parts, Kit.wingTri(ctx, "WingTail", hind, hindFrame, 0.75, -c - hc, -0.4, -1.3, 0.12))
			end
			Kit.rig(ctx, Kit.wingGroup(s), hinge, parts)
			-- the forewing for the markings: X out along the span (times the side, as the markings
			-- mirror by it), Y the wing's normal, Z across the chord; the panel x 0..1.9, y -c..0. Its
			-- outer half (x times the side > 0) is the folded tip: `fold` turns a marking there down
			-- with it, about the fold line (the panel's centre line across the chord) on the underside
			local x, y = frame.XVector * s, frame.ZVector * s
			local centre = frame * Vector3.new(0.95, -c / 2, 0)
			local under = CFrame.new(0, -0.06, 0)
			table.insert(A.wingFrames, {
				cf = CFrame.fromMatrix(centre, x, y, x:Cross(y)),
				size = Vector3.new(1.9, 0.12, c),
				fold = under * CFrame.Angles(0, 0, -s * math.rad(LUNA_TIP)) * under:Inverse(),
			})
		end)
	elseif moth then
		-- one flat wing a side rooted on the thorax (owner report 2026-12-04: the fore and hind wings
		-- were two slabs at different angles, the dark one showing under the light one): a forewing
		-- (an inner panel and a pointed tip) and a smaller hindwing behind it (the same), all edge to
		-- edge in one plane. "moth" spreads them in a low V; "moth_up" raises them in a tall V.
		-- (owner report 2026-12-09, the Honey Queen's wings through its body: rooted at x 0.4 inside the
		-- abdomen, the inner panels ran 0.3 deep through it) each wing seated on the shoulder: its root on
		-- the abdomen's top step at its outer edge, just behind the thorax, the wing hanging out, back
		-- and down past the abdomen's side (seatedWing)
		local raise, sweep, twist = if upright then 56 else 30, if upright then 8 else -6, if upright then 60 else 62
		local slab = Kit.steps(size, Kit.stepOf(size))
		local edge = body * Vector3.new(slab.X / 2 - 0.01, slab.Y / 2 - 0.01, 0)
		-- slid along the (pitched) abdomen's step edge to 0.02 behind the thorax's back face (forwards
		-- 0.74 - 0.72 / 2)
		local behind = -(0.74 - 0.72 / 2 - 0.02)
		local seat = edge + body.ZVector * ((behind - edge.Z) / body.ZVector.Z)
		local t = math.rad(twist)
		local span, chord = if upright then 1.95 else 2.05, if upright then 1.2 else 1.15
		local inner = span * 0.55
		local hindSpan, hindChord = span * 0.68, 0.8
		local hindIn = hindSpan * 0.6
		-- the hindwing a shade darker than the forewing, never a near-black slab
		local hind: Kit.Paint = if Kit.lum(ctx.pal.b) < 0.25 then ctx.pal.s:Lerp(ctx.pal.b, 0.2) else "b"
		pair(function(s: number)
			local along, hang = Kit.spread(raise, sweep), Vector3.new(0, -math.cos(t), math.sin(t))
			local frame, hinge = seatedWing(seat, s, along, hang, 0.12)
			local parts = {
				Kit.wingBox(ctx, "Wing", "s", frame, 0, inner, -chord, 0, 0.12),
				Kit.wingTri(ctx, "WingTip", "s", frame, inner, 0, span - inner, -chord, 0.12),
				Kit.wingBox(ctx, "WingLow", hind, frame, 0, hindIn, -chord - hindChord, -chord, 0.12),
				Kit.wingTri(ctx, "WingLowTip", hind, frame, hindIn, -chord, hindSpan - hindIn, -hindChord, 0.12),
			}
			if p.tails then
				-- a luna moth's long hindwing tail (likeness review 2026-12-04: without it the moth read
				-- as a butterfly): a long narrow triangle hanging on from the hindwing's lower outer
				-- corner, edge to edge with it, tapering to a point
				local y0 = -chord - hindChord
				table.insert(parts, Kit.wingTri(ctx, "WingTail", hind, frame, hindIn, y0, -0.42, -1.3, 0.12))
			end
			Kit.rig(ctx, Kit.wingGroup(s), hinge, parts)
			-- the forewing's inner panel for the markings (eye spots, constellations): X out along the
			-- span (times the side, as the markings mirror by it), Y the face that looks up or outwards
			local x, y = frame.XVector * s, frame.ZVector * s
			local centre = frame * Vector3.new(inner / 2, -chord / 2, 0)
			table.insert(
				A.wingFrames,
				{ cf = CFrame.fromMatrix(centre, x, y, x:Cross(y)), size = Vector3.new(inner, 0.12, chord) }
			)
		end)
	end
	insectAnchors(ctx, A, body, size, head, hsz)
end

-- bird: chunky body, big head on top, folded wings, two legs ------------------------------------------
function Plans.bird(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bl, bh, bw, hs, ll = num(p.bl, 1), num(p.bh, 1), num(p.bw, 1), num(p.hs, 1), num(p.ll, 1)
	local legH = 0.45 * ll
	local W, H, L = 1.4 * bw, 1.3 * bh, 1.6 * bl
	local by = legH + H * 0.48
	local body = T(0, by, 0) * R(6, 0, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.1, L * 0.18), Vector3.new(W * 0.72, H * 0.7, L * 0.7))
	local hsz = Vector3.new(1.25, 1.15, 1.15) * hs
	local head = T(0, by + H * 0.5 + hsz.Y * 0.28, L * 0.26)
	mass(ctx, "Head", "b", head, hsz)
	if not ctx.flags.wings then
		-- folded on the flank: a darker covert, accent flight feathers and a pointed tip over the tail
		local covert = ctx.pal.b:Lerp(ctx.pal.a, 0.35)
		Kit.foldedWings(
			ctx,
			-body.LookVector,
			Vector3.new(W * 0.5, by + H * 0.3, -L * 0.3),
			{ length = L * 0.78, height = H * 0.6, tip = 0.3 },
			covert,
			"a"
		)
	end
	pair(function(s: number)
		post(ctx, "Leg", "a", s * 0.3, -0.02, 0.06, by - H * 0.3, 0.16)
		local foot = T(s * 0.3, 0.05, 0.16)
		box(ctx, "Foot", "a", foot, Vector3.new(0.34, 0.1, 0.5))
		table.insert(A.feet, foot)
	end)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, by + H * 0.1, -L * 0.5)
	A.tailScale = 0.85
	A.tailMode = "air"
	A.neck = T(0, by + H * 0.42, L * 0.24)
	A.neckR = hsz.X * 0.4
	A.hold = V(0, by - H * 0.1, L * 0.6)
	A.wingRoot = V(W * 0.5, by + H * 0.25, 0)
	A.wingScale = if p.big then 1.35 else 1
	A.size = L + hsz.Z * 0.5
	A.eyeScale = 1.1
	A.eyeSpread = 0.5
	A.eyeY = 0.12
	A.defaults = { ears = "none", tail = "stub", snout = "beak" }
end

-- fish: tall flat body, forked tail, fins -----------------------------------------------------------
function Plans.fish(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bl, bh, bw = num(p.bl, 1), num(p.bh, 1), num(p.bw, 1)
	local W, H, L = 1.0 * bw, 1.4 * bh, 2.1 * bl
	local by = H * 0.5 + 0.05
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.22, L * 0.05), Vector3.new(W * 0.86, H * 0.6, L * 0.8))
	local root = V(0, by, -L * 0.42)
	plate(ctx, "TailFin", "a", root + V(0, H * 0.05, 0), V(0, by + H * 0.5, -L * 0.74), Vector3.xAxis, 0.55, 0.14)
	plate(ctx, "TailFin", "a", root - V(0, H * 0.05, 0), V(0, by - H * 0.42, -L * 0.7), Vector3.xAxis, 0.5, 0.14)
	if not ctx.flags.dorsal then
		plate(
			ctx,
			"Dorsal",
			"a",
			V(0, by + H * 0.42, L * 0.12),
			V(0, by + H * 0.68, -L * 0.15),
			Vector3.xAxis,
			0.46,
			0.12
		)
	end
	pair(function(s: number)
		plate(
			ctx,
			"Fin",
			"a",
			V(s * W * 0.45, by - H * 0.12, L * 0.18),
			V(s * (W * 0.5 + 0.45), by - H * 0.3, -L * 0.02),
			Vector3.yAxis,
			0.34,
			0.1
		)
	end)
	-- the mouth is a marking every variant keeps (crystal turned it as see-through as the face)
	box(ctx, "Lips", ctx.flags.lips or "a", T(0, by - H * 0.12, L * 0.5 + 0.04), Vector3.new(0.34, 0.2, 0.14), "mark")
	setBody(A, body, size)
	setHead(A, T(0, by + H * 0.05, L * 0.26), Vector3.new(W, H * 0.8, L * 0.5))
	A.tailBase = CFrame.new(root)
	A.tailScale = 0.7
	A.tailMode = "none"
	A.tailTip = V(0, by, -L * 0.72)
	A.neck = T(0, by, L * 0.2)
	A.neckR = H * 0.4
	A.hold = V(0, by - H * 0.2, L * 0.62)
	A.wingRoot = V(W * 0.5, by, L * 0.1)
	A.wingScale = 0.8
	A.size = L
	A.eyeMode = "side"
	A.eyeScale = 1.3
	A.eyeY = 0.28
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- whale: big blocky body, tail stalk with flukes ------------------------------------------------------
-- `sky`: a sky whale (blind re-check 3, 2026-12-05: a long box hull with a stepped rump and a small
-- tail read as a submarine). A deep body for the front two thirds, its head a little lower than the
-- back with the brow sloping down to it; the back third tapering in one slope above and one below
-- to a short tail stock; two broad flukes swept back from the stock, tips raised.
local function skyWhale(ctx: Ctx, A: Anatomy, W: number, H: number, L: number)
	local by = H * 0.5
	local front, back = L * 0.5, -L * 0.16
	local snoutL = 0.62
	local Lb = front - snoutL - back
	local body = T(0, by, back + Lb / 2)
	local size = Vector3.new(W, H, Lb)
	local c = Kit.stepOf(size)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.24, back + Lb * 0.56), Vector3.new(W * 0.84, H * 0.56, Lb * 0.8))
	-- the head: a lower block run 0.3 into the body (a second Body mass, so the eyes and the smile
	-- land on its front), and a brow wedge on it rising back to the top of the body
	-- (its underside 0.06 over the body's, so the two never share a plane)
	local hH, hW, hY = H * 0.8, W * 0.94, 0.06
	local hL = snoutL + 0.3
	local headAt = T(0, hY + hH / 2, front - hL / 2)
	local headSize = Vector3.new(hW, hH, hL)
	mass(ctx, "Body", "b", headAt, headSize)
	local hc = Kit.stepOf(headSize)
	local browW = W - 2 * c - 0.12
	local browF, browB = front, front - snoutL - c - 0.06
	local browBottom = hY + hH - 0.04
	Kit.wedge(
		ctx,
		"Brow",
		"b",
		T(0, (browBottom + H) / 2, (browF + browB) / 2),
		Vector3.new(math.min(browW, hW - 2 * hc - 0.1), H - browBottom, browF - browB)
	)
	-- the tapering back third: a stock running from inside the body to the flukes, one wedge over it
	-- falling from the back to the stock and one under it rising from the belly line. Both start just
	-- inside the core's end (their tall faces 0.06 into it), level with its top and bottom, and are
	-- a little narrower than the core, so the hull runs on into the taper without a step
	local stockH, stockW = H * 0.34, W * 0.36
	local stockY = by + H * 0.06
	local tailEnd = -L * 0.5
	local taperF, taperB = back + c + 0.06, tailEnd + 0.36
	local taperL = taperF - taperB
	local taperZ = (taperF + taperB) / 2
	box(
		ctx,
		"TailStalk",
		"b",
		T(0, stockY, (back + c + 0.1 + tailEnd) / 2),
		Vector3.new(stockW, stockH, back + c + 0.1 - tailEnd)
	)
	local rearW = W - 2 * c - 0.1
	-- between the two slopes, as wide as they are, so no slit shows along the flanks
	box(ctx, "Rump", "b", T(0, stockY, taperZ), Vector3.new(rearW, stockH - 0.08, taperL))
	local topH = H - (stockY + stockH / 2 - 0.04)
	Kit.wedge(
		ctx,
		"Rump",
		"b",
		CFrame.fromMatrix(V(0, H - topH / 2, taperZ), -Vector3.xAxis, Vector3.yAxis, -Vector3.zAxis),
		Vector3.new(rearW, topH, taperL)
	)
	local lowH = stockY - stockH / 2 + 0.04
	Kit.wedge(
		ctx,
		"Rump",
		"b",
		CFrame.fromMatrix(V(0, lowH / 2, taperZ), Vector3.xAxis, -Vector3.yAxis, -Vector3.zAxis),
		Vector3.new(rearW, lowH, taperL)
	)
	-- flukes: a flat right triangle a side, its right angle at the notch in the middle of the stock's
	-- end: one leg (the trailing edge) out to the tip, swept back, and one forwards into the stock
	-- (square to it, so it leans out a little and the two flukes meet only at the notch); the
	-- leading edge runs from inside the stock out to the tip
	local sweep = math.rad(12)
	local fwd, span = 1.0, 1.65
	local notch = V(0, stockY, tailEnd)
	pair(function(s: number)
		local toTip = Vector3.new(s * math.cos(sweep), 0, math.sin(sweep))
		local toRoot = Vector3.new(s * math.sin(sweep), 0, -math.cos(sweep))
		local root = notch + toRoot * fwd
		local tip = notch + toTip * span
		-- the Wedge's right angle (its bottom back edge) at the notch: local +Y up the forward leg,
		-- local -Z out along the trailing edge; its thickness (X) across the fluke
		local y, z = toRoot, -toTip
		local cf = CFrame.fromMatrix((root + tip) / 2, y:Cross(z), y, z)
		Kit.wedge(ctx, "Fluke", "b", cf, Vector3.new(0.24, fwd, span))
	end)
	pair(function(s: number)
		plate(
			ctx,
			"Flipper",
			"b",
			V(s * W * 0.45, by - H * 0.22, back + Lb * 0.62),
			V(s * (W * 0.5 + 0.65), by - H * 0.44, back + Lb * 0.4),
			Vector3.yAxis,
			0.46,
			0.14
		)
	end)
	setBody(A, body, size)
	setHead(A, T(0, hY + hH * 0.5, front - L * 0.22), Vector3.new(hW, hH, L * 0.44))
	A.tailBase = CFrame.new(V(0, stockY, tailEnd))
	A.tailScale = 0.9
	A.tailMode = "none"
	A.tailTip = V(0, stockY, tailEnd)
	A.neck = T(0, by, front - L * 0.35)
	A.neckR = H * 0.45
	A.hold = V(0, by - H * 0.1, front + 0.5)
	A.wingRoot = V(W * 0.5, by + H * 0.2, 0)
	A.wingScale = 1.1
	A.size = L + 1
	A.eyeMode = "side"
	A.eyeScale = 0.95
	A.eyeY = 0.16
	-- even frames, and eyes a little higher over a smaller, lower smile (Codex blind eye review
	-- 2026-12-10: the guard grew the frames' outer sides, and the smile's ends nicked their lower
	-- inner corners; eyeY was 0.12, the smile 0.7 wide at -0.6)
	ctx.flags.eyeFrameSnug = true
	ctx.flags.mouth = 0.5
	ctx.flags.mouthY = -0.7
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

function Plans.whale(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bl, bh, bw = num(p.bl, 1), num(p.bh, 1), num(p.bw, 1)
	if p.sky then
		skyWhale(ctx, A, 1.9 * bw, 1.78 * bh, 3.1 * bl)
		return
	end
	local round = p.round == true
	local W = (if round then 2.1 else 1.9) * bw
	local H = (if round then 1.85 else 1.65) * bh
	local L = (if round then 2.8 else 3.1) * bl
	local by = H * 0.5
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, L)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, by - H * 0.22, L * 0.06), Vector3.new(W * 0.84, H * 0.6, L * 0.84))
	local s0, s1 = V(0, by + H * 0.05, -L * 0.4), V(0, by + H * 0.3, -L * 0.64)
	-- `taper`: a stepped-in rump between the body and the tail stock and broader flukes, so the body
	-- narrows to a distinct tail (likeness review 2026-12-04: a deep box ending in a small tail)
	local taper = p.taper == true
	if taper then
		mass(ctx, "Rump", "b", T(0, by + H * 0.06, -L * 0.5), Vector3.new(W * 0.72, H * 0.72, L * 0.3))
		s0, s1 = V(0, by + H * 0.08, -L * 0.6), V(0, by + H * 0.22, -L * 0.8)
	end
	local fluke, flukeW = if taper then 1.25 else 0.95, if taper then 0.72 else 0.55
	seg(ctx, "TailStalk", "b", s0, s1, H * (if taper then 0.32 else 0.4))
	pair(function(s: number)
		plate(ctx, "Fluke", "b", s1, s1 + V(s * fluke, 0.12, -0.42), Vector3.yAxis, flukeW, 0.16)
		plate(
			ctx,
			"Flipper",
			"b",
			V(s * W * 0.45, by - H * 0.2, L * 0.18),
			V(s * (W * 0.5 + 0.6), by - H * 0.42, -L * 0.02),
			Vector3.yAxis,
			0.44,
			0.14
		)
	end)
	local hsz = Vector3.new(W, H * 0.9, L * 0.45)
	setBody(A, body, size)
	setHead(A, T(0, by + H * 0.06, L * 0.3), hsz)
	A.tailBase = CFrame.new(s1)
	A.tailScale = 0.9
	A.tailMode = "none"
	A.tailTip = s1
	A.neck = T(0, by, L * 0.15)
	A.neckR = H * 0.45
	A.hold = V(0, by - H * 0.1, L * 0.62)
	A.wingRoot = V(W * 0.5, by + H * 0.2, 0)
	A.wingScale = 1.1
	A.size = L + 1
	A.eyeMode = "side"
	A.eyeScale = 0.95
	A.eyeY = 0.08
	ctx.flags.mouth = 0.9
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- frog: squat body, eyes on top bumps, folded back legs ----------------------------------------------
function Plans.frog(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	-- bh: a taller frog sitting more upright (the haunches and feet stay on the ground)
	local bw, bh, hs = num(p.bw, 1), num(p.bh, 1), num(p.hs, 1)
	local lift = 1.15 * (bh - 1)
	local body = T(0, 0.7 + lift / 2, -0.1) * R(12 + 20 * (bh - 1), 0, 0)
	local size = Vector3.new(1.8 * bw, 1.15 * bh, 1.7)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 0.55 + lift / 2, 0.3), Vector3.new(1.4 * bw, 0.9 * bh, 1.2))
	local hsz = Vector3.new(1.8 * hs * math.sqrt(bw), 0.95 * hs, 1.3 * hs)
	local hy = 1.05 + lift
	local head = T(0, hy, 0.62)
	mass(ctx, "Head", "b", head, hsz)
	local eyes = {}
	pair(function(s: number)
		-- a cube bump on top of the head, the eye on its front face
		local bsz = Vector3.new(0.62, 0.56, 0.56) * hs
		local bump = T(s * 0.5 * hs * math.sqrt(bw), hy + hsz.Y * 0.5 + bsz.Y * 0.32, 0.62 + hsz.Z * 0.18)
		box(ctx, "EyeBump", "b", bump, bsz)
		table.insert(eyes, Kit.facing(bump * V(0, 0.02, bsz.Z / 2), V(0, 0, 1), Vector3.yAxis))
		box(ctx, "Haunch", "b", T(s * 0.86 * bw, 0.42, -0.42) * R(14, -s * 8, 0), Vector3.new(0.58, 0.7, 1.15))
		local backFoot = T(s * 1.0 * bw, 0.07, 0.08)
		box(ctx, "Foot", "s", backFoot, Vector3.new(0.52, 0.14, 0.8))
		seg(ctx, "Arm", "b", V(s * 0.56, 0.72 + lift, 0.78), V(s * 0.62, 0.09, 0.95), 0.26)
		table.insert(A.feet, T(s * 0.62, 0.04, 0.98))
		table.insert(A.feet, backFoot)
	end)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.5, -0.95)
	A.tailScale = 0.6
	A.tailMode = "air"
	A.neck = T(0, 0.95 + lift, 0.35)
	A.neckR = 0.7
	A.hold = V(0, 0.5, 1.4)
	A.wingRoot = V(0.9, 1.1 + lift, 0)
	A.wingScale = 0.9
	A.size = 2.4
	A.eyeMode = "fixed"
	A.eyePos = eyes
	A.eyeScale = 1.2
	ctx.flags.mouth = ctx.flags.mouth or 0.7
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- owl: tall body, big square head, huge eyes ---------------------------------------------------------
function Plans.owl(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, hs = num(p.bw, 1), num(p.hs, 1)
	local body = T(0, 1.1, 0)
	local size = Vector3.new(1.75 * bw, 2.1, 1.6)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 0.95, 0.2), Vector3.new(1.2 * bw, 1.5, 1.3))
	-- The Moon Owl's broader head seats the two face discs side by side.
	local hsz = Vector3.new(if ctx.has.moon_mark then 2.23 else 2.0, 1.6, 1.6) * hs
	local head = T(0, 2.05 + hsz.Y * 0.36, 0.06)
	mass(ctx, "Head", "b", head, hsz)
	if ctx.has.moon_mark then
		-- The night glider holds its wings in a shallow crescent. Each pale leading edge
		-- ends in an upturned gold point echoing the chest moon.
		local root = Vector3.new(0.875 * bw - 0.06, 1.86, -0.12)
		local slate = ctx.pal.b:Lerp(Kit.C.dark, 0.32)
		pair(function(s: number)
			local frame = Kit.wingFrame(root, s, Vector3.new(1, 0.4, 0.06), Vector3.new(0, -1, 0.13))
			local wrist, point, edge = 1.31, 0.46, -0.52
			local parts = {
				Kit.wingBox(ctx, "WingCovert", "s", frame, -0.07, wrist, -0.33, 0, 0.32),
				Kit.wingBox(ctx, "WingFeather", slate, frame, 0, 0.43, -1, -0.33, 0.22),
				Kit.wingBox(ctx, "WingFeather", "b", frame, 0.43, 0.87, -1.07, -0.33, 0.26),
				Kit.wingBox(ctx, "WingFeather", slate, frame, 0.87, wrist, -0.8, -0.33, 0.22),
				Kit.wingTri(ctx, "WingTip", "a", frame, wrist + point, 0, -point, 0.67, 0.24),
				Kit.wingTri(ctx, "WingTip", "a", frame, wrist, 0, point, edge, 0.24),
			}
			Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
		end)
	elseif not ctx.flags.wings then
		-- folded upright on the flank in two darker shades of the coat, the feathers hanging down
		local dark = Kit.C.dark
		Kit.owlWings(
			ctx,
			-body.LookVector,
			Vector3.new(0.875 * bw, 1.95, -0.42),
			{ length = 1.1, height = 1.45, cap = 0.55, tip = 0.42, open = 6 },
			ctx.pal.b:Lerp(dark, 0.18),
			ctx.pal.b:Lerp(dark, 0.42)
		)
	end
	-- `talons`: feet tall enough to meet the body's lower step, so no slit shows over the toes from
	-- the side (blind re-check 3, 2026-12-05: a seraph's foot looked to hang under the body)
	local footH = if p.talons then 0.34 else 0.16
	pair(function(s: number)
		local foot = T(s * 0.36, footH / 2, 0.72)
		box(ctx, "Foot", "a", foot, Vector3.new(0.44, footH, 0.5))
		table.insert(A.feet, foot)
	end)
	local beakAt = head * V(0, -0.16 * hsz.Y, hsz.Z * 0.5)
	if p.bill == "seated" then
		-- `bill = "seated"`: a small hooked bill low between the eyes (blind re-check 3, 2026-12-05: a
		-- beak hinged on the face read as a separate plug): its tall back sunk into the face, tipped down
		local sz = Vector3.new(0.3, 0.4, 0.34) * hs
		Kit.wedge(ctx, "Beak", "a", head * T(0, -0.1 * hsz.Y, hsz.Z * 0.5 + sz.Z / 2 - 0.1 * hs) * R(-16, 0, 0), sz)
	else
		-- a small hooked beak: a wedge hinged on the face, tipped down
		Kit.wedge(
			ctx,
			"Beak",
			"a",
			head * T(0, -0.1 * hsz.Y, hsz.Z * 0.5 - 0.03) * R(-28, 0, 0) * T(0, 0, 0.19 * hs),
			Vector3.new(0.32, 0.34, 0.38) * hs
		)
	end
	box(ctx, "TailFeathers", "b", T(0, 0.3, -0.88) * R(-16, 0, 0), Vector3.new(0.68, 0.16, 0.5))
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.4, -0.85)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.neck = T(0, 2.05, 0.05)
	A.neckR = 0.8
	A.hold = V(0, 0.9, 1.05)
	A.wingRoot = V(0.875 * bw, 1.75, -0.2)
	A.wingScale = 1.05
	A.size = 3.6
	A.eyeScale = 1.35
	A.eyeSpread = 0.44
	A.eyeY = 0.14
	A.nose = beakAt
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- crab: wide shell, six legs, two big claws ----------------------------------------------------------
function Plans.crab(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	-- bh: a taller shell (its bottom stays put); claw: the claw size, the arm end stays inside it
	local bw, bh, cl = num(p.bw, 1), num(p.bh, 1), num(p.claw, 1)
	local lift = 0.95 * (bh - 1)
	local body = T(0, 0.92 + lift / 2, 0)
	local size = Vector3.new(2.3 * bw, 0.95 * bh, 1.6)
	mass(ctx, "Body", "b", body, size)
	-- a crab with its eyes on its face (no stalks): the pale front is lower, so the eyes sit wholly
	-- on the shell colour above it and the smile on the pale front under them (Codex blind eye review
	-- 2026-12-10: the eyes straddled the pale edge and met the smile's corners)
	local faceEyes = (tonumber(ctx.flags.eyeStalk) or 0) <= 0
	if faceEyes then
		belly(ctx, body, size, T(0, 0.6275, 0.05), Vector3.new(2.0 * bw, 0.405, 1.5))
	else
		belly(ctx, body, size, T(0, 0.7, 0.05), Vector3.new(2.0 * bw, 0.55, 1.5))
	end
	for _, f in { 0.35, -0.05, -0.45 } do
		pair(function(s: number)
			local hip = V(s * 1.0 * bw, 0.72, f)
			local foot = V(s * 1.72 * bw, 0.07, f - 0.2)
			seg(ctx, "Leg", "b", hip, foot, 0.2)
			table.insert(A.feet, CFrame.new(foot))
			table.insert(A.joints, hip:Lerp(foot, 0.5) + Vector3.new(0, 0.12, 0))
		end)
	end
	pair(function(s: number)
		local a0, a1 = V(s * 0.95 * bw, 0.85, 0.5), V(s * 1.38 * bw, 1.0, 1.15)
		seg(ctx, "Arm", "b", a0, a1, 0.3)
		local claw = T(s * 1.46 * bw, 1.05, 1.5 + 0.46 * (cl - 1))
		box(ctx, "Claw", "b", claw, Vector3.new(0.8, 0.66, 0.92) * cl)
		box(
			ctx,
			"Pincer",
			"b",
			claw * T(s * -0.16 * cl, 0.37 * cl, 0.36 * cl) * R(20, 0, 0),
			Vector3.new(0.3, 0.24, 0.6) * cl
		)
		table.insert(A.joints, a1)
		table.insert(A.joints, a0)
	end)
	setBody(A, body, size)
	if faceEyes then
		-- the face is the body's whole front, so the smile can sit low on the pale front
		setHead(A, T(0, body.Position.Y, 0.5), Vector3.new(1.4, size.Y, 0.82))
	else
		setHead(A, T(0, 1.02 + lift * 0.7, 0.5), Vector3.new(1.4, 0.75, 0.82))
	end
	A.tailBase = T(0, 0.8, -0.8)
	A.tailScale = 0.6
	A.tailMode = "air"
	A.neck = T(0, 1.0, 0.7)
	A.neckR = 0.6
	A.hold = V(0, 1.0, 1.7)
	A.wingRoot = V(1.1, 1.3, 0)
	A.wingScale = 1
	A.size = 3
	A.eyeSpread = 0.42
	A.eyeY = 0.3
	A.eyeScale = 1.5
	-- face eyes: a smaller smile, so its ends stay clear of the eyes
	ctx.flags.mouth = ctx.flags.mouth or (if faceEyes then 0.25 else 0.35)
	if faceEyes then
		-- the same eye size and height as on the smaller virtual head before
		A.eyeScale = 1.5 * 0.75 / size.Y
		A.eyeY = 0.31
		ctx.flags.mouthY = ctx.flags.mouthY or -0.6
	end
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- seal: front-raised body, flippers -------------------------------------------------------------------
function Plans.seal(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, hs = num(p.bw, 1), num(p.hs, 1)
	-- A swimming seal spreads its paddles wider than a walrus braced on its forelimbs.
	local span = num(p.flipperSpan, 1.1) * bw
	local lounging = p.lounging == true
	local body = if lounging then T(0, 0.78, 0) * R(4, 0, 0) else T(0, 0.75, 0) * R(14, 0, 0)
	local size = Vector3.new(1.55 * bw, if lounging then 1.48 else 1.3, 2.4)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, body * T(0, -0.14, 0.24), Vector3.new(1.2 * bw, if lounging then 1.28 else 1.1, 1.95))
	if lounging then
		-- A walrus props its head on a heavy roll of blubber above the foreflippers.
		box(ctx, "Neck", "b", T(0, 1.37, 0.72) * R(10, 0, 0), Vector3.new(2.08, 0.85, 1.45))
	end
	local hsz = Vector3.new(if lounging then 1.72 else 1.4, 1.2, 1.25) * hs
	local head = if lounging then T(0, 1.92, 1.04) else T(0, 1.65, 1.2)
	mass(ctx, "Head", "b", head, hsz)
	pair(function(s: number)
		if lounging then
			-- The broad forepaddles rest beside the belly without propping the body off the floor.
			plate(ctx, "Flipper", "b", V(s * 0.66 * bw, 0.41, 0.48), V(s * 1.43, 0.1, 1.49), Vector3.yAxis, 0.67, 0.2)
		else
			plate(
				ctx,
				"Flipper",
				"b",
				V(s * 0.66 * bw, 0.72, 0.7),
				V(s * span, 0.1, 0.92),
				Vector3.new(s, 0.3, 0),
				0.4,
				0.16
			)
		end
		if p.tailUp then
			-- The swimmer kicks both hind flippers up and apart behind its lowered rump.
			plate(
				ctx,
				"RearFlipper",
				"b",
				V(s * 0.19, 0.29, -0.93),
				V(s * 0.82, 1.34, -2.12),
				Vector3.yAxis,
				0.56,
				0.19
			)
		elseif lounging then
			plate(ctx, "RearFlipper", "b", V(s * 0.48, 0.34, -0.97), V(s * 1.06, 0.15, -1.54), Vector3.yAxis, 0.62, 0.2)
		else
			plate(ctx, "RearFlipper", "b", V(s * 0.1, 0.3, -1.15), V(s * 0.62, 0.1, -1.7), Vector3.yAxis, 0.46, 0.14)
		end
		table.insert(A.feet, if lounging then T(s * 1.43, 0.06, 1.49) else T(s * span, 0.06, 0.95))
	end)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.3, -1.4)
	A.tailScale = 0.9
	A.tailMode = "none"
	A.tailTip = if p.tailUp then V(0, 1.34, -2.12) elseif lounging then V(0, 0.15, -1.54) else V(0, 0.2, -1.7)
	A.neck = T(0, 1.3, 1.0)
	A.neckR = 0.55
	A.hold = V(0, 0.9, 1.6)
	A.wingRoot = V(0.78, 1.3, 0.3)
	A.wingScale = 1
	A.size = 3.2
	A.eyeScale = 1.2
	A.eyeSpread = 0.46
	A.eyeY = 0.16
	A.defaults = { ears = "none", tail = "none", snout = "muzzle" }
end

-- blob: a stepped cube with a face -----------------------------------------------------------------
-- a lava slime (likeness re-check 2026-12-04: a narrow crown over a wide pooled base read as a
-- volcano): a low wide dome, widest at the middle and stepping in above and below, an even puddle
-- round its foot; the crust (fx crust_cap) lies on top as cracked plates over a glow
local function lavaDome(ctx: Ctx, A: Anatomy)
	local W, H, D = 2.7, 1.15, 2.4
	local by = 0.28 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size, nil, 0.2)
	mass(ctx, "Base", "b", T(0, 0.19, 0), Vector3.new(W * 0.82, 0.38, D * 0.82))
	local domeSize = Vector3.new(W * 0.92, 0.44, D * 0.92)
	local dome = T(0, by + H / 2 + domeSize.Y / 2 - 0.1, -0.02)
	mass(ctx, "Dome", "b", dome, domeSize, nil, 0.24)
	-- one thin even puddle spreading round the whole foot, a little wider than the base and still
	-- inside the dome's widest step (blind re-check 2, 2026-12-04: two one-sided puddles stuck out
	-- of the front view as uneven boards; drip columns under the front read as legs)
	box(ctx, "Puddle", "b", T(0, 0.06, 0), Vector3.new(W * 0.93, 0.12, D * 0.92))
	ctx.flags.crustCf = dome
	ctx.flags.crustSize = domeSize
	ctx.flags.crustPlates = true
	setBody(A, body, size)
	setHead(A, body, size)
	A.tailBase = T(0, by, -D * 0.5)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.neck = T(0, by + H * 0.4, 0)
	A.neckR = 0.9
	A.hold = V(0, by - 0.2, D * 0.5 + 0.3)
	A.wingRoot = V(W * 0.5, by + 0.2, 0)
	A.wingScale = 0.8
	A.size = 2.4
	A.eyeSpread = 0.36
	A.eyeY = 0.3
	A.eyeScale = 1.45
	ctx.flags.mouth = ctx.flags.mouth or 0.45
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- a jelly slime (spec rev 148, BST-01: the six zone slimes; docs/notes/BESTIARY-148.md §3): a
-- see-through stepped gumdrop (glass, the body colour) round a darker heart cube (the secondary
-- colour; `p.core = "glow"` lights it), a narrower dome on top and a thin even puddle round its foot
-- (the Magma Slime's family cue). The face is on the body's front; the zone topper
-- (PetParts/FxSlime) stands on the dome, which the plan records as ctx.flags.slimeTop / slimeTopSize.
-- `bw` widens it, `bh` makes it taller (the Frost Slime slides low and wide).
local function jellySlime(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh = num(p.bw, 1), num(p.bh, 1)
	local W, H, D = 2.3 * bw, 1.5 * bh, 2.1 * num(p.bl, 1)
	local y0 = 0.08
	local body = T(0, y0 + H / 2, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size, "glass", 0.16)
	local domeSize = Vector3.new(W * num(p.domeW, 0.7), 0.55 * bh, D * 0.72)
	local dome = T(0, y0 + H + domeSize.Y / 2 - 0.12, 0.04)
	mass(ctx, "Dome", "b", dome, domeSize, "glass", 0.22)
	box(ctx, "Puddle", "b", T(0, 0.06, 0), Vector3.new(W * num(p.pool, 1.08), 0.12, D * num(p.pool, 1.08)), "glass")
	-- the heart floats in the jelly a little behind the face, so the eyes and smile stand clear of it
	local glow = p.core == "glow"
	box(
		ctx,
		"SlimeHeart",
		"s",
		T(0, y0 + H * 0.44, -0.12),
		Vector3.new(W * 0.42, H * 0.48, D * 0.42),
		if glow then "neon" else nil
	)
	ctx.flags.slimeTop = dome
	ctx.flags.slimeTopSize = domeSize
	setBody(A, body, size)
	setHead(A, body, size)
	A.tailBase = T(0, y0 + H * 0.5, -D * 0.5)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.neck = T(0, y0 + H * 0.8, 0)
	A.neckR = 0.9
	A.hold = V(0, y0 + H * 0.4, D * 0.5 + 0.2)
	A.wingRoot = V(W * 0.5, y0 + H * 0.6, 0)
	A.wingScale = 0.8
	A.size = 2.2
	-- big eyes a little above the middle of the face, a small smile under them; a low or small slime
	-- keeps the family's eye size (a bh 1 slime's; Features.eyes sizes eyes by the face's smaller
	-- side, so the low Frost Slime's eyes came out smaller and lower than its family's, BST-01 r2)
	A.eyeSpread = num(p.eyesApart, 0.4)
	A.eyeY = num(p.eyesUp, 0.22)
	A.eyeScale = 1.2 * math.max(1, 1.5 / math.min(W, H))
	ctx.flags.mouth = ctx.flags.mouth or 0.42
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

function Plans.blob(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	if p.dome then
		lavaDome(ctx, A)
		return
	end
	if p.slime then
		jellySlime(ctx, A)
		return
	end
	local bw = num(p.bw, 1)
	local body = T(0, 0.95, 0)
	local size = Vector3.new(2.1 * bw, 1.9, 2.0)
	mass(ctx, "Body", "b", body, size, nil, 0.16)
	belly(ctx, body, size, T(0, 0.72, 0.3), Vector3.new(1.4 * bw, 1.1, 1.5))
	setBody(A, body, size)
	setHead(A, body, size)
	A.tailBase = T(0, 1.0, -1.0)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.neck = T(0, 1.6, 0)
	A.neckR = 0.9
	A.hold = V(0, 0.7, 1.3)
	A.wingRoot = V(1.05, 1.2, 0)
	A.wingScale = 0.8
	A.size = 2.2
	A.eyeSpread = 0.4
	A.eyeY = 0.24
	A.eyeScale = 1.0
	ctx.flags.mouth = ctx.flags.mouth or 0.45
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- penguin: tall body with white front and face patch ---------------------------------------------------
function Plans.penguin(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, hs, bh = num(p.bw, 1), num(p.hs, 1), num(p.bh, 1)
	-- `bh` shortens the torso (a puffin is squat next to a penguin)
	local penguin = ctx.speciesId == "snow_penguin"
	local H = 2.1 * bh
	local body = T(0, H / 2 + 0.05, 0)
	local size = if penguin
		then Vector3.new(1.41 * bw, H, 1.22)
		else Vector3.new(1.55 * bw, H, if p.tucked then 1.24 else 1.45)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 0.98 * bh, 0.18), Vector3.new(1.1 * bw, 1.6 * bh, if penguin then 0.99 else 1.2))
	-- A broad cheek mask and splayed feet give the penguin chick a waddling stance.
	local hsz = Vector3.new(if penguin then 2.06 else 1.5, 1.3, 1.35) * hs
	-- `hd`: sinks the head into the shoulders (a squat puffin's head left a notch at the throat
	-- where the stepped head and body edges met; likeness re-check 2026-12-04)
	local head = T(0, H + 0.05 + hsz.Y * 0.3 - num(p.hd, 0), 0.06)
	mass(ctx, "Head", "b", head, hsz)
	if p.tucked then
		-- The puffin's broad white mask must frame both eyes above the tall bill.
		box(ctx, "Face", "s", head * T(0, 0, hsz.Z * 0.5), Vector3.new(1.31, 1.035, 0.1) * hs)
	else
		box(
			ctx,
			"Face",
			"s",
			head * T(0, -0.04 * hsz.Y, hsz.Z * 0.5),
			Vector3.new(if penguin then 1.36 else 1.06, 0.84, 0.1) * hs
		)
	end
	if not ctx.flags.noBeak then
		Kit.wedge(
			ctx,
			"Beak",
			"a",
			head * T(0, -0.2 * hsz.Y, hsz.Z * 0.5 + 0.2 * hs),
			(if penguin then Vector3.new(0.51, 0.275, 0.4) else Vector3.new(0.34, 0.22, 0.4)) * hs
		)
	end
	pair(function(s: number)
		if p.tucked then
			-- a puffin's swept wings lift slightly behind the shoulders
			-- (likeness review 2026-12-04: hanging flippers read as a penguin's)
			plate(
				ctx,
				"Flipper",
				"b",
				V(s * (0.775 * bw - 0.04), H * 0.78, 0.12),
				V(s * (0.775 * bw + 0.53), H * 0.53, -0.91),
				Vector3.new(s, 0.6, 0),
				0.65,
				0.16
			)
		else
			plate(
				ctx,
				"Flipper",
				"b",
				V(s * 0.74 * bw, 1.75, 0),
				V(s * 0.98 * bw, 0.8, 0.06),
				Vector3.new(s, 0.2, 0),
				0.46,
				0.16
			)
		end
		local foot = if p.tucked
			then T(s * 0.54, 0.14, 0.82)
			elseif penguin then T(s * 0.44, 0.065, 0.60) * R(0, -s * 14, 0)
			else T(s * 0.32, 0.08, 0.62)
		box(
			ctx,
			"Foot",
			"a",
			foot,
			if p.tucked
				then Vector3.new(0.72, 0.28, 0.98)
				elseif penguin then Vector3.new(0.65, 0.13, 0.76)
				else Vector3.new(0.48, 0.16, 0.6)
		)
		table.insert(A.feet, foot)
	end)
	box(ctx, "Tail", "b", T(0, 0.28, -0.78) * R(-20, 0, 0), Vector3.new(0.46, 0.14, 0.42))
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.3, -0.75)
	A.tailScale = 0.7
	A.tailMode = "none"
	A.tailTip = V(0, 0.3, -0.95)
	A.neck = T(0, H - 0.1, 0.05)
	A.neckR = 0.65
	A.hold = V(0, 1.0, 1.0)
	A.wingRoot = V(0.775, H * 0.88, 0)
	A.wingScale = 0.9
	A.size = 3.3
	A.eyeScale = 1.05
	A.eyeSpread = 0.4
	A.eyeY = 0.16
	A.nose = head * V(0, -0.2 * hsz.Y, hsz.Z * 0.5 + 0.4 * hs)
	ctx.flags.eyeBg = ctx.pal.s
	ctx.flags.eyeLift = 0.06
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- star: five flat arms around a square disc with a raised middle; the face on the front of that hump,
-- so it reads from the front and from the usual raised camera (a face on top is edge-on from in front)
function Plans.star(ctx: Ctx, A: Anatomy)
	local body = T(0, 0.3, 0)
	local size = Vector3.new(1.5, 0.6, 1.5)
	mass(ctx, "Body", "b", body, size)
	for k = 0, 4 do
		local a = math.rad(k * 72)
		local dir = Vector3.new(-math.sin(a), 0, -math.cos(a))
		-- the arms sit inside the disc.s top and bottom faces where they join it (0.26 and 0.32 before the Codex pet
		-- review 2026-12-10: a tilted arm underside crossing the disc's flat one left a ragged seam)
		local p0 = Vector3.new(0, 0.295, 0) + dir * 0.45
		local p1 = Vector3.new(0, 0.335, 0) + dir * 1.85
		plate(ctx, "Arm", "b", p0, p1, Vector3.yAxis, 0.7, 0.4)
		table.insert(A.joints, p0:Lerp(p1, 0.62) + Vector3.new(0, 0.21, 0))
	end
	local hsz = Vector3.new(1.15, 0.9, 1.0)
	local head = T(0, 0.77, 0.12)
	mass(ctx, "Head", "b", head, hsz)
	setBody(A, body, size)
	A.segs = {}
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.3, -1.0)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = V(0, 0.3, -1.0)
	A.neck = T(0, 0.6, 0)
	A.neckR = 0.6
	A.hold = V(0, 0.6, 1.2)
	A.wingRoot = V(0.75, 0.6, 0)
	A.wingScale = 0.7
	A.size = 3.6
	A.eyeScale = 1.5
	-- eyes a little apart and a small smile between them (Codex blind eye review 2026-12-10: at 0.4
	-- and 0.35 the smile's ends met the eyes' lower inner corners)
	A.eyeSpread = 0.52
	A.eyeY = 0.2
	ctx.flags.mouth = ctx.flags.mouth or 0.24
	ctx.flags.mouthY = -0.6
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- jelly: floating stepped bell with six tentacles ---------------------------------------------------------
function Plans.jelly(ctx: Ctx, A: Anatomy)
	local body = T(0, 2.4, 0)
	local size = Vector3.new(2.05, 1.45, 2.05)
	local bell = mass(ctx, "Body", "b", body, size, nil, 0.2)
	bell.Transparency = 0.1
	box(ctx, "Rim", "s", T(0, 1.72, 0), Vector3.new(2.15, 0.2, 2.15))
	-- six tentacles round the rim, front and back on the centre line and two pairs between, each
	-- waving out and back in (a swirl turns one way and cannot mirror)
	local function tentacle(deg: number, paint: Kit.Paint)
		local a = math.rad(deg)
		local out = Vector3.new(-math.sin(a), 0, -math.cos(a))
		local p0 = Vector3.new(0, 1.78, 0) + out * 0.68
		local p1 = p0 + out * 0.3 + Vector3.new(0, -0.75, 0)
		local p2 = p1 - out * 0.22 + Vector3.new(0, -0.8, 0)
		Kit.chain(ctx, "Tentacle", paint, { p0, p1, p2 }, 0.22, 0.17)
		table.insert(A.joints, p2)
	end
	tentacle(0, "s")
	tentacle(180, "s")
	for _, deg in { 60, 120 } do
		pair(function(s: number)
			tentacle(-s * deg, "a")
		end)
	end
	setBody(A, body, size)
	setHead(A, body, size)
	A.tailBase = T(0, 1.8, -0.8)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = V(0, 0.4, 0)
	A.neck = T(0, 1.95, 0)
	A.neckR = 1.0
	A.hold = V(0, 1.4, 1.3)
	A.wingRoot = V(1.02, 2.5, 0)
	A.wingScale = 0.8
	A.size = 2.4
	A.eyeSpread = 0.4
	A.eyeY = 0.0
	A.eyeScale = 0.95
	ctx.flags.mouth = ctx.flags.mouth or 0.32
	ctx.flags.mouthY = -0.42
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- seahorse: upright stepped body, tube snout, curled tail -------------------------------------------------
function Plans.seahorse(ctx: Ctx, A: Anatomy)
	local body = T(0, 1.65, 0) * R(-6, 0, 0)
	local size = Vector3.new(1.0, 1.45, 1.0)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, body * T(0, -0.08, 0.14), Vector3.new(0.72, 1.15, 0.84))
	box(ctx, "Lower", "b", T(0, 0.88, -0.16), Vector3.new(0.74, 0.95, 0.74))
	local tail = { V(0, 0.55, -0.25), V(0, 0.22, -0.05), V(0, 0.2, 0.35), V(0, 0.48, 0.48) }
	Kit.chain(ctx, "Tail", "b", tail, 0.46, 0.3)
	local hsz = Vector3.new(1.0, 0.9, 1.05)
	local head = T(0, 2.65, 0.22) * R(-12, 0, 0)
	mass(ctx, "Head", "b", head, hsz)
	local s0, s1 = V(0, 2.55, 0.6), V(0, 2.42, 1.22)
	seg(ctx, "Snout", "b", s0, s1, 0.3)
	box(ctx, "Nose", "a", Kit.facing(s1, s1 - s0, Vector3.yAxis), Vector3.new(0.38, 0.32, 0.14))
	plate(ctx, "Dorsal", "s", V(0, 1.85, -0.48), V(0, 1.2, -0.6), Vector3.xAxis, 0.5, 0.12)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = CFrame.new(tail[1])
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = tail[4]
	A.neck = T(0, 2.3, 0.12)
	A.neckR = 0.42
	A.hold = V(0, 1.4, 0.8)
	A.wingRoot = V(0.5, 1.9, -0.2)
	A.wingScale = 0.7
	A.size = 3
	A.eyeMode = "side"
	A.eyeScale = 1.3
	A.eyeY = 0.2
	A.nose = s1
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- octopus: stepped mantle, eight square arms ------------------------------------------------------------
function Plans.octopus(ctx: Ctx, A: Anatomy)
	local body = T(0, 1.8, -0.1) * R(-8, 0, 0)
	local size = Vector3.new(1.95, 2.0, 1.9)
	mass(ctx, "Body", "b", body, size, nil, 0.16)
	-- eight arms as four mirrored pairs; each tip curls out and up (a sideways swirl turns one way
	-- and cannot mirror)
	for _, deg in { 22.5, 67.5, 112.5, 157.5 } do
		pair(function(s: number)
			local a = math.rad(-s * deg)
			local out = Vector3.new(-math.sin(a), 0, -math.cos(a))
			-- each root sits inside the mantle's underside
			local p0 = body.Position + Vector3.new(0, -size.Y * 0.36, 0) + out * 0.5
			local p1 = out * 1.25 + Vector3.new(0, 0.2, 0)
			local p2 = out * 1.75 + Vector3.new(0, 0.58, 0)
			seg(ctx, "Arm", "b", p0, p1, 0.42)
			seg(ctx, "ArmTip", "b", p1, p2, 0.3)
			table.insert(A.joints, p1:Lerp(p2, 0.5) + out * 0.08)
		end)
	end
	setBody(A, body, size)
	setHead(A, T(0, 1.5, 0.18), Vector3.new(1.8, 1.3, 1.6))
	A.tailBase = T(0, 1.8, -1.0)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = V(0, 1.8, -1.0)
	A.neck = T(0, 1.0, 0)
	A.neckR = 0.9
	A.hold = V(0, 0.8, 1.3)
	A.wingRoot = V(0.98, 2.0, 0)
	A.wingScale = 0.8
	A.size = 3.4
	A.eyeScale = 1.2
	A.eyeSpread = 0.44
	A.eyeY = 0.12
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- ray: flat body, a raised head at the front with the face on it, triangular wings, a thin tail ----------
function Plans.ray(ctx: Ctx, A: Anatomy)
	local body = T(0, 0.6, 0)
	local size = Vector3.new(1.55, 0.6, 2.2)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 0.48, 0.1), Vector3.new(1.3, 0.4, 1.9))
	-- each wing is a flat triangle from the body side out to a tip behind the middle (leading edge
	-- swept back, trailing edge swept forwards: a manta's diamond, not a plane's straight wing), made
	-- of two wedges that meet along the line from the root to the tip
	-- the disc spans wider than the ray is long, tail included (size review 2026-12-04: a manta is
	-- sized by its disc span)
	local xi, xo, fFront, fTip, fBack, t = 0.7, 2.75, 0.95, -0.3, -0.95, 0.22
	pair(function(s: number)
		local out = Vector3.new(s, 0, 0)
		local fwd = Vector3.new(0, 0, -1)
		local x = s * (xi + xo) / 2
		local frontY = out:Cross(-fwd)
		Kit.wedge(
			ctx,
			"Wing",
			"b",
			CFrame.fromMatrix(Vector3.new(x, 0.62, -(fFront + fTip) / 2), frontY, out, -fwd),
			Vector3.new(t, xo - xi, fFront - fTip)
		)
		Kit.wedge(
			ctx,
			"Wing",
			"b",
			CFrame.fromMatrix(Vector3.new(x, 0.62, -(fTip + fBack) / 2), out:Cross(fwd), out, fwd),
			Vector3.new(t, xo - xi, fTip - fBack)
		)
	end)
	seg(ctx, "Tail", "a", V(0, 0.6, -1.0), V(0, 0.78, -2.85), 0.14)
	local hsz = Vector3.new(1.4, 0.8, 0.8)
	local head = T(0, 0.72, 0.92)
	mass(ctx, "Head", "b", head, hsz)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.6, -1.0)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = V(0, 0.78, -2.9)
	A.neck = T(0, 0.7, 0.6)
	A.neckR = 0.5
	A.hold = V(0, 0.5, 1.4)
	A.wingRoot = V(0.78, 0.8, 0.2)
	A.wingScale = 1
	A.size = 4.6
	A.eyeScale = 1.6
	A.eyeSpread = 0.5
	A.eyeY = 0.22
	-- even frames, and a smile clear of them (Codex blind eye review 2026-12-10: the guard grew the
	-- frames' tops on the head's top step, and the smile's ends covered their lower inner corners)
	ctx.flags.eyeFrameSnug = true
	ctx.flags.mouth = ctx.flags.mouth or 0.26
	ctx.flags.mouthY = -0.62
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- a flying eye (`p.eye`, spec rev 145; owner 2026-12-08: an Epic eye pet that comes out at night in
-- the Grotto, original, cute and never creepy): the whole body is one big friendly eye on two small
-- butterfly-moth wings. A soft stepped cube (no legs: it hovers); on its front a round white (a tall
-- middle plate and two shorter plates a side, edge to edge, so it reads round), a glowing iris square
-- ("Eye": the night-eyes rule lights it like every runner's eye), a big dark pupil and two highlights
-- on one light; a stepped brow arch hugging the white, a gap of body colour between, for a curious,
-- friendly look; a small smile under the eye and two blush squares; a little two-tier grotto
-- mushroom on top. One eye on the centre line, so the face check expects one (tests/PetBuilder.spec).
-- Wings: an upper and a lower lobe in one plane a side, each a light panel and a deeper outer step,
-- hinged on the back face and swept back, so they show past the body from the front, the card view
-- and the side, and beat wide without crossing it; a glowing spot on each upper lobe.
-- Render rounds (2026-12-08): round 1's ribbons under it read as legs and its pointed moth wings as
-- horns; round 2 read as a box with a porthole (flat brow, no mouth, wings hidden behind the body and
-- set into it, so they could barely beat, a flat cap).
local function flyingEye(ctx: Ctx, A: Anatomy)
	local W, H, D = 2.2, 2.3, 1.5
	local by = H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	-- a softer step than a plain mass (0.27 studs), so the cube reads rounder
	mass(ctx, "Body", "b", body, size, nil, 0.18)
	local front = -D / 2 -- the slab's front face (Vector3 z, forwards is -z); it spans y +-0.88
	local ey = by + 0.04 -- the eye's middle

	-- the white, sunk 0.05 into the face: the middle plate x +-0.42 (y +-0.6), then x 0.42-0.64
	-- (y +-0.5) and x 0.64-0.78 (y +-0.3) a side, edge to edge
	local white = Color3.fromHex("#F8F5FF")
	local wd = 0.14
	local wz = front - wd / 2 + 0.05
	box(ctx, "EyeWhite", white, CFrame.new(0, ey, wz), Vector3.new(0.84, 1.2, wd))
	pair(function(s: number)
		box(ctx, "EyeWhiteSide", white, CFrame.new(s * 0.53, ey, wz), Vector3.new(0.22, 1.0, wd))
		box(ctx, "EyeWhiteEdge", white, CFrame.new(s * 0.71, ey, wz), Vector3.new(0.14, 0.6, wd))
	end)
	local whiteFront = wz - wd / 2
	-- the iris (half sunk into the white), the pupil (half sunk into the iris), the highlights: a big
	-- one at the pupil's upper left, a small one at its lower right
	local iris = 0.12
	local iy = ey - 0.02
	box(ctx, "Eye", "a", CFrame.new(0, iy, whiteFront), Vector3.new(0.8, 0.8, iris), "neon")
	local irisFront = whiteFront - iris / 2
	box(ctx, "Pupil", "eye", CFrame.new(0, iy, irisFront), Vector3.new(0.48, 0.56, 0.1))
	local pupilFront = irisFront - 0.05
	Kit.oneSided("one_light", {
		box(ctx, "EyeShine", "shine", CFrame.new(-0.1, iy + 0.12, pupilFront - 0.005), Vector3.new(0.2, 0.2, 0.07)),
		box(ctx, "EyeShine", "shine", CFrame.new(0.12, iy - 0.16, pupilFront - 0.005), Vector3.new(0.1, 0.1, 0.07)),
	})

	-- the brow arch, three steps a side hugging the white with a gap of body colour under each: the
	-- middle bar over the middle plate, a lower bar over each side plate, a short post beside each
	-- edge plate; a deep violet
	local brow = ctx.pal.b:Lerp(Color3.new(0, 0, 0), 0.45)
	local bd = 0.1
	local bz = front - bd / 2 + 0.04
	local function browBar(name: string, x0: number, x1: number, y0: number, y1: number, s: number)
		box(ctx, name, brow, CFrame.new(s * (x0 + x1) / 2, by + (y0 + y1) / 2, bz), Vector3.new(x1 - x0, y1 - y0, bd))
	end
	browBar("Brow", -0.44, 0.44, 0.72, 0.85, 1)
	pair(function(s: number)
		browBar("BrowSide", 0.44, 0.7, 0.6, 0.72, s)
		browBar("BrowEnd", 0.7, 0.86, 0.44, 0.6, s)
	end)

	-- a small smile under the eye (a bar and a short post up at each end) and two blush squares low
	-- beside it, set into the face
	local sd = 0.08
	local sz = front - sd / 2 + 0.04
	box(ctx, "Smile", "eye", CFrame.new(0, by - 0.765, sz), Vector3.new(0.28, 0.07, sd))
	pair(function(s: number)
		box(ctx, "SmileEnd", "eye", CFrame.new(s * 0.18, by - 0.705, sz), Vector3.new(0.08, 0.09, sd))
		box(
			ctx,
			"Blush",
			Color3.fromHex("#F59AC4"),
			CFrame.new(s * 0.91, by - 0.46, front + 0.01),
			Vector3.new(0.22, 0.13, 0.06)
		)
	end)

	-- a little two-tier mushroom on top (the core's top face), a touch behind the middle: a stalk, a
	-- wide lower cap and a narrower upper one, white spots on both
	local top = by + H / 2
	local mz = -0.08
	local cap = Color3.fromHex("#F07ABF")
	box(ctx, "CapStalk", Kit.C.ivory, T(0, top + 0.12, mz), Vector3.new(0.3, 0.36, 0.3))
	local lowY = top + 0.36
	box(ctx, "MushroomCap", cap, T(0, lowY, mz), Vector3.new(0.96, 0.2, 0.84))
	local upY = lowY + 0.16
	box(ctx, "MushroomCapTop", cap, T(0, upY, mz), Vector3.new(0.6, 0.16, 0.52))
	local spot = Vector3.new(0.16, 0.06, 0.16)
	box(ctx, "CapSpot", Kit.C.white, T(0, upY + 0.08, mz - 0.06), spot)
	pair(function(s: number)
		box(ctx, "CapSpot", Kit.C.white, T(s * 0.39, lowY + 0.1, mz + 0.18), spot)
	end)

	-- wings hinged on the back face, high on it (Vector3 z: back is +): X out (15 degrees up, 35 back),
	-- Y up; every panel starts at the hinge, so only its root edge sits in the body
	local root = Vector3.new(W / 2 - 0.25, by + 0.45, D / 2)
	local edge: Kit.Paint = ctx.pal.b:Lerp(ctx.pal.s, 0.25)
	local low: Kit.Paint = ctx.pal.s:Lerp(ctx.pal.b, 0.35)
	pair(function(s: number)
		local frame = Kit.wingFrame(root, s, Kit.spread(15, 35), Vector3.new(0, -1, 0))
		local parts = {
			Kit.wingBox(ctx, "Wing", "s", frame, 0, 0.9, 0, 0.95, 0.12),
			Kit.wingBox(ctx, "WingTip", edge, frame, 0.9, 1.3, 0.12, 0.85, 0.12),
			Kit.wingBox(ctx, "WingLow", low, frame, 0, 0.55, -0.72, 0, 0.12),
			Kit.wingBox(ctx, "WingLowTip", edge, frame, 0.55, 0.8, -0.6, -0.1, 0.12),
			Kit.box(ctx, "WingEyeSpot", "a", frame * CFrame.new(0.5, 0.5, 0), Vector3.new(0.3, 0.3, 0.2), "neon"),
		}
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
	end)

	setBody(A, body, size)
	setHead(A, body, size)
	-- the eye is built above: Features.eyes draws none
	A.eyeMode = "fixed"
	A.eyePos = {}
	A.tailBase = T(0, by - 0.3, -D / 2)
	A.tailScale = 0.6
	A.tailMode = "air"
	A.neck = T(0, top, 0)
	A.neckR = 0.6
	A.hold = V(0, by - 0.6, D / 2 + 0.3)
	A.wingRoot = root
	A.wingScale = 1
	A.size = 2.4
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- bat: small body, spread membrane wings, big ears; `eye`: the flying eye above -------------------------
function Plans.bat(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	if p.eye then
		flyingEye(ctx, A)
		return
	end
	local hs = num(p.hs, 1)
	local body = T(0, 1.25, 0)
	local size = Vector3.new(1.2, 1.35, 1.1)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 1.15, 0.14), Vector3.new(0.8, 0.95, 0.9))
	local hsz = Vector3.new(1.35, 1.15, 1.1) * hs
	local head = T(0, 1.9 + hsz.Y * 0.36, 0.06)
	mass(ctx, "Head", "b", head, hsz)
	pair(function(s: number)
		post(ctx, "Leg", "a", s * 0.3, -0.06, 0.06, 0.72, 0.15)
		local foot = T(s * 0.3, 0.05, 0.16)
		box(ctx, "Foot", "a", foot, Vector3.new(0.3, 0.1, 0.38))
		table.insert(A.feet, foot)
	end)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 0.9, -0.55)
	A.tailScale = 0.6
	A.tailMode = "air"
	A.neck = T(0, 1.9, 0.05)
	A.neckR = 0.5
	A.hold = V(0, 1.0, 0.9)
	A.wingRoot = V(0.6, 1.75, -0.05)
	A.wingScale = 1
	if not ctx.flags.wings then
		-- spread membrane wings from the shoulders (Kit.batWing, pose Kit.BAT_POSE.bat)
		Kit.batWings(ctx, A, false)
	end
	A.size = 2.6
	A.eyeScale = 1.15
	A.eyeSpread = 0.44
	A.eyeY = 0.08
	A.defaults = { ears = "bat", tail = "none", snout = "short" }
end

-- snail: long foot, stepped shell, eyes on stalks ---------------------------------------------------------
function Plans.snail(ctx: Ctx, A: Anatomy)
	local body = T(0, 0.3, 0.1)
	local size = Vector3.new(1.1, 0.6, 2.9)
	mass(ctx, "Body", "b", body, size)
	local hsz = Vector3.new(0.9, 1.0, 0.85)
	local head = T(0, 0.72, 1.2) * R(18, 0, 0)
	mass(ctx, "Head", "b", head, hsz)
	local shell = T(0, 1.32, -0.35)
	local shellSize = Vector3.new(1.05, 1.64, 1.95)
	mass(ctx, "Shell", "s", shell, shellSize, nil, 0.18)
	-- a square spiral on both flanks: nested squares stepping towards the back and down
	box(ctx, "Spiral", "a", T(0, 1.34, -0.3), Vector3.new(1.13, 1.12, 1.24))
	box(ctx, "Spiral", "s", T(0, 1.26, -0.42), Vector3.new(1.21, 0.68, 0.74))
	box(ctx, "Spiral", "a", T(0, 1.2, -0.52), Vector3.new(1.29, 0.3, 0.32))
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.shell = shell
	A.shellSize = shellSize
	A.tailBase = T(0, 0.3, -1.4)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = V(0, 0.25, -1.4)
	A.neck = T(0, 0.7, 1.0)
	A.neckR = 0.4
	A.hold = V(0, 0.5, 1.9)
	A.wingRoot = V(0.55, 1.5, -0.3)
	A.wingScale = 0.8
	A.size = 3
	A.eyeSpread = 0.36
	A.eyeY = 0.5
	A.eyeScale = 1.0
	ctx.flags.eyeStalk = 0.7
	ctx.flags.mouth = ctx.flags.mouth or 0.3
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- hydra: stout body on four legs, coiled tail, long neck ---------------------------------------------
function Plans.hydra(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local hs = num(p.hs, 1)
	local body = T(0, 1.3, -0.1)
	local size = Vector3.new(2.2, 1.55, 2.5)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, T(0, 1.12, 0.3), Vector3.new(1.7, 1.2, 1.9))
	fourLegs(ctx, A, 0.75, 0.75, 0.95, 0.55, "b")
	-- the coil ends behind the hind foot, a gap clear of it (the end at (1.25, 0.32, -0.6) lay along
	-- the foot and hid it from the side; Codex pet review 2026-12-10)
	local tail = { V(0, 1.2, -1.15), V(0.6, 0.62, -1.7), V(1.15, 0.38, -1.6), V(1.5, 0.32, -1.28) }
	Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", tail, 0.58, 0.36))
	local root = V(0, 1.8, 0.8)
	local neck = { root, V(0, 2.6, 1.25), V(0, 3.15, 1.38) }
	Kit.chain(ctx, "Neck", "b", neck, 0.6, 0.52)
	local hsz = Vector3.new(1.1, 0.92, 1.1) * hs
	local head = T(0, 3.35, 1.55)
	mass(ctx, "Head", "b", head, hsz)
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.joints = { root }
	A.tailBase = CFrame.new(tail[1])
	A.tailScale = 0.8
	A.tailMode = "none"
	A.tailTip = tail[4]
	A.neck = CFrame.new(neck[2])
	A.neckR = 0.35
	A.hold = V(0, 1.0, 1.6)
	A.wingRoot = V(1.1, 1.9, 0)
	A.wingScale = 1
	A.size = 4
	A.eyeSpread = 0.48
	A.eyeY = 0.12
	A.defaults = { ears = "none", tail = "none", snout = "long" }
end

-- wyvern: two-legged dragon with a long neck and a crystal-tipped tail ------------------------------------
function Plans.wyvern(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, hs = num(p.bw, 1), num(p.hs, 1)
	local body = T(0, 1.75, 0) * R(18, 0, 0)
	local size = Vector3.new(1.45 * bw, 1.6, 2.0)
	mass(ctx, "Body", "b", body, size)
	belly(ctx, body, size, body * T(0, -0.12, 0.26), Vector3.new(1.05, 1.25, 1.7))
	pair(function(s: number)
		box(ctx, "Thigh", "b", T(s * 0.68, 1.0, -0.15), Vector3.new(0.62, 1.05, 0.88))
		post(ctx, "Shin", "b", s * 0.72, 0.06, 0.1, 0.9, 0.34)
		local foot = T(s * 0.72, 0.1, 0.22)
		box(ctx, "Foot", "a", foot, Vector3.new(0.48, 0.2, 0.74))
		table.insert(A.feet, foot)
	end)
	local neck = { V(0, 2.3, 0.85), V(0, 3.0, 1.15) }
	Kit.chain(ctx, "Neck", "b", neck, 0.6, 0.6)
	local hsz = Vector3.new(1.1, 0.95, 1.2) * hs
	local head = T(0, 3.3, 1.45)
	mass(ctx, "Head", "b", head, hsz)
	-- the tail tip and its crystal ride above the feet
	local tail = { V(0, 1.2, -0.95), V(0.3, 0.62, -1.9), V(0.75, 0.38, -2.6) }
	Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", tail, 0.58, 0.36))
	-- an ice shard carrying on from the tail, turned square on its axis: pale and pointed along the
	-- tail, never a dark cube (owner report 2026-12-04: "a dark box under the wing")
	local tdir = (tail[3] - tail[2]).Unit
	local crystal = tail[3] + tdir * 0.32
	Kit.oneSided("tail_side", {
		Kit.block(
			ctx,
			"TailCrystal",
			"s",
			Kit.alongY(crystal, tdir) * R(0, 45, 0),
			Vector3.new(0.36, 0.8, 0.36),
			"glass"
		),
	})
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = CFrame.new(tail[1])
	A.tailScale = 0.8
	A.tailMode = "none"
	A.tailTip = crystal
	A.neck = CFrame.new(neck[1]:Lerp(neck[2], 0.5))
	A.neckR = 0.36
	A.hold = V(0, 1.6, 1.3)
	A.wingRoot = V(0.72, 2.25, 0.25)
	A.wingScale = 1.15
	A.size = 4
	-- big eyes: the wings make the model wide, so the face is small at phone distance
	A.eyeScale = 1.5
	A.eyeSpread = 0.46
	A.eyeY = 0.12
	A.defaults = { ears = "none", tail = "none", snout = "long" }
end

-- crane: stilt legs, long neck, long beak ---------------------------------------------------------------
function Plans.crane(ctx: Ctx, A: Anatomy)
	local body = T(0, 2.7, 0) * R(6, 0, 0)
	local size = Vector3.new(1.2, 1.05, 1.85)
	mass(ctx, "Body", "b", body, size)
	pair(function(s: number)
		post(ctx, "Leg", "s", s * 0.26, -0.03, 0.04, 2.35, 0.14)
		local foot = T(s * 0.26, 0.04, 0.18)
		box(ctx, "Foot", "s", foot, Vector3.new(0.26, 0.08, 0.5))
		table.insert(A.feet, foot)
	end)
	-- folded on the flank: a white covert, the black flight feathers and their tip over the tail
	Kit.foldedWings(
		ctx,
		-body.LookVector,
		Vector3.new(0.6, 3.12, -0.6),
		{ length = 1.35, height = 0.72, tip = 0.42, split = 0.58 },
		"b",
		"s"
	)
	local neck = { V(0, 3.0, 0.7), V(0, 3.75, 0.98), V(0, 4.3, 0.9) }
	Kit.chain(ctx, "Neck", "b", neck, 0.36, 0.3)
	local hsz = Vector3.new(0.82, 0.72, 0.86)
	local head = T(0, 4.58, 1.02)
	mass(ctx, "Head", "b", head, hsz)
	seg(ctx, "Beak", Kit.C.ivory, V(0, 4.46, 1.3), V(0, 4.34, 1.95), 0.14)
	-- a white tail under the black flight feathers (a black tail box read as a backpack from behind)
	box(ctx, "TailPlume", "b", T(0, 2.75, -1.02) * R(-18, 0, 0), Vector3.new(0.8, 0.5, 0.72))
	setBody(A, body, size)
	setHead(A, head, hsz)
	A.tailBase = T(0, 2.75, -1.0)
	A.tailScale = 0.7
	A.tailMode = "none"
	A.tailTip = V(0, 2.75, -1.3)
	A.neck = CFrame.new(neck[2])
	A.neckR = 0.22
	A.hold = V(0, 2.4, 1.2)
	A.wingRoot = V(0.6, 3.0, 0)
	A.wingScale = 1.1
	A.size = 3
	A.eyeMode = "side"
	A.eyeScale = 1.5
	A.eyeY = 0.2
	A.nose = V(0, 4.34, 1.95)
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

Plans.LIST = {
	"quad",
	"sitter",
	"lizard",
	"turtle",
	"serpent",
	"insect",
	"bird",
	"fish",
	"whale",
	"frog",
	"owl",
	"crab",
	"seal",
	"blob",
	"penguin",
	"star",
	"jelly",
	"seahorse",
	"octopus",
	"ray",
	"bat",
	"snail",
	"hydra",
	"wyvern",
	"crane",
}

-- Spec rev 148 (BST-00, docs/notes/BESTIARY-148.md §3, §8): the new plans live in their own modules
-- (object, golem, plant, spirit), so parallel art batches never edit one file. Each module returns
-- { [plan id]: PlanFn }; a plan id defined here or in another module is refused. A loaded plan joins
-- LIST after the 25 above, in module order and then by id.
local FAMILY_PLANS: { { [string]: Kit.PlanFn } } = {
	require(script.Parent.PlansObject), -- batch B1 (BST-02)
	require(script.Parent.PlansGolem), -- batch B2 (BST-04)
	require(script.Parent.PlansPlant), -- batch D (BST-05)
	require(script.Parent.PlansSpirit), -- batch D (BST-05)
	require(script.Parent.PlansHeroine),
}
for _, plans in FAMILY_PLANS do
	local ids: { string } = {}
	for id in plans do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		assert((Plans :: any)[id] == nil, `PetParts/Plans: body plan "{id}" is defined twice`);
		(Plans :: any)[id] = plans[id]
		table.insert(Plans.LIST, id)
	end
end

return Plans
